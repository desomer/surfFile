import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_spec_forge/ai/reverse_engineering_prompt.dart';
import 'package:super_spec_forge/models/business_rule_spec.dart';
import 'package:super_spec_forge/models/company_glossary.dart';
import 'package:super_spec_forge/models/domain_catalog.dart';
import 'package:super_spec_forge/models/spec_forge_project.dart';
import 'package:super_spec_forge/models/spec_initiative.dart';
import 'package:super_spec_forge/models/spec_lexicon.dart';
import 'package:super_spec_forge/widgets/design/reverse_engineering_dialog.dart';

Map<String, dynamic> _extractJsonExample(String prompt, String name) {
  final startMarker = '<!-- EXAMPLE:$name -->\n';
  final endMarker = '\n<!-- END_EXAMPLE:$name -->';
  final start = prompt.indexOf(startMarker);
  expect(start, isNot(-1), reason: 'Marqueur de début manquant pour $name');
  final end = prompt.indexOf(endMarker, start + startMarker.length);
  expect(end, isNot(-1), reason: 'Marqueur de fin manquant pour $name');
  final raw = prompt.substring(start + startMarker.length, end).trim();
  return jsonDecode(raw) as Map<String, dynamic>;
}

void main() {
  test('normalizes outputDirectory paths cleanly', () {
    expect(
      normalizeReverseEngineeringOutputDirectory(''),
      defaultReverseEngineeringOutputDirectory,
    );
    expect(
      normalizeReverseEngineeringOutputDirectory(r'  .\docs\reverse-spec\  '),
      'docs/reverse-spec',
    );
    expect(
      normalizeReverseEngineeringOutputDirectory('/custom/out///'),
      'custom/out',
    );
  });

  test(
    'preserves escaped audit parameters, multi-file contracts and BDD rules',
    () {
      final defaultPrompt = buildReverseEngineeringPrompt();
      expect(defaultPrompt, contains('"repository": ""'));
      expect(defaultPrompt, contains('"revision": ""'));
      expect(defaultPrompt, contains('"outputDirectory": "reverse-spec"'));
      expect(
        defaultPrompt,
        contains('auditer le dépôt de l\'espace de travail courant'),
      );

      final prompt = buildReverseEngineeringPrompt(
        repository: r'  C:\sources\shop  ',
        revision: ' release/next ',
        outputDirectory: r'docs\audit-spec/',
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
        'outputDirectory': 'docs/audit-spec',
        'includedPaths': 'src\ntest',
        'excludedPaths': 'build\nvendor',
        'instructions': 'Vérifier "Commande" et les arrondis.\nSans exécution.',
      });

      // Vérification de la stratégie multi-fichiers, séparation ArchiMate et garde-fous
      expect(prompt, contains('docs/audit-spec/index.json'));
      expect(prompt, contains('applicationFunctions'));
      expect(prompt, contains('realizedCapabilityIds'));
      expect(prompt, contains('parentCapabilityId'));
      final indexExample = _extractJsonExample(prompt, 'index.json');
      final indexCaps = indexExample['capabilities'] as List<dynamic>;
      expect(indexCaps, hasLength(2));
      expect((indexCaps[1] as Map<String, dynamic>)['parentCapabilityId'], 'cap-ordering');
      final ctxExample = _extractJsonExample(prompt, 'bounded-context.json');
      expect(ctxExample['applicationFunctions'], isA<List<dynamic>>());
      expect(ctxExample.containsKey('capabilities'), isFalse);
      expect(
        prompt,
        contains('docs/audit-spec/bounded-contexts/<slug-bc>.json'),
      );
      expect(prompt, contains('docs/audit-spec/bdd/glossary.json'));
      expect(prompt, contains('docs/audit-spec/bdd/step-catalog.json'));
      expect(prompt, contains('docs/audit-spec/bdd/<slug-bc>.bdd.json'));
      expect(prompt, contains('Lecture seule sur le code source'));
      expect(prompt, contains('Seule écriture autorisée'));
      expect(prompt, contains('Distingue un domaine organisationnel'));
      expect(prompt, contains('n\'est PAS le DSL natif Event Storming v1.0'));
      expect(prompt, contains('Règles de typage strictes & clés interdites'));
      expect(prompt, contains('INTERDICTION absolue'));
      expect(prompt, contains('Clés interdites'));

      // Vérification des règles de granularité Initiatives / Features
      expect(prompt, contains('2 à 6 initiatives'));
      expect(prompt, contains('2 à 6 features par'));
      expect(prompt, contains('INTERDICTION du mapping 1:1'));
      expect(prompt, contains('Seuil de consistance minimale'));

      // Vérification de l'approche BDD (spec-practice)
      expect(prompt, contains('Approche BDD vérifiable'));
      expect(prompt, contains('Une exigence, un comportement'));
      expect(prompt, contains('Le comportement, jamais l\'apparence'));
      expect(prompt, contains('Zéro mention d\'UI'));
      expect(prompt, contains('Un fait, un geste ou un résultat par étape'));
      expect(prompt, contains('Données explicites et indépendance'));
      expect(prompt, contains('Réutiliser le catalogue d\'étapes'));
      expect(prompt, contains('Mêmes données, même place dans la phrase'));
      expect(prompt, contains('Pas de renommage silencieux'));
      expect(prompt, contains('Couverture des états, erreurs et règles micro'));
      expect(prompt, contains('reverse-design-backend/'));
      expect(prompt, contains('dossier temporaire hors'));
      expect(prompt, contains('Format strict de `attributes`'));
      expect(prompt, contains('RG-M-NNN'));
      expect(prompt, contains('RG-<CONTEXTE>-NNN'));
      expect(prompt, contains('actor-'));
      expect(prompt, contains('bdd-cap-'));
      expect(prompt, contains('xref-'));
      expect(prompt, contains('`"inspected"`, `"partial"`, `"notInspected"`'));
      expect(prompt, contains('Vérificateur (relecture indépendante face au code)'));

      // Vérification de l'organisation en sous-agents
      expect(prompt, contains('## Organisation en sous-agents'));
      expect(prompt, contains('Un sous-agent par Bounded Context'));
      expect(prompt, contains('Sous-agents spécialisés par tâche'));
      expect(prompt, contains('Glossaire & BDD'));
      expect(prompt, contains('Vérificateur'));
      expect(prompt, contains('Consolidation par le coordinateur'));
      expect(prompt, contains('signale ce mode séquentiel'));
      expect(
        prompt.indexOf('## Organisation en sous-agents'),
        allOf(
          greaterThan(prompt.indexOf('## Méthode d\'investigation')),
          lessThan(prompt.indexOf('## Contrat de sortie')),
        ),
      );

      // 1. Validation de l'exemple index.json
      final indexJson = _extractJsonExample(prompt, 'index.json');
      expect(indexJson['format'], 'super_spec_forge.reverse_engineering.index');
      expect(indexJson['schemaVersion'], 2);
      expect(indexJson.containsKey('businessObjects'), isFalse);
      expect(indexJson.containsKey('eventStormings'), isFalse);
      expect(indexJson.containsKey('contextFiles'), isFalse);

      final manifest = indexJson['manifest'] as Map<String, dynamic>;
      expect(manifest['indexFile'], 'index.json');
      final manifestBcs = manifest['boundedContextFiles'] as List<dynamic>;
      expect(manifestBcs, hasLength(1));
      final manifestBc = manifestBcs.single as Map<String, dynamic>;
      expect(manifestBc['boundedContextId'], 'bc-ordering');
      expect(manifestBc['path'], 'bounded-contexts/gestion-commandes.json');
      expect(manifestBc['bddPath'], 'bdd/gestion-commandes.bdd.json');
      final stats = manifestBc['stats'] as Map<String, dynamic>;
      expect(stats['requirements'], 2);
      expect(stats['scenarios'], 2);

      final manifestBdd = manifest['bddFiles'] as Map<String, dynamic>;
      expect(manifestBdd['glossaryPath'], 'bdd/glossary.json');
      expect(manifestBdd['stepCatalogPath'], 'bdd/step-catalog.json');
      expect(manifestBdd['contextFiles'], hasLength(1));
      expect(
        ((manifestBdd['contextFiles'] as List<dynamic>).single
            as Map<String, dynamic>)['requirementsCount'],
        2,
      );
      final indexSystems = indexJson['systems'] as List<dynamic>;
      expect((indexSystems.single as Map<String, dynamic>)['code'], 'api-orders');
      final indexMacroRules = indexJson['macroBusinessRules'] as List<dynamic>;
      expect((indexMacroRules.single as Map<String, dynamic>)['code'], 'RG-M-001');

      final bcs = indexJson['boundedContexts'] as List<dynamic>;
      final bc = bcs.single as Map<String, dynamic>;
      expect(bc.containsKey('ownerTeam'), isTrue);
      expect(bc['strategicType'], 'core');
      expect(bc['exposedApis'], hasLength(1));
      expect(bc['publishedEventIds'], ['evt-order-submitted']);
      expect(bc['contextFilePath'], 'bounded-contexts/gestion-commandes.json');
      expect(bc['bddFilePath'], 'bdd/gestion-commandes.bdd.json');
      expect(indexJson['contextMapRelations'], isA<List<dynamic>>());
      expect(indexJson['dependencies'], isA<List<dynamic>>());
      expect(indexJson['macroBusinessRules'], hasLength(1));
      expect(indexJson['crossContextFlows'], isA<List<dynamic>>());
      final c4 = indexJson['c4Model'] as Map<String, dynamic>;
      expect(c4['actors'], hasLength(1));
      expect(c4['containers'], hasLength(1));
      expect(c4['relations'], hasLength(1));

      // 2. Validation de l'exemple bounded-context.json
      final contextJson = _extractJsonExample(prompt, 'bounded-context.json');
      expect(
        contextJson['format'],
        'super_spec_forge.reverse_engineering.context',
      );
      expect(contextJson['schemaVersion'], 2);
      final contextAudit = contextJson['audit'] as Map<String, dynamic>;
      expect(contextAudit['boundedContextId'], 'bc-ordering');
      expect(contextAudit['indexPath'], '../index.json');
      expect(contextAudit['bddPath'], '../bdd/gestion-commandes.bdd.json');
      expect(contextJson['boundedContexts'], hasLength(1));
      expect(contextJson['eventStormings'], hasLength(1));
      expect(contextJson['crossContextReferences'], isEmpty);
      final bcRuleIds = (contextJson['businessRules'] as List<dynamic>)
          .map((e) => (e as Map<String, dynamic>)['id'] as String)
          .toSet();
      final bcFeatureIds = (contextJson['features'] as List<dynamic>)
          .map((e) => (e as Map<String, dynamic>)['id'] as String)
          .toSet();
      expect(bcFeatureIds, {'feat-order-lifecycle'});

      // 3. Validation de l'exemple bdd/glossary.json
      final glossaryJson = _extractJsonExample(prompt, 'bdd-glossary.json');
      expect(
        glossaryJson['format'],
        'super_spec_forge.reverse_engineering.bdd_glossary',
      );
      expect(glossaryJson['schemaVersion'], 1);
      expect(glossaryJson['language'], 'fr');
      final terms = glossaryJson['terms'] as List<dynamic>;
      expect(terms, hasLength(3));
      final termKindById = <String, String>{};
      var sawAction = false;
      for (final rawTerm in terms) {
        final term = rawTerm as Map<String, dynamic>;
        final kind = term['kind'] as String;
        if (kind == 'action') {
          sawAction = true;
        } else {
          expect(
            sawAction,
            isFalse,
            reason: 'Les concepts doivent précéder les actions dans le glossaire',
          );
        }
        expect((term['term'] as String).isNotEmpty, isTrue);
        expect((term['codeTerm'] as String).isNotEmpty, isTrue);
        termKindById[term['id'] as String] = kind;
      }

      // 4. Validation de l'exemple bdd/step-catalog.json
      final stepCatalogJson = _extractJsonExample(
        prompt,
        'bdd-step-catalog.json',
      );
      expect(
        stepCatalogJson['format'],
        'super_spec_forge.reverse_engineering.bdd_step_catalog',
      );
      expect(stepCatalogJson['schemaVersion'], 1);
      final catalogSteps = stepCatalogJson['steps'] as List<dynamic>;
      expect(catalogSteps, hasLength(4));
      final catalogStepIds = <String>{};
      for (final rawStep in catalogSteps) {
        final step = rawStep as Map<String, dynamic>;
        final id = step['id'] as String;
        catalogStepIds.add(id);
        final glossaryRefs = (step['glossaryTermIds'] as List<dynamic>)
            .cast<String>();
        for (final ref in glossaryRefs) {
          expect(termKindById.containsKey(ref), isTrue);
        }
        if (step['keyword'] == 'WHEN') {
          expect(
            glossaryRefs.any((ref) => termKindById[ref] == 'action'),
            isTrue,
            reason: 'Une étape WHEN doit référencer une action du glossaire',
          );
        }
      }

      // 5. Validation de l'exemple bdd/<slug-bc>.bdd.json et cohérence croisée
      final bddJson = _extractJsonExample(prompt, 'bdd-context.json');
      expect(bddJson['format'], 'super_spec_forge.reverse_engineering.bdd');
      expect(bddJson['schemaVersion'], 1);
      final bddAudit = bddJson['audit'] as Map<String, dynamic>;
      expect(bddAudit['boundedContextId'], 'bc-ordering');
      expect(bddAudit['contextPath'], '../bounded-contexts/gestion-commandes.json');
      expect(bddAudit['glossaryPath'], 'glossary.json');
      expect(bddAudit['stepCatalogPath'], 'step-catalog.json');

      final capabilities = bddJson['capabilities'] as List<dynamic>;
      expect(capabilities, hasLength(1));
      final cap = capabilities.single as Map<String, dynamic>;
      expect(cap['capabilityId'], 'cap-ordering');
      final requirements = cap['requirements'] as List<dynamic>;
      expect(requirements, hasLength(2));
      final allScenarioCategories = <String>{};
      var totalScenarios = 0;
      for (final rawReq in requirements) {
        final req = rawReq as Map<String, dynamic>;
        expect(req['statement'] as String, contains('DOIT'));
        for (final ruleId in (req['businessRuleIds'] as List<dynamic>)) {
          expect(bcRuleIds.contains(ruleId), isTrue);
        }
        for (final featureId in (req['featureIds'] as List<dynamic>)) {
          expect(bcFeatureIds.contains(featureId), isTrue);
        }
        final scenarios = req['scenarios'] as List<dynamic>;
        expect(scenarios, hasLength(1));
        totalScenarios += scenarios.length;
        for (final rawScenario in scenarios) {
          final scenario = rawScenario as Map<String, dynamic>;
          allScenarioCategories.add(scenario['category'] as String);
          final steps = scenario['steps'] as List<dynamic>;
          expect(steps, isNotEmpty);
          for (final rawStep in steps) {
            final step = rawStep as Map<String, dynamic>;
            expect(catalogStepIds.contains(step['stepCatalogId']), isTrue);
          }
        }
      }
      expect(totalScenarios, 2);
      expect(allScenarioCategories, {'nominal', 'refusal'});
    },
  );

  testWidgets('previews, validates output directory and copies configured prompt', (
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
    // Basculer vers le mode manuel (Prompt & JSON) pour tester le formulaire complet
    await tester.tap(
      find.byKey(const ValueKey('reverse-engineering-mode-manual')),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('reverse-engineering-repository')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('reverse-engineering-revision')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('reverse-engineering-output-tree')),
      findsOneWidget,
    );

    // Copie par défaut
    await tester.tap(find.byKey(const ValueKey('reverse-engineering-copy')));
    await tester.pumpAndSettle();
    expect(copied, isNotNull);
    expect(copied, contains('"outputDirectory": "reverse-spec"'));
    expect(copied, contains('auditer le dépôt de l\'espace de travail courant'));

    // Validation contre la remontée de dossier (..)
    copied = null;
    await tester.enterText(
      find.byKey(const ValueKey('reverse-engineering-output-directory')),
      '../outside',
    );
    await tester.tap(find.byKey(const ValueKey('reverse-engineering-copy')));
    await tester.pumpAndSettle();
    expect(copied, isNull);
    expect(
      find.text('Le dossier de sortie ne doit pas remonter hors du dépôt (..).'),
      findsOneWidget,
    );

    // Saisie d'un dossier de sortie valide + autres champs
    await tester.enterText(
      find.byKey(const ValueKey('reverse-engineering-output-directory')),
      'docs/reverse-spec',
    );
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
      outputDirectory: 'docs/reverse-spec',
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
    await tester.tap(
      find.byKey(const ValueKey('reverse-engineering-mode-manual')),
    );
    await tester.pumpAndSettle();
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
      // Ouverture par défaut en mode MCP, puis bascule vers le mode manuel
      expect(
        find.text('Reverse spec · Pilotage MCP'),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey('reverse-engineering-mode-manual')),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Reverse engineering · Préparer un audit'),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const ValueKey('reverse-engineering-output-directory')),
        'audit/billing-spec',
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
        outputDirectory: 'audit/billing-spec',
        includedPaths: 'packages/billing',
        excludedPaths:
            '.git\nnode_modules\nvendor\nbuild\ndist\n.dart_tool\nreverse-design-backend',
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

  test(
    'injects existing SI catalog and company glossary context for multi-repo audits',
    () {
      final prompt = buildReverseEngineeringPrompt(
        existingDomains: const <String>['order-management (Gestion Commandes)'],
        existingCapabilities: const <String>['cap-orders (Gestion des commandes, core)'],
        existingBoundedContexts: const <String>['ordering (Commandes)'],
        existingSystems: const <String>['orders-api (Orders API, microservice)'],
        companyGlossaryTerms: const <String>['Commande — Engagement ferme d’un client'],
      );
      expect(prompt, contains('existingDomains'));
      expect(prompt, contains('order-management (Gestion Commandes)'));
      expect(prompt, contains('existingCapabilities'));
      expect(prompt, contains('existingBoundedContexts'));
      expect(prompt, contains('existingSystems'));
      expect(prompt, contains('companyGlossaryTerms'));
      expect(prompt, contains('Réutilisation prioritaire'));
      expect(prompt, contains('vrais noms techniques anglais'));
      expect(prompt, contains('Vente / Commande (Sale)'));
      expect(prompt, contains('6 à 20 mots'));
      expect(prompt, contains('rg-fab-08'));
      expect(prompt, contains('nom produit canonique'));
      expect(prompt, contains('Google Pub/Sub'));
    },
  );

  test(
    'only mentions provided existing context keys and collects active project initiatives, features, rules and merged glossary',
    () {
      final withoutGlossary = buildReverseEngineeringPrompt(
        existingSystems: const <String>['api-rcu-v2 | API RCU v2 | microservice'],
      );
      expect(withoutGlossary, contains('`existingSystems`'));
      expect(withoutGlossary, isNot(contains('companyGlossaryTerms')));

      final project = SpecForgeProject(
        id: 'proj_1',
        name: 'RCU',
        initialIdea: 'Référentiel client',
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
        lexicon: SpecLexicon(
          terms: [
            LexiconTerm(
              id: 't1',
              term: 'Profil client',
              codeTerm: 'CustomerProfileData',
              definition: 'Fiche consolidée du client.',
            ),
            LexiconTerm(
              id: 't2',
              term: 'Commande',
              codeTerm: 'Order',
              definition: 'Doublon du glossaire entreprise ignoré.',
            ),
          ],
        ),
        initiatives: [
          SpecInitiative.create(
            code: 'INIT-01',
            name: 'Gestion RCU',
            features: [
              SpecFeatureSpec.create(
                code: 'FEAT-01',
                name: 'Cycle de vie profil',
              ).copyWith(
                businessRules: [
                  BusinessRuleSpec(
                    id: 'r_m1',
                    code: 'RG-M-001',
                    title: 'Isolation multi-tenant stricte',
                  ),
                  BusinessRuleSpec(
                    id: 'r_p1',
                    code: 'RG-RCU-001',
                    title: 'Email unique par tenant',
                  ),
                ],
              ),
              SpecFeatureSpec.create(
                code: 'FEAT-02',
                name: 'Archivage profil',
              ).copyWith(
                businessRules: [
                  // Même règle macro partagée : dédupliquée en une seule entrée
                  BusinessRuleSpec(
                    id: 'r_m1_dup',
                    code: 'RG-M-001',
                    title: 'Isolation multi-tenant stricte',
                  ),
                ],
              ),
            ],
          ),
        ],
      );

      final ctx = collectReverseEngineeringPromptContext(
        catalog: DomainCatalog(
          domains: [
            FunctionalDomain(
              id: 'dom_1',
              domainCode: 'rcu',
              name: 'RCU',
            ),
          ],
          microservices: [
            Microservice(
              id: 'svc_1',
              domainId: 'dom_1',
              serviceCode: 'api-rcu-v2',
              name: 'API RCU v2',
            ),
          ],
        ),
        companyGlossary: CompanyGlossary(
          terms: [
            CompanyGlossaryTerm(
              id: 'cg_1',
              term: 'Commande',
              definition: 'Engagement client canonique.',
            ),
          ],
        ),
        specProject: project,
      );

      expect(ctx.existingInitiatives, ['INIT-01 : Gestion RCU']);
      expect(ctx.existingFeatures, [
        'FEAT-01 : Cycle de vie profil (INIT-01)',
        'FEAT-02 : Archivage profil (INIT-01)',
      ]);
      expect(ctx.existingBusinessRules, [
        'RG-M-001 : Isolation multi-tenant stricte',
        'RG-RCU-001 : Email unique par tenant',
      ]);
      expect(ctx.companyGlossaryTerms, [
        'Commande — Engagement client canonique.',
        'Profil client (CustomerProfileData) — Fiche consolidée du client.',
      ]);

      final prompt = buildReverseEngineeringPrompt(
        existingDomains: ctx.existingDomains,
        existingSystems: ctx.existingSystems,
        existingInitiatives: ctx.existingInitiatives,
        existingFeatures: ctx.existingFeatures,
        existingBusinessRules: ctx.existingBusinessRules,
        companyGlossaryTerms: ctx.companyGlossaryTerms,
      );
      expect(prompt, contains('"existingInitiatives"'));
      expect(prompt, contains('"existingFeatures"'));
      expect(prompt, contains('"existingBusinessRules"'));
      expect(prompt, contains('RG-M-001 : Isolation multi-tenant stricte'));
      expect(prompt, contains('Profil client (CustomerProfileData)'));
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
