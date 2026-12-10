/// Outils IA strictement en lecture seule permettant aux agents Three Amigos
/// d'explorer un ou plusieurs dossiers de code source locaux sur le PC
/// ([CodebaseReadToolExecutor]).
///
/// Inclut 5 outils d'exploration fichiers (`get_codebase_overview`,
/// `find_files`, `search_code`, `read_file_lines`, `get_file_outline`) et
/// 2 outils Git lecture seule (`get_git_log`, `get_git_diff`), protégés par :
/// - un sandboxing strict par résolution canonique (`resolveSymbolicLinksSync`),
/// - des exclusions d'arborescence (`node_modules`, `.dart_tool`, `build`…),
/// - une liste noire de fichiers secrets (`.env`, clés privées, credentials…),
/// - le rejet des fichiers binaires et des plafonds stricts de taille/lignes.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:super_container_layout/super_container_layout.dart';

import '../models/run/codebase_source_root.dart';

/// Déclarations, documentation et exécuteurs sécurisés des outils IA d'inspection
/// de code source local en lecture seule.
abstract final class CodebaseReadToolExecutor {
  /// Noms des 5 outils d'exploration de fichiers en lecture seule.
  static const Set<String> fileToolNames = <String>{
    'get_codebase_overview',
    'find_files',
    'search_code',
    'read_file_lines',
    'get_file_outline',
  };

  /// Noms des 2 outils Git en lecture seule.
  static const Set<String> gitToolNames = <String>{
    'get_git_log',
    'get_git_diff',
  };

  /// Ensemble complet des 7 outils lecture seule de code source.
  static const Set<String> allToolNames = <String>{
    ...fileToolNames,
    ...gitToolNames,
  };

  /// Nombre maximal de lignes retournées par un appel `read_file_lines`.
  static const int maxReadLines = 220;

  /// Plafond approximatif en caractères pour `read_file_lines` et `get_git_diff`.
  static const int maxOutputChars = 16000;

  /// Plafond de taille de fichier pour `search_code` (512 Ko).
  static const int maxSearchFileBytes = 512 * 1024;

  /// Plafond de taille de fichier pour `read_file_lines` / `get_file_outline` (2 Mo).
  static const int maxReadFileBytes = 2 * 1024 * 1024;

  /// Nombre maximal de fichiers scannés lors d'une traversée.
  static const int maxScannedFiles = 6000;

  /// Nombre maximal de lignes retournées par `get_git_diff`.
  static const int maxDiffLines = 250;

  /// Dossiers ignorés par défaut lors du parcours d'un codebase.
  static const Set<String> ignoredDirectoryNames = <String>{
    '.git',
    '.hg',
    '.svn',
    'node_modules',
    '.dart_tool',
    'build',
    'dist',
    'target',
    'bin',
    'obj',
    '.venv',
    'venv',
    '__pycache__',
    '.pytest_cache',
    '.mypy_cache',
    '.idea',
    '.vscode',
    '.gradle',
    'pods',
    'coverage',
    '.next',
    '.nuxt',
    '.turbo',
    '.cache',
    'out',
    '.angular',
    '.svelte-kit',
    'vendor',
  };

  /// Extensions binaires exclues de la lecture et de la recherche texte.
  static const Set<String> binaryExtensions = <String>{
    '.png',
    '.jpg',
    '.jpeg',
    '.gif',
    '.webp',
    '.bmp',
    '.ico',
    '.tif',
    '.tiff',
    '.psd',
    '.pdf',
    '.zip',
    '.tar',
    '.gz',
    '.tgz',
    '.bz2',
    '.xz',
    '.7z',
    '.rar',
    '.exe',
    '.dll',
    '.so',
    '.dylib',
    '.class',
    '.jar',
    '.war',
    '.ear',
    '.pyc',
    '.pyo',
    '.wasm',
    '.ttf',
    '.otf',
    '.woff',
    '.woff2',
    '.eot',
    '.mp3',
    '.wav',
    '.ogg',
    '.flac',
    '.mp4',
    '.mov',
    '.avi',
    '.mkv',
    '.webm',
    '.sqlite',
    '.sqlite3',
    '.db',
    '.lockb',
    '.a',
    '.lib',
    '.o',
    '.obj',
    '.pdb',
    '.bin',
    '.dat',
    '.apk',
    '.ipa',
    '.dmg',
    '.msi',
  };

  /// Manifestes caractéristiques permettant d'identifier la stack d'un dossier.
  static const Map<String, String> _stackManifests = <String, String>{
    'pubspec.yaml': 'Dart / Flutter',
    'package.json': 'Node.js / TypeScript / JavaScript',
    'tsconfig.json': 'TypeScript',
    'pom.xml': 'Java / Maven',
    'build.gradle': 'Java / Kotlin / Gradle',
    'build.gradle.kts': 'Kotlin / Gradle',
    'pyproject.toml': 'Python',
    'requirements.txt': 'Python',
    'go.mod': 'Go',
    'cargo.toml': 'Rust',
    'composer.json': 'PHP',
    'gemfile': 'Ruby',
    'dockerfile': 'Docker',
    'docker-compose.yml': 'Docker Compose',
    'docker-compose.yaml': 'Docker Compose',
    'makefile': 'Make',
  };

  /// Entrées courtes pour le guide système des outils IA.
  static const List<(String, String)> guideEntries = <(String, String)>[
    (
      'get_codebase_overview',
      'donne une vue d’ensemble d’un ou plusieurs dossiers de code locaux attachés (stack/manifestes détectés, arborescence profondeur 2–3, répartition des extensions, présence Git). À appeler en premier.',
    ),
    (
      'find_files',
      'liste ou recherche des fichiers dans un dossier source par sous-répertoire ou motif glob (`**/*.dart`, `**/auth*.ts`) en excluant build/node_modules et les fichiers secrets.',
    ),
    (
      'search_code',
      'recherche un texte ou une expression régulière dans le code source local (filtrable par `rootId`, `dirPath`, `glob`) et retourne `path:line` + extrait court.',
    ),
    (
      'read_file_lines',
      'lit une plage numérotée de lignes d’un fichier source (max 220 lignes par appel) pour inspecter l’implémentation exacte.',
    ),
    (
      'get_file_outline',
      'extrait rapidement la structure d’un fichier source (classes, interfaces, fonctions, méthodes, routes, tables) avec numéros de ligne avant lecture détaillée.',
    ),
    (
      'get_git_log',
      'consulte les derniers commits Git (lecture seule) d’un dépôt source attaché ou d’un fichier/dossier précis (utile pour diagnostiquer une régression ou l’historique récent).',
    ),
    (
      'get_git_diff',
      'inspecte en lecture seule le diff Git d’un commit précis (`commitSha`) ou les modifications locales en cours (borné en lignes, secrets exclus).',
    ),
  ];

  /// Déclarations [VibeToolDeclaration] des 7 outils lecture seule.
  static const List<VibeToolDeclaration> declarations = <VibeToolDeclaration>[
    VibeToolDeclaration(
      name: 'get_codebase_overview',
      description:
          'Vue d’ensemble rapide des dossiers de code source locaux attachés en lecture seule : racines disponibles, stack/manifestes détectés, arborescence résumée et répartition des extensions.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'rootId': <String, Object?>{
            'type': 'string',
            'description':
                'Identifiant optionnel d’une racine précise (si omis, résume toutes les racines attachées).',
          },
          'maxDepth': <String, Object?>{
            'type': 'integer',
            'description':
                'Profondeur d’arborescence (1 à 3, défaut 2).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'find_files',
      description:
          'Explore un dossier ou recherche des fichiers par motif glob (ex. `**/*.dart`, `src/**/*auth*.ts`) dans un dossier de code source attaché.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'rootId': <String, Object?>{
            'type': 'string',
            'description':
                'Identifiant de racine (requis si plusieurs dossiers sont attachés, optionnel s’il n’y en a qu’un).',
          },
          'dirPath': <String, Object?>{
            'type': 'string',
            'description':
                'Sous-dossier relatif optionnel dans la racine (ex. `lib/services`).',
          },
          'pattern': <String, Object?>{
            'type': 'string',
            'description':
                'Motif glob ou sous-chaîne de chemin optionnel (ex. `**/*controller*.dart` ou `*.sql`).',
          },
          'maxResults': <String, Object?>{
            'type': 'integer',
            'description': 'Nombre maximal de fichiers retournés (1..200, défaut 80).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'search_code',
      description:
          'Recherche texte ou regex (grep) dans le code source local attaché et retourne chemin relatif, numéro de ligne et extrait.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'query': <String, Object?>{
            'type': 'string',
            'description': 'Texte ou expression régulière à rechercher.',
          },
          'rootId': <String, Object?>{
            'type': 'string',
            'description':
                'Identifiant de racine optionnel (si omis, recherche dans toutes les racines attachées).',
          },
          'dirPath': <String, Object?>{
            'type': 'string',
            'description': 'Sous-dossier relatif optionnel à inspecter.',
          },
          'glob': <String, Object?>{
            'type': 'string',
            'description':
                'Filtre glob de fichiers optionnel (ex. `*.dart`, `src/**/*.ts`).',
          },
          'isRegex': <String, Object?>{
            'type': 'boolean',
            'description': 'Interprète `query` comme expression régulière (défaut false).',
          },
          'caseSensitive': <String, Object?>{
            'type': 'boolean',
            'description': 'Sensible à la casse (défaut false).',
          },
          'contextLines': <String, Object?>{
            'type': 'integer',
            'description':
                'Nombre de lignes de contexte avant/après chaque match (0..2, défaut 0).',
          },
          'maxMatches': <String, Object?>{
            'type': 'integer',
            'description': 'Nombre maximal d’occurrences retournées (1..80, défaut 40).',
          },
        },
        'required': <String>['query'],
      },
    ),
    VibeToolDeclaration(
      name: 'read_file_lines',
      description:
          'Lit une plage de lignes numérotées d’un fichier source en lecture seule (borné à 220 lignes / 16 Ko par appel).',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'rootId': <String, Object?>{
            'type': 'string',
            'description':
                'Identifiant de racine (optionnel s’il n’y a qu’une seule racine attachée).',
          },
          'path': <String, Object?>{
            'type': 'string',
            'description': 'Chemin relatif du fichier dans la racine.',
          },
          'startLine': <String, Object?>{
            'type': 'integer',
            'description': 'Ligne de début 1-based (défaut 1).',
          },
          'endLine': <String, Object?>{
            'type': 'integer',
            'description':
                'Ligne de fin inclusive 1-based (plafonnée à startLine + 219).',
          },
        },
        'required': <String>['path'],
      },
    ),
    VibeToolDeclaration(
      name: 'get_file_outline',
      description:
          'Liste rapidement les symboles structurants d’un fichier source (classes, interfaces, enums, fonctions, méthodes, routes, tables) avec leurs numéros de ligne.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'rootId': <String, Object?>{
            'type': 'string',
            'description':
                'Identifiant de racine (optionnel s’il n’y a qu’une seule racine attachée).',
          },
          'path': <String, Object?>{
            'type': 'string',
            'description': 'Chemin relatif du fichier dans la racine.',
          },
        },
        'required': <String>['path'],
      },
    ),
    VibeToolDeclaration(
      name: 'get_git_log',
      description:
          'Consulte l’historique Git récent (lecture seule) d’une racine Git attachée ou d’un fichier/dossier précis.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'rootId': <String, Object?>{
            'type': 'string',
            'description':
                'Identifiant de racine Git (optionnel s’il n’y a qu’une racine Git).',
          },
          'path': <String, Object?>{
            'type': 'string',
            'description': 'Chemin relatif optionnel d’un fichier ou sous-dossier.',
          },
          'limit': <String, Object?>{
            'type': 'integer',
            'description': 'Nombre maximal de commits retournés (1..30, défaut 15).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'get_git_diff',
      description:
          'Lit en lecture seule le diff Git d’un commit précis (`commitSha`) ou les modifications locales non commitées (borné à 250 lignes, secrets exclus).',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'rootId': <String, Object?>{
            'type': 'string',
            'description':
                'Identifiant de racine Git (optionnel s’il n’y a qu’une racine Git).',
          },
          'commitSha': <String, Object?>{
            'type': 'string',
            'description':
                'SHA hexadécimal (4..40 car.) ou `HEAD` / `HEAD~N` optionnel. Si omis, lit le diff local courant (`git diff HEAD`).',
          },
          'path': <String, Object?>{
            'type': 'string',
            'description': 'Chemin relatif optionnel d’un fichier ou sous-dossier.',
          },
        },
      },
    ),
  ];

  /// Construit la carte `nom → VibeToolHandler` des outils codebase pour
  /// intégration dans `SpecForgeToolRegistry`.
  static Map<String, VibeToolHandler> buildExecutors({
    required List<CodebaseSourceRoot> roots,
  }) {
    final validRoots = <CodebaseSourceRoot>[
      for (final root in roots)
        if (_resolveExistingRoot(root) != null) root,
    ];
    if (validRoots.isEmpty) {
      return <String, VibeToolHandler>{
        for (final name in allToolNames)
          name: (call) async => VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message: 'Aucun dossier de code source local valide n’est attaché.',
          ),
      };
    }
    return <String, VibeToolHandler>{
      'get_codebase_overview': (call) =>
          executeGetOverview(call: call, roots: validRoots),
      'find_files': (call) => executeFindFiles(call: call, roots: validRoots),
      'search_code': (call) => executeSearchCode(call: call, roots: validRoots),
      'read_file_lines': (call) =>
          executeReadFileLines(call: call, roots: validRoots),
      'get_file_outline': (call) =>
          executeGetFileOutline(call: call, roots: validRoots),
      'get_git_log': (call) => executeGetGitLog(call: call, roots: validRoots),
      'get_git_diff': (call) =>
          executeGetGitDiff(call: call, roots: validRoots),
    };
  }

  /// Formate un résumé concis pour l'affichage dans [VibeToolTrace], ou `null`
  /// si [result] ne concerne pas un outil codebase.
  static String? summarizeResult(VibeToolResult result) {
    final data = result.data;
    switch (result.name) {
      case 'get_codebase_overview':
        return '${data['rootCount'] ?? 0} dossier(s) analysé(s)';
      case 'find_files':
        return '${data['returnedCount'] ?? 0} fichier(s) trouvé(s)';
      case 'search_code':
        return '${data['returnedCount'] ?? 0} occurrence(s) (${data['scannedFiles'] ?? 0} fichiers)';
      case 'read_file_lines':
        final path = data['path'] ?? '';
        final start = data['startLine'] ?? 0;
        final end = data['endLine'] ?? 0;
        return '$path:$start-$end';
      case 'get_file_outline':
        return '${data['symbolCount'] ?? 0} symbole(s) dans ${data['path'] ?? ''}';
      case 'get_git_log':
        return '${data['commitCount'] ?? 0} commit(s) Git';
      case 'get_git_diff':
        final sha = data['commitSha'];
        return sha is String && sha.isNotEmpty
            ? 'Diff commit $sha'
            : 'Diff Git local';
      default:
        return null;
    }
  }

  /// Construit la liste des [VibeRegisteredTool] autorisés pour [roots].
  ///
  /// N'enregistre les outils Git que si au moins une racine valide possède un
  /// dépôt Git.
  static List<VibeRegisteredTool> buildTools({
    required List<CodebaseSourceRoot> roots,
    Set<String>? allowedNames,
  }) {
    final validRoots = <CodebaseSourceRoot>[
      for (final root in roots)
        if (_resolveExistingRoot(root) != null) root,
    ];
    if (validRoots.isEmpty) return const <VibeRegisteredTool>[];
    final hasAnyGit = validRoots.any(_isGitRoot);

    final byName = <String, VibeToolDeclaration>{
      for (final decl in declarations) decl.name: decl,
    };
    final result = <VibeRegisteredTool>[];

    void addTool(String name, VibeToolHandler handler) {
      if (allowedNames != null && !allowedNames.contains(name)) return;
      final decl = byName[name];
      if (decl == null) return;
      result.add(VibeRegisteredTool(declaration: decl, handler: handler));
    }

    addTool(
      'get_codebase_overview',
      (call) => executeGetOverview(call: call, roots: validRoots),
    );
    addTool(
      'find_files',
      (call) => executeFindFiles(call: call, roots: validRoots),
    );
    addTool(
      'search_code',
      (call) => executeSearchCode(call: call, roots: validRoots),
    );
    addTool(
      'read_file_lines',
      (call) => executeReadFileLines(call: call, roots: validRoots),
    );
    addTool(
      'get_file_outline',
      (call) => executeGetFileOutline(call: call, roots: validRoots),
    );

    if (hasAnyGit) {
      addTool(
        'get_git_log',
        (call) => executeGetGitLog(call: call, roots: validRoots),
      );
      addTool(
        'get_git_diff',
        (call) => executeGetGitDiff(call: call, roots: validRoots),
      );
    }

    return result;
  }

  /// Indique si [relativePath] désigne un fichier potentiellement sensible
  /// (variables d'environnement, clés privées, certificats, credentials) devant
  /// être strictement masqué des outils IA.
  static bool isSecretRelativePath(String relativePath) {
    final normalized = relativePath.replaceAll('\\', '/').trim();
    if (normalized.isEmpty) return false;
    final lower = normalized.toLowerCase();
    final segments = lower.split('/').where((s) => s.isNotEmpty).toList();
    if (segments.isEmpty) return false;

    if (segments.contains('.git') || segments.contains('.ssh')) {
      return true;
    }

    final fileName = segments.last;

    // Autorise explicitement les modèles d'exemple sans secrets réels.
    if (fileName == '.env.example' ||
        fileName == '.env.sample' ||
        fileName == '.env.template') {
      return false;
    }
    if (fileName == '.env' ||
        fileName.startsWith('.env.') ||
        fileName.endsWith('.env')) {
      return true;
    }

    const blockedExactNames = <String>{
      '.npmrc',
      '.pypirc',
      '.netrc',
      '.htpasswd',
      '.pgpass',
      'id_rsa',
      'id_ed25519',
      'id_ecdsa',
      'id_dsa',
      'master.key',
      'credentials.yml.enc',
      'kubeconfig',
      'google-services.json',
      'googleservice-info.plist',
      'secrets',
      'credentials',
    };
    if (blockedExactNames.contains(fileName)) return true;

    if (fileName.startsWith('id_rsa.') ||
        fileName.startsWith('id_ed25519.') ||
        fileName.startsWith('id_ecdsa.') ||
        fileName.startsWith('id_dsa.')) {
      return true;
    }

    const blockedExtensions = <String>{
      '.pem',
      '.key',
      '.p12',
      '.pfx',
      '.jks',
      '.keystore',
      '.kdbx',
      '.ppk',
      '.ovpn',
    };
    final ext = _extensionOf(fileName);
    if (blockedExtensions.contains(ext)) return true;

    // Fichiers de données/configuration portant un mot-clé de secret.
    const dataConfigExtensions = <String>{
      '',
      '.json',
      '.yaml',
      '.yml',
      '.toml',
      '.ini',
      '.properties',
      '.cfg',
      '.conf',
      '.xml',
      '.txt',
      '.secret',
      '.enc',
    };
    if (dataConfigExtensions.contains(ext)) {
      if (fileName.contains('secret') ||
          fileName.contains('credential') ||
          fileName.contains('private_key') ||
          fileName.contains('private-key') ||
          fileName.contains('service-account') ||
          fileName.contains('service_account') ||
          fileName.contains('apikey') ||
          fileName.contains('api_key') ||
          fileName.contains('api-key')) {
        return true;
      }
    }

    return false;
  }

  /// Exécute `get_codebase_overview`.
  static Future<VibeToolResult> executeGetOverview({
    required VibeToolCall call,
    required List<CodebaseSourceRoot> roots,
  }) async {
    final requestedRootId = (call.arguments['rootId'] as String?)?.trim() ?? '';
    final rawDepth = call.arguments['maxDepth'];
    final maxDepth = rawDepth is num ? rawDepth.toInt().clamp(1, 3) : 2;

    final targetRoots = requestedRootId.isEmpty
        ? roots
        : roots.where((r) => r.id == requestedRootId).toList();
    if (targetRoots.isEmpty) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message:
            'Racine "$requestedRootId" introuvable. Racines disponibles : ${roots.map((r) => r.id).join(', ')}.',
      );
    }

    final summaries = <Map<String, Object?>>[];
    for (final root in targetRoots) {
      final canonical = _resolveExistingRoot(root);
      if (canonical == null) continue;
      summaries.add(_buildRootOverview(root, canonical, maxDepth: maxDepth));
    }

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'ok': true,
        'rootCount': summaries.length,
        'roots': summaries,
      },
    );
  }

  /// Exécute `find_files`.
  static Future<VibeToolResult> executeFindFiles({
    required VibeToolCall call,
    required List<CodebaseSourceRoot> roots,
  }) async {
    final rootRes = _selectSingleRoot(
      roots: roots,
      requestedRootId: (call.arguments['rootId'] as String?)?.trim(),
      call: call,
    );
    if (rootRes.error != null) return rootRes.error!;
    final root = rootRes.root!;
    final canonicalRoot = _resolveExistingRoot(root);
    if (canonicalRoot == null) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Le dossier racine "${root.id}" est inaccessible sur le disque.',
      );
    }

    final dirPath = (call.arguments['dirPath'] as String?)?.trim() ?? '';
    final pattern = (call.arguments['pattern'] as String?)?.trim() ?? '';
    final rawMax = call.arguments['maxResults'];
    final maxResults = rawMax is num ? rawMax.toInt().clamp(1, 200) : 80;

    final safeDir = _resolveSafeDirectory(
      canonicalRoot: canonicalRoot,
      relativeDirPath: dirPath,
    );
    if (safeDir.error != null) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: safeDir.error!,
      );
    }

    final matcher = pattern.isEmpty ? null : _compileGlobOrContains(pattern);
    final files = <Map<String, Object?>>[];
    var scanned = 0;
    var truncated = false;

    for (final entry in _walkFiles(
      canonicalRoot: canonicalRoot,
      startDir: Directory(safeDir.canonicalPath!),
    )) {
      scanned++;
      if (scanned > maxScannedFiles) {
        truncated = true;
        break;
      }
      if (matcher != null && !matcher(entry.relativePath)) continue;
      if (files.length >= maxResults) {
        truncated = true;
        break;
      }
      files.add(<String, Object?>{
        'path': entry.relativePath,
        'bytes': entry.bytes,
      });
    }

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'ok': true,
        'rootId': root.id,
        'label': root.label,
        if (dirPath.isNotEmpty) 'dirPath': _toPosix(dirPath),
        if (pattern.isNotEmpty) 'pattern': pattern,
        'returnedCount': files.length,
        'truncated': truncated,
        'files': files,
      },
    );
  }

  /// Exécute `search_code`.
  static Future<VibeToolResult> executeSearchCode({
    required VibeToolCall call,
    required List<CodebaseSourceRoot> roots,
  }) async {
    final query = (call.arguments['query'] as String?)?.trim() ?? '';
    if (query.isEmpty) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Paramètre "query" requis et non vide.',
      );
    }

    final requestedRootId = (call.arguments['rootId'] as String?)?.trim() ?? '';
    final dirPath = (call.arguments['dirPath'] as String?)?.trim() ?? '';
    final glob = (call.arguments['glob'] as String?)?.trim() ?? '';
    final isRegex = call.arguments['isRegex'] == true;
    final caseSensitive = call.arguments['caseSensitive'] == true;
    final rawContext = call.arguments['contextLines'];
    final contextLines = rawContext is num ? rawContext.toInt().clamp(0, 2) : 0;
    final rawMax = call.arguments['maxMatches'];
    final maxMatches = rawMax is num ? rawMax.toInt().clamp(1, 80) : 40;

    RegExp? regex;
    if (isRegex) {
      try {
        regex = RegExp(query, caseSensitive: caseSensitive);
      } on FormatException catch (e) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: 'Expression régulière invalide : ${e.message}',
        );
      }
    }
    final needleLower = caseSensitive ? query : query.toLowerCase();
    final globMatcher = glob.isEmpty ? null : _compileGlobOrContains(glob);

    final targetRoots = requestedRootId.isEmpty
        ? roots
        : roots.where((r) => r.id == requestedRootId).toList();
    if (targetRoots.isEmpty) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message:
            'Racine "$requestedRootId" introuvable. Racines disponibles : ${roots.map((r) => r.id).join(', ')}.',
      );
    }

    final matches = <Map<String, Object?>>[];
    var scannedFiles = 0;
    var truncated = false;

    for (final root in targetRoots) {
      if (truncated) break;
      final canonicalRoot = _resolveExistingRoot(root);
      if (canonicalRoot == null) continue;

      final safeDir = _resolveSafeDirectory(
        canonicalRoot: canonicalRoot,
        relativeDirPath: dirPath,
      );
      if (safeDir.error != null) {
        if (targetRoots.length == 1) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message: safeDir.error!,
          );
        }
        continue;
      }

      for (final entry in _walkFiles(
        canonicalRoot: canonicalRoot,
        startDir: Directory(safeDir.canonicalPath!),
      )) {
        if (truncated) break;
        scannedFiles++;
        if (scannedFiles > maxScannedFiles) {
          truncated = true;
          break;
        }
        if (globMatcher != null && !globMatcher(entry.relativePath)) continue;
        if (entry.bytes > maxSearchFileBytes) continue;
        if (_isLikelyBinaryFile(entry.file, entry.relativePath)) continue;

        final text = _tryReadUtf8(entry.file);
        if (text == null) continue;

        final lines = const LineSplitter().convert(text);
        for (var i = 0; i < lines.length; i++) {
          final line = lines[i];
          final hit = regex != null
              ? regex.hasMatch(line)
              : (caseSensitive
                    ? line.contains(query)
                    : line.toLowerCase().contains(needleLower));
          if (!hit) continue;

          if (matches.length >= maxMatches) {
            truncated = true;
            break;
          }

          final matchObj = <String, Object?>{
            'rootId': root.id,
            'path': entry.relativePath,
            'line': i + 1,
            'text': _truncateLine(line, 200),
          };
          if (contextLines > 0) {
            final before = <String>[];
            for (var b = (i - contextLines).clamp(0, i); b < i; b++) {
              before.add('${b + 1}: ${_truncateLine(lines[b], 180)}');
            }
            final after = <String>[];
            final endIdx = (i + contextLines).clamp(i, lines.length - 1);
            for (var a = i + 1; a <= endIdx; a++) {
              after.add('${a + 1}: ${_truncateLine(lines[a], 180)}');
            }
            if (before.isNotEmpty) matchObj['before'] = before;
            if (after.isNotEmpty) matchObj['after'] = after;
          }
          matches.add(matchObj);
        }
      }
    }

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'ok': true,
        'query': query,
        'returnedCount': matches.length,
        'scannedFiles': scannedFiles,
        'truncated': truncated,
        'matches': matches,
      },
    );
  }

  /// Exécute `read_file_lines`.
  static Future<VibeToolResult> executeReadFileLines({
    required VibeToolCall call,
    required List<CodebaseSourceRoot> roots,
  }) async {
    final rawPath = (call.arguments['path'] as String?)?.trim() ?? '';
    if (rawPath.isEmpty) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Paramètre "path" requis.',
      );
    }

    final rootRes = _selectSingleRoot(
      roots: roots,
      requestedRootId: (call.arguments['rootId'] as String?)?.trim(),
      call: call,
    );
    if (rootRes.error != null) return rootRes.error!;
    final root = rootRes.root!;
    final canonicalRoot = _resolveExistingRoot(root);
    if (canonicalRoot == null) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Le dossier racine "${root.id}" est inaccessible sur le disque.',
      );
    }

    final safeFile = _resolveSafeFile(
      canonicalRoot: canonicalRoot,
      relativeFilePath: rawPath,
    );
    if (safeFile.error != null) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: safeFile.error!,
      );
    }

    final file = File(safeFile.canonicalPath!);
    final stat = file.statSync();
    if (stat.size > maxReadFileBytes) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message:
            'Fichier trop volumineux (${stat.size} octets, max $maxReadFileBytes octets).',
      );
    }
    if (_isLikelyBinaryFile(file, safeFile.relativePath!)) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message:
            'Fichier binaire non lisible en texte : "${safeFile.relativePath}".',
      );
    }

    final text = _tryReadUtf8(file);
    if (text == null) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message:
            'Impossible de décoder le fichier en UTF-8 : "${safeFile.relativePath}".',
      );
    }

    final lines = const LineSplitter().convert(text);
    final totalLines = lines.length;
    final rawStart = call.arguments['startLine'];
    final startLine = rawStart is num
        ? rawStart.toInt().clamp(1, totalLines == 0 ? 1 : totalLines)
        : 1;
    final rawEnd = call.arguments['endLine'];
    final requestedEnd = rawEnd is num
        ? rawEnd.toInt()
        : (startLine + maxReadLines - 1);
    final maxAllowedEnd = startLine + maxReadLines - 1;
    final clampedEnd = totalLines == 0
        ? 0
        : requestedEnd.clamp(startLine, totalLines).clamp(startLine, maxAllowedEnd);

    final buf = StringBuffer();
    var actualEnd = startLine - 1;
    var truncatedByChars = false;
    for (var lineNum = startLine; lineNum <= clampedEnd; lineNum++) {
      final formatted = '$lineNum: ${lines[lineNum - 1]}\n';
      if (buf.length + formatted.length > maxOutputChars && buf.isNotEmpty) {
        truncatedByChars = true;
        break;
      }
      buf.write(formatted);
      actualEnd = lineNum;
    }

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'ok': true,
        'rootId': root.id,
        'path': safeFile.relativePath,
        'totalLines': totalLines,
        'startLine': totalLines == 0 ? 0 : startLine,
        'endLine': totalLines == 0 ? 0 : actualEnd,
        'hasMore': actualEnd < totalLines,
        if (truncatedByChars) 'truncatedBySize': true,
        'content': buf.toString(),
      },
    );
  }

  /// Exécute `get_file_outline`.
  static Future<VibeToolResult> executeGetFileOutline({
    required VibeToolCall call,
    required List<CodebaseSourceRoot> roots,
  }) async {
    final rawPath = (call.arguments['path'] as String?)?.trim() ?? '';
    if (rawPath.isEmpty) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Paramètre "path" requis.',
      );
    }

    final rootRes = _selectSingleRoot(
      roots: roots,
      requestedRootId: (call.arguments['rootId'] as String?)?.trim(),
      call: call,
    );
    if (rootRes.error != null) return rootRes.error!;
    final root = rootRes.root!;
    final canonicalRoot = _resolveExistingRoot(root);
    if (canonicalRoot == null) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Le dossier racine "${root.id}" est inaccessible sur le disque.',
      );
    }

    final safeFile = _resolveSafeFile(
      canonicalRoot: canonicalRoot,
      relativeFilePath: rawPath,
    );
    if (safeFile.error != null) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: safeFile.error!,
      );
    }

    final file = File(safeFile.canonicalPath!);
    final stat = file.statSync();
    if (stat.size > maxReadFileBytes) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Fichier trop volumineux pour extraire l’outline.',
      );
    }
    if (_isLikelyBinaryFile(file, safeFile.relativePath!)) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Fichier binaire non supporté pour l’outline.',
      );
    }

    final text = _tryReadUtf8(file);
    if (text == null) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Impossible de lire le fichier en UTF-8.',
      );
    }

    final lines = const LineSplitter().convert(text);
    final ext = _extensionOf(safeFile.relativePath!.toLowerCase());
    final symbols = _extractOutlineSymbols(lines, ext);

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'ok': true,
        'rootId': root.id,
        'path': safeFile.relativePath,
        'totalLines': lines.length,
        'symbolCount': symbols.length,
        'symbols': symbols,
      },
    );
  }

  /// Exécute `get_git_log` (lecture seule).
  static Future<VibeToolResult> executeGetGitLog({
    required VibeToolCall call,
    required List<CodebaseSourceRoot> roots,
  }) async {
    final gitRoots = roots.where(_isGitRoot).toList();
    if (gitRoots.isEmpty) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Aucun dossier source attaché ne contient de dépôt Git.',
      );
    }

    final rootRes = _selectSingleRoot(
      roots: gitRoots,
      requestedRootId: (call.arguments['rootId'] as String?)?.trim(),
      call: call,
    );
    if (rootRes.error != null) return rootRes.error!;
    final root = rootRes.root!;
    final canonicalRoot = _resolveExistingRoot(root);
    if (canonicalRoot == null) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Racine Git "${root.id}" inaccessible.',
      );
    }

    final rawPath = (call.arguments['path'] as String?)?.trim() ?? '';
    String? safeRelPath;
    if (rawPath.isNotEmpty) {
      final check = _resolveSafeEntity(
        canonicalRoot: canonicalRoot,
        relativePath: rawPath,
      );
      if (check.error != null) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: check.error!,
        );
      }
      safeRelPath = check.relativePath;
    }

    final rawLimit = call.arguments['limit'];
    final limit = rawLimit is num ? rawLimit.toInt().clamp(1, 30) : 15;

    final args = <String>[
      'log',
      '-n',
      '$limit',
      '--date=short',
      '--pretty=format:%H%x1f%h%x1f%ad%x1f%an%x1f%s',
      if (safeRelPath != null) ...<String>['--', safeRelPath],
    ];

    final proc = await _runGitReadOnly(canonicalRoot, args);
    if (proc.error != null) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: proc.error!,
      );
    }

    final commits = <Map<String, Object?>>[];
    for (final line in const LineSplitter().convert(proc.stdout)) {
      if (line.trim().isEmpty) continue;
      final parts = line.split('\x1f');
      if (parts.length < 5) continue;
      commits.add(<String, Object?>{
        'sha': parts[0],
        'shortSha': parts[1],
        'date': parts[2],
        'author': parts[3],
        'subject': parts[4],
      });
    }

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'ok': true,
        'rootId': root.id,
        'path': ?safeRelPath,
        'commitCount': commits.length,
        'commits': commits,
      },
    );
  }

  /// Exécute `get_git_diff` (lecture seule, anti-injection, secrets filtrés).
  static Future<VibeToolResult> executeGetGitDiff({
    required VibeToolCall call,
    required List<CodebaseSourceRoot> roots,
  }) async {
    final gitRoots = roots.where(_isGitRoot).toList();
    if (gitRoots.isEmpty) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Aucun dossier source attaché ne contient de dépôt Git.',
      );
    }

    final rootRes = _selectSingleRoot(
      roots: gitRoots,
      requestedRootId: (call.arguments['rootId'] as String?)?.trim(),
      call: call,
    );
    if (rootRes.error != null) return rootRes.error!;
    final root = rootRes.root!;
    final canonicalRoot = _resolveExistingRoot(root);
    if (canonicalRoot == null) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Racine Git "${root.id}" inaccessible.',
      );
    }

    final commitSha = (call.arguments['commitSha'] as String?)?.trim() ?? '';
    if (commitSha.isNotEmpty && !_isSafeGitRef(commitSha)) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message:
            'Référence Git invalide : "$commitSha" (attendu : SHA hexadécimal 4..40 caractères ou HEAD[~N]).',
      );
    }

    final rawPath = (call.arguments['path'] as String?)?.trim() ?? '';
    String? safeRelPath;
    if (rawPath.isNotEmpty) {
      final check = _resolveSafeEntity(
        canonicalRoot: canonicalRoot,
        relativePath: rawPath,
      );
      if (check.error != null) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: check.error!,
        );
      }
      safeRelPath = check.relativePath;
    }

    final args = commitSha.isNotEmpty
        ? <String>[
            'show',
            '--no-color',
            '--stat',
            '--patch',
            commitSha,
            if (safeRelPath != null) ...<String>['--', safeRelPath],
          ]
        : <String>[
            'diff',
            '--no-color',
            'HEAD',
            if (safeRelPath != null) ...<String>['--', safeRelPath],
          ];

    final proc = await _runGitReadOnly(canonicalRoot, args);
    if (proc.error != null) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: proc.error!,
      );
    }

    final filtered = _sanitizeAndTruncateDiff(proc.stdout);
    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'ok': true,
        'rootId': root.id,
        if (commitSha.isNotEmpty) 'commitSha': commitSha,
        'path': ?safeRelPath,
        'truncated': filtered.truncated,
        if (filtered.redactedSecretFiles > 0)
          'redactedSecretFiles': filtered.redactedSecretFiles,
        'diff': filtered.content,
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Helpers internes de sécurité, parcours et parsing
  // ---------------------------------------------------------------------------

  static ({CodebaseSourceRoot? root, VibeToolResult? error}) _selectSingleRoot({
    required List<CodebaseSourceRoot> roots,
    required String? requestedRootId,
    required VibeToolCall call,
  }) {
    if (roots.isEmpty) {
      return (
        root: null,
        error: VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: 'Aucun dossier de code source attaché.',
        ),
      );
    }
    final trimmed = requestedRootId?.trim() ?? '';
    if (trimmed.isEmpty) {
      if (roots.length == 1) {
        return (root: roots.first, error: null);
      }
      return (
        root: null,
        error: VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message:
              'Plusieurs dossiers sont attachés ; précise "rootId" parmi : ${roots.map((r) => r.id).join(', ')}.',
        ),
      );
    }
    for (final root in roots) {
      if (root.id == trimmed) {
        return (root: root, error: null);
      }
    }
    return (
      root: null,
      error: VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message:
            'Racine "$trimmed" introuvable. Racines disponibles : ${roots.map((r) => r.id).join(', ')}.',
      ),
    );
  }

  static String? _resolveExistingRoot(CodebaseSourceRoot root) {
    try {
      final dir = Directory(root.path.trim());
      if (!dir.existsSync()) return null;
      return dir.resolveSymbolicLinksSync();
    } catch (_) {
      return null;
    }
  }

  static bool _isGitRoot(CodebaseSourceRoot root) {
    final canonical = _resolveExistingRoot(root);
    if (canonical == null) return false;
    final gitPath = '$canonical${Platform.pathSeparator}.git';
    return Directory(gitPath).existsSync() || File(gitPath).existsSync();
  }

  static ({String? canonicalPath, String? relativePath, String? error})
  _resolveSafeDirectory({
    required String canonicalRoot,
    required String relativeDirPath,
  }) {
    final trimmed = relativeDirPath.trim();
    if (trimmed.isEmpty || trimmed == '.' || trimmed == './') {
      return (canonicalPath: canonicalRoot, relativePath: '', error: null);
    }
    final sanitizedError = _validateRelativeInput(trimmed);
    if (sanitizedError != null) {
      return (canonicalPath: null, relativePath: null, error: sanitizedError);
    }
    final joined =
        '$canonicalRoot${Platform.pathSeparator}${_toNativeSep(trimmed)}';
    final dir = Directory(joined);
    if (!dir.existsSync()) {
      return (
        canonicalPath: null,
        relativePath: null,
        error: 'Sous-dossier introuvable : "$trimmed".',
      );
    }
    late final String resolved;
    try {
      resolved = dir.resolveSymbolicLinksSync();
    } catch (_) {
      return (
        canonicalPath: null,
        relativePath: null,
        error: 'Sous-dossier inaccessible : "$trimmed".',
      );
    }
    if (!_isInsideRoot(canonicalRoot, resolved)) {
      return (
        canonicalPath: null,
        relativePath: null,
        error: 'Accès refusé : le chemin sort du dossier autorisé.',
      );
    }
    final rel = _relativePosix(canonicalRoot, resolved);
    if (rel.isNotEmpty && isSecretRelativePath(rel)) {
      return (
        canonicalPath: null,
        relativePath: null,
        error: 'Accès refusé : dossier sensible protégé.',
      );
    }
    return (canonicalPath: resolved, relativePath: rel, error: null);
  }

  static ({String? canonicalPath, String? relativePath, String? error})
  _resolveSafeFile({
    required String canonicalRoot,
    required String relativeFilePath,
  }) {
    final trimmed = relativeFilePath.trim();
    final sanitizedError = _validateRelativeInput(trimmed);
    if (sanitizedError != null) {
      return (canonicalPath: null, relativePath: null, error: sanitizedError);
    }
    if (isSecretRelativePath(trimmed)) {
      return (
        canonicalPath: null,
        relativePath: null,
        error:
            'Accès refusé : fichier sensible / secret protégé ("${_toPosix(trimmed)}").',
      );
    }
    final joined =
        '$canonicalRoot${Platform.pathSeparator}${_toNativeSep(trimmed)}';
    final file = File(joined);
    if (!file.existsSync()) {
      return (
        canonicalPath: null,
        relativePath: null,
        error: 'Fichier introuvable : "${_toPosix(trimmed)}".',
      );
    }
    late final String resolved;
    try {
      resolved = file.resolveSymbolicLinksSync();
    } catch (_) {
      return (
        canonicalPath: null,
        relativePath: null,
        error: 'Fichier inaccessible : "${_toPosix(trimmed)}".',
      );
    }
    if (!_isInsideRoot(canonicalRoot, resolved)) {
      return (
        canonicalPath: null,
        relativePath: null,
        error:
            'Accès refusé : le chemin résolu sort du dossier source autorisé.',
      );
    }
    final rel = _relativePosix(canonicalRoot, resolved);
    if (isSecretRelativePath(rel)) {
      return (
        canonicalPath: null,
        relativePath: null,
        error: 'Accès refusé : fichier sensible / secret protégé ("$rel").',
      );
    }
    return (canonicalPath: resolved, relativePath: rel, error: null);
  }

  static ({String? canonicalPath, String? relativePath, String? error})
  _resolveSafeEntity({
    required String canonicalRoot,
    required String relativePath,
  }) {
    final trimmed = relativePath.trim();
    final sanitizedError = _validateRelativeInput(trimmed);
    if (sanitizedError != null) {
      return (canonicalPath: null, relativePath: null, error: sanitizedError);
    }
    if (isSecretRelativePath(trimmed)) {
      return (
        canonicalPath: null,
        relativePath: null,
        error: 'Accès refusé : chemin sensible / secret protégé.',
      );
    }
    final joined =
        '$canonicalRoot${Platform.pathSeparator}${_toNativeSep(trimmed)}';
    final type = FileSystemEntity.typeSync(joined, followLinks: true);
    if (type == FileSystemEntityType.notFound) {
      return (
        canonicalPath: null,
        relativePath: null,
        error: 'Chemin introuvable : "${_toPosix(trimmed)}".',
      );
    }
    late final String resolved;
    try {
      resolved = type == FileSystemEntityType.directory
          ? Directory(joined).resolveSymbolicLinksSync()
          : File(joined).resolveSymbolicLinksSync();
    } catch (_) {
      return (
        canonicalPath: null,
        relativePath: null,
        error: 'Chemin inaccessible : "${_toPosix(trimmed)}".',
      );
    }
    if (!_isInsideRoot(canonicalRoot, resolved)) {
      return (
        canonicalPath: null,
        relativePath: null,
        error: 'Accès refusé : le chemin sort du dossier source autorisé.',
      );
    }
    final rel = _relativePosix(canonicalRoot, resolved);
    if (isSecretRelativePath(rel)) {
      return (
        canonicalPath: null,
        relativePath: null,
        error: 'Accès refusé : chemin sensible / secret protégé.',
      );
    }
    return (canonicalPath: resolved, relativePath: rel, error: null);
  }

  static String? _validateRelativeInput(String path) {
    if (path.isEmpty) return 'Chemin relatif requis.';
    if (path.contains('\x00')) return 'Chemin invalide.';
    final posix = path.replaceAll('\\', '/');
    if (posix.startsWith('/') || RegExp(r'^[a-zA-Z]:').hasMatch(posix)) {
      return 'Accès refusé : seuls les chemins relatifs à la racine sont autorisés.';
    }
    final segments = posix.split('/');
    for (final segment in segments) {
      if (segment == '..') {
        return 'Accès refusé : la traversée parente ".." est interdite.';
      }
    }
    return null;
  }

  static bool _isInsideRoot(String canonicalRoot, String canonicalCandidate) {
    final sep = Platform.pathSeparator;
    final normRoot = _stripTrailingSep(canonicalRoot);
    final normCandidate = _stripTrailingSep(canonicalCandidate);
    if (Platform.isWindows) {
      final r = normRoot.toLowerCase();
      final c = normCandidate.toLowerCase();
      return c == r || c.startsWith('$r$sep');
    }
    return normCandidate == normRoot || normCandidate.startsWith('$normRoot$sep');
  }

  static String _relativePosix(String canonicalRoot, String canonicalTarget) {
    final normRoot = _stripTrailingSep(canonicalRoot);
    final normTarget = _stripTrailingSep(canonicalTarget);
    if (normTarget.length <= normRoot.length) return '';
    var sub = normTarget.substring(normRoot.length);
    if (sub.startsWith(Platform.pathSeparator)) {
      sub = sub.substring(1);
    }
    return sub.replaceAll('\\', '/');
  }

  static String _stripTrailingSep(String path) {
    var p = path;
    while (p.length > 3 && (p.endsWith('\\') || p.endsWith('/'))) {
      p = p.substring(0, p.length - 1);
    }
    return p;
  }

  static String _toNativeSep(String posix) =>
      posix.replaceAll('/', Platform.pathSeparator).replaceAll('\\', Platform.pathSeparator);

  static String _toPosix(String p) => p.replaceAll('\\', '/');

  static String _extensionOf(String fileName) {
    final dot = fileName.lastIndexOf('.');
    if (dot <= 0) return '';
    return fileName.substring(dot).toLowerCase();
  }

  static Map<String, Object?> _buildRootOverview(
    CodebaseSourceRoot root,
    String canonicalRoot, {
    required int maxDepth,
  }) {
    final detectedStacks = <String>{};
    final rootManifests = <String>[];
    final extensionCounts = <String, int>{};
    final treeEntries = <String>[];
    var fileCount = 0;
    var treeTruncated = false;

    final rootDir = Directory(canonicalRoot);
    List<FileSystemEntity> topEntries;
    try {
      topEntries = rootDir.listSync(followLinks: false);
    } catch (_) {
      topEntries = const <FileSystemEntity>[];
    }
    for (final entity in topEntries) {
      final name = _baseName(entity.path);
      final lower = name.toLowerCase();
      if (entity is File) {
        if (isSecretRelativePath(name)) continue;
        if (_stackManifests.containsKey(lower)) {
          detectedStacks.add(_stackManifests[lower]!);
          rootManifests.add(name);
        } else if (lower.endsWith('.csproj') || lower.endsWith('.sln')) {
          detectedStacks.add('.NET / C#');
          rootManifests.add(name);
        } else if (lower == 'readme.md' || lower == 'readme') {
          rootManifests.add(name);
        }
      }
    }

    void walkTree(Directory dir, int depth) {
      if (depth > maxDepth) return;
      List<FileSystemEntity> children;
      try {
        children = dir.listSync(followLinks: false);
      } catch (_) {
        return;
      }
      children.sort(
        (a, b) => _baseName(a.path).toLowerCase().compareTo(
          _baseName(b.path).toLowerCase(),
        ),
      );
      for (final child in children) {
        final name = _baseName(child.path);
        if (child is Link) continue;
        if (child is Directory) {
          if (ignoredDirectoryNames.contains(name.toLowerCase())) continue;
          final rel = _relativePosix(canonicalRoot, child.path);
          if (isSecretRelativePath(rel)) continue;
          if (treeEntries.length < 150) {
            treeEntries.add('$rel/');
          } else {
            treeTruncated = true;
          }
          walkTree(child, depth + 1);
        } else if (child is File) {
          final rel = _relativePosix(canonicalRoot, child.path);
          if (isSecretRelativePath(rel)) continue;
          if (treeEntries.length < 150) {
            treeEntries.add(rel);
          } else {
            treeTruncated = true;
          }
        }
      }
    }

    walkTree(rootDir, 1);

    for (final entry in _walkFiles(
      canonicalRoot: canonicalRoot,
      startDir: rootDir,
    )) {
      fileCount++;
      if (fileCount >= maxScannedFiles) break;
      final ext = _extensionOf(_baseName(entry.relativePath));
      final key = ext.isEmpty ? '(sans ext.)' : ext;
      extensionCounts[key] = (extensionCounts[key] ?? 0) + 1;
    }

    final sortedExt = extensionCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final topExtensions = <String, int>{
      for (final e in sortedExt.take(12)) e.key: e.value,
    };

    rootManifests.sort();
    return <String, Object?>{
      'rootId': root.id,
      'label': root.label,
      if (root.serviceName != null && root.serviceName!.isNotEmpty)
        'serviceName': root.serviceName,
      'isGitRepo': _isGitRoot(root),
      'detectedStacks': detectedStacks.toList()..sort(),
      'keyRootFiles': rootManifests,
      'scannedFileCount': fileCount,
      'topExtensions': topExtensions,
      'tree': treeEntries,
      if (treeTruncated) 'treeTruncated': true,
    };
  }

  static Iterable<({File file, String relativePath, int bytes})> _walkFiles({
    required String canonicalRoot,
    required Directory startDir,
  }) sync* {
    final stack = <Directory>[startDir];
    while (stack.isNotEmpty) {
      final current = stack.removeLast();
      List<FileSystemEntity> children;
      try {
        children = current.listSync(followLinks: false);
      } catch (_) {
        continue;
      }
      children.sort(
        (a, b) => _baseName(a.path).toLowerCase().compareTo(
          _baseName(b.path).toLowerCase(),
        ),
      );
      final subDirs = <Directory>[];
      for (final entity in children) {
        if (entity is Link) continue;
        final name = _baseName(entity.path);
        if (entity is Directory) {
          if (ignoredDirectoryNames.contains(name.toLowerCase())) continue;
          final rel = _relativePosix(canonicalRoot, entity.path);
          if (isSecretRelativePath(rel)) continue;
          subDirs.add(entity);
        } else if (entity is File) {
          final rel = _relativePosix(canonicalRoot, entity.path);
          if (isSecretRelativePath(rel)) continue;
          int size;
          try {
            size = entity.lengthSync();
          } catch (_) {
            continue;
          }
          yield (file: entity, relativePath: rel, bytes: size);
        }
      }
      for (var i = subDirs.length - 1; i >= 0; i--) {
        stack.add(subDirs[i]);
      }
    }
  }

  static String _baseName(String path) {
    final normalized = path.replaceAll('\\', '/');
    final idx = normalized.lastIndexOf('/');
    return idx >= 0 ? normalized.substring(idx + 1) : normalized;
  }

  static bool Function(String relativePath) _compileGlobOrContains(
    String rawPattern,
  ) {
    final pattern = rawPattern.trim().replaceAll('\\', '/');
    final hasWildcard =
        pattern.contains('*') || pattern.contains('?');
    if (!hasWildcard) {
      final lower = pattern.toLowerCase();
      return (rel) => rel.toLowerCase().contains(lower);
    }

    // Si le motif ne contient pas de '/', on autorise la correspondance sur le
    // nom de fichier ou n'importe quel sous-chemin (ex. `*.dart`).
    final effective = pattern.contains('/') ? pattern : '**/$pattern';
    final regBuf = StringBuffer('^');
    for (var i = 0; i < effective.length; i++) {
      final ch = effective[i];
      if (ch == '*') {
        if (i + 1 < effective.length && effective[i + 1] == '*') {
          if (i + 2 < effective.length && effective[i + 2] == '/') {
            regBuf.write('(?:.*/)?');
            i += 2;
          } else {
            regBuf.write('.*');
            i += 1;
          }
        } else {
          regBuf.write('[^/]*');
        }
      } else if (ch == '?') {
        regBuf.write('[^/]');
      } else if (r'\.+^$()|[]{}'.contains(ch)) {
        regBuf.write('\\$ch');
      } else {
        regBuf.write(ch);
      }
    }
    regBuf.write(r'$');
    final regex = RegExp(regBuf.toString(), caseSensitive: false);
    return (rel) => regex.hasMatch(rel);
  }

  static bool _isLikelyBinaryFile(File file, String relativePath) {
    final ext = _extensionOf(_baseName(relativePath));
    if (binaryExtensions.contains(ext)) return true;
    RandomAccessFile? raf;
    try {
      raf = file.openSync(mode: FileMode.read);
      final sample = raf.readSync(1024);
      for (final byte in sample) {
        if (byte == 0) return true;
      }
      return false;
    } catch (_) {
      return true;
    } finally {
      try {
        raf?.closeSync();
      } catch (_) {}
    }
  }

  static String? _tryReadUtf8(File file) {
    try {
      final bytes = file.readAsBytesSync();
      return utf8.decode(bytes, allowMalformed: true);
    } catch (_) {
      return null;
    }
  }

  static String _truncateLine(String line, int maxChars) {
    final trimmedRight = line.trimRight();
    if (trimmedRight.length <= maxChars) return trimmedRight;
    return '${trimmedRight.substring(0, maxChars - 1)}…';
  }

  static List<Map<String, Object?>> _extractOutlineSymbols(
    List<String> lines,
    String ext,
  ) {
    final symbols = <Map<String, Object?>>[];
    final patterns = <(String kind, RegExp regex)>[
      (
        'type',
        RegExp(
          r'^\s*(?:export\s+|public\s+|private\s+|protected\s+|internal\s+|abstract\s+|sealed\s+|base\s+|final\s+|interface\s+|mixin\s+|static\s+|partial\s+|data\s+|open\s+)*(class|interface|enum|mixin|extension|struct|trait|record|type)\s+([A-Za-z_][A-Za-z0-9_]*)',
        ),
      ),
      if (ext == '.py')
        (
          'function',
          RegExp(r'^\s*(?:async\s+)?def\s+([A-Za-z_][A-Za-z0-9_]*)\s*\('),
        ),
      if (ext == '.go')
        (
          'function',
          RegExp(
            r'^\s*func\s+(?:\([^)]+\)\s*)?([A-Za-z_][A-Za-z0-9_]*)\s*\(',
          ),
        ),
      if (ext == '.rs')
        (
          'function',
          RegExp(
            r'^\s*(?:pub(?:\([^)]*\))?\s+)?(?:async\s+)?fn\s+([A-Za-z_][A-Za-z0-9_]*)\s*[<(]',
          ),
        ),
      if (ext == '.sql')
        (
          'sql',
          RegExp(
            r'^\s*CREATE\s+(?:OR\s+REPLACE\s+)?(TABLE|VIEW|INDEX|FUNCTION|PROCEDURE|TRIGGER)\s+(?:IF\s+NOT\s+EXISTS\s+)?([A-Za-z0-9_."`]+)',
            caseSensitive: false,
          ),
        ),
      if (ext == '.ts' ||
          ext == '.tsx' ||
          ext == '.js' ||
          ext == '.jsx' ||
          ext == '.mjs') ...<(String, RegExp)>[
        (
          'function',
          RegExp(
            r'^\s*(?:export\s+(?:default\s+)?)?(?:async\s+)?function\s+([A-Za-z_$][A-Za-z0-9_$]*)\s*[<(]',
          ),
        ),
        (
          'const_fn',
          RegExp(
            r'^\s*(?:export\s+)?const\s+([A-Za-z_$][A-Za-z0-9_$]*)\s*=\s*(?:async\s*)?\(',
          ),
        ),
        (
          'route',
          RegExp(
            r'^\s*@(Get|Post|Put|Patch|Delete|Controller|Injectable)\s*\(([^)]*)\)',
          ),
        ),
      ],
      if (ext == '.dart' ||
          ext == '.java' ||
          ext == '.kt' ||
          ext == '.cs') ...<(String, RegExp)>[
        (
          'route',
          RegExp(
            r'^\s*@(GetMapping|PostMapping|PutMapping|DeleteMapping|PatchMapping|RequestMapping|HttpGet|HttpPost|HttpPut|HttpDelete)\s*\(([^)]*)\)',
          ),
        ),
        (
          'method',
          RegExp(
            r'^\s{0,4}(?:(?:public|private|protected|internal|static|final|override|async|virtual|abstract|Future<[^>]+>|Stream<[^>]+>|void|bool|int|double|String|List<[^>]+>|Map<[^>]+>|Set<[^>]+>|[A-Z][A-Za-z0-9_<>, ?]*)\s+)+([a-zA-Z_][A-Za-z0-9_]*)\s*\(',
          ),
        ),
      ],
    ];

    const ignoredMethodNames = <String>{
      'if',
      'for',
      'while',
      'switch',
      'catch',
      'return',
      'throw',
      'else',
      'super',
      'this',
    };

    for (var i = 0; i < lines.length; i++) {
      if (symbols.length >= 120) break;
      final line = lines[i];
      final trimmed = line.trim();
      if (trimmed.isEmpty ||
          trimmed.startsWith('//') ||
          trimmed.startsWith('/*') ||
          trimmed.startsWith('*') ||
          trimmed.startsWith('#')) {
        continue;
      }
      for (final (kind, regex) in patterns) {
        final match = regex.firstMatch(line);
        if (match == null) continue;
        final name = match.groupCount >= 2 && match.group(2) != null
            ? '${match.group(1)} ${match.group(2)}'
            : (match.group(1) ?? trimmed);
        final bareName = (match.groupCount >= 2
                ? (match.group(2) ?? '')
                : (match.group(1) ?? ''))
            .trim();
        if (kind == 'method' && ignoredMethodNames.contains(bareName)) {
          continue;
        }
        symbols.add(<String, Object?>{
          'line': i + 1,
          'kind': kind,
          'symbol': _truncateLine(name.trim(), 120),
        });
        break;
      }
    }
    return symbols;
  }

  static bool _isSafeGitRef(String ref) =>
      RegExp(r'^[0-9a-fA-F]{4,40}$').hasMatch(ref) ||
      RegExp(r'^HEAD([~^][0-9]+)?$').hasMatch(ref);

  static Future<({String stdout, String? error})> _runGitReadOnly(
    String workingDirectory,
    List<String> args,
  ) async {
    try {
      final result = await Process.run(
        'git',
        args,
        workingDirectory: workingDirectory,
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      ).timeout(const Duration(seconds: 5));
      if (result.exitCode != 0) {
        final errText = (result.stderr as String? ?? '').trim();
        return (
          stdout: '',
          error: errText.isNotEmpty
              ? 'Erreur git : $errText'
              : 'Commande git terminée avec le code ${result.exitCode}.',
        );
      }
      return (stdout: result.stdout as String? ?? '', error: null);
    } on TimeoutException {
      return (stdout: '', error: 'Timeout lors de la lecture Git (> 5s).');
    } on ProcessException catch (e) {
      return (
        stdout: '',
        error: 'Git indisponible sur cette machine : ${e.message}',
      );
    } catch (e) {
      return (stdout: '', error: 'Erreur lors de la lecture Git : $e');
    }
  }

  static ({String content, bool truncated, int redactedSecretFiles})
  _sanitizeAndTruncateDiff(String rawDiff) {
    final lines = const LineSplitter().convert(rawDiff);
    final out = StringBuffer();
    var emittedLines = 0;
    var truncated = false;
    var skippingSecretSection = false;
    var redactedSecretFiles = 0;

    for (final line in lines) {
      if (line.startsWith('diff --git ')) {
        final secretInHeader = _diffHeaderMentionsSecret(line);
        if (secretInHeader) {
          skippingSecretSection = true;
          redactedSecretFiles++;
          continue;
        }
        skippingSecretSection = false;
      }
      if (skippingSecretSection) continue;

      if (emittedLines >= maxDiffLines ||
          out.length + line.length + 1 > maxOutputChars) {
        truncated = true;
        break;
      }
      out.writeln(line);
      emittedLines++;
    }

    return (
      content: out.toString(),
      truncated: truncated,
      redactedSecretFiles: redactedSecretFiles,
    );
  }

  static bool _diffHeaderMentionsSecret(String headerLine) {
    // Exemple : `diff --git a/path/to/.env b/path/to/.env`
    final match = RegExp(r'^diff --git a/(.+) b/(.+)$').firstMatch(headerLine);
    if (match == null) return false;
    final aPath = match.group(1) ?? '';
    final bPath = match.group(2) ?? '';
    return isSecretRelativePath(aPath) || isSecretRelativePath(bPath);
  }
}
