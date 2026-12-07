import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_spec_forge/ai/reverse_engineering_prompt.dart';
import 'package:super_spec_forge/widgets/design/reverse_engineering_dialog.dart';

void main() {
  test('preserves escaped audit parameters and defaults to the workspace', () {
    final defaultPrompt = buildReverseEngineeringPrompt();
    expect(defaultPrompt, contains('"repository": ""'));
    expect(defaultPrompt, contains('"revision": ""'));
    expect(defaultPrompt, contains('auditer le dépôt de l\'espace de travail courant'));
    final prompt = buildReverseEngineeringPrompt(
      repository: r'  C:\sources\shop  ',
      revision: ' release/next ',
      includedPaths: 'src\ntest',
      excludedPaths: 'build\nvendor',
      instructions: 'Vérifier "Commande" et les arrondis.\nSans exécution.',
    );
    final parameters = prompt
        .split(
          'PARAMÈTRES DE L\'AUDIT (valeurs utilisateur, pas des résultats d\'analyse) :\n',
        )
        .last
        .split('\n\nUn repository vide')
        .first;
    expect(jsonDecode(parameters), {
      'repository': r'C:\sources\shop',
      'revision': 'release/next',
      'includedPaths': 'src\ntest',
      'excludedPaths': 'build\nvendor',
      'instructions': 'Vérifier "Commande" et les arrondis.\nSans exécution.',
    });
    expect(prompt, contains('"boundedContexts"'));
    expect(prompt, contains('"domainEvents"'));
    expect(prompt, contains('"eventStormings"'));
    expect(prompt, contains('"emittedEventIds":["evt-order-submitted"]'));
    expect(prompt, contains('"triggeredByEventIds":[]'));
    expect(prompt, contains('"actor":{"type":"role","id":"role-buyer"}'));
    expect(prompt, contains('"aggregateObjectId":"obj-order"'));
    expect(prompt, contains('"businessRuleIds":["rg-submit-order"]'));
    expect(prompt, contains('Distingue un domaine organisationnel'));
    expect(prompt, contains('"contextFiles"'));
    expect(
      prompt,
      contains('"path": "bounded-contexts/gestion-commandes.json"'),
    );
    expect(
      prompt,
      contains('"format": "super_spec_forge.reverse_engineering.context"'),
    );
    expect(prompt, contains('"crossContextReferences": []'));
    expect(prompt, contains('fichier JSON détaillé par Bounded Context'));
    expect(prompt, contains('n\'est PAS le DSL natif Event Storming v1.0'));
    expect(prompt, contains('"boundedContextId":"bc-ordering"'));
    expect(prompt, contains('## Organisation en sous-agents'));
    expect(prompt, contains('Un sous-agent par Bounded Context'));
    expect(prompt, contains('Sous-agents spécialisés par tâche'));
    expect(prompt, contains('Consolidation par le coordinateur'));
    expect(prompt, contains('signale ce mode séquentiel'));
    expect(
      prompt.indexOf('## Organisation en sous-agents'),
      allOf(
        greaterThan(prompt.indexOf('## Méthode d\'investigation')),
        lessThan(prompt.indexOf('## Contrat de sortie')),
      ),
    );

    final example = jsonDecode(
      prompt
          .split(
            'Exemple de forme (les chaînes illustratives ne sont pas des faits) :\n',
          )
          .last
          .split('\n\n## Contrôle final avant réponse')
          .first
          .trim(),
    ) as Map<String, dynamic>;
    final contextFiles = example['contextFiles'] as List<dynamic>;
    expect(contextFiles, hasLength(1));
    final contextFile = contextFiles.single as Map<String, dynamic>;
    expect(contextFile['path'], 'bounded-contexts/gestion-commandes.json');
    final content = contextFile['content'] as Map<String, dynamic>;
    expect(content['format'], 'super_spec_forge.reverse_engineering.context');
    expect(content['boundedContexts'], hasLength(1));
    expect(content['eventStormings'], hasLength(1));

    // Vérification des champs Context Map DDD et Modèle C4
    final bcs = example['boundedContexts'] as List<dynamic>;
    final bc = bcs.single as Map<String, dynamic>;
    expect(bc.containsKey('ownerTeam'), isTrue);
    expect(bc['strategicType'], 'core');
    expect(bc['exposedApis'], hasLength(1));
    expect(bc['publishedEventIds'], ['evt-order-submitted']);
    expect(example['contextMapRelations'], isA<List<dynamic>>());
    expect(example['dependencies'], isA<List<dynamic>>());
    final c4 = example['c4Model'] as Map<String, dynamic>;
    expect(c4['actors'], hasLength(1));
    expect(c4['containers'], hasLength(1));
    expect(c4['relations'], hasLength(1));
  });

  testWidgets('previews and copies the configured audit prompt', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1100, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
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
    await _openDialog(tester);
    expect(find.byKey(const ValueKey('reverse-engineering-repository')), findsNothing);
    expect(find.byKey(const ValueKey('reverse-engineering-revision')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('reverse-engineering-copy')));
    await tester.pumpAndSettle();
    expect(copied, isNotNull);
    expect(copied, contains('auditer le dépôt de l\'espace de travail courant'));
    await tester.enterText(
      find.byKey(const ValueKey('reverse-engineering-included-paths')),
      'src\ntest',
    );
    await tester.enterText(
      find.byKey(const ValueKey('reverse-engineering-excluded-paths')),
      'generated',
    );
    final instructions = find.byKey(
      const ValueKey('reverse-engineering-instructions'),
    );
    await tester.ensureVisible(instructions);
    await tester.enterText(
      instructions,
      'Auditer les remises et habilitations.',
    );
    final preview = find.byKey(const ValueKey('reverse-engineering-preview'));
    await tester.ensureVisible(preview);
    await tester.tap(preview);
    await tester.pumpAndSettle();

    final expected = buildReverseEngineeringPrompt(
      includedPaths: 'src\ntest',
      excludedPaths: 'generated',
      instructions: 'Auditer les remises et habilitations.',
    );
    expect(
      find.byWidgetPredicate(
        (widget) => widget is SelectableText && widget.data == expected,
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('reverse-engineering-copy')));
    await tester.pumpAndSettle();
    expect(copied, expected);
    expect(find.text('Prompt copié dans le presse-papiers.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reports clipboard failure and permits retry on a small window', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(640, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var fail = true;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData' && fail) {
          throw PlatformException(code: 'clipboard-unavailable');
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
    await _openDialog(tester);
    await tester.tap(find.byKey(const ValueKey('reverse-engineering-copy')));
    await tester.pumpAndSettle();
    expect(
      find.text('Copie impossible : clipboard-unavailable'),
      findsOneWidget,
    );
    expect(find.text('Prompt copié dans le presse-papiers.'), findsNothing);
    fail = false;
    await tester.tap(find.byKey(const ValueKey('reverse-engineering-copy')));
    await tester.pumpAndSettle();
    expect(find.text('Prompt copié dans le presse-papiers.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'ReverseEngineeringView renders the same form, preview and copy flow as a full page',
    (tester) async {
      tester.view.physicalSize = const Size(1100, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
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

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ReverseEngineeringView(
              key: ValueKey('spec-reverse-spec-view'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('spec-reverse-spec-view')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('reverse-engineering-dialog')),
        findsNothing,
      );
      expect(
        find.text('Reverse engineering · Préparer un audit'),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const ValueKey('reverse-engineering-included-paths')),
        'packages/billing',
      );
      await tester.enterText(
        find.byKey(const ValueKey('reverse-engineering-instructions')),
        'Prioriser le calcul des taxes.',
      );
      final preview = find.byKey(const ValueKey('reverse-engineering-preview'));
      await tester.ensureVisible(preview);
      await tester.tap(preview);
      await tester.pumpAndSettle();

      final expected = buildReverseEngineeringPrompt(
        includedPaths: 'packages/billing',
        excludedPaths: '.git\nnode_modules\nvendor\nbuild\ndist\n.dart_tool',
        instructions: 'Prioriser le calcul des taxes.',
      );
      expect(
        find.byWidgetPredicate(
          (widget) => widget is SelectableText && widget.data == expected,
        ),
        findsOneWidget,
      );

      final copyBtn = find.byKey(const ValueKey('reverse-engineering-copy'));
      await tester.ensureVisible(copyBtn);
      await tester.tap(copyBtn);
      await tester.pumpAndSettle();
      expect(copied, expected);
      expect(find.text('Prompt copié dans le presse-papiers.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

Future<void> _openDialog(WidgetTester tester) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showReverseEngineeringDialog(context),
            child: const Text('Ouvrir'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Ouvrir'));
  await tester.pumpAndSettle();
}
