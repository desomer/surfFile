/// Fusion non destructive et idempotente d'une feature issue d'un import
/// Reverse Spec dans une feature déjà présente du projet
/// ([ReverseSpecFeatureMerger]).
///
/// Le contenu existant fait toujours foi : seuls les éléments absents sont
/// ajoutés, et les références internes (objets, exigences, règles, modules,
/// personas) des éléments ajoutés sont réalignées sur les identifiants existants.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../models/business_object_spec.dart';
import '../models/business_rule_spec.dart';
import '../models/event_storming_spec.dart';
import '../models/example_mapping_spec.dart';
import '../models/impact_analysis_spec.dart';
import '../models/implementation_state.dart';
import '../models/qa/gherkin_feature_spec.dart';
import '../models/qa/qa_forge_spec.dart';
import '../models/qa/qa_forge_stage.dart';
import '../models/qa/qa_fixture_spec.dart';
import '../models/qa/tdd_suite_spec.dart';
import '../models/reverse_spec_moderation.dart';
import '../models/spec_cahier_des_charges.dart';
import '../models/spec_forge_stage.dart';
import '../models/spec_initiative.dart';
import '../models/spec_stage_chat.dart';
import '../models/spec_vision.dart';
import 'project_wizard_moderation_tracker.dart';
import 'reverse_kept_difference.dart';
import 'reverse_spec_attribute_catalog.dart';

/// Résultat de la fusion d'une feature importée dans une feature existante.
@immutable
class ReverseSpecFeatureMergeResult {
  /// Construit un résultat de fusion.
  ReverseSpecFeatureMergeResult({
    required this.feature,
    required List<String> divergentRuleCodes,
    Map<String, String> keptFoldableObjects = const <String, String>{},
    List<ReverseSpecRuleDivergence> ruleDivergences =
        const <ReverseSpecRuleDivergence>[],
    List<ReverseKeptDifference> keptDifferences =
        const <ReverseKeptDifference>[],
  }) : keptDifferences = List<ReverseKeptDifference>.unmodifiable(
         keptDifferences,
       ),
       divergentRuleCodes = List<String>.unmodifiable(divergentRuleCodes),
       keptFoldableObjects = Map<String, String>.unmodifiable(
         keptFoldableObjects,
       ),
       ruleDivergences = List<ReverseSpecRuleDivergence>.unmodifiable(
         ruleDivergences,
       );

  /// Feature existante enrichie des éléments manquants.
  final SpecFeatureSpec feature;

  /// Codes des règles conservées telles quelles alors que l'audit les décrit
  /// différemment (à arbitrer par l'utilisateur).
  final List<String> divergentRuleCodes;

  /// Objets nommés sans justification mais conservés : nom → raison.
  final Map<String, String> keptFoldableObjects;

  /// Règles décrites autrement par l'audit, avec la version retenue.
  final List<ReverseSpecRuleDivergence> ruleDivergences;

  /// Valeurs du projet conservées bien que l'audit en propose d'autres (hors
  /// règles de gestion, voir [ruleDivergences]).
  final List<ReverseKeptDifference> keptDifferences;
}

/// Règle dont la version du projet et celle de l'audit diffèrent.
@immutable
class ReverseSpecRuleDivergence {
  /// Construit une divergence.
  const ReverseSpecRuleDivergence({
    required this.key,
    required this.featureName,
    required this.current,
    required this.audited,
    required this.accepted,
  });

  /// Clé stable, à placer dans
  /// [ReverseSpecImportOptions.acceptedAuditRuleKeys] pour prendre la version
  /// de l'audit.
  final String key;

  /// Feature concernée.
  final String featureName;

  /// Version du projet.
  final BusinessRuleSpec current;

  /// Version de l'audit.
  final BusinessRuleSpec audited;

  /// Vrai si la version de l'audit est retenue.
  final bool accepted;
}

/// Fusionne une feature importée dans une feature existante sans doublon.
abstract final class ReverseSpecFeatureMerger {
  /// Enrichit [existing] des éléments de [imported] qui n'y figurent pas encore.
  ///
  /// Un élément rejeté en modération puis supprimé n'est jamais réintroduit.
  ///
  /// [foldedObjects] liste les objets que l'import intègre désormais à leur
  /// parent : leur version nommée est repliée si l'utilisateur ne l'a ni
  /// modifiée ni utilisée ailleurs.
  static ReverseSpecFeatureMergeResult merge({
    required SpecFeatureSpec existing,
    required SpecFeatureSpec imported,
    List<BusinessObjectSpec> foldedObjects = const <BusinessObjectSpec>[],
    Set<String> acceptedRuleKeys = const <String>{},
    DateTime? auditedAt,
  }) {
    final keptFoldable = <String, String>{};
    if (foldedObjects.isNotEmpty) {
      existing = _foldObjects(existing, imported, foldedObjects, keptFoldable);
    }
    final registry = existing.reverseSpecModeration;
    bool rejected(ReverseSpecArtifactKind kind, String id) =>
        registry.entryFor(kind, id)?.status ==
        ReverseSpecModerationStatus.rejected;

    // 1) Aligner les références de l'import sur les identifiants existants.
    final refs = _referenceMap(existing, imported);
    final source = refs.isEmpty
        ? imported
        : SpecFeatureSpec.fromJson(_remap(imported.toJson(), refs));

    // Clés de modération des éléments ajoutés ou enrichis par cette fusion.
    final touched = <String>{};
    final touchedKinds = <ReverseSpecArtifactKind>{};
    void touch(ReverseSpecArtifactKind kind, String id) {
      touched.add(ReverseSpecModerationRegistry.keyFor(kind, id));
      touchedKinds.add(kind);
    }

    final keptDifferences = <ReverseKeptDifference>[];
    T noting<T>(
      T merged,
      T incoming,
      String name,
      Map<String, Object?> Function(T) toJson,
    ) {
      ReverseKeptDifference.collect(
        '${existing.name} / $name',
        kept: toJson(merged),
        audit: toJson(incoming),
        out: keptDifferences,
      );
      return merged;
    }

    // 2) Vision
    final personas = _mergeList<SpecPersona>(
      existing.vision.personas,
      source.vision.personas,
      id: (p) => p.id,
      keys: (p) => [p.name],
      skip: (p) => rejected(ReverseSpecArtifactKind.persona, p.id),
      combine: (kept, incoming) => noting(
        kept.copyWith(
          role: _keep(kept.role, incoming.role),
          goals: _keepAll(kept.goals, incoming.goals),
          painPoints: _keepAll(kept.painPoints, incoming.painPoints),
        ),
        incoming,
        kept.name,
        (p) => p.toJson(),
      ),
      onAdded: (p) => touch(ReverseSpecArtifactKind.persona, p.id),
      onEnriched: (p) => touch(ReverseSpecArtifactKind.persona, p.id),
    );
    final vision = existing.vision.copyWith(
      ideaSummary: _keep(existing.vision.ideaSummary, source.vision.ideaSummary),
      valueProposition: _keep(
        existing.vision.valueProposition,
        source.vision.valueProposition,
      ),
      objectives: existing.vision.objectives.isEmpty
          ? source.vision.objectives
          : existing.vision.objectives,
      personas: personas,
    );

    // 3) Cahier des charges
    final cdc = existing.cahierDesCharges;
    final cahierDesCharges = cdc.copyWith(
      modules: _mergeList<SpecModule>(
        cdc.modules,
        source.cahierDesCharges.modules,
        id: (m) => m.id,
        keys: (m) => [m.name],
      ),
      functionalRequirements: _mergeList<FunctionalRequirement>(
        cdc.functionalRequirements,
        source.cahierDesCharges.functionalRequirements,
        id: (r) => r.id,
        keys: (r) => [r.title],
        skip: (r) => rejected(ReverseSpecArtifactKind.requirement, r.id),
        combine: (kept, incoming) => noting(
          kept.copyWith(
            description: _keep(kept.description, incoming.description),
            moduleId: _keep(kept.moduleId, incoming.moduleId),
            actorIds: _keepAll(kept.actorIds, incoming.actorIds),
            acceptanceCriteria: _keepAll(
              kept.acceptanceCriteria,
              incoming.acceptanceCriteria,
            ),
          ),
          incoming,
          kept.code,
          (r) => r.toJson(),
        ),
        onAdded: (r) => touch(ReverseSpecArtifactKind.requirement, r.id),
        onEnriched: (r) => touch(ReverseSpecArtifactKind.requirement, r.id),
      ),
      useCases: _mergeList<UseCaseSpec>(
        cdc.useCases,
        source.cahierDesCharges.useCases,
        id: (u) => u.id,
        keys: (u) => [u.title],
        skip: (u) => rejected(ReverseSpecArtifactKind.useCase, u.id),
        combine: (kept, incoming) => noting(
          kept.copyWith(
            actorId: _keep(kept.actorId, incoming.actorId),
            preconditions: _keepAll(kept.preconditions, incoming.preconditions),
            mainFlow: _keepAll(kept.mainFlow, incoming.mainFlow),
            alternativeFlows: _keepAll(
              kept.alternativeFlows,
              incoming.alternativeFlows,
            ),
            postconditions: _keepAll(
              kept.postconditions,
              incoming.postconditions,
            ),
          ),
          incoming,
          kept.title,
          (u) => u.toJson(),
        ),
        onAdded: (u) => touch(ReverseSpecArtifactKind.useCase, u.id),
        onEnriched: (u) => touch(ReverseSpecArtifactKind.useCase, u.id),
      ),
    );

    // 4) Event Storming : un document par Bounded Context
    final eventStormDocs = _mergeList<EventStormDocument>(
      existing.eventStorming.documents,
      source.eventStorming.documents,
      id: (d) => d.id,
      keys: (d) => [d.meta.boundedContext],
      skip: (d) => rejected(ReverseSpecArtifactKind.eventStorm, d.id),
      combine: _mergeEventStormDocument,
      onAdded: (d) => touch(ReverseSpecArtifactKind.eventStorm, d.id),
      onEnriched: (d) => touch(ReverseSpecArtifactKind.eventStorm, d.id),
    );

    // 5) Recherche d'impact
    final usedImpactCodes = _codes(
      existing.impactAnalysis.findings.map((f) => f.code),
    );
    final findings = _mergeList<ImpactFindingSpec>(
      existing.impactAnalysis.findings,
      source.impactAnalysis.findings,
      id: (f) => f.id,
      keys: (f) => ['${f.targetKind.name}|${f.targetId}|${f.rationale}'],
      skip: (f) => rejected(ReverseSpecArtifactKind.impactFinding, f.id),
      prepare: (f) =>
          f.copyWith(code: _uniqueCode(f.code, 'IMP', usedImpactCodes)),
      onAdded: (f) => touch(ReverseSpecArtifactKind.impactFinding, f.id),
    );

    // 6) Objets métier
    final businessObjects = _mergeList<BusinessObjectSpec>(
      existing.businessObjects,
      source.businessObjects,
      id: (o) => o.id,
      keys: (o) => [o.technicalName, o.name],
      skip: (o) => rejected(ReverseSpecArtifactKind.businessObject, o.id),
      combine: (kept, incoming) => noting(
        _mergeBusinessObject(kept, incoming),
        incoming,
        kept.name,
        (o) => o.toJson(),
      ),
      onAdded: (o) => touch(ReverseSpecArtifactKind.businessObject, o.id),
      onEnriched: (o) => touch(ReverseSpecArtifactKind.businessObject, o.id),
    );

    // 7) Règles de gestion
    final divergentRuleCodes = <String>[];
    final ruleDivergences = <ReverseSpecRuleDivergence>[];
    final businessRules = _mergeList<BusinessRuleSpec>(
      existing.businessRules,
      source.businessRules,
      id: (r) => r.id,
      keys: (r) => [r.title],
      skip: (r) => rejected(ReverseSpecArtifactKind.businessRule, r.id),
      combine: (kept, incoming) {
        if (_norm(kept.title) != _norm(incoming.title) ||
            _norm(kept.trigger) != _norm(incoming.trigger) ||
            _norm(kept.condition) != _norm(incoming.condition) ||
            _norm(kept.effect) != _norm(incoming.effect)) {
          final key = '${existing.id}|${kept.id}';
          final accepted = acceptedRuleKeys.contains(key);
          ruleDivergences.add(
            ReverseSpecRuleDivergence(
              key: key,
              featureName: existing.name,
              current: kept,
              audited: incoming,
              accepted: accepted,
            ),
          );
          if (accepted) {
            return kept.copyWith(
              title: incoming.title,
              trigger: incoming.trigger,
              condition: incoming.condition,
              effect: incoming.effect,
              description: _keep(incoming.description, kept.description),
              errorMessage: _keep(incoming.errorMessage, kept.errorMessage),
            );
          }
          divergentRuleCodes.add(kept.code);
        }
        return kept;
      },
      onAdded: (r) => touch(ReverseSpecArtifactKind.businessRule, r.id),
    );

    // 8) Example Mapping
    final usedStoryCodes = _codes(existing.exampleMappings.map((s) => s.code));
    final exampleMappings = _mergeList<ExampleMapStory>(
      existing.exampleMappings,
      source.exampleMappings,
      id: (s) => s.id,
      keys: (s) => [s.title],
      // Les tableaux importés portent un identifiant dérivé du plan (donc
      // variable d'un import à l'autre) : un seul est conservé par feature.
      isSame: (kept, incoming) =>
          kept.id.startsWith(_importedStoryPrefix) &&
          incoming.id.startsWith(_importedStoryPrefix),
      skip: (s) => rejected(ReverseSpecArtifactKind.exampleMapping, s.id),
      combine: _mergeExampleStory,
      prepare: (s) => s.copyWith(code: _uniqueCode(s.code, 'EM', usedStoryCodes)),
      onAdded: (s) => touch(ReverseSpecArtifactKind.exampleMapping, s.id),
      onEnriched: (s) => touch(ReverseSpecArtifactKind.exampleMapping, s.id),
    );

    // 9) QA
    final qaSpec = _mergeQa(
      existing.qaSpec,
      source.qaSpec,
      rejected: rejected,
      touch: touch,
      touchedKinds: touchedKinds,
      mergeSuite: (kept, incoming) => noting(
        _mergeTddSuite(kept, incoming, auditedAt),
        incoming,
        kept.name,
        (s) => s.toJson(),
      ),
    );

    // Ce que l'audit constate dans le code existe ; une évolution prévue le reste.
    final mergedIds = <String>{
      for (final r in cahierDesCharges.functionalRequirements) r.id,
      for (final n in cahierDesCharges.nonFunctionalRequirements) n.id,
      for (final o in businessObjects) o.id,
      for (final f in findings) f.id,
    };
    final implementationStates = <String, ImplementationState>{
      ...existing.implementationStates,
      for (final entry in imported.implementationStates.entries)
        if (existing.implementationStateOf(refs[entry.key] ?? entry.key) !=
            ImplementationState.toModify)
          refs[entry.key] ?? entry.key: entry.value,
    }..removeWhere((id, _) => !mergedIds.contains(id));

    final merged = existing.copyWith(
      implementationStates: implementationStates,
      vision: vision,
      cahierDesCharges: cahierDesCharges,
      eventStorming: existing.eventStorming.copyWith(documents: eventStormDocs),
      impactAnalysis: existing.impactAnalysis.copyWith(
        summary: _keep(
          existing.impactAnalysis.summary,
          source.impactAnalysis.summary,
        ),
        findings: findings,
      ),
      businessObjects: businessObjects,
      businessRules: businessRules,
      exampleMappings: exampleMappings,
      qaSpec: qaSpec,
      stageStates: <SpecForgeStage, SpecStageState>{
        for (final stage in SpecFeatureSpec.featureScopedStages)
          stage: existing
              .stageStateFor(stage)
              .copyWith(
                status: _stageStatus(
                  existing.stageStateFor(stage).status,
                  source.stageStateFor(stage).status,
                  changed: ProjectWizardModerationTracker.specKindsForStage(
                    stage,
                  ).any(touchedKinds.contains),
                ),
              ),
      },
      reverseSpecModeration: registry.mergeOverwriting(
        source.reverseSpecModeration.whereEntries(
          (entry) => touched.contains(entry.compositeKey),
        ),
      ),
    );
    return ReverseSpecFeatureMergeResult(
      feature: merged,
      divergentRuleCodes: divergentRuleCodes,
      keptFoldableObjects: keptFoldable,
      ruleDivergences: ruleDivergences,
      keptDifferences: keptDifferences,
    );
  }

  static const String _importedStoryPrefix = 'em_story_';

  /// Associe chaque identifiant ou code importé à son équivalent existant.
  static Map<String, String> _referenceMap(
    SpecFeatureSpec existing,
    SpecFeatureSpec imported,
  ) {
    final refs = <String, String>{};

    void align<T>(
      List<T> kept,
      List<T> incoming, {
      required String Function(T) id,
      required List<String> Function(T) keys,
      String Function(T)? code,
      String codePrefix = '',
    }) {
      final incomingIds = {for (final item in incoming) id(item)};
      final usedCodes = code == null ? <String>{} : _codes(kept.map(code));
      for (final item in incoming) {
        final match = _findMatch(kept, item, id: id, keys: keys);
        if (match != null) {
          final keptId = id(match);
          if (keptId != id(item) && !incomingIds.contains(keptId)) {
            refs[id(item)] = keptId;
          }
        }
        if (code == null || code(item).trim().isEmpty) continue;
        final target = match != null
            ? code(match)
            : (codePrefix.isEmpty
                  ? code(item)
                  : _uniqueCode(code(item), codePrefix, usedCodes));
        if (target.trim().isNotEmpty && target != code(item)) {
          refs[code(item)] = target;
        }
      }
    }

    align<BusinessObjectSpec>(
      existing.businessObjects,
      imported.businessObjects,
      id: (o) => o.id,
      keys: (o) => [o.technicalName, o.name],
    );
    align<SpecPersona>(
      existing.vision.personas,
      imported.vision.personas,
      id: (p) => p.id,
      keys: (p) => [p.name],
    );
    align<SpecModule>(
      existing.cahierDesCharges.modules,
      imported.cahierDesCharges.modules,
      id: (m) => m.id,
      keys: (m) => [m.name],
    );
    align<FunctionalRequirement>(
      existing.cahierDesCharges.functionalRequirements,
      imported.cahierDesCharges.functionalRequirements,
      id: (r) => r.id,
      keys: (r) => [r.title],
      code: (r) => r.code,
      codePrefix: 'EXF',
    );
    align<BusinessRuleSpec>(
      existing.businessRules,
      imported.businessRules,
      id: (r) => r.id,
      keys: (r) => [r.title],
      code: (r) => r.code,
    );
    return refs;
  }

  static Object? _remap(Object? node, Map<String, String> refs) {
    if (node is String) return refs[node] ?? node;
    if (node is List) return [for (final item in node) _remap(item, refs)];
    if (node is Map) {
      return <String, Object?>{
        for (final entry in node.entries)
          '${entry.key}': _remap(entry.value, refs),
      };
    }
    return node;
  }

  static T? _findMatch<T>(
    List<T> kept,
    T incoming, {
    required String Function(T) id,
    required List<String> Function(T) keys,
    bool Function(T kept, T incoming)? isSame,
  }) {
    for (final item in kept) {
      if (id(item) == id(incoming)) return item;
    }
    if (isSame != null) {
      for (final item in kept) {
        if (isSame(item, incoming)) return item;
      }
    }
    final incomingKeys = keys(incoming).map(_norm).toList(growable: false);
    for (var i = 0; i < incomingKeys.length; i++) {
      if (incomingKeys[i].isEmpty) continue;
      for (final item in kept) {
        if (_norm(keys(item)[i]) == incomingKeys[i]) return item;
      }
    }
    return null;
  }

  /// Conserve [kept] dans son ordre et ajoute les éléments absents de [incoming].
  static List<T> _mergeList<T>(
    List<T> kept,
    List<T> incoming, {
    required String Function(T) id,
    required List<String> Function(T) keys,
    bool Function(T kept, T incoming)? isSame,
    bool Function(T)? skip,
    T Function(T kept, T incoming)? combine,
    T Function(T)? prepare,
    void Function(T)? onAdded,
    void Function(T)? onEnriched,
  }) {
    final result = List<T>.of(kept);
    for (final item in incoming) {
      // Le rapprochement ne porte que sur [kept] : deux éléments homonymes d'un
      // même audit restent distincts.
      final match = _findMatch(kept, item, id: id, keys: keys, isSame: isSame);
      if (match != null) {
        if (combine == null) continue;
        final index = kept.indexWhere((k) => identical(k, match));
        final next = combine(result[index], item);
        if (next == result[index]) continue;
        result[index] = next;
        onEnriched?.call(next);
        continue;
      }
      if (skip?.call(item) ?? false) continue;
      final added = prepare?.call(item) ?? item;
      result.add(added);
      onAdded?.call(added);
    }
    return result;
  }

  /// Remplace dans [feature] chaque objet de [folded] resté tel qu'importé par
  /// un sous-objet de son parent ; [kept] reçoit la raison des autres.
  static SpecFeatureSpec _foldObjects(
    SpecFeatureSpec feature,
    SpecFeatureSpec imported,
    List<BusinessObjectSpec> folded,
    Map<String, String> kept,
  ) {
    var objects = feature.businessObjects;
    final removed = <String>{};
    final importedIds = {for (final o in imported.businessObjects) o.id};
    // Tout usage hors des attributs d'objets : règles, flux, QA, écrans…
    final json = feature.toJson()
      ..remove('businessObjects')
      ..remove('objectSyncBaselines')
      ..remove('reverseSpecModeration')
      ..remove('implementationStates')
      ..remove('existingFingerprints')
      ..remove('closures')
      ..remove('coherenceIssues')
      ..remove('stageStates');
    final elsewhere = jsonEncode(json);

    final pending = List<BusinessObjectSpec>.of(folded);
    final reasons = <String, String>{};
    // Un repli peut en permettre un autre : répéter tant que l'on progresse.
    for (var progress = true; progress;) {
      progress = false;
      for (final reference in pending.toList()) {
        final object = objects.where((o) => o.id == reference.id).firstOrNull;
        if (object == null) {
          pending.remove(reference);
          continue;
        }
        String? reason;
        List<BusinessObjectSpec>? next;
        if (!_isAsImported(object, reference)) {
          reason = 'modifié dans le projet ou décrit autrement par l’audit';
        } else if (elsewhere.contains('"${object.id}"')) {
          reason = 'utilisé par un autre élément de la feature';
        } else {
          next = _inlineObject(objects, object, importedIds);
          if (next == null) reason = 'aucun attribut parent ne peut l’accueillir';
        }
        if (next == null) {
          reasons[object.name] = reason!;
          continue;
        }
        objects = next;
        removed.add(object.id);
        reasons.remove(object.name);
        pending.remove(reference);
        progress = true;
      }
    }
    kept.addAll(reasons);
    if (removed.isEmpty) return feature;
    return feature.copyWith(
      businessObjects: objects,
      objectSyncBaselines: {
        for (final entry in feature.objectSyncBaselines.entries)
          if (!removed.contains(entry.key)) entry.key: entry.value,
      },
      reverseSpecModeration: feature.reverseSpecModeration.whereEntries(
        (entry) =>
            entry.artifactKind != ReverseSpecArtifactKind.businessObject ||
            !removed.contains(entry.artifactId),
      ),
    );
  }

  /// Déplace les champs de [object] dans le seul attribut qui le référence, ou
  /// retourne `null` si ce n'est pas possible sans perte.
  static List<BusinessObjectSpec>? _inlineObject(
    List<BusinessObjectSpec> objects,
    BusinessObjectSpec object,
    Set<String> importedIds,
  ) {
    var uses = 0;
    BusinessAttribute replace(BusinessAttribute attribute) {
      if (attribute.type == BusinessAttributeType.reference &&
          attribute.referenceObjectId == object.id) {
        uses++;
        return attribute.copyWith(
          type: BusinessAttributeType.object,
          referenceObjectId: '',
          children: object.attributes,
        );
      }
      if (attribute.children.isEmpty) return attribute;
      return attribute.copyWith(
        children: [for (final child in attribute.children) replace(child)],
      );
    }

    final next = <BusinessObjectSpec>[];
    for (var other in objects) {
      if (other.id == object.id) continue;
      if (other.extendsObjectId == object.id) return null;
      final links = other.relations.where((r) => r.targetObjectId == object.id);
      if (links.isNotEmpty) {
        // Une relation issue d'un ancien import est remplacée par l'attribut
        // que cet import apporte au même parent.
        if (!importedIds.contains(other.id) ||
            !links.every((r) => _importedRelationId.hasMatch(r.id))) {
          return null;
        }
        uses++;
        other = other.copyWith(
          relations: [
            for (final r in other.relations)
              if (r.targetObjectId != object.id) r,
          ],
        );
      }
      final before = uses;
      final attributes = [for (final a in other.attributes) replace(a)];
      final updated = uses == before
          ? other
          : other.copyWith(attributes: attributes);
      if (updated.totalAttributeCount >
          BusinessObjectSpec.maxAttributesPerObject) {
        return null;
      }
      next.add(updated);
    }
    return uses == 1 ? next : null;
  }

  /// Vrai si [object] ne contient que ce que l'import y a mis.
  static bool _isAsImported(
    BusinessObjectSpec object,
    BusinessObjectSpec reference,
  ) {
    if (object.aggregateRoot ||
        object.name != reference.name ||
        object.repositoryAlias != null ||
        object.extendsObjectId != null ||
        object.relations.isNotEmpty ||
        object.lifecycleStates.isNotEmpty ||
        object.lifecycleTransitions.isNotEmpty) {
      return false;
    }
    bool sameText(String kept, String audited) =>
        kept.isEmpty || kept == audited;
    bool same(List<BusinessAttribute> kept, List<BusinessAttribute> audited) {
      final byName = {for (final a in audited) _norm(a.name): a};
      return kept.every((a) {
        final source = byName[_norm(a.name)];
        if (source == null) return false;
        if (ReverseSpecAttributeCatalog.isUndetailed(a)) return true;
        // Un sous-objet déjà replié est lui aussi conforme à l'audit.
        final nested =
            a.type == BusinessAttributeType.object &&
            source.type == BusinessAttributeType.reference;
        return (nested ||
                (a.type == source.type &&
                    a.referenceObjectId == source.referenceObjectId &&
                    same(a.children, source.children))) &&
            a.required == source.required &&
            a.nullable == source.nullable &&
            a.unique == source.unique &&
            a.isArray == source.isArray &&
            a.defaultValue == source.defaultValue &&
            a.estimatedMaxRows == source.estimatedMaxRows &&
            listEquals(a.enumValues, source.enumValues) &&
            sameText(a.description, source.description) &&
            sameText(a.constraints, source.constraints) &&
            (a.schemaConstraints.isEmpty ||
                a.schemaConstraints == source.schemaConstraints);
      });
    }

    return same(object.attributes, reference.attributes);
  }

  static BusinessObjectSpec _mergeBusinessObject(
    BusinessObjectSpec kept,
    BusinessObjectSpec incoming,
  ) {
    final incomingNames = {for (final a in incoming.attributes) _norm(a.name)};
    final attributes = <BusinessAttribute>[
      for (final a in kept.attributes)
        // `enhancement_enhancementDone` faisait doublon avec le sous-objet
        // `enhancement`, qui porte désormais ce champ.
        if (!incomingNames.contains(
          _norm(ReverseSpecAttributeCatalog.flattenedPathRoot(a) ?? ''),
        ))
          a,
    ];
    final relations = <BusinessRelation>[...kept.relations];
    final usedIds = <String>{
      for (final a in kept.attributes) a.id,
      for (final r in kept.relations) r.id,
    };
    bool dropImportedRelation(String target) {
      final index = relations.indexWhere(
        (r) =>
            r.targetObjectId == target && _importedRelationId.hasMatch(r.id),
      );
      if (index < 0) return false;
      relations.removeAt(index);
      return true;
    }

    var budget =
        BusinessObjectSpec.maxAttributesPerObject -
        attributes.fold<int>(0, (sum, a) => sum + a.totalAttributeCount);
    for (final attr in incoming.attributes) {
      final isReference = attr.type == BusinessAttributeType.reference;
      final index = attributes.indexWhere(
        (a) => _norm(a.name) == _norm(attr.name),
      );
      if (index >= 0) {
        final current = attributes[index];
        final next = _mergeAttribute(current, attr);
        final growth = next.totalAttributeCount - current.totalAttributeCount;
        if (growth > budget) continue;
        budget -= growth;
        attributes[index] = next;
        // Le lien est maintenant porté par l'attribut lui-même.
        if (next.type == BusinessAttributeType.reference &&
            current.type != BusinessAttributeType.reference) {
          dropImportedRelation(next.referenceObjectId);
        }
        continue;
      }
      if (isReference && !dropImportedRelation(attr.referenceObjectId)) {
        // Lien déjà présent sous un autre nom choisi par l'utilisateur.
        final renamed =
            relations.any((r) => r.targetObjectId == attr.referenceObjectId) ||
            attributes.any(
              (a) =>
                  a.referenceObjectId == attr.referenceObjectId &&
                  !incomingNames.contains(_norm(a.name)),
            );
        if (renamed) continue;
      }
      if (attr.totalAttributeCount > budget) continue;
      budget -= attr.totalAttributeCount;
      attributes.add(attr.copyWith(id: _uniqueId(attr.id, usedIds)));
    }

    // Une relation est reconnue à sa cible et non à son nom, que l'utilisateur
    // a pu changer : seuls les liens en surnombre sont ajoutés.
    final remainingLinks = <String, int>{};
    for (final target in [
      for (final a in attributes)
        if (a.type == BusinessAttributeType.reference) a.referenceObjectId,
      for (final r in relations) r.targetObjectId,
    ]) {
      remainingLinks[target] = (remainingLinks[target] ?? 0) + 1;
    }
    bool alreadyLinked(String target) {
      final remaining = remainingLinks[target] ?? 0;
      if (remaining == 0) return false;
      remainingLinks[target] = remaining - 1;
      return true;
    }

    for (final attr in incoming.attributes) {
      if (attr.type == BusinessAttributeType.reference) {
        alreadyLinked(attr.referenceObjectId);
      }
    }
    final memberNames = <String>{
      for (final a in attributes) _norm(a.name),
      for (final r in relations) _norm(r.name),
    };
    for (final rel in incoming.relations) {
      if (rel.targetObjectId == kept.id) continue;
      if (alreadyLinked(rel.targetObjectId)) continue;
      var name = rel.name;
      for (var i = 1; !memberNames.add(_norm(name)); i++) {
        name = i == 1 ? '${rel.name}_lien' : '${rel.name}_lien_$i';
      }
      relations.add(rel.copyWith(id: _uniqueId(rel.id, usedIds), name: name));
    }
    final lifecycle = mergeLifecycle(kept, incoming);
    return kept.copyWith(
      valueObject: kept.valueObject || incoming.valueObject,
      description: _keep(kept.description, incoming.description),
      attributes: attributes,
      relations: relations,
      lifecycleStates: lifecycle.states,
      lifecycleTransitions: lifecycle.transitions,
    );
  }

  /// Complète états et transitions de [kept] sans écraser les saisies.
  ///
  /// La nature (initial, final) d'un état n'est corrigée que si elle avait été
  /// devinée par un ancien import et que l'audit la prouve désormais.
  static ({List<LifecycleState> states, List<LifecycleTransition> transitions})
  mergeLifecycle(BusinessObjectSpec kept, BusinessObjectSpec incoming) {
    final known = kept.lifecycleStates;
    if (known.isEmpty) {
      return (
        states: incoming.lifecycleStates,
        transitions: kept.lifecycleTransitions.isEmpty
            ? incoming.lifecycleTransitions
            : kept.lifecycleTransitions,
      );
    }
    final guessed =
        kept.lifecycleTransitions.isEmpty &&
        known.indexed.every(
          (e) =>
              e.$2.description.isEmpty &&
              e.$2.isInitial == (e.$1 == 0) &&
              // Dernier état final (anciens imports) ou aucun (sans preuve).
              (!e.$2.isTerminal ||
                  (e.$1 == known.length - 1 && known.length > 1)),
        );
    final proven =
        incoming.lifecycleTransitions.isNotEmpty ||
        incoming.lifecycleStates.any((s) => s.isTerminal);

    final keptNames = <String, String>{};
    final matches = <String, LifecycleState>{};
    final added = <LifecycleState>[];
    for (final state in incoming.lifecycleStates) {
      final match =
          known.where((s) => _norm(s.name) == _norm(state.name)).firstOrNull ??
          known
              .where(
                (s) => _norm(s.effectiveLabel) == _norm(state.effectiveLabel),
              )
              .firstOrNull;
      keptNames[state.name] = match?.name ?? state.name;
      match == null ? added.add(state) : matches[match.name] = state;
    }
    final states = <LifecycleState>[
      for (final state in known)
        if (matches[state.name] case final audited?)
          state.copyWith(
            // Les anciens imports recopiaient le nom technique en libellé.
            label: _norm(state.label) == _norm(state.name)
                ? _keep(audited.label, state.label)
                : _keep(state.label, audited.label),
            description: _keep(state.description, audited.description),
            isInitial: guessed && proven ? audited.isInitial : null,
            isTerminal: guessed && proven ? audited.isTerminal : null,
          )
        else
          state,
      ...added,
    ];

    final transitions = List<LifecycleTransition>.of(kept.lifecycleTransitions);
    final ids = {for (final t in transitions) t.id};
    for (final source in incoming.lifecycleTransitions) {
      final next = source.copyWith(
        fromState: keptNames[source.fromState],
        toState: keptNames[source.toState],
      );
      final index = transitions.indexWhere(
        (t) =>
            t.fromState == next.fromState &&
            t.toState == next.toState &&
            (t.id == next.id ||
                t.trigger.isEmpty ||
                _norm(t.trigger) == _norm(next.trigger)),
      );
      if (index >= 0) {
        final current = transitions[index];
        transitions[index] = current.copyWith(
          trigger: _keep(current.trigger, next.trigger),
          guardSummary: _keep(current.guardSummary, next.guardSummary),
        );
      } else {
        transitions.add(next.copyWith(id: _uniqueId(next.id, ids)));
      }
    }
    return (states: states, transitions: transitions);
  }

  static final RegExp _importedRelationId = RegExp(r'_rel_\d+$');

  /// Remplace un attribut seulement deviné ; complète sinon ses champs vides
  /// sans toucher à ce que l'utilisateur a renseigné.
  static BusinessAttribute _mergeAttribute(
    BusinessAttribute kept,
    BusinessAttribute incoming,
  ) {
    if (ReverseSpecAttributeCatalog.isUndetailed(kept)) {
      return incoming.copyWith(id: kept.id, name: kept.name);
    }
    final childNames = {for (final c in incoming.children) _norm(c.name)};
    final bothObjects =
        kept.type == BusinessAttributeType.object &&
        incoming.type == BusinessAttributeType.object;
    return kept.copyWith(
      description:
          ReverseSpecAttributeCatalog.isPlaceholderDescription(kept.description)
          ? incoming.description
          : _keep(kept.description, incoming.description),
      constraints: _keep(kept.constraints, incoming.constraints),
      schemaConstraints: kept.schemaConstraints.isEmpty
          ? incoming.schemaConstraints
          : kept.schemaConstraints,
      enumValues: kept.enumValues.isEmpty
          ? incoming.enumValues
          : kept.enumValues,
      defaultValue: kept.defaultValue ?? incoming.defaultValue,
      estimatedMaxRows: kept.isArray
          ? kept.estimatedMaxRows ?? incoming.estimatedMaxRows
          : null,
      children: !bothObjects
          ? kept.children
          : [
              for (final child in kept.children)
                if (childNames.contains(_norm(child.name)))
                  _mergeAttribute(
                    child,
                    incoming.children.firstWhere(
                      (c) => _norm(c.name) == _norm(child.name),
                    ),
                  )
                else
                  child,
              for (final child in incoming.children)
                if (!kept.children.any(
                  (c) => _norm(c.name) == _norm(child.name),
                ))
                  child,
            ],
    );
  }

  static ExampleMapStory _mergeExampleStory(
    ExampleMapStory kept,
    ExampleMapStory incoming,
  ) {
    final ruleIds = {for (final r in kept.rules) r.id};
    final linkedRules = {
      for (final r in kept.rules)
        if (r.linkedRuleId.trim().isNotEmpty) _norm(r.linkedRuleId),
    };
    final ruleTitles = {for (final r in kept.rules) _norm(r.title)};
    final questionIds = {for (final q in kept.questions) q.id};
    final questionTexts = {for (final q in kept.questions) _norm(q.question)};
    return kept.copyWith(
      rules: <ExampleMapRule>[
        ...kept.rules,
        for (final rule in incoming.rules)
          if (!linkedRules.contains(_norm(rule.linkedRuleId)) &&
              ruleTitles.add(_norm(rule.title)))
            rule.copyWith(id: _uniqueId(rule.id, ruleIds)),
      ],
      questions: <ExampleMapQuestion>[
        ...kept.questions,
        for (final question in incoming.questions)
          if (questionTexts.add(_norm(question.question)))
            question.copyWith(id: _uniqueId(question.id, questionIds)),
      ],
    );
  }

  /// Ajoute à [kept] les étapes dont la commande est inconnue, en renumérotant
  /// étapes, événements (`EVT-*`) et hotspots (`HS-*`).
  static EventStormDocument _mergeEventStormDocument(
    EventStormDocument kept,
    EventStormDocument incoming,
  ) {
    final commands = {for (final s in kept.flow) _norm(s.command.name)};
    final newSteps = [
      for (final s in incoming.sortedSteps)
        if (!commands.contains(_norm(s.command.name))) s,
    ];
    if (newSteps.isEmpty) return kept;

    final keptEvents = kept.allDomainEvents;
    final eventIds = _codes(keptEvents.map((e) => e.id));
    final refs = <String, String>{};
    for (final event in incoming.allDomainEvents) {
      final same = keptEvents
          .where((e) => _norm(e.name) == _norm(event.name))
          .firstOrNull;
      refs[event.id] =
          same?.id ?? _uniqueCode(event.id, 'EVT', eventIds, width: 2);
    }
    final hotspotIds = _codes(kept.allHotspots.map((h) => h.hotspot.id));
    for (final step in newSteps) {
      for (final hotspot in step.hotspots) {
        refs[hotspot.id] = _uniqueCode(
          hotspot.id,
          'HS',
          hotspotIds,
          width: 2,
        );
      }
    }

    var nextStep = kept.flow.fold<int>(0, (m, s) => s.step > m ? s.step : m);
    final added = [
      for (final step in newSteps)
        EventStormStep.fromJson(
          _remap(step.toJson(), refs),
        ).copyWith(step: ++nextStep),
    ];
    final flow = <EventStormStep>[...kept.flow, ...added];
    final known = {
      for (final s in flow)
        for (final e in s.emittedEvents) e.id,
    };

    final catalogIds = {
      for (final item in [
        ...kept.catalog.actors,
        ...kept.catalog.aggregates,
        ...kept.catalog.externalSystems,
      ])
        item.id,
    };
    List<EventStormCatalogItem> union(
      List<EventStormCatalogItem> current,
      List<EventStormCatalogItem> next,
    ) => [
      ...current,
      for (final item in next)
        if (catalogIds.add(item.id)) item,
    ];

    return kept.copyWith(
      catalog: kept.catalog.copyWith(
        actors: union(kept.catalog.actors, incoming.catalog.actors),
        aggregates: union(kept.catalog.aggregates, incoming.catalog.aggregates),
        externalSystems: union(
          kept.catalog.externalSystems,
          incoming.catalog.externalSystems,
        ),
      ),
      flow: [
        ...kept.flow,
        for (final step in added)
          // Le déclencheur peut viser un événement renommé ou retiré.
          (step.triggeredBy?.eventIds.every(known.contains) ?? true)
              ? step
              : step.copyWith(clearTriggeredBy: true),
      ],
    );
  }

  /// Statut d'une étape après fusion : une étape non commencée prend celui de
  /// l'import, une étape validée est rouverte si l'import y a changé un élément.
  static SpecStageStatus _stageStatus(
    SpecStageStatus current,
    SpecStageStatus imported, {
    required bool changed,
  }) => switch (current) {
    SpecStageStatus.notStarted => imported,
    SpecStageStatus.validated when changed => SpecStageStatus.inProgress,
    _ => current,
  };

  static QaForgeSpec _mergeQa(
    QaForgeSpec kept,
    QaForgeSpec incoming, {
    required bool Function(ReverseSpecArtifactKind, String) rejected,
    required void Function(ReverseSpecArtifactKind, String) touch,
    required Set<ReverseSpecArtifactKind> touchedKinds,
    required TddTestSuiteSpec Function(TddTestSuiteSpec, TddTestSuiteSpec)
    mergeSuite,
  }) {
    if (!incoming.hasContent) return kept;
    final suiteCodes = _codes(kept.tddSuites.map((s) => s.code));
    final fixtureCodes = _codes(kept.fixtures.map((f) => f.code));
    final featureCodes = _codes(kept.features.map((f) => f.code));
    String fixtureKey(QaFixtureSpec f) => '${f.name}|${f.payload}';
    final fixtures = _mergeList(
      kept.fixtures,
      incoming.fixtures,
      id: (f) => f.id,
      keys: (f) => [fixtureKey(f)],
      skip: (f) => rejected(ReverseSpecArtifactKind.qaFixture, f.id),
      prepare: (f) =>
          f.copyWith(code: _uniqueCode(f.code, 'FIX', fixtureCodes)),
      // Les jeux des premiers imports, sans étendue, étaient tous rattachés à
      // l'objet principal : l'audit corrige ceux restés tels quels.
      combine: (current, next) => current.copyWith(
        completeness: current.completeness ?? next.completeness,
        sourceRef: _keep(current.sourceRef, next.sourceRef),
        businessObjectId:
            current.completeness == null &&
                next.businessObjectId.isNotEmpty &&
                current.description == next.description &&
                current.kind == next.kind
            ? next.businessObjectId
            : _keep(current.businessObjectId, next.businessObjectId),
      ),
      onAdded: (f) => touch(ReverseSpecArtifactKind.qaFixture, f.id),
      onEnriched: (f) => touch(ReverseSpecArtifactKind.qaFixture, f.id),
    );
    final merged = kept.copyWith(fixtures: fixtures);

    // Les liens de l'audit visent ses propres identifiants : les ramener à ceux
    // du projet, sans ceux des jeux écartés.
    final fixtureIds = <String, String>{
      for (final f in incoming.fixtures)
        if (_findMatch(
              kept.fixtures,
              f,
              id: (f) => f.id,
              keys: (f) => [fixtureKey(f)],
            ) ??
            fixtures.where((k) => k.id == f.id).firstOrNull
            case final match?)
          f.id: match.id,
    };
    final incomingFeatures = [
      for (final f in incoming.features)
        f.copyWith(
          scenarios: [
            for (final s in f.scenarios)
              s.copyWith(
                fixtureIds: {
                  for (final id in s.fixtureIds) ?fixtureIds[id],
                }.toList(),
              ),
          ],
        ),
    ];
    final incomingSuites = [
      for (final s in incoming.tddSuites)
        s.copyWith(
          cases: [
            for (final c in s.cases)
              c.copyWith(fixtureId: fixtureIds[c.fixtureId] ?? ''),
          ],
        ),
    ];
    return merged.copyWith(
      features: _mergeList<GherkinFeatureSpec>(
        kept.features,
        incomingFeatures,
        id: (f) => f.id,
        keys: (f) => [f.title],
        skip: (f) => rejected(ReverseSpecArtifactKind.gherkinFeature, f.id),
        prepare: (f) =>
            f.copyWith(code: _uniqueCode(f.code, 'BDD', featureCodes)),
        combine: (current, next) {
          final codes = _codes(current.scenarios.map((s) => s.code));
          return current.copyWith(
            scenarios: _mergeList<GherkinScenarioSpec>(
              current.scenarios,
              next.scenarios,
              id: (s) => s.id,
              // Un nom de scénario n'est unique qu'au sein de son exigence.
              keys: (s) => ['${s.title}|${s.requirementIds.join(',')}'],
              skip: (s) =>
                  rejected(ReverseSpecArtifactKind.gherkinScenario, s.id),
              prepare: (s) =>
                  s.copyWith(code: _uniqueCode(s.code, 'SCN', codes)),
              // Le lien ne change pas le comportement décrit : le scénario
              // garde sa validation.
              combine: (current, next) => current.copyWith(
                fixtureIds: _mergeFixtureLinks(
                  merged,
                  current.fixtureIds,
                  next.fixtureIds,
                ),
              ),
              onAdded: (s) =>
                  touch(ReverseSpecArtifactKind.gherkinScenario, s.id),
            ),
          );
        },
        onAdded: (f) {
          touch(ReverseSpecArtifactKind.gherkinFeature, f.id);
          for (final s in f.scenarios) {
            touch(ReverseSpecArtifactKind.gherkinScenario, s.id);
          }
        },
        onEnriched: (f) => touch(ReverseSpecArtifactKind.gherkinFeature, f.id),
      ),
      tddSuites: _mergeList<TddTestSuiteSpec>(
        kept.tddSuites,
        incomingSuites,
        id: (s) => s.id,
        keys: (s) => [s.name],
        skip: (s) => rejected(ReverseSpecArtifactKind.tddSuite, s.id),
        prepare: (s) => s.copyWith(code: _uniqueCode(s.code, 'TDD', suiteCodes)),
        combine: mergeSuite,
        onAdded: (s) => touch(ReverseSpecArtifactKind.tddSuite, s.id),
        onEnriched: (s) => touch(ReverseSpecArtifactKind.tddSuite, s.id),
      ),
      stepCatalog: _mergeList(
        kept.stepCatalog,
        incoming.stepCatalog,
        id: (e) => e.id,
        keys: (e) => const <String>[],
      ),
      stageStates: <QaForgeStage, QaStageState>{
        for (final stage in QaForgeStage.values)
          // Évalué après les listes ci-dessus, qui remplissent `touchedKinds`.
          stage: kept
              .stageStateFor(stage)
              .copyWith(
                status: _stageStatus(
                  kept.stageStateFor(stage).status,
                  incoming.stageStateFor(stage).status,
                  changed: ProjectWizardModerationTracker.qaKindsForStage(
                    stage,
                  ).any(touchedKinds.contains),
                ),
              ),
      },
    );
  }

  /// Garde les jeux choisis dans le projet. S'ils ne sont que partiels, les jeux
  /// complets relevés par l'audit sont ajoutés devant.
  static List<String> _mergeFixtureLinks(
    QaForgeSpec qa,
    List<String> kept,
    List<String> incoming,
  ) {
    if (kept.isEmpty) return incoming;
    bool has(String ref, QaFixtureCompleteness completeness) =>
        qa.findFixture(ref)?.completeness == completeness;
    if (!kept.every((ref) => has(ref, QaFixtureCompleteness.partial))) {
      return kept;
    }
    return [
      for (final id in incoming)
        if (has(id, QaFixtureCompleteness.complete)) id,
      ...kept,
    ];
  }

  /// Ajoute les cas inconnus et complète les champs vides des autres. Seule la
  /// présence du test dans le code, simple constat, suit l'audit le plus récent.
  static TddTestSuiteSpec _mergeTddSuite(
    TddTestSuiteSpec kept,
    TddTestSuiteSpec incoming,
    DateTime? auditedAt,
  ) {
    // Un test déclaré écrit après l'audit : celui-ci ne pouvait pas le voir.
    bool isNewerThanAudit(TddTestCaseSpec testCase) {
      final setAt = testCase.presenceSetAt;
      return setAt != null &&
          (auditedAt == null || auditedAt.isBefore(setAt));
    }

    final codes = _codes(kept.cases.map((c) => c.code));
    var order = kept.cases.fold<int>(0, (m, c) => c.order > m ? c.order : m);
    return kept.copyWith(
      targetObjectId: _keep(kept.targetObjectId, incoming.targetObjectId),
      moduleId: _keep(kept.moduleId, incoming.moduleId),
      description: _keep(kept.description, incoming.description),
      cases: _mergeList<TddTestCaseSpec>(
        kept.cases,
        incoming.cases,
        id: (c) => c.id,
        keys: (c) => [c.title],
        prepare: (c) => c.copyWith(
          code: _uniqueCode(c.code, 'TC', codes),
          order: ++order,
        ),
        combine: (current, next) => current.copyWith(
          arrange: _keep(current.arrange, next.arrange),
          act: _keep(current.act, next.act),
          assertExpected: _keep(current.assertExpected, next.assertExpected),
          expectedErrorMessage: _keep(
            current.expectedErrorMessage,
            next.expectedErrorMessage,
          ),
          businessRuleIds: _keepAll(
            current.businessRuleIds,
            next.businessRuleIds,
          ),
          requirementIds: _keepAll(current.requirementIds, next.requirementIds),
          fixtureId: _keep(current.fixtureId, next.fixtureId),
          presence: isNewerThanAudit(current) ? null : next.presence,
          testRef: next.presence == null || isNewerThanAudit(current)
              ? null
              : next.testRef,
          clearPresenceSetAt:
              next.presence != null && !isNewerThanAudit(current),
        ),
      ),
    );
  }

  static String _norm(String raw) => raw.trim().toLowerCase();

  static String _keep(String kept, String incoming) =>
      kept.trim().isNotEmpty ? kept : incoming;

  static List<String> _keepAll(List<String> kept, List<String> incoming) =>
      kept.isNotEmpty ? kept : incoming;

  static Set<String> _codes(Iterable<String> raw) => {
    for (final code in raw) code.trim().toUpperCase(),
  };

  /// Retourne [code] s'il est libre, sinon le prochain `PREFIX-NNN` disponible
  /// (le code retenu est réservé dans [used]).
  static String _uniqueCode(
    String code,
    String prefix,
    Set<String> used, {
    int width = 3,
  }) {
    if (code.trim().isNotEmpty && used.add(code.trim().toUpperCase())) {
      return code;
    }
    var index = used.length + 1;
    while (true) {
      final candidate = '$prefix-${index.toString().padLeft(width, '0')}';
      if (used.add(candidate)) return candidate;
      index++;
    }
  }

  static String _uniqueId(String id, Set<String> used) {
    if (used.add(id)) return id;
    var index = 2;
    while (!used.add('${id}_$index')) {
      index++;
    }
    return '${id}_$index';
  }
}
