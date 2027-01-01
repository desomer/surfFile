/// Générateur du **Dossier technique** complet consolidant l'ensemble des étapes
/// de l'espace Design ([TechnicalDossierExporter], [TechnicalDossierDocument],
/// [TechnicalDossierSection], [TechnicalDossierGroup]).
///
/// Couvre toutes les étapes de Design dans leur ordre canonique :
/// 1. Domaines applicatifs & Environnements
/// 2. Applicatifs & Capabilities
/// 3. Décisions d'architecture (ADR MADR)
/// 4. Urbanisation & Context Map — Capability Map, Context Map & Modèle C4 (diagrammes Mermaid)
/// 5. Modèles & Contrats (DSL, Couche Domain Hexagonale 8 volets & RG)
/// 6. Catalogue des Value Objects (Shared Kernel & Domaine)
/// 7. Mapping sortant (ACL, ports sortants & résilience)
/// 8. Cas d'usage & Orchestration (CQRS & Sagas Mermaid)
/// 9. Points d'entrée entrants (API REST OpenAPI & AsyncAPI)
/// 10. Adaptateurs d'infrastructure & Stacks cibles
/// 11. Conception Frontend (Design System, Composants UI, Écrans & Navigation)
library;

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:super_schema_dsl/super_schema_dsl.dart';

import '../../models/architecture_decision_record.dart';
import '../../models/build_tech_stack_profile.dart';
import '../../models/business_object_spec.dart';
import '../../models/business_rule_spec.dart';
import '../../models/domain_catalog.dart';
import '../../models/domain_contracts.dart';
import '../../models/domain_inbound_endpoints.dart';
import '../../models/domain_iteration_snapshot.dart';
import '../../models/spec_forge_project.dart';
import '../../models/usecase_orchestration_spec.dart';
import '../../models/value_object_spec.dart';
import '../spec_storage_slug.dart';
import 'adr_markdown_exporter.dart';
import 'context_map_markdown_exporter.dart';
import 'openspec_sdd_exporter.dart';
import 'outbound_acl_exporter.dart';

/// Volet de l'espace Design auquel appartient une étape du dossier technique.
enum TechnicalDossierGroup {
  /// Urbanisme, domaines, applicatifs, ADR et Context Map / C4.
  urbanArchitecture('Urbanisme & Architecture'),

  /// Modèles, Value Objects, ACL, Use Cases/Sagas, Inbound et Infrastructure.
  backendDesign('Conception Backend'),

  /// Écrans, Navigation, Guards et Design System Frontend.
  frontendDesign('Conception Frontend');

  const TechnicalDossierGroup(this.label);

  /// Libellé affiché dans le sommaire latéral.
  final String label;
}

/// Section correspondant à une étape de Design dans le [TechnicalDossierDocument].
@immutable
class TechnicalDossierSection {
  /// Crée une section immuable du dossier technique.
  const TechnicalDossierSection({
    required this.id,
    required this.stepNumber,
    required this.title,
    required this.group,
    required this.itemCount,
    required this.badge,
    required this.markdown,
  });

  /// Identifiant stable aligné sur les entrées de Concevoir et d’Architecture du SI.
  final String id;

  /// Numéro d'ordre de l'étape dans le dossier (`1..11`).
  final int stepNumber;

  /// Titre lisible de l'étape de Design.
  final String title;

  /// Groupe Design de rattachement.
  final TechnicalDossierGroup group;

  /// Nombre d'éléments recensés dans cette étape (`0` si non renseignée).
  final int itemCount;

  /// Badge compact affiché dans la navigation (ex. `3`, `7 UC · 1 Saga`).
  final String badge;

  /// Contenu Markdown complet de cette étape.
  final String markdown;
}

/// Dossier technique consolidé reprenant l'ensemble des étapes de Design.
@immutable
class TechnicalDossierDocument {
  /// Crée un dossier technique immuable.
  TechnicalDossierDocument({
    required this.title,
    required this.scopeLabel,
    required List<FunctionalDomain> domains,
    required List<TechnicalDossierSection> sections,
    required this.fullMarkdown,
    required this.generatedAt,
    this.snapshot,
  }) : domains = List<FunctionalDomain>.unmodifiable(domains),
       sections = List<TechnicalDossierSection>.unmodifiable(sections);

  /// Titre principal du dossier technique.
  final String title;

  /// Libellé lisible de la portée (`Domaine · Service` ou `Workspace complet`).
  final String scopeLabel;

  /// Domaines applicatifs couverts.
  final List<FunctionalDomain> domains;

  /// Sections ordonnées correspondant aux étapes de Design.
  final List<TechnicalDossierSection> sections;

  /// Document Markdown complet unifiant toutes les étapes.
  final String fullMarkdown;

  /// Horodatage UTC de génération.
  final DateTime generatedAt;

  /// Jalon d'itération figé ayant servi à générer ce dossier (`null` = état courant).
  final DomainIterationSnapshot? snapshot;

  /// Nombre d'étapes renseignées (ayant au moins un artefact).
  int get populatedStepsCount => sections.where((s) => s.itemCount > 0).length;
}

/// Génère et exporte le **Dossier technique** consolidant toutes les étapes de Design.
abstract final class TechnicalDossierExporter {
  /// Construit le [TechnicalDossierDocument] pour [domain] (ou pour tout
  /// [catalog] si [scope] vaut [OpenSpecScope.workspace]).
  ///
  /// Lorsque [snapshot] est fourni (avec [scope] égal à [OpenSpecScope.domain]),
  /// les sections Modèles & Contrats, Value Objects, Cas d'usage & Sagas ainsi
  /// que la stack / persistance d'infrastructure reflètent exactement l'état
  /// figé de ce jalon d'itération.
  static TechnicalDossierDocument buildDossier({
    required FunctionalDomain domain,
    DomainCatalog? catalog,
    AdrCatalog? adrCatalog,
    SpecForgeProject? activeProject,
    OpenSpecScope scope = OpenSpecScope.domain,
    Microservice? selectedService,
    DomainIterationSnapshot? snapshot,
    DateTime? generatedAt,
  }) {
    final now = (generatedAt ?? DateTime.now()).toUtc();
    final effectiveCatalog = catalog ?? DomainCatalog.empty;
    final scopedDomains =
        scope == OpenSpecScope.workspace && effectiveCatalog.domains.isNotEmpty
        ? effectiveCatalog.domains
        : <FunctionalDomain>[domain];
    final effectiveService =
        scope == OpenSpecScope.domain ? selectedService : null;
    final effectiveServiceId = effectiveService?.id;
    final effectiveSnapshot = scope == OpenSpecScope.domain ? snapshot : null;

    final baseScopeLabel = scope == OpenSpecScope.workspace
        ? 'Workspace complet (${scopedDomains.length} domaine(s))'
        : (effectiveService != null
              ? '${domain.name} › ${effectiveService.name}'
              : '${domain.name} (${domain.domainCode})');
    final scopeLabel = effectiveSnapshot != null
        ? '$baseScopeLabel · Jalon #${effectiveSnapshot.iterationNumber} — ${effectiveSnapshot.label}'
        : baseScopeLabel;

    final title = activeProject != null && activeProject.name.trim().isNotEmpty
        ? 'Dossier technique — ${activeProject.name.trim()}'
        : 'Dossier technique — ${scope == OpenSpecScope.workspace ? 'Workspace' : domain.name}';

    final sections = <TechnicalDossierSection>[
      _buildDomainsAndEnvsSection(
        scopedDomains: scopedDomains,
        catalog: effectiveCatalog,
        selectedService: effectiveService,
        snapshot: effectiveSnapshot,
      ),
      _buildSystemsServicesSection(
        scopedDomains: scopedDomains,
        catalog: effectiveCatalog,
        selectedService: effectiveService,
      ),
      _buildAdrSection(
        scopedDomains: scopedDomains,
        catalog: effectiveCatalog,
        adrCatalog: adrCatalog,
      ),
      _buildContextMapC4Section(
        scopedDomains: scopedDomains,
        catalog: effectiveCatalog,
        workspaceTitle: activeProject?.name ?? domain.name,
      ),
      _buildModelsContractsSection(
        scopedDomains: scopedDomains,
        catalog: effectiveCatalog,
        serviceId: effectiveServiceId,
        snapshot: effectiveSnapshot,
      ),
      _buildValueObjectsSection(
        scopedDomains: scopedDomains,
        catalog: effectiveCatalog,
        serviceId: effectiveServiceId,
        snapshot: effectiveSnapshot,
      ),
      _buildOutboundMappingSection(
        scopedDomains: scopedDomains,
        catalog: effectiveCatalog,
        serviceId: effectiveServiceId,
      ),
      _buildUseCaseOrchestrationSection(
        scopedDomains: scopedDomains,
        serviceId: effectiveServiceId,
        snapshot: effectiveSnapshot,
      ),
      _buildInboundEntryPointsSection(
        scopedDomains: scopedDomains,
        serviceId: effectiveServiceId,
      ),
      _buildInfrastructureSection(
        scopedDomains: scopedDomains,
        catalog: effectiveCatalog,
        selectedService: effectiveService,
        serviceId: effectiveServiceId,
        snapshot: effectiveSnapshot,
      ),
      _buildFrontendDesignSection(scopedDomains: scopedDomains),
    ];

    final full = StringBuffer()
      ..writeln('# $title')
      ..writeln()
      ..writeln('> Généré par **SuperSpecForge** · `${now.toIso8601String()}`')
      ..writeln('- **Périmètre** : $scopeLabel');
    if (effectiveSnapshot != null) {
      full.writeln(
        '- **Jalon figé** : **Itération #${effectiveSnapshot.iterationNumber} — ${effectiveSnapshot.label}** (`${effectiveSnapshot.createdAt.toUtc().toIso8601String()}`)',
      );
      if (effectiveSnapshot.notes.trim().isNotEmpty) {
        full.writeln(
          '- **Notes du jalon** : ${effectiveSnapshot.notes.trim()}',
        );
      }
    }
    if (activeProject != null) {
      full
        ..writeln('- **Projet** : ${activeProject.name}')
        ..writeln(
          '- **Feature active** : `${activeProject.activeFeature.displayLabel}`',
        );
    }
    full.writeln(
      '- **Couverture Design** : ${sections.where((s) => s.itemCount > 0).length}/${sections.length} étapes renseignées',
    );
    if (effectiveSnapshot != null) {
      full
        ..writeln()
        ..writeln(
          '> **Périmètre du jalon** : Les étapes *Modèles & Contrats*, *Value Objects*, *Cas d’usage & Sagas* et *Stack / Persistance* reflètent l’état figé du jalon **Itération #${effectiveSnapshot.iterationNumber}**. Les volets transverses (Environnements, Applicatifs, ADR, Context Map / C4, Inbound/Outbound, Frontend) reflètent le catalogue Design du domaine.',
        );
    }
    full
      ..writeln()
      ..writeln('## Sommaire des étapes de Design')
      ..writeln()
      ..writeln('| # | Volet | Étape de Design | Contenu |')
      ..writeln('| ---: | :--- | :--- | :--- |');

    for (final s in sections) {
      full.writeln(
        '| ${s.stepNumber} | ${s.group.label} | ${s.title} | ${s.badge} |',
      );
    }

    for (final s in sections) {
      full
        ..writeln()
        ..writeln('---')
        ..writeln()
        ..writeln(s.markdown.trimRight());
    }

    return TechnicalDossierDocument(
      title: title,
      scopeLabel: scopeLabel,
      domains: scopedDomains,
      sections: sections,
      fullMarkdown: '${full.toString().trimRight()}\n',
      generatedAt: now,
      snapshot: effectiveSnapshot,
    );
  }

  /// Nom de fichier Markdown par défaut pour [dossier].
  static String defaultMarkdownFileName(
    FunctionalDomain domain, {
    OpenSpecScope scope = OpenSpecScope.domain,
    Microservice? selectedService,
    DomainIterationSnapshot? snapshot,
  }) {
    if (scope == OpenSpecScope.workspace) {
      return 'dossier-technique-workspace.md';
    }
    final domainSlug = SpecStorageSlug.slugify(
      domain.domainCode,
      fallback: 'domain',
    );
    final iterSuffix = snapshot != null
        ? '-iter-${snapshot.iterationNumber}'
        : '';
    if (selectedService != null) {
      final svcSlug = SpecStorageSlug.slugify(
        selectedService.serviceCode,
        fallback: 'service',
      );
      return 'dossier-technique-$domainSlug-$svcSlug$iterSuffix.md';
    }
    return 'dossier-technique-$domainSlug$iterSuffix.md';
  }

  /// Exporte [dossier] au format Markdown dans [outputDirectory].
  static Future<File> exportMarkdownToDirectory({
    required TechnicalDossierDocument dossier,
    required FunctionalDomain domain,
    required Directory outputDirectory,
    OpenSpecScope scope = OpenSpecScope.domain,
    Microservice? selectedService,
    DomainIterationSnapshot? snapshot,
  }) async {
    await outputDirectory.create(recursive: true);
    final fileName = defaultMarkdownFileName(
      domain,
      scope: scope,
      selectedService: selectedService,
      snapshot: snapshot ?? dossier.snapshot,
    );
    final file = File(
      '${outputDirectory.path}${Platform.pathSeparator}$fileName',
    );
    await file.writeAsString(dossier.fullMarkdown, flush: true);
    return file;
  }

  // ---------------------------------------------------------------------------
  // 1. Gestion des domaines applicatifs & Environnements
  // ---------------------------------------------------------------------------
  static TechnicalDossierSection _buildDomainsAndEnvsSection({
    required List<FunctionalDomain> scopedDomains,
    required DomainCatalog catalog,
    Microservice? selectedService,
    DomainIterationSnapshot? snapshot,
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

    final b = StringBuffer()
      ..writeln('## 1. Domaines applicatifs & Environnements')
      ..writeln()
      ..writeln('### Domaines applicatifs (${scopedDomains.length})');

    for (final d in scopedDomains) {
      final stack = _resolveTechStack(
        d,
        catalog,
        service: selectedService,
        preferredStackId: snapshot?.techStackId,
      );
      final desc = d.description.trim().isNotEmpty
          ? ' — ${d.description.trim()}'
          : '';
      b.writeln(
        '- **${d.name}** (`${d.domainCode}` · ${d.isActive ? 'Actif' : 'Inactif'}${stack != null ? ' · Stack: ${stack.name}' : ''})$desc',
      );
      if (snapshot != null) {
        b.writeln(
          '  - Jalon consulté : **Itération #${snapshot.iterationNumber}** (${snapshot.label})',
        );
      } else if (d.activeBaselineSnapshot != null) {
        final snap = d.activeBaselineSnapshot!;
        b.writeln(
          '  - Jalon actif : **Itération ${snap.iterationNumber}** (${snap.label})',
        );
      }
    }

    b
      ..writeln()
      ..writeln('### Environnements logiques (${envs.length})');
    if (envs.isEmpty) {
      b.writeln('_Aucun environnement logique configuré._');
    } else {
      b
        ..writeln('| Code | Nom | Domaine | Statut | Description |')
        ..writeln('| :--- | :--- | :--- | :--- | :--- |');
      for (final env in envs) {
        final domCode =
            scopedDomains
                .where((d) => d.id == env.domainId)
                .firstOrNull
                ?.domainCode ??
            env.domainId;
        b.writeln(
          '| `${env.environmentCode}` | ${_md(env.name)} | `$domCode` | `${env.status.name}` | ${_md(env.description.isEmpty ? '—' : env.description)} |',
        );
      }
    }

    b
      ..writeln()
      ..writeln('### Variables & Configurations (${configs.length})')
      ..writeln('> Les secrets sont masqués (`[SECRET]`) et ne sont jamais exportés.');
    if (configs.isEmpty) {
      b.writeln('_Aucune clé de configuration déclarée._');
    } else {
      b
        ..writeln('| Environnement | Clé | Type | Valeur | Description |')
        ..writeln('| :--- | :--- | :--- | :--- | :--- |');
      for (final cfg in configs) {
        final envCode =
            envs
                .where((e) => e.id == cfg.environmentId)
                .firstOrNull
                ?.environmentCode ??
            cfg.environmentId;
        final val = cfg.entryType == ConfigurationEntryType.secret
            ? '`[SECRET]`'
            : '`${cfg.plainValue ?? ''}`';
        b.writeln(
          '| `$envCode` | `${cfg.configKey}` | `${cfg.entryType.name}` | $val | ${_md(cfg.description.isEmpty ? '—' : cfg.description)} |',
        );
      }
    }

    final count = scopedDomains.length + envs.length + configs.length;
    return TechnicalDossierSection(
      id: 'domain_management',
      stepNumber: 1,
      title: 'Domaines applicatifs & Environnements',
      group: TechnicalDossierGroup.urbanArchitecture,
      itemCount: count,
      badge: '${scopedDomains.length} dom. · ${envs.length} env.',
      markdown: '${b.toString().trimRight()}\n',
    );
  }

  // ---------------------------------------------------------------------------
  // 2. Applicatifs & Capabilities
  // ---------------------------------------------------------------------------
  static TechnicalDossierSection _buildSystemsServicesSection({
    required List<FunctionalDomain> scopedDomains,
    required DomainCatalog catalog,
    Microservice? selectedService,
  }) {
    final domainIds = <String>{for (final d in scopedDomains) d.id};
    final services = selectedService != null
        ? <Microservice>[selectedService]
        : catalog.microservices
              .where((m) => domainIds.contains(m.domainId))
              .toList(growable: false);

    final b = StringBuffer()
      ..writeln('## 2. Applicatifs & Capabilities')
      ..writeln();

    if (services.isEmpty) {
      b.writeln('_Aucun applicatif recensé sur ce périmètre._');
    } else {
      b
        ..writeln('| Code | Nom | Catégorie | Stack | Éditeur | Capabilities |')
        ..writeln('| :--- | :--- | :--- | :--- | :--- | ---: |');
      for (final svc in services) {
        final stack = svc.techStackId == null
            ? null
            : catalog.techStacks
                  .where((s) => s.id == svc.techStackId)
                  .firstOrNull;
        b.writeln(
          '| `${svc.serviceCode}` | **${_md(svc.name)}** | ${svc.kind.label} | '
          '${_md(stack?.name ?? '—')} | ${_md(svc.vendor.isEmpty ? 'Interne' : svc.vendor)} | '
          '${svc.capabilities.length} |',
        );
      }
      for (final svc in services) {
        if (svc.description.trim().isEmpty && svc.capabilities.isEmpty) continue;
        b
          ..writeln()
          ..writeln('### ${svc.name} (`${svc.serviceCode}` · ${svc.kind.shortLabel})');
        if (svc.description.trim().isNotEmpty) {
          b.writeln(svc.description.trim());
        }
        for (final cap in svc.capabilities) {
          b.writeln(
            '- **${cap.code} · ${cap.name}**${cap.description.trim().isNotEmpty ? ' — ${cap.description.trim()}' : ''}',
          );
          for (final sub in cap.subCapabilities) {
            b.writeln(
              '  - `${sub.code}` ${sub.name}${sub.description.trim().isNotEmpty ? ' — ${sub.description.trim()}' : ''}',
            );
          }
        }
      }
    }

    return TechnicalDossierSection(
      id: 'systems_services',
      stepNumber: 2,
      title: 'Applicatifs & Capabilities',
      group: TechnicalDossierGroup.urbanArchitecture,
      itemCount: services.length,
      badge: '${services.length} app.',
      markdown: '${b.toString().trimRight()}\n',
    );
  }

  // ---------------------------------------------------------------------------
  // 3. Décisions d'architecture (ADR)
  // ---------------------------------------------------------------------------
  static TechnicalDossierSection _buildAdrSection({
    required List<FunctionalDomain> scopedDomains,
    required DomainCatalog catalog,
    AdrCatalog? adrCatalog,
  }) {
    final domainIds = <String>{for (final d in scopedDomains) d.id};
    final adrs = (adrCatalog?.records ?? const <ArchitectureDecisionRecord>[])
        .where(
          (adr) =>
              adr.scope == AdrScope.workspace ||
              (adr.scope == AdrScope.domain &&
                  adr.domainId != null &&
                  domainIds.contains(adr.domainId)),
        )
        .toList(growable: false);

    final accepted = adrs.where((a) => a.status == AdrStatus.accepted).length;
    final b = StringBuffer()
      ..writeln('## 3. Décisions d’architecture (ADR)')
      ..writeln();

    if (adrs.isEmpty) {
      b.writeln('_Aucun ADR enregistré pour ce périmètre._');
    } else {
      b
        ..writeln('| Code | Titre | Statut | Nature | Portée |')
        ..writeln('| :--- | :--- | :--- | :--- | :--- |');
      for (final adr in adrs) {
        b.writeln(
          '| `${adr.code}` | ${_md(adr.title)} | ${adr.status.label} | ${adr.kind.label} | ${adr.scope.label} |',
        );
      }
      for (final adr in adrs) {
        final formatted = AdrMarkdownExporter.formatAdrMarkdown(
          adr,
          domainCatalog: catalog,
          adrCatalog: adrCatalog,
        );
        // Abaisse d'un niveau les titres H1/H2 de la fiche ADR pour s'intégrer au dossier.
        final shifted = formatted
            .split('\n')
            .map((line) {
              if (line.startsWith('### ')) return '##### ${line.substring(4)}';
              if (line.startsWith('## ')) return '#### ${line.substring(3)}';
              if (line.startsWith('# ')) return '### ${line.substring(2)}';
              return line;
            })
            .join('\n');
        b
          ..writeln()
          ..writeln(shifted.trimRight());
      }
    }

    return TechnicalDossierSection(
      id: 'architecture_decisions',
      stepNumber: 3,
      title: 'Décisions d’architecture (ADR)',
      group: TechnicalDossierGroup.urbanArchitecture,
      itemCount: adrs.length,
      badge: accepted > 0 ? '${adrs.length} ADR · $accepted acc.' : '${adrs.length} ADR',
      markdown: '${b.toString().trimRight()}\n',
    );
  }

  // ---------------------------------------------------------------------------
  // 4. Urbanisation & Context Map
  // ---------------------------------------------------------------------------
  static TechnicalDossierSection _buildContextMapC4Section({
    required List<FunctionalDomain> scopedDomains,
    required DomainCatalog catalog,
    required String workspaceTitle,
  }) {
    final total =
        catalog.enterpriseCapabilities.length +
        catalog.boundedContexts.length +
        catalog.contextMapRelations.length +
        catalog.c4Architecture.containers.length;

    final b = StringBuffer()
      ..writeln('## 4. Urbanisation & Context Map (Capability Map, Context Map & C4)')
      ..writeln();

    if (total == 0) {
      b.writeln(
        '_Aucune cartographie Capability Map, Bounded Context, Context Map DDD ou C4 définie._',
      );
    } else {
      final raw = ContextMapMarkdownExporter.exportFullDossier(
        catalog,
        workspaceTitle: workspaceTitle,
      );
      // Retire l'en-tête H1 de exportFullDossier et abaisse les sous-titres d'un niveau.
      final lines = raw.split('\n');
      final shifted = lines
          .skipWhile((l) => l.startsWith('# ') || l.trim().isEmpty)
          .map((line) {
            if (line.startsWith('### ')) return '#### ${line.substring(4)}';
            if (line.startsWith('## ')) return '### ${line.substring(3)}';
            return line;
          })
          .join('\n');
      b.writeln(shifted.trimRight());
    }

    return TechnicalDossierSection(
      id: 'context_map',
      stepNumber: 4,
      title: 'Urbanisation & Context Map',
      group: TechnicalDossierGroup.urbanArchitecture,
      itemCount: total,
      badge:
          '${catalog.boundedContexts.length} BC · ${catalog.c4Architecture.containers.length} C4',
      markdown: '${b.toString().trimRight()}\n',
    );
  }

  // ---------------------------------------------------------------------------
  // 5. Modèles & Contrats (Couche Domain & Règles métier)
  // ---------------------------------------------------------------------------
  static TechnicalDossierSection _buildModelsContractsSection({
    required List<FunctionalDomain> scopedDomains,
    required DomainCatalog catalog,
    String? serviceId,
    DomainIterationSnapshot? snapshot,
  }) {
    final b = StringBuffer()
      ..writeln('## 5. Modèles & Contrats (Couche Domain)')
      ..writeln();

    var totalModels = 0;

    if (snapshot != null && scopedDomains.isNotEmpty) {
      final d = scopedDomains.first;
      final contracts = d.contracts ?? DomainContracts.empty;
      final artifacts = snapshot.models.values
          .where(
            (a) =>
                serviceId == null ||
                (contracts.details[a.entryId]?.matchesService(serviceId) ??
                    true),
          )
          .toList(growable: false);

      if (artifacts.isNotEmpty) {
        final snapVos = <ValueObjectSpec>[
          for (final vo in snapshot.valueObjects.values) vo.spec,
        ];
        final refTargets = <String, String>{
          for (final a in snapshot.models.values) ...{
            a.entryId: a.name,
            a.objectSpec.id: a.name,
          },
        };
        b.writeln(
          '### Domaine `${d.name}` (`${d.domainCode}`) — Jalon Itération #${snapshot.iterationNumber} (${snapshot.label})',
        );
        for (final artifact in artifacts) {
          totalModels++;
          final objectSpec = artifact.objectSpec;
          final layer = artifact.domainLayerSpec;
          final rules =
              contracts.businessRules[artifact.entryId] ??
              const <BusinessRuleSpec>[];
          final label = artifact.title.trim().isNotEmpty
              ? '${artifact.name} — ${artifact.title.trim()}'
              : artifact.name;

          b
            ..writeln()
            ..writeln('#### $label (`${artifact.groupName}` · `v${artifact.version}`)');

          if (objectSpec.description.trim().isNotEmpty) {
            b
              ..writeln()
              ..writeln(objectSpec.description.trim());
          }

          if (objectSpec.attributes.isNotEmpty) {
            b
              ..writeln()
              ..writeln('| Attribut | Type | Requis | Contraintes | Description |')
              ..writeln('| :--- | :--- | :---: | :--- | :--- |');
            _appendDossierAttributeRows(
              b,
              objectSpec.attributes,
              prefix: '',
              refTargets: refTargets,
              valueObjects: snapVos,
            );
          }

          if (objectSpec.relations.isNotEmpty) {
            b
              ..writeln()
              ..writeln('**Relations :**');
            for (final rel in objectSpec.relations) {
              final targetName =
                  refTargets[rel.targetObjectId] ?? rel.targetObjectId;
              final req = rel.required ? ' · requis' : '';
              final desc = rel.description.trim().isEmpty
                  ? ''
                  : ' — ${rel.description.trim()}';
              b.writeln(
                '- `${rel.name}` → `$targetName` (${rel.cardinality.symbol}$req)$desc',
              );
            }
          }

          if (layer.isNotEmpty) {
            b
              ..writeln()
              ..writeln('**Couche Domain Hexagonale :**');
            for (final inv in layer.invariants) {
              final expr = inv.expression.trim().isEmpty
                  ? ''
                  : ' (`${inv.expression.trim()}`)';
              b.writeln('- **Invariant** : ${inv.title}$expr');
            }
            for (final sc in layer.stateChanges) {
              b.writeln(
                '- **State changing** : ${sc.effectiveTitle} (`${sc.effectiveMethodSignature}`)',
              );
            }
            for (final q in layer.queries) {
              b.writeln(
                '- **Query** : ${q.effectiveTitle} (`${q.effectiveAssociatedMethods.first}`)',
              );
            }
            for (final ps in layer.policyServices) {
              b.writeln(
                '- **Policy Service** : ${ps.effectiveTitle} (`${ps.effectiveMethodSignature}`)',
              );
            }
            for (final fac in layer.factories) {
              b.writeln(
                '- **Factory** : ${fac.effectiveTitle} (`${fac.effectiveAssociatedMethods.first}`)',
              );
            }
            for (final ev in layer.domainEvents) {
              b.writeln('- **Domain Event** : `${ev.name}` — ${ev.effectiveTitle}');
            }
            final policy = layer.persistencePolicy;
            if (policy.isConfigured) {
              b.writeln(
                '- **Persistence Policy** : `${policy.repositoryPortName.isEmpty ? '${artifact.name}Repository' : policy.repositoryPortName}` '
                '(${policy.concurrencyStrategy.name}, ${policy.deletionStrategy.name})',
              );
            }
          }

          if (rules.isNotEmpty) {
            b
              ..writeln()
              ..writeln('**Règles de gestion (`RG`) :**');
            for (final r in rules) {
              b.writeln(
                '- **${r.code} — ${r.title}** (${r.priority.label}) : '
                '${r.trigger.trim().isNotEmpty ? 'Quand ${r.trigger.trim()} · ' : ''}'
                '${r.condition.trim().isNotEmpty ? 'Si ${r.condition.trim()} · ' : ''}'
                '${r.effect.trim().isNotEmpty ? 'Alors ${r.effect.trim()}' : r.description.trim()}',
              );
            }
          }
        }
        b.writeln();
      }

      if (totalModels == 0) {
        b.writeln('_Aucun modèle ou contrat capturé dans ce jalon._');
      }

      return TechnicalDossierSection(
        id: 'models_contracts',
        stepNumber: 5,
        title: 'Modèles & Contrats',
        group: TechnicalDossierGroup.backendDesign,
        itemCount: totalModels,
        badge: '$totalModels modèle(s)',
        markdown: '${b.toString().trimRight()}\n',
      );
    }

    for (final d in scopedDomains) {
      final contracts = d.contracts ?? DomainContracts.empty;
      final entries = contracts.groups
          .expand((g) => g.children)
          .where(
            (e) =>
                serviceId == null ||
                (contracts.details[e.id]?.matchesService(serviceId) ?? true),
          )
          .toList(growable: false);
      if (entries.isEmpty) continue;

      final domainVos = <ValueObjectSpec>[
        for (final vo in catalog.resolvedValueObjectsForDomain(d.id)) vo.spec,
      ];

      b.writeln('### Domaine `${d.name}` (`${d.domainCode}`)');
      for (final entry in entries) {
        totalModels++;
        final details = contracts.details[entry.id];
        final objectSpec = contracts.effectiveObjectFor(entry);
        final refTargets = contracts.referenceTargetsOf(entry);
        final layer = contracts.domainLayers[entry.id];
        final rules =
            contracts.businessRules[entry.id] ?? const <BusinessRuleSpec>[];
        final version = details?.version ?? '0.0.1';
        final label = details?.title.trim().isNotEmpty == true
            ? '${entry.name} — ${details!.title.trim()}'
            : entry.name;
        final groupName = entry.parent?.name ?? 'models';

        b
          ..writeln()
          ..writeln('#### $label (`$groupName` · `v$version`)');

        if (objectSpec.description.trim().isNotEmpty) {
          b
            ..writeln()
            ..writeln(objectSpec.description.trim());
        }

        if (objectSpec.attributes.isNotEmpty) {
          b
            ..writeln()
            ..writeln('| Attribut | Type | Requis | Contraintes | Description |')
            ..writeln('| :--- | :--- | :---: | :--- | :--- |');
          _appendDossierAttributeRows(
            b,
            objectSpec.attributes,
            prefix: '',
            refTargets: refTargets,
            valueObjects: domainVos,
          );
        }

        if (objectSpec.relations.isNotEmpty) {
          b
            ..writeln()
            ..writeln('**Relations :**');
          for (final rel in objectSpec.relations) {
            final targetName =
                refTargets[rel.targetObjectId] ?? rel.targetObjectId;
            final req = rel.required ? ' · requis' : '';
            final desc = rel.description.trim().isEmpty
                ? ''
                : ' — ${rel.description.trim()}';
            b.writeln(
              '- `${rel.name}` → `$targetName` (${rel.cardinality.symbol}$req)$desc',
            );
          }
        }

        if (layer != null && layer.isNotEmpty) {
          b
            ..writeln()
            ..writeln('**Couche Domain Hexagonale :**');
          for (final inv in layer.invariants) {
            final expr = inv.expression.trim().isEmpty
                ? ''
                : ' (`${inv.expression.trim()}`)';
            b.writeln('- **Invariant** : ${inv.title}$expr');
          }
          for (final sc in layer.stateChanges) {
            b.writeln(
              '- **State changing** : ${sc.effectiveTitle} (`${sc.effectiveMethodSignature}`)',
            );
          }
          for (final q in layer.queries) {
            b.writeln(
              '- **Query** : ${q.effectiveTitle} (`${q.effectiveAssociatedMethods.first}`)',
            );
          }
          for (final ps in layer.policyServices) {
            b.writeln(
              '- **Policy Service** : ${ps.effectiveTitle} (`${ps.effectiveMethodSignature}`)',
            );
          }
          for (final fac in layer.factories) {
            b.writeln(
              '- **Factory** : ${fac.effectiveTitle} (`${fac.effectiveAssociatedMethods.first}`)',
            );
          }
          for (final ev in layer.domainEvents) {
            b.writeln('- **Domain Event** : `${ev.name}` — ${ev.effectiveTitle}');
          }
          final policy = layer.persistencePolicy;
          if (policy.isConfigured) {
            b.writeln(
              '- **Persistence Policy** : `${policy.repositoryPortName.isEmpty ? '${entry.name}Repository' : policy.repositoryPortName}` '
              '(${policy.concurrencyStrategy.name}, ${policy.deletionStrategy.name})',
            );
          }
        }

        if (rules.isNotEmpty) {
          b
            ..writeln()
            ..writeln('**Règles de gestion (`RG`) :**');
          for (final r in rules) {
            b.writeln(
              '- **${r.code} — ${r.title}** (${r.priority.label}) : '
              '${r.trigger.trim().isNotEmpty ? 'Quand ${r.trigger.trim()} · ' : ''}'
              '${r.condition.trim().isNotEmpty ? 'Si ${r.condition.trim()} · ' : ''}'
              '${r.effect.trim().isNotEmpty ? 'Alors ${r.effect.trim()}' : r.description.trim()}',
            );
          }
        }
      }
      b.writeln();
    }

    if (totalModels == 0) {
      b.writeln('_Aucun modèle ou contrat défini sur ce périmètre._');
    }

    return TechnicalDossierSection(
      id: 'models_contracts',
      stepNumber: 5,
      title: 'Modèles & Contrats',
      group: TechnicalDossierGroup.backendDesign,
      itemCount: totalModels,
      badge: '$totalModels modèle(s)',
      markdown: '${b.toString().trimRight()}\n',
    );
  }

  // ---------------------------------------------------------------------------
  // 6. Catalogue des Value Objects
  // ---------------------------------------------------------------------------
  static TechnicalDossierSection _buildValueObjectsSection({
    required List<FunctionalDomain> scopedDomains,
    required DomainCatalog catalog,
    String? serviceId,
    DomainIterationSnapshot? snapshot,
  }) {
    final seenIds = <String>{};
    final items = <ResolvedValueObject>[];
    if (snapshot != null && scopedDomains.isNotEmpty) {
      final d = scopedDomains.first;
      for (final artifact in snapshot.valueObjects.values) {
        if (!artifact.spec.matchesService(serviceId)) continue;
        if (seenIds.add(artifact.spec.id)) {
          items.add(
            ResolvedValueObject(
              spec: artifact.spec,
              scope: artifact.scope,
              domainId: artifact.scope == ValueObjectScope.domain ? d.id : null,
            ),
          );
        }
      }
    } else {
      for (final d in scopedDomains) {
        for (final vo in catalog.resolvedValueObjectsForDomain(d.id)) {
          if (!vo.spec.matchesService(serviceId)) continue;
          if (seenIds.add(vo.spec.id)) items.add(vo);
        }
      }
    }

    final b = StringBuffer()
      ..writeln('## 6. Catalogue des Value Objects')
      ..writeln();

    if (items.isEmpty) {
      b.writeln('_Aucun Value Object défini (Shared Kernel ou Domaine)._');
    } else {
      b
        ..writeln('| Nom technique | Libellé | Portée | Type / Contraintes | Version |')
        ..writeln('| :--- | :--- | :--- | :--- | :--- |');
      for (final item in items) {
        final vo = item.spec;
        final scope = item.scope == ValueObjectScope.shared
            ? 'Shared Kernel'
            : 'Domaine';
        final typeSummary = vo.kind == ValueObjectKind.composite
            ? 'Composite (${vo.fields.map((f) => f.name).join(', ')})'
            : '${vo.primitiveType.dslKeyword}${vo.schemaConstraints.formatSummary().isNotEmpty ? ' (${vo.schemaConstraints.formatSummary()})' : ''}';
        b.writeln(
          '| `${vo.technicalName}` | ${_md(vo.name)} | $scope | ${_md(typeSummary)} | `v${vo.version}` |',
        );
      }
      for (final item in items) {
        final vo = item.spec;
        if (vo.description.trim().isEmpty &&
            vo.normalizationRules.isEmpty &&
            vo.crossFieldRules.isEmpty &&
            vo.examples.isEmpty) {
          continue;
        }
        b
          ..writeln()
          ..writeln('### `${vo.technicalName}` — ${vo.name}');
        if (vo.description.trim().isNotEmpty) {
          b.writeln(vo.description.trim());
        }
        for (final norm in vo.normalizationRules) {
          b.writeln('- **Normalisation** : $norm');
        }
        for (final rule in vo.crossFieldRules) {
          b.writeln('- **Règle inter-champs** : $rule');
        }
        if (vo.examples.isNotEmpty) {
          final valid = vo.examples
              .where((e) => e.isValid)
              .map((e) => '`${e.value}`')
              .join(', ');
          final invalid = vo.examples
              .where((e) => !e.isValid)
              .map((e) => '`${e.value}`')
              .join(', ');
          if (valid.isNotEmpty) b.writeln('- **Exemples valides** : $valid');
          if (invalid.isNotEmpty) {
            b.writeln('- **Exemples invalides** : $invalid');
          }
        }
      }
    }

    return TechnicalDossierSection(
      id: 'value_objects',
      stepNumber: 6,
      title: 'Catalogue des Value Objects',
      group: TechnicalDossierGroup.backendDesign,
      itemCount: items.length,
      badge: '${items.length} VO',
      markdown: '${b.toString().trimRight()}\n',
    );
  }

  // ---------------------------------------------------------------------------
  // 7. Mapping sortant (ACL)
  // ---------------------------------------------------------------------------
  static TechnicalDossierSection _buildOutboundMappingSection({
    required List<FunctionalDomain> scopedDomains,
    required DomainCatalog catalog,
    String? serviceId,
  }) {
    final b = StringBuffer()
      ..writeln('## 7. Mapping sortant (ACL & Ports sortants)')
      ..writeln();

    var totalCalls = 0;
    var totalRules = 0;

    for (final d in scopedDomains) {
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
      if (calls.isEmpty) continue;

      b.writeln('### Domaine `${d.name}` (`${d.domainCode}`)');
      for (final call in calls) {
        totalCalls++;
        final details = outboundDoc!.detailsFor(call.id);
        totalRules +=
            details.requestMappings.length +
            details.responseMappings.length +
            details.errorMappings.length;
        final aclMd = OutboundAclExporter.toAclMarkdown(
          call: call,
          details: details,
          domain: d,
          catalog: catalog,
        );
        final shifted = aclMd
            .split('\n')
            .map((line) {
              if (line.startsWith('### ')) return '##### ${line.substring(4)}';
              if (line.startsWith('## ')) return '##### ${line.substring(3)}';
              if (line.startsWith('# ')) return '#### ${line.substring(2)}';
              return line;
            })
            .join('\n');
        b
          ..writeln()
          ..writeln(shifted.trimRight());
      }
      b.writeln();
    }

    if (totalCalls == 0) {
      b.writeln('_Aucun appel sortant ou mapping ACL défini sur ce périmètre._');
    }

    return TechnicalDossierSection(
      id: 'outbound_mapping',
      stepNumber: 7,
      title: 'Mapping sortant (ACL)',
      group: TechnicalDossierGroup.backendDesign,
      itemCount: totalCalls,
      badge: totalRules > 0
          ? '$totalCalls appel(s) · $totalRules ACL'
          : '$totalCalls appel(s)',
      markdown: '${b.toString().trimRight()}\n',
    );
  }

  // ---------------------------------------------------------------------------
  // 8. Cas d'usage & Orchestration (CQRS & Sagas)
  // ---------------------------------------------------------------------------
  static TechnicalDossierSection _buildUseCaseOrchestrationSection({
    required List<FunctionalDomain> scopedDomains,
    String? serviceId,
    DomainIterationSnapshot? snapshot,
  }) {
    final b = StringBuffer()
      ..writeln('## 8. Cas d’usage & Orchestration (CQRS & Sagas)')
      ..writeln();

    var totalUc = 0;
    var totalSagas = 0;

    if (snapshot != null && scopedDomains.isNotEmpty) {
      final d = scopedDomains.first;
      final filteredUcs = snapshot.useCases.values
          .where((u) => u.matchesService(serviceId))
          .toList(growable: false);
      final filteredSagas = snapshot.sagas.values
          .where((s) => s.matchesService(serviceId))
          .toList(growable: false);
      totalUc = filteredUcs.length;
      totalSagas = filteredSagas.length;
      if (filteredUcs.isNotEmpty || filteredSagas.isNotEmpty) {
        final filteredSpec = UseCaseOrchestrationSpec(
          useCases: filteredUcs,
          sagas: filteredSagas,
        );
        final md = filteredSpec.toMarkdown(domainName: d.name);
        final shifted = md
            .split('\n')
            .skipWhile((l) => l.startsWith('# ') || l.trim().isEmpty)
            .map((line) {
              if (line.startsWith('### ')) return '#### ${line.substring(4)}';
              if (line.startsWith('## ')) return '### ${line.substring(3)}';
              return line;
            })
            .join('\n');
        b
          ..writeln(
            '### Domaine `${d.name}` (`${d.domainCode}`) — Jalon Itération #${snapshot.iterationNumber} (${snapshot.label})',
          )
          ..writeln()
          ..writeln(shifted.trimRight())
          ..writeln();
      } else {
        b.writeln('_Aucun cas d’usage CQRS ou saga capturé dans ce jalon._');
      }

      return TechnicalDossierSection(
        id: 'usecase_orchestration',
        stepNumber: 8,
        title: 'Cas d’usage & Orchestration',
        group: TechnicalDossierGroup.backendDesign,
        itemCount: totalUc + totalSagas,
        badge: totalSagas > 0 ? '$totalUc UC · $totalSagas Saga' : '$totalUc UC',
        markdown: '${b.toString().trimRight()}\n',
      );
    }

    for (final d in scopedDomains) {
      final rawSpec = d.useCaseOrchestration;
      if (rawSpec == null) continue;
      final filteredUcs = rawSpec.useCases
          .where((u) => u.matchesService(serviceId))
          .toList(growable: false);
      final filteredSagas = rawSpec.sagas
          .where((s) => s.matchesService(serviceId))
          .toList(growable: false);
      if (filteredUcs.isEmpty &&
          filteredSagas.isEmpty &&
          rawSpec.cartography.isEmpty) {
        continue;
      }
      totalUc += filteredUcs.length;
      totalSagas += filteredSagas.length;

      final filteredSpec = UseCaseOrchestrationSpec(
        cartography: rawSpec.cartography,
        useCases: filteredUcs,
        sagas: filteredSagas,
      );
      final md = filteredSpec.toMarkdown(domainName: d.name);
      final shifted = md
          .split('\n')
          .skipWhile((l) => l.startsWith('# ') || l.trim().isEmpty)
          .map((line) {
            if (line.startsWith('### ')) return '#### ${line.substring(4)}';
            if (line.startsWith('## ')) return '### ${line.substring(3)}';
            return line;
          })
          .join('\n');
      b
        ..writeln('### Domaine `${d.name}` (`${d.domainCode}`)')
        ..writeln()
        ..writeln(shifted.trimRight())
        ..writeln();
    }

    if (totalUc == 0 && totalSagas == 0) {
      b.writeln('_Aucun cas d’usage CQRS ou saga défini sur ce périmètre._');
    }

    return TechnicalDossierSection(
      id: 'usecase_orchestration',
      stepNumber: 8,
      title: 'Cas d’usage & Orchestration',
      group: TechnicalDossierGroup.backendDesign,
      itemCount: totalUc + totalSagas,
      badge: totalSagas > 0 ? '$totalUc UC · $totalSagas Saga' : '$totalUc UC',
      markdown: '${b.toString().trimRight()}\n',
    );
  }

  // ---------------------------------------------------------------------------
  // 9. Points d'entrée entrants (REST & AsyncAPI)
  // ---------------------------------------------------------------------------
  static TechnicalDossierSection _buildInboundEntryPointsSection({
    required List<FunctionalDomain> scopedDomains,
    String? serviceId,
  }) {
    final b = StringBuffer()
      ..writeln('## 9. Points d’entrée entrants (REST & AsyncAPI)')
      ..writeln();

    var totalEps = 0;

    for (final d in scopedDomains) {
      final inboundDoc = d.inboundEndpoints;
      final endpoints = inboundDoc == null
          ? const <JsonNode>[]
          : inboundDoc.endpoints
                .where(
                  (e) =>
                      serviceId == null ||
                      inboundDoc.detailsFor(e.id).matchesService(serviceId),
                )
                .toList(growable: false);
      if (endpoints.isEmpty) continue;

      b
        ..writeln('### Domaine `${d.name}` (`${d.domainCode}`)')
        ..writeln()
        ..writeln('| Protocole | Méthode / Op. | Chemin / Canal | Sécurité | Version | Titre |')
        ..writeln('| :--- | :--- | :--- | :--- | :--- | :--- |');
      for (final ep in endpoints) {
        totalEps++;
        final details = inboundDoc!.detailsFor(ep.id);
        final method = DomainInboundEndpoints.methodOf(ep);
        final path = DomainInboundEndpoints.openApiPathOf(ep);
        final isAsync = DomainInboundEndpoints.isAsyncEndpoint(ep);
        final isGraphQl = DomainInboundEndpoints.isGraphQlEndpoint(ep);
        final proto = isAsync
            ? 'AsyncAPI (${details.asyncProtocol.isEmpty ? 'broker' : details.asyncProtocol})'
            : (isGraphQl
                  ? 'GraphQL (${details.effectiveGraphQlEndpoint})'
                  : 'REST');
        final security = details.security.trim().isEmpty
            ? '—'
            : details.security.trim();
        b.writeln(
          '| $proto | `$method` | `$path` | `$security` | `v${details.version}` | ${_md(details.title.isEmpty ? '—' : details.title)} |',
        );
      }
      for (final ep in endpoints) {
        final details = inboundDoc!.detailsFor(ep.id);
        final method = DomainInboundEndpoints.methodOf(ep);
        final path = DomainInboundEndpoints.openApiPathOf(ep);
        if (details.description.trim().isEmpty &&
            details.requestSource.trim().isEmpty &&
            details.responsesSource.trim().isEmpty) {
          continue;
        }
        b
          ..writeln()
          ..writeln('#### `$method $path`${details.title.trim().isNotEmpty ? ' — ${details.title.trim()}' : ''}');
        if (details.operationId.trim().isNotEmpty) {
          b.writeln('- **operationId** : `${details.operationId.trim()}`');
        }
        if (details.description.trim().isNotEmpty) {
          b.writeln(details.description.trim());
        }
      }
      b.writeln();
    }

    if (totalEps == 0) {
      b.writeln('_Aucun point d’entrée entrant défini sur ce périmètre._');
    }

    return TechnicalDossierSection(
      id: 'inbound_entry_points',
      stepNumber: 9,
      title: 'Points d’entrée entrants',
      group: TechnicalDossierGroup.backendDesign,
      itemCount: totalEps,
      badge: '$totalEps endpoint(s)',
      markdown: '${b.toString().trimRight()}\n',
    );
  }

  // ---------------------------------------------------------------------------
  // 10. Adaptateurs d'infrastructure & Structures cibles de Stack
  // ---------------------------------------------------------------------------
  static TechnicalDossierSection _buildInfrastructureSection({
    required List<FunctionalDomain> scopedDomains,
    required DomainCatalog catalog,
    Microservice? selectedService,
    String? serviceId,
    DomainIterationSnapshot? snapshot,
  }) {
    final b = StringBuffer()
      ..writeln('## 10. Adaptateurs d’infrastructure & Stacks cibles')
      ..writeln();

    var itemsCount = 0;

    for (final d in scopedDomains) {
      final stack = _resolveTechStack(
        d,
        catalog,
        service: selectedService,
        preferredStackId: snapshot?.techStackId,
      );
      final contracts = d.contracts ?? DomainContracts.empty;
      final policies = <({String name, String repo, String concurrency, String deletion})>[];
      if (snapshot != null) {
        for (final artifact in snapshot.models.values) {
          if (serviceId != null &&
              !(contracts.details[artifact.entryId]?.matchesService(serviceId) ??
                  true)) {
            continue;
          }
          final policy = artifact.domainLayerSpec.persistencePolicy;
          if (policy.isConfigured) {
            policies.add((
              name: artifact.name,
              repo: policy.repositoryPortName.trim().isNotEmpty
                  ? policy.repositoryPortName.trim()
                  : '${artifact.name}Repository',
              concurrency: policy.concurrencyStrategy.name,
              deletion: policy.deletionStrategy.name,
            ));
          }
        }
      } else {
        for (final entry in contracts.groups.expand((g) => g.children)) {
          if (serviceId != null &&
              !(contracts.details[entry.id]?.matchesService(serviceId) ?? true)) {
            continue;
          }
          final policy = contracts.domainLayers[entry.id]?.persistencePolicy;
          if (policy != null && policy.isConfigured) {
            policies.add((
              name: entry.name,
              repo: policy.repositoryPortName.trim().isNotEmpty
                  ? policy.repositoryPortName.trim()
                  : '${entry.name}Repository',
              concurrency: policy.concurrencyStrategy.name,
              deletion: policy.deletionStrategy.name,
            ));
          }
        }
      }
      itemsCount += policies.length + (stack != null ? 1 : 0);

      b.writeln('### Domaine `${d.name}` (`${d.domainCode}`)');
      if (stack != null) {
        b.writeln(
          '- **Stack technique** : **${stack.name}** (`${stack.stackType.label}`)',
        );
        if (stack.technicalStack.trim().isNotEmpty) {
          b
            ..writeln()
            ..writeln(stack.technicalStack.trim());
        }
        for (final layerEntry in const <(BuildTechStackSection, String)>[
          (BuildTechStackSection.domain, 'Couche Domain'),
          (BuildTechStackSection.useCaseSaga, 'Couche Application (Use Cases / Sagas)'),
          (BuildTechStackSection.persistence, 'Persistance'),
          (BuildTechStackSection.outbound, 'Adaptateurs Outbound'),
          (BuildTechStackSection.inbound, 'Adaptateurs Inbound'),
        ]) {
          final structure = stack
              .resolveFolderStructureFor(
                d.domainCode,
                section: layerEntry.$1,
                subRole: BuildTechStackSubRole.implementation,
              )
              .trim();
          if (structure.isNotEmpty) {
            b
              ..writeln()
              ..writeln('#### Structure cible — ${layerEntry.$2}')
              ..writeln('```text')
              ..writeln(structure)
              ..writeln('```');
          }
        }
      }

      if (policies.isNotEmpty) {
        b
          ..writeln()
          ..writeln('#### Ports Repository & Persistance')
          ..writeln('| Modèle | Port Repository | Concurrence | Suppression |')
          ..writeln('| :--- | :--- | :--- | :--- |');
        for (final p in policies) {
          b.writeln(
            '| `${p.name}` | `${p.repo}` | `${p.concurrency}` | `${p.deletion}` |',
          );
        }
      }
      b.writeln();
    }

    return TechnicalDossierSection(
      id: 'infra_adapters',
      stepNumber: 10,
      title: 'Adaptateurs d’infrastructure & Stacks',
      group: TechnicalDossierGroup.backendDesign,
      itemCount: itemsCount,
      badge: '$itemsCount élém.',
      markdown: '${b.toString().trimRight()}\n',
    );
  }

  // ---------------------------------------------------------------------------
  // 11. Conception Frontend (Design System, Écrans & Navigation)
  // ---------------------------------------------------------------------------
  static TechnicalDossierSection _buildFrontendDesignSection({
    required List<FunctionalDomain> scopedDomains,
  }) {
    final b = StringBuffer()
      ..writeln('## 11. Conception Frontend (Design System, Écrans & Navigation)')
      ..writeln();

    var screensCount = 0;
    var routesCount = 0;
    var componentsCount = 0;
    var hasTokens = false;

    for (final d in scopedDomains) {
      final fe = d.frontendDesign;
      if (fe == null) continue;
      final dScreens = fe.screens.length;
      final dRoutes = fe.navigation.routes.length;
      final dComponents = fe.components.length;
      final dTokens = fe.tokens.hasContent;
      if (dScreens == 0 && dRoutes == 0 && dComponents == 0 && !dTokens) {
        continue;
      }
      screensCount += dScreens;
      routesCount += dRoutes;
      componentsCount += dComponents;
      if (dTokens) hasTokens = true;

      b.writeln('### Domaine `${d.name}` (`${d.domainCode}`)');
      if (dTokens) {
        final t = fe.tokens;
        b
          ..writeln()
          ..writeln('#### Design System & Tokens')
          ..writeln(
            '- **Couleurs** : Primary `${t.primaryHex}` · Secondary `${t.secondaryHex}` · Neutral `${t.neutralHex}`',
          )
          ..writeln(
            '- **Thème & Surface** : `${t.themeMode}` · `${t.surfaceStyle}` · Accessibilité **WCAG ${t.wcagLevel}**',
          )
          ..writeln(
            '- **Typographie** : `${t.fontFamily}` / `${t.monoFontFamily}`',
          );
      }

      if (fe.components.isNotEmpty) {
        b
          ..writeln()
          ..writeln('#### Composants UI (${fe.components.length})')
          ..writeln('| Composant | Niveau Atomic | Version | Description |')
          ..writeln('| :--- | :--- | :--- | :--- |');
        for (final c in fe.components) {
          b.writeln(
            '| `${c.technicalName}` (${_md(c.name)}) | ${c.atomicLevel.label} | `v${c.version}` | ${_md(c.description.isEmpty ? '—' : c.description)} |',
          );
        }
      }

      if (fe.screens.isNotEmpty) {
        b
          ..writeln()
          ..writeln('#### Écrans, Vues & Formulaires (${fe.screens.length})')
          ..writeln('| Code | Écran | Route | Slots | Champs |')
          ..writeln('| :--- | :--- | :--- | ---: | ---: |');
        for (final s in fe.screens) {
          b.writeln(
            '| `${s.code}` | ${_md(s.name)} (`${s.technicalName}`) | `${s.routePath}` | ${s.slots.length} | ${s.formFields.length} |',
          );
        }
      }

      if (fe.navigation.routes.isNotEmpty ||
          fe.navigation.guards.isNotEmpty ||
          fe.navigation.shells.isNotEmpty) {
        b
          ..writeln()
          ..writeln(
            '#### Navigation, Shells & Guards (${fe.navigation.routes.length} route(s) · ${fe.navigation.guards.length} guard(s) · ${fe.navigation.shells.length} shell(s))',
          );
        for (final r in fe.navigation.routes) {
          b.writeln(
            '- `${r.path}` — **${r.name}** (`${r.technicalName}` · ${r.guardIds.length} guard(s))',
          );
        }
      }
      b.writeln();
    }

    final total =
        screensCount + routesCount + componentsCount + (hasTokens ? 1 : 0);
    if (total == 0) {
      b.writeln('_Aucune conception Frontend définie sur ce périmètre._');
    }

    return TechnicalDossierSection(
      id: 'frontend_design',
      stepNumber: 11,
      title: 'Conception Frontend',
      group: TechnicalDossierGroup.frontendDesign,
      itemCount: total,
      badge: '$screensCount écr. · $routesCount rte.',
      markdown: '${b.toString().trimRight()}\n',
    );
  }

  static BuildTechStackProfile? _resolveTechStack(
    FunctionalDomain domain,
    DomainCatalog catalog, {
    Microservice? service,
    String? preferredStackId,
  }) {
    final preferred = preferredStackId?.trim();
    if (preferred != null && preferred.isNotEmpty) {
      final match = catalog.techStacks
          .where((s) => s.id == preferred)
          .firstOrNull;
      if (match != null) return match;
    }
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

  static void _appendDossierAttributeRows(
    StringBuffer b,
    List<BusinessAttribute> attrs, {
    required String prefix,
    required Map<String, String> refTargets,
    required List<ValueObjectSpec> valueObjects,
  }) {
    for (final attr in attrs) {
      final fullName = prefix.isEmpty ? attr.name : '$prefix.${attr.name}';
      final baseType = switch (attr.type) {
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
      final typeLabel = attr.isArray ? '$baseType[]' : baseType;
      final req = attr.required ? 'Oui' : 'Non';
      final constraints = <String>[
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
      ].join(' ; ');
      b.writeln(
        '| `$fullName` | `$typeLabel` | $req | ${_md(constraints.isEmpty ? '—' : constraints)} | ${_md(attr.description.isEmpty ? '—' : attr.description)} |',
      );
      if (attr.children.isNotEmpty) {
        _appendDossierAttributeRows(
          b,
          attr.children,
          prefix: attr.isArray ? '$fullName[]' : fullName,
          refTargets: refTargets,
          valueObjects: valueObjects,
        );
      }
    }
  }

  static String _md(String raw) =>
      raw.replaceAll('|', r'\|').replaceAll(RegExp(r'\s*\r?\n\s*'), ' ').trim();
}
