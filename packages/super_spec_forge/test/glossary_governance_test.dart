import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show VibeQuestioningLevel;
import 'package:super_spec_forge/super_spec_forge.dart';

void main() {
  group('GlossaryGovernance models & GlossaryGovernanceStore', () {
    test('round-trips catalog, policy, rules, exceptions and chat on disk', () async {
      final tmpDir = await Directory.systemTemp.createTemp(
        'spec_forge_gg_store_',
      );
      addTearDown(() => tmpDir.delete(recursive: true));

      final store = GlossaryGovernanceStore(tmpDir);
      final catalog = GlossaryGovernanceCatalog(
        policy: GlossaryGovernancePolicy(
          enforcementMode: GlossaryEnforcementMode.block,
          enforceOnCreateAndRename: true,
          enforceOnPromotion: true,
          enabledScopes: GlossaryModelingScope.all,
          morphology: GlossaryMorphologyOptions(
            customPrefixes: const ['erp', 'sap'],
            customSuffixes: const ['legacy'],
          ),
        ),
        rules: <GlossaryToxicSynonymRule>[
          GlossaryToxicSynonymRule(
            id: 'gg_amount',
            canonicalTerm: 'amount',
            canonicalTypeHint: 'Money VO',
            toxicSynonyms: const ['price', 'cost', 'prix', 'cout', 'tarif'],
            toxicStems: const ['tarif'],
            allowedCompounds: const ['priceListCode'],
            domainTag: 'Finance',
            rationale: 'Unifier les montants monétaires sur `amount`.',
          ),
        ],
        exceptions: <GlossaryContextException>[
          GlossaryContextException(
            id: 'gex_erp',
            ruleId: 'gg_amount',
            termPattern: 'price',
            domainId: 'dom_erp',
            contextLabel: 'ERP Legacy',
            justification: 'Contrat SAP historique',
            approvedBy: 'Arch Board',
          ),
        ],
        dismissedViolationIds: const <String>[
          'specAttributes|specAttributeName|gg_amount|unitPrice|Budget › Devis.unitPrice',
        ],
        updatedAt: DateTime.utc(2026, 12, 9, 12),
      );

      await store.saveCatalog(catalog);
      final reloaded = await store.loadCatalog();
      expect(reloaded, catalog);

      final messages = <SpecChatMessage>[
        SpecChatMessage(
          id: 'm1',
          isUser: true,
          text: 'Audite mes synonymes toxiques',
        ),
      ];
      await store.saveChatMessages(messages);
      final reloadedChat = await store.loadChatMessages();
      expect(reloadedChat.length, 1);
      expect(reloadedChat.first.text, 'Audite mes synonymes toxiques');
    });
  });

  group('GlossaryGovernanceAnalyzer — moteur morphologique', () {
    final baseCatalog = GlossaryGovernanceCatalog(
      policy: GlossaryGovernancePolicy(
        enforcementMode: GlossaryEnforcementMode.block,
        morphology: GlossaryMorphologyOptions(
          customPrefixes: const ['erp'],
          customSuffixes: const ['legacy'],
        ),
      ),
      rules: <GlossaryToxicSynonymRule>[
        GlossaryToxicSynonymRule(
          id: 'gg_amount',
          canonicalTerm: 'amount',
          toxicSynonyms: const ['price', 'cost', 'prix', 'cout', 'tarif'],
          toxicStems: const ['tarif'],
          allowedCompounds: const ['priceListCode'],
        ),
        GlossaryToxicSynonymRule(
          id: 'gg_customer',
          canonicalTerm: 'customer',
          toxicSynonyms: const ['client', 'buyer', 'acheteur'],
          toxicStems: const ['achet'],
          allowedCompounds: const ['clientIp', 'client_ip'],
        ),
      ],
      exceptions: <GlossaryContextException>[
        GlossaryContextException(
          id: 'gex_billing_client',
          ruleId: 'gg_customer',
          termPattern: 'client',
          domainId: 'dom_erp_billing',
          contextLabel: 'BC Facturation ERP',
          justification: 'Contrat ERP externe figé',
        ),
      ],
    );

    GlossaryIdentifierCheckResult check(
      String id, {
      String? domainId,
      String? domainName,
    }) => GlossaryGovernanceAnalyzer.checkIdentifier(
      catalog: baseCatalog,
      identifier: id,
      scope: GlossaryModelingScope.designContractsModels,
      targetKind: GlossaryTargetKind.designContractAttributeName,
      domainId: domainId,
      domainName: domainName,
    );

    test('détecte les correspondances exactes et composées avec préservation de casse', () {
      final exact = check('price');
      expect(exact.hasBlockingViolation, isTrue);
      expect(exact.violations.first.matchKind, GlossaryMatchKind.exact);
      expect(exact.primarySuggestion, 'amount');

      final camel = check('totalPrice');
      expect(camel.hasViolations, isTrue);
      expect(camel.primarySuggestion, 'totalAmount');

      final snake = check('unit_price_ht');
      expect(snake.hasViolations, isTrue);
      expect(snake.primarySuggestion, 'unit_amount_ht');

      final upper = check('TOTAL_PRICE');
      expect(upper.hasViolations, isTrue);
      expect(upper.primarySuggestion, 'TOTAL_AMOUNT');

      final pascal = check('ClientId');
      expect(pascal.hasViolations, isTrue);
      expect(pascal.primarySuggestion, 'CustomerId');

      final accented = check('coûtTotal');
      expect(accented.hasViolations, isTrue);
      expect(accented.primarySuggestion, 'amountTotal');
    });

    test('détecte les pluriels FR/EN et préserve le pluriel dans la suggestion', () {
      final pluralCamel = check('totalPrices');
      expect(pluralCamel.hasViolations, isTrue);
      expect(pluralCamel.violations.first.matchKind, GlossaryMatchKind.plural);
      expect(pluralCamel.primarySuggestion, 'totalAmounts');

      final pluralClients = check('clients');
      expect(pluralClients.hasViolations, isTrue);
      expect(pluralClients.primarySuggestion, 'customers');
    });

    test('détecte les préfixes/suffixes collés (standards et personnalisés)', () {
      final gluedPrefix = check('reprice');
      expect(gluedPrefix.hasViolations, isTrue);
      expect(
        gluedPrefix.violations.first.matchKind,
        GlossaryMatchKind.prefixOrSuffix,
      );
      expect(gluedPrefix.primarySuggestion, 'reamount');

      final gluedNb = check('nbclients');
      expect(gluedNb.hasViolations, isTrue);
      expect(gluedNb.primarySuggestion, 'nbcustomers');

      final gluedSuffix = check('prixht');
      expect(gluedSuffix.hasViolations, isTrue);
      expect(gluedSuffix.primarySuggestion, 'amountht');

      final customPrefix = check('erpclient');
      expect(customPrefix.hasViolations, isTrue);
      expect(customPrefix.primarySuggestion, 'erpcustomer');

      final customSuffix = check('pricelegacy');
      expect(customSuffix.hasViolations, isTrue);
      expect(customSuffix.primarySuggestion, 'amountlegacy');
    });

    test('détecte les conjugaisons, dérivations FR/EN et radicaux explicites', () {
      expect(check('pricedAt').hasViolations, isTrue);
      expect(check('pricingModel').hasViolations, isTrue);
      expect(check('tarificationUnitaire').hasViolations, isTrue);
      expect(check('tarifé').hasViolations, isTrue);
      expect(check('acheteursActifs').hasViolations, isTrue);
      expect(check('achetant').hasViolations, isTrue);
    });

    test('évite les faux positifs sur les termes canoniques et composés autorisés', () {
      expect(check('amount').hasViolations, isFalse);
      expect(check('totalAmount').hasViolations, isFalse);
      expect(check('totalAmounts').hasViolations, isFalse);
      expect(check('customerId').hasViolations, isFalse);
      expect(check('clientIp').hasViolations, isFalse);
      expect(check('client_ip').hasViolations, isFalse);
      expect(check('priceListCode').hasViolations, isFalse);
    });

    test('applique les exceptions par Domaine / Bounded Context sans exempter les autres domaines', () {
      final exempted = check('clientId', domainId: 'dom_erp_billing');
      expect(exempted.hasViolations, isFalse);
      expect(exempted.hasBlockingViolation, isFalse);
      expect(exempted.exemptedViolations.length, 1);

      final blockedElsewhere = check('clientId', domainId: 'dom_core_sales');
      expect(blockedElsewhere.hasBlockingViolation, isTrue);
      expect(blockedElsewhere.exemptedViolations, isEmpty);
    });
  });

  group('Scanner 4 périmètres & remédiation en 1 clic via SpecForgeController', () {
    test('scanne et remédie Spec Objects, Spec Attributes, Design Contracts DSL et Value Objects', () async {
      final tmpDir = await Directory.systemTemp.createTemp(
        'spec_forge_gg_remediate_',
      );
      addTearDown(() => tmpDir.delete(recursive: true));

      final controller = SpecForgeController(
        store: SpecProjectStore(tmpDir),
        glossaryStore: CompanyGlossaryStore(tmpDir),
        glossaryGovernanceStore: GlossaryGovernanceStore(tmpDir),
        modelDictionaryStore: ModelDictionaryStore(tmpDir),
        domainCatalogStore: DomainCatalogStore(tmpDir),
        enterpriseRateCardStore: EnterpriseRateCardStore(tmpDir),
        adrCatalogStore: AdrCatalogStore(tmpDir),
        runCatalogStore: RunCatalogStore(tmpDir),
      );
      addTearDown(controller.dispose);

      await controller.updateGlossaryGovernance(
        GlossaryGovernanceCatalog(
          policy: GlossaryGovernancePolicy(
            enforcementMode: GlossaryEnforcementMode.block,
          ),
          rules: <GlossaryToxicSynonymRule>[
            GlossaryToxicSynonymRule(
              id: 'gg_amount',
              canonicalTerm: 'amount',
              toxicSynonyms: const ['price', 'prix'],
            ),
            GlossaryToxicSynonymRule(
              id: 'gg_customer',
              canonicalTerm: 'customer',
              toxicSynonyms: const ['client'],
            ),
          ],
        ),
      );

      // 1. Projet Spec avec objet métier + attribut toxiques.
      final now = DateTime.utc(2026, 12, 9);
      final specObj = BusinessObjectSpec(
        id: 'obj_1',
        name: 'ClientOrder',
        technicalName: 'ClientOrder',
        attributes: <BusinessAttribute>[
          BusinessAttribute(
            id: 'attr_price',
            name: 'totalPrice',
            type: BusinessAttributeType.number,
          ),
        ],
      );
      final project = SpecForgeProject(
        id: 'proj_1',
        name: 'Budget IT',
        initialIdea: 'Gestion de budget IT',
        createdAt: now,
        updatedAt: now,
        businessObjects: <BusinessObjectSpec>[specObj],
      );
      await controller.store.saveProject(project);
      await controller.openProject(project.id);

      // 2. Domaine Design avec contrat DSL + attribut + Value Object (Shared & Domaine).
      var contracts = DomainContracts.parse('models:\n  ClientQuote: model\n');
      final quoteEntry = contracts.groups.first.children.first;
      contracts = contracts.withModel(
        quoteEntry.id,
        object: BusinessObjectSpec(
          id: quoteEntry.id,
          name: 'ClientQuote',
          technicalName: 'ClientQuote',
          attributes: <BusinessAttribute>[
            BusinessAttribute(
              id: 'c_attr_1',
              name: 'unit_price',
              type: BusinessAttributeType.number,
            ),
          ],
        ),
      );

      final sharedVo = ValueObjectSpec(
        id: 'vo_shared_price',
        technicalName: 'UnitPrice',
        name: 'UnitPrice',
        kind: ValueObjectKind.composite,
        fields: <BusinessAttribute>[
          BusinessAttribute(
            id: 'vo_f1',
            name: 'netPrice',
            type: BusinessAttributeType.number,
          ),
        ],
      );

      final domain = FunctionalDomain(
        id: 'dom_sales',
        name: 'Ventes',
        domainCode: 'sales',
        contracts: contracts,
      );
      await controller.updateDomainCatalog(
        DomainCatalog(
          domains: <FunctionalDomain>[domain],
          sharedValueObjects: <ValueObjectSpec>[sharedVo],
        ),
      );

      // Vérifie que les 4 périmètres remontent des violations.
      final initialReport = controller.scanGlossaryGovernanceWorkspace();
      expect(
        initialReport.violationsByScope[GlossaryModelingScope.specBusinessObjects],
        greaterThan(0),
      );
      expect(
        initialReport.violationsByScope[GlossaryModelingScope.specAttributes],
        greaterThan(0),
      );
      expect(
        initialReport.violationsByScope[GlossaryModelingScope.designContractsModels],
        greaterThan(0),
      );
      expect(
        initialReport.violationsByScope[GlossaryModelingScope.designValueObjects],
        greaterThan(0),
      );

      // Remédiation par lot sur toutes les violations !
      final fixedCount = await controller.remediateGlossaryViolationsBatch(
        initialReport.violations,
      );
      expect(fixedCount, initialReport.violations.length);

      // Vérifie les nouveaux noms après remédiation.
      final updatedObj = controller.project!.businessObjects.first;
      expect(updatedObj.name, 'CustomerOrder');
      expect(updatedObj.attributes.first.name, 'totalAmount');

      final updatedContracts = controller.domainCatalog.domains.first.contracts!;
      final updatedEntry = updatedContracts.groups.first.children.first;
      expect(updatedEntry.name, 'CustomerQuote');
      expect(
        updatedContracts.objectFor(updatedEntry).attributes.first.name,
        'unitAmount',
      );

      final updatedVo = controller.domainCatalog.sharedValueObjects.first;
      expect(updatedVo.technicalName, 'UnitAmount');
      expect(updatedVo.fields.first.name, 'netAmount');

      // Re-scan doit être à 100% conforme (0 violation).
      final cleanReport = controller.scanGlossaryGovernanceWorkspace();
      expect(cleanReport.violations, isEmpty);
      expect(cleanReport.complianceScore, 100);
    });

    test('GlossaryGovernanceAiAgent.applyPatch fusionne règles, exceptions et politique', () {
      final applied = GlossaryGovernanceAiAgent.applyPatch(
        GlossaryGovernanceCatalog.empty,
        <String, Object?>{
          'policy': <String, Object?>{
            'enforcementMode': 'block',
            'morphology': <String, Object?>{
              'customPrefixes': <String>['erp'],
            },
          },
          'rules': <Map<String, Object?>>[
            <String, Object?>{
              'id': 'gg_amount',
              'canonicalTerm': 'amount',
              'toxicSynonyms': <String>['price', 'cost'],
              'toxicStems': <String>['tarif'],
            },
          ],
          'exceptions': <Map<String, Object?>>[
            <String, Object?>{
              'id': 'gex_1',
              'ruleId': 'gg_amount',
              'termPattern': 'price',
              'contextLabel': 'ERP',
              'justification': 'Legacy',
            },
          ],
        },
      );

      expect(
        applied.catalog.policy.enforcementMode,
        GlossaryEnforcementMode.block,
      );
      expect(applied.catalog.policy.morphology.customPrefixes, ['erp']);
      expect(applied.catalog.rules.length, 1);
      expect(applied.catalog.exceptions.length, 1);
      expect(applied.summary, contains('+1 règle(s)'));
    });

    test('couplage Dictionnaire technique & Modèle : affixes custom, règles techniques, casse et prompt IA', () {
      final prefs = BusinessObjectModelPreferences(
        attributeLanguage: 'en',
        attributeCase: AttributeNamingCase.snakeCase,
        booleanPrefixPolicy: BooleanPrefixPolicy.strictIsHasCan,
        dateTimeSuffixPolicy: DateTimeSuffixPolicy.strictAtAndDate,
        enforceIdRefCodeNumberDistinction: true,
        foreignKeyStyle: ForeignKeyNamingStyle.suffixId,
        technicalRules: <TechnicalModelingRule>[
          ...TechnicalModelingRule.defaultRules,
          const TechnicalModelingRule(
            id: 'rule_custom_sap',
            name: 'Préfixe sap* / suffixe *Bpm',
            suffixOrPattern: 'sap* / *Bpm',
            category: TechnicalRuleCategory.custom,
            whenToUse: 'Champs issus de SAP ou BPM.',
            goodExamples: ['sapOrderRef'],
            badExamples: ['legacyBlob'],
            enabled: true,
          ),
        ],
      );

      // 1. Extraction dynamique des affixes de Dictionnaire technique.
      final affixes = GlossaryGovernanceAnalyzer.extractDictionaryAffixes(prefs);
      expect(affixes.prefixes, containsAll(<String>['is', 'has', 'can', 'sap']));
      expect(affixes.suffixes, containsAll(<String>['id', 'ref', 'code', 'number', 'at', 'date', 'bpm']));

      final catalog = GlossaryGovernanceCatalog(
        policy: GlossaryGovernancePolicy(
          enforcementMode: GlossaryEnforcementMode.block,
          syncWithModelDictionary: true,
        ),
        rules: <GlossaryToxicSynonymRule>[
          GlossaryToxicSynonymRule(
            id: 'gg_amount',
            canonicalTerm: 'amount',
            toxicSynonyms: const ['price'],
          ),
        ],
      );

      // 2. Héritage d'affixe custom `sap*` + `*bpm` + formatage snake_case de la suggestion.
      final sapCheck = GlossaryGovernanceAnalyzer.checkIdentifier(
        catalog: catalog,
        identifier: 'sapprice',
        scope: GlossaryModelingScope.designContractsModels,
        targetKind: GlossaryTargetKind.designContractAttributeName,
        modelPreferences: prefs,
      );
      expect(sapCheck.hasBlockingViolation, isTrue);

      final caseCheck = GlossaryGovernanceAnalyzer.checkIdentifier(
        catalog: catalog,
        identifier: 'totalPrice',
        scope: GlossaryModelingScope.designContractsModels,
        targetKind: GlossaryTargetKind.designContractAttributeName,
        modelPreferences: prefs,
      );
      expect(caseCheck.primarySuggestion, 'total_amount');

      // 3. Règles techniques unifiées (booléen, *At/*Date, *Id/*Number, FK, badExamples).
      final boolCheck = GlossaryGovernanceAnalyzer.checkIdentifier(
        catalog: catalog,
        identifier: 'active',
        scope: GlossaryModelingScope.specAttributes,
        targetKind: GlossaryTargetKind.specAttributeName,
        modelPreferences: prefs,
        attributeType: BusinessAttributeType.boolean,
      );
      expect(boolCheck.hasBlockingViolation, isTrue);
      expect(
        boolCheck.violations.first.matchKind,
        GlossaryMatchKind.technicalDictionaryRule,
      );
      expect(boolCheck.primarySuggestion, 'is_active');

      final dtCheck = GlossaryGovernanceAnalyzer.checkIdentifier(
        catalog: catalog,
        identifier: 'createdDate',
        scope: GlossaryModelingScope.specAttributes,
        targetKind: GlossaryTargetKind.specAttributeName,
        modelPreferences: prefs,
        attributeType: BusinessAttributeType.datetime,
      );
      expect(dtCheck.hasBlockingViolation, isTrue);
      expect(dtCheck.primarySuggestion, 'created_at');

      final uuidNumberCheck = GlossaryGovernanceAnalyzer.checkIdentifier(
        catalog: catalog,
        identifier: 'orderNumber',
        scope: GlossaryModelingScope.specAttributes,
        targetKind: GlossaryTargetKind.specAttributeName,
        modelPreferences: prefs,
        attributeType: BusinessAttributeType.uuid,
      );
      expect(uuidNumberCheck.hasBlockingViolation, isTrue);
      expect(uuidNumberCheck.primarySuggestion, 'order_id');

      final fkCheck = GlossaryGovernanceAnalyzer.checkIdentifier(
        catalog: catalog,
        identifier: 'idCustomer',
        scope: GlossaryModelingScope.specAttributes,
        targetKind: GlossaryTargetKind.specAttributeName,
        modelPreferences: prefs,
        attributeType: BusinessAttributeType.reference,
      );
      expect(fkCheck.hasBlockingViolation, isTrue);
      expect(fkCheck.primarySuggestion, 'customer_id');

      final badExampleCheck = GlossaryGovernanceAnalyzer.checkIdentifier(
        catalog: catalog,
        identifier: 'legacyBlob',
        scope: GlossaryModelingScope.specAttributes,
        targetKind: GlossaryTargetKind.specAttributeName,
        modelPreferences: prefs,
        attributeType: BusinessAttributeType.string,
      );
      expect(badExampleCheck.hasBlockingViolation, isTrue);

      // 4. Injection dans le prompt de l'Auditeur Sémantique IA.
      final prompt = GlossaryGovernanceAiAgent.buildTurnPrompt(
        catalog: catalog,
        report: GlossaryGovernanceReport.empty,
        vocabularySample: const <String, Object?>{},
        history: const <SpecChatMessage>[],
        userInput: 'Audite mes contrats',
        questioningLevel: VibeQuestioningLevel.none,
        afterAskUserReply: false,
        modelPreferences: prefs,
      );
      expect(prompt, contains('DICTIONNAIRE TECHNIQUE & MODÈLE ACTIF'));
      expect(prompt, contains('snake_case'));
      expect(prompt, contains('sap* / *Bpm'));
    });

    test('ne propose jamais de remplacement anglais dans les libellés métier FR quand attributeLanguage=en et contentLanguage=fr', () {
      const prefs = BusinessObjectModelPreferences(
        attributeLanguage: 'en',
        contentLanguage: 'fr',
        attributeCase: AttributeNamingCase.camelCase,
      );
      final catalog = GlossaryGovernanceCatalog(
        policy: GlossaryGovernancePolicy(
          enforcementMode: GlossaryEnforcementMode.block,
          syncWithModelDictionary: true,
        ),
        rules: <GlossaryToxicSynonymRule>[
          GlossaryToxicSynonymRule(
            id: 'gg_amount',
            canonicalTerm: 'amount',
            toxicSynonyms: const [
              'price',
              'cost',
              'prix',
              'cout',
              'tarif',
              'montant',
            ],
            allowedCompounds: const ['costCenter'],
          ),
        ],
      );

      final now = DateTime.utc(2026, 12, 9);
      final project = SpecForgeProject(
        id: 'proj_budget',
        name: 'Gestion de budget IT',
        initialIdea: 'Budget IT',
        createdAt: now,
        updatedAt: now,
        businessObjects: <BusinessObjectSpec>[
          BusinessObjectSpec(
            id: 'obj_cc',
            name: 'Centre de coûts',
            technicalName: 'CostCenter',
            attributes: <BusinessAttribute>[
              BusinessAttribute(
                id: 'a_ok',
                name: 'totalAmountHt',
                type: BusinessAttributeType.number,
              ),
              BusinessAttribute(
                id: 'a_bad',
                name: 'unitCost',
                type: BusinessAttributeType.number,
              ),
            ],
          ),
        ],
      );

      var contracts = DomainContracts.parse('models:\n  CostCenter: model\n');
      final entry = contracts.groups.first.children.first;
      contracts = contracts.edit(
        entry,
        entry.type,
        ContractDetails(title: 'Centre de coûts'),
      );

      final domainCatalog = DomainCatalog(
        domains: <FunctionalDomain>[
          FunctionalDomain(
            id: 'dom_fin',
            name: 'Finance',
            domainCode: 'finance',
            contracts: contracts,
          ),
        ],
        sharedValueObjects: <ValueObjectSpec>[
          ValueObjectSpec(
            id: 'vo_money',
            technicalName: 'Money',
            name: 'Montant monétaire',
          ),
        ],
      );

      final report = GlossaryGovernanceAnalyzer.scanWorkspace(
        catalog: catalog,
        projects: <SpecForgeProject>[project],
        domainCatalog: domainCatalog,
        modelPreferences: prefs,
      );

      // Seul l'attribut technique `unitCost` doit être signalé — jamais les libellés FR
      // (« Centre de coûts », « Montant monétaire ») ni le composé autorisé `CostCenter`.
      expect(report.violations.length, 1);
      expect(report.violations.single.identifier, 'unitCost');
      expect(report.violations.single.suggestedReplacement, 'unitAmount');

      // Vérification directe du garde-fou sur un libellé métier FR.
      final labelCheck = GlossaryGovernanceAnalyzer.checkIdentifier(
        catalog: catalog,
        identifier: 'Centre de coûts',
        scope: GlossaryModelingScope.specBusinessObjects,
        targetKind: GlossaryTargetKind.specBusinessObjectName,
        modelPreferences: prefs,
      );
      expect(labelCheck.hasViolations, isFalse);
    });
  });

  group('UI — Tuile DesignLinksView, GlossaryGovernanceView & GuardBanner', () {
    testWidgets(
      'affiche les tuiles Dictionnaire technique & Modèle et Gouvernance Glossaire dans Conventions & Gouvernance Glossaire',
      (tester) async {
        final catalog = GlossaryGovernanceCatalog(
          policy: GlossaryGovernancePolicy(
            enforcementMode: GlossaryEnforcementMode.block,
          ),
          rules: <GlossaryToxicSynonymRule>[
            GlossaryToxicSynonymRule(
              id: 'gg_amount',
              canonicalTerm: 'amount',
              toxicSynonyms: const ['price'],
            ),
          ],
        );

        DesignLinkItem? tapped;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: DesignLinksView(
                sections: DesignLinksView.buildDefaultSections(
                  glossaryGovernance: catalog,
                ),
                onLinkTap: (item) => tapped = item,
              ),
            ),
          ),
        );

        expect(
          find.text('Conventions & Gouvernance Glossaire'),
          findsOneWidget,
        );
        expect(find.text('Dictionnaire technique & Modèle'), findsOneWidget);
        expect(find.text('Gouvernance Glossaire'), findsOneWidget);
        expect(find.textContaining('1 règle(s)'), findsOneWidget);
        expect(find.textContaining('Blocage'), findsOneWidget);

        final governanceLink = find.byKey(
          const ValueKey('design-link-glossary_governance'),
        );
        await tester.ensureVisible(governanceLink);
        await tester.tap(governanceLink);
        await tester.pumpAndSettle();
        expect(tapped?.id, 'glossary_governance');
      },
    );

    testWidgets('GlossaryGovernanceGuardBanner affiche le blocage et applique la suggestion en 1 clic', (
      tester,
    ) async {
      final catalog = GlossaryGovernanceCatalog(
        policy: GlossaryGovernancePolicy(
          enforcementMode: GlossaryEnforcementMode.block,
        ),
        rules: <GlossaryToxicSynonymRule>[
          GlossaryToxicSynonymRule(
            id: 'gg_amount',
            canonicalTerm: 'amount',
            toxicSynonyms: const ['price'],
          ),
        ],
      );
      final result = GlossaryGovernanceAnalyzer.checkIdentifier(
        catalog: catalog,
        identifier: 'totalPrices',
        scope: GlossaryModelingScope.specAttributes,
        targetKind: GlossaryTargetKind.specAttributeName,
      );

      String? applied;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GlossaryGovernanceGuardBanner(
              checkResult: result,
              onApplySuggestion: (val) => applied = val,
            ),
          ),
        ),
      );

      expect(
        find.byKey(const ValueKey('glossary-guard-blocking-banner')),
        findsOneWidget,
      );
      expect(find.textContaining('Remplacer par « totalAmounts »'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey('glossary-guard-apply-gg_amount')),
      );
      expect(applied, 'totalAmounts');
    });

    testWidgets('GlossaryGovernanceView permet de naviguer dans les 4 onglets et basculer le mode', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final tmpDir = Directory.systemTemp.createTempSync(
        'spec_forge_gg_view_',
      );
      addTearDown(() async {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        if (tmpDir.existsSync()) {
          try {
            tmpDir.deleteSync(recursive: true);
          } catch (_) {}
        }
      });

      final controller = SpecForgeController(
        store: SpecProjectStore(tmpDir),
        glossaryStore: CompanyGlossaryStore(tmpDir),
        glossaryGovernanceStore: GlossaryGovernanceStore(tmpDir),
        modelDictionaryStore: ModelDictionaryStore(tmpDir),
        domainCatalogStore: DomainCatalogStore(tmpDir),
        enterpriseRateCardStore: EnterpriseRateCardStore(tmpDir),
        adrCatalogStore: AdrCatalogStore(tmpDir),
        runCatalogStore: RunCatalogStore(tmpDir),
      );
      addTearDown(controller.dispose);

      await tester.runAsync(() async {
        await controller.upsertGlossaryGovernanceRule(
          GlossaryToxicSynonymRule(
            id: 'gg_amount',
            canonicalTerm: 'amount',
            toxicSynonyms: const ['price'],
          ),
        );
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GlossaryGovernanceView(controller: controller),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.byKey(const ValueKey('glossary-governance-view')), findsOneWidget);
      expect(
        controller.glossaryGovernance.policy.enforcementMode,
        GlossaryEnforcementMode.warn,
      );

      // Bascule en mode Blocage strict via le chip d'en-tête.
      await tester.tap(
        find.byKey(const ValueKey('glossary-governance-mode-toggle')),
      );
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      expect(
        controller.glossaryGovernance.policy.enforcementMode,
        GlossaryEnforcementMode.block,
      );

      // Ouvre l'onglet Politique & Morphologie et vérifie le simulateur en direct (`totalPrices` -> `totalAmounts`).
      final policyTab = find.byKey(
        const ValueKey('glossary-governance-tab-policy'),
      );
      await tester.ensureVisible(policyTab);
      await tester.pumpAndSettle();
      await tester.tap(policyTab);
      await tester.pumpAndSettle();
      expect(find.textContaining('totalAmounts'), findsOneWidget);
    });

    testWidgets('GlossaryGovernanceView permet de retirer puis restaurer une violation avec persistance', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final tmpDir = Directory.systemTemp.createTempSync(
        'spec_forge_gg_dismiss_',
      );
      addTearDown(() async {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        if (tmpDir.existsSync()) {
          try {
            tmpDir.deleteSync(recursive: true);
          } catch (_) {}
        }
      });

      final govStore = GlossaryGovernanceStore(tmpDir);
      final controller = SpecForgeController(
        store: SpecProjectStore(tmpDir),
        glossaryStore: CompanyGlossaryStore(tmpDir),
        glossaryGovernanceStore: govStore,
        modelDictionaryStore: ModelDictionaryStore(tmpDir),
        domainCatalogStore: DomainCatalogStore(tmpDir),
        enterpriseRateCardStore: EnterpriseRateCardStore(tmpDir),
        adrCatalogStore: AdrCatalogStore(tmpDir),
        runCatalogStore: RunCatalogStore(tmpDir),
      );
      addTearDown(controller.dispose);

      await tester.runAsync(() async {
        await controller.upsertGlossaryGovernanceRule(
          GlossaryToxicSynonymRule(
            id: 'gg_tax_rule',
            canonicalTerm: 'taxRuleCode',
            toxicSynonyms: const ['fiscalRuleCode'],
          ),
        );
        final now = DateTime.utc(2026, 12, 9);
        final project = SpecForgeProject(
          id: 'proj_dismiss',
          name: 'Budget IT',
          initialIdea: 'Budget IT',
          createdAt: now,
          updatedAt: now,
          businessObjects: <BusinessObjectSpec>[
            BusinessObjectSpec(
              id: 'obj_env',
              name: 'Enveloppe',
              technicalName: 'BudgetEnvelope',
              attributes: <BusinessAttribute>[
                BusinessAttribute(
                  id: 'a_fr',
                  name: 'fiscalRuleCode',
                  type: BusinessAttributeType.string,
                ),
              ],
            ),
          ],
        );
        await controller.store.saveProject(project);
        await controller.openProject(project.id);
      });

      final initialReport = controller.scanGlossaryGovernanceWorkspace();
      expect(initialReport.violations.length, 1);
      final violationId = initialReport.violations.single.id;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GlossaryGovernanceView(controller: controller),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      final dismissBtn = find.byKey(ValueKey('glossary-dismiss-$violationId'));
      expect(dismissBtn, findsOneWidget);

      await tester.tap(dismissBtn);
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();

      // La violation est retirée des violations actives et enregistrée dans le catalogue.
      final afterDismiss = controller.scanGlossaryGovernanceWorkspace();
      expect(afterDismiss.violations, isEmpty);
      expect(afterDismiss.dismissedViolations.length, 1);
      expect(
        controller.glossaryGovernance.dismissedViolationIds,
        contains(violationId),
      );

      // Active le filtre Retirées (1) puis restaure la violation.
      await tester.tap(
        find.byKey(const ValueKey('glossary-governance-show-dismissed-chip')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      final restoreBtn = find.byKey(ValueKey('glossary-restore-$violationId'));
      expect(restoreBtn, findsOneWidget);
      await tester.ensureVisible(restoreBtn);
      await tester.pump();
      await tester.tap(restoreBtn);
      await tester.pump();

      final afterRestore = controller.scanGlossaryGovernanceWorkspace();
      expect(afterRestore.violations.length, 1);
      expect(afterRestore.dismissedViolations, isEmpty);
    });

    test(
      'scanWorkspaceAsync (Isolate) produit un résultat identique à scanWorkspace et DesignLinksView supporte le mode non-bloquant',
      () async {
        final catalog = GlossaryGovernanceCatalog(
          policy: GlossaryGovernancePolicy(
            enforcementMode: GlossaryEnforcementMode.block,
          ),
          rules: <GlossaryToxicSynonymRule>[
            GlossaryToxicSynonymRule(
              id: 'gg_amount',
              canonicalTerm: 'amount',
              toxicSynonyms: const ['price', 'tarif', 'montant'],
            ),
            GlossaryToxicSynonymRule(
              id: 'gg_customer',
              canonicalTerm: 'customer',
              toxicSynonyms: const ['client', 'acheteur'],
            ),
          ],
        );

        final project = SpecForgeProject.fromIdea(
          id: 'proj_gov_async',
          name: 'Multi-FEAT Gov',
          idea: 'Test scan asynchrone',
        ).copyWith(
          initiatives: [
            SpecInitiative(
              id: 'init_1',
              code: 'INIT-01',
              name: 'Socle',
              features: [
                for (var f = 0; f < 4; f++)
                  SpecFeatureSpec(
                    id: 'feat_$f',
                    code: 'FEAT-0${f + 1}',
                    name: 'Feature $f',
                    businessObjects: [
                      BusinessObjectSpec(
                        id: 'bo_$f',
                        name: 'Objet $f',
                        technicalName: 'Order$f',
                        attributes: [
                          BusinessAttribute(
                            id: 'attr_ok_$f',
                            name: 'totalAmount',
                            type: BusinessAttributeType.number,
                          ),
                          BusinessAttribute(
                            id: 'attr_bad_$f',
                            name: 'unitPriceHt',
                            type: BusinessAttributeType.number,
                          ),
                          BusinessAttribute(
                            id: 'attr_bad2_$f',
                            name: 'nbClients',
                            type: BusinessAttributeType.integer,
                          ),
                        ],
                      ),
                    ],
                  ),
              ],
            ),
          ],
          activeFeatureId: 'feat_0',
        );

        // 4 features >= isolateFeatureThreshold (3) => exerce Isolate.run.
        final syncReport = GlossaryGovernanceAnalyzer.scanWorkspace(
          catalog: catalog,
          projects: [project],
        );
        final asyncReport = await GlossaryGovernanceAnalyzer.scanWorkspaceAsync(
          catalog: catalog,
          projects: [project],
        );

        expect(asyncReport.violations.length, syncReport.violations.length);
        expect(asyncReport.violations.length, 8);
        expect(
          asyncReport.violations.map((v) => v.id).toList(),
          syncReport.violations.map((v) => v.id).toList(),
        );

        // Sous-titre intermédiaire non-bloquant pendant le scan Isolate.
        final loadingSections = DesignLinksView.buildDefaultSections(
          glossaryGovernance: catalog,
          isGlossaryGovernanceScanning: true,
          activeProject: project,
        );
        final govLoadingItem = loadingSections
            .expand((section) => section.items)
            .singleWhere((item) => item.id == 'glossary_governance');
        expect(govLoadingItem.subtitle, '2 règle(s) · Analyse… · Blocage');

        // Sous-titre final depuis le rapport pré-calculé.
        final readySections = DesignLinksView.buildDefaultSections(
          glossaryGovernance: catalog,
          glossaryGovernanceReport: asyncReport,
          activeProject: project,
        );
        final govReadyItem = readySections
            .expand((section) => section.items)
            .singleWhere((item) => item.id == 'glossary_governance');
        expect(govReadyItem.subtitle, '2 règle(s) · 8 violation(s) · Blocage');
      },
    );
  });
}
