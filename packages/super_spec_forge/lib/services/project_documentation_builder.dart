/// Service immuable de consolidation de la **Documentation projet**
/// ([ProjectDocumentationBuilder], [ProjectDocumentationCatalog],
/// [FeatureDocumentationGroup], [FeatureSpecDocMeta], [FeatureDocKind],
/// [ImpactedDomainDocumentation], [ImpactedDomainJalonEntry]).
///
/// Regroupe :
/// 1. Les documents de spécification de chaque Feature (`FEAT`) du projet
///    (Spécification métier, UX & Parcours, Recette BDD/TDD, FinOps / Coûts),
///    avec leurs lots / jalons cibles (`targetRelease`).
/// 2. Les dossiers techniques des domaines applicatifs impactés par le projet,
///    déclinés par jalon d'itération ([DomainIterationSnapshot]) et à l'état courant.
library;

import 'package:flutter/foundation.dart';

import '../models/architecture_decision_record.dart';
import '../models/company_glossary.dart';
import '../models/domain_catalog.dart';
import '../models/domain_iteration_snapshot.dart';
import '../models/feature_object_sync_baseline.dart';
import '../models/impact_analysis_spec.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_initiative.dart';
import 'exporters/cost_markdown_exporter.dart';
import 'exporters/openspec_sdd_exporter.dart';
import 'exporters/qa_markdown_exporter.dart';
import 'exporters/spec_markdown_exporter.dart';
import 'exporters/technical_dossier_exporter.dart';
import 'exporters/ux_markdown_exporter.dart';
import 'spec_storage_slug.dart';

/// Famille de document de spécification consultable pour une Feature (`FEAT`).
enum FeatureDocKind {
  /// Dossier de spécification métier (Vision, Lexique, CdC, ES, Impact, Objets, EM, RG).
  specification('Spécification métier', 'Spec'),

  /// Spécification UX & Parcours (Shell, parcours, routes, écrans, documents A4).
  ux('UX & Parcours', 'UX'),

  /// Cahier de recette BDD / Gherkin & Stratégie TDD.
  qa('BDD / Gherkin & TDD', 'BDD/TDD'),

  /// Dossier FinOps, chiffrage WBS, OPEX Run & TCO.
  cost('Estimation de coût IT', 'Coûts');

  /// Construit une famille de document de spécification FEAT.
  const FeatureDocKind(this.label, this.shortLabel);

  /// Libellé complet affiché dans les onglets et titres.
  final String label;

  /// Libellé court affiché dans les badges compacts.
  final String shortLabel;
}

/// Métadonnées légères d'un document de spécification d'une Feature (`FEAT`).
@immutable
class FeatureSpecDocMeta {
  /// Crée une fiche de métadonnées pour un document de spécification FEAT.
  const FeatureSpecDocMeta({
    required this.kind,
    required this.title,
    required this.badge,
    required this.hasContent,
    required this.filenameStem,
  });

  /// Famille de document.
  final FeatureDocKind kind;

  /// Titre lisible affiché dans le visualiseur.
  final String title;

  /// Badge synthétique (ex. `4 obj. · 8 RG`).
  final String badge;

  /// Indique si le livrable comporte au moins une donnée renseignée.
  final bool hasContent;

  /// Racine de nom de fichier pour l'export `.md` / `.html`.
  final String filenameStem;
}

/// Regroupement documentaire d'une Feature (`FEAT`) et de son Initiative parente.
@immutable
class FeatureDocumentationGroup {
  /// Crée un regroupement documentaire immuable pour une Feature.
  FeatureDocumentationGroup({
    required this.initiative,
    required this.feature,
    required this.targetRelease,
    required List<FeatureSpecDocMeta> documents,
  }) : documents = List<FeatureSpecDocMeta>.unmodifiable(documents);

  /// Initiative parente portant cette Feature.
  final SpecInitiative initiative;

  /// Feature métier documentée.
  final SpecFeatureSpec feature;

  /// Lot / jalon cible résolu (feature en priorité, sinon initiative).
  final String targetRelease;

  /// Documents disponibles pour cette Feature (`Spec`, `UX`, `BDD/TDD`, `Coûts`).
  final List<FeatureSpecDocMeta> documents;

  /// Nombre de familles de documents effectivement renseignées.
  int get populatedDocumentsCount =>
      documents.where((d) => d.hasContent).length;

  /// Retourne les métadonnées pour [kind].
  FeatureSpecDocMeta docFor(FeatureDocKind kind) =>
      documents.firstWhere((d) => d.kind == kind);
}

/// Entrée représentant un jalon (figé ou état courant) du dossier technique
/// d'un domaine applicatif.
@immutable
class ImpactedDomainJalonEntry {
  /// Crée une entrée de jalon de dossier technique.
  const ImpactedDomainJalonEntry({
    required this.id,
    required this.domain,
    required this.snapshot,
    required this.label,
    required this.shortLabel,
    required this.isActiveBaseline,
    required this.modelsCount,
    required this.valueObjectsCount,
    required this.useCasesCount,
    required this.sagasCount,
  });

  /// Identifiant sentinelle pour l'état courant du domaine.
  static const String currentStateId = 'current';

  /// Identifiant stable de l'entrée au sein du domaine (`current` ou `snapshot:<id>`).
  final String id;

  /// Domaine applicatif concerné.
  final FunctionalDomain domain;

  /// Snapshot d'itération figé (`null` pour l'état courant du domaine).
  final DomainIterationSnapshot? snapshot;

  /// Libellé complet du jalon (ex. `Itération #1 — MVP` ou `État courant`).
  final String label;

  /// Libellé compact affiché dans l'arborescence et les puces.
  final String shortLabel;

  /// Indique si ce jalon correspond à la baseline active du domaine.
  final bool isActiveBaseline;

  /// Nombre de modèles / contrats dans cet état.
  final int modelsCount;

  /// Nombre de Value Objects dans cet état.
  final int valueObjectsCount;

  /// Nombre de Use Cases CQRS dans cet état.
  final int useCasesCount;

  /// Nombre de Sagas dans cet état.
  final int sagasCount;

  /// Vrai lorsqu'il s'agit de l'état courant de travail (non figé).
  bool get isCurrent => snapshot == null;

  /// Date UTC de capture du jalon (`null` pour l'état courant).
  DateTime? get createdAt => snapshot?.createdAt;

  /// Notes de livraison du jalon (vide pour l'état courant).
  String get notes => snapshot?.notes ?? '';

  /// Badge volumétrique compact (ex. `4 mod. · 2 VO · 5 UC`).
  String get metricsBadge {
    final parts = <String>[
      '$modelsCount mod.',
      if (valueObjectsCount > 0) '$valueObjectsCount VO',
      if (useCasesCount > 0) '$useCasesCount UC',
      if (sagasCount > 0) '$sagasCount Saga',
    ];
    return parts.join(' · ');
  }
}

/// Dossier technique d'un domaine applicatif (impacté ou du workspace),
/// accompagné des FEAT contributrices et de tous ses jalons consultables.
@immutable
class ImpactedDomainDocumentation {
  /// Crée une fiche documentaire de domaine applicatif.
  ImpactedDomainDocumentation({
    required this.domain,
    required List<SpecFeatureSpec> impactingFeatures,
    required Set<String> impactReasons,
    required this.isDirectlyImpacted,
    required List<ImpactedDomainJalonEntry> jalons,
  }) : impactingFeatures = List<SpecFeatureSpec>.unmodifiable(
         impactingFeatures,
       ),
       impactReasons = Set<String>.unmodifiable(impactReasons),
       jalons = List<ImpactedDomainJalonEntry>.unmodifiable(jalons);

  /// Domaine applicatif du catalogue Design.
  final FunctionalDomain domain;

  /// Features (`FEAT`) du projet identifiées comme impactant ce domaine.
  final List<SpecFeatureSpec> impactingFeatures;

  /// Sources d'impact détectées (`Promotion Design`, `Synchronisation Design`,
  /// `Analyse d’impact`, `Event Storming`, etc.).
  final Set<String> impactReasons;

  /// Vrai lorsque ce domaine est directement impacté par le projet.
  final bool isDirectlyImpacted;

  /// Liste ordonnée des états/jalons consultables (`État courant` puis jalons
  /// figés par numéro d'itération décroissant).
  final List<ImpactedDomainJalonEntry> jalons;

  /// Jalons figés uniquement (hors état courant).
  List<ImpactedDomainJalonEntry> get frozenJalons =>
      jalons.where((j) => !j.isCurrent).toList(growable: false);

  /// Nombre de jalons figés capturés sur ce domaine.
  int get frozenJalonsCount => frozenJalons.length;

  /// Recherche une entrée de jalon par [jalonId], ou retourne l'état courant.
  ImpactedDomainJalonEntry resolveJalon(String? jalonId) {
    if (jalonId != null && jalonId.isNotEmpty) {
      for (final entry in jalons) {
        if (entry.id == jalonId) return entry;
      }
    }
    return jalons.first;
  }
}

/// Catalogue documentaire complet consolidé pour un [SpecForgeProject].
@immutable
class ProjectDocumentationCatalog {
  /// Crée un catalogue documentaire immuable.
  ProjectDocumentationCatalog({
    required this.project,
    required List<FeatureDocumentationGroup> featureGroups,
    required List<String> targetReleases,
    required List<ImpactedDomainDocumentation> impactedDomains,
    required List<ImpactedDomainDocumentation> otherWorkspaceDomains,
  }) : featureGroups = List<FeatureDocumentationGroup>.unmodifiable(
         featureGroups,
       ),
       targetReleases = List<String>.unmodifiable(targetReleases),
       impactedDomains = List<ImpactedDomainDocumentation>.unmodifiable(
         impactedDomains,
       ),
       otherWorkspaceDomains = List<ImpactedDomainDocumentation>.unmodifiable(
         otherWorkspaceDomains,
       );

  /// Projet Spec source.
  final SpecForgeProject project;

  /// Ensemble des Features du projet avec leurs métadonnées documentaires.
  final List<FeatureDocumentationGroup> featureGroups;

  /// Valeurs distinctes non vides de lot / jalon cible (`targetRelease`) des FEAT.
  final List<String> targetReleases;

  /// Domaines applicatifs impactés par le projet, avec leurs jalons.
  final List<ImpactedDomainDocumentation> impactedDomains;

  /// Autres domaines du catalogue Design non directement reliés au projet.
  final List<ImpactedDomainDocumentation> otherWorkspaceDomains;

  /// Nombre total de jalons figés sur l'ensemble des domaines impactés.
  int get totalImpactedFrozenJalons => impactedDomains.fold<int>(
    0,
    (sum, item) => sum + item.frozenJalonsCount,
  );

  /// Recherche un domaine (impacté ou autre du workspace) par son [domainId].
  ImpactedDomainDocumentation? findDomain(String domainId) {
    for (final item in impactedDomains) {
      if (item.domain.id == domainId) return item;
    }
    for (final item in otherWorkspaceDomains) {
      if (item.domain.id == domainId) return item;
    }
    return null;
  }

  /// Recherche un groupe de Feature par son [featureId].
  FeatureDocumentationGroup? findFeature(String featureId) {
    for (final group in featureGroups) {
      if (group.feature.id == featureId) return group;
    }
    return null;
  }
}

/// Construit le [ProjectDocumentationCatalog] et génère à la demande les
/// documents Markdown des Features et des Dossiers techniques par jalon.
abstract final class ProjectDocumentationBuilder {
  /// Construit le catalogue documentaire léger (métadonnées + résolution des
  /// domaines impactés et de leurs jalons) pour [project].
  static ProjectDocumentationCatalog buildCatalog({
    required SpecForgeProject project,
    required DomainCatalog domainCatalog,
    Iterable<String> persistedImpactedDomainIds = const <String>[],
  }) {
    final featureGroups = <FeatureDocumentationGroup>[];
    final releasesSet = <String>{};

    for (final initiative in project.initiatives) {
      for (final feature in initiative.features) {
        final effectiveRelease = feature.targetRelease.trim();
        if (effectiveRelease.isNotEmpty) {
          releasesSet.add(effectiveRelease);
        }
        featureGroups.add(
          FeatureDocumentationGroup(
            initiative: initiative,
            feature: feature,
            targetRelease: effectiveRelease,
            documents: _buildFeatureDocMetas(project, feature),
          ),
        );
      }
    }

    final impactAttribution = _resolveImpactAttribution(
      project: project,
      catalog: domainCatalog,
      persistedImpactedDomainIds: persistedImpactedDomainIds,
    );

    final impactedDomains = <ImpactedDomainDocumentation>[];
    final otherWorkspaceDomains = <ImpactedDomainDocumentation>[];

    for (final domain in domainCatalog.domains) {
      final attribution = impactAttribution[domain.id];
      final jalons = _buildDomainJalons(domain, domainCatalog);
      if (attribution != null) {
        impactedDomains.add(
          ImpactedDomainDocumentation(
            domain: domain,
            impactingFeatures: attribution.features,
            impactReasons: attribution.reasons,
            isDirectlyImpacted: true,
            jalons: jalons,
          ),
        );
      } else {
        otherWorkspaceDomains.add(
          ImpactedDomainDocumentation(
            domain: domain,
            impactingFeatures: const <SpecFeatureSpec>[],
            impactReasons: const <String>{},
            isDirectlyImpacted: false,
            jalons: jalons,
          ),
        );
      }
    }

    return ProjectDocumentationCatalog(
      project: project,
      featureGroups: featureGroups,
      targetReleases: releasesSet.toList(growable: false),
      impactedDomains: impactedDomains,
      otherWorkspaceDomains: otherWorkspaceDomains,
    );
  }

  /// Retourne le nombre de domaines applicatifs impactés par [project] dans [catalog].
  static int countImpactedDomains({
    required SpecForgeProject project,
    required DomainCatalog catalog,
    Iterable<String> persistedImpactedDomainIds = const <String>[],
  }) => _resolveImpactAttribution(
    project: project,
    catalog: catalog,
    persistedImpactedDomainIds: persistedImpactedDomainIds,
  ).length;

  /// Identifiants des domaines de [catalog] impactés par [project].
  static Set<String> impactedDomainIds({
    required SpecForgeProject project,
    required DomainCatalog catalog,
  }) => _resolveImpactAttribution(
    project: project,
    catalog: catalog,
  ).keys.toSet();

  /// Génère le document Markdown complet d'une Feature [group] pour la famille [kind].
  static String buildFeatureMarkdown({
    required SpecForgeProject project,
    required FeatureDocumentationGroup group,
    required FeatureDocKind kind,
    CompanyGlossary? companyGlossary,
  }) {
    final featureProject = project.selectFeature(group.feature.id);
    final rawMarkdown = switch (kind) {
      FeatureDocKind.specification => SpecMarkdownExporter.export(
        featureProject,
        companyGlossary: companyGlossary,
      ),
      FeatureDocKind.ux => UxMarkdownExporter.export(featureProject),
      FeatureDocKind.qa => QaMarkdownExporter.export(featureProject),
      FeatureDocKind.cost => CostMarkdownExporter.export(featureProject),
    };

    // Enrichit l'en-tête avec les métadonnées de la FEAT et de son initiative
    // afin d'identifier clairement le périmètre lors de la lecture ou de l'export.
    final f = group.feature;
    final init = group.initiative;
    final header = StringBuffer()
      ..writeln('# ${kind.label} — ${f.displayLabel}')
      ..writeln()
      ..writeln('- **Projet** : ${project.name}')
      ..writeln('- **Initiative** : ${init.displayLabel}')
      ..writeln('- **Feature** : `${f.displayLabel}` (${f.status.label} · Priorité ${f.priority.label})');
    if (group.targetRelease.isNotEmpty) {
      header.writeln('- **Lot / Jalon cible** : `${group.targetRelease}`');
    }
    if (f.description.trim().isNotEmpty) {
      header.writeln('- **Périmètre** : ${f.description.trim()}');
    }
    header
      ..writeln()
      ..writeln('---')
      ..writeln();

    // Retire uniquement le titre H1 redondant généré par l'exportateur sous-jacent.
    final lines = rawMarkdown.split('\n');
    final bodyStart = lines.isNotEmpty && lines.first.startsWith('# ') ? 1 : 0;
    final body = lines.sublist(bodyStart).join('\n').trimLeft();
    return '${header.toString()}$body';
  }

  /// Construit le [TechnicalDossierDocument] d'un domaine impacté pour un
  /// [jalon] donné (jalon figé ou état courant).
  static TechnicalDossierDocument buildTechnicalDossier({
    required ImpactedDomainDocumentation domainDoc,
    required ImpactedDomainJalonEntry jalon,
    required DomainCatalog domainCatalog,
    AdrCatalog? adrCatalog,
    SpecForgeProject? activeProject,
    DateTime? generatedAt,
  }) {
    return TechnicalDossierExporter.buildDossier(
      domain: domainDoc.domain,
      catalog: domainCatalog,
      adrCatalog: adrCatalog,
      activeProject: activeProject,
      scope: OpenSpecScope.domain,
      snapshot: jalon.snapshot,
      generatedAt: generatedAt,
    );
  }

  static List<FeatureSpecDocMeta> _buildFeatureDocMetas(
    SpecForgeProject project,
    SpecFeatureSpec feature,
  ) {
    final featureSlug = SpecStorageSlug.slugify(
      feature.code.trim().isNotEmpty ? feature.code : feature.name,
      fallback: 'feat',
    );
    final projectSlug = SpecStorageSlug.slugify(
      project.name,
      fallback: 'projet',
    );

    final specHasContent =
        feature.vision.hasContent ||
        feature.cahierDesCharges.hasContent ||
        feature.eventStorming.hasContent ||
        feature.impactAnalysis.hasContent ||
        feature.businessObjects.isNotEmpty ||
        feature.exampleMappings.isNotEmpty ||
        feature.businessRules.isNotEmpty;
    final specParts = <String>[
      if (feature.businessObjects.isNotEmpty)
        '${feature.businessObjects.length} obj.',
      if (feature.businessRules.isNotEmpty)
        '${feature.businessRules.length} RG',
      if (feature.cahierDesCharges.functionalRequirements.isNotEmpty)
        '${feature.cahierDesCharges.functionalRequirements.length} EXF',
    ];
    final specBadge = specParts.isNotEmpty
        ? specParts.join(' · ')
        : (specHasContent ? 'Renseigné' : 'Vide');

    final ux = feature.uxSpec;
    final uxBadge = ux.hasContent
        ? '${ux.journeys.length} parc. · ${ux.screens.length} écr.'
        : 'Vide';

    final qa = feature.qaSpec;
    final qaBadge = qa.hasContent
        ? '${qa.features.length} Gherkin · ${qa.totalTddCaseCount} TDD'
        : 'Vide';

    final cost = feature.costSpec;
    final costBadge = cost.hasContent
        ? '${cost.wbsItems.length} WBS · ${cost.runItems.length} Run'
        : 'Vide';

    return <FeatureSpecDocMeta>[
      FeatureSpecDocMeta(
        kind: FeatureDocKind.specification,
        title: 'Spécification métier — ${feature.displayLabel}',
        badge: specBadge,
        hasContent: specHasContent,
        filenameStem: '${projectSlug}_${featureSlug}_specification',
      ),
      FeatureSpecDocMeta(
        kind: FeatureDocKind.ux,
        title: 'UX & Parcours — ${feature.displayLabel}',
        badge: uxBadge,
        hasContent: ux.hasContent,
        filenameStem: '${projectSlug}_${featureSlug}_ux',
      ),
      FeatureSpecDocMeta(
        kind: FeatureDocKind.qa,
        title: 'BDD / Gherkin & TDD — ${feature.displayLabel}',
        badge: qaBadge,
        hasContent: qa.hasContent,
        filenameStem: '${projectSlug}_${featureSlug}_bdd_tdd',
      ),
      FeatureSpecDocMeta(
        kind: FeatureDocKind.cost,
        title: 'Estimation de coût IT — ${feature.displayLabel}',
        badge: costBadge,
        hasContent: cost.hasContent,
        filenameStem: '${projectSlug}_${featureSlug}_finops_couts',
      ),
    ];
  }

  static List<ImpactedDomainJalonEntry> _buildDomainJalons(
    FunctionalDomain domain,
    DomainCatalog catalog,
  ) {
    final currentModels =
        domain.contracts?.groups.fold<int>(
          0,
          (sum, g) => sum + g.children.length,
        ) ??
        0;
    final currentVos = catalog.resolvedValueObjectsForDomain(domain.id).length;
    final currentUseCases = domain.useCaseOrchestration?.useCases.length ?? 0;
    final currentSagas = domain.useCaseOrchestration?.sagas.length ?? 0;

    final entries = <ImpactedDomainJalonEntry>[
      ImpactedDomainJalonEntry(
        id: ImpactedDomainJalonEntry.currentStateId,
        domain: domain,
        snapshot: null,
        label: 'État courant',
        shortLabel: 'État courant',
        isActiveBaseline: false,
        modelsCount: currentModels,
        valueObjectsCount: currentVos,
        useCasesCount: currentUseCases,
        sagasCount: currentSagas,
      ),
    ];

    final sortedSnapshots = List<DomainIterationSnapshot>.from(
      domain.iterationSnapshots,
    )..sort((a, b) => b.iterationNumber.compareTo(a.iterationNumber));

    final activeBaselineId = domain.activeBaselineSnapshotId?.trim();
    for (final snap in sortedSnapshots) {
      entries.add(
        ImpactedDomainJalonEntry(
          id: 'snapshot:${snap.id}',
          domain: domain,
          snapshot: snap,
          label: 'Itération #${snap.iterationNumber} — ${snap.label}',
          shortLabel: 'Itér. #${snap.iterationNumber} · ${snap.label}',
          isActiveBaseline:
              activeBaselineId != null && activeBaselineId == snap.id,
          modelsCount: snap.models.length,
          valueObjectsCount: snap.valueObjects.length,
          useCasesCount: snap.useCases.length,
          sagasCount: snap.sagas.length,
        ),
      );
    }

    return entries;
  }

  static Map<String, ({List<SpecFeatureSpec> features, Set<String> reasons})>
  _resolveImpactAttribution({
    required SpecForgeProject project,
    required DomainCatalog catalog,
    Iterable<String> persistedImpactedDomainIds = const <String>[],
  }) {
    final validDomainIds = <String>{for (final d in catalog.domains) d.id};
    final featureById = <String, SpecFeatureSpec>{
      for (final f in project.allFeatures) f.id: f,
    };
    final featureByCode = <String, SpecFeatureSpec>{
      for (final f in project.allFeatures)
        if (f.code.trim().isNotEmpty) f.code.trim().toLowerCase(): f,
    };

    final featuresByDomain = <String, List<SpecFeatureSpec>>{};
    final featureIdsByDomain = <String, Set<String>>{};
    final reasonsByDomain = <String, Set<String>>{};

    void recordImpact(
      String domainId, {
      SpecFeatureSpec? feature,
      required String reason,
    }) {
      final cleanId = domainId.trim();
      if (cleanId.isEmpty || !validDomainIds.contains(cleanId)) return;
      final reasons = reasonsByDomain.putIfAbsent(cleanId, () => <String>{});
      reasons.add(reason);
      final list = featuresByDomain.putIfAbsent(
        cleanId,
        () => <SpecFeatureSpec>[],
      );
      final seen = featureIdsByDomain.putIfAbsent(cleanId, () => <String>{});
      if (feature != null && seen.add(feature.id)) {
        list.add(feature);
      }
    }

    // 1. Empreintes de promotion Design -> SpecOriginBaseline.projectId
    for (final domain in catalog.domains) {
      final contracts = domain.contracts;
      if (contracts == null) continue;
      for (final detail in contracts.details.values) {
        final origin = detail.specOrigin;
        if (origin == null || origin.projectId.trim() != project.id) continue;
        var matchedFeature = false;
        for (final contrib in origin.contributingFeatures) {
          final found =
              featureById[contrib.featureId.trim()] ??
              featureByCode[contrib.featureCode.trim().toLowerCase()];
          if (found != null) {
            recordImpact(
              domain.id,
              feature: found,
              reason: 'Promotion Design',
            );
            matchedFeature = true;
          }
        }
        if (!matchedFeature) {
          final fallback =
              featureById[origin.featureId.trim()] ??
              featureByCode[origin.featureCode.trim().toLowerCase()];
          recordImpact(
            domain.id,
            feature: fallback,
            reason: 'Promotion Design',
          );
        }
      }
    }

    // 2. Synchronisations Design, Analyse d'impact et Event Storming par FEAT
    for (final feature in project.allFeatures) {
      for (final baseline in feature.objectSyncBaselines.values) {
        if (baseline.sourceKind == ObjectSyncSourceKind.designDomain &&
            baseline.sourceDomainId.trim().isNotEmpty) {
          recordImpact(
            baseline.sourceDomainId,
            feature: feature,
            reason: 'Synchronisation Design',
          );
        }
      }
      for (final finding in feature.impactAnalysis.findings) {
        if (finding.status != ImpactDecisionStatus.rejected &&
            finding.targetDomainId.trim().isNotEmpty) {
          recordImpact(
            finding.targetDomainId,
            feature: feature,
            reason: 'Analyse d’impact',
          );
        }
      }
      for (final doc in feature.eventStorming.documents) {
        final docDomain = doc.meta.domain.trim().toLowerCase();
        final docCtx = doc.meta.boundedContext.trim().toLowerCase();
        for (final domain in catalog.domains) {
          final nameNorm = domain.name.trim().toLowerCase();
          final codeNorm = domain.domainCode.trim().toLowerCase();
          if ((docDomain.isNotEmpty &&
                  (docDomain == nameNorm || docDomain == codeNorm)) ||
              (docCtx.isNotEmpty &&
                  (docCtx == nameNorm || docCtx == codeNorm))) {
            recordImpact(
              domain.id,
              feature: feature,
              reason: 'Event Storming',
            );
          }
        }
      }
    }

    // 3. Domaines persistés sur le résumé projet (project.json)
    for (final persistedId in persistedImpactedDomainIds) {
      if (!reasonsByDomain.containsKey(persistedId.trim())) {
        recordImpact(persistedId, reason: 'Référencé par le projet');
      }
    }

    return <String, ({List<SpecFeatureSpec> features, Set<String> reasons})>{
      for (final domainId in reasonsByDomain.keys)
        domainId: (
          features: featuresByDomain[domainId] ?? const <SpecFeatureSpec>[],
          reasons: reasonsByDomain[domainId] ?? const <String>{},
        ),
    };
  }
}
