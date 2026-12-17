/// Service IA de résumé sémantique incrémental des documents de brief
/// ([BriefSummarizerAi], [BriefSummarizerBatch]).
///
/// Ne résume que les documents dont l'empreinte (`contentFingerprint`) n'est pas
/// encore présente dans [SpecBriefIndex], en découpant automatiquement les lots
/// texte (budget borné en caractères) et les lots image (description visuelle),
/// puis produit une synthèse globale du dossier.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../models/spec_brief_index.dart';
import '../models/spec_forge_project.dart';
import '../services/brief_document_structure_extractor.dart';

/// Entrée individuelle d'un lot à résumer par IA.
@immutable
class BriefSummarizerItem {
  /// Crée une entrée immuable de lot.
  const BriefSummarizerItem({
    required this.index,
    required this.document,
    required this.structure,
  });

  /// Position (base 0) dans [SpecForgeProject.briefDocuments].
  final int index;

  /// Pièce jointe source.
  final VibeChatAttachment document;

  /// Structure déterministe extraite.
  final SpecBriefDocumentStructure structure;
}

/// Lot borné de documents (texte ou image) transmis dans un même appel IA.
@immutable
class BriefSummarizerBatch {
  /// Crée un lot immuable.
  BriefSummarizerBatch({
    required List<BriefSummarizerItem> items,
    required this.isImageBatch,
  }) : items = List<BriefSummarizerItem>.unmodifiable(items);

  /// Documents du lot.
  final List<BriefSummarizerItem> items;

  /// Vrai s'il s'agit d'un lot d'images à décrire visuellement.
  final bool isImageBatch;
}

/// Orchestrateur de prompts et parseurs pour le résumé sémantique incrémental
/// des documents de brief.
abstract final class BriefSummarizerAi {
  /// Nombre maximal de documents texte par lot.
  static const int maxTextDocsPerBatch = 6;

  /// Budget maximal de caractères texte par lot.
  static const int maxTextBatchChars = 36000;

  /// Plafond d'extrait par document texte dans un lot.
  static const int maxCharsPerTextDoc = 10000;

  /// Nombre maximal d'images par lot.
  static const int maxImagesPerBatch = 3;

  /// Instruction système pour le résumé par lot (JSON strict).
  static const String batchSystemInstruction = '''
Tu es un Analyste Produit & Architecte SI expert chargé d'indexer des documents de brief projet.
Pour chaque document fourni, produis un résumé métier fidèle et dense (2 à 3 phrases en français) ainsi que 3 à 6 mots-clés/thèmes clés.
- Pour un document texte / PRD / spécification / JSON / YAML / TOML / code : précise le rôle du document, le périmètre fonctionnel ou technique couvert, les acteurs/entités clés et les codes éventuels (E01, FEAT-xx, RG-xxx…).
- Pour une image / capture / maquette / schéma : décris précisément ce qui est visible (type d'écran ou de diagramme, zones principales, données/champs clés, actions ou flux représentés).

Réponds EXCLUSIVEMENT avec un objet JSON valide (aucun Markdown, aucun texte hors JSON) au format exact :
{
  "summaries": [
    {
      "fingerprint": "<empreinte exacte fournie>",
      "summary": "<résumé concis 2-3 phrases en français>",
      "topics": ["thème 1", "thème 2", "thème 3"]
    }
  ]
}
''';

  /// Instruction système pour la synthèse globale du dossier de brief.
  static const String overviewSystemInstruction = '''
Tu es un Architecte Produit senior chargé de rédiger la synthèse exécutive d'un dossier de brief projet.
À partir des résumés individuels des documents, produis une synthèse globale claire et structurée en 4 à 6 phrases en français (objectifs métier, périmètre fonctionnel, typologie des documents disponibles et points saillants).

Réponds EXCLUSIVEMENT avec un objet JSON valide (aucun Markdown, aucun texte hors JSON) au format exact :
{
  "globalOverview": "<synthèse globale en français>"
}
''';

  /// Découpe en lots bornés uniquement les documents non encore résumés
  /// (ou tous les documents lorsque [forceRegenerate] vaut `true`).
  static List<BriefSummarizerBatch> planPendingBatches(
    List<VibeChatAttachment> documents,
    SpecBriefIndex currentIndex, {
    bool forceRegenerate = false,
  }) {
    final pendingText = <BriefSummarizerItem>[];
    final pendingImages = <BriefSummarizerItem>[];

    for (var i = 0; i < documents.length; i++) {
      final doc = documents[i];
      final structure = BriefDocumentStructureExtractor.extract(doc);
      if (!forceRegenerate &&
          currentIndex.summaryForFingerprint(structure.contentFingerprint) !=
              null) {
        continue;
      }
      final item = BriefSummarizerItem(
        index: i,
        document: doc,
        structure: structure,
      );
      if (doc.isImage) {
        if (doc.bytes.isNotEmpty) {
          pendingImages.add(item);
        }
      } else if (doc.textContent != null && doc.textContent!.trim().isNotEmpty) {
        pendingText.add(item);
      }
    }

    final batches = <BriefSummarizerBatch>[];

    // Lots texte bornés en nombre de fichiers et en volume de caractères.
    var currentItems = <BriefSummarizerItem>[];
    var currentChars = 0;
    for (final item in pendingText) {
      final rawLen = item.document.textContent!.length;
      final excerptLen = rawLen > maxCharsPerTextDoc
          ? maxCharsPerTextDoc
          : rawLen;
      if (currentItems.isNotEmpty &&
          (currentItems.length >= maxTextDocsPerBatch ||
              currentChars + excerptLen > maxTextBatchChars)) {
        batches.add(
          BriefSummarizerBatch(items: currentItems, isImageBatch: false),
        );
        currentItems = <BriefSummarizerItem>[];
        currentChars = 0;
      }
      currentItems.add(item);
      currentChars += excerptLen;
    }
    if (currentItems.isNotEmpty) {
      batches.add(
        BriefSummarizerBatch(items: currentItems, isImageBatch: false),
      );
    }

    // Lots images (max 3 images par appel).
    for (var i = 0; i < pendingImages.length; i += maxImagesPerBatch) {
      final end = (i + maxImagesPerBatch).clamp(0, pendingImages.length);
      batches.add(
        BriefSummarizerBatch(
          items: pendingImages.sublist(i, end),
          isImageBatch: true,
        ),
      );
    }

    return batches;
  }

  /// Construit le prompt utilisateur d'un lot [batch] et retourne les pièces
  /// jointes image éventuelles à transmettre au modèle.
  static ({String prompt, List<VibeChatAttachment> attachments}) buildBatchRequest(
    BriefSummarizerBatch batch, {
    required String projectName,
  }) {
    final buf = StringBuffer()
      ..writeln('Projet : « $projectName »')
      ..writeln(
        batch.isImageBatch
            ? 'Décris chaque image jointe ci-dessous et renvoie le JSON "summaries" en respectant exactement chaque "fingerprint".'
            : 'Résume chaque document ci-dessous et renvoie le JSON "summaries" en respectant exactement chaque "fingerprint".',
      )
      ..writeln();

    final attachments = <VibeChatAttachment>[];
    for (final item in batch.items) {
      final s = item.structure;
      buf
        ..writeln('--- DOCUMENT #${item.index} ---')
        ..writeln('name: ${item.document.name}')
        ..writeln('fingerprint: ${s.contentFingerprint}')
        ..writeln('mimeType: ${item.document.mimeType}');
      if (s.title.isNotEmpty) buf.writeln('title: ${s.title}');
      if (s.detectedCodes.isNotEmpty) {
        buf.writeln('codes: ${s.detectedCodes.join(', ')}');
      }
      if (batch.isImageBatch) {
        buf.writeln('(Image jointe en pièce jointe : "${item.document.name}")');
        attachments.add(item.document);
      } else {
        final raw = item.document.textContent ?? '';
        final excerpt = raw.length <= maxCharsPerTextDoc
            ? raw
            : '${raw.substring(0, maxCharsPerTextDoc)}\n[… tronqué sur ${raw.length} caractères au total …]';
        buf
          ..writeln('content:')
          ..writeln(excerpt);
      }
      buf.writeln();
    }

    return (prompt: buf.toString(), attachments: attachments);
  }

  /// Parse la réponse JSON d'un lot et retourne les résumés valides indexés par empreinte.
  static Map<String, SpecBriefDocumentAiSummary> parseBatchResponse(
    String rawResponse,
    BriefSummarizerBatch batch, {
    DateTime? now,
  }) {
    final decoded = _decodeJsonObject(rawResponse);
    if (decoded == null) return const <String, SpecBriefDocumentAiSummary>{};
    final rawList = decoded['summaries'];
    if (rawList is! List) return const <String, SpecBriefDocumentAiSummary>{};

    final validFingerprints = <String>{
      for (final item in batch.items) item.structure.contentFingerprint,
    };
    final byName = <String, String>{
      for (final item in batch.items)
        item.document.name.toLowerCase(): item.structure.contentFingerprint,
    };
    final ts = (now ?? DateTime.now().toUtc()).toUtc();
    final results = <String, SpecBriefDocumentAiSummary>{};

    for (final rawEntry in rawList) {
      if (rawEntry is! Map) continue;
      final summary = (rawEntry['summary'] as String?)?.trim() ?? '';
      if (summary.isEmpty) continue;
      var fp = (rawEntry['fingerprint'] as String?)?.trim() ?? '';
      if (!validFingerprints.contains(fp)) {
        final rawName = (rawEntry['name'] as String?)?.trim().toLowerCase();
        if (rawName != null && byName.containsKey(rawName)) {
          fp = byName[rawName]!;
        } else if (batch.items.length == 1 && results.isEmpty) {
          fp = batch.items.single.structure.contentFingerprint;
        } else {
          continue;
        }
      }
      final topics = <String>[
        if (rawEntry['topics'] is List)
          for (final t in rawEntry['topics'] as List)
            if (t is String && t.trim().isNotEmpty) t.trim(),
      ];
      results[fp] = SpecBriefDocumentAiSummary(
        contentFingerprint: fp,
        summary: summary,
        topics: topics.take(6).toList(growable: false),
        summarizedAt: ts,
      );
    }

    return results;
  }

  /// Construit le prompt de synthèse globale à partir de l'index existant.
  static String buildOverviewPrompt(
    SpecForgeProject project,
    SpecBriefIndex index,
  ) {
    final buf = StringBuffer()
      ..writeln('Projet : « ${project.name} »')
      ..writeln('Nombre total de documents de brief : ${project.briefDocuments.length}')
      ..writeln()
      ..writeln('DOCUMENTS DU BRIEF :');

    for (var i = 0; i < project.briefDocuments.length; i++) {
      final doc = project.briefDocuments[i];
      final structure = BriefDocumentStructureExtractor.extract(doc);
      final ai = index.summaryForFingerprint(structure.contentFingerprint);
      buf.write('- ${doc.name} (${doc.isImage ? 'image' : doc.mimeType})');
      if (ai != null) {
        buf.writeln(' : ${ai.summary}');
      } else if (structure.title.isNotEmpty) {
        buf.writeln(' : ${structure.title}');
      } else {
        buf.writeln();
      }
    }
    return buf.toString();
  }

  /// Extrait `globalOverview` depuis la réponse JSON du modèle.
  static String parseOverviewResponse(String rawResponse) {
    final decoded = _decodeJsonObject(rawResponse);
    if (decoded == null) return '';
    return (decoded['globalOverview'] as String?)?.trim() ?? '';
  }

  static Map<String, Object?>? _decodeJsonObject(String raw) {
    var trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.startsWith('```')) {
      final firstNewline = trimmed.indexOf('\n');
      if (firstNewline > 0) {
        trimmed = trimmed.substring(firstNewline + 1);
      }
      if (trimmed.endsWith('```')) {
        trimmed = trimmed.substring(0, trimmed.length - 3);
      }
      trimmed = trimmed.trim();
    }
    final start = trimmed.indexOf('{');
    final end = trimmed.lastIndexOf('}');
    if (start < 0 || end <= start) return null;
    try {
      final decoded = jsonDecode(trimmed.substring(start, end + 1));
      if (decoded is Map) {
        return <String, Object?>{
          for (final e in decoded.entries)
            if (e.key is String) e.key as String: e.value,
        };
      }
    } catch (_) {}
    return null;
  }
}
