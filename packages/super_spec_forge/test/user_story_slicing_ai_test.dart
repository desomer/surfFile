import 'package:flutter_test/flutter_test.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

void main() {
  group('UserStorySlicingAiAgent', () {
    SpecForgeProject buildProject() {
      final now = DateTime.utc(2026, 6, 1);
      final feature = SpecFeatureSpec(
        id: 'feat_billing',
        code: 'FEAT-02',
        name: 'Facturation',
        cahierDesCharges: SpecCahierDesCharges(
          functionalRequirements: [
            FunctionalRequirement(
              id: 'req_emit',
              code: 'EXF-010',
              title: 'Émettre une facture',
            ),
          ],
        ),
        businessRules: [
          BusinessRuleSpec(
            id: 'rg_tva',
            code: 'RG-010',
            title: 'Calcul TVA 20%',
          ),
        ],
        uxSpec: UxForgeSpec(
          screens: [
            UxScreenSpec(
              id: 'scr_bill',
              code: 'SCR-010',
              name: 'Liste factures',
            ),
          ],
        ),
        qaSpec: QaForgeSpec(
          features: [
            GherkinFeatureSpec(
              id: 'bdd_bill',
              code: 'BDD-010',
              title: 'Émission facture',
              scenarios: [
                GherkinScenarioSpec(
                  id: 'scn_emit_ok',
                  code: 'SCN-010',
                  title: 'Facture émise avec TVA',
                ),
              ],
            ),
          ],
        ),
      );
      return SpecForgeProject(
        id: 'proj_erp',
        name: 'ERP',
        initialIdea: 'Facturation',
        createdAt: now,
        updatedAt: now,
        initiatives: [
          SpecInitiative(
            id: 'init_fin',
            code: 'INIT-01',
            name: 'Finance',
            features: [feature],
          ),
        ],
        activeFeatureId: feature.id,
      );
    }

    test('construit un prompt structuré avec Spec, UX et Gherkin BDD', () {
      final project = buildProject();
      final prompt = UserStorySlicingAiAgent.buildPrompt(
        project: project,
        initiative: project.activeInitiative,
        feature: project.activeFeature,
        config: UserStorySlicingConfig(),
        currentDrafts: const [],
        userInstruction: 'Découper en tranches SPIDR',
      );
      expect(prompt, contains('EXF-010'));
      expect(prompt, contains('RG-010'));
      expect(prompt, contains('SCR-010'));
      expect(prompt, contains('SCN-010'));
      expect(prompt, contains('Découper en tranches SPIDR'));
    });

    test(
      'inclut coverageAndInvest (orphelins et constats INVEST) dans le prompt dès qu’il existe des brouillons',
      () {
        final project = buildProject();
        final prompt = UserStorySlicingAiAgent.buildPrompt(
          project: project,
          initiative: project.activeInitiative,
          feature: project.activeFeature,
          config: UserStorySlicingConfig(),
          currentDrafts: [
            UserStoryDraft(
              id: 'us_big',
              title: 'Facturation complète',
              asA: 'Comptable',
              iWant: 'émettre une facture',
              soThat: 'facturer le client',
              complexity: RunRequestLevel.high,
              estimatedEffortDays: 6.0,
              requirementIds: const ['req_emit'],
            ),
          ],
          userInstruction: 'Couvrir les orphelins et corriger INVEST',
        );
        expect(prompt, contains('"coverageAndInvest"'));
        expect(prompt, contains('"uncoveredRuleIds"'));
        expect(prompt, contains('rg_tva'));
        expect(prompt, contains('"investIssues"'));
        expect(prompt, contains('"criterion": "S"'));
      },
    );

    test('résout les codes EXF/RG/SCR/SCN et filtre les IDs hallucinés', () {
      final project = buildProject();
      final feature = project.activeFeature;

      final result = UserStorySlicingAiAgent.applyPatch(
        feature: feature,
        currentDrafts: const [],
        message: 'Découpage optimisé en 1 story verticale.',
        specPatch: <String, Object?>{
          'replaceAll': true,
          'stories': [
            <String, Object?>{
              'id': 'us_emit',
              'order': 1,
              'title': 'Émettre une facture avec calcul TVA',
              'asA': 'Comptable',
              'iWant': 'émettre une facture depuis la liste',
              'soThat': 'encaisser le client dans les délais',
              'requirementIds': ['EXF-010', 'EXF-INEXISTANT'],
              'businessRuleIds': ['RG-010', 'rg_hallucinated'],
              'screenIds': ['SCR-010'],
              'gherkinScenarioIds': ['SCN-010', 'scn_fake'],
              'dependsOnDraftIds': ['us_emit', 'us_unknown'],
              'itLayers': ['backend', 'frontend'],
              'subtasks': [
                {'title': 'Coder le calcul TVA', 'owner': 'Backend'},
              ],
            },
          ],
        },
      );

      expect(result.hasChanges, isTrue);
      expect(result.drafts, hasLength(1));
      final story = result.drafts.single;
      expect(story.requirementIds, ['req_emit']);
      expect(story.businessRuleIds, ['rg_tva']);
      expect(story.screenIds, ['scr_bill']);
      expect(story.gherkinScenarioIds, ['scn_emit_ok']);
      expect(story.dependsOnDraftIds, isEmpty);
      expect(story.subtasks.single.title, 'Coder le calcul TVA');
    });

    test('conserve les brouillons courants si specPatch est null avec askUser', () {
      final project = buildProject();
      final existing = [
        UserStoryDraft(id: 'us_1', title: 'Story initiale'),
      ];
      final ask = VibeAskUserRequest(
        questions: [
          VibeAskUserQuestion(
            id: 'split_mode',
            title: 'Faut-il isoler la TVA intracommunautaire ?',
            type: VibeAskUserFieldType.boolean,
            defaultValue: true,
          ),
        ],
      );
      final result = UserStorySlicingAiAgent.applyPatch(
        feature: project.activeFeature,
        currentDrafts: existing,
        message: 'Une précision est nécessaire.',
        specPatch: null,
        askUser: ask,
      );
      expect(result.hasChanges, isFalse);
      expect(result.drafts, existing);
      expect(result.askUser, isNotNull);
    });
  });
}
