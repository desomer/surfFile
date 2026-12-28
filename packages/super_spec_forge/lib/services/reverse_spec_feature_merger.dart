/// Fusion non destructive et idempotente d'une feature issue d'un import
/// Reverse Spec dans une feature déjà présente du projet
/// ([ReverseSpecFeatureMerger]).
///
/// Le contenu existant fait toujours foi : seuls les éléments absents sont
/// ajoutés, et les références internes (objets, exigences, règles, modules,
/// personas) des éléments ajoutés sont réalignées sur les identifiants existants.
library;

import 'package:flutter/foundation.dart';

import '../models/business_object_spec.dart';
import '../models/business_rule_spec.dart';
import '../models/event_storming_spec.dart';
import '../models/example_mapping_spec.dart';
import '../models/impact_analysis_spec.dart';
import '../models/qa/gherkin_feature_spec.dart';
import '../models/qa/qa_forge_spec.dart';
import '../models/qa/qa_forge_stage.dart';
import '../models/reverse_spec_moderation.dart';
import '../models/spec_cahier_des_charges.dart';
import '../models/spec_forge_stage.dart';
import '../models/spec_initiative.dart';
import '../models/spec_stage_chat.dart';
import '../models/spec_vision.dart';

/// Résultat de la fusion d'une feature importée dans une feature existante.
@immutable
class ReverseSpecFeatureMergeResult {
  /// Construit un résultat de fusion.
  ReverseSpecFeatureMergeResult({
    required this.feature,
    required List<String> divergentRuleCodes,
  }) : divergentRuleCodes = List<String>.unmodifiable(divergentRuleCodes);

  /// Feature existante enrichie des éléments manquants.
  final SpecFeatureSpec feature;

  /// Codes des règles conservées telles quelles alors que l'audit les décrit
  /// différemment (à arbitrer par l'utilisateur).
  final List<String> divergentRuleCodes;
}

/// Fusionne une feature importée dans une feature existante sans doublon.
abstract final class ReverseSpecFeatureMerger {
  /// Enrichit [existing] des éléments de [imported] qui n'y figurent pas encore.
  ///
  /// Un élément rejeté en modération puis supprimé n'est jamais réintroduit.
  static ReverseSpecFeatureMergeResult merge({
    required SpecFeatureSpec existing,
    required SpecFeatureSpec imported,
  }) {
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
    void touch(ReverseSpecArtifactKind kind, String id) =>
        touched.add(ReverseSpecModerationRegistry.keyFor(kind, id));

    // 2) Vision
    final personas = _mergeList<SpecPersona>(
      existing.vision.personas,
      source.vision.personas,
      id: (p) => p.id,
      keys: (p) => [p.name],
      skip: (p) => rejected(ReverseSpecArtifactKind.persona, p.id),
      onAdded: (p) => touch(ReverseSpecArtifactKind.persona, p.id),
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
        onAdded: (r) => touch(ReverseSpecArtifactKind.requirement, r.id),
      ),
      useCases: _mergeList<UseCaseSpec>(
        cdc.useCases,
        source.cahierDesCharges.useCases,
        id: (u) => u.id,
        keys: (u) => [u.title],
        skip: (u) => rejected(ReverseSpecArtifactKind.useCase, u.id),
        onAdded: (u) => touch(ReverseSpecArtifactKind.useCase, u.id),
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
      combine: _mergeBusinessObject,
      onAdded: (o) => touch(ReverseSpecArtifactKind.businessObject, o.id),
      onEnriched: (o) => touch(ReverseSpecArtifactKind.businessObject, o.id),
    );

    // 7) Règles de gestion
    final divergentRuleCodes = <String>[];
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
    );

    final merged = existing.copyWith(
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
          stage:
              existing.stageStateFor(stage).status == SpecStageStatus.notStarted
              ? existing
                    .stageStateFor(stage)
                    .copyWith(status: source.stageStateFor(stage).status)
              : existing.stageStateFor(stage),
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

  static BusinessObjectSpec _mergeBusinessObject(
    BusinessObjectSpec kept,
    BusinessObjectSpec incoming,
  ) {
    final usedIds = <String>{
      for (final a in kept.attributes) a.id,
      for (final r in kept.relations) r.id,
    };
    final memberNames = <String>{
      for (final a in kept.attributes) _norm(a.name),
      for (final r in kept.relations) _norm(r.name),
    };
    var budget =
        BusinessObjectSpec.maxAttributesPerObject - kept.totalAttributeCount;
    final attributes = <BusinessAttribute>[...kept.attributes];
    for (final attr in incoming.attributes) {
      if (attr.totalAttributeCount > budget) continue;
      if (!memberNames.add(_norm(attr.name))) continue;
      budget -= attr.totalAttributeCount;
      attributes.add(attr.copyWith(id: _uniqueId(attr.id, usedIds)));
    }
    final relations = <BusinessRelation>[...kept.relations];
    for (final rel in incoming.relations) {
      if (rel.targetObjectId == kept.id) continue;
      if (!memberNames.add(_norm(rel.name))) continue;
      relations.add(rel.copyWith(id: _uniqueId(rel.id, usedIds)));
    }
    return kept.copyWith(
      description: _keep(kept.description, incoming.description),
      attributes: attributes,
      relations: relations,
      lifecycleStates: kept.lifecycleStates.isEmpty
          ? incoming.lifecycleStates
          : kept.lifecycleStates,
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

  static QaForgeSpec _mergeQa(
    QaForgeSpec kept,
    QaForgeSpec incoming, {
    required bool Function(ReverseSpecArtifactKind, String) rejected,
    required void Function(ReverseSpecArtifactKind, String) touch,
  }) {
    if (!incoming.hasContent) return kept;
    final fixtureCodes = _codes(kept.fixtures.map((f) => f.code));
    final featureCodes = _codes(kept.features.map((f) => f.code));
    return kept.copyWith(
      fixtures: _mergeList(
        kept.fixtures,
        incoming.fixtures,
        id: (f) => f.id,
        keys: (f) => ['${f.name}|${f.payload}'],
        skip: (f) => rejected(ReverseSpecArtifactKind.qaFixture, f.id),
        prepare: (f) =>
            f.copyWith(code: _uniqueCode(f.code, 'FIX', fixtureCodes)),
        onAdded: (f) => touch(ReverseSpecArtifactKind.qaFixture, f.id),
      ),
      features: _mergeList<GherkinFeatureSpec>(
        kept.features,
        incoming.features,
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
      stepCatalog: _mergeList(
        kept.stepCatalog,
        incoming.stepCatalog,
        id: (e) => e.id,
        keys: (e) => const <String>[],
      ),
      stageStates: <QaForgeStage, QaStageState>{
        for (final stage in QaForgeStage.values)
          stage: kept.stageStateFor(stage).status == SpecStageStatus.notStarted
              ? kept
                    .stageStateFor(stage)
                    .copyWith(status: incoming.stageStateFor(stage).status)
              : kept.stageStateFor(stage),
      },
    );
  }

  static String _norm(String raw) => raw.trim().toLowerCase();

  static String _keep(String kept, String incoming) =>
      kept.trim().isNotEmpty ? kept : incoming;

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
