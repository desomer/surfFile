import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_spec_forge/main.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

import 'classic_menu.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tempDir = await Directory.systemTemp.createTemp('ssf_ui_scale_test_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  Future<void> sendShortcut(
    WidgetTester tester, {
    required LogicalKeyboardKey key,
    PhysicalKeyboardKey? physicalKey,
    bool control = true,
    bool shift = false,
    bool alt = false,
    bool repeat = false,
  }) async {
    if (control) {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    }
    if (shift) {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    }
    if (alt) {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altRight);
    }
    await tester.sendKeyDownEvent(key, physicalKey: physicalKey);
    if (repeat) {
      await tester.sendKeyRepeatEvent(key, physicalKey: physicalKey);
    }
    await tester.sendKeyUpEvent(key, physicalKey: physicalKey);
    if (alt) {
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altRight);
    }
    if (shift) {
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    }
    if (control) {
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    }
    await tester.pumpAndSettle();
  }

  test('SpecForgeUiScaleController clamps, normalizes and resets accurately', () {
    final controller = SpecForgeUiScaleController(persist: false);
    addTearDown(controller.dispose);

    expect(controller.value, 1.0);
    expect(controller.isDefault, isTrue);
    expect(controller.percentage, 100);

    controller.zoomIn();
    expect(controller.value, 1.02);
    expect(controller.percentage, 102);
    controller.zoomIn();
    expect(controller.value, 1.04);
    expect(controller.percentage, 104);
    controller.zoomOut();
    expect(controller.value, 1.02);
    controller.zoomOut();
    expect(controller.value, 1.0);
    expect(controller.isDefault, isTrue);

    for (var i = 0; i < 60; i++) {
      controller.zoomIn();
    }
    expect(controller.value, SpecForgeUiScaleController.maxScale);
    expect(controller.canZoomIn, isFalse);

    for (var i = 0; i < 90; i++) {
      controller.zoomOut();
    }
    expect(controller.value, SpecForgeUiScaleController.minScale);
    expect(controller.canZoomOut, isFalse);

    controller.reset();
    expect(controller.value, 1.0);
    expect(controller.isDefault, isTrue);
  });

  testWidgets(
    'Ctrl + / Ctrl - / Ctrl 0 resize entire UI like VS Code and persist scale',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = SpecForgeController(store: SpecProjectStore(tempDir));
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        SuperSpecForgeApp(
          menuModeController: classicMenu(),
          controller: controller,
          restoreLastProject: false,
        ),
      );
      await tester.pumpAndSettle();

      // Zoom initial à 100 % : pas de badge affiché, taille logique 1440x900.
      expect(find.byKey(const ValueKey('spec-forge-ui-zoom-badge')), findsNothing);
      final initialContext = tester.element(find.byType(SpecForgeShell));
      expect(MediaQuery.sizeOf(initialContext), const Size(1440, 900));

      // Ctrl + (=) -> 102 %
      await sendShortcut(tester, key: LogicalKeyboardKey.equal);
      expect(
        find.byKey(const ValueKey('spec-forge-ui-zoom-badge')),
        findsOneWidget,
      );
      expect(find.text('102%'), findsOneWidget);

      // Ctrl + Shift + = (clavier AZERTY/QWERTY pour '+') -> 104 %
      await sendShortcut(tester, key: LogicalKeyboardKey.equal, shift: true);
      expect(find.text('104%'), findsOneWidget);

      // Ctrl + pavé numérique '+' -> 106 %
      await sendShortcut(tester, key: LogicalKeyboardKey.numpadAdd);
      expect(find.text('106%'), findsOneWidget);

      // Touche '+' logique (clavier AZERTY/FR avec Shift) + répétition clavier -> 110 %
      await sendShortcut(
        tester,
        key: LogicalKeyboardKey.add,
        physicalKey: PhysicalKeyboardKey.equal,
        shift: true,
        repeat: true,
      );
      expect(find.text('110%'), findsOneWidget);

      // Revenir à 108% pour tester le layout à 1.08x
      await sendShortcut(tester, key: LogicalKeyboardKey.minus);
      expect(find.text('108%'), findsOneWidget);

      // La taille logique interne est divisée par 1.08 et la transformation globale vaut 1.08.
      final zoomedContext = tester.element(find.byType(SpecForgeShell));
      final zoomedSize = MediaQuery.sizeOf(zoomedContext);
      expect(zoomedSize.width, closeTo(1440 / 1.08, 0.01));
      expect(zoomedSize.height, closeTo(900 / 1.08, 0.01));

      final shellBox = tester.renderObject<RenderBox>(find.byType(SpecForgeShell));
      expect(shellBox.getTransformTo(null).getMaxScaleOnAxis(), closeTo(1.08, 0.001));
      expect(tester.getRect(find.byType(SpecForgeShell)), const Rect.fromLTWH(0, 0, 1440, 900));

      // Vérifie que le bouton Paramètres reste le dernier IconButton direct d'AppBar.actions.
      final appBar = tester.widget<AppBar>(find.byType(AppBar));
      final actionButtons = appBar.actions!
          .whereType<IconButton>()
          .toList(growable: false);
      expect(actionButtons.last.key, const ValueKey('spec-forge-settings-btn'));

      // Vérifie aussi que les clics tout à droite fonctionnent lorsque scale > 1.0 (108%).
      await tester.tap(find.byKey(const ValueKey('spec-forge-ui-zoom-in-btn')));
      await tester.pumpAndSettle();
      expect(find.text('110%'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('spec-forge-ui-zoom-out-btn')));
      await tester.pumpAndSettle();
      expect(find.text('108%'), findsOneWidget);

      // AltGr (Ctrl + Alt) doit être ignoré.
      await sendShortcut(tester, key: LogicalKeyboardKey.equal, alt: true);
      expect(find.text('108%'), findsOneWidget);

      // Ctrl - -> 106 %, puis pavé numérique '-' -> 104 %, puis touche '6/-' (AZERTY sans pavé numérique) -> 102 %
      await sendShortcut(tester, key: LogicalKeyboardKey.minus);
      expect(find.text('106%'), findsOneWidget);
      await sendShortcut(tester, key: LogicalKeyboardKey.numpadSubtract);
      expect(find.text('104%'), findsOneWidget);
      await sendShortcut(
        tester,
        key: LogicalKeyboardKey.digit6,
        physicalKey: PhysicalKeyboardKey.digit6,
      );
      expect(find.text('102%'), findsOneWidget);

      // Ctrl + Shift + 6 ne doit pas déclencher le zoom arrière.
      await sendShortcut(
        tester,
        key: LogicalKeyboardKey.digit6,
        physicalKey: PhysicalKeyboardKey.digit6,
        shift: true,
      );
      expect(find.text('102%'), findsOneWidget);

      // Repasse à 104 % avant d'ouvrir le dialogue pour garder la vérification à 102 % dedans.
      await sendShortcut(tester, key: LogicalKeyboardKey.equal);
      expect(find.text('104%'), findsOneWidget);

      // Fonctionne aussi lorsqu'un dialogue est ouvert (ex: Paramètres).
      await tester.tap(find.byKey(const ValueKey('spec-forge-settings-btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('theme-settings-dialog')), findsOneWidget);

      await sendShortcut(tester, key: LogicalKeyboardKey.minus);
      expect(find.text('102%'), findsOneWidget);

      // La taille logique du dialogue est également mise à l'échelle (1440 / 1.02).
      final dialogContext = tester.element(
        find.byKey(const ValueKey('theme-settings-dialog')),
      );
      expect(MediaQuery.sizeOf(dialogContext).width, closeTo(1440 / 1.02, 0.01));

      await tester.tap(find.byKey(const ValueKey('theme-settings-close-btn')));
      await tester.pumpAndSettle();

      // Ctrl 0 -> retour à 100 %, le badge disparaît.
      await sendShortcut(tester, key: LogicalKeyboardKey.digit0);
      expect(find.byKey(const ValueKey('spec-forge-ui-zoom-badge')), findsNothing);
      expect(
        MediaQuery.sizeOf(tester.element(find.byType(SpecForgeShell))),
        const Size(1440, 900),
      );

      // Ctrl - sous 100 % (98 %) puis clic sur '-' (96 %) et '+' (98 %) dans le badge.
      await sendShortcut(tester, key: LogicalKeyboardKey.minus);
      expect(find.text('98%'), findsOneWidget);
      final shrunkContext = tester.element(find.byType(SpecForgeShell));
      expect(MediaQuery.sizeOf(shrunkContext).width, closeTo(1440 / 0.98, 0.01));

      await tester.tap(find.byKey(const ValueKey('spec-forge-ui-zoom-out-btn')));
      await tester.pumpAndSettle();
      expect(find.text('96%'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('spec-forge-ui-zoom-in-btn')));
      await tester.pumpAndSettle();
      expect(find.text('98%'), findsOneWidget);

      // Vérifie la persistance dans SharedPreferences.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getDouble(SpecForgeUiScaleController.defaultStorageKey),
        closeTo(0.98, 0.001),
      );

      // Redémarrage simulé : la taille persistée (98%) est restaurée automatiquement.
      final controller2 = SpecForgeController(store: SpecProjectStore(tempDir));
      addTearDown(controller2.dispose);
      await tester.pumpWidget(
        SuperSpecForgeApp(
          menuModeController: classicMenu(),
          key: const ValueKey('restarted-app'),
          controller: controller2,
          restoreLastProject: false,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('98%'), findsOneWidget);

      // Clic sur le pourcentage dans le badge -> reset à 100 %.
      await tester.tap(find.byKey(const ValueKey('spec-forge-ui-zoom-reset-btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('spec-forge-ui-zoom-badge')), findsNothing);
    },
  );

  testWidgets(
    'Ctrl + and Ctrl - work while a TextField has focus',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = SpecForgeController(store: SpecProjectStore(tempDir));
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        SuperSpecForgeApp(
          menuModeController: classicMenu(),
          controller: controller,
          restoreLastProject: false,
        ),
      );
      await tester.pumpAndSettle();

      // Navigation vers "Nouveau projet" pour afficher des TextField.
      await tester.tap(find.text(SpecLinksView.projectsLabel));
      await tester.pumpAndSettle();

      final textFieldFinder = find.byType(TextField).first;
      expect(textFieldFinder, findsOneWidget);
      await tester.tap(textFieldFinder);
      await tester.pumpAndSettle();

      await sendShortcut(tester, key: LogicalKeyboardKey.equal);
      expect(find.text('102%'), findsOneWidget);

      await sendShortcut(tester, key: LogicalKeyboardKey.minus);
      expect(find.byKey(const ValueKey('spec-forge-ui-zoom-badge')), findsNothing);
    },
  );
}
