import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

import 'classic_menu.dart';

class _MemorySpecProjectStore extends SpecProjectStore {
  _MemorySpecProjectStore() : super(Directory('memory_three_amigos_store'));
  @override
  Future<List<SpecProjectSummary>> listProjects() async => const [];
  @override
  Future<String?> getLastActiveProjectId() async => null;
}

class _MemoryCompanyGlossaryStore extends CompanyGlossaryStore {
  _MemoryCompanyGlossaryStore() : super(Directory('memory_three_amigos_store'));
  @override
  Future<CompanyGlossary> loadGlossary() async => CompanyGlossary.empty;
  @override
  Future<List<SpecChatMessage>> loadChatMessages() async => const [];
}

class _MemoryModelDictionaryStore extends ModelDictionaryStore {
  _MemoryModelDictionaryStore() : super(Directory('memory_three_amigos_store'));
  @override
  Future<BusinessObjectModelPreferences> load() async =>
      BusinessObjectModelPreferences.defaults;
}

class _MemoryEnterpriseRateCardStore extends EnterpriseRateCardStore {
  _MemoryEnterpriseRateCardStore()
    : super(Directory('memory_three_amigos_store'));
  @override
  Future<EnterpriseRateCard> load() async => EnterpriseRateCard.defaults;
}

class _MemoryAdrCatalogStore extends AdrCatalogStore {
  _MemoryAdrCatalogStore() : super(Directory('memory_three_amigos_store'));
  @override
  Future<AdrCatalog> loadCatalog() async => AdrCatalog.empty;
  @override
  Future<List<SpecChatMessage>> loadChatMessages() async => const [];
}

class _MemoryDomainCatalogStore extends DomainCatalogStore {
  _MemoryDomainCatalogStore([DomainCatalog? initial])
    : _catalog = initial ?? DomainCatalog.empty,
      super(Directory('memory_three_amigos_store'));
  final DomainCatalog _catalog;
  @override
  Future<DomainCatalog> load() async => _catalog;
}

class _MemoryRunCatalogStore extends RunCatalogStore {
  _MemoryRunCatalogStore() : super(Directory('memory_three_amigos_store'));
  RunCatalog _catalog = RunCatalog.empty;
  List<SpecChatMessage> _chat = const [];
  List<SpecChatMessage> _reqChat = const [];
  @override
  Future<RunCatalog> loadCatalog() async => _catalog;
  @override
  Future<void> saveCatalog(RunCatalog catalog) async => _catalog = catalog;
  @override
  Future<List<SpecChatMessage>> loadChatMessages() async => _chat;
  @override
  Future<void> saveChatMessages(List<SpecChatMessage> messages) async =>
      _chat = List.unmodifiable(messages);
  @override
  Future<List<SpecChatMessage>> loadRequestsChatMessages() async => _reqChat;
  @override
  Future<void> saveRequestsChatMessages(List<SpecChatMessage> messages) async =>
      _reqChat = List.unmodifiable(messages);
}

class _MemoryLocalWorkshopCollabStore extends LocalWorkshopCollabStore {
  _MemoryLocalWorkshopCollabStore()
    : super(Directory('memory_three_amigos_store'));
  WorkshopCollabCustomPresets _presets = WorkshopCollabCustomPresets.empty;
  final Map<String, WorkshopCollabSession> _sessions =
      <String, WorkshopCollabSession>{};

  @override
  Future<List<WorkshopCollabSessionIndexEntry>> loadIndex() async =>
      List<WorkshopCollabSessionIndexEntry>.unmodifiable(
        _sessions.values.map((s) => s.toIndexEntry()),
      );

  @override
  Future<WorkshopCollabSession?> loadSession(String sessionId) async =>
      _sessions[sessionId];

  @override
  Future<List<WorkshopCollabSessionIndexEntry>> saveSession(
    WorkshopCollabSession session,
  ) async {
    _sessions[session.id] = session;
    return loadIndex();
  }

  @override
  Future<WorkshopCollabCustomPresets> loadCustomPresets() async => _presets;

  @override
  Future<void> saveCustomPresets(WorkshopCollabCustomPresets presets) async {
    _presets = presets;
  }
}

class _CallbackThreeAmigosAiService implements SpecAiService {
  _CallbackThreeAmigosAiService(this._handler);

  final Stream<GeminiStreamEvent> Function(String prompt, String sys) _handler;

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
  }) => _handler(prompt, systemInstructionOverride ?? '');

  @override
  Future<void> warmUp(
    SpecForgeStage stage, {
    VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
  }) async {}
}

class _FakeThreeAmigosAiService implements SpecAiService {
  final List<String> recordedPrompts = <String>[];
  final List<String> recordedSystemInstructions = <String>[];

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
  }) {
    recordedPrompts.add(prompt);
    final sys = systemInstructionOverride ?? '';
    recordedSystemInstructions.add(sys);

    final isSynthesis = sys.contains('Facilitateur Three Amigos');
    late final String payload;
    if (isSynthesis) {
      payload = jsonEncode(<String, Object?>{
        'message':
            'Synthèse consolidée : périmètre MVP, découpage hexagonal, scénarios QA et garde-fous sécurité validés.',
        'specPatch': <String, Object?>{
          'summary':
              'Brief enrichi avec objectifs produit, critères Given/When/Then, sous-tâches techniques et contrôles sécurité.',
          'description':
              'Permettre l’export multi-devises EUR/USD/GBP avec taux figé par facture et journalisation d’audit.',
          'acceptanceCriteria':
              'Étant donné une facture en USD, quand l’utilisateur exporte en CSV/XLSX, alors le montant converti et le taux utilisé figurent dans le fichier.',
          'triageNotes':
              'Arbitrage Three Amigos : taux journalier stocké en base, pas d’appel synchrone externe.',
          'impact': <String, Object?>{
            'business': 'high',
            'technical': 'medium',
          },
          'complexity': 'medium',
          'risk': 'low',
          'tags': <String>['export', 'multi-devises', 'three-amigos'],
          'subtasks': <Map<String, Object?>>[
            <String, Object?>{
              'title': 'Créer le port RateProvider et son adaptateur SQL',
              'owner': 'Dev',
            },
            <String, Object?>{
              'title': 'Écrire les tests d’arrondi multi-devises (EUR/USD/JPY)',
              'owner': 'QA',
            },
          ],
          'openQuestions': <String>[
            'Confirmer la devise par défaut pour les filiales UK.',
          ],
        },
      });
    } else {
      final roleMatch = RegExp(
        r'TON RÔLE EXCLUSIF : \*\*(.+?)\*\*',
      ).firstMatch(sys);
      final roleName = roleMatch?.group(1) ?? 'Intervenant';
      payload = jsonEncode(<String, Object?>{
        'message': 'Contribution ciblée de $roleName pour enrichir le brief.',
        'specPatch': <String, Object?>{
          'keyPoints': <String>['Point clé apporté par $roleName'],
          'openQuestions': <String>['Question ouverte de $roleName ?'],
          'risksIdentified': <String>['Risque signalé par $roleName'],
        },
      });
    }

    return Stream<GeminiStreamEvent>.value(
      GeminiStreamEvent(
        deltaText: payload,
        accumulatedText: payload,
        isDone: true,
        usedContextCache: false,
      ),
    );
  }

  @override
  Future<void> warmUp(
    SpecForgeStage stage, {
    VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
  }) async {}
}

void main() {
  group('Three Amigos — Modèles, persistance & orchestration IA', () {
    test(
      'persiste les sessions Three Amigos séparément entre Run et Build et enchaîne >3 intervenants + Facilitateur',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'spec_forge_three_amigos_',
        );
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        final fakeAi = _FakeThreeAmigosAiService();
        final controller = SpecForgeController(
          store: SpecProjectStore(tempDir),
          aiService: fakeAi,
        );
        addTearDown(controller.dispose);
        await controller.initialize(restoreLastProject: false);

        final buildReq = await controller.upsertRunRequest(
          RunRequest(
            id: 'req_build_amigos',
            code: 'REQ-001',
            title: 'Export multi-devises du tableau de bord',
            description: 'Besoin initial court.',
            triageNotes: 'Note initiale à conserver.',
            type: RunRequestType.productEnhancement,
          ),
          scope: RequestsBacklogScope.build,
        );
        final runReq = await controller.upsertRunRequest(
          RunRequest(
            id: 'req_run_other',
            code: 'REQ-001',
            title: 'Incident prod indépendant',
            type: RunRequestType.incident,
          ),
          scope: RequestsBacklogScope.run,
        );

        // 4 intervenants sélectionnés (> 3)
        final participants = <ThreeAmigosParticipant>[
          ThreeAmigosCatalog.defaultParticipants[0], // PO
          ThreeAmigosCatalog.defaultParticipants[1], // Dev
          ThreeAmigosCatalog.defaultParticipants[2], // QA
          ThreeAmigosCatalog.defaultParticipants[5], // Sécurité
        ];

        final session = await controller.runThreeAmigosDiscussion(
          requestId: buildReq.id,
          scope: RequestsBacklogScope.build,
          participants: participants,
          roundsCount: 1,
          goalNotes: 'Clarifier la gestion des taux et la sécurité des exports.',
        );

        expect(session, isNotNull);
        expect(session!.participants, hasLength(4));
        // 4 intervenants + 1 Facilitateur = 5 tours
        expect(session.turns, hasLength(5));
        expect(session.turns.last.isSynthesis, isTrue);
        expect(session.proposal, isNotNull);
        expect(session.proposal!.hasChanges, isTrue);

        // Vérifie que chaque intervenant reçoit les contributions précédentes dans son prompt
        expect(fakeAi.recordedPrompts, hasLength(5));
        expect(fakeAi.recordedPrompts[1], contains('Product Owner'));
        expect(fakeAi.recordedPrompts[2], contains('Tech Lead / Développeur'));
        expect(fakeAi.recordedPrompts[3], contains('QA / Testeur'));
        expect(fakeAi.recordedPrompts[4], contains('Sécurité / AppSec'));

        // Relance d'un tour après précision humaine
        final continued = await controller.continueThreeAmigosDiscussion(
          requestId: buildReq.id,
          sessionId: session.id,
          scope: RequestsBacklogScope.build,
          humanNote: 'La devise par défaut UK est GBP avec arrondi bancaire.',
        );
        expect(continued, isNotNull);
        // 5 tours initiaux + 1 note humaine + 4 intervenants + 1 nouvelle synthèse = 11
        expect(continued!.turns, hasLength(11));
        expect(continued.turns[5].isHumanNote, isTrue);
        expect(continued.turns.last.isSynthesis, isTrue);

        // Application sélective : description + acceptanceCriteria + subtasks uniquement (on exclut triageNotes)
        final applied = await controller.applyThreeAmigosProposal(
          requestId: buildReq.id,
          sessionId: session.id,
          scope: RequestsBacklogScope.build,
          selectedSections: const <String>{
            ThreeAmigosProposalSection.description,
            ThreeAmigosProposalSection.acceptanceCriteria,
            ThreeAmigosProposalSection.subtasks,
          },
        );
        expect(applied, isNotNull);
        expect(applied!.description, contains('EUR/USD/GBP'));
        expect(applied.acceptanceCriteria, contains('CSV/XLSX'));
        expect(applied.subtasks, hasLength(2));
        // triageNotes non cochée => conservée intacte
        expect(applied.triageNotes, 'Note initiale à conserver.');
        expect(
          applied.activities.any(
            (a) => a.kind == RunRequestActivityKind.threeAmigos,
          ),
          isTrue,
        );
        expect(applied.threeAmigosSessionById(session.id)?.isApplied, isTrue);

        // Vérifie la persistance disque et l'isolation Run vs Build après rechargement
        final reloaded = SpecForgeController(
          store: SpecProjectStore(tempDir),
          aiService: fakeAi,
        );
        addTearDown(reloaded.dispose);
        await reloaded.initialize(restoreLastProject: false);

        final reloadedBuild = reloaded.buildBacklogCatalog.requestById(
          buildReq.id,
        );
        final reloadedRun = reloaded.runCatalog.requestById(runReq.id);
        expect(reloadedBuild, isNotNull);
        expect(reloadedBuild!.threeAmigosSessions, hasLength(1));
        expect(reloadedBuild.threeAmigosSessions.first.turns, hasLength(11));
        expect(reloadedBuild.threeAmigosSessions.first.isApplied, isTrue);
        expect(reloadedRun?.threeAmigosSessions, isEmpty);
      },
    );

    test(
      'stopAiGeneration() interrompt proprement la discussion en conservant les tours déjà persistés',
      () async {
        var callIndex = 0;
        late SpecForgeController controller;
        final interruptibleAi = _CallbackThreeAmigosAiService((prompt, sys) {
          callIndex++;
          if (callIndex == 2) {
            controller.stopAiGeneration();
          }
          final payload = jsonEncode(<String, Object?>{
            'message': 'Tour #$callIndex terminé.',
            'specPatch': <String, Object?>{
              'keyPoints': <String>['Point #$callIndex'],
            },
          });
          return Stream<GeminiStreamEvent>.value(
            GeminiStreamEvent(
              deltaText: payload,
              accumulatedText: payload,
              isDone: true,
              usedContextCache: false,
            ),
          );
        });

        controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          glossaryStore: _MemoryCompanyGlossaryStore(),
          modelDictionaryStore: _MemoryModelDictionaryStore(),
          enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
          adrCatalogStore: _MemoryAdrCatalogStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(),
          runCatalogStore: _MemoryRunCatalogStore(),
          buildBacklogStore: _MemoryRunCatalogStore(),
          aiService: interruptibleAi,
        );
        addTearDown(controller.dispose);
        await controller.initialize(restoreLastProject: false);
        final req = await controller.upsertRunRequest(
          RunRequest(
            id: 'req_stop',
            code: 'REQ-010',
            title: 'Test interruption',
            type: RunRequestType.defect,
          ),
          scope: RequestsBacklogScope.run,
        );

        final session = await controller.runThreeAmigosDiscussion(
          requestId: req.id,
          scope: RequestsBacklogScope.run,
          participants: ThreeAmigosCatalog.initialSelection,
        );

        expect(session, isNotNull);
        expect(session!.turns, hasLength(1));
        expect(session.proposal, isNull);
        expect(controller.isRunningThreeAmigos, isFalse);
      },
    );

    test(
      'détecte un ticket multi-domaines / complexe, propose un splitProposal et crée les tickets reliés + dépendances persistées',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'spec_forge_three_amigos_split_',
        );
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        final domainStore = DomainCatalogStore(tempDir);
        await domainStore.save(
          DomainCatalog(
            domains: const <FunctionalDomain>[
              FunctionalDomain(
                id: 'dom_billing',
                name: 'Facturation',
                domainCode: 'billing',
              ),
              FunctionalDomain(
                id: 'dom_payment',
                name: 'Paiement',
                domainCode: 'payment',
              ),
            ],
            microservices: const <Microservice>[
              Microservice(
                id: 'svc_billing',
                name: 'billing-api',
                serviceCode: 'billing-api',
                domainId: 'dom_billing',
              ),
              Microservice(
                id: 'svc_payment',
                name: 'payment-api',
                serviceCode: 'payment-api',
                domainId: 'dom_payment',
              ),
            ],
          ),
        );

        final recordedPrompts = <String>[];
        final splitAi = _CallbackThreeAmigosAiService((prompt, sys) {
          recordedPrompts.add(prompt);
          final isSynthesis = sys.contains('Facilitateur Three Amigos');
          final payload = isSynthesis
              ? jsonEncode(<String, Object?>{
                  'message':
                      'Ce ticket couvre 2 domaines autonomes (Facturation et Paiement) avec une complexité élevée : découpage recommandé en 3 tickets.',
                  'specPatch': <String, Object?>{
                    'summary':
                        'Découpage recommandé en 3 tickets indépendants par domaine.',
                    'complexity': 'high',
                    'splitProposal': <String, Object?>{
                      'recommended': true,
                      'rationale':
                          '2 domaines impactés (Facturation & Paiement) et complexité élevée : livrer le contrat Facturation avant l’orchestration Paiement.',
                      'triggers': <String>['multi_domains', 'high_complexity'],
                      'suggestedParentAction': 'markPlanned',
                      'tickets': <Map<String, Object?>>[
                        <String, Object?>{
                          'tempId': 'split_1',
                          'title': 'Exposer le contrat de facturation multi-devises',
                          'rationale': 'Domaine Facturation — socle API',
                          'description':
                              'Ajouter les champs devise et taux figé sur billing-api.',
                          'acceptanceCriteria':
                              'Given une facture USD, When POST /invoices, Then le taux est persisté.',
                          'type': 'architecture',
                          'impact': <String, Object?>{
                            'business': 'high',
                            'technical': 'high',
                          },
                          'complexity': 'medium',
                          'risk': 'low',
                          'ownerRole': 'Équipe Facturation',
                          'tags': <String>['facturation'],
                          'subtasks': <Map<String, Object?>>[
                            <String, Object?>{
                              'title': 'Mettre à jour le schéma OpenAPI',
                              'owner': 'Dev',
                            },
                          ],
                          'scope': <String, Object?>{
                            'level': 'domain',
                            'domainIds': <String>['billing'],
                            'serviceIds': <String>['billing-api'],
                            'itLayers': <String>['backend'],
                          },
                          'dependsOn': <String>[],
                        },
                        <String, Object?>{
                          'tempId': 'split_2',
                          'title': 'Encaisser le règlement multi-devises',
                          'rationale': 'Domaine Paiement — dépend du contrat Facturation',
                          'description':
                              'Consommer le contrat multi-devises sur payment-api.',
                          'acceptanceCriteria':
                              'Given un règlement GBP, When capture, Then le montant est rapproché.',
                          'type': 'productEnhancement',
                          'complexity': 'medium',
                          'risk': 'medium',
                          'ownerRole': 'Équipe Paiement',
                          'tags': <String>['paiement'],
                          'scope': <String, Object?>{
                            'level': 'domain',
                            'domainIds': <String>['payment'],
                            'serviceIds': <String>['payment-api'],
                            'itLayers': <String>['backend'],
                          },
                          'dependsOn': <String>['split_1'],
                        },
                        <String, Object?>{
                          'tempId': 'split_3',
                          'title': 'Tableau de bord de suivi des écarts de change',
                          'rationale': 'Incrément reporting optionnel',
                          'description': 'Vue analytique dédiée.',
                          'complexity': 'low',
                          'dependsOn': <String>['split_2'],
                        },
                      ],
                    },
                  },
                })
              : jsonEncode(<String, Object?>{
                  'message':
                      'Impact multi-domaines détecté, je recommande un découpage.',
                  'specPatch': <String, Object?>{
                    'keyPoints': <String>['Découper Facturation et Paiement'],
                  },
                });
          return Stream<GeminiStreamEvent>.value(
            GeminiStreamEvent(
              deltaText: payload,
              accumulatedText: payload,
              isDone: true,
              usedContextCache: false,
            ),
          );
        });

        final controller = SpecForgeController(
          store: SpecProjectStore(tempDir),
          aiService: splitAi,
        );
        addTearDown(controller.dispose);
        await controller.initialize(restoreLastProject: false);

        final parentReq = await controller.upsertRunRequest(
          RunRequest(
            id: 'req_big_1',
            code: 'REQ-001',
            title: 'Refonte facturation & paiement multi-devises',
            description: 'Gros sujet transverse.',
            type: RunRequestType.productEnhancement,
            complexity: RunRequestLevel.high,
            tags: const <String>['multi-devises'],
            scope: RunTaskScope(
              level: RunTaskScopeLevel.domain,
              domainIds: const <String>['dom_billing', 'dom_payment'],
            ),
          ),
          scope: RequestsBacklogScope.build,
        );

        expect(
          ThreeAmigosAiAgent.detectSplitSignals(parentReq),
          containsAll(<String>['2 domaines impactés', 'complexité élevée']),
        );

        final session = await controller.runThreeAmigosDiscussion(
          requestId: parentReq.id,
          scope: RequestsBacklogScope.build,
          participants: ThreeAmigosCatalog.initialSelection,
        );

        expect(session, isNotNull);
        expect(
          recordedPrompts.first,
          contains('SIGNAL DE DÉCOUPAGE DÉTECTÉ SUR LE TICKET INITIAL'),
        );
        expect(session!.proposal?.hasSplitRecommendation, isTrue);
        expect(session.proposal!.splitProposal!.tickets, hasLength(3));
        expect(
          session.proposal!.splitProposal!.suggestedParentAction,
          ThreeAmigosSplitParentAction.markPlanned,
        );

        // Application sélective : uniquement split_1 et split_2 (on exclut split_3)
        final splitResult = await controller.applyThreeAmigosSplitProposal(
          requestId: parentReq.id,
          sessionId: session.id,
          scope: RequestsBacklogScope.build,
          selectedTempIds: const <String>{'split_1', 'split_2'},
          parentAction: ThreeAmigosSplitParentAction.markPlanned,
        );

        expect(splitResult, isNotNull);
        expect(splitResult!.created, hasLength(2));
        final firstChild = splitResult.created[0];
        final secondChild = splitResult.created[1];
        expect(firstChild.code, 'REQ-002');
        expect(secondChild.code, 'REQ-003');
        expect(firstChild.type, RunRequestType.architecture);
        expect(firstChild.scope.domainIds, <String>['dom_billing']);
        expect(firstChild.scope.serviceIds, <String>['svc_billing']);
        expect(secondChild.scope.domainIds, <String>['dom_payment']);
        expect(secondChild.scope.serviceIds, <String>['svc_payment']);
        expect(firstChild.tags, containsAll(<String>['multi-devises', 'facturation']));

        // Vérifie les relations : secondChild est bloqué par firstChild, tous deux liés au parent
        final liveCatalog = controller.buildBacklogCatalog;
        expect(liveCatalog.isRequestBlocked(firstChild), isFalse);
        expect(liveCatalog.isRequestBlocked(secondChild), isTrue);
        expect(
          secondChild.links.relations,
          contains(
            RunRequestRelation(
              targetRequestId: firstChild.id,
              kind: RunRequestLinkKind.isBlockedBy,
            ),
          ),
        );
        expect(
          firstChild.links.relations,
          contains(
            RunRequestRelation(
              targetRequestId: parentReq.id,
              kind: RunRequestLinkKind.relatesTo,
            ),
          ),
        );

        // Vérifie l'action parent et le suivi sur la session
        expect(splitResult.parent.status, RunRequestStatus.planned);
        expect(splitResult.parent.triageNotes, contains('REQ-002'));
        expect(splitResult.parent.triageNotes, contains('REQ-003'));
        final savedSession = splitResult.parent.threeAmigosSessionById(
          session.id,
        )!;
        expect(savedSession.isSplitApplied, isTrue);
        expect(
          savedSession.createdSplitRequestIds,
          <String>[firstChild.id, secondChild.id],
        );

        // Persistance disque après rechargement
        final reloaded = SpecForgeController(
          store: SpecProjectStore(tempDir),
          aiService: splitAi,
        );
        addTearDown(reloaded.dispose);
        await reloaded.initialize(restoreLastProject: false);
        expect(reloaded.buildBacklogCatalog.requests, hasLength(3));
        final reloadedSession = reloaded.buildBacklogCatalog
            .requestById(parentReq.id)!
            .threeAmigosSessionById(session.id)!;
        expect(reloadedSession.isSplitApplied, isTrue);
        expect(reloadedSession.createdSplitRequestIds, hasLength(2));
        expect(reloadedSession.proposal!.hasSplitRecommendation, isTrue);
      },
    );
  });

  group('Three Amigos — Parcours UI & navigation retour', () {
    testWidgets(
      'Bouton Three Amigos ouvre la page dédiée, permet >3 intervenants + personnalisé, lance la discussion, applique le brief et revient au ticket',
      (tester) async {
        tester.view.physicalSize = const Size(1600, 980);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final fakeAi = _FakeThreeAmigosAiService();
        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          glossaryStore: _MemoryCompanyGlossaryStore(),
          modelDictionaryStore: _MemoryModelDictionaryStore(),
          enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
          adrCatalogStore: _MemoryAdrCatalogStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(),
          runCatalogStore: _MemoryRunCatalogStore(),
          buildBacklogStore: _MemoryRunCatalogStore(),
          localWorkshopCollabStore: _MemoryLocalWorkshopCollabStore(),
          aiService: fakeAi,
        );
        addTearDown(controller.dispose);
        await controller.initialize(restoreLastProject: false);
        await controller.upsertRunRequest(
          RunRequest(
            id: 'req_ui_1',
            code: 'REQ-001',
            title: 'Export multi-devises client',
            description: 'Description initiale',
            triageNotes: 'Triage initial',
            type: RunRequestType.productEnhancement,
          ),
          scope: RequestsBacklogScope.build,
        );

        await tester.pumpWidget(
          MaterialApp(home: SpecForgeShell(menuModeController: classicMenu(), controller: controller)),
        );
        await tester.pumpAndSettle();

        // Ouvre Build › Backlog de build
        await tester.tap(
          find.descendant(
            of: find.byType(NavigationRail),
            matching: find.text('Build'),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('build-link-build_backlog')));
        await tester.pumpAndSettle();

        // Clique sur le bouton « Three Amigos » de la fiche ticket
        final threeAmigosBtn = find.byKey(
          const ValueKey('run-request-three-amigos-button'),
        );
        expect(threeAmigosBtn, findsOneWidget);
        await tester.tap(threeAmigosBtn);
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('three-amigos-page')), findsOneWidget);
        expect(
          find.text('Build › Backlog de build › REQ-001 · Three Amigos'),
          findsOneWidget,
        );

        // Ajoute un 4e intervenant prédéfini (Sécurité / AppSec)
        await tester.tap(
          find.byKey(const ValueKey('three-amigos-participant-security')),
        );
        await tester.pumpAndSettle();

        // Ajoute un 5e intervenant personnalisé via le dialogue
        await tester.tap(
          find.byKey(const ValueKey('three-amigos-add-custom-button')),
        );
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('three-amigos-custom-name')),
          'DBA PostgreSQL',
        );
        await tester.enterText(
          find.byKey(const ValueKey('three-amigos-custom-role')),
          'Performance SQL',
        );
        await tester.tap(
          find.byKey(const ValueKey('three-amigos-custom-submit')),
        );
        await tester.pumpAndSettle();

        expect(find.text('Lancer la discussion (5 intervenants)'), findsOneWidget);

        // Lance la discussion multi-agents (5 intervenants + Facilitateur)
        final startBtn = find.byKey(
          const ValueKey('three-amigos-start-button'),
        );
        await tester.ensureVisible(startBtn);
        await tester.tap(startBtn);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('three-amigos-discussion-pane')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('three-amigos-proposal-pane')),
          findsOneWidget,
        );
        expect(fakeAi.recordedPrompts, hasLength(6));
        expect(find.text('DBA PostgreSQL'), findsWidgets);

        // Vérifie la présence des actions rapides de fin de tour et en déclenche une
        expect(
          find.byKey(const ValueKey('three-amigos-quick-actions')),
          findsOneWidget,
        );
        final quickResolveBtn = find.byKey(
          const ValueKey('three-amigos-quick-resolve_open_questions'),
        );
        expect(quickResolveBtn, findsOneWidget);
        expect(
          find.byKey(const ValueKey('three-amigos-quick-qa_edge_cases')),
          findsOneWidget,
        );
        await tester.ensureVisible(quickResolveBtn);
        await tester.tap(quickResolveBtn);
        await tester.pumpAndSettle();
        // 6 appels initiaux + 5 intervenants + 1 nouvelle synthèse = 12 appels
        expect(fakeAi.recordedPrompts, hasLength(12));

        // Décoche triageNotes puis applique au ticket
        final triageCheckbox = find.byKey(
          const ValueKey('three-amigos-proposal-checkbox-triageNotes'),
        );
        await tester.ensureVisible(triageCheckbox);
        await tester.tap(triageCheckbox);
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('three-amigos-apply-button')),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('three-amigos-applied-badge')),
          findsOneWidget,
        );
        final updated = controller.buildBacklogCatalog.requestById('req_ui_1')!;
        expect(updated.description, contains('EUR/USD/GBP'));
        expect(updated.triageNotes, 'Triage initial');

        // Retour vers la fiche ticket via le bouton retour interne
        await tester.tap(
          find.byKey(const ValueKey('three-amigos-back-button')),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('three-amigos-page')), findsNothing);
        expect(find.text('Three Amigos (1)'), findsOneWidget);
        expect(find.text('Build › Backlog de build'), findsOneWidget);
      },
    );

    testWidgets(
      'UI Three Amigos affiche le signal de découpage, la carte splitProposal, crée les tickets et permet d’ouvrir un ticket créé',
      (tester) async {
        tester.view.physicalSize = const Size(1600, 980);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final splitAi = _CallbackThreeAmigosAiService((prompt, sys) {
          final isSynthesis = sys.contains('Facilitateur Three Amigos');
          final payload = isSynthesis
              ? jsonEncode(<String, Object?>{
                  'message': 'Découpage recommandé en 2 tickets par domaine.',
                  'specPatch': <String, Object?>{
                    'summary':
                        'Sujet trop vaste : scinder Facturation et Paiement.',
                    'splitProposal': <String, Object?>{
                      'recommended': true,
                      'rationale':
                          '2 domaines impactés avec cycles de livraison distincts.',
                      'triggers': <String>['multi_domains', 'high_complexity'],
                      'suggestedParentAction': 'keepAsUmbrella',
                      'tickets': <Map<String, Object?>>[
                        <String, Object?>{
                          'tempId': 'split_1',
                          'title': 'Contrat Facturation',
                          'rationale': 'Domaine Facturation',
                          'description': 'Évolution contrat Facturation.',
                          'scope': <String, Object?>{
                            'level': 'domain',
                            'domainIds': <String>['dom_billing'],
                          },
                        },
                        <String, Object?>{
                          'tempId': 'split_2',
                          'title': 'Intégration Paiement',
                          'rationale': 'Domaine Paiement',
                          'description': 'Adaptation Paiement.',
                          'scope': <String, Object?>{
                            'level': 'domain',
                            'domainIds': <String>['dom_payment'],
                          },
                          'dependsOn': <String>['split_1'],
                        },
                      ],
                    },
                  },
                })
              : jsonEncode(<String, Object?>{
                  'message': 'Je recommande un découpage en 2 tickets.',
                  'specPatch': <String, Object?>{
                    'keyPoints': <String>['Séparer Facturation et Paiement'],
                  },
                });
          return Stream<GeminiStreamEvent>.value(
            GeminiStreamEvent(
              deltaText: payload,
              accumulatedText: payload,
              isDone: true,
              usedContextCache: false,
            ),
          );
        });

        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          glossaryStore: _MemoryCompanyGlossaryStore(),
          modelDictionaryStore: _MemoryModelDictionaryStore(),
          enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
          adrCatalogStore: _MemoryAdrCatalogStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(
            DomainCatalog(
              domains: const <FunctionalDomain>[
                FunctionalDomain(
                  id: 'dom_billing',
                  name: 'Facturation',
                  domainCode: 'billing',
                ),
                FunctionalDomain(
                  id: 'dom_payment',
                  name: 'Paiement',
                  domainCode: 'payment',
                ),
              ],
            ),
          ),
          runCatalogStore: _MemoryRunCatalogStore(),
          buildBacklogStore: _MemoryRunCatalogStore(),
          aiService: splitAi,
        );
        addTearDown(controller.dispose);
        await controller.initialize(restoreLastProject: false);
        await controller.upsertRunRequest(
          RunRequest(
            id: 'req_split_ui',
            code: 'REQ-001',
            title: 'Chantier transverse multi-domaines',
            description: 'Touche Facturation et Paiement.',
            type: RunRequestType.productEnhancement,
            complexity: RunRequestLevel.high,
            scope: RunTaskScope(
              level: RunTaskScopeLevel.domain,
              domainIds: const <String>['dom_billing', 'dom_payment'],
            ),
          ),
          scope: RequestsBacklogScope.build,
        );

        await tester.pumpWidget(
          MaterialApp(home: SpecForgeShell(menuModeController: classicMenu(), controller: controller)),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.descendant(
            of: find.byType(NavigationRail),
            matching: find.text('Build'),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('build-link-build_backlog')));
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('run-request-three-amigos-button')),
        );
        await tester.pumpAndSettle();

        // Bannière signal de découpage visible dès la configuration
        expect(
          find.byKey(const ValueKey('three-amigos-split-signal-hint')),
          findsOneWidget,
        );

        final startBtn = find.byKey(
          const ValueKey('three-amigos-start-button'),
        );
        await tester.ensureVisible(startBtn);
        await tester.tap(startBtn);
        await tester.pumpAndSettle();

        // Carte de recommandation de découpage et puce d'action rapide présentes
        expect(
          find.byKey(const ValueKey('three-amigos-split-proposal-card')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('three-amigos-quick-evaluate_split')),
          findsOneWidget,
        );
        expect(find.text('Multi-domaines'), findsOneWidget);
        expect(find.text('Complexité élevée'), findsOneWidget);

        // Sélectionne l'action parent « Clore (remplacé) » puis applique le découpage
        final closeAction = find.text('Clore (remplacé)');
        await tester.ensureVisible(closeAction);
        await tester.tap(closeAction);
        await tester.pumpAndSettle();

        final applySplitBtn = find.byKey(
          const ValueKey('three-amigos-apply-split-button'),
        );
        await tester.ensureVisible(applySplitBtn);
        await tester.tap(applySplitBtn);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('three-amigos-split-applied-badge')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('three-amigos-created-split-list')),
          findsOneWidget,
        );
        expect(controller.buildBacklogCatalog.requests, hasLength(3));
        expect(
          controller.buildBacklogCatalog.requestById('req_split_ui')!.status,
          RunRequestStatus.rejected,
        );

        // Clique sur la puce du premier ticket créé pour l'ouvrir directement dans le backlog
        final createdChip = find.text('REQ-002 · Contrat Facturation');
        expect(createdChip, findsOneWidget);
        await tester.ensureVisible(createdChip);
        await tester.tap(createdChip);
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('three-amigos-page')), findsNothing);
        expect(find.text('Contrat Facturation'), findsWidgets);
      },
    );
  });

  group('Three Amigos — Accès lecture seule au code source local', () {
    test(
      'expose les outils codebase uniquement aux profils techniques et exécute search_code + read_file_lines bout en bout',
      () async {
        final codeDir = Directory.systemTemp.createTempSync('ssf_amigos_code_');
        addTearDown(() {
          if (codeDir.existsSync()) codeDir.deleteSync(recursive: true);
        });
        Directory('${codeDir.path}${Platform.pathSeparator}lib')
            .createSync(recursive: true);
        File('${codeDir.path}${Platform.pathSeparator}lib${Platform.pathSeparator}tax.dart')
            .writeAsStringSync(
              'class TaxRule {\n  double vatRate() => 0.20;\n}\n',
            );

        final toolsByActor = <String, Set<String>>{};
        var devToolStep = 0;

        final ai = _ToolAwareThreeAmigosAiService(({
          required String prompt,
          required String systemInstruction,
          required List<VibeToolDeclaration> tools,
          required List<Map<String, Object?>>? conversationContents,
        }) {
          final toolNames = {for (final t in tools) t.name};
          if (systemInstruction.contains('Product Owner')) {
            toolsByActor['po'] = toolNames;
            final payload = jsonEncode(<String, Object?>{
              'message': 'Côté produit, on valide le besoin TVA.',
              'specPatch': <String, Object?>{
                'keyPoints': <String>['Taux TVA configurable'],
              },
            });
            return Stream<GeminiStreamEvent>.value(
              GeminiStreamEvent(
                deltaText: payload,
                accumulatedText: payload,
                isDone: true,
                usedContextCache: false,
              ),
            );
          }
          if (systemInstruction.contains('Tech Lead / Développeur')) {
            toolsByActor.putIfAbsent('dev', () => toolNames);
            if (devToolStep == 0) {
              devToolStep = 1;
              return Stream<GeminiStreamEvent>.value(
                GeminiStreamEvent(
                  deltaText: '',
                  accumulatedText: '',
                  isDone: true,
                  usedContextCache: false,
                  functionCalls: <VibeToolCall>[
                    VibeToolCall(
                      id: 'call_search_1',
                      name: 'search_code',
                      arguments: const <String, Object?>{'query': 'vatRate'},
                    ),
                  ],
                ),
              );
            }
            if (devToolStep == 1) {
              devToolStep = 2;
              return Stream<GeminiStreamEvent>.value(
                GeminiStreamEvent(
                  deltaText: '',
                  accumulatedText: '',
                  isDone: true,
                  usedContextCache: false,
                  functionCalls: <VibeToolCall>[
                    VibeToolCall(
                      id: 'call_read_1',
                      name: 'read_file_lines',
                      arguments: const <String, Object?>{
                        'path': 'lib/tax.dart',
                        'startLine': 1,
                        'endLine': 5,
                      },
                    ),
                  ],
                ),
              );
            }
            // Vérifie que le résultat de lecture a bien été réinjecté dans conversationContents
            final serializedHistory = jsonEncode(conversationContents);
            expect(serializedHistory, contains('double vatRate() => 0.20;'));
            final payload = jsonEncode(<String, Object?>{
              'message':
                  'Vérifié dans lib/tax.dart:2 : vatRate() retourne actuellement 0.20 en dur.',
              'specPatch': <String, Object?>{
                'keyPoints': <String>[
                  'Externaliser TaxRule.vatRate (lib/tax.dart:2)',
                ],
              },
            });
            return Stream<GeminiStreamEvent>.value(
              GeminiStreamEvent(
                deltaText: payload,
                accumulatedText: payload,
                isDone: true,
                usedContextCache: false,
              ),
            );
          }

          // Facilitateur
          toolsByActor['facilitator'] = toolNames;
          final payload = jsonEncode(<String, Object?>{
            'message': 'Synthèse ancrée sur lib/tax.dart:2.',
            'specPatch': <String, Object?>{
              'summary': 'Rendre le taux TVA configurable (lib/tax.dart:2).',
              'description': 'Remplacer la constante 0.20 dans lib/tax.dart:2.',
            },
          });
          return Stream<GeminiStreamEvent>.value(
            GeminiStreamEvent(
              deltaText: payload,
              accumulatedText: payload,
              isDone: true,
              usedContextCache: false,
            ),
          );
        });

        final wsDir = Directory.systemTemp.createTempSync('ssf_amigos_ws_');
        addTearDown(() {
          if (wsDir.existsSync()) wsDir.deleteSync(recursive: true);
        });

        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          glossaryStore: _MemoryCompanyGlossaryStore(),
          modelDictionaryStore: _MemoryModelDictionaryStore(),
          enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
          adrCatalogStore: _MemoryAdrCatalogStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(),
          runCatalogStore: _MemoryRunCatalogStore(),
          buildBacklogStore: _MemoryRunCatalogStore(),
          localCodebaseLinksStore: LocalCodebaseLinksStore(wsDir),
          aiService: ai,
        );
        addTearDown(controller.dispose);
        await controller.initialize(restoreLastProject: false);
        await controller.upsertRunRequest(
          RunRequest(
            id: 'req_code_1',
            code: 'REQ-010',
            title: 'Paramétrer le taux de TVA',
          ),
        );
        await controller.setRequestCodeDirectories('req_code_1', <String>[
          codeDir.path,
        ]);

        final po = ThreeAmigosCatalog.defaultParticipants.firstWhere(
          (p) => p.id == 'po',
        );
        final dev = ThreeAmigosCatalog.defaultParticipants.firstWhere(
          (p) => p.id == 'dev',
        );
        final session = await controller.runThreeAmigosDiscussion(
          requestId: 'req_code_1',
          participants: <ThreeAmigosParticipant>[po, dev],
        );

        expect(session, isNotNull);
        expect(session!.codebaseLabels, hasLength(1));
        expect(toolsByActor['po'], isNot(contains('search_code')));
        expect(toolsByActor['po'], isNot(contains('read_file_lines')));
        expect(toolsByActor['dev'], contains('search_code'));
        expect(toolsByActor['dev'], contains('read_file_lines'));
        expect(toolsByActor['dev'], contains('get_codebase_overview'));
        expect(toolsByActor['facilitator'], isNot(contains('search_code')));
        expect(
          session.turns.any((t) => t.message.contains('lib/tax.dart:2')),
          isTrue,
        );
      },
    );

    testWidgets(
      'ThreeAmigosView permet d’attacher un dossier source via pickDirectory et met à jour le contrôleur',
      (tester) async {
        tester.view.physicalSize = const Size(1600, 980);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final wsDir = Directory.systemTemp.createTempSync('ssf_ui_ws_');
        final codeDir = Directory.systemTemp.createTempSync('ssf_ui_code_');
        addTearDown(() {
          if (wsDir.existsSync()) wsDir.deleteSync(recursive: true);
          if (codeDir.existsSync()) codeDir.deleteSync(recursive: true);
        });

        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          glossaryStore: _MemoryCompanyGlossaryStore(),
          modelDictionaryStore: _MemoryModelDictionaryStore(),
          enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
          adrCatalogStore: _MemoryAdrCatalogStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(),
          runCatalogStore: _MemoryRunCatalogStore(),
          buildBacklogStore: _MemoryRunCatalogStore(),
          localCodebaseLinksStore: LocalCodebaseLinksStore(wsDir),
          aiService: _FakeThreeAmigosAiService(),
        );
        addTearDown(controller.dispose);
        await controller.initialize(restoreLastProject: false);
        await controller.upsertRunRequest(
          RunRequest(
            id: 'req_pick_1',
            code: 'REQ-020',
            title: 'Refactoriser module auth',
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ThreeAmigosView(
                controller: controller,
                requestId: 'req_pick_1',
                backlogScope: RequestsBacklogScope.run,
                pickDirectory: (_) async => codeDir.path,
                onBack: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final addBtn = find.byKey(const ValueKey('codebase-picker-add-folder'));
        expect(addBtn, findsOneWidget);
        await tester.ensureVisible(addBtn);
        await tester.tap(addBtn);
        await tester.pumpAndSettle();

        expect(
          controller.requestCodeDirectories('req_pick_1'),
          contains(codeDir.path),
        );
        expect(find.textContaining('1 dossier(s) source prêt(s)'), findsOneWidget);
      },
    );
  });

  group('Three Amigos — Questions interactives (askUser intervenants & Facilitateur)', () {
    test(
      'un intervenant met la table ronde en pause avec askUser, accepte rejet + askMore, puis le Facilitateur pose aussi askUser avant synthèse persistée',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'spec_forge_amigos_askuser_',
        );
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        final calls = <({String actor, String prompt})>[];
        var poCalls = 0;
        var synthCalls = 0;

        final interactiveAi = _CallbackThreeAmigosAiService((prompt, sys) {
          final isSynth = sys.contains('Facilitateur Three Amigos');
          final isPo = sys.contains('Product Owner');
          final isDev = sys.contains('Tech Lead');
          final actor = isSynth
              ? 'facilitator'
              : (isPo ? 'po' : (isDev ? 'dev' : 'qa'));
          calls.add((actor: actor, prompt: prompt));

          late final String payload;
          if (isPo) {
            poCalls++;
            if (poCalls == 1) {
              payload = jsonEncode(<String, Object?>{
                'message': 'Deux choix produit bloquent le cadrage MVP.',
                'askUser': <String, Object?>{
                  'title': 'Arbitrages produit requis',
                  'description': 'Précisez avant que Dev et QA ne chiffrent.',
                  'questions': <Map<String, Object?>>[
                    <String, Object?>{
                      'id': 'q_export_fmt',
                      'title': 'Formats d’export MVP ?',
                      'type': 'single',
                      'options': <String>['CSV uniquement', 'CSV + XLSX'],
                      'allowOther': true,
                      'default': 'CSV uniquement',
                    },
                    <String, Object?>{
                      'id': 'q_pdf',
                      'title': 'Faut-il un export PDF signé ?',
                      'type': 'boolean',
                      'default': false,
                    },
                  ],
                },
                'specPatch': <String, Object?>{
                  'keyPoints': <String>['Cadrer les formats MVP'],
                },
              });
            } else {
              // Appelé avec askMore: true sur le même intervenant PO
              payload = jsonEncode(<String, Object?>{
                'message': 'Une question complémentaire sur la volumétrie.',
                'askUser': <String, Object?>{
                  'title': 'Complément volumétrie',
                  'questions': <Map<String, Object?>>[
                    <String, Object?>{
                      'id': 'q_vol',
                      'title': 'Nombre maximal de lignes par export ?',
                      'type': 'single',
                      'options': <String>['10 000', '100 000'],
                      'allowOther': true,
                      'default': '10 000',
                    },
                  ],
                },
                'specPatch': <String, Object?>{
                  'keyPoints': <String>['Borner la volumétrie export'],
                },
              });
            }
          } else if (isSynth) {
            synthCalls++;
            if (synthCalls == 1) {
              payload = jsonEncode(<String, Object?>{
                'message': 'Un dernier arbitrage avant de finaliser le brief.',
                'askUser': <String, Object?>{
                  'title': 'Validation finale du déploiement',
                  'questions': <Map<String, Object?>>[
                    <String, Object?>{
                      'id': 'q_flag',
                      'title': 'Activer derrière un feature flag ?',
                      'type': 'boolean',
                      'default': true,
                    },
                  ],
                },
                'specPatch': null,
              });
            } else {
              payload = jsonEncode(<String, Object?>{
                'message': 'Brief finalisé avec tous vos arbitrages.',
                'askUser': null,
                'specPatch': <String, Object?>{
                  'summary':
                      'Export CSV + XLSX jusqu’à 100 000 lignes derrière un feature flag.',
                  'description':
                      'Brief consolidé intégrant CSV + XLSX, 100k lignes et feature flag.',
                  'acceptanceCriteria':
                      'Given 100 000 lignes, When export XLSX, Then fichier généré.',
                },
              });
            }
          } else {
            payload = jsonEncode(<String, Object?>{
              'message': 'Contribution $actor tenant compte des arbitrages.',
              'askUser': null,
              'specPatch': <String, Object?>{
                'keyPoints': <String>['Point $actor validé'],
              },
            });
          }

          return Stream<GeminiStreamEvent>.value(
            GeminiStreamEvent(
              deltaText: payload,
              accumulatedText: payload,
              isDone: true,
              usedContextCache: false,
            ),
          );
        });

        final controller = SpecForgeController(
          store: SpecProjectStore(tempDir),
          aiService: interactiveAi,
        );
        addTearDown(controller.dispose);
        await controller.initialize(restoreLastProject: false);

        final req = await controller.upsertRunRequest(
          RunRequest(
            id: 'req_ask_1',
            code: 'REQ-001',
            title: 'Export comptable',
            type: RunRequestType.productEnhancement,
          ),
          scope: RequestsBacklogScope.build,
        );

        // 1. Lancement : PO pose une question => pause immédiate après PO (Dev/QA pas encore appelés)
        final paused1 = await controller.runThreeAmigosDiscussion(
          requestId: req.id,
          scope: RequestsBacklogScope.build,
          participants: ThreeAmigosCatalog.initialSelection,
        );
        expect(paused1, isNotNull);
        expect(calls.map((c) => c.actor).toList(), <String>['po']);
        expect(paused1!.isPausedMidRound, isTrue);
        expect(paused1.pausedAtRound, 1);
        expect(paused1.pausedAtParticipantIndex, 0);
        expect(paused1.pendingAskUserTurn?.participantId, 'po');

        // 2. Réponse avec rejet de q_pdf + askMore: true => relance PO avec QUESTIONS INTERACTIVES DEMANDÉES
        final poTurn1 = paused1.pendingAskUserTurn!;
        final paused2 = await controller.submitThreeAmigosAskUserAnswers(
          requestId: req.id,
          sessionId: paused1.id,
          turnId: poTurn1.id,
          scope: RequestsBacklogScope.build,
          askMore: true,
          answers: <String, Object?>{
            'q_export_fmt': 'CSV + XLSX',
            VibeAskUserRequest.rejectedQuestionIdsKey: const <String>['q_pdf'],
          },
        );
        expect(paused2, isNotNull);
        expect(calls.map((c) => c.actor).toList(), <String>['po', 'po']);
        expect(calls.last.prompt, contains('QUESTIONS INTERACTIVES DEMANDÉES'));
        expect(calls.last.prompt, contains('Ne tiens pas compte des questions marquées'));
        expect(paused2!.isPausedMidRound, isTrue);
        expect(paused2.pendingAskUserTurn?.askUser?.questions.first.id, 'q_vol');

        // 3. Réponse normale à la 2e carte PO => reprend Dev → QA → Facilitateur (qui pose aussi askUser)
        final poTurn2 = paused2.pendingAskUserTurn!;
        final pausedAtSynth = await controller.submitThreeAmigosAskUserAnswers(
          requestId: req.id,
          sessionId: paused2.id,
          turnId: poTurn2.id,
          scope: RequestsBacklogScope.build,
          answers: const <String, Object?>{'q_vol': '100 000'},
        );
        expect(pausedAtSynth, isNotNull);
        expect(
          calls.map((c) => c.actor).toList(),
          <String>['po', 'po', 'dev', 'qa', 'facilitator'],
        );
        // Dev reçoit bien les réponses précédentes (CSV + XLSX et 100 000)
        expect(calls[2].prompt, contains('CSV + XLSX'));
        expect(calls[2].prompt, contains('100 000'));
        expect(pausedAtSynth!.hasPendingAskUser, isTrue);
        expect(pausedAtSynth.isPausedMidRound, isFalse);
        expect(pausedAtSynth.pendingAskUserTurn?.isSynthesis, isTrue);

        // 4. Ignorer (valeurs par défaut) sur la carte du Facilitateur => synthèse finale avec askUser interdit
        final synthAskTurn = pausedAtSynth.pendingAskUserTurn!;
        final finished = await controller.skipThreeAmigosAskUser(
          requestId: req.id,
          sessionId: pausedAtSynth.id,
          turnId: synthAskTurn.id,
          scope: RequestsBacklogScope.build,
        );
        expect(finished, isNotNull);
        expect(
          calls.map((c) => c.actor).toList(),
          <String>['po', 'po', 'dev', 'qa', 'facilitator', 'facilitator'],
        );
        expect(calls.last.prompt, contains('INTERDICTION d’utiliser `"askUser"`'));
        expect(finished!.hasPendingAskUser, isFalse);
        expect(finished.proposal, isNotNull);
        expect(finished.proposal!.description, contains('feature flag'));

        // 5. Persistance disque vérifiée après rechargement
        final reloaded = SpecForgeController(
          store: SpecProjectStore(tempDir),
          aiService: interactiveAi,
        );
        addTearDown(reloaded.dispose);
        await reloaded.initialize(restoreLastProject: false);
        final reloadedSession = reloaded.buildBacklogCatalog
            .requestById(req.id)!
            .threeAmigosSessionById(finished.id)!;
        expect(reloadedSession.hasPendingAskUser, isFalse);
        expect(
          reloadedSession.turns.where((t) => t.askUser != null).length,
          3,
        );
        expect(reloadedSession.proposal?.description, contains('feature flag'));
      },
    );

    testWidgets(
      'UI Three Amigos affiche VibeAskUserCard avec explication IA, rejet individuel, soumission et reprise de la table ronde',
      (tester) async {
        tester.view.physicalSize = const Size(1600, 980);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        var explainCalled = false;
        var synthCount = 0;

        final uiAskAi = _CallbackThreeAmigosAiService((prompt, sys) {
          // Appel issu de SpecAskUserExplainDialog
          if (prompt.contains('Explique clairement cette question posée')) {
            explainCalled = true;
            const explainText =
                'Choisir **CSV + XLSX** élargit la compatibilité Excel mais ajoute une librairie de génération.';
            return Stream<GeminiStreamEvent>.value(
              const GeminiStreamEvent(
                deltaText: explainText,
                accumulatedText: explainText,
                isDone: true,
                usedContextCache: false,
              ),
            );
          }
          if (sys.contains('Product Owner')) {
            final payload = jsonEncode(<String, Object?>{
              'message': 'Clarifions le format d’export attendu.',
              'askUser': <String, Object?>{
                'title': 'Questions Product Owner',
                'questions': <Map<String, Object?>>[
                  <String, Object?>{
                    'id': 'q_fmt',
                    'title': 'Format cible ?',
                    'type': 'single',
                    'options': <String>['CSV', 'XLSX'],
                    'allowOther': true,
                    'default': 'CSV',
                  },
                  <String, Object?>{
                    'id': 'q_archive',
                    'title': 'Archiver 10 ans ?',
                    'type': 'boolean',
                    'default': false,
                  },
                ],
              },
              'specPatch': <String, Object?>{
                'keyPoints': <String>['Clarifier le format'],
              },
            });
            return Stream<GeminiStreamEvent>.value(
              GeminiStreamEvent(
                deltaText: payload,
                accumulatedText: payload,
                isDone: true,
                usedContextCache: false,
              ),
            );
          }
          if (sys.contains('Facilitateur Three Amigos')) {
            synthCount++;
            final payload =
                prompt.contains('QUESTIONS INTERACTIVES DEMANDÉES')
                ? jsonEncode(<String, Object?>{
                    'message': 'Une question complémentaire du Facilitateur.',
                    'askUser': <String, Object?>{
                      'title': 'Arbitrage Facilitateur',
                      'questions': <Map<String, Object?>>[
                        <String, Object?>{
                          'id': 'q_sla',
                          'title': 'Temps de génération cible ?',
                          'type': 'single',
                          'options': <String>['< 5s', '< 30s'],
                          'allowOther': true,
                          'default': '< 5s',
                        },
                      ],
                    },
                    'specPatch': null,
                  })
                : jsonEncode(<String, Object?>{
                    'message': 'Synthèse finale prête ($synthCount).',
                    'askUser': null,
                    'specPatch': <String, Object?>{
                      'summary': 'Brief consolidé après réponses interactives.',
                      'description': 'Export XLSX validé.',
                    },
                  });
            return Stream<GeminiStreamEvent>.value(
              GeminiStreamEvent(
                deltaText: payload,
                accumulatedText: payload,
                isDone: true,
                usedContextCache: false,
              ),
            );
          }
          final payload = jsonEncode(<String, Object?>{
            'message': 'OK après arbitrage.',
            'askUser': null,
            'specPatch': <String, Object?>{
              'keyPoints': <String>['Aligné'],
            },
          });
          return Stream<GeminiStreamEvent>.value(
            GeminiStreamEvent(
              deltaText: payload,
              accumulatedText: payload,
              isDone: true,
              usedContextCache: false,
            ),
          );
        });

        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          glossaryStore: _MemoryCompanyGlossaryStore(),
          modelDictionaryStore: _MemoryModelDictionaryStore(),
          enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
          adrCatalogStore: _MemoryAdrCatalogStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(),
          runCatalogStore: _MemoryRunCatalogStore(),
          buildBacklogStore: _MemoryRunCatalogStore(),
          aiService: uiAskAi,
        );
        addTearDown(controller.dispose);
        await controller.initialize(restoreLastProject: false);
        await controller.upsertRunRequest(
          RunRequest(
            id: 'req_ui_ask',
            code: 'REQ-030',
            title: 'Export interactif',
          ),
          scope: RequestsBacklogScope.run,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ThreeAmigosView(
                controller: controller,
                requestId: 'req_ui_ask',
                backlogScope: RequestsBacklogScope.run,
                onBack: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Interrupteur « Questions interactives » visible dans la configuration
        expect(
          find.byKey(const ValueKey('three-amigos-interactive-questions-toggle')),
          findsOneWidget,
        );

        final startBtn = find.byKey(const ValueKey('three-amigos-start-button'));
        await tester.ensureVisible(startBtn);
        await tester.tap(startBtn);
        await tester.pumpAndSettle();

        // Pause sur PO : bandeau + VibeAskUserCard visibles
        expect(
          find.byKey(const ValueKey('three-amigos-ask-user-banner')),
          findsOneWidget,
        );
        expect(find.byType(VibeAskUserCard), findsOneWidget);

        // 1. Ouvre le dialogue d'explication IA sur q_fmt
        final explainBtn = find.byKey(const ValueKey('vibe-ask-explain-q_fmt'));
        await tester.ensureVisible(explainBtn);
        await tester.tap(explainBtn);
        await tester.pumpAndSettle();
        expect(explainCalled, isTrue);
        expect(find.byType(SpecAskUserExplainDialog), findsOneWidget);
        // Ferme le dialogue d'explication
        await tester.tap(find.text('Fermer'));
        await tester.pumpAndSettle();

        // 2. Rejette la question q_archive
        final rejectBtn = find.byKey(const ValueKey('vibe-ask-reject-q_archive'));
        await tester.ensureVisible(rejectBtn);
        await tester.tap(rejectBtn);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('vibe-ask-rejected-badge-q_archive')),
          findsOneWidget,
        );

        // 3. Sélectionne XLSX puis soumet
        final xlsxOption = find.byKey(const ValueKey('vibe-ask-option-q_fmt-1'));
        await tester.ensureVisible(xlsxOption);
        await tester.tap(xlsxOption);
        await tester.pumpAndSettle();

        final submitBtn = find.byKey(const ValueKey('vibe-ask-user-submit'));
        await tester.ensureVisible(submitBtn);
        await tester.tap(submitBtn);
        await tester.pumpAndSettle();

        // La table ronde a repris jusqu'à la synthèse et la carte PO est marquée répondue
        expect(
          find.byKey(const ValueKey('three-amigos-ask-user-banner')),
          findsNothing,
        );
        expect(find.text('Brief consolidé après réponses interactives.'), findsOneWidget);

        // 4. Déclenche la puce « Poser des questions interactives » => le Facilitateur pose une carte
        final askQuickChip = find.byKey(
          const ValueKey('three-amigos-quick-ask_interactive_questions'),
        );
        await tester.ensureVisible(askQuickChip);
        await tester.tap(askQuickChip);
        await tester.pumpAndSettle();

        expect(find.byType(VibeAskUserCard), findsOneWidget);
        expect(find.text('Temps de génération cible ?'), findsOneWidget);

        // 5. Ignore la carte Facilitateur (valeurs par défaut) => finalisation
        final skipBtn = find.byKey(const ValueKey('vibe-ask-user-skip'));
        await tester.ensureVisible(skipBtn);
        await tester.tap(skipBtn);
        await tester.pumpAndSettle();

        expect(find.byType(VibeAskUserCard), findsNothing);
      },
    );
  });
}

class _ToolAwareThreeAmigosAiService implements SpecAiService {
  _ToolAwareThreeAmigosAiService(this._handler);

  final Stream<GeminiStreamEvent> Function({
    required String prompt,
    required String systemInstruction,
    required List<VibeToolDeclaration> tools,
    required List<Map<String, Object?>>? conversationContents,
  })
  _handler;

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
  }) => _handler(
    prompt: prompt,
    systemInstruction: systemInstructionOverride ?? '',
    tools: tools,
    conversationContents: conversationContents,
  );

  @override
  Future<void> warmUp(
    SpecForgeStage stage, {
    VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
  }) async {}
}
