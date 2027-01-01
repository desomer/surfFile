import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/main.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

class _MemorySpecProjectStore extends SpecProjectStore {
  _MemorySpecProjectStore() : super(Directory('memory_security_store'));

  final Map<String, SpecForgeProject> _projects = <String, SpecForgeProject>{};
  String? _lastActiveId;

  void seedProject(SpecForgeProject project) {
    project.validate();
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
  Future<List<SpecProjectSummary>> listProjects() async =>
      const <SpecProjectSummary>[];

  @override
  Future<String?> getLastActiveProjectId() async => _lastActiveId;

  @override
  Future<void> setLastActiveProjectId(String? projectId) async {
    _lastActiveId = projectId;
  }
}

class _MemoryDomainCatalogStore extends DomainCatalogStore {
  _MemoryDomainCatalogStore() : super(Directory('memory_security_store'));

  DomainCatalog _catalog = DomainCatalog.empty;

  @override
  Future<DomainCatalog> load() async => _catalog;

  @override
  Future<void> save(DomainCatalog catalog) async {
    _catalog = catalog;
  }
}

class _MemoryCompanyGlossaryStore extends CompanyGlossaryStore {
  _MemoryCompanyGlossaryStore() : super(Directory('memory_security_store'));

  CompanyGlossary _glossary = CompanyGlossary.empty;
  List<SpecChatMessage> _chat = const <SpecChatMessage>[];

  @override
  Future<CompanyGlossary> loadGlossary() async => _glossary;

  @override
  Future<void> saveGlossary(CompanyGlossary glossary) async {
    _glossary = glossary;
  }

  @override
  Future<List<SpecChatMessage>> loadChatMessages() async => _chat;

  @override
  Future<void> saveChatMessages(List<SpecChatMessage> messages) async {
    _chat = List<SpecChatMessage>.unmodifiable(messages);
  }
}

class _MemoryModelDictionaryStore extends ModelDictionaryStore {
  _MemoryModelDictionaryStore() : super(Directory('memory_security_store'));

  BusinessObjectModelPreferences _prefs =
      BusinessObjectModelPreferences.defaults;

  @override
  Future<BusinessObjectModelPreferences> load() async => _prefs;

  @override
  Future<void> save(BusinessObjectModelPreferences prefs) async {
    _prefs = prefs;
  }
}

class _MemoryEnterpriseRateCardStore extends EnterpriseRateCardStore {
  _MemoryEnterpriseRateCardStore() : super(Directory('memory_security_store'));

  EnterpriseRateCard _card = EnterpriseRateCard.defaults;

  @override
  Future<EnterpriseRateCard> load() async => _card;

  @override
  Future<void> save(EnterpriseRateCard card) async {
    _card = card;
  }
}


NonFunctionalRequirement _enf(String code, String title) =>
    NonFunctionalRequirement(
      id: code.toLowerCase(),
      code: code,
      category: NonFunctionalCategory.security,
      title: title,
    );

SpecForgeProject _project({
  SpecPortfolioStatus secondStatus = SpecPortfolioStatus.draft,
  String domainId = '',
}) {
  final now = DateTime.utc(2026);
  return SpecForgeProject(
    id: 'proj_security',
    name: 'Portail client',
    initialIdea: 'Portail client',
    createdAt: now,
    updatedAt: now,
    activeFeatureId: 'f1',
    initiatives: <SpecInitiative>[
      SpecInitiative(
        id: 'i1',
        code: 'INIT-01',
        name: 'Socle',
        features: <SpecFeatureSpec>[
          SpecFeatureSpec(
            id: 'f1',
            code: 'FEAT-01',
            name: 'Compte',
            cahierDesCharges: SpecCahierDesCharges(
              nonFunctionalRequirements: [
                _enf('ENF-007', 'Connexion par SSO'),
                _enf('ENF-002', 'Contrôle du stock et chiffre d’affaires'),
              ],
            ),
            businessObjects: [
              BusinessObjectSpec(
                id: 'client',
                name: 'Client',
                technicalName: 'Client',
                attributes: [
                  BusinessAttribute(id: 'a1', name: 'nom'),
                  BusinessAttribute(
                    id: 'a2',
                    name: 'contact',
                    type: BusinessAttributeType.object,
                    children: [BusinessAttribute(id: 'a3', name: 'dateNaissance')],
                  ),
                ],
              ),
            ],
            impactAnalysis: domainId.isEmpty
                ? null
                : ImpactAnalysisSpec(
                    findings: [
                      ImpactFindingSpec(
                        id: 'imp',
                        code: 'IMP-001',
                        targetKind: ImpactTargetKind.domain,
                        targetId: domainId,
                        targetName: 'Ventes',
                        targetDomainId: domainId,
                      ),
                    ],
                  ),
          ),
          SpecFeatureSpec(
            id: 'f2',
            code: 'FEAT-02',
            name: 'Ancien espace',
            status: secondStatus,
            cahierDesCharges: SpecCahierDesCharges(
              nonFunctionalRequirements: [_enf('ENF-001', 'Journal d’audit')],
            ),
          ),
        ],
      ),
    ],
  );
}

SecurityControlStatus _statusOf(
  SpecForgeProject project,
  SecurityControl control,
) => SecurityByDesignAnalyzer.build(
  project,
).controls.firstWhere((c) => c.control == control).status;

/// Rejoue des réponses JSON et garde les prompts reçus.
class _ScriptedAi implements SpecAiService {
  _ScriptedAi(this.replies);

  final List<Map<String, Object?>> replies;
  final List<String> prompts = [];
  List<String> toolNames = const [];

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
    toolNames = [for (final tool in tools) tool.name];
    final text = jsonEncode(replies.removeAt(0));
    yield GeminiStreamEvent(
      deltaText: text,
      accumulatedText: text,
      isDone: true,
      usedContextCache: false,
    );
  }

  @override
  Future<void> warmUp(
    SpecForgeStage stage, {
    VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
  }) async {}
}

const _flaw = <String, Object?>{
  'id': 'flaw_export',
  'kind': 'overconsumption',
  'severity': 'error',
  'title': 'Export sans plafond',
  'scenario': 'Un client exporte tout en boucle et ralentit le service.',
  'evidence': 'Aucune limite dans ENF-002',
  'recommendation': 'L’export est limité et traité en arrière-plan.',
  'metric': '3 par jour, à valider',
  'featureId': 'f1',
};

SpecForgeController _controller(SpecForgeProject project, {SpecAiService? ai}) =>
    SpecForgeController(
      store: _MemorySpecProjectStore()..seedProject(project),
      glossaryStore: _MemoryCompanyGlossaryStore(),
      modelDictionaryStore: _MemoryModelDictionaryStore(),
      domainCatalogStore: _MemoryDomainCatalogStore(),
      enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
      aiService: ai,
    );

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('distingue mentionné, à préciser et sans objet', () {
    final project = _project();
    expect(
      _statusOf(project, SecurityControl.authentication),
      SecurityControlStatus.mentioned,
    );
    // « chiffre d'affaires » et « contrôle » ne parlent pas de sécurité.
    expect(
      _statusOf(project, SecurityControl.encryption),
      SecurityControlStatus.missing,
    );
    expect(
      _statusOf(project, SecurityControl.authorization),
      SecurityControlStatus.missing,
    );
    expect(
      _statusOf(project, SecurityControl.privacy),
      SecurityControlStatus.missing,
    );
    expect(
      _statusOf(project, SecurityControl.payment),
      SecurityControlStatus.notApplicable,
    );
  });

  test('écarte les négations, pas les exigences formulées par la négative', () {
    SecurityControlFinding read(String text, SecurityControl control) {
      final base = _project();
      final project = base.updateFeature(
        base.activeFeature.copyWith(
          cahierDesCharges: SpecCahierDesCharges(
            nonFunctionalRequirements: [_enf('ENF-001', text)],
          ),
        ),
      );
      return SecurityByDesignAnalyzer.build(
        project,
      ).controls.firstWhere((c) => c.control == control);
    }

    const auth = SecurityControl.authentication;
    for (final (text, control) in [
      ('Pas de MFA prévu', auth),
      ('Aucune authentification', auth),
      ('Page accessible sans authentification', auth),
      ('L’authentification n’est pas requise', auth),
      ('Le MFA ne sera pas mis en place', auth),
      ('MFA : non prévu', auth),
      ('MFA (hors périmètre)', auth),
      ('Hors périmètre : SSO', auth),
      ('Ni SSO ni MFA', auth),
      ('Les échanges ne sont pas chiffrés', SecurityControl.encryption),
      ('Données non chiffrées au repos', SecurityControl.encryption),
      ('Il n’y a pas de sauvegarde', SecurityControl.recovery),
      (
        'La relance après un timeout n’est pas gérée',
        SecurityControl.partnerTimeout,
      ),
    ]) {
      final finding = read(text, control);
      expect(finding.status, SecurityControlStatus.missing, reason: text);
      expect(finding.negatedMentions, hasLength(1), reason: text);
    }
    for (final (text, control) in [
      ('Aucun accès sans authentification', auth),
      ('Toute requête sans authentification est refusée', auth),
      ('Ne jamais exposer une page sans MFA', auth),
      ('Pas de MFA au guichet. Le SSO est imposé ailleurs', auth),
      ('Pas seulement le SSO', auth),
      ('Sans interruption du SSO', auth),
      ('Si l’authentification n’est pas valide, afficher une erreur', auth),
      ('Envoi de données non chiffrées interdit', SecurityControl.encryption),
      ('Aucune injection possible', SecurityControl.inputValidation),
      ('Aucune donnée personnelle dans les journaux', SecurityControl.privacy),
      ('Aucune donnée bancaire conservée', SecurityControl.payment),
      // Ne pas relancer est une décision, pas une absence.
      ('Pas de relance après un timeout', SecurityControl.partnerTimeout),
      (
        'Délai dépassé : rapprochement avec le fournisseur',
        SecurityControl.partnerTimeout,
      ),
    ]) {
      final finding = read(text, control);
      expect(finding.status, SecurityControlStatus.mentioned, reason: text);
      expect(finding.negatedMentions, isEmpty, reason: text);
    }
  });

  test('liste les features concernées sans mention', () {
    final report = SecurityByDesignAnalyzer.build(_project());
    SecurityControlFinding of(SecurityControl control) =>
        report.controls.firstWhere((c) => c.control == control);
    final sso = of(SecurityControl.authentication);
    expect(sso.uncoveredFeatures.map((f) => f.id), ['f2']);
    expect(sso.coveredCount, 1);
    // Seule f1 porte une donnée personnelle ; aucune ne porte de paiement.
    expect(of(SecurityControl.privacy).concernedFeatures.map((f) => f.id), [
      'f1',
    ]);
    expect(of(SecurityControl.payment).concernedFeatures, isEmpty);
    expect(
      SecurityByDesignAnalyzer.toMarkdown(report),
      contains('| FEAT-01 · Compte (ENF-007) | FEAT-02 · Ancien espace |'),
    );
  });

  test('l’IA enregistre des failles sans toucher aux décisions de l’équipe', () async {
    final ai = _ScriptedAi([
      {
        'message': 'Une faille trouvée.',
        'askUser': null,
        'specPatch': {
          'securityFindings': [
            _flaw,
            {
              ..._flaw,
              'id': 'flaw_rejeu',
              'kind': 'integrity',
              'featureId': 'inconnue',
              'dismissReason': 'décidé par l’IA',
            },
          ],
        },
      },
      {
        'message': 'Mise à jour.',
        'askUser': null,
        'specPatch': {
          'securityFindings': [
            {..._flaw, 'title': 'Réécrite'},
          ],
          'removeFindingIds': ['flaw_export', 'flaw_rejeu'],
        },
      },
    ]);
    final controller = _controller(_project(), ai: ai);
    addTearDown(controller.dispose);
    await controller.initialize();
    await controller.sendSecurityDesignMessage('Cherche les abus');

    var audit = controller.project!.projectAudit;
    expect(audit.securityChatMessages, hasLength(2));
    expect(audit.securityChatMessages.last.appliedPatchSummary, '+2 faille(s)');
    expect(audit.chatMessages, isEmpty);
    expect(audit.securityFindings.map((f) => (f.id, f.featureId)), [
      ('flaw_export', 'f1'),
      ('flaw_rejeu', ''),
    ]);
    expect(audit.securityFindings.last.isDismissed, isFalse);
    expect(ProjectAuditSpec.fromJson(audit.toJson()), audit);
    expect(ai.toolNames, containsAll(['list_design_endpoints', 'inspect_adr']));
    expect(ai.prompts.single, contains('ENF-007'));
    expect(ai.prompts.single, contains('contact.dateNaissance'));
    expect(
      'Cherche les abus'.allMatches(ai.prompts.single),
      hasLength(1),
    );

    // Écartée par l'équipe : l'IA ne peut ni la modifier ni la retirer.
    await controller.updateProject(
      SecurityByDesignAnalyzer.dismissFinding(
        controller.project!,
        findingId: 'flaw_export',
        reason: 'Plafonné par contrat',
      ),
    );
    await controller.sendSecurityDesignMessage('Revois la liste');
    audit = controller.project!.projectAudit;
    expect(ai.prompts.last, contains('"teamDecision": "dismissed"'));
    expect(audit.securityFindings.single.title, 'Export sans plafond');
    expect(audit.securityFindings.single.isDismissed, isTrue);
    expect(controller.isSendingSecurityDesign, isFalse);

    await controller.clearSecurityDesignChat();
    audit = controller.project!.projectAudit;
    expect(audit.securityChatMessages, isEmpty);
    expect(audit.securityFindings, hasLength(1));
  });

  test('le contexte de l’IA dit quels appels sont rejouables', () {
    var inbound = DomainInboundEndpoints.parse(
      'rest:\n'
      '  GET /commandes:\n'
      '  POST /remboursements:\n'
      '  POST /paiements:\n',
    );
    final paid = inbound.endpoints.firstWhere(
      (e) => DomainInboundEndpoints.pathOf(e) == '/paiements',
    );
    inbound = inbound.withDetails(
      paid.id,
      inbound
          .detailsFor(paid.id)
          .copyWith(
            security: 'bearerAuth',
            requestSource: 'header:\n  Idempotency-Key: string!\n',
          ),
    );
    final prompt = SecurityDesignAiAgent.buildTurnPrompt(
      project: _project(domainId: 'dom'),
      catalog: DomainCatalog(
        domains: [
          FunctionalDomain(
            id: 'dom',
            domainCode: 'VENTES',
            name: 'Ventes',
            inboundEndpoints: inbound,
            useCaseOrchestration: UseCaseOrchestrationSpec(
              useCases: [
                ApplicationUseCaseSpec(
                  id: 'uc',
                  code: 'UC-001',
                  name: 'Rembourser',
                ),
              ],
            ),
          ),
        ],
      ),
      history: const [],
      userInput: 'Analyse',
      questioningLevel: VibeQuestioningLevel.none,
      afterAskUserReply: false,
    );
    expect(prompt, contains('GET /commandes [protection non renseignée]'));
    expect(
      prompt,
      contains(
        'POST /remboursements [protection non renseignée ; idempotence non décrite]',
      ),
    );
    expect(
      prompt,
      contains('POST /paiements [bearerAuth ; idempotence décrite]'),
    );
    expect(
      prompt,
      contains('UC-001 Rembourser [idempotence : non décrite]'),
    );
  });

  test('une réponse invalide est relancée une fois, puis signalée', () async {
    final broken = <String, Object?>{
      'message': 'x',
      'specPatch': {
        'securityFindings': [
          {'id': 'sans_scenario', 'title': 'Incomplète'},
        ],
      },
    };
    final ai = _ScriptedAi([broken, broken]);
    final controller = _controller(_project(), ai: ai);
    addTearDown(controller.dispose);
    await controller.initialize();
    await controller.sendSecurityDesignMessage('Analyse');
    final audit = controller.project!.projectAudit;
    expect(ai.prompts, hasLength(2));
    expect(audit.securityFindings, isEmpty);
    expect(audit.securityChatMessages.last.text, startsWith('Échec'));
    expect(controller.isSending, isFalse);
  });

  test('une faille corrigée par une exigence redevient ouverte sans elle', () {
    final finding = SecurityDesignFinding.fromJson(_flaw);
    final base = _project();
    final project = base.copyWith(
      projectAudit: base.projectAudit.copyWith(securityFindings: [finding]),
    );
    SecurityDesignFindingState state(SpecForgeProject p) =>
        SecurityByDesignAnalyzer.build(p).designFindings.single;
    expect(state(project).isOpen, isTrue);
    final added = SecurityByDesignAnalyzer.addFindingRequirement(
      project,
      featureId: 'f1',
      finding: finding,
    )!;
    expect(state(added.project).requirementCode, added.code);
    expect(
      SecurityByDesignAnalyzer.toMarkdown(
        SecurityByDesignAnalyzer.build(added.project),
      ),
      contains('| Exigence ENF-008 |'),
    );
    expect(
      SecurityByDesignAnalyzer.addFindingRequirement(
        added.project,
        featureId: 'f1',
        finding: finding,
      ),
      isNull,
    );
    final feature = added.project.activeFeature;
    final removed = added.project.updateFeature(
      feature.copyWith(cahierDesCharges: SpecCahierDesCharges()),
    );
    expect(state(removed).isOpen, isTrue);
  });

  testWidgets('le chat lance l’analyse et l’onglet décide de la suite', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1500, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final ai = _ScriptedAi([
      {
        'message': 'Une faille trouvée.',
        'askUser': null,
        'specPatch': {
          'securityFindings': [_flaw],
        },
      },
    ]);
    final controller = _controller(_project(), ai: ai);
    addTearDown(controller.dispose);
    await controller.initialize();
    Finder key(String value) => find.byKey(ValueKey(value));
    Future<void> tap(String value) async {
      await tester.ensureVisible(key(value));
      await tester.tap(key(value));
      await tester.pumpAndSettle();
    }

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListenableBuilder(
            listenable: controller,
            builder: (_, _) => SecurityByDesignView(controller: controller),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tap('security-design-chat-collapse');
    expect(key('security-design-chat-pane'), findsNothing);
    await tap('security-design-chat-expand');
    await tap('spec-chat-focus-toggle-control-authentication');
    await tap('security-design-chat-kickoff-btn');
    expect(ai.prompts.single, isNot(contains('PÉRIMÈTRE ACTUEL DU FOCUS IA')));
    expect(find.text('Failles de conception (1)'), findsOneWidget);

    await tap('security-tab-flaws');
    await tester.tap(find.text('Export sans plafond'));
    await tester.pumpAndSettle();
    expect(find.text('Aucune limite dans ENF-002'), findsOneWidget);
    await tap('security-flaw-dismiss-flaw_export');
    await tester.enterText(key('security-waiver-reason'), 'Plafond existant');
    await tester.pump();
    await tap('security-waiver-save');
    expect(find.text('Failles de conception (0)'), findsOneWidget);
    expect(find.text('Plafond existant'), findsOneWidget);
    await tap('security-flaw-reopen-flaw_export');
    await tap('security-flaw-add-flaw_export');
    expect(
      controller
          .project!
          .activeFeature
          .cahierDesCharges
          .nonFunctionalRequirements
          .last
          .title,
      'Prévenir : Export sans plafond',
    );
    expect(find.text('ENF-008'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('partage le focus sécurité entre onglets et modes IA', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final project = _project();
    final ai = _ScriptedAi([
      for (var i = 0; i < 2; i++)
        {'message': 'Contrôles revus.', 'askUser': null, 'specPatch': null},
    ]);
    final controller = _controller(
      project.copyWith(
        projectAudit: project.projectAudit.copyWith(
          securityFindings: [SecurityDesignFinding.fromJson(_flaw)],
        ),
      ),
      ai: ai,
    );
    addTearDown(controller.dispose);
    await controller.initialize();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListenableBuilder(
            listenable: controller,
            builder: (_, _) => SecurityByDesignView(controller: controller),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    Finder key(String value) => find.byKey(ValueKey(value));
    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    final evidence = find.text('Aucune limite dans ENF-002');
    await tap(key('spec-chat-focus-toggle-control-authentication'));
    await tap(key('security-tab-flaws'));
    await tap(key('spec-chat-focus-toggle-flaw-flaw_export'));
    expect(evidence, findsNothing);
    await tap(find.text('Export sans plafond'));
    expect(evidence, findsOneWidget);
    expect(find.text('Focus IA (2)'), findsOneWidget);
    await tap(key('security-tab-data'));
    await tap(key('spec-chat-focus-toggle-data-f1/client/contact.dateNaissance'));
    expect(find.text('Focus IA (3)'), findsOneWidget);

    const focusHeading = 'PÉRIMÈTRE ACTUEL DU FOCUS IA';
    void expectFocus(String prompt) {
      expect(focusHeading.allMatches(prompt), hasLength(1));
      expect(
        prompt,
        contains('Contrôle · Authentification (id: control-authentication)'),
      );
      expect(prompt, contains('Faille · Export sans plafond'));
      expect(prompt, contains('Client › contact.dateNaissance'));
    }

    const chat = 'security-design-chat';
    await tap(key('$chat-context-btn'));
    expectFocus(
      tester
          .widget<SelectableText>(key('spec-ai-context-content'))
          .textSpan!
          .toPlainText(),
    );
    await tap(key('spec-ai-context-close-btn'));

    await tester.enterText(key('$chat-input'), 'Vérifie ces éléments.');
    await tap(key('$chat-send'));
    expectFocus(ai.prompts.single);
    expect(
      controller.project!.projectAudit.securityChatMessages.first.text,
      'Vérifie ces éléments.',
    );

    final dialog = find.byType(WorkshopCollabDialog);
    await tap(key('$chat-party-mode-btn'));
    final party = tester.widget<WorkshopCollabDialog>(dialog);
    expectFocus(party.target.contextInspectionBuilder()!.preview.prompt);
    expect(party.target.scopeKey, startsWith('security:${project.id}:focus:'));
    await tap(key('workshop-collab-close-btn'));

    await tap(key('$chat-elicitation-menu-btn'));
    await tap(find.text('Toutes les lentilles (10+) & multi-sélection…'));
    final elicitation = tester.widget<WorkshopCollabDialog>(dialog);
    expect(elicitation.initialMode, WorkshopCollabMode.elicitation);
    expect(elicitation.target.scopeKey, party.target.scopeKey);
    expectFocus(elicitation.target.contextInspectionBuilder()!.preview.prompt);
    await tap(key('workshop-collab-close-btn'));

    await tap(key('$chat-focus-clear'));
    expect(key('$chat-focus-bar'), findsNothing);
    await tester.enterText(key('$chat-input'), 'Reprends la revue.');
    await tap(key('$chat-send'));
    expect(ai.prompts.last, isNot(contains(focusHeading)));
  });

  test('ignore les features archivées', () {
    expect(
      _statusOf(_project(), SecurityControl.auditTrail),
      SecurityControlStatus.mentioned,
    );
    expect(
      _statusOf(
        _project(secondStatus: SpecPortfolioStatus.archived),
        SecurityControl.auditTrail,
      ),
      SecurityControlStatus.missing,
    );
  });

  test('reconnaît les données sensibles imbriquées, pas un simple nom', () {
    final report = SecurityByDesignAnalyzer.build(_project());
    expect(report.sensitiveAttributes.map((a) => a.path), [
      'contact.dateNaissance',
    ]);
    SensitiveDataKind? kindOf(String name) =>
        SecurityByDesignAnalyzer.kindOfAttribute(
          BusinessAttribute(id: 'x', name: name),
        );
    expect(kindOf('motDePasse'), SensitiveDataKind.credentials);
    expect(kindOf('iban_client'), SensitiveDataKind.payment);
    expect(kindOf('firstName'), SensitiveDataKind.personal);
    expect(kindOf('hotelId'), isNull);
    expect(kindOf('description'), isNull);
  });

  test('chaque exigence proposée fait passer son contrôle à mentionné', () {
    for (final control in SecurityControl.values) {
      final result = SecurityByDesignAnalyzer.addRequirement(
        _project(),
        featureId: 'f1',
        control: control,
      )!;
      expect(result.code, 'ENF-008');
      expect(
        _statusOf(result.project, control),
        SecurityControlStatus.mentioned,
        reason: control.name,
      );
      // L'exigence ne doit pas valider un autre contrôle par ses seuls mots.
      for (final other in SecurityControl.values) {
        if (other == control) continue;
        expect(
          _statusOf(result.project, other),
          _statusOf(_project(), other),
          reason: '${control.name} → ${other.name}',
        );
      }
    }
    expect(
      SecurityByDesignAnalyzer.addRequirement(
        _project(secondStatus: SpecPortfolioStatus.delivered),
        featureId: 'f2',
        control: SecurityControl.secrets,
      ),
      isNull,
    );
  });

  test('une dérogation justifiée prime, se conserve en JSON et s’annule', () {
    final waived = SecurityByDesignAnalyzer.waive(
      _project(),
      control: SecurityControl.authentication,
      reason: ' Assuré par le portail | groupe ',
      decidedAt: DateTime.utc(2026, 5, 4),
    );
    final restored = waived.copyWith(
      projectAudit: ProjectAuditSpec.fromJson(waived.projectAudit.toJson()),
    );
    expect(restored.projectAudit, waived.projectAudit);
    expect(restored.projectAudit.hasContent, isTrue);
    expect(
      _statusOf(restored, SecurityControl.authentication),
      SecurityControlStatus.waived,
    );
    expect(
      SecurityByDesignAnalyzer.toMarkdown(
        SecurityByDesignAnalyzer.build(restored),
      ),
      contains(
        r'| Authentification | 2026-05-04 | Assuré par le portail \| groupe |',
      ),
    );
    expect(
      _statusOf(
        SecurityByDesignAnalyzer.removeWaiver(
          restored,
          SecurityControl.authentication,
        ),
        SecurityControl.authentication,
      ),
      SecurityControlStatus.mentioned,
    );
    expect(
      () => SecurityByDesignAnalyzer.waive(
        _project(),
        control: SecurityControl.secrets,
        reason: '  ',
      ),
      throwsFormatException,
    );
  });

  test('relève les points d’entrée à protéger des seuls domaines impactés', () {
    var inbound = DomainInboundEndpoints.parse(
      'rest:\n'
      '  GET /a:\n'
      '  POST /b:\n'
      '  POST /c:\n'
      '  GET /d:\n',
    );
    const schemes = {
      '/a': 'public',
      '/b': 'public',
      '/c': 'bearerAuth',
      '/d': '',
    };
    for (final endpoint in inbound.endpoints) {
      inbound = inbound.withDetails(
        endpoint.id,
        inbound
            .detailsFor(endpoint.id)
            .copyWith(
              security: schemes[DomainInboundEndpoints.openApiPathOf(endpoint)],
            ),
      );
    }
    final catalog = DomainCatalog(
      domains: [
        FunctionalDomain(
          id: 'dom',
          domainCode: 'VENTES',
          name: 'Ventes',
          inboundEndpoints: inbound,
        ),
      ],
    );
    final report = SecurityByDesignAnalyzer.build(
      _project(domainId: 'dom'),
      catalog: catalog,
    );
    expect(report.endpointCount, 4);
    expect(report.exposures.map((e) => (e.path, e.issue)), [
      ('/b', EndpointExposureIssue.publicWrite),
      ('/d', EndpointExposureIssue.undeclared),
    ]);
    expect(
      SecurityByDesignAnalyzer.toMarkdown(report),
      contains('`POST /b` (Ventes)'),
    );
    expect(
      SecurityByDesignAnalyzer.build(
        _project(),
        catalog: catalog,
      ).endpointCount,
      0,
    );
  });

  testWidgets('liste les écritures dont l’idempotence n’est pas décrite', (
    tester,
  ) async {
    var inbound = DomainInboundEndpoints.parse(
      'rest:\n'
      '  GET /commandes:\n'
      '  PUT /profil:\n'
      '  POST /remboursements:\n'
      '  POST /paiements:\n'
      '  POST /virements:\n'
      '  POST /bons:\n'
      '  DELETE /stock:\n',
    );
    void describe(String path, EndpointDetails Function(EndpointDetails) edit) {
      final id = inbound.endpoints
          .firstWhere((e) => DomainInboundEndpoints.pathOf(e) == path)
          .id;
      inbound = inbound.withDetails(id, edit(inbound.detailsFor(id)));
    }

    for (final endpoint in inbound.endpoints) {
      describe(
        DomainInboundEndpoints.pathOf(endpoint),
        (d) => d.copyWith(security: 'bearerAuth'),
      );
    }
    describe(
      '/paiements',
      (d) => d.copyWith(requestSource: 'header:\n  Idempotency-Key: string!\n'),
    );
    describe('/virements', (d) => d.copyWith(linkedUseCaseIds: ['uc']));
    describe(
      '/bons',
      (d) => d.copyWith(
        security: 'public',
        description: 'Émis sans clé d’idempotence.',
      ),
    );
    describe(
      '/stock',
      (d) => d.copyWith(description: 'Opération non idempotente.'),
    );
    final catalog = DomainCatalog(
      domains: [
        FunctionalDomain(
          id: 'dom',
          domainCode: 'VENTES',
          name: 'Ventes',
          inboundEndpoints: inbound,
          useCaseOrchestration: UseCaseOrchestrationSpec(
            useCases: [
              ApplicationUseCaseSpec(
                id: 'uc',
                code: 'UC-001',
                name: 'Virer',
                concurrencyAndIdempotency: 'Idempotence par référence unique',
              ),
            ],
          ),
        ),
      ],
    );
    final report = SecurityByDesignAnalyzer.build(
      _project(domainId: 'dom'),
      catalog: catalog,
    );
    expect(report.replayableEndpoints.map((e) => (e.path, e.idempotency)), [
      ('/remboursements', EndpointIdempotency.undescribed),
      ('/bons', EndpointIdempotency.denied),
      ('/stock', EndpointIdempotency.denied),
    ]);
    // « /bons » est aussi public : il ne compte qu'une fois.
    expect(report.exposures, hasLength(1));
    expect(report.endpointsToCheckCount, 3);
    expect(
      SecurityByDesignAnalyzer.toMarkdown(report),
      contains('`POST /remboursements` (Ventes) : Idempotence non décrite'),
    );

    tester.view.physicalSize = const Size(1600, 960);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = SpecForgeController(
      store: _MemorySpecProjectStore()..seedProject(_project(domainId: 'dom')),
      glossaryStore: _MemoryCompanyGlossaryStore(),
      modelDictionaryStore: _MemoryModelDictionaryStore(),
      domainCatalogStore: _MemoryDomainCatalogStore().._catalog = catalog,
      enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
    );
    addTearDown(controller.dispose);
    await controller.initialize();
    String? opened;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SecurityByDesignView(
            controller: controller,
            onOpenEndpoints: (id) => opened = id,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Points d’entrée (3)'));
    await tester.pumpAndSettle();
    final group = find.byKey(const ValueKey('security-issue-replayable'));
    Finder inGroup(String text) =>
        find.descendant(of: group, matching: find.text(text));
    expect(inGroup('POST /remboursements'), findsOneWidget);
    expect(inGroup('Ventes · Déclaré non idempotent'), findsNWidgets(2));
    expect(inGroup('PUT /profil'), findsNothing);
    final targets = find.byKey(
      const ValueKey('spec-chat-focus-toggle-endpoint-dom/POST%20%2Fbons'),
    );
    expect(targets, findsNWidgets(2));
    await tester.tap(targets.first);
    await tester.pumpAndSettle();
    expect(find.text('Focus IA (1)'), findsOneWidget);
    await tester.ensureVisible(targets.last);
    await tester.tap(targets.last);
    await tester.pumpAndSettle();
    expect(find.text('Focus IA (1)'), findsNothing);
    await tester.tap(
      find
          .descendant(
            of: group,
            matching: find.byTooltip('Ouvrir les points d’entrée'),
          )
          .first,
    );
    expect(opened, 'dom');
    expect(tester.takeException(), isNull);
  });

  testWidgets('liste les appels partenaires dont le timeout est à décider', (
    tester,
  ) async {
    var outbound = DomainOutboundMappings.parse(
      'fournisseur:\n'
      '  GET /stock:\n'
      '  PUT /stock:\n'
      '  POST /defaut:\n'
      '  POST /cle:\n'
      '  POST /muet:\n'
      '  POST /decide:\n'
      '  POST /regle:\n'
      '  POST /regle-relance:\n'
      '  POST /saga:\n'
      '  POST /sans-delai:\n'
      '  POST /interne:\n',
    );
    void describe(
      String path,
      OutboundCallDetails Function(OutboundCallDetails) edit,
    ) {
      final id = outbound.calls
          .firstWhere(
            (c) =>
                DomainOutboundMappings.pathOf(c) == path &&
                DomainOutboundMappings.methodOf(c) == 'POST',
          )
          .id;
      outbound = outbound.withDetails(id, edit(outbound.detailsFor(id)));
    }

    final noRetry = OutboundResiliencePolicy(maxRetries: 0);
    OutboundErrorMappingRule rule({bool retryable = false}) =>
        OutboundErrorMappingRule(
          id: 'r',
          externalStatusOrCode: 'TIMEOUT',
          domainErrorName: 'StockInconnu',
          retryable: retryable,
          fallbackStrategy: 'Vérifier le statut',
        );
    final twoRetries = OutboundResiliencePolicy.defaults;
    describe(
      '/defaut',
      (d) => d.copyWith(targetServiceId: 'wms', resilience: twoRetries),
    );
    describe(
      '/cle',
      (d) => d.copyWith(
        resilience: OutboundResiliencePolicy(idempotencyKeySource: 'Order.id'),
      ),
    );
    describe('/muet', (d) => d.copyWith(resilience: noRetry));
    describe(
      '/decide',
      (d) => d.copyWith(
        resilience: noRetry,
        description: 'Aucune relance après un timeout : état à confirmer.',
      ),
    );
    describe('/regle', (d) => d.copyWith(errorMappings: [rule()]));
    describe(
      '/regle-relance',
      (d) => d.copyWith(
        errorMappings: [rule(retryable: true)],
        resilience: twoRetries,
      ),
    );
    describe(
      '/saga',
      (d) => d.copyWith(resilience: noRetry, linkedSagaIds: ['saga']),
    );
    describe(
      '/sans-delai',
      (d) => d.copyWith(
        resilience: OutboundResiliencePolicy(maxRetries: 0, timeoutMs: 0),
      ),
    );
    describe('/interne', (d) => d.copyWith(targetServiceId: 'api'));
    final catalog = DomainCatalog(
      domains: [
        FunctionalDomain(
          id: 'dom',
          domainCode: 'VENTES',
          name: 'Ventes',
          outboundMappings: outbound,
          useCaseOrchestration: UseCaseOrchestrationSpec(
            sagas: [
              OrchestrationSagaSpec(
                id: 'saga',
                code: 'SAGA-001',
                name: 'Expedier',
                failureRecoveryStrategy: 'Délai dépassé : compensation du stock',
              ),
            ],
          ),
        ),
      ],
      microservices: const [
        Microservice(
          id: 'wms',
          domainId: 'dom',
          serviceCode: 'wms',
          name: 'Entrepôt',
          kind: DomainSystemKind.externalApp,
        ),
        Microservice(
          id: 'api',
          domainId: 'dom',
          serviceCode: 'api',
          name: 'API interne',
        ),
      ],
    );
    final project = _project(domainId: 'dom');
    final report = SecurityByDesignAnalyzer.build(project, catalog: catalog);
    expect(report.partnerCallCount, 8);
    expect(report.uncertainCalls.map((c) => (c.path, c.issue)), [
      ('/defaut', OutboundTimeoutIssue.blindRetry),
      ('/muet', OutboundTimeoutIssue.undecided),
      ('/regle-relance', OutboundTimeoutIssue.blindRetry),
      ('/sans-delai', OutboundTimeoutIssue.noTimeout),
    ]);
    expect(
      SecurityByDesignAnalyzer.toMarkdown(report),
      contains(
        '`POST /defaut` (Ventes → Entrepôt) : '
        'Relance automatique sans clé d’idempotence',
      ),
    );
    final prompt = SecurityDesignAiAgent.buildTurnPrompt(
      project: project,
      catalog: catalog,
      history: const [],
      userInput: 'Analyse',
      questioningLevel: VibeQuestioningLevel.none,
      afterAskUserReply: false,
    );
    expect(
      prompt,
      contains(
        'POST /defaut [partenaire : Entrepôt ; délai maximal : 5000 ms ; '
        'relances : 2 ; clé d’idempotence : non décrite ; '
        'à vérifier : Relance automatique sans clé d’idempotence]',
      ),
    );
    expect(prompt, contains('si TIMEOUT : non relançable, Vérifier le statut'));

    tester.view.physicalSize = const Size(1600, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = SpecForgeController(
      store: _MemorySpecProjectStore()..seedProject(project),
      glossaryStore: _MemoryCompanyGlossaryStore(),
      modelDictionaryStore: _MemoryModelDictionaryStore(),
      domainCatalogStore: _MemoryDomainCatalogStore().._catalog = catalog,
      enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
    );
    addTearDown(controller.dispose);
    await controller.initialize();
    await tester.pumpWidget(SuperSpecForgeApp(controller: controller));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('nav-section-evaluate')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('nav-link-security_by_design')),
    );
    await tester.pumpAndSettle();
    final partnersTab = find.text('Appels partenaires (4)');
    await tester.ensureVisible(partnersTab);
    await tester.pumpAndSettle();
    await tester.tap(partnersTab);
    await tester.pumpAndSettle();
    expect(
      find.text('Ventes → Entrepôt · délai 5000 ms · 2 relance(s)'),
      findsOneWidget,
    );
    expect(find.text('Faut-il relancer après un timeout ?'), findsOneWidget);
    await tester.tap(find.byTooltip('Ouvrir les appels sortants').first);
    await tester.pumpAndSettle();
    expect(find.byType(OutboundMappingView), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final control in [
    SecurityControl.privacy,
    SecurityControl.encryption,
  ]) {
    testWidgets(
      'ouvre la page, ajoute une exigence et écarte ${control.name}',
      (tester) async {
        tester.view.physicalSize = const Size(1600, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        final controller = SpecForgeController(
          store: _MemorySpecProjectStore()..seedProject(_project()),
          glossaryStore: _MemoryCompanyGlossaryStore(),
          modelDictionaryStore: _MemoryModelDictionaryStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(),
          enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
        );
        addTearDown(controller.dispose);
        await controller.initialize();
        await tester.pumpWidget(
          SuperSpecForgeApp(
            controller: controller,
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('nav-section-evaluate')));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(
            const ValueKey('nav-link-security_by_design'),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('security-by-design-view')),
          findsOneWidget,
        );

        // Thèmes dépliés s'il reste à préciser, contrôles repliés.
        Finder tile(SecurityControl c) =>
            find.byKey(ValueKey('security-control-${c.name}'));
        final addAuthorization = find.byKey(
          const ValueKey('security-add-authorization'),
        );
        expect(addAuthorization, findsNothing);
        await tester.tap(find.text('Accès et identités'));
        await tester.pumpAndSettle();
        expect(tile(SecurityControl.authorization), findsNothing);
        // Le filtre rouvre le thème et masque les autres états.
        await tester.tap(find.byKey(const ValueKey('security-filter-missing')));
        await tester.pumpAndSettle();
        expect(tile(SecurityControl.authentication), findsNothing);
        await tester.tap(tile(SecurityControl.authorization));
        await tester.pumpAndSettle();
        await tester.tap(addAuthorization);
        await tester.pumpAndSettle();
        final added = controller
            .project!
            .activeFeature
            .cahierDesCharges
            .nonFunctionalRequirements
            .last;
        expect(added.code, 'ENF-008');
        expect(
          find.byKey(const ValueKey('security-add-authorization')),
          findsNothing,
        );

        // L'exigence ajoutée sort du filtre, puis revient avec « Tous ».
        expect(tile(SecurityControl.authorization), findsNothing);
        await tester.tap(find.byKey(const ValueKey('security-filter-all')));
        await tester.pumpAndSettle();
        expect(tile(SecurityControl.authorization), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('security-toggle-all')));
        await tester.pumpAndSettle();
        expect(find.text('Tout replier'), findsOneWidget);
        expect(find.text('Mentionné · 1 feature(s) sur 2'), findsWidgets);
        expect(
          find.byKey(const ValueKey('security-uncovered-authentication')),
          findsOneWidget,
        );

        // Dérogation : justification obligatoire, puis annulation.
        Finder action(String name) =>
            find.byKey(ValueKey('security-$name-${control.name}'));
        final controlsScrollable = find
            .descendant(
              of: find.byKey(const ValueKey('security-controls-list')),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          action('waive'),
          200,
          scrollable: controlsScrollable,
        );
        await tester.ensureVisible(action('waive'));
        await tester.pumpAndSettle();
        await tester.tap(action('waive'));
        await tester.pumpAndSettle();
        final save = find.byKey(const ValueKey('security-waiver-save'));
        expect(tester.widget<FilledButton>(save).onPressed, isNull);
        await tester.enterText(
          find.byKey(const ValueKey('security-waiver-reason')),
          'Risque accepté par la DSI',
        );
        await tester.pump();
        await tester.tap(save);
        await tester.pumpAndSettle();
        expect(
          controller.project!.projectAudit.securityWaivers[control.name]?.reason,
          'Risque accepté par la DSI',
        );
        tester.state<ScrollableState>(controlsScrollable).position.jumpTo(0);
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          action('remove-waiver'),
          200,
          scrollable: controlsScrollable,
        );
        await tester.pumpAndSettle();
        expect(find.text('Risque accepté par la DSI'), findsOneWidget);
        await tester.tap(action('remove-waiver'));
        await tester.pumpAndSettle();
        expect(controller.project!.projectAudit.securityWaivers, isEmpty);

        await tester.tap(find.byKey(const ValueKey('security-tab-data')));
        await tester.pumpAndSettle();
        expect(find.text('Client › contact.dateNaissance'), findsOneWidget);
        await tester.tap(find.byTooltip('Ouvrir les objets métier'));
        await tester.pumpAndSettle();
        expect(
          controller.project!.currentStage,
          SpecForgeStage.businessObjects,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
}
