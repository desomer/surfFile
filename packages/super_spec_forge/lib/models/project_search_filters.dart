/// Modèles immuables et moteur déterministe de filtrage/tri pour la recherche
/// de projets du workspace ([ProjectSearchFilterState], [ProjectSearchEngine]).
library;

import 'package:flutter/foundation.dart';

import 'domain_catalog.dart';
import 'feature_object_sync_baseline.dart';
import 'impact_analysis_spec.dart';
import 'spec_forge_project.dart';
import 'spec_forge_stage.dart';
import '../services/spec_project_store.dart';

/// Champ de date utilisé par les filtres temporels de la recherche de projets.
enum ProjectSearchDateTarget {
  /// Filtre sur la date de dernière modification ([SpecProjectSummary.updatedAt]).
  updatedAt('Modifié le'),

  /// Filtre sur la date de création ([SpecProjectSummary.createdAt]).
  createdAt('Créé le');

  /// Construit une cible de date.
  const ProjectSearchDateTarget(this.label);

  /// Libellé affiché dans l'interface.
  final String label;

  /// Résout une cible de date depuis JSON ou un alias courant.
  static ProjectSearchDateTarget? tryParse(Object? raw) {
    if (raw is ProjectSearchDateTarget) return raw;
    if (raw is String) {
      final norm = raw.trim().toLowerCase().replaceAll(RegExp(r'[\s_-]+'), '');
      switch (norm) {
        case 'updatedat':
        case 'updated':
        case 'modifie':
        case 'modifié':
        case 'modification':
          return ProjectSearchDateTarget.updatedAt;
        case 'createdat':
        case 'created':
        case 'cree':
        case 'créé':
        case 'creation':
        case 'création':
          return ProjectSearchDateTarget.createdAt;
      }
    }
    return null;
  }
}

/// Préréglages de période de date dans la recherche de projets.
enum ProjectSearchDatePreset {
  /// Aucune restriction de date.
  all('Toutes les dates'),

  /// Projets du jour courant.
  today('Aujourd’hui'),

  /// Projets des 7 derniers jours.
  last7Days('7 derniers jours'),

  /// Projets des 30 derniers jours.
  last30Days('30 derniers jours'),

  /// Projets des 90 derniers jours.
  last90Days('90 derniers jours'),

  /// Projets de l'année civile courante.
  thisYear('Cette année'),

  /// Période libre sélectionnée via un sélecteur de plage de dates.
  custom('Période personnalisée');

  /// Construit un préréglage de date.
  const ProjectSearchDatePreset(this.label);

  /// Libellé affiché dans l'interface.
  final String label;

  /// Résout un préréglage de date depuis JSON ou un alias courant.
  static ProjectSearchDatePreset? tryParse(Object? raw) {
    if (raw is ProjectSearchDatePreset) return raw;
    if (raw is String) {
      final norm = raw.trim().toLowerCase().replaceAll(RegExp(r'[\s_-]+'), '');
      switch (norm) {
        case 'all':
        case 'toutes':
        case 'any':
        case 'none':
          return ProjectSearchDatePreset.all;
        case 'today':
        case 'aujourdhui':
        case 'aujourd’hui':
          return ProjectSearchDatePreset.today;
        case 'last7days':
        case '7days':
        case 'week':
        case 'semaine':
          return ProjectSearchDatePreset.last7Days;
        case 'last30days':
        case '30days':
        case 'month':
        case 'mois':
          return ProjectSearchDatePreset.last30Days;
        case 'last90days':
        case '90days':
        case 'quarter':
        case 'trimestre':
          return ProjectSearchDatePreset.last90Days;
        case 'thisyear':
        case 'year':
        case 'annee':
        case 'année':
          return ProjectSearchDatePreset.thisYear;
        case 'custom':
        case 'range':
        case 'periode':
        case 'période':
          return ProjectSearchDatePreset.custom;
      }
    }
    return null;
  }
}

/// Critères de tri disponibles dans la recherche de projets.
enum ProjectSearchSortOrder {
  /// Dernière modification la plus récente en premier.
  updatedDesc('Modifié (récent → ancien)'),

  /// Dernière modification la plus ancienne en premier.
  updatedAsc('Modifié (ancien → récent)'),

  /// Date de création la plus récente en premier.
  createdDesc('Créé (récent → ancien)'),

  /// Ordre alphabétique croissant sur le nom.
  nameAsc('Nom (A → Z)'),

  /// Ordre alphabétique décroissant sur le nom.
  nameDesc('Nom (Z → A)'),

  /// Nombre d'objets métiers décroissant.
  objectsDesc('Plus d’objets métiers');

  /// Construit un critère de tri.
  const ProjectSearchSortOrder(this.label);

  /// Libellé affiché dans le menu de tri.
  final String label;

  /// Résout un critère de tri depuis JSON ou un alias courant.
  static ProjectSearchSortOrder? tryParse(Object? raw) {
    if (raw is ProjectSearchSortOrder) return raw;
    if (raw is String) {
      final norm = raw.trim().toLowerCase().replaceAll(RegExp(r'[\s_-]+'), '');
      for (final value in ProjectSearchSortOrder.values) {
        if (value.name.toLowerCase() == norm) return value;
      }
      switch (norm) {
        case 'recent':
        case 'newest':
        case 'latest':
          return ProjectSearchSortOrder.updatedDesc;
        case 'oldest':
          return ProjectSearchSortOrder.updatedAsc;
        case 'created':
          return ProjectSearchSortOrder.createdDesc;
        case 'name':
        case 'alpha':
        case 'az':
          return ProjectSearchSortOrder.nameAsc;
        case 'za':
          return ProjectSearchSortOrder.nameDesc;
        case 'objects':
        case 'mostobjects':
          return ProjectSearchSortOrder.objectsDesc;
      }
    }
    return null;
  }
}

/// Filtres booléens sur les livrables produits par un projet.
enum ProjectSearchDeliverableFilter {
  /// Au moins un objet métier modélisé.
  hasObjects('Objets métiers'),

  /// Au moins une règle de gestion RG formalisée.
  hasRules('Règles RG'),

  /// Au moins un parcours ou écran UX conçu.
  hasUx('UX (parcours / écrans)'),

  /// Au moins une feature Gherkin ou un cas TDD.
  hasQa('QA (Gherkin / TDD)'),

  /// Au moins un lot WBS ou poste Run chiffré.
  hasCost('Chiffrage IT'),

  /// Projet découpé en plusieurs features.
  multiFeature('Multi-features');

  /// Construit un filtre de livrable.
  const ProjectSearchDeliverableFilter(this.label);

  /// Libellé affiché dans la puce de filtre.
  final String label;

  /// Résout un filtre de livrable depuis JSON ou un alias courant.
  static ProjectSearchDeliverableFilter? tryParse(Object? raw) {
    if (raw is ProjectSearchDeliverableFilter) return raw;
    if (raw is String) {
      final norm = raw.trim().toLowerCase().replaceAll(RegExp(r'[\s_-]+'), '');
      for (final value in ProjectSearchDeliverableFilter.values) {
        if (value.name.toLowerCase() == norm) return value;
      }
      switch (norm) {
        case 'objects':
        case 'businessobjects':
        case 'objets':
          return ProjectSearchDeliverableFilter.hasObjects;
        case 'rules':
        case 'businessrules':
        case 'rg':
        case 'regles':
        case 'règles':
          return ProjectSearchDeliverableFilter.hasRules;
        case 'ux':
        case 'screens':
        case 'journeys':
          return ProjectSearchDeliverableFilter.hasUx;
        case 'qa':
        case 'gherkin':
        case 'tdd':
        case 'tests':
          return ProjectSearchDeliverableFilter.hasQa;
        case 'cost':
        case 'costs':
        case 'finops':
        case 'chiffrage':
        case 'wbs':
          return ProjectSearchDeliverableFilter.hasCost;
        case 'multifeature':
        case 'multifeatures':
          return ProjectSearchDeliverableFilter.multiFeature;
      }
    }
    return null;
  }
}

/// État immuable des filtres, du tri et de l'éventuelle sélection IA dans la
/// page « Recherche de projet ».
@immutable
class ProjectSearchFilterState {
  /// Identifiant sentinelle filtrant les projets sans aucun domaine applicatif lié.
  static const String noDomainFilterId = '__no_domain__';

  /// Construit un état de filtres de recherche de projets.
  ProjectSearchFilterState({
    this.query = '',
    this.dateTarget = ProjectSearchDateTarget.updatedAt,
    this.datePreset = ProjectSearchDatePreset.all,
    this.customStartDate,
    this.customEndDate,
    Set<String> selectedDomainIds = const <String>{},
    this.selectedStage,
    Set<ProjectSearchDeliverableFilter> selectedDeliverables =
        const <ProjectSearchDeliverableFilter>{},
    this.sortOrder = ProjectSearchSortOrder.updatedDesc,
    Set<String> aiMatchedProjectIds = const <String>{},
    this.aiShortlistLabel = '',
  }) : selectedDomainIds = Set<String>.unmodifiable(selectedDomainIds),
       selectedDeliverables = Set<ProjectSearchDeliverableFilter>.unmodifiable(
         selectedDeliverables,
       ),
       aiMatchedProjectIds = Set<String>.unmodifiable(aiMatchedProjectIds);

  /// État vierge par défaut (aucun filtre actif, tri par modification récente).
  static final ProjectSearchFilterState initial = ProjectSearchFilterState();

  /// Requête plein texte saisie dans la barre de recherche.
  final String query;

  /// Champ temporel ciblé par le filtre de date (`updatedAt` ou `createdAt`).
  final ProjectSearchDateTarget dateTarget;

  /// Préréglage de période actif.
  final ProjectSearchDatePreset datePreset;

  /// Borne de début incluse lorsque [datePreset] vaut [ProjectSearchDatePreset.custom].
  final DateTime? customStartDate;

  /// Borne de fin incluse lorsque [datePreset] vaut [ProjectSearchDatePreset.custom].
  final DateTime? customEndDate;

  /// Identifiants de domaines applicatifs filtrés (peut contenir [noDomainFilterId]).
  final Set<String> selectedDomainIds;

  /// Étape du Wizard Spec filtrée (`null` = toutes les étapes).
  final SpecForgeStage? selectedStage;

  /// Filtres booléens actifs sur les livrables produits.
  final Set<ProjectSearchDeliverableFilter> selectedDeliverables;

  /// Ordre de tri actif de la liste des résultats.
  final ProjectSearchSortOrder sortOrder;

  /// Sous-ensemble explicite d'identifiants de projets ciblés par l'assistant IA
  /// (vide = aucune restriction par sélection IA).
  final Set<String> aiMatchedProjectIds;

  /// Libellé court décrivant la sélection IA active (ex. `Objets Facture`).
  final String aiShortlistLabel;

  /// Vrai lorsqu'au moins un filtre (ou une sélection IA) restreint les résultats.
  bool get hasActiveFilters =>
      query.trim().isNotEmpty ||
      datePreset != ProjectSearchDatePreset.all ||
      selectedDomainIds.isNotEmpty ||
      selectedStage != null ||
      selectedDeliverables.isNotEmpty ||
      aiMatchedProjectIds.isNotEmpty;

  /// Retourne une copie modifiée de cet état de filtres.
  ProjectSearchFilterState copyWith({
    String? query,
    ProjectSearchDateTarget? dateTarget,
    ProjectSearchDatePreset? datePreset,
    DateTime? customStartDate,
    bool clearCustomDateRange = false,
    DateTime? customEndDate,
    Set<String>? selectedDomainIds,
    SpecForgeStage? selectedStage,
    bool clearSelectedStage = false,
    Set<ProjectSearchDeliverableFilter>? selectedDeliverables,
    ProjectSearchSortOrder? sortOrder,
    Set<String>? aiMatchedProjectIds,
    String? aiShortlistLabel,
  }) => ProjectSearchFilterState(
    query: query ?? this.query,
    dateTarget: dateTarget ?? this.dateTarget,
    datePreset: datePreset ?? this.datePreset,
    customStartDate: clearCustomDateRange
        ? null
        : (customStartDate ?? this.customStartDate),
    customEndDate: clearCustomDateRange
        ? null
        : (customEndDate ?? this.customEndDate),
    selectedDomainIds: selectedDomainIds ?? this.selectedDomainIds,
    selectedStage: clearSelectedStage
        ? null
        : (selectedStage ?? this.selectedStage),
    selectedDeliverables: selectedDeliverables ?? this.selectedDeliverables,
    sortOrder: sortOrder ?? this.sortOrder,
    aiMatchedProjectIds: aiMatchedProjectIds ?? this.aiMatchedProjectIds,
    aiShortlistLabel: aiShortlistLabel ?? this.aiShortlistLabel,
  );

  /// Sérialise l'état des filtres en JSON lisible (contexte & outils IA).
  Map<String, Object?> toJson() => <String, Object?>{
    'query': query,
    'dateTarget': dateTarget.name,
    'datePreset': datePreset.name,
    if (customStartDate != null)
      'customStartDate': _formatIsoDate(customStartDate!),
    if (customEndDate != null) 'customEndDate': _formatIsoDate(customEndDate!),
    'selectedDomainIds': selectedDomainIds.toList(),
    'selectedStage': selectedStage?.name,
    'selectedDeliverables': [for (final d in selectedDeliverables) d.name],
    'sortOrder': sortOrder.name,
    if (aiMatchedProjectIds.isNotEmpty) ...<String, Object?>{
      'aiMatchedProjectIds': aiMatchedProjectIds.toList(),
      if (aiShortlistLabel.trim().isNotEmpty)
        'aiShortlistLabel': aiShortlistLabel.trim(),
    },
    'hasActiveFilters': hasActiveFilters,
  };

  static String _formatIsoDate(DateTime date) {
    final local = date.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ProjectSearchFilterState &&
          other.query == query &&
          other.dateTarget == dateTarget &&
          other.datePreset == datePreset &&
          other.customStartDate == customStartDate &&
          other.customEndDate == customEndDate &&
          setEquals(other.selectedDomainIds, selectedDomainIds) &&
          other.selectedStage == selectedStage &&
          setEquals(other.selectedDeliverables, selectedDeliverables) &&
          other.sortOrder == sortOrder &&
          setEquals(other.aiMatchedProjectIds, aiMatchedProjectIds) &&
          other.aiShortlistLabel == aiShortlistLabel;

  @override
  int get hashCode => Object.hash(
    query,
    dateTarget,
    datePreset,
    customStartDate,
    customEndDate,
    Object.hashAllUnordered(selectedDomainIds),
    selectedStage,
    Object.hashAllUnordered(selectedDeliverables),
    sortOrder,
    Object.hashAllUnordered(aiMatchedProjectIds),
    aiShortlistLabel,
  );
}

/// Moteur déterministe de résolution des domaines impactés, de filtrage et de
/// tri partagé entre l'interface `ProjectSearchView` et les outils IA.
abstract final class ProjectSearchEngine {
  /// Résout l'ensemble des identifiants de domaines fonctionnels impactés par
  /// chaque projet en croisant :
  /// 1. les empreintes de promotion (`ContractDetails.specOrigin.projectId`),
  /// 2. les synchronisations persistées dans `project.json` (`impactedDomainIds`),
  /// 3. les synchronisations temps réel du projet actif en mémoire.
  static Map<String, Set<String>> resolveImpactedDomainsByProject({
    required List<SpecProjectSummary> projects,
    required DomainCatalog catalog,
    SpecForgeProject? activeProject,
  }) {
    final result = <String, Set<String>>{
      for (final p in projects) p.id: <String>{...p.impactedDomainIds},
    };
    final validDomainIds = <String>{for (final d in catalog.domains) d.id};

    // 1. Promotions Design -> SpecOriginBaseline.projectId
    for (final domain in catalog.domains) {
      final contracts = domain.contracts;
      if (contracts == null) continue;
      for (final detail in contracts.details.values) {
        final originProjectId = detail.specOrigin?.projectId.trim();
        if (originProjectId != null &&
            originProjectId.isNotEmpty &&
            result.containsKey(originProjectId)) {
          result[originProjectId]!.add(domain.id);
        }
      }
    }

    // 2. Projet actif en mémoire (synchronisations Design & Event Storming)
    if (activeProject != null && result.containsKey(activeProject.id)) {
      final targetSet = result[activeProject.id]!;
      for (final feature in activeProject.allFeatures) {
        for (final baseline in feature.objectSyncBaselines.values) {
          if (baseline.sourceKind == ObjectSyncSourceKind.designDomain &&
              baseline.sourceDomainId.trim().isNotEmpty) {
            targetSet.add(baseline.sourceDomainId.trim());
          }
        }
        for (final finding in feature.impactAnalysis.findings) {
          if (finding.status != ImpactDecisionStatus.rejected &&
              finding.targetDomainId.trim().isNotEmpty) {
            targetSet.add(finding.targetDomainId.trim());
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
              targetSet.add(domain.id);
            }
          }
        }
      }
    }

    // Conserve uniquement les domaines encore présents dans le catalogue.
    for (final entry in result.entries) {
      entry.value.removeWhere((id) => !validDomainIds.contains(id));
    }
    return result;
  }

  /// Date effective utilisée pour comparer [summary] selon [target].
  static DateTime effectiveDateOf(
    SpecProjectSummary summary,
    ProjectSearchDateTarget target,
  ) => switch (target) {
    ProjectSearchDateTarget.updatedAt => summary.updatedAt.toLocal(),
    ProjectSearchDateTarget.createdAt =>
      (summary.createdAt ?? summary.updatedAt).toLocal(),
  };

  /// Indique si [summary] respecte le filtre temporel porté par [filters].
  static bool matchesDateFilter(
    SpecProjectSummary summary,
    ProjectSearchFilterState filters, {
    DateTime? now,
  }) {
    if (filters.datePreset == ProjectSearchDatePreset.all) return true;
    final date = effectiveDateOf(summary, filters.dateTarget);
    final nowLocal = (now ?? DateTime.now()).toLocal();
    final startOfToday = DateTime(nowLocal.year, nowLocal.month, nowLocal.day);

    switch (filters.datePreset) {
      case ProjectSearchDatePreset.all:
        return true;
      case ProjectSearchDatePreset.today:
        return !date.isBefore(startOfToday);
      case ProjectSearchDatePreset.last7Days:
        return !date.isBefore(startOfToday.subtract(const Duration(days: 6)));
      case ProjectSearchDatePreset.last30Days:
        return !date.isBefore(startOfToday.subtract(const Duration(days: 29)));
      case ProjectSearchDatePreset.last90Days:
        return !date.isBefore(startOfToday.subtract(const Duration(days: 89)));
      case ProjectSearchDatePreset.thisYear:
        return date.year == nowLocal.year;
      case ProjectSearchDatePreset.custom:
        final rawStart = filters.customStartDate;
        final rawEnd = filters.customEndDate;
        if (rawStart == null && rawEnd == null) return true;
        if (rawStart != null) {
          final localStart = rawStart.toLocal();
          final start = DateTime(
            localStart.year,
            localStart.month,
            localStart.day,
          );
          if (date.isBefore(start)) return false;
        }
        if (rawEnd != null) {
          final localEnd = rawEnd.toLocal();
          final endExclusive = DateTime(
            localEnd.year,
            localEnd.month,
            localEnd.day,
          ).add(const Duration(days: 1));
          if (!date.isBefore(endExclusive)) return false;
        }
        return true;
    }
  }

  /// Indique si [summary] possède tous les livrables requis dans [deliverables].
  static bool matchesDeliverables(
    SpecProjectSummary summary,
    Set<ProjectSearchDeliverableFilter> deliverables,
  ) {
    for (final filter in deliverables) {
      final ok = switch (filter) {
        ProjectSearchDeliverableFilter.hasObjects => summary.objectCount > 0,
        ProjectSearchDeliverableFilter.hasRules => summary.ruleCount > 0,
        ProjectSearchDeliverableFilter.hasUx =>
          summary.journeyCount > 0 || summary.screenCount > 0,
        ProjectSearchDeliverableFilter.hasQa =>
          summary.featureCount > 0 || summary.tddCaseCount > 0,
        ProjectSearchDeliverableFilter.hasCost =>
          summary.wbsItemCount > 0 || summary.runItemCount > 0,
        ProjectSearchDeliverableFilter.multiFeature =>
          summary.specFeatureCount > 1,
      };
      if (!ok) return false;
    }
    return true;
  }

  /// Indique si [summary] correspond à la requête plein texte [query].
  static bool matchesQuery(
    SpecProjectSummary summary,
    String query,
    Set<String> domainIds,
    Map<String, FunctionalDomain> domainById,
  ) {
    final needle = query.trim().toLowerCase();
    if (needle.isEmpty) return true;
    if (summary.name.toLowerCase().contains(needle) ||
        summary.initialIdea.toLowerCase().contains(needle) ||
        summary.activeFeatureName.toLowerCase().contains(needle) ||
        summary.currentStage.title.toLowerCase().contains(needle) ||
        summary.id.toLowerCase().contains(needle) ||
        (summary.folderName?.toLowerCase().contains(needle) ?? false)) {
      return true;
    }
    for (final domainId in domainIds) {
      final domain = domainById[domainId];
      if (domain != null &&
          (domain.name.toLowerCase().contains(needle) ||
              domain.domainCode.toLowerCase().contains(needle))) {
        return true;
      }
    }
    return false;
  }

  /// Indique si les domaines impactés [projectDomainIds] correspondent au filtre [selectedDomainIds].
  static bool matchesDomains(
    Set<String> projectDomainIds,
    Set<String> selectedDomainIds,
  ) {
    if (selectedDomainIds.isEmpty) return true;
    final wantsUnassigned = selectedDomainIds.contains(
      ProjectSearchFilterState.noDomainFilterId,
    );
    if (wantsUnassigned && projectDomainIds.isEmpty) return true;
    for (final selectedId in selectedDomainIds) {
      if (selectedId == ProjectSearchFilterState.noDomainFilterId) continue;
      if (projectDomainIds.contains(selectedId)) return true;
    }
    return false;
  }

  /// Trie [items] selon [sortOrder].
  static List<SpecProjectSummary> sortProjects(
    List<SpecProjectSummary> items,
    ProjectSearchSortOrder sortOrder,
  ) {
    final sorted = List<SpecProjectSummary>.of(items);
    sorted.sort((a, b) => switch (sortOrder) {
      ProjectSearchSortOrder.updatedDesc => b.updatedAt.compareTo(a.updatedAt),
      ProjectSearchSortOrder.updatedAsc => a.updatedAt.compareTo(b.updatedAt),
      ProjectSearchSortOrder.createdDesc => (b.createdAt ?? b.updatedAt)
          .compareTo(a.createdAt ?? a.updatedAt),
      ProjectSearchSortOrder.nameAsc => a.name.toLowerCase().compareTo(
        b.name.toLowerCase(),
      ),
      ProjectSearchSortOrder.nameDesc => b.name.toLowerCase().compareTo(
        a.name.toLowerCase(),
      ),
      ProjectSearchSortOrder.objectsDesc => b.objectCount.compareTo(
        a.objectCount,
      ),
    });
    return sorted;
  }

  /// Filtre et trie [projects] selon [filters] et [catalog].
  static List<SpecProjectSummary> filterAndSort({
    required List<SpecProjectSummary> projects,
    required ProjectSearchFilterState filters,
    required DomainCatalog catalog,
    SpecForgeProject? activeProject,
    Map<String, Set<String>>? precomputedImpactedByProject,
    DateTime? now,
  }) {
    final domainById = <String, FunctionalDomain>{
      for (final d in catalog.domains) d.id: d,
    };
    final impactedByProject =
        precomputedImpactedByProject ??
        resolveImpactedDomainsByProject(
          projects: projects,
          catalog: catalog,
          activeProject: activeProject,
        );

    final matched = projects.where((summary) {
      if (filters.aiMatchedProjectIds.isNotEmpty &&
          !filters.aiMatchedProjectIds.contains(summary.id)) {
        return false;
      }
      final domIds = impactedByProject[summary.id] ?? const <String>{};
      if (!matchesQuery(summary, filters.query, domIds, domainById)) {
        return false;
      }
      if (!matchesDateFilter(summary, filters, now: now)) return false;
      if (!matchesDomains(domIds, filters.selectedDomainIds)) return false;
      if (filters.selectedStage != null &&
          summary.currentStage != filters.selectedStage) {
        return false;
      }
      if (!matchesDeliverables(summary, filters.selectedDeliverables)) {
        return false;
      }
      return true;
    }).toList();

    return sortProjects(matched, filters.sortOrder);
  }
}
