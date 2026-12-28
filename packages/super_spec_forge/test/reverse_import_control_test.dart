/// Tests du contrôle avant import : preuves vérifiées dans le code source et
/// panneau de l'écran d'import Reverse Spec.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

void main() {
  late Directory repo;

  setUp(() {
    repo = Directory.systemTemp.createTempSync('reverse_control_');
    File('${repo.path}/src/order.service.ts')
      ..createSync(recursive: true)
      ..writeAsStringSync(
        [
          "import { X } from 'x';",
          '',
          'export class OrderService {',
          '  submit(id: string) {',
          '    return id;',
          '  }',
          ...List.filled(20, '// remplissage'),
          '  cancelOrder() {}',
          '}',
        ].join('\n'),
      );
  });
  tearDown(() => repo.deleteSync(recursive: true));

  Map<String, Object?> ev(
    String id,
    String path, {
    String symbol = '',
    int start = 0,
    int end = 0,
  }) => {
    'id': id,
    'path': path,
    'symbol': symbol,
    'startLine': start,
    'endLine': end,
  };

  Map<String, String> files(
    List<Map<String, Object?>> evidence, {
    String targetObject = 'obj-order',
  }) => {
    'index.json': jsonEncode({
      'audit': {'repository': 'shop', 'status': 'complete'},
      'domains': [
        {'id': 'dom-shop', 'name': 'Boutique'},
      ],
      'initiatives': [
        {'id': 'init-shop', 'name': 'Vendre'},
      ],
      'boundedContexts': [
        {
          'id': 'bc-order',
          'slug': 'order',
          'name': 'Commandes',
          'domainIds': ['dom-shop'],
          'contextFilePath': 'bounded-contexts/order.json',
          'status': 'complete',
        },
      ],
      'evidence': evidence,
    }),
    'bounded-contexts/order.json': jsonEncode({
      'audit': {'boundedContextId': 'bc-order', 'slug': 'order'},
      'features': [
        {'id': 'feat-order', 'name': 'Commander', 'initiativeId': 'init-shop'},
      ],
      'businessObjects': [
        {
          'id': 'obj-order',
          'name': 'Commande',
          'technicalNames': ['Order'],
          'kind': 'aggregateRoot',
          'attributes': ['id', 'address'],
          'relations': [
            {
              'targetObjectId': 'obj-address',
              'cardinality': '1:1',
              'attribute': 'address',
            },
          ],
        },
        {
          'id': 'obj-address',
          'name': 'Adresse',
          'technicalNames': ['Address'],
          'kind': 'valueObject',
          'attributes': ['street', 'city'],
        },
      ],
      'businessRules': [
        {
          'id': 'rg-1',
          'code': 'RG-ORD-001',
          'title': 'Refuser une commande sans ligne ni adresse',
          'featureIds': ['feat-order'],
          'targetObjectIds': [targetObject],
          'evidenceIds': [for (final e in evidence) e['id']],
        },
      ],
    }),
  };

  Future<ReverseSpecBundle> write(
    List<Map<String, Object?>> evidence, {
    String directory = 'docs/reverse-spec',
    String targetObject = 'obj-order',
  }) {
    for (final entry in files(evidence, targetObject: targetObject).entries) {
      File('${repo.path}/$directory/${entry.key}')
        ..createSync(recursive: true)
        ..writeAsStringSync(entry.value);
    }
    return ReverseSpecBundleLoader.loadFromPath('${repo.path}/$directory');
  }

  const service = 'src/order.service.ts';

  group('Preuves', () {
    test('les preuves exactes sont retrouvées depuis un sous-dossier', () async {
      final report = await ReverseEvidenceVerifier.verifySpec(
        await write([
          ev('a', service, symbol: 'OrderService.submit', start: 4, end: 6),
          ev('b', './src\\order.service.ts', symbol: 'cancelOrder()'),
          ev('c', service, symbol: 'class OrderService', start: 2, end: 8),
          ev('d', service),
          ev('e', 'src'),
        ]),
      );
      expect(report.issues.map((i) => i.message), isEmpty);
      expect(report.verified, 5);
      expect(
        Directory(report.repositoryDirectory).resolveSymbolicLinksSync(),
        repo.resolveSymbolicLinksSync(),
      );
    });

    test('chaque type d’erreur est signalé avec ses utilisateurs', () async {
      final report = await ReverseEvidenceVerifier.verifySpec(
        await write([
          ev('ok', service, symbol: 'submit', start: 4, end: 4),
          ev('file', 'src/ghost.ts'),
          ev('out', '../secret.txt'),
          ev('symbol', service, symbol: 'OrderService.refund'),
          ev('partial', service, symbol: 'cancel'),
          ev('lines', service, start: 400, end: 410),
          ev('moved', service, symbol: 'cancelOrder', start: 3, end: 5),
        ]),
      );
      final byId = {for (final i in report.issues) i.evidence.id: i};
      expect(byId['file']!.problem, ReverseEvidenceProblem.fileMissing);
      expect(byId['out']!.problem, ReverseEvidenceProblem.fileMissing);
      expect(byId['symbol']!.problem, ReverseEvidenceProblem.symbolMissing);
      expect(byId['lines']!.problem, ReverseEvidenceProblem.linesInvalid);
      expect(byId['moved']!.problem, ReverseEvidenceProblem.linesMismatch);
      expect(byId['moved']!.message, contains('ligne 27'));
      expect(byId['file']!.usedBy, ['RG-ORD-001']);
      expect(byId.keys, isNot(contains('ok')));
      expect(report.verified, report.total - report.issues.length);
    });

    test('sans code source, rien n’est accusé à tort', () async {
      final bundle = await write([ev('x', 'ailleurs/a.ts')]);
      final report = await ReverseEvidenceVerifier.verifySpec(bundle);
      expect(report.checked, isFalse);
      expect(report.issues, isEmpty);
      expect(report.note, contains('repositoryDirectory'));
      final forced = await ReverseEvidenceVerifier.verifySpec(
        bundle,
        repositoryDirectory: repo.path,
      );
      expect(forced.issues.single.problem, ReverseEvidenceProblem.fileMissing);
      expect(
        ReverseEvidenceVerifier.verifySpec(
          bundle,
          repositoryDirectory: '${repo.path}/absent',
        ),
        throwsFormatException,
      );
    });

    test('les références Backend sont comprises', () {
      ReverseSpecEvidence? parse(String raw) =>
          ReverseEvidenceVerifier.parseReference(raw);
      final full = parse('src/a.service.ts:12-20 (Order.create)')!;
      expect(full.path, 'src/a.service.ts');
      expect((full.startLine, full.endLine), (12, 20));
      expect(full.symbol, 'Order.create');
      expect(parse('src/a.ts#Foo.bar')!.symbol, 'Foo.bar');
      expect(parse('src/a.ts:42')!.endLine, 42);
      expect(parse('OrderController.create'), isNull);
      expect(parse('https://exemple.fr/a.html'), isNull);
      expect(parse('ev_1'), isNull);
    });
  });

  group('Panneau de contrôle', () {
    Future<void> open(
      WidgetTester tester,
      ReverseSpecBundle bundle, {
      Size size = const Size(1100, 1600),
      Future<String?> Function(String?)? pickDirectory,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ReverseEngineeringView(
              initialBundle: bundle,
              pickDirectory: pickDirectory,
            ),
          ),
        ),
      );
      final next = find.byKey(
        const ValueKey('reverse-engineering-next-to-import'),
      );
      await tester.ensureVisible(next);
      await tester.tap(next);
      await tester.pumpAndSettle();
      final mapping = find.byKey(
        const ValueKey('reverse-engineering-next-to-mapping'),
      );
      await tester.ensureVisible(mapping);
      await tester.tap(mapping);
      await tester.pump();
      // La lecture du code source est une vraie lecture disque.
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      await tester.pumpAndSettle();
    }

    Finder section(String id) => find.byKey(ValueKey('reverse-spec-report-$id'));

    testWidgets('annonce objets, replis et preuves fausses, et les copie', (
      tester,
    ) async {
      final bundle = (await tester.runAsync(
        () => write([ev('a', service), ev('b', 'src/ghost.ts')]),
      ))!;
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await open(tester, bundle);
      expect(find.text('Aucune erreur bloquante'), findsOneWidget);
      expect(find.textContaining('1/2 preuve(s) retrouvée(s)'), findsOneWidget);
      expect(find.text('1 objet(s) métier ajouté(s)'), findsOneWidget);
      expect(find.text('1 objet(s) intégré(s) à leur parent'), findsOneWidget);
      expect(find.text('Importer et initialiser le projet'), findsOneWidget);

      await tester.ensureVisible(section('folded'));
      await tester.tap(section('folded'));
      await tester.pumpAndSettle();
      expect(find.text('Adresse → Commande.address'), findsOneWidget);

      final copy = find.byKey(const ValueKey('reverse-spec-report-copy'));
      await tester.ensureVisible(copy);
      await tester.tap(copy);
      await tester.pumpAndSettle();
      expect(copied, contains('src/ghost.ts'));
      expect(copied, contains('RG-ORD-001'));
      expect(find.text('Rapport copié'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('une erreur bloquante change le bouton d’import', (
      tester,
    ) async {
      final bundle = (await tester.runAsync(
        () => write([ev('a', service)], targetObject: 'obj-inconnu'),
      ))!;
      await open(tester, bundle, size: const Size(800, 900));
      expect(find.textContaining('obj-inconnu'), findsWidgets);
      expect(find.text('Importer malgré 1 erreur(s)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('le dossier du code peut être choisi', (tester) async {
      final bundle = ReverseSpecBundleLoader.loadFromInMemoryFiles(
        files([ev('a', service)]),
      );
      await open(tester, bundle, pickDirectory: (_) async => repo.path);
      expect(find.textContaining('code source introuvable'), findsOneWidget);
      final pick = find.byKey(
        const ValueKey('reverse-spec-report-pick-repository'),
      );
      await tester.ensureVisible(pick);
      await tester.tap(pick);
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(find.textContaining('1/1 preuve(s) retrouvée(s)'), findsOneWidget);
    });
  });
}
