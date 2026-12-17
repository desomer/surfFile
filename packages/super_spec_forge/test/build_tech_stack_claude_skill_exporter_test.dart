import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_spec_forge/super_spec_forge.dart';
import 'package:yaml/yaml.dart';

Map<String, dynamic> _parseFrontmatter(String markdown) {
  expect(markdown.startsWith('---\n'), isTrue);
  final endIndex = markdown.indexOf('\n---\n', 4);
  expect(endIndex, greaterThan(4));
  final yamlText = markdown.substring(4, endIndex);
  final parsed = loadYaml(yamlText);
  expect(parsed, isA<YamlMap>());
  return Map<String, dynamic>.from(parsed as YamlMap);
}

void main() {
  final claudeSkillNameRegex = RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$');

  group('BuildTechStackClaudeSkillExporter', () {
    test(
      'génère des skills conformes à la norme Claude (YAML, noms, progressive disclosure) pour tsNestJsPreset',
      () {
        final plan = BuildTechStackClaudeSkillExporter.plan(
          BuildTechStackProfile.tsNestJsPreset,
        );

        expect(plan.stackCode, 'ts-nestjs');
        expect(plan.skills.first.isOverview, isTrue);
        expect(plan.skills.first.name, 'ts-nestjs');
        // 1 vue d'ensemble + 9 sections configurées sur le preset backend.
        expect(plan.skills.length, 10);

        final seenNames = <String>{};
        for (final skill in plan.skills) {
          expect(seenNames.add(skill.name), isTrue);
          expect(skill.name.length, lessThanOrEqualTo(64));
          expect(claudeSkillNameRegex.hasMatch(skill.name), isTrue);
          expect(skill.description.trim(), isNotEmpty);
          expect(skill.description.length, lessThanOrEqualTo(1024));

          final entry = skill.skillMarkdownFile;
          expect(entry.relativePath, '${skill.name}/SKILL.md');
          expect(entry.content.contains('\r'), isFalse);

          final fm = _parseFrontmatter(entry.content);
          expect(fm['name'], skill.name);
          expect(fm['description'], skill.description);

          // Chaque SKILL.md doit rester concis (< 500 lignes, norme Claude).
          final lineCount = '\n'.allMatches(entry.content).length + 1;
          expect(
            lineCount,
            lessThan(500),
            reason: '${entry.relativePath} dépasse 500 lignes ($lineCount).',
          );
        }

        // La section Domain du preset TS/NestJS est très détaillée -> references/ générés.
        final domainSkill = plan.skills.firstWhere(
          (s) => s.section == BuildTechStackSection.domain,
        );
        expect(domainSkill.name, 'ts-nestjs-domain');
        expect(
          domainSkill.referenceFiles.map((f) => f.skillRelativePath),
          containsAll(<String>[
            'references/implementation.md',
            'references/unit-test.md',
          ]),
        );
        expect(
          domainSkill.skillMarkdownFile.content,
          contains('references/implementation.md'),
        );
        expect(
          domainSkill.skillMarkdownFile.content,
          contains('references/unit-test.md'),
        );

        // Le skill global liste les skills de couches disponibles.
        expect(
          plan.skills.first.skillMarkdownFile.content,
          contains('`ts-nestjs-domain`'),
        );
      },
    );

    test(
      'adapte les skills aux sections spécifiques BFF et Front Flutter',
      () {
        final bffPlan = BuildTechStackClaudeSkillExporter.plan(
          BuildTechStackProfile.bffTsNestJsPreset,
        );
        expect(
          bffPlan.skills.map((s) => s.name),
          containsAll(<String>[
            'bff-ts-nestjs',
            'bff-ts-nestjs-bff-contracts',
            'bff-ts-nestjs-bff-orchestration',
            'bff-ts-nestjs-bff-downstream',
            'bff-ts-nestjs-bff-auth-session',
          ]),
        );

        final flutterPlan = BuildTechStackClaudeSkillExporter.plan(
          BuildTechStackProfile.frontFlutterRiverpodPreset,
        );
        expect(
          flutterPlan.skills.map((s) => s.name),
          containsAll(<String>[
            'flutter-clean-riverpod',
            'flutter-clean-riverpod-domain',
            'flutter-clean-riverpod-front-data',
            'flutter-clean-riverpod-front-state',
            'flutter-clean-riverpod-front-presentation',
            'flutter-clean-riverpod-front-navigation',
            'flutter-clean-riverpod-front-platform',
          ]),
        );
      },
    );

    test(
      'ignore les sections vides et garde les consignes courtes inline sans references/',
      () {
        const minimalStack = BuildTechStackProfile(
          id: 'stack_go_clean',
          code: 'go-clean',
          name: 'Go Clean',
          description: 'Backend Go minimaliste.',
          technicalStack: '- Go 1.23\n- Tests standard `testing`',
          domainImplementationFolderStructure: 'internal/{{domain}}/domain/',
          domainImplementationExtension:
              '- Types immuables et erreurs sentinelles.\n- Aucune dépendance externe.',
        );

        final plan = BuildTechStackClaudeSkillExporter.plan(minimalStack);

        expect(
          plan.skills.map((s) => s.name),
          equals(<String>['go-clean', 'go-clean-domain']),
        );
        final domainSkill = plan.skills[1];
        expect(domainSkill.referenceFiles, isEmpty);
        expect(
          domainSkill.skillMarkdownFile.content,
          contains('Types immuables et erreurs sentinelles.'),
        );
        expect(
          domainSkill.skillMarkdownFile.content,
          contains('internal/{{domain}}/domain/'),
        );
      },
    );

    test(
      'interpole {{domain}} et {{module}} uniquement si domainCode est fourni',
      () {
        const stack = BuildTechStackProfile(
          id: 'stack_custom',
          code: 'rust-axum',
          name: 'Rust / Axum',
          technicalStack: '- Rust 2024 · module `{{module}}`',
          domainImplementationFolderStructure: 'src/{{domain}}/domain/',
          domainImplementationExtension: 'Code pur sous `src/{{domain}}/`.',
        );

        final genericPlan = BuildTechStackClaudeSkillExporter.plan(stack);
        expect(
          genericPlan.skills[1].skillMarkdownFile.content,
          contains('src/{{domain}}/domain/'),
        );

        final resolvedPlan = BuildTechStackClaudeSkillExporter.plan(
          stack,
          domainCode: 'billing',
        );
        expect(
          resolvedPlan.skills[0].skillMarkdownFile.content,
          contains('module `billing`'),
        );
        expect(
          resolvedPlan.skills[1].skillMarkdownFile.content,
          contains('src/billing/domain/'),
        );
        expect(
          resolvedPlan.skills[1].skillMarkdownFile.content,
          isNot(contains('{{domain}}')),
        );
      },
    );

    test(
      'résout intelligemment le sous-dossier .claude/skills sans duplication',
      () {
        final sep = Platform.pathSeparator;
        expect(
          BuildTechStackClaudeSkillExporter.resolveTargetDirectory(
            'C:${sep}repo',
            useClaudeSkillsSubfolder: true,
          ).path,
          'C:${sep}repo$sep.claude${sep}skills',
        );
        expect(
          BuildTechStackClaudeSkillExporter.resolveTargetDirectory(
            'C:${sep}repo$sep.claude',
            useClaudeSkillsSubfolder: true,
          ).path,
          'C:${sep}repo$sep.claude${sep}skills',
        );
        expect(
          BuildTechStackClaudeSkillExporter.resolveTargetDirectory(
            'C:${sep}repo$sep.claude${sep}skills',
            useClaudeSkillsSubfolder: true,
          ).path,
          'C:${sep}repo$sep.claude${sep}skills',
        );
        expect(
          BuildTechStackClaudeSkillExporter.resolveTargetDirectory(
            'C:${sep}repo',
            useClaudeSkillsSubfolder: false,
          ).path,
          'C:${sep}repo',
        );
      },
    );

    test(
      'écrit tous les fichiers de skills sur disque dans .claude/skills/',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'spec_forge_claude_skills_test_',
        );
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        final result = await BuildTechStackClaudeSkillExporter.exportToDirectory(
          profile: BuildTechStackProfile.tsNestJsPreset,
          baseDirectory: tempDir,
          useClaudeSkillsSubfolder: true,
        );

        final sep = Platform.pathSeparator;
        expect(
          result.outputDirectory.path,
          '${tempDir.path}$sep.claude${sep}skills',
        );
        expect(result.writtenFiles.length, result.plan.allFiles.length);
        for (final file in result.writtenFiles) {
          expect(await file.exists(), isTrue);
        }

        final rootSkillFile = File(
          '${result.outputDirectory.path}${sep}ts-nestjs${sep}SKILL.md',
        );
        expect(await rootSkillFile.exists(), isTrue);
        final rootContent = await rootSkillFile.readAsString();
        expect(rootContent.contains('\r'), isFalse);
        expect(_parseFrontmatter(rootContent)['name'], 'ts-nestjs');

        final domainImplRef = File(
          '${result.outputDirectory.path}${sep}ts-nestjs-domain${sep}references${sep}implementation.md',
        );
        expect(await domainImplRef.exists(), isTrue);
      },
    );
  });

  group('BuildTechStacksView — bouton Export skill & dialogue', () {
    Future<void> waitForDialogClosed(WidgetTester tester) async {
      await tester.pump();
      for (var i = 0; i < 200; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
        if (find
            .byKey(const ValueKey('tech-stack-skill-export-dialog'))
            .evaluate()
            .isEmpty) {
          break;
        }
      }
      await tester.pumpAndSettle();
    }

    testWidgets(
      'affiche le bouton Export skill, ouvre la dialog et exporte vers le dossier choisi',
      (tester) async {
        tester.view.physicalSize = const Size(1600, 1000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final dirs = await tester.runAsync(() async {
          final ws = await Directory.systemTemp.createTemp(
            'spec_forge_ws_test_',
          );
          final out = await Directory.systemTemp.createTemp(
            'spec_forge_skill_export_test_',
          );
          return (workspace: ws, exportRoot: out);
        });
        final workspaceDir = dirs!.workspace;
        final exportRoot = dirs.exportRoot;
        addTearDown(() async {
          if (workspaceDir.existsSync()) {
            workspaceDir.deleteSync(recursive: true);
          }
          if (exportRoot.existsSync()) {
            exportRoot.deleteSync(recursive: true);
          }
        });

        final controller = SpecForgeController(
          store: SpecProjectStore(workspaceDir),
        );
        addTearDown(controller.dispose);

        BuildTechStackClaudeSkillExportResult? exported;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: BuildTechStacksView(
                controller: controller,
                pickDirectory: (_) async => exportRoot.path,
                onSkillsExported: (result) => exported = result,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final exportBtn = find.byKey(
          const ValueKey('tech-stack-export-skill-btn'),
        );
        expect(exportBtn, findsOneWidget);
        expect(find.text('Export skill'), findsOneWidget);

        await tester.tap(exportBtn);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('tech-stack-skill-export-dialog')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('tech-stack-skill-row-ts-nestjs')),
          findsOneWidget,
        );

        // Clique sur « Parcourir… » pour sélectionner le dossier d'export.
        await tester.tap(
          find.byKey(const ValueKey('tech-stack-skill-export-browse-btn')),
        );
        await tester.pumpAndSettle();

        // Renseigne un code domaine optionnel.
        await tester.enterText(
          find.byKey(const ValueKey('tech-stack-skill-export-domain-field')),
          'orders',
        );
        await tester.pumpAndSettle();

        // Lance l'export.
        await tester.tap(
          find.byKey(const ValueKey('tech-stack-skill-export-confirm-btn')),
        );
        await waitForDialogClosed(tester);

        expect(
          find.byKey(const ValueKey('tech-stack-skill-export-dialog')),
          findsNothing,
        );
        expect(exported, isNotNull);

        final sep = Platform.pathSeparator;
        final domainSkillFile = File(
          '${exportRoot.path}$sep.claude${sep}skills${sep}ts-nestjs-domain${sep}SKILL.md',
        );
        expect(domainSkillFile.existsSync(), isTrue);
        final domainContent = domainSkillFile.readAsStringSync();
        expect(domainContent, contains('orders'));
        expect(domainContent, isNot(contains('{{domain}}')));

        // Feedback affiché dans la barre inférieure de BuildTechStacksView.
        expect(find.textContaining('skill(s) Claude'), findsOneWidget);
      },
    );

    testWidgets(
      'décoche automatiquement .claude/skills/ si le dossier choisi se termine déjà par skills',
      (tester) async {
        final dirs = await tester.runAsync(() async {
          final root = await Directory.systemTemp.createTemp(
            'spec_forge_direct_skills_',
          );
          final nested = Directory(
            '${root.path}${Platform.pathSeparator}skills',
          );
          await nested.create(recursive: true);
          return (root: root, nested: nested);
        });
        final skillsDir = dirs!.root;
        final nestedSkills = dirs.nested;
        addTearDown(() async {
          if (skillsDir.existsSync()) {
            skillsDir.deleteSync(recursive: true);
          }
        });

        BuildTechStackClaudeSkillExportResult? dialogResult;

        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: FilledButton(
                    onPressed: () async {
                      dialogResult =
                          await showBuildTechStackSkillExportDialog(
                            context,
                            profile: BuildTechStackProfile.tsNestJsPreset,
                            pickDirectory: (_) async => nestedSkills.path,
                          );
                    },
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('tech-stack-skill-export-browse-btn')),
        );
        await tester.pumpAndSettle();

        final checkbox = tester.widget<CheckboxListTile>(
          find.byKey(
            const ValueKey('tech-stack-skill-export-claude-subfolder-checkbox'),
          ),
        );
        expect(checkbox.value, isFalse);

        await tester.tap(
          find.byKey(const ValueKey('tech-stack-skill-export-confirm-btn')),
        );
        await waitForDialogClosed(tester);

        expect(dialogResult, isNotNull);
        expect(dialogResult!.outputDirectory.path, nestedSkills.path);
        expect(
          File(
            '${nestedSkills.path}${Platform.pathSeparator}ts-nestjs${Platform.pathSeparator}SKILL.md',
          ).existsSync(),
          isTrue,
        );
      },
    );
  });
}
