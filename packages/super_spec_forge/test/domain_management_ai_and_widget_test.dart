import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

class _MemorySpecProjectStore extends SpecProjectStore {
  _MemorySpecProjectStore() : super(Directory('memory_dom_chat'));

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
  _MemoryDomainCatalogStore([DomainCatalog? initial])
    : _catalog = initial ?? DomainCatalog.empty,
      super(Directory('memory_dom_chat'));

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
  _MemoryCompanyGlossaryStore() : super(Directory('memory_dom_chat'));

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
  _MemoryModelDictionaryStore() : super(Directory('memory_dom_chat'));

  @override
  Future<BusinessObjectModelPreferences> load() async =>
      BusinessObjectModelPreferences.defaults;

  @override
  Future<void> save(BusinessObjectModelPreferences preferences) async {}
}

class _MemoryEnterpriseRateCardStore extends EnterpriseRateCardStore {
  _MemoryEnterpriseRateCardStore() : super(Directory('memory_dom_chat'));

  @override
  Future<EnterpriseRateCard> load() async => EnterpriseRateCard.defaults;

  @override
  Future<void> save(EnterpriseRateCard card) async {}
}

class _MemoryAdrCatalogStore extends AdrCatalogStore {
  _MemoryAdrCatalogStore() : super(Directory('memory_dom_chat'));

  @override
  Future<AdrCatalog> loadCatalog() async => AdrCatalog.empty;

  @override
  Future<void> saveCatalog(AdrCatalog catalog) async {}

  @override
  Future<List<SpecChatMessage>> loadChatMessages() async => const [];

  @override
  Future<void> saveChatMessages(List<SpecChatMessage> messages) async {}
}

class _FakeDomainManagementAiService implements SpecAiService {
  _FakeDomainManagementAiService(this.responses);

  final List<Map<String, Object?>> responses;
  final List<String> prompts = <String>[];
  int _index = 0;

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
    prompts.add(prompt);
    final response = responses[_index < responses.length ? _index++ : 0];
    final payload = jsonEncode(response);
    yield GeminiStreamEvent(
      deltaText: payload,
      accumulatedText: payload,
      isDone: true,
      usedContextCache: false,
    );
  }
}

void main() {
  group('DomainCatalog.domainsChat & DomainCatalogStore', () {
    test('persiste et recharge domains_chat.json puis le supprime au vidage', () async {
      final tempDir = await Directory.systemTemp.createTemp('domains_chat_');
      addTearDown(() => tempDir.delete(recursive: true));

      final store = DomainCatalogStore(tempDir);
      final initial = DomainCatalog(
        domains: const [
          FunctionalDomain(
            id: 'dom_clients',
            domainCode: 'clients',
            name: 'Clients',
          ),
        ],
        domainsChat: [
          SpecChatMessage(
            id: 'm1',
            isUser: true,
            text: 'Audite les domaines applicatifs',
          ),
          SpecChatMessage(
            id: 'm2',
            isUser: false,
            text: 'Voici mon analyse des domaines.',
            appliedPatchSummary: 'Domaines applicatifs (+1 domaine(s))',
          ),
        ],
      );

      // Round-trip JSON direct
      final fromJson = DomainCatalog.fromJson(initial.toJson());
      expect(fromJson.domainsChat, hasLength(2));
      expect(fromJson.domainsChat.last.appliedPatchSummary, 'Domaines applicatifs (+1 domaine(s))');

      // Persistance v2 dans domains/domains_chat.json
      await store.save(initial);
      expect(await store.domainsChatFile.exists(), isTrue);

      final reloaded = await store.load();
      expect(reloaded.domainsChat, hasLength(2));
      expect(reloaded.domainsChat.first.text, 'Audite les domaines applicatifs');

      // Nettoyage du fichier quand le chat est vidé
      await store.save(reloaded.copyWith(domainsChat: const []));
      expect(await store.domainsChatFile.exists(), isFalse);
    });
  });

  group('DomainManagementAiAgent.applyPatch', () {
    test('crée, renomme en préservant les artefacts, scinde et déplace systèmes & BC', () {
      final vo = ValueObjectSpec(
        id: 'vo_email',
        technicalName: 'EmailAddress',
        name: 'Adresse Email',
        description: 'Email normalisé',
      );
      final baseCatalog = DomainCatalog(
        domains: [
          FunctionalDomain(
            id: 'dom_core',
            domainCode: 'clients-identite',
            name: 'Clients & Identité',
            description: 'Domaine initial trop large',
            valueObjects: [vo],
          ),
        ],
        microservices: [
          Microservice(
            id: 'svc_crm',
            domainId: 'dom_core',
            serviceCode: 'crm-api',
            name: 'CRM API',
            kind: DomainSystemKind.microservice,
            capabilities: [
              SystemCapability(
                id: 'cap_1',
                code: 'cap-crm',
                name: 'Sync identité',
                linkedSystemIds: const ['svc_iam'],
              ),
            ],
          ),
          const Microservice(
            id: 'svc_iam',
            domainId: 'dom_core',
            serviceCode: 'keycloak-iam',
            name: 'Keycloak IAM',
            kind: DomainSystemKind.openSourceTool,
            vendor: 'Keycloak',
          ),
        ],
        boundedContexts: [
          BoundedContext(
            id: 'bc_iam',
            domainId: 'dom_core',
            code: 'bc-iam',
            name: 'Identité & Accès',
          ),
        ],
      );

      final result = DomainManagementAiAgent.applyPatch(
        baseCatalog,
        patch: <String, Object?>{
          'domains': <Object?>[
            <String, Object?>{
              'id': 'dom_core',
              'domainCode': 'referentiel-clients',
              'name': 'Référentiel Clients',
              'description': 'Comptes clients et KYC',
            },
            <String, Object?>{
              'domainCode': 'identite-acces',
              'name': 'Identité & Accès',
              'description': 'SSO, OIDC et gestion des habilitations',
            },
          ],
          'moveSystems': <Object?>[
            <String, Object?>{
              'systemId': 'keycloak-iam',
              'targetDomain': 'identite-acces',
            },
          ],
          'moveBoundedContexts': <Object?>[
            <String, Object?>{
              'boundedContextId': 'bc-iam',
              'targetDomain': 'identite-acces',
            },
          ],
          'environments': <Object?>[
            <String, Object?>{
              'domain': 'identite-acces',
              'environmentCode': 'dev',
              'name': 'Développement',
            },
          ],
        },
      );

      expect(result.hasChanges, isTrue);
      expect(result.addedDomains, 1);
      expect(result.updatedDomains, 1);
      expect(result.movedSystems, 1);
      expect(result.movedBoundedContexts, 1);
      expect(result.addedEnvironments, 1);

      final renamed = result.catalog.domains.firstWhere(
        (d) => d.id == 'dom_core',
      );
      expect(renamed.domainCode, 'referentiel-clients');
      expect(renamed.valueObjects, [vo]);

      final newDomain = result.catalog.domains.firstWhere(
        (d) => d.domainCode == 'identite-acces',
      );
      final movedIam = result.catalog.microservices.firstWhere(
        (s) => s.id == 'svc_iam',
      );
      expect(movedIam.domainId, newDomain.id);

      // Le lien inter-domaine dans les capabilities est nettoyé pour rester valide.
      final crm = result.catalog.microservices.firstWhere(
        (s) => s.id == 'svc_crm',
      );
      expect(crm.capabilities.single.linkedSystemIds, isEmpty);

      expect(
        result.catalog.boundedContexts.single.domainId,
        newDomain.id,
      );
      expect(
        result.catalog.environments.single.domainId,
        newDomain.id,
      );
    });

    test('fusionne deux domaines sans perte de systèmes, envs, configs, BC ni capabilities', () {
      final voSupport = ValueObjectSpec(
        id: 'vo_ticket',
        technicalName: 'TicketNumber',
        name: 'Numéro de ticket',
      );
      final baseCatalog = DomainCatalog(
        domains: [
          const FunctionalDomain(
            id: 'dom_target',
            domainCode: 'espace-acheteur',
            name: 'Espace Acheteur',
          ),
          FunctionalDomain(
            id: 'dom_source',
            domainCode: 'support-bo',
            name: 'Support & Back-office',
            valueObjects: [voSupport],
          ),
        ],
        environments: const [
          LogicalEnvironment(
            id: 'env_t_dev',
            domainId: 'dom_target',
            environmentCode: 'dev',
            name: 'Dev Acheteur',
          ),
          LogicalEnvironment(
            id: 'env_s_dev',
            domainId: 'dom_source',
            environmentCode: 'dev',
            name: 'Dev Support',
          ),
        ],
        microservices: const [
          Microservice(
            id: 'svc_s_bo',
            domainId: 'dom_source',
            serviceCode: 'backoffice-web',
            name: 'Back-office Web',
            kind: DomainSystemKind.webFront,
          ),
        ],
        configurationEntries: const [
          ConfigurationEntry(
            id: 'cfg_1',
            domainId: 'dom_source',
            environmentId: 'env_s_dev',
            microserviceId: 'svc_s_bo',
            configKey: 'SUPPORT_API_URL',
            entryType: ConfigurationEntryType.plainVariable,
            plainValue: 'https://support.dev.local',
          ),
        ],
        boundedContexts: [
          BoundedContext(
            id: 'bc_support',
            domainId: 'dom_source',
            code: 'bc-sup',
            name: 'Support Client',
          ),
        ],
        enterpriseCapabilities: [
          EnterpriseCapability(
            id: 'ecap_1',
            code: 'cap-assist',
            name: 'Assistance Client',
            linkedDomainIds: const ['dom_source'],
          ),
        ],
      );

      final result = DomainManagementAiAgent.applyPatch(
        baseCatalog,
        patch: <String, Object?>{
          'mergeDomains': <Object?>[
            <String, Object?>{
              'sourceDomain': 'support-bo',
              'targetDomain': 'espace-acheteur',
            },
          ],
        },
      );

      expect(result.mergedDomains, 1);
      expect(result.catalog.domains.map((d) => d.id), ['dom_target']);
      expect(result.catalog.domains.single.valueObjects, [voSupport]);
      expect(result.catalog.microservices.single.domainId, 'dom_target');
      expect(result.catalog.environments, hasLength(2));
      expect(
        result.catalog.environments.every((e) => e.domainId == 'dom_target'),
        isTrue,
      );
      expect(result.catalog.configurationEntries.single.domainId, 'dom_target');
      expect(result.catalog.boundedContexts.single.domainId, 'dom_target');
      expect(
        result.catalog.enterpriseCapabilities.single.linkedDomainIds,
        ['dom_target'],
      );
    });

    test('refuse la suppression d’un domaine non vide et autorise la suppression d’un domaine vide', () {
      final catalog = DomainCatalog(
        domains: const [
          FunctionalDomain(
            id: 'dom_non_empty',
            domainCode: 'non-vide',
            name: 'Non vide',
          ),
          FunctionalDomain(
            id: 'dom_empty',
            domainCode: 'vide',
            name: 'Domaine vide',
          ),
        ],
        microservices: const [
          Microservice(
            id: 'svc_1',
            domainId: 'dom_non_empty',
            serviceCode: 'svc-one',
            name: 'Service Un',
          ),
        ],
      );

      expect(
        () => DomainManagementAiAgent.applyPatch(
          catalog,
          patch: const <String, Object?>{
            'removeDomains': <Object?>['non-vide'],
          },
        ),
        throwsFormatException,
      );

      final removed = DomainManagementAiAgent.applyPatch(
        catalog,
        patch: const <String, Object?>{
          'removeDomains': <Object?>['vide'],
        },
      );
      expect(removed.removedDomains, 1);
      expect(removed.catalog.domains.map((d) => d.id), ['dom_non_empty']);
    });
  });

  group('DomainManagementView + DomainManagementChatPane', () {
    testWidgets(
      'affiche le chat IA à gauche, permet de le replier/déplier et applique les modifications de domaines',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final fakeAi = _FakeDomainManagementAiService([
          <String, Object?>{
            'message':
                'J’ai enrichi le domaine Support & Back-office avec son portail back-office et créé le domaine Analytics.',
            'askUser': null,
            'specPatch': <String, Object?>{
              'domains': <Object?>[
                <String, Object?>{
                  'domainCode': 'analytics-reporting',
                  'name': 'Analytics & Reporting',
                  'description': 'Tableaux de bord et pilotage des usages.',
                },
              ],
              'systems': <Object?>[
                <String, Object?>{
                  'domain': 'support-back-office',
                  'serviceCode': 'backoffice-web',
                  'name': 'Back-office Support Web',
                  'kind': 'webFront',
                  'description': 'Interface opérateur pour le support client.',
                },
              ],
            },
          },
          <String, Object?>{
            'message': 'Périmètre confirmé.',
            'askUser': null,
            'specPatch': <String, Object?>{
              'environments': [
                {'environmentCode': 'recette', 'name': 'Recette ciblée'},
              ],
            },
          },
        ]);

        final initialCatalog = DomainCatalog(
          domains: const [
            FunctionalDomain(
              id: 'dom_support',
              domainCode: 'support-back-office',
              name: 'Support & Back-office',
              description: 'Aide en ligne et back-office.',
            ),
          ],
        );

        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(initialCatalog),
          glossaryStore: _MemoryCompanyGlossaryStore(),
          modelDictionaryStore: _MemoryModelDictionaryStore(),
          enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
          adrCatalogStore: _MemoryAdrCatalogStore(),
          aiService: fakeAi,
        );
        addTearDown(controller.dispose);
        await controller.updateDomainCatalog(initialCatalog);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: DomainManagementView(
                controller: controller,
                initialDomainId: 'dom_support',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Le panneau de chat IA est bien visible à gauche.
        expect(
          find.byKey(const ValueKey('domain-management-chat-pane')),
          findsOneWidget,
        );
        expect(find.text('Architecte Domaines'), findsOneWidget);
        expect(find.text('Focus : Support & Back-office'), findsOneWidget);
        expect(find.byType(Checkbox), findsNothing);

        // Repli puis ré-ouverture du panneau de chat.
        await tester.tap(
          find.byKey(const ValueKey('domain-management-chat-collapse')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('domain-management-chat-collapsed')),
          findsOneWidget,
        );

        await tester.tap(
          find.byKey(const ValueKey('domain-management-chat-expand-btn')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('domain-management-chat-pane')),
          findsOneWidget,
        );

        // Envoi d'une demande au chat IA.
        await tester.enterText(
          find.byKey(const ValueKey('domain-management-chat-input')),
          'Ajoute un domaine Analytics et le front back-office dans Support',
        );
        await tester.tap(
          find.byKey(const ValueKey('domain-management-chat-send')),
        );
        await tester.pumpAndSettle();

        expect(fakeAi.prompts, hasLength(1));
        expect(fakeAi.prompts.single, contains('support-back-office'));
        expect(controller.domainCatalog.domains, hasLength(2));
        expect(
          find.text('Analytics & Reporting'),
          findsOneWidget,
        );
        expect(
          controller.domainCatalog.microservices
              .where((s) => s.domainId == 'dom_support')
              .map((s) => s.serviceCode),
          ['backoffice-web'],
        );
        expect(controller.domainManagementChatMessages, hasLength(2));

        // Ouverture du dialogue d'inspection du contexte IA.
        await tester.tap(
          find.byKey(const ValueKey('domain-management-chat-context-btn')),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('Architecte Domaines Applicatifs'), findsWidgets);
        Navigator.of(
          tester.element(find.byType(DomainManagementView)),
        ).pop();
        await tester.pumpAndSettle();

        // Effacement de l'historique du chat.
        await tester.tap(
          find.byKey(const ValueKey('domain-management-chat-clear')),
        );
        await tester.pumpAndSettle();
        expect(controller.domainManagementChatMessages, isEmpty);

        final analytics = find.ancestor(
          of: find.text('Analytics & Reporting'),
          matching: find.byType(ListTile),
        );
        final analyticsFocus = find.descendant(
          of: analytics,
          matching: find.byIcon(Icons.center_focus_weak_outlined),
        );
        final support = find.byKey(const ValueKey('domain-item-dom_support'));
        await tester.tap(analyticsFocus);
        await tester.pumpAndSettle();
        expect(tester.widget<ListTile>(support).selected, isTrue);
        expect(
          find.text('Focus IA (1)'),
          findsOneWidget,
        );

        await tester.tap(
          find.descendant(
            of: support,
            matching: find.byIcon(Icons.center_focus_weak_outlined),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: analytics,
            matching: find.text('Analytics & Reporting'),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.widget<ListTile>(analytics).selected, isTrue);
        expect(find.textContaining('Focus IA (2)'), findsOneWidget);

        await tester.tap(
          find.descendant(
            of: analytics,
            matching: find.byIcon(Icons.center_focus_strong_rounded),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('domain-management-chat-context-btn')),
        );
        await tester.pumpAndSettle();
        final preview = tester.widget<SelectableText>(
          find.byKey(const ValueKey('spec-ai-context-content')),
        );
        const directive = 'PÉRIMÈTRE ACTUEL DU FOCUS IA';
        final previewText = preview.textSpan!.toPlainText();
        expect(directive.allMatches(previewText), hasLength(1));
        expect(
          previewText,
          contains('- Support & Back-office (id: dom_support)'),
        );
        await tester.tap(
          find.byKey(const ValueKey('spec-ai-context-close-btn')),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('domain-management-chat-quick-0')),
        );
        await tester.pumpAndSettle();
        expect(fakeAi.prompts, hasLength(2));
        expect(
          fakeAi.prompts.last,
          contains(
            'prioritaire sur la fiche affichée) :\n'
            '- Support & Back-office (id: dom_support)\n'
            'Limite le travail',
          ),
        );
        expect(
          controller.domainCatalog.environments.single.domainId,
          'dom_support',
        );

        await tester.tap(find.text('Tout retirer'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Focus IA ('), findsNothing);
        expect(find.text('Focus : Analytics & Reporting'), findsOneWidget);
      },
    );

    testWidgets(
      'affiche le nombre d’éléments contenu dans chaque onglet (Environnements, Applicatifs, Audit, ADR)',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final now = DateTime.utc(2026, 6, 1, 10, 0);
        final initialCatalog = DomainCatalog(
          domains: const [
            FunctionalDomain(
              id: 'dom_clients',
              domainCode: 'clients',
              name: 'Clients',
            ),
            FunctionalDomain(
              id: 'dom_empty',
              domainCode: 'vide',
              name: 'Domaine Vide',
            ),
          ],
          environments: const [
            LogicalEnvironment(
              id: 'env_dev',
              domainId: 'dom_clients',
              environmentCode: 'dev',
              name: 'Développement',
            ),
            LogicalEnvironment(
              id: 'env_prod',
              domainId: 'dom_clients',
              environmentCode: 'prod',
              name: 'Production',
            ),
          ],
          microservices: const [
            Microservice(
              id: 'svc_api',
              domainId: 'dom_clients',
              serviceCode: 'clients-api',
              name: 'Clients API',
            ),
            Microservice(
              id: 'svc_front',
              domainId: 'dom_clients',
              serviceCode: 'clients-web',
              name: 'Portail Clients',
              kind: DomainSystemKind.webFront,
            ),
            Microservice(
              id: 'svc_ext',
              domainId: 'dom_clients',
              serviceCode: 'crm-b2b',
              name: 'CRM B2B',
              kind: DomainSystemKind.externalApp,
            ),
          ],
          auditLog: [
            AuditLogEntry(
              id: 'audit_1',
              recordedAt: now,
              actorUsername: 'alice',
              domainId: 'dom_clients',
              actionType: DomainAuditAction.create,
              details: 'Création du domaine Clients',
            ),
            AuditLogEntry(
              id: 'audit_2',
              recordedAt: now.add(const Duration(minutes: 5)),
              actorUsername: 'bob',
              domainId: 'dom_clients',
              actionType: DomainAuditAction.update,
              details: 'Ajout applicatif',
            ),
          ],
        );

        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(initialCatalog),
          glossaryStore: _MemoryCompanyGlossaryStore(),
          modelDictionaryStore: _MemoryModelDictionaryStore(),
          enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
          adrCatalogStore: _MemoryAdrCatalogStore(),
          aiService: _FakeDomainManagementAiService(const []),
        );
        addTearDown(controller.dispose);
        await controller.updateDomainCatalog(initialCatalog);
        await controller.upsertAdr(
          ArchitectureDecisionRecord(
            id: 'adr_dom_1',
            number: 1,
            title: 'Identifiant client UUIDv7',
            scope: AdrScope.domain,
            domainId: 'dom_clients',
            status: AdrStatus.accepted,
            createdAt: now,
            updatedAt: now,
          ),
        );
        await controller.upsertAdr(
          ArchitectureDecisionRecord(
            id: 'adr_ws_1',
            number: 2,
            title: 'OIDC transverse',
            scope: AdrScope.workspace,
            status: AdrStatus.accepted,
            createdAt: now,
            updatedAt: now,
          ),
        );
        // Un ADR workspace simplement proposé n'est pas listé dans l'onglet ADR d'un domaine.
        await controller.upsertAdr(
          ArchitectureDecisionRecord(
            id: 'adr_ws_proposed',
            number: 3,
            title: 'Proposition non retenue',
            scope: AdrScope.workspace,
            status: AdrStatus.proposed,
            createdAt: now,
            updatedAt: now,
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: DomainManagementView(
                controller: controller,
                initialDomainId: 'dom_clients',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: find.byKey(const ValueKey('domain-tab-environments-count')),
            matching: find.text('2'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('domain-tab-services-count')),
            matching: find.text('3'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('domain-tab-audit-count')),
            matching: find.text('2'),
          ),
          findsOneWidget,
        );
        // 1 ADR propre au domaine + 1 ADR transverse accepté = 2 éléments dans l'onglet ADR.
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('domain-tab-adr-count')),
            matching: find.text('2'),
          ),
          findsOneWidget,
        );

        expect(
          tester.widget<TabBar>(find.byType(TabBar)).tabs.map((tab) => tab.key),
          const [
            ValueKey('domain-tab-services'),
            ValueKey('domain-tab-delivered'),
            ValueKey('domain-tab-audit'),
            ValueKey('domain-tab-adr'),
            ValueKey('domain-tab-environments'),
          ],
        );
        expect(
          find.byKey(const ValueKey('domain-applicatifs-list')),
          findsOneWidget,
        );

        await tester.ensureVisible(
          find.byKey(const ValueKey('domain-tab-audit')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('domain-tab-audit')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('domain-audit-list')), findsOneWidget);

        await tester.ensureVisible(
          find.byKey(const ValueKey('domain-tab-adr')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('domain-tab-adr')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('domain-adr-list')), findsOneWidget);

        await tester.ensureVisible(
          find.byKey(const ValueKey('domain-tab-environments')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('domain-tab-environments')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('domain-environments-list')),
          findsOneWidget,
        );

        // Changement vers un domaine vide : les compteurs s'actualisent (y compris 0).
        await tester.tap(find.byKey(const ValueKey('domain-item-dom_empty')));
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: find.byKey(const ValueKey('domain-tab-environments-count')),
            matching: find.text('0'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('domain-tab-services-count')),
            matching: find.text('0'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('domain-tab-audit-count')),
            matching: find.text('0'),
          ),
          findsOneWidget,
        );
        // L'ADR transverse accepté reste applicable et visible dans l'onglet ADR.
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('domain-tab-adr-count')),
            matching: find.text('1'),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'poignée split maître-détail redimensionne la liste des domaines et réinitialise sur double-clic',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final initialCatalog = DomainCatalog(
          domains: const [
            FunctionalDomain(
              id: 'dom_a',
              domainCode: 'domaine-alpha',
              name: 'Domaine Alpha',
            ),
          ],
        );

        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(initialCatalog),
          glossaryStore: _MemoryCompanyGlossaryStore(),
          modelDictionaryStore: _MemoryModelDictionaryStore(),
          enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
          adrCatalogStore: _MemoryAdrCatalogStore(),
          aiService: _FakeDomainManagementAiService(const []),
        );
        addTearDown(controller.dispose);
        await controller.updateDomainCatalog(initialCatalog);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: DomainManagementView(
                controller: controller,
                initialDomainId: 'dom_a',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final masterPane = find.byKey(
          const ValueKey('domain-management-master-pane'),
        );
        final splitHandle = find.byKey(
          const ValueKey('domain-management-master-split-handle'),
        );
        expect(masterPane, findsOneWidget);
        expect(splitHandle, findsOneWidget);

        final initialWidth = tester.getSize(masterPane).width;
        expect(initialWidth, closeTo(340.0, 0.5));

        await tester.drag(splitHandle, const Offset(90, 0));
        await tester.pumpAndSettle();

        final expandedWidth = tester.getSize(masterPane).width;
        expect(expandedWidth, greaterThan(initialWidth + 50));
        expect(
          controller.panelWidth(
            SpecForgeController.domainManagementMasterPanelKey,
          ),
          closeTo(expandedWidth, 0.5),
        );

        // Réduction jusqu'à la largeur minimale sans débordement.
        await tester.drag(splitHandle, const Offset(-350, 0));
        await tester.pumpAndSettle();
        final shrunkWidth = tester.getSize(masterPane).width;
        expect(shrunkWidth, closeTo(200.0, 0.5));

        // Double-clic : réinitialise la largeur par défaut et supprime la préférence.
        await tester.tap(splitHandle);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tap(splitHandle);
        await tester.pumpAndSettle();

        expect(
          tester.getSize(masterPane).width,
          closeTo(initialWidth, 0.5),
        );
        expect(
          controller.panelWidth(
            SpecForgeController.domainManagementMasterPanelKey,
          ),
          isNull,
        );
      },
    );
  });
}
