import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_spec_forge/main.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

import 'classic_menu.dart';

class _MemorySpecProjectStore extends SpecProjectStore {
  _MemorySpecProjectStore() : super(Directory('memory_si_impact_store'));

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
  _MemoryDomainCatalogStore() : super(Directory('memory_si_impact_store'));

  DomainCatalog _catalog = DomainCatalog.empty;

  @override
  Future<DomainCatalog> load() async => _catalog;

  @override
  Future<void> save(DomainCatalog catalog) async {
    _catalog = catalog;
  }
}

class _MemoryCompanyGlossaryStore extends CompanyGlossaryStore {
  _MemoryCompanyGlossaryStore() : super(Directory('memory_si_impact_store'));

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
  _MemoryModelDictionaryStore() : super(Directory('memory_si_impact_store'));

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
  _MemoryEnterpriseRateCardStore() : super(Directory('memory_si_impact_store'));

  EnterpriseRateCard _card = EnterpriseRateCard.defaults;

  @override
  Future<EnterpriseRateCard> load() async => _card;

  @override
  Future<void> save(EnterpriseRateCard card) async {
    _card = card;
  }
}

SpecForgeProject _buildSampleProject() {
  final now = DateTime(2026, 5, 1);

  final feat1 = SpecFeatureSpec(
    id: 'feat_auth',
    code: 'FEAT-01',
    name: 'Authentification sans mot de passe',
    impactAnalysis: ImpactAnalysisSpec(
      summary: 'Impact majeur sur le service IAM existant.',
      findings: <ImpactFindingSpec>[
        ImpactFindingSpec(
          id: 'imp_iam_f1',
          code: 'IMP-001',
          targetKind: ImpactTargetKind.service,
          targetId: 'svc_iam',
          targetCode: 'iam-service',
          targetName: 'IAM Service',
          targetDomainId: 'dom_sec',
          targetDomainName: 'Sécurité',
          impactLevel: ImpactLevel.high,
          actionType: ImpactActionType.modify,
          similarityScore: 88,
          matchedTerms: const <String>['OTP', 'Token'],
          rationale: 'Ajout du flux Magic Link et révocation de session.',
          proposedChanges: 'Ajouter endpoint POST /auth/magic-link.',
          linkedRequirementIds: const <String>['EXF-001'],
          status: ImpactDecisionStatus.proposed,
        ),
        ImpactFindingSpec(
          id: 'imp_dom_sec_f1',
          code: 'IMP-002',
          targetKind: ImpactTargetKind.domain,
          targetId: 'dom_sec',
          targetCode: 'security',
          targetName: 'Sécurité & Identité',
          impactLevel: ImpactLevel.medium,
          actionType: ImpactActionType.extend,
          similarityScore: 76,
          rationale: 'Extension des politiques de session.',
          status: ImpactDecisionStatus.accepted,
        ),
      ],
      similarities: <ArchitectureSimilaritySpec>[
        ArchitectureSimilaritySpec(
          id: 'sim_1',
          code: 'SIM-001',
          title: 'Réutilisation du pattern OIDC existant',
          category: ArchitectureSimilarityCategory.integrationPattern,
          sourceLabel: 'Portail Client',
          similarityScore: 82,
          similarityDescription: 'Même cinématique de jetons courts.',
          designRecommendation: 'Partager la librairie JWT existante.',
          status: ImpactDecisionStatus.proposed,
        ),
      ],
      risks: const <String>[
        'Risque de couplage fort avec le fournisseur SMTP pour les Magic Links',
      ],
    ),
  );

  final feat2 = SpecFeatureSpec(
    id: 'feat_billing',
    code: 'FEAT-02',
    name: 'Facturation TPE/PME',
    disabledSpecStages: const <SpecForgeStage>{SpecForgeStage.impactAnalysis},
    impactAnalysis: ImpactAnalysisSpec(
      findings: <ImpactFindingSpec>[
        ImpactFindingSpec(
          id: 'imp_iam_f2',
          code: 'IMP-001',
          targetKind: ImpactTargetKind.service,
          targetId: 'svc_iam',
          targetCode: 'iam-service',
          targetName: 'IAM Service',
          targetDomainId: 'dom_sec',
          targetDomainName: 'Sécurité',
          impactLevel: ImpactLevel.medium,
          actionType: ImpactActionType.integrate,
          similarityScore: 72,
          rationale: 'Vérification des rôles facturation par organisation.',
          proposedChanges: 'Consommer les claims RBAC organisationnels.',
          status: ImpactDecisionStatus.accepted,
        ),
        ImpactFindingSpec(
          id: 'imp_invoice_obj',
          code: 'IMP-002',
          targetKind: ImpactTargetKind.businessObject,
          targetId: 'obj_invoice',
          targetCode: 'Invoice',
          targetName: 'Facture',
          targetDomainId: 'dom_billing',
          targetDomainName: 'Facturation',
          impactLevel: ImpactLevel.low,
          actionType: ImpactActionType.reuse,
          similarityScore: 65,
          rationale: 'Réutilisation de la structure Facture.',
          status: ImpactDecisionStatus.rejected,
        ),
      ],
      risks: const <String>[
        'Synchronisation des numéros de facture séquentiels en multi-tenant',
      ],
    ),
  );

  final feat3 = SpecFeatureSpec(
    id: 'feat_empty',
    code: 'FEAT-03',
    name: 'Tableau de bord accueil',
  );

  return SpecForgeProject(
    id: 'proj_si_impact',
    name: 'Plateforme TPE-PME',
    initialIdea: 'Plateforme de gestion TPE/PME',
    initiatives: <SpecInitiative>[
      SpecInitiative(
        id: 'init_1',
        code: 'INIT-01',
        name: 'Socle & Facturation',
        features: <SpecFeatureSpec>[feat1, feat2, feat3],
      ),
    ],
    activeFeatureId: feat1.id,
    createdAt: now,
    updatedAt: now,
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('ProjectSiImpactAggregator', () {
    test('consolide les impacts, regroupe les actifs SI multi-FEAT et génère le Markdown', () {
      final project = _buildSampleProject();
      final report = ProjectSiImpactAggregator.build(project);

      expect(report.totalFindingsCount, 4);
      expect(report.activeFindingsCount, 3);
      expect(report.acceptedFindingsCount, 2);
      expect(report.proposedFindingsCount, 1);
      expect(report.rejectedFindingsCount, 1);
      expect(report.activeHighImpactCount, 1);
      expect(report.featuresWithFindingsCount, 2);
      expect(report.totalFeaturesCount, 3);
      expect(report.similarities, hasLength(1));
      expect(report.risks, hasLength(2));

      // IAM Service est impacté par FEAT-01 (high) et FEAT-02 (medium) -> regroupé en 1 actif SI
      expect(report.groupedAssets, hasLength(3));
      expect(report.activeImpactedAssetsCount, 2);
      final iamAsset = report.groupedAssets.firstWhere(
        (a) => a.targetId == 'svc_iam',
      );
      expect(iamAsset.distinctFeatureCount, 2);
      expect(iamAsset.maxImpactLevel, ImpactLevel.high);
      expect(
        iamAsset.actionTypes,
        containsAll(<ImpactActionType>[
          ImpactActionType.modify,
          ImpactActionType.integrate,
        ]),
      );

      final md = ProjectSiImpactAggregator.toMarkdown(report);
      expect(md, contains('# Impact sur le SI — Plateforme TPE-PME'));
      expect(md, contains('IAM Service'));
      expect(md, contains('FEAT-01'));
      expect(md, contains('FEAT-02'));
    });
  });

  group('Menu Spec « Impact sur le SI » & ProjectSiImpactView', () {
    testWidgets(
      'affiche la carte Impact sur le SI entre Revue & Audit et Estimation de coût IT, ouvre la liste, filtre, arbitre et saute vers la FEAT',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1600, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final store = _MemorySpecProjectStore()
          ..seedProject(_buildSampleProject());
        final controller = SpecForgeController(
          store: store,
          glossaryStore: _MemoryCompanyGlossaryStore(),
          modelDictionaryStore: _MemoryModelDictionaryStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(),
          enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
        );
        addTearDown(controller.dispose);
        await controller.initialize();

        await tester.pumpWidget(SuperSpecForgeApp(menuModeController: classicMenu(), controller: controller));
        await tester.pumpAndSettle();

        // 1. Présence et ordre exact dans la section Estimation :
        // project_audit < si_impact < cost_wizard
        final auditCard = find.byKey(const ValueKey('spec-link-project_audit'));
        final siImpactCard = find.byKey(const ValueKey('spec-link-si_impact'));
        final costCard = find.byKey(const ValueKey('spec-link-cost_wizard'));

        expect(auditCard, findsOneWidget);
        expect(siImpactCard, findsOneWidget);
        expect(costCard, findsOneWidget);
        expect(find.text(SpecLinksView.siImpactLabel), findsOneWidget);
        expect(find.text('3 impact(s) · 1 fort(s) · 2/3 FEAT'), findsOneWidget);

        final auditPos = tester.getTopLeft(auditCard);
        final siImpactPos = tester.getTopLeft(siImpactCard);
        final costPos = tester.getTopLeft(costCard);

        expect(siImpactPos.dy, auditPos.dy);
        expect(siImpactPos.dx, greaterThan(auditPos.dx));
        expect(costPos.dy, siImpactPos.dy);
        expect(costPos.dx, greaterThan(siImpactPos.dx));

        // 2. Ouverture de la vue Impact sur le SI
        await tester.tap(siImpactCard);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('project-si-impact-view')),
          findsOneWidget,
        );
        expect(
          find.text('Spec › Plateforme TPE-PME › Impact sur le SI'),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('si-impact-finding-feat_auth-imp_iam_f1')),
          findsOneWidget,
        );
        expect(
          find.byKey(
            const ValueKey('si-impact-finding-feat_billing-imp_iam_f2'),
          ),
          findsOneWidget,
        );

        // 3. Filtrage par type d'actif SI (Domaines applicatifs)
        await tester.tap(
          find.byKey(const ValueKey('si-impact-kind-domain')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(
            const ValueKey('si-impact-finding-feat_auth-imp_dom_sec_f1'),
          ),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('si-impact-finding-feat_auth-imp_iam_f1')),
          findsNothing,
        );

        // Réinitialisation des filtres
        await tester.tap(
          find.byKey(const ValueKey('si-impact-reset-filters-btn')),
        );
        await tester.pumpAndSettle();

        // 4. Arbitrage direct : valider IMP-001 de FEAT-01
        final acceptBtn = find.byKey(
          const ValueKey('si-impact-accept-feat_auth-imp_iam_f1'),
        );
        await tester.ensureVisible(acceptBtn);
        await tester.pumpAndSettle();
        await tester.tap(acceptBtn);
        await tester.pumpAndSettle();

        final updatedFinding = controller.project!
            .featureById('feat_auth')!
            .impactAnalysis
            .findings
            .firstWhere((f) => f.id == 'imp_iam_f1');
        expect(updatedFinding.status, ImpactDecisionStatus.accepted);

        // 5. Onglet « Par actif SI »
        await tester.tap(find.byKey(const ValueKey('si-impact-tab-assets')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('si-impact-assets-list')),
          findsOneWidget,
        );
        expect(find.text('2 FEAT'), findsOneWidget);

        // 6. Onglet « Similitudes & Risques »
        await tester.tap(
          find.byKey(const ValueKey('si-impact-tab-similarities-risks')),
        );
        await tester.pumpAndSettle();
        expect(
          find.text('Réutilisation du pattern OIDC existant'),
          findsOneWidget,
        );
        expect(
          find.textContaining('fournisseur SMTP'),
          findsOneWidget,
        );

        // 7. Retour à l'onglet Impacts des FEAT et saut direct vers FEAT-02
        // (même si l'étape 5 était désactivée sur FEAT-02, elle doit être activée)
        await tester.tap(find.byKey(const ValueKey('si-impact-tab-findings')));
        await tester.pumpAndSettle();
        final openFeat2Btn = find.byKey(
          const ValueKey('si-impact-open-feature-feat_billing-imp_iam_f2'),
        );
        await tester.ensureVisible(openFeat2Btn);
        await tester.pumpAndSettle();
        await tester.tap(openFeat2Btn);
        await tester.pumpAndSettle();

        expect(controller.project!.activeFeatureId, 'feat_billing');
        expect(
          controller.project!.currentStage,
          SpecForgeStage.impactAnalysis,
        );
        expect(
          controller.project!.isStageEnabled(SpecForgeStage.impactAnalysis),
          isTrue,
        );
        expect(
          find.byKey(const ValueKey('impact-header-bar')),
          findsOneWidget,
        );

        // 8. Retour arrière vers Impact sur le SI
        final backBtn = find.byTooltip('Retour à Impact sur le SI');
        expect(backBtn, findsOneWidget);
        await tester.tap(backBtn);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('project-si-impact-view')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'affiche un état vide avec accès rapide à la Recherche d’impact lorsqu’aucune FEAT n’a d’impact',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final now = DateTime(2026, 5, 1);
        final emptyProject = SpecForgeProject(
          id: 'proj_no_impacts',
          name: 'Projet Vierge',
          initialIdea: 'Nouveau projet sans impacts',
          createdAt: now,
          updatedAt: now,
        );

        final store = _MemorySpecProjectStore()..seedProject(emptyProject);
        final controller = SpecForgeController(
          store: store,
          glossaryStore: _MemoryCompanyGlossaryStore(),
          modelDictionaryStore: _MemoryModelDictionaryStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(),
          enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
        );
        addTearDown(controller.dispose);
        await controller.initialize();

        await tester.pumpWidget(SuperSpecForgeApp(menuModeController: classicMenu(), controller: controller));
        await tester.pumpAndSettle();

        expect(find.text('Aucun impact identifié · 1 FEAT'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('spec-link-si_impact')));
        await tester.pumpAndSettle();

        expect(
          find.text('Aucun impact sur le SI identifié dans les FEAT'),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('si-impact-empty-open-feature-btn')),
          findsOneWidget,
        );
      },
    );
  });
}
