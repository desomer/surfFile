import 'dart:convert';
import 'dart:io';

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/main.dart';
import 'package:super_spec_forge/super_spec_forge.dart';
import 'package:super_spec_forge/widgets/design/domain_contracts_editor.dart';

import 'classic_menu.dart';

class _MemorySpecProjectStore extends SpecProjectStore {
  _MemorySpecProjectStore([this._project])
    : super(Directory('memory_domain_layer_store'));

  SpecForgeProject? _project;

  @override
  Future<void> saveProject(SpecForgeProject project) async {
    _project = project;
  }

  @override
  Future<SpecForgeProject?> loadProject(String projectId) async =>
      _project?.id == projectId ? _project : null;

  @override
  Future<void> deleteProject(String projectId) async {
    if (_project?.id == projectId) _project = null;
  }

  @override
  Future<List<SpecProjectSummary>> listProjects() async => const [];

  @override
  Future<String?> getLastActiveProjectId() async => _project?.id;

  @override
  Future<void> setLastActiveProjectId(String? projectId) async {}
}

class _MemoryEnterpriseRateCardStore extends EnterpriseRateCardStore {
  _MemoryEnterpriseRateCardStore()
    : super(Directory('memory_domain_layer_store'));

  @override
  Future<EnterpriseRateCard> load() async => EnterpriseRateCard.defaults;

  @override
  Future<void> save(EnterpriseRateCard card) async {}
}

class _MemoryAdrCatalogStore extends AdrCatalogStore {
  _MemoryAdrCatalogStore() : super(Directory('memory_domain_layer_store'));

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
  _MemoryRunCatalogStore() : super(Directory('memory_domain_layer_store'));

  @override
  Future<RunCatalog> loadCatalog() async => RunCatalog.empty;

  @override
  Future<void> saveCatalog(RunCatalog catalog) async {}

  @override
  Future<List<SpecChatMessage>> loadChatMessages() async => const [];

  @override
  Future<void> saveChatMessages(List<SpecChatMessage> messages) async {}
}

class _MemoryDomainCatalogStore extends DomainCatalogStore {
  _MemoryDomainCatalogStore(this._catalog)
    : super(Directory('memory_domain_layer_store'));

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
  _MemoryCompanyGlossaryStore() : super(Directory('memory_domain_layer_store'));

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
  _MemoryModelDictionaryStore() : super(Directory('memory_domain_layer_store'));

  @override
  Future<BusinessObjectModelPreferences> load() async =>
      BusinessObjectModelPreferences.defaults;

  @override
  Future<void> save(BusinessObjectModelPreferences preferences) async {}
}

class _FakeDomainLayerAiService implements SpecAiService {
  String? lastPrompt;
  String? lastSystemInstruction;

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
    lastPrompt = prompt;
    lastSystemInstruction = systemInstructionOverride;
    final payload = jsonEncode({
      'message':
          'J’ai structuré les comportements et règles de la couche Domain avec titres en français et méthodes en anglais.',
      'askUser': null,
      'specPatch': {
        'invariant_behaviors': [
          {
            'code': 'INV-01',
            'title': 'Vérifier que le montant HT est positif ou nul',
            'description':
                'Contrôle l’intégrité financière des montants de la commande.',
            'rules': [
              'Le montant montantHt doit être supérieur ou égal à 0.',
            ],
            'associatedMethods': [
              'validatePositiveAmountHt(montantHt)',
              'validateAmountPrecision(montantHt)',
            ],
            'relatedAttributes': ['montantHt'],
            'violationError': 'NegativeAmountError',
          },
        ],
        'state_changing_behaviors': [
          {
            'title': 'Confirmer la commande brouillon',
            'name': 'confirmOrder',
            'methodSignature': 'confirmOrder(): void',
            'stateChangeRule': 'BROUILLON -> CONFIRMEE si montantHt > 0',
            'preconditions': ['statut == BROUILLON'],
            'mutations': ['statut = CONFIRMEE'],
            'toState': 'CONFIRMEE',
            'emittedEvents': ['OrderConfirmed'],
            'relatedAttributes': ['montantHt'],
          },
        ],
        'query_behaviors': [
          {
            'title': 'Indiquer si la commande est annulable',
            'name': 'canBeCancelled',
            'methodSignature': 'canBeCancelled(): bool',
            'returnType': 'bool',
            'formula': 'statut == BROUILLON',
          },
        ],
        'policy_service_behaviors': [
          {
            'title': 'Appliquer la politique de remise volume',
            'name': 'applyVolumeDiscountPolicy',
            'methodSignature':
                'applyVolumeDiscountPolicy(order: CommandeClient): number',
            'relatedAttributes': ['montantHt'],
          },
        ],
        'factory_behaviors': [
          {
            'title': 'Créer une commande brouillon valide',
            'name': 'createDraftOrder',
            'methodSignature':
                'createDraftOrder(montantHt: number): CommandeClient',
            'initialState': 'BROUILLON',
            'relatedAttributes': ['montantHt'],
          },
        ],
        'domain_event_behaviors': [
          {
            'title': 'Publier l’événement de confirmation de commande',
            'name': 'publishOrderConfirmed',
            'methodSignature':
                'publishOrderConfirmed(event: OrderConfirmedEvent): void',
            'trigger': 'confirmOrder',
            'payloadFields': ['montantHt: number'],
            'relatedAttributes': ['montantHt'],
          },
        ],
        'persistence_policy_behaviors': {
          'repositoryPortName': 'CommandeClientRepository',
          'concurrencyStrategy': 'optimisticVersion',
          'rules': ['Index de recherche sur montantHt'],
          'portMethods': [
            {
              'category': 'crud',
              'title': 'Rechercher une commande par montant',
              'name': 'findByMontantHt',
              'methodSignature':
                  'findByMontantHt(montantHt: number): List<CommandeClient>',
              'relatedAttributes': ['montantHt'],
            },
            {
              'category': 'searchIndexRule',
              'title': 'Index de recherche sur le montant HT',
              'name': '',
              'methodSignature': '',
              'rules': ['Index B-Tree sur montantHt'],
              'relatedAttributes': ['montantHt'],
            },
          ],
        },
      },
    });
    yield GeminiStreamEvent(
      deltaText: payload,
      accumulatedText: payload,
      isDone: true,
      usedContextCache: false,
    );
  }
}

void main() {
  testWidgets(
    'Design : bouton Couche Domain sur les objets du domaine, 7 onglets Archi Hexa, remplissage par chat IA et CRUD manuel',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1480, 940));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      var contracts = DomainContracts.parse(
        'models:\n  CommandeClient: model\ndto:\n  CommandeDto: xresponsedto\n',
      );
      final cmdEntry = SpecDesignPromoter.findExistingEntry(
        contracts,
        'CommandeClient',
      )!;
      contracts = contracts
          .withModel(
            cmdEntry.id,
            object: BusinessObjectSpec(
              id: cmdEntry.id,
              name: 'Commande client',
              technicalName: 'CommandeClient',
              attributes: [
                BusinessAttribute(
                  id: 'attr_montant',
                  name: 'montantHt',
                  type: BusinessAttributeType.number,
                  required: true,
                ),
              ],
            ),
          )
          .withBusinessRules(cmdEntry.id, [
            BusinessRuleSpec(
              id: 'rg_cmd_1',
              code: 'RG-001',
              title: 'Montant minimum de validation',
              category: BusinessRuleCategory.validation,
              priority: BusinessRulePriority.critical,
              targetObjectIds: [cmdEntry.id],
              targetAttributes: const ['montantHt'],
              trigger: 'Confirmation de commande',
              condition: 'montantHt <= 0',
              effect: 'Bloquer la confirmation',
            ),
          ]);

      final fakeAi = _FakeDomainLayerAiService();
      final controller = SpecForgeController(
        store: _MemorySpecProjectStore(),
        domainCatalogStore: _MemoryDomainCatalogStore(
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
        ),
        glossaryStore: _MemoryCompanyGlossaryStore(),
        modelDictionaryStore: _MemoryModelDictionaryStore(),
        enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
        adrCatalogStore: _MemoryAdrCatalogStore(),
        runCatalogStore: _MemoryRunCatalogStore(),
        aiService: fakeAi,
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
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Sur un DTO (xresponsedto), le bouton Couche Domain n'apparaît pas.
      await tester.tap(find.byKey(const ValueKey('open-dto.CommandeDto')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('contract-open-domain-layer-btn')),
        findsNothing,
      );

      // Retour à la liste puis ouverture de CommandeClient (type model)
      await tester.tap(find.byKey(const ValueKey('contracts-list-crumb')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('open-models.CommandeClient')),
      );
      await tester.pumpAndSettle();

      final openDomainBtn = find.byKey(
        const ValueKey('contract-open-domain-layer-btn'),
      );
      expect(openDomainBtn, findsOneWidget);

      // 2. Ouvre la nouvelle page Couche Domain (niveau 2)
      await tester.tap(openDomainBtn);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('contract-domain-layer-page')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('domain-layer-chat-pane')),
        findsOneWidget,
      );

      // Vérifie la présence exacte des 8 onglets de la couche Domain (RG en premier avant Invariants)
      for (final label in const [
        'RG',
        'Invariants',
        'State changing',
        'Query',
        'Policy Services',
        'Factory',
        'Domain events',
        'Persistence policy',
      ]) {
        expect(find.text(label), findsWidgets);
      }
      final rgTabLeft = tester
          .getTopLeft(
            find.byKey(const ValueKey('domain-layer-tab-businessRules')),
          )
          .dx;
      final invTabLeft = tester
          .getTopLeft(
            find.byKey(const ValueKey('domain-layer-tab-invariants')),
          )
          .dx;
      expect(rgTabLeft, lessThan(invTabLeft));

      // 2b. Ouvre l'onglet RG et vérifie que les règles de gestion promues y sont listées proprement
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('domain-layer-tab-businessRules')),
          matching: find.text('RG'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('domain-layer-rg-pane')), findsOneWidget);
      expect(find.text('RG-001'), findsOneWidget);
      expect(find.text('Montant minimum de validation'), findsOneWidget);
      expect(
        find.textContaining('Bloquer la confirmation', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('contract-model-rg-sync-domain-btn')),
        findsNothing,
      );

      // 3. Sélectionne l'onglet "State changing" et envoie un message au chat IA
      await tester.tap(
        find.byKey(const ValueKey('domain-layer-tab-stateChanging')),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('domain-layer-chat-input')),
        'Complète toute la couche Domain de cette commande',
      );
      await tester.tap(find.byKey(const ValueKey('domain-layer-chat-send')));
      await tester.pumpAndSettle();

      expect(fakeAi.lastSystemInstruction, contains('Architecture Hexagonale'));
      expect(fakeAi.lastPrompt, contains('State changing'));
      expect(fakeAi.lastPrompt, contains('montantHt'));

      // La commande générée par l'IA affiche le titre, Rules: et Associated internal methods:
      expect(find.text('Confirmer la commande brouillon'), findsOneWidget);
      expect(find.text('Rules:'), findsWidgets);
      expect(find.text('Associated internal methods:'), findsWidgets);
      expect(find.text('confirmOrder(): void'), findsOneWidget);
      expect(
        find.textContaining('BROUILLON -> CONFIRMEE'),
        findsOneWidget,
      );

      // 4. Navigue sur Invariants et vérifie les 4 blocs + ajout manuel multi-méthodes
      await tester.tap(
        find.byKey(const ValueKey('domain-layer-tab-invariants')),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Vérifier que le montant HT est positif ou nul'),
        findsOneWidget,
      );
      expect(
        find.text(
          'Contrôle l’intégrité financière des montants de la commande.',
        ),
        findsOneWidget,
      );
      expect(
        find.text('validatePositiveAmountHt(montantHt)'),
        findsOneWidget,
      );
      expect(
        find.text('validateAmountPrecision(montantHt)'),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey('domain-layer-add-invariants')),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('domain-layer-field-title')),
        'Plafonner le montant HT unitaire',
      );
      await tester.enterText(
        find.byKey(const ValueKey('domain-layer-field-description')),
        'Empêche toute saisie au-delà du plafond autorisé.',
      );
      await tester.enterText(
        find.byKey(const ValueKey('domain-layer-field-rules')),
        'Le montant montantHt ne doit pas dépasser 100000.',
      );
      await tester.enterText(
        find.byKey(const ValueKey('domain-layer-field-associatedMethods')),
        'validateMaxAmountHt(montantHt)',
      );
      await tester.tap(
        find.byKey(const ValueKey('domain-layer-form-save-btn')),
      );
      await tester.pumpAndSettle();

      expect(find.text('Plafonner le montant HT unitaire'), findsOneWidget);
      expect(
        find.text('Empêche toute saisie au-delà du plafond autorisé.'),
        findsOneWidget,
      );
      expect(find.text('validateMaxAmountHt(montantHt)'), findsOneWidget);

      // 5. Vérifie l'onglet Persistence policy (méthode EN + règle pure d'index sans méthode associée)
      final persistenceTab = find.byKey(
        const ValueKey('domain-layer-tab-persistencePolicy'),
      );
      await tester.ensureVisible(persistenceTab);
      await tester.pumpAndSettle();
      await tester.tap(persistenceTab);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Port sortant : CommandeClientRepository'),
        findsOneWidget,
      );
      expect(find.text('Rechercher une commande par montant'), findsOneWidget);
      expect(
        find.text('findByMontantHt(montantHt: number): List<CommandeClient>'),
        findsOneWidget,
      );
      expect(find.text('Index de recherche'), findsOneWidget);
      expect(find.text('Règle sans méthode associée'), findsOneWidget);

      // 6. Retour vers la fiche modèle via le fil d'Ariane (aucun bouton retour local dans la vue) :
      // le badge du bouton indique les éléments créés.
      expect(
        find.byKey(const ValueKey('domain-layer-back-to-model-btn')),
        findsNothing,
      );
      await tester.tap(
        find.byKey(const ValueKey('contracts-entry-crumb')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('contract-entry-page')), findsOneWidget);
      expect(find.text('Couche Domain (9)'), findsOneWidget);
    },
  );

  testWidgets(
    'AppBar centralise les retours entre écrans : Couche Domain -> Fiche -> Liste -> Menu Design',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1480, 940));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final contracts = DomainContracts.parse(
        'models:\n  CommandeClient: model\n',
      );
      final controller = SpecForgeController(
        store: _MemorySpecProjectStore(),
        domainCatalogStore: _MemoryDomainCatalogStore(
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
        ),
        glossaryStore: _MemoryCompanyGlossaryStore(),
        modelDictionaryStore: _MemoryModelDictionaryStore(),
        enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
        adrCatalogStore: _MemoryAdrCatalogStore(),
        runCatalogStore: _MemoryRunCatalogStore(),
        aiService: _FakeDomainLayerAiService(),
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        SuperSpecForgeApp(menuModeController: classicMenu(), controller: controller, restoreLastProject: false),
      );
      await tester.pumpAndSettle();

      final backBtn = find.byKey(const ValueKey('spec-forge-appbar-back-btn'));
      expect(backBtn, findsNothing);

      // Design (menu racine) : aucun bouton retour dans l'AppBar
      await tester.tap(find.text('Design'));
      await tester.pumpAndSettle();
      expect(backBtn, findsNothing);
      expect(find.byType(DesignLinksView), findsOneWidget);

      // Liste des modèles et contrats (niveau 0)
      await tester.tap(find.byKey(const ValueKey('design-link-models_contracts')));
      await tester.pumpAndSettle();
      expect(backBtn, findsOneWidget);
      expect(find.byTooltip('Retour au menu Design'), findsOneWidget);

      // Fiche modèle (niveau 1)
      await tester.tap(
        find.byKey(const ValueKey('open-models.CommandeClient')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('contract-entry-page')), findsOneWidget);
      expect(
        find.byTooltip('Retour à la liste des modèles et contrats'),
        findsOneWidget,
      );

      // Couche Domain (niveau 2) : pas de bouton retour local, retour via AppBar
      await tester.tap(
        find.byKey(const ValueKey('contract-open-domain-layer-btn')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('contract-domain-layer-page')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('domain-layer-back-to-model-btn')),
        findsNothing,
      );
      expect(find.byTooltip('Retour à la fiche du modèle'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text('Modèles & Contrats › CommandeClient › Couche Domain'),
        ),
        findsOneWidget,
      );

      // Retour 1 : Couche Domain -> Fiche modèle
      await tester.tap(backBtn);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('contract-entry-page')), findsOneWidget);
      expect(
        find.byTooltip('Retour à la liste des modèles et contrats'),
        findsOneWidget,
      );

      // Retour 2 : Fiche modèle -> Liste des modèles et contrats
      await tester.tap(backBtn);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('contract-entry-page')), findsNothing);
      expect(find.byTooltip('Retour au menu Design'), findsOneWidget);

      // Retour 3 : Liste -> Menu Design (bouton retour masqué à nouveau)
      await tester.tap(backBtn);
      await tester.pumpAndSettle();
      expect(find.byType(DesignLinksView), findsOneWidget);
      expect(backBtn, findsNothing);
    },
  );

  testWidgets(
    'Treeview des modèles : hauteur de ligne 28 et bouton Couche Domain au survol après le titre',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1480, 940));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      var contracts = DomainContracts.parse(
        'models:\n  CommandeClient: model\ndto:\n  CommandeDto: xresponsedto\n',
      );
      final cmdEntry = SpecDesignPromoter.findExistingEntry(
        contracts,
        'CommandeClient',
      )!;
      contracts = contracts
          .edit(
            cmdEntry,
            'model',
            ContractDetails(
              title: 'Commande client',
              version: '1.2.0',
              states: const {
                ContractStage.design: ContractStatus.done,
                ContractStage.validation: ContractStatus.inProgress,
              },
            ),
          )
          .withModel(
            cmdEntry.id,
            object: BusinessObjectSpec(
              id: cmdEntry.id,
              name: 'Commande client',
              technicalName: 'CommandeClient',
              description: 'Agrégat principal de prise de commande.',
              attributes: [
                BusinessAttribute(
                  id: 'attr_montant',
                  name: 'montantHt',
                  type: BusinessAttributeType.number,
                  required: true,
                ),
              ],
            ),
          );
      final controller = SpecForgeController(
        store: _MemorySpecProjectStore(),
        domainCatalogStore: _MemoryDomainCatalogStore(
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
        ),
        glossaryStore: _MemoryCompanyGlossaryStore(),
        modelDictionaryStore: _MemoryModelDictionaryStore(),
        enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
        adrCatalogStore: _MemoryAdrCatalogStore(),
        runCatalogStore: _MemoryRunCatalogStore(),
        aiService: _FakeDomainLayerAiService(),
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
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final tree = tester.widget<SuperTreeView>(
        find.byWidgetPredicate(
          (w) => w is SuperTreeView && w.id == 'domain-contracts-tree',
        ),
      );
      expect(tree.config?.rowHeight, 28);

      final modelHoverBtn = find.byKey(
        const ValueKey('domain-layer-models.CommandeClient'),
      );
      final dtoHoverBtn = find.byKey(
        const ValueKey('domain-layer-dto.CommandeDto'),
      );
      final titleTooltipCard = find.byKey(
        const ValueKey('contract-title-tooltip-models.CommandeClient'),
      );
      // Couche Domain manquante : bouton affiché en permanence en rouge.
      expect(modelHoverBtn, findsOneWidget);
      final missingBtnText = tester.widget<Text>(
        find.descendant(of: modelHoverBtn, matching: find.text('Couche Domain')),
      );
      expect(missingBtnText.style?.color, Colors.red.shade800);
      expect(dtoHoverBtn, findsNothing);
      expect(titleTooltipCard, findsNothing);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);

      // Survol sur un DTO non éligible : aucun bouton Couche Domain affiché,
      // et le bouton rouge persistant reste visible sur CommandeClient.
      await mouse.moveTo(
        tester.getCenter(find.byKey(const ValueKey('edit-dto.CommandeDto'))),
      );
      await tester.pumpAndSettle();
      expect(dtoHoverBtn, findsNothing);
      expect(modelHoverBtn, findsOneWidget);

      // Survol sur le titre du modèle éligible : beau tooltip riche indiquant
      // la Couche Domain manquante.
      await mouse.moveTo(
        tester.getCenter(
          find.byKey(const ValueKey('title-models.CommandeClient')),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(modelHoverBtn, findsOneWidget);
      expect(titleTooltipCard, findsOneWidget);
      expect(
        find.text('Agrégat principal de prise de commande.'),
        findsOneWidget,
      );
      expect(find.text('v1.2.0'), findsOneWidget);
      expect(find.text('1 attribut(s)'), findsOneWidget);
      expect(find.text('Conception : Terminé'), findsOneWidget);
      expect(find.text('Couche Domain : manquante'), findsOneWidget);

      // Clic sur le bouton : ouvre directement la page Couche Domain.
      await tester.tap(modelHoverBtn);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('contract-domain-layer-page')),
        findsOneWidget,
      );
      expect(find.byType(AlertDialog), findsNothing);
    },
  );

  testWidgets(
    'Treeview Modèles & Contrats : Couche Domain rouge si manquante, orange si modifiée par les Spec, au survol sinon',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1480, 940));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final now = DateTime.utc(2026, 6, 1);
      final clientSpecV1 = BusinessObjectSpec(
        id: 'obj_client',
        name: 'Client',
        technicalName: 'Client',
        attributes: [
          BusinessAttribute(
            id: 'attr_client_nom',
            name: 'nom',
            type: BusinessAttributeType.string,
            required: true,
          ),
        ],
      );
      final factureSpecV1 = BusinessObjectSpec(
        id: 'obj_facture',
        name: 'Facture',
        technicalName: 'Facture',
        attributes: [
          BusinessAttribute(
            id: 'attr_fac_total',
            name: 'totalHt',
            type: BusinessAttributeType.number,
            required: true,
          ),
        ],
      );
      final factureSpecV2 = factureSpecV1.copyWith(
        attributes: [
          ...factureSpecV1.attributes,
          BusinessAttribute(
            id: 'attr_fac_tva',
            name: 'tva',
            type: BusinessAttributeType.number,
          ),
        ],
      );

      final project = SpecForgeProject(
        id: 'proj_spec_drift',
        name: 'ERP',
        initialIdea: 'Facturation',
        createdAt: now,
        updatedAt: now,
        businessObjects: [clientSpecV1, factureSpecV2],
      );

      var contracts = DomainContracts.parse(
        'models:\n  CommandeClient: model\n  Client: model\n  Facture: model\n',
      );
      final cmdEntry = SpecDesignPromoter.findExistingEntry(
        contracts,
        'CommandeClient',
      )!;
      final clientEntry = SpecDesignPromoter.findExistingEntry(
        contracts,
        'Client',
      )!;
      final factureEntry = SpecDesignPromoter.findExistingEntry(
        contracts,
        'Facture',
      )!;

      final sampleInvariant = HexagonalDomainLayerSpec(
        invariants: [
          DomainInvariantSpec(
            id: 'inv_1',
            title: 'Montant positif',
            associatedMethods: const ['validateAmount()'],
          ),
        ],
      );

      contracts = contracts
          .edit(
            cmdEntry,
            'model',
            ContractDetails(title: 'Commande client'),
          )
          .edit(
            clientEntry,
            'model',
            ContractDetails(
              title: 'Client',
              specOrigin: SpecOriginBaseline(
                projectId: project.id,
                projectName: project.name,
                specObjectId: clientSpecV1.id,
                promotedAt: now,
                baseSpecObject: clientSpecV1,
              ),
            ),
          )
          .edit(
            factureEntry,
            'model',
            ContractDetails(
              title: 'Facture',
              specOrigin: SpecOriginBaseline(
                projectId: project.id,
                projectName: project.name,
                specObjectId: factureSpecV1.id,
                promotedAt: now,
                baseSpecObject: factureSpecV1,
              ),
            ),
          )
          .withDomainLayer(clientEntry.id, layer: sampleInvariant)
          .withDomainLayer(factureEntry.id, layer: sampleInvariant);

      final driftReport = SpecDesignDriftAnalyzer.analyzeDomain(
        project: project,
        domain: FunctionalDomain(
          id: 'dom_sales',
          domainCode: 'sales',
          name: 'Ventes',
          contracts: contracts,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DomainContractsEditor(
              document: contracts,
              specDriftReport: driftReport,
              codeFraction: DomainContractsEditor.defaultCodeFraction,
              onCodeFractionChanged: (_) {},
              onSave: (_) async {},
              onOpen: (_) {},
              onOpenDomainLayer: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final missingBtn = find.byKey(
        const ValueKey('domain-layer-models.CommandeClient'),
      );
      final syncedBtn = find.byKey(
        const ValueKey('domain-layer-models.Client'),
      );
      final modifiedBtn = find.byKey(
        const ValueKey('domain-layer-models.Facture'),
      );

      // 1. Sans survol : manquant = rouge persistant, modifié Spec = orange persistant,
      //    renseigné & synchronisé = masqué (affiché uniquement au survol).
      expect(missingBtn, findsOneWidget);
      expect(modifiedBtn, findsOneWidget);
      expect(syncedBtn, findsNothing);

      final missingText = tester.widget<Text>(
        find.descendant(of: missingBtn, matching: find.text('Couche Domain')),
      );
      expect(missingText.style?.color, Colors.red.shade800);

      final modifiedText = tester.widget<Text>(
        find.descendant(
          of: modifiedBtn,
          matching: find.text('Couche Domain (1)'),
        ),
      );
      expect(modifiedText.style?.color, Colors.orange.shade900);

      // 2. Au survol sur le modèle synchronisé : le bouton apparaît avec la couleur normale.
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);

      await mouse.moveTo(
        tester.getCenter(find.byKey(const ValueKey('title-models.Client'))),
      );
      await tester.pumpAndSettle();

      expect(syncedBtn, findsOneWidget);
      final syncedContext = tester.element(syncedBtn);
      final expectedNormalFg = Theme.of(
        syncedContext,
      ).colorScheme.onSecondaryContainer;
      final syncedText = tester.widget<Text>(
        find.descendant(
          of: syncedBtn,
          matching: find.text('Couche Domain (1)'),
        ),
      );
      expect(syncedText.style?.color, expectedNormalFg);
    },
  );

  testWidgets(
    'ModelsContractsView relie SpecDesignDriftAnalyzer au TreeView et conserve le badge orange après acquittement du bandeau',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1480, 940));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final now = DateTime.utc(2026, 6, 1);
      final clientSpecV1 = BusinessObjectSpec(
        id: 'obj_client',
        name: 'Client',
        technicalName: 'Client',
        attributes: [
          BusinessAttribute(
            id: 'attr_client_nom',
            name: 'nom',
            type: BusinessAttributeType.string,
            required: true,
          ),
        ],
      );
      final factureSpecV1 = BusinessObjectSpec(
        id: 'obj_facture',
        name: 'Facture',
        technicalName: 'Facture',
        attributes: [
          BusinessAttribute(
            id: 'attr_fac_total',
            name: 'totalHt',
            type: BusinessAttributeType.number,
            required: true,
          ),
        ],
      );
      final factureSpecV2 = factureSpecV1.copyWith(
        attributes: [
          ...factureSpecV1.attributes,
          BusinessAttribute(
            id: 'attr_fac_tva',
            name: 'tva',
            type: BusinessAttributeType.number,
          ),
        ],
      );

      final project = SpecForgeProject(
        id: 'proj_spec_drift',
        name: 'ERP',
        initialIdea: 'Facturation',
        createdAt: now,
        updatedAt: now,
        businessObjects: [clientSpecV1, factureSpecV2],
      );

      var contracts = DomainContracts.parse(
        'models:\n  CommandeClient: model\n  Client: model\n  Facture: model\n',
      );
      final clientEntry = SpecDesignPromoter.findExistingEntry(
        contracts,
        'Client',
      )!;
      final factureEntry = SpecDesignPromoter.findExistingEntry(
        contracts,
        'Facture',
      )!;

      final sampleInvariant = HexagonalDomainLayerSpec(
        invariants: [
          DomainInvariantSpec(
            id: 'inv_1',
            title: 'Montant positif',
            associatedMethods: const ['validateAmount()'],
          ),
        ],
      );

      contracts = contracts
          .edit(
            clientEntry,
            'model',
            ContractDetails(
              title: 'Client',
              specOrigin: SpecOriginBaseline(
                projectId: project.id,
                projectName: project.name,
                specObjectId: clientSpecV1.id,
                promotedAt: now,
                baseSpecObject: clientSpecV1,
              ),
            ),
          )
          .edit(
            factureEntry,
            'model',
            ContractDetails(
              title: 'Facture',
              specOrigin: SpecOriginBaseline(
                projectId: project.id,
                projectName: project.name,
                specObjectId: factureSpecV1.id,
                promotedAt: now,
                baseSpecObject: factureSpecV1,
              ),
            ),
          )
          .withDomainLayer(clientEntry.id, layer: sampleInvariant)
          .withDomainLayer(factureEntry.id, layer: sampleInvariant);

      final controller = SpecForgeController(
        store: _MemorySpecProjectStore(project),
        domainCatalogStore: _MemoryDomainCatalogStore(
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
        ),
        glossaryStore: _MemoryCompanyGlossaryStore(),
        modelDictionaryStore: _MemoryModelDictionaryStore(),
        enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
        adrCatalogStore: _MemoryAdrCatalogStore(),
        runCatalogStore: _MemoryRunCatalogStore(),
        aiService: _FakeDomainLayerAiService(),
      );
      addTearDown(controller.dispose);
      await controller.initialize(restoreLastProject: true);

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

      final missingBtn = find.byKey(
        const ValueKey('domain-layer-models.CommandeClient'),
      );
      final syncedBtn = find.byKey(
        const ValueKey('domain-layer-models.Client'),
      );
      final modifiedBtn = find.byKey(
        const ValueKey('domain-layer-models.Facture'),
      );

      expect(missingBtn, findsOneWidget);
      expect(modifiedBtn, findsOneWidget);
      expect(syncedBtn, findsNothing);

      // Acquitte la bannière globale : le badge orange reste visible sur la ligne modifiée.
      final dismissBtn = find.byKey(
        const ValueKey('models-spec-drift-dismiss-btn'),
      );
      expect(dismissBtn, findsOneWidget);
      await tester.tap(dismissBtn);
      await tester.pumpAndSettle();
      expect(dismissBtn, findsNothing);
      expect(modifiedBtn, findsOneWidget);

      // Une modification côté Spec sur Client rend immédiatement son bouton orange persistant.
      final clientSpecV2 = clientSpecV1.copyWith(
        attributes: [
          ...clientSpecV1.attributes,
          BusinessAttribute(
            id: 'attr_client_email',
            name: 'email',
            type: BusinessAttributeType.string,
          ),
        ],
      );
      await controller.updateProject(
        project.copyWith(businessObjects: [clientSpecV2, factureSpecV2]),
      );
      await tester.pumpAndSettle();

      expect(syncedBtn, findsOneWidget);
      final clientModifiedText = tester.widget<Text>(
        find.descendant(
          of: syncedBtn,
          matching: find.text('Couche Domain (1)'),
        ),
      );
      expect(clientModifiedText.style?.color, Colors.orange.shade900);
    },
  );

  testWidgets(
    'Treeview Modèles & Contrats : affiche le service associé avant les tags d’état et permet de le modifier au clic',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1480, 940));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      const svcBilling = Microservice(
        id: 'svc_billing',
        domainId: 'dom_sales',
        serviceCode: 'billing-api',
        name: 'Billing API',
        kind: DomainSystemKind.microservice,
      );
      const svcShipping = Microservice(
        id: 'svc_shipping',
        domainId: 'dom_sales',
        serviceCode: 'shipping-bff',
        name: 'Shipping BFF',
        kind: DomainSystemKind.bff,
      );

      var contracts = DomainContracts.parse(
        'models:\n  CommandeClient: model\n  AdresseLivraison: model\n',
      );
      final cmdEntry = SpecDesignPromoter.findExistingEntry(
        contracts,
        'CommandeClient',
      )!;
      final adrEntry = SpecDesignPromoter.findExistingEntry(
        contracts,
        'AdresseLivraison',
      )!;

      contracts = contracts
          .edit(
            cmdEntry,
            'model',
            ContractDetails(
              title: 'Commande client',
              version: '1.2.0',
              states: const {ContractStage.design: ContractStatus.done},
              serviceId: svcBilling.id,
            ),
          )
          .edit(
            adrEntry,
            'model',
            ContractDetails(
              title: 'Adresse de livraison',
              version: '0.1.0',
            ),
          );

      final controller = SpecForgeController(
        store: _MemorySpecProjectStore(),
        domainCatalogStore: _MemoryDomainCatalogStore(
          DomainCatalog(
            domains: [
              FunctionalDomain(
                id: 'dom_sales',
                domainCode: 'sales',
                name: 'Ventes',
                contracts: contracts,
              ),
            ],
            microservices: const [svcBilling, svcShipping],
          ),
        ),
        glossaryStore: _MemoryCompanyGlossaryStore(),
        modelDictionaryStore: _MemoryModelDictionaryStore(),
        enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
        adrCatalogStore: _MemoryAdrCatalogStore(),
        runCatalogStore: _MemoryRunCatalogStore(),
        aiService: _FakeDomainLayerAiService(),
      );
      addTearDown(controller.dispose);
      await controller.initialize(restoreLastProject: false);

      final prismController = SpecForgePrismController(persist: false);
      addTearDown(prismController.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: SpecForgePrismScope(
            controller: prismController,
            child: Scaffold(
              body: ModelsContractsView(
                controller: controller,
                onBack: () {},
                onManageDomains: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final cmdServiceBadge = find.byKey(
        const ValueKey('service-models.CommandeClient'),
      );
      final adrServiceBadge = find.byKey(
        const ValueKey('service-models.AdresseLivraison'),
      );

      expect(cmdServiceBadge, findsOneWidget);
      expect(adrServiceBadge, findsOneWidget);
      expect(
        find.descendant(
          of: cmdServiceBadge,
          matching: find.text('Billing API'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: adrServiceBadge,
          matching: find.text('Domaine applicatif global'),
        ),
        findsOneWidget,
      );

      // Positionné après le titre et avant les tags d'état.
      final cmdRow = find.byKey(const ValueKey('edit-models.CommandeClient'));
      final firstStageIcon = find
          .descendant(
            of: cmdRow,
            matching: find.byIcon(
              contractStageIcons[ContractStage.values.first]!,
            ),
          )
          .first;
      expect(
        tester.getTopLeft(cmdServiceBadge).dx,
        greaterThan(
          tester
              .getTopRight(
                find.byKey(const ValueKey('title-models.CommandeClient')),
              )
              .dx,
        ),
      );
      expect(
        tester.getTopRight(cmdServiceBadge).dx,
        lessThanOrEqualTo(tester.getTopLeft(firstStageIcon).dx),
      );

      // Clic sur « Domaine global » -> affecte Shipping BFF sans ouvrir _ContractForm.
      await tester.tap(adrServiceBadge);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      await tester.tap(
        find.byKey(
          const ValueKey('service-option-models.AdresseLivraison-svc_shipping'),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: adrServiceBadge,
          matching: find.text('Shipping BFF'),
        ),
        findsOneWidget,
      );
      expect(
        controller
            .domainCatalog
            .domains
            .single
            .contracts!
            .details[adrEntry.id]
            ?.serviceId,
        svcShipping.id,
      );

      // Clic sur « Billing API » -> bascule vers Domaine global (partagé) en conservant titre/version/états.
      await tester.tap(cmdServiceBadge);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(
          const ValueKey('service-option-models.CommandeClient-global'),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: cmdServiceBadge,
          matching: find.text('Domaine applicatif global'),
        ),
        findsOneWidget,
      );
      final updatedCmdDetails = controller
          .domainCatalog
          .domains
          .single
          .contracts!
          .details[cmdEntry.id]!;
      expect(updatedCmdDetails.serviceId, isNull);
      expect(updatedCmdDetails.title, 'Commande client');
      expect(updatedCmdDetails.version, '1.2.0');
      expect(
        updatedCmdDetails.states[ContractStage.design],
        ContractStatus.done,
      );

      // En mode lecteur, le clic sur le badge service ne modifie rien.
      prismController.setInteractionMode(SpecForgeInteractionMode.reader);
      await tester.pumpAndSettle();
      await tester.tap(adrServiceBadge);
      await tester.pumpAndSettle();
      expect(
        find.byKey(
          const ValueKey('service-option-models.AdresseLivraison-global'),
        ),
        findsNothing,
      );
    },
  );
}
