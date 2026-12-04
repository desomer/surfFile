import 'package:flutter_test/flutter_test.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

void main() {
  final fixedNow = DateTime.utc(2026, 11, 28, 10, 30);

  final emailVo = ValueObjectSpec(
    id: 'vo_email',
    technicalName: 'EmailAddress',
    name: 'Adresse email',
    kind: ValueObjectKind.scalar,
    primitiveType: BusinessAttributeType.email,
    schemaConstraints: JsonSchemaConstraints(
      maxLength: 254,
      pattern: r'^[^@]+@[^@]+\.[^@]+$',
    ),
  );

  final moneyVo = ValueObjectSpec(
    id: 'vo_money',
    technicalName: 'Money',
    name: 'Montant monétaire',
    kind: ValueObjectKind.composite,
    fields: <BusinessAttribute>[
      BusinessAttribute(
        id: 'f_amount',
        name: 'amount',
        type: BusinessAttributeType.number,
        required: true,
      ),
      BusinessAttribute(
        id: 'f_currency',
        name: 'currency',
        type: BusinessAttributeType.string,
        required: true,
      ),
    ],
  );

  final immatVo = ValueObjectSpec(
    id: 'vo_immat',
    technicalName: 'ImmatriculationSiv',
    name: 'Immatriculation SIV',
    kind: ValueObjectKind.scalar,
    primitiveType: BusinessAttributeType.string,
    schemaConstraints: JsonSchemaConstraints(
      pattern: r'^[A-Z]{2}-[0-9]{3}-[A-Z]{2}$',
    ),
  );

  DomainCatalog buildWorkspaceCatalog() {
    var parcContracts = DomainContracts.parse(
      'models:\n'
      '  Vehicule: model\n'
      'components:\n'
      '  EntretienPlanifie: part\n'
      'dto:\n'
      '  CreateVehiculeDto: createxdto\n'
      'message:\n'
      '  VehiculeImmobiliseEvent: eventxpayloaddto\n',
    );
    final vehEntry = parcContracts.groups[0].children.single;
    final entEntry = parcContracts.groups[1].children.single;

    final originVeh = SpecOriginBaseline(
      projectId: 'proj_legacy',
      projectName: 'Ancien Projet Parc',
      featureId: 'feat_init',
      featureCode: 'FEAT-00',
      specObjectId: 'obj_vehicule',
      promotedAt: DateTime.utc(2026, 10, 15, 8, 0),
      baseSpecObject: BusinessObjectSpec(
        id: 'obj_vehicule',
        name: 'Véhicule',
        technicalName: 'Vehicule',
      ),
    );

    parcContracts = parcContracts.patch(
      parcContracts.source,
      <String, ContractDetails>{
        ...parcContracts.details,
        vehEntry.id: ContractDetails(
          title: 'Véhicule',
          version: '1.2.0',
          specOrigin: originVeh,
        ),
        entEntry.id: ContractDetails(
          title: 'Entretien planifié',
          version: '1.0.0',
        ),
      },
    );

    parcContracts = parcContracts.withModel(
      vehEntry.id,
      object: BusinessObjectSpec(
        id: vehEntry.id,
        name: 'Véhicule',
        technicalName: 'Vehicule',
        description: 'Véhicule géré dans le parc automobile.',
        aggregateRoot: true,
        attributes: <BusinessAttribute>[
          BusinessAttribute(
            id: 'd_veh_immat',
            name: 'immatriculation',
            type: BusinessAttributeType.valueObject,
            valueObjectId: 'vo_immat',
            required: true,
            unique: true,
            description: 'Plaque SIV',
          ),
          BusinessAttribute(
            id: 'd_veh_motor',
            name: 'motorisation',
            type: BusinessAttributeType.enumeration,
            required: true,
            enumValues: const <String>['thermique', 'hybride', 'electrique'],
          ),
          BusinessAttribute(
            id: 'd_veh_loyer',
            name: 'loyerMensuel',
            type: BusinessAttributeType.valueObject,
            valueObjectId: 'vo_money',
            required: true,
            description: 'Loyer mensuel HT',
          ),
        ],
        lifecycleStates: const <LifecycleState>[
          LifecycleState(
            name: 'enService',
            label: 'En service',
            isInitial: true,
          ),
          LifecycleState(name: 'reforme', label: 'Réformé', isTerminal: true),
        ],
      ),
    );

    parcContracts = parcContracts.withModel(
      entEntry.id,
      object: BusinessObjectSpec(
        id: entEntry.id,
        name: 'Entretien planifié',
        technicalName: 'EntretienPlanifie',
        attributes: <BusinessAttribute>[
          BusinessAttribute(
            id: 'd_ent_email',
            name: 'emailGarage',
            type: BusinessAttributeType.valueObject,
            valueObjectId: 'EmailAddress',
            required: true,
          ),
        ],
      ),
    );

    var inactiveContracts = DomainContracts.parse(
      'models:\n  ArchiveFacture: model\n',
    );
    final archEntry = inactiveContracts.groups.single.children.single;
    inactiveContracts = inactiveContracts.withModel(
      archEntry.id,
      object: BusinessObjectSpec(
        id: archEntry.id,
        name: 'Archive Facture',
        technicalName: 'ArchiveFacture',
      ),
    );

    return DomainCatalog(
      sharedValueObjects: <ValueObjectSpec>[emailVo, moneyVo],
      domains: <FunctionalDomain>[
        FunctionalDomain(
          id: 'dom_parc',
          domainCode: 'parc-auto',
          name: 'Parc Auto',
          isActive: true,
          contracts: parcContracts,
          valueObjects: <ValueObjectSpec>[immatVo],
        ),
        FunctionalDomain(
          id: 'dom_inactive',
          domainCode: 'facturation-legacy',
          name: 'Facturation Legacy',
          isActive: false,
          contracts: inactiveContracts,
        ),
      ],
    );
  }

  SpecForgeProject buildPortfolioProject({
    List<BusinessObjectSpec> activeObjects = const <BusinessObjectSpec>[],
  }) {
    final clientFeat1 = BusinessObjectSpec(
      id: 'obj_client',
      name: 'Client',
      technicalName: 'Client',
      description: 'Client titulaire du contrat.',
      attributes: <BusinessAttribute>[
        BusinessAttribute(
          id: 'c_nom',
          name: 'raisonSociale',
          type: BusinessAttributeType.string,
          required: true,
        ),
        BusinessAttribute(
          id: 'c_email',
          name: 'emailContact',
          type: BusinessAttributeType.email,
          required: true,
        ),
      ],
    );

    final feat1 = SpecFeatureSpec.create(
      id: 'feat_01',
      code: 'FEAT-01',
      name: 'Référentiel clients',
      status: SpecPortfolioStatus.validated,
    ).copyWith(businessObjects: <BusinessObjectSpec>[clientFeat1]);

    final feat2 =
        SpecFeatureSpec.create(
          id: 'feat_02',
          code: 'FEAT-02',
          name: 'Affectation véhicules',
        ).copyWith(
          currentStage: SpecForgeStage.businessObjects,
          businessObjects: activeObjects,
        );

    return SpecForgeProject.fromIdea(
      id: 'proj_fleet',
      name: 'FleetNext',
      idea: 'Gestion des affectations véhicules et contrats clients',
    ).copyWith(
      initiatives: <SpecInitiative>[
        SpecInitiative.create(
          id: 'init_01',
          code: 'INIT-01',
          name: 'Mobilité',
          features: <SpecFeatureSpec>[feat1, feat2],
        ),
      ],
      activeFeatureId: 'feat_02',
    );
  }

  group('SpecPromptBuilder.buildDesignDomainsObjectsDirective', () {
    test('retourne une chaîne vide si domainCatalog est nul, sans domaine actif ou sans modèles ni ValueObjects', () {
      final project = buildPortfolioProject();
      expect(
        SpecPromptBuilder.buildDesignDomainsObjectsDirective(project, null),
        isEmpty,
      );
      expect(
        SpecPromptBuilder.buildDesignDomainsObjectsDirective(
          project,
          DomainCatalog.empty,
        ),
        isEmpty,
      );

      final onlyInactive = DomainCatalog(
        sharedValueObjects: <ValueObjectSpec>[emailVo],
        domains: <FunctionalDomain>[
          FunctionalDomain(
            id: 'dom_off',
            domainCode: 'archive-dom',
            name: 'Domaine Inactif',
            isActive: false,
            contracts: DomainContracts.parse('models:\n  Foo: model\n'),
          ),
        ],
      );
      expect(
        SpecPromptBuilder.buildDesignDomainsObjectsDirective(
          project,
          onlyInactive,
        ),
        isEmpty,
      );

      final activeEmpty = DomainCatalog(
        domains: const <FunctionalDomain>[
          FunctionalDomain(
            id: 'dom_empty',
            domainCode: 'empty-dom',
            name: 'Domaine Vide',
            isActive: true,
          ),
        ],
      );
      expect(
        SpecPromptBuilder.buildDesignDomainsObjectsDirective(
          project,
          activeEmpty,
        ),
        isEmpty,
      );
    });

    test('projette les modèles Design actifs et ValueObjects scalaires/composites et s’injecte dans kickoff et turnPrompt', () {
      final catalog = buildWorkspaceCatalog();
      final project = buildPortfolioProject(
        activeObjects: <BusinessObjectSpec>[
          BusinessObjectSpec(
            id: 'obj_entretienplanifie',
            name: 'Entretien planifié',
            technicalName: 'EntretienPlanifie',
          ),
        ],
      );

      final directive = SpecPromptBuilder.buildDesignDomainsObjectsDirective(
        project,
        catalog,
      );

      expect(
        directive,
        contains(
          'MODÈLES & OBJETS MÉTIERS DÉJÀ CONÇUS DANS L’ESPACE DESIGN DU WORKSPACE :',
        ),
      );
      // Vehicule projeté avec son id Spec d'origine et ses Value Objects résolus.
      expect(
        directive,
        contains(
          '- `Vehicule` (id Spec recommandé: `obj_vehicule`, nom: « Véhicule », type Design: `model`) — domaine applicatif : **Parc Auto** (`parc-auto`) — statut local : disponible dans Design',
        ),
      );
      expect(directive, contains('immatriculation: string!'));
      expect(directive, contains('motorisation: enum!'));
      expect(directive, contains('loyerMensuel: object!'));

      // EntretienPlanifie déjà présent dans la feature active.
      expect(
        directive,
        contains(
          '- `EntretienPlanifie` (id Spec recommandé: `obj_entretienplanifie`, nom: « Entretien planifié », type Design: `part`) — domaine applicatif : **Parc Auto** (`parc-auto`) — statut local : déjà présent dans la feature active',
        ),
      );
      expect(directive, contains('emailGarage: email!'));

      // DTO, messages et domaines inactifs exclus du bloc compact.
      expect(directive, isNot(contains('CreateVehiculeDto')));
      expect(directive, isNot(contains('VehiculeImmobiliseEvent')));
      expect(directive, isNot(contains('ArchiveFacture')));
      expect(directive, isNot(contains('Facturation Legacy')));

      // Résumé des ValueObjects scalaires et composites + consignes IA.
      expect(directive, contains('`EmailAddress` (scalaire → `email`'));
      expect(
        directive,
        contains(
          '`Money` (composite → `object` {amount: number!, currency: string!}',
        ),
      );
      expect(directive, contains('`ImmatriculationSiv`'));
      expect(directive, contains('list_design_domain_models'));
      expect(
        directive,
        contains('1. **Recherche & Réutilisation depuis Design**'),
      );
      expect(directive, contains('2. **Modification maîtrisée**'));

      // Injection dans buildStageKickoffPrompt (eventStorming & businessObjects uniquement).
      final boKickoff = SpecPromptBuilder.buildStageKickoffPrompt(
        project,
        SpecForgeStage.businessObjects,
        domainCatalog: catalog,
      );
      expect(boKickoff, contains('MODÈLES & OBJETS MÉTIERS DÉJÀ CONÇUS'));

      final esKickoff = SpecPromptBuilder.buildStageKickoffPrompt(
        project,
        SpecForgeStage.eventStorming,
        domainCatalog: catalog,
      );
      expect(esKickoff, contains('MODÈLES & OBJETS MÉTIERS DÉJÀ CONÇUS'));

      final visionKickoff = SpecPromptBuilder.buildStageKickoffPrompt(
        project,
        SpecForgeStage.vision,
        domainCatalog: catalog,
      );
      expect(
        visionKickoff,
        isNot(contains('MODÈLES & OBJETS MÉTIERS DÉJÀ CONÇUS')),
      );

      // Injection dans buildTurnPrompt pour SpecForgeStage.businessObjects.
      final turnPrompt = SpecPromptBuilder.buildTurnPrompt(
        project: project,
        stage: SpecForgeStage.businessObjects,
        userInput: 'Propose les objets de la feature',
        questioningLevel: VibeQuestioningLevel.none,
        afterAskUserReply: false,
        domainCatalog: catalog,
      );
      expect(turnPrompt, contains('MODÈLES & OBJETS MÉTIERS DÉJÀ CONÇUS'));
    });
  });

  group('SpecForgeToolRegistry — list_design_domain_models', () {
    test('filtre par query, domainCodeOrId, includeDtosAndMessages et expose les attributs projetés et ValueObjectSpec référencés', () async {
      final catalog = buildWorkspaceCatalog();
      final project = buildPortfolioProject();
      final registry = SpecForgeToolRegistry.build(
        readProject: () => project,
        readDomainCatalog: () => catalog,
      );

      expect(
        SpecForgeToolRegistry.specToolNames,
        contains('list_design_domain_models'),
      );
      expect(
        SpecForgeToolRegistry.uxStageToolNames,
        contains('list_design_domain_models'),
      );
      expect(
        SpecForgeToolRegistry.qaStageToolNames,
        contains('list_design_domain_models'),
      );
      expect(
        SpecForgeToolRegistry.toolsGuide(),
        contains('`list_design_domain_models`'),
      );

      // 1. Appel par défaut : retourne uniquement model/part/component des domaines actifs en mode compact.
      final defaultCall = VibeToolCall(
        id: 'c1',
        name: 'list_design_domain_models',
      );
      final defaultRes = await registry.execute(defaultCall);
      expect(defaultRes.isError, isFalse);
      expect(defaultRes.data['modelCount'], 2);
      expect(defaultRes.data['includeFullAttributes'], isFalse);
      expect(defaultRes.data['includeDtosAndMessages'], isFalse);
      expect(
        SpecForgeToolRegistry.summarizeResult(defaultCall, defaultRes),
        '2 modèle(s) Design trouvé(s) dans 1 domaine',
      );

      // 2. Appel avec includeDtosAndMessages: true et domainCodeOrId.
      final withDtosCall = VibeToolCall(
        id: 'c2',
        name: 'list_design_domain_models',
        arguments: const <String, Object?>{
          'domainCodeOrId': 'parc-auto',
          'includeDtosAndMessages': true,
        },
      );
      final withDtosRes = await registry.execute(withDtosCall);
      expect(withDtosRes.isError, isFalse);
      expect(withDtosRes.data['modelCount'], 4);

      // 3. Appel avec query sur un attribut ('loyerMensuel') -> active includeFullAttributes par défaut.
      final detailCall = VibeToolCall(
        id: 'c3',
        name: 'list_design_domain_models',
        arguments: const <String, Object?>{'query': 'loyerMensuel'},
      );
      final detailRes = await registry.execute(detailCall);
      expect(detailRes.isError, isFalse);
      expect(detailRes.data['includeFullAttributes'], isTrue);
      expect(detailRes.data['modelCount'], 1);

      final modelJson =
          (detailRes.data['models'] as List).single as Map<String, Object?>;
      expect(modelJson['id'], 'obj_vehicule');
      expect(modelJson['technicalName'], 'Vehicule');
      expect(modelJson['contractType'], 'model');
      expect(modelJson['version'], '1.2.0');
      expect(modelJson['specOrigin'], isA<Map<String, Object?>>());
      expect(
        (modelJson['specOrigin'] as Map<String, Object?>)['specObjectId'],
        'obj_vehicule',
      );
      expect(modelJson['lifecycleStates'], hasLength(2));

      final attrs = (modelJson['attributes'] as List)
          .cast<Map<String, Object?>>();
      expect(attrs, hasLength(3));

      final immatAttr = attrs.firstWhere((a) => a['name'] == 'immatriculation');
      expect(immatAttr['type'], 'string');
      expect(immatAttr['required'], isTrue);
      expect(
        (immatAttr['schemaConstraints'] as Map<String, Object?>)['pattern'],
        r'^[A-Z]{2}-[0-9]{3}-[A-Z]{2}$',
      );

      final loyerAttr = attrs.firstWhere((a) => a['name'] == 'loyerMensuel');
      expect(loyerAttr['type'], 'object');
      final loyerChildren = (loyerAttr['children'] as List)
          .cast<Map<String, Object?>>();
      expect(loyerChildren.map((c) => c['name']).toList(), <String>[
        'amount',
        'currency',
      ]);

      final refVos = (modelJson['referencedValueObjects'] as List)
          .cast<Map<String, Object?>>();
      expect(refVos.map((v) => v['technicalName']).toSet(), <String>{
        'ImmatriculationSiv',
        'Money',
      });
      final moneyRef = refVos.firstWhere((v) => v['technicalName'] == 'Money');
      expect(moneyRef['kind'], 'composite');
      expect(moneyRef['scope'], 'shared');
      expect(moneyRef['usedByAttributes'], <String>['loyerMensuel']);
    });
  });

  group('SpecPatchApplier — auto-baseline et résumé détaillé par objet', () {
    test('réutiliser Vehicule depuis Design (+1 attr.) et Client depuis FEAT-01 (= identique) initialise objectSyncBaselines et détaille le résumé', () {
      final catalog = buildWorkspaceCatalog();
      final project = buildPortfolioProject(
        activeObjects: <BusinessObjectSpec>[
          BusinessObjectSpec(
            id: 'obj_affectation',
            name: 'Affectation',
            technicalName: 'Affectation',
            attributes: <BusinessAttribute>[
              BusinessAttribute(
                id: 'af_1',
                name: 'dateDebut',
                type: BusinessAttributeType.date,
                required: false,
              ),
              BusinessAttribute(
                id: 'af_2',
                name: 'commentaireInterne',
                type: BusinessAttributeType.string,
              ),
            ],
          ),
          BusinessObjectSpec(
            id: 'obj_brouillon',
            name: 'Brouillon temporaire',
            technicalName: 'BrouillonTemp',
          ),
        ],
      );

      final applied = SpecPatchApplier.apply(
        project,
        <String, Object?>{
          'removeBusinessObjectIds': <String>['obj_brouillon'],
          'businessObjects': <Map<String, Object?>>[
            // 1. Vehicule repris de Design (Parc Auto) avec +1 nouvel attribut autonomieKm.
            <String, Object?>{
              'id': 'obj_vehicule',
              'name': 'Véhicule',
              'technicalName': 'Vehicule',
              'aggregateRoot': true,
              'attributes': <Map<String, Object?>>[
                <String, Object?>{
                  'id': 'a_immat',
                  'name': 'immatriculation',
                  'type': 'string',
                  'required': true,
                  'unique': true,
                  'schemaConstraints': <String, Object?>{
                    'pattern': r'^[A-Z]{2}-[0-9]{3}-[A-Z]{2}$',
                  },
                },
                <String, Object?>{
                  'id': 'a_motor',
                  'name': 'motorisation',
                  'type': 'enumeration',
                  'required': true,
                  'enumValues': <String>['thermique', 'hybride', 'electrique'],
                },
                <String, Object?>{
                  'id': 'a_loyer',
                  'name': 'loyerMensuel',
                  'type': 'object',
                  'required': true,
                  'children': <Map<String, Object?>>[
                    <String, Object?>{
                      'id': 'a_loyer_amt',
                      'name': 'amount',
                      'type': 'number',
                      'required': true,
                    },
                    <String, Object?>{
                      'id': 'a_loyer_cur',
                      'name': 'currency',
                      'type': 'string',
                      'required': true,
                    },
                  ],
                },
                <String, Object?>{
                  'id': 'a_auto',
                  'name': 'autonomieKm',
                  'type': 'integer',
                },
              ],
            },
            // 2. Client repris à l'identique de la feature sœur FEAT-01.
            <String, Object?>{
              'id': 'obj_client',
              'name': 'Client',
              'technicalName': 'Client',
              'attributes': <Map<String, Object?>>[
                <String, Object?>{
                  'id': 'new_id_1',
                  'name': 'raisonSociale',
                  'type': 'string',
                  'required': true,
                },
                <String, Object?>{
                  'id': 'new_id_2',
                  'name': 'emailContact',
                  'type': 'email',
                  'required': true,
                },
              ],
            },
            // 3. Affectation déjà présente localement : +1 attr (motif), ~1 attr (dateDebut required: true), -1 attr (commentaireInterne).
            <String, Object?>{
              'id': 'obj_affectation',
              'name': 'Affectation',
              'technicalName': 'Affectation',
              'attributes': <Map<String, Object?>>[
                <String, Object?>{
                  'id': 'af_1',
                  'name': 'dateDebut',
                  'type': 'date',
                  'required': true,
                },
                <String, Object?>{
                  'id': 'af_3',
                  'name': 'motif',
                  'type': 'string',
                  'required': true,
                },
              ],
            },
            // 4. Nouvel objet métier inédit.
            <String, Object?>{
              'id': 'obj_badge',
              'name': 'Badge télépéage',
              'technicalName': 'BadgeTelepeage',
              'attributes': <Map<String, Object?>>[
                <String, Object?>{
                  'id': 'b_1',
                  'name': 'numeroSerie',
                  'type': 'string',
                  'required': true,
                },
              ],
            },
          ],
        },
        domainCatalog: catalog,
        now: fixedNow,
      );

      final activeFeature = applied.project.activeFeature;
      expect(activeFeature.businessObjects, hasLength(4));

      // Vérifie l'auto-seeding de la baseline Design pour Vehicule.
      final vehBaseline = activeFeature.syncBaselineFor('obj_vehicule');
      expect(vehBaseline, isNotNull);
      expect(vehBaseline!.sourceKind, ObjectSyncSourceKind.designDomain);
      expect(vehBaseline.sourceDomainId, 'dom_parc');
      expect(vehBaseline.sourceDomainName, 'Parc Auto');
      expect(vehBaseline.syncedAt, fixedNow);
      expect(vehBaseline.baseObject.id, 'obj_vehicule');
      expect(vehBaseline.baseObject.attributes, hasLength(3));

      // Vérifie l'auto-seeding de la baseline Feature sœur pour Client.
      final clientBaseline = activeFeature.syncBaselineFor('obj_client');
      expect(clientBaseline, isNotNull);
      expect(clientBaseline!.sourceKind, ObjectSyncSourceKind.feature);
      expect(clientBaseline.sourceFeatureId, 'feat_01');
      expect(clientBaseline.sourceFeatureCode, 'FEAT-01');
      expect(clientBaseline.syncedAt, fixedNow);

      // Affectation (déjà locale) et BadgeTelepeage (nouveau) n'ont pas de fausse baseline.
      expect(activeFeature.syncBaselineFor('obj_affectation'), isNull);
      expect(activeFeature.syncBaselineFor('obj_badge'), isNull);

      // Vérifie le résumé enrichi par objet.
      expect(applied.summary, contains('4 objet(s) métier(s)'));
      expect(
        applied.summary,
        contains('Vehicule (réutilisé Design · Parc Auto · Δ +1/~0/-0)'),
      );
      expect(
        applied.summary,
        contains('Client (réutilisé FEAT-01 · = identique)'),
      );
      expect(applied.summary, contains('Affectation (Δ +1/~1/-1 attr.)'));
      expect(applied.summary, contains('BadgeTelepeage (+ nouveau · 1 attr.)'));
      expect(applied.summary, contains('BrouillonTemp (- supprimé)'));

      // Vérifie que la suppression d'un objet synchronisé purge aussi sa baseline.
      final afterRemoval = SpecPatchApplier.apply(
        applied.project,
        const <String, Object?>{
          'removeBusinessObjectIds': <String>['obj_vehicule'],
        },
        domainCatalog: catalog,
        now: fixedNow,
      );
      expect(
        afterRemoval.project.activeFeature.syncBaselineFor('obj_vehicule'),
        isNull,
      );
      expect(afterRemoval.summary, contains('Vehicule (- supprimé)'));
    });

    test('SpecDeltaRecovery.salvageFailedAttempt propage domainCatalog et conserve la baseline Design sur checkpoint partiel', () {
      final catalog = buildWorkspaceCatalog();
      final project = buildPortfolioProject();
      const truncatedJson =
          '{"message":"Reprise Design","specPatch":{"businessObjects":[{"id":"obj_entretienplanifie","name":"Entretien planifié","technicalName":"EntretienPlanifie","attributes":[{"id":"e1","name":"emailGarage","type":"email","required":true}]},{"id":"obj_broken';

      final salvage = SpecDeltaRecovery.salvageFailedAttempt(
        workingProject: project,
        rawResponse: truncatedJson,
        domainCatalog: catalog,
        now: fixedNow,
      );

      expect(salvage.hasCheckpoint, isTrue);
      final baseline = salvage.checkpointProject.activeFeature.syncBaselineFor(
        'obj_entretienplanifie',
      );
      expect(baseline, isNotNull);
      expect(baseline!.sourceKind, ObjectSyncSourceKind.designDomain);
      expect(baseline.sourceDomainName, 'Parc Auto');
    });
  });
}
