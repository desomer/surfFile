/// Générateur et exportateur de spécifications au format **OpenSpec (`specs/`)**
/// ([OpenSpecSddExporter], [OpenSpecSddBundle], [OpenSpecFileEntry],
/// [OpenSpecFolderExportResult]).
///
/// Produit une arborescence `specs/` structurée pour le codebase :
/// - `specs/domains/<model-slug>/spec.md` (modèles, Value Objects, invariants, règles & scénarios)
/// - `specs/use-cases/<use-case-slug>/spec.md` (cas d'usage CQRS, ports, scénarios & tâches)
/// - `specs/contracts/rest/openapi-<domain>.yaml` (contrats OpenAPI 3.0.3 consolidés par domaine)
/// - `specs/contracts/events/<event-slug>.yaml` (schémas d'événements métier)
/// - `specs/contracts/asyncapi/asyncapi.yaml` (contrat AsyncAPI 3.0.0 consolidé)
/// - `specs/infrastructure/{inbound, outbound, persistence, environments}/spec.md`
/// - `specs/architecture/{context.md, containers.md, components.md, adr/}`
library;

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:super_schema_dsl/super_schema_dsl.dart';

import '../../models/architecture_decision_record.dart';
import '../../models/build_tech_stack_profile.dart';
import '../../models/business_rule_spec.dart';
import '../../models/domain_catalog.dart';
import '../../models/domain_contracts.dart';
import '../../models/domain_inbound_endpoints.dart';
import '../../models/domain_outbound_mappings.dart';
import '../../models/spec_forge_project.dart';
import '../../models/usecase_orchestration_spec.dart';
import '../../models/value_object_spec.dart';
import '../spec_storage_slug.dart';
import 'adr_markdown_exporter.dart';
import 'endpoint_asyncapi_exporter.dart';
import 'endpoint_openapi_exporter.dart';

/// Nature fonctionnelle d'un fichier généré dans une arborescence `specs/`.
enum OpenSpecFileKind {
  /// Spécification de domaine `specs/domains/<model>/spec.md`.
  domainSpec('Domaine', 'domain'),

  /// Spécification de cas d'usage `specs/use-cases/<use-case>/spec.md`.
  useCaseSpec('Use Case', 'use-case'),

  /// Contrat OpenAPI REST `specs/contracts/rest/openapi-<domain>.yaml`.
  contractRest('OpenAPI REST', 'openapi'),

  /// Schéma d'événement `specs/contracts/events/<event>.yaml`.
  contractEvent('Event Schema', 'event'),

  /// Contrat AsyncAPI `specs/contracts/asyncapi/asyncapi.yaml`.
  contractAsyncApi('AsyncAPI', 'asyncapi'),

  /// Spécification des adaptateurs entrants `specs/infrastructure/inbound/spec.md`.
  infrastructureInbound('Inbound', 'inbound'),

  /// Spécification des adaptateurs sortants ACL `specs/infrastructure/outbound/spec.md`.
  infrastructureOutbound('Outbound / ACL', 'outbound'),

  /// Spécification de persistance `specs/infrastructure/persistence/spec.md`.
  infrastructurePersistence('Persistance', 'persistence'),

  /// Spécification d'environnements & config `specs/infrastructure/environments/spec.md`.
  infrastructureEnvironments('Environnements', 'env'),

  /// Architecture contexte C4 & DDD `specs/architecture/context.md`.
  architectureContext('Context C4', 'context.md'),

  /// Architecture conteneurs C4 & applicatifs `specs/architecture/containers.md`.
  architectureContainers('Containers C4', 'containers.md'),

  /// Architecture composants & ports `specs/architecture/components.md`.
  architectureComponents('Components C4', 'components.md'),

  /// Index ou fiche ADR `specs/architecture/adr/...`.
  architectureAdr('ADR', 'adr');

  const OpenSpecFileKind(this.label, this.shortTag);

  /// Libellé lisible en français.
  final String label;

  /// Étiquette courte affichée dans l'arborescence.
  final String shortTag;
}

/// Portée de génération OpenSpec.
enum OpenSpecScope {
  /// Uniquement le domaine applicatif actif.
  domain('Domaine actif'),

  /// Tous les domaines applicatifs du workspace.
  workspace('Workspace complet');

  const OpenSpecScope(this.label);

  /// Libellé affiché dans le sélecteur de portée.
  final String label;
}

/// Fichier individuel généré dans un [OpenSpecSddBundle].
@immutable
class OpenSpecFileEntry {
  /// Crée une entrée de fichier `specs/`.
  const OpenSpecFileEntry({
    required this.id,
    required this.relativePath,
    required this.title,
    required this.kind,
    required this.content,
    this.folderGroup = '',
  });

  /// Identifiant stable pour l'interface et les tests.
  final String id;

  /// Chemin relatif POSIX depuis la racine cible (ex. `specs/architecture/context.md`).
  final String relativePath;

  /// Titre court affiché dans l'arborescence.
  final String title;

  /// Nature du fichier.
  final OpenSpecFileKind kind;

  /// Contenu Markdown généré.
  final String content;

  /// Sous-groupe hiérarchique (`domains`, `use-cases`, `architecture`, `architecture/adr`).
  final String folderGroup;

  /// Vérifie les invariants de l'entrée.
  void validate() {
    if (id.trim().isEmpty) {
      throw const FormatException('OpenSpecFileEntry.id requis.');
    }
    if (relativePath.trim().isEmpty) {
      throw const FormatException('OpenSpecFileEntry.relativePath requis.');
    }
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is OpenSpecFileEntry &&
          other.id == id &&
          other.relativePath == relativePath &&
          other.title == title &&
          other.kind == kind &&
          other.content == content &&
          other.folderGroup == folderGroup;

  @override
  int get hashCode =>
      Object.hash(id, relativePath, title, kind, content, folderGroup);
}

/// Bundle complet de fichiers `specs/` généré pour un domaine ou un workspace.
@immutable
class OpenSpecSddBundle {
  /// Crée un bundle `specs/` immuable.
  OpenSpecSddBundle({
    required List<FunctionalDomain> domains,
    required List<OpenSpecFileEntry> files,
    required this.domainsCount,
    required this.useCasesCount,
    required this.contractsCount,
    required this.infrastructureCount,
    required this.adrCount,
    required this.tasksTotal,
    required this.tasksDone,
    required this.generatedAt,
  }) : domains = List<FunctionalDomain>.unmodifiable(domains),
       files = List<OpenSpecFileEntry>.unmodifiable(files);

  /// Domaines applicatifs inclus dans ce bundle.
  final List<FunctionalDomain> domains;

  /// Fichiers générés dans l'ordre canonique.
  final List<OpenSpecFileEntry> files;

  /// Nombre de dossiers de domaines sous `specs/domains/`.
  final int domainsCount;

  /// Nombre de dossiers de cas d'usage sous `specs/use-cases/`.
  final int useCasesCount;

  /// Nombre de fichiers de contrats sous `specs/contracts/`.
  final int contractsCount;

  /// Nombre de dossiers d'infrastructure sous `specs/infrastructure/`.
  final int infrastructureCount;

  /// Nombre de fiches ADR sous `specs/architecture/adr/`.
  final int adrCount;

  /// Nombre total de tâches générées dans les Use Cases.
  final int tasksTotal;

  /// Nombre de tâches déjà marquées comme complétées (`[x]`).
  final int tasksDone;

  /// Horodatage UTC de génération.
  final DateTime generatedAt;

  /// Vérifie les invariants du bundle.
  void validate() {
    for (final file in files) {
      file.validate();
    }
  }
}

/// Résultat d'une écriture sur disque d'une arborescence `specs/`.
@immutable
class OpenSpecFolderExportResult {
  /// Crée un résultat d'export.
  OpenSpecFolderExportResult({
    required this.outputDirectory,
    required this.bundle,
    required List<File> exportedFiles,
    required this.exportedAt,
  }) : exportedFiles = List<File>.unmodifiable(exportedFiles);

  /// Dossier cible choisi par l'utilisateur.
  final Directory outputDirectory;

  /// Bundle exporté.
  final OpenSpecSddBundle bundle;

  /// Liste ordonnée des fichiers écrits sur disque.
  final List<File> exportedFiles;

  /// Horodatage UTC de l'export.
  final DateTime exportedAt;
}

/// Construit et exporte l'arborescence `specs/` (`domains/`, `use-cases/`,
/// `architecture/`).
abstract final class OpenSpecSddExporter {
  /// Construit le bundle `specs/` pour [domain] (ou pour tout [catalog] si
  /// [scope] vaut [OpenSpecScope.workspace]).
  static OpenSpecSddBundle buildBundle({
    required FunctionalDomain domain,
    DomainCatalog? catalog,
    AdrCatalog? adrCatalog,
    SpecForgeProject? activeProject,
    OpenSpecScope scope = OpenSpecScope.domain,
    Microservice? selectedService,
    DateTime? generatedAt,
  }) {
    final now = (generatedAt ?? DateTime.now()).toUtc();
    final effectiveCatalog = catalog ?? DomainCatalog.empty;
    final scopedDomains =
        scope == OpenSpecScope.workspace && effectiveCatalog.domains.isNotEmpty
        ? effectiveCatalog.domains
        : <FunctionalDomain>[domain];
    final effectiveServiceId =
        scope == OpenSpecScope.domain ? selectedService?.id : null;
    final effectiveService =
        scope == OpenSpecScope.domain ? selectedService : null;

    final files = <OpenSpecFileEntry>[];
    final usedIds = <String>{};

    String uniqueId(String base) {
      var candidate = base;
      var suffix = 2;
      while (!usedIds.add(candidate)) {
        candidate = '${base}_$suffix';
        suffix++;
      }
      return candidate;
    }

    var domainsFolderCount = 0;
    var tasksTotal = 0;
    var tasksDone = 0;
    final usedDomainFolderSlugs = <String>{};

    // 1. specs/domains/<model-slug>/spec.md (1 dossier par modèle du domaine,
    //    avec repli sur <domain-slug>/spec.md si le domaine n'a aucun modèle).
    for (final d in scopedDomains) {
      final contracts = d.contracts ?? DomainContracts.empty;
      final contractEntries = contracts.groups
          .expand((g) => g.children)
          .where(
            (e) =>
                effectiveServiceId == null ||
                (contracts.details[e.id]?.matchesService(effectiveServiceId) ??
                    true),
          )
          .toList(growable: false);

      if (contractEntries.isEmpty) {
        var domainSlug = SpecStorageSlug.slugify(d.domainCode, fallback: 'domain');
        if (!usedDomainFolderSlugs.add(domainSlug)) {
          domainSlug = '${d.domainCode}-$domainSlug';
          usedDomainFolderSlugs.add(domainSlug);
        }
        domainsFolderCount++;
        final domainMd = _buildDomainSpecMd(
          domain: d,
          catalog: effectiveCatalog,
          activeProject: activeProject,
          selectedService: effectiveService,
          serviceId: effectiveServiceId,
          generatedAt: now,
        );
        files.add(
          OpenSpecFileEntry(
            id: uniqueId('domain_$domainSlug'),
            relativePath: 'specs/domains/$domainSlug/spec.md',
            title: '$domainSlug/spec.md',
            kind: OpenSpecFileKind.domainSpec,
            folderGroup: 'domains',
            content: domainMd,
          ),
        );
      } else {
        for (final entry in contractEntries) {
          var modelSlug = SpecStorageSlug.slugify(
            entry.name,
            fallback: entry.id,
          );
          if (!usedDomainFolderSlugs.add(modelSlug)) {
            modelSlug = SpecStorageSlug.slugify(
              '${d.domainCode}-${entry.name}',
              fallback: entry.id,
            );
            usedDomainFolderSlugs.add(modelSlug);
          }
          domainsFolderCount++;
          final modelBuild = _buildModelSpecMd(
            domain: d,
            entry: entry,
            contracts: contracts,
            catalog: effectiveCatalog,
            activeProject: activeProject,
            selectedService: effectiveService,
            serviceId: effectiveServiceId,
            generatedAt: now,
          );
          tasksTotal += modelBuild.total;
          tasksDone += modelBuild.done;
          files.add(
            OpenSpecFileEntry(
              id: uniqueId('domain_$modelSlug'),
              relativePath: 'specs/domains/$modelSlug/spec.md',
              title: '$modelSlug/spec.md',
              kind: OpenSpecFileKind.domainSpec,
              folderGroup: 'domains',
              content: modelBuild.markdown,
            ),
          );
        }
      }
    }

    // 2. specs/use-cases/<use-case-slug>/spec.md
    var useCasesCount = 0;
    final usedUcSlugs = <String>{};

    for (final d in scopedDomains) {
      final useCases =
          (d.useCaseOrchestration?.useCases ??
                  const <ApplicationUseCaseSpec>[])
              .where((u) => u.matchesService(effectiveServiceId));
      for (final uc in useCases) {
        useCasesCount++;
        var ucSlug = SpecStorageSlug.slugify(uc.name, fallback: uc.code);
        if (!usedUcSlugs.add(ucSlug)) {
          ucSlug = '${d.domainCode}-$ucSlug';
          usedUcSlugs.add(ucSlug);
        }
        final ucBuild = _buildUseCaseSpecMd(
          domain: d,
          useCase: uc,
          catalog: effectiveCatalog,
          selectedService: effectiveService,
          generatedAt: now,
        );
        tasksTotal += ucBuild.total;
        tasksDone += ucBuild.done;
        files.add(
          OpenSpecFileEntry(
            id: uniqueId('uc_$ucSlug'),
            relativePath: 'specs/use-cases/$ucSlug/spec.md',
            title: '$ucSlug/spec.md',
            kind: OpenSpecFileKind.useCaseSpec,
            folderGroup: 'use-cases',
            content: ucBuild.markdown,
          ),
        );
      }
    }

    if (useCasesCount == 0) {
      final fallbackSlug = SpecStorageSlug.slugify(
        '${domain.domainCode}-overview',
        fallback: 'domain-overview',
      );
      files.add(
        OpenSpecFileEntry(
          id: uniqueId('uc_$fallbackSlug'),
          relativePath: 'specs/use-cases/$fallbackSlug/spec.md',
          title: '$fallbackSlug/spec.md',
          kind: OpenSpecFileKind.useCaseSpec,
          folderGroup: 'use-cases',
          content: _buildEmptyUseCaseTemplateMd(
            domain,
            activeProject,
            catalog: effectiveCatalog,
            selectedService: effectiveService,
          ),
        ),
      );
    }

    // 3. specs/contracts/{rest/, events/, asyncapi/}
    final contractFiles = _buildContractFiles(
      scopedDomains: scopedDomains,
      catalog: effectiveCatalog,
      serviceId: effectiveServiceId,
      uniqueId: uniqueId,
    );
    files.addAll(contractFiles);

    // 4. specs/infrastructure/{inbound, outbound, persistence, environments}/spec.md
    final inboundBuild = _buildInfrastructureInboundMd(
      scopedDomains: scopedDomains,
      catalog: effectiveCatalog,
      selectedService: effectiveService,
      serviceId: effectiveServiceId,
      generatedAt: now,
    );
    tasksTotal += inboundBuild.total;
    tasksDone += inboundBuild.done;
    files.add(
      OpenSpecFileEntry(
        id: 'infra_inbound',
        relativePath: 'specs/infrastructure/inbound/spec.md',
        title: 'inbound/spec.md',
        kind: OpenSpecFileKind.infrastructureInbound,
        folderGroup: 'infrastructure',
        content: inboundBuild.markdown,
      ),
    );

    final outboundBuild = _buildInfrastructureOutboundMd(
      scopedDomains: scopedDomains,
      catalog: effectiveCatalog,
      selectedService: effectiveService,
      serviceId: effectiveServiceId,
      generatedAt: now,
    );
    tasksTotal += outboundBuild.total;
    tasksDone += outboundBuild.done;
    files.add(
      OpenSpecFileEntry(
        id: 'infra_outbound',
        relativePath: 'specs/infrastructure/outbound/spec.md',
        title: 'outbound/spec.md',
        kind: OpenSpecFileKind.infrastructureOutbound,
        folderGroup: 'infrastructure',
        content: outboundBuild.markdown,
      ),
    );

    final persistenceBuild = _buildInfrastructurePersistenceMd(
      scopedDomains: scopedDomains,
      catalog: effectiveCatalog,
      selectedService: effectiveService,
      serviceId: effectiveServiceId,
      generatedAt: now,
    );
    tasksTotal += persistenceBuild.total;
    tasksDone += persistenceBuild.done;
    files.add(
      OpenSpecFileEntry(
        id: 'infra_persistence',
        relativePath: 'specs/infrastructure/persistence/spec.md',
        title: 'persistence/spec.md',
        kind: OpenSpecFileKind.infrastructurePersistence,
        folderGroup: 'infrastructure',
        content: persistenceBuild.markdown,
      ),
    );

    files.add(
      OpenSpecFileEntry(
        id: 'infra_environments',
        relativePath: 'specs/infrastructure/environments/spec.md',
        title: 'environments/spec.md',
        kind: OpenSpecFileKind.infrastructureEnvironments,
        folderGroup: 'infrastructure',
        content: _buildInfrastructureEnvironmentsMd(
          scopedDomains: scopedDomains,
          catalog: effectiveCatalog,
          selectedService: effectiveService,
          generatedAt: now,
        ),
      ),
    );

    // 4. specs/architecture/{context.md, containers.md, components.md, adr/}
    final relevantAdrs = _relevantAdrs(adrCatalog, scopedDomains);

    files.add(
      OpenSpecFileEntry(
        id: 'arch_context',
        relativePath: 'specs/architecture/context.md',
        title: 'context.md',
        kind: OpenSpecFileKind.architectureContext,
        folderGroup: 'architecture',
        content: _buildArchitectureContextMd(
          scopedDomains: scopedDomains,
          catalog: effectiveCatalog,
          activeProject: activeProject,
          generatedAt: now,
        ),
      ),
    );
    files.add(
      OpenSpecFileEntry(
        id: 'arch_containers',
        relativePath: 'specs/architecture/containers.md',
        title: 'containers.md',
        kind: OpenSpecFileKind.architectureContainers,
        folderGroup: 'architecture',
        content: _buildArchitectureContainersMd(
          scopedDomains: scopedDomains,
          catalog: effectiveCatalog,
          selectedService: effectiveService,
          generatedAt: now,
        ),
      ),
    );
    files.add(
      OpenSpecFileEntry(
        id: 'arch_components',
        relativePath: 'specs/architecture/components.md',
        title: 'components.md',
        kind: OpenSpecFileKind.architectureComponents,
        folderGroup: 'architecture',
        content: _buildArchitectureComponentsMd(
          scopedDomains: scopedDomains,
          serviceId: effectiveServiceId,
          generatedAt: now,
        ),
      ),
    );

    files.add(
      OpenSpecFileEntry(
        id: 'arch_adr_readme',
        relativePath: 'specs/architecture/adr/README.md',
        title: 'adr/README.md',
        kind: OpenSpecFileKind.architectureAdr,
        folderGroup: 'architecture/adr',
        content: _buildAdrIndexMd(relevantAdrs),
      ),
    );

    for (final adr in relevantAdrs) {
      final fileName = AdrMarkdownExporter.fileNameFor(adr);
      files.add(
        OpenSpecFileEntry(
          id: uniqueId('adr_${adr.code.toLowerCase()}'),
          relativePath: 'specs/architecture/adr/$fileName',
          title: fileName,
          kind: OpenSpecFileKind.architectureAdr,
          folderGroup: 'architecture/adr',
          content: AdrMarkdownExporter.formatAdrMarkdown(
            adr,
            domainCatalog: effectiveCatalog,
            adrCatalog: adrCatalog,
          ),
        ),
      );
    }

    return OpenSpecSddBundle(
      domains: scopedDomains,
      files: files,
      domainsCount: domainsFolderCount,
      useCasesCount: useCasesCount,
      contractsCount: contractFiles.length,
      infrastructureCount: 4,
      adrCount: relevantAdrs.length,
      tasksTotal: tasksTotal,
      tasksDone: tasksDone,
      generatedAt: now,
    )..validate();
  }

  /// Écrit tous les fichiers du [bundle] dans [outputDirectory].
  ///
  /// Si le dossier cible se nomme déjà `specs`, les fichiers sont écrits
  /// directement à sa racine (`domains/...`, `use-cases/...`, `architecture/...`)
  /// afin d'éviter un doublon `specs/specs/`. Sinon un sous-dossier `specs/`
  /// est créé sous [outputDirectory].
  static Future<OpenSpecFolderExportResult> exportToDirectory({
    required OpenSpecSddBundle bundle,
    required Directory outputDirectory,
    DateTime? exportedAt,
  }) async {
    bundle.validate();
    final now = (exportedAt ?? DateTime.now()).toUtc();
    await outputDirectory.create(recursive: true);

    final trimmedPath = outputDirectory.path.replaceAll(RegExp(r'[\\/]+$'), '');
    final baseName = trimmedPath.split(RegExp(r'[\\/]')).last.toLowerCase();
    final stripRootPrefix = baseName == 'specs';

    final writtenFiles = <File>[];
    for (final entry in bundle.files) {
      var rel = entry.relativePath;
      if (stripRootPrefix && rel.startsWith('specs/')) {
        rel = rel.substring('specs/'.length);
      }
      final osRel = rel.replaceAll('/', Platform.pathSeparator);
      final targetFile = File(
        '${outputDirectory.path}${Platform.pathSeparator}$osRel',
      );
      await targetFile.parent.create(recursive: true);
      await targetFile.writeAsString(entry.content, flush: true);
      writtenFiles.add(targetFile);
    }

    return OpenSpecFolderExportResult(
      outputDirectory: outputDirectory,
      bundle: bundle,
      exportedFiles: writtenFiles,
      exportedAt: now,
    );
  }

  static List<OpenSpecFileEntry> _buildContractFiles({
    required List<FunctionalDomain> scopedDomains,
    required DomainCatalog catalog,
    String? serviceId,
    required String Function(String base) uniqueId,
  }) {
    final result = <OpenSpecFileEntry>[];

    // 3a. specs/contracts/rest/openapi-<domain-slug>.yaml
    for (final d in scopedDomains) {
      final slug = SpecStorageSlug.slugify(d.domainCode, fallback: 'domain');
      final openApiYaml = _buildDomainOpenApiYaml(
        domain: d,
        catalog: catalog,
        serviceId: serviceId,
      );
      result.add(
        OpenSpecFileEntry(
          id: uniqueId('contract_rest_$slug'),
          relativePath: 'specs/contracts/rest/openapi-$slug.yaml',
          title: 'openapi-$slug.yaml',
          kind: OpenSpecFileKind.contractRest,
          folderGroup: 'contracts/rest',
          content: openApiYaml,
        ),
      );
    }

    // 3b. specs/contracts/events/<event-slug>.yaml
    final collectedEvents = _collectDomainEvents(
      scopedDomains: scopedDomains,
      catalog: catalog,
      serviceId: serviceId,
    );
    for (final ev in collectedEvents) {
      final yaml = EndpointOpenApiExporter.toYaml(ev.schemaDoc);
      result.add(
        OpenSpecFileEntry(
          id: uniqueId('contract_event_${ev.slug}'),
          relativePath: 'specs/contracts/events/${ev.slug}.yaml',
          title: '${ev.slug}.yaml',
          kind: OpenSpecFileKind.contractEvent,
          folderGroup: 'contracts/events',
          content: yaml,
        ),
      );
    }

    // 3c. specs/contracts/asyncapi/asyncapi.yaml
    final asyncApiYaml = _buildConsolidatedAsyncApiYaml(
      scopedDomains: scopedDomains,
      catalog: catalog,
      serviceId: serviceId,
      collectedEvents: collectedEvents,
    );
    result.add(
      OpenSpecFileEntry(
        id: uniqueId('contract_asyncapi'),
        relativePath: 'specs/contracts/asyncapi/asyncapi.yaml',
        title: 'asyncapi.yaml',
        kind: OpenSpecFileKind.contractAsyncApi,
        folderGroup: 'contracts/asyncapi',
        content: asyncApiYaml,
      ),
    );

    return result;
  }

  static List<JsonNode> _tryParseDsl(String yaml, Set<String> externalTypes) {
    if (yaml.trim().isEmpty) return const <JsonNode>[];
    try {
      return Yaml2JsonSchemasParser(externalTypes: externalTypes).parse(yaml);
    } on Object {
      return const <JsonNode>[];
    }
  }

  static Set<String> _externalTypesFor(
    FunctionalDomain domain,
    List<ValueObjectSpec> valueObjects,
  ) => <String>{
    for (final vo in valueObjects) vo.technicalName,
    if (domain.contracts != null)
      for (final g in domain.contracts!.groups)
        for (final entry in g.children) ...[
          entry.name,
          DomainContracts.technicalNameOf(entry),
        ],
  };

  static String _buildDomainOpenApiYaml({
    required FunctionalDomain domain,
    required DomainCatalog catalog,
    String? serviceId,
  }) {
    final resolvedVos = catalog
        .resolvedValueObjectsForDomain(domain.id)
        .map((v) => v.spec)
        .toList(growable: false);
    final extTypes = _externalTypesFor(domain, resolvedVos);
    final env = catalog.environments
        .where((e) => e.domainId == domain.id)
        .firstOrNull;
    final inboundDoc = domain.inboundEndpoints;
    final restEndpoints = inboundDoc == null
        ? const <JsonNode>[]
        : inboundDoc.endpoints
              .where(
                (ep) =>
                    !DomainInboundEndpoints.isAsyncEndpoint(ep) &&
                    (serviceId == null ||
                        inboundDoc.detailsFor(ep.id).matchesService(serviceId)),
              )
              .toList(growable: false);

    final mergedPaths = <String, Map<String, Object?>>{};
    final mergedSchemas = <String, Object?>{};
    final mergedSecuritySchemes = <String, Object?>{};

    for (final ep in restEndpoints) {
      final details = inboundDoc!.detailsFor(ep.id);
      final reqSections = _tryParseDsl(details.requestSource, extTypes);
      final resSections = _tryParseDsl(details.responsesSource, extTypes);
      final singleDoc = EndpointOpenApiExporter.buildDocument(
        endpoint: ep,
        details: details,
        requestSections: reqSections,
        responseSections: resSections,
        domain: domain,
        environment: env,
        valueObjects: resolvedVos,
      );

      final singlePaths = singleDoc['paths'];
      if (singlePaths is Map) {
        for (final pathEntry in singlePaths.entries) {
          final pathKey = '${pathEntry.key}';
          final methods = pathEntry.value;
          if (methods is Map) {
            final bucket = mergedPaths.putIfAbsent(
              pathKey,
              () => <String, Object?>{},
            );
            for (final methodEntry in methods.entries) {
              bucket['${methodEntry.key}'] = methodEntry.value;
            }
          }
        }
      }

      final components = singleDoc['components'];
      if (components is Map) {
        final schemas = components['schemas'];
        if (schemas is Map) {
          for (final s in schemas.entries) {
            mergedSchemas['${s.key}'] = s.value;
          }
        }
        final secSchemes = components['securitySchemes'];
        if (secSchemes is Map) {
          for (final s in secSchemes.entries) {
            mergedSecuritySchemes['${s.key}'] = s.value;
          }
        }
      }
    }

    final envCode = env?.environmentCode ?? 'prod';
    final doc = <String, Object?>{
      'openapi': '3.0.3',
      'info': <String, Object?>{
        'title': '${domain.name} REST API',
        'version': '1.0.0',
        if (domain.description.trim().isNotEmpty)
          'description': domain.description.trim(),
      },
      'servers': <Object?>[
        <String, Object?>{
          'url': 'https://$envCode.${domain.domainCode}.local',
          'description': env?.name ?? 'Production',
        },
      ],
      'paths': mergedPaths,
      if (mergedSchemas.isNotEmpty || mergedSecuritySchemes.isNotEmpty)
        'components': <String, Object?>{
          if (mergedSchemas.isNotEmpty) 'schemas': mergedSchemas,
          if (mergedSecuritySchemes.isNotEmpty)
            'securitySchemes': mergedSecuritySchemes,
        },
    };
    return EndpointOpenApiExporter.toYaml(doc);
  }

  static List<
    ({
      String slug,
      String eventName,
      String domainCode,
      String channel,
      Map<String, Object?> schemaDoc,
    })
  >
  _collectDomainEvents({
    required List<FunctionalDomain> scopedDomains,
    required DomainCatalog catalog,
    String? serviceId,
  }) {
    final events =
        <
          ({
            String slug,
            String eventName,
            String domainCode,
            String channel,
            Map<String, Object?> schemaDoc,
          })
        >[];
    final seenSlugs = <String>{};

    void registerEvent({
      required String rawName,
      required FunctionalDomain domain,
      String title = '',
      String description = '',
      String channel = '',
      String trigger = '',
      List<String> payloadFields = const <String>[],
    }) {
      final cleanName = rawName.trim();
      if (cleanName.isEmpty) return;
      final slug = SpecStorageSlug.slugify(cleanName, fallback: 'domain-event');
      if (!seenSlugs.add(slug)) return;

      final properties = <String, Object?>{
        'eventId': <String, Object?>{'type': 'string', 'format': 'uuid'},
        'occurredAt': <String, Object?>{
          'type': 'string',
          'format': 'date-time',
        },
      };
      for (final field in payloadFields) {
        final f = field.trim();
        if (f.isEmpty) continue;
        final parts = f.split(':');
        final propName = parts.first.trim();
        final propType = parts.length > 1 ? parts[1].trim() : 'string';
        if (propName.isNotEmpty) {
          properties[propName] = <String, Object?>{
            'type': _normalizeSchemaType(propType),
          };
        }
      }

      final effectiveChannel = channel.trim().isNotEmpty
          ? channel.trim()
          : '${domain.domainCode}.${slug.replaceAll('-', '.')}';

      final schemaDoc = <String, Object?>{
        'event': cleanName,
        'domain': domain.domainCode,
        'version': '1.0.0',
        'channel': effectiveChannel,
        if (title.trim().isNotEmpty) 'title': title.trim(),
        if (description.trim().isNotEmpty) 'description': description.trim(),
        if (trigger.trim().isNotEmpty) 'trigger': trigger.trim(),
        'payload': <String, Object?>{
          'type': 'object',
          'required': <String>['eventId', 'occurredAt'],
          'properties': properties,
        },
      };

      events.add((
        slug: slug,
        eventName: cleanName,
        domainCode: domain.domainCode,
        channel: effectiveChannel,
        schemaDoc: schemaDoc,
      ));
    }

    for (final d in scopedDomains) {
      // 1. DomainEventSpec dans Couche Domain des modèles
      final contracts = d.contracts;
      if (contracts != null) {
        for (final entry in contracts.groups.expand((g) => g.children)) {
          if (serviceId != null &&
              !(contracts.details[entry.id]?.matchesService(serviceId) ??
                  true)) {
            continue;
          }
          final layer = contracts.domainLayers[entry.id];
          if (layer == null) continue;
          for (final ev in layer.domainEvents) {
            registerEvent(
              rawName: ev.name,
              domain: d,
              title: ev.effectiveTitle,
              description: ev.description,
              trigger: ev.trigger,
              payloadFields: ev.payloadFields,
            );
          }
        }
      }

      // 2. Événements émis par les Use Cases CQRS
      final useCases =
          d.useCaseOrchestration?.useCases ?? const <ApplicationUseCaseSpec>[];
      for (final uc in useCases) {
        if (!uc.matchesService(serviceId)) continue;
        for (final evName in uc.emittedEvents) {
          registerEvent(
            rawName: evName,
            domain: d,
            title: 'Émis par ${uc.code} · ${uc.name}',
            trigger: uc.name,
          );
        }
      }

      // 3. Événements publiés par les Bounded Contexts du domaine
      for (final bc in catalog.boundedContexts.where(
        (b) => b.domainId == d.id,
      )) {
        for (final pub in bc.publishedEvents) {
          registerEvent(
            rawName: pub.name,
            domain: d,
            channel: pub.channel,
            description: pub.description,
            payloadFields: pub.payloadSummary,
          );
        }
      }

      // 4. Messages AsyncAPI entrants & sortants
      final inboundDoc = d.inboundEndpoints;
      if (inboundDoc != null) {
        for (final ep in inboundDoc.endpoints) {
          if (!DomainInboundEndpoints.isAsyncEndpoint(ep)) continue;
          final details = inboundDoc.detailsFor(ep.id);
          if (!details.matchesService(serviceId)) continue;
          final msgName = details.messageName.trim().isNotEmpty
              ? details.messageName.trim()
              : DomainInboundEndpoints.openApiPathOf(ep);
          registerEvent(
            rawName: msgName,
            domain: d,
            title: details.title,
            description: details.description,
            channel: DomainInboundEndpoints.openApiPathOf(ep),
          );
        }
      }
      final outboundDoc = d.outboundMappings;
      if (outboundDoc != null) {
        for (final call in outboundDoc.calls) {
          if (!DomainOutboundMappings.isAsyncCall(call)) continue;
          final details = outboundDoc.detailsFor(call.id);
          if (!details.matchesService(serviceId)) continue;
          final msgName = details.messageName.trim().isNotEmpty
              ? details.messageName.trim()
              : DomainOutboundMappings.openApiPathOf(call);
          registerEvent(
            rawName: msgName,
            domain: d,
            title: details.title,
            description: details.description,
            channel: DomainOutboundMappings.openApiPathOf(call),
          );
        }
      }
    }

    return events;
  }

  static String _normalizeSchemaType(String raw) {
    final lower = raw.trim().toLowerCase().replaceAll(RegExp(r'[!?\[\]]'), '');
    return switch (lower) {
      'int' || 'integer' => 'integer',
      'float' || 'double' || 'decimal' || 'number' => 'number',
      'bool' || 'boolean' => 'boolean',
      'object' => 'object',
      'array' => 'array',
      _ => 'string',
    };
  }

  static String _buildConsolidatedAsyncApiYaml({
    required List<FunctionalDomain> scopedDomains,
    required DomainCatalog catalog,
    String? serviceId,
    required List<
      ({
        String slug,
        String eventName,
        String domainCode,
        String channel,
        Map<String, Object?> schemaDoc,
      })
    >
    collectedEvents,
  }) {
    final mergedServers = <String, Object?>{};
    final mergedChannels = <String, Object?>{};
    final mergedOperations = <String, Object?>{};
    final mergedMessages = <String, Object?>{};
    final mergedSchemas = <String, Object?>{};
    final mergedSecuritySchemes = <String, Object?>{};

    void mergeAsyncDoc(Map<String, Object?> single) {
      void copyMap(String key, Map<String, Object?> target) {
        final raw = single[key];
        if (raw is Map) {
          for (final e in raw.entries) {
            target['${e.key}'] = e.value;
          }
        }
      }

      copyMap('servers', mergedServers);
      copyMap('channels', mergedChannels);
      copyMap('operations', mergedOperations);
      final components = single['components'];
      if (components is Map) {
        for (final entry in <(String, Map<String, Object?>)>[
          ('messages', mergedMessages),
          ('schemas', mergedSchemas),
          ('securitySchemes', mergedSecuritySchemes),
        ]) {
          final raw = components[entry.$1];
          if (raw is Map) {
            for (final kv in raw.entries) {
              entry.$2['${kv.key}'] = kv.value;
            }
          }
        }
      }
    }

    for (final d in scopedDomains) {
      final resolvedVos = catalog
          .resolvedValueObjectsForDomain(d.id)
          .map((v) => v.spec)
          .toList(growable: false);
      final extTypes = _externalTypesFor(d, resolvedVos);
      final env = catalog.environments
          .where((e) => e.domainId == d.id)
          .firstOrNull;

      final inboundDoc = d.inboundEndpoints;
      if (inboundDoc != null) {
        for (final ep in inboundDoc.endpoints) {
          if (!DomainInboundEndpoints.isAsyncEndpoint(ep)) continue;
          final details = inboundDoc.detailsFor(ep.id);
          if (!details.matchesService(serviceId)) continue;
          mergeAsyncDoc(
            EndpointAsyncApiExporter.buildDocument(
              endpoint: ep,
              details: details,
              messageSections: _tryParseDsl(details.requestSource, extTypes),
              replySections: _tryParseDsl(details.responsesSource, extTypes),
              domain: d,
              environment: env,
              valueObjects: resolvedVos,
            ),
          );
        }
      }

      final outboundDoc = d.outboundMappings;
      if (outboundDoc != null) {
        for (final call in outboundDoc.calls) {
          if (!DomainOutboundMappings.isAsyncCall(call)) continue;
          final details = outboundDoc.detailsFor(call.id);
          if (!details.matchesService(serviceId)) continue;
          final epCompat = details.toEndpointDetails();
          mergeAsyncDoc(
            EndpointAsyncApiExporter.buildDocument(
              endpoint: call,
              details: epCompat,
              messageSections: _tryParseDsl(epCompat.requestSource, extTypes),
              replySections: _tryParseDsl(epCompat.responsesSource, extTypes),
              domain: d,
              environment: env,
              valueObjects: resolvedVos,
            ),
          );
        }
      }
    }

    // Complète les événements métier découverts qui n'avaient pas de canal AsyncAPI explicite.
    for (final ev in collectedEvents) {
      final channelKey = ev.slug.replaceAll('-', '_');
      final msgKey = ev.eventName.replaceAll(RegExp(r'[^A-Za-z0-9_]'), '_');
      if (mergedChannels.containsKey(channelKey) ||
          mergedMessages.containsKey(msgKey)) {
        continue;
      }
      mergedMessages[msgKey] = <String, Object?>{
        'name': ev.eventName,
        'contentType': 'application/json',
        'payload': ev.schemaDoc['payload'],
      };
      mergedChannels[channelKey] = <String, Object?>{
        'address': ev.channel,
        'messages': <String, Object?>{
          msgKey: <String, Object?>{'\$ref': '#/components/messages/$msgKey'},
        },
      };
      mergedOperations['publish_$channelKey'] = <String, Object?>{
        'action': 'send',
        'channel': <String, Object?>{'\$ref': '#/channels/$channelKey'},
        'messages': <Object?>[
          <String, Object?>{
            '\$ref': '#/channels/$channelKey/messages/$msgKey',
          },
        ],
      };
    }

    final primaryDomain = scopedDomains.first;
    if (mergedServers.isEmpty) {
      mergedServers['prod'] = <String, Object?>{
        'host': 'prod.${primaryDomain.domainCode}.local:9092',
        'protocol': 'kafka',
        'description': 'Event Broker',
      };
    }

    final title = scopedDomains.length == 1
        ? '${primaryDomain.name} AsyncAPI'
        : 'Workspace AsyncAPI';
    final doc = <String, Object?>{
      'asyncapi': '3.0.0',
      'info': <String, Object?>{'title': title, 'version': '1.0.0'},
      'defaultContentType': 'application/json',
      'servers': mergedServers,
      'channels': mergedChannels,
      'operations': mergedOperations,
      if (mergedMessages.isNotEmpty ||
          mergedSchemas.isNotEmpty ||
          mergedSecuritySchemes.isNotEmpty)
        'components': <String, Object?>{
          if (mergedMessages.isNotEmpty) 'messages': mergedMessages,
          if (mergedSchemas.isNotEmpty) 'schemas': mergedSchemas,
          if (mergedSecuritySchemes.isNotEmpty)
            'securitySchemes': mergedSecuritySchemes,
        },
    };
    return EndpointAsyncApiExporter.toYaml(doc);
  }

  static List<ArchitectureDecisionRecord> _relevantAdrs(
    AdrCatalog? adrCatalog,
    List<FunctionalDomain> scopedDomains,
  ) {
    if (adrCatalog == null) return const <ArchitectureDecisionRecord>[];
    final ids = <String>{for (final d in scopedDomains) d.id};
    return adrCatalog.records
        .where(
          (adr) =>
              adr.scope == AdrScope.workspace ||
              (adr.scope == AdrScope.domain &&
                  adr.domainId != null &&
                  ids.contains(adr.domainId)),
        )
        .toList(growable: false);
  }

  static ({String markdown, int total, int done}) _buildModelSpecMd({
    required FunctionalDomain domain,
    required JsonNode entry,
    required DomainContracts contracts,
    required DomainCatalog catalog,
    required SpecForgeProject? activeProject,
    Microservice? selectedService,
    String? serviceId,
    required DateTime generatedAt,
  }) {
    final stack = _resolveTechStack(domain, catalog, service: selectedService);
    final details = contracts.details[entry.id];
    final layer = contracts.domainLayers[entry.id];
    final rules =
        contracts.businessRules[entry.id] ?? const <BusinessRuleSpec>[];
    final resolvedVos = catalog
        .resolvedValueObjectsForDomain(domain.id)
        .where((vo) => vo.spec.matchesService(serviceId))
        .toList(growable: false);
    final version = details?.version ?? '0.0.1';
    final title = details?.title.trim().isNotEmpty == true
        ? details!.title.trim()
        : entry.name;
    final groupName = entry.parent?.name ?? 'models';

    final b = StringBuffer()
      ..writeln('# Domain Model — ${entry.name}${title != entry.name ? ' ($title)' : ''}')
      ..writeln()
      ..writeln('- **Domaine** : `${domain.name}` (`${domain.domainCode}`)')
      ..writeln('- **Catégorie** : `$groupName`')
      ..writeln('- **Version** : `v$version`')
      ..writeln('- **Généré** : `${generatedAt.toIso8601String()}`');

    if (activeProject != null) {
      b.writeln(
        '- **Projet / Feature** : ${activeProject.name} · `${activeProject.activeFeature.displayLabel}`',
      );
    }

    _appendTargetStructure(
      b,
      stack: stack,
      domainCode: domain.domainCode,
      section: BuildTechStackSection.domain,
    );

    b
      ..writeln()
      ..writeln('## Structure & Attributs');
    if (entry.children.isEmpty) {
      b.writeln('- Aucun attribut défini dans le DSL.');
    } else {
      for (final child in entry.children) {
        final typeLabel = child.type.trim().isEmpty ? 'any' : child.type.trim();
        final reqMark = child.properties['required'] == true ? ' (requis)' : '';
        b.writeln('- `${child.name}` : `$typeLabel`$reqMark');
      }
    }

    if (resolvedVos.isNotEmpty) {
      b
        ..writeln()
        ..writeln('## Value Objects du domaine (${resolvedVos.length})');
      for (final vo in resolvedVos) {
        final scope = vo.scope == ValueObjectScope.shared ? 'Shared' : 'Domain';
        b.writeln(
          '- `${vo.spec.technicalName}` ($scope, `v${vo.spec.version}`) — ${vo.spec.name}',
        );
      }
    }

    if (layer != null &&
        (layer.invariants.isNotEmpty ||
            layer.stateChanges.isNotEmpty ||
            layer.queries.isNotEmpty ||
            layer.domainEvents.isNotEmpty)) {
      b
        ..writeln()
        ..writeln('## Couche Domain (Hexagonale)');
      for (final inv in layer.invariants) {
        final expr = inv.expression.trim().isEmpty
            ? ''
            : ' (`${inv.expression.trim()}`)';
        b.writeln('- **Invariant** : ${inv.title}$expr');
      }
      for (final sc in layer.stateChanges) {
        b.writeln('- **Changement d’état** : ${sc.effectiveTitle} (`${sc.effectiveMethodSignature}`)');
      }
      for (final q in layer.queries) {
        b.writeln('- **Query** : ${q.effectiveTitle}');
      }
      for (final ev in layer.domainEvents) {
        b.writeln('- **Événement** : `${ev.name}`');
      }
    }

    b
      ..writeln()
      ..writeln('## Requirements & Scenarios')
      ..writeln()
      ..writeln('### Requirement: Model `${entry.name}` (`v$version`)')
      ..writeln(
        'The domain SHALL enforce structural invariants and business rules for `${entry.name}`.',
      );

    if (rules.isNotEmpty) {
      for (final rule in rules) {
        final whenText = rule.trigger.trim().isNotEmpty
            ? rule.trigger.trim()
            : (rule.condition.trim().isNotEmpty
                  ? rule.condition.trim()
                  : rule.title);
        final thenText = rule.effect.trim().isNotEmpty
            ? rule.effect.trim()
            : (rule.description.trim().isNotEmpty
                  ? rule.description.trim()
                  : rule.title);
        b
          ..writeln()
          ..writeln('#### Scenario: ${rule.code} — ${rule.title}')
          ..writeln('- **WHEN** $whenText')
          ..writeln('- **THEN** $thenText');
      }
    } else {
      b
        ..writeln()
        ..writeln('#### Scenario: Validating `${entry.name}`')
        ..writeln('- **WHEN** a `${entry.name}` payload is validated')
        ..writeln('- **THEN** schema constraints and invariants hold');
    }

    final states = details?.states ?? const <ContractStage, ContractStatus>{};
    final isCoded =
        states[ContractStage.code] == ContractStatus.done ||
        states[ContractStage.delivery] == ContractStatus.done;
    final isValidated =
        states[ContractStage.validation] == ContractStatus.done || isCoded;

    b
      ..writeln()
      ..writeln('## Tasks')
      ..writeln('- [${isValidated ? 'x' : ' '}] Valider le modèle `${entry.name}` et ses invariants')
      ..writeln('- [${isCoded ? 'x' : ' '}] Implémenter `${entry.name}` et ses tests unitaires');

    final doneCount = (isValidated ? 1 : 0) + (isCoded ? 1 : 0);
    return (markdown: '${b.toString().trimRight()}\n', total: 2, done: doneCount);
  }

  static String _buildDomainSpecMd({
    required FunctionalDomain domain,
    required DomainCatalog catalog,
    required SpecForgeProject? activeProject,
    Microservice? selectedService,
    String? serviceId,
    required DateTime generatedAt,
  }) {
    final stack = _resolveTechStack(domain, catalog, service: selectedService);
    final resolvedVos = catalog
        .resolvedValueObjectsForDomain(domain.id)
        .where((vo) => vo.spec.matchesService(serviceId))
        .toList(growable: false);
    final contracts = domain.contracts ?? DomainContracts.empty;
    final contractEntries = contracts.groups
        .expand((g) => g.children)
        .where(
          (e) =>
              serviceId == null ||
              (contracts.details[e.id]?.matchesService(serviceId) ?? true),
        )
        .toList(growable: false);
    final b = StringBuffer()
      ..writeln('# Domain Spec — ${domain.name} (`${domain.domainCode}`)')
      ..writeln()
      ..writeln('> Généré par **SuperSpecForge** · `${generatedAt.toIso8601String()}`')
      ..writeln()
      ..writeln('## Purpose')
      ..writeln()
      ..writeln(
        domain.description.trim().isNotEmpty
            ? domain.description.trim()
            : 'Spécification métier du domaine `${domain.domainCode}` (modèles, Value Objects, invariants et règles métier).',
      );

    if (activeProject != null) {
      b
        ..writeln()
        ..writeln('## Projet / Feature associée')
        ..writeln('- **Projet** : ${activeProject.name}')
        ..writeln(
          '- **Feature active** : `${activeProject.activeFeature.displayLabel}`',
        );
    }

    _appendTargetStructure(
      b,
      stack: stack,
      domainCode: domain.domainCode,
      section: BuildTechStackSection.domain,
    );

    b
      ..writeln()
      ..writeln('## Value Objects (${resolvedVos.length})');
    if (resolvedVos.isEmpty) {
      b.writeln('- Aucun Value Object défini.');
    } else {
      for (final vo in resolvedVos) {
        final scope = vo.scope == ValueObjectScope.shared ? 'Shared' : 'Domain';
        b.writeln(
          '- `${vo.spec.technicalName}` ($scope, `v${vo.spec.version}`) — ${vo.spec.name}',
        );
      }
    }

    b
      ..writeln()
      ..writeln('## Modèles & Contrats (${contractEntries.length})');
    if (contractEntries.isEmpty) {
      b.writeln('- Aucun modèle/contrat défini.');
    } else {
      for (final entry in contractEntries) {
        final details = contracts.details[entry.id];
        final layer = contracts.domainLayers[entry.id];
        final rules =
            contracts.businessRules[entry.id] ?? const <BusinessRuleSpec>[];
        final version = details?.version ?? '0.0.1';
        final title = details?.title.trim().isNotEmpty == true
            ? ' — ${details!.title.trim()}'
            : '';
        b
          ..writeln()
          ..writeln('### Requirement: Model `${entry.name}` (`v$version`$title)')
          ..writeln(
            'The domain SHALL enforce structural invariants and business rules for `${entry.name}`.',
          );
        if (layer != null && layer.invariants.isNotEmpty) {
          for (final inv in layer.invariants) {
            final expr = inv.expression.trim().isEmpty
                ? ''
                : ' (`${inv.expression.trim()}`)';
            b.writeln('- **Invariant** : ${inv.title}$expr');
          }
        }
        if (rules.isNotEmpty) {
          for (final rule in rules) {
            final whenText = rule.trigger.trim().isNotEmpty
                ? rule.trigger.trim()
                : (rule.condition.trim().isNotEmpty
                      ? rule.condition.trim()
                      : rule.title);
            final thenText = rule.effect.trim().isNotEmpty
                ? rule.effect.trim()
                : (rule.description.trim().isNotEmpty
                      ? rule.description.trim()
                      : rule.title);
            b
              ..writeln()
              ..writeln('#### Scenario: ${rule.code} — ${rule.title}')
              ..writeln('- **WHEN** $whenText')
              ..writeln('- **THEN** $thenText');
          }
        } else {
          b
            ..writeln()
            ..writeln('#### Scenario: Validating `${entry.name}`')
            ..writeln('- **WHEN** a `${entry.name}` payload is validated')
            ..writeln('- **THEN** schema constraints and invariants hold');
        }
      }
    }

    return '${b.toString().trimRight()}\n';
  }

  static ({String markdown, int total, int done}) _buildUseCaseSpecMd({
    required FunctionalDomain domain,
    required ApplicationUseCaseSpec useCase,
    required DomainCatalog catalog,
    Microservice? selectedService,
    required DateTime generatedAt,
  }) {
    final stack = _resolveTechStack(domain, catalog, service: selectedService);
    final title = useCase.title.trim().isNotEmpty
        ? useCase.title.trim()
        : useCase.name;
    final b = StringBuffer()
      ..writeln('# Use Case: ${useCase.code} — $title')
      ..writeln()
      ..writeln('- **Nom technique** : `${useCase.name}`')
      ..writeln('- **Type CQRS** : `${useCase.cqrsType.label}`')
      ..writeln('- **Domaine** : `${domain.name}` (`${domain.domainCode}`)')
      ..writeln('- **Version** : `v${useCase.version}`')
      ..writeln('- **Généré** : `${generatedAt.toIso8601String()}`')
      ..writeln()
      ..writeln('## Objectif métier')
      ..writeln()
      ..writeln(
        useCase.businessGoal.trim().isNotEmpty
            ? useCase.businessGoal.trim()
            : 'Exécuter le cas d’usage `${useCase.name}` dans `${domain.domainCode}`.',
      );

    _appendTargetStructure(
      b,
      stack: stack,
      domainCode: domain.domainCode,
      section: BuildTechStackSection.useCaseSaga,
    );

    if (useCase.triggerInputs.isNotEmpty) {
      b
        ..writeln()
        ..writeln('## Entrées (`Input`)');
      for (final f in useCase.triggerInputs) {
        b.writeln('- `${f.name}` : `${f.type}`');
      }
    }

    if (useCase.outputs.isNotEmpty) {
      b
        ..writeln()
        ..writeln('## Sorties (`Output`)');
      for (final f in useCase.outputs) {
        b.writeln('- `${f.name}` : `${f.type}`');
      }
    }

    if (useCase.outboundPorts.isNotEmpty || useCase.emittedEvents.isNotEmpty) {
      b
        ..writeln()
        ..writeln('## Ports & Événements');
      for (final port in useCase.outboundPorts) {
        b.writeln('- **Port sortant** : `$port`');
      }
      for (final evt in useCase.emittedEvents) {
        b.writeln('- **Événement émis** : `$evt`');
      }
    }

    if (useCase.businessRules.isNotEmpty) {
      b
        ..writeln()
        ..writeln('## Règles métier');
      for (final rule in useCase.businessRules) {
        b.writeln('- $rule');
      }
    }

    b
      ..writeln()
      ..writeln('## Requirements & Scenarios')
      ..writeln()
      ..writeln('### Requirement: ${useCase.code} — ${useCase.name}')
      ..writeln('The system SHALL execute `${useCase.name}` according to its domain contract.');

    if (useCase.scenarios.isNotEmpty) {
      for (final sc in useCase.scenarios) {
        final whenClause = sc.when.isNotEmpty
            ? sc.when.join(' AND ')
            : 'valid `${useCase.name}` input is submitted';
        final thenClause = sc.then.isNotEmpty
            ? sc.then.join(' AND ')
            : 'expected domain outcome is produced';
        b
          ..writeln()
          ..writeln('#### Scenario: ${sc.name}')
          ..writeln('- **WHEN** $whenClause')
          ..writeln('- **THEN** $thenClause');
        if (sc.given.isNotEmpty) {
          b.writeln('  *(Given: ${sc.given.join('; ')})*');
        }
      }
    } else {
      b
        ..writeln()
        ..writeln('#### Scenario: Nominal execution of ${useCase.name}')
        ..writeln('- **WHEN** valid `${useCase.name}` input is submitted')
        ..writeln('- **THEN** expected output and domain events are emitted');
    }

    final isCoded =
        useCase.states[ContractStage.code] == ContractStatus.done ||
        useCase.states[ContractStage.delivery] == ContractStatus.done;
    final isValidated =
        useCase.states[ContractStage.validation] == ContractStatus.done ||
        isCoded;

    b
      ..writeln()
      ..writeln('## Tasks')
      ..writeln('- [${isValidated ? 'x' : ' '}] Valider le contrat d’entrée/sortie et les scénarios')
      ..writeln('- [${isCoded ? 'x' : ' '}] Implémenter `${useCase.name}` et ses tests unitaires');

    final doneCount = (isValidated ? 1 : 0) + (isCoded ? 1 : 0);
    return (markdown: '${b.toString().trimRight()}\n', total: 2, done: doneCount);
  }

  static String _buildEmptyUseCaseTemplateMd(
    FunctionalDomain domain,
    SpecForgeProject? activeProject, {
    required DomainCatalog catalog,
    Microservice? selectedService,
  }) {
    final stack = _resolveTechStack(domain, catalog, service: selectedService);
    final projectNote = activeProject == null
        ? ''
        : ' (projet `${activeProject.name}` · `${activeProject.activeFeature.displayLabel}`)';
    final b = StringBuffer()
      ..writeln('# Use Cases Overview — ${domain.name}')
      ..writeln()
      ..writeln(
        'Aucun Use Case CQRS n’est encore modélisé pour `${domain.domainCode}`$projectNote.',
      );
    _appendTargetStructure(
      b,
      stack: stack,
      domainCode: domain.domainCode,
      section: BuildTechStackSection.useCaseSaga,
    );
    b
      ..writeln()
      ..writeln('## Prochaines étapes')
      ..writeln('- [ ] Définir les Use Cases dans *Design › Cas d’usage & orchestration*')
      ..writeln('- [ ] Ou lancer le prompt **Codebase** pour synchroniser depuis le dépôt source');
    return '${b.toString().trimRight()}\n';
  }

  static String _buildArchitectureContextMd({
    required List<FunctionalDomain> scopedDomains,
    required DomainCatalog catalog,
    required SpecForgeProject? activeProject,
    required DateTime generatedAt,
  }) {
    final domainIds = <String>{for (final d in scopedDomains) d.id};
    final bcs = catalog.boundedContexts
        .where((bc) => domainIds.contains(bc.domainId))
        .toList(growable: false);
    final bcIds = <String>{for (final bc in bcs) bc.id};
    final relations = catalog.contextMapRelations
        .where(
          (r) =>
              bcIds.contains(r.upstreamContextId) ||
              bcIds.contains(r.downstreamContextId),
        )
        .toList(growable: false);

    final b = StringBuffer()
      ..writeln('# Architecture — System Context & Context Map (C4 Level 1)')
      ..writeln()
      ..writeln('> Généré par **SuperSpecForge** · `${generatedAt.toIso8601String()}`')
      ..writeln();

    if (activeProject != null) {
      b
        ..writeln('## Projet actif')
        ..writeln('- **${activeProject.name}** : ${activeProject.initialIdea.trim().isNotEmpty ? activeProject.initialIdea.trim() : activeProject.activeFeature.displayLabel}')
        ..writeln();
    }

    b.writeln('## Domaines & Bounded Contexts');
    for (final d in scopedDomains) {
      b.writeln(
        '- **`${d.domainCode}`** (${d.name}) : ${d.description.trim().isNotEmpty ? d.description.trim() : 'Domaine applicatif'}',
      );
    }
    if (bcs.isNotEmpty) {
      b
        ..writeln()
        ..writeln('### Bounded Contexts cartographiés');
      for (final bc in bcs) {
        final owner = bc.ownerTeam.trim().isNotEmpty ? ' · Team: ${bc.ownerTeam}' : '';
        b.writeln('- `${bc.code}` **${bc.name}** (${bc.strategicType.label}$owner)');
      }
    }

    if (relations.isNotEmpty) {
      b
        ..writeln()
        ..writeln('### Relations Context Map DDD');
      for (final rel in relations) {
        b.writeln(
          '- `${rel.upstreamContextId}` → `${rel.downstreamContextId}` (${rel.relationType.label}${rel.protocol.trim().isNotEmpty ? ', ${rel.protocol}' : ''})',
        );
      }
    }

    final c4 = catalog.c4Architecture;
    if (c4.actors.isNotEmpty) {
      b
        ..writeln()
        ..writeln('## Acteurs C4');
      for (final actor in c4.actors) {
        b.writeln('- **${actor.name}** : ${actor.description}');
      }
    }

    return '${b.toString().trimRight()}\n';
  }

  static String _buildArchitectureContainersMd({
    required List<FunctionalDomain> scopedDomains,
    required DomainCatalog catalog,
    Microservice? selectedService,
    required DateTime generatedAt,
  }) {
    final domainIds = <String>{for (final d in scopedDomains) d.id};
    final services = selectedService != null
        ? <Microservice>[selectedService]
        : catalog.microservices
              .where((m) => domainIds.contains(m.domainId))
              .toList(growable: false);
    final c4Containers = catalog.c4Architecture.containers;

    final b = StringBuffer()
      ..writeln('# Architecture — Containers & Applicatifs (C4 Level 2)')
      ..writeln()
      ..writeln('> Généré par **SuperSpecForge** · `${generatedAt.toIso8601String()}`')
      ..writeln()
      ..writeln('## Applicatifs & Services du périmètre (${services.length})');

    if (services.isEmpty) {
      b.writeln('- Aucun applicatif rattaché pour le moment.');
    } else {
      for (final svc in services) {
        final desc = svc.description.trim().isNotEmpty
            ? ' — ${svc.description.trim()}'
            : '';
        b.writeln('- `${svc.serviceCode}` **${svc.name}** (${svc.kind.label})$desc');
      }
    }

    b
      ..writeln()
      ..writeln('## Stacks techniques par domaine');
    for (final d in scopedDomains) {
      final stack = _resolveTechStack(d, catalog, service: selectedService);
      b.writeln(
        '- `${d.domainCode}` : ${stack != null ? '**${stack.name}** (${stack.stackType.label})' : 'Architecture Hexagonale standard'}',
      );
    }

    if (c4Containers.isNotEmpty) {
      b
        ..writeln()
        ..writeln('## Conteneurs C4 (${c4Containers.length})');
      for (final c in c4Containers) {
        b.writeln('- **${c.name}** (${c.kind.label}, `${c.technology}`) — ${c.description}');
      }
    }

    return '${b.toString().trimRight()}\n';
  }

  static String _buildArchitectureComponentsMd({
    required List<FunctionalDomain> scopedDomains,
    String? serviceId,
    required DateTime generatedAt,
  }) {
    final b = StringBuffer()
      ..writeln('# Architecture — Components, Ports & Adapters (C4 Level 3)')
      ..writeln()
      ..writeln('> Généré par **SuperSpecForge** · `${generatedAt.toIso8601String()}`');

    for (final d in scopedDomains) {
      final contracts = d.contracts ?? DomainContracts.empty;
      final contractEntries = contracts.groups
          .expand((g) => g.children)
          .where(
            (e) =>
                serviceId == null ||
                (contracts.details[e.id]?.matchesService(serviceId) ?? true),
          )
          .toList(growable: false);
      final useCases =
          (d.useCaseOrchestration?.useCases ??
                  const <ApplicationUseCaseSpec>[])
              .where((u) => u.matchesService(serviceId))
              .toList(growable: false);
      final sagas =
          (d.useCaseOrchestration?.sagas ?? const <OrchestrationSagaSpec>[])
              .where((s) => s.matchesService(serviceId))
              .toList(growable: false);
      final inboundDoc = d.inboundEndpoints;
      final inbound = inboundDoc == null
          ? const <JsonNode>[]
          : inboundDoc.endpoints
                .where(
                  (e) =>
                      serviceId == null ||
                      inboundDoc.detailsFor(e.id).matchesService(serviceId),
                )
                .toList(growable: false);
      final outboundDoc = d.outboundMappings;
      final outbound = outboundDoc == null
          ? const <JsonNode>[]
          : outboundDoc.calls
                .where(
                  (c) =>
                      serviceId == null ||
                      outboundDoc.detailsFor(c.id).matchesService(serviceId),
                )
                .toList(growable: false);

      b
        ..writeln()
        ..writeln('## Domaine `${d.name}` (`${d.domainCode}`)')
        ..writeln()
        ..writeln('### Couche Application (Driving / Orchestration)')
        ..writeln('- **Use Cases CQRS** : ${useCases.isEmpty ? 'Aucun' : useCases.map((u) => '`${u.code} ${u.name}`').join(', ')}')
        ..writeln('- **Sagas** : ${sagas.isEmpty ? 'Aucune' : sagas.map((s) => '`${s.code} ${s.name}`').join(', ')}')
        ..writeln()
        ..writeln('### Couche Domain (Agrégats, Modèles & Ports)')
        ..writeln('- **Modèles** : ${contractEntries.isEmpty ? 'Aucun' : contractEntries.map((c) => '`${c.name}`').join(', ')}')
        ..writeln()
        ..writeln('### Adaptateurs Inbound (${inbound.length})');
      if (inbound.isEmpty) {
        b.writeln('- Aucun point d’entrée entrant.');
      } else {
        for (final ep in inbound) {
          b.writeln(
            '- `${DomainInboundEndpoints.methodOf(ep)} ${DomainInboundEndpoints.openApiPathOf(ep)}`',
          );
        }
      }
      b
        ..writeln()
        ..writeln('### Adaptateurs Outbound / ACL (${outbound.length})');
      if (outbound.isEmpty) {
        b.writeln('- Aucun appel sortant.');
      } else {
        for (final call in outbound) {
          b.writeln(
            '- `${DomainOutboundMappings.methodOf(call)} ${DomainOutboundMappings.openApiPathOf(call)}`',
          );
        }
      }
    }

    return '${b.toString().trimRight()}\n';
  }

  static String _buildAdrIndexMd(List<ArchitectureDecisionRecord> adrs) {
    final b = StringBuffer()
      ..writeln('# Architecture Decision Records (MADR)')
      ..writeln();
    if (adrs.isEmpty) {
      b.writeln('Aucun ADR applicable enregistré pour le moment.');
    } else {
      b.writeln('| Code | Titre | Statut | Portée |');
      b.writeln('| :--- | :--- | :--- | :--- |');
      for (final adr in adrs) {
        final fileName = AdrMarkdownExporter.fileNameFor(adr);
        b.writeln(
          '| [${adr.code}](./$fileName) | ${adr.title} | ${adr.status.label} | ${adr.scope.label} |',
        );
      }
    }
    return '${b.toString().trimRight()}\n';
  }

  static ({String markdown, int total, int done}) _buildInfrastructureInboundMd({
    required List<FunctionalDomain> scopedDomains,
    required DomainCatalog catalog,
    Microservice? selectedService,
    String? serviceId,
    required DateTime generatedAt,
  }) {
    final b = StringBuffer()
      ..writeln('# Infrastructure — Adaptateurs Entrants (Inbound REST & AsyncAPI)')
      ..writeln()
      ..writeln('> Généré par **SuperSpecForge** · `${generatedAt.toIso8601String()}`')
      ..writeln();

    var count = 0;
    var tasksTotal = 0;
    var tasksDone = 0;

    for (final d in scopedDomains) {
      final stack = _resolveTechStack(d, catalog, service: selectedService);
      final inboundDoc = d.inboundEndpoints;
      final endpoints = inboundDoc == null
          ? const <JsonNode>[]
          : inboundDoc.endpoints
                .where(
                  (ep) =>
                      serviceId == null ||
                      inboundDoc.detailsFor(ep.id).matchesService(serviceId),
                )
                .toList(growable: false);
      if (endpoints.isEmpty && stack == null) continue;

      b.writeln('## Domaine `${d.name}` (`${d.domainCode}`)');
      _appendTargetStructure(
        b,
        stack: stack,
        domainCode: d.domainCode,
        section: BuildTechStackSection.inbound,
        headingLevel: '###',
      );
      for (final ep in endpoints) {
        count++;
        final details = inboundDoc!.detailsFor(ep.id);
        final method = DomainInboundEndpoints.methodOf(ep);
        final path = DomainInboundEndpoints.openApiPathOf(ep);
        final isAsync = DomainInboundEndpoints.isAsyncEndpoint(ep);
        final title = details.title.trim().isNotEmpty
            ? ' — ${details.title.trim()}'
            : '';
        final security = details.security.trim().isNotEmpty
            ? details.security.trim()
            : 'default';

        b
          ..writeln()
          ..writeln('### Requirement: Inbound `$method $path`$title')
          ..writeln(
            isAsync
                ? 'The infrastructure layer SHALL consume async channel `$method $path` via `${details.asyncProtocol.isEmpty ? 'broker' : details.asyncProtocol}` (`v${details.version}`).'
                : 'The infrastructure layer SHALL expose HTTP endpoint `$method $path` (`v${details.version}`, security: `$security`).',
          );
        if (details.operationId.trim().isNotEmpty) {
          b.writeln('- **operationId** : `${details.operationId.trim()}`');
        }
        if (details.description.trim().isNotEmpty) {
          b.writeln('- **Description** : ${details.description.trim()}');
        }
        b
          ..writeln()
          ..writeln('#### Scenario: Request validation & adapter routing on `$method $path`')
          ..writeln('- **WHEN** a request or message arrives on `$method $path`')
          ..writeln('- **THEN** input DTO validation, security (`$security`) and Use Case delegation are enforced');

        final isCoded =
            details.states[ContractStage.code] == ContractStatus.done ||
            details.states[ContractStage.delivery] == ContractStatus.done;
        tasksTotal++;
        if (isCoded) tasksDone++;
        b
          ..writeln()
          ..writeln(
            '- [${isCoded ? 'x' : ' '}] Implémenter et tester l’adaptateur entrant `$method $path`',
          );
      }
      b.writeln();
    }

    if (count == 0) {
      b
        ..writeln('## Requirements & Scenarios')
        ..writeln()
        ..writeln('### Requirement: Inbound Adapters Baseline')
        ..writeln('No inbound REST or AsyncAPI endpoint is defined yet for the selected scope.')
        ..writeln()
        ..writeln('#### Scenario: Defining inbound adapters')
        ..writeln('- **WHEN** REST routes or AsyncAPI subscribers are added in *Design › Points d’entrée entrants*')
        ..writeln('- **THEN** their contracts and security guardrails are reflected here');
    }

    return (
      markdown: '${b.toString().trimRight()}\n',
      total: tasksTotal,
      done: tasksDone,
    );
  }

  static ({String markdown, int total, int done})
  _buildInfrastructureOutboundMd({
    required List<FunctionalDomain> scopedDomains,
    required DomainCatalog catalog,
    Microservice? selectedService,
    String? serviceId,
    required DateTime generatedAt,
  }) {
    final b = StringBuffer()
      ..writeln('# Infrastructure — Adaptateurs Sortants, ACL & Résilience')
      ..writeln()
      ..writeln('> Généré par **SuperSpecForge** · `${generatedAt.toIso8601String()}`')
      ..writeln();

    var count = 0;
    var tasksTotal = 0;
    var tasksDone = 0;

    for (final d in scopedDomains) {
      final stack = _resolveTechStack(d, catalog, service: selectedService);
      final outboundDoc = d.outboundMappings;
      final calls = outboundDoc == null
          ? const <JsonNode>[]
          : outboundDoc.calls
                .where(
                  (c) =>
                      serviceId == null ||
                      outboundDoc.detailsFor(c.id).matchesService(serviceId),
                )
                .toList(growable: false);
      if (calls.isEmpty && stack == null) continue;

      b.writeln('## Domaine `${d.name}` (`${d.domainCode}`)');
      _appendTargetStructure(
        b,
        stack: stack,
        domainCode: d.domainCode,
        section: BuildTechStackSection.outbound,
        headingLevel: '###',
      );
      for (final call in calls) {
        count++;
        final details = outboundDoc!.detailsFor(call.id);
        final method = DomainOutboundMappings.methodOf(call);
        final path = DomainOutboundMappings.openApiPathOf(call);
        final targetSvc = details.targetServiceId == null
            ? null
            : catalog.microservices
                  .where((m) => m.id == details.targetServiceId)
                  .firstOrNull;
        final res = details.resilience;
        final portLabel = details.outboundPortName.trim().isNotEmpty
            ? details.outboundPortName.trim()
            : 'OutboundPort';

        b
          ..writeln()
          ..writeln('### Requirement: Outbound `$method $path` (`$portLabel`)')
          ..writeln(
            'The infrastructure adapter implementing `$portLabel` SHALL invoke `$method $path` via Anti-Corruption Layer (`v${details.version}`).',
          );
        if (targetSvc != null) {
          b.writeln(
            '- **Système cible** : `${targetSvc.serviceCode}` (${targetSvc.name})',
          );
        }
        b
          ..writeln(
            '- **Mappings ACL** : ${details.requestMappings.length} champ(s) requête, ${details.responseMappings.length} champ(s) réponse, ${details.errorMappings.length} mapping(s) d’erreur',
          )
          ..writeln(
            '- **Résilience** : auth `${res.authScheme}`, timeout `${res.timeoutMs} ms`, retries `${res.maxRetries}` (`${res.backoffStrategy}`), circuit-breaker `${res.circuitBreakerEnabled ? 'on (${res.failureThreshold})' : 'off'}`',
          );
        if (res.idempotencyKeySource.trim().isNotEmpty) {
          b.writeln(
            '- **Idempotence** : `${res.idempotencyKeySource.trim()}`',
          );
        }
        b
          ..writeln()
          ..writeln('#### Scenario: ACL translation & fault tolerance on `$method $path`')
          ..writeln('- **WHEN** the domain invokes `$portLabel`')
          ..writeln('- **THEN** domain DTOs are translated via ACL and protected by timeout/retry/circuit-breaker');

        final isCoded =
            details.states[ContractStage.code] == ContractStatus.done ||
            details.states[ContractStage.delivery] == ContractStatus.done;
        tasksTotal++;
        if (isCoded) tasksDone++;
        b
          ..writeln()
          ..writeln(
            '- [${isCoded ? 'x' : ' '}] Implémenter l’adaptateur ACL `$portLabel` (`$method $path`) + TU',
          );
      }
      b.writeln();
    }

    if (count == 0) {
      b
        ..writeln('## Requirements & Scenarios')
        ..writeln()
        ..writeln('### Requirement: Outbound Adapters Baseline')
        ..writeln('No outbound API call or AsyncAPI publication is defined yet for the selected scope.')
        ..writeln()
        ..writeln('#### Scenario: Defining outbound ACL adapters')
        ..writeln('- **WHEN** external calls or event publications are added in *Design › Mapping sortant*')
        ..writeln('- **THEN** ACL rules and resilience policies are generated here');
    }

    return (
      markdown: '${b.toString().trimRight()}\n',
      total: tasksTotal,
      done: tasksDone,
    );
  }

  static ({String markdown, int total, int done})
  _buildInfrastructurePersistenceMd({
    required List<FunctionalDomain> scopedDomains,
    required DomainCatalog catalog,
    Microservice? selectedService,
    String? serviceId,
    required DateTime generatedAt,
  }) {
    final b = StringBuffer()
      ..writeln('# Infrastructure — Persistance, Repositories & Stockage')
      ..writeln()
      ..writeln('> Généré par **SuperSpecForge** · `${generatedAt.toIso8601String()}`')
      ..writeln();

    var policyCount = 0;
    var tasksTotal = 0;
    var tasksDone = 0;

    for (final d in scopedDomains) {
      final stack = _resolveTechStack(d, catalog, service: selectedService);
      final contracts = d.contracts ?? DomainContracts.empty;
      final entries = contracts.groups
          .expand((g) => g.children)
          .where(
            (e) =>
                serviceId == null ||
                (contracts.details[e.id]?.matchesService(serviceId) ?? true),
          )
          .toList(growable: false);

      b.writeln('## Domaine `${d.name}` (`${d.domainCode}`)');
      _appendTargetStructure(
        b,
        stack: stack,
        domainCode: d.domainCode,
        section: BuildTechStackSection.persistence,
        headingLevel: '###',
      );

      for (final entry in entries) {
        final layer = contracts.domainLayers[entry.id];
        final policy = layer?.persistencePolicy;
        final details = contracts.details[entry.id];
        if (policy == null || !policy.isConfigured) continue;
        policyCount++;
        final repoName = policy.repositoryPortName.trim().isNotEmpty
            ? policy.repositoryPortName.trim()
            : '${entry.name}Repository';

        b
          ..writeln()
          ..writeln('### Requirement: Persistence `$repoName` (`${entry.name}`)')
          ..writeln(
            'The persistence adapter implementing `$repoName` SHALL preserve transactional boundaries (`${policy.concurrencyStrategy.name}`, `${policy.deletionStrategy.name}`).',
          );
        if (policy.aggregateBoundary.trim().isNotEmpty) {
          b.writeln(
            '- **Frontière transactionnelle** : ${policy.aggregateBoundary.trim()}',
          );
        }
        for (final r in policy.rules) {
          b.writeln('- **Règle de persistance** : $r');
        }
        for (final method in policy.portMethods) {
          b.writeln(
            '- **Méthode port** : `${method.effectiveMethodSignature}` — ${method.effectiveTitle}',
          );
        }
        b
          ..writeln()
          ..writeln('#### Scenario: Atomic persistence of `${entry.name}`')
          ..writeln('- **WHEN** `$repoName` persists or loads `${entry.name}`')
          ..writeln('- **THEN** concurrency (`${policy.concurrencyStrategy.name}`) and deletion (`${policy.deletionStrategy.name}`) strategies are respected');

        final states = details?.states ?? const <ContractStage, ContractStatus>{};
        final isCoded =
            states[ContractStage.code] == ContractStatus.done ||
            states[ContractStage.delivery] == ContractStatus.done;
        tasksTotal++;
        if (isCoded) tasksDone++;
        b
          ..writeln()
          ..writeln(
            '- [${isCoded ? 'x' : ' '}] Implémenter `$repoName` et les tests de persistance',
          );
      }
      b.writeln();
    }

    if (policyCount == 0) {
      b
        ..writeln('## Requirements & Scenarios')
        ..writeln()
        ..writeln('### Requirement: Persistence Adapters Baseline')
        ..writeln('Configure repository ports and persistence policies per aggregate in *Design › Modèles & Contrats › Couche Domain › Persistence policy*.')
        ..writeln()
        ..writeln('#### Scenario: Defining repository persistence contracts')
        ..writeln('- **WHEN** a model defines its `persistencePolicy` (`repositoryPortName`, concurrency, deletion, port methods)')
        ..writeln('- **THEN** repository adapter specifications and tasks appear here');
    }

    return (
      markdown: '${b.toString().trimRight()}\n',
      total: tasksTotal,
      done: tasksDone,
    );
  }

  static String _buildInfrastructureEnvironmentsMd({
    required List<FunctionalDomain> scopedDomains,
    required DomainCatalog catalog,
    Microservice? selectedService,
    required DateTime generatedAt,
  }) {
    final domainIds = <String>{for (final d in scopedDomains) d.id};
    final envs = catalog.environments
        .where((e) => domainIds.contains(e.domainId))
        .toList(growable: false);
    final configs = catalog.configurationEntries
        .where(
          (c) =>
              domainIds.contains(c.domainId) &&
              (selectedService == null ||
                  c.microserviceId == null ||
                  c.microserviceId == selectedService.id),
        )
        .toList(growable: false);
    final infraContainers = catalog.c4Architecture.containers
        .where((c) => c.kind.isDataStore || c.kind.isMessaging || c.kind.isExternal)
        .toList(growable: false);

    final b = StringBuffer()
      ..writeln('# Infrastructure — Environnements, Configurations & Conteneurs')
      ..writeln()
      ..writeln('> Généré par **SuperSpecForge** · `${generatedAt.toIso8601String()}`')
      ..writeln('> Note sécurité : aucune valeur secrète chiffrée ou en clair n’est jamais exportée.')
      ..writeln()
      ..writeln('## Environnements logiques (${envs.length})');

    if (envs.isEmpty) {
      b.writeln('- Aucun environnement logique configuré.');
    } else {
      for (final env in envs) {
        final desc = env.description.trim().isNotEmpty
            ? ' — ${env.description.trim()}'
            : '';
        b.writeln(
          '- `${env.environmentCode}` **${env.name}** (${env.status.name})$desc',
        );
      }
    }

    b
      ..writeln()
      ..writeln('## Variables & Clés de configuration (${configs.length})');
    if (configs.isEmpty) {
      b.writeln('- Aucune clé de configuration déclarée.');
    } else {
      for (final cfg in configs) {
        final env = envs.where((e) => e.id == cfg.environmentId).firstOrNull;
        final envCode = env?.environmentCode ?? cfg.environmentId;
        final valueSummary = cfg.entryType == ConfigurationEntryType.secret
            ? '`[SECRET]`'
            : '`${cfg.plainValue ?? ''}`';
        b.writeln(
          '- `$envCode` · `${cfg.configKey}` = $valueSummary${cfg.description.trim().isNotEmpty ? ' — ${cfg.description.trim()}' : ''}',
        );
      }
    }

    b
      ..writeln()
      ..writeln('## Conteneurs d’infrastructure C4 (${infraContainers.length})');
    if (infraContainers.isEmpty) {
      b.writeln('- Aucun conteneur DataStore / MessageBroker / Externe C4 déclaré.');
    } else {
      for (final c in infraContainers) {
        b.writeln(
          '- **${c.name}** (${c.kind.label}, `${c.technology}`) — ${c.description}',
        );
      }
    }

    for (final d in scopedDomains) {
      final stack = _resolveTechStack(d, catalog, service: selectedService);
      _appendTargetStructure(
        b,
        stack: stack,
        domainCode: d.domainCode,
        section: BuildTechStackSection.boilerplate,
      );
    }

    return '${b.toString().trimRight()}\n';
  }

  static void _appendTargetStructure(
    StringBuffer b, {
    required BuildTechStackProfile? stack,
    required String domainCode,
    required BuildTechStackSection section,
    String headingLevel = '##',
  }) {
    if (stack == null) return;
    final impl = stack
        .resolveFolderStructureFor(
          domainCode,
          section: section,
          subRole: BuildTechStackSubRole.implementation,
        )
        .trim();
    final unitTest = stack
        .resolveFolderStructureFor(
          domainCode,
          section: section,
          subRole: BuildTechStackSubRole.unitTest,
        )
        .trim();
    if (impl.isEmpty && unitTest.isEmpty) return;

    if (impl.isNotEmpty) {
      b
        ..writeln()
        ..writeln('$headingLevel Structure cible (${stack.name})')
        ..writeln('```text')
        ..writeln(impl)
        ..writeln('```');
    }
    if (unitTest.isNotEmpty && unitTest != impl) {
      b
        ..writeln()
        ..writeln(
          '$headingLevel Structure cible — Tests unitaires (${stack.name})',
        )
        ..writeln('```text')
        ..writeln(unitTest)
        ..writeln('```');
    }
  }

  static BuildTechStackProfile? _resolveTechStack(
    FunctionalDomain domain,
    DomainCatalog catalog, {
    Microservice? service,
  }) {
    final serviceStackId = service?.techStackId?.trim();
    if (serviceStackId != null && serviceStackId.isNotEmpty) {
      final match = catalog.techStacks
          .where((s) => s.id == serviceStackId)
          .firstOrNull;
      if (match != null) return match;
    }
    final stackId = domain.techStackId?.trim();
    if (stackId != null && stackId.isNotEmpty) {
      final match = catalog.techStacks.where((s) => s.id == stackId).firstOrNull;
      if (match != null) return match;
    }
    return catalog.techStacks.firstOrNull;
  }
}
