import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show
        AiUsageMetrics,
        GeminiStreamEvent,
        VibeAiSpeedMode,
        VibeChatAttachment,
        VibeToolDeclaration;
import 'package:super_spec_forge/super_spec_forge.dart';

class _MemorySpecProjectStore extends SpecProjectStore {
  _MemorySpecProjectStore() : super(Directory('memory_store'));

  final Map<String, SpecForgeProject> projects = <String, SpecForgeProject>{};
  String? _lastActiveId;

  @override
  Future<void> saveProject(SpecForgeProject project) async {
    project.validate();
    projects[project.id] = project;
    _lastActiveId = project.id;
  }

  @override
  Future<SpecForgeProject?> loadProject(String projectId) async =>
      projects[projectId];

  @override
  Future<void> deleteProject(String projectId) async {
    projects.remove(projectId);
    if (_lastActiveId == projectId) _lastActiveId = null;
  }

  @override
  Future<List<SpecProjectSummary>> listProjects() async => [
    for (final p in projects.values)
      SpecProjectSummary(
        id: p.id,
        name: p.name,
        initialIdea: p.initialIdea,
        currentStage: p.currentStage,
        updatedAt: p.updatedAt,
        objectCount: p.businessObjects.length,
        ruleCount: p.businessRules.length,
      ),
  ];

  @override
  Future<String?> getLastActiveProjectId() async => _lastActiveId;

  @override
  Future<void> setLastActiveProjectId(String? projectId) async {
    _lastActiveId = projectId;
  }
}

class _MemoryDomainCatalogStore extends DomainCatalogStore {
  _MemoryDomainCatalogStore() : super(Directory('memory_store'));

  DomainCatalog _catalog = DomainCatalog.empty;

  @override
  Future<DomainCatalog> load() async => _catalog;

  @override
  Future<void> save(DomainCatalog catalog) async {
    _catalog = catalog;
  }
}

class _FakeReverseImportAiService implements SpecAiService {
  _FakeReverseImportAiService(this.responseJson);

  final String responseJson;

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
    yield GeminiStreamEvent(
      deltaText: responseJson,
      accumulatedText: responseJson,
      isDone: true,
      usedContextCache: false,
      usage: const AiUsageMetrics(
        model: 'fake-model',
        inputTokens: 120,
        outputTokens: 80,
        durationMs: 42,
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

Map<String, String> _sampleMultiFileAudit() => <String, String>{
  'index.json': jsonEncode({
    'format': 'super_spec_forge.reverse_engineering.index',
    'schemaVersion': 2,
    'audit': {
      'repository': 'C:/sources/shop-platform',
      'revision': 'main@abc123',
      'outputDirectory': 'reverse-spec',
      'status': 'complete',
      'executionMode': 'multiAgent',
      'summary':
          'Plateforme e-commerce multi-domaines (Commandes et Facturation).',
      'nextSteps': ['Valider les règles fiscales'],
    },
    'manifest': {
      'indexFile': 'index.json',
      'boundedContextFiles': [
        {
          'boundedContextId': 'bc-ordering',
          'slug': 'gestion-commandes',
          'name': 'Gestion des commandes',
          'path': 'bounded-contexts/gestion-commandes.json',
          'bddPath': 'bdd/gestion-commandes.bdd.json',
          'status': 'complete',
        },
        {
          'boundedContextId': 'bc-billing',
          'slug': 'facturation',
          'name': 'Facturation',
          'path': 'bounded-contexts/facturation.json',
          'bddPath': 'bdd/facturation.bdd.json',
          'status': 'partial',
        },
      ],
      'bddFiles': {
        'glossaryPath': 'bdd/glossary.json',
        'stepCatalogPath': 'bdd/step-catalog.json',
        'contextFiles': [
          {
            'boundedContextId': 'bc-ordering',
            'slug': 'gestion-commandes',
            'path': 'bdd/gestion-commandes.bdd.json',
          },
        ],
      },
    },
    'domains': [
      {'id': 'dom-sales', 'name': 'Ventes', 'description': 'Cycle commercial'},
    ],
    'boundedContexts': [
      {
        'id': 'bc-ordering',
        'slug': 'gestion-commandes',
        'domainIds': ['dom-sales'],
        'name': 'Gestion des commandes',
        'description': 'Préparation et soumission des commandes client.',
        'ownerTeam': 'team-checkout',
        'strategicType': 'core',
        'contextFilePath': 'bounded-contexts/gestion-commandes.json',
        'bddFilePath': 'bdd/gestion-commandes.bdd.json',
      },
      {
        'id': 'bc-billing',
        'slug': 'facturation',
        'domainIds': ['dom-sales'],
        'name': 'Facturation',
        'description': 'Émission et suivi des factures.',
        'ownerTeam': 'team-finance',
        'strategicType': 'supporting',
        'contextFilePath': 'bounded-contexts/facturation.json',
        'bddFilePath': 'bdd/facturation.bdd.json',
      },
    ],
    'initiatives': [
      {
        'id': 'init-ordering',
        'name': 'Prise de commande',
        'description': 'Digitaliser la soumission des commandes.',
        'domainIds': ['dom-sales'],
      },
    ],
    'personas': [
      {
        'id': 'persona-buyer',
        'name': 'Acheteur',
        'description': 'Client authentifié',
        'roleIds': ['role-buyer'],
        'goals': ['Soumettre sa commande'],
        'painPoints': ['Double saisie'],
      },
    ],
    'roles': [
      {
        'id': 'role-buyer',
        'name': 'Acheteur authentifié',
        'permissions': ['Soumettre sa propre commande'],
      },
    ],
    'openQuestions': [
      {
        'id': 'q-index-ownership',
        'question': 'La politique de propriété s’applique-t-elle aussi à l’annulation ?',
        'relatedIds': ['bc-ordering', 'rg-submit-order'],
      },
      {
        'id': 'q-index-billing-only',
        'question': 'Quel taux de TVA par défaut en export hors UE ?',
        'relatedIds': ['bc-billing'],
      },
    ],
  }),
  'bounded-contexts/gestion-commandes.json': jsonEncode({
    'format': 'super_spec_forge.reverse_engineering.context',
    'schemaVersion': 2,
    'audit': {
      'boundedContextId': 'bc-ordering',
      'slug': 'gestion-commandes',
      'status': 'complete',
      'summary': 'Contexte Commandes analysé.',
    },
    'domains': [
      {'id': 'dom-sales', 'name': 'Ventes'},
    ],
    'boundedContexts': [
      {
        'id': 'bc-ordering',
        'slug': 'gestion-commandes',
        'name': 'Gestion des commandes',
      },
    ],
    'initiatives': [
      {
        'id': 'init-ordering',
        'name': 'Prise de commande',
        'description': 'Digitaliser la soumission des commandes.',
      },
    ],
    'features': [
      {
        'id': 'feat-submit-order',
        'initiativeId': 'init-ordering',
        'name': 'Soumettre une commande',
        'description': 'Permettre à un acheteur de soumettre un brouillon.',
      },
    ],
    'personas': [
      {
        'id': 'persona-buyer',
        'name': 'Acheteur',
        'description': 'Client authentifié',
        'roleIds': ['role-buyer'],
        'goals': ['Soumettre sa commande'],
        'painPoints': [],
      },
    ],
    'roles': [
      {
        'id': 'role-buyer',
        'name': 'Acheteur authentifié',
        'permissions': ['Soumettre sa propre commande'],
      },
    ],
    'businessObjects': [
      {
        'id': 'obj-order',
        'name': 'Commande',
        'technicalNames': ['Order'],
        'description': 'Agrégat de commande client',
      },
    ],
    'businessRules': [
      {
        'id': 'rg-submit-order',
        'code': 'RG-001',
        'title': 'Réserver la soumission au propriétaire',
        'level': 'micro',
        'category': 'permission',
        'description': 'Seul le propriétaire peut soumettre sa commande.',
        'trigger': 'Soumission d’une commande',
        'condition': 'L’acteur est propriétaire',
        'effect': 'Autoriser la soumission',
        'errorMessage': 'Seul le propriétaire peut soumettre la commande',
        'targetObjectIds': ['obj-order'],
        'targetAttributes': ['Order.ownerId', 'Order.totalAmount'],
        'featureIds': ['feat-submit-order'],
        'examples': [
          {
            'given': 'une commande appartenant à Dupont',
            'when': 'Martin tente de la soumettre',
            'then': 'la soumission est refusée',
          },
        ],
      },
    ],
    'domainEvents': [
      {
        'id': 'evt-order-submitted',
        'boundedContextId': 'bc-ordering',
        'name': 'Commande soumise',
        'data': ['orderId', 'submittedAt'],
        'businessObjectIds': ['obj-order'],
        'featureIds': ['feat-submit-order'],
      },
    ],
    'eventStormings': [
      {
        'id': 'es-ordering',
        'boundedContextId': 'bc-ordering',
        'flows': [
          {
            'id': 'flow-submit-order',
            'name': 'Soumettre une commande',
            'featureIds': ['feat-submit-order'],
            'steps': [
              {
                'step': 1,
                'command': {
                  'name': 'Soumettre la commande',
                  'inputFields': ['orderId'],
                },
                'actor': {'type': 'role', 'id': 'role-buyer'},
                'aggregateObjectId': 'obj-order',
                'triggeredByEventIds': [],
                'emittedEventIds': ['evt-order-submitted'],
                'businessRuleIds': ['rg-submit-order'],
                'openQuestionIds': ['q-step-event'],
              },
            ],
          },
        ],
      },
    ],
    'openQuestions': [
      {
        'id': 'q-step-event',
        'question': 'Faut-il notifier le stock lors de la soumission ?',
        'relatedIds': ['obj-order'],
      },
      {
        'id': 'q-ctx-rounding',
        'question': 'Quel mode d’arrondi est appliqué sur Order.totalAmount ?',
        'relatedIds': ['obj-order', 'rg-submit-order'],
      },
    ],
  }),
  'bounded-contexts/facturation.json': jsonEncode({
    'format': 'super_spec_forge.reverse_engineering.context',
    'schemaVersion': 2,
    'audit': {
      'boundedContextId': 'bc-billing',
      'slug': 'facturation',
      'status': 'partial',
      'summary': 'Contexte Facturation.',
    },
    'boundedContexts': [
      {'id': 'bc-billing', 'slug': 'facturation', 'name': 'Facturation'},
    ],
    'features': [
      {
        'id': 'feat-issue-invoice',
        'name': 'Émettre une facture',
        'description': 'Générer le numéro définitif de facture.',
      },
    ],
    'businessObjects': [
      {
        'id': 'obj-invoice',
        'name': 'Facture',
        'technicalNames': ['Invoice'],
        'description': 'Document de facturation',
      },
    ],
    'businessRules': [],
    'domainEvents': [],
    'eventStormings': [],
    'openQuestions': [],
  }),
  'bdd/glossary.json': jsonEncode({
    'format': 'super_spec_forge.reverse_engineering.bdd_glossary',
    'schemaVersion': 1,
    'language': 'fr',
    'terms': [
      {
        'id': 'term-order',
        'kind': 'concept',
        'term': 'Commande',
        'codeTerm': 'Order',
        'definition': 'Demande d’achat préparée par un acheteur.',
        'discoveryOrder': 1,
        'boundedContextIds': ['bc-ordering'],
      },
      {
        'id': 'term-submit',
        'kind': 'action',
        'term': 'Soumettre',
        'codeTerm': 'Submit',
        'definition': 'Action qui fige une commande brouillon.',
        'discoveryOrder': 2,
        'boundedContextIds': ['bc-ordering'],
      },
      {
        'id': 'term-invoice',
        'kind': 'concept',
        'term': 'Facture',
        'codeTerm': 'Invoice',
        'definition': 'Document comptable émis.',
        'discoveryOrder': 3,
        'boundedContextIds': ['bc-billing'],
      },
    ],
    'openQuestions': [
      {
        'id': 'q-glossary-customer',
        'question': 'Le code mélange Buyer et Customer : faut-il unifier sous Acheteur ?',
        'relatedIds': ['term-order'],
      },
    ],
  }),
  'bdd/step-catalog.json': jsonEncode({
    'format': 'super_spec_forge.reverse_engineering.bdd_step_catalog',
    'schemaVersion': 1,
    'steps': [
      {
        'id': 'step-given-draft',
        'keyword': 'GIVEN',
        'pattern': 'une commande brouillon "{orderId}"',
      },
      {
        'id': 'step-when-submit',
        'keyword': 'WHEN',
        'pattern': 'l’acheteur "{actor}" soumet "{orderId}"',
      },
      {
        'id': 'step-then-status',
        'keyword': 'THEN',
        'pattern': 'la commande "{orderId}" a le statut "{status}"',
      },
    ],
  }),
  'bdd/gestion-commandes.bdd.json': jsonEncode({
    'format': 'super_spec_forge.reverse_engineering.bdd',
    'schemaVersion': 1,
    'audit': {'boundedContextId': 'bc-ordering', 'slug': 'gestion-commandes'},
    'capabilities': [
      {
        'id': 'bdd-cap-ordering',
        'capabilityId': 'cap-ordering',
        'name': 'Gestion des commandes',
        'description': 'Soumettre et suivre les commandes.',
        'requirements': [
          {
            'id': 'req-submit',
            'name': 'Soumettre une commande',
            'statement': 'Le système DOIT permettre au propriétaire de soumettre sa commande brouillon.',
            'featureIds': ['feat-submit-order'],
            'businessRuleIds': ['rg-submit-order'],
            'businessObjectIds': ['obj-order'],
            'scenarios': [
              {
                'id': 'scn-nominal',
                'name': 'Soumission nominale',
                'category': 'nominal',
                'businessRuleIds': ['rg-submit-order'],
                'steps': [
                  {
                    'keyword': 'GIVEN',
                    'stepCatalogId': 'step-given-draft',
                    'text': 'une commande brouillon "CMD-01"',
                  },
                  {
                    'keyword': 'WHEN',
                    'stepCatalogId': 'step-when-submit',
                    'text': 'l’acheteur "Dupont" soumet "CMD-01"',
                  },
                  {
                    'keyword': 'THEN',
                    'stepCatalogId': 'step-then-status',
                    'text': 'la commande "CMD-01" a le statut "soumise"',
                  },
                ],
              },
              {
                'id': 'scn-refusal',
                'name': 'Refus non propriétaire',
                'category': 'refusal',
                'businessRuleIds': ['rg-submit-order'],
                'steps': [
                  {
                    'keyword': 'GIVEN',
                    'stepCatalogId': 'step-given-draft',
                    'text': 'une commande brouillon "CMD-02"',
                  },
                  {
                    'keyword': 'WHEN',
                    'stepCatalogId': 'step-when-submit',
                    'text': 'l’acheteur "Martin" soumet "CMD-02"',
                  },
                  {
                    'keyword': 'THEN',
                    'stepCatalogId': 'step-then-status',
                    'text': 'la commande "CMD-02" a le statut "brouillon"',
                  },
                ],
              },
            ],
          },
        ],
      },
    ],
    'openQuestions': [
      {
        'id': 'q-bdd-empty-cart',
        'question':
            'Que se passe-t-il si un acheteur soumet une commande sans ligne ?',
        'relatedIds': ['obj-order'],
      },
    ],
  }),
};

Future<Directory> _writeSampleAuditDir() async {
  final dir = await Directory.systemTemp.createTemp('reverse_spec_test_');
  final files = _sampleMultiFileAudit();
  for (final entry in files.entries) {
    final target = File(
      '${dir.path}${Platform.pathSeparator}${entry.key.replaceAll('/', Platform.pathSeparator)}',
    );
    await target.parent.create(recursive: true);
    await target.writeAsString(entry.value);
  }
  return dir;
}

void main() {
  test(
    'loads multi-file audit bundle from disk and populates all init wizards',
    () async {
      final tempDir = await _writeSampleAuditDir();
      addTearDown(() => tempDir.delete(recursive: true));

      final bundle = await ReverseSpecBundleLoader.loadFromPath(tempDir.path);
      expect(bundle.boundedContexts, hasLength(2));
      expect(bundle.contextFilesByBcId.keys, {'bc-ordering', 'bc-billing'});
      expect(bundle.bddFilesByBcId.keys, {'bc-ordering'});
      expect(bundle.glossaryTerms, hasLength(3));
      expect(bundle.glossaryOpenQuestions, hasLength(1));
      expect(bundle.openQuestions, hasLength(2));
      expect(bundle.totalOpenQuestionsCount, 6);
      expect(bundle.openQuestionsCountForBc('bc-ordering'), 4);
      expect(bundle.stepCatalogCount, 3);

      // Sélection du seul BC Gestion des commandes
      final plan = ReverseSpecProjectImporter.buildDefaultPlan(
        bundle,
        selectedBoundedContextIds: const {'bc-ordering'},
      );
      expect(plan.projectName, 'Gestion des commandes');
      expect(plan.initiatives, hasLength(1));
      expect(plan.totalFeaturesCount, 1);

      final result = ReverseSpecProjectImporter.buildProject(
        bundle: bundle,
        plan: plan,
        options: const ReverseSpecImportOptions(),
      );

      final project = result.project;
      project.validate();
      expect(project.initiatives, hasLength(1));
      expect(project.activeFeature.name, 'Soumettre une commande');
      expect(project.vision.personas, hasLength(1));
      expect(
        project.lexicon.terms.map((t) => t.term),
        containsAll(['Commande', 'Soumettre']),
      );
      expect(
        project.lexicon.terms.map((t) => t.term),
        isNot(contains('Facture')),
      );
      final submitTerm = project.lexicon.terms.firstWhere(
        (t) => t.term == 'Soumettre',
      );
      expect(submitTerm.kind, LexiconTermKind.action);
      expect(submitTerm.codeTerm, 'Submit');
      expect(project.lexicon.ambiguousTerms, hasLength(1));
      expect(
        project.lexicon.ambiguousTerms.single,
        contains('Buyer et Customer'),
      );
      expect(project.cahierDesCharges.functionalRequirements, hasLength(1));
      expect(
        project.cahierDesCharges.functionalRequirements.single.code,
        'EXF-001',
      );
      expect(project.eventStorming.documents, hasLength(1));
      expect(project.eventStorming.totalStepCount, 1);
      expect(project.eventStorming.documents.single.openHotspotCount, 1);
      expect(project.businessObjects, hasLength(1));
      expect(project.businessObjects.single.attributes, isNotEmpty);
      expect(project.exampleMappings, hasLength(1));
      // 2 questions contexte + 1 question BDD + 1 question index liée à bc-ordering (q-index-billing-only exclu !)
      expect(project.exampleMappings.single.questions, hasLength(4));
      expect(
        project.exampleMappings.single.questions.every(
          (q) => q.linkedObjectId == project.businessObjects.single.id,
        ),
        isTrue,
      );
      expect(
        project.stageStateFor(SpecForgeStage.exampleMapping).status,
        SpecStageStatus.inProgress,
      );
      expect(
        result.stats.openQuestionsCount,
        5,
      ); // 4 Example Mapping + 1 glossaire
      expect(project.businessRules, hasLength(1));
      expect(project.businessRules.single.targetObjectIds, [
        project.businessObjects.single.id,
      ]);
      expect(project.qaSpec.features, hasLength(1));
      expect(project.qaSpec.totalScenarioCount, 2);
      expect(project.qaSpec.stepCatalog, hasLength(3));
      expect(
        project
            .qaSpec
            .features
            .single
            .scenarios
            .first
            .steps
            .first
            .stepCatalogId,
        'step-given-draft',
      );
      expect(result.stats.gherkinScenariosCount, 2);
    },
  );

  test('merges imported initiatives into an existing project without dropping existing data', () {
    final bundle = ReverseSpecBundleLoader.loadFromInMemoryFiles(
      _sampleMultiFileAudit(),
    );
    final existing =
        SpecForgeProject.fromIdea(
          idea: 'Plateforme historique',
          name: 'LegacyApp',
        ).copyWith(
          lexicon: SpecLexicon(
            terms: [
              LexiconTerm(
                id: 'term_client',
                term: 'Client',
                definition: 'Client existant',
              ),
            ],
          ),
        );
    final plan = ReverseSpecProjectImporter.buildDefaultPlan(
      bundle,
      selectedBoundedContextIds: const {'bc-ordering'},
    );
    final merged = ReverseSpecProjectImporter.buildProject(
      bundle: bundle,
      plan: plan,
      options: const ReverseSpecImportOptions(createNewProject: false),
      existingProject: existing,
    );

    expect(merged.project.id, existing.id);
    expect(merged.project.initiatives.length, existing.initiatives.length + 1);
    expect(
      merged.project.lexicon.terms.map((t) => t.term),
      containsAll(['Client', 'Commande', 'Soumettre']),
    );
  });

  test(
    'AI patch filters unauthorized boundedContextIds and updates initiatives',
    () {
      final bundle = ReverseSpecBundleLoader.loadFromInMemoryFiles(
        _sampleMultiFileAudit(),
      );
      final initialPlan = ReverseSpecProjectImporter.buildDefaultPlan(
        bundle,
        selectedBoundedContextIds: const {'bc-ordering'},
      );

      final aiResult = ReverseSpecImportAiAgent.applyPatch(
        bundle: bundle,
        currentPlan: initialPlan,
        message: 'Découpage structuré pour le MVP Commandes.',
        specPatch: {
          'projectName': 'Checkout MVP',
          'projectSummary': 'Socle de commande client.',
          'initiatives': [
            {
              'code': 'INIT-01',
              'name': 'Parcours Commande',
              'priority': 'must',
              'boundedContextIds': ['bc-ordering', 'bc-unauthorized'],
              'features': [
                {
                  'code': 'FEAT-01',
                  'name': 'Validation & Soumission',
                  'targetRelease': 'MVP',
                  'priority': 'must',
                  'boundedContextIds': ['bc-ordering', 'bc-unauthorized'],
                  'sourceFeatureIds': ['feat-submit-order', 'unknown-feat'],
                },
              ],
            },
          ],
        },
        usage: const AiUsageMetrics(model: 'test'),
      );

      expect(aiResult.plan.projectName, 'Checkout MVP');
      expect(aiResult.plan.initiatives.single.boundedContextIds, [
        'bc-ordering',
      ]);
      expect(
        aiResult.plan.initiatives.single.features.single.sourceFeatureIds,
        ['feat-submit-order'],
      );

      final aiPrompt = ReverseSpecImportAiAgent.buildPrompt(
        bundle: bundle,
        currentPlan: initialPlan,
      );
      expect(
        ReverseSpecImportAiAgent.systemInstruction,
        contains('Consolidation N-vers-1 obligatoire'),
      );
      expect(aiPrompt, contains('"rulesCount"'));
      expect(aiPrompt, contains('"eventsCount"'));
      expect(aiPrompt, contains('"flowsCount"'));
      expect(aiPrompt, contains('via sourceFeatureIds'));
    },
  );

  testWidgets(
    'ReverseEngineeringView 3-step stepper loads audit JSONs, refines with AI and imports project',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 960);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fakeAiResponse = jsonEncode({
        'message': 'Projet structuré autour du MVP Commandes.',
        'specPatch': {
          'projectName': 'Shop Checkout IA',
          'projectSummary':
              'Initialisation guidée par IA depuis le reverse engineering.',
          'initiatives': [
            {
              'code': 'INIT-01',
              'name': 'Tunnel de commande',
              'description': 'Soumission sécurisée par le propriétaire.',
              'priority': 'must',
              'boundedContextIds': ['bc-ordering'],
              'features': [
                {
                  'code': 'FEAT-01',
                  'name': 'Soumission de commande brouillon',
                  'description':
                      'Contrôle d’ownership et émission d’événement.',
                  'targetRelease': 'MVP',
                  'priority': 'must',
                  'boundedContextIds': ['bc-ordering'],
                  'sourceFeatureIds': ['feat-submit-order'],
                },
              ],
            },
          ],
        },
      });

      final store = _MemorySpecProjectStore();
      final controller = SpecForgeController(
        store: store,
        aiService: _FakeReverseImportAiService(fakeAiResponse),
        domainCatalogStore: _MemoryDomainCatalogStore(),
      );
      addTearDown(controller.dispose);

      final sampleFiles = _sampleMultiFileAudit();
      Future<List<VibeChatAttachment>> fakePickJsonFiles() async => [
        for (final entry in sampleFiles.entries)
          VibeChatAttachment(
            name: entry.key.split('/').last,
            mimeType: 'application/json',
            bytes: Uint8List.fromList(utf8.encode(entry.value)),
          ),
      ];

      ReverseSpecImportResult? importedCallbackResult;
      bool? openedInitiatives;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ReverseEngineeringView(
              controller: controller,
              pickAttachments: fakePickJsonFiles,
              onProjectImported: (result, {required openInitiatives}) {
                importedCallbackResult = result;
                openedInitiatives = openInitiatives;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Bascule vers le mode manuel (Stepper 3 étapes)
      await tester.tap(
        find.byKey(const ValueKey('reverse-engineering-mode-manual')),
      );
      await tester.pumpAndSettle();

      // Étape 1 : Stepper visible + passage vers l'étape 2
      expect(
        find.byKey(const ValueKey('reverse-engineering-wizard-stepper')),
        findsOneWidget,
      );
      final nextToImport = find.byKey(
        const ValueKey('reverse-engineering-next-to-import'),
      );
      await tester.ensureVisible(nextToImport);
      await tester.tap(nextToImport);
      await tester.pumpAndSettle();

      // Étape 2 : chargement via sélecteur multi-fichiers JSON et désélection de Facturation
      await tester.tap(
        find.byKey(const ValueKey('reverse-engineering-pick-json-files')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('reverse-engineering-audit-summary')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('reverse-engineering-bc-tile-bc-ordering')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('reverse-engineering-bc-tile-bc-billing')),
        findsOneWidget,
      );

      // Désélectionner bc-billing
      final billingTile = find.byKey(
        const ValueKey('reverse-engineering-bc-tile-bc-billing'),
      );
      await tester.ensureVisible(billingTile);
      await tester.tap(billingTile);
      await tester.pumpAndSettle();

      final nextToMapping = find.byKey(
        const ValueKey('reverse-engineering-next-to-mapping'),
      );
      await tester.ensureVisible(nextToMapping);
      await tester.tap(nextToMapping);
      await tester.pumpAndSettle();

      // Étape 3 : Structuration assistée par IA
      final aiBtn = find.byKey(
        const ValueKey('reverse-engineering-ai-assist-btn'),
      );
      await tester.ensureVisible(aiBtn);
      await tester.tap(aiBtn);
      await tester.pumpAndSettle();

      expect(
        find.text('Projet structuré autour du MVP Commandes.'),
        findsOneWidget,
      );

      // Lancer l'import dans le projet
      final importBtn = find.byKey(
        const ValueKey('reverse-engineering-execute-import'),
      );
      await tester.ensureVisible(importBtn);
      await tester.tap(importBtn);
      await tester.pumpAndSettle();

      expect(importedCallbackResult, isNotNull);
      expect(openedInitiatives, isTrue);
      expect(controller.project, isNotNull);
      expect(controller.project!.name, 'Shop Checkout IA');
      expect(controller.project!.initiatives.single.name, 'Tunnel de commande');
      expect(
        controller.project!.activeFeature.name,
        'Soumission de commande brouillon',
      );
      expect(controller.project!.vision.personas, hasLength(1));
      expect(controller.project!.lexicon.terms, hasLength(2));
      expect(controller.project!.businessObjects, hasLength(1));
      expect(controller.project!.businessRules, hasLength(1));
      expect(controller.project!.eventStorming.totalStepCount, 1);
      expect(controller.project!.qaSpec.totalScenarioCount, 2);
      expect(store.projects.containsKey(controller.project!.id), isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  test('multi-feature BC import strictly scopes BDD capabilities, use cases, fixtures, objects, rules and round-trips via Isolate bulk save', () async {
    final files = <String, String>{
      'index.json': jsonEncode({
        'format': 'super_spec_forge.reverse_engineering.index',
        'schemaVersion': 2,
        'audit': {
          'repository': 'multi-feat-repo',
          'status': 'complete',
          'summary': 'BC multi-features.',
        },
        'manifest': {
          'indexFile': 'index.json',
          'boundedContextFiles': [
            {
              'boundedContextId': 'bc-crm',
              'slug': 'crm',
              'name': 'CRM',
              'path': 'bounded-contexts/crm.json',
              'bddPath': 'bdd/crm.bdd.json',
              'status': 'complete',
            },
          ],
          'bddFiles': {'stepCatalogPath': 'bdd/step-catalog.json'},
        },
        'boundedContexts': [
          {
            'id': 'bc-crm',
            'slug': 'crm',
            'name': 'CRM',
            'description': 'Gestion des profils.',
          },
        ],
        'initiatives': [
          {'id': 'init-crm', 'name': 'Socle CRM'},
        ],
      }),
      'bounded-contexts/crm.json': jsonEncode({
        'format': 'super_spec_forge.reverse_engineering.context',
        'schemaVersion': 2,
        'audit': {'boundedContextId': 'bc-crm', 'slug': 'crm'},
        'features': [
          {'id': 'feat-a', 'initiativeId': 'init-crm', 'name': 'Créer profil'},
          {
            'id': 'feat-b',
            'initiativeId': 'init-crm',
            'name': 'Archiver profil',
          },
          {
            'id': 'feat-c',
            'initiativeId': 'init-crm',
            'name': 'Exporter audit',
          },
        ],
        'businessObjects': [
          {
            'id': 'obj-profile',
            'name': 'Profil',
            'technicalNames': ['Profile'],
          },
          {
            'id': 'obj-archive',
            'name': 'Archive',
            'technicalNames': ['Archive'],
          },
          {
            'id': 'obj-export',
            'name': 'Export',
            'technicalNames': ['Export'],
          },
        ],
        'businessRules': [
          {
            'id': 'rg-a',
            'title': 'Email unique',
            'targetObjectIds': ['obj-profile'],
            'featureIds': ['feat-a'],
          },
          {
            'id': 'rg-b',
            'title': 'Motif archivage obligatoire',
            'targetObjectIds': ['obj-archive'],
            'featureIds': ['feat-b'],
          },
        ],
        'openQuestions': [
          {
            'id': 'q-a',
            'question': 'Format email ?',
            'relatedIds': ['obj-profile'],
          },
          {
            'id': 'q-b',
            'question': 'Durée rétention ?',
            'relatedIds': ['obj-archive'],
          },
        ],
      }),
      'bdd/step-catalog.json': jsonEncode({
        'format': 'super_spec_forge.reverse_engineering.bdd_step_catalog',
        'schemaVersion': 1,
        'steps': [
          {
            'id': 'step-a',
            'keyword': 'WHEN',
            'pattern': 'création profil "{email}"',
          },
          {
            'id': 'step-b',
            'keyword': 'WHEN',
            'pattern': 'archivage profil "{id}"',
          },
        ],
      }),
      'bdd/crm.bdd.json': jsonEncode({
        'format': 'super_spec_forge.reverse_engineering.bdd',
        'schemaVersion': 1,
        'audit': {'boundedContextId': 'bc-crm', 'slug': 'crm'},
        'capabilities': [
          {
            'id': 'cap-create',
            'name': 'Création profil',
            'requirements': [
              {
                'id': 'req-a',
                'name': 'Créer un profil valide',
                'statement': 'Création nominale.',
                'featureIds': ['feat-a'],
                'businessObjectIds': ['obj-profile'],
                'businessRuleIds': ['rg-a'],
                'scenarios': [
                  {
                    'id': 'scn-a',
                    'name': 'Profil créé',
                    'category': 'nominal',
                    'steps': [
                      {
                        'keyword': 'WHEN',
                        'stepCatalogId': 'step-a',
                        'text': 'création profil "a@b.fr"',
                        'arguments': {'email': 'a@b.fr'},
                      },
                    ],
                  },
                ],
              },
            ],
          },
          {
            'id': 'cap-archive',
            'name': 'Archivage profil',
            'requirements': [
              {
                'id': 'req-b',
                'name': 'Archiver un profil',
                'statement': 'Archivage nominal.',
                'featureIds': ['feat-b'],
                'businessObjectIds': ['obj-archive'],
                'businessRuleIds': ['rg-b'],
                'scenarios': [
                  {
                    'id': 'scn-b',
                    'name': 'Profil archivé',
                    'category': 'nominal',
                    'steps': [
                      {
                        'keyword': 'WHEN',
                        'stepCatalogId': 'step-b',
                        'text': 'archivage profil "P-1"',
                        'arguments': {'id': 'P-1'},
                      },
                    ],
                  },
                ],
              },
            ],
          },
        ],
      }),
    };

    final bundle = ReverseSpecBundleLoader.loadFromInMemoryFiles(files);
    final plan = ReverseSpecProjectImporter.buildDefaultPlan(
      bundle,
      selectedBoundedContextIds: const {'bc-crm'},
    );
    final result = ReverseSpecProjectImporter.buildProject(
      bundle: bundle,
      plan: plan,
      options: const ReverseSpecImportOptions(),
    );

    final features = result.project.initiatives.single.features;
    expect(features, hasLength(3));

    final featA = features.firstWhere((f) => f.name == 'Créer profil');
    final featB = features.firstWhere((f) => f.name == 'Archiver profil');
    final featC = features.firstWhere((f) => f.name == 'Exporter audit');

    // Chaque feature ne reçoit que sa propre capability BDD, ses propres UC,
    // fixtures, RG, objets métier et entrées du step-catalog.
    expect(featA.businessObjects.map((o) => o.name), ['Profil']);
    expect(featA.businessRules.map((r) => r.title), ['Email unique']);
    expect(featA.cahierDesCharges.functionalRequirements, hasLength(1));
    expect(featA.cahierDesCharges.useCases.map((u) => u.title), [
      'Créer un profil valide',
    ]);
    expect(featA.qaSpec.features, hasLength(1));
    expect(featA.qaSpec.totalScenarioCount, 1);
    expect(featA.qaSpec.fixtures, hasLength(1));
    expect(featA.qaSpec.stepCatalog.map((s) => s.id), ['step-a']);
    expect(featA.exampleMappings.single.questions, hasLength(1));

    expect(featB.businessObjects.map((o) => o.name), ['Archive']);
    expect(featB.businessRules.map((r) => r.title), [
      'Motif archivage obligatoire',
    ]);
    expect(featB.qaSpec.features, hasLength(1));
    expect(featB.qaSpec.stepCatalog.map((s) => s.id), ['step-b']);

    // feat-c n'a aucune exigence BDD taguée : ne doit PAS hériter des
    // capabilities BDD explicitement rattachées à feat-a / feat-b.
    expect(featC.qaSpec.features, isEmpty);
    expect(featC.qaSpec.fixtures, isEmpty);
    expect(featC.businessRules, isEmpty);

    // Persistance multi-features (3 features => Isolate + écriture en lot) et rechargement fidèle.
    final tempDir = await Directory.systemTemp.createTemp('ssf_rev_bulk_');
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });
    final store = SpecProjectStore(tempDir);
    await store.saveProject(result.project);
    final reloaded = await SpecProjectStore(tempDir)
        .loadProject(result.project.id);
    expect(reloaded, isNotNull);
    expect(reloaded!.totalFeatureCount, 3);
    final reloadedA = reloaded.allFeatures.firstWhere(
      (f) => f.name == 'Créer profil',
    );
    expect(reloadedA.businessObjects.map((o) => o.name), ['Profil']);
    expect(reloadedA.qaSpec.totalScenarioCount, 1);
    expect(reloadedA.qaSpec.fixtures, hasLength(1));
  });

  testWidgets(
    'ReverseEngineeringView executes >=3-feature import via Isolate without capturing widget state',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 960);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final files = <String, String>{
        'index.json': jsonEncode({
          'format': 'super_spec_forge.reverse_engineering.index',
          'schemaVersion': 2,
          'audit': {
            'repository': 'isolate-widget-repo',
            'status': 'complete',
            'summary': 'Audit 3 features.',
          },
          'manifest': {
            'indexFile': 'index.json',
            'boundedContextFiles': [
              {
                'boundedContextId': 'bc-core',
                'slug': 'core',
                'name': 'Core',
                'path': 'bounded-contexts/core.json',
                'status': 'complete',
              },
            ],
          },
          'boundedContexts': [
            {'id': 'bc-core', 'slug': 'core', 'name': 'Core'},
          ],
          'initiatives': [
            {'id': 'init-core', 'name': 'Socle Core'},
          ],
        }),
        'bounded-contexts/core.json': jsonEncode({
          'format': 'super_spec_forge.reverse_engineering.context',
          'schemaVersion': 2,
          'audit': {'boundedContextId': 'bc-core', 'slug': 'core'},
          'features': [
            {'id': 'f1', 'initiativeId': 'init-core', 'name': 'Feature 1'},
            {'id': 'f2', 'initiativeId': 'init-core', 'name': 'Feature 2'},
            {'id': 'f3', 'initiativeId': 'init-core', 'name': 'Feature 3'},
          ],
          'businessObjects': [
            {'id': 'obj-1', 'name': 'Objet 1'},
          ],
          'businessRules': [],
        }),
      };

      final tempDir = Directory.systemTemp.createTempSync('ssf_iso_widget_');
      addTearDown(() {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      });

      final bundle = ReverseSpecBundleLoader.loadFromInMemoryFiles(files);
      final store = SpecProjectStore(tempDir);
      final controller = SpecForgeController(
        store: store,
        domainCatalogStore: DomainCatalogStore(tempDir),
      );
      addTearDown(controller.dispose);

      ReverseSpecImportResult? importedResult;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ReverseEngineeringView(
              controller: controller,
              initialBundle: bundle,
              onProjectImported: (res, {required openInitiatives}) {
                importedResult = res;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Aller à l'étape 2 puis 3
      final nextToImport = find.byKey(
        const ValueKey('reverse-engineering-next-to-import'),
      );
      await tester.ensureVisible(nextToImport);
      await tester.tap(nextToImport);
      await tester.pumpAndSettle();
      final nextToMapping = find.byKey(
        const ValueKey('reverse-engineering-next-to-mapping'),
      );
      await tester.ensureVisible(nextToMapping);
      await tester.tap(nextToMapping);
      await tester.pumpAndSettle();

      // Lancer l'import réel (3 features => Isolate.run dans le widget + Isolate.run dans SpecProjectStore)
      final execImport = find.byKey(
        const ValueKey('reverse-engineering-execute-import'),
      );
      await tester.ensureVisible(execImport);
      await tester.runAsync(() async {
        await tester.tap(execImport);
        await tester.pump();
        for (var i = 0; i < 40 && importedResult == null; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
          await tester.pump();
        }
      });

      expect(importedResult, isNotNull);
      expect(importedResult!.project.totalFeatureCount, 3);
      expect(controller.project?.totalFeatureCount, 3);
      expect(tester.takeException(), isNull);
    },
  );

  test('synthesizes missing stepCatalog entries when reverse-spec omits them and persists stepCatalog cleanly', () async {
    final tempDir = await Directory.systemTemp.createTemp(
      'reverse_spec_step_synth_',
    );
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    final files = Map<String, String>.from(_sampleMultiFileAudit())
      ..remove('bdd/step-catalog.json');
    final bundle = ReverseSpecBundleLoader.loadFromInMemoryFiles(files);
    expect(bundle.stepCatalogEntries, isEmpty);

    final plan = ReverseSpecProjectImporter.buildDefaultPlan(
      bundle,
      selectedBoundedContextIds: const {'bc-ordering'},
    );
    final imported = ReverseSpecProjectImporter.buildProject(
      bundle: bundle,
      plan: plan,
      options: const ReverseSpecImportOptions(),
    );

    final qa = imported.project.qaSpec;
    expect(
      qa.stepCatalog.map((e) => e.id).toSet(),
      containsAll(<String>{
        'step-given-draft',
        'step-when-submit',
        'step-then-status',
      }),
    );
    expect(
      QaCoherenceAnalyzer.analyze(imported.project)
          .where((i) => i.code == 'COH-QA-BDD-004'),
      isEmpty,
    );

    // Persistance + rechargement complet via SpecProjectStore : toujours 0 COH-QA-BDD-004.
    final store = SpecProjectStore(tempDir);
    await store.saveProject(imported.project);
    final reloaded = await SpecProjectStore(tempDir)
        .loadProject(imported.project.id);
    expect(reloaded, isNotNull);
    expect(reloaded!.qaSpec.stepCatalog, equals(qa.stepCatalog));
    expect(
      QaCoherenceAnalyzer.analyze(reloaded)
          .where((i) => i.code == 'COH-QA-BDD-004'),
      isEmpty,
    );
  });

  test('extracts English technicalName from parenthetical bilingual names when technicalNames is omitted without colliding', () {
    expect(
      ReverseSpecProjectImporter.extractTechnicalNamesFromDisplayName(
        'Vente / Commande (Sale)',
      ),
      <String>['Sale'],
    );
    expect(
      ReverseSpecProjectImporter.extractTechnicalNamesFromDisplayName(
        'Commande à fabriquer (Sale / ManufacturingOrder)',
      ),
      <String>['Sale', 'ManufacturingOrder'],
    );
    expect(
      ReverseSpecProjectImporter.extractTechnicalNamesFromDisplayName(
        'Client (personne physique)',
      ),
      isEmpty,
    );
    expect(
      ReverseSpecProjectImporter.extractTechnicalNamesFromDisplayName(
        'Facture (TTC)',
      ),
      isEmpty,
    );

    final files = Map<String, String>.from(_sampleMultiFileAudit());
    final bcJson = jsonDecode(
      files['bounded-contexts/gestion-commandes.json']!,
    ) as Map<String, Object?>;
    bcJson['businessObjects'] = <Object?>[
      <String, Object?>{
        'id': 'obj-so-sale',
        'name': 'Vente / Commande (Sale)',
        'kind': 'aggregateRoot',
        'description': 'Agrégat de vente.',
        'attributes': <String>['orderId'],
        'assessment': 'observed',
        'evidenceIds': <String>['ev-submit'],
      },
      <String, Object?>{
        'id': 'obj-ms-manufacturing-order',
        'name': 'Commande à fabriquer (Sale / ManufacturingOrder)',
        'kind': 'entity',
        'description': 'Vue fabrication.',
        'attributes': <String>['batchId'],
        'assessment': 'observed',
        'evidenceIds': <String>['ev-submit'],
      },
      <String, Object?>{
        'id': 'obj-client-fr',
        'name': 'Client (personne physique)',
        'kind': 'entity',
        'description': 'Client particulier.',
        'attributes': <String>['fullName'],
        'assessment': 'observed',
        'evidenceIds': <String>['ev-submit'],
      },
    ];
    files['bounded-contexts/gestion-commandes.json'] = jsonEncode(bcJson);

    final bundle = ReverseSpecBundleLoader.loadFromInMemoryFiles(files);
    final plan = ReverseSpecProjectImporter.buildDefaultPlan(
      bundle,
      selectedBoundedContextIds: const {'bc-ordering'},
    );
    final result = ReverseSpecProjectImporter.buildProject(
      bundle: bundle,
      plan: plan,
      options: const ReverseSpecImportOptions(),
    );

    final objs = result.project.businessObjects;
    expect(
      objs.firstWhere((o) => o.name == 'Vente / Commande (Sale)').technicalName,
      'Sale',
    );
    expect(
      objs
          .firstWhere(
            (o) => o.name == 'Commande à fabriquer (Sale / ManufacturingOrder)',
          )
          .technicalName,
      'ManufacturingOrder',
    );
    expect(
      objs
          .firstWhere((o) => o.name == 'Client (personne physique)')
          .technicalName,
      'ClientPersonnePhysique',
    );
    final saleTerm = result.project.lexicon.terms.firstWhere(
      (t) => t.term == 'Vente / Commande (Sale)',
    );
    expect(saleTerm.codeTerm, 'Sale');
  });

  test('assigns continuous global RG codes across features and reuses a single code for shared macroBusinessRules', () {
    final files = <String, String>{
      'index.json': jsonEncode(<String, Object?>{
        'format': 'super_spec_forge.reverse_engineering.index',
        'schemaVersion': 2,
        'audit': <String, Object?>{
          'repository': 'multi-feat-rg-repo',
          'status': 'complete',
          'summary': 'Audit multi-features avec RG macro.',
        },
        'manifest': <String, Object?>{
          'indexFile': 'index.json',
          'boundedContextFiles': <Object?>[
            <String, Object?>{
              'boundedContextId': 'bc-sales',
              'slug': 'sales',
              'name': 'Ventes',
              'path': 'bounded-contexts/sales.json',
              'status': 'complete',
            },
          ],
        },
        'boundedContexts': <Object?>[
          <String, Object?>{
            'id': 'bc-sales',
            'slug': 'sales',
            'name': 'Ventes',
          },
        ],
        'initiatives': <Object?>[
          <String, Object?>{'id': 'init-sales', 'name': 'Ventes'},
        ],
        'macroBusinessRules': <Object?>[
          <String, Object?>{
            'id': 'rg-macro-currency',
            'title': 'Devise ISO 4217 obligatoire',
            'level': 'macro',
            'category': 'validation',
            'boundedContextIds': <String>['bc-sales'],
            'description':
                'Toute opération monétaire doit porter un code devise ISO.',
            'assessment': 'observed',
          },
        ],
      }),
      'bounded-contexts/sales.json': jsonEncode(<String, Object?>{
        'format': 'super_spec_forge.reverse_engineering.context',
        'schemaVersion': 2,
        'audit': <String, Object?>{
          'boundedContextId': 'bc-sales',
          'slug': 'sales',
        },
        'features': <Object?>[
          <String, Object?>{
            'id': 'feat-orders',
            'initiativeId': 'init-sales',
            'name': 'Créer commande',
          },
          <String, Object?>{
            'id': 'feat-invoices',
            'initiativeId': 'init-sales',
            'name': 'Émettre facture',
          },
        ],
        'businessObjects': <Object?>[
          <String, Object?>{
            'id': 'obj-order',
            'name': 'Commande (Order)',
            'featureIds': <String>['feat-orders'],
          },
          <String, Object?>{
            'id': 'obj-invoice',
            'name': 'Facture (Invoice)',
            'featureIds': <String>['feat-invoices'],
          },
        ],
        'businessRules': <Object?>[
          <String, Object?>{
            'id': 'rg-order-non-empty',
            'title': 'Commande non vide',
            'featureIds': <String>['feat-orders'],
            'parentRuleId': 'rg-macro-currency',
            'assessment': 'observed',
          },
          <String, Object?>{
            'id': 'rg-invoice-locked',
            'title': 'Facture verrouillée après émission',
            'featureIds': <String>['feat-invoices'],
            'parentRuleId': 'rg-macro-currency',
            'assessment': 'observed',
          },
        ],
      }),
    };

    final bundle = ReverseSpecBundleLoader.loadFromInMemoryFiles(files);
    final plan = ReverseSpecProjectImporter.buildDefaultPlan(
      bundle,
      selectedBoundedContextIds: const {'bc-sales'},
    );
    final result = ReverseSpecProjectImporter.buildProject(
      bundle: bundle,
      plan: plan,
      options: const ReverseSpecImportOptions(),
    );

    final features = result.project.allFeatures;
    final featOrders = features.firstWhere((f) => f.name == 'Créer commande');
    final featInvoices = features.firstWhere(
      (f) => f.name == 'Émettre facture',
    );

    final orderRule = featOrders.businessRules.firstWhere(
      (r) => r.title == 'Commande non vide',
    );
    final invoiceRule = featInvoices.businessRules.firstWhere(
      (r) => r.title == 'Facture verrouillée après émission',
    );
    final macroInOrders = featOrders.businessRules.firstWhere(
      (r) => r.title == 'Devise ISO 4217 obligatoire',
    );
    final macroInInvoices = featInvoices.businessRules.firstWhere(
      (r) => r.title == 'Devise ISO 4217 obligatoire',
    );

    // Aucune collision entre les règles propres des deux features.
    expect(orderRule.code, isNot(equals(invoiceRule.code)));
    // La règle macro partagée porte exactement le même code RG-xxx dans les deux features.
    expect(macroInOrders.code, equals(macroInInvoices.code));
    expect(orderRule.parentRuleCode, equals(macroInOrders.code));
    expect(invoiceRule.parentRuleCode, equals(macroInInvoices.code));
  });

  test('preserves original RG codes with collision fallback and respects macro rule featureIds union across multiple contexts', () {
    final files = <String, String>{
      'index.json': jsonEncode(<String, Object?>{
        'format': 'super_spec_forge.reverse_engineering.index',
        'schemaVersion': 2,
        'audit': <String, Object?>{
          'repository': 'multi-bc-macro-repo',
          'status': 'complete',
          'summary': 'Audit multi-BC avec RG-M-001 et codes RG par contexte.',
        },
        'manifest': <String, Object?>{
          'indexFile': 'index.json',
          'boundedContextFiles': <Object?>[
            <String, Object?>{
              'boundedContextId': 'bc-rcu',
              'slug': 'rcu',
              'name': 'RCU',
              'path': 'bounded-contexts/rcu.json',
              'status': 'complete',
            },
            <String, Object?>{
              'boundedContextId': 'bc-billing',
              'slug': 'billing',
              'name': 'Facturation',
              'path': 'bounded-contexts/billing.json',
              'status': 'complete',
            },
          ],
        },
        'boundedContexts': <Object?>[
          <String, Object?>{'id': 'bc-rcu', 'slug': 'rcu', 'name': 'RCU'},
          <String, Object?>{
            'id': 'bc-billing',
            'slug': 'billing',
            'name': 'Facturation',
          },
        ],
        'initiatives': <Object?>[
          <String, Object?>{'id': 'init-core', 'name': 'Socle métier'},
        ],
        'macroBusinessRules': <Object?>[
          <String, Object?>{
            'id': 'rg-m-tenant',
            'code': 'RG-M-001',
            'title': 'Isolation multi-tenant stricte sur les écritures',
            'level': 'macro',
            'category': 'permission',
            'boundedContextIds': <String>['bc-rcu', 'bc-billing'],
            'description':
                'Applicable uniquement aux features listées dans featureIds.',
            'assessment': 'observed',
          },
        ],
      }),
      'bounded-contexts/rcu.json': jsonEncode(<String, Object?>{
        'format': 'super_spec_forge.reverse_engineering.context',
        'schemaVersion': 2,
        'audit': <String, Object?>{
          'boundedContextId': 'bc-rcu',
          'slug': 'rcu',
          'status': 'complete',
        },
        'features': <Object?>[
          <String, Object?>{
            'id': 'feat-rcu-write',
            'initiativeId': 'init-core',
            'name': 'Édition profil client',
          },
          <String, Object?>{
            'id': 'feat-rcu-public-ref',
            'initiativeId': 'init-core',
            'name': 'Référentiel pays public',
          },
        ],
        'businessObjects': <Object?>[
          <String, Object?>{
            'id': 'obj-profile',
            'name': 'Profil client',
            'technicalNames': <String>['CustomerProfileData'],
          },
        ],
        'businessRules': <Object?>[
          <String, Object?>{
            'id': 'rg-m-tenant',
            'code': 'RG-M-001',
            'title': 'Isolation multi-tenant stricte sur les écritures',
            'level': 'macro',
            'category': 'permission',
            'targetObjectIds': <String>['obj-profile'],
            'featureIds': <String>['feat-rcu-write'],
            'assessment': 'observed',
          },
          <String, Object?>{
            'id': 'rg-rcu-1',
            'code': 'RG-RCU-001',
            'title': 'Unicité de l’email par organisation cliente',
            'level': 'micro',
            'parentRuleId': 'rg-m-tenant',
            'targetObjectIds': <String>['obj-profile'],
            'featureIds': <String>['feat-rcu-write'],
            'assessment': 'observed',
          },
          <String, Object?>{
            'id': 'rg-rcu-dup',
            'code': 'RG-DUP-01',
            'title': 'Format code ISO pays sur deux lettres',
            'level': 'micro',
            'targetObjectIds': <String>['obj-profile'],
            'featureIds': <String>['feat-rcu-public-ref'],
            'assessment': 'observed',
          },
        ],
      }),
      'bounded-contexts/billing.json': jsonEncode(<String, Object?>{
        'format': 'super_spec_forge.reverse_engineering.context',
        'schemaVersion': 2,
        'audit': <String, Object?>{
          'boundedContextId': 'bc-billing',
          'slug': 'billing',
          'status': 'complete',
        },
        'features': <Object?>[
          <String, Object?>{
            'id': 'feat-bill-issue',
            'initiativeId': 'init-core',
            'name': 'Émission de facture',
          },
          <String, Object?>{
            'id': 'feat-bill-vat',
            'initiativeId': 'init-core',
            'name': 'Barème TVA public',
          },
        ],
        'businessObjects': <Object?>[
          <String, Object?>{
            'id': 'obj-invoice',
            'name': 'Facture',
            'technicalNames': <String>['Invoice'],
          },
        ],
        'businessRules': <Object?>[
          <String, Object?>{
            'id': 'rg-m-tenant',
            'code': 'RG-M-001',
            'title': 'Isolation multi-tenant stricte sur les écritures',
            'level': 'macro',
            'category': 'permission',
            'targetObjectIds': <String>['obj-invoice'],
            'featureIds': <String>['feat-bill-issue'],
            'assessment': 'observed',
          },
          <String, Object?>{
            'id': 'rg-bill-1',
            'code': 'RG-BILL-001',
            'title': 'Numérotation séquentielle sans trou des factures',
            'level': 'micro',
            'parentRuleId': 'rg-m-tenant',
            'targetObjectIds': <String>['obj-invoice'],
            'featureIds': <String>['feat-bill-issue'],
            'assessment': 'observed',
          },
          <String, Object?>{
            // Collision volontaire de code avec rg-rcu-dup pour vérifier le fallback sûr
            'id': 'rg-bill-dup',
            'code': 'RG-DUP-01',
            'title': 'Taux de TVA positif ou nul obligatoire',
            'level': 'micro',
            'targetObjectIds': <String>['obj-invoice'],
            'featureIds': <String>['feat-bill-vat'],
            'assessment': 'observed',
          },
        ],
      }),
    };

    final bundle = ReverseSpecBundleLoader.loadFromInMemoryFiles(files);
    final plan = ReverseSpecProjectImporter.buildDefaultPlan(
      bundle,
      selectedBoundedContextIds: const {'bc-rcu', 'bc-billing'},
    );

    // Vérifier aussi que previewCountsForFeature respecte les featureIds des macros
    final featPlans = plan.initiatives.expand((i) => i.features).toList();
    final rcuWritePlan = featPlans.firstWhere(
      (f) => f.name == 'Édition profil client',
    );
    final rcuPublicPlan = featPlans.firstWhere(
      (f) => f.name == 'Référentiel pays public',
    );
    final billIssuePlan = featPlans.firstWhere(
      (f) => f.name == 'Émission de facture',
    );
    final billVatPlan = featPlans.firstWhere(
      (f) => f.name == 'Barème TVA public',
    );
    expect(
      ReverseSpecProjectImporter.previewCountsForFeature(
        bundle,
        rcuWritePlan,
      ).rules,
      2,
    );
    expect(
      ReverseSpecProjectImporter.previewCountsForFeature(
        bundle,
        rcuPublicPlan,
      ).rules,
      1,
    );
    expect(
      ReverseSpecProjectImporter.previewCountsForFeature(
        bundle,
        billIssuePlan,
      ).rules,
      2,
    );
    expect(
      ReverseSpecProjectImporter.previewCountsForFeature(
        bundle,
        billVatPlan,
      ).rules,
      1,
    );

    final result = ReverseSpecProjectImporter.buildProject(
      bundle: bundle,
      plan: plan,
      options: const ReverseSpecImportOptions(),
    );

    final features = result.project.allFeatures;
    final rcuWrite = features.firstWhere(
      (f) => f.name == 'Édition profil client',
    );
    final rcuPublic = features.firstWhere(
      (f) => f.name == 'Référentiel pays public',
    );
    final billIssue = features.firstWhere(
      (f) => f.name == 'Émission de facture',
    );
    final billVat = features.firstWhere((f) => f.name == 'Barème TVA public');

    // 1. RG-M-001 n'est rattachée qu'aux 2 features explicitement listées (jamais aux 2 autres).
    expect(rcuWrite.businessRules.map((r) => r.code).toSet(), {
      'RG-M-001',
      'RG-RCU-001',
    });
    expect(billIssue.businessRules.map((r) => r.code).toSet(), {
      'RG-M-001',
      'RG-BILL-001',
    });
    expect(rcuPublic.businessRules.any((r) => r.code == 'RG-M-001'), isFalse);
    expect(billVat.businessRules.any((r) => r.code == 'RG-M-001'), isFalse);

    // 2. Codes d'origine conservés et parentRuleCode cohérent.
    final rcuMicro = rcuWrite.businessRules.firstWhere(
      (r) => r.code == 'RG-RCU-001',
    );
    final billMicro = billIssue.businessRules.firstWhere(
      (r) => r.code == 'RG-BILL-001',
    );
    expect(rcuMicro.parentRuleCode, 'RG-M-001');
    expect(billMicro.parentRuleCode, 'RG-M-001');

    // 3. Collision de code entre 2 règles distinctes résolue par repli unique.
    final firstDupCode = rcuPublic.businessRules.single.code;
    final secondDupCode = billVat.businessRules.single.code;
    expect(firstDupCode, 'RG-DUP-01');
    expect(secondDupCode, isNot('RG-DUP-01'));
    expect(secondDupCode, startsWith('RG-'));
  });

  testWidgets('modale : les contextes se choisissent en cartes, puis le bilan '
      'compte ce qui sera importé', (tester) async {
    tester.view
      ..physicalSize = const Size(1280, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Finder key(String value) =>
        find.byKey(ValueKey('reverse-engineering-$value'));
    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    final bundle = ReverseSpecBundleLoader.loadFromInMemoryFiles(
      _sampleMultiFileAudit(),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  showReverseEngineeringDialog(context, initialBundle: bundle),
              child: const Text('ouvrir'),
            ),
          ),
        ),
      ),
    );
    await tap(find.text('ouvrir'));
    await tap(key('step-tile-importSelection'));
    expect(find.text('Que reprenez-vous ?'), findsOneWidget);
    await tap(key('bc-tile-bc-billing'));
    await tap(key('next-to-mapping'));
    final summary = key('import-summary');
    expect(
      find.descendant(of: summary, matching: find.textContaining('feature')),
      findsOneWidget,
    );
    await tester.ensureVisible(summary);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
