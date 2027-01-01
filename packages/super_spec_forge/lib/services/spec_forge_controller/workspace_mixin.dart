part of '../spec_forge_controller.dart';

/// Gestion du workspace, du focus UI, des largeurs de panneaux, des liens de codebases et des préférences IA.
mixin _SpecForgeWorkspaceMixin on _SpecForgeControllerBase {
  /// Identifiant d'objet métier ciblé par un outil IA ou l'interface.
  String? get focusedObjectId => _focusedObjectId;

  /// Chemin d'IDs d'attribut focalisé dans l'objet métier courant (vide = objet racine).
  List<String> get focusedAttributePath => _focusedAttributePath;

  /// Filtre texte courant sur les objets métiers et attributs dans « Arbre & Inspecteur ».
  String get businessObjectFilter => _businessObjectFilter;

  /// Identifiant de la règle de gestion (`RG-xxx`) focalisée dans l'atelier.
  String? get focusedBusinessRuleId => _focusedBusinessRuleId;

  /// Clé logique de l'élément à mettre en évidence par défilement + clignotement 3s
  /// (ex. `rule:<id>`, `es:<docId>#<step>`, `object:<id>`, `route:<id>`, `screen:<id>`).
  String? get focusHighlightTargetKey => _focusHighlightTargetKey;

  /// Révision monotone incrémentée à chaque saut contextuel déclenchant un clignotement.
  int get focusHighlightRevision => _focusHighlightRevision;

  /// Déclenche le défilement et le clignotement temporaire (3s) sur la cible [targetKey].
  void triggerFocusHighlight(String targetKey) {
    final normalized = targetKey.trim();
    if (normalized.isEmpty) return;
    _focusHighlightTargetKey = normalized;
    _focusHighlightRevision++;
    notifyListeners();
  }

  /// Réserve la mise en évidence courante à la page qui l'affiche : rouverte
  /// plus tard sans nouveau lien, elle ne doit pas y revenir. Retourne `false`
  /// si elle a déjà servi.
  bool consumeFocusHighlight() {
    if (_consumedFocusHighlight == _focusHighlightRevision) return false;
    _consumedFocusHighlight = _focusHighlightRevision;
    return true;
  }

  /// Efface la cible de clignotement courante.
  void clearFocusHighlight() {
    if (_focusHighlightTargetKey == null) return;
    _focusHighlightTargetKey = null;
    notifyListeners();
  }

  /// Identifiant du flux Event Storming focalisé dans l'atelier.
  String? get focusedEventStormFlowId => _focusedEventStormFlowId;

  /// Identifiant de la carte Event Storming focalisée dans le flux courant.
  String? get focusedEventStormNodeId => _focusedEventStormNodeId;

  /// Identifiant du tableau Example Mapping focalisé dans l'atelier.
  String? get focusedExampleStoryId => _focusedExampleStoryId;

  /// Identifiant du parcours utilisateur focalisé dans l'atelier UX.
  String? get focusedJourneyId => _focusedJourneyId;

  /// Identifiant de la route focalisée dans l'atelier UX.
  String? get focusedRouteId => _focusedRouteId;

  /// Identifiant de l'écran focalisé dans l'atelier UX.
  String? get focusedScreenId => _focusedScreenId;

  /// Identifiant du document A4 focalisé dans l'atelier UX.
  String? get focusedDocumentId => _focusedDocumentId;

  /// Zone cardinale focalisée sur l'écran courant dans l'atelier UX.
  UxLayoutZoneName? get focusedScreenZone => _focusedScreenZone;

  /// Index d'onglet actif dans l'inspecteur d'écran UX (`0..3`).
  int get focusedScreenTabIndex => _focusedScreenTabIndex;

  /// Mémorise l'onglet actif (`0..3`) dans l'inspecteur d'écran UX.
  void setFocusedScreenTabIndex(int index, {bool notify = false}) {
    final clamped = index.clamp(0, 3);
    if (_focusedScreenTabIndex == clamped) return;
    _focusedScreenTabIndex = clamped;
    if (notify) notifyListeners();
  }

  /// Portée d'affichage active dans le Wizard UX (`FEAT en cours` ou `Tout le projet`).
  UxWorkspaceScopeMode get uxScopeMode => _uxScopeMode;

  /// Modifie la portée d'affichage du Wizard UX (`FEAT en cours` ↔ `Tout le projet`).
  void setUxScopeMode(UxWorkspaceScopeMode mode) {
    if (_uxScopeMode == mode) return;
    _uxScopeMode = mode;
    notifyListeners();
  }

  /// Projet effectif exposé aux ateliers du Wizard UX selon [uxScopeMode] :
  /// - en mode [UxWorkspaceScopeMode.activeFeature], retourne [project] tel quel ;
  /// - en mode [UxWorkspaceScopeMode.wholeProject], retourne la projection consolidée
  ///   de toutes les features non archivées du projet.
  SpecForgeProject? get effectiveUxProject {
    final current = _project;
    if (current == null) return null;
    return UxProjectAggregator.resolveEffectiveProject(current, _uxScopeMode);
  }

  /// Carte d'appartenance des éléments UX vers leur feature propriétaire selon [uxScopeMode].
  UxProjectOwnershipMap get uxOwnershipMap {
    final current = _project;
    if (current == null) return UxProjectOwnershipMap.empty;
    return UxProjectAggregator.buildOwnershipMap(current, mode: _uxScopeMode);
  }

  /// Projection consolidée de toutes les features non archivées du projet.
  ///
  /// Utilisée pour garantir la perméabilité inter-FEATs (références croisées
  /// objets/routes/règles/personas, audit et aperçu/export `SuperDesigner`),
  /// indépendamment du filtre d'affichage [uxScopeMode].
  SpecForgeProject? get consolidatedUxProject {
    final current = _project;
    if (current == null) return null;
    return UxProjectAggregator.buildWholeProjectProjection(current);
  }

  /// Carte d'appartenance complète des éléments consolidés vers leur feature propriétaire.
  UxProjectOwnershipMap get consolidatedUxOwnershipMap {
    final current = _project;
    if (current == null) return UxProjectOwnershipMap.empty;
    return UxProjectAggregator.buildOwnershipMap(
      current,
      mode: UxWorkspaceScopeMode.wholeProject,
    );
  }

  /// Portée demandée dans le Wizard Coûts IT (`Tout le projet` par défaut ou `FEAT en cours`).
  CostWorkspaceScopeMode get costScopeMode => _costScopeMode;

  /// Portée effective dans le Wizard Coûts IT : force `activeFeature` en mono-feature
  /// sans chiffrage projet distinct, et honore [costScopeMode] en multi-features.
  CostWorkspaceScopeMode get effectiveCostScopeMode {
    final current = _project;
    if (current == null) return _costScopeMode;
    return CostProjectAggregator.effectiveScopeMode(current, _costScopeMode);
  }

  /// Modifie la portée d'édition, de calcul et d'IA du Wizard Coûts IT (`Tout le projet` ↔ `FEAT en cours`).
  void setCostScopeMode(CostWorkspaceScopeMode mode) {
    if (_costScopeMode == mode) return;
    _costScopeMode = mode;
    notifyListeners();
  }

  /// Spécification FinOps active selon [effectiveCostScopeMode] (`projectCostSpec` ou `activeFeature.costSpec`).
  CostForgeSpec? get effectiveCostSpec {
    final current = _project;
    if (current == null) return null;
    return CostProjectAggregator.resolveEffectiveCostSpec(
      current,
      _costScopeMode,
    );
  }

  /// Projet effectif exposé aux ateliers, calculateurs, prompts et exports du Wizard Coûts IT.
  SpecForgeProject? get effectiveCostProject {
    final current = _project;
    if (current == null) return null;
    return CostProjectAggregator.resolveEffectiveProject(
      current,
      _costScopeMode,
    );
  }

  /// Rapport de mutualisation des objets métiers et d'état des chiffrages FEAT du projet courant.
  CostMutualizationReport? get costMutualizationReport {
    final current = _project;
    if (current == null) return null;
    return CostProjectAggregator.buildMutualizationReport(current);
  }

  /// Met à jour la sélection courante dans l'atelier UX (parcours, route, écran, document et/ou zone).
  void focusUxItem({
    String? journeyId,
    String? routeId,
    String? screenId,
    String? documentId,
    UxLayoutZoneName? zone,
  }) {
    if (_focusedJourneyId == journeyId &&
        _focusedRouteId == routeId &&
        _focusedScreenId == screenId &&
        _focusedDocumentId == documentId &&
        _focusedScreenZone == zone) {
      return;
    }
    _focusedJourneyId = journeyId;
    _focusedRouteId = routeId;
    _focusedScreenId = screenId;
    _focusedDocumentId = documentId;
    _focusedScreenZone = zone;
    notifyListeners();
  }

  /// Identifiant de la fixture focalisée dans l'atelier QA.
  String? get focusedFixtureId => _focusedFixtureId;

  /// Identifiant de la feature Gherkin focalisée dans l'atelier QA.
  String? get focusedFeatureId => _focusedFeatureId;

  /// Identifiant du scénario Gherkin focalisé dans l'atelier QA.
  String? get focusedScenarioId => _focusedScenarioId;

  /// Identifiant de la suite TDD focalisée dans l'atelier QA.
  String? get focusedTddSuiteId => _focusedTddSuiteId;

  /// Met à jour la sélection courante dans l'atelier QA (fixture, feature, scénario et/ou suite TDD).
  void focusQaItem({
    String? fixtureId,
    String? featureId,
    String? scenarioId,
    String? tddSuiteId,
  }) {
    if (_focusedFixtureId == fixtureId &&
        _focusedFeatureId == featureId &&
        _focusedScenarioId == scenarioId &&
        _focusedTddSuiteId == tddSuiteId) {
      return;
    }
    _focusedFixtureId = fixtureId;
    _focusedFeatureId = featureId;
    _focusedScenarioId = scenarioId;
    _focusedTddSuiteId = tddSuiteId;
    notifyListeners();
  }

  /// Identifiant du profil TJM focalisé dans l'atelier Coûts.
  String? get focusedCostProfileId => _focusedCostProfileId;

  /// Identifiant du lot WBS focalisé dans l'atelier Coûts.
  String? get focusedWbsItemId => _focusedWbsItemId;

  /// Identifiant du poste Run OPEX focalisé dans l'atelier Coûts.
  String? get focusedRunItemId => _focusedRunItemId;

  /// Identifiant du risque budgétaire focalisé dans l'atelier Coûts.
  String? get focusedRiskItemId => _focusedRiskItemId;

  /// Met à jour la sélection courante dans l'atelier FinOps / Coûts.
  void focusCostItem({
    String? profileId,
    String? wbsItemId,
    String? runItemId,
    String? riskItemId,
  }) {
    if (_focusedCostProfileId == profileId &&
        _focusedWbsItemId == wbsItemId &&
        _focusedRunItemId == runItemId &&
        _focusedRiskItemId == riskItemId) {
      return;
    }
    _focusedCostProfileId = profileId;
    _focusedWbsItemId = wbsItemId;
    _focusedRunItemId = runItemId;
    _focusedRiskItemId = riskItemId;
    notifyListeners();
  }

  /// Identifiant de la fiche ADR actuellement sélectionnée dans l'atelier ADR.
  String? get focusedAdrId => _focusedAdrId;

  /// Filtre de portée actif dans l'atelier ADR (`null` = tous les scopes).
  AdrScope? get focusedAdrScope => _focusedAdrScope;

  /// Identifiant du domaine ciblé dans le filtre de l'atelier ADR.
  String? get focusedAdrDomainId => _focusedAdrDomainId;

  /// Filtre de nature actif dans l'atelier ADR (`null` = toutes natures).
  AdrKind? get focusedAdrKind => _focusedAdrKind;

  /// Filtre de statut actif dans l'atelier ADR (`null` = tous statuts).
  AdrStatus? get focusedAdrStatus => _focusedAdrStatus;

  /// Filtre de catégorie actif dans l'atelier ADR (`null` = toutes catégories).
  AdrCategory? get focusedAdrCategory => _focusedAdrCategory;

  /// Recherche texte active dans l'atelier ADR.
  String get focusedAdrSearchQuery => _focusedAdrSearchQuery;

  /// Compteur incrémenté lorsqu'un outil IA (`focus_adr`) pilote la sélection UI ADR.
  int get adrFocusRevision => _adrFocusRevision;

  /// Instantané complet du scope de sélection actif dans l'atelier ADR.
  AdrFocusSnapshot get adrFocusSnapshot => AdrFocusSnapshot(
    focusedAdrId: _focusedAdrId,
    activeScopeFilter: _focusedAdrScope,
    focusedDomainId: _focusedAdrDomainId,
    activeKindFilter: _focusedAdrKind,
    activeStatusFilter: _focusedAdrStatus,
    activeCategoryFilter: _focusedAdrCategory,
    activeSearchQuery: _focusedAdrSearchQuery,
  );

  /// Met à jour la fiche ADR sélectionnée et/ou les filtres de scope de l'atelier ADR.
  void focusAdr({
    String? adrId,
    bool updateAdrId = false,
    AdrScope? scope,
    bool updateScope = false,
    String? domainId,
    bool updateDomainId = false,
    AdrKind? kind,
    bool updateKind = false,
    AdrStatus? status,
    bool updateStatus = false,
    AdrCategory? category,
    bool updateCategory = false,
    String? searchQuery,
    bool updateSearchQuery = false,
    bool fromAiTool = false,
    bool notify = true,
  }) {
    final nextAdrId = updateAdrId ? adrId : (adrId ?? _focusedAdrId);
    final nextScope = updateScope ? scope : _focusedAdrScope;
    final nextDomainId = updateDomainId ? domainId : _focusedAdrDomainId;
    final nextKind = updateKind ? kind : _focusedAdrKind;
    final nextStatus = updateStatus ? status : _focusedAdrStatus;
    final nextCategory = updateCategory ? category : _focusedAdrCategory;
    final nextQuery = updateSearchQuery
        ? (searchQuery ?? '')
        : _focusedAdrSearchQuery;

    final changed =
        _focusedAdrId != nextAdrId ||
        _focusedAdrScope != nextScope ||
        _focusedAdrDomainId != nextDomainId ||
        _focusedAdrKind != nextKind ||
        _focusedAdrStatus != nextStatus ||
        _focusedAdrCategory != nextCategory ||
        _focusedAdrSearchQuery != nextQuery ||
        fromAiTool;
    if (!changed) return;

    _focusedAdrId = nextAdrId;
    _focusedAdrScope = nextScope;
    _focusedAdrDomainId = nextDomainId;
    _focusedAdrKind = nextKind;
    _focusedAdrStatus = nextStatus;
    _focusedAdrCategory = nextCategory;
    _focusedAdrSearchQuery = nextQuery;
    if (fromAiTool) {
      _adrFocusRevision++;
    }
    if (notify) {
      notifyListeners();
    }
  }

  /// Révision incrémentée à chaque changement de focus Context Map déclenché par un outil IA.
  int get contextMapFocusRevision => _contextMapFocusRevision;

  /// Instantané complet du focus et des filtres actifs dans l'atelier Context Map.
  ContextMapFocusSnapshot get contextMapFocusSnapshot =>
      ContextMapFocusSnapshot(
        stageName: _focusedContextMapStageName,
        focusedDomainId: _focusedContextMapDomainId,
        selectedBoundedContextId: _focusedContextMapBoundedContextId,
        strategicTypeFilter: _focusedContextMapStrategicType,
        searchQuery: _focusedContextMapSearchQuery,
      );

  /// Met à jour l'étape, le Bounded Context sélectionné et/ou les filtres de l'atelier Context Map.
  void focusContextMap({
    String? stageName,
    String? domainId,
    bool updateDomainId = false,
    String? boundedContextId,
    bool updateBoundedContextId = false,
    CapabilityStrategicType? strategicType,
    bool updateStrategicType = false,
    String? searchQuery,
    bool updateSearchQuery = false,
    bool fromAiTool = false,
    bool notify = true,
  }) {
    final nextStage = stageName ?? _focusedContextMapStageName;
    final nextDomainId = updateDomainId ? domainId : _focusedContextMapDomainId;
    final nextBcId = updateBoundedContextId
        ? boundedContextId
        : _focusedContextMapBoundedContextId;
    final nextStrategic = updateStrategicType
        ? strategicType
        : _focusedContextMapStrategicType;
    final nextQuery = updateSearchQuery
        ? (searchQuery ?? '')
        : _focusedContextMapSearchQuery;

    final changed =
        _focusedContextMapStageName != nextStage ||
        _focusedContextMapDomainId != nextDomainId ||
        _focusedContextMapBoundedContextId != nextBcId ||
        _focusedContextMapStrategicType != nextStrategic ||
        _focusedContextMapSearchQuery != nextQuery ||
        fromAiTool;
    if (!changed) return;

    _focusedContextMapStageName = nextStage;
    _focusedContextMapDomainId = nextDomainId;
    _focusedContextMapBoundedContextId = nextBcId;
    _focusedContextMapStrategicType = nextStrategic;
    _focusedContextMapSearchQuery = nextQuery;
    if (fromAiTool) {
      _contextMapFocusRevision++;
    }
    if (notify) {
      notifyListeners();
    }
  }

  /// Instantané temps réel de la vue « Design > Plan interactif du SI »,
  /// ou `null` si le Plan n'a pas encore été affiché dans cette session.
  ArchitecturePlanViewSnapshot? get architecturePlanSnapshot =>
      _architecturePlanSnapshot;

  /// Enregistre l'état courant du Plan interactif (filtres, regroupement,
  /// profondeur, focus, sélection, profil actif) afin qu'il soit lisible par
  /// l'outil IA / MCP `get_interactive_plan_graph`.
  void updateArchitecturePlanSnapshot(
    ArchitecturePlanViewSnapshot snapshot, {
    bool notify = false,
  }) {
    if (_architecturePlanSnapshot == snapshot) return;
    _architecturePlanSnapshot = snapshot;
    if (notify) {
      notifyListeners();
    }
  }

  /// Met à jour l'objet métier focalisé dans l'atelier (en réinitialisant l'attribut).
  void focusBusinessObject(String? objectId) =>
      focusBusinessSelection(objectId: objectId);

  /// Met à jour la sélection courante (objet métier + éventuel chemin d'attribut).
  void focusBusinessSelection({
    String? objectId,
    List<String> attributePath = const <String>[],
  }) {
    final normalizedPath = List<String>.unmodifiable(attributePath);
    if (_focusedObjectId == objectId &&
        listEquals(_focusedAttributePath, normalizedPath)) {
      return;
    }
    _focusedObjectId = objectId;
    _focusedAttributePath = normalizedPath;
    notifyListeners();
  }

  /// Met à jour le filtre recherche sur les objets métiers et attributs.
  void setBusinessObjectFilter(String query) {
    if (_businessObjectFilter == query) return;
    _businessObjectFilter = query;
    notifyListeners();
  }

  /// Met à jour la règle de gestion (`RG-xxx`) focalisée dans l'atelier.
  void focusBusinessRule(String? ruleId) {
    if (_focusedBusinessRuleId == ruleId) return;
    _focusedBusinessRuleId = ruleId;
    notifyListeners();
  }

  /// Met à jour le flux Event Storming sélectionné dans l'atelier.
  void focusEventStormFlow(String? flowId) =>
      focusEventStormSelection(flowId: flowId);

  /// Met à jour le flux et/ou la carte Event Storming sélectionnés dans l'atelier.
  void focusEventStormSelection({String? flowId, String? nodeId}) {
    if (_focusedEventStormFlowId == flowId &&
        _focusedEventStormNodeId == nodeId) {
      return;
    }
    _focusedEventStormFlowId = flowId;
    _focusedEventStormNodeId = nodeId;
    notifyListeners();
  }

  /// Met à jour le tableau Example Mapping sélectionné dans l'atelier.
  void focusExampleStory(String? storyId) {
    if (_focusedExampleStoryId == storyId) return;
    _focusedExampleStoryId = storyId;
    notifyListeners();
  }

  /// Largeur mémorisée (en pixels logiques) du panneau identifié par [key],
  /// ou `null` si la largeur par défaut s'applique.
  double? panelWidth(String key) => _panelWidths[key];

  /// Met à jour en mémoire la largeur du panneau [key] et la persiste si [persist] vaut `true`.
  void setPanelWidth(
    String key,
    double width, {
    bool persist = false,
    bool notify = false,
  }) {
    if (!width.isFinite || width <= 0) return;
    if (_panelWidths[key] == width && !persist) return;
    _panelWidths[key] = width;
    if (notify) notifyListeners();
    if (persist) {
      unawaited(persistPanelWidths());
    }
  }

  /// Persiste l'ensemble des largeurs personnalisées de panneaux dans [SpecWorkspaceStore].
  Future<void> persistPanelWidths() =>
      _workspaceStore.savePanelWidths(Map<String, double>.from(_panelWidths));

  /// Réinitialise la largeur mémorisée du panneau [key] et persiste la suppression.
  Future<void> clearPanelWidth(String key, {bool notify = false}) async {
    final removed = _panelWidths.remove(key) != null;
    if (notify && removed) notifyListeners();
    await persistPanelWidths();
  }

  /// Charge la liste des projets récents, les référentiels globaux et restaure optionnellement le dernier projet actif.
  Future<void> initialize({bool restoreLastProject = true}) async {
    await _loadPanelWidths();
    if (!_hasCustomStores) {
      var targetDir = await _workspaceStore.resolveInitialWorkspaceDirectory();
      try {
        _workspaceMetadata = await _workspaceStore.openWorkspace(targetDir);
      } on NonEmptyNonWorkspaceException {
        targetDir = _workspaceStore.effectiveFallbackRootDirectory;
        _workspaceMetadata = await _workspaceStore.openWorkspace(
          targetDir,
          initializeNonEmpty: true,
        );
      }
      _bindStoresForDirectory(targetDir);
      _recentWorkspaces = await _workspaceStore.listRecentWorkspaces();
    }
    await _loadWorkspaceState(restoreLastProject: restoreLastProject);
  }

  /// Ouvre un dossier Workspace Git différent et recharge tous les projets et référentiels.
  Future<void> switchWorkspace(
    Directory directory, {
    bool initializeNonEmpty = false,
    String? defaultName,
    bool restoreLastProject = true,
  }) async {
    if (_isSending) {
      throw StateError(
        'Impossible de changer de workspace pendant une génération IA en cours.',
      );
    }
    final metadata = await _workspaceStore.openWorkspace(
      directory,
      initializeNonEmpty: initializeNonEmpty,
      defaultName: defaultName,
    );
    _resetInMemoryState();
    _workspaceMetadata = metadata;
    _bindStoresForDirectory(directory);
    _recentWorkspaces = await _workspaceStore.listRecentWorkspaces();
    await _loadWorkspaceState(restoreLastProject: restoreLastProject);
  }

  /// Crée ou réinitialise un nouveau dossier Workspace Git nommé [name] et l'active.
  Future<void> createWorkspace(
    Directory directory, {
    required String name,
    bool allowNonEmpty = true,
    bool restoreLastProject = true,
  }) async {
    if (_isSending) {
      throw StateError(
        'Impossible de créer un workspace pendant une génération IA en cours.',
      );
    }
    final metadata = await _workspaceStore.createWorkspace(
      directory,
      name: name,
      allowNonEmpty: allowNonEmpty,
    );
    _resetInMemoryState();
    _workspaceMetadata = metadata;
    _bindStoresForDirectory(directory);
    _recentWorkspaces = await _workspaceStore.listRecentWorkspaces();
    await _loadWorkspaceState(restoreLastProject: restoreLastProject);
  }

  /// Rafraîchit la liste locale des workspaces récents.
  Future<void> refreshRecentWorkspaces() async {
    _recentWorkspaces = await _workspaceStore.listRecentWorkspaces();
    notifyListeners();
  }

  /// Retire [path] de l'historique des workspaces récents. Le workspace actif
  /// ne peut pas être retiré.
  ///
  /// Si [deleteDirectory] vaut `true`, le dossier est aussi supprimé
  /// récursivement du disque, à condition qu'il contienne un `workspace.json`
  /// (garde-fou contre la suppression d'un dossier quelconque).
  Future<void> removeRecentWorkspace(
    String path, {
    bool deleteDirectory = false,
  }) async {
    if (_sameWorkspacePath(path, _store.rootDirectory.path)) {
      throw StateError('Impossible de retirer le workspace actif.');
    }
    if (deleteDirectory) {
      final dir = Directory(path);
      if (await dir.exists()) {
        if (!await SpecWorkspaceStore.metadataFileFor(dir).exists()) {
          throw FileSystemException(
            'Suppression refusée : le dossier ne contient pas de workspace.json.',
            path,
          );
        }
        await dir.delete(recursive: true);
      }
    }
    await _workspaceStore.removeRecentWorkspace(path);
    await refreshRecentWorkspaces();
  }

  /// Retire de l'historique les workspaces récents dont le dossier n'existe plus.
  ///
  /// Retourne le nombre d'entrées retirées.
  Future<int> removeMissingRecentWorkspaces() async {
    var removed = 0;
    for (final entry in _recentWorkspaces) {
      if (_sameWorkspacePath(entry.path, _store.rootDirectory.path)) continue;
      if (await Directory(entry.path).exists()) continue;
      await _workspaceStore.removeRecentWorkspace(entry.path);
      removed++;
    }
    if (removed > 0) await refreshRecentWorkspaces();
    return removed;
  }

  static bool _sameWorkspacePath(String a, String b) {
    String norm(String p) {
      var s = p.trim().replaceAll('\\', '/');
      while (s.length > 1 && s.endsWith('/')) {
        s = s.substring(0, s.length - 1);
      }
      return Platform.isWindows ? s.toLowerCase() : s;
    }

    return norm(a) == norm(b);
  }

  /// Recharge depuis le disque l'ensemble du workspace actif (projets, glossaire,
  /// dictionnaire, domaines, grille tarifaire, ADR et métadonnées).
  ///
  /// À appeler après une opération Git modifiant les fichiers sur disque
  /// (`pull`, changement de branche, annulation de modifications, etc.).
  Future<void> reloadWorkspace({bool restoreLastProject = true}) async {
    if (_isSending) {
      throw StateError(
        'Impossible de recharger le workspace pendant une génération IA en cours.',
      );
    }
    if (_isSaving) {
      throw StateError(
        'Impossible de recharger le workspace pendant une sauvegarde en cours.',
      );
    }
    final previousProjectId = _project?.id;
    final dir = workspaceDirectory;
    final metaFile = SpecWorkspaceStore.metadataFileFor(dir);
    if (await metaFile.exists()) {
      try {
        final decoded = jsonDecode(await metaFile.readAsString());
        _workspaceMetadata = SpecWorkspaceMetadata.fromJson(decoded);
      } catch (_) {
        // Conserve les métadonnées existantes si workspace.json est illisible.
      }
    }
    _resetInMemoryState();
    if (!_hasCustomStores) {
      _bindStoresForDirectory(dir);
    }
    await _loadWorkspaceState(restoreLastProject: false);
    if (previousProjectId != null) {
      final reloaded = await _loadProjectOrReport(previousProjectId);
      if (reloaded != null) _replaceProject(reloaded);
      if (reloaded != null || _projectLoadFailure != null) {
        notifyListeners();
        return;
      }
    }
    if (restoreLastProject) {
      await _restoreLastActiveProject();
      notifyListeners();
    }
  }

  /// Charge [projectId] ; un projet illisible est signalé dans
  /// [storageLoadFailures] au lieu d'interrompre le chargement du workspace.
  Future<SpecForgeProject?> _loadProjectOrReport(String projectId) async {
    try {
      return await _store.loadProject(projectId);
    } catch (error) {
      _projectLoadFailure = SpecStorageLoadFailure.fromError(
        error,
        label: 'Projet',
        rootDirectory: _store.rootDirectory,
      );
      return null;
    }
  }

  Future<void> _restoreLastActiveProject() async {
    final lastId = await _store.getLastActiveProjectId();
    if (lastId == null) return;
    final loaded = await _loadProjectOrReport(lastId);
    if (loaded != null) _replaceProject(loaded);
  }

  /// Génère une proposition de message de commit Git (format Conventional Commits)
  /// à partir du résumé [statusSummary] (`git status --short`) et d'un extrait de diff [diffExcerpt].
  Future<String> suggestGitCommitMessage({
    required String statusSummary,
    required String diffExcerpt,
  }) async {
    final trimmedStatus = statusSummary.trim();
    final trimmedDiff = diffExcerpt.trim();
    if (trimmedStatus.isEmpty && trimmedDiff.isEmpty) {
      throw StateError(
        'Aucune modification détectée pour générer un message de commit.',
      );
    }
    final workspaceLabel =
        _workspaceMetadata?.name ??
        SpecStorageIo.fileNameOf(workspaceDirectory.path);
    final prompt = StringBuffer()
      ..writeln('Workspace SuperSpecForge : $workspaceLabel')
      ..writeln()
      ..writeln('Fichiers modifiés (`git status --short`) :')
      ..writeln(trimmedStatus.isEmpty ? '(aucun)' : trimmedStatus)
      ..writeln();
    if (trimmedDiff.isNotEmpty) {
      prompt
        ..writeln('Détails du diff :')
        ..writeln(trimmedDiff);
    }

    const systemInstruction =
        'Tu es un assistant Git concis pour un workspace SuperSpecForge. '
        'Propose UNIQUEMENT le message de commit final en français au format Conventional Commits '
        '(ex. "feat(specs): ajouter le domaine facturation", "docs(adr): documenter le choix event-driven", "chore(workspace): mettre à jour le glossaire"). '
        'Règles strictes : '
        '1) Première ligne <= 72 caractères, impératif, claire et spécifique aux changements réels. '
        '2) Corps optionnel de 2 à 4 puces courtes uniquement si plusieurs domaines/projets sont touchés. '
        '3) Aucune balise Markdown (pas de ```), aucune phrase d’introduction ni d’explication autour.';

    final stream = _aiService.streamTurn(
      stage: SpecForgeStage.vision,
      prompt: prompt.toString(),
      speedMode: _speedMode == VibeAiSpeedMode.reasoning
          ? VibeAiSpeedMode.fast
          : _speedMode,
      enforceJsonResponse: false,
      systemInstructionOverride: systemInstruction,
      staticGuideOverride: '',
    );

    var accumulated = '';
    await for (final event in stream) {
      if (event.accumulatedText.isNotEmpty) {
        accumulated = event.accumulatedText;
      } else if (event.deltaText.isNotEmpty) {
        accumulated += event.deltaText;
      }
    }

    var cleaned = accumulated.trim();
    if (cleaned.startsWith('```')) {
      cleaned = cleaned
          .replaceFirst(RegExp(r'^```[a-zA-Z0-9_-]*\r?\n?'), '')
          .replaceFirst(RegExp(r'\r?\n?```$'), '')
          .trim();
    }
    if (cleaned.length >= 2 &&
        ((cleaned.startsWith('"') && cleaned.endsWith('"')) ||
            (cleaned.startsWith('«') && cleaned.endsWith('»')))) {
      cleaned = cleaned.substring(1, cleaned.length - 1).trim();
    }
    return cleaned;
  }

  void _bindStoresForDirectory(Directory directory) {
    _store = SpecProjectStore(directory);
    _glossaryStore = CompanyGlossaryStore(directory);
    _glossaryGovernanceStore = GlossaryGovernanceStore(directory);
    _modelDictionaryStore = ModelDictionaryStore(directory);
    _domainCatalogStore = DomainCatalogStore(directory);
    _enterpriseRateCardStore = EnterpriseRateCardStore(directory);
    _adrStore = AdrCatalogStore(directory);
    _runCatalogStore = RunCatalogStore(directory);
    _buildBacklogStore = RunCatalogStore.forBuildBacklog(directory);
    _localCodebaseLinksStore = LocalCodebaseLinksStore(directory);
    _reverseImportHistoryStore = ReverseImportHistoryStore(directory);
    _localWorkshopCollabStore = LocalWorkshopCollabStore(directory);
    _rebindSearchIndexForWorkspace();
  }

  @override
  void _clearProjectFocusState() {
    _focusedObjectId = null;
    _focusedAttributePath = const <String>[];
    _businessObjectFilter = '';
    _focusedBusinessRuleId = null;
    _focusHighlightTargetKey = null;
    _focusedEventStormFlowId = null;
    _focusedEventStormNodeId = null;
    _focusedExampleStoryId = null;
    _focusedJourneyId = null;
    _focusedRouteId = null;
    _focusedScreenId = null;
    _focusedDocumentId = null;
    _focusedScreenZone = null;
    _focusedScreenTabIndex = 0;
    _focusedFixtureId = null;
    _focusedFeatureId = null;
    _focusedScenarioId = null;
    _focusedTddSuiteId = null;
    _focusedCostProfileId = null;
    _focusedWbsItemId = null;
    _focusedRunItemId = null;
    _focusedRiskItemId = null;
    _lastSentAiContexts.removeWhere(
      (key, _) =>
          key == 'global' ||
          key == 'portfolio' ||
          key.startsWith('spec:') ||
          key.startsWith('ux:') ||
          key.startsWith('qa:') ||
          key.startsWith('cost:'),
    );
  }

  void _resetInMemoryState() {
    _project = null;
    _recentProjects = const <SpecProjectSummary>[];
    _workspaceProjectsCache.clear();
    _businessObjectsCache.clear();
    _undoStack.clear();
    _redoStack.clear();
    _companyGlossary = CompanyGlossary.empty;
    _glossaryChatMessages = const <SpecChatMessage>[];
    _glossaryUndoStack.clear();
    _glossaryRedoStack.clear();
    _glossaryGovernance = GlossaryGovernanceCatalog.empty;
    _glossaryGovernanceChatMessages = const <SpecChatMessage>[];
    _glossaryGovernanceUndoStack.clear();
    _glossaryGovernanceRedoStack.clear();
    _modelPreferences = BusinessObjectModelPreferences.defaults;
    _enterpriseRateCard = EnterpriseRateCard.defaults;
    _domainCatalog = DomainCatalog.empty;
    _domainCatalogUndoStack.clear();
    _domainCatalogRedoStack.clear();
    _domainCatalogUndoBatchDepth = 0;
    _domainCatalogBatchSnapshot = null;
    _reverseImportHistory = ReverseImportHistory.empty;
    _adrCatalog = AdrCatalog.empty;
    _runRecurringTasks = const <RunRecurringTask>[];
    _runBacklogRegistry = RequestsBacklogRegistry.defaultForScope(
      RequestsBacklogScope.run,
    );
    _buildBacklogRegistry = RequestsBacklogRegistry.defaultForScope(
      RequestsBacklogScope.build,
    );
    _runBacklogCatalogsById.clear();
    _buildBacklogCatalogsById.clear();
    _runBacklogChatsById.clear();
    _buildBacklogChatsById.clear();
    _runBacklogUiStatesById.clear();
    _buildBacklogUiStatesById.clear();
    _runBacklogUiRevisionsById.clear();
    _buildBacklogUiRevisionsById.clear();
    _runBacklogLastAiAffectedById.clear();
    _buildBacklogLastAiAffectedById.clear();
    _runCatalog = RunCatalog.empty;
    _buildBacklogCatalog = RunCatalog.empty;
    _adrChatMessages = const <SpecChatMessage>[];
    _runChatMessages = const <SpecChatMessage>[];
    _runRequestsChatMessages = const <SpecChatMessage>[];
    _buildBacklogChatMessages = const <SpecChatMessage>[];
    _projectSearchChatMessages = const <SpecChatMessage>[];
    _projectSearchFilters = ProjectSearchFilterState.initial;
    _projectSearchFilterRevision = 0;
    _runRequestsUiState = RunRequestsUiState.initial;
    _runRequestsUiRevision = 0;
    _buildBacklogUiState = RunRequestsUiState.initial;
    _buildBacklogUiRevision = 0;
    _projectSearchOpenRevision = 0;
    _portfolioAiUpdateRevision = 0;
    _projectSearchOpenRequest = null;
    _lastRunAiAffectedTaskId = null;
    _lastRunAiAffectedRequestId = null;
    _lastBuildBacklogAiAffectedRequestId = null;
    _lexiconAiTurnChanges = LexiconAiTurnChanges.empty;
    _focusedAdrId = null;
    _focusedAdrScope = null;
    _focusedAdrDomainId = null;
    _focusedAdrKind = null;
    _focusedAdrStatus = null;
    _focusedAdrCategory = null;
    _focusedAdrSearchQuery = '';
    _adrFocusRevision = 0;
    _activeDesignDomainId = null;
    _activeDesignBackendServiceByDomain.clear();
    _activeDesignFrontendServiceByDomain.clear();
    _modelPrefsUndoStack.clear();
    _modelPrefsRedoStack.clear();
    _rateCardUndoStack.clear();
    _rateCardRedoStack.clear();
    _clearProjectFocusState();
    _lastSentAiContexts.clear();
    _domainModelFocus.clear();
    _domainLayerActiveTab.clear();
    _sendingDomainLayerKey = null;
    _useCaseActiveTab.clear();
    _pureJsPreviewCache.clear();
    _sendingUseCaseDomainId = null;
    _systemsServicesActiveFilters.clear();
    _allDomainsSystemsServicesChat = const <SpecChatMessage>[];
    _sendingSystemsServicesDomainId = null;
    _sendingSystemCapabilitiesKey = null;
    _sendingValueObjectsKey = null;
    _sendingFrontendDesignKey = null;
    _sendingPortfolio = false;
    _sendingProjectAudit = false;
    _sendingSecurityDesign = false;
    _sendingAdr = false;
    _sendingArchitectureChat = false;
    _sendingRun = false;
    _sendingRunRequests = false;
    _sendingBuildBacklog = false;
    _sendingThreeAmigos = false;
    _threeAmigosActiveRequestId = null;
    _threeAmigosActiveSessionId = null;
    _threeAmigosActiveScope = null;
    _threeAmigosActiveParticipantName = '';
    _threeAmigosActiveParticipantRole = '';
    _threeAmigosCurrentStep = 0;
    _threeAmigosTotalSteps = 0;
    _sendingProjectSearch = false;
    _sendingRuleDetailId = null;
    _lastError = null;
  }

  Future<void> _loadPanelWidths() async {
    final loaded = await _workspaceStore.loadPanelWidths();
    if (loaded.isEmpty) return;
    for (final entry in loaded.entries) {
      _panelWidths.putIfAbsent(entry.key, () => entry.value);
    }
  }

  Future<void> _loadWorkspaceState({required bool restoreLastProject}) async {
    _projectLoadFailure = null;
    _saveFailures.clear();
    for (final store in _guardedStores) {
      store.resetLoadFailure();
    }
    // Un échec ci-dessous verrouille le store concerné (voir
    // [SpecStoreLoadGuard]) : le contenu vide affiché ne peut pas être enregistré.
    _recentProjects = await _store.listProjects();
    try {
      _companyGlossary = await _glossaryStore.loadGlossary();
    } catch (_) {
      _companyGlossary = CompanyGlossary.empty;
    }
    try {
      _glossaryChatMessages = await _glossaryStore.loadChatMessages();
    } catch (_) {
      _glossaryChatMessages = const <SpecChatMessage>[];
    }
    try {
      _glossaryGovernance = await _glossaryGovernanceStore.loadCatalog();
    } catch (_) {
      _glossaryGovernance = GlossaryGovernanceCatalog.empty;
    }
    try {
      _glossaryGovernanceChatMessages = await _glossaryGovernanceStore
          .loadChatMessages();
    } catch (_) {
      _glossaryGovernanceChatMessages = const <SpecChatMessage>[];
    }
    try {
      _modelPreferences = await _modelDictionaryStore.load();
    } catch (_) {
      _modelPreferences = BusinessObjectModelPreferences.defaults;
    }
    try {
      _enterpriseRateCard = await _enterpriseRateCardStore.load();
    } catch (_) {
      _enterpriseRateCard = EnterpriseRateCard.defaults;
    }
    try {
      _domainCatalog = await _domainCatalogStore.load();
    } catch (_) {
      _domainCatalog = DomainCatalog.empty;
    }
    if (restoreLastProject) await _restoreLastActiveProject();
    notifyListeners();
    try {
      _adrCatalog = await _adrStore.loadCatalog();
    } catch (_) {
      _adrCatalog = AdrCatalog.empty;
    }
    try {
      _adrChatMessages = await _adrStore.loadChatMessages();
    } catch (_) {
      _adrChatMessages = const <SpecChatMessage>[];
    }
    if (!_adrCatalog.isEmpty || _adrChatMessages.isNotEmpty) {
      notifyListeners();
    }
    try {
      final rootRunCatalog = await _runCatalogStore.loadCatalog();
      _runRecurringTasks = rootRunCatalog.tasks;
      _runChatMessages = await _runCatalogStore.loadChatMessages();
      _runBacklogRegistry = await _runCatalogStore.loadBacklogRegistry(
        scope: RequestsBacklogScope.run,
      );
      _runBacklogCatalogsById.clear();
      _runBacklogChatsById.clear();
      for (final backlog in _runBacklogRegistry.backlogs) {
        final cat = backlog.usesRootStorage
            ? rootRunCatalog
            : await _runCatalogStore.loadCatalogForBacklog(backlog);
        _runBacklogCatalogsById[backlog.id] = cat;
        _runBacklogChatsById[backlog.id] = await _runCatalogStore
            .loadRequestsChatMessagesForBacklog(backlog);
      }
      _syncActiveBacklogCache(RequestsBacklogScope.run);
      if (!_runCatalog.isEmpty ||
          _runChatMessages.isNotEmpty ||
          _runRequestsChatMessages.isNotEmpty ||
          _runBacklogRegistry.backlogs.length > 1) {
        notifyListeners();
      }
    } catch (_) {
      _runRecurringTasks = const <RunRecurringTask>[];
      _runBacklogRegistry = RequestsBacklogRegistry.defaultForScope(
        RequestsBacklogScope.run,
      );
      _runBacklogCatalogsById.clear();
      _runBacklogChatsById.clear();
      _runCatalog = RunCatalog.empty;
      _runChatMessages = const <SpecChatMessage>[];
      _runRequestsChatMessages = const <SpecChatMessage>[];
    }
    try {
      final rootBuildCatalog = await _buildBacklogStore.loadCatalog();
      _buildBacklogRegistry = await _buildBacklogStore.loadBacklogRegistry(
        scope: RequestsBacklogScope.build,
      );
      _buildBacklogCatalogsById.clear();
      _buildBacklogChatsById.clear();
      for (final backlog in _buildBacklogRegistry.backlogs) {
        final cat = backlog.usesRootStorage
            ? rootBuildCatalog
            : await _buildBacklogStore.loadCatalogForBacklog(backlog);
        _buildBacklogCatalogsById[backlog.id] = cat;
        _buildBacklogChatsById[backlog.id] = await _buildBacklogStore
            .loadRequestsChatMessagesForBacklog(backlog);
      }
      _syncActiveBacklogCache(RequestsBacklogScope.build);
      if (!_buildBacklogCatalog.isEmpty ||
          _buildBacklogChatMessages.isNotEmpty ||
          _buildBacklogRegistry.backlogs.length > 1) {
        notifyListeners();
      }
    } catch (_) {
      _buildBacklogRegistry = RequestsBacklogRegistry.defaultForScope(
        RequestsBacklogScope.build,
      );
      _buildBacklogCatalogsById.clear();
      _buildBacklogChatsById.clear();
      _buildBacklogCatalog = RunCatalog.empty;
      _buildBacklogChatMessages = const <SpecChatMessage>[];
    }
    try {
      _localCodebaseLinks = await _localCodebaseLinksStore.load();
    } catch (_) {
      _localCodebaseLinks = LocalCodebaseLinks.empty;
    }
    try {
      _reverseImportHistory = await _reverseImportHistoryStore.load();
    } catch (_) {
      _reverseImportHistory = ReverseImportHistory.empty;
    }
    _workshopCollabSessionsCache.clear();
    try {
      _workshopCollabIndex = await _localWorkshopCollabStore.loadIndex();
    } catch (_) {
      _workshopCollabIndex = const <WorkshopCollabSessionIndexEntry>[];
    }
    try {
      _workshopCollabCustomPresets = await _localWorkshopCollabStore
          .loadCustomPresets();
    } catch (_) {
      _workshopCollabCustomPresets = WorkshopCollabCustomPresets.empty;
    }
    if (storageLoadFailures.isNotEmpty) notifyListeners();
    _triggerInitialSearchIndexSync();
  }

  /// Enregistre un contenu local à la machine. Un échec est signalé sans
  /// interrompre l'action en cours, qui garde son résultat en mémoire.
  Future<void> _saveLocal(
    String key,
    String label,
    Future<void> Function() save,
  ) async {
    try {
      await _trackSave(key, label, save);
    } catch (_) {
      // Signalé par [storageSaveFailures] ou [storageLoadFailures].
    }
  }

  /// Table locale machine (`.local/codebase_links.json`, hors Git) des
  /// liaisons vers les dossiers de code source.
  LocalCodebaseLinks get localCodebaseLinks => _localCodebaseLinks;

  /// Retourne le dossier de code source local mappé au service SI [serviceId],
  /// ou `null`.
  String? serviceCodeDirectory(String serviceId) =>
      _localCodebaseLinks.directoryForService(serviceId);

  /// Associe (ou supprime si [path] est vide/`null`) un dossier local de code
  /// source au service SI [serviceId] dans `.local/codebase_links.json`.
  Future<void> setServiceCodeDirectory(String serviceId, String? path) async {
    final next = _localCodebaseLinks.withServiceDirectory(serviceId, path);
    if (next == _localCodebaseLinks) return;
    _localCodebaseLinks = next;
    notifyListeners();
    await _saveLocal(
      'codebase_links',
      'Dossiers de code liés',
      () => _localCodebaseLinksStore.save(_localCodebaseLinks),
    );
  }

  /// Retourne les dossiers de code source explicitement attachés au ticket
  /// [requestId].
  List<String> requestCodeDirectories(String requestId) =>
      _localCodebaseLinks.directoriesForRequest(requestId);

  /// Enregistre les dossiers de code source explicitement attachés au ticket
  /// [requestId] dans `.local/codebase_links.json`.
  Future<void> setRequestCodeDirectories(
    String requestId,
    List<String> paths,
  ) async {
    final next = _localCodebaseLinks.withRequestDirectories(requestId, paths);
    if (next == _localCodebaseLinks) return;
    _localCodebaseLinks = next;
    notifyListeners();
    await _saveLocal(
      'codebase_links',
      'Dossiers de code liés',
      () => _localCodebaseLinksStore.save(_localCodebaseLinks),
    );
  }

  /// Résout la liste dédupliquée des [CodebaseSourceRoot] actives pour
  /// [request] en combinant le mapping local des services SI du périmètre et
  /// les dossiers attachés au ticket.
  List<CodebaseSourceRoot> resolveCodebaseRootsForRequest(
    RunRequest request, {
    List<String>? serviceIdsOverride,
  }) => LocalCodebaseLinksStore.resolveRootsForRequest(
    request: request,
    links: _localCodebaseLinks,
    domainCatalog: _domainCatalog,
    serviceIdsOverride: serviceIdsOverride,
  );

  /// Historique local machine (`.local/reverse_import_paths.json`) des chemins
  /// sur disque d'imports Reverse Spec et Reverse Design Backend mémorisés.
  ReverseImportHistory get reverseImportHistory => _reverseImportHistory;

  /// Enregistre (ou met à jour) un chemin d'import Reverse sur disque dans
  /// `.local/reverse_import_paths.json` pour permettre le rejeu sans IA et la
  /// synchronisation disque.
  Future<void> recordReverseImportPath(SavedReverseImportEntry entry) async {
    final next = _reverseImportHistory.recordImport(entry);
    if (next == _reverseImportHistory) return;
    _reverseImportHistory = next;
    notifyListeners();
    await _saveLocal(
      'reverse_imports',
      'Imports Reverse mémorisés',
      () => _reverseImportHistoryStore.save(_reverseImportHistory),
    );
  }

  /// Supprime une entrée de chemin mémorisée par son identifiant [id].
  Future<void> removeSavedReverseImport(String id) async {
    final next = _reverseImportHistory.removeById(id);
    if (next == _reverseImportHistory) return;
    _reverseImportHistory = next;
    notifyListeners();
    await _saveLocal(
      'reverse_imports',
      'Imports Reverse mémorisés',
      () => _reverseImportHistoryStore.save(_reverseImportHistory),
    );
  }

  /// Rafraîchit la liste des projets sauvegardés.
  Future<void> refreshRecentProjects() async {
    _recentProjects = await _store.listProjects();
    final validIds = <String>{for (final s in _recentProjects) s.id};
    _workspaceProjectsCache.removeWhere((id, _) => !validIds.contains(id));
    notifyListeners();
  }

  /// Projets du workspace déjà disponibles en mémoire (projet actif en priorité
  /// et projets précédemment chargés depuis le store).
  List<SpecForgeProject> get cachedWorkspaceProjects {
    final result = <SpecForgeProject>[];
    final seenIds = <String>{};
    if (_project != null) {
      result.add(_project!);
      seenIds.add(_project!.id);
    }
    for (final summary in _recentProjects) {
      if (!seenIds.add(summary.id)) continue;
      final cached = _workspaceProjectsCache[summary.id];
      if (cached != null) {
        result.add(cached.project);
      }
    }
    for (final entry in _workspaceProjectsCache.entries) {
      if (seenIds.add(entry.key)) {
        result.add(entry.value.project);
      }
    }
    return List<SpecForgeProject>.unmodifiable(result);
  }

  /// Charge de façon incrémentale et met en cache l'ensemble des projets du
  /// workspace (en privilégiant toujours le projet actif en mémoire).
  Future<List<SpecForgeProject>> loadAllWorkspaceProjects() async {
    final summaries = _recentProjects.isNotEmpty
        ? _recentProjects
        : await _store.listProjects();
    if (_recentProjects.isEmpty && summaries.isNotEmpty) {
      _recentProjects = summaries;
    }

    final result = <SpecForgeProject>[];
    final seenIds = <String>{};
    if (_project != null) {
      result.add(_project!);
      seenIds.add(_project!.id);
      _workspaceProjectsCache[_project!.id] = (
        updatedAt: _project!.updatedAt,
        project: _project!,
      );
    }

    for (final summary in summaries) {
      if (!seenIds.add(summary.id)) continue;
      final cached = _workspaceProjectsCache[summary.id];
      if (cached != null && cached.updatedAt == summary.updatedAt) {
        result.add(cached.project);
        continue;
      }
      try {
        final loaded = await _store.loadProject(summary.id);
        if (loaded != null) {
          _workspaceProjectsCache[summary.id] = (
            updatedAt: summary.updatedAt,
            project: loaded,
          );
          result.add(loaded);
        }
      } catch (_) {
        // Ignore un projet illisible sans bloquer l'analyse des autres projets.
      }
    }
    return List<SpecForgeProject>.unmodifiable(result);
  }

  /// Met à jour le fournisseur IA actif (`Gemini`, `Claude API`, `Claude CLI`).
  void setAiProvider(SpecAiProvider provider) {
    if (_aiProvider == provider) return;
    _aiProvider = provider;
    _aiProviderSettings = _aiProviderSettings.copyWith(provider: provider);
    _searchIndexService?.onEmbeddingSettingsChanged();
    notifyListeners();
  }

  /// Met à jour le profil métier et/ou le niveau d'expertise des chats IA.
  void setChatAudience({SpecAiChatRole? role, SpecAiChatLevel? level}) {
    final nextRole = role ?? _chatRole;
    final nextLevel = level ?? _chatLevel;
    if (nextRole == _chatRole && nextLevel == _chatLevel) return;
    _chatRole = nextRole;
    _chatLevel = nextLevel;
    notifyListeners();
  }

  /// Met à jour le prisme actif utilisé pour calibrer le contexte des chats IA.
  void setPrism(SpecForgePrism prism) {
    if (_prism == prism) return;
    _prism = prism;
    notifyListeners();
  }

  /// Met à jour le mode de vitesse IA.
  void setSpeedMode(VibeAiSpeedMode mode) {
    if (_speedMode == mode) return;
    _speedMode = mode;
    notifyListeners();
  }

  /// Met à jour le niveau de questionnement.
  void setQuestioningLevel(VibeQuestioningLevel level) {
    if (_questioningLevel == level) return;
    _questioningLevel = level;
    notifyListeners();
  }

  /// Charge un projet [SpecForgeProject] du workspace courant par son [projectId]
  /// sans modifier le projet actif ouvert dans les wizards.
  Future<SpecForgeProject?> loadWorkspaceProjectById(String projectId) async {
    final trimmed = projectId.trim();
    if (trimmed.isEmpty) return null;
    if (_project != null && _project!.id == trimmed) {
      return _project;
    }
    try {
      return await _store.loadProject(trimmed);
    } catch (_) {
      return null;
    }
  }
}
