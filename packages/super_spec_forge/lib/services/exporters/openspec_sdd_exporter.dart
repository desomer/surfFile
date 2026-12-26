/// Générateur et exportateur de spécifications au format **OpenSpec (`specs/`)**
/// ([OpenSpecSddExporter], [OpenSpecSddBundle], [OpenSpecFileEntry],
/// [OpenSpecFolderExportResult]).
///
/// Produit une arborescence `specs/` structurée pour le codebase :
/// - `specs/domains/<model-slug>/spec.md` (modèles, Value Objects, invariants, règles & scénarios)
/// - `specs/domains/<model-slug>/schemas.yaml` (JSON Schema Draft 2020-12 de chaque modèle)
/// - `specs/use-cases/<use-case-slug>/spec.md` (cas d'usage CQRS, ports, scénarios & tâches)
/// - `specs/contracts/rest/openapi-<domain>.yaml` (contrats OpenAPI 3.0.3 consolidés par domaine)
/// - `specs/contracts/events/<event-slug>.yaml` (schémas d'événements AsyncAPI)
/// - `specs/contracts/asyncapi/asyncapi.yaml` (contrat AsyncAPI 3.0.0 consolidé)
/// - `specs/infrastructure/{inbound, outbound, persistence, environments}/spec.md`
/// - `specs/architecture/{context.md, containers.md, components.md, adr/}`
library;

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:super_schema_dsl/super_schema_dsl.dart';

import '../../models/architecture_decision_record.dart';
import '../../models/build_design_item.dart';
import '../../models/build_tech_stack_profile.dart';
import '../../models/business_object_spec.dart';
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
import 'endpoint_graphql_exporter.dart';
import 'endpoint_openapi_exporter.dart';
import 'prompt_generator/model_prompt_context.dart';
import 'prompt_generator/prompt_json_schema_builder.dart';

/// Nature fonctionnelle d'un fichier généré dans une arborescence `specs/`.
enum OpenSpecFileKind {
  /// Spécification de domaine `specs/domains/<model>/spec.md`.
  domainSpec('Domaine', 'domain'),

  /// JSON Schema YAML d'un modèle `specs/domains/<model>/schemas.yaml`.
  domainSchemas('JSON Schema', 'schemas'),

  /// Spécification de cas d'usage `specs/use-cases/<use-case>/spec.md`.
  useCaseSpec('Use Case', 'use-case'),

  /// Contrat OpenAPI REST `specs/contracts/rest/openapi-<domain>.yaml`.
  contractRest('OpenAPI REST', 'openapi'),

  /// Contrat GraphQL SDL `specs/contracts/graphql/schema-<domain>.graphql`.
  contractGraphQl('GraphQL SDL', 'graphql'),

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
          files.add(
            OpenSpecFileEntry(
              id: uniqueId('domain_schemas_$modelSlug'),
              relativePath: 'specs/domains/$modelSlug/schemas.yaml',
              title: '$modelSlug/schemas.yaml',
              kind: OpenSpecFileKind.domainSchemas,
              folderGroup: 'domains',
              content: _buildModelSchemasYaml(
                domain: d,
                entry: entry,
                contracts: contracts,
                catalog: effectiveCatalog,
                activeProject: activeProject,
              ),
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

      // 3a bis. specs/contracts/graphql/schema-<domain-slug>.graphql
      final graphQlSdl = _buildDomainGraphQlSdl(
        domain: d,
        catalog: catalog,
        serviceId: serviceId,
      );
      if (graphQlSdl != null) {
        result.add(
          OpenSpecFileEntry(
            id: uniqueId('contract_graphql_$slug'),
            relativePath: 'specs/contracts/graphql/schema-$slug.graphql',
            title: 'schema-$slug.graphql',
            kind: OpenSpecFileKind.contractGraphQl,
            folderGroup: 'contracts/graphql',
            content: graphQlSdl,
          ),
        );
      }
    }

    // 3b. specs/contracts/events/<event-slug>.yaml (couche AsyncAPI uniquement)
    final collectedEvents = _collectAsyncApiEvents(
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

  static String? _buildDomainGraphQlSdl({
    required FunctionalDomain domain,
    required DomainCatalog catalog,
    String? serviceId,
  }) {
    final inboundDoc = domain.inboundEndpoints;
    if (inboundDoc == null) return null;
    final gqlEndpoints = inboundDoc.endpoints
        .where(
          (ep) =>
              DomainInboundEndpoints.isGraphQlEndpoint(ep) &&
              (serviceId == null ||
                  inboundDoc.detailsFor(ep.id).matchesService(serviceId)),
        )
        .toList(growable: false);
    if (gqlEndpoints.isEmpty) return null;

    final resolvedVos = catalog
        .resolvedValueObjectsForDomain(domain.id)
        .map((v) => v.spec)
        .toList(growable: false);
    final extTypes = <String>{
      ..._externalTypesFor(domain, resolvedVos),
      ...inboundDoc.schemaTypeNames,
    };
    final env = catalog.environments
        .where((e) => e.domainId == domain.id)
        .firstOrNull;
    final operations = <GraphQlOperationInput>[
      for (final ep in gqlEndpoints)
        GraphQlOperationInput(
          endpoint: ep,
          details: inboundDoc.detailsFor(ep.id),
          requestSections: _tryParseDsl(
            inboundDoc.detailsFor(ep.id).requestSource,
            extTypes,
          ),
          responseSections: _tryParseDsl(
            inboundDoc.detailsFor(ep.id).responsesSource,
            extTypes,
          ),
        ),
    ];
    return EndpointGraphQlExporter.buildConsolidatedSdl(
      operations: operations,
      domain: domain,
      environment: env,
      valueObjects: resolvedVos,
      sharedTypes: inboundDoc.schemaTypes,
    );
  }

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
                    DomainInboundEndpoints.isRestEndpoint(ep) &&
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
  _collectAsyncApiEvents({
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

    void registerAsyncMessage({
      required JsonNode node,
      required EndpointDetails details,
      required String channel,
      required FunctionalDomain domain,
      required Set<String> extTypes,
      required LogicalEnvironment? env,
      required List<ValueObjectSpec> resolvedVos,
    }) {
      final rawName = details.messageName.trim().isNotEmpty
          ? details.messageName.trim()
          : channel.trim();
      final cleanName = rawName.trim();
      if (cleanName.isEmpty) return;
      final slug = SpecStorageSlug.slugify(cleanName, fallback: 'async-event');
      if (!seenSlugs.add(slug)) return;

      final asyncDoc = EndpointAsyncApiExporter.buildDocument(
        endpoint: node,
        details: details,
        messageSections: _tryParseDsl(details.requestSource, extTypes),
        replySections: _tryParseDsl(details.responsesSource, extTypes),
        domain: domain,
        environment: env,
        valueObjects: resolvedVos,
      );

      Map<String, Object?>? extractedPayload;
      Map<String, Object?>? referencedSchemas;
      final components = asyncDoc['components'];
      if (components is Map) {
        final messages = components['messages'];
        if (messages is Map && messages.isNotEmpty) {
          final firstMsg = messages.values.first;
          if (firstMsg is Map && firstMsg['payload'] is Map) {
            final candidate = Map<String, Object?>.from(
              firstMsg['payload']! as Map,
            );
            final hasExplicitShape =
                (candidate['properties'] is Map &&
                    (candidate['properties']! as Map).isNotEmpty) ||
                candidate.containsKey(r'$ref') ||
                candidate.containsKey('items') ||
                candidate.containsKey('oneOf') ||
                candidate.containsKey('anyOf') ||
                candidate.containsKey('allOf');
            if (hasExplicitShape) {
              extractedPayload = candidate;
            }
          }
        }
        final schemas = components['schemas'];
        if (schemas is Map && schemas.isNotEmpty) {
          referencedSchemas = Map<String, Object?>.from(schemas);
        }
      }

      final payload =
          extractedPayload ??
          <String, Object?>{
            'type': 'object',
            'required': <String>['eventId', 'occurredAt'],
            'properties': <String, Object?>{
              'eventId': <String, Object?>{'type': 'string', 'format': 'uuid'},
              'occurredAt': <String, Object?>{
                'type': 'string',
                'format': 'date-time',
              },
            },
          };

      final effectiveChannel = channel.trim().isNotEmpty
          ? channel.trim()
          : '${domain.domainCode}.${slug.replaceAll('-', '.')}';
      final effectiveVersion = details.version.trim().isNotEmpty
          ? details.version.trim()
          : '1.0.0';

      final schemaDoc = <String, Object?>{
        'event': cleanName,
        'domain': domain.domainCode,
        'version': effectiveVersion,
        'channel': effectiveChannel,
        if (details.title.trim().isNotEmpty) 'title': details.title.trim(),
        if (details.description.trim().isNotEmpty)
          'description': details.description.trim(),
        'payload': payload,
        if (referencedSchemas != null && referencedSchemas.isNotEmpty)
          'components': <String, Object?>{'schemas': referencedSchemas},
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
      final resolvedVos = catalog
          .resolvedValueObjectsForDomain(d.id)
          .map((v) => v.spec)
          .toList(growable: false);
      final extTypes = _externalTypesFor(d, resolvedVos);
      final env = catalog.environments
          .where((e) => e.domainId == d.id)
          .firstOrNull;

      // Messages AsyncAPI entrants
      final inboundDoc = d.inboundEndpoints;
      if (inboundDoc != null) {
        for (final ep in inboundDoc.endpoints) {
          if (!DomainInboundEndpoints.isAsyncEndpoint(ep)) continue;
          final details = inboundDoc.detailsFor(ep.id);
          if (!details.matchesService(serviceId)) continue;
          registerAsyncMessage(
            node: ep,
            details: details,
            channel: DomainInboundEndpoints.openApiPathOf(ep),
            domain: d,
            extTypes: extTypes,
            env: env,
            resolvedVos: resolvedVos,
          );
        }
      }

      // Messages AsyncAPI sortants
      final outboundDoc = d.outboundMappings;
      if (outboundDoc != null) {
        for (final call in outboundDoc.calls) {
          if (!DomainOutboundMappings.isAsyncCall(call)) continue;
          final details = outboundDoc.detailsFor(call.id);
          if (!details.matchesService(serviceId)) continue;
          registerAsyncMessage(
            node: call,
            details: details.toEndpointDetails(),
            channel: DomainOutboundMappings.openApiPathOf(call),
            domain: d,
            extTypes: extTypes,
            env: env,
            resolvedVos: resolvedVos,
          );
        }
      }
    }

    return events;
  }

  static String _buildConsolidatedAsyncApiYaml({
    required List<FunctionalDomain> scopedDomains,
    required DomainCatalog catalog,
    String? serviceId,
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

  static String _buildModelSchemasYaml({
    required FunctionalDomain domain,
    required JsonNode entry,
    required DomainContracts contracts,
    required DomainCatalog catalog,
    SpecForgeProject? activeProject,
  }) {
    final details = contracts.details[entry.id] ?? ContractDetails.defaults;
    final buildItem = BuildDesignItem(
      domainId: domain.id,
      id: entry.id,
      kind: BuildDesignItemKind.model,
      name: entry.name,
      subtitle: details.title.trim() == entry.name ? '' : details.title.trim(),
      version: details.version,
      primaryBadge: entry.type,
      secondaryBadge: 'v${details.version}',
      groupName: entry.parent?.name ?? 'models',
      states: details.states,
    );
    final promptCtx = ModelPromptContext.resolve(
      domain: domain,
      item: buildItem,
      catalog: catalog,
      modelPreferences: activeProject?.businessObjectModelPreferences,
    );
    final schema = PromptJsonSchemaBuilder.buildModelSchema(promptCtx);
    return EndpointOpenApiExporter.toYaml(schema);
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
    final objectSpec = contracts.effectiveObjectFor(entry);
    final refTargets = contracts.referenceTargetsOf(entry);
    final layer = contracts.domainLayers[entry.id];
    final rules =
        contracts.businessRules[entry.id] ?? const <BusinessRuleSpec>[];
    final allDomainVos = catalog.resolvedValueObjectsForDomain(domain.id);
    final resolvedVos = allDomainVos
        .where((vo) => vo.spec.matchesService(serviceId))
        .toList(growable: false);
    final allVoSpecs = <ValueObjectSpec>[
      for (final vo in allDomainVos) vo.spec,
    ];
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
    if (objectSpec.description.trim().isNotEmpty) {
      b
        ..writeln(objectSpec.description.trim())
        ..writeln();
    }
    if (objectSpec.attributes.isEmpty && objectSpec.relations.isEmpty) {
      b.writeln('- Aucun attribut défini dans le modèle.');
    } else {
      _appendBusinessAttributes(
        b,
        objectSpec.attributes,
        refTargets: refTargets,
        valueObjects: allVoSpecs,
      );
      for (final rel in objectSpec.relations) {
        final targetName =
            refTargets[rel.targetObjectId] ?? rel.targetObjectId;
        final modifiers = <String>[
          rel.cardinality.symbol,
          if (rel.required) 'requis',
        ];
        final desc = rel.description.trim().isEmpty
            ? ''
            : ' — ${rel.description.trim()}';
        b.writeln(
          '- **Relation** `${rel.name}` → `$targetName` (${modifiers.join(', ')})$desc',
        );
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

    _appendModelRuleScenarios(
      b,
      modelName: entry.name,
      rules: rules,
    );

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
        _appendModelRuleScenarios(
          b,
          modelName: entry.name,
          rules: rules,
        );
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
        final whenClauses = sc.when.isNotEmpty
            ? sc.when
            : <String>['valid `${useCase.name}` input is submitted'];
        final thenClauses = sc.then.isNotEmpty
            ? sc.then
            : <String>['expected domain outcome is produced'];
        _appendOpenSpecScenario(
          b,
          name: sc.name,
          given: sc.given,
          when: whenClauses,
          then: thenClauses,
        );
      }
    } else {
      final thenClauses = <String>[
        'expected `${useCase.name}` output is produced',
        if (useCase.emittedEvents.isNotEmpty)
          'domain events ${useCase.emittedEvents.map((e) => '`$e`').join(', ')} are emitted'
        else if (useCase.cqrsType == UseCaseCqrsType.command)
          'domain state changes are persisted',
      ];
      _appendOpenSpecScenario(
        b,
        name: 'Nominal execution of ${useCase.name}',
        when: <String>['valid `${useCase.name}` input is submitted'],
        then: thenClauses,
      );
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
        final isGraphQl = DomainInboundEndpoints.isGraphQlEndpoint(ep);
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
                : (isGraphQl
                      ? 'The infrastructure layer SHALL expose GraphQL operation `$method $path` on `${details.effectiveGraphQlEndpoint}` (`v${details.version}`, security: `$security`).'
                      : 'The infrastructure layer SHALL expose HTTP endpoint `$method $path` (`v${details.version}`, security: `$security`).'),
          );
        if (details.operationId.trim().isNotEmpty) {
          b.writeln('- **operationId** : `${details.operationId.trim()}`');
        }
        if (details.description.trim().isNotEmpty) {
          b.writeln('- **Description** : ${details.description.trim()}');
        }
        _appendOpenSpecScenario(
          b,
          name: 'Request validation & adapter routing on `$method $path`',
          when: <String>['a request or message arrives on `$method $path`'],
          then: <String>[
            'input DTO validation is enforced',
            'security policy (`$security`) is verified',
            'the request is delegated to the target Use Case',
          ],
        );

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
        ..writeln('No inbound REST or AsyncAPI endpoint is defined yet for the selected scope.');
      _appendOpenSpecScenario(
        b,
        name: 'Defining inbound adapters',
        when: const <String>[
          'REST routes or AsyncAPI subscribers are added in *Design › Points d’entrée entrants*',
        ],
        then: const <String>[
          'their contracts are reflected here',
          'security guardrails are documented',
        ],
      );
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
        _appendOpenSpecScenario(
          b,
          name: 'ACL translation & fault tolerance on `$method $path`',
          when: <String>['the domain invokes `$portLabel`'],
          then: <String>[
            'domain DTOs are translated through the Anti-Corruption Layer',
            'the call is protected by timeout (`${res.timeoutMs} ms`), retries (`${res.maxRetries}`) and circuit-breaker (`${res.circuitBreakerEnabled ? 'on' : 'off'}`)',
          ],
        );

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
        ..writeln('No outbound API call or AsyncAPI publication is defined yet for the selected scope.');
      _appendOpenSpecScenario(
        b,
        name: 'Defining outbound ACL adapters',
        when: const <String>[
          'external calls or event publications are added in *Design › Mapping sortant*',
        ],
        then: const <String>[
          'ACL translation rules are generated here',
          'resilience policies are documented',
        ],
      );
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
        _appendOpenSpecScenario(
          b,
          name: 'Atomic persistence of `${entry.name}`',
          when: <String>['`$repoName` persists or loads `${entry.name}`'],
          then: <String>[
            'concurrency strategy (`${policy.concurrencyStrategy.name}`) is enforced',
            'deletion strategy (`${policy.deletionStrategy.name}`) is respected',
          ],
        );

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
        ..writeln('Configure repository ports and persistence policies per aggregate in *Design › Modèles & Contrats › Couche Domain › Persistence policy*.');
      _appendOpenSpecScenario(
        b,
        name: 'Defining repository persistence contracts',
        when: const <String>[
          'a model defines its `persistencePolicy` (`repositoryPortName`, concurrency, deletion, port methods)',
        ],
        then: const <String>[
          'repository adapter specifications appear here',
          'associated implementation tasks are generated',
        ],
      );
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

  static void _appendScenarioClauses(
    StringBuffer b, {
    required String keyword,
    required Iterable<String> clauses,
  }) {
    var first = true;
    for (final raw in clauses) {
      final text = raw.trim();
      if (text.isEmpty) continue;
      b.writeln('- **${first ? keyword : 'AND'}** $text');
      first = false;
    }
  }

  static void _appendOpenSpecScenario(
    StringBuffer b, {
    required String name,
    List<String> given = const <String>[],
    required List<String> when,
    required List<String> then,
  }) {
    b
      ..writeln()
      ..writeln('#### Scenario: $name');
    _appendScenarioClauses(b, keyword: 'GIVEN', clauses: given);
    _appendScenarioClauses(b, keyword: 'WHEN', clauses: when);
    _appendScenarioClauses(b, keyword: 'THEN', clauses: then);
  }

  static void _appendModelRuleScenarios(
    StringBuffer b, {
    required String modelName,
    required List<BusinessRuleSpec> rules,
  }) {
    if (rules.isEmpty) {
      _appendOpenSpecScenario(
        b,
        name: 'Validating `$modelName`',
        when: <String>['a `$modelName` payload is validated'],
        then: const <String>[
          'schema constraints hold',
          'domain invariants are satisfied',
        ],
      );
      return;
    }

    for (final rule in rules) {
      final trigger = rule.trigger.trim();
      final condition = rule.condition.trim();
      final whenClauses = <String>[
        if (trigger.isNotEmpty) trigger,
        if (condition.isNotEmpty && condition != trigger) condition,
        if (trigger.isEmpty && condition.isEmpty) rule.title.trim(),
      ];

      final effect = rule.effect.trim();
      final description = rule.description.trim();
      final primaryThen = effect.isNotEmpty
          ? effect
          : (description.isNotEmpty ? description : rule.title.trim());
      final errorMessage = rule.errorMessage.trim();
      final thenClauses = <String>[
        primaryThen,
        if (errorMessage.isNotEmpty && !primaryThen.contains(errorMessage))
          'error message `$errorMessage` is returned on violation',
      ];

      _appendOpenSpecScenario(
        b,
        name: '${rule.code} — ${rule.title}',
        when: whenClauses,
        then: thenClauses,
      );
    }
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

  static void _appendBusinessAttributes(
    StringBuffer b,
    List<BusinessAttribute> attributes, {
    required Map<String, String> refTargets,
    required List<ValueObjectSpec> valueObjects,
    int indent = 0,
  }) {
    final prefix = '  ' * indent;
    for (final attr in attributes) {
      final typeLabel = _formatBusinessAttributeType(
        attr,
        refTargets: refTargets,
        valueObjects: valueObjects,
      );
      final qualifiers = <String>[
        if (attr.required) 'requis',
        if (attr.nullable) 'nullable',
        if (attr.unique) 'unique',
        if (attr.defaultValue != null && attr.defaultValue!.trim().isNotEmpty)
          'défaut: ${attr.defaultValue!.trim()}',
        if (attr.isArray && attr.estimatedMaxRows != null)
          'max ${attr.estimatedMaxRows} lignes',
        if (attr.enumValues.isNotEmpty) 'enum(${attr.enumValues.join(', ')})',
        if (attr.schemaConstraints.isNotEmpty)
          attr.schemaConstraints.formatSummary(),
        if (attr.constraints.trim().isNotEmpty) attr.constraints.trim(),
      ];
      final qualifierText =
          qualifiers.isEmpty ? '' : ' (${qualifiers.join(' ; ')})';
      final desc = attr.description.trim().isEmpty
          ? ''
          : ' — ${attr.description.trim()}';
      b.writeln('$prefix- `${attr.name}` : `$typeLabel`$qualifierText$desc');
      if (attr.children.isNotEmpty) {
        _appendBusinessAttributes(
          b,
          attr.children,
          refTargets: refTargets,
          valueObjects: valueObjects,
          indent: indent + 1,
        );
      }
    }
  }

  static String _formatBusinessAttributeType(
    BusinessAttribute attr, {
    required Map<String, String> refTargets,
    required List<ValueObjectSpec> valueObjects,
  }) {
    final base = switch (attr.type) {
      BusinessAttributeType.valueObject => () {
        final rawId = attr.valueObjectId.trim();
        if (rawId.isEmpty) return attr.type.dslKeyword;
        final vo = valueObjects
            .where((v) => v.id == rawId || v.technicalName == rawId)
            .firstOrNull;
        return 'vo:${vo?.technicalName ?? rawId}';
      }(),
      BusinessAttributeType.reference => () {
        final rawId = attr.referenceObjectId.trim();
        if (rawId.isEmpty) return attr.type.dslKeyword;
        return 'ref:${refTargets[rawId] ?? rawId}';
      }(),
      _ => attr.type.dslKeyword,
    };
    return attr.isArray ? '$base[]' : base;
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
