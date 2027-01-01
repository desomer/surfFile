import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

/// Hôte minimal qui applique les changements de profils comme le fait le plan.
class _Host extends StatefulWidget {
  const _Host({required this.initial, required this.log});

  final List<PlanViewProfile> initial;
  final List<String> log;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  late List<PlanViewProfile> _profiles = widget.initial;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topRight,
    child: PlanViewProfilesControl(
      profiles: _profiles,
      activeProfile: _profiles.firstOrNull,
      isDirty: _profiles.isNotEmpty,
      canResetView: true,
      currentSummary: 'Par Domaine · L3 · 2 filtres · Sans flux · 110%',
      suggestedProfileName: 'Ma vue',
      onApplyProfile: (profile) => widget.log.add('apply ${profile.id}'),
      onSaveNewProfile: (form) async => widget.log.add('save ${form.name}'),
      onOverwriteProfile: (profile) async =>
          widget.log.add('overwrite ${profile.id}'),
      onUpdateProfileMetadata: (profile, form) async => setState(() {
        _profiles = [
          for (final p in _profiles)
            p.id == profile.id ? p.copyWith(name: form.name) : p,
        ];
      }),
      onToggleDefaultProfile: (profile) async => setState(() {
        _profiles = [
          for (final p in _profiles)
            p.id == profile.id ? p.copyWith(isDefault: !p.isDefault) : p,
        ];
      }),
      onDeleteProfile: (profile) async => setState(() {
        _profiles = [
          for (final p in _profiles)
            if (p.id != profile.id) p,
        ];
      }),
      onResetView: () => widget.log.add('reset'),
      onApplyLens: (preset) => widget.log.add('lens ${preset.id}'),
      onComposeWithAi: () => widget.log.add('ai'),
    ),
  );
}

void main() {
  Finder key(String value) => find.byKey(ValueKey(value));
  final dialog = key('plan-view-profiles-popover');

  List<PlanViewProfile> profiles() => [
    PlanViewProfile(
      id: 'p1',
      name: 'Revue domaine',
      description: 'Pour le comité mensuel',
    ),
    PlanViewProfile(id: 'p2', name: 'Cartographie FinOps'),
  ];

  Future<List<String>> open(
    WidgetTester tester, {
    List<PlanViewProfile>? initial,
    Size size = const Size(1300, 900),
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final log = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: _Host(initial: initial ?? profiles(), log: log),
        ),
      ),
    );
    await tester.tap(key('plan-view-profiles-btn'));
    await tester.pumpAndSettle();
    return log;
  }

  Future<void> tap(WidgetTester tester, String value) async {
    await tester.ensureVisible(key(value));
    await tester.tap(key(value));
    await tester.pumpAndSettle();
  }

  testWidgets('une vue s’applique au clic et ferme la fenêtre', (tester) async {
    final log = await open(tester);
    await tap(tester, 'plan-lens-hygiene_audit');
    expect(dialog, findsNothing);
    await tap(tester, 'plan-view-profiles-btn');
    await tap(tester, 'plan-profile-item-p2');
    await tap(tester, 'plan-view-profiles-btn');
    await tap(tester, 'plan-nl-lens-btn');
    await tap(tester, 'plan-view-profiles-btn');
    await tap(tester, 'plan-profile-update-active-btn');
    expect(log, ['lens hygiene_audit', 'apply p2', 'ai', 'overwrite p1']);
  });

  testWidgets('gérer ses vues laisse la fenêtre ouverte et à jour', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('À l’ouverture'), findsNothing);
    await tap(tester, 'plan-profile-default-p2');
    expect(find.text('À l’ouverture'), findsOneWidget);

    await tap(tester, 'plan-profile-menu-p2');
    await tap(tester, 'plan-profile-edit-p2');
    await tester.enterText(key('plan-profile-name-field'), 'Coûts');
    await tap(tester, 'plan-profile-dialog-save-btn');
    expect(find.text('Coûts'), findsOneWidget);

    await tap(tester, 'plan-profile-menu-p2');
    await tap(tester, 'plan-profile-delete-p2');
    await tap(tester, 'plan-profile-confirm-delete-btn');
    expect(key('plan-profile-item-p2'), findsNothing);
    expect(dialog, findsOneWidget);
  });

  testWidgets('tient sur une fenêtre étroite', (tester) async {
    final log = await open(tester, size: const Size(480, 800));
    expect(tester.takeException(), isNull);
    await tap(tester, 'plan-profile-reset-view-btn');
    expect(log, ['reset']);
  });
}
