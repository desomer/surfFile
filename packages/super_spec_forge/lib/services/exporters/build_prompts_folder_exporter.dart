/// Exportateur de fichiers Markdown horodatés pour les prompts agentiques Build
/// ([BuildPromptsFolderExporter], [BuildPromptsFolderExportResult],
/// [BuildPromptsExportEntry]).
library;

import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../models/domain_catalog.dart';
import '../spec_storage_slug.dart';
import 'build_hexa_prompt_generator.dart';

/// Entrée décrivant un prompt individuel écrit sur disque.
@immutable
class BuildPromptsExportEntry {
  /// Crée une entrée d'export de prompt.
  const BuildPromptsExportEntry({
    required this.prompt,
    required this.fileName,
    required this.file,
  });

  /// Spécification du prompt exporté.
  final BuildHexaPromptSpec prompt;

  /// Nom du fichier généré (`<date>-<heure>-<num>-<type>-<nom>.md`).
  final String fileName;

  /// Fichier écrit dans le dossier de destination.
  final File file;
}

/// Résultat d'une opération d'export de prompts vers un dossier local.
@immutable
class BuildPromptsFolderExportResult {
  /// Crée un résultat d'export de prompts.
  BuildPromptsFolderExportResult({
    required this.outputDirectory,
    required this.timestamp,
    required List<BuildPromptsExportEntry> exportedFiles,
  }) : exportedFiles = List<BuildPromptsExportEntry>.unmodifiable(
         exportedFiles,
       );

  /// Dossier cible où les fichiers Markdown ont été écrits.
  final Directory outputDirectory;

  /// Horodatage utilisé pour préfixer les fichiers de ce lot d'export.
  final DateTime timestamp;

  /// Liste ordonnée des fichiers créés.
  final List<BuildPromptsExportEntry> exportedFiles;
}

/// Exporte une sélection de [BuildHexaPromptSpec] en fichiers Markdown individuels
/// horodatés et numérotés au format `<date>-<heure>-<num>-<type>-<nom>.md`.
abstract final class BuildPromptsFolderExporter {
  /// Formate le segment `<date>` au format compact triable `YYYYMMDD`.
  static String formatDateSegment(DateTime timestamp) {
    final y = timestamp.year.toString().padLeft(4, '0');
    final m = timestamp.month.toString().padLeft(2, '0');
    final d = timestamp.day.toString().padLeft(2, '0');
    return '$y$m$d';
  }

  /// Formate le segment `<heure>` au format compact compatible Windows `HHmmss`.
  static String formatTimeSegment(DateTime timestamp) {
    final hh = timestamp.hour.toString().padLeft(2, '0');
    final mm = timestamp.minute.toString().padLeft(2, '0');
    final ss = timestamp.second.toString().padLeft(2, '0');
    return '$hh$mm$ss';
  }

  /// Formate le segment `<num>` sur au moins 2 chiffres (`01`, `02`, …, `001` si >= 100).
  static String formatOrderSegment(int orderNumber, {int width = 2}) {
    final safeOrder = orderNumber < 1 ? 1 : orderNumber;
    final effectiveWidth = width < 2 ? 2 : width;
    return safeOrder.toString().padLeft(effectiveWidth, '0');
  }

  /// Retourne le segment `<type>` en `kebab-case` identifiant la nature du prompt
  /// (ex. `model-implementation`, `model-persistence-unit-test`, `usecase-unit-test`,
  /// `value-object-implementation`, `outbound-implementation`).
  static String typeSegmentFor(BuildHexaPromptSpec prompt) =>
      BuildHexaPromptGenerator.kindFor(
        prompt.item?.kind,
        prompt.section,
        prompt.role,
      );

  /// Retourne le segment `<nom>` en slug sûr Windows/Git pour [prompt]
  /// (nom de l'élément de design ou `domainCode` pour un prompt autonome).
  static String nameSegmentFor(
    BuildHexaPromptSpec prompt,
    FunctionalDomain domain,
  ) => SpecStorageSlug.slugify(
    prompt.item?.name ?? domain.domainCode,
    fallback: 'prompt',
  );

  /// Construit le nom de fichier `<date>-<heure>-<num>-<type>-<nom>.md` pour [prompt].
  static String fileNameFor({
    required BuildHexaPromptSpec prompt,
    required FunctionalDomain domain,
    required DateTime timestamp,
    int orderNumber = 1,
    int orderWidth = 2,
  }) {
    final date = formatDateSegment(timestamp);
    final time = formatTimeSegment(timestamp);
    final num = formatOrderSegment(orderNumber, width: orderWidth);
    final type = typeSegmentFor(prompt);
    final name = nameSegmentFor(prompt, domain);
    return '$date-$time-$num-$type-$name.md';
  }

  /// Calcule les noms de fichiers ordonnés et uniques (insensibles à la casse
  /// pour Windows) pour un lot ordonné de [prompts].
  static List<({BuildHexaPromptSpec prompt, String fileName})> planFileNames({
    required FunctionalDomain domain,
    required Iterable<BuildHexaPromptSpec> prompts,
    required DateTime timestamp,
  }) {
    final promptList = prompts.toList(growable: false);
    final orderWidth = promptList.length >= 100
        ? promptList.length.toString().length
        : 2;
    final planned = <({BuildHexaPromptSpec prompt, String fileName})>[];
    final usedLower = <String>{};
    for (var i = 0; i < promptList.length; i++) {
      final prompt = promptList[i];
      final baseName = fileNameFor(
        prompt: prompt,
        domain: domain,
        timestamp: timestamp,
        orderNumber: i + 1,
        orderWidth: orderWidth,
      );
      var candidate = baseName;
      if (!usedLower.add(candidate.toLowerCase())) {
        final stem = baseName.substring(0, baseName.length - 3);
        var suffix = 2;
        do {
          candidate = '$stem-$suffix.md';
          suffix++;
        } while (!usedLower.add(candidate.toLowerCase()));
      }
      planned.add((prompt: prompt, fileName: candidate));
    }
    return planned;
  }

  /// Écrit un fichier `.md` horodaté par prompt sélectionné dans [outputDirectory].
  static Future<BuildPromptsFolderExportResult> exportToDirectory({
    required FunctionalDomain domain,
    required Iterable<BuildHexaPromptSpec> prompts,
    required Directory outputDirectory,
    DateTime? timestamp,
  }) async {
    final ts = timestamp ?? DateTime.now();
    final planned = planFileNames(
      domain: domain,
      prompts: prompts,
      timestamp: ts,
    );
    await outputDirectory.create(recursive: true);

    final sep = Platform.pathSeparator;
    final exported = <BuildPromptsExportEntry>[];
    for (final entry in planned) {
      final file = File('${outputDirectory.path}$sep${entry.fileName}');
      await file.writeAsString(
        SpecStorageIo.normalizeLf(entry.prompt.promptMarkdown),
        flush: true,
      );
      exported.add(
        BuildPromptsExportEntry(
          prompt: entry.prompt,
          fileName: entry.fileName,
          file: file,
        ),
      );
    }

    return BuildPromptsFolderExportResult(
      outputDirectory: outputDirectory,
      timestamp: ts,
      exportedFiles: exported,
    );
  }
}
