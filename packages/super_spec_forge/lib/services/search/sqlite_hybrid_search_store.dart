/// Store SQLite hybride embarqué (FTS5 BM25 + vecteurs `Float32List` BLOB +
/// fusion RRF) persisté dans `<workspace>/.local/search_index.sqlite`
/// ([SqliteHybridSearchStore]).
///
/// Conçu pour une volumétrie Desktop d'entreprise (1 000 à 50 000 fragments) :
/// - table `documents` + table virtuelle FTS5 `documents_fts` (`unicode61 remove_diacritics 2`) ;
/// - table `document_vectors` stockant chaque embedding normalisé/brut en BLOB
///   `Float32List` little-endian avec sa norme L2 précalculée ;
/// - invalidation automatique des vecteurs si `model_key` change, sans perdre FTS5 ;
/// - calcul de similarité cosinus exact exécuté en `Isolate.run` au-delà d'un
///   seuil de taille pour préserver la fluidité UI à 60 fps ;
/// - fusion RRF (Reciprocal Rank Fusion) préservant la précision sur les codes
///   métiers (`RG-042`, `EXF-012`, `ADR-004`) tout en révélant la proximité sémantique.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:sqlite3/sqlite3.dart';

import '../../models/hybrid_search_models.dart';

/// Résultat d'une synchronisation incrémentale d'un `sourceKey` dans SQLite.
@immutable
class HybridSourceSyncStats {
  /// Construit des statistiques de synchronisation.
  const HybridSourceSyncStats({
    required this.insertedOrUpdated,
    required this.unchanged,
    required this.deleted,
  });

  /// Nombre de fragments insérés ou mis à jour (empreinte modifiée).
  final int insertedOrUpdated;

  /// Nombre de fragments inchangés (vecteur existant conservé).
  final int unchanged;

  /// Nombre de fragments obsolètes supprimés.
  final int deleted;
}

/// Fragment en attente de vectorisation pour un modèle donné.
@immutable
class PendingVectorDocument {
  /// Construit une entrée à vectoriser.
  const PendingVectorDocument({
    required this.docId,
    required this.text,
  });

  /// Identifiant du fragment dans la table `documents`.
  final String docId;

  /// Texte consolidé à transmettre au fournisseur d'embeddings.
  final String text;
}

/// Compteurs globaux de la base SQLite hybride.
@immutable
class HybridStoreStats {
  /// Construit les statistiques du store.
  const HybridStoreStats({
    required this.totalDocs,
    required this.vectorizedDocs,
    required this.pendingVectorDocs,
  });

  /// Nombre total de documents indexés dans `documents` / FTS5.
  final int totalDocs;

  /// Nombre de documents disposant d'un vecteur pour le modèle actif.
  final int vectorizedDocs;

  /// Nombre de documents restant à vectoriser pour le modèle actif.
  final int pendingVectorDocs;
}

/// Store SQLite hybride local (FTS5 + vecteurs BLOB + fusion RRF).
class SqliteHybridSearchStore {
  /// Crée un store persistant sur disque à [databasePath].
  SqliteHybridSearchStore(this.databasePath, {this.enableWal = true});

  /// Crée un store en mémoire (`:memory:`), idéal pour les tests unitaires.
  SqliteHybridSearchStore.inMemory()
    : databasePath = ':memory:',
      enableWal = false;

  /// Version du schéma SQLite interne.
  static const int schemaVersion = 1;

  /// Constante RRF standard (`k = 60`).
  static const double rrfK = 60.0;

  /// Seuil de vecteurs au-delà duquel le scan cosinus bascule en `Isolate.run`.
  static const int isolateScanThreshold = 800;

  /// Chemin du fichier SQLite (ou `:memory:`).
  final String databasePath;

  /// Active le mode `WAL` sur disque pour les lectures concurrentes.
  final bool enableWal;

  Database? _db;
  bool _closed = false;

  /// Indique si la base est actuellement ouverte et utilisable.
  bool get isOpen => _db != null && !_closed;

  Database get _database {
    final db = _db;
    if (db == null || _closed) {
      throw StateError('SqliteHybridSearchStore n’est pas ouvert.');
    }
    return db;
  }

  /// Ouvre la base SQLite et initialise/migre le schéma FTS5 + vecteurs.
  void open() {
    if (_db != null && !_closed) return;
    if (databasePath != ':memory:') {
      final parent = File(databasePath).parent;
      if (!parent.existsSync()) {
        parent.createSync(recursive: true);
      }
    }
    final db = databasePath == ':memory:'
        ? sqlite3.openInMemory()
        : sqlite3.open(databasePath);
    _db = db;
    _closed = false;

    db.execute('PRAGMA foreign_keys = ON;');
    db.execute('PRAGMA busy_timeout = 5000;');
    if (enableWal && databasePath != ':memory:') {
      db.execute('PRAGMA journal_mode = WAL;');
      db.execute('PRAGMA synchronous = NORMAL;');
    }

    _ensureSchema(db);
  }

  void _ensureSchema(Database db) {
    db.execute('''
      CREATE TABLE IF NOT EXISTS index_meta (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      );
    ''');

    final versionRows = db.select(
      "SELECT value FROM index_meta WHERE key = 'schema_version'",
    );
    final existingVersion = versionRows.isEmpty
        ? null
        : int.tryParse(versionRows.first['value'] as String? ?? '');

    if (existingVersion != null && existingVersion != schemaVersion) {
      db.execute('DROP TABLE IF EXISTS document_vectors;');
      db.execute('DROP TABLE IF EXISTS documents_fts;');
      db.execute('DROP TABLE IF EXISTS documents;');
    }

    db.execute('''
      CREATE TABLE IF NOT EXISTS documents (
        doc_id TEXT PRIMARY KEY,
        source_key TEXT NOT NULL,
        entity_kind TEXT NOT NULL,
        scope TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        project_id TEXT NOT NULL DEFAULT '',
        project_name TEXT NOT NULL DEFAULT '',
        feature_id TEXT NOT NULL DEFAULT '',
        feature_name TEXT NOT NULL DEFAULT '',
        domain_id TEXT NOT NULL DEFAULT '',
        domain_name TEXT NOT NULL DEFAULT '',
        code TEXT NOT NULL DEFAULT '',
        title TEXT NOT NULL DEFAULT '',
        body TEXT NOT NULL DEFAULT '',
        embedding_text TEXT NOT NULL DEFAULT '',
        metadata_json TEXT NOT NULL DEFAULT '{}',
        fingerprint TEXT NOT NULL,
        updated_at_ms INTEGER NOT NULL
      );
    ''');

    db.execute('''
      CREATE INDEX IF NOT EXISTS idx_documents_source ON documents(source_key);
    ''');
    db.execute('''
      CREATE INDEX IF NOT EXISTS idx_documents_scope ON documents(scope);
    ''');
    db.execute('''
      CREATE INDEX IF NOT EXISTS idx_documents_kind ON documents(entity_kind);
    ''');
    db.execute('''
      CREATE INDEX IF NOT EXISTS idx_documents_project ON documents(project_id);
    ''');
    db.execute('''
      CREATE INDEX IF NOT EXISTS idx_documents_domain ON documents(domain_id);
    ''');

    db.execute('''
      CREATE VIRTUAL TABLE IF NOT EXISTS documents_fts USING fts5(
        code,
        title,
        body,
        content='documents',
        content_rowid='rowid',
        tokenize='unicode61 remove_diacritics 2'
      );
    ''');

    db.execute('''
      CREATE TRIGGER IF NOT EXISTS documents_ai AFTER INSERT ON documents BEGIN
        INSERT INTO documents_fts(rowid, code, title, body)
        VALUES (new.rowid, new.code, new.title, new.body);
      END;
    ''');
    db.execute('''
      CREATE TRIGGER IF NOT EXISTS documents_ad AFTER DELETE ON documents BEGIN
        INSERT INTO documents_fts(documents_fts, rowid, code, title, body)
        VALUES ('delete', old.rowid, old.code, old.title, old.body);
      END;
    ''');
    db.execute('''
      CREATE TRIGGER IF NOT EXISTS documents_au AFTER UPDATE ON documents BEGIN
        INSERT INTO documents_fts(documents_fts, rowid, code, title, body)
        VALUES ('delete', old.rowid, old.code, old.title, old.body);
        INSERT INTO documents_fts(rowid, code, title, body)
        VALUES (new.rowid, new.code, new.title, new.body);
      END;
    ''');

    db.execute('''
      CREATE TABLE IF NOT EXISTS document_vectors (
        doc_id TEXT PRIMARY KEY REFERENCES documents(doc_id) ON DELETE CASCADE,
        model_key TEXT NOT NULL,
        dim INTEGER NOT NULL,
        norm REAL NOT NULL,
        vector_blob BLOB NOT NULL
      );
    ''');
    db.execute('''
      CREATE INDEX IF NOT EXISTS idx_vectors_model ON document_vectors(model_key);
    ''');

    db.execute(
      "INSERT OR REPLACE INTO index_meta(key, value) VALUES ('schema_version', ?)",
      <Object?>['$schemaVersion'],
    );
  }

  /// Ferme proprement la connexion SQLite (libère les verrous Windows).
  void close() {
    final db = _db;
    if (db != null && !_closed) {
      db.close();
    }
    _db = null;
    _closed = true;
  }

  /// Synchronise de manière incrémentale l'ensemble des fragments appartenant à [sourceKey].
  ///
  /// - Les fragments dont `fingerprint` est identique ne sont pas réécrits (leurs
  ///   vecteurs existants sont préservés).
  /// - Les fragments modifiés voient leur vecteur supprimé pour re-vectorisation.
  /// - Les fragments absents de [chunks] sont supprimés (cascade sur les vecteurs).
  HybridSourceSyncStats syncSource(
    String sourceKey,
    List<HybridDocumentChunk> chunks,
  ) {
    final db = _database;
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;

    final existingRows = db.select(
      'SELECT doc_id, fingerprint FROM documents WHERE source_key = ?',
      <Object?>[sourceKey],
    );
    final existingFingerprints = <String, String>{
      for (final r in existingRows)
        r['doc_id'] as String: r['fingerprint'] as String,
    };

    final incomingIds = <String>{};
    var insertedOrUpdated = 0;
    var unchanged = 0;

    db.execute('BEGIN IMMEDIATE;');
    try {
      final insertStmt = db.prepare('''
        INSERT INTO documents(
          doc_id, source_key, entity_kind, scope, entity_id,
          project_id, project_name, feature_id, feature_name,
          domain_id, domain_name, code, title, body, embedding_text,
          metadata_json, fingerprint, updated_at_ms
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(doc_id) DO UPDATE SET
          source_key = excluded.source_key,
          entity_kind = excluded.entity_kind,
          scope = excluded.scope,
          entity_id = excluded.entity_id,
          project_id = excluded.project_id,
          project_name = excluded.project_name,
          feature_id = excluded.feature_id,
          feature_name = excluded.feature_name,
          domain_id = excluded.domain_id,
          domain_name = excluded.domain_name,
          code = excluded.code,
          title = excluded.title,
          body = excluded.body,
          embedding_text = excluded.embedding_text,
          metadata_json = excluded.metadata_json,
          fingerprint = excluded.fingerprint,
          updated_at_ms = excluded.updated_at_ms
      ''');
      final deleteVectorStmt = db.prepare(
        'DELETE FROM document_vectors WHERE doc_id = ?',
      );
      final deleteDocStmt = db.prepare(
        'DELETE FROM documents WHERE doc_id = ?',
      );

      try {
        for (final chunk in chunks) {
          chunk.validate();
          incomingIds.add(chunk.docId);
          final prevFp = existingFingerprints[chunk.docId];
          if (prevFp == chunk.fingerprint) {
            unchanged++;
            continue;
          }
          insertStmt.execute(<Object?>[
            chunk.docId,
            chunk.sourceKey,
            chunk.entityKind.id,
            chunk.scope,
            chunk.entityId,
            chunk.projectId,
            chunk.projectName,
            chunk.featureId,
            chunk.featureName,
            chunk.domainId,
            chunk.domainName,
            chunk.code,
            chunk.title,
            chunk.body,
            chunk.embeddingText,
            jsonEncode(chunk.metadata),
            chunk.fingerprint,
            nowMs,
          ]);
          if (prevFp != null) {
            deleteVectorStmt.execute(<Object?>[chunk.docId]);
          }
          insertedOrUpdated++;
        }

        var deleted = 0;
        for (final oldId in existingFingerprints.keys) {
          if (!incomingIds.contains(oldId)) {
            deleteDocStmt.execute(<Object?>[oldId]);
            deleted++;
          }
        }

        db.execute('COMMIT;');
        return HybridSourceSyncStats(
          insertedOrUpdated: insertedOrUpdated,
          unchanged: unchanged,
          deleted: deleted,
        );
      } finally {
        insertStmt.close();
        deleteVectorStmt.close();
        deleteDocStmt.close();
      }
    } catch (_) {
      db.execute('ROLLBACK;');
      rethrow;
    }
  }

  /// Supprime tous les fragments associés à une liste de [sourceKeys] absents
  /// du workspace courant (ex. projet supprimé).
  int pruneSourcesNotIn(Set<String> activeSourceKeys) {
    final db = _database;
    final rows = db.select('SELECT DISTINCT source_key FROM documents');
    var removed = 0;
    db.execute('BEGIN IMMEDIATE;');
    try {
      final stmt = db.prepare('DELETE FROM documents WHERE source_key = ?');
      try {
        for (final r in rows) {
          final key = r['source_key'] as String;
          if (!activeSourceKeys.contains(key)) {
            stmt.execute(<Object?>[key]);
            removed += db.updatedRows;
          }
        }
      } finally {
        stmt.close();
      }
      db.execute('COMMIT;');
    } catch (_) {
      db.execute('ROLLBACK;');
      rethrow;
    }
    return removed;
  }

  /// Supprime tous les vecteurs ne correspondant pas à [modelKey] (changement de modèle).
  int purgeVectorsForOtherModels(String modelKey) {
    final db = _database;
    if (modelKey.trim().isEmpty) return 0;
    db.execute(
      'DELETE FROM document_vectors WHERE model_key != ?',
      <Object?>[modelKey],
    );
    return db.updatedRows;
  }

  /// Vide tous les vecteurs (utile pour « Réindexer / Re-vectoriser »).
  void clearAllVectors() {
    _database.execute('DELETE FROM document_vectors;');
  }

  /// Vide complètement la base (documents + vecteurs).
  void clearAll() {
    final db = _database;
    db.execute('DELETE FROM document_vectors;');
    db.execute('DELETE FROM documents;');
  }

  /// Retourne la taille totale sur disque (`.sqlite` + `-wal` + `-shm`) en octets.
  int computeDiskSizeBytes() {
    if (databasePath == ':memory:') return 0;
    var total = 0;
    for (final suffix in const <String>['', '-wal', '-shm']) {
      final f = File('$databasePath$suffix');
      if (f.existsSync()) {
        try {
          total += f.lengthSync();
        } catch (_) {
          // Ignore les erreurs transitoires d'accès fichier.
        }
      }
    }
    return total;
  }

  /// Collecte un instantané complet des statistiques, métadonnées PRAGMA et
  /// ventilations par type d'artefact et par projet.
  HybridIndexDiagnostics inspectDiagnostics({
    String modelKey = '',
    String providerLabel = 'FTS5 seul',
  }) {
    if (!isOpen) return HybridIndexDiagnostics.empty;
    final db = _database;
    final cleanModelKey = modelKey.trim();

    final journalRows = db.select('PRAGMA journal_mode;');
    final journalMode = journalRows.isEmpty
        ? '—'
        : '${journalRows.first.values.first}'.toUpperCase();
    final pageCount =
        (db.select('PRAGMA page_count;').first.values.first as num?)?.toInt() ??
        0;
    final pageSize =
        (db.select('PRAGMA page_size;').first.values.first as num?)?.toInt() ??
        0;
    final freelist =
        (db.select('PRAGMA freelist_count;').first.values.first as num?)
            ?.toInt() ??
        0;

    final baseStats = stats(modelKey: cleanModelKey);
    final totalVectorsAllModels =
        (db.select('SELECT COUNT(*) AS c FROM document_vectors').first['c']
                as num)
            .toInt();
    final orphanVectors = cleanModelKey.isEmpty
        ? totalVectorsAllModels
        : math.max(0, totalVectorsAllModels - baseStats.vectorizedDocs);

    var vectorDim = 0;
    if (cleanModelKey.isNotEmpty) {
      final dimRows = db.select(
        'SELECT dim FROM document_vectors WHERE model_key = ? LIMIT 1',
        <Object?>[cleanModelKey],
      );
      if (dimRows.isNotEmpty) {
        vectorDim = (dimRows.first['dim'] as num?)?.toInt() ?? 0;
      }
    }

    final sourcesCount =
        (db
                    .select(
                      'SELECT COUNT(DISTINCT source_key) AS c FROM documents',
                    )
                    .first['c']
                as num)
            .toInt();

    final maxUpdatedRaw =
        db
                .select('SELECT MAX(updated_at_ms) AS m FROM documents')
                .first['m']
            as num?;
    final lastUpdatedAt = maxUpdatedRaw == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(
            maxUpdatedRaw.toInt(),
            isUtc: true,
          );

    final byKind = <HybridEntityKind, int>{};
    for (final r in db.select(
      'SELECT entity_kind, COUNT(*) AS c FROM documents GROUP BY entity_kind ORDER BY c DESC',
    )) {
      final kind = HybridEntityKind.tryFromId(r['entity_kind'] as String?);
      if (kind != null) {
        byKind[kind] = (r['c'] as num).toInt();
      }
    }

    final byScope = <String, int>{};
    for (final r in db.select(
      'SELECT scope, COUNT(*) AS c FROM documents GROUP BY scope ORDER BY c DESC',
    )) {
      final scope = (r['scope'] as String? ?? '').trim();
      if (scope.isNotEmpty) {
        byScope[scope] = (r['c'] as num).toInt();
      }
    }

    final projectSummaries = <HybridProjectIndexSummary>[];
    final projRows = db.select(
      '''
      SELECT d.project_id,
             MAX(d.project_name) AS project_name,
             COUNT(d.doc_id) AS doc_count,
             COUNT(v.doc_id) AS vec_count
      FROM documents d
      LEFT JOIN document_vectors v
        ON v.doc_id = d.doc_id AND v.model_key = ?
      GROUP BY d.project_id
      ORDER BY doc_count DESC
      ''',
      <Object?>[cleanModelKey],
    );
    for (final r in projRows) {
      final pid = (r['project_id'] as String? ?? '').trim();
      final pname = (r['project_name'] as String? ?? '').trim();
      projectSummaries.add(
        HybridProjectIndexSummary(
          projectId: pid,
          projectName: pid.isEmpty
              ? 'Référentiels globaux (Design, ADR, Glossaire, Run)'
              : (pname.isEmpty ? pid : pname),
          docCount: (r['doc_count'] as num).toInt(),
          vectorCount: (r['vec_count'] as num).toInt(),
        ),
      );
    }

    return HybridIndexDiagnostics(
      databasePath: databasePath,
      isOpen: true,
      schemaVersion: schemaVersion,
      journalMode: journalMode,
      fileSizeBytes: computeDiskSizeBytes(),
      pageCount: pageCount,
      pageSizeBytes: pageSize,
      freelistCount: freelist,
      totalDocs: baseStats.totalDocs,
      vectorizedDocs: baseStats.vectorizedDocs,
      pendingVectorDocs: baseStats.pendingVectorDocs,
      orphanVectorDocs: orphanVectors,
      vectorDimension: vectorDim,
      distinctSourcesCount: sourcesCount,
      activeModelKey: cleanModelKey,
      providerLabel: providerLabel,
      lastUpdatedAt: lastUpdatedAt,
      countByEntityKind: byKind,
      countByScope: byScope,
      projectSummaries: projectSummaries,
    );
  }

  /// Optimise l'index FTS5 (`optimize`), force un checkpoint WAL et compacte la base (`VACUUM`).
  HybridOptimizeResult optimizeAndVacuum() {
    final db = _database;
    final sw = Stopwatch()..start();
    final sizeBefore = computeDiskSizeBytes();
    final freelistBefore =
        (db.select('PRAGMA freelist_count;').first.values.first as num?)
            ?.toInt() ??
        0;

    db.execute("INSERT INTO documents_fts(documents_fts) VALUES('optimize');");
    if (databasePath != ':memory:') {
      try {
        db.execute('PRAGMA wal_checkpoint(TRUNCATE);');
      } catch (_) {
        // Ignore si la base n'est pas en mode WAL.
      }
    }
    db.execute('VACUUM;');
    if (databasePath != ':memory:') {
      try {
        db.execute('PRAGMA wal_checkpoint(TRUNCATE);');
      } catch (_) {
        // Ignore.
      }
    }

    final sizeAfter = computeDiskSizeBytes();
    final freelistAfter =
        (db.select('PRAGMA freelist_count;').first.values.first as num?)
            ?.toInt() ??
        0;
    sw.stop();

    return HybridOptimizeResult(
      sizeBeforeBytes: sizeBefore,
      sizeAfterBytes: sizeAfter,
      freelistBefore: freelistBefore,
      freelistAfter: freelistAfter,
      durationMs: sw.elapsedMilliseconds,
    );
  }

  /// Exécute `PRAGMA quick_check` et le contrôle d'intégrité FTS5.
  HybridIntegrityCheckResult checkIntegrity() {
    final db = _database;
    final sw = Stopwatch()..start();
    final rows = db.select('PRAGMA quick_check;');
    final sqliteMsg = rows.isEmpty
        ? 'unknown'
        : rows.map((r) => '${r.values.first}').join('; ');
    final sqliteOk = sqliteMsg.trim().toLowerCase() == 'ok';

    var ftsOk = true;
    var ftsMsg = '';
    try {
      db.execute(
        "INSERT INTO documents_fts(documents_fts) VALUES('integrity-check');",
      );
    } catch (e) {
      ftsOk = false;
      ftsMsg = '$e';
    }
    sw.stop();

    return HybridIntegrityCheckResult(
      isOk: sqliteOk && ftsOk,
      sqliteMessage: sqliteMsg,
      ftsOk: ftsOk,
      ftsMessage: ftsMsg,
      durationMs: sw.elapsedMilliseconds,
    );
  }

  /// Ferme la connexion et supprime les fichiers `.sqlite`, `-wal` et `-shm` sur disque.
  void deleteDatabaseFiles() {
    close();
    if (databasePath == ':memory:') return;
    for (final suffix in const <String>['', '-wal', '-shm']) {
      final f = File('$databasePath$suffix');
      if (f.existsSync()) {
        try {
          f.deleteSync();
        } catch (_) {
          // Ignore si un fichier compagnon a déjà été supprimé.
        }
      }
    }
  }

  /// Retourne jusqu'à [limit] fragments sans vecteur à jour pour [modelKey].
  List<PendingVectorDocument> listPendingVectorDocuments({
    required String modelKey,
    int limit = 32,
  }) {
    if (modelKey.trim().isEmpty || limit <= 0) {
      return const <PendingVectorDocument>[];
    }
    final rows = _database.select(
      '''
      SELECT d.doc_id, d.embedding_text
      FROM documents d
      LEFT JOIN document_vectors v
        ON v.doc_id = d.doc_id AND v.model_key = ?
      WHERE v.doc_id IS NULL
      ORDER BY d.updated_at_ms DESC
      LIMIT ?
      ''',
      <Object?>[modelKey, limit],
    );
    return <PendingVectorDocument>[
      for (final r in rows)
        PendingVectorDocument(
          docId: r['doc_id'] as String,
          text: r['embedding_text'] as String? ?? '',
        ),
    ];
  }

  /// Enregistre un lot de vecteurs `Float32List` pour [modelKey].
  void upsertVectors({
    required String modelKey,
    required Map<String, Float32List> vectorsByDocId,
  }) {
    if (vectorsByDocId.isEmpty || modelKey.trim().isEmpty) return;
    final db = _database;
    db.execute('BEGIN IMMEDIATE;');
    try {
      final stmt = db.prepare('''
        INSERT INTO document_vectors(doc_id, model_key, dim, norm, vector_blob)
        VALUES (?, ?, ?, ?, ?)
        ON CONFLICT(doc_id) DO UPDATE SET
          model_key = excluded.model_key,
          dim = excluded.dim,
          norm = excluded.norm,
          vector_blob = excluded.vector_blob
      ''');
      try {
        for (final entry in vectorsByDocId.entries) {
          final vec = entry.value;
          if (vec.isEmpty) continue;
          final norm = _computeNorm(vec);
          if (norm <= 0) continue;
          stmt.execute(<Object?>[
            entry.key,
            modelKey,
            vec.length,
            norm,
            encodeVectorBlob(vec),
          ]);
        }
      } finally {
        stmt.close();
      }
      db.execute(
        "INSERT OR REPLACE INTO index_meta(key, value) VALUES ('active_model_key', ?)",
        <Object?>[modelKey],
      );
      db.execute('COMMIT;');
    } catch (_) {
      db.execute('ROLLBACK;');
      rethrow;
    }
  }

  /// Retourne les compteurs courants de la base pour [modelKey].
  HybridStoreStats stats({String modelKey = ''}) {
    final db = _database;
    final total =
        (db.select('SELECT COUNT(*) AS c FROM documents').first['c'] as num)
            .toInt();
    if (modelKey.trim().isEmpty) {
      return HybridStoreStats(
        totalDocs: total,
        vectorizedDocs: 0,
        pendingVectorDocs: 0,
      );
    }
    final vectorized =
        (db
                    .select(
                      'SELECT COUNT(*) AS c FROM document_vectors WHERE model_key = ?',
                      <Object?>[modelKey],
                    )
                    .first['c']
                as num)
            .toInt();
    return HybridStoreStats(
      totalDocs: total,
      vectorizedDocs: vectorized,
      pendingVectorDocs: math.max(0, total - vectorized),
    );
  }

  /// Retourne un fragment stocké par [docId], ou `null` s'il n'existe pas.
  ({String docId, String title, String body, String embeddingText, Float32List? vector})?
  getDocumentById(String docId, {String modelKey = ''}) {
    final rows = _database.select(
      '''
      SELECT d.doc_id, d.title, d.body, d.embedding_text, v.vector_blob
      FROM documents d
      LEFT JOIN document_vectors v
        ON v.doc_id = d.doc_id AND v.model_key = ?
      WHERE d.doc_id = ?
      LIMIT 1
      ''',
      <Object?>[modelKey, docId],
    );
    if (rows.isEmpty) return null;
    final r = rows.first;
    final blob = r['vector_blob'];
    return (
      docId: r['doc_id'] as String,
      title: r['title'] as String? ?? '',
      body: r['body'] as String? ?? '',
      embeddingText: r['embedding_text'] as String? ?? '',
      vector: blob is Uint8List ? decodeVectorBlob(blob) : null,
    );
  }

  /// Recherche un `docId` à partir d'un couple `(entityKind, entityId)` ou `code`.
  String? findDocId({
    HybridEntityKind? entityKind,
    String? entityId,
    String? code,
    String? projectId,
  }) {
    final where = <String>[];
    final args = <Object?>[];
    if (entityKind != null) {
      where.add('entity_kind = ?');
      args.add(entityKind.id);
    }
    if (entityId != null && entityId.trim().isNotEmpty) {
      where.add('entity_id = ?');
      args.add(entityId.trim());
    }
    if (code != null && code.trim().isNotEmpty) {
      where.add('LOWER(code) = LOWER(?)');
      args.add(code.trim());
    }
    if (projectId != null && projectId.trim().isNotEmpty) {
      where.add('project_id = ?');
      args.add(projectId.trim());
    }
    if (where.isEmpty) return null;
    final rows = _database.select(
      'SELECT doc_id FROM documents WHERE ${where.join(' AND ')} LIMIT 1',
      args,
    );
    if (rows.isEmpty) return null;
    return rows.first['doc_id'] as String?;
  }

  /// Exécute une recherche hybride (FTS5 BM25 + vecteurs cosinus + RRF).
  ///
  /// Si [queryVector] est `null` ou qu'aucun vecteur n'est disponible pour
  /// [modelKey], se replie automatiquement sur FTS5 seul.
  Future<HybridSearchResponse> search(
    HybridSearchQuery query, {
    Float32List? queryVector,
    String modelKey = '',
  }) async {
    final sw = Stopwatch()..start();
    final storeStats = stats(modelKey: modelKey);
    final cleanedQuery = query.query.trim();
    if (cleanedQuery.isEmpty && (queryVector == null || queryVector.isEmpty)) {
      sw.stop();
      return HybridSearchResponse(
        query: cleanedQuery,
        effectiveMode: HybridSearchMode.lexical,
        usedVectors: false,
        modelKey: modelKey,
        totalIndexedDocs: storeStats.totalDocs,
        totalVectorizedDocs: storeStats.vectorizedDocs,
        durationMs: sw.elapsedMilliseconds,
      );
    }

    final hasVectorQuery =
        queryVector != null &&
        queryVector.isNotEmpty &&
        modelKey.trim().isNotEmpty &&
        storeStats.vectorizedDocs > 0 &&
        query.mode != HybridSearchMode.lexical;

    final candidatePool = math.max(query.limit * 4, 60).clamp(20, 250);

    // 1. Passe FTS5 / BM25
    final ftsRanks = <String, ({int rank, double rawScore})>{};
    if (query.mode != HybridSearchMode.semantic || !hasVectorQuery) {
      final ftsResults = _runFtsSearch(
        cleanedQuery,
        query: query,
        limit: candidatePool,
      );
      for (var i = 0; i < ftsResults.length; i++) {
        ftsRanks[ftsResults[i].docId] = (
          rank: i + 1,
          rawScore: ftsResults[i].score,
        );
      }
    }

    // 2. Passe vectorielle (cosinus exact, Isolate si gros volume)
    final vecRanks = <String, ({int rank, double cosine})>{};
    if (hasVectorQuery) {
      final vecResults = await _runVectorSearch(
        queryVector: queryVector,
        modelKey: modelKey,
        query: query,
        limit: candidatePool,
      );
      for (var i = 0; i < vecResults.length; i++) {
        vecRanks[vecResults[i].docId] = (
          rank: i + 1,
          cosine: vecResults[i].cosine,
        );
      }
    }

    final usedVectors = hasVectorQuery && vecRanks.isNotEmpty;
    final effectiveMode = switch (query.mode) {
      HybridSearchMode.lexical => HybridSearchMode.lexical,
      HybridSearchMode.semantic =>
        usedVectors ? HybridSearchMode.semantic : HybridSearchMode.lexical,
      HybridSearchMode.hybrid =>
        usedVectors ? HybridSearchMode.hybrid : HybridSearchMode.lexical,
    };

    // 3. Fusion RRF + normalisation [0..100]
    final allDocIds = <String>{...ftsRanks.keys, ...vecRanks.keys};
    if (allDocIds.isEmpty) {
      sw.stop();
      return HybridSearchResponse(
        query: cleanedQuery,
        effectiveMode: effectiveMode,
        usedVectors: usedVectors,
        modelKey: usedVectors ? modelKey : '',
        totalIndexedDocs: storeStats.totalDocs,
        totalVectorizedDocs: storeStats.vectorizedDocs,
        durationMs: sw.elapsedMilliseconds,
      );
    }

    final docsById = _loadDocumentsMetadata(allDocIds);
    final loweredQuery = cleanedQuery.toLowerCase();

    final scored = <HybridSearchHit>[];
    final maxFts = ftsRanks.values.fold<double>(
      0.0001,
      (prev, e) => math.max(prev, e.rawScore),
    );
    final maxRrf = (usedVectors ? 1.0 : 0.0) / (rrfK + 1.0) +
        (ftsRanks.isNotEmpty ? 1.0 : 0.0) / (rrfK + 1.0);

    for (final docId in allDocIds) {
      if (query.excludeDocIds.contains(docId)) continue;
      final row = docsById[docId];
      if (row == null) continue;

      final fts = ftsRanks[docId];
      final vec = vecRanks[docId];

      final lexicalNorm = fts == null
          ? 0.0
          : (fts.rawScore / maxFts).clamp(0.0, 1.0);
      final semanticNorm = vec == null ? 0.0 : vec.cosine.clamp(0.0, 1.0);

      double finalScore;
      if (effectiveMode == HybridSearchMode.semantic && vec != null) {
        finalScore = semanticNorm * 100.0;
      } else if (!usedVectors && fts != null) {
        finalScore = (35.0 + lexicalNorm * 65.0).clamp(0.0, 100.0);
      } else {
        final rrf =
            (fts != null ? 1.0 / (rrfK + fts.rank) : 0.0) +
            (vec != null ? 1.0 / (rrfK + vec.rank) : 0.0);
        final rrfNorm = maxRrf > 0 ? (rrf / maxRrf).clamp(0.0, 1.0) : 0.0;
        final blended =
            (rrfNorm * 0.55) +
            (semanticNorm * 0.30) +
            (lexicalNorm * 0.15);
        finalScore = (blended * 100.0).clamp(0.0, 100.0);
      }

      // Bonus exact sur code métier (ex. RG-042, ADR-003, REQ-012) ou titre exact.
      final codeLower = row.code.toLowerCase();
      final titleLower = row.title.toLowerCase();
      if (loweredQuery.isNotEmpty &&
          (codeLower == loweredQuery || titleLower == loweredQuery)) {
        finalScore = math.min(100.0, finalScore + 15.0);
      } else if (loweredQuery.length >= 3 &&
          (codeLower.contains(loweredQuery) ||
              titleLower.contains(loweredQuery))) {
        finalScore = math.min(100.0, finalScore + 6.0);
      }

      if (finalScore < query.minScore) continue;

      final matchKind = fts != null && vec != null
          ? HybridMatchKind.hybrid
          : (vec != null ? HybridMatchKind.semantic : HybridMatchKind.lexical);

      scored.add(
        HybridSearchHit(
          docId: docId,
          sourceKey: row.sourceKey,
          entityKind: row.entityKind,
          scope: row.scope,
          entityId: row.entityId,
          projectId: row.projectId,
          projectName: row.projectName,
          featureId: row.featureId,
          featureName: row.featureName,
          domainId: row.domainId,
          domainName: row.domainName,
          code: row.code,
          title: row.title,
          snippet: _buildSnippet(row.body, cleanedQuery),
          score: finalScore,
          lexicalScore: lexicalNorm,
          semanticScore: semanticNorm,
          matchKind: matchKind,
          metadata: row.metadata,
        ),
      );
    }

    scored.sort((a, b) {
      final cmp = b.score.compareTo(a.score);
      if (cmp != 0) return cmp;
      return b.semanticScore.compareTo(a.semanticScore);
    });

    final topHits = scored.take(query.limit.clamp(1, 200)).toList();
    sw.stop();
    return HybridSearchResponse(
      query: cleanedQuery,
      effectiveMode: effectiveMode,
      usedVectors: usedVectors,
      modelKey: usedVectors ? modelKey : '',
      totalIndexedDocs: storeStats.totalDocs,
      totalVectorizedDocs: storeStats.vectorizedDocs,
      durationMs: sw.elapsedMilliseconds,
      hits: topHits,
    );
  }

  /// Liste les vecteurs de documents filtrés par [entityKinds] (utile pour le
  /// clustering de synonymes cachés et la déduplication par paires).
  List<({HybridSearchHit doc, Float32List vector})> loadVectorsForKinds({
    required Set<HybridEntityKind> entityKinds,
    required String modelKey,
    int limit = 2000,
  }) {
    if (entityKinds.isEmpty || modelKey.trim().isEmpty) {
      return const <({HybridSearchHit doc, Float32List vector})>[];
    }
    final placeholders = List<String>.filled(entityKinds.length, '?').join(',');
    final rows = _database.select(
      '''
      SELECT d.doc_id, d.source_key, d.entity_kind, d.scope, d.entity_id,
             d.project_id, d.project_name, d.feature_id, d.feature_name,
             d.domain_id, d.domain_name, d.code, d.title, d.body, d.metadata_json,
             v.vector_blob
      FROM documents d
      INNER JOIN document_vectors v
        ON v.doc_id = d.doc_id AND v.model_key = ?
      WHERE d.entity_kind IN ($placeholders)
      LIMIT ?
      ''',
      <Object?>[modelKey, ...entityKinds.map((k) => k.id), limit],
    );
    final result = <({HybridSearchHit doc, Float32List vector})>[];
    for (final r in rows) {
      final blob = r['vector_blob'];
      if (blob is! Uint8List || blob.isEmpty) continue;
      final kind =
          HybridEntityKind.tryFromId(r['entity_kind'] as String?) ??
          HybridEntityKind.projectMeta;
      final meta = _decodeMetadata(r['metadata_json'] as String?);
      result.add((
        doc: HybridSearchHit(
          docId: r['doc_id'] as String,
          sourceKey: r['source_key'] as String? ?? '',
          entityKind: kind,
          scope: r['scope'] as String? ?? kind.scope,
          entityId: r['entity_id'] as String? ?? '',
          projectId: r['project_id'] as String? ?? '',
          projectName: r['project_name'] as String? ?? '',
          featureId: r['feature_id'] as String? ?? '',
          featureName: r['feature_name'] as String? ?? '',
          domainId: r['domain_id'] as String? ?? '',
          domainName: r['domain_name'] as String? ?? '',
          code: r['code'] as String? ?? '',
          title: r['title'] as String? ?? '',
          snippet: _buildSnippet(r['body'] as String? ?? '', ''),
          score: 100.0,
          matchKind: HybridMatchKind.semantic,
          metadata: meta,
        ),
        vector: decodeVectorBlob(blob),
      ));
    }
    return result;
  }

  List<({String docId, double score})> _runFtsSearch(
    String rawQuery, {
    required HybridSearchQuery query,
    required int limit,
  }) {
    final ftsMatch = _buildFtsQuery(rawQuery);
    if (ftsMatch.isEmpty) return const <({String docId, double score})>[];

    final whereClauses = <String>['documents_fts MATCH ?'];
    final args = <Object?>[ftsMatch];
    _appendFilterClauses(query, whereClauses, args, alias: 'd');

    args.add(limit);
    try {
      final rows = _database.select(
        '''
        SELECT d.doc_id, bm25(documents_fts, 4.0, 2.5, 1.0) AS rank_score
        FROM documents_fts
        JOIN documents d ON d.rowid = documents_fts.rowid
        WHERE ${whereClauses.join(' AND ')}
        ORDER BY rank_score ASC
        LIMIT ?
        ''',
        args,
      );
      return <({String docId, double score})>[
        for (final r in rows)
          (
            docId: r['doc_id'] as String,
            // bm25() retourne un nombre négatif (plus proche de -∞ = meilleur).
            score: math.max(0.001, -(r['rank_score'] as num).toDouble()),
          ),
      ];
    } catch (_) {
      return const <({String docId, double score})>[];
    }
  }

  Future<List<({String docId, double cosine})>> _runVectorSearch({
    required Float32List queryVector,
    required String modelKey,
    required HybridSearchQuery query,
    required int limit,
  }) async {
    final qNorm = _computeNorm(queryVector);
    if (qNorm <= 0) return const <({String docId, double cosine})>[];

    final whereClauses = <String>['v.model_key = ?', 'v.dim = ?'];
    final args = <Object?>[modelKey, queryVector.length];
    _appendFilterClauses(query, whereClauses, args, alias: 'd');

    final rows = _database.select(
      '''
      SELECT v.doc_id, v.norm, v.vector_blob
      FROM document_vectors v
      JOIN documents d ON d.doc_id = v.doc_id
      WHERE ${whereClauses.join(' AND ')}
      ''',
      args,
    );
    if (rows.isEmpty) return const <({String docId, double cosine})>[];

    final docIds = <String>[];
    final norms = <double>[];
    final blobs = <Uint8List>[];
    for (final r in rows) {
      final id = r['doc_id'] as String;
      if (query.excludeDocIds.contains(id)) continue;
      final blob = r['vector_blob'];
      if (blob is! Uint8List || blob.isEmpty) continue;
      docIds.add(id);
      norms.add((r['norm'] as num).toDouble());
      blobs.add(blob);
    }
    if (docIds.isEmpty) return const <({String docId, double cosine})>[];

    if (docIds.length >= isolateScanThreshold) {
      final queryCopy = Float32List.fromList(queryVector);
      return Isolate.run(
        () => _computeTopCosines(
          docIds: docIds,
          norms: norms,
          blobs: blobs,
          queryVector: queryCopy,
          queryNorm: qNorm,
          limit: limit,
        ),
      );
    }

    return _computeTopCosines(
      docIds: docIds,
      norms: norms,
      blobs: blobs,
      queryVector: queryVector,
      queryNorm: qNorm,
      limit: limit,
    );
  }

  static List<({String docId, double cosine})> _computeTopCosines({
    required List<String> docIds,
    required List<double> norms,
    required List<Uint8List> blobs,
    required Float32List queryVector,
    required double queryNorm,
    required int limit,
  }) {
    final scored = <({String docId, double cosine})>[];
    final dim = queryVector.length;
    for (var i = 0; i < docIds.length; i++) {
      final norm = norms[i];
      if (norm <= 0) continue;
      final vec = decodeVectorBlob(blobs[i]);
      if (vec.length != dim) continue;
      var dot = 0.0;
      for (var d = 0; d < dim; d++) {
        dot += queryVector[d] * vec[d];
      }
      final cosine = dot / (queryNorm * norm);
      if (cosine > 0.15) {
        scored.add((docId: docIds[i], cosine: cosine));
      }
    }
    scored.sort((a, b) => b.cosine.compareTo(a.cosine));
    if (scored.length <= limit) return scored;
    return scored.sublist(0, limit);
  }

  Map<String, _StoredDocumentRow> _loadDocumentsMetadata(Set<String> docIds) {
    if (docIds.isEmpty) return const <String, _StoredDocumentRow>{};
    final list = docIds.toList();
    final placeholders = List<String>.filled(list.length, '?').join(',');
    final rows = _database.select(
      '''
      SELECT doc_id, source_key, entity_kind, scope, entity_id,
             project_id, project_name, feature_id, feature_name,
             domain_id, domain_name, code, title, body, metadata_json
      FROM documents
      WHERE doc_id IN ($placeholders)
      ''',
      list,
    );
    final out = <String, _StoredDocumentRow>{};
    for (final r in rows) {
      final kind =
          HybridEntityKind.tryFromId(r['entity_kind'] as String?) ??
          HybridEntityKind.projectMeta;
      final id = r['doc_id'] as String;
      out[id] = _StoredDocumentRow(
        docId: id,
        sourceKey: r['source_key'] as String? ?? '',
        entityKind: kind,
        scope: r['scope'] as String? ?? kind.scope,
        entityId: r['entity_id'] as String? ?? '',
        projectId: r['project_id'] as String? ?? '',
        projectName: r['project_name'] as String? ?? '',
        featureId: r['feature_id'] as String? ?? '',
        featureName: r['feature_name'] as String? ?? '',
        domainId: r['domain_id'] as String? ?? '',
        domainName: r['domain_name'] as String? ?? '',
        code: r['code'] as String? ?? '',
        title: r['title'] as String? ?? '',
        body: r['body'] as String? ?? '',
        metadata: _decodeMetadata(r['metadata_json'] as String?),
      );
    }
    return out;
  }

  void _appendFilterClauses(
    HybridSearchQuery query,
    List<String> whereClauses,
    List<Object?> args, {
    required String alias,
  }) {
    if (query.scopes.isNotEmpty) {
      final ph = List<String>.filled(query.scopes.length, '?').join(',');
      whereClauses.add('$alias.scope IN ($ph)');
      args.addAll(query.scopes);
    }
    if (query.entityKinds.isNotEmpty) {
      final ph = List<String>.filled(query.entityKinds.length, '?').join(',');
      whereClauses.add('$alias.entity_kind IN ($ph)');
      args.addAll(query.entityKinds.map((k) => k.id));
    }
    if (query.projectIds.isNotEmpty) {
      final ph = List<String>.filled(query.projectIds.length, '?').join(',');
      whereClauses.add('$alias.project_id IN ($ph)');
      args.addAll(query.projectIds);
    }
    if (query.domainIds.isNotEmpty) {
      final ph = List<String>.filled(query.domainIds.length, '?').join(',');
      whereClauses.add('$alias.domain_id IN ($ph)');
      args.addAll(query.domainIds);
    }
  }

  /// Construit une expression FTS5 sûre (sans erreur de syntaxe sur `-`, `:`, `*`, guillemets).
  static String _buildFtsQuery(String raw) {
    final tokens = RegExp(r'[\p{L}\p{N}_]+', unicode: true)
        .allMatches(raw)
        .map((m) => m.group(0)!)
        .where((t) => t.length >= 2)
        .take(16)
        .toList();
    if (tokens.isEmpty) return '';
    return tokens.map((t) => '"${t.replaceAll('"', '')}"*').join(' OR ');
  }

  static String _buildSnippet(String body, String query) {
    final clean = body.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (clean.length <= 240) return clean;
    if (query.trim().isNotEmpty) {
      final firstToken = RegExp(
        r'[\p{L}\p{N}_]{3,}',
        unicode: true,
      ).firstMatch(query)?.group(0)?.toLowerCase();
      if (firstToken != null) {
        final idx = clean.toLowerCase().indexOf(firstToken);
        if (idx >= 0) {
          final start = math.max(0, idx - 80);
          final end = math.min(clean.length, start + 240);
          final prefix = start > 0 ? '…' : '';
          final suffix = end < clean.length ? '…' : '';
          return '$prefix${clean.substring(start, end)}$suffix';
        }
      }
    }
    return '${clean.substring(0, 237)}…';
  }

  static Map<String, Object?> _decodeMetadata(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const <String, Object?>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return <String, Object?>{
          for (final entry in decoded.entries) '${entry.key}': entry.value,
        };
      }
    } catch (_) {
      // Métadonnées ignorées en cas de JSON corrompu.
    }
    return const <String, Object?>{};
  }

  /// Encode un [Float32List] en octets little-endian pour stockage BLOB SQLite.
  static Uint8List encodeVectorBlob(Float32List vector) {
    final bd = ByteData(vector.length * 4);
    for (var i = 0; i < vector.length; i++) {
      bd.setFloat32(i * 4, vector[i], Endian.little);
    }
    return bd.buffer.asUint8List();
  }

  /// Décode un BLOB SQLite en [Float32List].
  static Float32List decodeVectorBlob(Uint8List bytes) {
    final count = bytes.lengthInBytes ~/ 4;
    final bd = ByteData.sublistView(bytes);
    final out = Float32List(count);
    for (var i = 0; i < count; i++) {
      out[i] = bd.getFloat32(i * 4, Endian.little);
    }
    return out;
  }

  /// Calcule la similarité cosinus entre deux vecteurs de même dimension.
  static double cosineSimilarity(Float32List a, Float32List b) {
    if (a.isEmpty || a.length != b.length) return 0.0;
    var dot = 0.0;
    var normA = 0.0;
    var normB = 0.0;
    for (var i = 0; i < a.length; i++) {
      final va = a[i];
      final vb = b[i];
      dot += va * vb;
      normA += va * va;
      normB += vb * vb;
    }
    final denom = math.sqrt(normA) * math.sqrt(normB);
    return denom <= 0 ? 0.0 : (dot / denom);
  }

  static double _computeNorm(Float32List vector) {
    var sum = 0.0;
    for (var i = 0; i < vector.length; i++) {
      final v = vector[i];
      sum += v * v;
    }
    return math.sqrt(sum);
  }
}

class _StoredDocumentRow {
  const _StoredDocumentRow({
    required this.docId,
    required this.sourceKey,
    required this.entityKind,
    required this.scope,
    required this.entityId,
    required this.projectId,
    required this.projectName,
    required this.featureId,
    required this.featureName,
    required this.domainId,
    required this.domainName,
    required this.code,
    required this.title,
    required this.body,
    required this.metadata,
  });

  final String docId;
  final String sourceKey;
  final HybridEntityKind entityKind;
  final String scope;
  final String entityId;
  final String projectId;
  final String projectName;
  final String featureId;
  final String featureName;
  final String domainId;
  final String domainName;
  final String code;
  final String title;
  final String body;
  final Map<String, Object?> metadata;
}
