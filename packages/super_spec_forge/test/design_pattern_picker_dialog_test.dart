import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_spec_forge/models/design_pattern_spec.dart';
import 'package:super_spec_forge/widgets/design/design_pattern_picker_dialog.dart';

void main() {
  Finder key(String value) => find.byKey(ValueKey('design-pattern-$value'));

  Future<List<AppliedDesignPattern>? Function()> open(
    WidgetTester tester, {
    Size size = const Size(1280, 900),
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    List<AppliedDesignPattern>? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async =>
                  result = await showDesignPatternPickerDialog(
                    context,
                    targetTitle: 'UC-001 · Passer commande',
                    initialSelection: const [
                      AppliedDesignPattern(
                        pattern: DesignPatternKind.adapter,
                        rationale: 'Passerelle de paiement',
                      ),
                    ],
                  ),
              child: const Text('ouvrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('ouvrir'));
    await tester.pumpAndSettle();
    return () => result;
  }

  testWidgets('la sélection se précise et se retire dans le panneau', (
    tester,
  ) async {
    final result = await open(tester);
    await tester.enterText(key('search-field'), 'strategy');
    await tester.pumpAndSettle();
    await tester.tap(key('check-strategy'));
    await tester.pumpAndSettle();
    await tester.enterText(key('rationale-strategy'), 'Remises');
    await tester.tap(
      find.descendant(
        of: key('selected-adapter'),
        matching: find.byType(IconButton),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(key('apply-btn'));
    await tester.pumpAndSettle();
    expect(result()!.single.pattern, DesignPatternKind.strategy);
    expect(result()!.single.rationale, 'Remises');
  });

  testWidgets('sur une fenêtre étroite, l’usage se précise dans la carte', (
    tester,
  ) async {
    await open(tester, size: const Size(480, 900));
    await tester.enterText(key('search-field'), 'adapter');
    await tester.pumpAndSettle();
    expect(key('selected-adapter'), findsNothing);
    expect(
      find.descendant(
        of: key('check-adapter'),
        matching: key('rationale-adapter'),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
