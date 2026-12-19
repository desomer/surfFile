import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

void main() {
  const domains = [
    FunctionalDomain(
      id: 'dom_sales',
      domainCode: 'sales',
      name: 'Commercial Offer Management',
    ),
    FunctionalDomain(
      id: 'dom_crm',
      domainCode: 'crm',
      name: 'CRM',
    ),
  ];

  testWidgets(
    'DesignDomainBreadcrumbBar emboîte les chevrons sans jour et gère clics et menu domaine',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      FunctionalDomain? chosenDomain;
      var parentTapped = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            useMaterial3: true,
            colorSchemeSeed: const Color(0xFF3F51B5),
            brightness: Brightness.dark,
          ),
          home: Scaffold(
            body: DesignDomainBreadcrumbBar(
              domains: domains,
              selectedDomain: domains.first,
              onDomainSelected: (domain) => chosenDomain = domain,
              segments: [
                DesignBreadcrumbSegment(
                  key: const ValueKey('parent-crumb'),
                  label: 'Modèles et contrats',
                  isParent: true,
                  onTap: () => parentTapped = true,
                ),
                const DesignBreadcrumbSegment(
                  key: ValueKey('entry-crumb'),
                  label: 'BudgetEnvelope',
                ),
                const DesignBreadcrumbSegment(
                  key: ValueKey('version-crumb'),
                  label: '0.0.1',
                  isSecondary: true,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Vérifie que les chevrons se chevauchent bien horizontalement (emboîtement).
      final domainRect = tester.getRect(
        find.byKey(const ValueKey('design-domain-crumb')),
      );
      final parentRect = tester.getRect(
        find.byKey(const ValueKey('parent-crumb')),
      );
      final entryRect = tester.getRect(
        find.byKey(const ValueKey('entry-crumb')),
      );
      final versionRect = tester.getRect(
        find.byKey(const ValueKey('version-crumb')),
      );

      expect(parentRect.left, lessThan(domainRect.right));
      expect(entryRect.left, lessThan(parentRect.right));
      expect(versionRect.left, lessThan(entryRect.right));

      // Clic sur le segment parent cliquable.
      await tester.tap(find.byKey(const ValueKey('parent-crumb')));
      await tester.pumpAndSettle();
      expect(parentTapped, isTrue);

      // Clic sur le segment secondaire (inactif, ne doit pas lever d'erreur).
      await tester.tap(find.byKey(const ValueKey('version-crumb')));
      await tester.pumpAndSettle();

      // Ouverture du menu domaine et sélection d'un autre domaine.
      await tester.tap(find.byKey(const ValueKey('design-domain-crumb')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('design-domain-option-dom_crm')),
      );
      await tester.pumpAndSettle();
      expect(chosenDomain?.id, 'dom_crm');
    },
  );

  testWidgets(
    'DesignDomainBreadcrumbBar s’adapte au thème clair et à l’absence de domaine',
    (WidgetTester tester) async {
      final lightTheme = ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF3F51B5),
        brightness: Brightness.light,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: lightTheme,
          home: Scaffold(
            body: DesignDomainBreadcrumbBar(
              domains: const [],
              selectedDomain: null,
              onDomainSelected: (_) {},
              segments: const [
                DesignBreadcrumbSegment(
                  key: ValueKey('empty-page-crumb'),
                  label: 'Cas d’usage & orchestration',
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Aucun domaine applicatif'), findsOneWidget);
      expect(find.text('Cas d’usage & orchestration'), findsOneWidget);

      final barBox = tester.widget<Container>(
        find.descendant(
          of: find.byType(DesignDomainBreadcrumbBar),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Container && widget.decoration is BoxDecoration,
          ),
        ),
      );
      final decoration = barBox.decoration! as BoxDecoration;
      expect(decoration.color, lightTheme.colorScheme.surfaceContainerLow);
    },
  );

  testWidgets(
    'buildDesignServiceBreadcrumbSegment permet de sélectionner un service associé ou Domaine global',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      const services = <Microservice>[
        Microservice(
          id: 'svc_orders_api',
          domainId: 'dom_sales',
          serviceCode: 'orders-api',
          name: 'Orders API',
          kind: DomainSystemKind.microservice,
        ),
        Microservice(
          id: 'svc_orders_bff',
          domainId: 'dom_sales',
          serviceCode: 'orders-bff',
          name: 'Orders BFF',
          kind: DomainSystemKind.bff,
        ),
      ];
      String? selectedServiceId;

      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) {
              final selectedSvc = selectedServiceId == null
                  ? null
                  : services
                        .where((s) => s.id == selectedServiceId)
                        .firstOrNull;
              return Scaffold(
                body: DesignDomainBreadcrumbBar(
                  domains: domains,
                  selectedDomain: domains.first,
                  onDomainSelected: (_) {},
                  segments: [
                    buildDesignServiceBreadcrumbSegment(
                      services: services,
                      selectedService: selectedSvc,
                      onServiceSelected: (id) =>
                          setState(() => selectedServiceId = id),
                    ),
                    const DesignBreadcrumbSegment(
                      key: ValueKey('page-crumb'),
                      label: 'Points d’entrée entrants',
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      final serviceCrumb = find.byKey(const ValueKey('design-service-crumb'));
      expect(serviceCrumb, findsOneWidget);
      expect(
        find.descendant(
          of: serviceCrumb,
          matching: find.text('Domaine applicatif global'),
        ),
        findsOneWidget,
      );

      // Ouvre le menu et sélectionne Orders API.
      await tester.tap(serviceCrumb);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('design-service-option-svc_orders_api')),
      );
      await tester.pumpAndSettle();

      expect(selectedServiceId, 'svc_orders_api');
      expect(
        find.descendant(of: serviceCrumb, matching: find.text('Orders API')),
        findsOneWidget,
      );

      // Revient à Domaine global.
      await tester.tap(serviceCrumb);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('design-service-option-domain')),
      );
      await tester.pumpAndSettle();
      expect(selectedServiceId, isNull);
    },
  );

  testWidgets(
    'Le menu des domaines applicatifs est large et affiche plusieurs badges sur une ligne',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      const manyDomains = [
        FunctionalDomain(
          id: 'dom_clients',
          domainCode: 'clients',
          name: 'Référentiel Clients & Identité',
        ),
        FunctionalDomain(
          id: 'dom_partners',
          domainCode: 'partners',
          name: 'Référentiel Partenaires & Acceptation',
        ),
        FunctionalDomain(
          id: 'dom_rh',
          domainCode: 'rh',
          name: 'Vitrine & Simulateur RH',
        ),
        FunctionalDomain(
          id: 'dom_tpe',
          domainCode: 'tpe',
          name: 'Espace Acheteur TPE/PME',
        ),
        FunctionalDomain(
          id: 'dom_avantages',
          domainCode: 'avantages',
          name: 'Avantages, Poches & Émission',
        ),
        FunctionalDomain(
          id: 'dom_support',
          domainCode: 'support',
          name: 'Support & Back-office illicado',
        ),
        FunctionalDomain(
          id: 'dom_ent',
          domainCode: 'entreprises',
          name: 'Référentiel d’entreprises',
        ),
      ];

      FunctionalDomain? chosenDomain;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DesignDomainBreadcrumbBar(
              domains: manyDomains,
              selectedDomain: manyDomains.last,
              onDomainSelected: (domain) => chosenDomain = domain,
              segments: const [
                DesignBreadcrumbSegment(label: 'Applicatifs'),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('design-domain-crumb')));
      await tester.pumpAndSettle();

      final rects = [
        for (final domain in manyDomains)
          tester.getRect(
            find.byKey(ValueKey('design-domain-option-${domain.id}')),
          ),
      ];

      // Plusieurs badges doivent partager une même ligne (menu large multi-colonnes).
      final rowCounts = <double, int>{};
      for (final rect in rects) {
        final existingKey = rowCounts.keys
            .where((top) => (top - rect.top).abs() < 1.0)
            .firstOrNull;
        final key = existingKey ?? rect.top;
        rowCounts[key] = (rowCounts[key] ?? 0) + 1;
      }
      expect(rowCounts.values.any((count) => count >= 2), isTrue);
      expect(rowCounts.length, lessThan(manyDomains.length));

      // Aucun badge ne doit dépasser les bornes horizontales de l'écran.
      for (final rect in rects) {
        expect(rect.right, lessThanOrEqualTo(1440));
      }

      await tester.tap(
        find.byKey(const ValueKey('design-domain-option-dom_rh')),
      );
      await tester.pumpAndSettle();
      expect(chosenDomain?.id, 'dom_rh');
    },
  );

  testWidgets(
    'Le menu des segments applicatifs affiche également plusieurs badges sur une ligne',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final services = [
        for (var i = 1; i <= 6; i++)
          Microservice(
            id: 'svc_$i',
            domainId: 'dom_sales',
            serviceCode: 'svc-$i',
            name: 'Service $i',
            kind: DomainSystemKind.microservice,
          ),
      ];
      String? selectedServiceId;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DesignDomainBreadcrumbBar(
              domains: domains,
              selectedDomain: domains.first,
              onDomainSelected: (_) {},
              segments: [
                buildDesignServiceBreadcrumbSegment(
                  services: services,
                  selectedService: null,
                  onServiceSelected: (id) => selectedServiceId = id,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('design-service-crumb')));
      await tester.pumpAndSettle();

      final rects = [
        tester.getRect(
          find.byKey(const ValueKey('design-service-option-domain')),
        ),
        for (final service in services)
          tester.getRect(
            find.byKey(ValueKey('design-service-option-${service.id}')),
          ),
      ];
      final firstRowTop = rects.first.top;
      final sameRowCount = rects
          .where((r) => (r.top - firstRowTop).abs() < 1.0)
          .length;
      expect(sameRowCount, greaterThanOrEqualTo(2));

      await tester.tap(
        find.byKey(const ValueKey('design-service-option-svc_4')),
      );
      await tester.pumpAndSettle();
      expect(selectedServiceId, 'svc_4');
    },
  );
}
