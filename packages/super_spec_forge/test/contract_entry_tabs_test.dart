import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

class _MemorySpecProjectStore extends SpecProjectStore {
  _MemorySpecProjectStore() : super(Directory('memory_contract_tabs_store'));

  @override
  Future<void> saveProject(SpecForgeProject project) async {}

  @override
  Future<SpecForgeProject?> loadProject(String projectId) async => null;

  @override
  Future<void> deleteProject(String projectId) async {}

  @override
  Future<List<SpecProjectSummary>> listProjects() async => const [];

  @override
  Future<String?> getLastActiveProjectId() async => null;

  @override
  Future<void> setLastActiveProjectId(String? projectId) async {}
}

class _MemoryDomainCatalogStore extends DomainCatalogStore {
  _MemoryDomainCatalogStore(this._catalog)
    : super(Directory('memory_contract_tabs_store'));

  DomainCatalog _catalog;

  @override
  Future<DomainCatalog> load() async => _catalog;

  @override
  Future<void> save(DomainCatalog catalog) async {
    catalog.validate();
    _catalog = catalog;
  }
}

class _MemoryCompanyGlossaryStore extends CompanyGlossaryStore {
  _MemoryCompanyGlossaryStore()
    : super(Directory('memory_contract_tabs_store'));

  @override
  Future<CompanyGlossary> loadGlossary() async => CompanyGlossary.empty;

  @override
  Future<void> saveGlossary(CompanyGlossary glossary) async {}

  @override
  Future<List<SpecChatMessage>> loadChatMessages() async => const [];

  @override
  Future<void> saveChatMessages(List<SpecChatMessage> messages) async {}
}

class _MemoryModelDictionaryStore extends ModelDictionaryStore {
  _MemoryModelDictionaryStore()
    : super(Directory('memory_contract_tabs_store'));

  @override
  Future<BusinessObjectModelPreferences> load() async =>
      BusinessObjectModelPreferences.defaults;

  @override
  Future<void> save(BusinessObjectModelPreferences preferences) async {}
}

class _MemoryEnterpriseRateCardStore extends EnterpriseRateCardStore {
  _MemoryEnterpriseRateCardStore()
    : super(Directory('memory_contract_tabs_store'));

  @override
  Future<EnterpriseRateCard> load() async => EnterpriseRateCard.defaults;

  @override
  Future<void> save(EnterpriseRateCard card) async {}
}

class _MemoryAdrCatalogStore extends AdrCatalogStore {
  _MemoryAdrCatalogStore() : super(Directory('memory_contract_tabs_store'));

  @override
  Future<AdrCatalog> loadCatalog() async => AdrCatalog.empty;

  @override
  Future<void> saveCatalog(AdrCatalog catalog) async {}

  @override
  Future<List<SpecChatMessage>> loadChatMessages() async => const [];

  @override
  Future<void> saveChatMessages(List<SpecChatMessage> messages) async {}
}

class _MemoryRunCatalogStore extends RunCatalogStore {
  _MemoryRunCatalogStore() : super(Directory('memory_contract_tabs_store'));

  @override
  Future<RunCatalog> loadCatalog() async => RunCatalog.empty;

  @override
  Future<void> saveCatalog(RunCatalog catalog) async {}

  @override
  Future<List<SpecChatMessage>> loadChatMessages() async => const [];

  @override
  Future<void> saveChatMessages(List<SpecChatMessage> messages) async {}
}

class _NoopSpecAiService implements SpecAiService {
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
  }) => const Stream<GeminiStreamEvent>.empty();
}

void main() {
  group('SpecSchemaDslBridge.applySingleObjectYamlSource', () {
    test('résout les références vers d’autres entrées du domaine et refuse un renommage de la racine', () {
      final current = BusinessObjectSpec(
        id: 'entry_cmd',
        name: 'Commande',
        technicalName: 'Commande',
        description: 'Commande client',
        attributes: [
          BusinessAttribute(
            id: 'attr_id',
            name: 'id',
            type: BusinessAttributeType.uuid,
            required: true,
            unique: true,
            description: 'Clé primaire conservée',
          ),
        ],
      );

      final updated = SpecSchemaDslBridge.applySingleObjectYamlSource(
        '''
Commande:
  id: uuid!
  client: Client!
  montantTotal: number!
''',
        current: current,
        referenceTargets: const {'entry_client': 'Client'},
      );

      expect(updated.id, 'entry_cmd');
      expect(updated.description, 'Commande client');
      expect(updated.attributes, hasLength(3));
      // Métadonnées existantes de id conservées
      expect(updated.attributes.first.id, 'attr_id');
      expect(updated.attributes.first.unique, isTrue);
      expect(updated.attributes.first.description, 'Clé primaire conservée');
      // Référence intra-domaine résolue vers entry_client
      final clientAttr = updated.attributes[1];
      expect(clientAttr.type, BusinessAttributeType.reference);
      expect(clientAttr.referenceObjectId, 'entry_client');
      expect(clientAttr.required, isTrue);

      // Refuse le renommage de la clé racine
      expect(
        () => SpecSchemaDslBridge.applySingleObjectYamlSource(
          'AutreNom:\n  id: uuid!\n',
          current: current,
          referenceTargets: const {},
        ),
        throwsFormatException,
      );

      // Refuse un type inconnu hors domaine
      expect(
        () => SpecSchemaDslBridge.applySingleObjectYamlSource(
          'Commande:\n  inconnu: TypeInexistant!\n',
          current: current,
          referenceTargets: const {},
        ),
        throwsFormatException,
      );
    });
  });

  testWidgets(
    'Design › Fiche modèle : onglets Objet, Repository (JSON Schema & Seed) et DSL (édition + application YAML)',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 920));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      var contracts = DomainContracts.parse(
        'models:\n  CommandeClient: model\n  Client: model\ncomponents:\n',
      );
      final cmdEntry = SpecDesignPromoter.findExistingEntry(
        contracts,
        'CommandeClient',
      )!;
      final clientEntry = SpecDesignPromoter.findExistingEntry(
        contracts,
        'Client',
      )!;
      contracts = contracts.withModel(
        cmdEntry.id,
        object: BusinessObjectSpec(
          id: cmdEntry.id,
          name: 'Commande client',
          technicalName: 'CommandeClient',
          description: 'Engagement client',
          attributes: [
            BusinessAttribute(
              id: 'attr_cmd_id',
              name: 'id',
              type: BusinessAttributeType.uuid,
              required: true,
              unique: true,
            ),
            BusinessAttribute(
              id: 'attr_cmd_montant',
              name: 'montantHt',
              type: BusinessAttributeType.number,
              required: true,
            ),
          ],
        ),
      );

      final catalogStore = _MemoryDomainCatalogStore(
        DomainCatalog(
          domains: [
            FunctionalDomain(
              id: 'dom_sales',
              domainCode: 'sales',
              name: 'Ventes',
              contracts: contracts,
            ),
          ],
        ),
      );
      final controller = SpecForgeController(
        store: _MemorySpecProjectStore(),
        domainCatalogStore: catalogStore,
        glossaryStore: _MemoryCompanyGlossaryStore(),
        modelDictionaryStore: _MemoryModelDictionaryStore(),
        enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
        adrCatalogStore: _MemoryAdrCatalogStore(),
        runCatalogStore: _MemoryRunCatalogStore(),
        aiService: _NoopSpecAiService(),
      );
      addTearDown(controller.dispose);
      await controller.initialize(restoreLastProject: false);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ModelsContractsView(
              controller: controller,
              onBack: () {},
              onManageDomains: () {},
              schemaViewerSurfaceBuilder: (context, file, _) => Text(
                'HTML:${file.path}',
                key: const ValueKey('fake-html-surface'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Ouvre la fiche de CommandeClient
      await tester.tap(
        find.byKey(const ValueKey('open-models.CommandeClient')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('contract-model-object-tab')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('contract-model-rg-tab')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('contract-model-repository-tab')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('contract-model-dsl-tab')),
        findsOneWidget,
      );

      // Vérifie que l'onglet « RG » est bien placé entre « Objet » et « Repository ».
      final objectLeft = tester
          .getTopLeft(find.byKey(const ValueKey('contract-model-object-tab')))
          .dx;
      final rgLeft = tester
          .getTopLeft(find.byKey(const ValueKey('contract-model-rg-tab')))
          .dx;
      final repoLeft = tester
          .getTopLeft(
            find.byKey(const ValueKey('contract-model-repository-tab')),
          )
          .dx;
      final dslLeft = tester
          .getTopLeft(find.byKey(const ValueKey('contract-model-dsl-tab')))
          .dx;
      expect(objectLeft, lessThan(rgLeft));
      expect(rgLeft, lessThan(repoLeft));
      expect(repoLeft, lessThan(dslLeft));

      // Onglet 2 : RG (création, édition, filtre, synchro Couche Domain, suppression)
      await tester.tap(find.byKey(const ValueKey('contract-model-rg-tab')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('contract-model-rg-pane')),
        findsOneWidget,
      );

      // Onglet 3 : Repository (SpecJsonSchemaViewerView uniquement pour CommandeClient)
      await tester.tap(
        find.byKey(const ValueKey('contract-model-repository-tab')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('contract-model-schema-viewer')),
        findsOneWidget,
      );
      expect(find.textContaining('commande_client'), findsWidgets);

      // Onglet 3 : DSL (CodeEditor YAML Light + Appliquer le YAML)
      await tester.tap(find.byKey(const ValueKey('contract-model-dsl-tab')));
      await tester.pumpAndSettle();

      final yamlEditorFinder = find.byKey(
        const ValueKey('contract-model-yaml-editor'),
      );
      expect(yamlEditorFinder, findsOneWidget);

      final editorState = tester.state<CodeEditorState>(yamlEditorFinder);
      expect(editorState.controller.fullText, contains('CommandeClient:'));
      expect(editorState.controller.fullText, contains('montantHt: number!'));

      // Modifie le YAML en ajoutant une référence vers Client et un champ devise
      editorState.controller.fullText = '''
CommandeClient:
  id: uuid!
  montantHt: number!
  client: Client!
  devise: string = EUR
''';
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('contract-model-apply-yaml')));
      await tester.pumpAndSettle();

      final savedDoc = controller.domainCatalog.domains.single.contracts!;
      final savedObj = savedDoc.objectFor(savedDoc.entryById(cmdEntry.id)!);
      expect(savedObj.attributes.map((a) => a.name), [
        'id',
        'montantHt',
        'client',
        'devise',
      ]);
      final savedClientAttr = savedObj.attributes.firstWhere(
        (a) => a.name == 'client',
      );
      expect(savedClientAttr.type, BusinessAttributeType.reference);
      expect(savedClientAttr.referenceObjectId, clientEntry.id);

      // Retour à l'onglet Objet : le nouvel attribut apparaît dans l'arbre
      await tester.tap(find.byKey(const ValueKey('contract-model-object-tab')));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('contract-model-tree-pane')),
          matching: find.text('devise'),
        ),
        findsOneWidget,
      );
    },
  );

  group('Design › Onglet RG du modèle', () {
    test('DomainContracts sérialise et conserve les businessRules après patch', () {
      var doc = DomainContracts.parse(
        'models:\n  CommandeClient: model\ncomponents:\n',
      );
      final cmd = SpecDesignPromoter.findExistingEntry(doc, 'CommandeClient')!;
      final rule = BusinessRuleSpec(
        id: 'rg_1',
        code: 'RG-001',
        title: 'Montant positif',
        category: BusinessRuleCategory.validation,
        priority: BusinessRulePriority.critical,
        targetObjectIds: [cmd.id],
        targetAttributes: const ['montantHt'],
        condition: 'montantHt <= 0',
        effect: 'Rejeter la commande',
      );

      doc = doc.withBusinessRules(cmd.id, [rule]);
      final restored = DomainContracts.fromJson(doc.toJson());
      final restoredCmd = SpecDesignPromoter.findExistingEntry(
        restored,
        'CommandeClient',
      )!;
      expect(restored.businessRulesFor(restoredCmd), [rule]);

      final patched = restored.patch(
        'models:\n  CommandeClient: model\n  Client: model\ncomponents:\n',
      );
      expect(patched.businessRulesFor(restoredCmd), [rule]);
    });

    test('DomainModelAiAgent.applyBusinessRulesPatch crée, modifie et supprime des RG', () {
      final created = DomainModelAiAgent.applyBusinessRulesPatch(
        const <BusinessRuleSpec>[],
        const <String, Object?>{
          'businessRules': [
            {
              'code': 'RG-001',
              'title': 'Montant strictement positif',
              'category': 'validation',
              'priority': 'critical',
              'targetAttributes': ['montantHt'],
              'condition': 'montantHt <= 0',
              'effect': 'Refuser la validation',
            },
          ],
        },
        objectId: 'entry_cmd',
      );
      expect(created.rules, hasLength(1));
      expect(created.rules.single.code, 'RG-001');
      expect(created.summary, contains('+1 RG'));

      final updated = DomainModelAiAgent.applyBusinessRulesPatch(
        created.rules,
        const <String, Object?>{
          'businessRules': [
            {
              'code': 'RG-001',
              'title': 'Montant positif ou nul',
              'condition': 'montantHt < 0',
            },
          ],
        },
        objectId: 'entry_cmd',
      );
      expect(updated.rules.single.title, 'Montant positif ou nul');
      expect(updated.summary, contains('mise(s) à jour'));

      final removed = DomainModelAiAgent.applyBusinessRulesPatch(
        updated.rules,
        const <String, Object?>{
          'removeBusinessRules': ['RG-001'],
        },
        objectId: 'entry_cmd',
      );
      expect(removed.rules, isEmpty);
      expect(removed.summary, contains('-1 RG'));
    });

    testWidgets(
      'création, filtrage, synchro Couche Domain, synchro Spec et suppression dans l’onglet RG',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1440, 920));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        var contracts = DomainContracts.parse(
          'models:\n  CommandeClient: model\ncomponents:\n',
        );
        final cmdEntry = SpecDesignPromoter.findExistingEntry(
          contracts,
          'CommandeClient',
        )!;
        contracts = contracts.withModel(
          cmdEntry.id,
          object: BusinessObjectSpec(
            id: cmdEntry.id,
            name: 'Commande client',
            technicalName: 'CommandeClient',
            attributes: [
              BusinessAttribute(
                id: 'attr_cmd_id',
                name: 'id',
                type: BusinessAttributeType.uuid,
                required: true,
              ),
              BusinessAttribute(
                id: 'attr_cmd_montant',
                name: 'montantHt',
                type: BusinessAttributeType.number,
                required: true,
              ),
            ],
          ),
        );

        final catalogStore = _MemoryDomainCatalogStore(
          DomainCatalog(
            domains: [
              FunctionalDomain(
                id: 'dom_sales',
                domainCode: 'sales',
                name: 'Ventes',
                contracts: contracts,
              ),
            ],
          ),
        );
        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          domainCatalogStore: catalogStore,
          glossaryStore: _MemoryCompanyGlossaryStore(),
          modelDictionaryStore: _MemoryModelDictionaryStore(),
          enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
          adrCatalogStore: _MemoryAdrCatalogStore(),
          runCatalogStore: _MemoryRunCatalogStore(),
          aiService: _NoopSpecAiService(),
        );
        addTearDown(controller.dispose);
        await controller.initialize(restoreLastProject: false);

        // Ajoute un projet Spec actif contenant une règle liée par technicalName.
        await controller.createProjectFromIdea(
          idea: 'Gestion des commandes clients',
          name: 'Projet Ventes',
        );
        final activeProj = controller.project!;
        await controller.updateProject(
          activeProj.copyWith(
            businessObjects: [
              BusinessObjectSpec(
                id: 'spec_cmd',
                name: 'Commande client',
                technicalName: 'CommandeClient',
              ),
            ],
            businessRules: [
              BusinessRuleSpec(
                id: 'spec_rg_1',
                code: 'RG-010',
                title: 'Plafond commande',
                category: BusinessRuleCategory.validation,
                targetObjectIds: const ['spec_cmd'],
                condition: 'montantHt > 10000',
                effect: 'Exiger validation manager',
              ),
            ],
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ModelsContractsView(
                controller: controller,
                onBack: () {},
                onManageDomains: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('open-models.CommandeClient')),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('contract-model-rg-tab')));
        await tester.pumpAndSettle();

        // Bannière Spec visible : importe RG-010 depuis la Spec.
        expect(
          find.byKey(const ValueKey('contract-model-rg-spec-banner')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('contract-model-rg-sync-spec-btn')),
        );
        await tester.pumpAndSettle();

        expect(find.text('Plafond commande'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('contract-model-rg-spec-banner')),
          findsNothing,
        );

        // Création manuelle d'une nouvelle RG dans l'onglet RG.
        await tester.tap(
          find.byKey(const ValueKey('contract-model-rg-add-btn')),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const ValueKey('contract-model-rg-title-field')),
          'Montant HT positif',
        );
        await tester.enterText(
          find.byKey(const ValueKey('contract-model-rg-condition-field')),
          'montantHt <= 0',
        );
        await tester.enterText(
          find.byKey(const ValueKey('contract-model-rg-effect-field')),
          'Rejeter la commande',
        );
        await tester.tap(
          find.descendant(
            of: find.byKey(const ValueKey('contract-model-rg-edit-dialog')),
            matching: find.text('montantHt'),
          ),
        );
        await tester.tap(
          find.byKey(const ValueKey('contract-model-rg-save-btn')),
        );
        await tester.pumpAndSettle();

        final docAfterCreate =
            controller.domainCatalog.domains.single.contracts!;
        final entryAfterCreate = docAfterCreate.entryById(cmdEntry.id)!;
        final rulesAfterCreate = docAfterCreate.businessRulesFor(
          entryAfterCreate,
        );
        expect(rulesAfterCreate, hasLength(2));
        expect(
          rulesAfterCreate.any(
            (r) =>
                r.title == 'Montant HT positif' &&
                r.targetAttributes.contains('montantHt'),
          ),
          isTrue,
        );

        // Synchronisation vers la Couche Domain (invariants).
        await tester.tap(
          find.byKey(const ValueKey('contract-model-rg-sync-domain-btn')),
        );
        await tester.pumpAndSettle();

        final docAfterSync =
            controller.domainCatalog.domains.single.contracts!;
        final layer = docAfterSync.domainLayerFor(entryAfterCreate);
        expect(
          layer.invariants.map((i) => i.title),
          containsAll(['Plafond commande', 'Montant HT positif']),
        );

        // Filtrage par texte.
        await tester.enterText(
          find.byKey(const ValueKey('contract-model-rg-filter-field')),
          'Plafond',
        );
        await tester.pumpAndSettle();
        expect(find.text('Plafond commande'), findsOneWidget);
        expect(find.text('Montant HT positif'), findsNothing);

        await tester.tap(
          find.byKey(const ValueKey('contract-model-rg-filter-clear')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Montant HT positif'), findsOneWidget);

        // Suppression de la règle RG-010.
        await tester.tap(
          find.byKey(const ValueKey('contract-model-rg-delete-spec_rg_1')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Plafond commande'), findsNothing);
      },
    );
  });
}
