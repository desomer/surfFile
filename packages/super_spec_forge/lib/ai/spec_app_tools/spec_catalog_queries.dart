part of '../spec_app_tools.dart';

// Lectures du catalogue Design et des features sœurs, partagées par les outils Spec.

VibeToolResult _executeListDomainSystemsAndCapabilities({
  required DomainCatalog catalog,
  required VibeToolCall call,
}) {
  final domainFilter =
      (call.arguments['domainCodeOrId'] as String?)?.trim() ?? '';
  final kindRaw = (call.arguments['kind'] as String?)?.trim() ?? '';
  final query = (call.arguments['query'] as String?)?.trim() ?? '';
  final strategicRaw =
      (call.arguments['strategicType'] as String?)?.trim() ?? '';
  final maturityRaw = (call.arguments['maturity'] as String?)?.trim() ?? '';
  final includeCapabilities = call.arguments['includeCapabilities'] is bool
      ? call.arguments['includeCapabilities'] as bool
      : true;
  final includeInactive = call.arguments['includeInactive'] == true;

  DomainSystemKind? kindFilter;
  if (kindRaw.isNotEmpty) {
    try {
      kindFilter = DomainSystemKind.fromJson(kindRaw);
    } on FormatException catch (e) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: e.message,
      );
    }
  }

  CapabilityStrategicType? strategicFilter;
  if (strategicRaw.isNotEmpty) {
    try {
      strategicFilter = CapabilityStrategicType.fromJson(strategicRaw);
    } on FormatException catch (e) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: e.message,
      );
    }
  }

  CapabilityMaturity? maturityFilter;
  if (maturityRaw.isNotEmpty) {
    try {
      maturityFilter = CapabilityMaturity.fromJson(maturityRaw);
    } on FormatException catch (e) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: e.message,
      );
    }
  }

  final domainNeedle = domainFilter.toLowerCase();
  final queryFolded = _foldLatinAccentsLower(query);

  bool matchesText(String text) =>
      queryFolded.isEmpty || _foldLatinAccentsLower(text).contains(queryFolded);

  final serializedDomains = <Map<String, Object?>>[];
  var totalSystems = 0;
  var totalCaps = 0;
  var totalSubs = 0;

  for (final domain in catalog.domains) {
    if (!includeInactive && !domain.isActive) continue;
    if (domainNeedle.isNotEmpty &&
        domain.id.toLowerCase() != domainNeedle &&
        domain.domainCode.toLowerCase() != domainNeedle &&
        domain.name.toLowerCase() != domainNeedle &&
        !domain.name.toLowerCase().contains(domainNeedle)) {
      continue;
    }

    final domainServices = catalog.microservices
        .where((s) => s.domainId == domain.id)
        .toList();
    final serviceById = <String, Microservice>{
      for (final s in domainServices) s.id: s,
    };
    final serializedSystems = <Map<String, Object?>>[];

    for (final svc in domainServices) {
      if (!includeInactive && !svc.isActive) continue;
      if (kindFilter != null && svc.kind != kindFilter) continue;

      final systemMatchesQuery =
          queryFolded.isEmpty ||
          matchesText(svc.name) ||
          matchesText(svc.serviceCode) ||
          matchesText(svc.vendor) ||
          matchesText(svc.description);

      final matchingCaps = <Map<String, Object?>>[];
      var svcSubCount = 0;

      for (final cap in svc.capabilities) {
        if (!includeInactive && !cap.isActive) continue;

        final visibleSubs = <SystemSubCapability>[
          for (final sub in cap.subCapabilities)
            if (includeInactive || sub.isActive) sub,
        ];
        final matchingSubs = <SystemSubCapability>[
          for (final sub in visibleSubs)
            if ((strategicFilter == null ||
                    sub.strategicType == strategicFilter) &&
                (maturityFilter == null || sub.maturity == maturityFilter) &&
                (systemMatchesQuery ||
                    matchesText(sub.name) ||
                    matchesText(sub.code) ||
                    matchesText(sub.owner) ||
                    matchesText(sub.description)))
              sub,
        ];

        final capMatchesFilters =
            (strategicFilter == null || cap.strategicType == strategicFilter) &&
            (maturityFilter == null || cap.maturity == maturityFilter);
        final capMatchesQuery =
            systemMatchesQuery ||
            matchesText(cap.name) ||
            matchesText(cap.code) ||
            matchesText(cap.owner) ||
            matchesText(cap.description);

        if ((capMatchesFilters && capMatchesQuery) || matchingSubs.isNotEmpty) {
          final subsToEmit =
              (strategicFilter != null ||
                  maturityFilter != null ||
                  (!systemMatchesQuery && queryFolded.isNotEmpty))
              ? (matchingSubs.isNotEmpty ? matchingSubs : visibleSubs)
              : visibleSubs;
          svcSubCount += subsToEmit.length;
          matchingCaps.add(<String, Object?>{
            'id': cap.id,
            'code': cap.code,
            'name': cap.name,
            'strategicType': cap.strategicType.name,
            'maturity': cap.maturity.name,
            if (cap.owner.isNotEmpty) 'owner': cap.owner,
            'isActive': cap.isActive,
            if (cap.linkedSystemIds.isNotEmpty)
              'linkedSystems': [
                for (final linkedId in cap.linkedSystemIds)
                  if (serviceById[linkedId] != null)
                    <String, Object?>{
                      'id': linkedId,
                      'serviceCode': serviceById[linkedId]!.serviceCode,
                      'name': serviceById[linkedId]!.name,
                    },
              ],
            'subCapabilityCount': subsToEmit.length,
            'subCapabilities': [
              for (final sub in subsToEmit)
                <String, Object?>{
                  'id': sub.id,
                  'code': sub.code,
                  'name': sub.name,
                  'strategicType': sub.strategicType.name,
                  'maturity': sub.maturity.name,
                  'isActive': sub.isActive,
                },
            ],
          });
        }
      }

      final hasCapabilityFilter =
          strategicFilter != null || maturityFilter != null;
      if (hasCapabilityFilter && matchingCaps.isEmpty) continue;
      if (!systemMatchesQuery && matchingCaps.isEmpty) continue;

      final stack = catalog.techStackForService(svc);
      totalSystems++;
      totalCaps += matchingCaps.length;
      totalSubs += svcSubCount;
      serializedSystems.add(<String, Object?>{
        'id': svc.id,
        'serviceCode': svc.serviceCode,
        'name': svc.name,
        'kind': svc.kind.name,
        'kindLabel': svc.kind.label,
        if (svc.vendor.isNotEmpty) 'vendor': svc.vendor,
        if (stack != null)
          'techStack': <String, Object?>{
            'id': stack.id,
            'code': stack.code,
            'name': stack.name,
          },
        if (svc.description.isNotEmpty) 'description': svc.description,
        'isActive': svc.isActive,
        'capabilityCount': matchingCaps.length,
        'subCapabilityCount': svcSubCount,
        if (includeCapabilities) 'capabilities': matchingCaps,
      });
    }

    if (serializedSystems.isNotEmpty ||
        (queryFolded.isEmpty &&
            kindFilter == null &&
            strategicFilter == null &&
            maturityFilter == null)) {
      serializedDomains.add(<String, Object?>{
        'id': domain.id,
        'domainCode': domain.domainCode,
        'name': domain.name,
        'isActive': domain.isActive,
        'systemCount': serializedSystems.length,
        'systems': serializedSystems,
      });
    }
  }

  return VibeToolResult(
    callId: call.id,
    name: call.name,
    data: <String, Object?>{
      'domainCount': serializedDomains.length,
      'systemCount': totalSystems,
      'capabilityCount': totalCaps,
      'subCapabilityCount': totalSubs,
      if (domainFilter.isNotEmpty) 'domainCodeOrId': domainFilter,
      if (kindFilter != null) 'kind': kindFilter.name,
      if (strategicFilter != null) 'strategicType': strategicFilter.name,
      if (maturityFilter != null) 'maturity': maturityFilter.name,
      if (query.isNotEmpty) 'query': query,
      'domains': serializedDomains,
    },
  );
}

VibeToolResult _executeInspectSystemCapabilities({
  required DomainCatalog catalog,
  required VibeToolCall call,
}) {
  final serviceQuery =
      (call.arguments['serviceIdOrCode'] as String?)?.trim() ?? '';
  if (serviceQuery.isEmpty) {
    return VibeToolResult.error(
      callId: call.id,
      name: call.name,
      message: 'Le paramètre "serviceIdOrCode" est requis.',
    );
  }
  final domainFilter =
      (call.arguments['domainCodeOrId'] as String?)?.trim() ?? '';
  final capFilter =
      (call.arguments['capabilityIdOrCode'] as String?)?.trim() ?? '';
  final includeInactive = call.arguments['includeInactive'] is bool
      ? call.arguments['includeInactive'] as bool
      : true;

  final domainNeedle = domainFilter.toLowerCase();
  final matchedDomains = domainNeedle.isEmpty
      ? catalog.domains
      : catalog.domains
            .where(
              (d) =>
                  d.id.toLowerCase() == domainNeedle ||
                  d.domainCode.toLowerCase() == domainNeedle ||
                  d.name.toLowerCase() == domainNeedle,
            )
            .toList();
  final allowedDomainIds = matchedDomains.map((d) => d.id).toSet();

  final needleLower = serviceQuery.toLowerCase();
  final needleFolded = _foldLatinAccentsLower(serviceQuery);
  final candidates = catalog.microservices
      .where((s) => allowedDomainIds.contains(s.domainId))
      .toList();

  Microservice? target = candidates
      .where(
        (s) =>
            s.id == serviceQuery ||
            s.serviceCode.toLowerCase() == needleLower ||
            s.name.toLowerCase() == needleLower,
      )
      .firstOrNull;
  target ??= candidates
      .where(
        (s) =>
            _foldLatinAccentsLower(s.name).contains(needleFolded) ||
            s.serviceCode.toLowerCase().contains(needleLower),
      )
      .firstOrNull;

  if (target == null) {
    final available = candidates
        .take(20)
        .map((s) => '${s.serviceCode} (${s.name})')
        .join(', ');
    return VibeToolResult.error(
      callId: call.id,
      name: call.name,
      message:
          'Système ou service introuvable pour "$serviceQuery". '
          '${available.isEmpty ? 'Aucun système déclaré.' : 'Disponibles : $available.'}',
    );
  }

  final domain = catalog.domains.firstWhere((d) => d.id == target!.domainId);
  final siblingById = <String, Microservice>{
    for (final s in catalog.microservices)
      if (s.domainId == domain.id) s.id: s,
  };
  final stack = catalog.techStackForService(target);

  List<Map<String, Object?>> resolveLinked(List<String> ids) => [
    for (final id in ids)
      if (siblingById[id] != null)
        <String, Object?>{
          'id': id,
          'serviceCode': siblingById[id]!.serviceCode,
          'name': siblingById[id]!.name,
          'kind': siblingById[id]!.kind.name,
        },
  ];

  final capNeedle = capFilter.toLowerCase();
  final serializedCaps = <Map<String, Object?>>[];
  var subTotal = 0;

  for (final cap in target.capabilities) {
    if (!includeInactive && !cap.isActive) continue;
    if (capNeedle.isNotEmpty &&
        cap.id.toLowerCase() != capNeedle &&
        cap.code.toLowerCase() != capNeedle &&
        cap.name.toLowerCase() != capNeedle &&
        !cap.name.toLowerCase().contains(capNeedle)) {
      continue;
    }
    final subs = [
      for (final sub in cap.subCapabilities)
        if (includeInactive || sub.isActive) sub,
    ];
    subTotal += subs.length;
    serializedCaps.add(<String, Object?>{
      'id': cap.id,
      'code': cap.code,
      'name': cap.name,
      'description': cap.description,
      'strategicType': cap.strategicType.name,
      'strategicTypeLabel': cap.strategicType.label,
      'maturity': cap.maturity.name,
      'maturityLabel': cap.maturity.label,
      'owner': cap.owner,
      'isActive': cap.isActive,
      'linkedSystems': resolveLinked(cap.linkedSystemIds),
      'subCapabilityCount': subs.length,
      'subCapabilities': [
        for (final sub in subs)
          <String, Object?>{
            'id': sub.id,
            'code': sub.code,
            'name': sub.name,
            'description': sub.description,
            'strategicType': sub.strategicType.name,
            'strategicTypeLabel': sub.strategicType.label,
            'maturity': sub.maturity.name,
            'maturityLabel': sub.maturity.label,
            'owner': sub.owner,
            'isActive': sub.isActive,
            'linkedSystems': resolveLinked(sub.linkedSystemIds),
          },
      ],
    });
  }

  return VibeToolResult(
    callId: call.id,
    name: call.name,
    data: <String, Object?>{
      'domain': <String, Object?>{
        'id': domain.id,
        'domainCode': domain.domainCode,
        'name': domain.name,
        if (domain.description.isNotEmpty) 'description': domain.description,
      },
      'system': <String, Object?>{
        'id': target.id,
        'serviceCode': target.serviceCode,
        'name': target.name,
        'kind': target.kind.name,
        'kindLabel': target.kind.label,
        if (target.vendor.isNotEmpty) 'vendor': target.vendor,
        if (stack != null)
          'techStack': <String, Object?>{
            'id': stack.id,
            'code': stack.code,
            'name': stack.name,
          },
        if (target.description.isNotEmpty) 'description': target.description,
        'isActive': target.isActive,
      },
      'capabilityCount': serializedCaps.length,
      'subCapabilityCount': subTotal,
      'capabilities': serializedCaps,
    },
  );
}

VibeToolResult _executeListSiblingFeaturesBusinessObjects(
  SpecForgeProject project,
  VibeToolCall call,
) {
  final query = (call.arguments['query'] as String?)?.trim() ?? '';
  final featureFilter =
      (call.arguments['featureCodeOrId'] as String?)?.trim() ?? '';
  final rawIncludeFull = call.arguments['includeFullAttributes'];
  final includeFullAttributes = rawIncludeFull is bool
      ? rawIncludeFull
      : query.isNotEmpty;

  final allNonArchivedSiblings = <SpecFeatureSpec>[
    for (final f in project.allFeatures)
      if (f.id != project.activeFeatureId && !f.effectiveStatus.isExcluded) f,
  ];

  final featureFilterLower = featureFilter.toLowerCase();
  final scopedSiblings = featureFilterLower.isEmpty
      ? allNonArchivedSiblings
      : allNonArchivedSiblings
            .where(
              (f) =>
                  f.id.toLowerCase() == featureFilterLower ||
                  f.code.trim().toLowerCase() == featureFilterLower ||
                  f.name.trim().toLowerCase() == featureFilterLower ||
                  f.displayLabel.toLowerCase() == featureFilterLower,
            )
            .toList();

  final validatedSiblings = <SpecFeatureSpec>[
    for (final f in allNonArchivedSiblings)
      if (f.effectiveStatus.isSettled) f,
  ];

  final groups = <_SiblingToolObjectGroup>[];
  for (final feature in scopedSiblings) {
    for (final obj in feature.businessObjects) {
      final objIdLower = obj.id.trim().toLowerCase();
      final techLower = obj.technicalName.trim().toLowerCase();
      _SiblingToolObjectGroup? existing;
      for (final group in groups) {
        if (group.matchesIdentity(objIdLower, techLower)) {
          existing = group;
          break;
        }
      }
      if (existing == null) {
        groups.add(_SiblingToolObjectGroup.initial(feature, obj));
      } else {
        existing.addDefinition(feature, obj);
      }
    }
  }

  final queryLower = query.toLowerCase();
  final queryFolded = _foldLatinAccentsLower(query);
  final filteredGroups = queryLower.isEmpty
      ? groups
      : groups.where((g) => g.matchesQuery(queryLower, queryFolded)).toList();

  final activeObjects = project.activeFeature.businessObjects;
  final serializedObjects = <Map<String, Object?>>[
    for (final group in filteredGroups)
      group.toToolJson(
        activeObjects: activeObjects,
        validatedSiblings: validatedSiblings,
        includeFullAttributes: includeFullAttributes,
      ),
  ];

  return VibeToolResult(
    callId: call.id,
    name: call.name,
    data: <String, Object?>{
      'activeFeatureId': project.activeFeatureId,
      'activeFeatureLabel': project.activeFeature.displayLabel,
      'siblingFeatureCount': scopedSiblings.length,
      'includeFullAttributes': includeFullAttributes,
      if (query.isNotEmpty) 'query': query,
      if (featureFilter.isNotEmpty) 'featureCodeOrId': featureFilter,
      'objectCount': serializedObjects.length,
      'objects': serializedObjects,
    },
  );
}

VibeToolResult _executeListDesignDomainModels({
  required SpecForgeProject? project,
  required DomainCatalog catalog,
  required BusinessObjectModelPreferences modelPreferences,
  required VibeToolCall call,
}) {
  final query = (call.arguments['query'] as String?)?.trim() ?? '';
  final domainFilter =
      (call.arguments['domainCodeOrId'] as String?)?.trim() ?? '';
  final includeDtosAndMessages =
      call.arguments['includeDtosAndMessages'] == true;
  final rawIncludeFull = call.arguments['includeFullAttributes'];
  final includeFullAttributes = rawIncludeFull is bool
      ? rawIncludeFull
      : query.isNotEmpty;

  final activeDomains = <FunctionalDomain>[
    for (final d in catalog.domains)
      if (d.isActive) d,
  ];

  final domainFilterLower = domainFilter.toLowerCase();
  final domainFilterFolded = _foldLatinAccentsLower(domainFilter);
  final scopedDomains = domainFilterLower.isEmpty
      ? activeDomains
      : activeDomains.where((d) {
          if (d.id.toLowerCase() == domainFilterLower ||
              d.domainCode.toLowerCase() == domainFilterLower ||
              d.name.trim().toLowerCase() == domainFilterLower) {
            return true;
          }
          if (domainFilterFolded.isNotEmpty &&
              _foldLatinAccentsLower(d.name) == domainFilterFolded) {
            return true;
          }
          return false;
        }).toList();

  final queryLower = query.toLowerCase();
  final queryFolded = _foldLatinAccentsLower(query);
  final activeObjects =
      project?.activeFeature.businessObjects ?? const <BusinessObjectSpec>[];

  final matchedDomainIds = <String>{};
  final serializedModels = <Map<String, Object?>>[];

  for (final domain in scopedDomains) {
    final candidates = FeatureObjectSyncEngine.listCandidatesFromDesignDomain(
      domain: domain,
      catalog: catalog,
      modelPreferences: modelPreferences,
      includeDtosAndMessages: includeDtosAndMessages,
    );
    final contracts = domain.contracts;

    for (final candidate in candidates) {
      final projectedObj = candidate.rawObject;
      final entry = contracts?.entryById(candidate.sourceEntryId);
      final details = contracts?.details[candidate.sourceEntryId];
      final designObj = entry != null ? contracts?.objectFor(entry) : null;

      if (queryLower.isNotEmpty &&
          !_designCandidateMatchesQuery(
            candidate: candidate,
            projectedObj: projectedObj,
            designObj: designObj,
            queryLower: queryLower,
            queryFolded: queryFolded,
          )) {
        continue;
      }

      matchedDomainIds.add(domain.id);
      final objIdLower = projectedObj.id.trim().toLowerCase();
      final objTechLower = projectedObj.technicalName.trim().toLowerCase();
      final presentInActive = activeObjects.any(
        (o) =>
            o.id.trim().toLowerCase() == objIdLower ||
            o.technicalName.trim().toLowerCase() == objTechLower,
      );

      serializedModels.add(<String, Object?>{
        'id': projectedObj.id,
        'designEntryId': candidate.sourceEntryId,
        'technicalName': projectedObj.technicalName,
        'name': projectedObj.name,
        if (projectedObj.description.isNotEmpty)
          'description': projectedObj.description,
        'contractType': candidate.contractType,
        'version': details?.version ?? '0.0.1',
        'aggregateRoot': projectedObj.aggregateRoot,
        'domainId': domain.id,
        'domainCode': domain.domainCode,
        'domainName': domain.name,
        'presentInActiveFeature': presentInActive,
        'totalAttributeCount': projectedObj.totalAttributeCount,
        'relationCount': projectedObj.relations.length,
        if (details?.specOrigin != null)
          'specOrigin': _summarizeDesignSpecOrigin(details!.specOrigin!),
        if (!includeFullAttributes) ...<String, Object?>{
          'attributeSummary': <String>[
            for (final a in projectedObj.attributes)
              '${a.name}: ${a.type.dslKeyword}${a.isArray ? '[]' : ''}${a.required ? '!' : ''}',
          ],
          if (projectedObj.lifecycleStates.isNotEmpty)
            'lifecycleStateNames': <String>[
              for (final s in projectedObj.lifecycleStates) s.name,
            ],
        } else ...<String, Object?>{
          'attributes': <Map<String, Object?>>[
            for (final a in projectedObj.attributes)
              _serializeDesignProjectedAttribute(a),
          ],
          if (projectedObj.relations.isNotEmpty)
            'relations': <Map<String, Object?>>[
              for (final r in projectedObj.relations) r.toJson(),
            ],
          'lifecycleStates': <Map<String, Object?>>[
            for (final s in projectedObj.lifecycleStates) s.toJson(),
          ],
          if (projectedObj.lifecycleTransitions.isNotEmpty)
            'lifecycleTransitions': <Map<String, Object?>>[
              for (final t in projectedObj.lifecycleTransitions) t.toJson(),
            ],
          'referencedValueObjects': _collectReferencedValueObjectsJson(
            designAttributes: designObj?.attributes ?? const [],
            domain: domain,
            catalog: catalog,
          ),
        },
      });
    }
  }

  return VibeToolResult(
    callId: call.id,
    name: call.name,
    data: <String, Object?>{
      if (project != null) ...<String, Object?>{
        'activeFeatureId': project.activeFeatureId,
        'activeFeatureLabel': project.activeFeature.displayLabel,
      },
      'activeDomainCount': scopedDomains.length,
      'matchedDomainCount': matchedDomainIds.length,
      'includeDtosAndMessages': includeDtosAndMessages,
      'includeFullAttributes': includeFullAttributes,
      if (query.isNotEmpty) 'query': query,
      if (domainFilter.isNotEmpty) 'domainCodeOrId': domainFilter,
      'modelCount': serializedModels.length,
      'models': serializedModels,
    },
  );
}

bool _designCandidateMatchesQuery({
  required FeatureObjectSyncCandidate candidate,
  required BusinessObjectSpec projectedObj,
  required BusinessObjectSpec? designObj,
  required String queryLower,
  required String queryFolded,
}) {
  bool tokenMatches(String raw) {
    if (raw.isEmpty) return false;
    final lower = raw.toLowerCase();
    if (lower.contains(queryLower)) return true;
    if (queryFolded.isNotEmpty &&
        _foldLatinAccentsLower(raw).contains(queryFolded)) {
      return true;
    }
    return false;
  }

  if (tokenMatches(projectedObj.id) ||
      tokenMatches(candidate.sourceEntryId) ||
      tokenMatches(projectedObj.technicalName) ||
      tokenMatches(projectedObj.name)) {
    return true;
  }

  bool attrsMatch(List<BusinessAttribute> attrs) {
    for (final attr in attrs) {
      if (tokenMatches(attr.name) ||
          tokenMatches(attr.id) ||
          tokenMatches(attr.valueObjectId)) {
        return true;
      }
      if (attr.children.isNotEmpty && attrsMatch(attr.children)) {
        return true;
      }
    }
    return false;
  }

  if (attrsMatch(projectedObj.attributes)) return true;
  if (designObj != null && attrsMatch(designObj.attributes)) return true;
  return false;
}

Map<String, Object?> _summarizeDesignSpecOrigin(SpecOriginBaseline origin) =>
    <String, Object?>{
      'projectId': origin.projectId,
      if (origin.projectName.isNotEmpty) 'projectName': origin.projectName,
      'specObjectId': origin.specObjectId,
      'promotedAt': origin.promotedAt.toUtc().toIso8601String(),
      if (origin.featuresSummaryLabel.isNotEmpty)
        'featuresSummaryLabel': origin.featuresSummaryLabel,
      if (origin.contributingFeatures.isNotEmpty)
        'contributingFeatures': <Map<String, Object?>>[
          for (final c in origin.contributingFeatures) c.toJson(),
        ],
    };

Map<String, Object?> _serializeDesignProjectedAttribute(
  BusinessAttribute a,
) => <String, Object?>{
  'id': a.id,
  'name': a.name,
  'type': a.type.name,
  'required': a.required,
  if (a.nullable) 'nullable': a.nullable,
  if (a.unique) 'unique': a.unique,
  'isArray': a.isArray,
  if (a.estimatedMaxRows != null) 'estimatedMaxRows': a.estimatedMaxRows,
  if (a.defaultValue != null) 'defaultValue': a.defaultValue,
  'enumValues': a.enumValues,
  if (a.referenceObjectId.isNotEmpty) 'referenceObjectId': a.referenceObjectId,
  'description': a.description,
  if (a.constraints.isNotEmpty) 'constraints': a.constraints,
  'schemaConstraints': a.schemaConstraints.toJson(),
  'children': <Map<String, Object?>>[
    for (final c in a.children) _serializeDesignProjectedAttribute(c),
  ],
};

List<Map<String, Object?>> _collectReferencedValueObjectsJson({
  required List<BusinessAttribute> designAttributes,
  required FunctionalDomain domain,
  required DomainCatalog catalog,
}) {
  if (designAttributes.isEmpty) return const <Map<String, Object?>>[];
  final resolvedByVoId = <String, ResolvedValueObject>{};
  final usedPathsByVoId = <String, List<String>>{};
  final visitedVoIds = <String>{};

  ResolvedValueObject? lookupVo(String rawVoId) {
    final needle = rawVoId.trim();
    if (needle.isEmpty) return null;
    final found = catalog.findValueObject(needle, domainId: domain.id);
    if (found != null) return found;
    final lower = needle.toLowerCase();
    for (final vo in domain.valueObjects) {
      if (vo.id.toLowerCase() == lower ||
          vo.technicalName.toLowerCase() == lower) {
        return ResolvedValueObject(
          spec: vo,
          scope: ValueObjectScope.domain,
          domainId: domain.id,
        );
      }
    }
    return null;
  }

  void inspectAttributes(List<BusinessAttribute> attrs, String prefix) {
    for (final attr in attrs) {
      final attrPath = prefix.isEmpty ? attr.name : '$prefix.${attr.name}';
      if (attr.type == BusinessAttributeType.valueObject ||
          attr.valueObjectId.trim().isNotEmpty) {
        final resolved = lookupVo(attr.valueObjectId);
        if (resolved != null) {
          final voId = resolved.spec.id;
          resolvedByVoId[voId] = resolved;
          final paths = usedPathsByVoId.putIfAbsent(voId, () => <String>[]);
          if (!paths.contains(attrPath)) {
            paths.add(attrPath);
          }
          if (visitedVoIds.add(voId) &&
              resolved.spec.kind == ValueObjectKind.composite &&
              resolved.spec.fields.isNotEmpty) {
            inspectAttributes(resolved.spec.fields, attrPath);
          }
        }
      }
      if (attr.children.isNotEmpty) {
        inspectAttributes(attr.children, attrPath);
      }
    }
  }

  inspectAttributes(designAttributes, '');

  return <Map<String, Object?>>[
    for (final entry in resolvedByVoId.entries)
      () {
        final vo = entry.value.spec;
        return <String, Object?>{
          'id': vo.id,
          'technicalName': vo.technicalName,
          'name': vo.name,
          if (vo.description.isNotEmpty) 'description': vo.description,
          'scope': entry.value.scope.name,
          'kind': vo.kind.name,
          'version': vo.version,
          if (vo.kind == ValueObjectKind.scalar) ...<String, Object?>{
            'primitiveType': vo.primitiveType.name,
            if (vo.enumValues.isNotEmpty) 'enumValues': vo.enumValues,
            if (vo.schemaConstraints.isNotEmpty)
              'schemaConstraints': vo.schemaConstraints.toJson(),
            if (vo.normalizationRules.isNotEmpty)
              'normalizationRules': vo.normalizationRules,
          } else ...<String, Object?>{
            'fields': <Map<String, Object?>>[
              for (final f in vo.fields) f.toJson(),
            ],
            if (vo.crossFieldRules.isNotEmpty)
              'crossFieldRules': vo.crossFieldRules,
          },
          'usedByAttributes': usedPathsByVoId[entry.key] ?? const <String>[],
        };
      }(),
  ];
}

String _foldLatinAccentsLower(String input) {
  const accents = <String, String>{
    'à': 'a',
    'á': 'a',
    'â': 'a',
    'ã': 'a',
    'ä': 'a',
    'å': 'a',
    'æ': 'ae',
    'ç': 'c',
    'è': 'e',
    'é': 'e',
    'ê': 'e',
    'ë': 'e',
    'ì': 'i',
    'í': 'i',
    'î': 'i',
    'ï': 'i',
    'ñ': 'n',
    'ò': 'o',
    'ó': 'o',
    'ô': 'o',
    'õ': 'o',
    'ö': 'o',
    'ø': 'o',
    'œ': 'oe',
    'ù': 'u',
    'ú': 'u',
    'û': 'u',
    'ü': 'u',
    'ý': 'y',
    'ÿ': 'y',
  };
  final lower = input.trim().toLowerCase();
  final buf = StringBuffer();
  for (var i = 0; i < lower.length; i++) {
    final ch = lower[i];
    buf.write(accents[ch] ?? ch);
  }
  return buf.toString();
}

class _SiblingToolObjectGroup {
  _SiblingToolObjectGroup._(this.canonicalObject, this._canonicalIsValidated);

  factory _SiblingToolObjectGroup.initial(
    SpecFeatureSpec feature,
    BusinessObjectSpec object,
  ) {
    final isVal = feature.effectiveStatus.isSettled;
    final group = _SiblingToolObjectGroup._(object, isVal);
    group._register(feature, object);
    return group;
  }

  BusinessObjectSpec canonicalObject;
  bool _canonicalIsValidated;

  final Set<String> _objectIdsLower = <String>{};
  final Set<String> _technicalNamesLower = <String>{};
  final Set<String> _namesLower = <String>{};
  final Set<String> _foldedTokens = <String>{};
  final List<(SpecFeatureSpec, BusinessObjectSpec)> _definitions =
      <(SpecFeatureSpec, BusinessObjectSpec)>[];

  bool matchesIdentity(String objectIdLower, String technicalNameLower) =>
      (objectIdLower.isNotEmpty && _objectIdsLower.contains(objectIdLower)) ||
      (technicalNameLower.isNotEmpty &&
          _technicalNamesLower.contains(technicalNameLower));

  bool matchesQuery(String queryLower, String queryFolded) {
    for (final id in _objectIdsLower) {
      if (id.contains(queryLower)) return true;
    }
    for (final tech in _technicalNamesLower) {
      if (tech.contains(queryLower)) return true;
    }
    for (final name in _namesLower) {
      if (name.contains(queryLower)) return true;
    }
    if (queryFolded.isNotEmpty) {
      for (final token in _foldedTokens) {
        if (token.contains(queryFolded)) return true;
      }
    }
    return false;
  }

  void addDefinition(SpecFeatureSpec feature, BusinessObjectSpec object) {
    final isVal = feature.effectiveStatus.isSettled;
    if (isVal && !_canonicalIsValidated) {
      canonicalObject = object;
      _canonicalIsValidated = true;
    }
    _register(feature, object);
  }

  void _register(SpecFeatureSpec feature, BusinessObjectSpec object) {
    final idLower = object.id.trim().toLowerCase();
    final techLower = object.technicalName.trim().toLowerCase();
    final nameLower = object.name.trim().toLowerCase();
    if (idLower.isNotEmpty) {
      _objectIdsLower.add(idLower);
      _foldedTokens.add(_foldLatinAccentsLower(idLower));
    }
    if (techLower.isNotEmpty) {
      _technicalNamesLower.add(techLower);
      _foldedTokens.add(_foldLatinAccentsLower(techLower));
    }
    if (nameLower.isNotEmpty) {
      _namesLower.add(nameLower);
      _foldedTokens.add(_foldLatinAccentsLower(nameLower));
    }
    _definitions.add((feature, object));
  }

  List<(SpecFeatureSpec, BusinessObjectSpec)> get _orderedDefinitions =>
      <(SpecFeatureSpec, BusinessObjectSpec)>[
        for (final entry in _definitions)
          if (entry.$1.effectiveStatus.isSettled) entry,
        for (final entry in _definitions)
          if (!entry.$1.effectiveStatus.isSettled) entry,
      ];

  List<BusinessAttribute> get mergedAttributes => _mergeAttributeLists([
    for (final (_, obj) in _orderedDefinitions) obj.attributes,
  ]);

  static List<BusinessAttribute> _mergeAttributeLists(
    Iterable<List<BusinessAttribute>> sources,
  ) {
    final indexByName = <String, int>{};
    final merged = <BusinessAttribute>[];
    for (final list in sources) {
      for (final attr in list) {
        final key = attr.name.toLowerCase();
        final existingIdx = indexByName[key];
        if (existingIdx == null) {
          indexByName[key] = merged.length;
          merged.add(attr);
        } else if (attr.children.isNotEmpty) {
          final existing = merged[existingIdx];
          final combinedChildren = _mergeAttributeLists(
            <List<BusinessAttribute>>[existing.children, attr.children],
          );
          if (combinedChildren.length != existing.children.length) {
            merged[existingIdx] = existing.copyWith(children: combinedChildren);
          }
        }
      }
    }
    return merged;
  }

  List<BusinessRelation> get mergedRelations {
    final seen = <String>{};
    final merged = <BusinessRelation>[];
    for (final (_, obj) in _orderedDefinitions) {
      for (final rel in obj.relations) {
        if (seen.add(rel.name.toLowerCase())) {
          merged.add(rel);
        }
      }
    }
    return merged;
  }

  List<LifecycleState> get mergedLifecycleStates {
    final seen = <String>{};
    final merged = <LifecycleState>[];
    for (final (_, obj) in _orderedDefinitions) {
      for (final state in obj.lifecycleStates) {
        if (seen.add(state.name.toLowerCase())) {
          merged.add(state);
        }
      }
    }
    return merged;
  }

  List<LifecycleTransition> get mergedLifecycleTransitions {
    final seen = <String>{};
    final merged = <LifecycleTransition>[];
    for (final (_, obj) in _orderedDefinitions) {
      for (final tr in obj.lifecycleTransitions) {
        final key =
            '${tr.fromState.toLowerCase()}->${tr.toState.toLowerCase()}';
        if (seen.add(key)) {
          merged.add(tr);
        }
      }
    }
    return merged;
  }

  Map<String, Object?> toToolJson({
    required List<BusinessObjectSpec> activeObjects,
    required List<SpecFeatureSpec> validatedSiblings,
    required bool includeFullAttributes,
  }) {
    final attrs = mergedAttributes;
    final rels = mergedRelations;
    final states = mergedLifecycleStates;
    final transitions = mergedLifecycleTransitions;
    final totalAttrCount = attrs.fold<int>(
      0,
      (sum, a) => sum + a.totalAttributeCount,
    );
    final presentInActive = activeObjects.any(
      (o) => matchesIdentity(
        o.id.trim().toLowerCase(),
        o.technicalName.trim().toLowerCase(),
      ),
    );
    final hasValidatedDefinition = _definitions.any(
      (entry) => entry.$1.effectiveStatus.isSettled,
    );

    return <String, Object?>{
      'id': canonicalObject.id,
      'technicalName': canonicalObject.technicalName,
      'name': canonicalObject.name,
      if (canonicalObject.description.isNotEmpty)
        'description': canonicalObject.description,
      'aggregateRoot': canonicalObject.aggregateRoot,
      'presentInActiveFeature': presentInActive,
      'hasValidatedSiblingFeature': hasValidatedDefinition,
      'totalAttributeCount': totalAttrCount,
      'relationCount': rels.length,
      'definedInFeatures': <Map<String, Object?>>[
        for (final (f, obj) in _definitions)
          <String, Object?>{
            'featureId': f.id,
            if (f.code.isNotEmpty) 'code': f.code,
            'name': f.name,
            'status': f.effectiveStatus.name,
            'statusLabel': f.effectiveStatus.label,
            'objectId': obj.id,
            'technicalName': obj.technicalName,
            'attributeCount': obj.totalAttributeCount,
          },
      ],
      if (!includeFullAttributes) ...<String, Object?>{
        'attributeSummary': <String>[
          for (final a in attrs)
            '${a.name}: ${a.type.dslKeyword}${a.isArray ? '[]' : ''}${a.required ? '!' : ''}',
        ],
        if (states.isNotEmpty)
          'lifecycleStateNames': <String>[for (final s in states) s.name],
      } else ...<String, Object?>{
        'attributes': <Map<String, Object?>>[
          for (final a in attrs) _serializeFullAttribute(a),
        ],
        if (rels.isNotEmpty)
          'relations': <Map<String, Object?>>[for (final r in rels) r.toJson()],
        'lifecycleStates': <Map<String, Object?>>[
          for (final s in states) s.toJson(),
        ],
        if (transitions.isNotEmpty)
          'lifecycleTransitions': <Map<String, Object?>>[
            for (final t in transitions) t.toJson(),
          ],
        'usedByValidatedFeatureArtifacts': _collectValidatedDependentArtifacts(
          validatedSiblings,
        ),
      },
    };
  }

  Map<String, Object?> _serializeFullAttribute(BusinessAttribute a) =>
      <String, Object?>{
        'id': a.id,
        'name': a.name,
        'type': a.type.name,
        'required': a.required,
        if (a.nullable) 'nullable': a.nullable,
        if (a.unique) 'unique': a.unique,
        'isArray': a.isArray,
        if (a.estimatedMaxRows != null) 'estimatedMaxRows': a.estimatedMaxRows,
        if (a.defaultValue != null) 'defaultValue': a.defaultValue,
        'enumValues': a.enumValues,
        'referenceObjectId': a.referenceObjectId,
        if (a.valueObjectId.isNotEmpty) 'valueObjectId': a.valueObjectId,
        'description': a.description,
        if (a.constraints.isNotEmpty) 'constraints': a.constraints,
        if (a.schemaConstraints.isNotEmpty)
          'schemaConstraints': a.schemaConstraints.toJson(),
        'children': <Map<String, Object?>>[
          for (final c in a.children) _serializeFullAttribute(c),
        ],
      };

  List<Map<String, Object?>> _collectValidatedDependentArtifacts(
    List<SpecFeatureSpec> validatedSiblings,
  ) {
    final allMatchKeys = <String>{
      ..._objectIdsLower,
      ..._technicalNamesLower,
      ..._namesLower,
    };
    final dependents = <Map<String, Object?>>[];

    for (final f in validatedSiblings) {
      final featureMatchKeys = <String>{...allMatchKeys};
      for (final obj in f.businessObjects) {
        if (matchesIdentity(
          obj.id.trim().toLowerCase(),
          obj.technicalName.trim().toLowerCase(),
        )) {
          featureMatchKeys
            ..add(obj.id.trim().toLowerCase())
            ..add(obj.technicalName.trim().toLowerCase())
            ..add(obj.name.trim().toLowerCase());
        }
      }

      final featureLabel = f.code.trim().isNotEmpty ? f.code.trim() : f.name;

      for (final rule in f.businessRules) {
        final matchesTargetId = rule.targetObjectIds.any(
          (ref) => featureMatchKeys.contains(ref.trim().toLowerCase()),
        );
        final matchesTargetAttr = rule.targetAttributes.any((attrPath) {
          final dotIdx = attrPath.indexOf('.');
          if (dotIdx <= 0) return false;
          final prefix = attrPath.substring(0, dotIdx).trim().toLowerCase();
          return featureMatchKeys.contains(prefix);
        });
        if (matchesTargetId || matchesTargetAttr) {
          dependents.add(<String, Object?>{
            'kind': 'businessRule',
            'featureId': f.id,
            if (f.code.isNotEmpty) 'featureCode': f.code,
            'featureName': f.name,
            'artifactId': rule.id,
            'code': rule.code,
            'title': rule.title,
            'category': rule.category.name,
            if (rule.targetObjectIds.isNotEmpty)
              'targetObjectIds': rule.targetObjectIds,
            if (rule.targetAttributes.isNotEmpty)
              'targetAttributes': rule.targetAttributes,
            'summary': '$featureLabel · ${rule.code} — ${rule.title}',
          });
        }
      }

      for (final screen in f.uxSpec.screens) {
        final matchesPrimary = featureMatchKeys.contains(
          screen.primaryObjectId.trim().toLowerCase(),
        );
        final slotAttrs = <String>{};
        var matchesSlot = false;
        for (final zone in screen.zones) {
          for (final slot in zone.slots) {
            if (featureMatchKeys.contains(
              slot.businessObjectId.trim().toLowerCase(),
            )) {
              matchesSlot = true;
              slotAttrs.addAll(slot.attributeNames);
            }
          }
        }
        if (matchesPrimary || matchesSlot) {
          dependents.add(<String, Object?>{
            'kind': 'uxScreen',
            'featureId': f.id,
            if (f.code.isNotEmpty) 'featureCode': f.code,
            'featureName': f.name,
            'artifactId': screen.id,
            'code': screen.code,
            'title': screen.name,
            if (slotAttrs.isNotEmpty)
              'referencedAttributes': slotAttrs.toList(),
            'summary': '$featureLabel · ${screen.code} — ${screen.name}',
          });
        }
      }

      for (final fixture in f.qaSpec.fixtures) {
        if (featureMatchKeys.contains(
          fixture.businessObjectId.trim().toLowerCase(),
        )) {
          dependents.add(<String, Object?>{
            'kind': 'qaFixture',
            'featureId': f.id,
            if (f.code.isNotEmpty) 'featureCode': f.code,
            'featureName': f.name,
            'artifactId': fixture.id,
            'code': fixture.code,
            'title': fixture.name,
            if (fixture.payload.isNotEmpty)
              'payloadKeys': fixture.payload.keys.toList(),
            'summary': '$featureLabel · ${fixture.code} — ${fixture.name}',
          });
        }
      }
    }

    return dependents;
  }
}
