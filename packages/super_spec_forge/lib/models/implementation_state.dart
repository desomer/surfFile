/// État de réalisation d'un artefact de spécification dans le SI et règles de déduction associées ([ImplementationState]).
library;

import 'business_object_spec.dart';
import 'impact_analysis_spec.dart';
import 'reverse_spec_moderation.dart';
import 'spec_cahier_des_charges.dart';

/// Ce qu'il reste à réaliser pour une exigence, un objet métier ou un impact SI.
///
/// Les états sont portés par la feature (`SpecFeatureSpec.implementationStates`,
/// identifiant d'artefact → état) et non par les artefacts : ceux-ci sont comparés
/// et reconstruits par les synchronisations Design, Reverse et IA.
enum ImplementationState {
  /// Rien n'existe : la totalité du travail est à réaliser (valeur par défaut).
  toCreate('À créer'),

  /// L'existant est à faire évoluer.
  toModify('À modifier'),

  /// Déjà en place et inchangé : aucune charge de réalisation.
  existing('Existant');

  /// Construit un état de réalisation.
  const ImplementationState(this.label);

  /// Libellé lisible en français.
  final String label;

  /// Lit un état (nom ou libellé), ou `null` s'il n'est pas reconnu.
  static ImplementationState? tryFromJson(Object? raw) {
    if (raw is! String) return null;
    final norm = raw.trim().toLowerCase();
    for (final value in values) {
      if (value.name.toLowerCase() == norm ||
          value.label.toLowerCase() == norm) {
        return value;
      }
    }
    return null;
  }

  /// Lit la table des états d'une feature, ou `null` si elle est absente du JSON.
  static Map<String, ImplementationState>? tryParseMap(Object? raw) {
    if (raw is! Map) return null;
    return <String, ImplementationState>{
      for (final entry in raw.entries)
        if ('${entry.key}'.trim().isNotEmpty)
          '${entry.key}': ?tryFromJson(entry.value),
    };
  }

  /// Résume plusieurs états : l'état commun, ou [toModify] s'ils diffèrent
  /// (une partie existe déjà). Retourne [toCreate] pour une liste vide.
  static ImplementationState combine(Iterable<ImplementationState> states) {
    final distinct = states.toSet();
    if (distinct.isEmpty) return toCreate;
    return distinct.length == 1 ? distinct.single : toModify;
  }

  /// Reconnaît comme [existing] les artefacts issus d'un audit Reverse Spec.
  ///
  /// Sert à l'import et aux features enregistrées avant l'apparition des états :
  /// la provenance est lue dans [moderation], puis dans les identifiants propres
  /// à l'import (`exf…`, `obj-…`) et l'origine des impacts. Un élément seulement
  /// documenté, non confirmé dans le code, reste [toCreate].
  static Map<String, ImplementationState> inferFromReverse({
    required ReverseSpecModerationRegistry moderation,
    required SpecCahierDesCharges cahierDesCharges,
    required Iterable<BusinessObjectSpec> businessObjects,
    required Iterable<ImpactFindingSpec> impactFindings,
  }) {
    bool isExisting(
      ReverseSpecArtifactKind kind,
      String id, {
      bool hasReverseSignature = false,
    }) {
      final entry = moderation.entryFor(kind, id);
      if (entry != null &&
          entry.origin == ReverseSpecModerationOrigin.reverseSpec) {
        return entry.assessment != ReverseSpecAssessment.documentedOnly;
      }
      return hasReverseSignature;
    }

    return <String, ImplementationState>{
      for (final req in cahierDesCharges.functionalRequirements)
        if (isExisting(
          ReverseSpecArtifactKind.requirement,
          req.id,
          hasReverseSignature:
              req.id.startsWith('exf_') || req.id.startsWith('exf-'),
        ))
          req.id: existing,
      for (final nfr in cahierDesCharges.nonFunctionalRequirements)
        if (isExisting(ReverseSpecArtifactKind.nfr, nfr.id)) nfr.id: existing,
      for (final object in businessObjects)
        if (isExisting(
          ReverseSpecArtifactKind.businessObject,
          object.id,
          hasReverseSignature: object.id.startsWith('obj-'),
        ))
          object.id: existing,
      for (final finding in impactFindings)
        if (isExisting(
          ReverseSpecArtifactKind.impactFinding,
          finding.id,
          hasReverseSignature: finding.sourceScope == 'reverse_spec',
        ))
          finding.id: existing,
    };
  }
}
