import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/main.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

import 'classic_menu.dart';

class _FakeGitAiService implements SpecAiService {
  @override
  Stream<GeminiStreamEvent> streamTurn({
    required SpecForgeStage stage,
    required String prompt,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
    List<Map<String, Object?>>? conversationContents,
    bool enforceJsonResponse = true,
    String? systemInstructionOverride,
    String? staticGuideOverride,
  }) {
    return Stream<GeminiStreamEvent>.value(
      const GeminiStreamEvent(
        deltaText: 'feat(workspace): mettre à jour le glossaire',
        accumulatedText: 'feat(workspace): mettre à jour le glossaire',
        isDone: true,
        usedContextCache: false,
      ),
    );
  }

  @override
  Future<void> warmUp(
    SpecForgeStage stage, {
    VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
  }) async {}
}

class _StatefulFakeGitRunner {
  _StatefulFakeGitRunner(this.workspacePath);

  final String workspacePath;
  bool gitInstalled = true;
  bool initialized = false;
  String? overrideTopLevel;
  String branch = 'main';
  String? upstream;
  int ahead = 0;
  int behind = 0;
  String? remoteUrl;
  String userName = 'Ada Lovelace';
  String userEmail = 'ada@example.com';
  String? pushErrorStderr;
  String pullStdout = 'Already up to date.';
  final List<String> porcelainEntries = <String>[];
  final List<String> branches = <String>['main'];
  final List<String> commits = <String>[];
  final List<List<String>> executedCommands = <List<String>>[];

  Future<GitCommandResult> call(
    List<String> args, {
    required String workingDirectory,
    Map<String, String>? environment,
  }) async {
    executedCommands.add(List<String>.from(args));
    if (!gitInstalled) {
      return const GitCommandResult(
        exitCode: 127,
        stdout: '',
        stderr: 'git not found',
      );
    }
    final cmd = args.first;
    if (cmd == '--version') {
      return const GitCommandResult(
        exitCode: 0,
        stdout: 'git version 2.47.0',
        stderr: '',
      );
    }
    if (cmd == 'rev-parse' && args.contains('--show-toplevel')) {
      if (overrideTopLevel != null) {
        return GitCommandResult(
          exitCode: 0,
          stdout: '$overrideTopLevel\n',
          stderr: '',
        );
      }
      if (!initialized) {
        return const GitCommandResult(
          exitCode: 128,
          stdout: '',
          stderr: 'fatal: not a git repository',
        );
      }
      return GitCommandResult(
        exitCode: 0,
        stdout: '$workspacePath\n',
        stderr: '',
      );
    }
    if (cmd == 'rev-parse' && args.contains('HEAD')) {
      return GitCommandResult(
        exitCode: commits.isEmpty ? 128 : 0,
        stdout: commits.isEmpty ? '' : 'abc1234\n',
        stderr: '',
      );
    }
    if (cmd == 'init') {
      initialized = true;
      final bIdx = args.indexOf('-b');
      if (bIdx >= 0 && bIdx + 1 < args.length) {
        branch = args[bIdx + 1];
      }
      branches
        ..clear()
        ..add(branch);
      return const GitCommandResult(exitCode: 0, stdout: 'Initialized', stderr: '');
    }
    if (cmd == 'status') {
      if (args.contains('--short')) {
        return GitCommandResult(
          exitCode: 0,
          stdout: porcelainEntries.join('\n'),
          stderr: '',
        );
      }
      final header = commits.isEmpty
          ? '## No commits yet on $branch'
          : upstream != null
          ? '## $branch...$upstream${(ahead > 0 || behind > 0) ? ' [${[if (ahead > 0) 'ahead $ahead', if (behind > 0) 'behind $behind'].join(', ')}]' : ''}'
          : '## $branch';
      return GitCommandResult(
        exitCode: 0,
        stdout: '$header\n${porcelainEntries.join('\n')}\n',
        stderr: '',
      );
    }
    if (cmd == 'remote') {
      if (args.length == 1) {
        return GitCommandResult(
          exitCode: 0,
          stdout: remoteUrl != null ? 'origin\n' : '',
          stderr: '',
        );
      }
      if (args[1] == '-v') {
        return GitCommandResult(
          exitCode: 0,
          stdout: remoteUrl != null
              ? 'origin\t$remoteUrl (fetch)\norigin\t$remoteUrl (push)\n'
              : '',
          stderr: '',
        );
      }
      if (args[1] == 'add' || args[1] == 'set-url') {
        remoteUrl = args[3];
        return const GitCommandResult(exitCode: 0, stdout: '', stderr: '');
      }
      if (args[1] == 'remove') {
        remoteUrl = null;
        upstream = null;
        return const GitCommandResult(exitCode: 0, stdout: '', stderr: '');
      }
    }
    if (cmd == 'branch') {
      if (args.any((a) => a.startsWith('--format='))) {
        final lines = <String>[
          for (final b in branches)
            '${b == branch ? '*' : ' '}\t$b\t${b == branch ? (upstream ?? '') : ''}\t${commits.isNotEmpty ? commits.first : ''}',
        ];
        return GitCommandResult(
          exitCode: 0,
          stdout: '${lines.join('\n')}\n',
          stderr: '',
        );
      }
      if (args.length >= 2 && (args[1] == '-d' || args[1] == '-D')) {
        branches.remove(args[2]);
        return const GitCommandResult(exitCode: 0, stdout: '', stderr: '');
      }
      if (args.length == 2) {
        branches.add(args[1]);
        return const GitCommandResult(exitCode: 0, stdout: '', stderr: '');
      }
    }
    if (cmd == 'checkout') {
      if (args.length >= 3 && args[1] == '-b') {
        branch = args[2];
        if (!branches.contains(branch)) branches.add(branch);
        return const GitCommandResult(exitCode: 0, stdout: '', stderr: '');
      }
      if (args.length >= 2 && args[1] != '--') {
        branch = args[1];
        return const GitCommandResult(exitCode: 0, stdout: '', stderr: '');
      }
      return const GitCommandResult(exitCode: 0, stdout: '', stderr: '');
    }
    if (cmd == 'log') {
      if (commits.isEmpty) {
        return const GitCommandResult(exitCode: 128, stdout: '', stderr: 'no commits');
      }
      final lines = <String>[
        for (var i = 0; i < commits.length; i++)
          'deadbeef$i\x1fabc123$i\x1f$userName\x1f$userEmail\x1f2026-11-28T12:00:00Z\x1f${commits[i]}',
      ];
      return GitCommandResult(
        exitCode: 0,
        stdout: '${lines.join('\n')}\n',
        stderr: '',
      );
    }
    if (cmd == 'config') {
      if (args.contains('--get')) {
        final key = args.last;
        final val = key == 'user.name' ? userName : userEmail;
        return GitCommandResult(
          exitCode: val.isEmpty ? 1 : 0,
          stdout: val.isEmpty ? '' : '$val\n',
          stderr: '',
        );
      }
      if (args[1] == 'user.name') userName = args[2];
      if (args[1] == 'user.email') userEmail = args[2];
      return const GitCommandResult(exitCode: 0, stdout: '', stderr: '');
    }
    if (cmd == 'add') {
      for (var i = 0; i < porcelainEntries.length; i++) {
        final entry = porcelainEntries[i];
        final path = entry.substring(3);
        if (args.contains('-A') || args.contains(path)) {
          porcelainEntries[i] = 'M  $path';
        }
      }
      return const GitCommandResult(exitCode: 0, stdout: '', stderr: '');
    }
    if (cmd == 'diff') {
      if (args.contains('--quiet')) {
        return GitCommandResult(
          exitCode: porcelainEntries.isEmpty ? 0 : 1,
          stdout: '',
          stderr: '',
        );
      }
      return const GitCommandResult(
        exitCode: 0,
        stdout: '@@ -1,2 +1,3 @@\n context\n+added line in glossary\n',
        stderr: '',
      );
    }
    if (cmd == 'commit') {
      final msgIdx = args.indexOf('-m');
      final msg = msgIdx >= 0 ? args[msgIdx + 1] : 'commit';
      commits.insert(0, msg);
      porcelainEntries.clear();
      ahead++;
      return const GitCommandResult(exitCode: 0, stdout: '[main abc1234]', stderr: '');
    }
    if (cmd == 'push') {
      if (pushErrorStderr != null) {
        return GitCommandResult(
          exitCode: 1,
          stdout: '',
          stderr: pushErrorStderr!,
        );
      }
      upstream = 'origin/$branch';
      ahead = 0;
      return const GitCommandResult(exitCode: 0, stdout: 'pushed', stderr: '');
    }
    if (cmd == 'pull') {
      behind = 0;
      return GitCommandResult(exitCode: 0, stdout: pullStdout, stderr: '');
    }
    if (cmd == 'fetch') {
      return const GitCommandResult(exitCode: 0, stdout: '', stderr: '');
    }
    return const GitCommandResult(exitCode: 0, stdout: '', stderr: '');
  }
}

Future<void> _flushIoAndSettle(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 40; i++) {
    final busy =
        find.byType(LinearProgressIndicator).evaluate().isNotEmpty ||
        find.byType(CircularProgressIndicator).evaluate().isNotEmpty;
    if (!busy && i > 0) break;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

void main() {
  late Directory tempDir;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tempDir = await Directory.systemTemp.createTemp('ssf_git_widget_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  testWidgets(
    'NavigationRail affiche Git au-dessus de Question et permet init, diff, suggestion IA, commit, remote, push et branches',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fakeRunner = _StatefulFakeGitRunner(tempDir.path);
      final gitService = SpecGitService(runner: fakeRunner.call);
      final controller = SpecForgeController(
        store: SpecProjectStore(tempDir),
        aiService: _FakeGitAiService(),
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        SuperSpecForgeApp(
          menuModeController: classicMenu(),
          controller: controller,
          gitService: gitService,
          restoreLastProject: false,
          persistThemeSettings: false,
        ),
      );
      await tester.pumpAndSettle();

      // 1. Le bouton Git est placé au-dessus de Question dans le NavigationRail.
      final gitRailBtn = find.byKey(const ValueKey('spec-forge-rail-git-btn'));
      final questionRailBtn = find.byKey(
        const ValueKey('spec-forge-rail-question-btn'),
      );
      expect(gitRailBtn, findsOneWidget);
      expect(questionRailBtn, findsOneWidget);
      expect(
        tester.getTopLeft(gitRailBtn).dy,
        lessThan(tester.getTopLeft(questionRailBtn).dy),
      );

      // 2. Clic sur Git -> vue onboarding d'initialisation
      await tester.tap(gitRailBtn);
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('git-workspace-view')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('git-init-onboarding-view')),
        findsOneWidget,
      );

      // Renseigne le remote et initialise
      await tester.enterText(
        find.byKey(const ValueKey('git-init-remote-field')),
        'https://github.com/org/specs.git',
      );
      await tester.tap(find.byKey(const ValueKey('git-init-btn')));
      await _flushIoAndSettle(tester);

      expect(find.byKey(const ValueKey('git-ready-workspace')), findsOneWidget);
      expect(
        find.textContaining('https://github.com/org/specs.git'),
        findsOneWidget,
      );

      // 3. Simule un fichier modifié et actualise -> diff + suggestion IA + commit + push
      fakeRunner.porcelainEntries.add(' M glossary/terms.json');
      await tester.tap(find.byKey(const ValueKey('git-refresh-btn')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('git-change-item-glossary/terms.json')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('git-diff-viewer')), findsOneWidget);
      expect(find.textContaining('added line in glossary'), findsOneWidget);

      // Badge visible sur le bouton Git du NavigationRail
      expect(
        find.descendant(of: gitRailBtn, matching: find.text('1')),
        findsOneWidget,
      );

      // Suggestion IA du message de commit
      await tester.tap(find.byKey(const ValueKey('git-suggest-commit-btn')));
      await tester.pumpAndSettle();
      final commitField = tester.widget<TextField>(
        find.byKey(const ValueKey('git-commit-message-field')),
      );
      expect(
        commitField.controller!.text,
        'feat(workspace): mettre à jour le glossaire',
      );

      // Commit & Push
      await tester.tap(find.byKey(const ValueKey('git-commit-push-btn')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('git-clean-working-tree')),
        findsOneWidget,
      );
      expect(
        fakeRunner.executedCommands.any((c) => c.first == 'push'),
        isTrue,
      );

      // 4. Onglet Historique affiche le commit créé
      await tester.tap(find.textContaining('Historique'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('git-history-list')), findsOneWidget);
      expect(
        find.text('feat(workspace): mettre à jour le glossaire'),
        findsOneWidget,
      );

      // 5. Onglet Branches -> création d'une nouvelle branche
      await tester.tap(find.textContaining('Branches'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('git-new-branch-btn')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('git-branch-name-field')),
        'feat/lot-2',
      );
      await tester.tap(
        find.byKey(const ValueKey('git-create-branch-save-btn')),
      );
      await _flushIoAndSettle(tester);

      expect(
        find.byKey(const ValueKey('git-branch-item-feat/lot-2')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'GitWorkspaceView affiche les écrans d’alerte gitNotInstalled et nestedInParentRepo',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fakeRunner = _StatefulFakeGitRunner(tempDir.path)
        ..gitInstalled = false;
      final controller = SpecForgeController(store: SpecProjectStore(tempDir));
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GitWorkspaceView(
              controller: controller,
              gitService: SpecGitService(runner: fakeRunner.call),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('git-not-installed-view')),
        findsOneWidget,
      );

      // Bascule en mode imbriqué dans un dépôt parent
      fakeRunner
        ..gitInstalled = true
        ..overrideTopLevel = tempDir.parent.path;
      await tester.tap(find.text('Vérifier à nouveau'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('git-nested-warning-view')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('git-init-nested-btn')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'GitWorkspaceView virtualise en O(1) une liste de 6 000 fichiers modifiés lors d’un saut en fin de liste',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fakeRunner = _StatefulFakeGitRunner(tempDir.path)
        ..initialized = true;
      for (var i = 0; i < 6000; i++) {
        fakeRunner.porcelainEntries.add(
          '?? domains/architecture/enterprise_capabilities/cap_$i.json',
        );
      }
      final controller = SpecForgeController(store: SpecProjectStore(tempDir));
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GitWorkspaceView(
              controller: controller,
              gitService: SpecGitService(runner: fakeRunner.call),
            ),
          ),
        ),
      );
      await _flushIoAndSettle(tester);

      expect(find.text('Tout commiter (6000)'), findsOneWidget);
      expect(find.text('Modifications (6000)'), findsOneWidget);

      final listFinder = find.byKey(const ValueKey('git-changes-list'));
      expect(listFinder, findsOneWidget);
      final listView = tester.widget<ListView>(listFinder);
      expect(listView.itemExtent, isNotNull);

      final scrollController = listView.controller!;
      expect(scrollController.hasClients, isTrue);

      // Saut direct à la toute fin des 6 000 fichiers (comme un glisser de scrollbar).
      scrollController.jumpTo(scrollController.position.maxScrollExtent);
      await tester.pump();

      expect(
        find.byKey(
          const ValueKey(
            'git-change-item-domains/architecture/enterprise_capabilities/cap_5999.json',
          ),
        ),
        findsOneWidget,
      );
      // Vérifie que seuls les items visibles ont été montés (pas les 6 000).
      expect(
        find.byKey(
          const ValueKey(
            'git-change-item-domains/architecture/enterprise_capabilities/cap_0.json',
          ),
        ),
        findsNothing,
      );
    },
  );

  testWidgets(
    'GitWorkspaceView borne et rend défilables les bandeaux d’erreur et d’info volumineux sans overflow',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final massiveOutput = List<String>.generate(
        1000,
        (i) => 'warning: CRLF will be replaced by LF in domains/file_$i.json',
      ).join('\n');

      final fakeRunner = _StatefulFakeGitRunner(tempDir.path)
        ..initialized = true
        ..remoteUrl = 'https://github.com/org/specs.git'
        ..commits.add('chore: init')
        ..pushErrorStderr = massiveOutput
        ..pullStdout = massiveOutput;

      final controller = SpecForgeController(store: SpecProjectStore(tempDir));
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GitWorkspaceView(
              controller: controller,
              gitService: SpecGitService(runner: fakeRunner.call),
            ),
          ),
        ),
      );
      await _flushIoAndSettle(tester);

      // 1. Erreur Git très longue (1 000 lignes) -> bandeau borné et défilable, aucun overflow.
      await tester.tap(find.byKey(const ValueKey('git-push-btn')));
      await _flushIoAndSettle(tester);

      expect(tester.takeException(), isNull);
      final errorBanner = find.byKey(const ValueKey('git-error-banner'));
      expect(errorBanner, findsOneWidget);
      expect(
        find.byKey(const ValueKey('git-error-banner-scroll')),
        findsOneWidget,
      );
      expect(tester.getSize(errorBanner).height, lessThanOrEqualTo(260));
      expect(find.byKey(const ValueKey('git-ready-workspace')), findsOneWidget);

      // 2. Sortie git pull très longue (1 000 lignes) -> bandeau d'info borné et défilable, aucun overflow.
      await tester.tap(find.byKey(const ValueKey('git-pull-btn')));
      await _flushIoAndSettle(tester);

      expect(tester.takeException(), isNull);
      final infoBanner = find.byKey(const ValueKey('git-info-banner'));
      expect(infoBanner, findsOneWidget);
      expect(
        find.byKey(const ValueKey('git-info-banner-scroll')),
        findsOneWidget,
      );
      expect(tester.getSize(infoBanner).height, lessThanOrEqualTo(180));
      expect(find.byKey(const ValueKey('git-ready-workspace')), findsOneWidget);
    },
  );
}
