import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_spec_forge/models/context_map_spec.dart';
import 'package:super_spec_forge/models/domain_catalog.dart';
import 'package:super_spec_forge/models/system_capability.dart';
import 'package:super_spec_forge/widgets/design/context_map/enterprise_capability_editor_dialog.dart';

DomainCatalog _buildTestCatalog() {
  const domAcq = FunctionalDomain(
    id: 'dom_acq',
    domainCode: 'acquisition',
    name: 'Acquisition',
  );
  const domBilling = FunctionalDomain(
    id: 'dom_bill',
    domainCode: 'billing',
    name: 'Facturation',
  );

  final svcStorefront = Microservice(
    id: 'svc_storefront',
    domainId: 'dom_acq',
    serviceCode: 'storefront-web',
    name: 'Plateforme Acheteur TPE-PME',
    kind: DomainSystemKind.webFront,
    capabilities: [
      SystemCapability(
        id: 'sc_home',
        code: 'accueil-multi-entreprises',
        name: 'Accueil, fil de mise en place et bascule multi-entreprises',
        description: 'Tableau de bord acheteur',
      ),
      SystemCapability(
        id: 'sc_help',
        code: 'aide-en-ligne',
        name: 'Aide en ligne et prise de contact acheteur',
      ),
    ],
  );

  final svcBilling = Microservice(
    id: 'svc_billing',
    domainId: 'dom_bill',
    serviceCode: 'billing-api',
    name: 'Service Facturation',
    kind: DomainSystemKind.microservice,
    capabilities: [
      SystemCapability(
        id: 'sc_invoice',
        code: 'generer-facture',
        name: 'Émission de facture PDF',
      ),
      SystemCapability(
        id: 'sc_credit',
        code: 'emettre-avoir',
        name: 'Émission d’avoir comptable',
      ),
    ],
  );

  final bcVitrine = BoundedContext(
    id: 'bc_vitrine',
    domainId: 'dom_acq',
    code: 'vitrine-publique',
    name: 'Vitrine publique & Simulateur RH',
    ownerTeam: 'Squad Acquisition',
    strategicType: CapabilityStrategicType.core,
    systemIds: const ['svc_storefront'],
  );

  final bcFactu = BoundedContext(
    id: 'bc_factu',
    domainId: 'dom_bill',
    code: 'facturation-avoirs',
    name: 'Facturation, Avoirs et Archivage',
    ownerTeam: 'Squad Finance',
    strategicType: CapabilityStrategicType.supporting,
    systemIds: const ['svc_billing'],
  );

  final existingCap = EnterpriseCapability(
    id: 'ecap_acq',
    code: 'public-storefront-acquisition',
    name: 'Acquisition et tarification publique',
    strategicType: CapabilityStrategicType.core,
    maturity: CapabilityMaturity.existing,
    ownerTeam: 'Squad Acquisition',
    linkedDomainIds: const ['dom_acq'],
    linkedBoundedContextIds: const ['bc_vitrine'],
    linkedSystemCapabilityIds: const ['sc_home'],
  );

  return DomainCatalog(
    domains: const [domAcq, domBilling],
    microservices: [svcStorefront, svcBilling],
    boundedContexts: [bcVitrine, bcFactu],
    enterpriseCapabilities: [existingCap],
  );
}

Future<void> _pumpDialog(
  WidgetTester tester, {
  required DomainCatalog catalog,
  EnterpriseCapability? existing,
  required ValueChanged<EnterpriseCapability?> onResult,
  Size surfaceSize = const Size(1280, 820),
}) async {
  tester.view.physicalSize = surfaceSize;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              onPressed: () async {
                final res = await showEnterpriseCapabilityEditorDialog(
                  context,
                  catalog: catalog,
                  existing: existing,
                );
                onResult(res);
              },
              child: const Text('Ouvrir'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Ouvrir'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'Desktop 2 colonnes : recherche BC, sélection multi-groupes et sauvegarde',
    (tester) async {
      final catalog = _buildTestCatalog();
      EnterpriseCapability? saved;

      await _pumpDialog(
        tester,
        catalog: catalog,
        existing: catalog.enterpriseCapabilities.first,
        onResult: (r) => saved = r,
      );

      // Le dialogue occupe tout l'écran (Dialog.fullscreen).
      final dialogFinder = find.byKey(
        const ValueKey('ecap-editor-fullscreen-dialog'),
      );
      expect(dialogFinder, findsOneWidget);
      expect(tester.getSize(dialogFinder), const Size(1280, 820));

      // Le formulaire et les 2 onglets d'association sont visibles simultanément.
      expect(find.byKey(const ValueKey('ecap-name-field')), findsOneWidget);
      expect(find.byKey(const ValueKey('ecap-tab-bc')), findsOneWidget);
      expect(find.byKey(const ValueKey('ecap-tab-syscap')), findsOneWidget);

      // Le BC initial est affiché dans le bandeau des sélectionnés.
      expect(
        find.byKey(const ValueKey('ecap-bc-selected-chip-bc_vitrine')),
        findsOneWidget,
      );

      // Filtre de recherche sur les Bounded Contexts.
      await tester.enterText(
        find.byKey(const ValueKey('ecap-bc-search')),
        'Facturation',
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('ecap-bc-tile-bc_factu')), findsOneWidget);
      expect(find.byKey(const ValueKey('ecap-bc-tile-bc_vitrine')), findsNothing);

      // Sélection du BC Facturation.
      await tester.tap(find.byKey(const ValueKey('ecap-bc-tile-bc_factu')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('ecap-bc-selected-chip-bc_factu')),
        findsOneWidget,
      );

      // Sauvegarde et vérification des domaines déduits.
      await tester.tap(find.byKey(const ValueKey('ecap-save-btn')));
      await tester.pumpAndSettle();

      expect(saved, isNotNull);
      expect(
        saved!.linkedBoundedContextIds,
        containsAll(<String>['bc_vitrine', 'bc_factu']),
      );
      expect(
        saved!.linkedDomainIds,
        containsAll(<String>['dom_acq', 'dom_bill']),
      );
    },
  );

  testWidgets(
    'Fonctions applicatives : filtre BC liés par défaut, élargissement et suggestion auto de BC (Bonus #1)',
    (tester) async {
      final catalog = _buildTestCatalog();
      EnterpriseCapability? saved;

      await _pumpDialog(
        tester,
        catalog: catalog,
        existing: catalog.enterpriseCapabilities.first,
        onResult: (r) => saved = r,
      );

      // Passage sur l'onglet Fonctions applicatives.
      await tester.tap(find.byKey(const ValueKey('ecap-tab-syscap')));
      await tester.pumpAndSettle();

      // Par défaut, seules les fonctions des BC liés sont affichées.
      expect(find.byKey(const ValueKey('ecap-syscap-tile-sc_home')), findsOneWidget);
      expect(find.byKey(const ValueKey('ecap-syscap-tile-sc_help')), findsOneWidget);
      expect(find.byKey(const ValueKey('ecap-syscap-tile-sc_invoice')), findsNothing);
      expect(
        find.byKey(const ValueKey('ecap-syscap-show-all-btn')),
        findsOneWidget,
      );

      // Élargissement aux fonctions hors BC liés en 1 clic.
      await tester.tap(find.byKey(const ValueKey('ecap-syscap-show-all-btn')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('ecap-syscap-tile-sc_invoice')),
        findsOneWidget,
      );

      // Coche tout le groupe Service Facturation.
      final billingToggle = find.byKey(
        const ValueKey('ecap-syscap-group-toggle-svc_billing'),
      );
      await tester.ensureVisible(billingToggle);
      await tester.pumpAndSettle();
      await tester.tap(billingToggle);
      await tester.pumpAndSettle();

      // Bonus #1 : la bannière propose de lier le BC Facturation.
      expect(
        find.byKey(const ValueKey('ecap-suggest-bc-banner')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('ecap-suggest-link-bc-bc_factu')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey('ecap-suggest-link-bc-bc_factu')),
      );
      await tester.pumpAndSettle();

      // Une fois lié, la bannière disparaît.
      expect(
        find.byKey(const ValueKey('ecap-suggest-bc-banner')),
        findsNothing,
      );

      await tester.tap(find.byKey(const ValueKey('ecap-save-btn')));
      await tester.pumpAndSettle();

      expect(saved, isNotNull);
      expect(
        saved!.linkedBoundedContextIds,
        containsAll(<String>['bc_vitrine', 'bc_factu']),
      );
      expect(
        saved!.linkedSystemCapabilityIds,
        containsAll(<String>['sc_home', 'sc_invoice', 'sc_credit']),
      );
    },
  );

  testWidgets(
    'Nettoyage assisté : décocher un BC signale les fonctions orphelines et permet de les délier (Bonus #2)',
    (tester) async {
      final base = _buildTestCatalog();
      final capWithTwoBcs = base.enterpriseCapabilities.first.copyWith(
        linkedBoundedContextIds: const ['bc_vitrine', 'bc_factu'],
        linkedSystemCapabilityIds: const ['sc_home', 'sc_invoice'],
      );
      final catalog = base.copyWith(enterpriseCapabilities: [capWithTwoBcs]);
      EnterpriseCapability? saved;

      await _pumpDialog(
        tester,
        catalog: catalog,
        existing: capWithTwoBcs,
        onResult: (r) => saved = r,
      );

      // Décoche le BC Facturation alors que sc_invoice reste sélectionnée.
      await tester.tap(find.byKey(const ValueKey('ecap-bc-tile-bc_factu')));
      await tester.pumpAndSettle();

      // Bonus #2 : bannière d'alerte visible dans l'onglet BC.
      expect(
        find.byKey(const ValueKey('ecap-orphan-syscap-banner')),
        findsOneWidget,
      );

      // Délier en 1 clic.
      await tester.tap(find.byKey(const ValueKey('ecap-orphan-unlink-btn')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('ecap-orphan-syscap-banner')),
        findsNothing,
      );

      await tester.tap(find.byKey(const ValueKey('ecap-save-btn')));
      await tester.pumpAndSettle();

      expect(saved, isNotNull);
      expect(saved!.linkedBoundedContextIds, equals(<String>['bc_vitrine']));
      expect(saved!.linkedSystemCapabilityIds, equals(<String>['sc_home']));
    },
  );

  testWidgets(
    'Mode compact (< 760px) : repli segmenté sans débordement et validation du formulaire',
    (tester) async {
      final catalog = _buildTestCatalog();
      EnterpriseCapability? saved;

      await _pumpDialog(
        tester,
        catalog: catalog,
        existing: null,
        surfaceSize: const Size(640, 720),
        onResult: (r) => saved = r,
      );

      // Passe sur l'onglet BC puis tente de sauvegarder sans nom : doit revenir
      // sur Général avec l'erreur de validation.
      await tester.tap(find.text('BC (0)'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('ecap-save-btn')));
      await tester.pumpAndSettle();

      expect(saved, isNull);
      expect(find.text('Au moins 2 caractères requis.'), findsOneWidget);
    },
  );
}
