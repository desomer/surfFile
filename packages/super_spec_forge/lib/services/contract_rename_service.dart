/// Suivi des contrats renommés dans le projet ([ContractRenameService]) :
/// report du nouveau nom dans les éléments qui citent l'ancien, et
/// reconnaissance du contrat renommé lors d'un nouvel import Reverse.
library;

import '../models/business_object_spec.dart';
import '../models/domain_catalog.dart';
import '../models/domain_contracts.dart';
import '../models/reverse_design_backend_bundle.dart';
import '../models/reverse_spec_moderation.dart';
import '../models/usecase_orchestration_spec.dart';

/// Propage et reconnaît les renommages de modèles et contrats.
abstract final class ContractRenameService {
  static final RegExp _identifierRegex = RegExp('[A-Za-z_][A-Za-z0-9_-]*');
  static final RegExp _lineRangeRegex = RegExp(r':\d+(?:-\d+)?(?=\s|$)');

  static Map<String, String> _namesById(DomainContracts document) => {
    for (final group in document.groups)
      for (final entry in group.children)
        entry.id: DomainContracts.technicalNameOf(entry),
  };

  static String _renameText(String text, Map<String, String> names) =>
      text.replaceAllMapped(
        _identifierRegex,
        (match) => names[match.group(0)!] ?? match.group(0)!,
      );

  static String _renameReference(String name, Map<String, String> names) {
    final needle = name.trim().toLowerCase();
    for (final MapEntry(key: from, value: to) in names.entries) {
      if (from.toLowerCase() == needle) return to;
    }
    return name;
  }

  /// Enregistre [next] comme contrats de [domain] ; les cas d'usage et les
  /// routes qui citent un contrat renommé suivent son nouveau nom.
  static FunctionalDomain applyContracts(
    FunctionalDomain domain,
    DomainContracts next,
  ) {
    final previous = domain.contracts;
    if (previous == null || identical(previous, next)) {
      return domain.copyWith(contracts: next);
    }
    final before = _namesById(previous);
    final after = _namesById(next);
    final kept = after.values.toSet();
    final names = <String, String>{};
    final details = <String, ContractDetails>{};
    for (final MapEntry(key: id, value: name) in after.entries) {
      final old = before[id];
      if (old == null || old == name) continue;
      final detail = next.details[id] ?? ContractDetails.defaults;
      if (detail.auditName.isEmpty) {
        details[id] = detail.copyWith(auditName: old);
      }
      // Un homonyme porte encore ce nom : les citations restent les siennes.
      if (!kept.contains(old)) names[old] = name;
    }
    final contracts = details.isEmpty
        ? next
        : next.patch(next.source, {...next.details, ...details});
    if (names.isEmpty) return domain.copyWith(contracts: contracts);

    final orchestration = domain.useCaseOrchestration;
    var inbound = domain.inboundEndpoints;
    for (final MapEntry(key: id, value: detail)
        in inbound?.details.entries.toList() ?? const []) {
      final request = _renameText(detail.requestSource, names);
      final responses = _renameText(detail.responsesSource, names);
      if (request == detail.requestSource &&
          responses == detail.responsesSource) {
        continue;
      }
      inbound = inbound!.withDetails(
        id,
        detail.copyWith(requestSource: request, responsesSource: responses),
      );
    }
    var outbound = domain.outboundMappings;
    for (final MapEntry(key: id, value: detail)
        in outbound?.details.entries.toList() ?? const []) {
      final request = _renameText(detail.requestSource, names);
      final responses = _renameText(detail.responsesSource, names);
      if (request == detail.requestSource &&
          responses == detail.responsesSource) {
        continue;
      }
      outbound = outbound!.withDetails(
        id,
        detail.copyWith(requestSource: request, responsesSource: responses),
      );
    }
    return domain.copyWith(
      contracts: contracts,
      useCaseOrchestration: orchestration == null
          ? null
          : _renameOrchestration(orchestration, names),
      inboundEndpoints: inbound,
      outboundMappings: outbound,
    );
  }

  static UseCaseOrchestrationSpec _renameOrchestration(
    UseCaseOrchestrationSpec orchestration,
    Map<String, String> names,
  ) => orchestration.copyWith(
    useCases: [
      for (final useCase in orchestration.useCases)
        useCase.copyWith(
          targetAggregate: _renameReference(useCase.targetAggregate, names),
          usedObjects: [
            for (final usage in useCase.usedObjects)
              usage.copyWith(object: _renameReference(usage.object, names)),
          ],
          triggerInputs: _renameFields(useCase.triggerInputs, names),
          outputs: _renameFields(useCase.outputs, names),
        ),
    ],
  );

  static List<UseCaseFieldSpec> _renameFields(
    List<UseCaseFieldSpec> fields,
    Map<String, String> names,
  ) => [
    for (final field in fields)
      field.copyWith(
        type: _renameText(field.type, names),
        children: _renameFields(field.children, names),
      ),
  ];

  /// Remplace dans [bundle] le nom d'audit des contrats renommés dans [domain]
  /// par leur nom actuel. `auditNames` donne, par nom actuel en minuscules, le
  /// nom lu dans le code.
  static ({ReverseDesignBackendBundle bundle, Map<String, String> auditNames})
  alignBundle(
    ReverseDesignBackendBundle bundle, {
    required FunctionalDomain? domain,
    required ReverseSpecModerationRegistry moderation,
  }) {
    final names = _renamedSinceAudit(bundle, domain?.contracts, moderation);
    if (names.isEmpty) return (bundle: bundle, auditNames: const {});

    Map<String, Object?> renameItem(Map<String, Object?> item) => {
      for (final MapEntry(:key, :value) in item.entries)
        key: value is! String
            ? value
            : switch (key) {
                'requestSource' ||
                'responsesSource' => _renameText(value, names),
                'requestDomainModel' ||
                'responseDomainModel' => _renameReference(value, names),
                _ => value,
              },
    };
    List<BusinessAttribute> renameAttributes(List<BusinessAttribute> list) => [
      for (final attribute in list)
        attribute.copyWith(
          referenceObjectId: _renameReference(
            attribute.referenceObjectId,
            names,
          ),
          children: renameAttributes(attribute.children),
        ),
    ];

    return (
      auditNames: {
        for (final MapEntry(key: audit, value: current) in names.entries)
          current.toLowerCase(): audit,
      },
      bundle: bundle.withContent(
        contracts: [
          for (final entry in bundle.contracts)
            entry.withObject(
              technicalName: _renameReference(entry.technicalName, names),
              object: entry.object.copyWith(
                technicalName: _renameReference(entry.technicalName, names),
                extendsObjectId: switch (entry.object.extendsObjectId) {
                  final String base => _renameReference(base, names),
                  null => null,
                },
                attributes: renameAttributes(entry.object.attributes),
                relations: [
                  for (final relation in entry.object.relations)
                    relation.copyWith(
                      targetObjectId: _renameReference(
                        relation.targetObjectId,
                        names,
                      ),
                    ),
                ],
              ),
            ),
        ],
        orchestration: _renameOrchestration(bundle.orchestration, names),
        outboundCalls: [
          for (final call in bundle.outboundCalls)
            call.withRawPatchItem(renameItem(call.rawPatchItem)),
        ],
        inboundEndpoints: [
          for (final endpoint in bundle.inboundEndpoints)
            endpoint.withRawPatchItem(renameItem(endpoint.rawPatchItem)),
        ],
      ),
    );
  }

  /// Nom d'audit -> nom actuel des contrats que le projet a renommés.
  static Map<String, String> _renamedSinceAudit(
    ReverseDesignBackendBundle bundle,
    DomainContracts? document,
    ReverseSpecModerationRegistry moderation,
  ) {
    if (document == null) return const {};
    final current = _namesById(document);
    final currentLower = {for (final n in current.values) n.toLowerCase()};
    final auditLower = {
      for (final entry in bundle.contracts) entry.technicalName.toLowerCase(),
    };
    final orphans = [
      for (final MapEntry(key: id, value: name) in current.entries)
        if (!auditLower.contains(name.toLowerCase())) (id: id, name: name),
    ];
    final missing = [
      for (final entry in bundle.contracts)
        if (!currentLower.contains(entry.technicalName.toLowerCase())) entry,
    ];
    if (orphans.isEmpty || missing.isEmpty) return const {};

    final names = <String, String>{};
    final claimed = <String>{};
    for (final entry in missing) {
      final match = orphans
          .where(
            (o) =>
                !claimed.contains(o.id) &&
                document.details[o.id]?.auditName.toLowerCase() ==
                    entry.technicalName.toLowerCase(),
          )
          .firstOrNull;
      if (match == null) continue;
      claimed.add(match.id);
      names[entry.technicalName] = match.name;
    }

    // Contrats renommés avant que leur nom d'audit ne soit mémorisé : une même
    // preuve de code, citée par un seul contrat de chaque côté, les désigne.
    Set<String> proofs(List<String> refs) => {
      for (final ref in refs)
        // Sans symbole, une preuve ne désigne qu'un fichier.
        if (ref.contains('(')) ref.replaceAll(_lineRangeRegex, '').trim(),
    };
    for (final entry in missing) {
      if (names.containsKey(entry.technicalName)) continue;
      final wanted = proofs(entry.evidenceRefs);
      if (wanted.isEmpty) continue;
      final matches = [
        for (final orphan in orphans)
          if (!claimed.contains(orphan.id) &&
              (document.details[orphan.id]?.auditName ?? '').isEmpty &&
              proofs(
                moderation
                        .entryFor(
                          ReverseSpecArtifactKind.domainContract,
                          orphan.id,
                        )
                        ?.evidenceRefs ??
                    const [],
              ).any(wanted.contains))
            orphan,
      ];
      final rivals = bundle.contracts.where(
        (other) => proofs(other.evidenceRefs).any(wanted.contains),
      );
      if (matches.length != 1 || rivals.length != 1) continue;
      claimed.add(matches.single.id);
      names[entry.technicalName] = matches.single.name;
    }
    return names;
  }
}
