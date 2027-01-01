/// Persistance atomique et modulaire (adaptée à Git) du catalogue des domaines
/// fonctionnels ([DomainCatalogStore]).
///
/// Stocke le référentiel sous `<workspace>/domains/` selon un découpage fin :
/// - `domains/catalog.json` : manifeste léger (`updatedAt`, version de format) ;
/// - `domains/audit_log.json` : journal d'audit append-only immuable ;
/// - `domains/reverse_spec_moderation.json` : registre de modération (IA, Reverse Spec, Reverse Design) ;
/// - `domains/domains_chat.json` : historique du chat IA « Gestion des domaines applicatifs » ;
/// - `domains/tech_stacks/<slug>.json` (+ `_order.json`) : profils de stacks ;
/// - `domains/shared_value_objects/<slug>.json` (+ `_order.json`, `chat.json`) : Shared Kernel ;
/// - `domains/architecture/` : `bounded_contexts/`, `enterprise_capabilities/`, relations, C4, flux, chat ;
/// - `domains/items/<dossier-stable>/` (+ `_order.json`) :
///   - `domain.json` (métadonnées du domaine) ;
///   - `contracts/contracts.json` + `contracts/entries/<slug>.json` ;
///   - `inbound_endpoints.json`, `outbound_mappings.json`, `front_nocode_bridge.json`, `systems_services_chat.json` ;
///   - `use_cases/` (`meta.json`, `items/`, `sagas/`) ;
///   - `frontend/` (`design.json`, `components/`, `screens/`) ;
///   - `value_objects/` (`<slug>.json`, `_order.json`, `chat.json`) ;
///   - `iteration_snapshots/<slug>.json` (+ `_order.json`) ;
///   - `environments/<slug>.json`, `microservices/<slug>.json`, `configurations/<slug>.json`.
///
/// Le dossier `domains/mockups/` (géré par `FrontendMockupStore`) est préservé
/// intact lors des sauvegardes et élagages.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../models/architecture_plan_graph.dart';
import '../models/build_tech_stack_profile.dart';
import '../models/c4_architecture_spec.dart';
import '../models/context_map_spec.dart';
import '../models/context_map_view_profile.dart';
import '../models/domain_catalog.dart';
import '../models/domain_contracts.dart';
import '../models/domain_inbound_endpoints.dart';
import '../models/domain_iteration_snapshot.dart';
import '../models/domain_outbound_mappings.dart';
import '../models/front_nocode_bridge_config.dart';
import '../models/frontend_design_spec.dart';
import '../models/reverse_spec_moderation.dart';
import '../models/spec_stage_chat.dart';
import '../models/usecase_orchestration_spec.dart';
import '../models/value_object_spec.dart';
import 'spec_project_store.dart';
import 'spec_storage_slug.dart';
import 'spec_store_load_guard.dart';

/// Magasin disque persistant le [DomainCatalog] en fichiers modulaires sous
/// `<workspace>/domains/`.
class DomainCatalogStore with SpecStoreLoadGuard {
  /// Crée un store ancré sur [rootDirectory].
  DomainCatalogStore([Directory? rootDirectory])
    : rootDirectory = rootDirectory ?? SpecProjectStore.defaultRootDirectory();

  /// Identifiant de format du manifeste principal `domains/catalog.json`.
  static const String fileFormat = 'super_spec_forge.domain_catalog';

  /// Identifiant de format d'un fichier de métadonnées domaine (`domain.json`).
  static const String domainFormat = 'super_spec_forge.functional_domain';

  /// Identifiant de format de l'arbre DSL des contrats (`contracts/contracts.json`).
  static const String contractsTreeFormat = 'super_spec_forge.domain_contracts';

  /// Identifiant de format d'une entrée unitaire de contrat (`contracts/entries/*.json`).
  static const String contractEntryFormat =
      'super_spec_forge.domain_contract_entry';

  /// Identifiant de format d'un fichier liste ou section JSON.
  static const String sectionFormat = 'super_spec_forge.domain_section';

  /// Identifiant de format d'un fichier d'ordre `_order.json`.
  static const String orderFormat = 'super_spec_forge.order';

  /// Version courante du format persisté découpé.
  static const int storageVersion = 2;

  /// Dossier racine du workspace.
  @override
  final Directory rootDirectory;

  @override
  String get storageLabel => 'Domaines applicatifs';
  Future<void> _opQueue = Future<void>.value();
  int _tmpCounter = 0;

  /// Dossier `domains/`.
  Directory get domainsDirectory =>
      Directory('${rootDirectory.path}${Platform.pathSeparator}domains');

  /// Fichier manifeste `domains/catalog.json`.
  File get catalogFile =>
      File('${domainsDirectory.path}${Platform.pathSeparator}catalog.json');

  /// Fichier du journal d'audit `domains/audit_log.json`.
  File get auditLogFile =>
      File('${domainsDirectory.path}${Platform.pathSeparator}audit_log.json');

  /// Fichier du registre de modération `domains/reverse_spec_moderation.json`.
  File get reverseSpecModerationFile => File(
    '${domainsDirectory.path}${Platform.pathSeparator}reverse_spec_moderation.json',
  );

  /// Fichier d'historique du chat IA `domains/domains_chat.json`.
  File get domainsChatFile =>
      File('${domainsDirectory.path}${Platform.pathSeparator}domains_chat.json');

  /// Sous-dossier `domains/tech_stacks/`.
  Directory get techStacksDirectory =>
      Directory('${domainsDirectory.path}${Platform.pathSeparator}tech_stacks');

  /// Sous-dossier `domains/shared_value_objects/`.
  Directory get sharedValueObjectsDirectory => Directory(
    '${domainsDirectory.path}${Platform.pathSeparator}shared_value_objects',
  );

  /// Sous-dossier `domains/architecture/`.
  Directory get architectureDirectory => Directory(
    '${domainsDirectory.path}${Platform.pathSeparator}architecture',
  );

  /// Sous-dossier `domains/items/` contenant un dossier par domaine.
  Directory get itemsDirectory =>
      Directory('${domainsDirectory.path}${Platform.pathSeparator}items');

  Future<T> _enqueue<T>(Future<T> Function() action) {
    final previous = _opQueue;
    final completer = Completer<void>();
    final next = previous.catchError((_) {}).then((_) => action());
    _opQueue = completer.future;
    return next.whenComplete(() {
      if (!completer.isCompleted) completer.complete();
    });
  }

  Future<T> _enqueueLoad<T>(Future<T> Function() action) =>
      _enqueue(() => guardLoad(action));

  Future<T> _enqueueSave<T>(Future<T> Function() action) => _enqueue(() {
    ensureWritable();
    return action();
  });

  /// Charge le catalogue depuis le format découpé (ou renvoie [DomainCatalog.empty] si absent).
  Future<DomainCatalog> load() => _enqueueLoad(() async {
    final hasCatalog = await catalogFile.exists();
    final hasItems = await itemsDirectory.exists();
    final hasStacks = await techStacksDirectory.exists();
    final hasSharedVos = await sharedValueObjectsDirectory.exists();
    final hasArch = await architectureDirectory.exists();
    final hasAudit = await auditLogFile.exists();
    final hasModeration = await reverseSpecModerationFile.exists();
    final hasDomainsChat = await domainsChatFile.exists();
    if (!hasCatalog &&
        !hasItems &&
        !hasStacks &&
        !hasSharedVos &&
        !hasArch &&
        !hasAudit &&
        !hasModeration &&
        !hasDomainsChat) {
      return DomainCatalog.empty;
    }

    DateTime? updatedAt;
    if (hasCatalog) {
      final raw = await SpecStorageReader.readJson(catalogFile);
      if (raw is! Map) {
        throw const FormatException(
          'domains/catalog.json doit être un objet JSON.',
        );
      }
      final format = raw['format'];
      if (format != null && format != fileFormat) {
        throw const FormatException('Format de catalogue de domaines inconnu.');
      }
      final data = raw['data'] is Map ? raw['data'] as Map : raw;
      final rawUpdatedAt = data['updatedAt'];
      if (rawUpdatedAt is String && rawUpdatedAt.trim().isNotEmpty) {
        updatedAt = DateTime.tryParse(rawUpdatedAt)?.toUtc();
      }
    }

    final techStacksFuture = _loadTechStacks();
    final sharedVosFuture = _loadSplitEntities<ValueObjectSpec>(
      sharedValueObjectsDirectory,
      parseItem: ValueObjectSpec.fromJson,
      idOf: (v) => v.id,
    );
    final sharedVoChatFuture = _loadChatFile(
      File(
        '${sharedValueObjectsDirectory.path}${Platform.pathSeparator}chat.json',
      ),
    );
    final auditLogFuture = _loadAuditLog();
    final moderationFuture = _loadReverseSpecModeration();
    final architectureFuture = _loadArchitecture();
    final domainsChatFuture = _loadChatFile(domainsChatFile);
    final domainsBundleFuture = _loadDomainsBundle();

    await Future.wait<Object?>([
      techStacksFuture,
      sharedVosFuture,
      sharedVoChatFuture,
      auditLogFuture,
      moderationFuture,
      architectureFuture,
      domainsChatFuture,
      domainsBundleFuture,
    ]);

    final arch = await architectureFuture;
    final bundle = await domainsBundleFuture;

    final catalog = DomainCatalog(
      domains: bundle.domains,
      environments: bundle.environments,
      microservices: bundle.microservices,
      configurationEntries: bundle.configurationEntries,
      auditLog: await auditLogFuture,
      techStacks: await techStacksFuture,
      sharedValueObjects: await sharedVosFuture,
      sharedValueObjectsChat: await sharedVoChatFuture,
      boundedContexts: arch.boundedContexts,
      contextMapRelations: arch.contextMapRelations,
      contextDependencies: arch.contextDependencies,
      enterpriseCapabilities: arch.enterpriseCapabilities,
      businessFunctions: arch.businessFunctions,
      products: arch.products,
      valueStreams: arch.valueStreams,
      businessProcesses: arch.businessProcesses,
      c4Architecture: arch.c4Architecture,
      planViewProfiles: arch.planViewProfiles,
      contextMapViewProfiles: arch.contextMapViewProfiles,
      architectureChat: arch.architectureChat,
      domainsChat: await domainsChatFuture,
      reverseSpecModeration: await moderationFuture,
      updatedAt: updatedAt,
    );
    catalog.validate();
    return catalog;
  });

  /// Valide et sauvegarde atomiquement le catalogue découpé, sans permettre de
  /// réécrire ou de supprimer les événements déjà consignés dans le journal d'audit.
  Future<void> save(DomainCatalog catalog) => _enqueueSave(() async {
    catalog.validate();
    final previousAuditLog = await _loadAuditLog();
    if (catalog.auditLog.length < previousAuditLog.length) {
      throw StateError('Le journal d’audit ne peut pas être raccourci.');
    }
    for (var index = 0; index < previousAuditLog.length; index++) {
      if (jsonEncode(catalog.auditLog[index].toJson()) !=
          jsonEncode(previousAuditLog[index].toJson())) {
        throw StateError('Les événements d’audit existants sont immuables.');
      }
    }

    final writes = <Future<void>>[
      SpecStorageIo.writeJsonAtomicallyIfChanged(
        catalogFile,
        <String, Object?>{
          'format': fileFormat,
          'version': storageVersion,
          'data': <String, Object?>{
            if (catalog.updatedAt != null)
              'updatedAt': catalog.updatedAt!.toUtc().toIso8601String(),
          },
        },
        nextTmpId: () => _tmpCounter++,
      ),
      _syncAuditLog(catalog.auditLog),
      _syncReverseSpecModeration(catalog.reverseSpecModeration),
      _syncTechStacks(catalog.techStacks),
      _syncSharedValueObjects(
        catalog.sharedValueObjects,
        catalog.sharedValueObjectsChat,
      ),
      _syncArchitecture(catalog),
      if (catalog.domainsChat.isNotEmpty)
        _writeChatFile(domainsChatFile, catalog.domainsChat)
      else
        _deleteFileIfExists(domainsChatFile),
      _syncDomains(catalog),
    ];

    await Future.wait(writes);
  });

  // ---------------------------------------------------------------------------
  // Lecture / écriture des sections globales
  // ---------------------------------------------------------------------------

  Future<List<AuditLogEntry>> _loadAuditLog() async {
    if (!await auditLogFile.exists()) return const <AuditLogEntry>[];
    final raw = await SpecStorageReader.readJson(auditLogFile);
    if (raw is! Map) {
      throw const FormatException(
        'domains/audit_log.json doit être un objet JSON.',
      );
    }
    final items = raw['items'];
    if (items is! List) return const <AuditLogEntry>[];
    return List<AuditLogEntry>.unmodifiable([
      for (final item in items) AuditLogEntry.fromJson(item),
    ]);
  }

  Future<void> _syncAuditLog(List<AuditLogEntry> auditLog) async {
    if (auditLog.isEmpty) {
      await _deleteFileIfExists(auditLogFile);
      return;
    }
    await SpecStorageIo.writeJsonAtomicallyIfChanged(
      auditLogFile,
      <String, Object?>{
        'format': sectionFormat,
        'version': storageVersion,
        'items': [for (final e in auditLog) e.toJson()],
      },
      nextTmpId: () => _tmpCounter++,
    );
  }

  Future<ReverseSpecModerationRegistry> _loadReverseSpecModeration() async {
    if (!await reverseSpecModerationFile.exists()) {
      return ReverseSpecModerationRegistry.empty;
    }
    final raw = await SpecStorageReader.readJson(reverseSpecModerationFile);
    if (raw is! Map) {
      throw const FormatException(
        'domains/reverse_spec_moderation.json doit être un objet JSON.',
      );
    }
    return ReverseSpecModerationRegistry.fromJson(raw['data'] ?? raw);
  }

  Future<void> _syncReverseSpecModeration(
    ReverseSpecModerationRegistry registry,
  ) async {
    if (registry.isEmpty) {
      await _deleteFileIfExists(reverseSpecModerationFile);
      return;
    }
    await SpecStorageIo.writeJsonAtomicallyIfChanged(
      reverseSpecModerationFile,
      <String, Object?>{
        'format': sectionFormat,
        'version': storageVersion,
        'data': registry.toJson(),
      },
      nextTmpId: () => _tmpCounter++,
    );
  }

  Future<List<BuildTechStackProfile>?> _loadTechStacks() async {
    if (!await techStacksDirectory.exists()) return null;
    final orderFile = File(
      '${techStacksDirectory.path}${Platform.pathSeparator}_order.json',
    );
    final items = await _loadSplitEntities<BuildTechStackProfile>(
      techStacksDirectory,
      parseItem: BuildTechStackProfile.fromJson,
      idOf: (s) => s.id,
    );
    if (items.isEmpty && !await orderFile.exists()) {
      return null;
    }
    return items;
  }

  Future<void> _syncTechStacks(List<BuildTechStackProfile> stacks) async {
    await techStacksDirectory.create(recursive: true);
    await _syncSplitEntities<BuildTechStackProfile>(
      techStacksDirectory,
      stacks,
      labelFor: (s) => '${s.code} ${s.name}',
      idFor: (s) => s.id,
      toJson: (s) => s.toJson(),
      fallback: 'stack',
      alwaysWriteOrder: true,
    );
  }

  Future<void> _syncSharedValueObjects(
    List<ValueObjectSpec> vos,
    List<SpecChatMessage> chat,
  ) async {
    final chatFile = File(
      '${sharedValueObjectsDirectory.path}${Platform.pathSeparator}chat.json',
    );
    await Future.wait<void>([
      _syncSplitEntities<ValueObjectSpec>(
        sharedValueObjectsDirectory,
        vos,
        labelFor: (v) => v.technicalName,
        idFor: (v) => v.id,
        toJson: (v) => v.toJson(),
        fallback: 'vo',
        separator: '_',
      ),
      if (chat.isNotEmpty)
        _writeChatFile(chatFile, chat)
      else
        _deleteFileIfExists(chatFile),
    ]);
  }

  Future<
    ({
      List<BoundedContext> boundedContexts,
      List<ContextMapRelation> contextMapRelations,
      List<ContextDependency> contextDependencies,
      List<EnterpriseCapability> enterpriseCapabilities,
      List<BusinessFunctionSpec> businessFunctions,
      List<ProductSpec> products,
      List<ValueStreamSpec> valueStreams,
      List<BusinessProcessSpec> businessProcesses,
      C4ArchitectureSpec c4Architecture,
      List<PlanViewProfile> planViewProfiles,
      List<ContextMapViewProfile> contextMapViewProfiles,
      List<SpecChatMessage> architectureChat,
    })
  >
  _loadArchitecture() async {
    if (!await architectureDirectory.exists()) {
      return (
        boundedContexts: const <BoundedContext>[],
        contextMapRelations: const <ContextMapRelation>[],
        contextDependencies: const <ContextDependency>[],
        enterpriseCapabilities: const <EnterpriseCapability>[],
        businessFunctions: const <BusinessFunctionSpec>[],
        products: const <ProductSpec>[],
        valueStreams: const <ValueStreamSpec>[],
        businessProcesses: const <BusinessProcessSpec>[],
        c4Architecture: C4ArchitectureSpec.empty,
        planViewProfiles: const <PlanViewProfile>[],
        contextMapViewProfiles: const <ContextMapViewProfile>[],
        architectureChat: const <SpecChatMessage>[],
      );
    }

    final sep = Platform.pathSeparator;
    final bcFuture = _loadSplitEntities<BoundedContext>(
      Directory('${architectureDirectory.path}${sep}bounded_contexts'),
      parseItem: BoundedContext.fromJson,
      idOf: (b) => b.id,
    );
    final capFuture = _loadSplitEntities<EnterpriseCapability>(
      Directory('${architectureDirectory.path}${sep}enterprise_capabilities'),
      parseItem: EnterpriseCapability.fromJson,
      idOf: (c) => c.id,
    );
    final relFuture = _loadListSection<ContextMapRelation>(
      File('${architectureDirectory.path}${sep}context_map_relations.json'),
      ContextMapRelation.fromJson,
    );
    final depFuture = _loadListSection<ContextDependency>(
      File('${architectureDirectory.path}${sep}context_dependencies.json'),
      ContextDependency.fromJson,
    );
    final fnFuture = _loadListSection<BusinessFunctionSpec>(
      File('${architectureDirectory.path}${sep}business_functions.json'),
      BusinessFunctionSpec.fromJson,
    );
    final prodFuture = _loadListSection<ProductSpec>(
      File('${architectureDirectory.path}${sep}products.json'),
      ProductSpec.fromJson,
    );
    final vsFuture = _loadListSection<ValueStreamSpec>(
      File('${architectureDirectory.path}${sep}value_streams.json'),
      ValueStreamSpec.fromJson,
    );
    final procFuture = _loadListSection<BusinessProcessSpec>(
      File('${architectureDirectory.path}${sep}business_processes.json'),
      BusinessProcessSpec.fromJson,
    );
    final c4Future = _readOptionalJsonMap(
      File('${architectureDirectory.path}${sep}c4_architecture.json'),
    );
    final planProfilesFuture = _loadListSection<PlanViewProfile>(
      File('${architectureDirectory.path}${sep}plan_view_profiles.json'),
      PlanViewProfile.fromJson,
    );
    final contextMapProfilesFuture = _loadListSection<ContextMapViewProfile>(
      File('${architectureDirectory.path}${sep}context_map_view_profiles.json'),
      ContextMapViewProfile.fromJson,
    );
    final chatFuture = _loadChatFile(
      File('${architectureDirectory.path}${sep}chat.json'),
    );

    await Future.wait<Object?>([
      bcFuture,
      capFuture,
      relFuture,
      depFuture,
      fnFuture,
      prodFuture,
      vsFuture,
      procFuture,
      c4Future,
      planProfilesFuture,
      contextMapProfilesFuture,
      chatFuture,
    ]);

    final c4Map = await c4Future;
    final c4Payload = c4Map != null && c4Map.containsKey('data')
        ? c4Map['data']
        : c4Map;

    return (
      boundedContexts: await bcFuture,
      contextMapRelations: await relFuture,
      contextDependencies: await depFuture,
      enterpriseCapabilities: await capFuture,
      businessFunctions: await fnFuture,
      products: await prodFuture,
      valueStreams: await vsFuture,
      businessProcesses: await procFuture,
      c4Architecture: c4Payload == null
          ? C4ArchitectureSpec.empty
          : C4ArchitectureSpec.fromJson(c4Payload),
      planViewProfiles: await planProfilesFuture,
      contextMapViewProfiles: await contextMapProfilesFuture,
      architectureChat: await chatFuture,
    );
  }

  Future<void> _syncArchitecture(DomainCatalog catalog) async {
    final hasAny =
        catalog.boundedContexts.isNotEmpty ||
        catalog.contextMapRelations.isNotEmpty ||
        catalog.contextDependencies.isNotEmpty ||
        catalog.enterpriseCapabilities.isNotEmpty ||
        catalog.businessFunctions.isNotEmpty ||
        catalog.products.isNotEmpty ||
        catalog.valueStreams.isNotEmpty ||
        catalog.businessProcesses.isNotEmpty ||
        !catalog.c4Architecture.isEmpty ||
        catalog.planViewProfiles.isNotEmpty ||
        catalog.contextMapViewProfiles.isNotEmpty ||
        catalog.architectureChat.isNotEmpty;

    if (!hasAny && !await architectureDirectory.exists()) {
      return;
    }

    final sep = Platform.pathSeparator;

    final bcDir = Directory('${architectureDirectory.path}${sep}bounded_contexts');
    final capDir = Directory(
      '${architectureDirectory.path}${sep}enterprise_capabilities',
    );
    final relFile = File(
      '${architectureDirectory.path}${sep}context_map_relations.json',
    );
    final depFile = File(
      '${architectureDirectory.path}${sep}context_dependencies.json',
    );
    final fnFile = File(
      '${architectureDirectory.path}${sep}business_functions.json',
    );
    final prodFile = File('${architectureDirectory.path}${sep}products.json');
    final vsFile = File(
      '${architectureDirectory.path}${sep}value_streams.json',
    );
    final procFile = File(
      '${architectureDirectory.path}${sep}business_processes.json',
    );
    final c4File = File(
      '${architectureDirectory.path}${sep}c4_architecture.json',
    );
    final planProfilesFile = File(
      '${architectureDirectory.path}${sep}plan_view_profiles.json',
    );
    final contextMapProfilesFile = File(
      '${architectureDirectory.path}${sep}context_map_view_profiles.json',
    );
    final chatFile = File('${architectureDirectory.path}${sep}chat.json');

    await Future.wait<void>([
      if (catalog.boundedContexts.isNotEmpty)
        _syncSplitEntities<BoundedContext>(
          bcDir,
          catalog.boundedContexts,
          labelFor: (b) => '${b.code} ${b.name}',
          idFor: (b) => b.id,
          toJson: (b) => b.toJson(),
          fallback: 'bc',
        )
      else
        _clearSplitSection(bcDir),
      if (catalog.enterpriseCapabilities.isNotEmpty)
        _syncSplitEntities<EnterpriseCapability>(
          capDir,
          catalog.enterpriseCapabilities,
          labelFor: (c) => '${c.code} ${c.name}',
          idFor: (c) => c.id,
          toJson: (c) => c.toJson(),
          fallback: 'capability',
        )
      else
        _clearSplitSection(capDir),
      _syncListSection(
        relFile,
        catalog.contextMapRelations,
        (r) => r.toJson(),
      ),
      _syncListSection(
        depFile,
        catalog.contextDependencies,
        (d) => d.toJson(),
      ),
      _syncListSection(fnFile, catalog.businessFunctions, (f) => f.toJson()),
      _syncListSection(prodFile, catalog.products, (p) => p.toJson()),
      _syncListSection(vsFile, catalog.valueStreams, (v) => v.toJson()),
      _syncListSection(procFile, catalog.businessProcesses, (p) => p.toJson()),
      _syncListSection(
        planProfilesFile,
        catalog.planViewProfiles,
        (p) => p.toJson(),
      ),
      _syncListSection(
        contextMapProfilesFile,
        catalog.contextMapViewProfiles,
        (p) => p.toJson(),
      ),
      if (!catalog.c4Architecture.isEmpty)
        SpecStorageIo.writeJsonAtomicallyIfChanged(
          c4File,
          <String, Object?>{
            'format': sectionFormat,
            'version': storageVersion,
            'data': catalog.c4Architecture.toJson(),
          },
          nextTmpId: () => _tmpCounter++,
        )
      else
        _deleteFileIfExists(c4File),
      if (catalog.architectureChat.isNotEmpty)
        _writeChatFile(chatFile, catalog.architectureChat)
      else
        _deleteFileIfExists(chatFile),
    ]);
    if (!hasAny) await _removeEmptySection(architectureDirectory);
  }

  // ---------------------------------------------------------------------------
  // Lecture / écriture par domaine sous domains/items/<dossier-stable>/
  // ---------------------------------------------------------------------------

  Future<
    ({
      List<FunctionalDomain> domains,
      List<LogicalEnvironment> environments,
      List<Microservice> microservices,
      List<ConfigurationEntry> configurationEntries,
    })
  >
  _loadDomainsBundle() async {
    if (!await itemsDirectory.exists()) {
      return (
        domains: const <FunctionalDomain>[],
        environments: const <LogicalEnvironment>[],
        microservices: const <Microservice>[],
        configurationEntries: const <ConfigurationEntry>[],
      );
    }

    final domainDirs = <Directory>[];
    await for (final entity in itemsDirectory.list(followLinks: false)) {
      if (entity is! Directory) continue;
      final metaFile = File(
        '${entity.path}${Platform.pathSeparator}domain.json',
      );
      if (await metaFile.exists()) {
        domainDirs.add(entity);
      }
    }
    if (domainDirs.isEmpty) {
      return (
        domains: const <FunctionalDomain>[],
        environments: const <LogicalEnvironment>[],
        microservices: const <Microservice>[],
        configurationEntries: const <ConfigurationEntry>[],
      );
    }

    domainDirs.sort(
      (a, b) => SpecStorageIo.fileNameOf(
        a.path,
      ).toLowerCase().compareTo(SpecStorageIo.fileNameOf(b.path).toLowerCase()),
    );

    final loadedEntries = await Future.wait(domainDirs.map(_loadSingleDomain));
    final orderedEntries = await _orderByOrderJson(
      itemsDirectory,
      loadedEntries,
      idOf: (e) => e.domain.id,
    );

    return (
      domains: <FunctionalDomain>[for (final e in orderedEntries) e.domain],
      environments: <LogicalEnvironment>[
        for (final e in orderedEntries) ...e.environments,
      ],
      microservices: <Microservice>[
        for (final e in orderedEntries) ...e.microservices,
      ],
      configurationEntries: <ConfigurationEntry>[
        for (final e in orderedEntries) ...e.configurationEntries,
      ],
    );
  }

  Future<
    ({
      FunctionalDomain domain,
      List<LogicalEnvironment> environments,
      List<Microservice> microservices,
      List<ConfigurationEntry> configurationEntries,
    })
  >
  _loadSingleDomain(Directory dir) async {
    final sep = Platform.pathSeparator;
    final domainRaw = await _readOptionalJsonMap(File('${dir.path}${sep}domain.json'));
    if (domainRaw == null) {
      throw FormatException('domain.json manquant dans ${dir.path}');
    }
    final meta = domainRaw['data'] is Map
        ? domainRaw['data'] as Map
        : domainRaw;

    final contractsFuture = _loadDomainContracts(
      Directory('${dir.path}${sep}contracts'),
    );
    final inboundFuture = _readOptionalJsonMap(
      File('${dir.path}${sep}inbound_endpoints.json'),
    );
    final outboundFuture = _readOptionalJsonMap(
      File('${dir.path}${sep}outbound_mappings.json'),
    );
    final useCasesFuture = _loadUseCaseOrchestration(
      Directory('${dir.path}${sep}use_cases'),
    );
    final frontendFuture = _loadFrontendDesign(
      Directory('${dir.path}${sep}frontend'),
    );
    final bridgeFuture = _readOptionalJsonMap(
      File('${dir.path}${sep}front_nocode_bridge.json'),
    );
    final sysChatFuture = _loadChatFile(
      File('${dir.path}${sep}systems_services_chat.json'),
    );
    final vosDir = Directory('${dir.path}${sep}value_objects');
    final vosFuture = _loadSplitEntities<ValueObjectSpec>(
      vosDir,
      parseItem: ValueObjectSpec.fromJson,
      idOf: (v) => v.id,
    );
    final voChatFuture = _loadChatFile(File('${vosDir.path}${sep}chat.json'));
    final snapshotsFuture = _loadSplitEntities<DomainIterationSnapshot>(
      Directory('${dir.path}${sep}iteration_snapshots'),
      parseItem: DomainIterationSnapshot.fromJson,
      idOf: (s) => s.id,
    );
    final envsFuture = _loadSplitEntities<LogicalEnvironment>(
      Directory('${dir.path}${sep}environments'),
      parseItem: LogicalEnvironment.fromJson,
      idOf: (e) => e.id,
    );
    final servicesFuture = _loadSplitEntities<Microservice>(
      Directory('${dir.path}${sep}microservices'),
      parseItem: Microservice.fromJson,
      idOf: (m) => m.id,
    );
    final configsFuture = _loadSplitEntities<ConfigurationEntry>(
      Directory('${dir.path}${sep}configurations'),
      parseItem: ConfigurationEntry.fromJson,
      idOf: (c) => c.id,
    );

    await Future.wait<Object?>([
      contractsFuture,
      inboundFuture,
      outboundFuture,
      useCasesFuture,
      frontendFuture,
      bridgeFuture,
      sysChatFuture,
      vosFuture,
      voChatFuture,
      snapshotsFuture,
      envsFuture,
      servicesFuture,
      configsFuture,
    ]);

    final inboundMap = await inboundFuture;
    final outboundMap = await outboundFuture;
    final bridgeMap = await bridgeFuture;

    final rawStackId = (meta['techStackId'] as String?)?.trim();
    final rawExportDir = (meta['promptsExportDirectory'] as String?)?.trim();
    final rawBaselineId = (meta['activeBaselineSnapshotId'] as String?)?.trim();
    final rawAckSig =
        (meta['acknowledgedSpecDriftSignature'] as String?)?.trim();

    final domain = FunctionalDomain(
      id: (meta['id'] as String?) ?? '',
      domainCode: (meta['domainCode'] as String?) ?? '',
      name: (meta['name'] as String?) ?? '',
      description: (meta['description'] as String?) ?? '',
      isActive: meta['isActive'] as bool? ?? true,
      techStackId: (rawStackId == null || rawStackId.isEmpty)
          ? null
          : rawStackId,
      promptsExportDirectory: (rawExportDir == null || rawExportDir.isEmpty)
          ? null
          : rawExportDir,
      contracts: await contractsFuture,
      inboundEndpoints: inboundMap == null
          ? null
          : DomainInboundEndpoints.fromJson(
              inboundMap.containsKey('data') ? inboundMap['data'] : inboundMap,
            ),
      outboundMappings: outboundMap == null
          ? null
          : DomainOutboundMappings.fromJson(
              outboundMap.containsKey('data')
                  ? outboundMap['data']
                  : outboundMap,
            ),
      useCaseOrchestration: await useCasesFuture,
      frontendDesign: await frontendFuture,
      frontNoCodeBridge: bridgeMap == null
          ? null
          : FrontNoCodeBridgeConfig.fromJson(
              bridgeMap.containsKey('data') ? bridgeMap['data'] : bridgeMap,
            ),
      systemsServicesChat: await sysChatFuture,
      valueObjects: await vosFuture,
      valueObjectsChat: await voChatFuture,
      iterationSnapshots: await snapshotsFuture,
      activeBaselineSnapshotId:
          (rawBaselineId == null || rawBaselineId.isEmpty)
          ? null
          : rawBaselineId,
      acknowledgedSpecDriftSignature: (rawAckSig == null || rawAckSig.isEmpty)
          ? null
          : rawAckSig,
    );
    domain.validate();

    return (
      domain: domain,
      environments: await envsFuture,
      microservices: await servicesFuture,
      configurationEntries: await configsFuture,
    );
  }

  Future<void> _syncDomains(DomainCatalog catalog) async {
    final paths = await SpecStoragePaths.folders(
      itemsDirectory,
      'domain.json',
      formats: const {domainFormat},
    );
    if (catalog.domains.isEmpty) {
      await paths.prune({});
      await _deleteFileIfExists(
        File('${itemsDirectory.path}${Platform.pathSeparator}_order.json'),
      );
      return;
    }

    final dirMap = paths.assign(
      catalog.domains,
      idFor: (d) => d.id,
      baseFor: (d) => SpecStorageSlug.slugify(d.domainCode, fallback: 'domain'),
    );

    final orderFile = File(
      '${itemsDirectory.path}${Platform.pathSeparator}_order.json',
    );
    final tasks = <Future<void>>[
      SpecStorageIo.writeJsonAtomicallyIfChanged(
        orderFile,
        <String, Object?>{
          'format': orderFormat,
          'version': storageVersion,
          'ids': [for (final d in catalog.domains) d.id],
        },
        nextTmpId: () => _tmpCounter++,
      ),
      for (final entry in dirMap.entries)
        _syncSingleDomain(
          Directory(
            '${itemsDirectory.path}${Platform.pathSeparator}${entry.key}',
          ),
          entry.value,
          environments: catalog.environments
              .where((e) => e.domainId == entry.value.id)
              .toList(),
          microservices: catalog.microservices
              .where((m) => m.domainId == entry.value.id)
              .toList(),
          configurations: catalog.configurationEntries
              .where((c) => c.domainId == entry.value.id)
              .toList(),
        ),
    ];

    await Future.wait(tasks);
    await paths.prune(dirMap.keys.toSet());
  }

  Future<void> _syncSingleDomain(
    Directory dir,
    FunctionalDomain domain, {
    required List<LogicalEnvironment> environments,
    required List<Microservice> microservices,
    required List<ConfigurationEntry> configurations,
  }) async {
    await dir.create(recursive: true);
    final sep = Platform.pathSeparator;

    final metaPayload = <String, Object?>{
      'id': domain.id,
      'domainCode': domain.domainCode,
      'name': domain.name,
      'description': domain.description,
      'isActive': domain.isActive,
      if (domain.techStackId != null && domain.techStackId!.trim().isNotEmpty)
        'techStackId': domain.techStackId,
      if (domain.promptsExportDirectory != null &&
          domain.promptsExportDirectory!.trim().isNotEmpty)
        'promptsExportDirectory': domain.promptsExportDirectory,
      if (domain.activeBaselineSnapshotId != null &&
          domain.activeBaselineSnapshotId!.trim().isNotEmpty)
        'activeBaselineSnapshotId': domain.activeBaselineSnapshotId,
      if (domain.acknowledgedSpecDriftSignature != null &&
          domain.acknowledgedSpecDriftSignature!.trim().isNotEmpty)
        'acknowledgedSpecDriftSignature': domain.acknowledgedSpecDriftSignature,
    };

    final contractsDir = Directory('${dir.path}${sep}contracts');
    final inboundFile = File('${dir.path}${sep}inbound_endpoints.json');
    final outboundFile = File('${dir.path}${sep}outbound_mappings.json');
    final useCasesDir = Directory('${dir.path}${sep}use_cases');
    final frontendDir = Directory('${dir.path}${sep}frontend');
    final bridgeFile = File('${dir.path}${sep}front_nocode_bridge.json');
    final sysChatFile = File('${dir.path}${sep}systems_services_chat.json');
    final vosDir = Directory('${dir.path}${sep}value_objects');
    final snapshotsDir = Directory('${dir.path}${sep}iteration_snapshots');
    final envsDir = Directory('${dir.path}${sep}environments');
    final servicesDir = Directory('${dir.path}${sep}microservices');
    final configsDir = Directory('${dir.path}${sep}configurations');

    await Future.wait<void>([
      SpecStorageIo.writeJsonAtomicallyIfChanged(
        File('${dir.path}${sep}domain.json'),
        <String, Object?>{
          'format': domainFormat,
          'version': storageVersion,
          'data': metaPayload,
        },
        nextTmpId: () => _tmpCounter++,
      ),
      if (domain.contracts != null)
        _syncDomainContracts(contractsDir, domain.contracts!)
      else
        _clearContracts(contractsDir),
      if (domain.inboundEndpoints != null)
        SpecStorageIo.writeJsonAtomicallyIfChanged(
          inboundFile,
          <String, Object?>{
            'format': sectionFormat,
            'version': storageVersion,
            'data': domain.inboundEndpoints!.toJson(),
          },
          nextTmpId: () => _tmpCounter++,
        )
      else
        _deleteFileIfExists(inboundFile),
      if (domain.outboundMappings != null)
        SpecStorageIo.writeJsonAtomicallyIfChanged(
          outboundFile,
          <String, Object?>{
            'format': sectionFormat,
            'version': storageVersion,
            'data': domain.outboundMappings!.toJson(),
          },
          nextTmpId: () => _tmpCounter++,
        )
      else
        _deleteFileIfExists(outboundFile),
      if (domain.useCaseOrchestration != null &&
          !domain.useCaseOrchestration!.isEmpty)
        _syncUseCaseOrchestration(useCasesDir, domain.useCaseOrchestration!)
      else
        _clearUseCases(useCasesDir),
      if (domain.frontendDesign != null && domain.frontendDesign!.hasContent)
        _syncFrontendDesign(frontendDir, domain.frontendDesign!)
      else
        _clearFrontend(frontendDir),
      if (domain.frontNoCodeBridge != null &&
          domain.frontNoCodeBridge!.hasContent)
        SpecStorageIo.writeJsonAtomicallyIfChanged(
          bridgeFile,
          <String, Object?>{
            'format': sectionFormat,
            'version': storageVersion,
            'data': domain.frontNoCodeBridge!.toJson(),
          },
          nextTmpId: () => _tmpCounter++,
        )
      else
        _deleteFileIfExists(bridgeFile),
      if (domain.systemsServicesChat.isNotEmpty)
        _writeChatFile(sysChatFile, domain.systemsServicesChat)
      else
        _deleteFileIfExists(sysChatFile),
      _syncDomainValueObjects(
        vosDir,
        domain.valueObjects,
        domain.valueObjectsChat,
      ),
      if (domain.iterationSnapshots.isNotEmpty)
        _syncSplitEntities<DomainIterationSnapshot>(
          snapshotsDir,
          domain.iterationSnapshots,
          labelFor: (s) => 'v${s.iterationNumber} ${s.label}',
          idFor: (s) => s.id,
          toJson: (s) => s.toJson(),
          fallback: 'snapshot',
        )
      else
        _clearSplitSection(snapshotsDir),
      if (environments.isNotEmpty)
        _syncSplitEntities<LogicalEnvironment>(
          envsDir,
          environments,
          labelFor: (e) => e.environmentCode,
          idFor: (e) => e.id,
          toJson: (e) => e.toJson(),
          fallback: 'env',
        )
      else
        _clearSplitSection(envsDir),
      if (microservices.isNotEmpty)
        _syncSplitEntities<Microservice>(
          servicesDir,
          microservices,
          labelFor: (m) => m.serviceCode,
          idFor: (m) => m.id,
          toJson: (m) => m.toJson(),
          fallback: 'service',
        )
      else
        _clearSplitSection(servicesDir),
      if (configurations.isNotEmpty)
        _syncSplitEntities<ConfigurationEntry>(
          configsDir,
          configurations,
          labelFor: (c) => c.configKey,
          idFor: (c) => c.id,
          toJson: (c) => c.toJson(),
          fallback: 'config',
          separator: '_',
        )
      else
        _clearSplitSection(configsDir),
    ]);
  }

  // ---------------------------------------------------------------------------
  // Découpage des contrats, Use Cases, Frontend et Value Objects d'un domaine
  // ---------------------------------------------------------------------------

  Future<DomainContracts?> _loadDomainContracts(Directory dir) async {
    if (!await dir.exists()) return null;
    final sep = Platform.pathSeparator;
    final mainMap = await _readOptionalJsonMap(
      File('${dir.path}${sep}contracts.json'),
    );
    if (mainMap == null) return null;
    final mainPayload = mainMap['data'] is Map
        ? mainMap['data'] as Map
        : mainMap;

    final entriesDir = Directory('${dir.path}${sep}entries');
    final details = <String, dynamic>{};
    final objects = <String, dynamic>{};
    final chats = <String, dynamic>{};
    final domainLayers = <String, dynamic>{};
    final domainLayerChats = <String, dynamic>{};
    final businessRules = <String, dynamic>{};

    if (await entriesDir.exists()) {
      final files = await _listJsonFiles(entriesDir);
      final parsedEntries = await Future.wait<Map<dynamic, dynamic>?>(
        files.map(_readOptionalJsonMap),
      );
      for (final wrapper in parsedEntries) {
        if (wrapper == null) continue;
        final entry = wrapper['data'] is Map
            ? wrapper['data'] as Map
            : wrapper;
        final id = (entry['id'] as String?)?.trim() ?? '';
        if (id.isEmpty) continue;
        if (entry['details'] != null) details[id] = entry['details'];
        if (entry['object'] != null) objects[id] = entry['object'];
        if (entry['chat'] != null) chats[id] = entry['chat'];
        if (entry['domainLayer'] != null) {
          domainLayers[id] = entry['domainLayer'];
        }
        if (entry['domainLayerChat'] != null) {
          domainLayerChats[id] = entry['domainLayerChat'];
        }
        if (entry['businessRules'] != null) {
          businessRules[id] = entry['businessRules'];
        }
      }
    }

    return DomainContracts.fromJson(<String, dynamic>{
      'source': mainPayload['source'],
      'nodes': mainPayload['nodes'],
      if (mainPayload['removed'] != null) 'removed': mainPayload['removed'],
      'details': details,
      if (objects.isNotEmpty) 'objects': objects,
      if (chats.isNotEmpty) 'chats': chats,
      if (domainLayers.isNotEmpty) 'domainLayers': domainLayers,
      if (domainLayerChats.isNotEmpty) 'domainLayerChats': domainLayerChats,
      if (businessRules.isNotEmpty) 'businessRules': businessRules,
    });
  }

  Future<void> _syncDomainContracts(
    Directory dir,
    DomainContracts contracts,
  ) async {
    await dir.create(recursive: true);
    final sep = Platform.pathSeparator;
    final serialized = contracts.toJson();
    final entriesDir = Directory('${dir.path}${sep}entries');

    final details =
        (serialized['details'] as Map?) ?? const <String, Object?>{};
    final objects =
        (serialized['objects'] as Map?) ?? const <String, Object?>{};
    final chats = (serialized['chats'] as Map?) ?? const <String, Object?>{};
    final domainLayers =
        (serialized['domainLayers'] as Map?) ?? const <String, Object?>{};
    final domainLayerChats =
        (serialized['domainLayerChats'] as Map?) ?? const <String, Object?>{};
    final businessRules =
        (serialized['businessRules'] as Map?) ?? const <String, Object?>{};

    final nameById = <String, String>{};
    void collectNames(Object? rawNodes) {
      if (rawNodes is! List) return;
      for (final item in rawNodes) {
        if (item is! Map) continue;
        final id = item['id'];
        final name = item['name'];
        if (id is String && name is String) {
          nameById[id] = name;
        }
        collectNames(item['children']);
      }
    }

    collectNames(serialized['nodes']);
    collectNames(serialized['removed']);

    final allEntryIds = <String>{
      for (final k in details.keys) '$k',
      for (final k in objects.keys) '$k',
      for (final k in chats.keys) '$k',
      for (final k in domainLayers.keys) '$k',
      for (final k in domainLayerChats.keys) '$k',
      for (final k in businessRules.keys) '$k',
    }.toList()..sort();

    final paths = await SpecStoragePaths.files(
      entriesDir,
      reserved: const {'_order.json', 'chat.json'},
      formats: const {contractEntryFormat},
    );
    final fileMap = paths.assign(
      allEntryIds,
      idFor: (id) => id,
      baseFor: (id) => SpecStorageSlug.slugify(
        nameById[id] ?? id,
        fallback: 'entry',
        separator: '_',
      ),
      extension: '.json',
    );
    await SpecStorageIo.writeJsonAtomicallyIfChanged(
      File('${dir.path}${sep}contracts.json'),
      <String, Object?>{
        'format': contractsTreeFormat,
        'version': storageVersion,
        'data': <String, Object?>{
          'source': serialized['source'],
          'nodes': serialized['nodes'],
          if (serialized['removed'] != null) 'removed': serialized['removed'],
        },
      },
      nextTmpId: () => _tmpCounter++,
    );

    final writes = <Future<bool>>[
      for (final entry in fileMap.entries)
        SpecStorageIo.writeJsonAtomicallyIfChanged(
          File('${entriesDir.path}$sep${entry.key}'),
          <String, Object?>{
            'format': contractEntryFormat,
            'version': storageVersion,
            'data': <String, Object?>{
              'id': entry.value,
              if (details.containsKey(entry.value))
                'details': details[entry.value],
              if (objects.containsKey(entry.value))
                'object': objects[entry.value],
              if (domainLayers.containsKey(entry.value))
                'domainLayer': domainLayers[entry.value],
              if (businessRules.containsKey(entry.value))
                'businessRules': businessRules[entry.value],
              if (chats.containsKey(entry.value)) 'chat': chats[entry.value],
              if (domainLayerChats.containsKey(entry.value))
                'domainLayerChat': domainLayerChats[entry.value],
            },
          },
          nextTmpId: () => _tmpCounter++,
        ),
    ];

    await Future.wait(writes);
    await paths.prune(fileMap.keys.toSet());
  }

  Future<UseCaseOrchestrationSpec?> _loadUseCaseOrchestration(
    Directory dir,
  ) async {
    if (!await dir.exists()) return null;
    final sep = Platform.pathSeparator;
    final metaFuture = _readOptionalJsonMap(File('${dir.path}${sep}meta.json'));
    final itemsFuture = _loadSplitEntities<ApplicationUseCaseSpec>(
      Directory('${dir.path}${sep}items'),
      parseItem: ApplicationUseCaseSpec.fromJson,
      idOf: (u) => u.id,
    );
    final sagasFuture = _loadSplitEntities<OrchestrationSagaSpec>(
      Directory('${dir.path}${sep}sagas'),
      parseItem: OrchestrationSagaSpec.fromJson,
      idOf: (s) => s.id,
    );

    await Future.wait<Object?>([metaFuture, itemsFuture, sagasFuture]);
    final metaWrapper = await metaFuture;
    final meta = metaWrapper != null && metaWrapper['data'] is Map
        ? metaWrapper['data'] as Map
        : metaWrapper;
    final useCases = await itemsFuture;
    final sagas = await sagasFuture;

    final cartography = <BoundedContextUseCaseMap>[
      if (meta?['cartography'] is List)
        for (var i = 0; i < (meta!['cartography'] as List).length; i++)
          BoundedContextUseCaseMap.fromJson(
            (meta['cartography'] as List)[i],
            fallbackIndex: i,
          ),
    ];
    final chatMessages = <SpecChatMessage>[
      if (meta?['chatMessages'] is List)
        for (final msg in meta!['chatMessages'] as List)
          SpecChatMessage.fromJson(msg),
    ];

    if (cartography.isEmpty &&
        useCases.isEmpty &&
        sagas.isEmpty &&
        chatMessages.isEmpty) {
      return null;
    }

    final spec = UseCaseOrchestrationSpec(
      cartography: cartography,
      useCases: useCases,
      sagas: sagas,
      chatMessages: chatMessages,
    );
    spec.validate();
    return spec;
  }

  Future<void> _syncUseCaseOrchestration(
    Directory dir,
    UseCaseOrchestrationSpec spec,
  ) async {
    await dir.create(recursive: true);
    final sep = Platform.pathSeparator;
    final serialized = spec.toJson();
    final metaFile = File('${dir.path}${sep}meta.json');
    final itemsDir = Directory('${dir.path}${sep}items');
    final sagasDir = Directory('${dir.path}${sep}sagas');

    final hasMeta =
        spec.cartography.isNotEmpty || spec.chatMessages.isNotEmpty;

    await Future.wait<void>([
      if (hasMeta)
        SpecStorageIo.writeJsonAtomicallyIfChanged(
          metaFile,
          <String, Object?>{
            'format': sectionFormat,
            'version': storageVersion,
            'data': <String, Object?>{
              if (serialized['cartography'] != null)
                'cartography': serialized['cartography'],
              if (serialized['chatMessages'] != null)
                'chatMessages': serialized['chatMessages'],
            },
          },
          nextTmpId: () => _tmpCounter++,
        )
      else
        _deleteFileIfExists(metaFile),
      if (spec.useCases.isNotEmpty)
        _syncSplitEntities<ApplicationUseCaseSpec>(
          itemsDir,
          spec.useCases,
          labelFor: (u) => '${u.code} ${u.name}',
          idFor: (u) => u.id,
          toJson: (u) => u.toJson(),
          fallback: 'usecase',
        )
      else
        _clearSplitSection(itemsDir),
      if (spec.sagas.isNotEmpty)
        _syncSplitEntities<OrchestrationSagaSpec>(
          sagasDir,
          spec.sagas,
          labelFor: (s) => '${s.code} ${s.name}',
          idFor: (s) => s.id,
          toJson: (s) => s.toJson(),
          fallback: 'saga',
        )
      else
        _clearSplitSection(sagasDir),
    ]);
  }

  Future<FrontendDesignSpec?> _loadFrontendDesign(Directory dir) async {
    if (!await dir.exists()) return null;
    final sep = Platform.pathSeparator;
    final designFuture = _readOptionalJsonMap(
      File('${dir.path}${sep}design.json'),
    );
    final componentsFuture = _loadSplitEntities<FrontendUiComponentSpec>(
      Directory('${dir.path}${sep}components'),
      parseItem: FrontendUiComponentSpec.fromJson,
      idOf: (c) => c.id,
    );
    final screensFuture = _loadSplitEntities<FrontendScreenDesignSpec>(
      Directory('${dir.path}${sep}screens'),
      parseItem: FrontendScreenDesignSpec.fromJson,
      idOf: (s) => s.id,
    );

    await Future.wait<Object?>([designFuture, componentsFuture, screensFuture]);
    final designWrapper = await designFuture;
    final design = designWrapper != null && designWrapper['data'] is Map
        ? designWrapper['data'] as Map
        : designWrapper;
    final components = await componentsFuture;
    final screens = await screensFuture;

    final tokens = design?['tokens'] == null
        ? FrontendDesignTokensSpec.empty
        : FrontendDesignTokensSpec.fromJson(design!['tokens']);
    final navigation = design?['navigation'] == null
        ? FrontendNavigationSpec.empty
        : FrontendNavigationSpec.fromJson(design!['navigation']);

    List<SpecChatMessage> parseChat(Object? raw) => <SpecChatMessage>[
      if (raw is List)
        for (final msg in raw)
          if (msg is Map) SpecChatMessage.fromJson(msg),
    ];

    final spec = FrontendDesignSpec(
      tokens: tokens,
      components: components,
      screens: screens,
      navigation: navigation,
      designSystemChat: parseChat(design?['designSystemChat']),
      screensChat: parseChat(design?['screensChat']),
      navigationChat: parseChat(design?['navigationChat']),
    );
    if (!spec.hasContent) return null;
    spec.validate();
    return spec;
  }

  Future<void> _syncFrontendDesign(
    Directory dir,
    FrontendDesignSpec spec,
  ) async {
    await dir.create(recursive: true);
    final sep = Platform.pathSeparator;
    final designFile = File('${dir.path}${sep}design.json');
    final componentsDir = Directory('${dir.path}${sep}components');
    final screensDir = Directory('${dir.path}${sep}screens');

    final hasDesignMeta =
        spec.tokens.hasContent ||
        spec.navigation.hasContent ||
        spec.designSystemChat.isNotEmpty ||
        spec.screensChat.isNotEmpty ||
        spec.navigationChat.isNotEmpty;

    await Future.wait<void>([
      if (hasDesignMeta)
        SpecStorageIo.writeJsonAtomicallyIfChanged(
          designFile,
          <String, Object?>{
            'format': sectionFormat,
            'version': storageVersion,
            'data': <String, Object?>{
              if (spec.tokens.hasContent) 'tokens': spec.tokens.toJson(),
              if (spec.navigation.hasContent)
                'navigation': spec.navigation.toJson(),
              if (spec.designSystemChat.isNotEmpty)
                'designSystemChat': [
                  for (final m in spec.designSystemChat) m.toJson(),
                ],
              if (spec.screensChat.isNotEmpty)
                'screensChat': [for (final m in spec.screensChat) m.toJson()],
              if (spec.navigationChat.isNotEmpty)
                'navigationChat': [
                  for (final m in spec.navigationChat) m.toJson(),
                ],
            },
          },
          nextTmpId: () => _tmpCounter++,
        )
      else
        _deleteFileIfExists(designFile),
      if (spec.components.isNotEmpty)
        _syncSplitEntities<FrontendUiComponentSpec>(
          componentsDir,
          spec.components,
          labelFor: (c) => c.technicalName,
          idFor: (c) => c.id,
          toJson: (c) => c.toJson(),
          fallback: 'component',
          separator: '_',
        )
      else
        _clearSplitSection(componentsDir),
      if (spec.screens.isNotEmpty)
        _syncSplitEntities<FrontendScreenDesignSpec>(
          screensDir,
          spec.screens,
          labelFor: (s) => s.technicalName,
          idFor: (s) => s.id,
          toJson: (s) => s.toJson(),
          fallback: 'screen',
          separator: '_',
        )
      else
        _clearSplitSection(screensDir),
    ]);
  }

  Future<void> _syncDomainValueObjects(
    Directory dir,
    List<ValueObjectSpec> vos,
    List<SpecChatMessage> chat,
  ) async {
    final chatFile = File('${dir.path}${Platform.pathSeparator}chat.json');
    await Future.wait<void>([
      _syncSplitEntities<ValueObjectSpec>(
        dir,
        vos,
        labelFor: (v) => v.technicalName,
        idFor: (v) => v.id,
        toJson: (v) => v.toJson(),
        fallback: 'vo',
        separator: '_',
      ),
      if (chat.isNotEmpty)
        _writeChatFile(chatFile, chat)
      else
        _deleteFileIfExists(chatFile),
    ]);
  }

  // ---------------------------------------------------------------------------
  // Utilitaires génériques de fichiers découpés & ordonnancement
  // ---------------------------------------------------------------------------

  Future<List<File>> _listJsonFiles(Directory dir) async {
    if (!await dir.exists()) return const <File>[];
    final files = <File>[];
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is! File) continue;
      final name = SpecStorageIo.fileNameOf(entity.path);
      if (name.contains('.tmp.') ||
          name == '_order.json' ||
          name == 'chat.json' ||
          !name.toLowerCase().endsWith('.json')) {
        continue;
      }
      files.add(entity);
    }
    files.sort(
      (a, b) => SpecStorageIo.fileNameOf(
        a.path,
      ).toLowerCase().compareTo(SpecStorageIo.fileNameOf(b.path).toLowerCase()),
    );
    return files;
  }

  Future<List<T>> _loadSplitEntities<T>(
    Directory dir, {
    required T Function(Object? raw) parseItem,
    required String Function(T item) idOf,
  }) async {
    final files = await _listJsonFiles(dir);
    if (files.isEmpty) return const [];
    final parsed = await Future.wait<T>(
      files.map((file) async {
        final decoded = await SpecStorageReader.readJson(file);
        final payload = (decoded is Map && decoded['data'] is Map)
            ? decoded['data']
            : decoded;
        return SpecStorageReader.parse(file, () => parseItem(payload));
      }),
    );
    return _orderByOrderJson<T>(dir, parsed, idOf: idOf);
  }

  Future<List<T>> _orderByOrderJson<T>(
    Directory dir,
    List<T> items, {
    required String Function(T item) idOf,
  }) async {
    if (items.length <= 1 || !await dir.exists()) return items;
    final orderFile = File('${dir.path}${Platform.pathSeparator}_order.json');
    if (!await orderFile.exists()) return items;
    try {
      final rawOrder = await SpecStorageReader.readJson(orderFile);
      final ids = rawOrder is Map ? rawOrder['ids'] : null;
      if (ids is! List) return items;
      final byId = <String, T>{for (final item in items) idOf(item): item};
      final ordered = <T>[];
      final placed = <String>{};
      for (final rawId in ids) {
        if (rawId is! String) continue;
        final item = byId[rawId];
        if (item != null && placed.add(rawId)) {
          ordered.add(item);
        }
      }
      for (final item in items) {
        if (placed.add(idOf(item))) {
          ordered.add(item);
        }
      }
      return ordered;
    } catch (_) {
      return items;
    }
  }

  Future<void> _syncSplitEntities<T>(
    Directory dir,
    List<T> items, {
    required String Function(T item) labelFor,
    required String Function(T item) idFor,
    required Map<String, Object?> Function(T item) toJson,
    required String fallback,
    String separator = '-',
    bool alwaysWriteOrder = false,
  }) async {
    final paths = await SpecStoragePaths.files(
      dir,
      reserved: const {'_order.json', 'chat.json'},
      formats: const {sectionFormat},
    );
    final fileMap = paths.assign(
      items,
      idFor: idFor,
      baseFor: (item) => SpecStorageSlug.slugify(
        labelFor(item),
        fallback: fallback,
        separator: separator,
      ),
      extension: '.json',
    );

    final writes = <Future<bool>>[];
    final orderFile = File('${dir.path}${Platform.pathSeparator}_order.json');
    if (items.isNotEmpty || alwaysWriteOrder) {
      writes.add(
        SpecStorageIo.writeJsonAtomicallyIfChanged(
          orderFile,
          <String, Object?>{
            'format': orderFormat,
            'version': storageVersion,
            'ids': [for (final item in items) idFor(item)],
          },
          nextTmpId: () => _tmpCounter++,
        ),
      );
    }

    for (final entry in fileMap.entries) {
      writes.add(
        SpecStorageIo.writeJsonAtomicallyIfChanged(
          File('${dir.path}${Platform.pathSeparator}${entry.key}'),
          <String, Object?>{
            'format': sectionFormat,
            'version': storageVersion,
            'data': toJson(entry.value),
          },
          nextTmpId: () => _tmpCounter++,
        ),
      );
    }

    if (writes.isNotEmpty) {
      await Future.wait(writes);
    }
    await paths.prune(fileMap.keys.toSet());
    if (items.isEmpty && !alwaysWriteOrder) {
      await _deleteFileIfExists(orderFile);
    }
  }

  Future<List<T>> _loadListSection<T>(
    File file,
    T Function(Object? raw) parseItem,
  ) async {
    final map = await _readOptionalJsonMap(file);
    final items = map?['items'];
    if (items is! List) return <T>[];
    return List<T>.unmodifiable([for (final item in items) parseItem(item)]);
  }

  Future<void> _syncListSection<T>(
    File file,
    List<T> items,
    Map<String, Object?> Function(T item) toJson,
  ) async {
    if (items.isEmpty) {
      await _deleteFileIfExists(file);
      return;
    }
    await SpecStorageIo.writeJsonAtomicallyIfChanged(
      file,
      <String, Object?>{
        'format': sectionFormat,
        'version': storageVersion,
        'items': [for (final item in items) toJson(item)],
      },
      nextTmpId: () => _tmpCounter++,
    );
  }

  Future<List<SpecChatMessage>> _loadChatFile(File file) async {
    final map = await _readOptionalJsonMap(file);
    final items = map?['items'];
    if (items is! List) return const <SpecChatMessage>[];
    return List<SpecChatMessage>.unmodifiable([
      for (final item in items)
        if (item is Map)
          SpecChatMessage.fromJson(Map<String, Object?>.from(item)),
    ]);
  }

  Future<void> _writeChatFile(File file, List<SpecChatMessage> messages) =>
      SpecStorageIo.writeJsonAtomicallyIfChanged(
        file,
        <String, Object?>{
          'format': sectionFormat,
          'version': storageVersion,
          'items': [for (final msg in messages) msg.toJson()],
        },
        nextTmpId: () => _tmpCounter++,
      );

  Future<Map<dynamic, dynamic>?> _readOptionalJsonMap(File file) async {
    if (!await file.exists()) return null;
    final raw = await SpecStorageReader.readJson(file);
    return raw is Map ? raw : null;
  }

  Future<void> _deleteFileIfExists(File file) async {
    if (await file.exists()) {
      try {
        await file.delete();
      } catch (_) {}
    }
  }

  Future<void> _clearSplitSection(
    Directory dir, {
    String format = sectionFormat,
  }) async {
    final paths = await SpecStoragePaths.files(
      dir,
      reserved: const {'_order.json', 'chat.json'},
      formats: {format},
    );
    await paths.prune({});
    final order = File('${dir.path}${Platform.pathSeparator}_order.json');
    if (await order.exists()) await order.delete();
    await _removeEmptySection(dir);
  }

  Future<void> _clearContracts(Directory dir) => _clearCompositeSection(
    dir,
    ['entries'],
    ['contracts.json'],
    format: contractEntryFormat,
  );

  Future<void> _clearUseCases(Directory dir) =>
      _clearCompositeSection(dir, ['items', 'sagas'], ['meta.json']);

  Future<void> _clearFrontend(Directory dir) =>
      _clearCompositeSection(dir, ['components', 'screens'], ['design.json']);

  Future<void> _clearCompositeSection(
    Directory dir,
    List<String> sections,
    List<String> files, {
    String format = sectionFormat,
  }) async {
    final sep = Platform.pathSeparator;
    await Future.wait([
      for (final section in sections)
        _clearSplitSection(Directory('${dir.path}$sep$section'), format: format),
    ]);
    await Future.wait([
      for (final name in files) _deleteFileIfExists(File('${dir.path}$sep$name')),
    ]);
    await _removeEmptySection(dir);
  }

  Future<void> _removeEmptySection(Directory dir) async {
    if (await dir.exists() && await dir.list(followLinks: false).isEmpty) {
      await dir.delete();
    }
  }
}
