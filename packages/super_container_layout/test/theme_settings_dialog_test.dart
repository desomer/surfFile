import 'package:flex_color_picker/flex_color_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_container_layout/super_container_layout.dart';

void main() {
  const defaultSeed = Color(0xFF0F766E);
  const customSeed = Color(0xFFD81B60);

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('AppThemeSettings serializes, validates, and enforces opaque seed colors', () {
    const initial = AppThemeSettings(seedColor: defaultSeed);
    expect(initial.themeMode, ThemeMode.system);
    initial.validate();

    final fromTransparent = initial.copyWith(
      themeMode: ThemeMode.dark,
      seedColor: const Color(0x80D81B60),
    );
    expect(fromTransparent.themeMode, ThemeMode.dark);
    expect(fromTransparent.seedColor.a, 1.0);
    expect(fromTransparent.seedColor, customSeed);

    final json = fromTransparent.toJson();
    final restored = AppThemeSettings.fromJson(
      json,
      defaultSeedColor: defaultSeed,
    );
    expect(restored, fromTransparent);
    expect(restored.hashCode, fromTransparent.hashCode);
    expect(fromTransparent.toCompactJson(), json);
  });

  test('AppThemeSettingsController persists and reloads theme settings', () async {
    final controller = AppThemeSettingsController(
      defaultSeedColor: defaultSeed,
      storageKeyPrefix: 'test_app.theme',
    );
    expect(controller.value.themeMode, ThemeMode.system);
    expect(controller.value.seedColor, defaultSeed);

    controller.setThemeMode(ThemeMode.dark);
    controller.setSeedColor(customSeed);
    await Future<void>.delayed(const Duration(milliseconds: 20));

    final reloaded = AppThemeSettingsController(
      defaultSeedColor: defaultSeed,
      storageKeyPrefix: 'test_app.theme',
    );
    await reloaded.load();
    expect(reloaded.value.themeMode, ThemeMode.dark);
    expect(reloaded.value.seedColor, customSeed);

    reloaded.reset();
    expect(reloaded.value.themeMode, ThemeMode.system);
    expect(reloaded.value.seedColor, defaultSeed);

    controller.dispose();
    reloaded.dispose();
  });

  testWidgets(
    'ThemeSettingsDialog switches theme modes, edits seed color via EditorColorTile, and resets',
    (WidgetTester tester) async {
      final controller = AppThemeSettingsController(
        defaultSeedColor: defaultSeed,
        persist: false,
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        ValueListenableBuilder<AppThemeSettings>(
          valueListenable: controller,
          builder: (context, settings, _) => MaterialApp(
            themeMode: settings.themeMode,
            theme: ThemeData(
              useMaterial3: true,
              colorScheme: ColorScheme.fromSeed(
                seedColor: settings.seedColor,
                brightness: Brightness.light,
              ),
            ),
            darkTheme: ThemeData(
              useMaterial3: true,
              colorScheme: ColorScheme.fromSeed(
                seedColor: settings.seedColor,
                brightness: Brightness.dark,
              ),
            ),
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () => ThemeSettingsDialog.show(
                    context,
                    settingsListenable: controller,
                    defaultSeedColor: defaultSeed,
                    onChanged: controller.update,
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('theme-settings-dialog')), findsOneWidget);
      expect(find.byType(EditorColorTile), findsOneWidget);
      expect(find.byType(ColorPicker), findsOneWidget);
      // L'onglet des rôles de thème est masqué pour la couleur seed.
      expect(find.text('Personnalisée'), findsNothing);

      // Passage en mode sombre puis clair puis système.
      await tester.tap(find.text('Sombre'));
      await tester.pumpAndSettle();
      expect(controller.value.themeMode, ThemeMode.dark);

      await tester.tap(find.text('Clair'));
      await tester.pumpAndSettle();
      expect(controller.value.themeMode, ThemeMode.light);

      // Changement de couleur seed via le ColorPicker embarqué dans EditorColorTile.
      final picker = tester.widget<ColorPicker>(find.byType(ColorPicker));
      picker.onColorChanged(customSeed);
      await tester.pumpAndSettle();
      expect(controller.value.seedColor, customSeed);

      // Réinitialisation -> retour au mode Système et à la couleur seed par défaut.
      await tester.tap(find.byKey(const ValueKey('theme-settings-reset-btn')));
      await tester.pumpAndSettle();
      expect(controller.value.themeMode, ThemeMode.system);
      expect(controller.value.seedColor, defaultSeed);
    },
  );
}
