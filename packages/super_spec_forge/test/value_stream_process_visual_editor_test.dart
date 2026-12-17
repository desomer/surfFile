import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_spec_forge/models/context_map_spec.dart';
import 'package:super_spec_forge/models/domain_catalog.dart';
import 'package:super_spec_forge/models/system_capability.dart';
import 'package:super_spec_forge/models/usecase_orchestration_spec.dart';
import 'package:super_spec_forge/widgets/design/context_map/business_architecture_subviews.dart';

DomainCatalog _buildTestCatalog() {
  return DomainCatalog(
    domains: [
      FunctionalDomain(
        id: 'dom_onboarding',
        domainCode: 'onboarding',
        name: 'Onboarding B2B',
        useCaseOrchestration: UseCaseOrchestrationSpec(
          useCases: [
            ApplicationUseCaseSpec(
              id: 'uc_enrich',
              code: 'UC-01',
              name: 'EnrichirEntreprise',
            ),
          ],
        ),
      ),
    ],
    enterpriseCapabilities: [
      EnterpriseCapability(
        id: 'cap_kyb',
        code: 'kyb-verification',
        name: 'Vérification KYB',
        strategicType: CapabilityStrategicType.core,
      ),
      EnterpriseCapability(
        id: 'cap_crm',
        code: 'crm-sync',
        name: 'Synchronisation CRM',
        strategicType: CapabilityStrategicType.supporting,
      ),
    ],
    boundedContexts: [
      BoundedContext(
        id: 'bc_identity',
        domainId: 'dom_onboarding',
        code: 'identity',
        name: 'Identité B2B',
        ownerTeam: 'Squad Core',
        strategicType: CapabilityStrategicType.core,
        systemIds: const ['svc_rcu'],
      ),
      BoundedContext(
        id: 'bc_crm',
        domainId: 'dom_onboarding',
        code: 'crm-adapter',
        name: 'CRM Salesforce',
        ownerTeam: 'Squad CRM',
        strategicType: CapabilityStrategicType.supporting,
      ),
    ],
    microservices: const [
      Microservice(
        id: 'svc_rcu',
        domainId: 'dom_onboarding',
        serviceCode: 'rcu-api',
        name: 'API REST RCU v2',
      ),
    ],
    valueStreams: [
      ValueStreamSpec(
        id: 'vs_b2b',
        code: 'b2b-onboarding',
        name: 'Enrôlement Client B2B',
        customerSegment: 'Entreprises B2B',
        steps: const [
          ValueStreamStepSpec(
            id: 'vstep_1',
            name: 'Enrichissement légal',
            outcome: 'SIREN validé',
            capabilityId: 'cap_kyb',
            boundedContextId: 'bc_identity',
          ),
          ValueStreamStepSpec(
            id: 'vstep_2',
            name: 'Synchronisation CRM',
            boundedContextId: 'bc_crm',
          ),
        ],
        linkedCapabilityIds: const ['cap_kyb'],
        linkedBoundedContextIds: const ['bc_identity', 'bc_crm'],
      ),
    ],
    businessProcesses: [
      BusinessProcessSpec(
        id: 'proc_b2b',
        code: 'onboarding-b2b',
        name: 'Onboarding Entreprise B2B',
        valueStreamId: 'vs_b2b',
        trigger: 'Demande auto-onboarding',
        outcome: 'Compte actif',
        steps: const [
          BusinessProcessStepSpec(
            id: 'pstep_1',
            name: 'Vérifier SIREN',
            actorOrRole: 'Opérateur KYB',
            boundedContextId: 'bc_identity',
            serviceId: 'svc_rcu',
            eventOrOutput: 'EntrepriseVerifiee',
          ),
          BusinessProcessStepSpec(
            id: 'pstep_2',
            name: 'Notifier CRM',
            actorOrRole: 'Système',
            boundedContextId: 'bc_crm',
            eventOrOutput: 'CrmSynchronise',
          ),
        ],
        linkedBoundedContextIds: const ['bc_identity', 'bc_crm'],
      ),
    ],
  );
}

void main() {
  testWidgets(
    'Value Stream card opens visual editor, edits/inserts stages and persists updates',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      DomainCatalog catalog = _buildTestCatalog();
      DomainCatalog? saved;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ValueStreamsAndProcessesSubView(
              catalog: catalog,
              onCatalogChanged: (next) async {
                catalog = next;
                saved = next;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final vsEditorBtn = find.byKey(
        const ValueKey('vs-visual-editor-btn-vs_b2b'),
      );
      expect(vsEditorBtn, findsOneWidget);
      await tester.tap(vsEditorBtn);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('vs-visual-editor-page')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('vs-visual-back-btn')),
        findsOneWidget,
      );

      // Vérifier le retour sans sauvegarde vers la vue cartes
      await tester.tap(find.byKey(const ValueKey('vs-visual-back-btn')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('vs-visual-editor-page')),
        findsNothing,
      );
      expect(saved, isNull);

      // Rouvrir la page éditeur visuel
      await tester.tap(vsEditorBtn);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('vs-visual-editor-page')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('vs-visual-step-node-0')),
        findsOneWidget,
      );

      // Naviguer entre étapes avec < et > dans l'inspecteur et vérifier le rafraîchissement
      expect(
        tester
            .widget<TextFormField>(
              find.byKey(const ValueKey('vs-visual-step-name-field')),
            )
            .controller
            ?.text,
        'Enrichissement légal',
      );
      await tester.tap(find.byKey(const ValueKey('vs-visual-next-step-btn')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextFormField>(
              find.byKey(const ValueKey('vs-visual-step-name-field')),
            )
            .controller
            ?.text,
        'Synchronisation CRM',
      );
      await tester.tap(find.byKey(const ValueKey('vs-visual-prev-step-btn')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextFormField>(
              find.byKey(const ValueKey('vs-visual-step-name-field')),
            )
            .controller
            ?.text,
        'Enrichissement légal',
      );
      expect(
        find.byKey(const ValueKey('vs-visual-step-node-1')),
        findsOneWidget,
      );

      // Modifier le nom et l'outcome de l'étape 1
      await tester.enterText(
        find.byKey(const ValueKey('vs-visual-step-name-field')),
        'Enrichissement INSEE',
      );
      await tester.enterText(
        find.byKey(const ValueKey('vs-visual-step-outcome-field')),
        'Identité certifiée',
      );
      await tester.pumpAndSettle();

      // Insérer une étape intermédiaire après l'étape 0
      await tester.tap(find.byKey(const ValueKey('vs-visual-insert-after-0')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('vs-visual-step-node-2')),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const ValueKey('vs-visual-step-name-field')),
        'Provisionnement CIAM',
      );
      await tester.pumpAndSettle();

      // Enregistrer
      await tester.tap(find.byKey(const ValueKey('vs-visual-save-btn')));
      await tester.pumpAndSettle();

      expect(saved, isNotNull);
      final updatedVs = saved!.valueStreams.single;
      expect(updatedVs.steps, hasLength(3));
      expect(updatedVs.steps[0].name, 'Enrichissement INSEE');
      expect(updatedVs.steps[0].outcome, 'Identité certifiée');
      expect(updatedVs.steps[1].name, 'Provisionnement CIAM');
      expect(updatedVs.steps[2].name, 'Synchronisation CRM');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Business Process card opens visual editor, switches to swimlanes and persists updates',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      DomainCatalog catalog = _buildTestCatalog();
      DomainCatalog? saved;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ValueStreamsAndProcessesSubView(
              catalog: catalog,
              onCatalogChanged: (next) async {
                catalog = next;
                saved = next;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final procEditorBtn = find.byKey(
        const ValueKey('proc-visual-editor-btn-proc_b2b'),
      );
      expect(procEditorBtn, findsOneWidget);
      await tester.tap(procEditorBtn);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('proc-visual-editor-page')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('proc-visual-back-btn')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('proc-visual-step-node-0')),
        findsOneWidget,
      );

      // Naviguer entre étapes avec < et > dans l'inspecteur et vérifier le rafraîchissement
      expect(
        tester
            .widget<TextFormField>(
              find.byKey(const ValueKey('proc-visual-step-name-field')),
            )
            .controller
            ?.text,
        'Vérifier SIREN',
      );
      await tester.tap(find.byKey(const ValueKey('proc-visual-next-step-btn')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextFormField>(
              find.byKey(const ValueKey('proc-visual-step-name-field')),
            )
            .controller
            ?.text,
        'Notifier CRM',
      );
      await tester.tap(find.byKey(const ValueKey('proc-visual-prev-step-btn')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextFormField>(
              find.byKey(const ValueKey('proc-visual-step-name-field')),
            )
            .controller
            ?.text,
        'Vérifier SIREN',
      );

      // Basculer en mode Couloirs · BC
      await tester.tap(find.text('Couloirs · BC'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('proc-visual-swimlane-board')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('proc-visual-swimlane-step-0')),
        findsOneWidget,
      );

      // Basculer en mode Couloirs · Acteur
      await tester.tap(find.text('Couloirs · Acteur'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('proc-visual-swimlane-board')),
        findsOneWidget,
      );

      // Modifier l'étape sélectionnée et appliquer un Use Case suggéré
      await tester.enterText(
        find.byKey(const ValueKey('proc-visual-step-name-field')),
        'Valider identité légale',
      );
      await tester.enterText(
        find.byKey(const ValueKey('proc-visual-step-event-field')),
        'IdentiteLegaleValidee',
      );
      final ucChip = find.text('UC-01 · EnrichirEntreprise');
      await tester.ensureVisible(ucChip);
      await tester.pumpAndSettle();
      await tester.tap(ucChip);
      await tester.pumpAndSettle();

      // Ajouter une nouvelle étape à la fin
      await tester.tap(find.byKey(const ValueKey('proc-visual-add-step-btn')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('proc-visual-step-name-field')),
        'Publier événement PubSub',
      );
      await tester.pumpAndSettle();

      // Enregistrer
      await tester.tap(find.byKey(const ValueKey('proc-visual-save-btn')));
      await tester.pumpAndSettle();

      expect(saved, isNotNull);
      final updatedProc = saved!.businessProcesses.single;
      expect(updatedProc.steps, hasLength(3));
      expect(updatedProc.steps[0].name, 'Valider identité légale');
      expect(updatedProc.steps[0].useCaseRef, 'UC-01 · EnrichirEntreprise');
      expect(updatedProc.steps[0].eventOrOutput, 'IdentiteLegaleValidee');
      expect(updatedProc.steps[2].name, 'Publier événement PubSub');
      expect(tester.takeException(), isNull);
    },
  );
}
