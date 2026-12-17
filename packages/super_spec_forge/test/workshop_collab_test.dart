import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

class _FakeCollabAiService implements SpecAiService {
  _FakeCollabAiService(this._handler);

  final String Function(
    String prompt,
    String systemInstruction,
    List<VibeToolDeclaration> tools,
  )
  _handler;

  final List<List<String>> capturedToolNamesByCall = <List<String>>[];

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
    capturedToolNamesByCall.add(tools.map((t) => t.name).toList());
    final raw = _handler(prompt, systemInstructionOverride ?? '', tools);
    yield GeminiStreamEvent(
      deltaText: raw,
      accumulatedText: raw,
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

SpecAiContextInspection _sampleInspectionWithMutatingTools() {
  return SpecAiContextInspection(
    preview: SpecAiContextSnapshot(
      scopeKey: 'spec:proj1:feat1:specifications',
      title: 'Business Analyst · Étape Spec',
      isLivePreview: true,
      capturedAt: DateTime.utc(2026, 12, 16),
      speedMode: VibeAiSpeedMode.fast,
      questioningLevel: VibeQuestioningLevel.balanced,
      enforceJsonResponse: true,
      systemInstruction: 'Agent natif',
      staticGuide: 'Guide',
      prompt: 'Projet Atlas — EXF-001 Paiement en ligne — <message utilisateur (aperçu)>',
      tools: <VibeToolDeclaration>[
        VibeToolDeclaration(
          name: 'get_requirements_summary',
          description: 'Lecture des exigences',
          parametersSchema: const <String, Object?>{'type': 'object'},
        ),
        VibeToolDeclaration(
          name: 'extract_array_to_business_object',
          description: 'Mutation interdite',
          parametersSchema: const <String, Object?>{'type': 'object'},
        ),
        VibeToolDeclaration(
          name: 'focus_stage_or_object',
          description: 'Pilotage UI interdit',
          parametersSchema: const <String, Object?>{'type': 'object'},
        ),
        VibeToolDeclaration(
          name: 'create_run_request',
          description: 'Création interdite',
          parametersSchema: const <String, Object?>{'type': 'object'},
        ),
      ],
    ),
  );
}

void main() {
  group('ElicitationCatalog & Modèles collab', () {
    test('expose 10 lentilles et des recommandations adaptées par atelier', () {
      expect(ElicitationCatalog.defaultLenses.length, 10);
      for (final lens in ElicitationCatalog.defaultLenses) {
        expect(() => lens.validate(), returnsNormally);
        final roundTrip = ElicitationLens.fromJson(lens.toJson());
        expect(roundTrip, equals(lens));
      }
      final adrLenses = ElicitationCatalog.recommendedFor(SpecWorkshopKind.adr);
      expect(adrLenses.map((l) => l.id), contains(ElicitationCatalog.devilsAdvocateId));
      final qaLenses = ElicitationCatalog.recommendedFor(SpecWorkshopKind.qa);
      expect(qaLenses.map((l) => l.id), contains(ElicitationCatalog.edgeCasesId));
    });

    test('sérialise et restaure WorkshopCollabSession + synthèse', () {
      final session = WorkshopCollabSession(
        id: 'collab_1',
        scopeKey: 'spec:p1:f1:vision',
        workshopKind: SpecWorkshopKind.specVision,
        workshopTitle: 'Cadrage & Acteurs — Atlas',
        mode: WorkshopCollabMode.elicitation,
        lenses: <ElicitationLens>[ElicitationCatalog.defaultLenses.first],
        goalNotes: 'Vérifier les angles morts',
        synthesis: WorkshopCollabSynthesis(
          executiveSummary: 'Deux risques majeurs détectés.',
          decisions: const <String>['Limiter le MVP au paiement carte'],
          findings: const <CollabFinding>[
            CollabFinding(
              id: 'fnd_1',
              lensId: ElicitationCatalog.redTeamId,
              lensName: 'Red Team',
              severity: CollabFindingSeverity.critical,
              title: 'Absence d’idempotence paiement',
              evidence: 'EXF-001 ne mentionne aucune clé d’idempotence.',
              impact: 'Double débit client sur retry réseau.',
              recommendation: 'Ajouter une règle RG d’idempotence.',
              targetRef: 'EXF-001',
              linkedActionId: 'act_1',
            ),
          ],
          actionItems: const <CollabActionItem>[
            CollabActionItem(
              id: 'act_1',
              title: 'Ajouter clé d’idempotence',
              concreteChange: 'Ajouter une exigence ENF d’idempotence sur EXF-001.',
              rationale: 'Évite les doubles débits.',
              targetRef: 'EXF-001',
              priority: CollabActionPriority.must,
              category: CollabActionCategory.riskMitigation,
              sourceLabel: 'Red Team',
            ),
          ],
        ),
        appliedActionIds: const <String>{'act_1'},
      );

      final restored = WorkshopCollabSession.fromJson(session.toJson());
      expect(restored.id, 'collab_1');
      expect(restored.scopeKey, 'spec:p1:f1:vision');
      expect(restored.mode, WorkshopCollabMode.elicitation);
      expect(restored.synthesis?.findings.length, 1);
      expect(restored.synthesis?.actionItems.single.priority, CollabActionPriority.must);
      expect(restored.appliedActionIds, contains('act_1'));
      expect(restored.pendingActionsCount, 0);
    });
  });

  group('LocalWorkshopCollabStore (.local/)', () {
    late Directory tempRoot;
    late LocalWorkshopCollabStore store;

    setUp(() {
      tempRoot = Directory.systemTemp.createTempSync('ssf_collab_store_');
      store = LocalWorkshopCollabStore(tempRoot);
    });

    tearDown(() {
      if (tempRoot.existsSync()) {
        tempRoot.deleteSync(recursive: true);
      }
    });

    test('persiste index, sessions et presets sous .local/workshop_collab/', () async {
      final session = WorkshopCollabSession(
        id: 'collab_abc',
        scopeKey: 'adr:ADR-0001',
        workshopKind: SpecWorkshopKind.adr,
        workshopTitle: 'ADR-0001 — Event Bus',
        mode: WorkshopCollabMode.partyMode,
        participants: ThreeAmigosCatalog.initialSelection,
      );

      final index = await store.saveSession(session);
      expect(store.indexFile.path, contains('.local'));
      expect(store.indexFile.existsSync(), isTrue);
      expect(store.sessionFileFor('collab_abc').existsSync(), isTrue);
      expect(index.length, 1);
      expect(index.single.scopeKey, 'adr:ADR-0001');

      final loaded = await store.loadSession('collab_abc');
      expect(loaded?.workshopTitle, 'ADR-0001 — Event Bus');

      final presets = WorkshopCollabCustomPresets(
        customParticipants: const <ThreeAmigosParticipant>[
          ThreeAmigosParticipant(
            id: 'custom_dpo',
            name: 'DPO RGPD',
            role: 'Conformité données',
            focusPrompt: 'Traque la conformité RGPD et rétention PII.',
            isCustom: true,
          ),
        ],
        customLenses: const <ElicitationLens>[
          ElicitationLens(
            id: 'lens_rgaa',
            name: 'Audit RGAA',
            shortLabel: 'RGAA',
            category: ElicitationLensCategory.nonFunctional,
            description: 'Accessibilité WCAG/RGAA',
            promptDirective: 'Vérifie contrastes, clavier et lecteurs d’écran.',
            isCustom: true,
          ),
        ],
      );
      await store.saveCustomPresets(presets);
      final loadedPresets = await store.loadCustomPresets();
      expect(loadedPresets.customParticipants.single.name, 'DPO RGPD');
      expect(loadedPresets.customLenses.single.shortLabel, 'RGAA');

      final afterDelete = await store.deleteSession('collab_abc');
      expect(afterDelete, isEmpty);
      expect(await store.loadSession('collab_abc'), isNull);
    });
  });

  group('WorkshopCollabAiEngine garde-fous lecture seule & handoff', () {
    test('exclut strictement tous les outils mutateurs et de pilotage UI', () {
      for (final mutating in SpecMcpServerController.mutatingOrUiToolNames) {
        expect(
          WorkshopCollabAiEngine.isStrictlyReadOnlyTool(mutating),
          isFalse,
          reason: '$mutating ne doit jamais être autorisé en lecture seule',
        );
      }
      for (final actionTool in SpecForgeToolRegistry.runRequestActionToolNames) {
        expect(
          WorkshopCollabAiEngine.isStrictlyReadOnlyTool(actionTool),
          isFalse,
        );
      }
      expect(
        WorkshopCollabAiEngine.isStrictlyReadOnlyTool('get_requirements_summary'),
        isTrue,
      );

      final filtered = WorkshopCollabAiEngine.readOnlyToolsFor(
        inspection: _sampleInspectionWithMutatingTools(),
        hasActiveProject: true,
      );
      expect(filtered, contains('get_requirements_summary'));
      expect(filtered, isNot(contains('extract_array_to_business_object')));
      expect(filtered, isNot(contains('focus_stage_or_object')));
      expect(filtered, isNot(contains('create_run_request')));
    });

    test('fusionne deux passes d’élicitation sans collision d’ID et compile le handoff', () {
      final pass1 = WorkshopCollabAiEngine.parseElicitationRaw(
        jsonEncode(<String, Object?>{
          'message': 'Passe Red Team',
          'executiveSummary': 'Résumé 1',
          'findings': [
            {
              'id': 'fnd_1',
              'severity': 'critical',
              'title': 'Faille 1',
              'evidence': 'Constat 1',
              'recommendation': 'Fix 1',
              'targetRef': 'RG-001',
              'linkedActionId': 'act_1',
            },
          ],
          'actionItems': [
            {
              'id': 'act_1',
              'title': 'Corriger RG-001',
              'concreteChange': 'Ajouter validation stricte sur RG-001.',
              'priority': 'must',
              'category': 'risk_mitigation',
              'targetRef': 'RG-001',
            },
          ],
        }),
        activeLenses: <ElicitationLens>[ElicitationCatalog.defaultLenses[0]],
      );

      final pass2 = WorkshopCollabAiEngine.parseElicitationRaw(
        jsonEncode(<String, Object?>{
          'message': 'Passe Cas limites',
          'executiveSummary': 'Résumé 2',
          'findings': [
            {
              'id': 'fnd_1',
              'severity': 'high',
              'title': 'Cas limite montant nul',
              'evidence': 'Constat 2',
              'recommendation': 'Refuser montant <= 0',
              'targetRef': 'RG-002',
              'linkedActionId': 'act_1',
            },
          ],
          'actionItems': [
            {
              'id': 'act_1',
              'title': 'Bloquer montant <= 0',
              'concreteChange': 'Rejeter les montants négatifs ou nuls.',
              'priority': 'should',
              'category': 'add',
              'targetRef': 'RG-002',
            },
          ],
        }),
        activeLenses: <ElicitationLens>[ElicitationCatalog.defaultLenses[2]],
      );

      final merged = WorkshopCollabAiEngine.mergeSyntheses(
        pass1.synthesis,
        pass2.synthesis,
      );
      expect(merged.findings.length, 2);
      expect(merged.actionItems.length, 2);
      expect(
        merged.actionItems.map((a) => a.id).toSet().length,
        2,
      );

      final session = WorkshopCollabSession(
        id: 'collab_h1',
        scopeKey: 'spec:p1:f1:businessRules',
        workshopKind: SpecWorkshopKind.specBusinessRules,
        workshopTitle: 'Règles de gestion — Atlas',
        mode: WorkshopCollabMode.elicitation,
        lenses: <ElicitationLens>[
          ElicitationCatalog.defaultLenses[0],
          ElicitationCatalog.defaultLenses[2],
        ],
        synthesis: merged,
      );

      final handoff = WorkshopCollabAiEngine.buildNativeApplyPrompt(
        session: session,
        selectedActions: <CollabActionItem>[merged.actionItems.first],
        dismissedReasons: <String, String>{
          merged.actionItems.last.id: 'Déjà géré par le PSP externe',
        },
      );
      expect(handoff, contains('Corriger RG-001'));
      expect(handoff, contains('POINTS VOLONTAIREMENT ÉCARTÉS'));
      expect(handoff, contains('Déjà géré par le PSP externe'));

      final md = WorkshopCollabAiEngine.exportSessionMarkdown(session);
      expect(md, contains('# Élicitation avancée — Règles de gestion — Atlas'));
      expect(md, contains('Faille 1'));
    });
  });

  group('Flux bout-en-bout Contrôleur & WorkshopCollabDialog', () {
    late Directory tempRoot;

    setUp(() {
      tempRoot = Directory.systemTemp.createTempSync('ssf_collab_e2e_');
    });

    tearDown(() {
      if (tempRoot.existsSync()) {
        tempRoot.deleteSync(recursive: true);
      }
    });

    testWidgets(
      'lance une Élicitation, escalade en Party Mode et applique via handoff natif',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final fakeAi = _FakeCollabAiService((prompt, sys, tools) {
          if (sys.contains('Challenger d’Élicitation Avancée')) {
            return jsonEncode(<String, Object?>{
              'message': 'Audit Red Team terminé : 1 faille critique trouvée.',
              'executiveSummary': 'Idempotence manquante sur EXF-001.',
              'keyPoints': ['EXF-001 sans idempotence'],
              'findings': [
                {
                  'id': 'fnd_rt1',
                  'lensId': 'red_team',
                  'lensName': 'Red Team',
                  'severity': 'critical',
                  'title': 'Clé d’idempotence manquante',
                  'evidence': 'EXF-001 ne décrit pas les retries réseau.',
                  'impact': 'Risque de double facturation.',
                  'recommendation': 'Imposer un header Idempotency-Key.',
                  'targetRef': 'EXF-001',
                  'linkedActionId': 'act_rt1',
                },
              ],
              'actionItems': [
                {
                  'id': 'act_rt1',
                  'title': 'Exiger Idempotency-Key sur EXF-001',
                  'concreteChange':
                      'Ajouter un critère d’acceptation d’idempotence sur EXF-001.',
                  'rationale': 'Évite la double facturation.',
                  'targetRef': 'EXF-001',
                  'priority': 'must',
                  'category': 'risk_mitigation',
                  'sourceLabel': 'Red Team',
                  'selectedByDefault': true,
                },
              ],
              'askUser': null,
            });
          }
          if (sys.contains('Facilitateur')) {
            return jsonEncode(<String, Object?>{
              'message': 'Synthèse Party Mode consolidée.',
              'executiveSummary': 'Consensus PO + Architecte sur l’idempotence.',
              'decisions': ['Clé UUID v4 côté client avec TTL 24h'],
              'actionItems': [
                {
                  'id': 'act_pm1',
                  'title': 'Spécifier TTL 24h sur Idempotency-Key',
                  'concreteChange':
                      'Documenter le TTL 24h et le code HTTP 409 en cas de payload divergent.',
                  'rationale': 'Consensus PO + Architecte.',
                  'targetRef': 'EXF-001',
                  'priority': 'must',
                  'category': 'add',
                  'sourceLabel': 'PO & Architecte',
                  'selectedByDefault': true,
                },
              ],
              'risks': ['Stockage des clés à dimensionner'],
              'openQuestions': [],
              'askUser': null,
            });
          }
          return jsonEncode(<String, Object?>{
            'message': 'Analyse de l’intervenant sur EXF-001.',
            'keyPoints': ['TTL 24h recommandé'],
            'openQuestions': [],
            'risksIdentified': ['Concurrence sur double clic'],
            'askUser': null,
          });
        });

        final controller = SpecForgeController(
          store: SpecProjectStore(tempRoot),
          localWorkshopCollabStore: LocalWorkshopCollabStore(tempRoot),
          aiService: fakeAi,
        );
        addTearDown(controller.dispose);

        String? appliedPrompt;
        final target = WorkshopCollabTarget(
          scopeKey: 'spec:atlas:feat1:specifications',
          workshopKind: SpecWorkshopKind.specSpecifications,
          title: 'Cahier d’exigence — Atlas',
          subtitle: 'FEAT-01 · Paiement',
          contextInspectionBuilder: _sampleInspectionWithMutatingTools,
          onApplyToNativeAgent: (prompt) async {
            appliedPrompt = prompt;
          },
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (ctx) => Center(
                  child: WorkshopCollabLauncherBar(
                    config: WorkshopCollabLauncherConfig(
                      controller: controller,
                      target: target,
                    ),
                    sending: false,
                  ),
                ),
              ),
            ),
          ),
        );

        // 1. Ouvre le menu Élicitation (vérifie l'absence de débordement) puis le dialogue.
        expect(find.byKey(const ValueKey('spec-chat-party-mode-btn')), findsOneWidget);
        expect(find.byKey(const ValueKey('spec-chat-elicitation-menu-btn')), findsOneWidget);

        await tester.tap(
          find.byKey(const ValueKey('spec-chat-elicitation-menu-btn')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.text('Toutes les lentilles (10+) & multi-sélection…'),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('workshop-collab-dialog')), findsOneWidget);

        // 2. Lance directement la passe d'Advanced Elicitation (déjà sur cet onglet).
        await tester.tap(
          find.byKey(const ValueKey('workshop-collab-launch-elicitation-btn')),
        );
        await tester.pumpAndSettle();

        expect(find.text('Clé d’idempotence manquante'), findsOneWidget);
        expect(find.text('Exiger Idempotency-Key sur EXF-001'), findsOneWidget);

        // Vérifie qu'aucun outil mutateur n'a été transmis au service IA.
        for (final callTools in fakeAi.capturedToolNamesByCall) {
          expect(callTools, isNot(contains('extract_array_to_business_object')));
          expect(callTools, isNot(contains('focus_stage_or_object')));
          expect(callTools, isNot(contains('create_run_request')));
        }

        // 3. Escalade en Party Mode.
        await tester.tap(
          find.byKey(const ValueKey('workshop-collab-escalate-party-btn')),
        );
        await tester.pumpAndSettle();
        expect(
          find.text('Spécifier TTL 24h sur Idempotency-Key'),
          findsOneWidget,
        );

        // 4. Applique la décision cochée via handoff vers l'agent natif.
        await tester.tap(
          find.byKey(const ValueKey('workshop-collab-apply-native-btn')),
        );
        await tester.pumpAndSettle();

        expect(appliedPrompt, isNotNull);
        expect(appliedPrompt, contains('Spécifier TTL 24h sur Idempotency-Key'));
        expect(appliedPrompt, contains('EXF-001'));
        // Deux sessions locales (Élicitation + Party Mode) persistées dans .local/.
        expect(
          controller.workshopCollabSessionCountForScope(target.scopeKey),
          2,
        );
      },
    );
  });
}
