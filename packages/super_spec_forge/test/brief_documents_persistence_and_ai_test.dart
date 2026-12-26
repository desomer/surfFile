import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

/// Petit PNG 1x1 valide pour tester la persistance et l'inspection d'images de brief.
final Uint8List _tinyPng = Uint8List.fromList(const <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
  0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
  0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
  0x42, 0x60, 0x82,
]);

class _MemoryProjectStore extends SpecProjectStore {
  _MemoryProjectStore() : super(Directory('memory_brief_store'));

  final Map<String, SpecForgeProject> _projects = {};

  @override
  Future<void> saveProject(SpecForgeProject project) async {
    project.validate();
    _projects[project.id] = project;
  }

  @override
  Future<SpecForgeProject?> loadProject(String projectId) async =>
      _projects[projectId];

  @override
  Future<void> deleteProject(String projectId) async {
    _projects.remove(projectId);
  }

  @override
  Future<List<SpecProjectSummary>> listProjects() async => const [];

  @override
  Future<String?> getLastActiveProjectId() async => null;

  @override
  Future<void> setLastActiveProjectId(String? projectId) async {}
}

class _MemoryGlossaryStore extends CompanyGlossaryStore {
  _MemoryGlossaryStore() : super(Directory('memory_glossary_brief_test'));
  @override
  Future<CompanyGlossary> loadGlossary() async => CompanyGlossary.empty;
  @override
  Future<void> saveGlossary(CompanyGlossary glossary) async {}
  @override
  Future<List<SpecChatMessage>> loadChatMessages() async => const [];
  @override
  Future<void> saveChatMessages(List<SpecChatMessage> messages) async {}
}

class _MemoryDictStore extends ModelDictionaryStore {
  _MemoryDictStore() : super(Directory('memory_dict_brief_test'));
  @override
  Future<BusinessObjectModelPreferences> load() async =>
      BusinessObjectModelPreferences.defaults;
  @override
  Future<void> save(BusinessObjectModelPreferences preferences) async {}
}

class _MemoryDomainStore extends DomainCatalogStore {
  _MemoryDomainStore() : super(Directory('memory_domain_brief_test'));
  @override
  Future<DomainCatalog> load() async => DomainCatalog.empty;
  @override
  Future<void> save(DomainCatalog catalog) async {}
}

class _MemoryRateCardStore extends EnterpriseRateCardStore {
  _MemoryRateCardStore() : super(Directory('memory_rate_brief_test'));
  @override
  Future<EnterpriseRateCard> load() async => EnterpriseRateCard.defaults;
  @override
  Future<void> save(EnterpriseRateCard card) async {}
}

class _RecordedCall {
  _RecordedCall({
    required this.prompt,
    required this.attachments,
    required this.tools,
    this.systemInstructionOverride,
  });

  final String prompt;
  final List<VibeChatAttachment> attachments;
  final List<VibeToolDeclaration> tools;
  final String? systemInstructionOverride;
}

class _RecordingAiService implements SpecAiService {
  _RecordingAiService({this.responseBuilder});

  final String Function(_RecordedCall call, int index)? responseBuilder;
  final List<_RecordedCall> calls = <_RecordedCall>[];

  @override
  Future<void> warmUp(
    SpecForgeStage stage, {
    VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
  }) async {}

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
  }) async* {
    final call = _RecordedCall(
      prompt: prompt,
      attachments: List<VibeChatAttachment>.unmodifiable(attachments),
      tools: List<VibeToolDeclaration>.unmodifiable(tools),
      systemInstructionOverride: systemInstructionOverride,
    );
    final idx = calls.length;
    calls.add(call);
    final raw = responseBuilder != null
        ? responseBuilder!(call, idx)
        : jsonEncode(<String, Object?>{
            'message': 'Réponse simulée #$idx.',
            'askUser': null,
            'specPatch': null,
            'uxPatch': null,
            'qaPatch': null,
            'costPatch': null,
            'stageSummary': 'Synthèse #$idx',
            'readyToAdvance': false,
          });
    yield GeminiStreamEvent(
      deltaText: raw,
      accumulatedText: raw,
      isDone: true,
      usedContextCache: false,
    );
  }
}

void main() {
  test(
    'BriefDocumentStructureExtractor : extrait plan H1/H2 avec lignes, clés JSON/TOML, symboles code et codes métier',
    () {
      final mdDoc = VibeChatAttachment.text(
        name: 'brief/prd_cadre.md',
        content: '''# PRD Cadre Plateforme TPE/PME
Objectif : couvrir E03 et FEAT-01.

```markdown
# Titre dans un bloc de code ignoré
```

## Parcours Onboarding
Règle RG-001, RG-M-001, RG-ORD-012 et exigence EXF-002.

### Cas particuliers
Détails complémentaires.''',
        mimeType: 'text/markdown',
      );
      final mdStruct = BriefDocumentStructureExtractor.extract(mdDoc);
      expect(mdStruct.title, 'PRD Cadre Plateforme TPE/PME');
      expect(mdStruct.lineCount, 12);
      expect(mdStruct.sections.map((s) => '${s.heading}@${s.line}').toList(), [
        'PRD Cadre Plateforme TPE/PME@1',
        'Parcours Onboarding@8',
        'Cas particuliers@11',
      ]);
      expect(
        mdStruct.detectedCodes,
        containsAll(['E03', 'FEAT-01', 'RG-001', 'RG-M-001', 'RG-ORD-012', 'EXF-002']),
      );

      final jsonDoc = VibeChatAttachment.text(
        name: 'brief/index.json',
        content: '{"title":"Catalogue BC","capabilities":[],"systems":[]}',
        mimeType: 'application/json',
      );
      final jsonStruct = BriefDocumentStructureExtractor.extract(jsonDoc);
      expect(jsonStruct.title, 'Catalogue BC');
      expect(jsonStruct.rootKeys, ['title', 'capabilities', 'systems']);

      final tomlDoc = VibeChatAttachment.text(
        name: 'brief/tickets/E06.toml',
        content: 'id = "E06"\ntitle = "Gestion cartes"\n\n[scope]\nowner = "Produit"\n',
        mimeType: 'text/plain',
      );
      final tomlStruct = BriefDocumentStructureExtractor.extract(tomlDoc);
      expect(tomlStruct.title, 'Gestion cartes');
      expect(tomlStruct.rootKeys, ['id', 'title']);
      expect(tomlStruct.sections.single.heading, 'scope');
      expect(tomlStruct.sections.single.line, 4);

      final pyDoc = VibeChatAttachment.text(
        name: 'brief/sim/engine.py',
        content: 'class SimulatorEngine:\n    pass\n\ndef compute_fee(amount):\n    return amount\n',
        mimeType: 'text/plain',
      );
      final pyStruct = BriefDocumentStructureExtractor.extract(pyDoc);
      expect(pyStruct.symbols, ['class SimulatorEngine (L1)', 'def compute_fee (L4)']);

      final imgDoc = VibeChatAttachment.image(
        name: 'brief/wireframe.png',
        bytes: _tinyPng,
        path: r'C:\brief\wireframe.png',
      );
      final imgStruct = BriefDocumentStructureExtractor.extract(imgDoc);
      expect(imgStruct.lineCount, 0);
      expect(imgStruct.byteLength, _tinyPng.length);
      expect(imgStruct.contentFingerprint, isNotEmpty);
    },
  );

  test(
    'SpecProjectStore : persiste et recharge briefDocuments (contenu + path + image) et briefIndex sans prune orphelin',
    () async {
      final tmpRoot = await Directory.systemTemp.createTemp('spec_brief_store_');
      addTearDown(() async {
        if (await tmpRoot.exists()) {
          await tmpRoot.delete(recursive: true);
        }
      });

      final store = SpecProjectStore(tmpRoot);
      final now = DateTime.utc(2026, 12, 16);
      final textDoc = VibeChatAttachment.text(
        name: 'brief-illico/prd.md',
        content: '# PRD Cadre\nContenu détaillé de test.',
        mimeType: 'text/markdown',
        path: r'C:\docs\brief-illico\prd.md',
      );
      final imgDoc = VibeChatAttachment.image(
        name: 'brief-illico/ecran.png',
        bytes: _tinyPng,
        path: r'C:\docs\brief-illico\ecran.png',
      );
      final textFp = BriefDocumentStructureExtractor.fingerprintOf(textDoc);
      final imgFp = BriefDocumentStructureExtractor.fingerprintOf(imgDoc);
      final briefIndex = SpecBriefIndex(
        globalOverview: 'Dossier complet du programme TPE/PME.',
        globalOverviewFingerprint:
            BriefDocumentStructureExtractor.collectionFingerprint([
              textDoc,
              imgDoc,
            ]),
        summariesByFingerprint: <String, SpecBriefDocumentAiSummary>{
          textFp: SpecBriefDocumentAiSummary(
            contentFingerprint: textFp,
            summary: 'PRD cadre décrivant la cible produit.',
            topics: const ['PRD', 'TPE/PME'],
            summarizedAt: now,
          ),
          imgFp: SpecBriefDocumentAiSummary(
            contentFingerprint: imgFp,
            summary: 'Capture écran d’accueil tableau de bord.',
            topics: const ['UI', 'Dashboard'],
            summarizedAt: now,
          ),
        },
      );

      final project = SpecForgeProject(
        id: 'proj_brief_persist',
        name: 'BriefPersist',
        initialIdea: 'Test persistance brief',
        createdAt: now,
        updatedAt: now,
        briefDocuments: [textDoc, imgDoc],
        briefIndex: briefIndex,
      );
      await store.saveProject(project);

      // Un 2e save touchant un chat (déclenche _pruneOrphanAttachments) doit préserver les pièces jointes du brief.
      final withChat = project.copyWith(
        globalChatMessages: [
          SpecChatMessage(id: 'g1', isUser: true, text: 'Question test'),
        ],
      );
      await store.saveProject(withChat);

      // Rechargement depuis un store neuf (aucun cache mémoire).
      final freshStore = SpecProjectStore(tmpRoot);
      final reloaded = await freshStore.loadProject(project.id);
      expect(reloaded, isNotNull);
      expect(reloaded!.briefDocuments.length, 2);
      expect(reloaded.briefDocuments[0].name, 'brief-illico/prd.md');
      expect(reloaded.briefDocuments[0].path, r'C:\docs\brief-illico\prd.md');
      expect(reloaded.briefDocuments[0].textContent, contains('Contenu détaillé'));
      expect(reloaded.briefDocuments[1].name, 'brief-illico/ecran.png');
      expect(reloaded.briefDocuments[1].path, r'C:\docs\brief-illico\ecran.png');
      expect(reloaded.briefDocuments[1].bytes, _tinyPng);
      expect(reloaded.briefIndex.globalOverview, 'Dossier complet du programme TPE/PME.');
      expect(reloaded.briefIndex.summaryForFingerprint(textFp)?.summary, contains('PRD cadre'));
      expect(reloaded.briefIndex.summaryForFingerprint(imgFp)?.summary, contains('Capture écran'));

      // Suppression de tous les documents de brief -> recharge vide.
      final cleared = reloaded.copyWith(
        briefDocuments: const <VibeChatAttachment>[],
        briefIndex: SpecBriefIndex.empty,
      );
      await freshStore.saveProject(cleared);
      final reloadedEmpty = await SpecProjectStore(tmpRoot).loadProject(project.id);
      expect(reloadedEmpty!.briefDocuments, isEmpty);
      expect(reloadedEmpty.briefIndex.isEmpty, isTrue);
    },
  );

  test(
    'BriefDocumentsToolExecutor & SpecForgeToolRegistry : outils lecture seule, pagination, image en pièce jointe et injection dans tous les prompts',
    () async {
      final now = DateTime.utc(2026, 12, 16);
      final longLines = List<String>.generate(
        60,
        (i) => i == 34 ? '## Section E03 Tarification\nRègle RG-042 : plafond 250 EUR.' : 'Ligne ${i + 1} de contexte.',
      ).join('\n');
      final textDoc = VibeChatAttachment.text(
        name: 'brief/E03_prd.md',
        content: '# PRD Epic E03\n$longLines',
        mimeType: 'text/markdown',
      );
      final imgDoc = VibeChatAttachment.image(
        name: 'brief/mockup_paiement.png',
        bytes: _tinyPng,
      );
      final imgFp = BriefDocumentStructureExtractor.fingerprintOf(imgDoc);
      final project = SpecForgeProject(
        id: 'proj_brief_tools',
        name: 'BriefTools',
        initialIdea: 'Plateforme avantages',
        createdAt: now,
        updatedAt: now,
        briefDocuments: [textDoc, imgDoc],
        briefIndex: SpecBriefIndex(
          globalOverview: 'Synthèse globale TPE/PME.',
          summariesByFingerprint: <String, SpecBriefDocumentAiSummary>{
            imgFp: SpecBriefDocumentAiSummary(
              contentFingerprint: imgFp,
              summary: 'Maquette du parcours de paiement carte.',
              topics: const ['Paiement', 'UX'],
              summarizedAt: now,
            ),
          },
        ),
      );

      // 1. Présence dans tous les ensembles d'outils de la session Spécifications.
      for (final toolName in BriefDocumentsToolExecutor.toolNames) {
        expect(SpecForgeToolRegistry.specToolNames, contains(toolName));
        expect(SpecForgeToolRegistry.uxStageToolNames, contains(toolName));
        expect(SpecForgeToolRegistry.qaStageToolNames, contains(toolName));
        expect(SpecForgeToolRegistry.costStageToolNames, contains(toolName));
        expect(PortfolioSlicingAiAgent.toolNames, contains(toolName));
        expect(BusinessRuleDetailAiAgent.projectToolNames, contains(toolName));
      }

      final registry = SpecForgeToolRegistry.build(
        readProject: () => project,
        onUpdateProject: (_) async {},
        onNavigateStage: (_) async {},
      );

      // 2. list_brief_documents
      final listRes = await registry.execute(
        VibeToolCall(id: 'c1', name: 'list_brief_documents', arguments: {}),
      );
      expect(listRes.isError, isFalse);
      expect(listRes.data['totalDocuments'], 2);
      expect(listRes.data['globalOverview'], 'Synthèse globale TPE/PME.');

      // 3. search_brief_documents (texte + résumé IA d'image)
      final searchText = await registry.execute(
        VibeToolCall(
          id: 'c2',
          name: 'search_brief_documents',
          arguments: {'query': 'RG-042'},
        ),
      );
      expect(searchText.isError, isFalse);
      expect(searchText.data['matchCount'], 1);

      final searchImg = await registry.execute(
        VibeToolCall(
          id: 'c3',
          name: 'search_brief_documents',
          arguments: {'query': 'paiement'},
        ),
      );
      expect(searchImg.isError, isFalse);
      expect(searchImg.data['matchCount'], 1);

      // 4. read_brief_document paginé sur texte
      final readText = await registry.execute(
        VibeToolCall(
          id: 'c4',
          name: 'read_brief_document',
          arguments: {'index': 0, 'startLine': 35, 'maxLines': 10},
        ),
      );
      expect(readText.isError, isFalse);
      expect(readText.data['hasMore'], isTrue);
      expect(readText.data['content'], contains('RG-042'));

      // 5. read_brief_document sur image -> retourne l'image dans attachments
      final readImg = await registry.execute(
        VibeToolCall(
          id: 'c5',
          name: 'read_brief_document',
          arguments: {'name': 'mockup_paiement.png'},
        ),
      );
      expect(readImg.isError, isFalse);
      expect(readImg.data['kind'], 'image');
      expect(readImg.attachments.length, 1);
      expect(readImg.attachments.single.bytes, _tinyPng);

      // 6. Injection de l'index enrichi (sans le contenu brut ligne 55) dans tous les builders de prompt.
      final specPrompt = SpecPromptBuilder.buildTurnPrompt(
        project: project,
        stage: SpecForgeStage.specifications,
        userInput: 'Complète les exigences',
        questioningLevel: VibeQuestioningLevel.none,
        afterAskUserReply: false,
      );
      final globalPrompt = SpecPromptBuilder.buildGlobalQuestionPrompt(
        project: project,
        userInput: 'Question globale',
      );
      final uxPrompt = UxPromptBuilder.buildTurnPrompt(
        project: project,
        stage: UxForgeStage.userJourneys,
        userInput: 'Parcours UX',
        questioningLevel: VibeQuestioningLevel.none,
        afterAskUserReply: false,
      );
      final qaPrompt = QaPromptBuilder.buildTurnPrompt(
        project: project,
        stage: QaForgeStage.gherkinFeatures,
        userInput: 'Scénarios BDD',
        questioningLevel: VibeQuestioningLevel.none,
        afterAskUserReply: false,
      );
      final costPrompt = CostPromptBuilder.buildTurnPrompt(
        project: project,
        stage: CostForgeStage.buildWbs,
        userInput: 'WBS',
        questioningLevel: VibeQuestioningLevel.none,
        afterAskUserReply: false,
      );
      final portfolioPrompt = PortfolioSlicingAiAgent.buildTurnPrompt(
        project: project,
        history: const [],
        userInput: 'Découpe le projet',
        questioningLevel: VibeQuestioningLevel.none,
        afterAskUserReply: false,
      );

      for (final prompt in [
        specPrompt,
        globalPrompt,
        uxPrompt,
        qaPrompt,
        costPrompt,
        portfolioPrompt,
      ]) {
        expect(prompt, contains('brief/E03_prd.md'));
        expect(prompt, contains('Section E03 Tarification'));
        expect(prompt, contains('Synthèse globale TPE/PME.'));
        expect(prompt, contains('read_brief_document'));
        expect(prompt, isNot(contains('Ligne 55 de contexte.')));
      }
    },
  );

  test(
    'SpecForgeController.summarizeBriefDocumentsWithAi : résumé incrémental par empreinte + synthèse globale',
    () async {
      final tmpRoot = await Directory.systemTemp.createTemp('spec_brief_ai_sum_');
      addTearDown(() async {
        if (await tmpRoot.exists()) {
          await tmpRoot.delete(recursive: true);
        }
      });

      final doc1 = VibeChatAttachment.text(
        name: 'brief/doc1.md',
        content: '# Doc 1\nSpécification onboarding.',
        mimeType: 'text/markdown',
      );
      final doc2 = VibeChatAttachment.image(
        name: 'brief/screen.png',
        bytes: _tinyPng,
      );
      final fp1 = BriefDocumentStructureExtractor.fingerprintOf(doc1);
      final fp2 = BriefDocumentStructureExtractor.fingerprintOf(doc2);

      final ai = _RecordingAiService(
        responseBuilder: (call, idx) {
          if (call.systemInstructionOverride ==
              BriefSummarizerAi.overviewSystemInstruction) {
            return jsonEncode(<String, Object?>{
              'globalOverview': 'Synthèse globale générée #$idx.',
            });
          }
          final summaries = <Map<String, Object?>>[];
          if (call.prompt.contains(fp1)) {
            summaries.add(<String, Object?>{
              'fingerprint': fp1,
              'summary': 'Résumé IA de Doc 1 (onboarding).',
              'topics': ['Onboarding'],
            });
          }
          if (call.prompt.contains(fp2)) {
            summaries.add(<String, Object?>{
              'fingerprint': fp2,
              'summary': 'Description visuelle de screen.png.',
              'topics': ['Maquette'],
            });
          }
          final fpRegex = RegExp(r'fingerprint: (\S+)');
          for (final m in fpRegex.allMatches(call.prompt)) {
            final fp = m.group(1)!;
            if (fp != fp1 && fp != fp2) {
              summaries.add(<String, Object?>{
                'fingerprint': fp,
                'summary': 'Résumé IA incrémental du nouveau document.',
                'topics': ['Nouveau'],
              });
            }
          }
          return jsonEncode(<String, Object?>{'summaries': summaries});
        },
      );

      final store = SpecProjectStore(tmpRoot);
      final now = DateTime.utc(2026, 12, 16);
      final project = SpecForgeProject(
        id: 'proj_sum',
        name: 'SumDemo',
        initialIdea: 'Résumé incrémental',
        createdAt: now,
        updatedAt: now,
        briefDocuments: [doc1, doc2],
      );
      await store.saveProject(project);

      final controller = SpecForgeController(
        store: store,
        aiService: ai,
        initialQuestioningLevel: VibeQuestioningLevel.none,
      );
      addTearDown(controller.dispose);
      await controller.initialize(restoreLastProject: false);
      await controller.openProject(project.id);

      // 1er appel : 1 lot texte + 1 lot image + 1 appel synthèse globale = 3 appels.
      final first = await controller.summarizeBriefDocumentsWithAi();
      expect(first.error, isNull);
      expect(first.summarizedCount, 2);
      expect(first.updatedOverview, isTrue);
      expect(ai.calls.length, 3);
      expect(controller.project!.briefIndex.summaryForFingerprint(fp1)?.summary, contains('Doc 1'));
      expect(controller.project!.briefIndex.summaryForFingerprint(fp2)?.summary, contains('screen.png'));
      expect(controller.project!.briefIndex.globalOverview, contains('Synthèse globale'));

      // 2e appel sans changement -> 0 appel IA !
      final second = await controller.summarizeBriefDocumentsWithAi();
      expect(second.summarizedCount, 0);
      expect(second.updatedOverview, isFalse);
      expect(ai.calls.length, 3);

      // Ajout d'un 3e document -> ne résume QUE le 3e document + met à jour la synthèse (2 appels).
      final doc3 = VibeChatAttachment.text(
        name: 'brief/doc3.md',
        content: '# Doc 3\nNouveau périmètre facturation.',
        mimeType: 'text/markdown',
      );
      await controller.addBriefDocuments([doc3]);
      final third = await controller.summarizeBriefDocumentsWithAi();
      expect(third.summarizedCount, 1);
      expect(third.updatedOverview, isTrue);
      expect(ai.calls.length, 5);
    },
  );

  testWidgets(
    'Chats IA Spec & Portfolio : mode économique par défaut, puce Compléter avec le brief en mode économique et toggle one-shot Brief direct',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      SharedPreferences.setMockInitialValues(<String, Object>{});

      final briefDoc = VibeChatAttachment.text(
        name: 'brief/cahier.md',
        content: '# Cahier des charges\nContenu détaillé de référence.',
        mimeType: 'text/markdown',
      );
      final ai = _RecordingAiService();
      final store = _MemoryProjectStore();
      final now = DateTime.utc(2026, 12, 16);
      final project = SpecForgeProject(
        id: 'proj_chat_brief_ui',
        name: 'BriefChatDemo',
        initialIdea: 'Plateforme B2B',
        createdAt: now,
        updatedAt: now,
        briefDocuments: [briefDoc],
      );
      await store.saveProject(project);

      final controller = SpecForgeController(
        store: store,
        glossaryStore: _MemoryGlossaryStore(),
        modelDictionaryStore: _MemoryDictStore(),
        domainCatalogStore: _MemoryDomainStore(),
        enterpriseRateCardStore: _MemoryRateCardStore(),
        aiService: ai,
        initialQuestioningLevel: VibeQuestioningLevel.none,
      );
      addTearDown(controller.dispose);
      await controller.initialize(restoreLastProject: false);
      await controller.openProject(project.id);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListenableBuilder(
              listenable: controller,
              builder: (_, _) => StageAiChatPane(controller: controller),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Puce d'action rapide + toggle one-shot présent dans l'en-tête à gauche de { } Context.
      final directQuickBtn = find.byKey(
        const ValueKey('spec-chat-vision-brief-direct-action'),
      );
      final directToggle = find.byKey(
        const ValueKey('spec-chat-brief-direct-toggle'),
      );
      final contextBtn = find.byKey(
        const ValueKey('spec-chat-context-btn'),
      );
      expect(directQuickBtn, findsOneWidget);
      expect(directToggle, findsOneWidget);
      expect(contextBtn, findsOneWidget);
      // Vérifie que Brief direct est bien dans l'en-tête (au même niveau que Context, au-dessus des actions rapides).
      expect(
        tester.getTopLeft(directToggle).dy,
        lessThan(tester.getTopLeft(directQuickBtn).dy),
      );
      expect(
        tester.getTopLeft(directToggle).dx,
        lessThan(tester.getTopLeft(contextBtn).dx),
      );

      // 2. Envoi standard (sans toggle) -> mode économique : 0 pièce jointe brute, mais index + outils dans le prompt.
      await tester.enterText(
        find.byKey(const ValueKey('spec-chat-input')),
        'Complète la vision',
      );
      await tester.tap(find.byKey(const ValueKey('spec-chat-send')));
      await tester.pumpAndSettle();

      expect(ai.calls.length, 1);
      expect(ai.calls.last.attachments, isEmpty);
      expect(ai.calls.last.prompt, contains('brief/cahier.md'));
      expect(
        ai.calls.last.tools.map((t) => t.name),
        containsAll(['list_brief_documents', 'search_brief_documents', 'read_brief_document']),
      );

      // 3. Clic sur la puce « Compléter avec le brief (1) » -> mode économique (0 pièce jointe brute, prompt ciblant les outils).
      expect(find.text('Compléter avec le brief (1)'), findsOneWidget);
      await tester.tap(directQuickBtn);
      await tester.pumpAndSettle();

      expect(ai.calls.length, 2);
      expect(ai.calls.last.attachments, isEmpty);
      expect(ai.calls.last.prompt, contains('search_brief_documents'));
      expect(ai.calls.last.prompt, contains('read_brief_document'));

      // 4. Activation du toggle one-shot « Brief direct » + question libre -> envoi direct puis réinitialisation auto.
      await tester.tap(directToggle);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('spec-chat-input')),
        'Question libre avec brief',
      );
      await tester.tap(find.byKey(const ValueKey('spec-chat-send')));
      await tester.pumpAndSettle();

      expect(ai.calls.length, 3);
      expect(ai.calls.last.attachments.length, 1);
      expect(ai.calls.last.attachments.single.name, 'brief/cahier.md');

      // Le tour suivant sans réactiver le toggle repasse en mode économique (0 pièce jointe brute).
      await tester.enterText(
        find.byKey(const ValueKey('spec-chat-input')),
        'Tour suivant économique',
      );
      await tester.tap(find.byKey(const ValueKey('spec-chat-send')));
      await tester.pumpAndSettle();

      expect(ai.calls.length, 4);
      expect(ai.calls.last.attachments, isEmpty);

      // 5. Mode économique par défaut vérifié aussi sur Portfolio (sendPortfolioMessage).
      await controller.sendPortfolioMessage('Découpe en initiatives');
      expect(ai.calls.length, 5);
      expect(ai.calls.last.attachments, isEmpty);
      expect(ai.calls.last.prompt, contains('brief/cahier.md'));

      // Option directe sur Portfolio -> joint les briefDocuments.
      await controller.sendPortfolioMessage(
        'Découpe en direct',
        includeBriefDocuments: true,
      );
      expect(ai.calls.length, 6);
      expect(ai.calls.last.attachments.length, 1);
      expect(ai.calls.last.attachments.single.name, 'brief/cahier.md');
    },
  );
}
