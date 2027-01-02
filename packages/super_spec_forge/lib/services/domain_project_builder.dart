/// Construit un projet d'évolution à partir des domaines applicatifs
/// ([DomainProjectBuilder]) : objets métier et règles de gestion sont repris, et
/// ce qui est déjà en place est marqué « Existant ».
///
/// Moteur pur : il n'écrit rien et ne modifie pas les domaines.
library;

import 'package:flutter/foundation.dart';
import 'package:super_schema_dsl/super_schema_dsl.dart' show JsonNode;

import '../models/business_object_model_preferences.dart';
import '../models/business_object_spec.dart';
import '../models/business_rule_spec.dart';
import '../models/domain_catalog.dart';
import '../models/domain_contracts.dart';
import '../models/feature_object_sync_baseline.dart';
import '../models/implementation_state.dart';
import '../models/spec_forge_project.dart';
import 'contract_delivery_tracker.dart';
import 'delivered_feature_importer.dart';
import 'event_storming_operations.dart';
import 'existing_change_tracker.dart';
import 'feature_object_sync_engine.dart';
import 'spec_design_promoter.dart';

/// Désigne un contrat d'un domaine applicatif.
typedef DomainEntryKey = ({String domainId, String entryId});

/// Objet métier d'un domaine, proposé à la reprise dans un nouveau projet.
@immutable
class DomainProjectSource {
  /// Crée une proposition.
  const DomainProjectSource({
    required this.key,
    required this.domainName,
    required this.name,
    required this.technicalName,
    required this.state,
    required this.stateReason,
    required this.attributesCount,
    required this.rulesCount,
  });

  /// Contrat d'origine.
  final DomainEntryKey key;

  /// Nom du domaine.
  final String domainName;

  /// Nom métier de l'objet.
  final String name;

  /// Nom technique de l'objet.
  final String technicalName;

  /// État de réalisation qu'il aura dans le projet.
  final ImplementationState state;

  /// Ce qui justifie [state].
  final String stateReason;

  /// Nombre d'attributs, y compris hérités.
  final int attributesCount;

  /// Nombre de règles de gestion rattachées.
  final int rulesCount;

  /// Vrai si l'objet est déjà en place.
  bool get isExisting => state == ImplementationState.existing;
}

/// Propose les objets des domaines et construit le projet qui les reprend.
abstract final class DomainProjectBuilder {
  /// Objets métier des domaines actifs de [catalog], dans l'ordre du catalogue.
  /// Les DTO et messages n'en font pas partie.
  static List<DomainProjectSource> sourcesOf(DomainCatalog catalog) => [
    for (final domain in catalog.domains)
      if (domain.isActive && domain.contracts != null)
        for (final entry in _entitiesOf(domain.contracts!))
          _sourceOf(domain, domain.contracts!, entry),
  ];

  /// Ajoute à [selection] les objets du même domaine qu'elle référence ou dont
  /// elle hérite, de proche en proche.
  ///
  /// Sans eux, les références deviendraient de simples identifiants, que la
  /// promotion du projet dégraderait aussi dans le domaine, et les attributs
  /// hérités manqueraient.
  static Set<DomainEntryKey> withReferences(
    DomainCatalog catalog,
    Set<DomainEntryKey> selection,
  ) {
    final result = <DomainEntryKey>{};
    final pending = [...selection];
    while (pending.isNotEmpty) {
      final key = pending.removeLast();
      if (!result.add(key)) continue;
      final contracts = _contractsOf(catalog, key.domainId);
      final entry = contracts?.entryById(key.entryId);
      if (contracts == null || entry == null) continue;
      final targets = [
        contracts.parentEntryOf(entry),
        for (final ref in _referencesOf(contracts.objectFor(entry)))
          contracts.entryById(ref) ??
              SpecDesignPromoter.findExistingEntry(contracts, ref),
      ];
      for (final target in targets) {
        if (target != null && _isEntity(target)) {
          pending.add((domainId: key.domainId, entryId: target.id));
        }
      }
    }
    return result;
  }

  /// Objets de [selection] qui portent le même nom technique, regroupés.
  ///
  /// Deux homonymes désignent des objets distincts : un projet ne peut pas les
  /// reprendre ensemble sans confondre leurs références.
  static List<List<DomainProjectSource>> homonymsOf(
    DomainCatalog catalog,
    Set<DomainEntryKey> selection,
  ) {
    final byName = <String, List<DomainProjectSource>>{};
    for (final source in sourcesOf(catalog)) {
      if (!selection.contains(source.key)) continue;
      byName
          .putIfAbsent(source.technicalName.toLowerCase(), () => [])
          .add(source);
    }
    return [
      for (final group in byName.values)
        if (group.length > 1) group,
    ];
  }

  /// Construit le projet qui reprend [selection] et les objets qu'elle
  /// référence. [idea] décrit l'évolution voulue ; vide, elle est déduite des
  /// domaines. [deliveredFeatures], de la plus récente à la plus ancienne,
  /// apportent exigences, parcours, écrans et tests déjà livrés.
  static SpecForgeProject build({
    required DomainCatalog catalog,
    required Set<DomainEntryKey> selection,
    String idea = '',
    String? name,
    BusinessObjectModelPreferences? modelPreferences,
    List<({SpecForgeProject project, String featureId})> deliveredFeatures =
        const [],
    DateTime? now,
  }) {
    final sources = _checkedSources(catalog, selection);
    final domainNames = {for (final s in sources) s.domainName}.join(', ');
    final trimmedName = name?.trim() ?? '';
    final trimmedIdea = idea.trim();
    return _add(
      SpecForgeProject.fromIdea(
        idea: trimmedIdea.isNotEmpty
            ? trimmedIdea
            : 'Faire évoluer l’existant : $domainNames.',
        name: trimmedName.isNotEmpty
            ? trimmedName
            : (trimmedIdea.isEmpty ? 'Évolution de $domainNames' : null),
      ),
      catalog,
      sources,
      modelPreferences,
      deliveredFeatures,
      now,
    );
  }

  /// Objets des domaines que la feature active de [project] contient déjà, repris
  /// d'eux ou de même nom technique.
  static Set<DomainEntryKey> presentIn(
    DomainCatalog catalog,
    SpecForgeProject project,
  ) => {
    for (final source in sourcesOf(catalog))
      if (_objectOf(project, source) != null) source.key,
  };

  /// Ajoute à la feature active de [project] les objets de [selection] qu'elle
  /// n'a pas encore, avec leurs règles et le contenu de [deliveredFeatures].
  /// Ce qu'elle contient n'est ni modifié ni dupliqué ; seule une règle partagée
  /// avec un objet ajouté le mentionne désormais.
  static SpecForgeProject addTo(
    SpecForgeProject project, {
    required DomainCatalog catalog,
    required Set<DomainEntryKey> selection,
    BusinessObjectModelPreferences? modelPreferences,
    List<({SpecForgeProject project, String featureId})> deliveredFeatures =
        const [],
    DateTime? now,
  }) => _add(
    project,
    catalog,
    _checkedSources(catalog, selection, presentIn(catalog, project)),
    modelPreferences,
    deliveredFeatures,
    now,
  );

  /// Objets de [selection] et ceux qu'ils exigent, sans ceux [present].
  static List<DomainProjectSource> _checkedSources(
    DomainCatalog catalog,
    Set<DomainEntryKey> selection, [
    Set<DomainEntryKey> present = const {},
  ]) {
    final selected = withReferences(catalog, selection).difference(present);
    final sources = [
      for (final source in sourcesOf(catalog))
        if (selected.contains(source.key)) source,
    ];
    if (sources.isEmpty) {
      throw const FormatException('Sélectionnez au moins un objet métier.');
    }
    if (sources.length != selected.length) {
      throw const FormatException(
        'Les domaines ont changé : vérifiez la sélection.',
      );
    }
    final homonyms = homonymsOf(catalog, selected);
    if (homonyms.isNotEmpty) {
      throw FormatException(homonymMessage(homonyms.first));
    }
    return sources;
  }

  static BusinessObjectSpec? _objectOf(
    SpecForgeProject project,
    DomainProjectSource source,
  ) {
    for (final object in project.businessObjects) {
      final baseline = project.objectSyncBaselines[object.id];
      if (baseline != null &&
          baseline.sourceKind == ObjectSyncSourceKind.designDomain &&
          baseline.sourceDomainId == source.key.domainId &&
          baseline.sourceEntryId == source.key.entryId) {
        return object;
      }
    }
    return project.businessObjects
        .where(
          (o) =>
              o.technicalName.toLowerCase() ==
              source.technicalName.toLowerCase(),
        )
        .firstOrNull;
  }

  static SpecForgeProject _add(
    SpecForgeProject target,
    DomainCatalog catalog,
    List<DomainProjectSource> sources,
    BusinessObjectModelPreferences? modelPreferences,
    List<({SpecForgeProject project, String featureId})> deliveredFeatures,
    DateTime? now,
  ) {
    final synced = FeatureObjectSyncEngine.executeSync(
      project: target,
      catalog: catalog,
      modelPreferences: modelPreferences,
      now: now,
      choices: [
        for (final source in sources)
          FeatureObjectSyncChoice(
            sourceObjectKey: source.key.entryId,
            sourceKind: ObjectSyncSourceKind.designDomain,
            sourceDomainId: source.key.domainId,
          ),
      ],
    ).updatedProject;

    // Objets ajoutés et déjà présents : les règles peuvent citer les deux.
    final objectIds = <DomainEntryKey, String>{
      for (final source in sourcesOf(catalog))
        if (_objectOf(synced, source) case final object?)
          source.key: object.id,
    };
    final rules = _importRules(catalog, sources, objectIds, target);
    final feature = synced.activeFeature;
    final project = synced.updateFeature(
      feature.copyWith(
        businessRules: rules.rules,
        implementationStates: {
          ...feature.implementationStates,
          for (final source in sources)
            if (source.state != ImplementationState.toCreate)
              objectIds[source.key]!: source.state,
          for (final MapEntry(key: id, value: state) in rules.states.entries)
            id: feature.implementationStates[id] ?? state,
        },
        existingOriginals: {...feature.existingOriginals, ...rules.originals},
      ),
      updatedAt: synced.updatedAt,
    );
    project.validate();
    if (deliveredFeatures.isEmpty) return project;
    return DeliveredFeatureImporter.apply(
      target: project,
      sources: deliveredFeatures,
      newObjectIds: {for (final source in sources) objectIds[source.key]!},
      objectIdsByOrigin: {
        for (final MapEntry(:key, value: id) in objectIds.entries)
          if (_contractsOf(catalog, key.domainId)
                  ?.details[key.entryId]
                  ?.specOrigin
              case final origin?)
            (origin.projectId, origin.specObjectId): id,
      },
    );
  }

  /// Explique pourquoi les [homonyms] ne peuvent pas être repris ensemble.
  static String homonymMessage(List<DomainProjectSource> homonyms) =>
      '« ${homonyms.first.technicalName} » est sélectionné plusieurs fois '
      '(${homonyms.map((s) => s.domainName).join(', ')}) : gardez-en un seul.';

  // ---------------------------------------------------------------------------
  // Objets
  // ---------------------------------------------------------------------------

  static DomainProjectSource _sourceOf(
    FunctionalDomain domain,
    DomainContracts contracts,
    JsonNode entry,
  ) {
    final object = contracts.objectFor(entry);
    final states = (contracts.details[entry.id] ?? ContractDetails.defaults)
        .states;
    final (state, reason) = switch (null) {
      _ when contracts.isModifiedSinceDelivery(entry.id) => (
        ImplementationState.toModify,
        'Livré, modifié depuis',
      ),
      _ when states[ContractStage.delivery] == ContractStatus.done => (
        ImplementationState.existing,
        'Livré',
      ),
      // Posé à la main, ou par un reverse qui a observé l'objet dans le code.
      _ when states[ContractStage.code] == ContractStatus.done => (
        ImplementationState.existing,
        'Présent dans le code',
      ),
      _ => (ImplementationState.toCreate, 'Ni codé ni livré'),
    };
    return DomainProjectSource(
      key: (domainId: domain.id, entryId: entry.id),
      domainName: domain.name,
      name: object.name,
      technicalName: object.technicalName,
      state: state,
      stateReason: reason,
      attributesCount: contracts.effectiveAttributesOf(entry).length,
      rulesCount: contracts.businessRulesFor(entry).length,
    );
  }

  static DomainContracts? _contractsOf(DomainCatalog catalog, String id) =>
      catalog.domains.where((d) => d.id == id).firstOrNull?.contracts;

  static bool _isEntity(JsonNode entry) => FeatureObjectSyncEngine
      .defaultEntityContractTypes
      .contains(entry.type.trim().toLowerCase());

  static Iterable<JsonNode> _entitiesOf(DomainContracts contracts) => [
    for (final group in contracts.groups)
      for (final entry in group.children)
        if (_isEntity(entry)) entry,
  ];

  static Iterable<String> _referencesOf(BusinessObjectSpec object) sync* {
    Iterable<String> walk(List<BusinessAttribute> attributes) sync* {
      for (final attribute in attributes) {
        if (attribute.type == BusinessAttributeType.reference) {
          yield attribute.referenceObjectId;
        }
        yield* walk(attribute.children);
      }
    }

    yield* walk(object.attributes);
    for (final relation in object.relations) {
      yield relation.targetObjectId;
    }
  }

  // ---------------------------------------------------------------------------
  // Règles de gestion
  // ---------------------------------------------------------------------------

  /// Reprend les règles des contrats. Une règle portée par plusieurs contrats
  /// n'est reprise qu'une fois ; deux règles distinctes de même code, venues de
  /// projets différents, sont toutes deux gardées et la seconde est renumérotée.
  ///
  /// Les règles de [target] sont conservées ; une règle déjà présente n'est pas
  /// reprise une seconde fois, même modifiée depuis.
  static ({
    List<BusinessRuleSpec> rules,
    Map<String, ImplementationState> states,
    Map<String, String> originals,
  })
  _importRules(
    DomainCatalog catalog,
    List<DomainProjectSource> sources,
    Map<DomainEntryKey, String> objectIds,
    SpecForgeProject target,
  ) {
    final aliases = _objectAliases(catalog, objectIds);
    final rulesByKey = {
      for (final source in sources)
        source.key: () {
          final contracts = _contractsOf(catalog, source.key.domainId)!;
          return contracts.businessRulesFor(
            contracts.entryById(source.key.entryId)!,
          );
        }(),
    };
    final allRules = [for (final rules in rulesByKey.values) ...rules];

    final imported = [...target.businessRules];
    final contents = [for (final rule in imported) _contentOf(rule)];
    final ownCount = imported.length;
    final states = <String, ImplementationState>{};
    for (final source in sources) {
      final indexes = <int>{};
      final codes = <String, String>{};
      for (final rule in rulesByKey[source.key]!) {
        final content = _contentOf(rule);
        final targets = {
          objectIds[source.key]!,
          for (final target in rule.targetObjectIds)
            ?aliases[source.key.domainId]![target.trim().toLowerCase()],
        };
        var index = contents.indexOf(content);
        if (index < 0) {
          index = target.businessRules.indexWhere(
            (r) => r.id == rule.id && r.title == rule.title,
          );
        }
        if (index >= 0) {
          final known = imported[index];
          imported[index] = known.copyWith(
            targetObjectIds: {...known.targetObjectIds, ...targets}.toList(),
          );
        } else {
          index = imported.length;
          final usesCode = imported.any(
            (r) => r.code.toLowerCase() == rule.code.toLowerCase(),
          );
          var id = rule.id;
          for (var i = 2; imported.any((r) => r.id == id); i++) {
            id = '${rule.id}_$i';
          }
          contents.add(content);
          imported.add(
            rule.copyWith(
              id: id,
              code: usesCode
                  ? EventStormingOperations.nextRuleCode([
                      ...allRules,
                      ...imported,
                    ])
                  : rule.code,
              targetObjectIds: targets.toList(),
              detailChatMessages: const [],
            ),
          );
          indexes.add(index);
        }
        codes[rule.code.toLowerCase()] = imported[index].code;
        // Portée par deux contrats, une règle existe dès que l'un est livré.
        if (source.state != ImplementationState.toCreate &&
            states[imported[index].id] != ImplementationState.existing) {
          states[imported[index].id] = source.state;
        }
      }
      // Une règle renumérotée reste le parent de ses règles détaillées.
      for (final index in indexes) {
        final rule = imported[index];
        imported[index] = rule.copyWith(
          parentRuleCode: codes[rule.parentRuleCode.toLowerCase()],
        );
      }
    }
    return (
      rules: imported,
      states: states,
      // Citer un objet de plus n'est pas une évolution de la règle.
      originals: {
        for (final (index, rule) in imported.take(ownCount).indexed)
          if (rule != target.businessRules[index] &&
              target.implementationStateOf(rule.id) ==
                  ImplementationState.existing)
            rule.id: ExistingChangeTracker.contentOf(rule),
      },
    );
  }

  /// Ce qui distingue deux règles, hors identifiant, code, rattachements et
  /// échanges IA.
  static BusinessRuleSpec _contentOf(BusinessRuleSpec rule) => rule.copyWith(
    id: '-',
    code: '',
    parentRuleCode: '',
    targetObjectIds: const [],
    detailAttachments: const [],
    detailChatMessages: const [],
  );

  /// Par domaine, objet du projet désigné par un identifiant ou un nom : les
  /// règles d'un contrat citent encore les objets de leur projet d'origine.
  static Map<String, Map<String, String>> _objectAliases(
    DomainCatalog catalog,
    Map<DomainEntryKey, String> objectIds,
  ) {
    final aliases = <String, Map<String, String>>{};
    for (final source in sourcesOf(catalog)) {
      final id = objectIds[source.key];
      if (id == null) continue;
      final origin = _contractsOf(
        catalog,
        source.key.domainId,
      )!.details[source.key.entryId]?.specOrigin;
      final domainAliases = aliases.putIfAbsent(source.key.domainId, () => {});
      for (final alias in [
        source.key.entryId,
        ?origin?.specObjectId,
        source.technicalName,
        source.name,
      ]) {
        domainAliases.putIfAbsent(alias.trim().toLowerCase(), () => id);
      }
    }
    return aliases;
  }
}
