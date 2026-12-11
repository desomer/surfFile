import 'package:flutter_test/flutter_test.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

SpecForgeProject _buildSampleProject({bool fullyValidated = true}) {
  final now = DateTime.utc(2026, 6, 1);
  final feature = SpecFeatureSpec(
    id: 'feat_checkout',
    code: 'FEAT-01',
    name: 'Tunnel de paiement',
    description: 'Permettre aux acheteurs de valider et payer une commande.',
    targetRelease: 'MVP',
    priority: RequirementPriority.must,
    status: fullyValidated
        ? SpecPortfolioStatus.validated
        : SpecPortfolioStatus.inProgress,
    vision: SpecVision(
      ideaSummary: 'Paiement en ligne sécurisé',
      valueProposition: 'Réduire l’abandon panier de 20 %',
      objectives: const ['Taux de conversion > 85 %', 'Latence < 400 ms'],
      personas: [
        SpecPersona(
          id: 'pers_buyer',
          name: 'Acheteur',
          role: 'Client final',
        ),
      ],
      outOfScope: const ['Paiement en cryptomonnaie'],
    ),
    cahierDesCharges: SpecCahierDesCharges(
      functionalRequirements: [
        FunctionalRequirement(
          id: 'req_cart',
          code: 'EXF-001',
          title: 'Valider le panier',
          description: 'L’acheteur confirme son panier avant paiement.',
          priority: RequirementPriority.must,
          actorIds: const ['pers_buyer'],
          acceptanceCriteria: const ['Le montant TTC est recalculé.'],
        ),
        FunctionalRequirement(
          id: 'req_pay',
          code: 'EXF-002',
          title: 'Régler par carte bancaire',
          description: 'Déclenche une autorisation 3DS.',
          priority: RequirementPriority.must,
          actorIds: const ['pers_buyer'],
        ),
        FunctionalRequirement(
          id: 'req_invoice',
          code: 'EXF-003',
          title: 'Télécharger la facture PDF',
          description: 'Permet de récupérer le justificatif.',
          priority: RequirementPriority.could,
          actorIds: const ['pers_buyer'],
        ),
      ],
    ),
    businessObjects: [
      BusinessObjectSpec(id: 'obj_order', name: 'Order'),
    ],
    businessRules: [
      BusinessRuleSpec(
        id: 'rg_amount',
        code: 'RG-001',
        title: 'Montant positif obligatoire',
        category: BusinessRuleCategory.validation,
        condition: 'montant <= 0',
        effect: 'Refuser la validation',
      ),
      BusinessRuleSpec(
        id: 'rg_auth',
        code: 'RG-002',
        title: 'Acheteur authentifié requis',
        category: BusinessRuleCategory.permission,
        condition: 'session anonyme',
        effect: 'Rediriger vers la connexion',
      ),
    ],
    stageStates: {
      for (final st in SpecFeatureSpec.featureScopedStages)
        st: SpecStageState(
          stage: st,
          status: fullyValidated
              ? SpecStageStatus.validated
              : SpecStageStatus.inProgress,
        ),
    },
    uxSpec: UxForgeSpec(
      journeys: [
        UxJourneySpec(
          id: 'jrn_checkout',
          code: 'JRN-001',
          name: 'Parcours paiement',
          personaId: 'pers_buyer',
          requirementIds: const ['req_cart', 'req_pay'],
        ),
      ],
      screens: [
        UxScreenSpec(
          id: 'scr_cart',
          code: 'SCR-001',
          name: 'Récapitulatif panier',
          routeId: '/checkout/cart',
          purpose: 'Vérifier les lignes et totaux',
          personaIds: const ['pers_buyer'],
          requirementIds: const ['req_cart'],
          actions: [
            UxScreenAction(
              id: 'act_confirm',
              label: 'Confirmer',
              businessRuleIds: const ['rg_amount'],
            ),
          ],
        ),
        UxScreenSpec(
          id: 'scr_pay',
          code: 'SCR-002',
          name: 'Paiement CB',
          routeId: '/checkout/pay',
          purpose: 'Saisir la carte et valider 3DS',
          personaIds: const ['pers_buyer'],
          requirementIds: const ['req_pay'],
          actions: [
            UxScreenAction(
              id: 'act_pay',
              label: 'Payer',
              businessRuleIds: const ['rg_auth'],
            ),
          ],
        ),
      ],
      stageStates: {
        for (final st in UxForgeStage.values)
          st: UxStageState(
            stage: st,
            status: fullyValidated
                ? SpecStageStatus.validated
                : SpecStageStatus.inProgress,
          ),
      },
    ),
    qaSpec: QaForgeSpec(
      fixtures: [
        QaFixtureSpec(
          id: 'fix_order',
          code: 'FIX-001',
          name: 'Commande nominale',
        ),
      ],
      features: [
        GherkinFeatureSpec(
          id: 'bdd_cart',
          code: 'BDD-001',
          title: 'Validation du panier',
          personaId: 'pers_buyer',
          narrative:
              'En tant que Acheteur\nJe veux valider mon panier\nAfin de passer au règlement en confiance',
          scenarios: [
            GherkinScenarioSpec(
              id: 'scn_cart_ok',
              code: 'SCN-001',
              title: 'Validation nominale du panier',
              requirementIds: const ['EXF-001'],
              businessRuleIds: const ['RG-001'],
              journeyIds: const ['JRN-001'],
              screenIds: const ['SCR-001'],
              fixtureIds: const ['FIX-001'],
              steps: [
                GherkinStep(
                  id: 's1',
                  keyword: GherkinStepKeyword.given,
                  text: 'un panier contenant 2 articles valides',
                ),
                GherkinStep(
                  id: 's2',
                  keyword: GherkinStepKeyword.when,
                  text: 'l’acheteur confirme son panier',
                ),
                GherkinStep(
                  id: 's3',
                  keyword: GherkinStepKeyword.then,
                  text: 'la commande passe au statut prêt à payer',
                ),
              ],
            ),
          ],
        ),
        GherkinFeatureSpec(
          id: 'bdd_pay',
          code: 'BDD-002',
          title: 'Paiement par carte bancaire',
          personaId: 'pers_buyer',
          narrative:
              'En tant que Acheteur\nJe veux payer par carte\nAfin de finaliser mon achat',
          scenarios: [
            GherkinScenarioSpec(
              id: 'scn_pay_ok',
              code: 'SCN-002',
              title: 'Paiement CB accepté',
              requirementIds: const ['EXF-002'],
              businessRuleIds: const ['RG-002'],
              screenIds: const ['SCR-002'],
              steps: [
                GherkinStep(
                  id: 's4',
                  keyword: GherkinStepKeyword.given,
                  text: 'un acheteur authentifié avec une commande validée',
                ),
                GherkinStep(
                  id: 's5',
                  keyword: GherkinStepKeyword.when,
                  text: 'il soumet une carte valide',
                ),
                GherkinStep(
                  id: 's6',
                  keyword: GherkinStepKeyword.then,
                  text: 'le paiement est confirmé',
                ),
              ],
            ),
          ],
        ),
      ],
      stageStates: {
        for (final st in QaForgeStage.values)
          st: QaStageState(
            stage: st,
            status: fullyValidated
                ? SpecStageStatus.validated
                : SpecStageStatus.inProgress,
          ),
      },
    ),
  );

  return SpecForgeProject(
    id: 'proj_shop',
    name: 'E-Commerce',
    initialIdea: 'Boutique en ligne',
    createdAt: now,
    updatedAt: now,
    initiatives: [
      SpecInitiative(
        id: 'init_checkout',
        code: 'INIT-01',
        name: 'Conversion & Paiement',
        features: [feature],
      ),
    ],
    activeFeatureId: feature.id,
  );
}

void main() {
  group('RunRequestLinks — Traçabilité Feature & Export', () {
    test('sérialise/désérialise featureId + artefacts et reste rétro-compatible', () {
      // Ancien JSON sans champs Feature
      final legacy = RunRequestLinks.fromJson(const <String, Object?>{
        'projectId': 'proj_1',
        'runTaskIds': <String>[],
        'adrIds': <String>[],
        'externalRef': 'JIRA-10',
      });
      expect(legacy.featureId, isNull);
      expect(legacy.hasFeatureTraceability, isFalse);
      expect(legacy.tracedArtifactsCount, 0);

      // Nouveau JSON complet
      final rich = RunRequestLinks(
        projectId: 'proj_shop',
        initiativeId: 'init_checkout',
        featureId: 'feat_checkout',
        requirementIds: const ['req_cart'],
        businessRuleIds: const ['rg_amount'],
        screenIds: const ['scr_cart'],
        gherkinScenarioIds: const ['scn_cart_ok'],
      );
      expect(rich.hasFeatureTraceability, isTrue);
      expect(rich.tracedArtifactsCount, 4);

      final roundTrip = RunRequestLinks.fromJson(rich.toJson());
      expect(roundTrip, equals(rich));

      final req = RunRequest(
        id: 'r1',
        code: 'REQ-001',
        title: 'Valider le panier',
        links: rich,
      );
      final yaml = RunRequestExporter.toYaml(req);
      expect(yaml, contains('featureId: feat_checkout'));
      expect(yaml, contains('requirementIds:'));
      expect(yaml, contains('gherkinScenarioIds:'));

      final md = RunRequestExporter.toMarkdown(req);
      expect(md, contains('**Feature Spec** : `feat_checkout`'));
      expect(md, contains('**Scénarios Gherkin (SCN)** : `scn_cart_ok`'));
    });
  });

  group('UserStorySlicingEngine — Readiness, Slicing, Couverture & Resync', () {
    test('évalue la maturité des 3 piliers (validée vs partielle)', () {
      final validProj = _buildSampleProject(fullyValidated: true);
      final validReport = UserStorySlicingEngine.evaluateReadiness(
        validProj,
        validProj.activeFeature,
      );
      expect(validReport.isFullyValidated, isTrue);
      expect(validReport.warnings, isEmpty);
      expect(validReport.readinessPercent, 100);
      expect(validReport.gherkinScenariosCount, 2);

      final partialProj = _buildSampleProject(fullyValidated: false);
      final partialReport = UserStorySlicingEngine.evaluateReadiness(
        partialProj,
        partialProj.activeFeature,
      );
      expect(partialReport.isFullyValidated, isFalse);
      expect(partialReport.warnings, isNotEmpty);
      expect(partialReport.hasAnyActionableArtifact, isTrue);
    });

    test('génère des drafts déterministes selon les stratégies + Enabler + doublons', () {
      final project = _buildSampleProject();
      final feature = project.activeFeature;

      // Mode SPIDR + Enabler
      final spidr = UserStorySlicingEngine.generateDeterministicDrafts(
        project: project,
        feature: feature,
        config: UserStorySlicingConfig(
          strategy: UserStorySlicingStrategy.verticalSpidr,
          includeTechnicalEnabler: true,
        ),
        existingBacklogRequests: [
          RunRequest(
            id: 'existing_1',
            code: 'REQ-010',
            title: 'Validation du panier',
            links: RunRequestLinks(featureId: feature.id),
          ),
        ],
      );
      expect(spidr.length, 3); // 1 enabler + 2 stories BDD
      expect(spidr.first.type, RunRequestType.technicalEnhancement);
      expect(spidr[1].dependsOnDraftIds, contains(spidr.first.id));
      expect(spidr[1].existingRequestId, 'existing_1');
      expect(spidr[1].asA, 'Acheteur');
      expect(spidr[1].gherkinScenarioIds, contains('scn_cart_ok'));
      expect(spidr[1].requirementIds, contains('req_cart'));
      expect(spidr[1].screenIds, contains('scr_cart'));
      expect(spidr[1].businessRuleIds, contains('rg_amount'));

      // Mode par écran UX
      final byScreen = UserStorySlicingEngine.generateDeterministicDrafts(
        project: project,
        feature: feature,
        config: UserStorySlicingConfig(
          strategy: UserStorySlicingStrategy.byUxScreen,
        ),
      );
      expect(byScreen.length, 2);
      expect(byScreen.first.screenIds, ['scr_cart']);
      expect(byScreen.last.screenIds, ['scr_pay']);
    });

    test('analyse couverture 100%, orphelins, cycles INVEST, fusion/scission et buildRunRequests', () {
      final project = _buildSampleProject();
      final initiative = project.activeInitiative;
      final feature = project.activeFeature;

      final drafts = UserStorySlicingEngine.generateDeterministicDrafts(
        project: project,
        feature: feature,
        config: UserStorySlicingConfig(
          strategy: UserStorySlicingStrategy.byGherkinFeature,
          includedPriorities: const {
            RequirementPriority.must,
            RequirementPriority.should,
            RequirementPriority.could,
          },
        ),
      );

      final coverage = UserStorySlicingEngine.analyzeCoverageAndInvest(
        feature: feature,
        drafts: drafts,
      );
      expect(coverage.totalUncoveredCount, 0);
      expect(coverage.overallCoveragePercent, 100);
      expect(coverage.hasDependencyCycle, isFalse);

      // Si on désélectionne la 2e story, EXF-002 / RG-002 / SCR-002 / SCN-002 deviennent orphelins
      final partialDrafts = [
        drafts[0],
        drafts[1].copyWith(selected: false),
        drafts[2],
      ];
      final partialCov = UserStorySlicingEngine.analyzeCoverageAndInvest(
        feature: feature,
        drafts: partialDrafts,
      );
      expect(partialCov.uncoveredRequirementIds, contains('req_pay'));
      expect(partialCov.uncoveredRuleIds, contains('rg_auth'));
      expect(partialCov.uncoveredScreenIds, contains('scr_pay'));
      expect(partialCov.uncoveredScenarioIds, contains('scn_pay_ok'));

      // Détection de cycle de dépendances
      final cyclic = [
        drafts[0].copyWith(dependsOnDraftIds: [drafts[1].id]),
        drafts[1].copyWith(dependsOnDraftIds: [drafts[0].id]),
      ];
      final cyclicCov = UserStorySlicingEngine.analyzeCoverageAndInvest(
        feature: feature,
        drafts: cyclic,
      );
      expect(cyclicCov.hasDependencyCycle, isTrue);
      expect(cyclicCov.hasBlockingErrors, isTrue);

      // Scission & fusion
      final (p1, p2) = UserStorySlicingEngine.splitDraft(drafts[0]);
      expect(p2.dependsOnDraftIds, contains(p1.id));
      final merged = UserStorySlicingEngine.mergeDrafts(p1, p2);
      expect(merged.requirementIds, containsAll(drafts[0].requirementIds));

      // Matérialisation en RunRequest avec relations inter-stories et Markdown Gherkin
      final orderedWithDep = [
        drafts[0],
        drafts[1].copyWith(dependsOnDraftIds: [drafts[0].id]),
      ];
      final requests = UserStorySlicingEngine.buildRunRequestsFromDrafts(
        drafts: orderedWithDep,
        project: project,
        initiative: initiative,
        feature: feature,
        targetCatalog: RunCatalog.empty,
      );
      expect(requests.length, 2);
      expect(requests[0].code, 'REQ-001');
      expect(requests[1].code, 'REQ-002');
      expect(requests[0].links.featureId, feature.id);
      expect(requests[1].links.relations.single.targetRequestId, requests[0].id);
      expect(
        requests[1].links.relations.single.kind,
        RunRequestLinkKind.isBlockedBy,
      );
      expect(requests[0].acceptanceCriteria, contains('Étant donné'));
      expect(requests[0].acceptanceCriteria, contains('SCN-001'));

      // Resynchronisation détecte une modification si le ticket a dérivé
      final drifted = requests[0].copyWith(
        description: 'Ancienne description obsolète',
      );
      final resync = UserStorySlicingEngine.buildResyncPreview(
        request: drifted,
        project: project,
        feature: feature,
      );
      expect(resync.descriptionChanged, isTrue);
      expect(resync.proposedDescription, contains('EXF-001'));
    });

    test(
      'reconcileExistingRequests évite les collisions N→1, respecte pinned/unlinked et protège buildRunRequestsFromDrafts',
      () {
        final project = _buildSampleProject();
        final initiative = project.activeInitiative;
        final feature = project.activeFeature;

        // 1. Un gros ticket monolithique (5 EXF) ne doit pas matcher 5 petites
        //    stories (1 EXF chacune, Jaccard 0.2 < 0.5).
        final monolithic = RunRequest(
          id: 'req_mono',
          code: 'REQ-001',
          title: 'Feature complète historique',
          links: RunRequestLinks(
            featureId: feature.id,
            requirementIds: const ['r1', 'r2', 'r3', 'r4', 'r5'],
          ),
        );
        final smallSlices = [
          for (var i = 1; i <= 5; i++)
            UserStoryDraft(
              id: 'us_$i',
              order: i,
              title: 'Tranche verticale $i',
              requirementIds: ['r$i'],
            ),
        ];
        final reconciledMono = UserStorySlicingEngine.reconcileExistingRequests(
          drafts: smallSlices,
          featureId: feature.id,
          existingBacklogRequests: [monolithic],
        );
        expect(
          reconciledMono.every((d) => d.existingRequestId == null),
          isTrue,
        );

        // 2. Deux brouillons qui partagent chacun 50 % des EXF d'un même ticket
        //    ne doivent pas tous les deux s'y rattacher (appariement 1-pour-1).
        final sharedReq = RunRequest(
          id: 'req_shared',
          code: 'REQ-002',
          title: 'Parcours panier et paiement',
          links: RunRequestLinks(
            featureId: feature.id,
            requirementIds: const ['req_cart', 'req_pay'],
          ),
        );
        final twoDrafts = [
          UserStoryDraft(
            id: 'us_a',
            order: 1,
            title: 'Panier seul',
            requirementIds: const ['req_cart'],
          ),
          UserStoryDraft(
            id: 'us_b',
            order: 2,
            title: 'Paiement seul',
            requirementIds: const ['req_pay'],
          ),
        ];
        final reconciledOneToOne =
            UserStorySlicingEngine.reconcileExistingRequests(
              drafts: twoDrafts,
              featureId: feature.id,
              existingBacklogRequests: [sharedReq],
            );
        final matchedIds = reconciledOneToOne
            .map((d) => d.existingRequestId)
            .whereType<String>()
            .toList();
        expect(matchedIds, ['req_shared']);

        // 3. Respect de unlinkedDraftIds et préservation prioritaire de pinnedRequestIds
        final pinnedReq = RunRequest(
          id: 'req_pinned',
          code: 'REQ-003',
          title: 'Titre renommé par l’IA',
          links: RunRequestLinks(featureId: feature.id),
        );
        final reconciledFlags =
            UserStorySlicingEngine.reconcileExistingRequests(
              drafts: [
                UserStoryDraft(
                  id: 'us_a',
                  order: 1,
                  title: 'Panier seul',
                  requirementIds: const ['req_cart'],
                ),
                UserStoryDraft(
                  id: 'us_b',
                  order: 2,
                  title: 'Story totalement réécrite',
                  existingRequestId: 'req_pinned',
                ),
              ],
              featureId: feature.id,
              existingBacklogRequests: [sharedReq, pinnedReq],
              pinnedRequestIds: const {'req_pinned'},
              unlinkedDraftIds: const {'us_a'},
            );
        expect(reconciledFlags[0].existingRequestId, isNull);
        expect(reconciledFlags[1].existingRequestId, 'req_pinned');

        // 4. Garde-fou buildRunRequestsFromDrafts : même si 2 drafts portent
        //    le même existingRequestId, 2 IDs distincts sont générés.
        final catalogWithExisting = RunCatalog.empty.upsertRequest(sharedReq);
        final built = UserStorySlicingEngine.buildRunRequestsFromDrafts(
          drafts: [
            UserStoryDraft(
              id: 'us_dup_1',
              order: 1,
              title: 'Story 1',
              existingRequestId: sharedReq.id,
            ),
            UserStoryDraft(
              id: 'us_dup_2',
              order: 2,
              title: 'Story 2',
              existingRequestId: sharedReq.id,
            ),
          ],
          project: project,
          initiative: initiative,
          feature: feature,
          targetCatalog: catalogWithExisting,
        );
        expect(built, hasLength(2));
        expect(built[0].id, sharedReq.id);
        expect(built[0].code, sharedReq.code);
        expect(built[1].id, isNot(sharedReq.id));
        expect(built[1].code, isNot(sharedReq.code));
      },
    );
  });
}
