part of '../spec_app_tools.dart';

/// Outils Adr : lecture et navigation de l’atelier ADR.
const List<VibeToolDeclaration> _adrToolDeclarations = <VibeToolDeclaration>[
  VibeToolDeclaration(
    name: 'inspect_adr',
    description: 'Lit le détail complet d’un Architecture Decision Record (id, ADR-xxxx ou titre) avec son scope résolu (portée workspace/domain, domaine rattaché, nature functional/build, stack technique, couches buildLayers, impacts systèmes, relations supersedes) ainsi que le scope de sélection courant, ou filtre la liste des ADR.',
    parametersSchema: <String, Object?>{
      'type': 'object',
      'properties': <String, Object?>{
        'idOrCode': <String, Object?>{
          'type': 'string',
          'description': 'Identifiant (adr_xxx), code (ADR-0001) ou titre de l’ADR à inspecter en détail (optionnel — omettre pour lister/filtrer ou lire uniquement le scope courant).',
        },
        'scope': <String, Object?>{
          'type': 'string',
          'description': 'Filtre de portée ("workspace" ou "domain") lorsqu’aucun idOrCode n’est fourni.',
        },
        'domainId': <String, Object?>{
          'type': 'string',
          'description': 'Identifiant, code ou nom du domaine fonctionnel pour filtrer les ADR.',
        },
        'includeWorkspace': <String, Object?>{
          'type': 'boolean',
          'description': 'Inclut aussi les ADR transverses workspace lorsque domainId est renseigné (false par défaut).',
        },
        'kind': <String, Object?>{
          'type': 'string',
          'description': 'Filtre de nature ("functional" ou "build").',
        },
        'status': <String, Object?>{
          'type': 'string',
          'description': 'Filtre de statut ("proposed", "accepted", "rejected", "deprecated", "superseded").',
        },
        'category': <String, Object?>{
          'type': 'string',
          'description': 'Filtre de catégorie ("architecture", "integration", "data", "security", "infrastructure", "frontend", "stack", "governance").',
        },
        'query': <String, Object?>{
          'type': 'string',
          'description': 'Recherche plein texte sur le code, le titre, la décision, les tags ou les impacts.',
        },
      },
    },
  ),
  VibeToolDeclaration(
    name: 'focus_adr',
    description: 'Sélectionne une fiche ADR (idOrCode) dans l’atelier ADR et/ou ajuste les filtres de portée (scope: all|workspace|domain), de domaine (domainId), de nature (kind), de statut (status) ou de catégorie (category) afin de cibler le scope privilégié.',
    parametersSchema: <String, Object?>{
      'type': 'object',
      'properties': <String, Object?>{
        'idOrCode': <String, Object?>{
          'type': 'string',
          'description': 'Identifiant (adr_xxx), code (ADR-0001) ou titre de la fiche ADR à sélectionner (optionnel).',
        },
        'scope': <String, Object?>{
          'type': 'string',
          'description':
              'Filtre de portée de l’atelier ("all", "workspace" ou "domain").',
        },
        'domainId': <String, Object?>{
          'type': 'string',
          'description': 'Identifiant, code ou nom du domaine fonctionnel à filtrer (lorsque scope="domain").',
        },
        'kind': <String, Object?>{
          'type': 'string',
          'description': 'Filtre de nature ("all", "functional" ou "build").',
        },
        'status': <String, Object?>{
          'type': 'string',
          'description': 'Filtre de statut ("all", "proposed", "accepted", "rejected", "deprecated", "superseded").',
        },
        'category': <String, Object?>{
          'type': 'string',
          'description': 'Filtre de catégorie ("all", "architecture", "integration", "data", "security", "infrastructure", "frontend", "stack", "governance").',
        },
      },
    },
  ),
];

/// Exécuteurs des outils déclarés dans [_adrToolDeclarations].
Map<String, VibeToolHandler> _adrToolHandlers({
  required DomainCatalog Function()? readDomainCatalog,
  required AdrCatalog Function()? readAdrCatalog,
  required AdrFocusSnapshot Function()? readAdrFocus,
  required FocusAdrCallback? onFocusAdr,
}) => <String, VibeToolHandler>{
  'inspect_adr': (call) async {
    final adrCatalog = readAdrCatalog?.call() ?? AdrCatalog.empty;
    final domainCatalog = readDomainCatalog?.call() ?? DomainCatalog.empty;
    final focusSnapshot = readAdrFocus?.call();
    final currentSelection = _buildAdrCurrentSelectionJson(
      focus: focusSnapshot,
      adrCatalog: adrCatalog,
      domainCatalog: domainCatalog,
    );

    final idOrCode = (call.arguments['idOrCode'] as String?)?.trim() ?? '';
    if (idOrCode.isNotEmpty) {
      final record = adrCatalog.findRecord(idOrCode);
      if (record == null) {
        final available = adrCatalog.records
            .map((r) => '${r.code} (${r.id})')
            .join(', ');
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message:
              'Aucun ADR ne correspond à "$idOrCode". '
              '${available.isEmpty ? 'Le catalogue ADR est vide.' : 'Disponibles : $available.'}',
        );
      }
      return VibeToolResult(
        callId: call.id,
        name: call.name,
        data: <String, Object?>{
          'adr': <String, Object?>{'code': record.code, ...record.toJson()},
          'resolvedScope': _buildAdrResolvedScopeJson(
            record,
            domainCatalog: domainCatalog,
            adrCatalog: adrCatalog,
          ),
          'currentSelection': currentSelection,
        },
      );
    }

    final scopeRaw = (call.arguments['scope'] as String?)?.trim() ?? '';
    final domainRaw = (call.arguments['domainId'] as String?)?.trim() ?? '';
    final includeWorkspace =
        call.arguments['includeWorkspace'] as bool? ?? false;
    final kindRaw = (call.arguments['kind'] as String?)?.trim() ?? '';
    final statusRaw = (call.arguments['status'] as String?)?.trim() ?? '';
    final categoryRaw = (call.arguments['category'] as String?)?.trim() ?? '';
    final query = (call.arguments['query'] as String?)?.trim() ?? '';

    final filterScope = scopeRaw.isEmpty || scopeRaw.toLowerCase() == 'all'
        ? null
        : AdrScope.fromJson(scopeRaw);
    final resolvedDomain = _resolveDomainInCatalog(domainCatalog, domainRaw);
    final filterDomainId =
        resolvedDomain?.id ?? (domainRaw.isEmpty ? null : domainRaw);
    final filterKind = kindRaw.isEmpty || kindRaw.toLowerCase() == 'all'
        ? null
        : AdrKind.fromJson(kindRaw);
    final filterStatus = statusRaw.isEmpty || statusRaw.toLowerCase() == 'all'
        ? null
        : AdrStatus.fromJson(statusRaw);
    final filterCategory =
        categoryRaw.isEmpty || categoryRaw.toLowerCase() == 'all'
        ? null
        : AdrCategory.fromJson(categoryRaw);

    final matching = adrCatalog.records.where((r) {
      if (filterScope != null && r.scope != filterScope) return false;
      if (filterDomainId != null) {
        final matchesDomain =
            r.scope == AdrScope.domain && r.domainId == filterDomainId;
        final matchesWorkspace =
            includeWorkspace && r.scope == AdrScope.workspace;
        if (!matchesDomain && !matchesWorkspace) return false;
      }
      if (filterKind != null && r.kind != filterKind) return false;
      if (filterStatus != null && r.status != filterStatus) return false;
      if (filterCategory != null && r.category != filterCategory) {
        return false;
      }
      if (query.isNotEmpty && !r.matchesQuery(query)) return false;
      return true;
    }).toList();

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'recordCount': matching.length,
        'totalCatalogCount': adrCatalog.records.length,
        'currentSelection': currentSelection,
        'records': <Object?>[
          for (final r in matching)
            <String, Object?>{
              'id': r.id,
              'code': r.code,
              'number': r.number,
              'title': r.title,
              'status': r.status.name,
              'statusLabel': r.status.label,
              'resolvedScope': _buildAdrResolvedScopeJson(
                r,
                domainCatalog: domainCatalog,
                adrCatalog: adrCatalog,
              ),
              if (r.decision.isNotEmpty) 'decision': r.decision,
              if (r.tags.isNotEmpty) 'tags': r.tags,
            },
        ],
      },
    );
  },
  'focus_adr': (call) async {
    final adrCatalog = readAdrCatalog?.call() ?? AdrCatalog.empty;
    final domainCatalog = readDomainCatalog?.call() ?? DomainCatalog.empty;

    final idOrCode = (call.arguments['idOrCode'] as String?)?.trim() ?? '';
    ArchitectureDecisionRecord? resolvedAdr;
    if (idOrCode.isNotEmpty) {
      resolvedAdr = adrCatalog.findRecord(idOrCode);
      if (resolvedAdr == null) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: 'Aucun ADR ne correspond à "$idOrCode".',
        );
      }
    }

    final hasScopeArg = call.arguments.containsKey('scope');
    final scopeRaw = (call.arguments['scope'] as String?)?.trim() ?? '';
    final updateScope = hasScopeArg && scopeRaw.isNotEmpty;
    final AdrScope? targetScope = !updateScope
        ? null
        : (scopeRaw.toLowerCase() == 'all' || scopeRaw.toLowerCase() == 'tous'
              ? null
              : AdrScope.fromJson(scopeRaw));

    final hasDomainArg = call.arguments.containsKey('domainId');
    final domainRaw = (call.arguments['domainId'] as String?)?.trim() ?? '';
    FunctionalDomain? resolvedDomain;
    if (domainRaw.isNotEmpty &&
        domainRaw.toLowerCase() != 'all' &&
        domainRaw.toLowerCase() != 'null') {
      resolvedDomain = _resolveDomainInCatalog(domainCatalog, domainRaw);
      if (resolvedDomain == null) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: 'Aucun domaine ne correspond à "$domainRaw".',
        );
      }
    } else if (targetScope == AdrScope.domain &&
        resolvedAdr?.domainId != null) {
      resolvedDomain = _resolveDomainInCatalog(
        domainCatalog,
        resolvedAdr!.domainId!,
      );
    }
    final updateDomainId =
        hasDomainArg ||
        (updateScope && targetScope != AdrScope.domain) ||
        (targetScope == AdrScope.domain && resolvedDomain != null);
    final String? targetDomainId = targetScope == AdrScope.workspace
        ? null
        : resolvedDomain?.id;

    final kindRaw = (call.arguments['kind'] as String?)?.trim() ?? '';
    final updateKind = kindRaw.isNotEmpty;
    final AdrKind? targetKind = !updateKind || kindRaw.toLowerCase() == 'all'
        ? null
        : AdrKind.fromJson(kindRaw);

    final statusRaw = (call.arguments['status'] as String?)?.trim() ?? '';
    final updateStatus = statusRaw.isNotEmpty;
    final AdrStatus? targetStatus =
        !updateStatus || statusRaw.toLowerCase() == 'all'
        ? null
        : AdrStatus.fromJson(statusRaw);

    final categoryRaw = (call.arguments['category'] as String?)?.trim() ?? '';
    final updateCategory = categoryRaw.isNotEmpty;
    final AdrCategory? targetCategory =
        !updateCategory || categoryRaw.toLowerCase() == 'all'
        ? null
        : AdrCategory.fromJson(categoryRaw);

    onFocusAdr?.call(
      adrId: resolvedAdr?.id,
      scope: targetScope,
      updateScope: updateScope,
      domainId: targetDomainId,
      updateDomainId: updateDomainId,
      kind: targetKind,
      updateKind: updateKind,
      status: targetStatus,
      updateStatus: updateStatus,
      category: targetCategory,
      updateCategory: updateCategory,
    );

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        if (resolvedAdr != null) ...<String, Object?>{
          'focusedAdrId': resolvedAdr.id,
          'focusedAdrCode': resolvedAdr.code,
          'focusedAdrTitle': resolvedAdr.title,
          'resolvedScope': _buildAdrResolvedScopeJson(
            resolvedAdr,
            domainCatalog: domainCatalog,
            adrCatalog: adrCatalog,
          ),
        },
        if (updateScope) 'activeScopeFilter': targetScope?.name ?? 'all',
        if (updateDomainId && targetDomainId != null)
          'focusedDomainId': targetDomainId,
        if (updateKind) 'activeKindFilter': targetKind?.name ?? 'all',
        if (updateStatus) 'activeStatusFilter': targetStatus?.name ?? 'all',
        if (updateCategory)
          'activeCategoryFilter': targetCategory?.name ?? 'all',
      },
    );
  },
};

FunctionalDomain? _resolveDomainInCatalog(
  DomainCatalog catalog,
  String idOrCodeOrName,
) {
  final trimmed = idOrCodeOrName.trim();
  if (trimmed.isEmpty) return null;
  for (final d in catalog.domains) {
    if (d.id == trimmed) return d;
  }
  final lower = trimmed.toLowerCase();
  for (final d in catalog.domains) {
    if (d.domainCode.toLowerCase() == lower || d.name.toLowerCase() == lower) {
      return d;
    }
  }
  return null;
}

Map<String, Object?> _buildAdrResolvedScopeJson(
  ArchitectureDecisionRecord adr, {
  required DomainCatalog domainCatalog,
  required AdrCatalog adrCatalog,
}) {
  final domain = adr.scope == AdrScope.domain && adr.domainId != null
      ? domainCatalog.domains.where((d) => d.id == adr.domainId).firstOrNull
      : null;
  final domainStack = domain == null
      ? null
      : domainCatalog.techStackForDomain(domain);
  final buildStack = adr.kind == AdrKind.build && adr.techStackId != null
      ? domainCatalog.techStacks
            .where((s) => s.id == adr.techStackId)
            .firstOrNull
      : null;
  final impactedServices = <Map<String, Object?>>[
    for (final svcId in adr.allImpactedServiceIds)
      () {
        final svc = domainCatalog.microservices
            .where((s) => s.id == svcId)
            .firstOrNull;
        return <String, Object?>{
          'id': svcId,
          if (svc != null) ...<String, Object?>{
            'code': svc.serviceCode,
            'name': svc.name,
            'kind': svc.kind.name,
            'domainId': svc.domainId,
          },
        };
      }(),
  ];
  return <String, Object?>{
    'scope': adr.scope.name,
    'scopeLabel': adr.scope.label,
    if (adr.scope == AdrScope.domain)
      'domain': <String, Object?>{
        'id': adr.domainId,
        if (domain != null) ...<String, Object?>{
          'code': domain.domainCode,
          'name': domain.name,
          if (domainStack != null)
            'defaultTechStack': <String, Object?>{
              'id': domainStack.id,
              'code': domainStack.code,
              'name': domainStack.name,
              'stackType': domainStack.stackType.name,
            },
        },
      },
    'kind': adr.kind.name,
    'kindLabel': adr.kind.label,
    if (adr.kind == AdrKind.functional)
      'effectiveBuildLayers': [
        for (final l in ArchitectureDecisionRecord.functionalBuildLayers)
          l.name,
      ],
    if (adr.kind == AdrKind.build) ...<String, Object?>{
      'techStack': adr.techStackId == null
          ? null
          : <String, Object?>{
              'id': adr.techStackId,
              if (buildStack != null) ...<String, Object?>{
                'code': buildStack.code,
                'name': buildStack.name,
                'stackType': buildStack.stackType.name,
                'stackTypeLabel': buildStack.stackType.label,
              },
            },
      'buildLayers': <Object?>[
        for (final layer in adr.buildLayers)
          <String, Object?>{
            'name': layer.name,
            'slug': layer.slug,
            'label': buildStack != null
                ? layer.labelFor(buildStack.stackType)
                : layer.label,
          },
      ],
    },
    'category': adr.category.name,
    'categoryLabel': adr.category.label,
    if (impactedServices.isNotEmpty) 'impactedServices': impactedServices,
    if (adr.supersedesIds.isNotEmpty)
      'supersedes': [
        for (final prevId in adr.supersedesIds)
          adrCatalog.recordById(prevId)?.code ?? prevId,
      ],
    if (adr.supersededById != null)
      'supersededBy':
          adrCatalog.recordById(adr.supersededById)?.code ?? adr.supersededById,
  };
}

Map<String, Object?> _buildAdrCurrentSelectionJson({
  required AdrFocusSnapshot? focus,
  required AdrCatalog adrCatalog,
  required DomainCatalog domainCatalog,
}) {
  final selectedAdr = adrCatalog.findRecord(focus?.focusedAdrId);
  final filterDomain = focus?.focusedDomainId == null
      ? null
      : domainCatalog.domains
            .where((d) => d.id == focus!.focusedDomainId)
            .firstOrNull;
  return <String, Object?>{
    'activeScopeFilter': focus?.activeScopeFilter?.name ?? 'all',
    if (focus?.focusedDomainId != null)
      'focusedDomain': <String, Object?>{
        'id': focus!.focusedDomainId,
        if (filterDomain != null) ...<String, Object?>{
          'code': filterDomain.domainCode,
          'name': filterDomain.name,
        },
      },
    if (focus?.activeKindFilter != null)
      'activeKindFilter': focus!.activeKindFilter!.name,
    if (focus?.activeStatusFilter != null)
      'activeStatusFilter': focus!.activeStatusFilter!.name,
    if (focus?.activeCategoryFilter != null)
      'activeCategoryFilter': focus!.activeCategoryFilter!.name,
    if (focus != null && focus.activeSearchQuery.trim().isNotEmpty)
      'activeSearchQuery': focus.activeSearchQuery.trim(),
    'selectedAdr': selectedAdr == null
        ? null
        : <String, Object?>{
            'id': selectedAdr.id,
            'code': selectedAdr.code,
            'number': selectedAdr.number,
            'title': selectedAdr.title,
            'status': selectedAdr.status.name,
            'statusLabel': selectedAdr.status.label,
            'resolvedScope': _buildAdrResolvedScopeJson(
              selectedAdr,
              domainCatalog: domainCatalog,
              adrCatalog: adrCatalog,
            ),
          },
  };
}
