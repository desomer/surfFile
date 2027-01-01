/// Tests du mini-serveur HTTP local [UxWebPreviewServer] et de la carte
/// « Voir l'application dans votre navigateur » dans [SpecLinksView].
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    HttpOverrides.global = null;
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });
  test(
    'UxWebPreviewServer sert les assets WASM avec COOP/COEP, /api/app/bundle et bloque la traversée de chemin',
    () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'ux_web_preview_server_test_',
      );
      final webDir = Directory('${tempDir.path}${Platform.pathSeparator}web')
        ..createSync(recursive: true);
      File('${webDir.path}${Platform.pathSeparator}index.html')
          .writeAsStringSync('<html><body>SuperDesigner Web</body></html>');
      File('${webDir.path}${Platform.pathSeparator}main.dart.wasm')
          .writeAsBytesSync(<int>[0x00, 0x61, 0x73, 0x6d]);
      File('${tempDir.path}${Platform.pathSeparator}secret.txt')
          .writeAsStringSync('TOP_SECRET');

      final server = UxWebPreviewServer(webBuildDirectory: webDir);
      final client = HttpClient();
      try {
        final uri = await server.startWithBundle(
          bundleJson: <String, Object?>{
            'version': 1,
            'appName': 'App Test',
            'appearance': <String, Object?>{'version': 1},
            'repositories': const <Object?>[],
          },
          projectId: 'proj-1',
          appName: 'App Test',
        );

        expect(uri.host, '127.0.0.1');
        expect(server.isRunning, isTrue);

        // 1. Page racine index.html + headers COOP/COEP pour skwasm
        final indexReq = await client.getUrl(uri);
        final indexRes = await indexReq.close();
        final indexBody = await utf8.decodeStream(indexRes);
        expect(indexRes.statusCode, HttpStatus.ok);
        expect(
          indexRes.headers.value('cross-origin-opener-policy'),
          'same-origin',
        );
        expect(
          indexRes.headers.value('cross-origin-embedder-policy'),
          'require-corp',
        );
        expect(indexBody, contains('SuperDesigner Web'));

        // 2. Fichier WASM avec MIME application/wasm
        final wasmReq = await client.getUrl(uri.resolve('/main.dart.wasm'));
        final wasmRes = await wasmReq.close();
        await wasmRes.drain<void>();
        expect(wasmRes.statusCode, HttpStatus.ok);
        expect(wasmRes.headers.contentType?.mimeType, 'application/wasm');

        // 3. Endpoint /api/app/bundle
        final bundleReq = await client.getUrl(uri.resolve('/api/app/bundle'));
        final bundleRes = await bundleReq.close();
        final bundleBody = jsonDecode(await utf8.decodeStream(bundleRes))
            as Map<String, dynamic>;
        expect(bundleRes.statusCode, HttpStatus.ok);
        expect(bundleBody['appName'], 'App Test');
        expect(bundleBody['appearance'], isA<Map<String, dynamic>>());

        // 4. Repli SPA sur une route GoRouter
        final spaReq = await client.getUrl(uri.resolve('/orders'));
        final spaRes = await spaReq.close();
        final spaBody = await utf8.decodeStream(spaRes);
        expect(spaRes.statusCode, HttpStatus.ok);
        expect(spaBody, contains('SuperDesigner Web'));

        // 5. Protection contre la traversée de chemin
        final traversalReq = await client.getUrl(
          Uri.parse('http://127.0.0.1:${server.activePort}/%2e%2e/secret.txt'),
        );
        final traversalRes = await traversalReq.close();
        await traversalRes.drain<void>();
        expect(traversalRes.statusCode, HttpStatus.notFound);
      } finally {
        client.close(force: true);
        await server.stop();
        server.dispose();
        await tempDir.delete(recursive: true);
      }
    },
  );

  test(
    'UxWebPreviewServer.startForProject provisionne le sandbox et expose apparence + repositories',
    () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'ux_web_preview_project_test_',
      );
      final webDir = Directory('${tempDir.path}${Platform.pathSeparator}web')
        ..createSync(recursive: true);
      File('${webDir.path}${Platform.pathSeparator}index.html')
          .writeAsStringSync('<html></html>');
      File('${webDir.path}${Platform.pathSeparator}main.dart.wasm')
          .writeAsBytesSync(<int>[0x00, 0x61, 0x73, 0x6d]);

      final now = DateTime.now().toUtc();
      final project = SpecForgeProject(
        id: 'oms-preview',
        name: 'OMS Demo',
        initialIdea: 'Suivi des expéditions clients',
        createdAt: now,
        updatedAt: now,
      );

      final server = UxWebPreviewServer(webBuildDirectory: webDir);
      final client = HttpClient();
      try {
        final uri = await server.startForProject(
          workspaceRoot: tempDir,
          project: project,
        );
        final req = await client.getUrl(uri.resolve('/api/app/bundle'));
        final res = await req.close();
        final payload = jsonDecode(await utf8.decodeStream(res))
            as Map<String, dynamic>;
        expect(res.statusCode, HttpStatus.ok);
        expect(payload['appName'], 'OMS Demo — Aperçu Web');
        expect(payload['appearance'], isA<Map<String, dynamic>>());
        expect(payload['repositories'], isA<List<dynamic>>());
      } finally {
        client.close(force: true);
        await server.stop();
        server.dispose();
        await tempDir.delete(recursive: true);
      }
    },
  );

  testWidgets(
    'SpecLinksView affiche la carte navigateur dans Promouvoir vers Design et émet browser_preview',
    (tester) async {
      final now = DateTime.now().toUtc();
      final project = SpecForgeProject(
        id: 'app-oms-main',
        name: 'app-oms-main',
        initialIdea: 'Suivi de livraison',
        createdAt: now,
        updatedAt: now,
      );
      String? tappedId;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DesignLinksView(
              keyPrefix: 'spec',
              sections: SpecLinksView(activeProject: project).buildSections(),
              onLinkTap: (item) => tappedId = item.id,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final promoteHeader = find.byKey(
        const ValueKey('spec-section-header-spec_promote_to_design'),
      );
      final cardFinder = find.byKey(const ValueKey('spec-link-browser_preview'));
      expect(promoteHeader, findsOneWidget);
      expect(cardFinder, findsOneWidget);
      expect(find.text(SpecLinksView.browserPreviewLabel), findsOneWidget);
      expect(
        tester.getTopLeft(cardFinder).dy,
        greaterThan(tester.getTopLeft(promoteHeader).dy),
      );
      await tester.ensureVisible(cardFinder);
      await tester.tap(cardFinder);
      await tester.pump();

      expect(tappedId, 'browser_preview');
    },
  );

  testWidgets(
    'SpecLinksView affiche le bouton Synchro et bascule sans déclencher browser_preview',
    (tester) async {
      final now = DateTime.now().toUtc();
      final project = SpecForgeProject(
        id: 'app-oms-sync',
        name: 'app-oms-sync',
        initialIdea: 'Suivi de livraison',
        createdAt: now,
        updatedAt: now,
      );
      String? tappedId;
      var syncToggledCount = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DesignLinksView(
              keyPrefix: 'spec',
              sections: SpecLinksView(
                activeProject: project,
                onToggleWebPreviewLiveSync: () => syncToggledCount++,
              ).buildSections(),
              onLinkTap: (item) => tappedId = item.id,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final syncBtnFinder = find.byKey(
        const ValueKey('spec-link-browser_preview-sync-btn'),
      );
      expect(syncBtnFinder, findsOneWidget);
      expect(find.text('Synchro'), findsOneWidget);

      await tester.ensureVisible(syncBtnFinder);
      await tester.tap(syncBtnFinder);
      await tester.pump();

      expect(syncToggledCount, 1);
      expect(tappedId, isNull);
    },
  );

  test(
    'UxWebPreviewServer surveille le sandbox SuperDesigner, pousse en SSE et met à jour /api/app/bundle',
    () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'ux_web_preview_live_sync_test_',
      );
      final webDir = Directory('${tempDir.path}${Platform.pathSeparator}web')
        ..createSync(recursive: true);
      File('${webDir.path}${Platform.pathSeparator}index.html')
          .writeAsStringSync('<html></html>');
      File('${webDir.path}${Platform.pathSeparator}main.dart.wasm')
          .writeAsBytesSync(<int>[0x00, 0x61, 0x73, 0x6d]);

      final now = DateTime.now().toUtc();
      final project = SpecForgeProject(
        id: 'oms-live-sync',
        name: 'OMS Live Sync',
        initialIdea: 'Suivi temps réel',
        createdAt: now,
        updatedAt: now,
      );

      final server = UxWebPreviewServer(
        webBuildDirectory: webDir,
        watchDebounceDuration: const Duration(milliseconds: 50),
      );
      final client = HttpClient();
      StreamSubscription<String>? sseSub;
      try {
        final uri = await server.startForProject(
          workspaceRoot: tempDir,
          project: project,
        );
        final initialVersion = server.bundleVersion;
        expect(initialVersion, 1);
        expect(server.isLiveSyncEnabled, isFalse);

        // Ouvre le flux SSE /api/app/events.
        final sseReq = await client.getUrl(uri.resolve('/api/app/events'));
        final sseRes = await sseReq.close();
        expect(sseRes.statusCode, HttpStatus.ok);
        expect(sseRes.headers.contentType?.mimeType, 'text/event-stream');

        final receivedEvents = <Map<String, dynamic>>[];
        final eventArrived = Completer<void>();
        sseSub = utf8.decoder.bind(sseRes).listen((chunk) {
          for (final line in chunk.split('\n')) {
            if (line.startsWith('data: ')) {
              final payload =
                  jsonDecode(line.substring(6)) as Map<String, dynamic>;
              receivedEvents.add(payload);
              if (payload['syncEnabled'] == true &&
                  (payload['version'] as int) > initialVersion &&
                  !eventArrived.isCompleted) {
                eventArrived.complete();
              }
            }
          }
        });

        await Future<void>.delayed(const Duration(milliseconds: 40));
        expect(receivedEvents, isNotEmpty);
        expect(receivedEvents.first['version'], initialVersion);
        expect(receivedEvents.first['syncEnabled'], isFalse);

        // Modifie le fichier appearance.json du sandbox SuperDesigner.
        final sandboxDir = UxSuperDesignerPreviewService.resolveSandboxDirectory(
          workspaceRoot: tempDir,
          project: project,
        );
        final appearanceFile = File(
          '${sandboxDir.path}${Platform.pathSeparator}appearance.json',
        );
        final originalRaw = appearanceFile.readAsStringSync();
        final originalJson = jsonDecode(originalRaw) as Map<String, dynamic>;
        final initialMode = originalJson['mode'];
        final nextMode = initialMode == 'light' ? 'dark' : 'light';

        // Quand la synchro est désactivée, la version ne bouge pas.
        originalJson['mode'] = nextMode;
        appearanceFile.writeAsStringSync(jsonEncode(originalJson));
        await Future<void>.delayed(const Duration(milliseconds: 120));
        expect(server.bundleVersion, initialVersion);

        // L'activation de la synchro détecte immédiatement le changement déjà présent.
        await server.setLiveSyncEnabled(true);
        expect(server.isLiveSyncEnabled, isTrue);
        await eventArrived.future.timeout(const Duration(seconds: 3));
        expect(server.bundleVersion, greaterThan(initialVersion));

        // Une nouvelle écriture disque (simulant SuperDesigner) déclenche automatiquement le watch.
        final versionBeforeWatchEdit = server.bundleVersion;
        final watchTriggered = Completer<void>();
        void listener() {
          if (server.bundleVersion > versionBeforeWatchEdit &&
              !watchTriggered.isCompleted) {
            watchTriggered.complete();
          }
        }

        server.addListener(listener);
        originalJson['mode'] = initialMode ?? 'system';
        appearanceFile.writeAsStringSync(jsonEncode(originalJson));
        await watchTriggered.future.timeout(const Duration(seconds: 4));
        server.removeListener(listener);

        // Vérifie /api/app/version et l'en-tête x-bundle-version sur /api/app/bundle.
        final verReq = await client.getUrl(uri.resolve('/api/app/version'));
        final verRes = await verReq.close();
        final verJson =
            jsonDecode(await utf8.decodeStream(verRes)) as Map<String, dynamic>;
        expect(verJson['version'], server.bundleVersion);
        expect(verJson['syncEnabled'], isTrue);

        final bundleReq = await client.getUrl(uri.resolve('/api/app/bundle'));
        final bundleRes = await bundleReq.close();
        await bundleRes.drain<void>();
        expect(
          bundleRes.headers.value('x-bundle-version'),
          '${server.bundleVersion}',
        );
      } finally {
        await sseSub?.cancel();
        client.close(force: true);
        await server.stop();
        server.dispose();
        await tempDir.delete(recursive: true);
      }
    },
  );
}
