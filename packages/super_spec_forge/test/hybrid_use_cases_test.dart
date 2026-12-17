import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

class _TestConceptEmbeddingProvider implements WorkspaceEmbeddingProvider {
  @override
  String get modelKey => 'test:concept:4';

  @override
  String get displayLabel => 'Test Concept Vectors';

  @override
  bool get isConfigured => true;

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<List<Float32List>> embedTexts(
    List<String> texts, {
    EmbeddingTaskType taskType = EmbeddingTaskType.document,
  }) async => <Float32List>[
    for (final raw in texts) _embed(raw),
  ];

  static Float32List _embed(String raw) {
    final s = raw.toLowerCase();
    double billing = 0.04;
    double kyc = 0.04;
    double security = 0.04;
    double shipping = 0.04;

    if (s.contains('sepa') ||
        s.contains('prélèvement') ||
        s.contains('prelevement') ||
        s.contains('facturation') ||
        s.contains('abonnement') ||
        s.contains('montant') ||
        s.contains('tarif') ||
        s.contains('prix')) {
      billing = 0.99;
    }
    if (s.contains('kyc') ||
        s.contains('onboarding') ||
        s.contains('entrée en relation') ||
        s.contains('entree en relation') ||
        s.contains('client') ||
        s.contains('acheteur')) {
      kyc = 0.99;
    }
    if (s.contains('oauth') ||
        s.contains('jwt') ||
        s.contains('authentification') ||
        s.contains('chiffrement') ||
        s.contains('sécurité')) {
      security = 0.99;
    }
    if (s.contains('colis') ||
        s.contains('livraison') ||
        s.contains('entrepôt') ||
        s.contains('expédition')) {
      shipping = 0.99;
    }
    return Float32List.fromList(<double>[billing, kyc, security, shipping]);
  }

  @override
  Future<EmbeddingConnectionStatus> testConnection() async =>
      const EmbeddingConnectionStatus(
        isAvailable: true,
        providerLabel: 'Test Concept Vectors',
        modelKey: 'test:concept:4',
        dimensions: 4,
        latencyMs: 1,
        message: 'OK',
      );
}

void main() {
  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('spec_forge_hybrid_uc_');
  });

  tearDown(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  test(
    'Cas 1 — ProjectSearchToolExecutor trouve un projet par proximité conceptuelle (SEPA ↔ facturation)',
    () async {
      final store = SqliteHybridSearchStore.inMemory()..open();
      final index = WorkspaceSearchIndexService(
        store: store,
        embeddingProvider: _TestConceptEmbeddingProvider(),
      )..initialize();
      addTearDown(index.dispose);

      final sepaProject = SpecForgeProject.fromIdea(
        id: 'proj_sepa',
        name: 'Mandats SEPA',
        idea: 'Gestion des prélèvements SEPA bancaires mensuels.',
      ).copyWith(
        businessRules: <BusinessRuleSpec>[
          BusinessRuleSpec(
            id: 'r1',
            code: 'RG-001',
            title: 'Prélèvement SEPA automatique',
            description: 'Déclenche le mandat SEPA chaque mois.',
          ),
        ],
      );
      final shipProject = SpecForgeProject.fromIdea(
        id: 'proj_ship',
        name: 'Suivi Colis',
        idea: 'Expédition et livraison de colis entrepôt.',
      );

      index.indexProjectNow(sepaProject, triggerVectors: false);
      index.indexProjectNow(shipProject, triggerVectors: false);
      await index.runVectorPassNow();

      final projectStore = SpecProjectStore(tempDir);
      final summaries = <SpecProjectSummary>[
        projectStore.summaryForProject(sepaProject),
        projectStore.summaryForProject(shipProject),
      ];

      final res = await ProjectSearchToolExecutor.executeSearchAcrossProjects(
        call: VibeToolCall(
          id: 'c1',
          name: 'search_across_projects',
          arguments: const <String, Object?>{'query': 'facturation abonnement'},
        ),
        projects: summaries,
        catalog: DomainCatalog.empty,
        activeProject: null,
        loadProject: (_) async => null,
        hybridSearch: index.search,
      );

      expect(res.isError, isFalse);
      expect(res.data['searchEngine'], 'sqlite_hybrid');
      expect(res.data['usedVectors'], isTrue);
      final matchedIds = res.data['matchedProjectIds'] as List;
      expect(matchedIds, contains('proj_sepa'));
      expect(matchedIds.first, 'proj_sepa');
    },
  );

  test(
    'Cas 2 — ImpactAnalysisEngine.analyzeHybrid détecte un domaine existant et un ADR applicable sans mot commun',
    () async {
      final store = SqliteHybridSearchStore.inMemory()..open();
      final index = WorkspaceSearchIndexService(
        store: store,
        embeddingProvider: _TestConceptEmbeddingProvider(),
      )..initialize();
      addTearDown(index.dispose);

      final domainCatalog = DomainCatalog(
        domains: <FunctionalDomain>[
          FunctionalDomain(
            id: 'dom_kyc',
            domainCode: 'kyc-compliance',
            name: 'Entrée en relation KYC',
            description: 'Vérification réglementaire KYC des dossiers.',
          ),
        ],
      );
      final adrCatalog = AdrCatalog(
        records: <ArchitectureDecisionRecord>[
          ArchitectureDecisionRecord(
            id: 'adr_kyc_1',
            number: 7,
            title: 'Vérification KYC asynchrone obligatoire',
            context: 'Contrôle entrée en relation réglementaire.',
            decision: 'Toute création de dossier passe par le moteur KYC.',
          ),
        ],
      );

      index.indexDomainCatalogNow(domainCatalog, triggerVectors: false);
      index.indexAdrCatalogNow(
        adrCatalog,
        domainCatalog: domainCatalog,
        triggerVectors: false,
      );
      await index.runVectorPassNow();

      final newFeatureProject = SpecForgeProject.fromIdea(
        id: 'proj_onboarding',
        name: 'Parcours Onboarding',
        idea: 'Fluidifier l’onboarding digital des nouveaux inscrits.',
      );

      final result = await ImpactAnalysisEngine.analyzeHybrid(
        project: newFeatureProject,
        domainCatalog: domainCatalog,
        hybridSearch: index.search,
      );

      expect(
        result.spec.findings.any(
          (f) => f.targetKind == ImpactTargetKind.domain && f.targetId == 'dom_kyc',
        ),
        isTrue,
      );
      expect(
        result.spec.similarities.any((s) => s.id == 'sim_adr_adr_kyc_1'),
        isTrue,
      );
    },
  );

  test(
    'Cas 3 — BriefDocumentsToolExecutor retrouve un chunk de brief avec numéros de lignes en mode hybride',
    () async {
      final store = SqliteHybridSearchStore.inMemory()..open();
      final index = WorkspaceSearchIndexService(
        store: store,
        embeddingProvider: _TestConceptEmbeddingProvider(),
      )..initialize();
      addTearDown(index.dispose);

      final bigBrief = StringBuffer()
        ..writeln('# Chapitre 1 : Logistique')
        ..writeln('Gestion des colis et livraison entrepôt.')
        ..writeln('')
        ..writeln('# Chapitre 2 : Encaissement bancaire')
        ..writeln('Le mandat de prélèvement SEPA est exécuté chaque 1er du mois.');

      final project = SpecForgeProject.fromIdea(
        id: 'proj_brief',
        name: 'CCTP Paiements',
        idea: 'Modernisation SI',
      ).copyWith(
        briefDocuments: <VibeChatAttachment>[
          VibeChatAttachment.text(
            name: 'cctp_complet.md',
            content: bigBrief.toString(),
          ),
        ],
      );

      index.indexProjectNow(project, triggerVectors: false);
      await index.runVectorPassNow();

      final res = await BriefDocumentsToolExecutor.executeAsync(
        VibeToolCall(
          id: 'b1',
          name: 'search_brief_documents',
          arguments: const <String, Object?>{
            'query': 'facturation abonnement',
            'mode': 'hybrid',
          },
        ),
        project: project,
        hybridSearch: index.search,
      );

      expect(res.isError, isFalse);
      expect(res.data['searchEngine'], 'sqlite_hybrid');
      expect(res.data['usedVectors'], isTrue);
      final matches = res.data['matches'] as List;
      expect(matches, isNotEmpty);
      final first = matches.first as Map<String, Object?>;
      expect(first['name'], 'cctp_complet.md');
      expect(first['startLine'], isA<int>());
      expect(first['endLine'], isA<int>());
    },
  );

  test(
    'Cas 4 — WorkspaceSimilarityAnalyzer détecte doublons Run / RG / ADR et synonymes cachés',
    () async {
      final store = SqliteHybridSearchStore.inMemory()..open();
      final index = WorkspaceSearchIndexService(
        store: store,
        embeddingProvider: _TestConceptEmbeddingProvider(),
      )..initialize();
      addTearDown(index.dispose);

      final req1 = RunRequest(
        id: 'req_1',
        code: 'REQ-001',
        title: 'Anomalie prélèvement SEPA',
        description: 'Échec sur le mandat bancaire mensuel.',
      );
      final req2 = RunRequest(
        id: 'req_2',
        code: 'REQ-002',
        title: 'Incident facturation abonnement',
        description: 'Les abonnements mensuels ne sont pas encaissés.',
      );
      final req3 = RunRequest(
        id: 'req_3',
        code: 'REQ-003',
        title: 'Étiquette colis entrepôt',
        description: 'Erreur imprimante livraison.',
      );

      final glossary = CompanyGlossary(
        terms: <CompanyGlossaryTerm>[
          CompanyGlossaryTerm(
            id: 'g_amount',
            term: 'Montant',
            technicalNameHint: 'amount',
            definition: 'Valeur financière facturée sur un abonnement.',
          ),
        ],
      );
      final project = SpecForgeProject.fromIdea(
        id: 'proj_gov',
        name: 'Catalogue',
        idea: 'Gestion des prix',
      ).copyWith(
        businessObjects: <BusinessObjectSpec>[
          BusinessObjectSpec(
            id: 'obj_tarif',
            name: 'Tarif',
            technicalName: 'unitPrice',
            description: 'Prix et tarif appliqué à un abonnement.',
          ),
        ],
      );

      index.indexRunCatalogNow(
        RunCatalog(requests: <RunRequest>[req1, req2, req3]),
        triggerVectors: false,
      );
      index.indexCompanyGlossaryNow(glossary, triggerVectors: false);
      index.indexProjectNow(project, triggerVectors: false);
      await index.runVectorPassNow();

      // 1. Quasi-doublon Run
      final similarRuns =
          await WorkspaceSimilarityAnalyzer.findSimilarRunRequests(
            index: index,
            request: req1,
          );
      expect(similarRuns, isNotEmpty);
      expect(similarRuns.first.entityId, 'req_2');

      // 2. Candidat synonyme caché ("unitPrice" proche de "amount" / "Montant")
      final hiddenSynonyms =
          await WorkspaceSimilarityAnalyzer.discoverHiddenSynonymCandidates(
            index: index,
            companyGlossary: glossary,
            governanceCatalog: GlossaryGovernanceCatalog.empty,
          );
      expect(
        hiddenSynonyms.any(
          (c) =>
              c.canonicalTerm == 'amount' && c.candidateTerm == 'unitPrice',
        ),
        isTrue,
      );
    },
  );

  test(
    'Cas 5 — SpecMcpServerController expose semantic_search_workspace et find_similar_workspace_items en lecture seule',
    () async {
      final controller = SpecForgeController(
        store: SpecProjectStore(tempDir),
        embeddingProvider: _TestConceptEmbeddingProvider(),
        useInMemorySearchIndex: true,
        enableAutoSearchIndex: true,
      );
      addTearDown(controller.dispose);

      await controller.initialize(restoreLastProject: false);
      await controller.upsertAdr(
        ArchitectureDecisionRecord(
          id: 'adr_sec_1',
          number: 1,
          title: 'Authentification OAuth2 & JWT',
          context: 'Sécurisation des API publiques.',
          decision: 'Utiliser OAuth2 avec jetons JWT signés.',
        ),
      );
      controller.searchIndexService.indexAdrCatalogNow(
        controller.adrCatalog,
        triggerVectors: false,
      );
      await controller.searchIndexService.runVectorPassNow();

      final mcp = SpecMcpServerController(
        specController: controller,
        persist: false,
      );
      addTearDown(mcp.dispose);

      final semanticDesc = mcp.allToolDescriptors
          .where((d) => d.name == 'semantic_search_workspace')
          .firstOrNull;
      final similarDesc = mcp.allToolDescriptors
          .where((d) => d.name == 'find_similar_workspace_items')
          .firstOrNull;

      expect(semanticDesc, isNotNull);
      expect(semanticDesc!.category, SpecMcpToolCategory.workspace);
      expect(semanticDesc.isReadOnly, isTrue);
      expect(semanticDesc.requiresActiveProject, isFalse);

      expect(similarDesc, isNotNull);
      expect(similarDesc!.category, SpecMcpToolCategory.workspace);
      expect(similarDesc.isReadOnly, isTrue);
      expect(similarDesc.requiresActiveProject, isFalse);

      // Exécution directe via SpecForgeToolRegistry (même wiring que MCP)
      final registry = SpecForgeToolRegistry.build(
        readProject: () => controller.project,
        onHybridSearchWorkspace: controller.hybridSearchWorkspace,
        onFindSimilarWorkspaceItems: controller.findSimilarWorkspaceItems,
        toolNames: SpecForgeToolRegistry.hybridSearchToolNames,
      );

      final searchRes = await registry.execute(
        VibeToolCall(
          id: 'm1',
          name: 'semantic_search_workspace',
          arguments: const <String, Object?>{
            'query': 'chiffrement token sécurité',
          },
        ),
      );
      expect(searchRes.isError, isFalse);
      expect(searchRes.data['usedVectors'], isTrue);
      final hits = searchRes.data['hits'] as List;
      expect(hits, isNotEmpty);
      expect((hits.first as Map)['code'], 'ADR-0001');
    },
  );
}
