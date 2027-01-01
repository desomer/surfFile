/// Les échecs d'enregistrement et de suppression sont retentés puis signalés,
/// et les données locales à la machine ne sont jamais écrasées.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_spec_forge/super_spec_forge.dart';
import 'package:super_spec_forge/widgets/storage_load_failure_banner.dart';

const _busy = FileSystemException(
  'Écriture impossible',
  'x',
  OSError('disque plein', 112),
);

class _FailingProjectStore extends SpecProjectStore {
  _FailingProjectStore(super.rootDirectory);

  bool failing = false;

  @override
  Future<void> saveProject(SpecForgeProject project) async {
    if (failing) throw _busy;
    await super.saveProject(project);
  }
}

class _FailingLinksStore extends LocalCodebaseLinksStore {
  _FailingLinksStore(super.rootDirectory);

  bool failing = false;

  @override
  Future<void> save(LocalCodebaseLinks links) async {
    if (failing) throw _busy;
    await super.save(links);
  }
}

/// Fichier dont les [failures] premières suppressions échouent.
class _BusyFile implements File {
  _BusyFile(this.failures);

  int failures;
  int attempts = 0;

  @override
  Future<FileSystemEntity> delete({bool recursive = false}) async {
    attempts++;
    if (failures-- > 0) throw _busy;
    return this;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late Directory root;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('spec_save_failure_');
  });
  tearDown(() => root.delete(recursive: true));

  File local(String path) {
    final file = File('${root.path}/.local/$path');
    file.parent.createSync(recursive: true);
    return file;
  }

  group('suppression', () {
    test('un fichier tenu un instant est bien supprimé', () async {
      final file = _BusyFile(2);
      await SpecStorageIo.deleteIfExists(file);
      expect(file.attempts, 3);
    });

    test('un échec durable est levé au lieu d’être ignoré', () async {
      await expectLater(
        SpecStorageIo.deleteIfExists(_BusyFile(99)),
        throwsA(isA<FileSystemException>()),
      );
    });

    test('un fichier ou dossier absent ne pose pas de problème', () async {
      await SpecStorageIo.deleteIfExists(File('${root.path}/absent.json'));
      await SpecStorageIo.deleteIfExists(Directory('${root.path}/absent'));
    });
  });

  test('un projet non enregistré est signalé puis retenté', () async {
    final store = _FailingProjectStore(root);
    final controller = SpecForgeController(
      store: store,
      enableAutoSearchIndex: false,
    );
    addTearDown(controller.dispose);
    await controller.createProjectFromIdea(idea: 'Idée', name: 'Avant');

    store.failing = true;
    for (final name in ['Essai', 'Après']) {
      await expectLater(
        controller.updateProject(controller.project!.copyWith(name: name)),
        throwsA(isA<FileSystemException>()),
      );
    }
    expect(controller.storageSaveFailures, ['Projet « Après » : disque plein']);
    await controller.retryFailedSaves();
    expect(controller.storageSaveFailures, hasLength(1));

    store.failing = false;
    await controller.retryFailedSaves();
    expect(controller.storageSaveFailures, isEmpty);
    final saved = await SpecProjectStore(root)
        .loadProject(controller.project!.id);
    expect(saved!.name, 'Après');
  });

  test('un lien local non enregistré est signalé sans interrompre', () async {
    final links = _FailingLinksStore(root)..failing = true;
    final controller = SpecForgeController(
      store: SpecProjectStore(root),
      localCodebaseLinksStore: links,
      enableAutoSearchIndex: false,
    );
    addTearDown(controller.dispose);
    await controller.setServiceCodeDirectory('svc', 'C:/code');
    expect(controller.serviceCodeDirectory('svc'), 'C:/code');
    expect(controller.storageSaveFailures.single, contains('disque plein'));

    links.failing = false;
    await controller.setServiceCodeDirectory('autre', 'C:/autre');
    expect(controller.storageSaveFailures, isEmpty);
    expect((await links.load()).directoryForService('svc'), 'C:/code');
  });

  test('les fichiers locaux illisibles sont signalés et conservés', () async {
    const paths = [
      'codebase_links.json',
      'reverse_import_paths.json',
      'workshop_collab/custom_presets.json',
    ];
    for (final path in paths) {
      local(path).writeAsStringSync('{"tronqué":');
    }
    final controller = SpecForgeController(
      store: SpecProjectStore(root),
      enableAutoSearchIndex: false,
    );
    addTearDown(controller.dispose);
    await controller.initialize();
    expect(
      controller.storageLoadFailures.map((f) => f.path),
      unorderedEquals([for (final path in paths) '.local/$path']),
    );

    await controller.setServiceCodeDirectory('svc', 'C:/code');
    await controller.saveWorkshopCollabCustomPresets(
      WorkshopCollabCustomPresets.empty,
    );
    for (final path in paths) {
      expect(local(path).readAsStringSync(), '{"tronqué":');
    }
    // Le verrou est déjà annoncé : pas de second message.
    expect(controller.storageSaveFailures, isEmpty);
  });

  test('un index de sessions illisible est reconstruit', () async {
    final store = LocalWorkshopCollabStore(root);
    WorkshopCollabSession session(String id) =>
        WorkshopCollabSession.fromJson(<String, Object?>{
          'id': id,
          'scopeKey': 'portee',
          'workshopTitle': 'Atelier $id',
          'createdAt': '2026-01-01T00:00:00Z',
          'updatedAt': '2026-01-01T00:00:00Z',
        });
    await store.saveSession(session('une'));
    await store.saveSession(session('deux'));
    store.indexFile.writeAsStringSync('{"sessions":[');

    await store.saveSession(session('trois'));
    final reloaded = await LocalWorkshopCollabStore(root).loadIndex();
    expect(
      reloaded.map((entry) => entry.id),
      unorderedEquals(['une', 'deux', 'trois']),
    );
  });

  testWidgets('le bandeau permet de réessayer', (tester) async {
    var retries = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StorageSaveFailureBanner(
            failures: const ['Projet « P » : disque plein'],
            onRetry: () => retries++,
          ),
        ),
      ),
    );
    expect(find.textContaining('disque plein'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('storage-save-failure-retry')));
    expect(retries, 1);
  });
}
