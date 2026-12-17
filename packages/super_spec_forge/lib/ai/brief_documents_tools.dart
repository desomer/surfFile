/// Outils IA lecture seule et constructeur d'index enrichi pour les documents
/// de brief d'un projet ([BriefDocumentsToolExecutor]).
///
/// Fournit un accès économique en tokens aux documents importés à l'étape 1
/// (`project.briefDocuments`) à travers tous les wizards de la session
/// Spécifications :
/// - [buildPromptIndex] / [buildPromptBlock] : injecte un index enrichi borné
///   (structure déterministe + résumés IA éventuels, jamais de contenu brut) ;
/// - `list_brief_documents` : liste/filtre l'index enrichi complet ;
/// - `search_brief_documents` : recherche plein texte bornée avec extraits et lignes ;
/// - `read_brief_document` : lecture paginée par lignes (ou retour d'image en pièce jointe).
library;

import 'dart:convert';

import 'package:super_container_layout/super_container_layout.dart';

import '../models/hybrid_search_models.dart';
import '../models/spec_brief_index.dart';
import '../models/spec_forge_project.dart';
import '../services/brief_document_structure_extractor.dart';

/// Déclarations, indexation prompt et exécution des 3 outils lecture seule
/// d'exploration des documents de brief d'un projet.
abstract final class BriefDocumentsToolExecutor {
  /// Noms des 3 outils lecture seule de consultation des documents de brief.
  static const Set<String> toolNames = <String>{
    'list_brief_documents',
    'search_brief_documents',
    'read_brief_document',
  };

  /// Budget par défaut (en caractères) de l'index enrichi injecté dans un prompt.
  static const int defaultPromptIndexBudgetChars = 12000;

  /// Nombre maximal par défaut de lignes retournées par `read_brief_document`.
  static const int defaultReadMaxLines = 200;

  /// Plafond absolu de lignes retournées par `read_brief_document`.
  static const int maxReadLinesCap = 400;

  /// Plafond en caractères retournés par `read_brief_document`.
  static const int maxReadChars = 16000;

  /// Nombre maximal de correspondances retournées par `search_brief_documents`.
  static const int defaultSearchMaxMatches = 25;

  /// Plafond absolu de correspondances retournées par `search_brief_documents`.
  static const int maxSearchMatchesCap = 40;

  /// Plafond en caractères retournés par `search_brief_documents`.
  static const int maxSearchChars = 12000;

  /// Lignes de guide associées aux 3 outils de brief.
  static const List<(String, String)> guideLines = <(String, String)>[
    (
      'list_brief_documents',
      'liste ou filtre l\'index enrichi complet des documents de brief du projet (titre, plan de sections avec numéros de ligne, clés racine, codes métier, résumé IA éventuel et type image/texte).',
    ),
    (
      'search_brief_documents',
      'recherche un mot-clé ou une expression dans l\'ensemble des documents de brief (contenu texte, titres, sections et résumés IA) et renvoie des extraits ciblés avec numéros de ligne.',
    ),
    (
      'read_brief_document',
      'lit une plage de lignes précise d\'un document de brief texte (via index ou name + startLine/maxLines) ou inspecte une image de brief à la demande sans charger tout le dossier.',
    ),
  ];

  /// Déclarations de schéma des 3 outils pour les API LLM.
  static const List<VibeToolDeclaration> declarations = <VibeToolDeclaration>[
    VibeToolDeclaration(
      name: 'list_brief_documents',
      description:
          'Liste ou filtre l’index enrichi des documents de brief importés sur le projet (structure, sections avec numéros de ligne, clés racine, codes métier détectés et résumé IA si disponible).',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'query': <String, Object?>{
            'type': 'string',
            'description':
                'Filtre optionnel insensible à la casse sur le nom, le titre, les thèmes, les codes ou les sections.',
          },
          'kind': <String, Object?>{
            'type': 'string',
            'enum': <String>['all', 'text', 'image'],
            'description':
                'Filtre optionnel par nature de document ("all", "text" ou "image").',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'search_brief_documents',
      description:
          'Recherche un texte dans tous les documents de brief du projet (contenu texte, titres, sections, résumés IA) et retourne les occurrences avec nom de fichier et numéro de ligne.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'query': <String, Object?>{
            'type': 'string',
            'description': 'Mot-clé, code (ex. E03, RG-001) ou expression à rechercher.',
          },
          'caseSensitive': <String, Object?>{
            'type': 'boolean',
            'description': 'Sensibilité à la casse (faux par défaut).',
          },
          'maxMatches': <String, Object?>{
            'type': 'integer',
            'description': 'Nombre maximal de correspondances (défaut 25, max 40).',
          },
          'contextLines': <String, Object?>{
            'type': 'integer',
            'description':
                'Nombre de lignes de contexte autour de chaque occurrence (0 à 3, défaut 1).',
          },
          'mode': <String, Object?>{
            'type': 'string',
            'enum': <String>['hybrid', 'exact', 'semantic'],
            'description':
                'Mode de recherche : "hybrid" (défaut, combine correspondances exactes + chunks sémantiques SQLite), "exact" (sous-chaîne ligne par ligne) ou "semantic" (proximité conceptuelle).',
          },
        },
        'required': <String>['query'],
      },
    ),
    VibeToolDeclaration(
      name: 'read_brief_document',
      description:
          'Lit une portion paginée d’un document de brief texte (en ciblant directement startLine issu de l’index ou d’une recherche) ou charge une image de brief pour inspection visuelle.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'index': <String, Object?>{
            'type': 'integer',
            'description':
                'Indice (base 0) du document dans l’index des documents de brief.',
          },
          'name': <String, Object?>{
            'type': 'string',
            'description':
                'Nom complet ou partiel du document de brief (alternatif à index).',
          },
          'startLine': <String, Object?>{
            'type': 'integer',
            'description': 'Ligne de début (base 1, défaut 1) pour un fichier texte.',
          },
          'maxLines': <String, Object?>{
            'type': 'integer',
            'description':
                'Nombre maximal de lignes à retourner (défaut 200, max 400).',
          },
        },
      },
    ),
  ];

  /// Construit l'objet JSON d'index enrichi borné destiné à être injecté dans un
  /// prompt (retourne `null` si [project.briefDocuments] est vide).
  static Map<String, Object?>? buildPromptIndex(
    SpecForgeProject project, {
    int maxChars = defaultPromptIndexBudgetChars,
  }) {
    final docs = project.briefDocuments;
    if (docs.isEmpty) return null;

    final overview = project.briefIndex.globalOverview.trim();
    final entries = <Map<String, Object?>>[];
    var estimatedChars = overview.length + 260;
    var truncated = false;

    for (var i = 0; i < docs.length; i++) {
      final fullEntry = _buildEntryJson(
        index: i,
        doc: docs[i],
        briefIndex: project.briefIndex,
        includePath: false,
        compact: false,
      );
      final encodedLen = jsonEncode(fullEntry).length + 2;
      if (estimatedChars + encodedLen <= maxChars) {
        entries.add(fullEntry);
        estimatedChars += encodedLen;
        continue;
      }
      final compactEntry = _buildEntryJson(
        index: i,
        doc: docs[i],
        briefIndex: project.briefIndex,
        includePath: false,
        compact: true,
      );
      final compactLen = jsonEncode(compactEntry).length + 2;
      if (estimatedChars + compactLen <= maxChars) {
        entries.add(compactEntry);
        estimatedChars += compactLen;
        continue;
      }
      truncated = true;
      break;
    }

    return <String, Object?>{
      'totalDocuments': docs.length,
      'indexedDocuments': entries.length,
      if (truncated) 'truncated': true,
      if (overview.isNotEmpty) 'globalOverview': overview,
      'accessHint':
          'Mode économique actif : seuls les plans/résumés sont inclus ici. '
          'Appelle read_brief_document(index, startLine, maxLines) pour lire directement une section utile, '
          'search_brief_documents(query) pour rechercher un terme précis, '
          'ou list_brief_documents() pour voir tout l’index.',
      'documents': entries,
    };
  }

  /// Construit un bloc texte formaté prêt à être inséré dans les prompts
  /// (UX, QA, Coûts, etc.). Retourne `''` si aucun document de brief n'existe.
  static String buildPromptBlock(
    SpecForgeProject project, {
    int maxChars = defaultPromptIndexBudgetChars,
  }) {
    final index = buildPromptIndex(project, maxChars: maxChars);
    if (index == null) return '';
    final encoded = const JsonEncoder.withIndent('  ').convert(index);
    return [
      'INDEX ENRICHI DES DOCUMENTS DE BRIEF DU PROJET (ACCÈS À LA DEMANDE) :',
      'Consulte uniquement les extraits pertinents via `read_brief_document`, `search_brief_documents` ou `list_brief_documents` :',
      encoded,
    ].join('\n');
  }

  /// Construit la map d'exécuteurs des 3 outils brief pour [SpecForgeToolRegistry].
  static Map<String, VibeToolHandler> buildExecutors({
    required SpecForgeProject? Function() readProject,
    Future<HybridSearchResponse> Function(HybridSearchQuery query)?
    hybridSearch,
  }) => <String, VibeToolHandler>{
    for (final name in toolNames)
      name: (call) => executeAsync(
        call,
        project: readProject(),
        hybridSearch: hybridSearch,
      ),
  };

  /// Exécute de façon asynchrone l'un des 3 outils de consultation des briefs,
  /// en exploitant l'index hybride (chunks paginés par lignes) pour
  /// `search_brief_documents` lorsque [hybridSearch] est fourni.
  static Future<VibeToolResult> executeAsync(
    VibeToolCall call, {
    required SpecForgeProject? project,
    Future<HybridSearchResponse> Function(HybridSearchQuery query)?
    hybridSearch,
  }) async {
    if (project == null) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message:
            'Aucun projet actif : impossible de consulter les documents de brief.',
      );
    }
    if (call.name == 'search_brief_documents' && hybridSearch != null) {
      final modeRaw = (call.arguments['mode'] as String?)?.trim().toLowerCase();
      if (modeRaw != 'exact') {
        return _searchBriefDocumentsHybrid(
          call,
          project,
          hybridSearch: hybridSearch,
        );
      }
    }
    return execute(call, project: project);
  }

  static Future<VibeToolResult> _searchBriefDocumentsHybrid(
    VibeToolCall call,
    SpecForgeProject project, {
    required Future<HybridSearchResponse> Function(HybridSearchQuery query)
    hybridSearch,
  }) async {
    final rawQuery = (call.arguments['query'] as String?)?.trim() ?? '';
    if (rawQuery.isEmpty) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Le paramètre "query" est obligatoire et non vide.',
      );
    }
    final rawMax = call.arguments['maxMatches'];
    final maxMatches = rawMax is num
        ? rawMax.toInt().clamp(1, maxSearchMatchesCap)
        : defaultSearchMaxMatches;
    final modeRaw = (call.arguments['mode'] as String?)?.trim().toLowerCase();
    final requestedMode = modeRaw == 'semantic'
        ? HybridSearchMode.semantic
        : HybridSearchMode.hybrid;

    final response = await hybridSearch(
      HybridSearchQuery(
        query: rawQuery,
        entityKinds: const <HybridEntityKind>{HybridEntityKind.briefChunk},
        projectIds: <String>{project.id},
        mode: requestedMode,
        limit: maxMatches,
        minScore: 18.0,
      ),
    );

    if (response.hits.isEmpty) {
      // Repli automatique sur la recherche exacte ligne par ligne si le chunking n'est pas encore indexé.
      return _searchBriefDocuments(call, project);
    }

    final matches = <Map<String, Object?>>[];
    var usedChars = 0;
    var truncated = false;

    for (final hit in response.hits) {
      final docIdx = (hit.metadata['docIndex'] as num?)?.toInt() ?? 0;
      final fileName =
          (hit.metadata['fileName'] as String?) ?? hit.title;
      final startLine = (hit.metadata['startLine'] as num?)?.toInt() ?? 1;
      final endLine = (hit.metadata['endLine'] as num?)?.toInt() ?? startLine;
      final isImage = hit.metadata['isImage'] == true;
      final section = (hit.metadata['sectionHeading'] as String?) ?? '';

      final entry = <String, Object?>{
        'index': docIdx,
        'name': fileName,
        'kind': isImage ? 'image' : 'text',
        'line': startLine,
        'startLine': startLine,
        'endLine': endLine,
        if (section.isNotEmpty) 'sectionHeading': section,
        'matchKind': hit.matchKind.id,
        'score': double.parse(hit.score.toStringAsFixed(1)),
        'snippet': hit.snippet,
      };
      final encodedLen = jsonEncode(entry).length;
      if (usedChars + encodedLen > maxSearchChars && matches.isNotEmpty) {
        truncated = true;
        break;
      }
      matches.add(entry);
      usedChars += encodedLen;
      if (matches.length >= maxMatches) break;
    }

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'query': rawQuery,
        'searchEngine': 'sqlite_hybrid',
        'effectiveMode': response.effectiveMode.id,
        'usedVectors': response.usedVectors,
        'totalDocuments': project.briefDocuments.length,
        'matchCount': matches.length,
        'truncated': truncated,
        'matches': matches,
      },
    );
  }

  /// Résumé humain concis d'un résultat d'outil brief pour les traces UI.
  static String? summarizeResult(VibeToolResult result) {
    if (!toolNames.contains(result.name)) return null;
    if (result.isError) return result.data['error'] as String? ?? 'Erreur';
    final data = result.data;
    return switch (result.name) {
      'list_brief_documents' =>
        '${data['matchedCount'] ?? 0}/${data['totalDocuments'] ?? 0} doc(s) de brief',
      'search_brief_documents' =>
        '${data['matchCount'] ?? 0} occurrence(s) pour « ${data['query'] ?? ''} »',
      'read_brief_document' => data['kind'] == 'image'
          ? 'Image « ${data['name'] ?? ''} »'
          : '« ${data['name'] ?? ''} » (L${data['startLine'] ?? 1}–L${data['endLine'] ?? 1}/${data['totalLines'] ?? 0})',
      _ => null,
    };
  }

  /// Exécute l'un des 3 outils de consultation des documents de brief.
  static VibeToolResult execute(
    VibeToolCall call, {
    required SpecForgeProject? project,
  }) {
    if (project == null) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Aucun projet actif : impossible de consulter les documents de brief.',
      );
    }
    return switch (call.name) {
      'list_brief_documents' => _listBriefDocuments(call, project),
      'search_brief_documents' => _searchBriefDocuments(call, project),
      'read_brief_document' => _readBriefDocument(call, project),
      _ => VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Outil brief inconnu : ${call.name}',
      ),
    };
  }

  static VibeToolResult _listBriefDocuments(
    VibeToolCall call,
    SpecForgeProject project,
  ) {
    final docs = project.briefDocuments;
    final query = (call.arguments['query'] as String?)?.trim().toLowerCase() ?? '';
    final kindFilter =
        (call.arguments['kind'] as String?)?.trim().toLowerCase() ?? 'all';

    final items = <Map<String, Object?>>[];
    for (var i = 0; i < docs.length; i++) {
      final doc = docs[i];
      if (kindFilter == 'text' && doc.isImage) continue;
      if (kindFilter == 'image' && !doc.isImage) continue;

      final entry = _buildEntryJson(
        index: i,
        doc: doc,
        briefIndex: project.briefIndex,
        includePath: true,
        compact: false,
      );
      if (query.isNotEmpty) {
        final haystack = jsonEncode(entry).toLowerCase();
        if (!haystack.contains(query)) continue;
      }
      items.add(entry);
    }

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'totalDocuments': docs.length,
        'matchedCount': items.length,
        if (project.briefIndex.globalOverview.trim().isNotEmpty)
          'globalOverview': project.briefIndex.globalOverview.trim(),
        'documents': items,
      },
    );
  }

  static VibeToolResult _searchBriefDocuments(
    VibeToolCall call,
    SpecForgeProject project,
  ) {
    final rawQuery = (call.arguments['query'] as String?)?.trim() ?? '';
    if (rawQuery.isEmpty) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Le paramètre "query" est obligatoire et non vide.',
      );
    }
    final caseSensitive = call.arguments['caseSensitive'] == true;
    final rawMax = call.arguments['maxMatches'];
    final maxMatches = rawMax is num
        ? rawMax.toInt().clamp(1, maxSearchMatchesCap)
        : defaultSearchMaxMatches;
    final rawContext = call.arguments['contextLines'];
    final contextLines = rawContext is num ? rawContext.toInt().clamp(0, 3) : 1;

    final needle = caseSensitive ? rawQuery : rawQuery.toLowerCase();
    final matches = <Map<String, Object?>>[];
    var usedChars = 0;
    var truncated = false;

    for (var i = 0; i < project.briefDocuments.length; i++) {
      if (matches.length >= maxMatches || usedChars >= maxSearchChars) {
        truncated = true;
        break;
      }
      final doc = project.briefDocuments[i];
      final structure = BriefDocumentStructureExtractor.extract(doc);
      final aiSummary = project.briefIndex.summaryForFingerprint(
        structure.contentFingerprint,
      );

      if (doc.isImage || doc.textContent == null) {
        final summaryText = aiSummary?.summary ?? '';
        final target = caseSensitive
            ? '${doc.name} $summaryText ${(aiSummary?.topics ?? const <String>[]).join(' ')}'
            : '${doc.name} $summaryText ${(aiSummary?.topics ?? const <String>[]).join(' ')}'
                  .toLowerCase();
        if (target.contains(needle)) {
          final hit = <String, Object?>{
            'index': i,
            'name': doc.name,
            'kind': 'image',
            if (summaryText.isNotEmpty) 'aiSummary': summaryText,
          };
          matches.add(hit);
          usedChars += jsonEncode(hit).length;
        }
        continue;
      }

      final lines = doc.textContent!.split(RegExp(r'\r?\n'));
      for (var lineIdx = 0; lineIdx < lines.length; lineIdx++) {
        final line = lines[lineIdx];
        final candidate = caseSensitive ? line : line.toLowerCase();
        if (!candidate.contains(needle)) continue;

        final start = (lineIdx - contextLines).clamp(0, lines.length - 1);
        final end = (lineIdx + contextLines).clamp(0, lines.length - 1);
        final snippetBuf = StringBuffer();
        for (var j = start; j <= end; j++) {
          if (snippetBuf.isNotEmpty) snippetBuf.writeln();
          final rawLine = lines[j];
          final clipped = rawLine.length > 260
              ? '${rawLine.substring(0, 259)}…'
              : rawLine;
          snippetBuf.write('L${j + 1}: $clipped');
        }
        final snippet = snippetBuf.toString();
        if (usedChars + snippet.length > maxSearchChars && matches.isNotEmpty) {
          truncated = true;
          break;
        }
        matches.add(<String, Object?>{
          'index': i,
          'name': doc.name,
          'line': lineIdx + 1,
          'snippet': snippet,
        });
        usedChars += snippet.length + doc.name.length + 32;
        if (matches.length >= maxMatches) {
          truncated = true;
          break;
        }
      }
    }

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'query': rawQuery,
        'totalDocuments': project.briefDocuments.length,
        'matchCount': matches.length,
        'truncated': truncated,
        'matches': matches,
      },
    );
  }

  static VibeToolResult _readBriefDocument(
    VibeToolCall call,
    SpecForgeProject project,
  ) {
    final docs = project.briefDocuments;
    if (docs.isEmpty) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Aucun document de brief n’est importé sur ce projet.',
      );
    }

    int? resolvedIndex;
    final rawIndex = call.arguments['index'];
    if (rawIndex is num) {
      final idx = rawIndex.toInt();
      if (idx >= 0 && idx < docs.length) {
        resolvedIndex = idx;
      } else {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message:
              'Indice de document hors limites ($idx ; plage valide : 0..${docs.length - 1}).',
        );
      }
    }

    if (resolvedIndex == null) {
      final rawName = (call.arguments['name'] as String?)?.trim() ?? '';
      if (rawName.isEmpty) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message:
              'Précisez "index" (base 0) ou "name" pour identifier le document de brief.',
        );
      }
      final lower = rawName.toLowerCase();
      // 1. Correspondance exacte
      for (var i = 0; i < docs.length; i++) {
        if (docs[i].name.toLowerCase() == lower) {
          resolvedIndex = i;
          break;
        }
      }
      // 2. Correspondance suffixe (nom de fichier sans préfixe dossier) ou sous-chaîne
      if (resolvedIndex == null) {
        for (var i = 0; i < docs.length; i++) {
          final candidate = docs[i].name.toLowerCase();
          if (candidate.endsWith('/$lower') || candidate.contains(lower)) {
            resolvedIndex = i;
            break;
          }
        }
      }
      if (resolvedIndex == null) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: 'Document de brief introuvable : "$rawName".',
        );
      }
    }

    final doc = docs[resolvedIndex];
    final structure = BriefDocumentStructureExtractor.extract(doc);
    final aiSummary = project.briefIndex.summaryForFingerprint(
      structure.contentFingerprint,
    );

    if (doc.isImage || doc.textContent == null) {
      return VibeToolResult(
        callId: call.id,
        name: call.name,
        data: <String, Object?>{
          'index': resolvedIndex,
          'name': doc.name,
          'mimeType': doc.mimeType,
          'kind': 'image',
          'bytes': doc.bytes.length,
          if (aiSummary != null) 'aiSummary': aiSummary.summary,
          if (aiSummary != null && aiSummary.topics.isNotEmpty)
            'topics': aiSummary.topics,
          'attachedImage': doc.bytes.isNotEmpty,
        },
        attachments: doc.bytes.isNotEmpty
            ? <VibeChatAttachment>[doc]
            : const <VibeChatAttachment>[],
      );
    }

    final lines = doc.textContent!.split(RegExp(r'\r?\n'));
    final totalLines = lines.length;
    final rawStart = call.arguments['startLine'];
    final startLine = rawStart is num
        ? rawStart.toInt().clamp(1, totalLines > 0 ? totalLines : 1)
        : 1;
    final rawMaxLines = call.arguments['maxLines'];
    final maxLines = rawMaxLines is num
        ? rawMaxLines.toInt().clamp(1, maxReadLinesCap)
        : defaultReadMaxLines;

    final out = StringBuffer();
    var endLine = startLine - 1;
    var truncatedByChars = false;
    for (var i = startLine - 1; i < totalLines && (i - (startLine - 1)) < maxLines; i++) {
      final numbered = 'L${i + 1}: ${lines[i]}';
      if (out.isNotEmpty && out.length + numbered.length + 1 > maxReadChars) {
        truncatedByChars = true;
        break;
      }
      if (out.isNotEmpty) out.writeln();
      out.write(numbered);
      endLine = i + 1;
    }

    final hasMore = endLine < totalLines;
    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'index': resolvedIndex,
        'name': doc.name,
        'mimeType': doc.mimeType,
        'kind': 'text',
        'totalLines': totalLines,
        'startLine': startLine,
        'endLine': endLine,
        'hasMore': hasMore,
        if (hasMore) 'nextStartLine': endLine + 1,
        if (truncatedByChars) 'truncatedByChars': true,
        'content': out.toString(),
      },
    );
  }

  static Map<String, Object?> _buildEntryJson({
    required int index,
    required VibeChatAttachment doc,
    required SpecBriefIndex briefIndex,
    required bool includePath,
    required bool compact,
  }) {
    final structure = BriefDocumentStructureExtractor.extract(doc);
    final aiSummary = briefIndex.summaryForFingerprint(
      structure.contentFingerprint,
    );
    final sections = compact
        ? structure.sections.take(3).toList(growable: false)
        : structure.sections;

    return <String, Object?>{
      'index': index,
      'name': doc.name,
      'kind': doc.isImage ? 'image' : 'text',
      'mimeType': doc.mimeType,
      if (structure.lineCount > 0) 'lines': structure.lineCount,
      'bytes': structure.byteLength,
      if (includePath && doc.path != null && doc.path!.trim().isNotEmpty)
        'path': doc.path,
      if (structure.title.isNotEmpty) 'title': structure.title,
      if (aiSummary != null) 'aiSummary': aiSummary.summary,
      if (!compact && aiSummary != null && aiSummary.topics.isNotEmpty)
        'topics': aiSummary.topics,
      if (sections.isNotEmpty)
        'sections': [
          for (final s in sections) '${s.heading} (L${s.line})',
        ],
      if (!compact && structure.rootKeys.isNotEmpty)
        'rootKeys': structure.rootKeys,
      if (!compact && structure.symbols.isNotEmpty)
        'symbols': structure.symbols,
      if (structure.detectedCodes.isNotEmpty)
        'codes': compact
            ? structure.detectedCodes.take(6).toList(growable: false)
            : structure.detectedCodes,
    };
  }
}
