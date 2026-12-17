import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_spec_forge/models/architecture_decision_record.dart';
import 'package:super_spec_forge/models/domain_catalog.dart';
import 'package:super_spec_forge/models/system_capability.dart';
import 'package:super_spec_forge/widgets/design/applicatif_card.dart';

void main() {
  final domain = FunctionalDomain(
    id: 'dom_partners',
    domainCode: 'referentiel-partenaires',
    name: 'Référentiel Partenaires',
  );

  final serviceWithoutCaps = Microservice(
    id: 'svc_bigquery',
    domainId: domain.id,
    serviceCode: 'google-bigquery',
    name: 'Google BigQuery',
    kind: DomainSystemKind.externalApp,
    vendor: 'Google Cloud',
    description: 'Entrepôt analytique DLK_PWC.',
  );

  final serviceWithCaps = serviceWithoutCaps.copyWith(
    capabilities: <SystemCapability>[
      SystemCapability(
        id: 'cap_1',
        code: 'CAP-01',
        name: 'Réconciliation monétique',
        subCapabilities: <SystemSubCapability>[
          SystemSubCapability(
            id: 'sub_1',
            code: 'SUB-01',
            name: 'Export postingId',
          ),
        ],
      ),
      SystemCapability(
        id: 'cap_2',
        code: 'CAP-02',
        name: 'Audit contrats marchands',
      ),
    ],
  );

  final catalog = DomainCatalog(
    domains: <FunctionalDomain>[domain],
    microservices: <Microservice>[serviceWithoutCaps],
  );

  final adr = ArchitectureDecisionRecord(
    id: 'adr_1',
    number: 1,
    title: 'Synchronisation BigQuery quotidienne',
    status: AdrStatus.accepted,
    domainId: domain.id,
    decision: 'Batch quotidien avec reprise sur erreur.',
    systemImpacts: <AdrSystemImpact>[
      AdrSystemImpact(
        systemId: serviceWithoutCaps.id,
        systemLabel: serviceWithoutCaps.name,
        impactType: AdrSystemImpactType.modification,
        severity: AdrImpactSeverity.medium,
        summary: 'Nouveau connecteur de réconciliation.',
        requiredActions: <String>['Créer le dataset DLK_PWC'],
      ),
    ],
  );

  final adrCatalog = AdrCatalog(records: <ArchitectureDecisionRecord>[adr]);

  testWidgets(
    'ApplicatifCard (detailed) affiche le bouton Fonctions applicatives et ouvre la modale ADR',
    (tester) async {
      var capabilitiesOpened = false;
      var toggledValue = true;
      var edited = false;
      var deleted = false;
      String? openedAdrWorkspaceDomainId;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ApplicatifCard(
              key: ValueKey('domain-applicatif-${serviceWithoutCaps.id}'),
              catalog: catalog,
              domain: domain,
              service: serviceWithoutCaps,
              adrCatalog: adrCatalog,
              keyPrefix: 'domain-applicatif',
              variant: ApplicatifCardVariant.detailed,
              onToggleActive: (v) => toggledValue = v,
              onEdit: () => edited = true,
              onDelete: () => deleted = true,
              onOpenCapabilities: () => capabilitiesOpened = true,
              onOpenAdrWorkspace: (id) => openedAdrWorkspaceDomainId = id,
            ),
          ),
        ),
      );

      expect(find.text('Google BigQuery'), findsOneWidget);
      expect(find.text('Famille : Externe'), findsOneWidget);
      expect(find.text('EXT-GOOGLE_BIGQUERY'), findsOneWidget);
      expect(find.text('1 ADR'), findsOneWidget);

      final capBtn = find.byKey(
        ValueKey('domain-applicatif-capabilities-btn-${serviceWithoutCaps.id}'),
      );
      expect(capBtn, findsOneWidget);
      expect(find.text('Fonctions applicatives'), findsOneWidget);

      await tester.tap(capBtn);
      await tester.pump();
      expect(capabilitiesOpened, isTrue);

      await tester.tap(
        find.byKey(
          ValueKey('domain-applicatif-adr-badge-${serviceWithoutCaps.id}'),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(
          ValueKey('domain-applicatif-adr-dialog-${serviceWithoutCaps.id}'),
        ),
        findsOneWidget,
      );
      expect(find.text('• Créer le dataset DLK_PWC'), findsOneWidget);

      await tester.tap(find.text('Ouvrir dans l’atelier ADR'));
      await tester.pumpAndSettle();
      expect(openedAdrWorkspaceDomainId, domain.id);

      await tester.tap(
        find.byKey(
          ValueKey('domain-applicatif-active-${serviceWithoutCaps.id}'),
        ),
      );
      await tester.tap(
        find.byKey(ValueKey('domain-applicatif-edit-${serviceWithoutCaps.id}')),
      );
      await tester.tap(
        find.byKey(
          ValueKey('domain-applicatif-delete-${serviceWithoutCaps.id}'),
        ),
      );
      await tester.pump();

      expect(toggledValue, isFalse);
      expect(edited, isTrue);
      expect(deleted, isTrue);
    },
  );

  testWidgets(
    'ApplicatifCard (compact) affiche le compteur de fonctions applicatives et ouvre un ADR ciblé',
    (tester) async {
      var capabilitiesOpened = false;
      (String, String)? openedAdr;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ApplicatifCard(
              key: ValueKey('systems-services-card-${serviceWithCaps.id}'),
              catalog: catalog,
              domain: domain,
              service: serviceWithCaps,
              adrCatalog: adrCatalog,
              keyPrefix: 'systems-services',
              variant: ApplicatifCardVariant.compact,
              onToggleActive: (_) {},
              onEdit: () {},
              onDelete: () {},
              onOpenCapabilities: () => capabilitiesOpened = true,
              onOpenAdr: (domainId, adrId) => openedAdr = (domainId, adrId),
            ),
          ),
        ),
      );

      final capBtn = find.byKey(
        ValueKey('systems-services-capabilities-btn-${serviceWithCaps.id}'),
      );
      expect(capBtn, findsOneWidget);
      expect(find.text('2 fn. · 1 sous-fn.'), findsOneWidget);

      await tester.tap(capBtn);
      await tester.pump();
      expect(capabilitiesOpened, isTrue);

      await tester.tap(
        find.byKey(ValueKey('systems-services-adr-badge-${serviceWithCaps.id}')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(ValueKey('systems-services-open-adr-${adr.id}')),
      );
      await tester.pumpAndSettle();
      expect(openedAdr, (domain.id, adr.id));
    },
  );
}
