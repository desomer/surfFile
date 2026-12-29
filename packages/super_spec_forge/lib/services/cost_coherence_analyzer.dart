/// Analyseur déterministe de cohérence financière, de validité des profils TJM et de couverture WBS/Run/Risques ([CostCoherenceAnalyzer]).
library;

import '../models/cost/cost_coherence_issue.dart';
import '../models/cost/cost_forge_stage.dart';
import '../models/cost/cost_run_item_spec.dart';
import '../models/cost/cost_wbs_item_spec.dart';
import '../models/enterprise_rate_card.dart';
import '../models/event_storming_spec.dart';
import '../models/implementation_state.dart';
import '../models/spec_cahier_des_charges.dart';
import '../models/spec_coherence_issue.dart';
import '../models/spec_forge_project.dart';
import '../models/ux/ux_screen_spec.dart';
import 'cost_impact_links.dart';
import 'cost_implementation_scope.dart';

/// Vérifie de façon statique et déterministe la cohérence financière et la couverture 360° du volet Coûts d'un [SpecForgeProject].
abstract final class CostCoherenceAnalyzer {
  /// Exécute l'ensemble des contrôles FinOps sur [project] et retourne la liste immuable des anomalies triées.
  static List<CostCoherenceIssue> analyze(SpecForgeProject project) {
    final issues = <CostCoherenceIssue>[];
    final usedIssueIds = <String>{};

    void addIssue({
      required String id,
      required CoherenceSeverity severity,
      required CostForgeStage stage,
      required String code,
      required String title,
      required String description,
      String targetRef = '',
      String suggestion = '',
    }) {
      var candidateId = _sanitizeId(id);
      if (!usedIssueIds.add(candidateId)) {
        var suffix = 2;
        while (!usedIssueIds.add('${candidateId}_$suffix')) {
          suffix++;
        }
        candidateId = '${candidateId}_$suffix';
      }
      issues.add(
        CostCoherenceIssue(
          id: candidateId,
          severity: severity,
          stage: stage,
          code: code,
          title: title,
          description: description,
          targetRef: targetRef,
          suggestion: suggestion,
        ),
      );
    }

    final cost = project.costSpec;
    final functionalReqs = project.cahierDesCharges.functionalRequirements;

    // 1. COST-EF-UNCOVERED : Exigences fonctionnelles Must / Should non chiffrées dans le WBS
    if (functionalReqs.isNotEmpty &&
        (cost.hasContent || cost.wbsItems.isNotEmpty)) {
      for (final req in functionalReqs) {
        if (req.priority != RequirementPriority.must &&
            req.priority != RequirementPriority.should) {
          continue;
        }
        if (project.implementationStateOf(req.id) ==
            ImplementationState.existing) {
          continue;
        }
        final covered = cost.wbsItems.any(
          (wbs) =>
              wbs.requirementIds.any((ref) => _matchesRequirement(req, ref)),
        );
        if (!covered) {
          final reqRef = req.code.trim().isNotEmpty ? req.code.trim() : req.id;
          addIssue(
            id: 'cost_ef_uncovered_${req.id}',
            severity: CoherenceSeverity.warning,
            stage: CostForgeStage.buildWbs,
            code: 'COST-EF-UNCOVERED',
            title:
                'Exigence ${req.priority.code} non chiffrée dans le WBS : $reqRef',
            description:
                'L’exigence fonctionnelle « ${req.title} » ($reqRef, priorité ${req.priority.code}) n’est rattachée à aucun lot Build WBS.',
            targetRef: reqRef,
            suggestion:
                'Associez $reqRef à un lot WBS existant ou lancez le pré-remplissage depuis le projet.',
          );
        }
      }
    }

    // 2. COST-UX-UNCOVERED : Écrans UX non chiffrés dans le WBS
    if (project.uxSpec.screens.isNotEmpty && cost.wbsItems.isNotEmpty) {
      for (final screen in project.uxSpec.screens) {
        if (CostImplementationScope.stateOfScreen(project, screen) ==
            ImplementationState.existing) {
          continue;
        }
        final covered = cost.wbsItems.any(
          (wbs) => wbs.uxScreenIds.any((ref) => _matchesScreen(screen, ref)),
        );
        if (!covered) {
          final screenRef = screen.code.trim().isNotEmpty
              ? screen.code.trim()
              : screen.id;
          addIssue(
            id: 'cost_ux_uncovered_${screen.id}',
            severity: CoherenceSeverity.warning,
            stage: CostForgeStage.buildWbs,
            code: 'COST-UX-UNCOVERED',
            title: 'Écran UX non chiffré dans le WBS : $screenRef',
            description:
                'L’écran UX « ${screen.name} » ($screenRef) n’est couvert par aucun poste WBS (CostWbsItemSpec.uxScreenIds).',
            targetRef: screenRef,
            suggestion:
                'Créez un lot Frontend/UX dédié ou rattachez $screenRef à un poste WBS existant.',
          );
        }
      }
    }

    // 3. COST-PROFILE-MISSING & COST-ZERO-RATE sur les lots WBS et les risques EMV
    for (final wbs in cost.wbsItems) {
      final wbsRef = wbs.code.trim().isNotEmpty ? wbs.code.trim() : wbs.id;
      final profile = cost.findProfile(wbs.profileId);
      if (profile == null) {
        addIssue(
          id: 'cost_wbs_profile_missing_${wbs.id}',
          severity: CoherenceSeverity.error,
          stage: CostForgeStage.buildWbs,
          code: 'COST-PROFILE-MISSING',
          title: 'Profil TJM introuvable sur le lot $wbsRef',
          description:
              'Le lot WBS « ${wbs.title} » ($wbsRef) référence le profil inconnu « ${wbs.profileId} ».',
          targetRef: wbsRef,
          suggestion:
              'Sélectionnez un profil valide de la grille TJM ou réalignez la grille d’entreprise.',
        );
      } else {
        final rate = profile.effectiveDailyRate(cost.deliveryMode);
        if (rate <= 0.0) {
          addIssue(
            id: 'cost_wbs_zero_rate_${wbs.id}',
            severity: CoherenceSeverity.error,
            stage: CostForgeStage.rateCardAssumptions,
            code: 'COST-ZERO-RATE',
            title: 'TJM effectif nul sur le lot $wbsRef (${profile.name})',
            description:
                'Le profil « ${profile.name} » associé au lot « ${wbs.title} » ($wbsRef) a un TJM effectif de 0 en mode ${cost.deliveryMode.label}.',
            targetRef: wbsRef,
            suggestion:
                'Renseignez un TJM strictement positif pour « ${profile.name} » à l’étape 1.',
          );
        }
      }
    }

    for (final risk in cost.riskItems) {
      final riskRef = risk.code.trim().isNotEmpty ? risk.code.trim() : risk.id;
      final profile = cost.findProfile(risk.profileId);
      if (profile == null) {
        addIssue(
          id: 'cost_risk_profile_missing_${risk.id}',
          severity: CoherenceSeverity.error,
          stage: CostForgeStage.tcoReviewExport,
          code: 'COST-PROFILE-MISSING',
          title: 'Profil TJM introuvable sur le risque $riskRef',
          description:
              'Le risque « ${risk.title} » ($riskRef) référence le profil inconnu « ${risk.profileId} ».',
          targetRef: riskRef,
          suggestion:
              'Associez un profil valide de la grille TJM pour valoriser l’EMV de $riskRef.',
        );
      } else {
        final rate = profile.effectiveDailyRate(cost.deliveryMode);
        if (rate <= 0.0) {
          addIssue(
            id: 'cost_risk_zero_rate_${risk.id}',
            severity: CoherenceSeverity.error,
            stage: CostForgeStage.tcoReviewExport,
            code: 'COST-ZERO-RATE',
            title: 'TJM effectif nul sur le risque $riskRef (${profile.name})',
            description:
                'Le profil « ${profile.name} » utilisé par le risque « ${risk.title} » ($riskRef) a un TJM effectif nul en mode ${cost.deliveryMode.label}.',
            targetRef: riskRef,
            suggestion:
                'Renseignez un TJM strictement positif sur le profil « ${profile.name} ».',
          );
        }
      }
    }

    // 4. COST-RUN-MISSING : Absence d'hébergement Prod/Global ou de forfait MCO/TMA actif
    if (cost.wbsItems.isNotEmpty) {
      final hasProdOrGlobal = cost.runItems.any(
        (r) =>
            r.enabled &&
            (r.environment == CostEnvironmentScope.prod ||
                r.environment == CostEnvironmentScope.global),
      );
      if (!hasProdOrGlobal) {
        addIssue(
          id: 'cost_run_missing_prod_env',
          severity: CoherenceSeverity.warning,
          stage: CostForgeStage.runOpex,
          code: 'COST-RUN-MISSING',
          title: 'Aucun poste Run OPEX actif en Production ou Global',
          description:
              'Le projet comporte ${cost.wbsItems.length} lot(s) Build WBS mais aucun poste récurrent actif ne couvre la production ou un périmètre global.',
          targetRef: 'RUN',
          suggestion:
              'Ajoutez les coûts d’infrastructure Cloud de production et de base de données à l’étape Run & Cloud.',
        );
      }

      final hasSupportTma = cost.runItems.any(
        (r) => r.enabled && r.category == CostRunCategory.supportTma,
      );
      if (!hasSupportTma) {
        addIssue(
          id: 'cost_run_missing_support_tma',
          severity: CoherenceSeverity.warning,
          stage: CostForgeStage.runOpex,
          code: 'COST-RUN-MISSING',
          title: 'Aucun poste MCO / TMA actif dans le budget Run',
          description:
              'Aucun forfait actif de maintenance corrective/évolutive (`supportTma`) n’est provisionné dans les coûts récurrents OPEX.',
          targetRef: 'RUN',
          suggestion:
              'Ajoutez un poste mensuel ou annuel de MCO / TMA pour garantir la pérennité du TCO pluriannuel.',
        );
      }
    }

    // 5a. COST-IMPACT-UNCOVERED : Impacts SI validés sans charge dans le WBS
    if (cost.wbsItems.isNotEmpty) {
      for (final finding in project.impactAnalysis.findings) {
        if (!CostImpactLinks.requiresCosting(finding, project) ||
            CostImpactLinks.isCovered(
              finding,
              cost.wbsItems,
              project.businessObjects,
            )) {
          continue;
        }
        final impactRef = CostImpactLinks.refLabel(finding);
        addIssue(
          id: 'cost_impact_uncovered_${finding.id}',
          severity: CoherenceSeverity.warning,
          stage: CostForgeStage.buildWbs,
          code: 'COST-IMPACT-UNCOVERED',
          title: 'Impact SI validé non chiffré dans le WBS : $impactRef',
          description:
              'L’impact « ${finding.targetName} » ($impactRef, ${finding.actionType.label}, niveau ${finding.impactLevel.label}) est validé mais aucun lot Build WBS n’en porte la charge (`impactFindingIds`).',
          targetRef: impactRef,
          suggestion:
              'Rattachez $impactRef à un lot WBS existant ou lancez le pré-remplissage depuis le projet.',
        );
      }
    }

    // 5b. COST-EXISTING-COSTED : Lot ne portant que des artefacts déjà en place
    for (final wbs in cost.wbsItems) {
      if (wbs.uxScreenIds.isNotEmpty ||
          wbs.qaFeatureIds.isNotEmpty ||
          wbs.tddSuiteIds.isNotEmpty) {
        continue;
      }
      final states = <ImplementationState?>[
        if (wbs.requirementIds.isNotEmpty)
          CostImplementationScope.stateOfRequirements(
            project,
            wbs.requirementIds,
          ),
        for (final ref in wbs.businessObjectIds)
          if (project.findBusinessObject(ref) case final object?)
            project.implementationStateOf(object.id)
          else
            null,
        for (final ref in wbs.impactFindingIds)
          project.impactAnalysis.findings
              .where((f) => CostImpactLinks.matchesRef(f, ref))
              .map((f) => project.implementationStateOf(f.id))
              .firstOrNull,
      ];
      if (states.isEmpty ||
          states.any((state) => state != ImplementationState.existing)) {
        continue;
      }
      final wbsRef = wbs.code.trim().isNotEmpty ? wbs.code.trim() : wbs.id;
      addIssue(
        id: 'cost_existing_costed_${wbs.id}',
        severity: CoherenceSeverity.warning,
        stage: CostForgeStage.buildWbs,
        code: 'COST-EXISTING-COSTED',
        title: 'Le lot $wbsRef chiffre uniquement de l’existant',
        description:
            'Tous les éléments liés au lot « ${wbs.title} » ($wbsRef) sont marqués « Existant » : sa charge gonfle le budget Build.',
        targetRef: wbsRef,
        suggestion:
            'Supprimez $wbsRef, ou passez les éléments concernés à « À modifier » s’ils doivent évoluer.',
      );
    }

    // 5c. COST-HOTSPOT-RESOLVED : Provision encore active sur un Hotspot résolu
    for (final risk in cost.riskItems) {
      if (risk.expectedDays <= 0.0 && risk.expectedFixedCost <= 0.0) continue;
      final linked = [
        for (final entry in project.eventStorming.allHotspots)
          if (_matchesHotspot(
            entry.document.id,
            entry.hotspot,
            risk.linkedHotspotId,
          ))
            entry.hotspot,
      ];
      if (linked.isEmpty || linked.any((hs) => hs.isOpen)) continue;
      final riskRef = risk.code.trim().isNotEmpty ? risk.code.trim() : risk.id;
      addIssue(
        id: 'cost_hotspot_resolved_${risk.id}',
        severity: CoherenceSeverity.warning,
        stage: CostForgeStage.tcoReviewExport,
        code: 'COST-HOTSPOT-RESOLVED',
        title: 'Risque $riskRef encore provisionné sur un Hotspot résolu',
        description:
            'Le Hotspot ${risk.linkedHotspotId} est résolu, mais le risque « ${risk.title} » ($riskRef) pèse toujours dans la provision EMV et le TCO.',
        targetRef: riskRef,
        suggestion:
            'Supprimez $riskRef ou ramenez sa probabilité au niveau du risque résiduel.',
      );
    }

    // 5d. COST-HOTSPOT-UNCOVERED : Hotspots Event Storming ouverts non provisionnés dans le registre des risques
    if (cost.wbsItems.isNotEmpty) {
      for (final entry in project.eventStorming.allHotspots) {
        final doc = entry.document;
        final hs = entry.hotspot;
        if (hs.isResolved) continue;
        final covered = cost.riskItems.any(
          (r) => _matchesHotspot(doc.id, hs, r.linkedHotspotId),
        );
        if (!covered) {
          addIssue(
            id: 'cost_hotspot_uncovered_${doc.id}_${hs.id}',
            severity: hs.severity == EventStormHotspotSeverity.blocker
                ? CoherenceSeverity.error
                : CoherenceSeverity.warning,
            stage: CostForgeStage.tcoReviewExport,
            code: 'COST-HOTSPOT-UNCOVERED',
            title:
                'Hotspot Event Storming sans provision de risque : « ${hs.question} »',
            description:
                'Le Hotspot ${hs.id} (${hs.severity.label}, contexte « ${doc.meta.boundedContext} », étape ${entry.stepNumber}) n’est relié à aucun risque budgétaire EMV (`linkedHotspotId`).',
            targetRef: hs.id,
            suggestion:
                'Créez une entrée dans le registre des risques rattachée au Hotspot ${hs.id} afin d’en chiffrer l’EMV.',
          );
        }
      }
    }

    // 6. COST-OBJECT-DUPLICATED : Même objet métier chiffré dans plusieurs lots Data & Modélisation
    if (cost.wbsItems.length > 1) {
      final dataLotsByObjectKey = <String, List<CostWbsItemSpec>>{};
      final objectLabelByKey = <String, String>{};
      for (final obj in project.businessObjects) {
        final key = (obj.technicalName.trim().isNotEmpty
                ? obj.technicalName
                : obj.id)
            .trim()
            .toLowerCase();
        objectLabelByKey[key] = obj.name;
      }

      for (final wbs in cost.wbsItems) {
        if (wbs.discipline != CostDiscipline.dataModel) continue;
        final seenInThisLot = <String>{};
        for (final ref in wbs.businessObjectIds) {
          final norm = ref.trim().toLowerCase();
          if (norm.isEmpty) continue;
          final matchedObj = project.findBusinessObject(ref);
          final key = matchedObj != null
              ? (matchedObj.technicalName.trim().isNotEmpty
                        ? matchedObj.technicalName
                        : matchedObj.id)
                    .trim()
                    .toLowerCase()
              : norm;
          if (seenInThisLot.add(key)) {
            (dataLotsByObjectKey[key] ??= <CostWbsItemSpec>[]).add(wbs);
            objectLabelByKey.putIfAbsent(key, () => matchedObj?.name ?? ref);
          }
        }
      }

      for (final entry in dataLotsByObjectKey.entries) {
        if (entry.value.length <= 1) continue;
        final label = objectLabelByKey[entry.key] ?? entry.key;
        final lotCodes = entry.value
            .map((w) => w.code.trim().isNotEmpty ? w.code.trim() : w.id)
            .join(', ');
        addIssue(
          id: 'cost_object_duplicated_${entry.key}',
          severity: CoherenceSeverity.warning,
          stage: CostForgeStage.buildWbs,
          code: 'COST-OBJECT-DUPLICATED',
          title: 'Double comptage potentiel sur l’objet métier « $label »',
          description:
              'L’objet métier « $label » est rattaché à ${entry.value.length} lots Data & Modélisation distincts ($lotCodes). En chiffrage projet, un objet mutualisé ne doit être modélisé et persisté qu’une seule fois dans le socle Data.',
          targetRef: label,
          suggestion:
              'Fusionnez la modélisation de « $label » dans un unique lot socle Data (`isSharedCore: true`) ou retirez-le des lots redondants.',
        );
      }
    }

    issues.sort((a, b) {
      final bySeverity = a.severity.index.compareTo(b.severity.index);
      if (bySeverity != 0) return bySeverity;
      final byStage = a.stage.index.compareTo(b.stage.index);
      if (byStage != 0) return byStage;
      final byCode = a.code.compareTo(b.code);
      if (byCode != 0) return byCode;
      return a.id.compareTo(b.id);
    });
    return List<CostCoherenceIssue>.unmodifiable(issues);
  }

  static bool _matchesRequirement(FunctionalRequirement req, String ref) {
    final needle = ref.trim().toLowerCase();
    if (needle.isEmpty) return false;
    return req.id.toLowerCase() == needle ||
        (req.code.trim().isNotEmpty && req.code.trim().toLowerCase() == needle);
  }

  static bool _matchesScreen(UxScreenSpec screen, String ref) {
    final needle = ref.trim().toLowerCase();
    if (needle.isEmpty) return false;
    return screen.id.toLowerCase() == needle ||
        (screen.code.trim().isNotEmpty &&
            screen.code.trim().toLowerCase() == needle) ||
        (screen.routeId.trim().isNotEmpty &&
            screen.routeId.trim().toLowerCase() == needle) ||
        screen.name.toLowerCase() == needle;
  }

  static bool _matchesHotspot(
    String docId,
    EventStormHotspot hotspot,
    String ref,
  ) {
    final needle = ref.trim().toLowerCase();
    if (needle.isEmpty) return false;
    return hotspot.id.toLowerCase() == needle ||
        '$docId:${hotspot.id}'.toLowerCase() == needle;
  }

  static String _sanitizeId(String raw) {
    final cleaned = raw
        .trim()
        .replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return cleaned.isEmpty ? 'cost_coh_issue' : cleaned;
  }
}
