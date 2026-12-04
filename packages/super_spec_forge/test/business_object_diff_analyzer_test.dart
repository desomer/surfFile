import 'package:flutter_test/flutter_test.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

void main() {
  final t0 = DateTime.utc(2026, 11, 27, 10, 0);
  final t1 = DateTime.utc(2026, 11, 27, 14, 30);

  BusinessObjectSpec buildReferenceVehicule({
    String id = 'obj_vehicule',
    String agenceRefId = 'obj_agence_v1',
    String partenaireRefId = 'obj_partenaire_v1',
  }) => BusinessObjectSpec(
    id: id,
    name: 'Véhicule',
    technicalName: 'Vehicule',
    description: 'Véhicule du parc automobile.',
    attributes: <BusinessAttribute>[
      BusinessAttribute(
        id: 'attr_id',
        name: 'id',
        type: BusinessAttributeType.uuid,
        required: true,
        unique: true,
      ),
      BusinessAttribute(
        id: 'attr_immat',
        name: 'immatriculation',
        type: BusinessAttributeType.string,
        required: true,
        unique: true,
        description: 'Plaque officielle',
        schemaConstraints: JsonSchemaConstraints(minLength: 7, maxLength: 10),
      ),
      BusinessAttribute(
        id: 'attr_carburant',
        name: 'carburant',
        type: BusinessAttributeType.enumeration,
        required: true,
        enumValues: const <String>['ESSENCE', 'DIESEL', 'ELECTRIQUE'],
      ),
      BusinessAttribute(
        id: 'attr_agence',
        name: 'agenceRattachement',
        type: BusinessAttributeType.reference,
        required: true,
        referenceObjectId: agenceRefId,
      ),
      BusinessAttribute(
        id: 'attr_adresse',
        name: 'adresseStationnement',
        type: BusinessAttributeType.object,
        description: 'Lieu habituel de stationnement',
        children: <BusinessAttribute>[
          BusinessAttribute(
            id: 'attr_rue',
            name: 'rue',
            type: BusinessAttributeType.string,
            required: true,
          ),
          BusinessAttribute(
            id: 'attr_cp',
            name: 'codePostal',
            type: BusinessAttributeType.string,
            required: true,
            schemaConstraints: JsonSchemaConstraints(pattern: r'^\d{5}$'),
          ),
          BusinessAttribute(
            id: 'attr_cedex',
            name: 'cedex',
            type: BusinessAttributeType.string,
          ),
        ],
      ),
      BusinessAttribute(
        id: 'attr_obs_legacy',
        name: 'codeInterneLegacy',
        type: BusinessAttributeType.string,
      ),
    ],
    relations: <BusinessRelation>[
      BusinessRelation(
        id: 'rel_partenaire',
        name: 'partenaire',
        targetObjectId: partenaireRefId,
        cardinality: BusinessRelationCardinality.oneToOne,
        required: true,
      ),
    ],
    lifecycleStates: const <LifecycleState>[
      LifecycleState(name: 'disponible', label: 'Disponible', isInitial: true),
      LifecycleState(name: 'en_location', label: 'En location'),
      LifecycleState(name: 'reforme', label: 'Réformé', isTerminal: true),
    ],
    lifecycleTransitions: const <LifecycleTransition>[
      LifecycleTransition(
        id: 'tr_louer',
        fromState: 'disponible',
        toState: 'en_location',
        trigger: 'louer',
      ),
      LifecycleTransition(
        id: 'tr_reformer',
        fromState: 'disponible',
        toState: 'reforme',
        trigger: 'reformer',
      ),
    ],
  );

  SpecForgeProject buildProjectWithEntities({
    required String projectId,
    required String agenceId,
    required String partenaireId,
    required BusinessObjectSpec vehicule,
  }) => SpecForgeProject(
    id: projectId,
    name: 'Projet Test',
    initialIdea: 'Gestion de flotte',
    createdAt: t0,
    updatedAt: t1,
    businessObjects: <BusinessObjectSpec>[
      BusinessObjectSpec(id: agenceId, name: 'Agence', technicalName: 'Agence'),
      BusinessObjectSpec(
        id: partenaireId,
        name: 'Partenaire',
        technicalName: 'Partenaire',
      ),
      BusinessObjectSpec(
        id: 'obj_depot',
        name: 'Dépôt logistique',
        technicalName: 'DepotLogistique',
      ),
      vehicule,
    ],
  );

  group('BusinessObjectDiffAnalyzer.compareObjects', () {
    test('reconnaît deux objets identiques (=) même lorsque les IDs internes de références diffèrent', () {
      final refVehicule = buildReferenceVehicule(
        id: 'obj_veh_v1',
        agenceRefId: 'obj_agence_v1',
        partenaireRefId: 'obj_partenaire_v1',
      );
      final curVehicule = buildReferenceVehicule(
        id: 'obj_veh_v2',
        agenceRefId: 'obj_agence_v2',
        partenaireRefId: 'obj_partenaire_v2',
      );

      final refProject = buildProjectWithEntities(
        projectId: 'proj_ref',
        agenceId: 'obj_agence_v1',
        partenaireId: 'obj_partenaire_v1',
        vehicule: refVehicule,
      );
      final curProject = buildProjectWithEntities(
        projectId: 'proj_cur',
        agenceId: 'obj_agence_v2',
        partenaireId: 'obj_partenaire_v2',
        vehicule: curVehicule,
      );

      final target = ObjectDiffReferenceTarget(
        key: 'feature:feat_1:obj_veh_v1',
        kind: ObjectDiffReferenceKind.siblingFeature,
        label: 'FEAT-01 · Parc véhicules',
        shortBadgePrefix: 'FEAT-01',
        featureId: SpecFeatureSpec.defaultFeatureId,
        featureCode: 'FEAT-01',
        featureStatus: SpecPortfolioStatus.validated,
        referenceObject: refVehicule,
      );

      final report = BusinessObjectDiffAnalyzer.compareObjects(
        current: curVehicule,
        target: target,
        currentProject: curProject,
        referenceProject: refProject,
      );

      expect(report.isIdentical, isTrue);
      expect(report.addedCount, 0);
      expect(report.modifiedCount, 0);
      expect(report.removedCount, 0);
      expect(report.compactDeltaLabel, '=');
      expect(report.detailedDeltaLabel, 'Identique');
      expect(report.removedAttributes, isEmpty);
      expect(target.isValidatedFeature, isTrue);

      final immatEntry = report.entryForAttributePath(const <String>[
        'attr_immat',
      ]);
      expect(immatEntry, isNotNull);
      expect(immatEntry!.kind, AttributeDiffKind.unchanged);
      expect(immatEntry.typeSummary, 'string!');
      expect(immatEntry.tooltipSummary, 'Identique à la référence');

      final cpEntry = report.entryForAttributePath(const <String>[
        'attr_adresse',
        'attr_cp',
      ]);
      expect(cpEntry, isNotNull);
      expect(cpEntry!.displayPath, 'adresseStationnement.codePostal');
      expect(cpEntry.kind, AttributeDiffKind.unchanged);
    });

    test('calcule précisément les attributs ajoutés (+), modifiés (~) et non repris (-) à la racine et dans les sous-objets', () {
      final refVehicule = buildReferenceVehicule();
      final curVehicule = BusinessObjectSpec(
        id: 'obj_vehicule',
        name: 'Véhicule',
        technicalName: 'Vehicule',
        description: 'Véhicule du parc automobile.',
        attributes: <BusinessAttribute>[
          BusinessAttribute(
            id: 'attr_id',
            name: 'id',
            type: BusinessAttributeType.uuid,
            required: true,
            unique: true,
          ),
          // Modifié : Type (string -> integer), Obligatoire (oui -> non), Contraintes JSON Schema, Description
          BusinessAttribute(
            id: 'attr_immat',
            name: 'immatriculation',
            type: BusinessAttributeType.integer,
            required: false,
            unique: true,
            description: 'Identifiant numérique interne',
            schemaConstraints: JsonSchemaConstraints(
              minimum: 1000,
              maximum: 999999,
            ),
          ),
          // Modifié : Énumération
          BusinessAttribute(
            id: 'attr_carburant',
            name: 'carburant',
            type: BusinessAttributeType.enumeration,
            required: true,
            enumValues: const <String>[
              'ESSENCE',
              'DIESEL',
              'ELECTRIQUE',
              'HYDROGENE',
            ],
          ),
          // Modifié : Cible de référence (Agence -> DepotLogistique)
          BusinessAttribute(
            id: 'attr_agence',
            name: 'agenceRattachement',
            type: BusinessAttributeType.reference,
            required: true,
            referenceObjectId: 'obj_depot',
          ),
          // Sous-objet non modifié directement mais avec enfants modifiés/ajoutés/retirés (cedex retiré)
          BusinessAttribute(
            id: 'attr_adresse',
            name: 'adresseStationnement',
            type: BusinessAttributeType.object,
            description: 'Lieu habituel de stationnement',
            children: <BusinessAttribute>[
              BusinessAttribute(
                id: 'attr_rue',
                name: 'rue',
                type: BusinessAttributeType.string,
                required: true,
              ),
              // Modifié : Contraintes JSON Schema
              BusinessAttribute(
                id: 'attr_cp',
                name: 'codePostal',
                type: BusinessAttributeType.string,
                required: true,
                schemaConstraints: JsonSchemaConstraints(
                  pattern: r'^[0-9A-B]{5}$',
                ),
              ),
              // Ajouté dans sous-objet
              BusinessAttribute(
                id: 'attr_batiment',
                name: 'batiment',
                type: BusinessAttributeType.string,
              ),
            ],
          ),
          // Ajouté à la racine (tableau de nombres)
          BusinessAttribute(
            id: 'attr_releves',
            name: 'relevesKm',
            type: BusinessAttributeType.number,
            isArray: true,
            estimatedMaxRows: 50,
          ),
          // Note : attr_obs_legacy (codeInterneLegacy) est non repris !
        ],
        relations: refVehicule.relations,
        lifecycleStates: refVehicule.lifecycleStates,
        lifecycleTransitions: refVehicule.lifecycleTransitions,
      );

      final project = buildProjectWithEntities(
        projectId: 'proj_1',
        agenceId: 'obj_agence_v1',
        partenaireId: 'obj_partenaire_v1',
        vehicule: curVehicule,
      );
      final refProject = buildProjectWithEntities(
        projectId: 'proj_1',
        agenceId: 'obj_agence_v1',
        partenaireId: 'obj_partenaire_v1',
        vehicule: refVehicule,
      );

      final target = ObjectDiffReferenceTarget(
        key: 'baseline:obj_vehicule',
        kind: ObjectDiffReferenceKind.syncBaseline,
        label: 'Baseline · FEAT-01',
        shortBadgePrefix: 'Sync',
        syncedAt: t0,
        referenceObject: refVehicule,
      );

      final report = BusinessObjectDiffAnalyzer.compareObjects(
        current: curVehicule,
        target: target,
        currentProject: project,
        referenceProject: refProject,
      );

      expect(report.isIdentical, isFalse);
      // +2 ajouts : batiment (enfant) + relevesKm (racine)
      expect(report.addedCount, 2);
      // ~4 modifiés : immatriculation, carburant, agenceRattachement, adresseStationnement.codePostal
      // (adresseStationnement lui-même n'est PAS compté deux fois !)
      expect(report.modifiedCount, 4);
      // -2 non repris : adresseStationnement.cedex + codeInterneLegacy
      expect(report.removedCount, 2);
      expect(report.compactDeltaLabel, 'Δ +2 · ~4 · -2');
      expect(
        report.detailedDeltaLabel,
        '+2 ajout(s), ~4 modifié(s), -2 non repris',
      );

      // Vérification détaillée de `immatriculation`
      final immat = report.entryForAttributePath(const <String>['attr_immat'])!;
      expect(immat.kind, AttributeDiffKind.modified);
      expect(
        immat.propertyDiffs.map((d) => d.propertyLabel).toList(),
        equals(const <String>[
          'Type',
          'Obligatoire',
          'Contraintes JSON Schema',
          'Description',
        ]),
      );
      final typeDiff = immat.propertyDiffs.firstWhere(
        (d) => d.propertyLabel == 'Type',
      );
      expect(typeDiff.beforeValue, 'string');
      expect(typeDiff.afterValue, 'integer');
      expect(typeDiff.isContractual, isTrue);

      final reqDiff = immat.propertyDiffs.firstWhere(
        (d) => d.propertyLabel == 'Obligatoire',
      );
      expect(reqDiff.beforeValue, 'oui');
      expect(reqDiff.afterValue, 'non');
      expect(reqDiff.isContractual, isTrue);

      final schemaDiff = immat.propertyDiffs.firstWhere(
        (d) => d.propertyLabel == 'Contraintes JSON Schema',
      );
      expect(schemaDiff.beforeValue, 'minLen: 7 · maxLen: 10');
      expect(schemaDiff.afterValue, 'min: 1000 · max: 999999');
      expect(schemaDiff.isContractual, isTrue);

      final descDiff = immat.propertyDiffs.firstWhere(
        (d) => d.propertyLabel == 'Description',
      );
      expect(descDiff.isContractual, isFalse);
      expect(
        immat.tooltipSummary,
        startsWith('Modifié : Type (string → integer)'),
      );

      // Vérification de `carburant` (enumValues)
      final carb = report.entryForAttributePath(const <String>[
        'attr_carburant',
      ])!;
      expect(carb.kind, AttributeDiffKind.modified);
      expect(carb.propertyDiffs.single.propertyLabel, 'Énumération');
      expect(
        carb.propertyDiffs.single.beforeValue,
        'ESSENCE, DIESEL, ELECTRIQUE',
      );
      expect(
        carb.propertyDiffs.single.afterValue,
        'ESSENCE, DIESEL, ELECTRIQUE, HYDROGENE',
      );

      // Vérification de `agenceRattachement` (cible de référence)
      final agence = report.entryForAttributePath(const <String>[
        'attr_agence',
      ])!;
      expect(agence.kind, AttributeDiffKind.modified);
      expect(agence.propertyDiffs.single.propertyLabel, 'Cible de référence');
      expect(agence.propertyDiffs.single.beforeValue, 'Agence');
      expect(agence.propertyDiffs.single.afterValue, 'DepotLogistique');

      // Vérification du sous-objet `adresseStationnement` et de ses enfants
      final adresse = report.entryForAttributePath(const <String>[
        'attr_adresse',
      ])!;
      expect(adresse.kind, AttributeDiffKind.unchanged);
      expect(adresse.typeSummary, 'Sous-objet');
      expect(adresse.hasSubtreeChanges, isTrue);
      expect(
        adresse.tooltipSummary,
        'Sous-objet dont des champs enfants ont été modifiés',
      );

      final batiment = report.entryForAttributePath(const <String>[
        'attr_adresse',
        'attr_batiment',
      ])!;
      expect(batiment.kind, AttributeDiffKind.added);
      expect(
        batiment.tooltipSummary,
        'Nouvel attribut ajouté dans cette feature',
      );

      final releves = report.entryForAttributePath(const <String>[
        'attr_releves',
      ])!;
      expect(releves.kind, AttributeDiffKind.added);
      expect(releves.typeSummary, 'number[]');

      // Vérification de la liste aplatie `removedAttributes`
      final removedPaths = report.removedAttributes
          .map((e) => e.displayPath)
          .toList();
      expect(
        removedPaths,
        equals(const <String>[
          'adresseStationnement.cedex',
          'codeInterneLegacy',
        ]),
      );
      for (final rem in report.removedAttributes) {
        expect(rem.currentAttributePath, isEmpty);
        expect(rem.kind, AttributeDiffKind.removed);
      }
    });

    test('détecte les écarts de métadonnées, de relations et de cycle de vie (états & transitions)', () {
      final refVehicule = buildReferenceVehicule();
      final curVehicule = refVehicule.copyWith(
        description: 'Description enrichie pour la télémétrie.',
        relations: <BusinessRelation>[
          // Cardinalité modifiée (1:1 -> 1:N)
          const BusinessRelation(
            id: 'rel_partenaire',
            name: 'partenaire',
            targetObjectId: 'obj_partenaire_v1',
            cardinality: BusinessRelationCardinality.oneToMany,
            required: true,
          ),
          // Nouvelle relation
          const BusinessRelation(
            id: 'rel_contrat',
            name: 'contratsAssurance',
            targetObjectId: 'obj_agence_v1',
            cardinality: BusinessRelationCardinality.manyToMany,
          ),
        ],
        lifecycleStates: const <LifecycleState>[
          LifecycleState(
            name: 'disponible',
            label: 'Prêt au départ', // libellé modifié
            isInitial: true,
          ),
          LifecycleState(name: 'en_location', label: 'En location'),
          LifecycleState(name: 'en_maintenance', label: 'En maintenance'),
          // 'reforme' non repris
        ],
        lifecycleTransitions: const <LifecycleTransition>[
          LifecycleTransition(
            id: 'tr_louer',
            fromState: 'disponible',
            toState: 'en_location',
            trigger: 'signerContrat', // déclencheur modifié
          ),
          LifecycleTransition(
            id: 'tr_maintenir',
            fromState: 'en_location',
            toState: 'en_maintenance',
            trigger: 'signalerPanne',
          ),
          // 'tr_reformer' non reprise
        ],
      );

      final target = ObjectDiffReferenceTarget(
        key: 'baseline:obj_vehicule',
        kind: ObjectDiffReferenceKind.syncBaseline,
        label: 'Baseline · FEAT-01',
        shortBadgePrefix: 'Sync',
        referenceObject: refVehicule,
      );

      final report = BusinessObjectDiffAnalyzer.compareObjects(
        current: curVehicule,
        target: target,
      );

      expect(report.isIdentical, isFalse);
      expect(report.addedCount, 0);
      expect(report.modifiedCount, 0);
      expect(report.removedCount, 0);
      expect(report.compactDeltaLabel, 'Δ métadonnées');
      expect(report.metadataDiffs.single.propertyLabel, 'Description');
      expect(report.metadataDiffs.single.isContractual, isFalse);

      expect(
        report.relations.map((r) => (r.name, r.kind)).toList(),
        equals(const <(String, AttributeDiffKind)>[
          ('partenaire', AttributeDiffKind.modified),
          ('contratsAssurance', AttributeDiffKind.added),
        ]),
      );

      final states = report.lifecycle
          .where((l) => l.itemKind == 'État')
          .toList();
      expect(
        states.map((s) => (s.name, s.kind)).toList(),
        equals(const <(String, AttributeDiffKind)>[
          ('disponible', AttributeDiffKind.modified),
          ('en_location', AttributeDiffKind.unchanged),
          ('en_maintenance', AttributeDiffKind.added),
          ('reforme', AttributeDiffKind.removed),
        ]),
      );

      final transitions = report.lifecycle
          .where((l) => l.itemKind == 'Transition')
          .toList();
      expect(
        transitions.map((t) => (t.name, t.kind)).toList(),
        equals(const <(String, AttributeDiffKind)>[
          ('disponible → en_location', AttributeDiffKind.modified),
          ('en_location → en_maintenance', AttributeDiffKind.added),
          ('disponible → reforme', AttributeDiffKind.removed),
        ]),
      );
    });
  });

  group('BusinessObjectDiffAnalyzer.analyzeObject & analyzeActiveFeature', () {
    test('résout simultanément syncBaseline, siblingFeature et designDomain actif (avec Value Objects scalaires & composites sans faux diff VO)', () {
      // 1. Value Objects du domaine Design `Parc Auto` (scalaire + composite).
      final voImmatriculation = ValueObjectSpec(
        id: 'vo_immat',
        technicalName: 'ImmatriculationSiv',
        name: 'Immatriculation SIV',
        kind: ValueObjectKind.scalar,
        primitiveType: BusinessAttributeType.string,
        schemaConstraints: JsonSchemaConstraints(minLength: 7, maxLength: 10),
      );
      final voMontantLoyer = ValueObjectSpec(
        id: 'vo_montant',
        technicalName: 'MontantMonetaire',
        name: 'Montant monétaire',
        kind: ValueObjectKind.composite,
        fields: <BusinessAttribute>[
          BusinessAttribute(
            id: 'f_valeur',
            name: 'valeur',
            type: BusinessAttributeType.number,
            required: true,
          ),
          BusinessAttribute(
            id: 'f_devise',
            name: 'devise',
            type: BusinessAttributeType.enumeration,
            required: true,
            enumValues: const <String>['EUR', 'USD'],
          ),
        ],
      );

      // 2. Domaine Design `Parc Auto` contenant `Agence` et `Vehicule` typé avec ces VOs.
      var contracts = DomainContracts.parse(
        'models:\n  Agence: model\n  Vehicule: model\n',
      );
      final agenceEntry = SpecDesignPromoter.findExistingEntry(
        contracts,
        'Agence',
      )!;
      final vehiculeEntry = SpecDesignPromoter.findExistingEntry(
        contracts,
        'Vehicule',
      )!;

      contracts = contracts.edit(
        vehiculeEntry,
        'model',
        ContractDetails(
          title: 'Véhicule',
          version: '1.2.0',
          specOrigin: SpecOriginBaseline(
            projectId: 'proj_flotte',
            projectName: 'Flotte Auto',
            featureId: 'feat_01',
            featureCode: 'FEAT-01',
            specObjectId: 'obj_vehicule',
            promotedAt: t0,
            baseSpecObject: BusinessObjectSpec(
              id: 'obj_vehicule',
              name: 'Véhicule',
              technicalName: 'Vehicule',
            ),
          ),
        ),
      );

      final designVehiculeModel = BusinessObjectSpec(
        id: vehiculeEntry.id,
        name: 'Véhicule',
        technicalName: 'Vehicule',
        description: 'Véhicule du parc automobile.',
        attributes: <BusinessAttribute>[
          BusinessAttribute(
            id: 'attr_id',
            name: 'id',
            type: BusinessAttributeType.uuid,
            required: true,
            unique: true,
          ),
          BusinessAttribute(
            id: 'attr_immat',
            name: 'immatriculation',
            type: BusinessAttributeType.valueObject,
            valueObjectId: voImmatriculation.id,
            required: true,
            description: 'Plaque SIV',
          ),
          BusinessAttribute(
            id: 'attr_loyer',
            name: 'loyerMensuel',
            type: BusinessAttributeType.valueObject,
            valueObjectId: voMontantLoyer.id,
            required: true,
            description: 'Mensualité HT',
          ),
          BusinessAttribute(
            id: 'attr_agence',
            name: 'agence',
            type: BusinessAttributeType.reference,
            referenceObjectId: agenceEntry.id,
            required: true,
          ),
        ],
      );
      contracts = contracts.withModel(
        vehiculeEntry.id,
        object: designVehiculeModel,
      );

      final activeDomain = FunctionalDomain(
        id: 'dom_parc_auto',
        domainCode: 'parc-auto',
        name: 'Parc Auto',
        isActive: true,
        contracts: contracts,
        valueObjects: <ValueObjectSpec>[voImmatriculation, voMontantLoyer],
      );
      final inactiveDomain = FunctionalDomain(
        id: 'dom_archive',
        domainCode: 'parc-legacy',
        name: 'Parc Legacy',
        isActive: false,
        contracts: contracts,
        valueObjects: <ValueObjectSpec>[voImmatriculation, voMontantLoyer],
      );
      final catalog = DomainCatalog(
        domains: <FunctionalDomain>[activeDomain, inactiveDomain],
      );

      // 3. Modèle Spec équivalent au modèle Design (sans marqueurs `(VO: ...)` dans les descriptions).
      BusinessObjectSpec buildSpecVehicule({
        required String agenceObjId,
        bool includeGpsTracker = false,
      }) => BusinessObjectSpec(
        id: 'obj_vehicule',
        name: 'Véhicule',
        technicalName: 'Vehicule',
        description: 'Véhicule du parc automobile.',
        attributes: <BusinessAttribute>[
          BusinessAttribute(
            id: 'attr_id',
            name: 'id',
            type: BusinessAttributeType.uuid,
            required: true,
            unique: true,
          ),
          BusinessAttribute(
            id: 'attr_immat',
            name: 'immatriculation',
            type: BusinessAttributeType.string,
            required: true,
            description: 'Plaque SIV',
            schemaConstraints: JsonSchemaConstraints(
              minLength: 7,
              maxLength: 10,
            ),
          ),
          BusinessAttribute(
            id: 'attr_loyer',
            name: 'loyerMensuel',
            type: BusinessAttributeType.object,
            required: true,
            description: 'Mensualité HT',
            children: <BusinessAttribute>[
              BusinessAttribute(
                id: 'spec_valeur',
                name: 'valeur',
                type: BusinessAttributeType.number,
                required: true,
              ),
              BusinessAttribute(
                id: 'spec_devise',
                name: 'devise',
                type: BusinessAttributeType.enumeration,
                required: true,
                enumValues: const <String>['EUR', 'USD'],
              ),
            ],
          ),
          BusinessAttribute(
            id: 'attr_agence',
            name: 'agence',
            type: BusinessAttributeType.reference,
            referenceObjectId: agenceObjId,
            required: true,
          ),
          if (includeGpsTracker)
            BusinessAttribute(
              id: 'attr_gps_id',
              name: 'boitierGpsId',
              type: BusinessAttributeType.string,
              required: true,
            ),
        ],
      );

      // FEAT-01 (validée) : possède Agence (`obj_ag_f1`) + Vehicule identique à Design `Parc Auto`.
      final feat01Vehicule = buildSpecVehicule(agenceObjId: 'obj_ag_f1');
      final feat01 = SpecFeatureSpec(
        id: 'feat_01',
        code: 'FEAT-01',
        name: 'Parc véhicules',
        status: SpecPortfolioStatus.validated,
        businessObjects: <BusinessObjectSpec>[
          BusinessObjectSpec(
            id: 'obj_ag_f1',
            name: 'Agence',
            technicalName: 'Agence',
          ),
          feat01Vehicule,
        ],
      );

      // FEAT-02 (active, en cours) : synchronisée depuis FEAT-01 puis enrichie de `boitierGpsId`.
      final feat02BaselineObj = buildSpecVehicule(agenceObjId: 'obj_ag_f2');
      final feat02Vehicule = buildSpecVehicule(
        agenceObjId: 'obj_ag_f2',
        includeGpsTracker: true,
      );
      final feat02 = SpecFeatureSpec(
        id: 'feat_02',
        code: 'FEAT-02',
        name: 'Télématique GPS',
        status: SpecPortfolioStatus.inProgress,
        businessObjects: <BusinessObjectSpec>[
          BusinessObjectSpec(
            id: 'obj_ag_f2',
            name: 'Agence',
            technicalName: 'Agence',
          ),
          feat02Vehicule,
        ],
        objectSyncBaselines: <String, FeatureObjectSyncBaseline>{
          'obj_vehicule': FeatureObjectSyncBaseline(
            objectId: 'obj_vehicule',
            sourceKind: ObjectSyncSourceKind.feature,
            sourceFeatureId: 'feat_01',
            sourceFeatureCode: 'FEAT-01',
            sourceFeatureName: 'Parc véhicules',
            syncedAt: t0,
            baseObject: feat02BaselineObj,
          ),
        },
      );

      // FEAT-03 (archivée) : doit être ignorée des cibles sœurs.
      final feat03Archived = SpecFeatureSpec(
        id: 'feat_03',
        code: 'FEAT-03',
        name: 'Ancienne expérimentation',
        status: SpecPortfolioStatus.archived,
        businessObjects: <BusinessObjectSpec>[feat01Vehicule],
      );

      final projectOnFeat01 = SpecForgeProject(
        id: 'proj_flotte',
        name: 'Flotte Auto',
        initialIdea: 'Gestion de flotte connectée',
        createdAt: t0,
        updatedAt: t1,
        initiatives: <SpecInitiative>[
          SpecInitiative(
            id: 'init_1',
            code: 'INIT-01',
            name: 'Socle Parc',
            features: <SpecFeatureSpec>[feat01, feat02, feat03Archived],
          ),
        ],
        activeFeatureId: 'feat_01',
      );

      // A. Analyse de FEAT-01 face à Design `Parc Auto` :
      // Doit être strictement identique (`=`) sans faux diff `(VO: ...)` ni `(VO composite: ...)` !
      final feat01Bundle = BusinessObjectDiffAnalyzer.analyzeObject(
        project: projectOnFeat01,
        object: feat01Vehicule,
        featureId: 'feat_01',
        domainCatalog: catalog,
      );
      expect(feat01Bundle.hasAnyReference, isTrue);
      // Pas de syncBaseline sur FEAT-01 : cibles disponibles = FEAT-02 (sœur) + Design Parc Auto (domaine actif uniquement)
      expect(feat01Bundle.designDomainReports.length, 1);
      final feat01VsDesign = feat01Bundle.designDomainReports.single;
      expect(feat01VsDesign.target.label, 'Design · Parc Auto');
      expect(feat01VsDesign.target.shortBadgePrefix, 'Design · Parc Auto');
      expect(feat01VsDesign.target.designContractType, 'model');
      expect(feat01VsDesign.isIdentical, isTrue);
      expect(feat01VsDesign.compactDeltaLabel, '=');
      expect(feat01VsDesign.detailedDeltaLabel, 'Identique');

      // B. Analyse complète de la Feature active FEAT-02 (`analyzeActiveFeature`) :
      // Doit exposer les 3 sources : syncBaseline, siblingFeature(FEAT-01), designDomain(Parc Auto) !
      final projectOnFeat02 = projectOnFeat01.selectFeature('feat_02');
      final activeBundles = BusinessObjectDiffAnalyzer.analyzeActiveFeature(
        project: projectOnFeat02,
        domainCatalog: catalog,
      );

      expect(
        activeBundles.keys,
        containsAll(const <String>['obj_ag_f2', 'obj_vehicule']),
      );

      final vehiculeBundle = activeBundles['obj_vehicule']!;
      expect(vehiculeBundle.availableTargets.length, 3);
      expect(
        vehiculeBundle.availableTargets.map((t) => t.kind).toList(),
        equals(const <ObjectDiffReferenceKind>[
          ObjectDiffReferenceKind.syncBaseline,
          ObjectDiffReferenceKind.siblingFeature,
          ObjectDiffReferenceKind.designDomain,
        ]),
      );

      // Cible principale : `syncBaseline` (`Baseline · FEAT-01`)
      expect(
        vehiculeBundle.primaryTarget?.kind,
        ObjectDiffReferenceKind.syncBaseline,
      );
      expect(vehiculeBundle.primaryTarget?.label, 'Baseline · FEAT-01');
      expect(vehiculeBundle.primaryTarget?.shortBadgePrefix, 'Sync');

      // Les 3 rapports (syncBaseline, FEAT-01, Design · Parc Auto) détectent uniquement `+1` (`boitierGpsId`) !
      for (final report in <BusinessObjectDiffReport>[
        vehiculeBundle.syncBaselineReport!,
        vehiculeBundle.siblingFeatureReports.single,
        vehiculeBundle.designDomainReports.single,
      ]) {
        expect(report.isIdentical, isFalse);
        expect(report.addedCount, 1);
        expect(report.modifiedCount, 0);
        expect(report.removedCount, 0);
        expect(report.compactDeltaLabel, 'Δ +1');
        final gpsEntry = report.entryForAttributePath(const <String>[
          'attr_gps_id',
        ]);
        expect(gpsEntry, isNotNull);
        expect(gpsEntry!.kind, AttributeDiffKind.added);
        expect(gpsEntry.name, 'boitierGpsId');
      }

      // Vérification de la priorité `validatedSibling` lorsqu'il n'y a pas de `syncBaseline` :
      // Sur `Agence` (`obj_ag_f2`), FEAT-01 est validée -> `primaryTarget` doit être FEAT-01 !
      final agenceBundle = activeBundles['obj_ag_f2']!;
      expect(
        agenceBundle.primaryTarget?.kind,
        ObjectDiffReferenceKind.siblingFeature,
      );
      expect(agenceBundle.primaryTarget?.featureCode, 'FEAT-01');
      expect(agenceBundle.primaryTarget?.isValidatedFeature, isTrue);
      expect(agenceBundle.primaryReport?.isIdentical, isTrue);
    });

    test('gère sans faux positif un aller-retour réel SpecDesignPromoter.promote puis FeatureObjectSyncEngine.executeSync', () {
      final fournisseur = BusinessObjectSpec(
        id: 'obj_fournisseur',
        name: 'Fournisseur leasing',
        technicalName: 'FournisseurLeasing',
        attributes: <BusinessAttribute>[
          BusinessAttribute(
            id: 'attr_four_id',
            name: 'id',
            type: BusinessAttributeType.integer,
            required: true,
            unique: true,
          ),
        ],
      );
      final vehiculeSpec = BusinessObjectSpec(
        id: 'obj_vehicule',
        name: 'Véhicule',
        technicalName: 'Vehicule',
        description: 'Véhicule géré',
        attributes: <BusinessAttribute>[
          BusinessAttribute(
            id: 'attr_v_id',
            name: 'id',
            type: BusinessAttributeType.uuid,
            required: true,
            unique: true,
          ),
          // Référence externe non promue dans le domaine cible -> convertie en entier scalaire côté Design
          BusinessAttribute(
            id: 'attr_v_four',
            name: 'fournisseur',
            type: BusinessAttributeType.reference,
            referenceObjectId: 'obj_fournisseur',
            required: true,
            description: 'Loueur principal',
          ),
        ],
        relations: const <BusinessRelation>[
          BusinessRelation(
            id: 'rel_sinistres',
            name: 'sinistres',
            targetObjectId: 'obj_fournisseur',
            cardinality: BusinessRelationCardinality.oneToMany,
          ),
        ],
      );

      final feat1 = SpecFeatureSpec(
        id: 'feat_1',
        code: 'FEAT-01',
        name: 'Socle',
        status: SpecPortfolioStatus.validated,
        businessObjects: <BusinessObjectSpec>[fournisseur, vehiculeSpec],
      );
      final feat2 = SpecFeatureSpec(
        id: 'feat_2',
        code: 'FEAT-02',
        name: 'Facturation',
        status: SpecPortfolioStatus.inProgress,
      );
      final initialProject = SpecForgeProject(
        id: 'proj_roundtrip',
        name: 'Roundtrip',
        initialIdea: 'Test aller-retour',
        createdAt: t0,
        updatedAt: t0,
        initiatives: <SpecInitiative>[
          SpecInitiative(
            id: 'init_rt',
            code: 'INIT-01',
            name: 'Initiative',
            features: <SpecFeatureSpec>[feat1, feat2],
          ),
        ],
        activeFeatureId: 'feat_1',
      );

      final initialCatalog = DomainCatalog(
        domains: const <FunctionalDomain>[
          FunctionalDomain(
            id: 'dom_flotte',
            domainCode: 'flotte',
            name: 'Flotte',
          ),
        ],
      );

      // 1. Promotion de `Vehicule` seul vers le domaine Design `Flotte`.
      final promo = SpecDesignPromoter.promote(
        project: initialProject,
        catalog: initialCatalog,
        choices: const <ObjectPromotionChoice>[
          ObjectPromotionChoice(
            objectId: 'obj_vehicule',
            domainId: 'dom_flotte',
            contractType: 'model',
          ),
        ],
        now: t0,
      );

      // FEAT-01 face à `Design · Flotte` fraîchement promu doit être `=` (aucun faux diff de référence externe ni de relation matérialisée).
      final feat1Bundle = BusinessObjectDiffAnalyzer.analyzeObject(
        project: initialProject,
        object: vehiculeSpec,
        featureId: 'feat_1',
        domainCatalog: promo.updatedCatalog,
      );
      expect(feat1Bundle.designDomainReports.single.isIdentical, isTrue);
      expect(feat1Bundle.designDomainReports.single.compactDeltaLabel, '=');

      // 2. Import de `Vehicule` depuis `Design · Flotte` vers `FEAT-02`.
      final candidates = FeatureObjectSyncEngine.listCandidatesFromDesignDomain(
        domain: promo.updatedCatalog.domains.single,
        catalog: promo.updatedCatalog,
        project: initialProject,
      );
      final syncRes = FeatureObjectSyncEngine.executeSync(
        project: initialProject.selectFeature('feat_2'),
        targetFeatureId: 'feat_2',
        catalog: promo.updatedCatalog,
        choices: <FeatureObjectSyncChoice>[candidates.single.toChoice()],
        now: t1,
      );

      final importedVehicule = syncRes.updatedProject.businessObjects.single;
      final feat2Bundle = BusinessObjectDiffAnalyzer.analyzeObject(
        project: syncRes.updatedProject,
        object: importedVehicule,
        featureId: 'feat_2',
        domainCatalog: promo.updatedCatalog,
      );
      expect(feat2Bundle.syncBaselineReport?.isIdentical, isTrue);
      expect(feat2Bundle.designDomainReports.single.isIdentical, isTrue);
    });

    test('reconnaît sans faux positif une relation Design convertie en attribut scalaire lors d’un import Design → Spec et bascule primaryTarget sur la cible live si celle-ci dérive après sync', () {
      var contracts = DomainContracts.parse(
        'models:\n  FournisseurLeasing: model\n  Vehicule: model\n',
      );
      final fournisseurEntry = SpecDesignPromoter.findExistingEntry(
        contracts,
        'FournisseurLeasing',
      )!;
      final vehiculeEntry = SpecDesignPromoter.findExistingEntry(
        contracts,
        'Vehicule',
      )!;

      contracts = contracts.withModel(
        fournisseurEntry.id,
        object: BusinessObjectSpec(
          id: fournisseurEntry.id,
          name: 'Fournisseur leasing',
          technicalName: 'FournisseurLeasing',
          attributes: <BusinessAttribute>[
            BusinessAttribute(
              id: 'attr_four_id',
              name: 'id',
              type: BusinessAttributeType.integer,
              required: true,
              unique: true,
            ),
          ],
        ),
      );
      contracts = contracts.withModel(
        vehiculeEntry.id,
        object: BusinessObjectSpec(
          id: vehiculeEntry.id,
          name: 'Véhicule',
          technicalName: 'Vehicule',
          attributes: <BusinessAttribute>[
            BusinessAttribute(
              id: 'attr_v_id',
              name: 'id',
              type: BusinessAttributeType.uuid,
              required: true,
              unique: true,
            ),
            BusinessAttribute(
              id: 'attr_v_four_ref',
              name: 'fournisseurPrincipal',
              type: BusinessAttributeType.reference,
              referenceObjectId: fournisseurEntry.id,
              required: true,
            ),
          ],
          relations: <BusinessRelation>[
            BusinessRelation(
              id: 'rel_contrat_leasing',
              name: 'contratsLeasing',
              targetObjectId: fournisseurEntry.id,
              cardinality: BusinessRelationCardinality.oneToMany,
              required: false,
            ),
          ],
        ),
      );

      final catalog = DomainCatalog(
        domains: <FunctionalDomain>[
          FunctionalDomain(
            id: 'dom_parc',
            domainCode: 'parc',
            name: 'Parc',
            isActive: true,
            contracts: contracts,
          ),
        ],
      );

      final emptyProject = SpecForgeProject(
        id: 'proj_d2s',
        name: 'DesignToSpec',
        initialIdea: 'Import Design',
        createdAt: t0,
        updatedAt: t0,
      );

      // Import uniquement de Vehicule (sans FournisseurLeasing) -> la relation et
      // la référence sont converties en attributs scalaires avec note externe.
      final candidates = FeatureObjectSyncEngine.listCandidatesFromDesignDomain(
        domain: catalog.domains.single,
        catalog: catalog,
        project: emptyProject,
      );
      final vehCandidate = candidates.firstWhere(
        (c) => c.rawObject.technicalName == 'Vehicule',
      );
      final syncRes = FeatureObjectSyncEngine.executeSync(
        project: emptyProject,
        catalog: catalog,
        choices: <FeatureObjectSyncChoice>[vehCandidate.toChoice()],
        now: t0,
      );

      final importedVehicule = syncRes.updatedProject.businessObjects.single;
      final bundle = BusinessObjectDiffAnalyzer.analyzeObject(
        project: syncRes.updatedProject,
        object: importedVehicule,
        domainCatalog: catalog,
      );
      expect(bundle.designDomainReports.single.isIdentical, isTrue);
      expect(bundle.designDomainReports.single.compactDeltaLabel, '=');
      expect(bundle.primaryTarget?.kind, ObjectDiffReferenceKind.syncBaseline);

      // Si le domaine Design évolue ensuite (ajout d'un attribut `poidsKg`),
      // primaryTarget doit basculer sur la cible Design live au lieu du snapshot obsolète.
      final evolvedDesignVeh = contracts
          .objectFor(vehiculeEntry)
          .copyWith(
            attributes: <BusinessAttribute>[
              ...contracts.objectFor(vehiculeEntry).attributes,
              BusinessAttribute(
                id: 'attr_v_poids',
                name: 'poidsKg',
                type: BusinessAttributeType.integer,
              ),
            ],
          );
      final evolvedCatalog = catalog.copyWith(
        domains: <FunctionalDomain>[
          catalog.domains.single.copyWith(
            contracts: contracts.withModel(
              vehiculeEntry.id,
              object: evolvedDesignVeh,
            ),
          ),
        ],
      );
      final driftedBundle = BusinessObjectDiffAnalyzer.analyzeObject(
        project: syncRes.updatedProject,
        object: importedVehicule,
        domainCatalog: evolvedCatalog,
      );
      expect(
        driftedBundle.primaryTarget?.kind,
        ObjectDiffReferenceKind.designDomain,
      );
      expect(driftedBundle.primaryReport?.removedCount, 1);
    });
  });
}
