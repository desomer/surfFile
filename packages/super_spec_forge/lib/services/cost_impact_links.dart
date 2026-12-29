/// Règles pures reliant les impacts SI validés au chiffrage WBS : références qualifiées par FEAT, calibrage et couverture ([CostImpactLinks]).
library;

import '../models/business_object_spec.dart';
import '../models/cost/cost_wbs_item_spec.dart';
import '../models/enterprise_rate_card.dart';
import '../models/impact_analysis_spec.dart';
import '../models/implementation_state.dart';
import '../models/spec_forge_project.dart';

/// Correspondances entre les constats d'impact ([ImpactFindingSpec]) et les lots
/// WBS ([CostWbsItemSpec.impactFindingIds]).
///
/// Les identifiants et codes d'impact (`IMP-001`…) ne sont uniques qu'au sein d'une
/// FEAT : en portée « Tout le projet », ils sont donc toujours qualifiés par leur
/// FEAT propriétaire via [qualifiedId] et [qualifiedCode].
abstract final class CostImpactLinks {
  /// Identifiant d'impact unique à l'échelle du projet.
  static String qualifiedId(String featureId, String findingId) =>
      '$featureId::$findingId';

  /// Code d'impact lisible à l'échelle du projet (ex. `FEAT-02:IMP-001`).
  static String qualifiedCode(String featureCode, String findingCode) =>
      findingCode.trim().isEmpty ? '' : '$featureCode:${findingCode.trim()}';

  /// Libellé court d'un constat : son code, ou à défaut son identifiant.
  static String refLabel(ImpactFindingSpec finding) =>
      finding.code.trim().isNotEmpty ? finding.code.trim() : finding.id;

  /// Indique si [ref] désigne [finding] par son identifiant ou son code.
  static bool matchesRef(ImpactFindingSpec finding, String ref) {
    final needle = _norm(ref);
    return needle.isNotEmpty &&
        (_norm(finding.id) == needle || _norm(finding.code) == needle);
  }

  /// Calibre initial du travail à mener sur l'actif existant, ou `null` si aucun
  /// travail n'est attendu (réutilisation à faible impact).
  ///
  /// La création d'un nouvel actif reste modérée : sa réalisation est déjà portée
  /// par les lots des exigences, seul le raccordement au SI est chiffré ici.
  static CostTShirtSize? sizeFor(ImpactFindingSpec finding) {
    final (low, medium, high) = switch (finding.actionType) {
      ImpactActionType.reuse => (null, CostTShirtSize.xs, CostTShirtSize.s),
      ImpactActionType.extend || ImpactActionType.integrate => (
        CostTShirtSize.s,
        CostTShirtSize.m,
        CostTShirtSize.l,
      ),
      ImpactActionType.modify => (
        CostTShirtSize.s,
        CostTShirtSize.l,
        CostTShirtSize.xl,
      ),
      ImpactActionType.createNew => (
        CostTShirtSize.s,
        CostTShirtSize.s,
        CostTShirtSize.m,
      ),
    };
    return switch (finding.impactLevel) {
      ImpactLevel.low => low,
      ImpactLevel.medium => medium,
      ImpactLevel.high => high,
    };
  }

  /// Pôle réalisant le travail décrit par [finding].
  static CostDiscipline disciplineFor(ImpactFindingSpec finding) {
    if (finding.targetKind == ImpactTargetKind.businessObject) {
      return CostDiscipline.dataModel;
    }
    return switch (finding.actionType) {
      ImpactActionType.integrate ||
      ImpactActionType.reuse => CostDiscipline.integration,
      ImpactActionType.extend ||
      ImpactActionType.modify ||
      ImpactActionType.createNew => CostDiscipline.backend,
    };
  }

  /// Vrai si [finding] est validé, pas déjà en place dans le SI, et induit une
  /// charge à budgéter dans [project].
  static bool requiresCosting(
    ImpactFindingSpec finding,
    SpecForgeProject project,
  ) =>
      finding.status == ImpactDecisionStatus.accepted &&
      project.implementationStateOf(finding.id) !=
          ImplementationState.existing &&
      sizeFor(finding) != null;

  /// Indique si [finding] est chiffré, soit par un lot qui le référence, soit, pour
  /// un objet métier, par le lot Data qui modélise déjà cet objet.
  static bool isCovered(
    ImpactFindingSpec finding,
    Iterable<CostWbsItemSpec> wbsItems,
    Iterable<BusinessObjectSpec> businessObjects,
  ) {
    if (wbsItems.any(
      (w) => w.impactFindingIds.any((ref) => matchesRef(finding, ref)),
    )) {
      return true;
    }
    if (finding.targetKind != ImpactTargetKind.businessObject) return false;

    final targetRefs = <String>{
      _norm(finding.targetId),
      _norm(finding.targetCode),
      _norm(finding.targetName),
    }..remove('');
    for (final object in businessObjects) {
      final objectRefs = <String>{
        _norm(object.id),
        _norm(object.technicalName),
        _norm(object.name),
      }..remove('');
      if (objectRefs.any(targetRefs.contains)) {
        targetRefs.addAll(objectRefs);
        break;
      }
    }
    return wbsItems.any(
      (w) =>
          w.discipline == CostDiscipline.dataModel &&
          w.businessObjectIds.any((ref) => targetRefs.contains(_norm(ref))),
    );
  }

  /// Vrai si [item] ne porte que des impacts SI, sans autre artefact lié.
  static bool isPureImpactLot(CostWbsItemSpec item) =>
      item.impactFindingIds.isNotEmpty &&
      item.requirementIds.isEmpty &&
      item.businessObjectIds.isEmpty &&
      item.uxScreenIds.isEmpty &&
      item.qaFeatureIds.isEmpty &&
      item.tddSuiteIds.isEmpty;

  static String _norm(String value) => value.trim().toLowerCase();
}
