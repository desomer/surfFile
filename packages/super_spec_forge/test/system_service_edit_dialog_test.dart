import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_spec_forge/models/context_map_spec.dart';
import 'package:super_spec_forge/models/domain_catalog.dart';
import 'package:super_spec_forge/models/system_capability.dart';
import 'package:super_spec_forge/widgets/design/system_service_edit_dialog.dart';

({
  DomainCatalog catalog,
  FunctionalDomain domain,
  Microservice rcuService,
  Microservice emptyService,
}) _buildFixture() {
  const domain = FunctionalDomain(
    id: 'dom_clients',
    domainCode: 'clients',
    name: 'Référentiel Clients & Identité',
  );

  final rcuService = Microservice(
    id: 'svc_rcu',
    domainId: 'dom_clients',
    serviceCode: 'api-rest-rcu-v2',
    name: 'API REST RCU v2',
    kind: DomainSystemKind.microservice,
    capabilities: [
      SystemCapability(
        id: 'fn_profile_read',
        code: 'lire-profil-client',
        name: 'Consultation du profil client',
      ),
      SystemCapability(
        id: 'fn_ciam_sync',
        code: 'synchroniser-ciam',
        name: 'Synchronisation des comptes CIAM',
      ),
    ],
  );

  final otherService = Microservice(
    id: 'svc_other',
    domainId: 'dom_clients',
    serviceCode: 'other-service',
    name: 'Autre Service',
    kind: DomainSystemKind.microservice,
    capabilities: [
      SystemCapability(
        id: 'fn_other_ext',
        code: 'autre-fonction',
        name: 'Fonction externe à préserver',
      ),
    ],
  );

  const emptyService = Microservice(
    id: 'svc_couleur',
    domainId: 'dom_clients',
    serviceCode: 'couleur',
    name: 'Couleur',
    kind: DomainSystemKind.externalApp,
  );

  final bcProfiles = BoundedContext(
    id: 'bc_profiles',
    domainId: 'dom_clients',
    code: 'profils-clients',
    name: 'Gestion des Profils Clients',
    ownerTeam: 'Squad Identité',
    strategicType: CapabilityStrategicType.core,
    systemIds: const ['svc_rcu', 'svc_couleur'],
    capabilityIds: const ['ecap_profiles'],
  );

  final bcCiam = BoundedContext(
    id: 'bc_ciam',
    domainId: 'dom_clients',
    code: 'identite-ciam',
    name: 'Identité CIAM & Convergence de Comptes',
    ownerTeam: 'Squad Sécurité',
    strategicType: CapabilityStrategicType.supporting,
    systemIds: const [],
    capabilityIds: const ['ecap_ciam'],
  );

  final capProfiles = EnterpriseCapability(
    id: 'ecap_profiles',
    code: 'gestion-identites-clients',
    name: 'Gestion des identités et accès clients',
    strategicType: CapabilityStrategicType.core,
    linkedDomainIds: const ['dom_clients'],
    linkedBoundedContextIds: const ['bc_profiles'],
    linkedSystemCapabilityIds: const ['fn_profile_read', 'fn_other_ext'],
  );

  final capCiam = EnterpriseCapability(
    id: 'ecap_ciam',
    code: 'securite-comptes-ciam',
    name: 'Gestion des comptes CIAM et sécurité d’accès',
    strategicType: CapabilityStrategicType.supporting,
    linkedDomainIds: const ['dom_clients'],
    linkedBoundedContextIds: const ['bc_ciam'],
  );

  return (
    catalog: DomainCatalog(
      domains: const [domain],
      microservices: [rcuService, otherService, emptyService],
      boundedContexts: [bcProfiles, bcCiam],
      enterpriseCapabilities: [capProfiles, capCiam],
    ),
    domain: domain,
    rcuService: rcuService,
    emptyService: emptyService,
  );
}

Future<void> _pumpServiceDialog(
  WidgetTester tester, {
  required DomainCatalog catalog,
  required FunctionalDomain domain,
  required Microservice? existing,
  required ValueChanged<SystemServiceEditResult?> onResult,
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
                final res = await showSystemServiceEditDialog(
                  context: context,
                  catalog: catalog,
                  domain: domain,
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
    'Plein écran 2 colonnes : affectation Par Capability et préservation des autres applicatifs',
    (tester) async {
      final fixture = _buildFixture();
      SystemServiceEditResult? result;

      await _pumpServiceDialog(
        tester,
        catalog: fixture.catalog,
        domain: fixture.domain,
        existing: fixture.rcuService,
        onResult: (r) => result = r,
      );

      // Plein écran confirmé.
      final dialogFinder = find.byKey(
        const ValueKey('systems-services-fullscreen-dialog'),
      );
      expect(dialogFinder, findsOneWidget);
      expect(tester.getSize(dialogFinder), const Size(1280, 820));

      // Bascule sur l'onglet Business Capabilities.
      await tester.tap(
        find.byKey(const ValueKey('systems-services-tab-capabilities')),
      );
      await tester.pumpAndSettle();

      // Déplie la capability CIAM et affecte la fonction fn_ciam_sync.
      await tester.tap(
        find.byKey(const ValueKey('systems-services-cap-card-ecap_ciam')),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(
          const ValueKey('systems-services-cap-fn-ecap_ciam-fn_ciam_sync'),
        ),
      );
      await tester.pumpAndSettle();

      // Déplie ecap_profiles et retire fn_profile_read.
      final profilesCard = find.byKey(
        const ValueKey('systems-services-cap-card-ecap_profiles'),
      );
      await tester.ensureVisible(profilesCard);
      await tester.tap(profilesCard);
      await tester.pumpAndSettle();

      final profileFnTile = find.byKey(
        const ValueKey(
          'systems-services-cap-fn-ecap_profiles-fn_profile_read',
        ),
      );
      await tester.ensureVisible(profileFnTile);
      await tester.tap(profileFnTile);
      await tester.pumpAndSettle();

      // Enregistre et vérifie applyEnterpriseCapabilities.
      await tester.tap(
        find.byKey(const ValueKey('systems-services-dialog-save-btn')),
      );
      await tester.pumpAndSettle();

      expect(result, isNotNull);
      final updatedCaps = result!.applyEnterpriseCapabilities(
        fixture.catalog.enterpriseCapabilities,
      );
      final profilesCap = updatedCaps.firstWhere(
        (c) => c.id == 'ecap_profiles',
      );
      final ciamCap = updatedCaps.firstWhere((c) => c.id == 'ecap_ciam');

      // fn_other_ext (d'un autre applicatif) doit être préservée !
      expect(
        profilesCap.linkedSystemCapabilityIds,
        equals(<String>['fn_other_ext']),
      );
      expect(
        ciamCap.linkedSystemCapabilityIds,
        equals(<String>['fn_ciam_sync']),
      );
    },
  );

  testWidgets(
    'Mode Par Fonction : liaison vers une capability et suggestion auto de rattachement BC',
    (tester) async {
      final fixture = _buildFixture();
      SystemServiceEditResult? result;

      await _pumpServiceDialog(
        tester,
        catalog: fixture.catalog,
        domain: fixture.domain,
        existing: fixture.rcuService,
        onResult: (r) => result = r,
      );

      await tester.tap(
        find.byKey(const ValueKey('systems-services-tab-capabilities')),
      );
      await tester.pumpAndSettle();

      // Bascule en vue Par Fonction.
      await tester.tap(find.text('Par Fonction'));
      await tester.pumpAndSettle();

      // Déplie fn_ciam_sync et coche ecap_ciam.
      await tester.tap(
        find.byKey(const ValueKey('systems-services-fn-card-fn_ciam_sync')),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(
          const ValueKey('systems-services-fn-cap-fn_ciam_sync-ecap_ciam'),
        ),
      );
      await tester.pumpAndSettle();

      // La bannière suggère de rattacher le BC Identité CIAM du domaine.
      expect(
        find.byKey(const ValueKey('systems-services-suggest-bc-banner')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey('systems-services-suggest-bc-bc_ciam')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('systems-services-suggest-bc-banner')),
        findsNothing,
      );

      await tester.tap(
        find.byKey(const ValueKey('systems-services-dialog-save-btn')),
      );
      await tester.pumpAndSettle();

      expect(result, isNotNull);
      expect(
        result!.boundedContextIds,
        containsAll(<String>['bc_profiles', 'bc_ciam']),
      );
      expect(
        result!.enterpriseCapabilitySystemIds['ecap_ciam'],
        contains('fn_ciam_sync'),
      );
    },
  );

  testWidgets(
    'Applicatif sans fonctions applicatives : affiche le guide ArchiMate et les capabilities héritées Via BC',
    (tester) async {
      final fixture = _buildFixture();

      await _pumpServiceDialog(
        tester,
        catalog: fixture.catalog,
        domain: fixture.domain,
        existing: fixture.emptyService,
        onResult: (_) {},
      );

      await tester.tap(
        find.byKey(const ValueKey('systems-services-tab-capabilities')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('systems-services-no-functions-banner')),
        findsOneWidget,
      );
      expect(find.text('Gestion des identités et accès clients'), findsOneWidget);
      expect(find.text('Via BC'), findsOneWidget);
    },
  );

  testWidgets(
    'Mode compact (< 760px) : repli segmenté sans débordement et validation du formulaire',
    (tester) async {
      final fixture = _buildFixture();
      SystemServiceEditResult? result;

      await _pumpServiceDialog(
        tester,
        catalog: fixture.catalog,
        domain: fixture.domain,
        existing: null,
        surfaceSize: const Size(640, 720),
        onResult: (r) => result = r,
      );

      await tester.tap(find.text('BC (0)'));
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('systems-services-dialog-save-btn')),
      );
      await tester.pumpAndSettle();

      expect(result, isNull);
      expect(
        find.text('Le nom doit contenir au moins 2 caractères.'),
        findsOneWidget,
      );
    },
  );
}
