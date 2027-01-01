import 'dart:io';

import 'package:flutter/gestures.dart';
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
    tempDir = await Directory.systemTemp.createTemp('ssf_tooltip_test_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  testWidgets(
    'SuperSpecForgeApp applique SpecForgeTooltipDecoration en clair et sombre et suit la couleur seed',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = SpecForgeController(
        store: SpecProjectStore(tempDir),
      );
      addTearDown(controller.dispose);

      const tealSeed = Color(0xFF00897B);
      await tester.pumpWidget(
        SuperSpecForgeApp(
          menuModeController: classicMenu(),
          controller: controller,
          restoreLastProject: false,
          initialSeedColor: tealSeed,
          persistThemeSettings: false,
        ),
      );
      await tester.pumpAndSettle();

      final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      final lightTooltipTheme = app.theme!.tooltipTheme;
      final darkTooltipTheme = app.darkTheme!.tooltipTheme;

      expect(lightTooltipTheme.decoration, isA<SpecForgeTooltipDecoration>());
      expect(darkTooltipTheme.decoration, isA<SpecForgeTooltipDecoration>());
      expect(
        lightTooltipTheme.constraints?.maxWidth,
        SpecForgeTooltipTheme.defaultMaxWidth,
      );
      expect(
        lightTooltipTheme.waitDuration,
        SpecForgeTooltipTheme.defaultWaitDuration,
      );

      final lightDeco =
          lightTooltipTheme.decoration! as SpecForgeTooltipDecoration;
      final darkDeco =
          darkTooltipTheme.decoration! as SpecForgeTooltipDecoration;
      final expectedLight = SpecForgeTooltipDecoration.fromColorScheme(
        ColorScheme.fromSeed(seedColor: tealSeed, brightness: Brightness.light),
      );
      final expectedDark = SpecForgeTooltipDecoration.fromColorScheme(
        ColorScheme.fromSeed(seedColor: tealSeed, brightness: Brightness.dark),
      );
      expect(lightDeco, expectedLight);
      expect(darkDeco, expectedDark);
      expect(lightDeco.topColor, isNot(darkDeco.topColor));
    },
  );

  testWidgets(
    'SpecForgeShell injecte automatiquement SpecForgeTooltipTheme même sans SuperSpecForgeApp',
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
        MaterialApp(home: SpecForgeShell(menuModeController: classicMenu(), controller: controller)),
      );
      await tester.pumpAndSettle();

      final scaffoldContext = tester.element(find.byType(Scaffold).first);
      final tooltipTheme = Theme.of(scaffoldContext).tooltipTheme;
      expect(tooltipTheme.decoration, isA<SpecForgeTooltipDecoration>());
    },
  );

  testWidgets(
    'SpecForgeTooltip préserve find.byTooltip en mode simple et affiche SpecForgeTooltipCard en mode enrichi',
    (WidgetTester tester) async {
      final colorScheme = ColorScheme.fromSeed(
        seedColor: const Color(0xFF3F51B5),
        brightness: Brightness.dark,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            useMaterial3: true,
            colorScheme: colorScheme,
            tooltipTheme: SpecForgeTooltipTheme.build(colorScheme),
          ),
          home: Scaffold(
            body: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: const [
                  SpecForgeTooltip(
                    message: 'Action rapide standard',
                    child: SizedBox(
                      key: ValueKey('plain-target'),
                      width: 48,
                      height: 48,
                    ),
                  ),
                  SizedBox(width: 24),
                  SpecForgeTooltip(
                    title: 'Exporter le modèle',
                    message: 'Génère les fichiers prêts pour l’équipe.',
                    icon: Icons.download_rounded,
                    shortcut: 'Ctrl+E',
                    tone: SpecForgeTooltipTone.success,
                    waitDuration: Duration(milliseconds: 50),
                    child: SizedBox(
                      key: ValueKey('rich-target'),
                      width: 48,
                      height: 48,
                    ),
                  ),
                  SizedBox(width: 24),
                  SpecForgeTooltip(
                    message: '   ',
                    child: SizedBox(
                      key: ValueKey('empty-target'),
                      width: 24,
                      height: 24,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      // Le mode simple délègue à Tooltip(message:) -> compatible find.byTooltip.
      expect(find.byTooltip('Action rapide standard'), findsOneWidget);

      // Un tooltip vide n'ajoute pas de widget Tooltip superflu.
      expect(
        find.ancestor(
          of: find.byKey(const ValueKey('empty-target')),
          matching: find.byType(Tooltip),
        ),
        findsNothing,
      );

      // Survol du mode enrichi : affiche la carte stylée (titre, description, raccourci, icône).
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);

      await mouse.moveTo(
        tester.getCenter(find.byKey(const ValueKey('rich-target'))),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('spec-forge-tooltip-card')),
        findsOneWidget,
      );
      expect(find.text('Exporter le modèle'), findsOneWidget);
      expect(
        find.text('Génère les fichiers prêts pour l’équipe.'),
        findsOneWidget,
      );
      expect(find.text('Ctrl+E'), findsOneWidget);
      expect(find.byIcon(Icons.download_rounded), findsOneWidget);

      // Survol du mode simple : peint SpecForgeTooltipDecoration sans erreur.
      await mouse.moveTo(
        tester.getCenter(find.byKey(const ValueKey('plain-target'))),
      );
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pumpAndSettle();
      expect(find.text('Action rapide standard'), findsOneWidget);
    },
  );

  testWidgets(
    'DesignLinksView affiche une SpecForgeTooltipCard enrichie au survol d’une carte',
    (WidgetTester tester) async {
      final colorScheme = ColorScheme.fromSeed(
        seedColor: const Color(0xFF3F51B5),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            useMaterial3: true,
            colorScheme: colorScheme,
            tooltipTheme: SpecForgeTooltipTheme.build(colorScheme),
          ),
          home: const Scaffold(
            body: DesignLinksView(
              showDefaultHeader: false,
              sections: [
                DesignLinkSection(
                  id: 'demo',
                  title: 'Architecture',
                  items: [
                    DesignLinkItem(
                      id: 'contracts',
                      label: 'Modèles & Contrats',
                      icon: Icons.schema_outlined,
                      tooltip:
                          'Définir les schémas JSON, agrégats et événements métier.',
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);

      await mouse.moveTo(
        tester.getCenter(find.byKey(const ValueKey('design-link-contracts'))),
      );
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('spec-forge-tooltip-card')),
        findsOneWidget,
      );
      expect(
        find.text('Définir les schémas JSON, agrégats et événements métier.'),
        findsOneWidget,
      );
    },
  );

  test('SpecForgeTooltipDecoration interpole proprement clair <-> sombre', () {
    final light = SpecForgeTooltipDecoration.fromColorScheme(
      ColorScheme.fromSeed(
        seedColor: const Color(0xFF3F51B5),
        brightness: Brightness.light,
      ),
    );
    final dark = SpecForgeTooltipDecoration.fromColorScheme(
      ColorScheme.fromSeed(
        seedColor: const Color(0xFF3F51B5),
        brightness: Brightness.dark,
      ),
    );

    final mid = Decoration.lerp(light, dark, 0.5);
    expect(mid, isA<SpecForgeTooltipDecoration>());
    final midDeco = mid! as SpecForgeTooltipDecoration;
    expect(midDeco.topColor, Color.lerp(light.topColor, dark.topColor, 0.5));
    expect(
      midDeco.borderColor,
      Color.lerp(light.borderColor, dark.borderColor, 0.5),
    );
    expect(
      midDeco.getClipPath(const Rect.fromLTWH(0, 0, 120, 40), TextDirection.ltr),
      isNotNull,
    );
  });
}
