/// Analyseur déterministe de cohérence inter-étapes ([SpecCoherenceAnalyzer]).
library;

import '../models/business_object_model_preferences.dart';
import '../models/business_object_spec.dart';
import '../models/business_rule_spec.dart';
import '../models/company_glossary.dart';
import '../models/event_storming_spec.dart';
import '../models/glossary_governance.dart';
import '../models/impact_analysis_spec.dart';
import '../models/spec_coherence_issue.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_forge_stage.dart';
import '../models/spec_initiative.dart';
import 'cross_feature_object_analyzer.dart';
import 'exporters/event_storming_dsl_codec.dart';
import 'exporters/spec_super_designer_exporter.dart';
import 'glossary_governance_analyzer.dart';

/// Vérifie la cohérence référentielle et la complétude d'un [SpecForgeProject].
abstract final class SpecCoherenceAnalyzer {
  /// Exécute tous les contrôles statiques sur [project] (et optionnellement contre [companyGlossary]
  /// et [modelPreferences]) et retourne les diagnostics triés.
  static List<SpecCoherenceIssue> analyze(
    SpecForgeProject project, {
    CompanyGlossary? companyGlossary,
    GlossaryGovernanceCatalog? glossaryGovernance,
    BusinessObjectModelPreferences? modelPreferences,
  }) {
    final issues = <SpecCoherenceIssue>[];

    // 0. Contrôles du lexique métier (Étape 2 / Référentiel Projet)
    if (project.lexicon.terms.isEmpty) {
      issues.add(
        const SpecCoherenceIssue(
          id: 'coh_no_lexicon',
          severity: CoherenceSeverity.info,
          stage: SpecForgeStage.lexicon,
          code: 'COH-LEX-001',
          title: 'Lexique métier vide',
          description:
              'Aucun terme métier canonique n’est encore défini dans le lexique.',
          suggestion:
              'Définissez les termes clés dans le Lexique métier (étape 2 ou référentiel Projet) pour unifier le vocabulaire du cahier d’exigence et des objets.',
        ),
      );
    } else {
      final seenTerms = <String>{};
      for (final term in project.lexicon.terms) {
        if (!seenTerms.add(term.term.trim().toLowerCase())) {
          issues.add(
            SpecCoherenceIssue(
              id: 'coh_lex_dup_${term.id}',
              severity: CoherenceSeverity.warning,
              stage: SpecForgeStage.lexicon,
              code: 'COH-LEX-002',
              title: 'Terme dupliqué dans le lexique : ${term.term}',
              description:
                  'Le terme « ${term.term} » apparaît plusieurs fois dans le lexique métier.',
              targetRef: term.id,
              suggestion: 'Fusionnez les entrées ou précisez leurs synonymes.',
            ),
          );
        }
        if (term.definition.trim().isEmpty) {
          issues.add(
            SpecCoherenceIssue(
              id: 'coh_lex_def_${term.id}',
              severity: CoherenceSeverity.info,
              stage: SpecForgeStage.lexicon,
              code: 'COH-LEX-003',
              title: 'Définition manquante : ${term.term}',
              description:
                  'Le terme « ${term.term} » ne possède pas encore de définition métier.',
              targetRef: term.id,
              suggestion: 'Ajoutez une définition univoque.',
            ),
          );
        }
      }
    }

    // 0 bis. Contrôles croisés avec le glossaire d'entreprise global
    if (companyGlossary != null && companyGlossary.terms.isNotEmpty) {
      final forbiddenMap = <String, CompanyGlossaryTerm>{};
      final deprecatedMap = <String, CompanyGlossaryTerm>{};
      for (final cgTerm in companyGlossary.terms) {
        if (cgTerm.status == CompanyGlossaryStatus.deprecated) {
          deprecatedMap[cgTerm.term.trim().toLowerCase()] = cgTerm;
        } else {
          for (final forbidden in cgTerm.forbiddenTerms) {
            final key = forbidden.trim().toLowerCase();
            if (key.isNotEmpty) {
              forbiddenMap[key] = cgTerm;
            }
          }
        }
      }

      for (final lexTerm in project.lexicon.terms) {
        final key = lexTerm.term.trim().toLowerCase();
        final forbiddenHit = forbiddenMap[key];
        if (forbiddenHit != null) {
          issues.add(
            SpecCoherenceIssue(
              id: 'coh_cg_forbidden_lex_${lexTerm.id}',
              severity: CoherenceSeverity.warning,
              stage: SpecForgeStage.lexicon,
              code: 'COH-LEX-004',
              title: 'Terme proscrit par l’entreprise : ${lexTerm.term}',
              description:
                  'Le terme « ${lexTerm.term} » du lexique projet est proscrit par le glossaire d’entreprise au profit de « ${forbiddenHit.term} ».',
              targetRef: lexTerm.id,
              suggestion:
                  'Remplacez-le par le terme canonique « ${forbiddenHit.term} » et conservez « ${lexTerm.term} » en synonyme si utile.',
            ),
          );
        }
        final deprecatedHit = deprecatedMap[key];
        if (deprecatedHit != null) {
          issues.add(
            SpecCoherenceIssue(
              id: 'coh_cg_deprecated_lex_${lexTerm.id}',
              severity: CoherenceSeverity.warning,
              stage: SpecForgeStage.lexicon,
              code: 'COH-LEX-005',
              title: 'Terme d’entreprise déprécié : ${lexTerm.term}',
              description:
                  'Le terme « ${lexTerm.term} » est marqué comme déprécié dans le glossaire d’entreprise.',
              targetRef: lexTerm.id,
              suggestion:
                  'Vérifiez le terme de remplacement recommandé dans le glossaire d’entreprise.',
            ),
          );
        }
      }

      for (final obj in project.businessObjects) {
        final key = obj.name.trim().toLowerCase();
        final forbiddenHit = forbiddenMap[key];
        if (forbiddenHit != null) {
          issues.add(
            SpecCoherenceIssue(
              id: 'coh_cg_forbidden_obj_${obj.id}',
              severity: CoherenceSeverity.warning,
              stage: SpecForgeStage.businessObjects,
              code: 'COH-LEX-004',
              title: 'Objet nommé avec un terme proscrit : ${obj.name}',
              description:
                  'L’objet métier « ${obj.name} » utilise un terme proscrit par le glossaire d’entreprise (terme officiel : « ${forbiddenHit.term} »).',
              targetRef: obj.id,
              suggestion:
                  'Renommez l’objet en « ${forbiddenHit.term} »${forbiddenHit.technicalNameHint.isNotEmpty ? ' (${forbiddenHit.technicalNameHint})' : ''}.',
            ),
          );
        }
      }
    }

    // 0 ter. Contrôles anti-synonymes toxiques (Gouvernance Glossaire Design)
    if (glossaryGovernance != null && glossaryGovernance.activeRulesCount > 0) {
      final govReport = GlossaryGovernanceAnalyzer.scanWorkspace(
        catalog: glossaryGovernance,
        projects: <SpecForgeProject>[project],
        modelPreferences: modelPreferences,
      );
      for (final violation in govReport.violations) {
        if (violation.featureId != null &&
            violation.featureId != project.activeFeature.id) {
          continue;
        }
        issues.add(
          SpecCoherenceIssue(
            id: 'coh_gg_${violation.id}',
            severity: violation.isBlocking
                ? CoherenceSeverity.error
                : CoherenceSeverity.warning,
            stage: SpecForgeStage.businessObjects,
            code: 'COH-LEX-006',
            title:
                'Synonyme toxique (${violation.matchKind.label}) : ${violation.identifier}',
            description: violation.explanation,
            targetRef: violation.objectId ?? violation.identifier,
            suggestion: violation.canAutoRemediate
                ? 'Remplacez « ${violation.identifier} » par « ${violation.suggestedReplacement} » (règle canonique : ${violation.canonicalTerm}).'
                : 'Utilisez le terme canonique « ${violation.canonicalTerm} » ou déclarez une exception de Bounded Context.',
          ),
        );
      }
    }

    // 1. Contrôles de cadrage (Étape 1)
    if (project.vision.personas.isEmpty) {
      issues.add(
        const SpecCoherenceIssue(
          id: 'coh_no_personas',
          severity: CoherenceSeverity.warning,
          stage: SpecForgeStage.vision,
          code: 'COH-VIS-001',
          title: 'Aucun acteur / persona défini',
          description:
              'Aucun persona n’est encore rattaché au cadrage du produit.',
          suggestion:
              'Ajoutez au moins un rôle utilisateur pour relier les exigences et habilitations.',
        ),
      );
    }
    if (project.vision.objectives.isEmpty) {
      issues.add(
        const SpecCoherenceIssue(
          id: 'coh_no_objectives',
          severity: CoherenceSeverity.info,
          stage: SpecForgeStage.vision,
          code: 'COH-VIS-002',
          title: 'Objectifs stratégiques non listés',
          description:
              'Les objectifs mesurables facilitent la priorisation MoSCoW.',
          suggestion: 'Renseignez 2 à 4 objectifs clés dans l’étape Cadrage.',
        ),
      );
    }

    // 2. Contrôles du cahier d'exigence (Étape 3)
    final personaIds = {for (final p in project.vision.personas) p.id};
    final moduleIds = {
      for (final m in project.cahierDesCharges.modules) m.id,
    };

    if (project.cahierDesCharges.functionalRequirements.isEmpty) {
      issues.add(
        const SpecCoherenceIssue(
          id: 'coh_no_exf',
          severity: CoherenceSeverity.warning,
          stage: SpecForgeStage.specifications,
          code: 'COH-CDC-001',
          title: 'Aucune exigence fonctionnelle',
          description:
              'Le cahier d’exigence ne contient pas encore d’exigence fonctionnelle (EXF).',
          suggestion:
              'Complétez le cahier d’exigence (étape 3) avec l’agent Business Analyst ou ajoutez des exigences.',
        ),
      );
    }

    for (final req in project.cahierDesCharges.functionalRequirements) {
      if (req.moduleId.isNotEmpty && !moduleIds.contains(req.moduleId)) {
        issues.add(
          SpecCoherenceIssue(
            id: 'coh_req_mod_${req.id}',
            severity: CoherenceSeverity.error,
            stage: SpecForgeStage.specifications,
            code: 'COH-CDC-002',
            title: 'Module introuvable sur ${req.code}',
            description:
                'L’exigence « ${req.title} » référence un module inexistant (${req.moduleId}).',
            targetRef: req.code,
            suggestion: 'Associez un module existant ou créez le module manquant.',
          ),
        );
      }
      for (final actorId in req.actorIds) {
        if (personaIds.isNotEmpty && !personaIds.contains(actorId)) {
          issues.add(
            SpecCoherenceIssue(
              id: 'coh_req_actor_${req.id}_$actorId',
              severity: CoherenceSeverity.warning,
              stage: SpecForgeStage.specifications,
              code: 'COH-CDC-003',
              title: 'Acteur inconnu sur ${req.code}',
              description:
                  'L’exigence « ${req.title} » cite l’acteur « $actorId » absent du cadrage.',
              targetRef: req.code,
              suggestion: 'Ajoutez ce persona à l’étape 1 ou corrigez l’identifiant.',
            ),
          );
        }
      }
    }

    // 3. Contrôles des objets métiers (Étape 5)
    final objectIds = {for (final o in project.businessObjects) o.id};
    final objectsByAnyKey = <String, BusinessObjectSpec>{};
    for (final obj in project.businessObjects) {
      objectsByAnyKey[obj.id.toLowerCase()] = obj;
      objectsByAnyKey[obj.technicalName.toLowerCase()] = obj;
      objectsByAnyKey[obj.name.toLowerCase()] = obj;
    }

    // 2 bis. Contrôles d'Event Storming DSL v1.0 (Étape 4)
    final es = project.eventStorming;
    if (project.isStageEnabled(SpecForgeStage.eventStorming) &&
        es.documents.isNotEmpty) {
      for (final doc in es.documents) {
        final diagnostics = EventStormingDslCodec.validateDocument(
          doc,
          allDocuments: es.documents,
        );
        for (var i = 0; i < diagnostics.length; i++) {
          final d = diagnostics[i];
          final isGrammar = d.code.startsWith('GRAM-');
          final code = d.code == 'DSL-ES-FLOW-EMPTY'
              ? 'COH-ES-001'
              : (isGrammar ? 'COH-ES-005' : 'COH-ES-003');
          final severity = switch (d.severity) {
            EventStormDslSeverity.error => CoherenceSeverity.warning,
            EventStormDslSeverity.warning => CoherenceSeverity.warning,
            EventStormDslSeverity.info => CoherenceSeverity.info,
          };
          issues.add(
            SpecCoherenceIssue(
              id: 'coh_es_${doc.id}_${d.code}_$i',
              severity: severity,
              stage: SpecForgeStage.eventStorming,
              code: code,
              title: '[${doc.meta.boundedContext}] ${d.code}',
              description: d.message,
              targetRef: doc.id,
              suggestion: d.suggestion,
            ),
          );
        }

        if (doc.openHotspotCount > 0) {
          final openHotspots = doc.allHotspots
              .where((h) => h.hotspot.isOpen)
              .toList();
          final hasBlocker = openHotspots.any(
            (h) => h.hotspot.severity == EventStormHotspotSeverity.blocker,
          );
          final preview = openHotspots
              .take(3)
              .map(
                (h) =>
                    '${h.hotspot.id} (${h.hotspot.severity.yamlValue}'
                    '${h.hotspot.owner.isEmpty ? '' : ', ${h.hotspot.owner}'})',
              )
              .join(', ');
          issues.add(
            SpecCoherenceIssue(
              id: 'coh_es_open_hot_${doc.id}',
              severity: hasBlocker
                  ? CoherenceSeverity.error
                  : CoherenceSeverity.warning,
              stage: SpecForgeStage.eventStorming,
              code: 'COH-ES-002',
              title:
                  '${doc.openHotspotCount} hotspot(s) ouvert(s) dans « ${doc.meta.boundedContext} »',
              description:
                  'Le fichier ${doc.fileName} comporte encore ${doc.openHotspotCount} question(s) ouverte(s) : $preview.',
              targetRef: doc.id,
              suggestion:
                  'Résolvez les hotspots Rose vif avec l’Event Storming Facilitator, documentez la décision dans `resolution` et passez leur statut à `resolved`.',
            ),
          );
        }

        final resolvedWithoutResolution = doc.allHotspots
            .where((h) => h.hotspot.isResolved && !h.hotspot.hasResolution)
            .toList();
        if (resolvedWithoutResolution.isNotEmpty) {
          final preview = resolvedWithoutResolution
              .take(3)
              .map((h) => '${h.hotspot.id} (étape ${h.stepNumber})')
              .join(', ');
          issues.add(
            SpecCoherenceIssue(
              id: 'coh_es_res_no_answer_${doc.id}',
              severity: CoherenceSeverity.warning,
              stage: SpecForgeStage.eventStorming,
              code: 'COH-ES-006',
              title:
                  '${resolvedWithoutResolution.length} hotspot(s) résolu(s) sans réponse dans « ${doc.meta.boundedContext} »',
              description:
                  'Le fichier ${doc.fileName} contient ${resolvedWithoutResolution.length} hotspot(s) marqué(s) `resolved` sans champ `resolution` : $preview.',
              targetRef: doc.id,
              suggestion:
                  'Documentez la décision retenue dans le champ `resolution` afin qu’elle reste traçable pour l’équipe et exploitable par l’IA.',
            ),
          );
        }

        if (project.businessObjects.isNotEmpty) {
          for (final agg in doc.catalog.aggregates) {
            final nameKey = agg.name.trim().toLowerCase();
            final pascalKey = agg.name
                .replaceAll(RegExp(r'[^A-Za-z0-9]+'), '')
                .toLowerCase();
            if (!objectsByAnyKey.containsKey(nameKey) &&
                !objectsByAnyKey.containsKey(pascalKey)) {
              issues.add(
                SpecCoherenceIssue(
                  id: 'coh_es_agg_unmapped_${doc.id}_${agg.id}',
                  severity: CoherenceSeverity.warning,
                  stage: SpecForgeStage.eventStorming,
                  code: 'COH-ES-004',
                  title: 'Agrégat non modélisé en objet : ${agg.name} (${agg.id})',
                  description:
                      'L’agrégat « ${agg.name} » (${agg.id}) du contexte « ${doc.meta.boundedContext} » ne correspond à aucun objet métier de l’étape 5.',
                  targetRef: doc.id,
                  suggestion:
                      'Modélisez cet agrégat dans les Objets métiers à l’étape 6.',
                ),
              );
            }
          }
        }
      }
    }

    // 2 ter. Contrôles de Recherche d'impact (Étape 5)
    final impact = project.impactAnalysis;
    if (project.isStageEnabled(SpecForgeStage.impactAnalysis) &&
        impact.hasContent) {
      final unreviewedHigh = [
        for (final f in impact.findings)
          if (f.impactLevel == ImpactLevel.high &&
              f.status == ImpactDecisionStatus.proposed)
            f,
      ];
      if (unreviewedHigh.isNotEmpty) {
        final preview = unreviewedHigh
            .take(3)
            .map((f) => '${f.targetName} (${f.targetKind.label})')
            .join(', ');
        issues.add(
          SpecCoherenceIssue(
            id: 'coh_imp_unreviewed_high',
            severity: CoherenceSeverity.warning,
            stage: SpecForgeStage.impactAnalysis,
            code: 'COH-IMP-001',
            title:
                '${unreviewedHigh.length} impact(s) fort(s) en attente d’arbitrage',
            description:
                'Des impacts forts sur le patrimoine existant restent au statut « Proposé » : $preview.',
            targetRef: unreviewedHigh.first.id,
            suggestion:
                'Validez ou écartez chaque impact fort à l’étape Recherche d’impact avant de figer les objets métiers.',
          ),
        );
      }

      if (project.businessObjects.isNotEmpty) {
        for (final f in impact.findings) {
          if (f.targetKind != ImpactTargetKind.businessObject ||
              f.status != ImpactDecisionStatus.accepted ||
              (f.actionType != ImpactActionType.reuse &&
                  f.actionType != ImpactActionType.extend)) {
            continue;
          }
          final codeKey = f.targetCode.trim().toLowerCase();
          final nameKey = f.targetName.trim().toLowerCase();
          final idKey = f.targetId.trim().toLowerCase();
          final found =
              (idKey.isNotEmpty && objectsByAnyKey.containsKey(idKey)) ||
              (codeKey.isNotEmpty && objectsByAnyKey.containsKey(codeKey)) ||
              (nameKey.isNotEmpty && objectsByAnyKey.containsKey(nameKey));
          if (!found) {
            issues.add(
              SpecCoherenceIssue(
                id: 'coh_imp_obj_missing_${f.id}',
                severity: CoherenceSeverity.info,
                stage: SpecForgeStage.impactAnalysis,
                code: 'COH-IMP-002',
                title:
                    'Objet métier réutilisable validé non encore repris : ${f.targetName}',
                description:
                    'L’impact validé « ${f.targetName} » (${f.actionType.label}) n’est pas encore repris dans l’étape Objets métiers.',
                targetRef: f.id,
                suggestion:
                    'Importez ou modélisez « ${f.targetCode.isNotEmpty ? f.targetCode : f.targetName} » à l’étape Objets métiers.',
              ),
            );
          }
        }
      }
    }

    if (project.businessObjects.isEmpty) {
      issues.add(
        const SpecCoherenceIssue(
          id: 'coh_no_objects',
          severity: CoherenceSeverity.warning,
          stage: SpecForgeStage.businessObjects,
          code: 'COH-OBJ-001',
          title: 'Aucun objet métier modélisé',
          description: 'Le modèle du domaine est actuellement vide.',
          suggestion:
              'Utilisez l’agent Domain Modeler (Objets métiers) pour définir les entités principales.',
        ),
      );
    }

    for (final obj in project.businessObjects) {
      final effectiveAttrs =
          SpecSuperDesignerExporter.resolveEffectiveAttributes(project, obj);
      if (effectiveAttrs.isEmpty) {
        issues.add(
          SpecCoherenceIssue(
            id: 'coh_obj_no_attrs_${obj.id}',
            severity: CoherenceSeverity.warning,
            stage: SpecForgeStage.businessObjects,
            code: 'COH-OBJ-002',
            title: 'Objet sans attribut : ${obj.name}',
            description:
                'L’objet « ${obj.name} » (${obj.technicalName}) ne possède aucun attribut typé.',
            targetRef: obj.id,
            suggestion: 'Ajoutez au moins un identifiant et des propriétés métier.',
          ),
        );
      }

      final totalAttrs = obj.totalAttributeCount;
      if (totalAttrs > BusinessObjectSpec.maxAttributesPerObject) {
        issues.add(
          SpecCoherenceIssue(
            id: 'coh_obj_max_attrs_${obj.id}',
            severity: CoherenceSeverity.error,
            stage: SpecForgeStage.businessObjects,
            code: 'COH-OBJ-008',
            title: 'Limite de 200 attributs dépassée : ${obj.name}',
            description:
                'L’objet « ${obj.name} » totalise $totalAttrs attributs (max ${BusinessObjectSpec.maxAttributesPerObject}).',
            targetRef: obj.id,
            suggestion: 'Scindez cet objet en plusieurs objets métiers distincts.',
          ),
        );
      } else if (totalAttrs >= 160) {
        issues.add(
          SpecCoherenceIssue(
            id: 'coh_obj_warn_attrs_${obj.id}',
            severity: CoherenceSeverity.warning,
            stage: SpecForgeStage.businessObjects,
            code: 'COH-OBJ-008',
            title: 'Objet proche du plafond de 200 attributs : ${obj.name}',
            description:
                'L’objet « ${obj.name} » contient déjà $totalAttrs/${BusinessObjectSpec.maxAttributesPerObject} attributs.',
            targetRef: obj.id,
            suggestion: 'Envisagez de déléguer certains sous-objets vers un objet métier séparé.',
          ),
        );
      }

      void checkAttributes(List<BusinessAttribute> attrs, String prefix) {
        for (final attr in attrs) {
          final qualified = '$prefix.${attr.name}';
          if (attr.type == BusinessAttributeType.enumeration &&
              attr.enumValues.isEmpty) {
            issues.add(
              SpecCoherenceIssue(
                id: 'coh_attr_enum_${obj.id}_${attr.id}',
                severity: CoherenceSeverity.warning,
                stage: SpecForgeStage.businessObjects,
                code: 'COH-OBJ-003',
                title: 'Énumération vide : $qualified',
                description:
                    'L’attribut « ${attr.name} » est de type énumération mais aucune valeur n’est définie.',
                targetRef: '${obj.id}.${attr.name}',
                suggestion: 'Listez les valeurs autorisées dans enumValues.',
              ),
            );
          }
          if (attr.type == BusinessAttributeType.reference &&
              attr.referenceObjectId.isNotEmpty &&
              !objectsByAnyKey.containsKey(
                attr.referenceObjectId.toLowerCase(),
              )) {
            issues.add(
              SpecCoherenceIssue(
                id: 'coh_attr_ref_${obj.id}_${attr.id}',
                severity: CoherenceSeverity.error,
                stage: SpecForgeStage.businessObjects,
                code: 'COH-OBJ-004',
                title: 'Référence cassée : $qualified',
                description:
                    'L’attribut « ${attr.name} » référence l’objet inconnu « ${attr.referenceObjectId} ».',
                targetRef: '${obj.id}.${attr.name}',
                suggestion: 'Créez l’objet cible ou corrigez referenceObjectId.',
              ),
            );
          }
          if (attr.type == BusinessAttributeType.object &&
              attr.children.isEmpty) {
            issues.add(
              SpecCoherenceIssue(
                id: 'coh_attr_empty_obj_${obj.id}_${attr.id}',
                severity: CoherenceSeverity.warning,
                stage: SpecForgeStage.businessObjects,
                code: 'COH-OBJ-010',
                title: 'Sous-objet vide : $qualified',
                description:
                    'Le sous-objet « ${attr.name} » ne contient aucun sous-attribut.',
                targetRef: '${obj.id}.${attr.name}',
                suggestion: 'Ajoutez ses champs ou passez son type en json libre.',
              ),
            );
          }
          if (attr.isArray) {
            if (attr.estimatedMaxRows != null &&
                attr.estimatedMaxRows! >
                    BusinessObjectSpec.maxEmbeddedArrayRows) {
              issues.add(
                SpecCoherenceIssue(
                  id: 'coh_attr_rows_${obj.id}_${attr.id}',
                  severity: CoherenceSeverity.error,
                  stage: SpecForgeStage.businessObjects,
                  code: 'COH-OBJ-009',
                  title: 'Tableau imbriqué > 200 lignes : $qualified',
                  description:
                      'Le tableau « ${attr.name} » prévoit ${attr.estimatedMaxRows} lignes (> ${BusinessObjectSpec.maxEmbeddedArrayRows}).',
                  targetRef: '${obj.id}.${attr.name}',
                  suggestion:
                      'Extrayez ce tableau en objet métier dédié relié par référence.',
                ),
              );
            } else if (attr.type == BusinessAttributeType.object &&
                attr.estimatedMaxRows == null) {
              issues.add(
                SpecCoherenceIssue(
                  id: 'coh_attr_rows_missing_${obj.id}_${attr.id}',
                  severity: CoherenceSeverity.info,
                  stage: SpecForgeStage.businessObjects,
                  code: 'COH-OBJ-009',
                  title: 'Volumétrie non bornée : $qualified',
                  description:
                      'Précisez estimatedMaxRows (<= 200) sur le tableau imbriqué « ${attr.name} » ou extrayez-le en objet métier séparé s’il dépasse 200 lignes.',
                  targetRef: '${obj.id}.${attr.name}',
                  suggestion: 'Renseignez estimatedMaxRows ou extrayez en objet séparé.',
                ),
              );
            }
          }
          if (attr.schemaConstraints.hasConst &&
              attr.enumValues.isNotEmpty &&
              !attr.enumValues.contains(
                attr.schemaConstraints.constValue?.toString(),
              )) {
            issues.add(
              SpecCoherenceIssue(
                id: 'coh_attr_const_${obj.id}_${attr.id}',
                severity: CoherenceSeverity.error,
                stage: SpecForgeStage.businessObjects,
                code: 'COH-OBJ-011',
                title: 'Conflit const / enum : $qualified',
                description:
                    'La valeur constante « ${attr.schemaConstraints.constValue} » ne fait pas partie des valeurs énumérées.',
                targetRef: '${obj.id}.${attr.name}',
                suggestion: 'Ajustez const ou enumValues.',
              ),
            );
          }
          if (attr.children.isNotEmpty) {
            checkAttributes(attr.children, qualified);
          }
          if (modelPreferences != null) {
            _checkTechnicalModelingRules(
              issues: issues,
              obj: obj,
              attr: attr,
              qualified: qualified,
              prefs: modelPreferences,
            );
          }
        }
      }

      checkAttributes(obj.attributes, obj.technicalName);

      for (final rel in obj.relations) {
        if (!objectIds.contains(rel.targetObjectId) &&
            !objectsByAnyKey.containsKey(rel.targetObjectId.toLowerCase())) {
          issues.add(
            SpecCoherenceIssue(
              id: 'coh_rel_target_${obj.id}_${rel.id}',
              severity: CoherenceSeverity.error,
              stage: SpecForgeStage.businessObjects,
              code: 'COH-OBJ-005',
              title: 'Relation vers objet inconnu : ${obj.technicalName}.${rel.name}',
              description:
                  'La relation « ${rel.name} » pointe vers « ${rel.targetObjectId} » qui n’existe pas.',
              targetRef: '${obj.id}.${rel.name}',
              suggestion: 'Ajoutez l’entité cible ou mettez à jour la relation.',
            ),
          );
        }
      }

      if (obj.lifecycleStates.isNotEmpty) {
        final stateNames = {for (final s in obj.lifecycleStates) s.name};
        if (!obj.lifecycleStates.any((s) => s.isInitial)) {
          issues.add(
            SpecCoherenceIssue(
              id: 'coh_lifecycle_init_${obj.id}',
              severity: CoherenceSeverity.warning,
              stage: SpecForgeStage.businessObjects,
              code: 'COH-OBJ-006',
              title: 'Aucun état initial sur ${obj.name}',
              description:
                  'Le cycle de vie de « ${obj.name} » comporte ${obj.lifecycleStates.length} état(s) mais aucun état initial.',
              targetRef: obj.id,
              suggestion: 'Marquez un état avec isInitial = true.',
            ),
          );
        }
        for (final tr in obj.lifecycleTransitions) {
          if (!stateNames.contains(tr.fromState) ||
              !stateNames.contains(tr.toState)) {
            issues.add(
              SpecCoherenceIssue(
                id: 'coh_lifecycle_tr_${obj.id}_${tr.id}',
                severity: CoherenceSeverity.error,
                stage: SpecForgeStage.businessObjects,
                code: 'COH-OBJ-007',
                title: 'Transition invalide sur ${obj.name}',
                description:
                    'La transition ${tr.fromState} -> ${tr.toState} référence un état non déclaré.',
                targetRef: obj.id,
                suggestion: 'Déclarez les deux états dans lifecycleStates.',
              ),
            );
          }
        }
      }
    }

    // 3 quarter. Gouvernance inter-features des objets métiers (additive_warn_on_validated)
    if (project.allFeatures.length > 1 &&
        project.activeFeature.effectiveStatus != SpecPortfolioStatus.archived) {
      final crossReport = CrossFeatureObjectAnalyzer.analyzeFeature(project);
      for (final obj in project.businessObjects) {
        final objReport = crossReport.byObjectId[obj.id];
        if (objReport == null || !objReport.isSharedAcrossFeatures) continue;

        final breakingValidatedLinks = [
          for (final link in objReport.siblingLinks)
            if (link.isSiblingValidated &&
                link.divergence == CrossFeatureDivergenceKind.breaking)
              link,
        ];
        if (breakingValidatedLinks.isNotEmpty) {
          final featRefs = [
            for (final link in breakingValidatedLinks) link.effectiveFeatureRef,
          ];
          final perFeatureDetails = [
            for (final link in breakingValidatedLinks)
              '${link.effectiveFeatureRef} (${_formatBreakingLines(link.differenceSummaries)})',
          ].join(' ; ');
          final plural = featRefs.length > 1;
          issues.add(
            SpecCoherenceIssue(
              id: 'coh_feat_breaking_${obj.id}',
              severity: CoherenceSeverity.warning,
              stage: SpecForgeStage.businessObjects,
              code: 'COH-FEAT-001',
              title:
                  'Divergence cassante sur ${obj.name} face à ${featRefs.join(', ')} (${plural ? 'Validées' : 'Validée'})',
              description:
                  'L’objet métier « ${obj.name} » (${obj.technicalName}) présente une divergence incompatible avec ${plural ? 'les features validées' : 'la feature validée'} : $perFeatureDetails.',
              targetRef: obj.id,
              suggestion:
                  'Utilisez « Importer / Synchroniser… » pour réaligner cet objet par fusion 3-voies ou transformez la modification en extension additive (attributs optionnels, nouvelles valeurs d’énumération ou nouveaux états).',
            ),
          );
        }

        final downstreamImpacts = <CrossFeatureDownstreamImpact>[
          for (final link in objReport.siblingLinks) ...link.downstreamImpacts,
        ];
        if (downstreamImpacts.isNotEmpty) {
          final uniqueRefs = <String>[];
          final seenRefs = <String>{};
          for (final impact in downstreamImpacts) {
            final label =
                '${impact.artifactRef} (${impact.featureCode} · ${impact.area.label})';
            if (seenRefs.add(label)) {
              uniqueRefs.add(label);
            }
          }
          final shortRefs = <String>[];
          final seenShort = <String>{};
          for (final impact in downstreamImpacts) {
            if (seenShort.add(impact.artifactRef)) {
              shortRefs.add(impact.artifactRef);
            }
          }
          final detailPreview = downstreamImpacts
              .take(4)
              .map((i) => i.summary)
              .join(' ');
          issues.add(
            SpecCoherenceIssue(
              id: 'coh_feat_downstream_${obj.id}',
              severity: CoherenceSeverity.warning,
              stage: SpecForgeStage.businessObjects,
              code: 'COH-FEAT-002',
              title:
                  'Impact aval inter-features sur ${obj.name} : ${shortRefs.join(', ')}',
              description:
                  'Les écarts de « ${obj.name} » (${obj.technicalName}) impactent des livrables aval dans les features sœurs (${uniqueRefs.join(', ')}). $detailPreview',
              targetRef: obj.id,
              suggestion:
                  'Utilisez « Importer / Synchroniser… » sur « ${obj.name} » ou mettez à jour les règles RG, écrans UX et tests QA des features concernées.',
            ),
          );
        }
      }
    }

    // 3 bis. Contrôles d'Example Mapping (Étape 6)
    if (project.isStageEnabled(SpecForgeStage.exampleMapping) &&
        project.exampleMappings.isNotEmpty) {
      final mappedObjectIds = <String>{};
      final rulesByIdOrCode = <String, BusinessRuleSpec>{
        for (final r in project.businessRules) ...{
          r.id.toLowerCase(): r,
          r.code.toLowerCase(): r,
        },
      };

      for (final story in project.exampleMappings) {
        if (story.targetObjectId.trim().isNotEmpty) {
          final targetObj = objectsByAnyKey[story.targetObjectId.toLowerCase()];
          if (targetObj == null) {
            issues.add(
              SpecCoherenceIssue(
                id: 'coh_em_missing_obj_${story.id}',
                severity: CoherenceSeverity.error,
                stage: SpecForgeStage.exampleMapping,
                code: 'COH-EM-004',
                title: 'Objet cible inconnu sur ${story.code}',
                description:
                    'Le tableau « ${story.title} » cible l’objet « ${story.targetObjectId} » qui n’existe pas.',
                targetRef: story.id,
                suggestion:
                    'Rattachez ce tableau à un objet métier existant ou recréez l’objet.',
              ),
            );
          } else {
            mappedObjectIds.add(targetObj.id);
          }
        }

        for (final emRule in story.rules) {
          if (emRule.examples.isEmpty) {
            issues.add(
              SpecCoherenceIssue(
                id: 'coh_em_no_ex_${story.id}_${emRule.id}',
                severity: CoherenceSeverity.info,
                stage: SpecForgeStage.exampleMapping,
                code: 'COH-EM-003',
                title: 'Règle bleue sans exemple vert : ${emRule.title}',
                description:
                    'Dans « ${story.code} — ${story.title} », la règle « ${emRule.title} » ne comporte aucun exemple concret.',
                targetRef: story.id,
                suggestion:
                    'Ajoutez au moins un exemple concret nominal ou aux limites pour vérifier les attributs.',
              ),
            );
          }
          if (emRule.linkedRuleId.trim().isNotEmpty &&
              !rulesByIdOrCode.containsKey(
                emRule.linkedRuleId.trim().toLowerCase(),
              )) {
            issues.add(
              SpecCoherenceIssue(
                id: 'coh_em_missing_rule_${story.id}_${emRule.id}',
                severity: CoherenceSeverity.warning,
                stage: SpecForgeStage.exampleMapping,
                code: 'COH-EM-004',
                title:
                    'Lien RG cassé dans ${story.code} (${emRule.linkedRuleId})',
                description:
                    'La règle bleue « ${emRule.title} » référence « ${emRule.linkedRuleId} », introuvable dans les règles de gestion.',
                targetRef: story.id,
                suggestion:
                    'Promouvez à nouveau cette carte bleue ou corrigez son lien.',
              ),
            );
          }
        }

        final openCount = story.openQuestionCount;
        if (openCount > 0) {
          issues.add(
            SpecCoherenceIssue(
              id: 'coh_em_open_q_${story.id}',
              severity: CoherenceSeverity.warning,
              stage: SpecForgeStage.exampleMapping,
              code: 'COH-EM-001',
              title:
                  '$openCount question(s) rouge(s) ouverte(s) dans ${story.code}',
              description:
                  'Le tableau « ${story.title} » comporte encore $openCount question(s) non résolue(s) pouvant impacter le modèle métier.',
              targetRef: story.id,
              suggestion:
                  'Tranchez ces questions avec l’Example Mapper ou marquez-les résolues.',
            ),
          );
        }
      }

      for (final obj in project.businessObjects) {
        if (!mappedObjectIds.contains(obj.id)) {
          issues.add(
            SpecCoherenceIssue(
              id: 'coh_em_unmapped_obj_${obj.id}',
              severity: CoherenceSeverity.info,
              stage: SpecForgeStage.exampleMapping,
              code: 'COH-EM-002',
              title: 'Objet sans Example Mapping : ${obj.name}',
              description:
                  'L’objet métier « ${obj.name} » (${obj.technicalName}) n’a pas encore été exploré en Example Mapping.',
              targetRef: obj.id,
              suggestion:
                  'Initialisez un tableau jaune pour vérifier ses cas limites et exemples.',
            ),
          );
        }
      }
    }

    // 4. Contrôles des règles de gestion (Étape 7)
    if (project.businessRules.isEmpty) {
      issues.add(
        const SpecCoherenceIssue(
          id: 'coh_no_rules',
          severity: CoherenceSeverity.warning,
          stage: SpecForgeStage.businessRules,
          code: 'COH-RG-001',
          title: 'Aucune règle de gestion formalisée',
          description:
              'Aucune règle RG-xxx n’a encore été rattachée aux objets métiers.',
          suggestion:
              'Passez par l’étape 7 (Rule Architect) pour formaliser validations, calculs et transitions.',
        ),
      );
    }

    final seenCodes = <String>{};
    for (final rule in project.businessRules) {
      if (!seenCodes.add(rule.code.toUpperCase())) {
        issues.add(
          SpecCoherenceIssue(
            id: 'coh_rg_dup_${rule.id}',
            severity: CoherenceSeverity.warning,
            stage: SpecForgeStage.businessRules,
            code: 'COH-RG-002',
            title: 'Code de règle dupliqué : ${rule.code}',
            description:
                'Plusieurs règles partagent le code « ${rule.code} ».',
            targetRef: rule.id,
            suggestion: 'Rendez chaque code RG-xxx unique.',
          ),
        );
      }

      if (rule.targetObjectIds.isEmpty) {
        issues.add(
          SpecCoherenceIssue(
            id: 'coh_rg_no_obj_${rule.id}',
            severity: CoherenceSeverity.info,
            stage: SpecForgeStage.businessRules,
            code: 'COH-RG-003',
            title: 'Règle non rattachée : ${rule.code}',
            description:
                'La règle « ${rule.title} » n’est liée à aucun objet métier.',
            targetRef: rule.code,
            suggestion: 'Associez au moins un objet dans targetObjectIds.',
          ),
        );
      }

      for (final targetId in rule.targetObjectIds) {
        final target = objectsByAnyKey[targetId.toLowerCase()];
        if (target == null) {
          issues.add(
            SpecCoherenceIssue(
              id: 'coh_rg_missing_obj_${rule.id}_$targetId',
              severity: CoherenceSeverity.error,
              stage: SpecForgeStage.businessRules,
              code: 'COH-RG-004',
              title: 'Objet cible inconnu sur ${rule.code}',
              description:
                  'La règle « ${rule.title} » cible « $targetId » qui n’existe pas dans les objets métiers.',
              targetRef: rule.code,
              suggestion: 'Créez l’objet manquant ou corrigez targetObjectIds.',
            ),
          );
        } else if (rule.category == BusinessRuleCategory.stateTransition &&
            target.lifecycleStates.isEmpty) {
          issues.add(
            SpecCoherenceIssue(
              id: 'coh_rg_no_lifecycle_${rule.id}_${target.id}',
              severity: CoherenceSeverity.warning,
              stage: SpecForgeStage.businessRules,
              code: 'COH-RG-005',
              title: 'Transition sans cycle de vie sur ${rule.code}',
              description:
                  'La règle de transition ${rule.code} cible « ${target.name} », qui n’a aucun état défini.',
              targetRef: rule.code,
              suggestion: 'Définissez les états du cycle de vie sur « ${target.name} ».',
            ),
          );
        }
      }
    }

    issues.sort((a, b) => a.severity.index.compareTo(b.severity.index));
    return List<SpecCoherenceIssue>.unmodifiable(issues);
  }

  static String _formatBreakingLines(List<String> summaries) {
    final relevant = [
      for (final line in summaries)
        if (line.startsWith('~') ||
            line.startsWith('-') ||
            line.startsWith('+ attribut obligatoire') ||
            line.startsWith('+ relation obligatoire'))
          line,
    ];
    final source = relevant.isNotEmpty ? relevant : summaries;
    if (source.isEmpty) return 'écart structurel incompatible';
    return source.join(', ');
  }

  static void _checkTechnicalModelingRules({
    required List<SpecCoherenceIssue> issues,
    required BusinessObjectSpec obj,
    required BusinessAttribute attr,
    required String qualified,
    required BusinessObjectModelPreferences prefs,
  }) {
    final name = attr.name.trim();
    final lower = name.toLowerCase();

    if (prefs.booleanPrefixPolicy == BooleanPrefixPolicy.strictIsHasCan &&
        attr.type == BusinessAttributeType.boolean) {
      final hasPrefix = RegExp(
        r'^(is|has|can|est|a|peut)([A-Z_-]|$)',
      ).hasMatch(name);
      if (!hasPrefix) {
        issues.add(
          SpecCoherenceIssue(
            id: 'coh_mod_bool_${obj.id}_${attr.id}',
            severity: CoherenceSeverity.info,
            stage: SpecForgeStage.businessObjects,
            code: 'COH-MOD-001',
            title: 'Préfixe booléen recommandé : $qualified',
            description:
                'L’attribut booléen « $name » ne commence pas par un préfixe actif (is*, has*, can*).',
            targetRef: '${obj.id}.$name',
            suggestion:
                'Renommez-le avec un préfixe explicite (ex. is${name.isEmpty ? '' : '${name[0].toUpperCase()}${name.substring(1)}'}).',
          ),
        );
      }
    }

    if (prefs.dateTimeSuffixPolicy == DateTimeSuffixPolicy.strictAtAndDate) {
      if (attr.type == BusinessAttributeType.datetime &&
          lower.endsWith('date') &&
          !lower.endsWith('at')) {
        issues.add(
          SpecCoherenceIssue(
            id: 'coh_mod_dt_${obj.id}_${attr.id}',
            severity: CoherenceSeverity.info,
            stage: SpecForgeStage.businessObjects,
            code: 'COH-MOD-002',
            title: 'Suffixe *At attendu pour un horodatage : $qualified',
            description:
                'L’attribut « $name » est typé dateTime mais se termine par « Date » au lieu de « At ».',
            targetRef: '${obj.id}.$name',
            suggestion:
                'Utilisez le suffixe *At pour les instants UTC ou passez le type en `date` calendaire.',
          ),
        );
      } else if (attr.type == BusinessAttributeType.date &&
          RegExp(r'(^|_)at$|[a-z0-9]At$').hasMatch(name)) {
        issues.add(
          SpecCoherenceIssue(
            id: 'coh_mod_date_${obj.id}_${attr.id}',
            severity: CoherenceSeverity.info,
            stage: SpecForgeStage.businessObjects,
            code: 'COH-MOD-003',
            title: 'Suffixe *Date attendu pour une date calendaire : $qualified',
            description:
                'L’attribut « $name » est typé `date` (sans heure) mais porte le suffixe « At ».',
            targetRef: '${obj.id}.$name',
            suggestion:
                'Passez le type en `dateTime` UTC ou renommez avec le suffixe *Date.',
          ),
        );
      }
    }

    if (prefs.enforceIdRefCodeNumberDistinction) {
      final endsWithNumber =
          lower.endsWith('number') || lower.endsWith('_number');
      if (endsWithNumber &&
          (attr.type == BusinessAttributeType.uuid ||
              attr.type == BusinessAttributeType.reference)) {
        issues.add(
          SpecCoherenceIssue(
            id: 'coh_mod_num_${obj.id}_${attr.id}',
            severity: CoherenceSeverity.warning,
            stage: SpecForgeStage.businessObjects,
            code: 'COH-MOD-004',
            title: 'Confusion *Number / *Id sur $qualified',
            description:
                'L’attribut « $name » porte le suffixe *Number mais est typé en ${attr.type.name}.',
            targetRef: '${obj.id}.$name',
            suggestion:
                'Réservez *Id aux clés techniques/références (UUID) et *Number aux numéros séquentiels métier (string).',
          ),
        );
      }
    }
  }
}
