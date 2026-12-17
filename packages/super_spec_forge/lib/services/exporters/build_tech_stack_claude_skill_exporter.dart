/// Générateur et exportateur d'Agent Skills à la norme **Claude** (`SKILL.md`
/// avec frontmatter YAML + `references/` en progressive disclosure) à partir
/// d'un profil de stack technique ([BuildTechStackClaudeSkillExporter],
/// [BuildTechStackClaudeSkillPlan], [ClaudeSkillPackage],
/// [ClaudeSkillFileEntry], [BuildTechStackClaudeSkillExportResult]).
library;

import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../models/build_tech_stack_profile.dart';
import '../spec_storage_slug.dart';

/// Fichier individuel appartenant à un skill Claude exporté.
@immutable
class ClaudeSkillFileEntry {
  /// Crée une entrée de fichier de skill Claude.
  const ClaudeSkillFileEntry({
    required this.relativePath,
    required this.content,
  });

  /// Chemin relatif POSIX depuis le dossier racine des skills
  /// (ex. `ts-nestjs-domain/SKILL.md` ou `ts-nestjs-domain/references/implementation.md`).
  final String relativePath;

  /// Contenu Markdown complet du fichier (normalisé en fins de ligne LF).
  final String content;

  /// Indique s'il s'agit du fichier d'entrée principal `SKILL.md`.
  bool get isEntrypoint => relativePath.endsWith('/SKILL.md');

  /// Nom court relatif au dossier du skill (ex. `SKILL.md` ou `references/implementation.md`).
  String get skillRelativePath {
    final slash = relativePath.indexOf('/');
    return slash >= 0 ? relativePath.substring(slash + 1) : relativePath;
  }
}

/// Dossier complet d'un skill Claude (`<name>/SKILL.md` + `references/` optionnels).
@immutable
class ClaudeSkillPackage {
  /// Crée un package de skill Claude immuable.
  ClaudeSkillPackage({
    required this.name,
    required this.description,
    required this.title,
    required List<ClaudeSkillFileEntry> files,
    this.section,
  }) : files = List<ClaudeSkillFileEntry>.unmodifiable(files);

  /// Nom canonique `kebab-case` du skill (<= 64 car., identique au dossier et
  /// au champ YAML `name`).
  final String name;

  /// Description YAML conforme (<= 1024 car.) décrivant le rôle et les critères
  /// d'activation du skill par Claude.
  final String description;

  /// Libellé lisible affiché dans l'interface de prévisualisation.
  final String title;

  /// Section architecturale associée, ou `null` pour le skill global de la stack.
  final BuildTechStackSection? section;

  /// Fichiers générés dans ce dossier de skill (`SKILL.md` en premier).
  final List<ClaudeSkillFileEntry> files;

  /// Indique s'il s'agit du skill global (vue d'ensemble) de la stack.
  bool get isOverview => section == null;

  /// Fichier principal `SKILL.md` du skill.
  ClaudeSkillFileEntry get skillMarkdownFile => files.first;

  /// Fichiers de référence déportés sous `references/`.
  List<ClaudeSkillFileEntry> get referenceFiles => files.length > 1
      ? files.sublist(1)
      : const <ClaudeSkillFileEntry>[];
}

/// Plan complet des skills Claude générés pour un [BuildTechStackProfile].
@immutable
class BuildTechStackClaudeSkillPlan {
  /// Crée un plan d'export de skills Claude.
  BuildTechStackClaudeSkillPlan({
    required this.stackCode,
    required this.stackName,
    required this.stackType,
    required List<ClaudeSkillPackage> skills,
    this.domainCode,
  }) : skills = List<ClaudeSkillPackage>.unmodifiable(skills);

  /// Code canonique `kebab-case` de la stack source.
  final String stackCode;

  /// Nom lisible de la stack source.
  final String stackName;

  /// Type applicatif de la stack source.
  final BuildTechStackType stackType;

  /// Code domaine/module interpolé, ou `null` si les placeholders génériques
  /// `{{domain}}` / `{{module}}` ont été conservés.
  final String? domainCode;

  /// Liste ordonnée des skills Claude (skill global en premier, puis sections).
  final List<ClaudeSkillPackage> skills;

  /// Tous les fichiers générés, à plat.
  List<ClaudeSkillFileEntry> get allFiles => List<ClaudeSkillFileEntry>.unmodifiable(
    <ClaudeSkillFileEntry>[
      for (final skill in skills) ...skill.files,
    ],
  );
}

/// Résultat d'une écriture sur disque des skills Claude d'une stack technique.
@immutable
class BuildTechStackClaudeSkillExportResult {
  /// Crée un résultat d'export de skills Claude.
  BuildTechStackClaudeSkillExportResult({
    required this.outputDirectory,
    required this.plan,
    required List<File> writtenFiles,
  }) : writtenFiles = List<File>.unmodifiable(writtenFiles);

  /// Dossier racine effectif où les dossiers `<skill-name>/` ont été écrits
  /// (ex. `<dossier>/.claude/skills`).
  final Directory outputDirectory;

  /// Plan détaillé des skills et fichiers exportés.
  final BuildTechStackClaudeSkillPlan plan;

  /// Fichiers effectivement écrits sur le disque.
  final List<File> writtenFiles;
}

/// Génère et exporte les **Agent Skills à la norme Claude** (`SKILL.md` +
/// progressive disclosure `references/`) pour un [BuildTechStackProfile].
abstract final class BuildTechStackClaudeSkillExporter {
  /// Longueur maximale autorisée par la norme Claude pour `name`.
  static const int maxSkillNameLength = 64;

  /// Longueur maximale autorisée par la norme Claude pour `description`.
  static const int maxDescriptionLength = 1024;

  /// Seuil de lignes au-delà duquel un bloc détaillé (implémentation, tests
  /// unitaires ou documentation IA) est déporté vers `references/*.md`.
  static const int maxInlineBlockLines = 80;

  /// Seuil de lignes cible pour conserver un `SKILL.md` concis (bien en deçà
  /// de la limite recommandée de 500 lignes par Anthropic).
  static const int maxInlineSkillLines = 180;

  /// Indique si [rawPath] pointe déjà vers un dossier `skills` (ex. `.../skills`
  /// ou `.../.claude/skills`) afin d'éviter une double imbrication `.claude/skills`.
  static bool looksLikeSkillsDirectory(String rawPath) {
    final segments = _pathSegments(rawPath);
    if (segments.isEmpty) return false;
    return segments.last.toLowerCase() == 'skills';
  }

  /// Résout le dossier racine effectif dans lequel seront créés les sous-dossiers
  /// `<skill-name>/`.
  ///
  /// Lorsque [useClaudeSkillsSubfolder] vaut `true` :
  /// - si [basePath] se termine déjà par `skills` (ex. `.claude/skills`), il est
  ///   conservé tel quel ;
  /// - si [basePath] se termine par `.claude`, `skills` est ajouté ;
  /// - sinon `.claude/skills` est ajouté.
  static Directory resolveTargetDirectory(
    String basePath, {
    required bool useClaudeSkillsSubfolder,
  }) {
    final cleaned = _trimTrailingSeparators(basePath.trim());
    if (cleaned.isEmpty) {
      return Directory(useClaudeSkillsSubfolder ? '.claude${Platform.pathSeparator}skills' : '.');
    }
    if (!useClaudeSkillsSubfolder) {
      return Directory(cleaned);
    }
    final segments = _pathSegments(cleaned);
    if (segments.isNotEmpty) {
      final lastLower = segments.last.toLowerCase();
      if (lastLower == 'skills') {
        return Directory(cleaned);
      }
      if (lastLower == '.claude') {
        return Directory('$cleaned${Platform.pathSeparator}skills');
      }
    }
    final sep = Platform.pathSeparator;
    return Directory('$cleaned$sep.claude${sep}skills');
  }

  /// Planifie tous les skills Claude (global + 1 skill par section non vide)
  /// pour [profile] sans rien écrire sur disque.
  static BuildTechStackClaudeSkillPlan plan(
    BuildTechStackProfile profile, {
    String? domainCode,
  }) {
    final cleanDomain = domainCode?.trim();
    final effectiveDomain = (cleanDomain == null || cleanDomain.isEmpty)
        ? null
        : cleanDomain;
    final usedNames = <String>{};

    final rootSkillName = _uniqueSkillName(
      SpecStorageSlug.slugify(
        profile.code.trim().isEmpty ? profile.name : profile.code,
        fallback: 'tech-stack',
        maxLength: maxSkillNameLength,
      ),
      usedNames,
    );

    final sectionSkills = <ClaudeSkillPackage>[];
    for (final section in profile.sections) {
      final skill = _buildSectionSkill(
        profile: profile,
        section: section,
        rootSkillName: rootSkillName,
        domainCode: effectiveDomain,
        usedNames: usedNames,
      );
      if (skill != null) {
        sectionSkills.add(skill);
      }
    }

    final overviewSkill = _buildOverviewSkill(
      profile: profile,
      rootSkillName: rootSkillName,
      sectionSkills: sectionSkills,
      domainCode: effectiveDomain,
    );

    return BuildTechStackClaudeSkillPlan(
      stackCode: profile.code.trim().isEmpty ? rootSkillName : profile.code.trim(),
      stackName: profile.name.trim().isEmpty ? rootSkillName : profile.name.trim(),
      stackType: profile.stackType,
      domainCode: effectiveDomain,
      skills: <ClaudeSkillPackage>[overviewSkill, ...sectionSkills],
    );
  }

  /// Génère et écrit sur disque tous les dossiers de skills Claude pour [profile].
  static Future<BuildTechStackClaudeSkillExportResult> exportToDirectory({
    required BuildTechStackProfile profile,
    required Directory baseDirectory,
    bool useClaudeSkillsSubfolder = true,
    String? domainCode,
  }) async {
    final targetDir = resolveTargetDirectory(
      baseDirectory.path,
      useClaudeSkillsSubfolder: useClaudeSkillsSubfolder,
    );
    final skillPlan = plan(profile, domainCode: domainCode);

    await targetDir.create(recursive: true);

    final sep = Platform.pathSeparator;
    final written = <File>[];
    for (final entry in skillPlan.allFiles) {
      final relativeOsPath = entry.relativePath.replaceAll('/', sep);
      final file = File('${targetDir.path}$sep$relativeOsPath');
      await file.parent.create(recursive: true);
      await file.writeAsString(
        SpecStorageIo.normalizeLf(entry.content),
        flush: true,
      );
      written.add(file);
    }

    return BuildTechStackClaudeSkillExportResult(
      outputDirectory: targetDir,
      plan: skillPlan,
      writtenFiles: written,
    );
  }

  static ClaudeSkillPackage _buildOverviewSkill({
    required BuildTechStackProfile profile,
    required String rootSkillName,
    required List<ClaudeSkillPackage> sectionSkills,
    required String? domainCode,
  }) {
    final stackName = profile.name.trim().isEmpty
        ? rootSkillName
        : profile.name.trim();
    final stackDesc = profile.description.trim();
    final techStack = _resolveText(profile.technicalStack.trim(), domainCode);
    final commonFolders = _resolveText(profile.folderStructure.trim(), domainCode);
    final aiDoc = _resolveText(profile.aiDocumentation.trim(), domainCode);

    final descriptionBuffer = StringBuffer()
      ..write(
        'Conventions globales, stack technique et documentation IA pour '
        '$stackName (${profile.stackType.label}).',
      );
    if (stackDesc.isNotEmpty) {
      descriptionBuffer.write(' $stackDesc');
    }
    descriptionBuffer.write(
      ' À utiliser pour comprendre l’architecture globale de cette stack, '
      'appliquer les conventions transverses ou choisir le skill de couche approprié.',
    );
    final yamlDescription = _truncateDescription(descriptionBuffer.toString());

    final files = <ClaudeSkillFileEntry>[];
    final body = StringBuffer()
      ..writeln('# $stackName')
      ..writeln();

    if (stackDesc.isNotEmpty) {
      body
        ..writeln(stackDesc)
        ..writeln();
    }

    body
      ..writeln('- **Code de stack** : `${profile.code.trim().isEmpty ? rootSkillName : profile.code.trim()}`')
      ..writeln('- **Type d’application** : ${profile.stackType.label}');
    if (domainCode != null) {
      body.writeln('- **Domaine / module ciblé** : `$domainCode`');
    } else {
      body.writeln(
        '- **Placeholders** : `{{domain}}` et `{{module}}` désignent le slug '
        'du domaine ou module métier ciblé.',
      );
    }
    body.writeln();

    if (techStack.isNotEmpty) {
      body
        ..writeln('## Stack technique')
        ..writeln()
        ..writeln(techStack)
        ..writeln();
    }

    if (commonFolders.isNotEmpty) {
      body
        ..writeln('## Structure des dossiers commune (repli)')
        ..writeln()
        ..writeln('```text')
        ..writeln(commonFolders)
        ..writeln('```')
        ..writeln();
    }

    if (sectionSkills.isNotEmpty) {
      body
        ..writeln('## Skills de couches disponibles')
        ..writeln()
        ..writeln(
          'Chargez le skill spécialisé correspondant à la couche que vous '
          'implémentez ou testez :',
        )
        ..writeln()
        ..writeln('| Skill | Couche | Contenu |')
        ..writeln('| --- | --- | --- |');
      for (final skill in sectionSkills) {
        final contentHints = <String>[
          if (skill.referenceFiles.isEmpty)
            'SKILL.md'
          else
            'SKILL.md + ${skill.referenceFiles.map((f) => f.skillRelativePath).join(', ')}',
        ];
        body.writeln(
          '| `${skill.name}` | ${skill.title} | ${contentHints.join(', ')} |',
        );
      }
      body.writeln();
    }

    if (aiDoc.isNotEmpty) {
      final currentLines = _lineCount(body.toString());
      final aiDocLines = _lineCount(aiDoc);
      final offloadAiDoc =
          aiDocLines > maxInlineBlockLines ||
          (currentLines + aiDocLines + 12) > maxInlineSkillLines;

      if (offloadAiDoc) {
        const refRel = 'references/ai-documentation.md';
        body
          ..writeln('## Documentation IA du projet')
          ..writeln()
          ..writeln(
            'Consultez [la référence de documentation IA]($refRel) avant de '
            'créer ou mettre à jour `README.md`, `CLAUDE.md`, `AGENTS.md` ou `docs/`.',
          )
          ..writeln();
        final refContent = StringBuffer()
          ..writeln('# $stackName — Documentation IA')
          ..writeln()
          ..writeln(aiDoc)
          ..writeln();
        files.add(
          ClaudeSkillFileEntry(
            relativePath: '$rootSkillName/$refRel',
            content: SpecStorageIo.normalizeLf(refContent.toString()),
          ),
        );
      } else {
        body
          ..writeln('## Documentation IA du projet')
          ..writeln()
          ..writeln(aiDoc)
          ..writeln();
      }
    }

    final skillMd = _composeSkillMarkdown(
      name: rootSkillName,
      description: yamlDescription,
      body: body.toString(),
    );

    return ClaudeSkillPackage(
      name: rootSkillName,
      description: yamlDescription,
      title: 'Vue d’ensemble — $stackName',
      files: <ClaudeSkillFileEntry>[
        ClaudeSkillFileEntry(
          relativePath: '$rootSkillName/SKILL.md',
          content: skillMd,
        ),
        ...files,
      ],
    );
  }

  static ClaudeSkillPackage? _buildSectionSkill({
    required BuildTechStackProfile profile,
    required BuildTechStackSection section,
    required String rootSkillName,
    required String? domainCode,
    required Set<String> usedNames,
  }) {
    final ownImplFolders = profile
        .ownFolderStructureFor(section, BuildTechStackSubRole.implementation)
        .trim();
    final ownTestFolders = profile
        .ownFolderStructureFor(section, BuildTechStackSubRole.unitTest)
        .trim();
    final implExtRaw = profile.extensionFor(
      section,
      BuildTechStackSubRole.implementation,
    );
    final testExtRaw = profile.extensionFor(
      section,
      BuildTechStackSubRole.unitTest,
    );

    // Ignore les sections entièrement vides (aucune arborescence ni consigne dédiée).
    if (ownImplFolders.isEmpty &&
        ownTestFolders.isEmpty &&
        implExtRaw.isEmpty &&
        testExtRaw.isEmpty) {
      return null;
    }

    final stackCodeBase = profile.code.trim().isEmpty
        ? rootSkillName
        : profile.code.trim();
    final stackName = profile.name.trim().isEmpty
        ? rootSkillName
        : profile.name.trim();
    final sectionLabel = section.labelFor(profile.stackType);

    final skillName = _uniqueSkillName(
      _composeSectionSkillSlug(stackCodeBase, section.slug),
      usedNames,
    );

    final implFolders = _resolveText(
      ownImplFolders.isNotEmpty
          ? ownImplFolders
          : (implExtRaw.isNotEmpty ? profile.folderStructure.trim() : ''),
      domainCode,
    );
    final testFolders = _resolveText(
      ownTestFolders.isNotEmpty
          ? ownTestFolders
          : (testExtRaw.isNotEmpty ? profile.folderStructure.trim() : ''),
      domainCode,
    );
    final implExt = _resolveText(implExtRaw, domainCode);
    final testExt = _resolveText(testExtRaw, domainCode);

    final scopeSummary = _sectionPurposeSummary(section, profile.stackType);
    final yamlDescription = _truncateDescription(
      'Règles d’architecture, arborescence et conventions pour la couche '
      '$sectionLabel ($stackName — ${profile.stackType.shortLabel}). '
      '$scopeSummary '
      'À utiliser lors de l’implémentation ou de l’écriture des tests '
      'unitaires de la couche $sectionLabel.',
    );

    final headerBody = StringBuffer()
      ..writeln('# $stackName — $sectionLabel')
      ..writeln()
      ..writeln(
        'Skill spécialisé pour la couche **$sectionLabel** de la stack '
        '**$stackName** (${profile.stackType.label}). '
        'Pour la vue d’ensemble et les conventions transverses, voir le skill '
        '`$rootSkillName`.',
      )
      ..writeln();

    if (domainCode != null) {
      headerBody
        ..writeln('- **Domaine / module ciblé** : `$domainCode`')
        ..writeln();
    }

    if (implFolders.isNotEmpty || testFolders.isNotEmpty) {
      headerBody
        ..writeln('## Arborescence cible')
        ..writeln();
      if (implFolders.isNotEmpty) {
        headerBody
          ..writeln('### Implémentation')
          ..writeln()
          ..writeln('```text')
          ..writeln(implFolders)
          ..writeln('```')
          ..writeln();
      }
      if (testFolders.isNotEmpty) {
        headerBody
          ..writeln('### Tests unitaires')
          ..writeln()
          ..writeln('```text')
          ..writeln(testFolders)
          ..writeln('```')
          ..writeln();
      }
    }

    final headerLines = _lineCount(headerBody.toString());
    final implLines = _lineCount(implExt);
    final testLines = _lineCount(testExt);
    final useReferences =
        (implExt.isNotEmpty && implLines > maxInlineBlockLines) ||
        (testExt.isNotEmpty && testLines > maxInlineBlockLines) ||
        (headerLines + implLines + testLines + 16) > maxInlineSkillLines;

    final refFiles = <ClaudeSkillFileEntry>[];
    final fullBody = StringBuffer(headerBody.toString());

    if (useReferences && (implExt.isNotEmpty || testExt.isNotEmpty)) {
      fullBody
        ..writeln('## Références détaillées')
        ..writeln()
        ..writeln(
          'Chargez la référence adaptée à votre tâche avant d’écrire du code :',
        )
        ..writeln();

      if (implExt.isNotEmpty) {
        const implRef = 'references/implementation.md';
        fullBody.writeln(
          '- [Consignes d’implémentation ($sectionLabel)]($implRef) — '
          'contraintes techniques, patterns et règles bloquantes pour le code de production.',
        );
        final refDoc = StringBuffer()
          ..writeln('# $stackName — $sectionLabel (Implémentation)')
          ..writeln()
          ..writeln(implExt)
          ..writeln();
        refFiles.add(
          ClaudeSkillFileEntry(
            relativePath: '$skillName/$implRef',
            content: SpecStorageIo.normalizeLf(refDoc.toString()),
          ),
        );
      }

      if (testExt.isNotEmpty) {
        const testRef = 'references/unit-test.md';
        fullBody.writeln(
          '- [Consignes de tests unitaires ($sectionLabel)]($testRef) — '
          'stratégie de test, doublures, assertions et garde-fous qualité.',
        );
        final refDoc = StringBuffer()
          ..writeln('# $stackName — $sectionLabel (Tests unitaires)')
          ..writeln()
          ..writeln(testExt)
          ..writeln();
        refFiles.add(
          ClaudeSkillFileEntry(
            relativePath: '$skillName/$testRef',
            content: SpecStorageIo.normalizeLf(refDoc.toString()),
          ),
        );
      }
      fullBody.writeln();
    } else {
      if (implExt.isNotEmpty) {
        fullBody
          ..writeln('## Consignes d’implémentation')
          ..writeln()
          ..writeln(implExt)
          ..writeln();
      }
      if (testExt.isNotEmpty) {
        fullBody
          ..writeln('## Consignes de tests unitaires')
          ..writeln()
          ..writeln(testExt)
          ..writeln();
      }
    }

    final skillMd = _composeSkillMarkdown(
      name: skillName,
      description: yamlDescription,
      body: fullBody.toString(),
    );

    return ClaudeSkillPackage(
      name: skillName,
      description: yamlDescription,
      title: sectionLabel,
      section: section,
      files: <ClaudeSkillFileEntry>[
        ClaudeSkillFileEntry(
          relativePath: '$skillName/SKILL.md',
          content: skillMd,
        ),
        ...refFiles,
      ],
    );
  }

  static String _composeSkillMarkdown({
    required String name,
    required String description,
    required String body,
  }) {
    final buffer = StringBuffer()
      ..writeln('---')
      ..writeln('name: $name')
      ..writeln('description: ${_yamlDoubleQuoted(description)}')
      ..writeln('---')
      ..writeln()
      ..write(body.trimRight())
      ..writeln();
    return SpecStorageIo.normalizeLf(buffer.toString());
  }

  static String _composeSectionSkillSlug(
    String stackCodeBase,
    String sectionSlug,
  ) {
    final cleanSection = SpecStorageSlug.slugify(
      sectionSlug,
      fallback: 'section',
      maxLength: 28,
    );
    final maxPrefixLen = maxSkillNameLength - cleanSection.length - 1;
    final cleanPrefix = SpecStorageSlug.slugify(
      stackCodeBase,
      fallback: 'stack',
      maxLength: maxPrefixLen < 8 ? 8 : maxPrefixLen,
    );
    return SpecStorageSlug.slugify(
      '$cleanPrefix-$cleanSection',
      fallback: cleanSection,
      maxLength: maxSkillNameLength,
    );
  }

  static String _uniqueSkillName(String candidate, Set<String> usedNames) {
    if (usedNames.add(candidate)) return candidate;
    var suffix = 2;
    while (true) {
      final suffixText = '-$suffix';
      final maxStem = maxSkillNameLength - suffixText.length;
      final stem = candidate.length > maxStem
          ? candidate
                .substring(0, maxStem)
                .replaceAll(RegExp(r'-+$'), '')
          : candidate;
      final next = '$stem$suffixText';
      if (usedNames.add(next)) return next;
      suffix++;
    }
  }

  static String _resolveText(String raw, String? domainCode) {
    if (raw.isEmpty || domainCode == null) return raw;
    return BuildTechStackProfile.resolvePlaceholders(raw, domainCode);
  }

  static String _truncateDescription(String raw) {
    final singleLine = raw
        .replaceAll(RegExp(r'[\r\n\t]+'), ' ')
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .trim();
    if (singleLine.length <= maxDescriptionLength) {
      return singleLine;
    }
    return '${singleLine.substring(0, maxDescriptionLength - 1).trimRight()}…';
  }

  static String _yamlDoubleQuoted(String value) {
    final escaped = value
        .replaceAll(r'\', r'\\')
        .replaceAll('"', r'\"')
        .replaceAll('\r', ' ')
        .replaceAll('\n', ' ');
    return '"$escaped"';
  }

  static int _lineCount(String text) {
    if (text.isEmpty) return 0;
    return '\n'.allMatches(text).length + 1;
  }

  static String _trimTrailingSeparators(String path) {
    var result = path;
    while (result.length > 1 &&
        (result.endsWith('/') || result.endsWith(r'\')) &&
        !RegExp(r'^[A-Za-z]:[\\/]$').hasMatch(result)) {
      result = result.substring(0, result.length - 1);
    }
    return result;
  }

  static List<String> _pathSegments(String rawPath) => rawPath
      .trim()
      .split(RegExp(r'[\\/]+'))
      .where((s) => s.isNotEmpty)
      .toList(growable: false);

  static String _sectionPurposeSummary(
    BuildTechStackSection section,
    BuildTechStackType stackType,
  ) => switch (section) {
    BuildTechStackSection.domain =>
      stackType.isFrontend
          ? 'Couvre les entités, Value Objects, failures, ports Repository et UseCases purs.'
          : 'Couvre les agrégats, entités, Value Objects, services métier, événements et ports du domaine pur.',
    BuildTechStackSection.useCaseSaga =>
      'Couvre les Commands, Queries CQRS, Sagas et services applicatifs d’orchestration.',
    BuildTechStackSection.outbound =>
      'Couvre les adaptateurs sortants hors persistance (API externes ACL, messaging, stockage objet).',
    BuildTechStackSection.inbound =>
      'Couvre les points d’entrée entrants (contrôleurs REST/GraphQL, DTOs, consumers, CLI).',
    BuildTechStackSection.persistence =>
      'Couvre les schémas, mappers, repositories de persistance et read-models.',
    BuildTechStackSection.bffContracts =>
      'Couvre les endpoints BFF, schémas d’entrée, ViewModels écran et erreurs HTTP.',
    BuildTechStackSection.bffOrchestration =>
      'Couvre les Use Cases BFF, l’agrégation fan-out/fan-in et la dégradation gracieuse.',
    BuildTechStackSection.bffDownstream =>
      'Couvre les clients HTTP/gRPC downstream, l’Anti-Corruption Layer et la résilience.',
    BuildTechStackSection.bffAuthSession =>
      'Couvre l’authentification BFF, la gestion de session, CSRF, le cache et le rate-limiting.',
    BuildTechStackSection.frontData =>
      'Couvre les DataSources remote/local, DTOs, mappers et implémentations de repositories front.',
    BuildTechStackSection.frontState =>
      'Couvre la gestion d’état front, les providers/stores et les états asynchrones.',
    BuildTechStackSection.frontPresentation =>
      'Couvre les écrans, composants UI, formulaires, accessibilité et thèmes.',
    BuildTechStackSection.frontNavigation =>
      'Couvre le routage typé, les layouts, les guards d’authentification et les deep links.',
    BuildTechStackSection.frontPlatform =>
      'Couvre les services natifs mobile, le stockage sécurisé, les permissions et le mode offline.',
    BuildTechStackSection.boilerplate =>
      'Couvre le socle applicatif, le bootstrap, la configuration et les modules partagés.',
    BuildTechStackSection.devTools =>
      'Couvre l’outillage de développement, linters, configuration de build/test et CI.',
    BuildTechStackSection.checkIntegration =>
      'Couvre la vérification d’intégration, le câblage DI et les tests bout-en-bout.',
    BuildTechStackSection.playground =>
      'Couvre le bac à sable local d’expérimentation et les scripts ou pages de démonstration.',
  };
}
