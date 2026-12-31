import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

class _FakeCommitAiService implements SpecAiService {
  _FakeCommitAiService(this.response);

  final String response;
  String? lastPrompt;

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
    lastPrompt = prompt;
    return Stream<GeminiStreamEvent>.value(
      GeminiStreamEvent(
        deltaText: response,
        accumulatedText: response,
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

void main() {
  group('SpecGitService parsers', () {
    test('parsePorcelainStatus gère branche, ahead/behind et statuts variés', () {
      const sample = '''
## main...origin/main [ahead 2, behind 1]
 M projects/demo/project.json
A  glossary/terms.json
?? notes/todo.md
R  old.json -> new.json
UU conflict.json
''';
      final parsed = SpecGitService.parsePorcelainStatus(sample);
      expect(parsed.branch, 'main');
      expect(parsed.upstream, 'origin/main');
      expect(parsed.ahead, 2);
      expect(parsed.behind, 1);
      expect(parsed.isDetachedHead, isFalse);
      expect(parsed.isUnborn, isFalse);
      expect(parsed.changes, hasLength(5));

      expect(parsed.changes[0].path, 'projects/demo/project.json');
      expect(parsed.changes[0].hasUnstagedChanges, isTrue);
      expect(parsed.changes[0].isStaged, isFalse);
      expect(parsed.changes[0].kind, GitFileChangeKind.modified);

      expect(parsed.changes[1].path, 'glossary/terms.json');
      expect(parsed.changes[1].isStaged, isTrue);
      expect(parsed.changes[1].kind, GitFileChangeKind.added);

      expect(parsed.changes[2].path, 'notes/todo.md');
      expect(parsed.changes[2].isUntracked, isTrue);
      expect(parsed.changes[2].shortCode, '?');

      expect(parsed.changes[3].path, 'new.json');
      expect(parsed.changes[3].originalPath, 'old.json');
      expect(parsed.changes[3].kind, GitFileChangeKind.renamed);

      expect(parsed.changes[4].path, 'conflict.json');
      expect(parsed.changes[4].isConflicted, isTrue);
      expect(parsed.changes[4].kind, GitFileChangeKind.conflicted);
    });

    test('parsePorcelainStatus gère unborn branch et detached HEAD', () {
      final unborn = SpecGitService.parsePorcelainStatus(
        '## No commits yet on main\n?? workspace.json\n',
      );
      expect(unborn.branch, 'main');
      expect(unborn.isUnborn, isTrue);
      expect(unborn.changes, hasLength(1));

      final detached = SpecGitService.parsePorcelainStatus(
        '## HEAD (no branch)\n',
      );
      expect(detached.branch, 'HEAD');
      expect(detached.isDetachedHead, isTrue);
    });

    test('parseRemotes, parseBranches, parseCommits et isValidBranchName', () {
      final remotes = SpecGitService.parseRemotes(
        'origin\thttps://github.com/org/repo.git (fetch)\n'
        'origin\thttps://github.com/org/repo.git (push)\n',
      );
      expect(remotes, hasLength(1));
      expect(remotes.single.name, 'origin');
      expect(remotes.single.pushUrl, 'https://github.com/org/repo.git');

      final branches = SpecGitService.parseBranches(
        '*\tmain\torigin/main\tInitial commit\n'
        ' \tfeat/git\t\tAdd git view\n',
      );
      expect(branches, hasLength(2));
      expect(branches[0].isCurrent, isTrue);
      expect(branches[0].upstream, 'origin/main');
      expect(branches[1].name, 'feat/git');
      expect(branches[1].isCurrent, isFalse);

      final commits = SpecGitService.parseCommits(
        'abc123456789\x1fabc1234\x1fAda\x1fada@example.com\x1f2026-11-28T10:00:00Z\x1ffeat: init\n',
      );
      expect(commits, hasLength(1));
      expect(commits.single.shortHash, 'abc1234');
      expect(commits.single.subject, 'feat: init');
      expect(commits.single.committedAt?.year, 2026);

      expect(SpecGitService.isValidBranchName('feat/git-deploy'), isTrue);
      expect(SpecGitService.isValidBranchName('bad branch'), isFalse);
      expect(SpecGitService.isValidBranchName('a..b'), isFalse);
      expect(SpecGitService.isValidBranchName('-leading'), isFalse);
    });
  });

  group('SpecGitService détection d’états avec runner simulé', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('ssf_git_mock_');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('retourne gitNotInstalled si git --version échoue', () async {
      final service = SpecGitService(
        runner: (args, {required workingDirectory, environment}) async {
          return const GitCommandResult(
            exitCode: 127,
            stdout: '',
            stderr: 'git: command not found',
          );
        },
      );
      final status = await service.inspect(tempDir);
      expect(status.stateKind, GitRepoStateKind.gitNotInstalled);
    });

    test('retourne nestedInParentRepo si toplevel diffère du workspace', () async {
      final parent = tempDir.parent;
      final service = SpecGitService(
        runner: (args, {required workingDirectory, environment}) async {
          if (args.first == '--version') {
            return const GitCommandResult(
              exitCode: 0,
              stdout: 'git version 2.47.0',
              stderr: '',
            );
          }
          if (args.first == 'rev-parse') {
            return GitCommandResult(
              exitCode: 0,
              stdout: '${parent.path}\n',
              stderr: '',
            );
          }
          return const GitCommandResult(exitCode: 0, stdout: '', stderr: '');
        },
      );
      final status = await service.inspect(tempDir);
      expect(status.stateKind, GitRepoStateKind.nestedInParentRepo);
      expect(status.repoTopLevelPath, isNotNull);
      expect(await service.countWorkspaceChanges(tempDir), isNull);
    });
  });

  group('SpecGitService flux complet avec vrai CLI git et remote bare local', () {
    late Directory sandboxDir;
    late Directory workspaceDir;
    late Directory remoteBareDir;
    late Directory collaboratorDir;
    late SpecGitService gitService;

    setUp(() async {
      sandboxDir = await Directory.systemTemp.createTemp('ssf_git_e2e_');
      workspaceDir = Directory(
        '${sandboxDir.path}${Platform.pathSeparator}workspace',
      );
      remoteBareDir = Directory(
        '${sandboxDir.path}${Platform.pathSeparator}remote.git',
      );
      collaboratorDir = Directory(
        '${sandboxDir.path}${Platform.pathSeparator}collab',
      );
      await workspaceDir.create(recursive: true);
      await remoteBareDir.create(recursive: true);
      gitService = SpecGitService();

      // Initialise un dépôt distant bare local sur la branche main.
      final bareInit = await Process.run(
        'git',
        const <String>['init', '--bare', '-b', 'main'],
        workingDirectory: remoteBareDir.path,
      );
      expect(bareInit.exitCode, 0, reason: '${bareInit.stderr}');
    });

    tearDown(() async {
      if (await sandboxDir.exists()) {
        await sandboxDir.delete(recursive: true);
      }
    });

    test('indexe et committe un chemin long sous Windows', () async {
      final init = await Process.run(
        'git',
        const <String>['init', '-b', 'main'],
        workingDirectory: workspaceDir.path,
      );
      expect(init.exitCode, 0, reason: '${init.stderr}');
      final config = await Process.run(
        'git',
        const <String>['config', '--local', 'core.longpaths', 'false'],
        workingDirectory: workspaceDir.path,
      );
      expect(config.exitCode, 0, reason: '${config.stderr}');
      await gitService.setUserIdentity(
        workspaceDir,
        name: 'Test User',
        email: 'test@example.com',
      );

      final separator = Platform.pathSeparator;
      final relativePath = List<String>.filled(5, 'long_directory_name_' * 3)
          .followedBy(<String>['specification.json'])
          .join(separator);
      final file = File('${workspaceDir.path}$separator$relativePath');
      expect(file.path.length, greaterThan(260));
      await file.parent.create(recursive: true);
      await file.writeAsString('{"test": true}\n');

      await gitService.stageFile(workspaceDir, relativePath);
      await gitService.unstageFile(workspaceDir, relativePath);
      await gitService.commit(
        workspaceDir,
        message: 'test: long path',
        stageAllChanges: true,
      );
      final status = await gitService.inspect(workspaceDir);
      expect(status.hasCommits, isTrue);
      expect(status.hasChanges, isFalse);
      final localConfig = await Process.run(
        'git',
        const <String>['config', '--local', '--get', 'core.longpaths'],
        workingDirectory: workspaceDir.path,
      );
      expect(localConfig.exitCode, 0);
      expect('${localConfig.stdout}'.trim(), 'false');
    }, skip: !Platform.isWindows);

    test('init -> commit -> push -> branches -> pull & reloadWorkspace', () async {
      // 1. Avant init : notInitialized
      final wsStore = SpecWorkspaceStore(usePreferences: false);
      await wsStore.createWorkspace(workspaceDir, name: 'Workspace Demo');
      final controller = SpecForgeController(
        store: SpecProjectStore(workspaceDir),
        workspaceStore: wsStore,
        aiService: _FakeCommitAiService(
          '```\nfeat(specs): ajouter le projet Facturation\n```',
        ),
      );
      addTearDown(controller.dispose);
      await controller.initialize(restoreLastProject: false);
      await controller.createProjectFromIdea(
        name: 'Facturation',
        idea: 'Gérer les factures clients',
      );

      final beforeInit = await gitService.inspect(workspaceDir);
      expect(beforeInit.stateKind, GitRepoStateKind.notInitialized);
      expect(beforeInit.hasGitignore, isTrue);
      expect(await gitService.countWorkspaceChanges(workspaceDir), isNull);

      // 2. Init avec branche main, identité, remote bare et commit initial
      await gitService.initRepository(
        workspaceDir,
        initialBranch: 'main',
        remoteUrl: remoteBareDir.path,
        userName: 'Test User',
        userEmail: 'test@example.com',
        createInitialCommit: true,
        initialCommitMessage: 'chore: initial workspace',
      );

      final afterInit = await gitService.inspect(workspaceDir);
      expect(afterInit.stateKind, GitRepoStateKind.ready);
      expect(afterInit.currentBranch, 'main');
      expect(afterInit.hasCommits, isTrue);
      expect(afterInit.changes, isEmpty);
      expect(afterInit.originRemote?.pushUrl, remoteBareDir.path);
      expect(afterInit.recentCommits.first.subject, 'chore: initial workspace');

      // 3. Push initial vers origin
      await gitService.push(
        workspaceDir,
        remote: 'origin',
        branch: 'main',
        setUpstream: true,
      );

      // 4. Modification + suggestion IA + diff + stage/unstage + commit + push
      await controller.updateCompanyGlossary(
        CompanyGlossary(
          terms: <CompanyGlossaryTerm>[
            CompanyGlossaryTerm(
              id: 't1',
              term: 'Facture',
              definition: 'Document comptable officiel.',
            ),
          ],
        ),
      );

      final dirtyStatus = await gitService.inspect(workspaceDir);
      expect(
        await gitService.countWorkspaceChanges(workspaceDir),
        dirtyStatus.changes.length,
      );
      expect(dirtyStatus.hasChanges, isTrue);
      final changedFile = dirtyStatus.changes.firstWhere(
        (c) => c.path.contains('terms/') && !c.path.endsWith('_order.json'),
      );
      final diff = await gitService.getFileDiff(workspaceDir, changedFile);
      expect(diff, contains('Facture'));

      final aiCtx = await gitService.getCommitContextForAi(workspaceDir);
      final suggested = await controller.suggestGitCommitMessage(
        statusSummary: aiCtx.statusSummary,
        diffExcerpt: aiCtx.diffExcerpt,
      );
      expect(suggested, 'feat(specs): ajouter le projet Facturation');

      await gitService.stageFile(workspaceDir, changedFile.path);
      final stagedStatus = await gitService.inspect(workspaceDir);
      expect(stagedStatus.stagedCount, 1);
      await gitService.unstageFile(workspaceDir, changedFile.path);
      final unstagedStatus = await gitService.inspect(workspaceDir);
      expect(unstagedStatus.stagedCount, 0);

      await gitService.commit(
        workspaceDir,
        message: suggested,
        stageAllChanges: true,
      );
      await gitService.push(workspaceDir, remote: 'origin', branch: 'main');

      // 5. Création, bascule et suppression de branche locale
      await gitService.createBranch(workspaceDir, name: 'feat/test-branch');
      final onFeature = await gitService.inspect(workspaceDir);
      expect(onFeature.currentBranch, 'feat/test-branch');
      expect(onFeature.branches.map((b) => b.name), contains('feat/test-branch'));

      await gitService.checkoutBranch(workspaceDir, 'main');
      await gitService.deleteBranch(workspaceDir, 'feat/test-branch');
      final backOnMain = await gitService.inspect(workspaceDir);
      expect(backOnMain.currentBranch, 'main');
      expect(
        backOnMain.branches.map((b) => b.name),
        isNot(contains('feat/test-branch')),
      );

      // 6. Un collaborateur pousse un terme dans le glossaire -> fetch -> pull -> reloadWorkspace
      final cloneRes = await Process.run(
        'git',
        <String>['clone', remoteBareDir.path, collaboratorDir.path],
      );
      expect(cloneRes.exitCode, 0, reason: '${cloneRes.stderr}');
      await gitService.setUserIdentity(
        collaboratorDir,
        name: 'Collab',
        email: 'collab@example.com',
      );
      final collabGlossaryStore = CompanyGlossaryStore(collaboratorDir);
      final existingGlossary = await collabGlossaryStore.loadGlossary();
      await collabGlossaryStore.saveGlossary(
        existingGlossary.copyWith(
          terms: <CompanyGlossaryTerm>[
            ...existingGlossary.terms,
            CompanyGlossaryTerm(
              id: 't2',
              term: 'Avoir',
              definition: 'Document d’annulation partielle ou totale.',
            ),
          ],
        ),
      );
      await gitService.commit(
        collaboratorDir,
        message: 'docs(glossary): ajouter Avoir',
        stageAllChanges: true,
      );
      await gitService.push(collaboratorDir, remote: 'origin', branch: 'main');

      await gitService.fetch(workspaceDir);
      final behindStatus = await gitService.inspect(workspaceDir);
      expect(behindStatus.behindCount, 1);

      await gitService.pull(workspaceDir, remote: 'origin', branch: 'main');
      await controller.reloadWorkspace();
      expect(
        controller.companyGlossary.terms.map((t) => t.term),
        containsAll(<String>['Facture', 'Avoir']),
      );
    });
  });

  group('SpecGitService garde-fous sur dépôts volumineux', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('ssf_git_scale_');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('inspect déporte le parsing porcelain volumineux et précalcule les compteurs', () async {
      final buf = StringBuffer('## No commits yet on main\n');
      for (var i = 0; i < 6000; i++) {
        buf.writeln('?? domains/architecture/enterprise_capabilities/cap_$i.json');
      }
      final largePorcelain = buf.toString();
      expect(largePorcelain.length, greaterThan(64 * 1024));

      final service = SpecGitService(
        runner: (args, {required workingDirectory, environment}) async {
          return switch (args.first) {
            '--version' => const GitCommandResult(
              exitCode: 0,
              stdout: 'git version 2.47.0',
              stderr: '',
            ),
            'rev-parse' => GitCommandResult(
              exitCode: 0,
              stdout: '${tempDir.path}\n',
              stderr: '',
            ),
            'status' => GitCommandResult(
              exitCode: 0,
              stdout: largePorcelain,
              stderr: '',
            ),
            _ => const GitCommandResult(exitCode: 0, stdout: '', stderr: ''),
          };
        },
      );

      final status = await service.inspect(tempDir);
      expect(status.stateKind, GitRepoStateKind.ready);
      expect(status.changes, hasLength(6000));
      expect(status.unstagedCount, 6000);
      expect(status.stagedCount, 0);
      expect(status.hasConflicts, isFalse);
    });

    test('getCommitContextForAi tronque le statut massif et évite diff si aucun fichier suivi modifié', () async {
      final executed = <List<String>>[];
      final shortBuf = StringBuffer();
      for (var i = 0; i < 6000; i++) {
        shortBuf.writeln('?? projects/p1/initiatives/item_$i.json');
      }
      final service = SpecGitService(
        runner: (args, {required workingDirectory, environment}) async {
          executed.add(List<String>.from(args));
          if (args.first == 'status') {
            return GitCommandResult(
              exitCode: 0,
              stdout: shortBuf.toString(),
              stderr: '',
            );
          }
          return const GitCommandResult(exitCode: 0, stdout: '', stderr: '');
        },
      );

      final ctx = await service.getCommitContextForAi(tempDir);
      expect(ctx.statusSummary.length, lessThanOrEqualTo(SpecGitService.maxAiStatusChars + 64));
      expect(ctx.statusSummary, contains('autres fichiers'));
      expect(ctx.diffExcerpt, isEmpty);
      expect(
        executed.any((cmd) => cmd.contains('--unified=2')),
        isFalse,
      );
    });

    test('getFileDiff détecte un fichier non suivi binaire sans décoder de binaire', () async {
      final pngFile = File('${tempDir.path}${Platform.pathSeparator}image.png');
      await pngFile.writeAsBytes(<int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00]);
      final service = SpecGitService();

      final diff = await service.getFileDiff(
        tempDir,
        const GitFileStatus(
          path: 'image.png',
          indexStatus: '?',
          workTreeStatus: '?',
        ),
      );
      expect(diff, contains('Fichier binaire'));
    });
  });
}
