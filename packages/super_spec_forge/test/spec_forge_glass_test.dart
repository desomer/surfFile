import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

void main() {
  group('DesignLinkMetric.parse', () {
    test('sépare le chiffre, son unité accordée et la précision', () {
      final metric = DesignLinkMetric.parse(
        '69 impact(s) · 1 fort(s) · 19/24 FEAT',
      )!;
      expect(metric.value, '69');
      expect(metric.unit, 'impacts');
      expect(metric.detail, '1 fort · 19/24 FEAT');
    });

    test('ignore une description sans chiffre', () {
      expect(DesignLinkMetric.parse('Référentiel partagé'), isNull);
      expect(DesignLinkMetric.parse(null), isNull);
    });
  });

  test('tone garde les teintes lisibles sur un fond sombre', () {
    final dark = ColorScheme.fromSeed(
      seedColor: Colors.pink,
      brightness: Brightness.dark,
    );
    final light = ColorScheme.fromSeed(seedColor: Colors.pink);
    for (final tint in <Color>[
      Colors.green.shade700,
      Colors.indigo.shade700,
      Colors.purple.shade700,
      Colors.teal.shade700,
    ]) {
      expect(SpecForgeGlass.tone(tint, light), tint);
      final contrast =
          (SpecForgeGlass.tone(tint, dark).computeLuminance() + 0.05) /
          (dark.surface.computeLuminance() + 0.05);
      expect(contrast, greaterThan(4.5), reason: '$tint');
    }
    expect(SpecForgeGlass.tone(Colors.white, dark), Colors.white);
  });

  for (final brightness in Brightness.values) {
    testWidgets('carte avec chiffre et état, texte agrandi ($brightness)', (
      tester,
    ) async {
      final colors = ColorScheme.fromSeed(
        seedColor: Colors.pink,
        brightness: brightness,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            colorScheme: colors,
            cardTheme: SpecForgeGlass.cardTheme(colors),
          ),
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
            child: Scaffold(
              body: DesignLinksView(
                showDefaultHeader: false,
                sections: const [
                  DesignLinkSection(
                    id: 's',
                    title: 'Pages',
                    items: [
                      DesignLinkItem(
                        id: 'a',
                        label: 'Cohérence et décision',
                        icon: Icons.fact_check_rounded,
                        metric: DesignLinkMetric('0', '/ 100', detail: 'Rien'),
                        status: DesignLinkStatus(
                          'À traiter',
                          DesignLinkTone.danger,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      expect(find.text('0 / 100'), findsOneWidget);
      expect(find.text('À traiter'), findsOneWidget);
      expect(find.text('Rien'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
