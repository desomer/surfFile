import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

void main() {
  group('CodebaseReadToolExecutor — exploration fichiers, sécurité & secrets', () {
    late Directory tempRoot;
    late Directory outsideDir;
    late List<CodebaseSourceRoot> roots;

    setUp(() {
      tempRoot = Directory.systemTemp.createTempSync('ssf_codebase_tools_');
      outsideDir = Directory.systemTemp.createTempSync('ssf_outside_secret_');

      // Fichiers légitimes
      File('${tempRoot.path}${Platform.pathSeparator}pubspec.yaml')
          .writeAsStringSync('name: demo_billing\nversion: 1.0.0\n');
      File('${tempRoot.path}${Platform.pathSeparator}README.md')
          .writeAsStringSync('# Demo Billing Service\n');
      Directory(
        '${tempRoot.path}${Platform.pathSeparator}lib${Platform.pathSeparator}services',
      ).createSync(recursive: true);
      File(
        '${tempRoot.path}${Platform.pathSeparator}lib${Platform.pathSeparator}services${Platform.pathSeparator}invoice_calculator.dart',
      ).writeAsStringSync('''
class InvoiceCalculator {
  double computeVat(double netAmount, {double rate = 0.20}) {
    if (netAmount < 0) {
      throw ArgumentError('Montant negatif interdit');
    }
    return netAmount * rate;
  }

  String formatCurrency(double value, String currency) => '\$value \$currency';
}
''');
      // Fichier légitime contenant "secret" dans un nom de code source Dart
      File(
        '${tempRoot.path}${Platform.pathSeparator}lib${Platform.pathSeparator}services${Platform.pathSeparator}secret_cipher.dart',
      ).writeAsStringSync('class SecretCipher {}\n');

      // Fichier exemple .env.example autorisé
      File('${tempRoot.path}${Platform.pathSeparator}.env.example')
          .writeAsStringSync('API_URL=https://example.com\n');

      // Fichiers secrets devant être bloqués partout
      File('${tempRoot.path}${Platform.pathSeparator}.env')
          .writeAsStringSync('STRIPE_SECRET=sk_live_super_secret_token\n');
      File('${tempRoot.path}${Platform.pathSeparator}.env.production')
          .writeAsStringSync('DB_PASSWORD=top_secret_prod\n');
      File('${tempRoot.path}${Platform.pathSeparator}private.key')
          .writeAsStringSync('-----BEGIN PRIVATE KEY-----\n');
      File('${tempRoot.path}${Platform.pathSeparator}aws_credentials.json')
          .writeAsStringSync('{"secretAccessKey":"leaked"}\n');

      // Dossier ignoré (node_modules / build)
      Directory(
        '${tempRoot.path}${Platform.pathSeparator}node_modules${Platform.pathSeparator}pkg',
      ).createSync(recursive: true);
      File(
        '${tempRoot.path}${Platform.pathSeparator}node_modules${Platform.pathSeparator}pkg${Platform.pathSeparator}index.js',
      ).writeAsStringSync('const computeVat = () => 0;\n');

      // Fichier binaire avec octet nul
      File('${tempRoot.path}${Platform.pathSeparator}logo.bin')
          .writeAsBytesSync(<int>[0x89, 0x50, 0x4E, 0x47, 0x00, 0x01, 0x02]);

      // Fichier hors sandbox
      File('${outsideDir.path}${Platform.pathSeparator}outside.txt')
          .writeAsStringSync('OUTSIDE_SANDBOX_DATA\n');

      roots = LocalCodebaseLinksStore.fromRawPaths(<String>[tempRoot.path]);
    });

    tearDown(() {
      if (tempRoot.existsSync()) tempRoot.deleteSync(recursive: true);
      if (outsideDir.existsSync()) outsideDir.deleteSync(recursive: true);
    });

    test('get_codebase_overview détecte la stack et masque secrets et node_modules', () async {
      final res = await CodebaseReadToolExecutor.executeGetOverview(
        call: VibeToolCall(
          id: 'c1',
          name: 'get_codebase_overview',
          arguments: const <String, Object?>{},
        ),
        roots: roots,
      );

      expect(res.isError, isFalse);
      final rootList = res.data['roots'] as List;
      expect(rootList, hasLength(1));
      final first = rootList.first as Map;
      expect(first['detectedStacks'], contains('Dart / Flutter'));
      expect(first['keyRootFiles'], containsAll(<String>['pubspec.yaml', 'README.md']));
      final tree = (first['tree'] as List).cast<String>();
      expect(tree, contains('lib/'));
      expect(tree, contains('.env.example'));
      expect(tree, isNot(contains('.env')));
      expect(tree, isNot(contains('private.key')));
      expect(tree, isNot(contains('aws_credentials.json')));
      expect(tree, isNot(contains('node_modules/')));
    });

    test('find_files filtre par glob et exclut les secrets et dossiers build', () async {
      final res = await CodebaseReadToolExecutor.executeFindFiles(
        call: VibeToolCall(
          id: 'c2',
          name: 'find_files',
          arguments: const <String, Object?>{'pattern': '**/*.dart'},
        ),
        roots: roots,
      );

      expect(res.isError, isFalse);
      final files = (res.data['files'] as List)
          .map((e) => (e as Map)['path'] as String)
          .toList();
      expect(
        files,
        containsAll(<String>[
          'lib/services/invoice_calculator.dart',
          'lib/services/secret_cipher.dart',
        ]),
      );

      final allRes = await CodebaseReadToolExecutor.executeFindFiles(
        call: VibeToolCall(
          id: 'c3',
          name: 'find_files',
          arguments: const <String, Object?>{},
        ),
        roots: roots,
      );
      final allPaths = (allRes.data['files'] as List)
          .map((e) => (e as Map)['path'] as String)
          .toList();
      expect(allPaths, isNot(contains('.env')));
      expect(allPaths, isNot(contains('.env.production')));
      expect(allPaths, isNot(contains('private.key')));
      expect(allPaths, isNot(contains('aws_credentials.json')));
      expect(allPaths.any((p) => p.contains('node_modules')), isFalse);
    });

    test('search_code trouve les occurrences texte/regex sans jamais exposer les secrets', () async {
      final res = await CodebaseReadToolExecutor.executeSearchCode(
        call: VibeToolCall(
          id: 'c4',
          name: 'search_code',
          arguments: const <String, Object?>{
            'query': 'computeVat',
            'contextLines': 1,
          },
        ),
        roots: roots,
      );

      expect(res.isError, isFalse);
      final matches = (res.data['matches'] as List).cast<Map>();
      expect(matches, hasLength(1));
      expect(matches.first['path'], 'lib/services/invoice_calculator.dart');
      expect(matches.first['line'], 2);
      expect(matches.first['after'], isA<List>());

      // Vérifie que la recherche sur une valeur présente uniquement dans .env renvoie 0 résultat
      final secretSearch = await CodebaseReadToolExecutor.executeSearchCode(
        call: VibeToolCall(
          id: 'c5',
          name: 'search_code',
          arguments: const <String, Object?>{'query': 'sk_live_super_secret_token'},
        ),
        roots: roots,
      );
      expect(secretSearch.isError, isFalse);
      expect(secretSearch.data['returnedCount'], 0);
    });

    test('read_file_lines lit une plage numérotée, refuse secrets, binaires et traversées ../', () async {
      final okRes = await CodebaseReadToolExecutor.executeReadFileLines(
        call: VibeToolCall(
          id: 'c6',
          name: 'read_file_lines',
          arguments: const <String, Object?>{
            'path': 'lib/services/invoice_calculator.dart',
            'startLine': 2,
            'endLine': 5,
          },
        ),
        roots: roots,
      );
      expect(okRes.isError, isFalse);
      expect(okRes.data['startLine'], 2);
      expect(okRes.data['endLine'], 5);
      expect(okRes.data['hasMore'], isTrue);
      expect(okRes.data['content'], contains('2:   double computeVat'));

      // Secret bloqué
      final envRes = await CodebaseReadToolExecutor.executeReadFileLines(
        call: VibeToolCall(
          id: 'c7',
          name: 'read_file_lines',
          arguments: const <String, Object?>{'path': '.env'},
        ),
        roots: roots,
      );
      expect(envRes.isError, isTrue);

      // Binaire bloqué
      final binRes = await CodebaseReadToolExecutor.executeReadFileLines(
        call: VibeToolCall(
          id: 'c8',
          name: 'read_file_lines',
          arguments: const <String, Object?>{'path': 'logo.bin'},
        ),
        roots: roots,
      );
      expect(binRes.isError, isTrue);

      // Traversée ../ bloquée
      final traversalRes = await CodebaseReadToolExecutor.executeReadFileLines(
        call: VibeToolCall(
          id: 'c9',
          name: 'read_file_lines',
          arguments: const <String, Object?>{'path': '../outside.txt'},
        ),
        roots: roots,
      );
      expect(traversalRes.isError, isTrue);

      // Chemin absolu bloqué
      final absRes = await CodebaseReadToolExecutor.executeReadFileLines(
        call: VibeToolCall(
          id: 'c10',
          name: 'read_file_lines',
          arguments: <String, Object?>{
            'path': '${outsideDir.path}${Platform.pathSeparator}outside.txt',
          },
        ),
        roots: roots,
      );
      expect(absRes.isError, isTrue);
    });

    test('get_file_outline extrait classes et méthodes avec numéros de ligne', () async {
      final res = await CodebaseReadToolExecutor.executeGetFileOutline(
        call: VibeToolCall(
          id: 'c11',
          name: 'get_file_outline',
          arguments: const <String, Object?>{
            'path': 'lib/services/invoice_calculator.dart',
          },
        ),
        roots: roots,
      );
      expect(res.isError, isFalse);
      final symbols = (res.data['symbols'] as List).cast<Map>();
      expect(
        symbols.any(
          (s) => s['symbol'] == 'class InvoiceCalculator' && s['line'] == 1,
        ),
        isTrue,
      );
      expect(
        symbols.any((s) => s['symbol'] == 'computeVat' && s['line'] == 2),
        isTrue,
      );
    });
  });

  group('CodebaseReadToolExecutor — outils Git lecture seule', () {
    late Directory gitDir;
    late List<CodebaseSourceRoot> roots;

    setUp(() async {
      gitDir = Directory.systemTemp.createTempSync('ssf_git_tools_');
      Future<void> git(List<String> args) async {
        final res = await Process.run('git', args, workingDirectory: gitDir.path);
        if (res.exitCode != 0) {
          fail('git ${args.join(' ')} failed: ${res.stderr}');
        }
      }

      await git(['init']);
      await git(['config', 'user.email', 'test@example.com']);
      await git(['config', 'user.name', 'Test User']);
      File('${gitDir.path}${Platform.pathSeparator}app.dart')
          .writeAsStringSync('void main() { print("v1"); }\n');
      await git(['add', 'app.dart']);
      await git(['commit', '-m', 'Initial commit']);

      File('${gitDir.path}${Platform.pathSeparator}app.dart')
          .writeAsStringSync('void main() { print("v2"); }\n');
      roots = LocalCodebaseLinksStore.fromRawPaths(<String>[gitDir.path]);
    });

    tearDown(() {
      if (gitDir.existsSync()) gitDir.deleteSync(recursive: true);
    });

    test('get_git_log et get_git_diff lisent historique et diff local et rejettent les refs malveillantes', () async {
      expect(roots.single.isGitRepo, isTrue);

      final logRes = await CodebaseReadToolExecutor.executeGetGitLog(
        call: VibeToolCall(
          id: 'g1',
          name: 'get_git_log',
          arguments: const <String, Object?>{'limit': 5},
        ),
        roots: roots,
      );
      expect(logRes.isError, isFalse);
      final commits = (logRes.data['commits'] as List).cast<Map>();
      expect(commits, hasLength(1));
      expect(commits.first['subject'], 'Initial commit');

      final diffRes = await CodebaseReadToolExecutor.executeGetGitDiff(
        call: VibeToolCall(
          id: 'g2',
          name: 'get_git_diff',
          arguments: const <String, Object?>{},
        ),
        roots: roots,
      );
      expect(diffRes.isError, isFalse);
      expect(diffRes.data['diff'], contains('print("v2")'));

      // Rejet anti-injection d'option Git
      final badRef = await CodebaseReadToolExecutor.executeGetGitDiff(
        call: VibeToolCall(
          id: 'g3',
          name: 'get_git_diff',
          arguments: const <String, Object?>{'commitSha': '--output=/tmp/pwn'},
        ),
        roots: roots,
      );
      expect(badRef.isError, isTrue);
    });
  });

  group('LocalCodebaseLinksStore — persistance .local/ & résolution dédupliquée', () {
    late Directory wsDir;
    late Directory repoA;
    late Directory repoB;

    setUp(() {
      wsDir = Directory.systemTemp.createTempSync('ssf_ws_links_');
      repoA = Directory.systemTemp.createTempSync('ssf_repo_a_');
      repoB = Directory.systemTemp.createTempSync('ssf_repo_b_');
    });

    tearDown(() {
      if (wsDir.existsSync()) wsDir.deleteSync(recursive: true);
      if (repoA.existsSync()) repoA.deleteSync(recursive: true);
      if (repoB.existsSync()) repoB.deleteSync(recursive: true);
    });

    test('persiste dans .local/codebase_links.json et fusionne service + ticket sans doublons', () async {
      final store = LocalCodebaseLinksStore(wsDir);
      final saved = LocalCodebaseLinks.empty
          .withServiceDirectory('svc_billing', repoA.path)
          .withRequestDirectories('req_1', <String>[repoA.path, repoB.path]);
      await store.save(saved);

      expect(store.linksFile.existsSync(), isTrue);
      expect(store.linksFile.path, contains('.local'));

      final reloaded = await store.load();
      expect(reloaded, saved);

      final catalog = DomainCatalog(
        domains: const <FunctionalDomain>[
          FunctionalDomain(
            id: 'dom_1',
            name: 'Facturation',
            domainCode: 'billing',
          ),
        ],
        microservices: const <Microservice>[
          Microservice(
            id: 'svc_billing',
            domainId: 'dom_1',
            serviceCode: 'billing-api',
            name: 'Billing API',
          ),
        ],
      );
      final req = RunRequest(
        id: 'req_1',
        code: 'REQ-001',
        title: 'Correction TVA',
        scope: RunTaskScope(
          level: RunTaskScopeLevel.service,
          serviceIds: const <String>['svc_billing'],
        ),
      );

      final roots = LocalCodebaseLinksStore.resolveRootsForRequest(
        request: req,
        links: reloaded,
        domainCatalog: catalog,
      );
      // repoA dédupliqué (provient du service), repoB ajouté depuis le ticket
      expect(roots, hasLength(2));
      expect(roots[0].isFromServiceMapping, isTrue);
      expect(roots[0].serviceId, 'svc_billing');
      expect(roots[0].existsOnDisk, isTrue);
      expect(roots[1].isFromServiceMapping, isFalse);
      expect(roots[1].path, repoB.path);
    });
  });
}
