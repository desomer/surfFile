import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/main.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tempDir = await Directory.systemTemp.createTemp('ssf_theme_settings_test_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  testWidgets(
    'SpecForge AppBar trailing settings button controls theme mode (system default) and seed color',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = SpecForgeController(
        store: SpecProjectStore(tempDir),
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        SuperSpecForgeApp(
          controller: controller,
          restoreLastProject: false,
        ),
      );
      await tester.pumpAndSettle();

      // Mode système par défaut.
      final initialApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(initialApp.themeMode, ThemeMode.system);

      // Le bouton Paramètres est le dernier bouton d'action en bout d'AppBar.
      final settingsFinder = find.byKey(
        const ValueKey('spec-forge-settings-btn'),
      );
      expect(settingsFinder, findsOneWidget);
      final appBar = tester.widget<AppBar>(find.byType(AppBar));
      final actionButtons = appBar.actions!
          .whereType<IconButton>()
          .toList(growable: false);
      expect(actionButtons.last.key, const ValueKey('spec-forge-settings-btn'));

      // Ouverture du dialogue Paramètres.
      await tester.tap(settingsFinder);
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('theme-settings-dialog')), findsOneWidget);
      expect(find.byType(EditorColorTile), findsOneWidget);

      // Changement de mode -> Sombre puis Clair.
      await tester.tap(find.text('Sombre'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.dark,
      );

      await tester.tap(find.text('Clair'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.light,
      );

      // Changement de couleur seed via EditorColorTile.
      const customSeed = Color(0xFF00897B);
      final colorTile = tester.widget<EditorColorTile>(
        find.byType(EditorColorTile),
      );
      colorTile.onChanged(customSeed);
      await tester.pumpAndSettle();

      final updatedApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(
        updatedApp.theme!.colorScheme.primary,
        ColorScheme.fromSeed(
          seedColor: customSeed,
          brightness: Brightness.light,
        ).primary,
      );

      // Vérifie la persistance dans SharedPreferences.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('super_spec_forge.theme.themeMode'), 'light');
      expect(
        prefs.getInt('super_spec_forge.theme.seedColor'),
        customSeed.toARGB32(),
      );

      // Réinitialisation -> retour au mode Système et à la couleur seed par défaut.
      await tester.tap(find.byKey(const ValueKey('theme-settings-reset-btn')));
      await tester.pumpAndSettle();

      final resetApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(resetApp.themeMode, ThemeMode.system);
      expect(
        resetApp.theme!.colorScheme.primary,
        ColorScheme.fromSeed(
          seedColor: SuperSpecForgeApp.defaultSeedColor,
          brightness: Brightness.light,
        ).primary,
      );

      await tester.tap(find.byKey(const ValueKey('theme-settings-close-btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('theme-settings-dialog')), findsNothing);
    },
  );
}
