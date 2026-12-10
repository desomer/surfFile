/// État immuable de navigation, d'onglets, de filtres et de tri de l'atelier
/// « Demandes & Triage Run » / « Backlog de build » ([RequestsBacklogScope],
/// [RunRequestsUiState], [RunRequestsViewMode], [RunRequestSortMode],
/// [RunRequestMatrixImpactAxis], [RunRequestMatrixHorizontalAxis]).
library;

import 'package:flutter/foundation.dart';

import 'run_recurring_task.dart';
import 'run_request.dart';

/// Périmètre de persistance d'un backlog de demandes (`run` ou `build`).
enum RequestsBacklogScope {
  /// Backlog Demandes & Triage Run (`<workspace>/run/`).
  run(
    id: 'run',
    label: 'Demandes & Triage Run',
    shortLabel: 'Run',
    defaultAuthor: 'Équipe Run',
    assistantTitle: 'Assistant Demandes Run',
    contextTitle: 'Assistant Demandes & Triage Run',
    contextKey: 'run_requests',
    folderName: 'run',
  ),

  /// Backlog de build (`<workspace>/build_backlog/`).
  build(
    id: 'build',
    label: 'Backlog de build',
    shortLabel: 'Build',
    defaultAuthor: 'Équipe Build',
    assistantTitle: 'Assistant Backlog de build',
    contextTitle: 'Assistant Backlog de build',
    contextKey: 'build_backlog',
    folderName: 'build_backlog',
  );

  /// Construit un périmètre de backlog.
  const RequestsBacklogScope({
    required this.id,
    required this.label,
    required this.shortLabel,
    required this.defaultAuthor,
    required this.assistantTitle,
    required this.contextTitle,
    required this.contextKey,
    required this.folderName,
  });

  /// Identifiant stable (`run` ou `build`).
  final String id;

  /// Libellé principal affiché dans les vues et en-têtes.
  final String label;

  /// Libellé court (`Run` ou `Build`).
  final String shortLabel;

  /// Auteur par défaut pour la journalisation des actions manuelles.
  final String defaultAuthor;

  /// Titre court du volet de chat IA.
  final String assistantTitle;

  /// Titre complet utilisé dans l'inspecteur de contexte IA.
  final String contextTitle;

  /// Clé de contexte IA pour le cache d'inspection.
  final String contextKey;

  /// Nom du sous-dossier de persistance dans le workspace.
  final String folderName;
}

/// Mode d'affichage / onglet actif dans l'atelier Demandes Run.
enum RunRequestsViewMode {
  /// Liste filtrable à gauche + fiche détaillée à droite.
  masterDetail('Liste & Fiche'),

  /// Tableau Kanban organisé par statut de cycle de vie.
  kanban('Kanban'),

  /// Synthèse KPI + Matrice Impact × Complexité / Risque.
  matrix('Matrice');

  /// Construit un mode d'affichage.
  const RunRequestsViewMode(this.label);

  /// Libellé court affiché sur l'onglet.
  final String label;

  /// Résout un mode depuis JSON ou nom d'onglet.
  static RunRequestsViewMode? tryFromJson(Object? raw) {
    if (raw is! String) return null;
    final norm = _normToken(raw);
    for (final value in values) {
      if (_normToken(value.name) == norm || _normToken(value.label) == norm) {
        return value;
      }
    }
    if (norm == 'list' || norm == 'liste' || norm == 'detail' || norm == 'fiche') {
      return RunRequestsViewMode.masterDetail;
    }
    if (norm == 'board' || norm == 'tableau') return RunRequestsViewMode.kanban;
    if (norm == 'matrice' || norm == 'synthese') return RunRequestsViewMode.matrix;
    return null;
  }
}

/// Critère de tri de la liste des demandes Run.
enum RunRequestSortMode {
  /// Score de priorisation décroissant.
  priority('Priorité'),

  /// Code `REQ-xxx` croissant.
  code('Code'),

  /// Date de dernière modification décroissante.
  updated('Récentes');

  /// Construit un critère de tri.
  const RunRequestSortMode(this.label);

  /// Libellé court affiché dans l'UI.
  final String label;

  /// Résout un tri depuis JSON.
  static RunRequestSortMode? tryFromJson(Object? raw) {
    if (raw is! String) return null;
    final norm = _normToken(raw);
    for (final value in values) {
      if (_normToken(value.name) == norm || _normToken(value.label) == norm) {
        return value;
      }
    }
    if (norm == 'priorite' || norm == 'score') return RunRequestSortMode.priority;
    if (norm == 'recent' || norm == 'date') return RunRequestSortMode.updated;
    return null;
  }
}

/// Axe vertical d'impact utilisé dans la matrice de priorisation.
enum RunRequestMatrixImpactAxis {
  /// Plus haut impact entre business et technique.
  max('Impact Max (B/T)'),

  /// Impact métier uniquement.
  business('Impact Business'),

  /// Impact technique uniquement.
  technical('Impact Technique');

  /// Construit un axe vertical d'impact.
  const RunRequestMatrixImpactAxis(this.label);

  /// Libellé affiché.
  final String label;

  /// Résout un axe vertical depuis JSON.
  static RunRequestMatrixImpactAxis? tryFromJson(Object? raw) {
    if (raw is! String) return null;
    final norm = _normToken(raw);
    for (final value in values) {
      if (_normToken(value.name) == norm || _normToken(value.label) == norm) {
        return value;
      }
    }
    if (norm == 'metier') return RunRequestMatrixImpactAxis.business;
    if (norm == 'technique' || norm == 'tech') {
      return RunRequestMatrixImpactAxis.technical;
    }
    return null;
  }
}

/// Axe horizontal de la matrice de priorisation.
enum RunRequestMatrixHorizontalAxis {
  /// Complexité (`low`, `medium`, `high`).
  complexity('Complexité'),

  /// Risque (`low`, `medium`, `high`).
  risk('Risque');

  /// Construit un axe horizontal.
  const RunRequestMatrixHorizontalAxis(this.label);

  /// Libellé affiché.
  final String label;

  /// Résout un axe horizontal depuis JSON.
  static RunRequestMatrixHorizontalAxis? tryFromJson(Object? raw) {
    if (raw is! String) return null;
    final norm = _normToken(raw);
    for (final value in values) {
      if (_normToken(value.name) == norm || _normToken(value.label) == norm) {
        return value;
      }
    }
    if (norm == 'complexite') return RunRequestMatrixHorizontalAxis.complexity;
    if (norm == 'risque') return RunRequestMatrixHorizontalAxis.risk;
    return null;
  }
}

/// Identifiants stables des 6 vues rapides intégrées de l'atelier Demandes Run.
abstract final class RunRequestBuiltInQuickViews {
  /// Incidents et impacts critiques ouverts.
  static const String criticalIncidents = 'preset_critical_incidents';

  /// Fort impact (`High`/`Critical`) et complexité faible (`Low`).
  static const String quickWins = 'preset_quick_wins';

  /// Demandes ouvertes nécessitant un arbitrage ADR non encore lié.
  static const String needsAdr = 'preset_needs_adr';

  /// Demandes ouvertes actuellement bloquées par une autre demande ouverte.
  static const String blocked = 'preset_blocked';

  /// Demandes ouvertes stagnantes depuis au moins 7 jours dans leur statut courant.
  static const String stagnant = 'preset_stagnant';

  /// Demandes ouvertes en dépassement de SLA.
  static const String slaBreached = 'preset_sla_breached';

  /// Tous les identifiants de vues rapides intégrées.
  static const Set<String> allIds = <String>{
    criticalIncidents,
    quickWins,
    needsAdr,
    blocked,
    stagnant,
    slaBreached,
  };

  /// Résout un alias libre ou un identifiant vers un preset intégré.
  static String? resolveId(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final norm = _normToken(raw);
    if (norm == _normToken(criticalIncidents) ||
        norm == 'criticalincidents' ||
        norm == 'incidentscritiques') {
      return criticalIncidents;
    }
    if (norm == _normToken(quickWins) || norm == 'quickwins') {
      return quickWins;
    }
    if (norm == _normToken(needsAdr) ||
        norm == 'needsadr' ||
        norm == 'aarbitreradr' ||
        norm == 'adr') {
      return needsAdr;
    }
    if (norm == _normToken(blocked) ||
        norm == 'blocked' ||
        norm == 'bloquees' ||
        norm == 'bloquee') {
      return blocked;
    }
    if (norm == _normToken(stagnant) ||
        norm == 'stagnant' ||
        norm == 'stagnantes') {
      return stagnant;
    }
    if (norm == _normToken(slaBreached) ||
        norm == 'slabreached' ||
        norm == 'sladepasse' ||
        norm == 'sla') {
      return slaBreached;
    }
    return null;
  }
}

/// État complet (filtres, onglet actif, sélection et options Kanban/Matrice)
/// partagé entre `RunRequestsView`, `SpecForgeController` et les outils IA.
@immutable
class RunRequestsUiState {
  /// Crée un état UI pour l'atelier Demandes Run.
  const RunRequestsUiState({
    this.viewMode = RunRequestsViewMode.masterDetail,
    this.selectedRequestId,
    this.searchQuery = '',
    this.typeFilter,
    this.statusFilter,
    this.onlyOpen = false,
    this.businessImpactFilter,
    this.technicalImpactFilter,
    this.complexityFilter,
    this.riskFilter,
    this.onlyBlocked = false,
    this.onlySlaBreached = false,
    this.onlyMissingAdr = false,
    this.quickWinsOnly = false,
    this.criticalIncidentsOnly = false,
    this.minStagnantDays,
    this.activeQuickViewId,
    this.sortMode = RunRequestSortMode.priority,
    this.hideClosedKanban = false,
    this.matrixImpactAxis = RunRequestMatrixImpactAxis.max,
    this.matrixHorizontalAxis = RunRequestMatrixHorizontalAxis.complexity,
  });

  /// État par défaut à l'ouverture de l'atelier.
  static const RunRequestsUiState initial = RunRequestsUiState();

  /// Onglet / mode de visualisation actif (`masterDetail`, `kanban`, `matrix`).
  final RunRequestsViewMode viewMode;

  /// Identifiant de la demande sélectionnée dans l'atelier.
  final String? selectedRequestId;

  /// Recherche texte libre.
  final String searchQuery;

  /// Filtre par typologie.
  final RunRequestType? typeFilter;

  /// Filtre par statut.
  final RunRequestStatus? statusFilter;

  /// N'afficher que les demandes ouvertes.
  final bool onlyOpen;

  /// Filtre par impact métier.
  final RunImpactLevel? businessImpactFilter;

  /// Filtre par impact technique.
  final RunImpactLevel? technicalImpactFilter;

  /// Filtre par complexité.
  final RunRequestLevel? complexityFilter;

  /// Filtre par risque.
  final RunRequestLevel? riskFilter;

  /// N'afficher que les demandes actuellement bloquées.
  final bool onlyBlocked;

  /// N'afficher que les demandes hors SLA.
  final bool onlySlaBreached;

  /// N'afficher que les demandes nécessitant un arbitrage ADR.
  final bool onlyMissingAdr;

  /// Filtre preset Quick Wins (`maxImpact >= high && complexity == low`).
  final bool quickWinsOnly;

  /// Filtre preset Incidents ou impacts critiques.
  final bool criticalIncidentsOnly;

  /// Seuil minimal de stagnation en jours.
  final int? minStagnantDays;

  /// Identifiant du preset ou de la vue sauvegardée actuellement active.
  final String? activeQuickViewId;

  /// Critère de tri actif.
  final RunRequestSortMode sortMode;

  /// Masquer les colonnes Résolues / Rejetées en vue Kanban.
  final bool hideClosedKanban;

  /// Axe vertical d'impact de la vue Matrice.
  final RunRequestMatrixImpactAxis matrixImpactAxis;

  /// Axe horizontal de la vue Matrice.
  final RunRequestMatrixHorizontalAxis matrixHorizontalAxis;

  /// Indique si au moins un filtre est actif.
  bool get hasActiveFilters =>
      searchQuery.trim().isNotEmpty ||
      typeFilter != null ||
      statusFilter != null ||
      onlyOpen ||
      businessImpactFilter != null ||
      technicalImpactFilter != null ||
      complexityFilter != null ||
      riskFilter != null ||
      onlyBlocked ||
      onlySlaBreached ||
      onlyMissingAdr ||
      quickWinsOnly ||
      criticalIncidentsOnly ||
      minStagnantDays != null;

  /// Retourne une copie avec tous les filtres réinitialisés (conserve onglet, tri et sélection).
  RunRequestsUiState resetFilters() => RunRequestsUiState(
    viewMode: viewMode,
    selectedRequestId: selectedRequestId,
    sortMode: sortMode,
    hideClosedKanban: hideClosedKanban,
    matrixImpactAxis: matrixImpactAxis,
    matrixHorizontalAxis: matrixHorizontalAxis,
  );

  /// Retourne un état configuré pour le preset intégré [presetId].
  RunRequestsUiState applyBuiltInPreset(String presetId) {
    final base = resetFilters();
    return switch (presetId) {
      RunRequestBuiltInQuickViews.criticalIncidents => base.copyWith(
        onlyOpen: true,
        criticalIncidentsOnly: true,
        activeQuickViewId: presetId,
      ),
      RunRequestBuiltInQuickViews.quickWins => base.copyWith(
        onlyOpen: true,
        quickWinsOnly: true,
        activeQuickViewId: presetId,
      ),
      RunRequestBuiltInQuickViews.needsAdr => base.copyWith(
        onlyOpen: true,
        onlyMissingAdr: true,
        activeQuickViewId: presetId,
      ),
      RunRequestBuiltInQuickViews.blocked => base.copyWith(
        onlyOpen: true,
        onlyBlocked: true,
        activeQuickViewId: presetId,
      ),
      RunRequestBuiltInQuickViews.stagnant => base.copyWith(
        onlyOpen: true,
        minStagnantDays: 7,
        activeQuickViewId: presetId,
      ),
      RunRequestBuiltInQuickViews.slaBreached => base.copyWith(
        onlyOpen: true,
        onlySlaBreached: true,
        activeQuickViewId: presetId,
      ),
      _ => base,
    };
  }

  /// Retourne un état aligné sur la vue sauvegardée [view].
  RunRequestsUiState applySavedView(RunRequestSavedView view) =>
      resetFilters().copyWith(
        searchQuery: view.query,
        typeFilter: view.type,
        statusFilter: view.status,
        onlyOpen: view.onlyOpen,
        businessImpactFilter: view.businessImpact,
        technicalImpactFilter: view.technicalImpact,
        complexityFilter: view.complexity,
        riskFilter: view.risk,
        onlyBlocked: view.onlyBlocked,
        onlySlaBreached: view.onlySlaBreached,
        onlyMissingAdr: view.onlyMissingAdr,
        minStagnantDays: view.minStagnantDays,
        activeQuickViewId: view.id,
      );

  /// Crée une [RunRequestSavedView] à partir des filtres actuellement actifs.
  RunRequestSavedView toSavedView({required String id, required String name}) =>
      RunRequestSavedView(
        id: id,
        name: name,
        query: searchQuery.trim(),
        type: typeFilter,
        status: statusFilter,
        onlyOpen: onlyOpen,
        businessImpact: businessImpactFilter,
        technicalImpact: technicalImpactFilter,
        complexity: complexityFilter,
        risk: riskFilter,
        onlyBlocked: onlyBlocked,
        onlySlaBreached: onlySlaBreached,
        onlyMissingAdr: onlyMissingAdr,
        minStagnantDays: minStagnantDays,
      );

  /// Filtre et trie les demandes de [catalog] selon l'état courant.
  List<RunRequest> filterAndSort(RunCatalog catalog, {DateTime? now}) {
    final query = searchQuery.trim().toLowerCase();
    final filtered = <RunRequest>[
      for (final req in catalog.requests)
        if (matches(req, catalog, query: query, now: now)) req,
    ];
    switch (sortMode) {
      case RunRequestSortMode.priority:
        filtered.sort((a, b) {
          final byScore = b.priorityScore.compareTo(a.priorityScore);
          return byScore != 0 ? byScore : a.code.compareTo(b.code);
        });
      case RunRequestSortMode.code:
        filtered.sort((a, b) => a.code.compareTo(b.code));
      case RunRequestSortMode.updated:
        filtered.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    }
    return filtered;
  }

  /// Indique si [req] satisfait les filtres courants.
  bool matches(
    RunRequest req,
    RunCatalog catalog, {
    String? query,
    DateTime? now,
  }) {
    final normalizedQuery = (query ?? searchQuery).trim().toLowerCase();
    if (onlyOpen && !req.status.isOpen) return false;
    if (typeFilter != null && req.type != typeFilter) return false;
    if (statusFilter != null && req.status != statusFilter) return false;
    if (businessImpactFilter != null &&
        req.impact.business != businessImpactFilter) {
      return false;
    }
    if (technicalImpactFilter != null &&
        req.impact.technical != technicalImpactFilter) {
      return false;
    }
    if (complexityFilter != null && req.complexity != complexityFilter) {
      return false;
    }
    if (riskFilter != null && req.risk != riskFilter) return false;
    if (onlyBlocked && !catalog.isRequestBlocked(req)) return false;
    if (onlySlaBreached && !req.isSlaBreached(now)) return false;
    if (onlyMissingAdr && !req.needsAdrArbitration) return false;
    if (quickWinsOnly &&
        !(req.impact.maxLevel.weight >= RunImpactLevel.high.weight &&
            req.complexity == RunRequestLevel.low)) {
      return false;
    }
    if (criticalIncidentsOnly &&
        !(req.type == RunRequestType.incident ||
            req.impact.maxLevel == RunImpactLevel.critical)) {
      return false;
    }
    if (minStagnantDays != null &&
        !req.isStagnant(thresholdDays: minStagnantDays!, now: now)) {
      return false;
    }
    if (normalizedQuery.isEmpty) return true;
    final hay = [
      req.code,
      req.title,
      req.description,
      req.type.label,
      req.status.label,
      req.requester,
      req.ownerRole,
      req.triageNotes,
      req.acceptanceCriteria,
      req.links.externalRef,
      req.tags.join(' '),
      req.scope.scopeNotes,
    ].join(' ').toLowerCase();
    return hay.contains(normalizedQuery);
  }

  /// Copie modifiée.
  RunRequestsUiState copyWith({
    RunRequestsViewMode? viewMode,
    String? selectedRequestId,
    bool clearSelectedRequestId = false,
    String? searchQuery,
    RunRequestType? typeFilter,
    bool clearTypeFilter = false,
    RunRequestStatus? statusFilter,
    bool clearStatusFilter = false,
    bool? onlyOpen,
    RunImpactLevel? businessImpactFilter,
    bool clearBusinessImpactFilter = false,
    RunImpactLevel? technicalImpactFilter,
    bool clearTechnicalImpactFilter = false,
    RunRequestLevel? complexityFilter,
    bool clearComplexityFilter = false,
    RunRequestLevel? riskFilter,
    bool clearRiskFilter = false,
    bool? onlyBlocked,
    bool? onlySlaBreached,
    bool? onlyMissingAdr,
    bool? quickWinsOnly,
    bool? criticalIncidentsOnly,
    int? minStagnantDays,
    bool clearMinStagnantDays = false,
    String? activeQuickViewId,
    bool clearActiveQuickViewId = false,
    RunRequestSortMode? sortMode,
    bool? hideClosedKanban,
    RunRequestMatrixImpactAxis? matrixImpactAxis,
    RunRequestMatrixHorizontalAxis? matrixHorizontalAxis,
  }) => RunRequestsUiState(
    viewMode: viewMode ?? this.viewMode,
    selectedRequestId: clearSelectedRequestId
        ? null
        : (selectedRequestId ?? this.selectedRequestId),
    searchQuery: searchQuery ?? this.searchQuery,
    typeFilter: clearTypeFilter ? null : (typeFilter ?? this.typeFilter),
    statusFilter: clearStatusFilter ? null : (statusFilter ?? this.statusFilter),
    onlyOpen: onlyOpen ?? this.onlyOpen,
    businessImpactFilter: clearBusinessImpactFilter
        ? null
        : (businessImpactFilter ?? this.businessImpactFilter),
    technicalImpactFilter: clearTechnicalImpactFilter
        ? null
        : (technicalImpactFilter ?? this.technicalImpactFilter),
    complexityFilter: clearComplexityFilter
        ? null
        : (complexityFilter ?? this.complexityFilter),
    riskFilter: clearRiskFilter ? null : (riskFilter ?? this.riskFilter),
    onlyBlocked: onlyBlocked ?? this.onlyBlocked,
    onlySlaBreached: onlySlaBreached ?? this.onlySlaBreached,
    onlyMissingAdr: onlyMissingAdr ?? this.onlyMissingAdr,
    quickWinsOnly: quickWinsOnly ?? this.quickWinsOnly,
    criticalIncidentsOnly: criticalIncidentsOnly ?? this.criticalIncidentsOnly,
    minStagnantDays: clearMinStagnantDays
        ? null
        : (minStagnantDays ?? this.minStagnantDays),
    activeQuickViewId: clearActiveQuickViewId
        ? null
        : (activeQuickViewId ?? this.activeQuickViewId),
    sortMode: sortMode ?? this.sortMode,
    hideClosedKanban: hideClosedKanban ?? this.hideClosedKanban,
    matrixImpactAxis: matrixImpactAxis ?? this.matrixImpactAxis,
    matrixHorizontalAxis: matrixHorizontalAxis ?? this.matrixHorizontalAxis,
  );

  /// Sérialise l'état UI en JSON lisible (pour les outils IA et le prompt).
  Map<String, Object?> toJson() => <String, Object?>{
    'viewMode': viewMode.name,
    if (selectedRequestId != null) 'selectedRequestId': selectedRequestId,
    if (searchQuery.isNotEmpty) 'searchQuery': searchQuery,
    if (typeFilter != null) 'typeFilter': typeFilter!.name,
    if (statusFilter != null) 'statusFilter': statusFilter!.name,
    if (onlyOpen) 'onlyOpen': onlyOpen,
    if (businessImpactFilter != null)
      'businessImpactFilter': businessImpactFilter!.name,
    if (technicalImpactFilter != null)
      'technicalImpactFilter': technicalImpactFilter!.name,
    if (complexityFilter != null) 'complexityFilter': complexityFilter!.name,
    if (riskFilter != null) 'riskFilter': riskFilter!.name,
    if (onlyBlocked) 'onlyBlocked': onlyBlocked,
    if (onlySlaBreached) 'onlySlaBreached': onlySlaBreached,
    if (onlyMissingAdr) 'onlyMissingAdr': onlyMissingAdr,
    if (quickWinsOnly) 'quickWinsOnly': quickWinsOnly,
    if (criticalIncidentsOnly) 'criticalIncidentsOnly': criticalIncidentsOnly,
    if (minStagnantDays != null) 'minStagnantDays': minStagnantDays,
    if (activeQuickViewId != null) 'activeQuickViewId': activeQuickViewId,
    'sortMode': sortMode.name,
    'hideClosedKanban': hideClosedKanban,
    'matrixImpactAxis': matrixImpactAxis.name,
    'matrixHorizontalAxis': matrixHorizontalAxis.name,
  };

  @override
  bool operator ==(Object other) =>
      other is RunRequestsUiState &&
      other.viewMode == viewMode &&
      other.selectedRequestId == selectedRequestId &&
      other.searchQuery == searchQuery &&
      other.typeFilter == typeFilter &&
      other.statusFilter == statusFilter &&
      other.onlyOpen == onlyOpen &&
      other.businessImpactFilter == businessImpactFilter &&
      other.technicalImpactFilter == technicalImpactFilter &&
      other.complexityFilter == complexityFilter &&
      other.riskFilter == riskFilter &&
      other.onlyBlocked == onlyBlocked &&
      other.onlySlaBreached == onlySlaBreached &&
      other.onlyMissingAdr == onlyMissingAdr &&
      other.quickWinsOnly == quickWinsOnly &&
      other.criticalIncidentsOnly == criticalIncidentsOnly &&
      other.minStagnantDays == minStagnantDays &&
      other.activeQuickViewId == activeQuickViewId &&
      other.sortMode == sortMode &&
      other.hideClosedKanban == hideClosedKanban &&
      other.matrixImpactAxis == matrixImpactAxis &&
      other.matrixHorizontalAxis == matrixHorizontalAxis;

  @override
  int get hashCode => Object.hashAll(<Object?>[
    viewMode,
    selectedRequestId,
    searchQuery,
    typeFilter,
    statusFilter,
    onlyOpen,
    businessImpactFilter,
    technicalImpactFilter,
    complexityFilter,
    riskFilter,
    onlyBlocked,
    onlySlaBreached,
    onlyMissingAdr,
    quickWinsOnly,
    criticalIncidentsOnly,
    minStagnantDays,
    activeQuickViewId,
    sortMode,
    hideClosedKanban,
    matrixImpactAxis,
    matrixHorizontalAxis,
  ]);
}

String _normToken(String input) => input
    .trim()
    .toLowerCase()
    .replaceAll(RegExp(r'[éèê]'), 'e')
    .replaceAll('à', 'a')
    .replaceAll('î', 'i')
    .replaceAll('ô', 'o')
    .replaceAll('ù', 'u')
    .replaceAll(RegExp(r'[\s_\-]+'), '');
