import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

/// Fournisseur d'embeddings déterministe par axes conceptuels (aucun réseau).
class _ConceptFakeEmbeddingProvider implements WorkspaceEmbeddingProvider {
  _ConceptFakeEmbeddingProvider();

  int embedCallCount = 0;
  final List<String> embeddedTexts = <String>[];

  @override
  String get modelKey => 'fake:concept-v1:4';

  @override
  String get displayLabel => 'Fake Concept Embeddings';

  @override
  bool get isConfigured => true;

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<List<Float32List>> embedTexts(
    List<String> texts, {
    EmbeddingTaskType taskType = EmbeddingTaskType.document,
  }) async {
    embedCallCount++;
    embeddedTexts.addAll(texts);
    return <Float32List>[for (final t in texts) vectorFor(t)];
  }

  /// Mappe 4 concepts métier (paiement/SEPA/facturation, KYC/onboarding,
  /// sécurité/auth, logistique/expédition) sur 4 axes orthogonaux.
  static Float32List vectorFor(String raw) {
    final s = raw.toLowerCase();
    double billing = 0.05;
    double kyc = 0.05;
    double security = 0.05;
    double logistics = 0.05;

    if (s.contains('sepa') ||
        s.contains('prélèvement') ||
        s.contains('prelevement') ||
        s.contains('facturation') ||
        s.contains('abonnement') ||
        s.contains('encaissement') ||
        s.contains('montant') ||
        s.contains('tarif') ||
        s.contains('prix')) {
      billing = 0.98;
    }
    if (s.contains('kyc') ||
        s.contains('onboarding') ||
        s.contains('entrée en relation') ||
        s.contains('entree en relation') ||
        s.contains('identite') ||
        s.contains('identité') ||
        s.contains('client') ||
        s.contains('acheteur') ||
        s.contains('tiers')) {
      kyc = 0.98;
    }
    if (s.contains('oauth') ||
        s.contains('jwt') ||
        s.contains('authentification') ||
        s.contains('chiffrement') ||
        s.contains('token')) {
      security = 0.98;
    }
    if (s.contains('colis') ||
        s.contains('livraison') ||
        s.contains('transporteur') ||
        s.contains('expédition')) {
      logistics = 0.98;
    }
    return Float32List.fromList(<double>[billing, kyc, security, logistics]);
  }

  @override
  Future<EmbeddingConnectionStatus> testConnection() async =>
      EmbeddingConnectionStatus(
        isAvailable: true,
        providerLabel: displayLabel,
        modelKey: modelKey,
        dimensions: 4,
        latencyMs: 1,
        message: 'OK',
      );
}

class _RecordingHttpTransport implements EmbeddingHttpTransport {
  _RecordingHttpTransport(this.responder);

  final EmbeddingHttpResponse Function(
    Uri uri,
    Map<String, String> headers,
    Map<String, Object?> body,
  )
  responder;

  final List<Uri> requestedUris = <Uri>[];
  final List<Map<String, String>> requestedHeaders = <Map<String, String>>[];

  @override
  Future<EmbeddingHttpResponse> postJson(
    Uri uri, {
    required Map<String, String> headers,
    required Map<String, Object?> body,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    requestedUris.add(uri);
    requestedHeaders.add(headers);
    return responder(uri, headers, body);
  }
}

void main() {
  group('SqliteHybridSearchStore', () {
    late SqliteHybridSearchStore store;

    setUp(() {
      store = SqliteHybridSearchStore.inMemory()..open();
    });

    tearDown(() {
      store.close();
    });

    test(
      'indexe en FTS5 (BM25 + diacritiques) et booste les codes exacts',
      () async {
        final stats = store.syncSource('project:p1', <HybridDocumentChunk>[
          HybridDocumentChunk(
            docId: 'proj:p1:rg:1',
            sourceKey: 'project:p1',
            entityKind: HybridEntityKind.businessRule,
            entityId: 'r1',
            projectId: 'p1',
            projectName: 'Billing Core',
            code: 'RG-042',
            title: 'Prélèvement automatique mensuel',
            body: 'Déclenche un prélèvement SEPA le 5 du mois.',
            fingerprint: 'fp1',
          ),
          HybridDocumentChunk(
            docId: 'proj:p1:rg:2',
            sourceKey: 'project:p1',
            entityKind: HybridEntityKind.businessRule,
            entityId: 'r2',
            projectId: 'p1',
            projectName: 'Billing Core',
            code: 'RG-043',
            title: 'Notification email simple',
            body: 'Envoie un récapitulatif au client.',
            fingerprint: 'fp2',
          ),
        ]);

        expect(stats.insertedOrUpdated, 2);
        expect(stats.unchanged, 0);

        // Recherche sans accents ("prelevement")
        final accentRes = await store.search(
          HybridSearchQuery(
            query: 'prelevement',
            mode: HybridSearchMode.lexical,
          ),
        );
        expect(accentRes.hits, isNotEmpty);
        expect(accentRes.hits.first.code, 'RG-042');
        expect(accentRes.usedVectors, isFalse);

        // Recherche par code exact
        final codeRes = await store.search(
          HybridSearchQuery(query: 'RG-042', mode: HybridSearchMode.lexical),
        );
        expect(codeRes.hits.first.code, 'RG-042');
        expect(codeRes.hits.first.score, greaterThanOrEqualTo(90.0));
      },
    );

    test(
      'préserve les vecteurs des fragments inchangés et invalide ceux modifiés',
      () {
        final docA = HybridDocumentChunk(
          docId: 'd1',
          sourceKey: 'src1',
          entityKind: HybridEntityKind.adr,
          entityId: 'adr1',
          code: 'ADR-001',
          title: 'Architecture OAuth2',
          body: 'Utilisation de JWT et OAuth2',
          fingerprint: 'fp-a-1',
        );
        final docB = HybridDocumentChunk(
          docId: 'd2',
          sourceKey: 'src1',
          entityKind: HybridEntityKind.adr,
          entityId: 'adr2',
          code: 'ADR-002',
          title: 'Suivi colis',
          body: 'Expédition et livraison',
          fingerprint: 'fp-b-1',
        );

        store.syncSource('src1', <HybridDocumentChunk>[docA, docB]);
        store.upsertVectors(
          modelKey: 'm1',
          vectorsByDocId: <String, Float32List>{
            'd1': _ConceptFakeEmbeddingProvider.vectorFor(docA.embeddingText),
            'd2': _ConceptFakeEmbeddingProvider.vectorFor(docB.embeddingText),
          },
        );
        expect(store.stats(modelKey: 'm1').vectorizedDocs, 2);

        // Re-sync : d1 inchangé, d2 modifié
        final docBModified = HybridDocumentChunk(
          docId: 'd2',
          sourceKey: 'src1',
          entityKind: HybridEntityKind.adr,
          entityId: 'adr2',
          code: 'ADR-002',
          title: 'Suivi colis international',
          body: 'Expédition multi-transporteurs',
          fingerprint: 'fp-b-2',
        );
        final sync2 = store.syncSource('src1', <HybridDocumentChunk>[
          docA,
          docBModified,
        ]);
        expect(sync2.unchanged, 1);
        expect(sync2.insertedOrUpdated, 1);
        expect(store.stats(modelKey: 'm1').vectorizedDocs, 1);
        final pending = store.listPendingVectorDocuments(modelKey: 'm1');
        expect(pending.map((p) => p.docId), <String>['d2']);

        // Changement de modèle : purge les anciens vecteurs sans perdre FTS5
        final purged = store.purgeVectorsForOtherModels('m2');
        expect(purged, 1);
        expect(store.stats(modelKey: 'm2').totalDocs, 2);
        expect(store.stats(modelKey: 'm2').vectorizedDocs, 0);
      },
    );

    test(
      'trouve un document sémantiquement proche sans mot-clé commun via RRF hybride',
      () async {
        final fake = _ConceptFakeEmbeddingProvider();
        final service = WorkspaceSearchIndexService(
          store: store,
          embeddingProvider: fake,
        )..initialize();

        store.syncSource('project:p_sepa', <HybridDocumentChunk>[
          HybridDocumentChunk(
            docId: 'proj:p_sepa:rg:1',
            sourceKey: 'project:p_sepa',
            entityKind: HybridEntityKind.businessRule,
            entityId: 'r_sepa',
            projectId: 'p_sepa',
            projectName: 'Mandats Bancaires',
            code: 'RG-001',
            title: 'Prélèvement SEPA récurrent',
            body: 'Exécute le mandat bancaire mensuel.',
            fingerprint: 'fp-sepa',
          ),
          HybridDocumentChunk(
            docId: 'proj:p_ship:rg:1',
            sourceKey: 'project:p_ship',
            entityKind: HybridEntityKind.businessRule,
            entityId: 'r_ship',
            projectId: 'p_ship',
            projectName: 'Logistique Entrepôt',
            code: 'RG-099',
            title: 'Étiquetage colis transporteur',
            body: 'Génère un bordereau de livraison.',
            fingerprint: 'fp-ship',
          ),
        ]);

        await service.runVectorPassNow();
        expect(service.currentStatus.vectorizedDocs, 2);
        expect(service.currentStatus.vectorsActive, isTrue);

        // Aucun mot commun avec "Prélèvement SEPA", mais même concept "facturation abonnement"
        final res = await service.search(
          HybridSearchQuery(
            query: 'facturation abonnement',
            mode: HybridSearchMode.hybrid,
          ),
        );
        expect(res.usedVectors, isTrue);
        expect(res.effectiveMode, HybridSearchMode.hybrid);
        expect(res.hits, isNotEmpty);
        expect(res.hits.first.projectId, 'p_sepa');
        expect(res.hits.first.matchKind, HybridMatchKind.semantic);
        expect(res.hits.first.semanticScore, greaterThan(0.9));
      },
    );
  });

  group('EmbeddingProviders & Routage auto_with_override', () {
    test('GeminiEmbeddingProvider appelle batchEmbedContents et parse les vecteurs', () async {
      final transport = _RecordingHttpTransport((uri, headers, body) {
        expect(uri.toString(), contains(':batchEmbedContents'));
        expect(headers['x-goog-api-key'], 'test-gemini-key');
        return EmbeddingHttpResponse(
          statusCode: 200,
          body: jsonEncode(<String, Object?>{
            'embeddings': <Object?>[
              <String, Object?>{'values': <double>[0.1, 0.2, 0.3]},
              <String, Object?>{'values': <double>[0.4, 0.5, 0.6]},
            ],
          }),
        );
      });

      final provider = GeminiEmbeddingProvider(
        model: 'gemini-embedding-001',
        outputDimensionality: 3,
        apiKeyResolver: () async => 'test-gemini-key',
        transport: transport,
      );

      final vecs = await provider.embedTexts(const <String>['a', 'b']);
      expect(vecs, hasLength(2));
      expect(vecs[0].length, 3);
      expect(vecs[1][2], closeTo(0.6, 1e-5));
    });

    test(
      'OpenAiCompatibleEmbeddingProvider fonctionne sur serveur local sans clé API',
      () async {
        final transport = _RecordingHttpTransport((uri, headers, body) {
          expect(uri.toString(), 'http://127.0.0.1:11434/v1/embeddings');
          expect(headers.containsKey('Authorization'), isFalse);
          return EmbeddingHttpResponse(
            statusCode: 200,
            body: jsonEncode(<String, Object?>{
              'data': <Object?>[
                <String, Object?>{'index': 0, 'embedding': <double>[0.5, 0.5]},
              ],
            }),
          );
        });

        final provider = OpenAiCompatibleEmbeddingProvider(
          baseUrl: 'http://127.0.0.1:11434/v1',
          model: 'nomic-embed-text',
          apiKeyResolver: () async => '',
          transport: transport,
        );
        expect(provider.isLocal, isTrue);
        expect(await provider.isAvailable(), isTrue);
        final vecs = await provider.embedTexts(const <String>['bonjour']);
        expect(vecs.single.length, 2);
      },
    );

    test(
      'RoutingEmbeddingProvider respecte Claude→FTS5, override dédié et garde locale',
      () {
        // 1. Claude CLI en mode auto → Noop (FTS5 seul)
        final claudeAuto = RoutingEmbeddingProvider(
          settingsReader: () => const SpecAiProviderSettings(
            provider: SpecAiProvider.claudeCli,
          ),
        );
        expect(claudeAuto.resolveCurrent(), isA<NoopEmbeddingProvider>());
        expect(claudeAuto.modelKey, isEmpty);

        // 2. Claude CLI + override local Ollama → OpenAiCompatible local
        final claudeWithLocalOverride = RoutingEmbeddingProvider(
          settingsReader: () => const SpecAiProviderSettings(
            provider: SpecAiProvider.claudeCli,
            embeddingSettings: EmbeddingSettings(
              mode: EmbeddingProviderMode.openAiCompatible,
              openAiBaseUrl: 'http://127.0.0.1:11434/v1',
              openAiModel: 'nomic-embed-text',
            ),
          ),
        );
        final resolvedLocal = claudeWithLocalOverride.resolveCurrent();
        expect(resolvedLocal, isA<OpenAiCompatibleEmbeddingProvider>());
        expect(
          (resolvedLocal as OpenAiCompatibleEmbeddingProvider).isLocal,
          isTrue,
        );

        // 3. Garde souveraineté : OpenAI pointant sur llama.cpp local sans modèle
        //    ne bascule JAMAIS sur le cloud OpenAI ou Gemini !
        final localNoModel = RoutingEmbeddingProvider(
          settingsReader: () => const SpecAiProviderSettings(
            provider: SpecAiProvider.openAi,
            openAiBaseUrl: 'http://127.0.0.1:8080/v1',
            openAiModel: '',
          ),
        );
        expect(localNoModel.resolveCurrent(), isA<NoopEmbeddingProvider>());
      },
    );
  });
}
