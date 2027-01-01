import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_spec_forge/super_spec_forge.dart';
import 'package:super_spec_forge/widgets/storage_load_failure_banner.dart';

CompanyGlossaryTerm _term(String id) => CompanyGlossaryTerm.fromJson(
  <String, Object?>{'id': id, 'term': id, 'definition': 'Définition $id'},
);

/// Contenu de tous les fichiers de [dir], par chemin.
Map<String, String> _snapshot(Directory dir) => <String, String>{
  for (final file in dir.listSync(recursive: true).whereType<File>())
    file.path: file.readAsStringSync(),
};

/// Manifestes `project.json` présents sous [root].
List<File> _manifests(Directory root) =>
    Directory('${root.path}${Platform.pathSeparator}projects')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('project.json'))
        .toList();

void main() {
  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('spec_load_guard_');
  });
  tearDown(() => root.delete(recursive: true));

  SpecForgeController createController() => SpecForgeController(
    enableAutoSearchIndex: false,
    workspaceStore: SpecWorkspaceStore(
      fallbackRootDirectory: root,
      usePreferences: false,
    ),
  );

  test('un terme en conflit Git ne fait pas effacer le glossaire', () async {
    final store = CompanyGlossaryStore(root);
    await store.saveGlossary(
      CompanyGlossary(terms: [_term('alpha'), _term('beta')]),
    );
    final beta = File(
      '${store.termsDirectory.path}${Platform.pathSeparator}beta.json',
    );
    final valid = beta.readAsStringSync();
    beta.writeAsStringSync('<<<<<<< HEAD\n$valid');

    final controller = createController();
    addTearDown(controller.dispose);
    await controller.initialize();
    final before = _snapshot(store.glossaryDirectory);

    final failure = controller.storageLoadFailures.single;
    expect(failure.path, 'glossary/terms/beta.json');
    expect(failure.reason, 'conflit Git non résolu');

    await expectLater(
      controller.upsertCompanyGlossaryTerm(_term('gamma')),
      throwsA(isA<SpecStorageLockedException>()),
    );
    expect(controller.companyGlossary.terms, isEmpty);
    expect(_snapshot(store.glossaryDirectory), before);

    beta.writeAsStringSync(valid);
    await controller.reloadWorkspace();
    expect(controller.storageLoadFailures, isEmpty);
    await controller.upsertCompanyGlossaryTerm(_term('gamma'));
    final reloaded = await CompanyGlossaryStore(root).loadGlossary();
    expect(reloaded.terms.map((t) => t.id), ['alpha', 'beta', 'gamma']);
  });

  test('un chat illisible laisse le glossaire visible mais verrouillé', () async {
    final store = CompanyGlossaryStore(root);
    await store.saveGlossary(CompanyGlossary(terms: [_term('alpha')]));
    store.chatFile.writeAsStringSync('{');

    final controller = createController();
    addTearDown(controller.dispose);
    await controller.initialize();

    expect(controller.companyGlossary.terms.single.id, 'alpha');
    await expectLater(
      controller.upsertCompanyGlossaryTerm(_term('beta')),
      throwsA(isA<SpecStorageLockedException>()),
    );
  });

  test('chaque catalogue illisible est verrouillé, sans bloquer les autres',
      () async {
    final sep = Platform.pathSeparator;
    const paths = <String>[
      'glossary/glossary.json',
      'glossary_governance/governance.json',
      'dictionary/preferences.json',
      'enterprise_rates/rate_card.json',
      'domains/catalog.json',
      'adrs/records/un.json',
      'run/requests/une.json',
      'build_backlog/catalog.json',
    ];
    for (final path in paths) {
      final file = File('${root.path}$sep${path.replaceAll('/', sep)}');
      file.parent.createSync(recursive: true);
      file.writeAsStringSync('{"data":');
    }
    final controller = createController();
    addTearDown(controller.dispose);
    await SpecWorkspaceStore(
      fallbackRootDirectory: root,
      usePreferences: false,
    ).openWorkspace(root, initializeNonEmpty: true);
    await controller.initialize();

    expect(
      controller.storageLoadFailures.map((f) => f.path),
      unorderedEquals(paths),
    );
    final before = <String, String>{
      for (final p in paths)
        p: File('${root.path}$sep${p.replaceAll('/', sep)}').readAsStringSync(),
    };
    final locked = throwsA(isA<SpecStorageLockedException>());
    await expectLater(
      controller.glossaryGovernanceStore.saveCatalog(
        GlossaryGovernanceCatalog.empty,
      ),
      locked,
    );
    await expectLater(
      controller.modelDictionaryStore.save(
        BusinessObjectModelPreferences.defaults,
      ),
      locked,
    );
    await expectLater(
      controller.enterpriseRateCardStore.save(EnterpriseRateCard.defaults),
      locked,
    );
    await expectLater(
      controller.domainCatalogStore.save(DomainCatalog.empty),
      locked,
    );
    await expectLater(
      controller.adrStore.saveCatalog(AdrCatalog.empty),
      locked,
    );
    await expectLater(
      controller.runCatalogStore.saveCatalog(RunCatalog.empty),
      locked,
    );
    await expectLater(
      controller.buildBacklogStore.saveCatalog(RunCatalog.empty),
      locked,
    );
    for (final entry in before.entries) {
      expect(
        File('${root.path}$sep${entry.key.replaceAll('/', sep)}')
            .readAsStringSync(),
        entry.value,
      );
    }
  });

  test('un catalog.json devenu illisible ne perd pas la liste des backlogs',
      () async {
    final store = RunCatalogStore(root);
    await store.saveCatalog(RunCatalog.empty);
    store.catalogFile.writeAsStringSync('<<<<<<< HEAD\n{}');
    await expectLater(
      store.saveCatalog(RunCatalog.empty),
      throwsA(isA<SpecStorageReadException>()),
    );
    expect(store.catalogFile.readAsStringSync(), '<<<<<<< HEAD\n{}');
  });

  test('un projet illisible est signalé sans interrompre le chargement',
      () async {
    final controller = createController();
    addTearDown(controller.dispose);
    await controller.initialize();
    await controller.createProjectFromIdea(idea: 'Suivi', name: 'Atlas');
    final feature = Directory('${root.path}${Platform.pathSeparator}projects')
        .listSync(recursive: true)
        .whereType<File>()
        .firstWhere((f) => f.path.endsWith('vision.json'));
    feature.writeAsStringSync('{');

    await controller.reloadWorkspace();
    expect(controller.project, isNull);
    expect(controller.storageLoadFailures.single.label, 'Projet');
  });

  test('un project.json illisible est signalé, sans cacher les autres projets',
      () async {
    final controller = createController();
    addTearDown(controller.dispose);
    await controller.initialize();
    await controller.createProjectFromIdea(idea: 'Suivi', name: 'Atlas');
    await controller.createProjectFromIdea(idea: 'Stock', name: 'Borée');
    final manifest = _manifests(root)
        .firstWhere((f) => f.parent.path.contains('atlas'));
    final valid = manifest.readAsStringSync();
    manifest.writeAsStringSync('<<<<<<< HEAD\n$valid');

    await controller.reloadWorkspace();
    expect(controller.recentProjects.map((p) => p.name), ['Borée']);
    final failure = controller.storageLoadFailures.single;
    expect(failure.path, endsWith('/project.json'));
    expect(failure.path, contains('atlas'));
    expect(failure.reason, 'conflit Git non résolu');

    // L'autre projet reste modifiable, et le projet abîmé intact.
    await controller.openProject(controller.recentProjects.single.id);
    await controller.updateProject(
      controller.project!.copyWith(name: 'Borée 2'),
    );
    expect(_manifests(root), hasLength(2));
    expect(manifest.readAsStringSync(), '<<<<<<< HEAD\n$valid');

    manifest.writeAsStringSync(valid);
    await controller.reloadWorkspace();
    expect(controller.storageLoadFailures, isEmpty);
    expect(controller.recentProjects, hasLength(2));
  });

  test('un project.json abîmé en cours de session ne duplique pas le projet',
      () async {
    final controller = createController();
    addTearDown(controller.dispose);
    await controller.initialize();
    await controller.createProjectFromIdea(idea: 'Suivi', name: 'Atlas');
    final manifest = _manifests(root).single;
    final valid = manifest.readAsStringSync();
    manifest.writeAsStringSync('{');

    await expectLater(
      controller.updateProject(controller.project!.copyWith(name: 'Atlas 2')),
      throwsA(isA<SpecStorageReadException>()),
    );
    expect(_manifests(root), hasLength(1));
    expect(manifest.readAsStringSync(), '{');
    expect(controller.storageLoadFailures, hasLength(1));

    manifest.writeAsStringSync(valid);
    await controller.updateProject(
      controller.project!.copyWith(name: 'Atlas 3'),
    );
    expect(controller.storageLoadFailures, isEmpty);
    expect(_manifests(root).single.readAsStringSync(), contains('Atlas 3'));
  });

  testWidgets('le bandeau nomme le fichier et permet de recharger', (
    tester,
  ) async {
    var reloads = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StorageLoadFailureBanner(
            failures: const [
              SpecStorageLoadFailure(
                label: 'Glossaire',
                path: 'glossary/terms/beta.json',
                reason: 'conflit Git non résolu',
              ),
            ],
            onReload: () => reloads++,
          ),
        ),
      ),
    );
    expect(find.textContaining('glossary/terms/beta.json'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('storage-load-failure-reload')));
    expect(reloads, 1);
  });
}
