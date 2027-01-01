import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

void main() {
  Finder key(String value) => find.byKey(ValueKey(value));

  Future<List<String>> open(
    WidgetTester tester, {
    List<ContextMapViewProfile> profiles = const [],
    Size size = const Size(1200, 800),
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final log = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topRight,
            child: ContextMapViewProfilesControl(
              catalog: DomainCatalog.empty,
              profiles: profiles,
              activeProfile: profiles.firstOrNull,
              isDirty: profiles.isNotEmpty,
              canResetView: profiles.isNotEmpty,
              currentSummary: '2 domaines · Core · Squad Finance',
              suggestedProfileName: 'Core',
              onApplyProfile: (profile) => log.add('apply ${profile.id}'),
              onSaveNewProfile: (form) async => log.add('save ${form.name}'),
              onOverwriteProfile: (profile) async =>
                  log.add('overwrite ${profile.id}'),
              onUpdateProfileMetadata: (_, _) async {},
              onToggleDefaultProfile: (_) async {},
              onDeleteProfile: (_) async {},
              onResetView: () => log.add('reset'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(key('context-map-view-profiles-btn'));
    await tester.pumpAndSettle();
    return log;
  }

  final profiles = [
    ContextMapViewProfile(
      id: 'p1',
      name: 'Core · Backend',
      description: 'Revue d’architecture',
      isDefault: true,
    ),
    ContextMapViewProfile(id: 'p2', name: 'Squad Finance'),
  ];

  testWidgets('sans vue enregistrée, la fenêtre invite à en créer une', (
    tester,
  ) async {
    final log = await open(tester);
    expect(find.text('Aucune vue enregistrée'), findsOneWidget);
    await tester.tap(key('context-map-profile-save-new-btn'));
    await tester.pumpAndSettle();
    await tester.tap(key('context-map-profile-dialog-save-btn'));
    await tester.pumpAndSettle();
    expect(log, ['save Core']);
  });

  testWidgets('une vue s’applique au clic ou se remplace par le menu', (
    tester,
  ) async {
    final log = await open(tester, profiles: profiles);
    await tester.tap(key('context-map-profile-item-p2'));
    await tester.pumpAndSettle();
    await tester.tap(key('context-map-view-profiles-btn'));
    await tester.pumpAndSettle();
    await tester.tap(key('context-map-profile-menu-p2'));
    await tester.pumpAndSettle();
    await tester.tap(key('context-map-profile-overwrite-p2'));
    await tester.pumpAndSettle();
    expect(log, ['apply p2', 'overwrite p2']);
  });

  testWidgets('tient sur une fenêtre étroite', (tester) async {
    for (final saved in [profiles, <ContextMapViewProfile>[]]) {
      await tester.pumpWidget(const SizedBox());
      await open(tester, profiles: saved, size: const Size(480, 800));
      expect(tester.takeException(), isNull);
    }
  });
}
