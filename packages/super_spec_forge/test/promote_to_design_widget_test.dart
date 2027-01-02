import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/main.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

import 'menu_navigation.dart';

class _MemorySpecProjectStore extends SpecProjectStore {
  _MemorySpecProjectStore() : super(Directory('memory_promote_store'));

  final Map<String, SpecForgeProject> _projects = {};
  String? _lastActiveId;

  void seed(SpecForgeProject project) {
    _projects[project.id] = project;
    _lastActiveId = project.id;
  }

  @override
  Future<void> saveProject(SpecForgeProject project) async {
    project.validate();
    _projects[project.id] = project;
    _lastActiveId = project.id;
  }

  @override
  Future<SpecForgeProject?> loadProject(String projectId) async =>
      _projects[projectId];

  @override
  Future<void> deleteProject(String projectId) async {
    _projects.remove(projectId);
    if (_lastActiveId == projectId) _lastActiveId = null;
  }

  @override
  Future<List<SpecProjectSummary>> listProjects() async => [
    for (final p in _projects.values)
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
  _MemoryDomainCatalogStore([DomainCatalog? initial])
    : _catalog = initial ?? DomainCatalog.empty,
      super(Directory('memory_promote_store'));

  DomainCatalog _catalog;
  Future<void>? saveGate;

  @override
  Future<DomainCatalog> load() async => _catalog;

  @override
  Future<void> save(DomainCatalog catalog) async {
    final gate = saveGate;
    if (gate != null) await gate;
    catalog.validate();
    _catalog = catalog;
  }
}

class _MemoryCompanyGlossaryStore extends CompanyGlossaryStore {
  _MemoryCompanyGlossaryStore() : super(Directory('memory_promote_store'));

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
  _MemoryModelDictionaryStore() : super(Directory('memory_promote_store'));

  @override
  Future<BusinessObjectModelPreferences> load() async =>
      BusinessObjectModelPreferences.defaults;

  @override
  Future<void> save(BusinessObjectModelPreferences preferences) async {}
}

class _MemoryRateCardStore extends EnterpriseRateCardStore {
  _MemoryRateCardStore() : super(Directory('memory_promote_store'));

  @override
  Future<EnterpriseRateCard> load() async => EnterpriseRateCard.defaults;

  @override
  Future<void> save(EnterpriseRateCard card) async {}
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

SpecForgeProject _sampleReviewProject() {
  final now = DateTime.utc(2026, 6, 1);
  return SpecForgeProject(
    id: 'proj_promote',
    name: 'Suite ERP',
    initialIdea: 'Gestion clients et factures',
    createdAt: now,
    updatedAt: now,
    currentStage: SpecForgeStage.reviewExport,
    businessObjects: [
      BusinessObjectSpec(
        id: 'obj_client',
        name: 'Client',
        technicalName: 'Client',
        description: 'Fiche client référentiel',
        aggregateRoot: true,
        attributes: [
          BusinessAttribute(
            id: 'attr_client_id',
            name: 'id',
            type: BusinessAttributeType.uuid,
            required: true,
            unique: true,
          ),
          BusinessAttribute(
            id: 'attr_client_nom',
            name: 'nom',
            type: BusinessAttributeType.string,
            required: true,
          ),
        ],
      ),
      BusinessObjectSpec(
        id: 'obj_facture',
        name: 'Facture',
        technicalName: 'Facture',
        description: 'Facture émise au client',
        aggregateRoot: true,
        attributes: [
          BusinessAttribute(
            id: 'attr_fac_id',
            name: 'id',
            type: BusinessAttributeType.uuid,
            required: true,
            unique: true,
          ),
          BusinessAttribute(
            id: 'attr_fac_client',
            name: 'clientId',
            type: BusinessAttributeType.reference,
            referenceObjectId: 'obj_client',
            required: true,
          ),
        ],
      ),
      BusinessObjectSpec(
        id: 'obj_brouillon',
        name: 'Note interne',
        technicalName: 'NoteInterne',
        aggregateRoot: false,
      ),
    ],
  );
}

void main() {
  testWidgets(
    'Fin de spec : promotion par objet vers des domaines distincts (dont création inline) et ouverture dans Design',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 920));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final projectStore = _MemorySpecProjectStore()
        ..seed(_sampleReviewProject());
      final domainStore = _MemoryDomainCatalogStore(
        DomainCatalog(
          domains: const [
            FunctionalDomain(id: 'dom_crm', domainCode: 'crm', name: 'CRM'),
          ],
        ),
      );
      final controller = SpecForgeController(
        store: projectStore,
        domainCatalogStore: domainStore,
        glossaryStore: _MemoryCompanyGlossaryStore(),
        modelDictionaryStore: _MemoryModelDictionaryStore(),
        enterpriseRateCardStore: _MemoryRateCardStore(),
        aiService: _NoopSpecAiService(),
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        SuperSpecForgeApp(controller: controller, restoreLastProject: true),
      );
      await tester.pumpAndSettle();

      // Le bouton de promotion n'est plus dans Revue & Export du Wizard Spec.
      openMenuPage(tester, 'wizard');
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('spec-review-promote-to-design-btn')),
        findsNothing,
      );

      // La promotion s'ouvre depuis sa carte de « Concevoir ».
      openMenuSection(tester, SpecForgeNavSection.design);
      await tester.pumpAndSettle();

      openMenuSection(tester, SpecForgeNavSection.design);
      await tester.pumpAndSettle();
      final promoteLink = find.byKey(
        const ValueKey('nav-link-promote_to_design'),
      );
      expect(promoteLink, findsOneWidget);
      expect(
        find.descendant(
          of: promoteLink,
          matching: find.text('Dispatcher les objets métier'),
        ),
        findsOneWidget,
      );
      await tester.ensureVisible(promoteLink);
      await tester.pumpAndSettle();
      await tester.tap(promoteLink);
      await tester.pumpAndSettle();

      // Ouvre désormais une vraie page dédiée (et non plus un AlertDialog)
      expect(
        find.byKey(const ValueKey('promote-business-objects-view')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('promote-business-objects-dialog')),
        findsNothing,
      );
      expect(breadcrumbOf(tester), endsWith('Dispatcher les objets métier'));

      // Création d'un second domaine "Facturation" directement depuis la modale
      await tester.tap(
        find.byKey(const ValueKey('promote-dialog-new-domain-btn')),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('promote-new-domain-name-field')),
        'Facturation',
      );
      await tester.pump();
      await tester.tap(
        find.byKey(const ValueKey('promote-new-domain-save-btn')),
      );
      await tester.pumpAndSettle();

      expect(controller.domainCatalog.domains, hasLength(2));

      // Affecte Client -> CRM (Client est actif par défaut dans le panneau de droite)
      await tester.tap(find.byKey(const ValueKey('promote-domain-obj_client')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('CRM').last);
      await tester.pumpAndSettle();

      // Sélectionne Facture dans la liste de gauche, puis affecte Facturation et change son type DSL en xresponsedto
      await tester.tap(find.byKey(const ValueKey('promote-row-obj_facture')));
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('promote-domain-obj_facture')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Facturation').last);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('promote-type-obj_facture')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('xresponsedto').last);
      await tester.pumpAndSettle();

      // Indication de référence hors domaine applicatif sur Facture (Client est dans CRM)
      expect(
        find.textContaining('référence(s) hors domaine applicatif convertie(s)'),
        findsOneWidget,
      );

      // NoteInterne n'est pas sélectionnée : seuls 2 objets seront promus
      expect(find.text('Promouvoir (2)'), findsOneWidget);
      final switcher = find.byKey(
        const ValueKey('spec-appbar-feature-switcher'),
      );
      final saveGate = Completer<void>();
      domainStore.saveGate = saveGate.future;
      await tester.tap(find.byKey(const ValueKey('promote-dialog-submit-btn')));
      await tester.pump();
      expect(tester.widget<PopupMenuButton<String>>(switcher).enabled, isFalse);
      saveGate.complete();
      await tester.pumpAndSettle();
      expect(tester.widget<PopupMenuButton<String>>(switcher).enabled, isTrue);

      // Vérifie le catalogue mis à jour
      final crm = controller.domainCatalog.domains.firstWhere(
        (d) => d.domainCode == 'crm',
      );
      final billing = controller.domainCatalog.domains.firstWhere(
        (d) => d.domainCode == 'facturation',
      );
      expect(
        SpecDesignPromoter.findExistingEntry(crm.contracts, 'Client'),
        isNotNull,
      );
      expect(
        SpecDesignPromoter.findExistingEntry(crm.contracts, 'NoteInterne'),
        isNull,
      );
      final factureEntry = SpecDesignPromoter.findExistingEntry(
        billing.contracts,
        'Facture',
      );
      expect(factureEntry, isNotNull);
      expect(factureEntry!.type, 'xresponsedto');

      // Clic sur l'action du SnackBar "Ouvrir dans Design"
      await tester.tap(find.text('Ouvrir dans Design'));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('contracts-list-crumb')),
        findsOneWidget,
      );
      expect(breadcrumbOf(tester), endsWith('Modèles et contrats'));
    },
  );

  testWidgets(
    'Fin de spec : détection de conflit par objet et choix Fusionner vs Ignorer',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 920));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      var preContracts = DomainContracts.parse(
        'models:\n  Client: model\n  Facture: model\ncomponents:\n',
      );
      final prevClient = SpecDesignPromoter.findExistingEntry(
        preContracts,
        'Client',
      )!;
      final prevFacture = SpecDesignPromoter.findExistingEntry(
        preContracts,
        'Facture',
      )!;
      preContracts = preContracts
          .withModel(
            prevClient.id,
            object: BusinessObjectSpec(
              id: prevClient.id,
              name: 'Client ancien',
              technicalName: 'Client',
              description: 'Ancienne description client',
            ),
          )
          .withModel(
            prevFacture.id,
            object: BusinessObjectSpec(
              id: prevFacture.id,
              name: 'Facture figée',
              technicalName: 'Facture',
              description: 'Description à préserver',
            ),
          );

      final projectStore = _MemorySpecProjectStore()
        ..seed(_sampleReviewProject());
      final domainStore = _MemoryDomainCatalogStore(
        DomainCatalog(
          domains: [
            FunctionalDomain(
              id: 'dom_crm',
              domainCode: 'crm',
              name: 'CRM',
              contracts: preContracts,
            ),
          ],
        ),
      );
      final controller = SpecForgeController(
        store: projectStore,
        domainCatalogStore: domainStore,
        glossaryStore: _MemoryCompanyGlossaryStore(),
        modelDictionaryStore: _MemoryModelDictionaryStore(),
        enterpriseRateCardStore: _MemoryRateCardStore(),
        aiService: _NoopSpecAiService(),
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        SuperSpecForgeApp(controller: controller, restoreLastProject: true),
      );
      await tester.pumpAndSettle();

      openMenuSection(tester, SpecForgeNavSection.design);
      await tester.pumpAndSettle();
      final promoteLink = find.byKey(
        const ValueKey('nav-link-promote_to_design'),
      );
      await tester.ensureVisible(promoteLink);
      await tester.pumpAndSettle();
      await tester.tap(promoteLink);
      await tester.pumpAndSettle();

      // Coche Client et Facture (le domaine CRM existant est déjà pré-identifié)
      await tester.tap(find.byKey(const ValueKey('promote-check-obj_client')));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Déjà présent dans « CRM »'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('promote-check-obj_facture')));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Déjà présent dans « CRM »'),
        findsOneWidget,
      );

      // Sur Facture (désormais sélectionné à droite), bascule le choix de conflit sur "Ignorer"
      final factureConflict = find.byKey(
        const ValueKey('promote-conflict-obj_facture'),
      );
      await tester.ensureVisible(factureConflict);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: factureConflict, matching: find.text('Ignorer')),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('promote-dialog-submit-btn')));
      await tester.pumpAndSettle();

      final updatedContracts =
          controller.domainCatalog.domains.single.contracts!;
      // Client a été mis à jour
      expect(
        updatedContracts
            .objectFor(updatedContracts.entryById(prevClient.id)!)
            .description,
        'Fiche client référentiel',
      );
      // Facture a été ignorée
      expect(
        updatedContracts
            .objectFor(updatedContracts.entryById(prevFacture.id)!)
            .description,
        'Description à préserver',
      );

      // Le SnackBar dispose d'un bouton de fermeture permettant de le fermer sans ouvrir Design
      final snackFinder = find.byType(SnackBar);
      expect(snackFinder, findsOneWidget);
      final closeSnackBtn = find.descendant(
        of: snackFinder,
        matching: find.byIcon(Icons.close),
      );
      expect(closeSnackBtn, findsOneWidget);
      await tester.tap(closeSnackBtn);
      await tester.pumpAndSettle();
      expect(snackFinder, findsNothing);
      expect(find.byKey(const ValueKey('contracts-list-crumb')), findsNothing);
    },
  );

  testWidgets(
    'Promotion 3-voies : préserve le Value Object Design, affiche l’aperçu du merge et fusionne l’attribut d’Itération 2',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 920));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final now = DateTime.utc(2026, 6, 15);
      final emailVo = ValueObjectPresets.standardPresets.firstWhere(
        (v) => v.technicalName == 'EmailAddress',
      );

      final iter1Project = SpecForgeProject(
        id: 'proj_merge_3way',
        name: 'Portail Clients',
        initialIdea: 'Référentiel client B2B',
        createdAt: now,
        updatedAt: now,
        currentStage: SpecForgeStage.reviewExport,
        businessObjects: [
          BusinessObjectSpec(
            id: 'obj_client',
            name: 'Client',
            technicalName: 'Client',
            description: 'Client B2B v1',
            aggregateRoot: true,
            attributes: [
              BusinessAttribute(
                id: 'attr_id',
                name: 'id',
                type: BusinessAttributeType.uuid,
                required: true,
                unique: true,
              ),
              BusinessAttribute(
                id: 'attr_email',
                name: 'email',
                type: BusinessAttributeType.email,
                required: true,
              ),
            ],
          ),
        ],
      );

      final projectStore = _MemorySpecProjectStore()..seed(iter1Project);
      final domainStore = _MemoryDomainCatalogStore(
        DomainCatalog(
          domains: const [
            FunctionalDomain(id: 'dom_crm', domainCode: 'crm', name: 'CRM'),
          ],
          sharedValueObjects: [emailVo],
        ),
      );
      final controller = SpecForgeController(
        store: projectStore,
        domainCatalogStore: domainStore,
        glossaryStore: _MemoryCompanyGlossaryStore(),
        modelDictionaryStore: _MemoryModelDictionaryStore(),
        enterpriseRateCardStore: _MemoryRateCardStore(),
        aiService: _NoopSpecAiService(),
      );
      addTearDown(controller.dispose);
      await controller.initialize(restoreLastProject: true);

      // 1. Promotion Itération 1 : Client -> CRM
      await controller.promoteBusinessObjectsToDesign(const [
        ObjectPromotionChoice(
          objectId: 'obj_client',
          domainId: 'dom_crm',
          contractType: 'model',
        ),
      ]);

      final crmAfterIter1 = controller.domainCatalog.domains.single;
      final clientEntry = SpecDesignPromoter.findExistingEntry(
        crmAfterIter1.contracts,
        'Client',
      )!;

      // 2. Spécialisation côté Design : rattachement de `email` au ValueObject `EmailAddress`
      await controller.promoteAttributeToValueObject(
        domainId: 'dom_crm',
        entryId: clientEntry.id,
        attributePath: const ['attr_email'],
        valueObject: emailVo,
        scope: ValueObjectScope.shared,
        createIfMissing: false,
      );

      // 3. Évolution Spec en Itération 2 : ajout d'un attribut optionnel `telephone`
      final iter2Client = iter1Project.businessObjects.single.copyWith(
        attributes: [
          ...iter1Project.businessObjects.single.attributes,
          BusinessAttribute(
            id: 'attr_phone',
            name: 'telephone',
            type: BusinessAttributeType.string,
            description: 'Téléphone standard',
          ),
        ],
      );
      await controller.updateProject(
        controller.project!.copyWith(businessObjects: [iter2Client]),
      );

      // 4. Ouverture de PromoteBusinessObjectsDialog en Itération 2
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => Center(
                child: FilledButton(
                  key: const ValueKey('open-promote-dialog-btn'),
                  onPressed: () => PromoteBusinessObjectsDialog.show(
                    ctx,
                    controller: controller,
                  ),
                  child: const Text('Ouvrir'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('open-promote-dialog-btn')));
      await tester.pumpAndSettle();

      // Le domaine CRM est pré-détecté et les badges de diff / VO préservé s'affichent
      expect(
        find.byKey(const ValueKey('promote-status-obj_client')),
        findsOneWidget,
      );
      expect(find.text('1 ajout'), findsWidgets);
      expect(
        find.byKey(const ValueKey('promote-vo-preserved-obj_client')),
        findsOneWidget,
      );
      expect(find.text('1 objet de valeur conservé'), findsOneWidget);

      // 5. Ouverture et inspection de la modale de résultat
      await tester.tap(
        find.byKey(const ValueKey('promote-preview-obj_client')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('promote-merge-preview-dialog')),
        findsOneWidget,
      );
      expect(find.text('v0.0.1 → v0.1.0'), findsOneWidget);
      expect(find.text('Ajouté depuis la Spec'), findsOneWidget);
      expect(find.text('Value Object Design conservé'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('merge-preview-close-btn')));
      await tester.pumpAndSettle();

      // 6. Coche Client (stratégie par défaut = Fusionner (conserver Design)) + auto-bump SemVer
      await tester.tap(find.byKey(const ValueKey('promote-check-obj_client')));
      await tester.pumpAndSettle();
      expect(find.text('Fusionner (conserver Design)'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey('promote-dialog-auto-bump-toggle')),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('promote-dialog-submit-btn')));
      await tester.pumpAndSettle();

      // 7. Vérification : le contrat Design possède à la fois le VO préservé ET le nouvel attribut Spec !
      final finalContracts = controller.domainCatalog.domains.single.contracts!;
      final finalEntry = finalContracts.entryById(clientEntry.id)!;
      final mergedDesignObj = finalContracts.objectFor(finalEntry);
      final mergedDetails = finalContracts.details[finalEntry.id]!;

      expect(mergedDetails.version, '0.1.0');
      expect(mergedDesignObj.attributes, hasLength(3));

      final emailAttr = mergedDesignObj.attributes.firstWhere(
        (a) => a.name == 'email',
      );
      expect(emailAttr.type, BusinessAttributeType.valueObject);
      expect(emailAttr.valueObjectId, emailVo.id);

      final phoneAttr = mergedDesignObj.attributes.firstWhere(
        (a) => a.name == 'telephone',
      );
      expect(phoneAttr.type, BusinessAttributeType.string);
      expect(phoneAttr.description, 'Téléphone standard');
    },
  );

  testWidgets(
    'Vues Design : bannière de dérive amont Spec ↔ Design, jalon d’itération et badges d’évolution sur Contrats & Use Cases',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1480, 940));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final now = DateTime.utc(2026, 7, 1);
      final initialProject = SpecForgeProject(
        id: 'proj_drift_ui',
        name: 'Facturation Suite',
        initialIdea: 'Facturation récurrente',
        createdAt: now,
        updatedAt: now,
        businessObjects: [
          BusinessObjectSpec(
            id: 'obj_invoice',
            name: 'Facture',
            technicalName: 'Facture',
            description: 'Facture client',
            aggregateRoot: true,
            attributes: [
              BusinessAttribute(
                id: 'attr_id',
                name: 'id',
                type: BusinessAttributeType.uuid,
                required: true,
                unique: true,
              ),
            ],
          ),
        ],
        businessRules: [
          BusinessRuleSpec(
            id: 'rule_1',
            code: 'RG-001',
            title: 'Montant positif',
            description: 'Le montant Facture est > 0',
            targetObjectIds: const ['obj_invoice'],
          ),
        ],
      );

      final projectStore = _MemorySpecProjectStore()..seed(initialProject);
      final domainStore = _MemoryDomainCatalogStore(
        DomainCatalog(
          domains: [
            FunctionalDomain(
              id: 'dom_bill',
              domainCode: 'billing',
              name: 'Facturation',
              useCaseOrchestration: UseCaseOrchestrationSpec(
                useCases: [
                  ApplicationUseCaseSpec(
                    id: 'uc_issue',
                    code: 'UC-001',
                    name: 'IssueInvoice',
                    title: 'Émettre une facture',
                    version: '1.0.0',
                    linkedSpecRefs: const ['RG-001', 'EXF-999'],
                  ),
                ],
              ),
            ),
          ],
        ),
      );
      final controller = SpecForgeController(
        store: projectStore,
        domainCatalogStore: domainStore,
        glossaryStore: _MemoryCompanyGlossaryStore(),
        modelDictionaryStore: _MemoryModelDictionaryStore(),
        enterpriseRateCardStore: _MemoryRateCardStore(),
        aiService: _NoopSpecAiService(),
      );
      addTearDown(controller.dispose);
      await controller.initialize(restoreLastProject: true);

      // Promeut Facture vers Facturation puis capture un jalon d'itération
      await controller.promoteBusinessObjectsToDesign(const [
        ObjectPromotionChoice(
          objectId: 'obj_invoice',
          domainId: 'dom_bill',
          contractType: 'model',
        ),
      ]);
      await controller.createDomainIterationSnapshot(
        'dom_bill',
        label: 'Itération 1',
      );

      // Modifie la Spec en amont ET modifie le modèle en Design pour déclencher les deux signaux
      await controller.updateProject(
        controller.project!.copyWith(
          businessObjects: [
            initialProject.businessObjects.single.copyWith(
              attributes: [
                ...initialProject.businessObjects.single.attributes,
                BusinessAttribute(
                  id: 'attr_devise',
                  name: 'devise',
                  type: BusinessAttributeType.string,
                ),
              ],
            ),
          ],
        ),
      );
      final billContracts = controller.domainCatalog.domains.single.contracts!;
      final invoiceEntry = billContracts.groups.first.children.single;
      await controller.updateDomainModelObject(
        'dom_bill',
        billContracts
            .objectFor(invoiceEntry)
            .copyWith(description: 'Facture client enrichie en Design'),
      );

      // 1. ModelsContractsView : SnapshotBar + bannière de dérive Spec + fiche contrat
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ModelsContractsView(
              controller: controller,
              initialDomainId: 'dom_bill',
              onBack: () {},
              onManageDomains: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(DomainIterationSnapshotBar), findsOneWidget);
      expect(
        find.byKey(const ValueKey('models-spec-drift-banner-dom_bill')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey('models-spec-drift-details-btn')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('models-spec-drift-dialog')),
        findsOneWidget,
      );
      expect(find.text('EXF-999'), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('models-spec-drift-dialog-close-btn')),
      );
      await tester.pumpAndSettle();

      // Ouvre la fiche Facture (niveau 1) : badge d'origine Spec + EvolutionDriftBadge + SemVerBumpActionChip
      await tester.tap(
        find.byKey(ValueKey('open-${invoiceEntry.path}')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(ValueKey('contract-spec-origin-badge-${invoiceEntry.id}')),
        findsOneWidget,
      );
      expect(
        find.textContaining('Origine Spec : Facturation Suite'),
        findsOneWidget,
      );
      expect(
        find.byKey(ValueKey('contract-evolution-badge-${invoiceEntry.id}')),
        findsOneWidget,
      );
      final bumpChip = find.byKey(
        ValueKey('contract-semver-bump-${invoiceEntry.id}'),
      );
      expect(bumpChip, findsOneWidget);
      await tester.tap(bumpChip);
      await tester.pumpAndSettle();
      expect(find.text('Version : 0.0.2'), findsOneWidget);

      // 2. UseCaseOrchestrationView : SnapshotBar + badge Δ Spec sur UC-001
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: UseCaseOrchestrationView(
              controller: controller,
              initialDomainId: 'dom_bill',
              onBack: () {},
              onManageDomains: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(DomainIterationSnapshotBar), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('usecase-tab-useCases')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('usecase-spec-drift-uc_issue')),
        findsOneWidget,
      );
      expect(find.text('Δ Spec (1)'), findsOneWidget);

      // Modifie le Use Case pour vérifier EvolutionDriftBadge + SemVerBumpActionChip
      final currentOrch =
          controller.domainCatalog.domains.single.useCaseOrchestration!;
      await controller.updateUseCaseOrchestration(
        'dom_bill',
        currentOrch.copyWith(
          useCases: [
            currentOrch.useCases.single.copyWith(
              businessGoal: 'Émettre et comptabiliser une facture client.',
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('usecase-evolution-badge-uc_issue')),
        findsOneWidget,
      );
      final ucBump = find.byKey(const ValueKey('usecase-semver-bump-uc_issue'));
      expect(ucBump, findsOneWidget);
      await tester.tap(ucBump);
      await tester.pumpAndSettle();
      expect(
        controller.domainCatalog.domains.single.useCaseOrchestration!.useCases
            .single
            .version,
        isNot(equals('1.0.0')),
      );
      expect(
        DesignEvolutionAnalyzer.compareSemVer(
          controller.domainCatalog.domains.single.useCaseOrchestration!.useCases
              .single
              .version,
          '1.0.0',
        ),
        greaterThan(0),
      );
    },
  );

  testWidgets(
    'Bannière dérive Spec ↔ Design : acquittement persistant au retour sur Design, réapparition si nouvelle dérive, et resynchronisation depuis la modale',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1480, 940));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final now = DateTime.utc(2026, 8, 1);
      final initialProject = SpecForgeProject(
        id: 'proj_drift_ack',
        name: 'Notes App',
        initialIdea: 'Prise de notes',
        createdAt: now,
        updatedAt: now,
        businessObjects: [
          BusinessObjectSpec(
            id: 'obj_note',
            name: 'Note',
            technicalName: 'Note',
            description: 'Note texte',
            aggregateRoot: true,
            attributes: [
              BusinessAttribute(
                id: 'attr_id',
                name: 'id',
                type: BusinessAttributeType.uuid,
                required: true,
                unique: true,
              ),
            ],
          ),
        ],
      );

      final projectStore = _MemorySpecProjectStore()..seed(initialProject);
      final domainStore = _MemoryDomainCatalogStore(
        DomainCatalog(
          domains: [
            FunctionalDomain(
              id: 'dom_notes',
              domainCode: 'notes',
              name: 'Notes',
              useCaseOrchestration: UseCaseOrchestrationSpec(
                useCases: [
                  ApplicationUseCaseSpec(
                    id: 'uc_1',
                    code: 'UC-001',
                    name: 'CreateNote',
                    title: 'Créer une note',
                    linkedSpecRefs: const ['EXF-404'],
                  ),
                ],
              ),
            ),
          ],
        ),
      );
      final controller = SpecForgeController(
        store: projectStore,
        domainCatalogStore: domainStore,
        glossaryStore: _MemoryCompanyGlossaryStore(),
        modelDictionaryStore: _MemoryModelDictionaryStore(),
        enterpriseRateCardStore: _MemoryRateCardStore(),
        aiService: _NoopSpecAiService(),
      );
      addTearDown(controller.dispose);
      await controller.initialize(restoreLastProject: true);

      await controller.promoteBusinessObjectsToDesign(const [
        ObjectPromotionChoice(
          objectId: 'obj_note',
          domainId: 'dom_notes',
          contractType: 'model',
        ),
      ]);

      // Évolution Spec : ajout de l'attribut `contenu`
      await controller.updateProject(
        controller.project!.copyWith(
          businessObjects: [
            initialProject.businessObjects.single.copyWith(
              attributes: [
                ...initialProject.businessObjects.single.attributes,
                BusinessAttribute(
                  id: 'attr_body',
                  name: 'contenu',
                  type: BusinessAttributeType.string,
                ),
              ],
            ),
          ],
        ),
      );

      // 1. Affichage initial du bandeau puis clic sur la croix (acquittement durable)
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ModelsContractsView(
              key: const ValueKey('design-visit-1'),
              controller: controller,
              initialDomainId: 'dom_notes',
              onBack: () {},
              onManageDomains: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('models-spec-drift-banner-dom_notes')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey('models-spec-drift-dismiss-btn')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('models-spec-drift-banner-dom_notes')),
        findsNothing,
      );
      expect(
        controller.domainCatalog.domains.single.acknowledgedSpecDriftSignature,
        isNotNull,
      );

      // 2. Retour sur la page Design (nouveau State) : le bandeau reste masqué
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ModelsContractsView(
              key: const ValueKey('design-visit-2'),
              controller: controller,
              initialDomainId: 'dom_notes',
              onBack: () {},
              onManageDomains: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('models-spec-drift-banner-dom_notes')),
        findsNothing,
      );

      // 3. Nouvelle évolution Spec : un nouvel attribut `titre` -> le bandeau réapparaît
      await controller.updateProject(
        controller.project!.copyWith(
          businessObjects: [
            controller.project!.businessObjects.single.copyWith(
              attributes: [
                ...controller.project!.businessObjects.single.attributes,
                BusinessAttribute(
                  id: 'attr_title',
                  name: 'titre',
                  type: BusinessAttributeType.string,
                ),
              ],
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('models-spec-drift-banner-dom_notes')),
        findsOneWidget,
      );

      // 4. Ouvre la modale détail -> Resynchroniser depuis la Spec… (objet pré-coché)
      await tester.tap(
        find.byKey(const ValueKey('models-spec-drift-details-btn')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('models-spec-drift-dialog-resync-btn')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('promote-business-objects-dialog')),
        findsOneWidget,
      );
      expect(find.text('Promouvoir (1)'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('promote-dialog-submit-btn')));
      await tester.pumpAndSettle();

      // Note est resynchronisé (3 attributs). Seule EXF-404 reste en dérive -> acquittement via la modale
      final contractsAfterSync =
          controller.domainCatalog.domains.single.contracts!;
      final noteEntry = contractsAfterSync.groups.first.children.single;
      expect(contractsAfterSync.objectFor(noteEntry).attributes, hasLength(3));

      await tester.tap(
        find.byKey(const ValueKey('models-spec-drift-details-btn')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('models-spec-drift-dialog-ack-btn')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('models-spec-drift-banner-dom_notes')),
        findsNothing,
      );
    },
  );

  testWidgets(
    'Modale maître-détail : sélection de service, création rapide de service inline et association des RG (Spec + invariants Design)',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 920));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final baseProject = _sampleReviewProject();
      final projectWithRules = baseProject.copyWith(
        businessRules: [
          BusinessRuleSpec(
            id: 'rule_1',
            code: 'RG-001',
            title: 'Nom client obligatoire',
            targetObjectIds: const ['obj_client'],
            condition: 'nom != ""',
            effect: 'Valider la fiche client',
          ),
          BusinessRuleSpec(
            id: 'rule_2',
            code: 'RG-002',
            title: 'Format SIRET valide',
            targetObjectIds: const [],
            condition: 'siret sur 14 chiffres',
            effect: 'Valider le format réglementaire',
          ),
        ],
      );

      final projectStore = _MemorySpecProjectStore()..seed(projectWithRules);
      final domainStore = _MemoryDomainCatalogStore(
        DomainCatalog(
          domains: const [
            FunctionalDomain(id: 'dom_crm', domainCode: 'crm', name: 'CRM'),
            FunctionalDomain(
              id: 'dom_bill',
              domainCode: 'facturation',
              name: 'Facturation',
            ),
          ],
          microservices: const [
            Microservice(
              id: 'svc_crm_api',
              domainId: 'dom_crm',
              serviceCode: 'crm-api',
              name: 'CRM API',
              kind: DomainSystemKind.microservice,
            ),
          ],
        ),
      );
      final controller = SpecForgeController(
        store: projectStore,
        domainCatalogStore: domainStore,
        glossaryStore: _MemoryCompanyGlossaryStore(),
        modelDictionaryStore: _MemoryModelDictionaryStore(),
        enterpriseRateCardStore: _MemoryRateCardStore(),
        aiService: _NoopSpecAiService(),
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        SuperSpecForgeApp(controller: controller, restoreLastProject: true),
      );
      await tester.pumpAndSettle();

      openMenuSection(tester, SpecForgeNavSection.design);
      await tester.pumpAndSettle();
      final promoteLink = find.byKey(
        const ValueKey('nav-link-promote_to_design'),
      );
      await tester.ensureVisible(promoteLink);
      await tester.pumpAndSettle();
      await tester.tap(promoteLink);
      await tester.pumpAndSettle();

      // 1. Objet actif par défaut : Client (liste à gauche, panneau à droite)
      expect(
        find.byKey(const ValueKey('promote-objects-master-list')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('promote-detail-pane-obj_client')),
        findsOneWidget,
      );

      // Affecte Client -> CRM et choisit le service CRM API
      await tester.tap(find.byKey(const ValueKey('promote-domain-obj_client')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('CRM').last);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('promote-service-obj_client')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('CRM API (Service)').last);
      await tester.pumpAndSettle();

      // Sur Client : délie RG-001 et associe RG-002
      final rg1Check = find.byKey(
        const ValueKey('promote-rg-check-obj_client-rule_1'),
      );
      await tester.ensureVisible(rg1Check);
      await tester.pumpAndSettle();
      await tester.tap(rg1Check);
      await tester.pumpAndSettle();
      expect(tester.widget<CheckboxListTile>(rg1Check).value, isFalse);

      final rg2Check = find.byKey(
        const ValueKey('promote-rg-check-obj_client-rule_2'),
      );
      await tester.ensureVisible(rg2Check);
      await tester.pumpAndSettle();
      await tester.tap(rg2Check);
      await tester.pumpAndSettle();
      expect(tester.widget<CheckboxListTile>(rg2Check).value, isTrue);

      // 2. Sélectionne Facture à gauche -> affecte Facturation et crée un service inline
      await tester.tap(find.byKey(const ValueKey('promote-row-obj_facture')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('promote-detail-pane-obj_facture')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey('promote-domain-obj_facture')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Facturation').last);
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('promote-new-service-obj_facture')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('promote-quick-create-service-dialog')),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const ValueKey('promote-new-service-name-field')),
        'Billing API',
      );
      await tester.pump();
      await tester.tap(
        find.byKey(const ValueKey('promote-new-service-save-btn')),
      );
      await tester.pumpAndSettle();

      // Le service créé est automatiquement disponible dans le catalogue et sélectionné
      final billingService = controller.domainCatalog.microservices.firstWhere(
        (s) => s.domainId == 'dom_bill' && s.serviceCode == 'billing-api',
      );

      // 3. Soumission de la promotion
      await tester.tap(find.byKey(const ValueKey('promote-dialog-submit-btn')));
      await tester.pumpAndSettle();

      // Vérifie la mise à jour des RG dans la Spec
      final updatedRules = controller.project!.businessRules;
      expect(
        updatedRules
            .firstWhere((r) => r.id == 'rule_1')
            .targetObjectIds,
        isNot(contains('obj_client')),
      );
      expect(
        updatedRules
            .firstWhere((r) => r.id == 'rule_2')
            .targetObjectIds,
        contains('obj_client'),
      );

      // Vérifie Client dans CRM : serviceId, ruleFingerprints et RG promues (sans polluer Invariants)
      final crmContracts = controller.domainCatalog.domains
          .firstWhere((d) => d.id == 'dom_crm')
          .contracts!;
      final clientEntry = SpecDesignPromoter.findExistingEntry(
        crmContracts,
        'Client',
      )!;
      final clientDetails = crmContracts.details[clientEntry.id]!;
      expect(clientDetails.serviceId, 'svc_crm_api');
      expect(clientDetails.specOrigin?.ruleFingerprints, contains('RG-002'));
      expect(
        clientDetails.specOrigin?.ruleFingerprints,
        isNot(contains('RG-001')),
      );
      expect(
        crmContracts.businessRulesFor(clientEntry).map((r) => r.code),
        ['RG-002'],
      );
      final clientLayer = crmContracts.domainLayerFor(clientEntry);
      expect(clientLayer.invariants, isEmpty);

      // Vérifie Facture dans Facturation : serviceId = Billing API créé inline
      final billContracts = controller.domainCatalog.domains
          .firstWhere((d) => d.id == 'dom_bill')
          .contracts!;
      final factureEntry = SpecDesignPromoter.findExistingEntry(
        billContracts,
        'Facture',
      )!;
      expect(
        billContracts.details[factureEntry.id]?.serviceId,
        billingService.id,
      );
    },
  );

  testWidgets(
    'Modale maître-détail : raccourci groupé Service / Système cible appliqué aux cochés et réinitialisé au changement de domaine',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 920));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final projectStore = _MemorySpecProjectStore()
        ..seed(_sampleReviewProject());
      final domainStore = _MemoryDomainCatalogStore(
        DomainCatalog(
          domains: const [
            FunctionalDomain(id: 'dom_crm', domainCode: 'crm', name: 'CRM'),
            FunctionalDomain(
              id: 'dom_bill',
              domainCode: 'facturation',
              name: 'Facturation',
            ),
          ],
          microservices: const [
            Microservice(
              id: 'svc_crm_api',
              domainId: 'dom_crm',
              serviceCode: 'crm-api',
              name: 'CRM API',
              kind: DomainSystemKind.microservice,
            ),
            Microservice(
              id: 'svc_crm_front',
              domainId: 'dom_crm',
              serviceCode: 'crm-web',
              name: 'CRM Portail Web',
              kind: DomainSystemKind.webFront,
            ),
            Microservice(
              id: 'svc_crm_mobile',
              domainId: 'dom_crm',
              serviceCode: 'crm-mobile',
              name: 'CRM App Mobile',
              kind: DomainSystemKind.mobileApp,
            ),
            Microservice(
              id: 'svc_crm_ext',
              domainId: 'dom_crm',
              serviceCode: 'stripe-ext',
              name: 'Stripe',
              kind: DomainSystemKind.externalApp,
            ),
            Microservice(
              id: 'svc_crm_oss',
              domainId: 'dom_crm',
              serviceCode: 'keycloak',
              name: 'Keycloak',
              kind: DomainSystemKind.openSourceTool,
            ),
            Microservice(
              id: 'svc_crm_bff',
              domainId: 'dom_crm',
              serviceCode: 'crm-bff',
              name: 'CRM BFF',
              kind: DomainSystemKind.bff,
            ),
            Microservice(
              id: 'svc_bill_api',
              domainId: 'dom_bill',
              serviceCode: 'billing-api',
              name: 'Billing API',
              kind: DomainSystemKind.microservice,
            ),
          ],
        ),
      );
      final controller = SpecForgeController(
        store: projectStore,
        domainCatalogStore: domainStore,
        glossaryStore: _MemoryCompanyGlossaryStore(),
        modelDictionaryStore: _MemoryModelDictionaryStore(),
        enterpriseRateCardStore: _MemoryRateCardStore(),
        aiService: _NoopSpecAiService(),
      );
      addTearDown(controller.dispose);
      await controller.initialize(restoreLastProject: true);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => Center(
                child: FilledButton(
                  key: const ValueKey('open-promote-batch-service-btn'),
                  onPressed: () => PromoteBusinessObjectsDialog.show(
                    ctx,
                    controller: controller,
                  ),
                  child: const Text('Ouvrir'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('open-promote-batch-service-btn')),
      );
      await tester.pumpAndSettle();

      // Sans domaine groupé sélectionné, le sélecteur de système groupé est désactivé
      final batchServiceFinder = find.byKey(
        const ValueKey('promote-dialog-batch-service-dropdown'),
      );
      expect(batchServiceFinder, findsOneWidget);
      expect(
        tester.widget<DropdownButton<String?>>(batchServiceFinder).onChanged,
        isNull,
      );

      // Coche Client et Facture
      await tester.tap(find.byKey(const ValueKey('promote-check-obj_client')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('promote-check-obj_facture')));
      await tester.pumpAndSettle();

      // Choisit CRM + CRM API dans la barre d'affectation groupée puis applique aux cochés
      await tester.tap(
        find.byKey(const ValueKey('promote-dialog-batch-domain-dropdown')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('CRM').last);
      await tester.pumpAndSettle();

      expect(
        tester.widget<DropdownButton<String?>>(batchServiceFinder).onChanged,
        isNotNull,
      );
      await tester.tap(batchServiceFinder);
      await tester.pumpAndSettle();
      // Seuls les systèmes back (Service, BFF, Monolithe) sont proposés dans la liste
      expect(find.text('CRM API (Service)'), findsWidgets);
      expect(find.text('CRM BFF (BFF)'), findsWidgets);
      expect(find.text('CRM Portail Web (Front Web)'), findsNothing);
      expect(find.text('CRM App Mobile (App Mobile)'), findsNothing);
      expect(find.text('Stripe (App externe)'), findsNothing);
      expect(find.text('Keycloak (Tools openSource)'), findsNothing);
      await tester.tap(find.text('CRM API (Service)').last);
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('promote-dialog-batch-apply-btn')),
      );
      await tester.pumpAndSettle();

      // Les puces de la liste maître reflètent le domaine + service pour les 2 cochés
      expect(find.text('CRM · CRM API'), findsNWidgets(2));

      // Changer le domaine groupé vers Facturation réinitialise le service groupé à global (null)
      await tester.tap(
        find.byKey(const ValueKey('promote-dialog-batch-domain-dropdown')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Facturation').last);
      await tester.pumpAndSettle();
      expect(
        tester.widget<DropdownButton<String?>>(batchServiceFinder).value,
        isNull,
      );

      // Appliquer avec « Domaine applicatif global (partagé) » nettoie le serviceId
      await tester.tap(
        find.byKey(const ValueKey('promote-dialog-batch-apply-btn')),
      );
      await tester.pumpAndSettle();
      expect(find.text('CRM · CRM API'), findsNothing);
      expect(
        tester
            .widget<DropdownButton<String?>>(
              find.byKey(const ValueKey('promote-service-obj_facture')),
            )
            .value,
        isNull,
      );

      // Choisit Billing API et applique aux cochés puis promeut
      await tester.tap(batchServiceFinder);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Billing API (Service)').last);
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('promote-dialog-batch-apply-btn')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Facturation · Billing API'), findsNWidgets(2));

      await tester.tap(find.byKey(const ValueKey('promote-dialog-submit-btn')));
      await tester.pumpAndSettle();

      final billContracts = controller.domainCatalog.domains
          .firstWhere((d) => d.id == 'dom_bill')
          .contracts!;
      final clientEntry = SpecDesignPromoter.findExistingEntry(
        billContracts,
        'Client',
      )!;
      final factureEntry = SpecDesignPromoter.findExistingEntry(
        billContracts,
        'Facture',
      )!;
      expect(billContracts.details[clientEntry.id]?.serviceId, 'svc_bill_api');
      expect(billContracts.details[factureEntry.id]?.serviceId, 'svc_bill_api');
      expect(
        SpecDesignPromoter.findExistingEntry(billContracts, 'NoteInterne'),
        isNull,
      );
    },
  );

  testWidgets(
    'Page dédiée « Promouvoir les objets métier » : inspecte le détail complet d’un objet (arbre, inspecteur attribut/sous-attribut, exemples JSON) et revient au menu Spec',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1480, 940));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final now = DateTime.utc(2026, 9, 1);
      final detailedProject = SpecForgeProject(
        id: 'proj_detail_inspect',
        name: 'RCU v2',
        initialIdea: 'Référentiel client unifié',
        createdAt: now,
        updatedAt: now,
        businessObjects: [
          BusinessObjectSpec(
            id: 'obj_client',
            name: 'Client',
            technicalName: 'Client',
            description: 'Client B2B principal',
            aggregateRoot: true,
            attributes: [
              BusinessAttribute(
                id: 'attr_id',
                name: 'id',
                type: BusinessAttributeType.uuid,
                required: true,
                unique: true,
              ),
              BusinessAttribute(
                id: 'attr_adresse',
                name: 'adresse',
                type: BusinessAttributeType.object,
                description: 'Adresse postale principale',
                children: [
                  BusinessAttribute(
                    id: 'attr_ville',
                    name: 'ville',
                    type: BusinessAttributeType.string,
                    required: true,
                    description: 'Commune de résidence',
                  ),
                ],
              ),
            ],
            relations: [
              BusinessRelation(
                id: 'rel_1',
                name: 'factures',
                targetObjectId: 'obj_facture',
                cardinality: BusinessRelationCardinality.oneToMany,
                description: 'Factures émises pour ce client',
              ),
            ],
            lifecycleStates: [
              LifecycleState(
                name: 'PROSPECT',
                label: 'Prospect',
                isInitial: true,
              ),
              LifecycleState(
                name: 'ACTIF',
                label: 'Actif',
              ),
            ],
            lifecycleTransitions: [
              LifecycleTransition(
                id: 'tr_1',
                fromState: 'PROSPECT',
                toState: 'ACTIF',
                trigger: 'Validation KYC',
              ),
            ],
          ),
          BusinessObjectSpec(
            id: 'obj_facture',
            name: 'Facture',
            technicalName: 'Facture',
            description: 'Facture émise au client',
            aggregateRoot: true,
            attributes: [
              BusinessAttribute(
                id: 'attr_fac_id',
                name: 'id',
                type: BusinessAttributeType.uuid,
                required: true,
              ),
              BusinessAttribute(
                id: 'attr_montant',
                name: 'montantTtc',
                type: BusinessAttributeType.number,
                required: true,
                description: 'Montant toutes taxes comprises',
              ),
            ],
          ),
        ],
      );

      final projectStore = _MemorySpecProjectStore()..seed(detailedProject);
      final domainStore = _MemoryDomainCatalogStore(
        DomainCatalog(
          domains: const [
            FunctionalDomain(id: 'dom_crm', domainCode: 'crm', name: 'CRM'),
          ],
        ),
      );
      final controller = SpecForgeController(
        store: projectStore,
        domainCatalogStore: domainStore,
        glossaryStore: _MemoryCompanyGlossaryStore(),
        modelDictionaryStore: _MemoryModelDictionaryStore(),
        enterpriseRateCardStore: _MemoryRateCardStore(),
        aiService: _NoopSpecAiService(),
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        SuperSpecForgeApp(controller: controller, restoreLastProject: true),
      );
      await tester.pumpAndSettle();

      openMenuSection(tester, SpecForgeNavSection.design);
      await tester.pumpAndSettle();
      // 1. La carte est renommée « Dispatcher les objets métier » et ouvre une vraie page
      final promoteLink = find.byKey(
        const ValueKey('nav-link-promote_to_design'),
      );
      expect(
        find.descendant(
          of: promoteLink,
          matching: find.text('Dispatcher les objets métier'),
        ),
        findsOneWidget,
      );
      await tester.ensureVisible(promoteLink);
      await tester.pumpAndSettle();
      await tester.tap(promoteLink);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('promote-business-objects-view')),
        findsOneWidget,
      );
      expect(find.byType(Dialog), findsNothing);
      expect(breadcrumbOf(tester), endsWith('Dispatcher les objets métier'));

      // 2. Bascule sur l'onglet « Détail de l’objet » (arbre + BusinessObjectInspectorPane en lecture seule)
      await tester.tap(
        find.byKey(const ValueKey('promote-tab-object-detail')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('promote-object-tree-pane')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('promote-obj-inspector-obj_client')),
        findsOneWidget,
      );
      // Vérifie que l'inspecteur est en lecture seule (aucun bouton Ajouter / Modifier / Supprimer)
      expect(find.byKey(const ValueKey('spec-objects-add-attr')), findsNothing);
      expect(find.textContaining('Relations (1)'), findsOneWidget);
      // Le cycle de vie est plus bas dans l'inspecteur défilant.
      final inspector = find.byKey(
        const ValueKey('promote-obj-inspector-obj_client'),
      );
      await tester.drag(inspector, const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(find.textContaining('Cycle de vie (2 états)'), findsOneWidget);
      await tester.drag(inspector, const Offset(0, 300));
      await tester.pumpAndSettle();

      // 3. Clique sur l'attribut « adresse » dans l'inspecteur pour ouvrir AttributeInspectorPane
      final adresseInInspector = find.descendant(
        of: find.byKey(const ValueKey('promote-obj-inspector-obj_client')),
        matching: find.text('adresse'),
      );
      await tester.ensureVisible(adresseInInspector);
      await tester.pumpAndSettle();
      await tester.tap(adresseInInspector);
      await tester.pumpAndSettle();

      expect(
        find.byKey(
          const ValueKey('promote-attr-inspector-obj_client-attr_adresse'),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Sous-attributs (1)'), findsOneWidget);

      // 4. Descend dans le sous-attribut « ville » puis revient à l'objet racine
      final villeTile = find.descendant(
        of: find.byKey(
          const ValueKey('promote-attr-inspector-obj_client-attr_adresse'),
        ),
        matching: find.textContaining('ville'),
      );
      await tester.ensureVisible(villeTile);
      await tester.pumpAndSettle();
      await tester.tap(villeTile);
      await tester.pumpAndSettle();

      expect(
        find.byKey(
          const ValueKey(
            'promote-attr-inspector-obj_client-attr_adresse.attr_ville',
          ),
        ),
        findsOneWidget,
      );
      expect(find.text('Commune de résidence'), findsOneWidget);

      // Retour à l'objet racine via l'en-tête de l'arbre
      await tester.tap(
        find.byKey(const ValueKey('promote-object-tree-root-obj_client')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('promote-obj-inspector-obj_client')),
        findsOneWidget,
      );

      // 5. Bascule sur l'onglet « Exemples JSON » et vérifie la validation JSON Schema
      await tester.tap(
        find.byKey(const ValueKey('promote-tab-object-examples')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('promote-object-examples-obj_client')),
        findsOneWidget,
      );
      expect(find.text('JSON Schema valide'), findsOneWidget);

      // 6. Changer d'objet dans la liste maître met à jour la vue Exemples JSON
      await tester.tap(find.byKey(const ValueKey('promote-row-obj_facture')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('promote-object-examples-obj_facture')),
        findsOneWidget,
      );

      // 7. Retour au menu Spec via le bouton retour de l'AppBar
      await tester.tap(find.byTooltip('Retour à Concevoir'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('nav-section-title')),
        findsOneWidget,
      );
    },
  );
}
