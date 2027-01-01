/// Service de gestion Git locale et distante pour un workspace `super_spec_forge` ([SpecGitService]).
///
/// Encapsule les commandes CLI `git` (détection, `init`, `.gitignore`,
/// remotes, statut porcelain v1, diff, stage/unstage, commit, push, pull,
/// fetch, branches et identité locale) derrière un exécuteur injectable
/// [GitCommandRunner] afin de faciliter les tests sans dépendance au réseau.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import 'spec_storage_slug.dart';
import 'spec_workspace_store.dart';

/// Compteurs légers du workspace : fichiers modifiés et commits en avance /
/// en retard sur la branche distante suivie.
typedef GitWorkspaceCounts = ({int changes, int ahead, int behind});

/// Résultat brut d'une invocation de commande `git`.
@immutable
class GitCommandResult {
  /// Construit le résultat d'une exécution Git.
  const GitCommandResult({
    required this.exitCode,
    required this.stdout,
    required this.stderr,
  });

  /// Code de retour du processus (`0` en cas de succès).
  final int exitCode;

  /// Sortie standard décodée en UTF-8.
  final String stdout;

  /// Sortie d'erreur décodée en UTF-8.
  final String stderr;

  /// Vrai lorsque la commande s'est terminée avec succès.
  bool get isSuccess => exitCode == 0;

  /// Combine `stderr` et `stdout` non vides pour l'affichage diagnostic.
  String get combinedOutput {
    final err = stderr.trim();
    final out = stdout.trim();
    if (err.isNotEmpty && out.isNotEmpty) return '$err\n$out';
    return err.isNotEmpty ? err : out;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GitCommandResult &&
          other.exitCode == exitCode &&
          other.stdout == stdout &&
          other.stderr == stderr;

  @override
  int get hashCode => Object.hash(exitCode, stdout, stderr);
}

/// Signature injectable d'exécution d'une commande `git`.
typedef GitCommandRunner =
    Future<GitCommandResult> Function(
      List<String> args, {
      required String workingDirectory,
      Map<String, String>? environment,
    });

/// Exception structurée levée lors de l'échec d'une opération Git.
class SpecGitException implements Exception {
  /// Construit une exception Git avec un [message] lisible et des [details] techniques.
  const SpecGitException(
    this.message, {
    this.details = '',
    this.exitCode,
  });

  /// Message principal destiné à l'utilisateur.
  final String message;

  /// Sortie technique complète retournée par Git (`stderr` / `stdout`).
  final String details;

  /// Code de sortie du processus Git, le cas échéant.
  final int? exitCode;

  @override
  String toString() => details.isEmpty ? message : '$message\n$details';
}

/// État global de disponibilité Git pour le dossier workspace actif.
enum GitRepoStateKind {
  /// L'exécutable `git` est introuvable sur la machine.
  gitNotInstalled,

  /// Le dossier workspace n'appartient à aucun dépôt Git.
  notInitialized,

  /// Le dossier workspace se situe dans un sous-dossier d'un dépôt Git parent.
  nestedInParentRepo,

  /// Le dossier workspace est la racine d'un dépôt Git prêt à l'emploi.
  ready,
}

/// Catégorie normalisée d'une modification détectée par `git status`.
enum GitFileChangeKind {
  /// Fichier non suivi (`??`).
  untracked,

  /// Fichier ajouté (`A`).
  added,

  /// Fichier modifié (`M`).
  modified,

  /// Fichier supprimé (`D`).
  deleted,

  /// Fichier renommé (`R`).
  renamed,

  /// Fichier copié (`C`).
  copied,

  /// Fichier en conflit de fusion (`U`, `AA`, `DD`).
  conflicted,

  /// Autre changement de type / mode.
  other,
}

/// Statut d'un fichier retourné par `git status --porcelain=v1`.
@immutable
class GitFileStatus {
  /// Construit le statut d'un fichier modifié ou non suivi.
  const GitFileStatus({
    required this.path,
    required this.indexStatus,
    required this.workTreeStatus,
    this.originalPath,
  });

  /// Chemin relatif (séparateur `/`) du fichier dans le dépôt.
  final String path;

  /// Chemin d'origine en cas de renommage ou copie.
  final String? originalPath;

  /// Code statut dans l'index (colonne X).
  final String indexStatus;

  /// Code statut dans la copie de travail (colonne Y).
  final String workTreeStatus;

  /// Vrai si le fichier n'est pas encore suivi par Git.
  bool get isUntracked => indexStatus == '?' && workTreeStatus == '?';

  /// Vrai si le fichier présente un conflit non résolu.
  bool get isConflicted =>
      indexStatus == 'U' ||
      workTreeStatus == 'U' ||
      (indexStatus == 'A' && workTreeStatus == 'A') ||
      (indexStatus == 'D' && workTreeStatus == 'D');

  /// Vrai si au moins une modification est indexée (`staged`).
  bool get isStaged => !isUntracked && indexStatus != ' ';

  /// Vrai si des modifications non indexées existent dans la copie de travail.
  bool get hasUnstagedChanges => !isUntracked && workTreeStatus != ' ';

  /// Catégorie synthétique du changement.
  GitFileChangeKind get kind {
    if (isUntracked) return GitFileChangeKind.untracked;
    if (isConflicted) return GitFileChangeKind.conflicted;
    final code = indexStatus != ' ' ? indexStatus : workTreeStatus;
    return switch (code) {
      'A' => GitFileChangeKind.added,
      'M' => GitFileChangeKind.modified,
      'D' => GitFileChangeKind.deleted,
      'R' => GitFileChangeKind.renamed,
      'C' => GitFileChangeKind.copied,
      _ => GitFileChangeKind.other,
    };
  }

  /// Badge court (`M`, `A`, `D`, `?`, `R`, `U`…).
  String get shortCode {
    if (isUntracked) return '?';
    if (isConflicted) return 'U';
    final combined = '$indexStatus$workTreeStatus'.trim();
    return combined.isEmpty ? 'M' : combined;
  }

  /// Libellé lisible en français du type de modification.
  String get label => switch (kind) {
    GitFileChangeKind.untracked => 'Non suivi',
    GitFileChangeKind.added => 'Ajouté',
    GitFileChangeKind.modified => 'Modifié',
    GitFileChangeKind.deleted => 'Supprimé',
    GitFileChangeKind.renamed => 'Renommé',
    GitFileChangeKind.copied => 'Copié',
    GitFileChangeKind.conflicted => 'Conflit',
    GitFileChangeKind.other => 'Modifié',
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GitFileStatus &&
          other.path == path &&
          other.originalPath == originalPath &&
          other.indexStatus == indexStatus &&
          other.workTreeStatus == workTreeStatus;

  @override
  int get hashCode =>
      Object.hash(path, originalPath, indexStatus, workTreeStatus);
}

/// Dépôt distant configuré dans Git (`git remote -v`).
@immutable
class GitRemoteInfo {
  /// Construit la description d'un dépôt distant.
  const GitRemoteInfo({
    required this.name,
    required this.fetchUrl,
    required this.pushUrl,
  });

  /// Nom symbolique du remote (généralement `origin`).
  final String name;

  /// URL utilisée pour `fetch` / `pull`.
  final String fetchUrl;

  /// URL utilisée pour `push`.
  final String pushUrl;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GitRemoteInfo &&
          other.name == name &&
          other.fetchUrl == fetchUrl &&
          other.pushUrl == pushUrl;

  @override
  int get hashCode => Object.hash(name, fetchUrl, pushUrl);
}

/// Branche locale Git (`git branch`).
@immutable
class GitBranchInfo {
  /// Construit la description d'une branche locale.
  const GitBranchInfo({
    required this.name,
    required this.isCurrent,
    this.upstream,
    this.lastCommitSubject = '',
  });

  /// Nom court de la branche (ex. `main`).
  final String name;

  /// Vrai s'il s'agit de la branche courante.
  final bool isCurrent;

  /// Branche de suivi distante éventuelle (ex. `origin/main`).
  final String? upstream;

  /// Sujet du dernier commit sur cette branche.
  final String lastCommitSubject;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GitBranchInfo &&
          other.name == name &&
          other.isCurrent == isCurrent &&
          other.upstream == upstream &&
          other.lastCommitSubject == lastCommitSubject;

  @override
  int get hashCode =>
      Object.hash(name, isCurrent, upstream, lastCommitSubject);
}

/// Entrée du journal Git (`git log`).
@immutable
class GitCommitInfo {
  /// Construit une entrée d'historique de commit.
  const GitCommitInfo({
    required this.hash,
    required this.shortHash,
    required this.authorName,
    required this.authorEmail,
    required this.subject,
    this.committedAt,
  });

  /// Empreinte SHA-1 complète.
  final String hash;

  /// Empreinte SHA-1 abrégée.
  final String shortHash;

  /// Nom de l'auteur.
  final String authorName;

  /// Adresse email de l'auteur.
  final String authorEmail;

  /// Ligne de sujet du commit.
  final String subject;

  /// Date/heure du commit en UTC si analysable.
  final DateTime? committedAt;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GitCommitInfo &&
          other.hash == hash &&
          other.shortHash == shortHash &&
          other.authorName == authorName &&
          other.authorEmail == authorEmail &&
          other.subject == subject &&
          other.committedAt == committedAt;

  @override
  int get hashCode => Object.hash(
    hash,
    shortHash,
    authorName,
    authorEmail,
    subject,
    committedAt,
  );
}

/// Identité d'auteur Git configurée (`user.name` / `user.email`).
@immutable
class GitUserIdentity {
  /// Construit une identité Git.
  const GitUserIdentity({
    this.name = '',
    this.email = '',
  });

  /// Nom d'auteur (`user.name`).
  final String name;

  /// Adresse email (`user.email`).
  final String email;

  /// Vrai lorsque nom et email sont tous deux renseignés.
  bool get isComplete => name.trim().isNotEmpty && email.trim().isNotEmpty;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GitUserIdentity && other.name == name && other.email == email;

  @override
  int get hashCode => Object.hash(name, email);
}

/// Instantané complet de l'état Git d'un dossier workspace.
@immutable
class GitWorkspaceStatus {
  /// Construit un instantané immuable de l'état Git du workspace.
  factory GitWorkspaceStatus({
    required String workspacePath,
    required GitRepoStateKind stateKind,
    String? gitVersion,
    String? repoTopLevelPath,
    String currentBranch = '',
    bool isDetachedHead = false,
    bool hasCommits = false,
    String? upstreamBranch,
    int aheadCount = 0,
    int behindCount = 0,
    List<GitFileStatus> changes = const <GitFileStatus>[],
    List<GitRemoteInfo> remotes = const <GitRemoteInfo>[],
    List<GitBranchInfo> branches = const <GitBranchInfo>[],
    List<GitCommitInfo> recentCommits = const <GitCommitInfo>[],
    GitUserIdentity identity = const GitUserIdentity(),
    bool hasGitignore = false,
    String? errorMessage,
  }) {
    final immutableChanges = List<GitFileStatus>.unmodifiable(changes);
    var conflicts = false;
    var staged = 0;
    var unstaged = 0;
    for (final change in immutableChanges) {
      if (change.isConflicted) conflicts = true;
      if (change.isStaged) staged++;
      if (change.hasUnstagedChanges || change.isUntracked) unstaged++;
    }
    return GitWorkspaceStatus._(
      workspacePath: workspacePath,
      stateKind: stateKind,
      gitVersion: gitVersion,
      repoTopLevelPath: repoTopLevelPath,
      currentBranch: currentBranch,
      isDetachedHead: isDetachedHead,
      hasCommits: hasCommits,
      upstreamBranch: upstreamBranch,
      aheadCount: aheadCount,
      behindCount: behindCount,
      changes: immutableChanges,
      remotes: List<GitRemoteInfo>.unmodifiable(remotes),
      branches: List<GitBranchInfo>.unmodifiable(branches),
      recentCommits: List<GitCommitInfo>.unmodifiable(recentCommits),
      identity: identity,
      hasGitignore: hasGitignore,
      errorMessage: errorMessage,
      hasConflicts: conflicts,
      stagedCount: staged,
      unstagedCount: unstaged,
    );
  }

  const GitWorkspaceStatus._({
    required this.workspacePath,
    required this.stateKind,
    required this.gitVersion,
    required this.repoTopLevelPath,
    required this.currentBranch,
    required this.isDetachedHead,
    required this.hasCommits,
    required this.upstreamBranch,
    required this.aheadCount,
    required this.behindCount,
    required this.changes,
    required this.remotes,
    required this.branches,
    required this.recentCommits,
    required this.identity,
    required this.hasGitignore,
    required this.errorMessage,
    required this.hasConflicts,
    required this.stagedCount,
    required this.unstagedCount,
  });

  /// Chemin absolu du dossier workspace inspecté.
  final String workspacePath;

  /// État d'initialisation du dépôt Git pour ce workspace.
  final GitRepoStateKind stateKind;

  /// Version du binaire `git` détecté (ex. `git version 2.47.0`).
  final String? gitVersion;

  /// Racine Git renvoyée par `git rev-parse --show-toplevel`, le cas échéant.
  final String? repoTopLevelPath;

  /// Nom de la branche courante (ou `HEAD` si détachée).
  final String currentBranch;

  /// Vrai si le dépôt est en état `HEAD detached`.
  final bool isDetachedHead;

  /// Vrai si le dépôt contient au moins un commit.
  final bool hasCommits;

  /// Branche distante suivie (ex. `origin/main`), ou `null`.
  final String? upstreamBranch;

  /// Nombre de commits locaux en avance sur l'upstream.
  final int aheadCount;

  /// Nombre de commits distants en retard par rapport à l'upstream.
  final int behindCount;

  /// Liste immuable des fichiers modifiés / indexés / non suivis.
  final List<GitFileStatus> changes;

  /// Liste immuable des dépôts distants configurés.
  final List<GitRemoteInfo> remotes;

  /// Liste immuable des branches locales.
  final List<GitBranchInfo> branches;

  /// Liste immuable des derniers commits.
  final List<GitCommitInfo> recentCommits;

  /// Identité Git active (`user.name` / `user.email`).
  final GitUserIdentity identity;

  /// Indique si `<workspace>/.gitignore` existe sur le disque.
  final bool hasGitignore;

  /// Message d'erreur éventuel lors de l'inspection.
  final String? errorMessage;

  /// Vrai lorsque le workspace est un dépôt Git prêt à l'emploi.
  bool get isGitRepo => stateKind == GitRepoStateKind.ready;

  /// Vrai lorsqu'au moins un fichier est modifié ou non suivi.
  bool get hasChanges => changes.isNotEmpty;

  /// Vrai lorsqu'au moins un fichier est en conflit de fusion.
  final bool hasConflicts;

  /// Nombre de fichiers disposant de modifications indexées (`staged`).
  final int stagedCount;

  /// Nombre de fichiers non suivis ou modifiés hors index.
  final int unstagedCount;

  /// Retourne le remote `origin` ou le premier remote configuré, sinon `null`.
  GitRemoteInfo? get originRemote =>
      remotes.where((r) => r.name == 'origin').firstOrNull ??
      remotes.firstOrNull;
}

/// Service pilotant les opérations Git d'un dossier workspace `super_spec_forge`.
class SpecGitService {
  /// Crée le service avec un exécuteur [runner] injectable (CLI `git` par défaut).
  SpecGitService({
    GitCommandRunner? runner,
    SpecWorkspaceStore? workspaceStore,
  }) : _runner = runner ?? _defaultProcessRunner,
       _workspaceStore =
           workspaceStore ?? SpecWorkspaceStore(usePreferences: false);

  final GitCommandRunner _runner;
  final SpecWorkspaceStore _workspaceStore;

  /// Taille maximale (en caractères) d'un extrait de fichier ou diff lu pour l'aperçu/IA.
  static const int maxPreviewChars = 48000;

  /// Taille maximale (en octets) lue sur disque pour l'aperçu d'un fichier non suivi.
  static const int maxPreviewBytes = maxPreviewChars * 4;

  /// Taille maximale (en caractères) de l'extrait de diff transmis à l'IA pour suggérer un commit.
  static const int maxAiDiffChars = 8000;

  /// Nombre maximal de lignes de `git status --short` transmises à l'IA.
  static const int maxAiStatusLines = 120;

  /// Taille maximale (en caractères) du résumé de statut transmis à l'IA.
  static const int maxAiStatusChars = 6000;

  /// Nombre maximal de fichiers suivis inspectés pour construire l'extrait de diff IA.
  static const int maxAiDiffFiles = 25;

  /// Seuil de sortie (en caractères) au-delà duquel le parsing porcelain est déporté sur un isolate.
  static const int _isolateParseThresholdChars = 64 * 1024;
  static const _topLevelArgs = <String>['rev-parse', '--show-toplevel'];

  /// Délai maximal d'une commande `git` avant interruption forcée.
  static const Duration defaultCommandTimeout = Duration(minutes: 3);

  /// Taille maximale (en octets) conservée en mémoire pour la sortie d'une commande `git`.
  static const int maxCommandOutputBytes = 16 * 1024 * 1024;

  static final RegExp _unbornHeaderRe = RegExp(
    r'^(?:No commits yet on|Initial commit on)\s+(.+)$',
  );
  static final RegExp _aheadRe = RegExp(r'ahead (\d+)');
  static final RegExp _behindRe = RegExp(r'behind (\d+)');
  static final RegExp _remoteLineRe = RegExp(r'^(\S+)\s+(.+)\s+\((fetch|push)\)$');
  static final RegExp _invalidBranchCharsRe = RegExp(r'[\s~^:?*\[\\]');

  static Future<Uint8List> _collectBoundedStream(
    Stream<List<int>> stream,
    int maxBytes,
  ) async {
    final builder = BytesBuilder(copy: false);
    var collected = 0;
    await for (final chunk in stream) {
      if (collected >= maxBytes) continue;
      final remaining = maxBytes - collected;
      if (chunk.length <= remaining) {
        builder.add(chunk);
        collected += chunk.length;
      } else {
        builder.add(chunk.sublist(0, remaining));
        collected = maxBytes;
      }
    }
    return builder.takeBytes();
  }

  static Future<GitCommandResult> _defaultProcessRunner(
    List<String> args, {
    required String workingDirectory,
    Map<String, String>? environment,
  }) async {
    final env = <String, String>{
      'GIT_TERMINAL_PROMPT': '0',
      'LC_ALL': 'C',
      ...?environment,
    };
    final process = await Process.start(
      'git',
      <String>[
        if (Platform.isWindows) ...['-c', 'core.longpaths=true'],
        ...args,
      ],
      workingDirectory: workingDirectory,
      environment: env,
    );
    final stdoutFuture = _collectBoundedStream(
      process.stdout,
      maxCommandOutputBytes,
    );
    final stderrFuture = _collectBoundedStream(
      process.stderr,
      maxCommandOutputBytes,
    );
    try {
      final (stdoutBytes, stderrBytes, exitCode) = await (
        stdoutFuture,
        stderrFuture,
        process.exitCode,
      ).wait.timeout(defaultCommandTimeout);
      return GitCommandResult(
        exitCode: exitCode,
        stdout: utf8.decode(stdoutBytes, allowMalformed: true),
        stderr: utf8.decode(stderrBytes, allowMalformed: true),
      );
    } on TimeoutException {
      process.kill();
      unawaited(stdoutFuture.catchError((_) => Uint8List(0)));
      unawaited(stderrFuture.catchError((_) => Uint8List(0)));
      final cmdLabel = args.isEmpty ? 'git' : 'git ${args.first}';
      return GitCommandResult(
        exitCode: 124,
        stdout: '',
        stderr:
            'La commande « $cmdLabel » a dépassé le délai maximal (${defaultCommandTimeout.inSeconds} s).',
      );
    }
  }

  Future<GitCommandResult> _run(
    Directory workspaceDir,
    List<String> args, {
    Map<String, String>? environment,
  }) async {
    try {
      return await _runner(
        args,
        workingDirectory: workspaceDir.path,
        environment: environment,
      );
    } on ProcessException catch (e) {
      return GitCommandResult(
        exitCode: 127,
        stdout: '',
        stderr: e.message,
      );
    }
  }

  Future<GitCommandResult> _runOrThrow(
    Directory workspaceDir,
    List<String> args, {
    required String failureMessage,
  }) async {
    final res = await _run(workspaceDir, args);
    if (!res.isSuccess) {
      throw SpecGitException(
        failureMessage,
        details: res.combinedOutput,
        exitCode: res.exitCode,
      );
    }
    return res;
  }

  /// Compte les changements locaux sans inspecter l'historique ni les remotes.
  ///
  /// Renvoie `null` si le workspace n'est pas la racine d'un dépôt Git.
  /// Lève [SpecGitException] si le statut ne peut pas être vérifié.
  Future<int?> countWorkspaceChanges(Directory workspaceDir) async =>
      (await countWorkspaceState(workspaceDir))?.changes;

  /// Comme [countWorkspaceChanges], en ajoutant les commits en avance
  /// (`ahead`) et en retard (`behind`) sur l'upstream, selon le dernier fetch.
  Future<GitWorkspaceCounts?> countWorkspaceState(
    Directory workspaceDir,
  ) async {
    final topRes = await _run(workspaceDir, _topLevelArgs);
    final topLevelPath = _readTopLevel(topRes);
    if (topLevelPath == null ||
        !_sameDirectoryPath(workspaceDir.path, topLevelPath)) {
      return null;
    }

    final stdout = _readPorcelainStatus(
      await _runPorcelainStatus(workspaceDir, includeBranch: true),
    );
    return stdout.length >= _isolateParseThresholdChars
        ? compute(_countPorcelainState, stdout)
        : _countPorcelainState(stdout);
  }

  static GitWorkspaceCounts _countPorcelainState(String stdout) {
    final parsed = parsePorcelainStatus(stdout);
    return (
      changes: parsed.changes.length,
      ahead: parsed.ahead,
      behind: parsed.behind,
    );
  }

  static String? _readTopLevel(GitCommandResult result) {
    if (result.isSuccess && result.stdout.trim().isNotEmpty) {
      return _normalizePath(result.stdout);
    }
    if (result.exitCode == 128 &&
        result.stderr.startsWith('fatal: not a git repository')) {
      return null;
    }
    throw SpecGitException(
      'Impossible de détecter le dépôt Git du workspace.',
      details: result.combinedOutput,
      exitCode: result.exitCode,
    );
  }

  Future<GitCommandResult> _runPorcelainStatus(
    Directory workspaceDir, {
    bool includeBranch = false,
  }) => _run(
    workspaceDir,
    ['status', '--porcelain=v1', if (includeBranch) '-b', '-uall'],
    environment: const {'GIT_OPTIONAL_LOCKS': '0'},
  );

  static String _readPorcelainStatus(GitCommandResult result) {
    if (!result.isSuccess) {
      throw SpecGitException(
        'Impossible de lire les changements Git du workspace.',
        details: result.combinedOutput,
        exitCode: result.exitCode,
      );
    }
    return result.stdout;
  }

  /// Inspecte complètement l'état Git du dossier [workspaceDir].
  Future<GitWorkspaceStatus> inspect(
    Directory workspaceDir, {
    int maxCommits = 20,
  }) async {
    final wsPath = _normalizePath(workspaceDir.path);
    final hasGitignore = SpecWorkspaceStore.gitignoreFileFor(
      workspaceDir,
    ).existsSync();
    final (versionRes, topRes) = await (
      _run(workspaceDir, const <String>['--version']),
      _run(workspaceDir, _topLevelArgs),
    ).wait;

    if (!versionRes.isSuccess) {
      return GitWorkspaceStatus(
        workspacePath: wsPath,
        stateKind: GitRepoStateKind.gitNotInstalled,
        hasGitignore: hasGitignore,
        errorMessage: versionRes.combinedOutput.isEmpty
            ? 'Exécutable git introuvable sur le PATH.'
            : versionRes.combinedOutput,
      );
    }
    final gitVersion = versionRes.stdout.trim();

    final topLevelPath = _readTopLevel(topRes);
    if (topLevelPath == null) {
      return GitWorkspaceStatus(
        workspacePath: wsPath,
        stateKind: GitRepoStateKind.notInitialized,
        gitVersion: gitVersion,
        hasGitignore: hasGitignore,
      );
    }

    if (!_sameDirectoryPath(wsPath, topLevelPath)) {
      return GitWorkspaceStatus(
        workspacePath: wsPath,
        stateKind: GitRepoStateKind.nestedInParentRepo,
        gitVersion: gitVersion,
        repoTopLevelPath: topLevelPath,
        hasGitignore: hasGitignore,
      );
    }

    final (
      statusRes,
      remotesRes,
      branchesRes,
      logRes,
      nameRes,
      emailRes,
    ) = await (
      _runPorcelainStatus(workspaceDir, includeBranch: true),
      _run(workspaceDir, const <String>['remote', '-v']),
      _run(
        workspaceDir,
        const <String>[
          'branch',
          '--format=%(HEAD)%09%(refname:short)%09%(upstream:short)%09%(contents:subject)',
        ],
      ),
      _run(
        workspaceDir,
        <String>[
          'log',
          '-n',
          '$maxCommits',
          '--date=iso-strict',
          '--format=%H%x1f%h%x1f%an%x1f%ae%x1f%aI%x1f%s',
        ],
      ),
      _run(workspaceDir, const <String>['config', '--get', 'user.name']),
      _run(workspaceDir, const <String>['config', '--get', 'user.email']),
    ).wait;

    final porcelainStatus = _readPorcelainStatus(statusRes);
    final parsedStatus = porcelainStatus.length >= _isolateParseThresholdChars
        ? await compute(parsePorcelainStatus, porcelainStatus)
        : parsePorcelainStatus(porcelainStatus);

    final remotes = remotesRes.isSuccess
        ? parseRemotes(remotesRes.stdout)
        : const <GitRemoteInfo>[];

    final branches = branchesRes.isSuccess
        ? parseBranches(branchesRes.stdout)
        : const <GitBranchInfo>[];

    final commits = logRes.isSuccess
        ? parseCommits(logRes.stdout)
        : const <GitCommitInfo>[];

    final identity = GitUserIdentity(
      name: nameRes.isSuccess ? nameRes.stdout.trim() : '',
      email: emailRes.isSuccess ? emailRes.stdout.trim() : '',
    );

    final hasCommits = !parsedStatus.isUnborn && commits.isNotEmpty;

    return GitWorkspaceStatus(
      workspacePath: wsPath,
      stateKind: GitRepoStateKind.ready,
      gitVersion: gitVersion,
      repoTopLevelPath: topLevelPath,
      currentBranch: parsedStatus.branch,
      isDetachedHead: parsedStatus.isDetachedHead,
      hasCommits: hasCommits,
      upstreamBranch: parsedStatus.upstream,
      aheadCount: parsedStatus.ahead,
      behindCount: parsedStatus.behind,
      changes: parsedStatus.changes,
      remotes: remotes,
      branches: branches,
      recentCommits: commits,
      identity: identity,
      hasGitignore: hasGitignore,
    );
  }

  /// Initialise un dépôt Git local dans [workspaceDir].
  ///
  /// Crée le `.gitignore` par défaut si demandé, configure optionnellement
  /// l'identité locale et le dépôt distant `origin`, puis crée un commit initial
  /// si [createInitialCommit] vaut `true`.
  Future<void> initRepository(
    Directory workspaceDir, {
    String initialBranch = 'main',
    String? remoteUrl,
    String remoteName = 'origin',
    bool ensureGitignore = true,
    bool createInitialCommit = false,
    String initialCommitMessage = 'chore: initialisation du workspace SuperSpecForge',
    String? userName,
    String? userEmail,
  }) async {
    final cleanBranch = initialBranch.trim().isEmpty
        ? 'main'
        : initialBranch.trim();
    if (!isValidBranchName(cleanBranch)) {
      throw SpecGitException(
        'Nom de branche initiale invalide : « $cleanBranch ».',
      );
    }

    if (!workspaceDir.existsSync()) {
      await workspaceDir.create(recursive: true);
    }
    if (ensureGitignore &&
        !SpecWorkspaceStore.gitignoreFileFor(workspaceDir).existsSync()) {
      await _workspaceStore.ensureGitignore(workspaceDir);
    }

    final initWithBranch = await _run(
      workspaceDir,
      <String>['init', '-b', cleanBranch],
    );
    if (!initWithBranch.isSuccess) {
      await _runOrThrow(
        workspaceDir,
        const <String>['init'],
        failureMessage: 'Échec de l’initialisation du dépôt Git.',
      );
      await _run(
        workspaceDir,
        <String>['symbolic-ref', 'HEAD', 'refs/heads/$cleanBranch'],
      );
    }

    if (userName != null &&
        userName.trim().isNotEmpty &&
        userEmail != null &&
        userEmail.trim().isNotEmpty) {
      await setUserIdentity(
        workspaceDir,
        name: userName.trim(),
        email: userEmail.trim(),
      );
    }

    final trimmedRemote = remoteUrl?.trim() ?? '';
    if (trimmedRemote.isNotEmpty) {
      await setRemote(
        workspaceDir,
        url: trimmedRemote,
        name: remoteName,
      );
    }

    if (createInitialCommit) {
      await stageAll(workspaceDir);
      final stagedCheck = await _run(
        workspaceDir,
        const <String>['diff', '--cached', '--quiet'],
      );
      // exitCode == 1 signifie qu'il existe bien des fichiers indexés à commiter.
      if (stagedCheck.exitCode != 0) {
        await commit(
          workspaceDir,
          message: initialCommitMessage.trim().isEmpty
              ? 'chore: initialisation du workspace SuperSpecForge'
              : initialCommitMessage.trim(),
        );
      }
    }
  }

  /// Génère le fichier `.gitignore` par défaut s'il n'existe pas encore.
  Future<void> ensureGitignore(Directory workspaceDir) =>
      _workspaceStore.ensureGitignore(workspaceDir);

  /// Configure localement `user.name` et `user.email` dans le dépôt.
  Future<void> setUserIdentity(
    Directory workspaceDir, {
    required String name,
    required String email,
  }) async {
    final cleanName = name.trim();
    final cleanEmail = email.trim();
    if (cleanName.isEmpty || cleanEmail.isEmpty) {
      throw const SpecGitException(
        'Le nom et l’adresse email Git sont requis.',
      );
    }
    await _runOrThrow(
      workspaceDir,
      <String>['config', 'user.name', cleanName],
      failureMessage: 'Impossible d’enregistrer git user.name.',
    );
    await _runOrThrow(
      workspaceDir,
      <String>['config', 'user.email', cleanEmail],
      failureMessage: 'Impossible d’enregistrer git user.email.',
    );
  }

  /// Ajoute ou met à jour l'URL du dépôt distant [name] (par défaut `origin`).
  Future<void> setRemote(
    Directory workspaceDir, {
    required String url,
    String name = 'origin',
  }) async {
    final cleanName = name.trim().isEmpty ? 'origin' : name.trim();
    final cleanUrl = url.trim();
    if (cleanUrl.isEmpty) {
      throw const SpecGitException('L’URL du dépôt distant est requise.');
    }
    final listRes = await _run(workspaceDir, const <String>['remote']);
    final existing = listRes.isSuccess
        ? listRes.stdout
              .split(RegExp(r'\r?\n'))
              .map((line) => line.trim())
              .where((line) => line.isNotEmpty)
              .toSet()
        : const <String>{};

    if (existing.contains(cleanName)) {
      await _runOrThrow(
        workspaceDir,
        <String>['remote', 'set-url', cleanName, cleanUrl],
        failureMessage: 'Impossible de mettre à jour le remote « $cleanName ».',
      );
    } else {
      await _runOrThrow(
        workspaceDir,
        <String>['remote', 'add', cleanName, cleanUrl],
        failureMessage: 'Impossible d’ajouter le remote « $cleanName ».',
      );
    }
  }

  /// Supprime le dépôt distant [name].
  Future<void> removeRemote(
    Directory workspaceDir, {
    String name = 'origin',
  }) async {
    await _runOrThrow(
      workspaceDir,
      <String>['remote', 'remove', name.trim()],
      failureMessage: 'Impossible de supprimer le remote « $name ».',
    );
  }

  /// Indexe tous les changements du workspace (`git add -A`).
  Future<void> stageAll(Directory workspaceDir) async {
    await _runOrThrow(
      workspaceDir,
      const <String>['add', '-A'],
      failureMessage: 'Impossible d’indexer les modifications.',
    );
  }

  /// Indexe un fichier précis (`git add -- <path>`).
  Future<void> stageFile(Directory workspaceDir, String path) async {
    await _runOrThrow(
      workspaceDir,
      <String>['add', '--', path],
      failureMessage: 'Impossible d’indexer « $path ».',
    );
  }

  /// Retire un fichier précis de l'index sans perdre ses modifications locales.
  Future<void> unstageFile(Directory workspaceDir, String path) async {
    final hasHead = (await _run(
      workspaceDir,
      const <String>['rev-parse', '--verify', 'HEAD'],
    )).isSuccess;
    if (hasHead) {
      await _runOrThrow(
        workspaceDir,
        <String>['reset', 'HEAD', '--', path],
        failureMessage: 'Impossible de désindexer « $path ».',
      );
    } else {
      await _runOrThrow(
        workspaceDir,
        <String>['rm', '--cached', '--', path],
        failureMessage: 'Impossible de désindexer « $path ».',
      );
    }
  }

  /// Retire tous les fichiers de l'index sans perdre les modifications locales.
  Future<void> unstageAll(Directory workspaceDir) async {
    final hasHead = (await _run(
      workspaceDir,
      const <String>['rev-parse', '--verify', 'HEAD'],
    )).isSuccess;
    if (hasHead) {
      await _runOrThrow(
        workspaceDir,
        const <String>['reset', 'HEAD'],
        failureMessage: 'Impossible de désindexer les fichiers.',
      );
    } else {
      await _runOrThrow(
        workspaceDir,
        const <String>['rm', '-r', '--cached', '--ignore-unmatch', '.'],
        failureMessage: 'Impossible de désindexer les fichiers.',
      );
    }
  }

  /// Annule les modifications locales d'un fichier (ou supprime un fichier non suivi).
  Future<void> discardFileChanges(
    Directory workspaceDir,
    GitFileStatus file,
  ) async {
    if (file.isUntracked) {
      final targetPath = _resolveSafeChildPath(workspaceDir, file.path);
      final targetFile = File(targetPath);
      if (await targetFile.exists()) {
        await targetFile.delete();
        return;
      }
      final targetDir = Directory(targetPath);
      if (await targetDir.exists()) {
        await targetDir.delete(recursive: true);
      }
      return;
    }
    if (file.isStaged) {
      await unstageFile(workspaceDir, file.path);
    }
    await _runOrThrow(
      workspaceDir,
      <String>['checkout', '--', file.path],
      failureMessage: 'Impossible d’annuler les modifications de « ${file.path} ».',
    );
  }

  /// Retourne le diff (ou l'aperçu d'un fichier non suivi) pour [file].
  Future<String> getFileDiff(
    Directory workspaceDir,
    GitFileStatus file,
  ) async {
    if (file.isUntracked) {
      final targetPath = _resolveSafeChildPath(workspaceDir, file.path);
      final f = File(targetPath);
      if (!await f.exists()) {
        return '(Fichier non suivi introuvable sur le disque)';
      }
      try {
        final stat = await f.stat();
        final builder = BytesBuilder(copy: false);
        var truncatedByBytes = false;
        await for (final chunk in f.openRead(0, maxPreviewBytes + 1)) {
          builder.add(chunk);
          if (builder.length > maxPreviewBytes) {
            truncatedByBytes = true;
            break;
          }
        }
        final bytes = builder.takeBytes();
        final sampleLen = bytes.length < 8192 ? bytes.length : 8192;
        for (var i = 0; i < sampleLen; i++) {
          if (bytes[i] == 0) {
            final sizeKb = (stat.size / 1024).toStringAsFixed(1);
            return '(Fichier binaire — aperçu textuel non disponible, $sizeKb Ko)';
          }
        }
        final decodedBytes = truncatedByBytes
            ? Uint8List.sublistView(bytes, 0, maxPreviewBytes)
            : bytes;
        final decoded = utf8.decode(decodedBytes, allowMalformed: true);
        final clipped = decoded.length > maxPreviewChars
            ? '${decoded.substring(0, maxPreviewChars)}\n… (tronqué)'
            : truncatedByBytes
            ? '$decoded\n… (tronqué)'
            : decoded;
        final buf = StringBuffer()
          ..writeln('--- /dev/null')
          ..writeln('+++ b/${file.path}');
        for (final line in LineSplitter.split(clipped)) {
          buf.writeln('+$line');
        }
        return buf.toString();
      } catch (e) {
        return '(Aperçu impossible : $e)';
      }
    }

    final parts = <String>[];
    if (file.isStaged) {
      final stagedRes = await _run(
        workspaceDir,
        <String>['diff', '--cached', '--', file.path],
      );
      if (stagedRes.isSuccess && stagedRes.stdout.trim().isNotEmpty) {
        parts.add(
          file.hasUnstagedChanges
              ? '# === Modifications indexées (staged) ===\n${stagedRes.stdout}'
              : stagedRes.stdout,
        );
      }
    }
    if (file.hasUnstagedChanges || parts.isEmpty) {
      final unstagedRes = await _run(
        workspaceDir,
        <String>['diff', '--', file.path],
      );
      if (unstagedRes.isSuccess && unstagedRes.stdout.trim().isNotEmpty) {
        parts.add(
          parts.isNotEmpty
              ? '# === Modifications non indexées ===\n${unstagedRes.stdout}'
              : unstagedRes.stdout,
        );
      }
    }
    final combined = parts.join('\n').trim();
    if (combined.isEmpty) return '(Aucune différence textuelle disponible)';
    if (combined.length > maxPreviewChars) {
      return '${combined.substring(0, maxPreviewChars)}\n… (diff tronqué)';
    }
    return combined;
  }

  /// Construit un résumé compact (`status` + `diff --stat` + extrait de diff)
  /// pour permettre à l'IA de suggérer un message de commit pertinent.
  Future<({String statusSummary, String diffExcerpt})> getCommitContextForAi(
    Directory workspaceDir,
  ) async {
    final (statusRes, stagedStatRes, unstagedStatRes) = await (
      _run(workspaceDir, const <String>['status', '--short', '-uall']),
      _run(workspaceDir, const <String>['diff', '--cached', '--stat']),
      _run(workspaceDir, const <String>['diff', '--stat']),
    ).wait;

    final statusLines = <String>[];
    final trackedPaths = <String>[];
    for (final rawLine in LineSplitter.split(statusRes.stdout)) {
      if (rawLine.trim().isEmpty) continue;
      statusLines.add(rawLine);
      if (trackedPaths.length < maxAiDiffFiles + 1 &&
          rawLine.length >= 4 &&
          !rawLine.startsWith('?? ')) {
        final rawPath = rawLine.substring(3);
        final renameIdx = rawPath.indexOf(' -> ');
        final extracted = renameIdx >= 0
            ? _unquoteGitPath(rawPath.substring(renameIdx + 4))
            : _unquoteGitPath(rawPath);
        if (extracted.isNotEmpty) trackedPaths.add(extracted);
      }
    }

    final statusBuf = StringBuffer();
    var includedLines = 0;
    for (final line in statusLines) {
      if (includedLines >= maxAiStatusLines ||
          statusBuf.length + line.length + 1 > maxAiStatusChars) {
        break;
      }
      if (includedLines > 0) statusBuf.writeln();
      statusBuf.write(line);
      includedLines++;
    }
    final remainingFiles = statusLines.length - includedLines;
    if (remainingFiles > 0) {
      statusBuf.write('\n… (+$remainingFiles autres fichiers)');
    }
    final statusSummary = statusBuf.toString().trim();

    final stagedStat = stagedStatRes.stdout.trim();
    final unstagedStat = unstagedStatRes.stdout.trim();
    final diffPathFilter = trackedPaths.length > maxAiDiffFiles
        ? <String>['--', ...trackedPaths.take(maxAiDiffFiles)]
        : const <String>[];

    var rawDiff = '';
    if (stagedStat.isNotEmpty) {
      final stagedDiffRes = await _run(
        workspaceDir,
        <String>['diff', '--cached', '--unified=2', ...diffPathFilter],
      );
      rawDiff = stagedDiffRes.stdout.trim();
    }
    if (rawDiff.isEmpty && unstagedStat.isNotEmpty) {
      final unstagedDiffRes = await _run(
        workspaceDir,
        <String>['diff', '--unified=2', ...diffPathFilter],
      );
      rawDiff = unstagedDiffRes.stdout.trim();
    }

    final diffBuf = StringBuffer();
    if (stagedStat.isNotEmpty) {
      diffBuf
        ..writeln('Statistiques (indexées) :')
        ..writeln(stagedStat)
        ..writeln();
    }
    if (unstagedStat.isNotEmpty) {
      diffBuf
        ..writeln('Statistiques (non indexées) :')
        ..writeln(unstagedStat)
        ..writeln();
    }
    if (rawDiff.isNotEmpty) {
      diffBuf
        ..writeln('Extrait du diff :')
        ..writeln(rawDiff);
    }
    var excerpt = diffBuf.toString().trim();
    if (excerpt.length > maxAiDiffChars) {
      excerpt = '${excerpt.substring(0, maxAiDiffChars)}\n… (diff tronqué)';
    }
    return (statusSummary: statusSummary, diffExcerpt: excerpt);
  }

  /// Enregistre un commit sur les fichiers indexés (ou sur tout le workspace si [stageAllChanges] vaut `true`).
  Future<GitCommandResult> commit(
    Directory workspaceDir, {
    required String message,
    bool stageAllChanges = false,
  }) async {
    final cleanMessage = message.trim();
    if (cleanMessage.isEmpty) {
      throw const SpecGitException('Le message de commit ne peut pas être vide.');
    }
    if (stageAllChanges) {
      await stageAll(workspaceDir);
    }
    final res = await _run(
      workspaceDir,
      <String>['commit', '-q', '-m', cleanMessage],
    );
    if (!res.isSuccess) {
      final out = res.combinedOutput;
      final hint =
          out.toLowerCase().contains('please tell me who you are') ||
              out.toLowerCase().contains('author identity unknown')
          ? 'Identité Git non configurée (user.name / user.email).'
          : 'Échec du commit Git.';
      throw SpecGitException(hint, details: out, exitCode: res.exitCode);
    }
    return res;
  }

  /// Pousse la branche courante vers [remote] (avec `-u` lorsque [setUpstream] vaut `true`).
  Future<GitCommandResult> push(
    Directory workspaceDir, {
    String remote = 'origin',
    String? branch,
    bool setUpstream = true,
  }) async {
    final cleanRemote = remote.trim().isEmpty ? 'origin' : remote.trim();
    final cleanBranch = branch?.trim() ?? '';
    final args = <String>[
      'push',
      if (setUpstream && cleanBranch.isNotEmpty) '-u',
      cleanRemote,
      if (cleanBranch.isNotEmpty) cleanBranch,
    ];
    return _runOrThrow(
      workspaceDir,
      args,
      failureMessage:
          'Échec du push vers « $cleanRemote ». Vérifiez vos accès SSH / Git Credential Manager ou synchronisez (Pull) d’abord.',
    );
  }

  /// Récupère et fusionne les commits distants depuis [remote].
  Future<GitCommandResult> pull(
    Directory workspaceDir, {
    String remote = 'origin',
    String? branch,
    bool rebase = false,
  }) async {
    final cleanRemote = remote.trim().isEmpty ? 'origin' : remote.trim();
    final cleanBranch = branch?.trim() ?? '';
    final args = <String>[
      'pull',
      if (rebase) '--rebase',
      cleanRemote,
      if (cleanBranch.isNotEmpty) cleanBranch,
    ];
    return _runOrThrow(
      workspaceDir,
      args,
      failureMessage:
          'Échec du pull depuis « $cleanRemote » (conflits éventuels ou accès distant indisponible).',
    );
  }

  /// Récupère les références distantes sans modifier la copie de travail (`git fetch --prune`).
  Future<GitCommandResult> fetch(
    Directory workspaceDir, {
    String remote = 'origin',
  }) async {
    final cleanRemote = remote.trim().isEmpty ? 'origin' : remote.trim();
    return _runOrThrow(
      workspaceDir,
      <String>['fetch', '--prune', cleanRemote],
      failureMessage: 'Échec de la synchronisation distante (fetch).',
    );
  }

  /// Crée une nouvelle branche locale [name] et bascule dessus si [checkout] vaut `true`.
  Future<void> createBranch(
    Directory workspaceDir, {
    required String name,
    bool checkout = true,
  }) async {
    final cleanName = name.trim();
    if (!isValidBranchName(cleanName)) {
      throw SpecGitException('Nom de branche invalide : « $cleanName ».');
    }
    final args = checkout
        ? <String>['checkout', '-b', cleanName]
        : <String>['branch', cleanName];
    await _runOrThrow(
      workspaceDir,
      args,
      failureMessage: 'Impossible de créer la branche « $cleanName ».',
    );
  }

  /// Bascule sur la branche locale [name].
  Future<void> checkoutBranch(Directory workspaceDir, String name) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw const SpecGitException('Le nom de la branche cible est requis.');
    }
    await _runOrThrow(
      workspaceDir,
      <String>['checkout', cleanName],
      failureMessage: 'Impossible de basculer sur la branche « $cleanName ».',
    );
  }

  /// Supprime la branche locale [name] (sauf si elle est active).
  Future<void> deleteBranch(
    Directory workspaceDir,
    String name, {
    bool force = false,
  }) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw const SpecGitException('Le nom de la branche à supprimer est requis.');
    }
    await _runOrThrow(
      workspaceDir,
      <String>['branch', force ? '-D' : '-d', cleanName],
      failureMessage: 'Impossible de supprimer la branche « $cleanName ».',
    );
  }

  /// Vérifie de façon conservatrice qu'un nom de branche Git est syntaxiquement valide.
  static bool isValidBranchName(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return false;
    if (trimmed.startsWith('-') ||
        trimmed.startsWith('.') ||
        trimmed.endsWith('.') ||
        trimmed.endsWith('/') ||
        trimmed.endsWith('.lock') ||
        trimmed.contains('..') ||
        trimmed.contains('//') ||
        trimmed.contains('@{')) {
      return false;
    }
    return !_invalidBranchCharsRe.hasMatch(trimmed);
  }

  /// Parse la sortie de `git status --porcelain=v1 -b`.
  @visibleForTesting
  static ({
    String branch,
    bool isDetachedHead,
    bool isUnborn,
    String? upstream,
    int ahead,
    int behind,
    List<GitFileStatus> changes,
  })
  parsePorcelainStatus(String stdout) {
    var branch = '';
    var isDetached = false;
    var isUnborn = false;
    String? upstream;
    var ahead = 0;
    var behind = 0;
    final changes = <GitFileStatus>[];

    for (final rawLine in LineSplitter.split(stdout)) {
      if (rawLine.isEmpty) continue;
      if (rawLine.startsWith('## ')) {
        final header = rawLine.substring(3).trim();
        if (header.startsWith('HEAD (no branch)')) {
          branch = 'HEAD';
          isDetached = true;
          continue;
        }
        final unbornMatch = _unbornHeaderRe.firstMatch(header);
        if (unbornMatch != null) {
          branch = unbornMatch.group(1)!.trim();
          isUnborn = true;
          continue;
        }

        // Format standard : local...upstream [ahead 2, behind 1]
        var refPart = header;
        final bracketStart = header.indexOf(' [');
        if (bracketStart >= 0 && header.endsWith(']')) {
          refPart = header.substring(0, bracketStart).trim();
          final meta = header.substring(bracketStart + 2, header.length - 1);
          final aheadMatch = _aheadRe.firstMatch(meta);
          final behindMatch = _behindRe.firstMatch(meta);
          if (aheadMatch != null) {
            ahead = int.tryParse(aheadMatch.group(1)!) ?? 0;
          }
          if (behindMatch != null) {
            behind = int.tryParse(behindMatch.group(1)!) ?? 0;
          }
        }
        final dotsIndex = refPart.indexOf('...');
        if (dotsIndex >= 0) {
          branch = refPart.substring(0, dotsIndex).trim();
          upstream = refPart.substring(dotsIndex + 3).trim();
        } else {
          branch = refPart.trim();
        }
        continue;
      }

      if (rawLine.length < 4) continue;
      final x = rawLine[0];
      final y = rawLine[1];
      final pathPart = rawLine.substring(3);
      String? originalPath;
      String filePath;
      final renameSep = pathPart.indexOf(' -> ');
      if ((x == 'R' || x == 'C' || y == 'R' || y == 'C') && renameSep >= 0) {
        originalPath = _unquoteGitPath(pathPart.substring(0, renameSep));
        filePath = _unquoteGitPath(pathPart.substring(renameSep + 4));
      } else {
        filePath = _unquoteGitPath(pathPart);
      }
      if (filePath.isEmpty) continue;
      changes.add(
        GitFileStatus(
          path: filePath,
          originalPath: originalPath,
          indexStatus: x,
          workTreeStatus: y,
        ),
      );
    }

    return (
      branch: branch,
      isDetachedHead: isDetached,
      isUnborn: isUnborn,
      upstream: upstream,
      ahead: ahead,
      behind: behind,
      changes: changes,
    );
  }

  /// Parse la sortie de `git remote -v`.
  @visibleForTesting
  static List<GitRemoteInfo> parseRemotes(String stdout) {
    final fetchByName = <String, String>{};
    final pushByName = <String, String>{};
    final order = <String>[];

    for (final rawLine in LineSplitter.split(stdout)) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      final match = _remoteLineRe.firstMatch(line);
      if (match == null) continue;
      final name = match.group(1)!;
      final url = match.group(2)!.trim();
      final kind = match.group(3)!;
      if (!order.contains(name)) order.add(name);
      if (kind == 'fetch') {
        fetchByName[name] = url;
      } else {
        pushByName[name] = url;
      }
    }

    return <GitRemoteInfo>[
      for (final name in order)
        GitRemoteInfo(
          name: name,
          fetchUrl: fetchByName[name] ?? pushByName[name] ?? '',
          pushUrl: pushByName[name] ?? fetchByName[name] ?? '',
        ),
    ];
  }

  /// Parse la sortie de `git branch --format=%(HEAD)%09%(refname:short)%09%(upstream:short)%09%(contents:subject)`.
  @visibleForTesting
  static List<GitBranchInfo> parseBranches(String stdout) {
    final branches = <GitBranchInfo>[];
    for (final rawLine in LineSplitter.split(stdout)) {
      if (rawLine.trim().isEmpty) continue;
      final parts = rawLine.split('\t');
      if (parts.length < 2) continue;
      final isCurrent = parts[0].trim() == '*';
      final name = parts[1].trim();
      if (name.isEmpty) continue;
      final upstream = parts.length >= 3 && parts[2].trim().isNotEmpty
          ? parts[2].trim()
          : null;
      final subject = parts.length >= 4 ? parts.sublist(3).join('\t').trim() : '';
      branches.add(
        GitBranchInfo(
          name: name,
          isCurrent: isCurrent,
          upstream: upstream,
          lastCommitSubject: subject,
        ),
      );
    }
    return branches;
  }

  /// Parse la sortie de `git log --format=%H%x1f%h%x1f%an%x1f%ae%x1f%aI%x1f%s`.
  @visibleForTesting
  static List<GitCommitInfo> parseCommits(String stdout) {
    final commits = <GitCommitInfo>[];
    for (final rawLine in LineSplitter.split(stdout)) {
      if (rawLine.trim().isEmpty) continue;
      final parts = rawLine.split('\x1f');
      if (parts.length < 6) continue;
      commits.add(
        GitCommitInfo(
          hash: parts[0].trim(),
          shortHash: parts[1].trim(),
          authorName: parts[2].trim(),
          authorEmail: parts[3].trim(),
          committedAt: DateTime.tryParse(parts[4].trim())?.toUtc(),
          subject: parts.sublist(5).join(' ').trim(),
        ),
      );
    }
    return commits;
  }

  static String _unquoteGitPath(String raw) {
    var trimmed = raw.trim();
    if (trimmed.length >= 2 && trimmed.startsWith('"') && trimmed.endsWith('"')) {
      trimmed = trimmed.substring(1, trimmed.length - 1);
      trimmed = trimmed
          .replaceAll(r'\"', '"')
          .replaceAll(r'\\', r'\');
    }
    return trimmed;
  }

  static String _normalizePath(String path) {
    var clean = path.trim().replaceAll('\\', '/');
    while (clean.length > 1 &&
        clean.endsWith('/') &&
        !(clean.length == 3 && clean[1] == ':')) {
      clean = clean.substring(0, clean.length - 1);
    }
    return clean;
  }

  static bool _sameDirectoryPath(String a, String b) {
    String canonical(String input) {
      var resolved = input;
      try {
        final dir = Directory(input);
        if (dir.existsSync()) {
          resolved = dir.resolveSymbolicLinksSync();
        }
      } catch (_) {
        // Repli sur le chemin normalisé si la résolution échoue.
      }
      final norm = _normalizePath(resolved);
      return Platform.isWindows ? norm.toLowerCase() : norm;
    }

    return canonical(a) == canonical(b);
  }

  static String _resolveSafeChildPath(Directory root, String relativeGitPath) {
    final sep = Platform.pathSeparator;
    final cleanRel = relativeGitPath
        .replaceAll('/', sep)
        .replaceAll('\\', sep);
    final rootNorm = _normalizePath(root.path);
    final candidate = '${root.path}$sep$cleanRel';
    final candidateNorm = _normalizePath(File(candidate).absolute.path);
    final rootCmp = Platform.isWindows ? rootNorm.toLowerCase() : rootNorm;
    final candCmp = Platform.isWindows
        ? candidateNorm.toLowerCase()
        : candidateNorm;
    if (candCmp == rootCmp || !candCmp.startsWith('$rootCmp/')) {
      throw SpecGitException(
        'Chemin de fichier hors du workspace : « $relativeGitPath ».',
      );
    }
    // Évite la traversée relative de répertoires.
    if (SpecStorageIo.fileNameOf(relativeGitPath) == '..' ||
        relativeGitPath.split('/').contains('..')) {
      throw SpecGitException(
        'Chemin de fichier invalide : « $relativeGitPath ».',
      );
    }
    return candidate;
  }
}
