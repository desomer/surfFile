part of '../spec_forge_controller.dart';

/// Cycle de vie des projets, initiatives, features, seeders, analyses d’impact, undo/redo, préférences modèle et grille tarifaire.
mixin _SpecForgeProjectMixin
    on
        _SpecForgeControllerBase,
        _SpecForgeWorkspaceMixin,
        _SpecForgeSpecChatMixin {
  /// Indique si un Undo est disponible sur le dictionnaire technique.
  bool get canUndoModelPreferences => _modelPrefsUndoStack.isNotEmpty;

  /// Indique si un Redo est disponible sur le dictionnaire technique.
  bool get canRedoModelPreferences => _modelPrefsRedoStack.isNotEmpty;

  /// Indique si un Undo est disponible sur la grille tarifaire d'entreprise.
  bool get canUndoEnterpriseRateCard => _rateCardUndoStack.isNotEmpty;

  /// Indique si un Redo est disponible sur la grille tarifaire d'entreprise.
  bool get canRedoEnterpriseRateCard => _rateCardRedoStack.isNotEmpty;

  /// Crée un nouveau projet à partir de [idea], le sauvegarde et lance
  /// l'étape 1 uniquement si [autoKickoff] vaut `true` (sinon l'utilisateur
  /// démarre manuellement via le bouton « Commencer » du chat d'étape).
  Future<void> createProjectFromIdea({
    required String idea,
    String? name,
    bool autoKickoff = false,
  }) async {
    _requireEditablePage();
    await _activateNewProject(
      SpecForgeProject.fromIdea(idea: idea, name: name),
    );

    if (autoKickoff) {
      await kickoffStageIfEmpty(SpecForgeStage.vision);
    }
  }

  /// Crée un projet d'évolution qui reprend les objets métier [selection] des
  /// domaines et leurs règles, avec l'existant marqué « Existant ».
  ///
  /// Les domaines ne sont pas modifiés. Lève une [FormatException] si la
  /// sélection est vide ou contient des homonymes.
  Future<void> createProjectFromDomains({
    required Set<DomainEntryKey> selection,
    String idea = '',
    String? name,
    List<({SpecForgeProject project, String featureId})> deliveredFeatures =
        const [],
  }) async {
    _requireEditablePage();
    await _activateNewProject(
      DomainProjectBuilder.build(
        catalog: _domainCatalog,
        selection: selection,
        idea: idea,
        name: name,
        modelPreferences: _modelPreferences,
        deliveredFeatures: deliveredFeatures,
      ),
    );
  }

  /// Ajoute à la feature active des objets [selection] des domaines, avec leurs
  /// règles et le contenu de [deliveredFeatures]. S'annule comme toute
  /// modification. Lève une [FormatException] si la sélection est invalide.
  Future<void> addDomainObjectsToProject({
    required Set<DomainEntryKey> selection,
    List<({SpecForgeProject project, String featureId})> deliveredFeatures =
        const [],
  }) async {
    final current = _project;
    if (current == null || _refuseIfActiveFeatureLocked()) return;
    await updateProject(
      DomainProjectBuilder.addTo(
        current,
        catalog: _domainCatalog,
        selection: selection,
        modelPreferences: _modelPreferences,
        deliveredFeatures: deliveredFeatures,
      ),
    );
  }

  /// Demande à l'IA quels objets des domaines et quelles features livrées
  /// reprendre pour [need], hors objets [present] dans le projet. N'écrit rien.
  ///
  /// Retourne `null` dès que [isCancelled] devient vrai.
  Future<DomainSelectionProposal?> proposeDomainSelection({
    required String need,
    Set<DomainEntryKey> present = const {},
    bool Function()? isCancelled,
  }) async {
    final choices = DomainSelectionChoices.of(_domainCatalog, present: present);
    if (need.trim().isEmpty || choices.isEmpty) {
      throw const FormatException(
        'Décrivez l’évolution et vérifiez qu’il reste des objets à reprendre.',
      );
    }
    var text = '';
    await for (final event in _aiService.streamTurn(
      stage: SpecForgeStage.vision,
      prompt: DomainSelectionAiAgent.buildPrompt(need: need, choices: choices),
      speedMode: _speedMode,
      systemInstructionOverride: DomainSelectionAiAgent.systemInstruction,
      staticGuideOverride: DomainSelectionAiAgent.responseGuide,
    )) {
      if (isCancelled?.call() ?? false) return null;
      if (event.deltaText.isNotEmpty) {
        text += event.deltaText;
      } else if (event.accumulatedText.isNotEmpty) {
        text = event.accumulatedText;
      }
    }
    if (isCancelled?.call() ?? false) return null;
    if (text.trim().isEmpty) throw StateError('L’IA n’a rien répondu.');
    final response = SpecAgentResponse.parse(text.trim());
    return DomainSelectionAiAgent.parse(
      message: response.message,
      patch: response.specPatch,
      choices: choices,
    );
  }

  /// Charge, sans l'ouvrir, le projet qui contient la feature livrée [key], ou
  /// `null` s'il a disparu, ne se lit pas ou si la feature a été rouverte.
  Future<SpecForgeProject?> loadDeliveredFeature(
    DeliveredFeatureKey key,
  ) async {
    SpecForgeProject? project = _project;
    if (project?.id != key.projectId) {
      try {
        project = await _store.loadProject(key.projectId);
      } on Object {
        return null;
      }
    }
    return project != null &&
            DeliveredFeatureImporter.deliveredFeature(project, key.featureId) !=
                null
        ? project
        : null;
  }

  Future<void> _activateNewProject(SpecForgeProject created) async {
    _undoStack.clear();
    _redoStack.clear();
    _clearProjectFocusState();
    _lexiconAiTurnChanges = LexiconAiTurnChanges.empty;
    _lastError = null;
    _project = created;
    await _persistProject(created);
    notifyListeners();
  }

  /// Persiste un [SpecForgeProject] construit ou enrichi par l'import Reverse
  /// Spec, l'active comme projet courant et rafraîchit la liste des projets.
  Future<SpecForgeProject> importReverseSpecProject(
    SpecForgeProject imported,
  ) async {
    _requireEditablePage();
    // Un import peut enrichir un projet qui n'est pas ouvert : ses features
    // closes sont protégées de la même façon.
    final existing = _project?.id == imported.id
        ? _project
        : await _store.loadProject(imported.id);
    final guarded = ClosedFeatureGuard.restore(existing, imported);
    if (guarded.blocked.isNotEmpty) closedFeatureRefusals.value++;
    imported = guarded.project;
    imported.validate();
    _undoStack.clear();
    _redoStack.clear();
    _clearProjectFocusState();
    _lexiconAiTurnChanges = LexiconAiTurnChanges.empty;
    _lastError = null;
    // Un audit constate le code : ses écarts ne sont pas des évolutions.
    _replaceProject(imported);
    await _persistProject(imported);
    await refreshRecentProjects();
    notifyListeners();
    return imported;
  }

  /// Marque les artefacts [artifactIds] (exigences, objets métiers, impacts SI) de
  /// la feature active comme étant dans l'état de réalisation [state].
  Future<void> setImplementationState(
    Iterable<String> artifactIds,
    ImplementationState state,
  ) async {
    final current = _project;
    if (current == null) return;
    final next = <String, ImplementationState>{
      ...current.implementationStates,
      for (final id in artifactIds) id: state,
    };
    if (mapEquals(next, current.implementationStates)) return;
    await updateProject(current.copyWith(implementationStates: next));
  }

  /// Met à jour le statut de modération d'un artefact (Reverse Spec ou IA)
  /// dans le projet actif (niveau projet et/ou niveau feature active, ou
  /// feature [featureId] si renseignée).
  Future<void> moderateReverseSpecArtifact({
    required ReverseSpecArtifactKind kind,
    required String artifactId,
    required ReverseSpecModerationStatus status,
    String? reviewerNote,
    String? featureId,
  }) async {
    final current = _project;
    if (current == null) return;
    if (featureId != null && featureId != current.activeFeatureId) {
      await _updateFeatureModeration(
        featureId,
        (registry) => registry.withStatus(
          kind: kind,
          artifactId: artifactId,
          status: status,
          reviewerNote: reviewerNote,
        ),
      );
      return;
    }
    if (status == ReverseSpecModerationStatus.rejected) {
      final entry =
          current.reverseSpecModeration.entryFor(kind, artifactId) ??
          current.activeFeature.reverseSpecModeration.entryFor(
            kind,
            artifactId,
          );
      // Rejeter une suppression revient à restaurer l'élément.
      if (entry != null && entry.isDeletion) {
        await restoreDeletedReverseSpecArtifact(
          kind: kind,
          artifactId: artifactId,
        );
        return;
      }
    }
    final inProjectReg =
        kind == ReverseSpecArtifactKind.lexiconTerm ||
        current.reverseSpecModeration.entryFor(kind, artifactId) != null;
    final inFeatureReg =
        kind != ReverseSpecArtifactKind.lexiconTerm &&
        (!inProjectReg ||
            current.activeFeature.reverseSpecModeration.entryFor(
                  kind,
                  artifactId,
                ) !=
                null);
    final nextProjReg = inProjectReg
        ? current.reverseSpecModeration.withStatus(
            kind: kind,
            artifactId: artifactId,
            status: status,
            reviewerNote: reviewerNote,
          )
        : current.reverseSpecModeration;
    final nextFeatReg = inFeatureReg
        ? current.activeFeature.reverseSpecModeration.withStatus(
            kind: kind,
            artifactId: artifactId,
            status: status,
            reviewerNote: reviewerNote,
          )
        : current.activeFeature.reverseSpecModeration;
    if (nextProjReg == current.reverseSpecModeration &&
        nextFeatReg == current.activeFeature.reverseSpecModeration) {
      return;
    }
    await updateProject(
      current.copyWith(
        reverseSpecModeration: nextProjReg,
        activeFeatureReverseSpecModeration: nextFeatReg,
      ),
    );
  }

  /// Applique [transform] au registre de modération de la feature [featureId]
  /// (ou de toutes les features si `null`) sans changer la feature active.
  Future<void> _updateFeatureModeration(
    String? featureId,
    ReverseSpecModerationRegistry Function(ReverseSpecModerationRegistry)
    transform,
  ) async {
    final current = _project;
    if (current == null) return;
    var changed = false;
    final initiatives = <SpecInitiative>[
      for (final init in current.initiatives)
        init.copyWith(
          features: <SpecFeatureSpec>[
            for (final feature in init.features)
              if (featureId == null || feature.id == featureId)
                () {
                  final next = transform(feature.reverseSpecModeration);
                  if (next == feature.reverseSpecModeration) return feature;
                  changed = true;
                  return feature.copyWith(reverseSpecModeration: next);
                }()
              else
                feature,
          ],
        ),
    ];
    if (!changed) return;
    await updateProject(current.copyWith(initiatives: initiatives));
  }

  /// Valide en lot tous les artefacts Reverse Spec encore en attente de
  /// modération pour les catégories [kinds] dans le projet/feature actif, ou
  /// dans toutes les features si [allFeatures].
  Future<void> approveAllReverseSpecArtifacts(
    Set<ReverseSpecArtifactKind> kinds, {
    bool allFeatures = false,
  }) async {
    if (kinds.isEmpty) return;
    if (allFeatures) {
      await _updateFeatureModeration(
        null,
        (registry) => registry.approveAllForKinds(kinds),
      );
    }
    final current = _project;
    if (current == null) return;
    final nextProjReg = current.reverseSpecModeration.approveAllForKinds(kinds);
    final nextFeatReg = current.activeFeature.reverseSpecModeration
        .approveAllForKinds(kinds);
    if (nextProjReg == current.reverseSpecModeration &&
        nextFeatReg == current.activeFeature.reverseSpecModeration) {
      return;
    }
    await updateProject(
      current.copyWith(
        reverseSpecModeration: nextProjReg,
        activeFeatureReverseSpecModeration: nextFeatReg,
      ),
    );
  }

  /// Retire du registre de modération les entrées déjà validées (`approved`)
  /// appartenant à [kinds] dans le projet/feature actif, ou dans toutes les
  /// features si [allFeatures].
  Future<void> clearApprovedReverseSpecArtifacts(
    Set<ReverseSpecArtifactKind> kinds, {
    bool allFeatures = false,
  }) async {
    if (kinds.isEmpty) return;
    if (allFeatures) {
      await _updateFeatureModeration(
        null,
        (registry) => registry.clearApprovedForKinds(kinds),
      );
    }
    final current = _project;
    if (current == null) return;
    final nextProjReg = current.reverseSpecModeration.clearApprovedForKinds(
      kinds,
    );
    final nextFeatReg = current.activeFeature.reverseSpecModeration
        .clearApprovedForKinds(kinds);
    if (nextProjReg == current.reverseSpecModeration &&
        nextFeatReg == current.activeFeature.reverseSpecModeration) {
      return;
    }
    await updateProject(
      current.copyWith(
        reverseSpecModeration: nextProjReg,
        activeFeatureReverseSpecModeration: nextFeatReg,
      ),
    );
  }

  /// Restaure dans le projet/feature actif l'artefact supprimé (par l'IA ou un
  /// import) décrit par l'entrée de modération ([kind], [artifactId]), puis
  /// retire cette entrée du registre. Retourne `false` si aucune suppression
  /// restaurable n'est suivie ou si la restauration échoue (voir [lastError]).
  Future<bool> restoreDeletedReverseSpecArtifact({
    required ReverseSpecArtifactKind kind,
    required String artifactId,
  }) async {
    final current = _project;
    if (current == null) return false;
    final projectEntry = current.reverseSpecModeration.entryFor(
      kind,
      artifactId,
    );
    final featureEntry = current.activeFeature.reverseSpecModeration.entryFor(
      kind,
      artifactId,
    );
    final projectLevel = projectEntry?.isDeletion ?? false;
    final entry = projectLevel ? projectEntry : featureEntry;
    if (entry == null || !entry.isDeletion) return false;
    final SpecForgeProject restored;
    try {
      restored = ProjectWizardModerationTracker.restoreDeleted(
        current,
        entry,
        projectLevel: projectLevel,
      );
    } on Object catch (error) {
      _lastError = 'Restauration impossible : $error';
      notifyListeners();
      return false;
    }
    await updateProject(
      restored.copyWith(
        reverseSpecModeration: restored.reverseSpecModeration.withoutEntry(
          kind,
          artifactId,
        ),
        activeFeatureReverseSpecModeration: restored
            .activeFeature
            .reverseSpecModeration
            .withoutEntry(kind, artifactId),
      ),
    );
    return true;
  }

  /// Retire une entrée individuelle du registre de modération du projet/feature
  /// actif (ou de la feature [featureId] si renseignée). Pour une suppression,
  /// cela confirme définitivement la suppression.
  Future<void> dismissReverseSpecArtifact({
    required ReverseSpecArtifactKind kind,
    required String artifactId,
    String? featureId,
  }) async {
    final current = _project;
    if (current == null) return;
    if (featureId != null && featureId != current.activeFeatureId) {
      await _updateFeatureModeration(
        featureId,
        (registry) => registry.withoutEntry(kind, artifactId),
      );
      return;
    }
    final nextProjReg = current.reverseSpecModeration.withoutEntry(
      kind,
      artifactId,
    );
    final nextFeatReg = current.activeFeature.reverseSpecModeration
        .withoutEntry(kind, artifactId);
    if (nextProjReg == current.reverseSpecModeration &&
        nextFeatReg == current.activeFeature.reverseSpecModeration) {
      return;
    }
    await updateProject(
      current.copyWith(
        reverseSpecModeration: nextProjReg,
        activeFeatureReverseSpecModeration: nextFeatReg,
      ),
    );
  }

  /// Persiste un [DomainCatalog] enrichi par l'import Reverse Spec et notifie les vues.
  Future<DomainCatalog> importReverseSpecDesignCatalog(
    DomainCatalog nextCatalog,
  ) async {
    await updateDomainCatalog(nextCatalog);
    return _domainCatalog;
  }

  /// Met à jour le statut de modération d'un actif d'urbanisme importé par
  /// Reverse Spec dans le [DomainCatalog].
  Future<void> moderateDesignReverseSpecArtifact({
    required ReverseSpecArtifactKind kind,
    required String artifactId,
    required ReverseSpecModerationStatus status,
    String? reviewerNote,
  }) async {
    final nextReg = _domainCatalog.reverseSpecModeration.withStatus(
      kind: kind,
      artifactId: artifactId,
      status: status,
      reviewerNote: reviewerNote,
    );
    if (nextReg == _domainCatalog.reverseSpecModeration) return;
    await importReverseSpecDesignCatalog(
      _domainCatalog.copyWith(reverseSpecModeration: nextReg),
    );
  }

  /// Valide en lot les actifs d'urbanisme Reverse Spec de [kinds] dans le [DomainCatalog].
  Future<void> approveAllDesignReverseSpecArtifacts(
    Set<ReverseSpecArtifactKind> kinds,
  ) async {
    final nextReg = _domainCatalog.reverseSpecModeration.approveAllForKinds(
      kinds,
    );
    if (nextReg == _domainCatalog.reverseSpecModeration) return;
    await importReverseSpecDesignCatalog(
      _domainCatalog.copyWith(reverseSpecModeration: nextReg),
    );
  }

  /// Retire du registre de modération Design les entrées déjà validées (`approved`)
  /// appartenant à [kinds].
  Future<void> clearApprovedDesignReverseSpecArtifacts(
    Set<ReverseSpecArtifactKind> kinds,
  ) async {
    final nextReg = _domainCatalog.reverseSpecModeration.clearApprovedForKinds(
      kinds,
    );
    if (nextReg == _domainCatalog.reverseSpecModeration) return;
    await importReverseSpecDesignCatalog(
      _domainCatalog.copyWith(reverseSpecModeration: nextReg),
    );
  }

  /// Retire une entrée individuelle du registre de modération du [DomainCatalog].
  Future<void> dismissDesignReverseSpecArtifact({
    required ReverseSpecArtifactKind kind,
    required String artifactId,
  }) async {
    final nextReg = _domainCatalog.reverseSpecModeration.withoutEntry(
      kind,
      artifactId,
    );
    if (nextReg == _domainCatalog.reverseSpecModeration) return;
    await importReverseSpecDesignCatalog(
      _domainCatalog.copyWith(reverseSpecModeration: nextReg),
    );
  }

  /// Appelle l'agent IA [ReverseSpecImportAiAgent] pour structurer le nom de
  /// projet, les initiatives et les features d'un import Reverse Spec.
  Future<ReverseSpecImportAiResult> refineReverseSpecImportWithAi({
    required ReverseSpecBundle bundle,
    required ReverseSpecImportPlan currentPlan,
    String userInstruction = '',
    ValueChanged<String>? onStreamMessage,
    ValueChanged<AiUsageMetrics>? onLiveUsage,
    ValueChanged<int>? onStreamCharCount,
  }) async {
    final prompt = ReverseSpecImportAiAgent.buildPrompt(
      bundle: bundle,
      currentPlan: currentPlan,
      userInstruction: userInstruction,
    );

    final parser = SpecStreamParser();
    var accumulated = '';
    AiUsageMetrics? finalUsage;
    final stopwatch = Stopwatch()..start();

    final stream = _aiService.streamTurn(
      stage: SpecForgeStage.vision,
      prompt: prompt,
      speedMode: _speedMode,
      enforceJsonResponse: true,
      systemInstructionOverride: ReverseSpecImportAiAgent.systemInstruction,
      staticGuideOverride: ReverseSpecImportAiAgent.patchSchemaGuide,
    );

    await for (final event in stream) {
      if (event.deltaText.isNotEmpty) {
        accumulated += event.deltaText;
        onStreamCharCount?.call(accumulated.length);
        final snap = parser.addChunk(event.deltaText);
        if (onStreamMessage != null && snap.message != null) {
          onStreamMessage(snap.message!);
        }
      } else if (event.accumulatedText.isNotEmpty) {
        accumulated = event.accumulatedText;
        onStreamCharCount?.call(accumulated.length);
      }
      if (event.liveUsage case final live?) {
        onLiveUsage?.call(live);
      }
      if (event.usage case final usage?) {
        finalUsage = finalUsage == null ? usage : finalUsage.merge(usage);
      }
    }
    stopwatch.stop();

    final effectiveUsage =
        finalUsage ??
        AiUsageMetrics(
          model: _aiProvider.label,
          durationMs: stopwatch.elapsedMilliseconds,
        );

    final raw = accumulated.trim();
    if (raw.isEmpty) {
      throw StateError('Réponse vide de l’assistant IA d’import Reverse Spec.');
    }
    final parsed = SpecAgentResponse.parse(raw);
    return ReverseSpecImportAiAgent.applyPatch(
      bundle: bundle,
      currentPlan: currentPlan,
      message: parsed.message,
      specPatch: parsed.specPatch,
      usage: effectiveUsage,
    );
  }

  /// Ouvre un projet existant par son identifiant.
  Future<void> openProject(String projectId) async {
    final loaded = await _store.loadProject(projectId);
    if (loaded == null) return;
    _projectLoadFailure = null;
    _undoStack.clear();
    _redoStack.clear();
    _clearProjectFocusState();
    _lexiconAiTurnChanges = LexiconAiTurnChanges.empty;
    _lastError = null;
    _replaceProject(loaded);
    await _store.setLastActiveProjectId(loaded.id);
    notifyListeners();
  }

  /// Ferme le projet courant pour revenir à l'écran d'accueil.
  Future<void> closeProject() async {
    _project = null;
    _undoStack.clear();
    _redoStack.clear();
    _clearProjectFocusState();
    _lexiconAiTurnChanges = LexiconAiTurnChanges.empty;
    _lastError = null;
    await refreshRecentProjects();
    notifyListeners();
  }

  /// Supprime un projet du disque.
  Future<void> deleteProject(String projectId) async {
    _requireEditablePage();
    await _store.deleteProject(projectId);
    _workspaceProjectsCache.remove(projectId);
    if (_project?.id == projectId) {
      _project = null;
      _undoStack.clear();
      _redoStack.clear();
      _clearProjectFocusState();
      _lexiconAiTurnChanges = LexiconAiTurnChanges.empty;
    }
    await refreshRecentProjects();
    notifyListeners();
  }

  /// Sélectionne [featureId] comme feature active du projet et réinitialise les focus d'ateliers.
  Future<void> selectActiveFeature(String featureId) async {
    if (_isSending) return;
    final current = _project;
    if (current == null || current.activeFeatureId == featureId) return;
    if (current.featureById(featureId) == null) return;
    _clearProjectFocusState();
    final next = current.selectFeature(featureId);
    _project = next;
    notifyListeners();
    await _persistProject(next);
  }

  /// Crée une nouvelle initiative dans le projet actif (avec une première feature optionnelle).
  Future<SpecInitiative?> addInitiative({
    String? code,
    required String name,
    String description = '',
    String owner = '',
    String targetTimeframe = '',
    RequirementPriority priority = RequirementPriority.must,
    SpecPortfolioStatus status = SpecPortfolioStatus.draft,
    bool createInitialFeature = true,
  }) async {
    final current = _project;
    if (current == null) return null;
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) return null;

    final initCode = (code != null && code.trim().isNotEmpty)
        ? code.trim()
        : current.nextInitiativeCode();
    final initialFeatures = <SpecFeatureSpec>[
      if (createInitialFeature)
        SpecFeatureSpec.create(
          code: current.nextFeatureCode(),
          name: trimmedName,
          description: description,
          priority: priority,
        ),
    ];
    final created = SpecInitiative.create(
      code: initCode,
      name: trimmedName,
      description: description,
      owner: owner,
      targetTimeframe: targetTimeframe,
      priority: priority,
      status: status,
      features: initialFeatures,
    );
    final next = current.copyWith(
      initiatives: <SpecInitiative>[...current.initiatives, created],
      activeFeatureId: initialFeatures.isNotEmpty
          ? initialFeatures.first.id
          : current.activeFeatureId,
    );
    next.validate();
    await updateProject(next);
    return created;
  }

  /// Met à jour les métadonnées d'une initiative existante.
  Future<void> updateInitiativeMetadata({
    required String initiativeId,
    String? code,
    String? name,
    String? description,
    String? owner,
    String? targetTimeframe,
    RequirementPriority? priority,
    SpecPortfolioStatus? status,
  }) async {
    final current = _project;
    if (current == null) return;
    final existing = current.initiativeById(initiativeId);
    if (existing == null) return;
    final updatedInit = existing.copyWith(
      code: code?.trim(),
      name: name != null && name.trim().isNotEmpty
          ? name.trim()
          : existing.name,
      description: description?.trim(),
      owner: owner?.trim(),
      targetTimeframe: targetTimeframe?.trim(),
      priority: priority,
      status: status,
    );
    if (updatedInit == existing) return;
    final next = current.copyWith(
      initiatives: <SpecInitiative>[
        for (final i in current.initiatives)
          if (i.id == initiativeId) updatedInit else i,
      ],
    );
    next.validate();
    await updateProject(next);
  }

  /// Supprime une initiative du projet (en conservant toujours au moins 1 initiative et 1 feature).
  Future<void> deleteInitiative(String initiativeId) async {
    final current = _project;
    if (current == null || current.initiatives.length <= 1) return;
    if (current
            .initiativeById(initiativeId)
            ?.features
            .any((feature) => feature.status.isClosed) ??
        false) {
      closedFeatureRefusals.value++;
      return;
    }
    final remaining = <SpecInitiative>[
      for (final i in current.initiatives)
        if (i.id != initiativeId) i,
    ];
    if (remaining.isEmpty) return;
    final hasAnyFeature = remaining.any((i) => i.features.isNotEmpty);
    if (!hasAnyFeature) {
      remaining[0] = remaining[0].copyWith(
        features: <SpecFeatureSpec>[
          SpecFeatureSpec.create(
            code: 'FEAT-01',
            name: remaining[0].name,
            description: remaining[0].description,
          ),
        ],
      );
    }
    final next = current.copyWith(initiatives: remaining);
    next.validate();
    await updateProject(next);
  }

  /// Réordonne une initiative vers le haut (`delta < 0`) ou vers le bas (`delta > 0`).
  Future<void> moveInitiative(String initiativeId, int delta) async {
    final current = _project;
    if (current == null || delta == 0) return;
    final list = List<SpecInitiative>.from(current.initiatives);
    final idx = list.indexWhere((i) => i.id == initiativeId);
    if (idx < 0) return;
    final target = (idx + delta).clamp(0, list.length - 1);
    if (target == idx) return;
    final moved = list.removeAt(idx);
    list.insert(target, moved);
    await updateProject(current.copyWith(initiatives: list));
  }

  /// Ajoute une nouvelle feature à l'initiative [initiativeId] et l'active optionnellement.
  Future<SpecFeatureSpec?> addFeature({
    required String initiativeId,
    String? code,
    required String name,
    String description = '',
    String targetRelease = '',
    RequirementPriority priority = RequirementPriority.must,
    SpecPortfolioStatus status = SpecPortfolioStatus.draft,
    Set<SpecForgeStage> disabledSpecStages = const <SpecForgeStage>{},
    bool activate = true,
  }) async {
    final current = _project;
    if (current == null) return null;
    final targetInit = current.initiativeById(initiativeId);
    if (targetInit == null) return null;
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) return null;

    final featCode = (code != null && code.trim().isNotEmpty)
        ? code.trim()
        : current.nextFeatureCode();
    final created = SpecFeatureSpec.create(
      code: featCode,
      name: trimmedName,
      description: description,
      targetRelease: targetRelease,
      priority: priority,
      status: status,
      disabledSpecStages: disabledSpecStages,
    );

    final nextInitiatives = <SpecInitiative>[
      for (final i in current.initiatives)
        if (i.id == initiativeId)
          i.copyWith(features: <SpecFeatureSpec>[...i.features, created])
        else
          i,
    ];
    final next = current.copyWith(
      initiatives: nextInitiatives,
      activeFeatureId: activate ? created.id : current.activeFeatureId,
    );
    next.validate();
    await updateProject(next);
    return created;
  }

  /// Met à jour les métadonnées d'une feature (et la déplace vers [targetInitiativeId] si précisé).
  Future<void> updateFeatureMetadata({
    required String featureId,
    String? targetInitiativeId,
    String? code,
    String? name,
    String? description,
    String? targetRelease,
    RequirementPriority? priority,
    SpecPortfolioStatus? status,
    SpecFeatureHandoff? handoff,
    SpecScreensScope? screensScope,
    Set<SpecForgeStage>? disabledSpecStages,
  }) async {
    final current = _project;
    if (current == null) return;
    final existing = current.featureById(featureId);
    final sourceInit = current.initiativeOfFeature(featureId);
    if (existing == null || sourceInit == null) return;

    final nextDesc = description?.trim() ?? existing.description;
    final nextVision =
        (existing.vision.ideaSummary.trim().isEmpty && nextDesc.isNotEmpty)
        ? existing.vision.copyWith(ideaSummary: nextDesc)
        : existing.vision;

    final updatedFeat = existing.copyWith(
      code: code?.trim(),
      name: name != null && name.trim().isNotEmpty
          ? name.trim()
          : existing.name,
      description: nextDesc,
      targetRelease: targetRelease?.trim(),
      priority: priority,
      status: status,
      handoff: handoff,
      screensScope: screensScope,
      disabledSpecStages: disabledSpecStages,
      vision: nextVision,
    );

    final destInitId =
        (targetInitiativeId != null &&
            current.initiativeById(targetInitiativeId) != null)
        ? targetInitiativeId
        : sourceInit.id;

    if (destInitId == sourceInit.id && updatedFeat == existing) return;

    final nextInitiatives = <SpecInitiative>[
      for (final i in current.initiatives)
        if (i.id == sourceInit.id && destInitId == sourceInit.id)
          i.copyWith(
            features: <SpecFeatureSpec>[
              for (final f in i.features)
                if (f.id == featureId) updatedFeat else f,
            ],
          )
        else if (i.id == sourceInit.id)
          i.copyWith(
            features: <SpecFeatureSpec>[
              for (final f in i.features)
                if (f.id != featureId) f,
            ],
          )
        else if (i.id == destInitId)
          i.copyWith(features: <SpecFeatureSpec>[...i.features, updatedFeat])
        else
          i,
    ];

    final next = current.copyWith(initiatives: nextInitiatives);
    next.validate();
    await updateProject(next);
  }

  /// Supprime une feature du projet (tant qu'il reste au moins une autre feature).
  Future<void> deleteFeature(String featureId) async {
    final current = _project;
    if (current == null || current.totalFeatureCount <= 1) return;
    if (current.featureById(featureId)?.status.isClosed ?? false) {
      closedFeatureRefusals.value++;
      return;
    }
    final nextInitiatives = <SpecInitiative>[
      for (final i in current.initiatives)
        i.copyWith(
          features: <SpecFeatureSpec>[
            for (final f in i.features)
              if (f.id != featureId) f,
          ],
        ),
    ];
    final next = current.copyWith(initiatives: nextInitiatives);
    next.validate();
    await updateProject(next);
  }

  /// Réordonne une feature à l'intérieur de son initiative (`delta < 0` haut, `delta > 0` bas).
  Future<void> moveFeature(
    String initiativeId,
    String featureId,
    int delta,
  ) async {
    final current = _project;
    if (current == null || delta == 0) return;
    final init = current.initiativeById(initiativeId);
    if (init == null) return;
    final list = List<SpecFeatureSpec>.from(init.features);
    final idx = list.indexWhere((f) => f.id == featureId);
    if (idx < 0) return;
    final target = (idx + delta).clamp(0, list.length - 1);
    if (target == idx) return;
    final moved = list.removeAt(idx);
    list.insert(target, moved);
    final nextInitiatives = <SpecInitiative>[
      for (final i in current.initiatives)
        if (i.id == initiativeId) i.copyWith(features: list) else i,
    ];
    await updateProject(current.copyWith(initiatives: nextInitiatives));
  }

  /// Valide et met à jour le volet UX du projet actif (avec support Undo/Redo unifié et sauvegarde automatique).
  ///
  /// En mode [UxWorkspaceScopeMode.wholeProject], route automatiquement chaque
  /// modification/suppression vers la feature propriétaire de l'élément et rattache
  /// tout nouvel élément créé à la feature active (`AppBar`).
  Future<void> updateUxSpec(
    UxForgeSpec updatedUx, {
    bool recordUndo = true,
  }) async {
    updatedUx.validate();
    final current = _project;
    if (current == null) return;
    final SpecForgeProject next;
    if (_uxScopeMode == UxWorkspaceScopeMode.wholeProject &&
        current.totalFeatureCount > 1) {
      next = UxProjectAggregator.applyConsolidatedUxSpecToProject(
        originalProject: current,
        updatedConsolidatedUx: updatedUx,
      );
      if (next == current) return;
    } else {
      if (current.uxSpec == updatedUx) return;
      next = current.copyWith(uxSpec: updatedUx);
    }
    next.validate();
    await updateProject(next, recordUndo: recordUndo);
  }

  /// Met à jour le volet UX à partir d'un [UxForgeSpec] consolidé multi-features,
  /// quel que soit le filtre d'affichage [uxScopeMode] actif.
  Future<void> updateConsolidatedUxSpec(
    UxForgeSpec updatedConsolidatedUx, {
    bool recordUndo = true,
  }) async {
    updatedConsolidatedUx.validate();
    final current = _project;
    if (current == null) return;
    final SpecForgeProject next;
    if (current.totalFeatureCount > 1) {
      next = UxProjectAggregator.applyConsolidatedUxSpecToProject(
        originalProject: current,
        updatedConsolidatedUx: updatedConsolidatedUx,
      );
      if (next == current) return;
    } else {
      if (current.uxSpec == updatedConsolidatedUx) return;
      next = current.copyWith(uxSpec: updatedConsolidatedUx);
    }
    next.validate();
    await updateProject(next, recordUndo: recordUndo);
  }

  /// Valide et met à jour le volet QA BDD/TDD du projet actif (avec support Undo/Redo unifié et sauvegarde automatique).
  Future<void> updateQaSpec(
    QaForgeSpec updatedQa, {
    bool recordUndo = true,
  }) async {
    updatedQa.validate();
    final current = _project;
    if (current == null || current.qaSpec == updatedQa) return;
    final next = current.copyWith(qaSpec: updatedQa);
    next.validate();
    await updateProject(next, recordUndo: recordUndo);
  }

  /// Valide et met à jour le volet FinOps / Estimation de coût IT selon la portée active
  /// (`projectCostSpec` en mode « Tout le projet », ou `costSpec` de la FEAT active).
  Future<void> updateCostSpec(
    CostForgeSpec updatedCost, {
    bool recordUndo = true,
    CostWorkspaceScopeMode? scopeModeOverride,
  }) async {
    updatedCost.validate();
    final current = _project;
    if (current == null) return;
    final effectiveMode = CostProjectAggregator.effectiveScopeMode(
      current,
      scopeModeOverride ?? _costScopeMode,
    );
    final isWholeProject = effectiveMode == CostWorkspaceScopeMode.wholeProject;
    final currentCost = isWholeProject
        ? current.projectCostSpec
        : current.costSpec;
    if (currentCost == updatedCost) return;
    final next = isWholeProject
        ? current.copyWith(projectCostSpec: updatedCost)
        : current.copyWith(costSpec: updatedCost);
    next.validate();
    await updateProject(next, recordUndo: recordUndo);
  }

  /// Pré-remplit en 1 clic de manière non destructive les lots WBS, le socle Run et les risques
  /// depuis les artefacts du projet (dédupliqué tout-projet en mode « Tout le projet », ou sur la FEAT active).
  Future<CostSeedResult> seedCostFromProject() async {
    final current = _project;
    if (current == null) {
      return CostSeedResult(spec: CostForgeSpec.empty);
    }
    final effectiveMode = CostProjectAggregator.effectiveScopeMode(
      current,
      _costScopeMode,
    );
    final isWholeProject = effectiveMode == CostWorkspaceScopeMode.wholeProject;
    final seeded = isWholeProject
        ? CostAutoSeeder.seedWholeProject(
            current,
            enterpriseRateCard: _enterpriseRateCard,
          )
        : CostAutoSeeder.seedFromProject(
            current,
            enterpriseRateCard: _enterpriseRateCard,
          );
    final currentCost = isWholeProject
        ? current.projectCostSpec
        : current.costSpec;
    if (seeded.spec != currentCost) {
      await updateCostSpec(seeded.spec, scopeModeOverride: effectiveMode);
    }
    return seeded;
  }

  /// Consolide les chiffrages unitaires déjà saisis sur les features ([SpecFeatureSpec.costSpec])
  /// vers le chiffrage **Tout le projet** ([SpecForgeProject.projectCostSpec]), en dédupliquant
  /// les objets métiers mutualisés, les postes Run partagés et les risques redondants.
  Future<CostConsolidationResult> consolidateFeatureCostsToProject({
    bool switchToWholeProjectScope = true,
  }) async {
    final current = _project;
    if (current == null) {
      return CostConsolidationResult(spec: CostForgeSpec.empty);
    }
    final result = CostProjectAggregator.consolidateFromFeatures(
      current,
      enterpriseRateCard: _enterpriseRateCard,
    );
    if (switchToWholeProjectScope &&
        _costScopeMode != CostWorkspaceScopeMode.wholeProject) {
      _costScopeMode = CostWorkspaceScopeMode.wholeProject;
    }
    if (result.spec != current.projectCostSpec) {
      final next = current.copyWith(projectCostSpec: result.spec);
      next.validate();
      await updateProject(next);
    } else if (switchToWholeProjectScope) {
      notifyListeners();
    }
    return result;
  }

  /// Applique la grille tarifaire d'entreprise ([enterpriseRateCard] ou [overrideCard]) à la portée Coûts active.
  Future<bool> applyEnterpriseRateCardToProject([
    EnterpriseRateCard? overrideCard,
  ]) async {
    final current = _project;
    if (current == null) return false;
    final targetCard = overrideCard ?? _enterpriseRateCard;
    final activeCost = CostProjectAggregator.resolveEffectiveCostSpec(
      current,
      _costScopeMode,
    );
    final nextCost = activeCost.applyEnterpriseRateCard(targetCard);
    if (nextCost == activeCost) return false;
    await updateCostSpec(nextCost);
    return true;
  }

  /// Promeut la grille TJM et les abaques de la portée Coûts active vers la grille tarifaire d'entreprise partagée.
  Future<void> promoteProjectRateCardToEnterprise() async {
    final current = _project;
    if (current == null) return;
    final activeCost = CostProjectAggregator.resolveEffectiveCostSpec(
      current,
      _costScopeMode,
    );
    await updateEnterpriseRateCard(activeCost.toEnterpriseRateCard());
  }

  /// Définit la langue officielle des mots-clés Gherkin (`fr` / `en`) du projet actif (annulable via Undo/Redo).
  Future<void> setGherkinLanguage(GherkinKeywordLanguage language) async {
    final current = _project;
    if (current == null || current.qaSpec.gherkinLanguage == language) return;
    await updateQaSpec(current.qaSpec.copyWith(gherkinLanguage: language));
  }

  /// Génère en 1 clic des fixtures déterministes nominales et aux bornes/invalides pour les objets métiers non couverts.
  Future<int> seedQaFixturesFromSchema() async {
    final current = _project;
    if (current == null) return 0;
    final added = QaAutoSeeder.seedFixturesFromSchema(current);
    if (added.isEmpty) return 0;
    await updateQaSpec(
      current.qaSpec.copyWith(fixtures: [...current.qaSpec.fixtures, ...added]),
    );
    return added.length;
  }

  /// Génère en 1 clic des fonctionnalités Gherkin initiales à partir des parcours UX, capacités fonctionnelles et exigences non couverts.
  Future<int> seedQaFeaturesFromSpecAndUx() async {
    final current = _project;
    if (current == null) return 0;
    final added = QaAutoSeeder.seedFeaturesFromSpecAndUx(current);
    if (added.isEmpty) return 0;
    await updateQaSpec(
      current.qaSpec.copyWith(features: [...current.qaSpec.features, ...added]),
    );
    return added.length;
  }

  /// Génère en 1 clic des suites TDD unitaires initiales à partir des règles de gestion actives non couvertes.
  Future<int> seedQaTddSuitesFromRules() async {
    final current = _project;
    if (current == null) return 0;
    final added = QaAutoSeeder.seedTddSuitesFromRules(current);
    if (added.isEmpty) return 0;
    await updateQaSpec(
      current.qaSpec.copyWith(
        tddSuites: [...current.qaSpec.tddSuites, ...added],
      ),
    );
    return added.length;
  }

  /// Calcule l'inventaire des actifs existants (domaines, services, capacités,
  /// objets métiers Design/features sœurs et Value Objects) pour la recherche d'impact.
  ImpactWorkspaceInventory computeImpactWorkspaceInventory() {
    final current = _project;
    if (current == null) {
      return const ImpactWorkspaceInventory(
        activeDomainsCount: 0,
        activeServicesCount: 0,
        activeCapabilitiesCount: 0,
        designObjectsCount: 0,
        siblingFeatureObjectsCount: 0,
        valueObjectsCount: 0,
      );
    }
    return ImpactAnalysisEngine.computeInventory(
      project: current,
      domainCatalog: _domainCatalog,
    );
  }

  /// Exécute la recherche hybride (déterministe + sémantique FTS5/vecteurs)
  /// d'impact et de similitudes d'architecture sur les domaines, services,
  /// capacités, objets métiers existants et ADR, puis fusionne le résultat dans
  /// le projet actif en préservant les décisions utilisateur.
  Future<ImpactAnalysisScanResult?> runImpactAnalysisScan() async {
    final current = _project;
    if (current == null) return null;
    final service = _searchIndexService;
    final ImpactAnalysisScanResult result;
    if (service != null && service.isReady) {
      result = await ImpactAnalysisEngine.analyzeHybrid(
        project: current,
        domainCatalog: _domainCatalog,
        hybridSearch: service.search,
      );
    } else {
      result = ImpactAnalysisEngine.analyze(
        project: current,
        domainCatalog: _domainCatalog,
      );
    }
    var next = current.copyWith(impactAnalysis: result.spec);
    final stageState = next.stageStateFor(SpecForgeStage.impactAnalysis);
    if (stageState.status == SpecStageStatus.notStarted &&
        result.spec.hasContent) {
      next = next.withStageState(
        stageState.copyWith(status: SpecStageStatus.inProgress),
      );
    }
    await updateProject(next);
    return result;
  }

  /// Importe / synchronise en 1 clic dans l'étape 6 (Objets métiers) les constats
  /// `businessObject` validés (`accepted`) de l'étape 5 (Recherche d'impact).
  Future<ImpactBusinessObjectSyncResult?>
  applyAcceptedImpactObjectsToBusinessObjects() async {
    final current = _project;
    if (current == null) return null;
    final result = ImpactAnalysisEngine.applyAcceptedBusinessObjectsToSpec(
      project: current,
      domainCatalog: _domainCatalog,
    );
    if (result.totalAppliedCount == 0 && result.updatedProject == current) {
      return result;
    }
    var next = result.updatedProject;
    final objStageState = next.stageStateFor(SpecForgeStage.businessObjects);
    if (objStageState.status == SpecStageStatus.notStarted &&
        next.businessObjects.isNotEmpty) {
      next = next.withStageState(
        objStageState.copyWith(status: SpecStageStatus.inProgress),
      );
    }
    await updateProject(next);
    return ImpactBusinessObjectSyncResult(
      updatedProject: next,
      importedObjectIds: result.importedObjectIds,
      mergedObjectIds: result.mergedObjectIds,
      createdStubObjectIds: result.createdStubObjectIds,
      skippedFindingNames: result.skippedFindingNames,
    );
  }

  /// Initialise des documents Event Storming DSL v1.0 (1 par Bounded Context)
  /// depuis le Cahier des charges et retourne le nombre de documents et d'étapes ajoutés.
  Future<({int addedDocumentsCount, int addedStepsCount})>
  seedEventStormingFromSpecifications() async {
    final current = _project;
    if (current == null) {
      return (addedDocumentsCount: 0, addedStepsCount: 0);
    }
    final res = EventStormingOperations.seedFromCahierDesCharges(current);
    if (res.addedDocumentsCount == 0 && res.addedStepsCount == 0) {
      return (addedDocumentsCount: 0, addedStepsCount: 0);
    }
    final next = current.copyWith(eventStorming: res.updated);
    await updateProject(next);
    if (_focusedEventStormFlowId == null && res.updated.documents.isNotEmpty) {
      focusEventStormFlow(res.updated.documents.first.id);
    }
    return (
      addedDocumentsCount: res.addedDocumentsCount,
      addedStepsCount: res.addedStepsCount,
    );
  }

  /// Importe ou met à jour un document Event Storming depuis du YAML `.es.yaml`.
  Future<({String documentId, String boundedContext, bool createdNew})?>
  importEventStormingYaml(String yamlContent, {String? idHint}) async {
    final current = _project;
    if (current == null) return null;
    final res = EventStormingOperations.upsertDocumentFromYaml(
      current.eventStorming,
      yamlContent,
      idHint: idHint,
    );
    final next = current.copyWith(eventStorming: res.updated);
    await updateProject(next);
    focusEventStormFlow(res.document.id);
    return (
      documentId: res.document.id,
      boundedContext: res.document.meta.boundedContext,
      createdNew: res.createdNew,
    );
  }

  /// Synthétise ou enrichit les objets métiers (et cycles de vie) à partir des
  /// agrégats, commandes et événements modélisés dans l'Event Storming.
  Future<({int createdObjectsCount, int enrichedObjectsCount})>
  generateBusinessObjectsFromEventStorming() async {
    final current = _project;
    if (current == null) {
      return (createdObjectsCount: 0, enrichedObjectsCount: 0);
    }
    final res =
        EventStormingOperations.synthesizeBusinessObjectsFromEventStorming(
          current,
        );
    if (res.project == current) {
      return (createdObjectsCount: 0, enrichedObjectsCount: 0);
    }
    await updateProject(res.project);
    return (
      createdObjectsCount: res.createdObjectsCount,
      enrichedObjectsCount: res.enrichedObjectsCount,
    );
  }

  /// Promeut la politique d'une étape Event Storming en règle de gestion `RG-xxx`.
  Future<({BusinessRuleSpec rule, bool createdNew})?>
  promoteEventStormPolicyToBusinessRule({
    required String documentId,
    required int stepNumber,
  }) async {
    final current = _project;
    if (current == null) return null;
    final res = EventStormingOperations.promotePolicyToBusinessRule(
      current,
      documentId: documentId,
      stepNumber: stepNumber,
    );
    await updateProject(res.project);
    return (rule: res.rule, createdNew: res.createdNew);
  }

  /// Initialise des tableaux Jaunes d'Example Mapping pour les objets métiers
  /// non encore couverts et retourne le nombre de tableaux créés.
  Future<int> seedExampleMappingStories() async {
    final current = _project;
    if (current == null) return 0;
    final added = ExampleMappingOperations.seedStoriesFromObjectsAndUseCases(
      current,
    );
    if (added.isEmpty) return 0;
    final next = current.copyWith(
      exampleMappings: [...current.exampleMappings, ...added],
    );
    await updateProject(next);
    if (_focusedExampleStoryId == null) {
      focusExampleStory(added.first.id);
    }
    return added.length;
  }

  /// Promeut une carte bleue d'Example Mapping en règle de gestion `RG-xxx`
  /// (ou synchronise ses exemples avec la règle déjà liée).
  Future<({BusinessRuleSpec rule, bool createdNew})?>
  promoteExampleRuleToBusinessRule({
    required String storyId,
    required String ruleId,
  }) async {
    final current = _project;
    if (current == null) return null;
    final result = ExampleMappingOperations.promoteRuleToBusinessRule(
      current,
      storyId: storyId,
      ruleId: ruleId,
    );
    await updateProject(result.project);
    return (rule: result.rule, createdNew: result.createdNew);
  }

  /// Injecte les valeurs concrètes des cartes vertes d'un tableau d'Example Mapping
  /// dans les `examples` JSON Schema des attributs correspondants de l'objet métier cible.
  Future<int> enrichBusinessObjectFromExampleMapping({
    required String storyId,
    String? exampleId,
  }) async {
    final current = _project;
    if (current == null) return 0;
    final result = ExampleMappingOperations.enrichObjectExamplesFromStory(
      current,
      storyId: storyId,
      exampleId: exampleId,
    );
    if (result.injectedValuesCount == 0) return 0;
    await updateProject(result.project);
    return result.injectedValuesCount;
  }

  /// Applique la sélection utilisateur issue de la popup de comparaison/choix
  /// pour injecter des exemples dans le schéma de l'objet métier cible.
  Future<({int injectedValuesCount, int updatedAttributesCount})>
  applyExampleInjectionSelection({
    required String storyId,
    required Map<String, List<Object?>> selectedByAttributePath,
    ExampleInjectionMode mode = ExampleInjectionMode.append,
  }) async {
    final current = _project;
    if (current == null) {
      return (injectedValuesCount: 0, updatedAttributesCount: 0);
    }
    final result = ExampleMappingOperations.applyExampleInjectionSelection(
      current,
      storyId: storyId,
      selectedByAttributePath: selectedByAttributePath,
      mode: mode,
    );
    if (result.updatedAttributesCount == 0) {
      return (injectedValuesCount: 0, updatedAttributesCount: 0);
    }
    await updateProject(result.project);
    return (
      injectedValuesCount: result.injectedValuesCount,
      updatedAttributesCount: result.updatedAttributesCount,
    );
  }

  /// Crée ou met à jour un objet métier depuis l'atelier UX (annulable en 1 clic via Undo/Redo).
  Future<void> upsertBusinessObjectFromUx(BusinessObjectSpec object) async {
    object.validate();
    final current = _project;
    if (current == null) return;
    final nextObjects = BusinessObjectOperations.upsertObject(
      current.businessObjects,
      object,
    );
    if (listEquals(nextObjects, current.businessObjects)) return;
    final next = current.copyWith(businessObjects: nextObjects);
    next.validate();
    await updateProject(next);
  }

  /// Ajoute ou met à jour un attribut (ou sous-attribut via [parentAttrPath]) sur l'objet
  /// métier [objectId] depuis l'atelier UX (annulable en 1 clic via Undo/Redo).
  Future<void> upsertBusinessAttributeFromUx({
    required String objectId,
    List<String> parentAttrPath = const <String>[],
    required BusinessAttribute attribute,
  }) async {
    attribute.validate();
    final current = _project;
    if (current == null) return;
    final targetObject =
        current.businessObjects.where((o) => o.id == objectId).firstOrNull ??
        current.findBusinessObject(objectId);
    if (targetObject == null) {
      throw StateError('Objet métier introuvable : $objectId');
    }
    final updatedObject = BusinessObjectOperations.upsertAttributeAtPath(
      targetObject,
      parentAttrPath: parentAttrPath,
      attribute: attribute,
    );
    updatedObject.validate();
    if (updatedObject == targetObject) return;
    final nextObjects = BusinessObjectOperations.replaceObject(
      current.businessObjects,
      updatedObject,
    );
    final next = current.copyWith(businessObjects: nextObjects);
    next.validate();
    await updateProject(next);
  }

  /// Crée ou met à jour une règle de gestion [rule] par identifiant depuis l'atelier UX
  /// sans supprimer aucune autre règle existante (annulable en 1 clic via Undo/Redo).
  Future<void> upsertBusinessRuleFromUx(BusinessRuleSpec rule) async {
    rule.validate();
    final current = _project;
    if (current == null) return;
    final nextRules = List<BusinessRuleSpec>.from(current.businessRules);
    final idx = nextRules.indexWhere((r) => r.id == rule.id);
    if (idx >= 0) {
      if (nextRules[idx] == rule) return;
      nextRules[idx] = rule;
    } else {
      nextRules.add(rule);
    }
    final next = current.copyWith(businessRules: nextRules);
    next.validate();
    await updateProject(next);
  }

  /// Annule la dernière modification structurelle.
  Future<void> undo() async {
    _requireEditablePage();
    final current = _project;
    if (current == null || _undoStack.isEmpty) return;
    final previous = _undoStack.removeLast();
    _redoStack.add(current);
    _project = previous;
    _lexiconAiTurnChanges = LexiconAiTurnChanges.empty;
    notifyListeners();
    await _persistProject(previous);
  }

  /// Rétablit une modification annulée.
  Future<void> redo() async {
    _requireEditablePage();
    final current = _project;
    if (current == null || _redoStack.isEmpty) return;
    final next = _redoStack.removeLast();
    _undoStack.add(current);
    _project = next;
    _lexiconAiTurnChanges = LexiconAiTurnChanges.empty;
    notifyListeners();
    await _persistProject(next);
  }

  /// Exécute immédiatement l'analyse de cohérence locale déterministe.
  List<SpecCoherenceIssue> runLocalCoherenceAudit() {
    final current = _project;
    if (current == null) return const <SpecCoherenceIssue>[];
    return SpecCoherenceAnalyzer.analyze(
      current,
      companyGlossary: _companyGlossary,
      glossaryGovernance: _glossaryGovernance,
      modelPreferences: _modelPreferences,
    );
  }

  /// Exécute immédiatement l'analyse déterministe de cohérence Métier↔UX sur le projet actif.
  List<UxCoherenceIssue> runLocalUxCoherenceAudit() {
    final current = _project;
    if (current == null) return const <UxCoherenceIssue>[];
    return UxCoherenceAnalyzer.analyze(
      current,
      companyGlossary: _companyGlossary,
    );
  }

  /// Exécute immédiatement l'analyse déterministe de couverture 360° et cohérence Métier+UX↔QA sur le projet actif.
  List<QaCoherenceIssue> runLocalQaCoherenceAudit() {
    final current = _project;
    if (current == null) return const <QaCoherenceIssue>[];
    return QaCoherenceAnalyzer.analyze(
      current,
      companyGlossary: _companyGlossary,
    );
  }

  /// Met à jour les préférences et règles techniques globales puis persiste sur disque.
  Future<void> updateModelPreferences(
    BusinessObjectModelPreferences updated, {
    bool recordUndo = true,
  }) async {
    _requireEditablePage();
    updated.validate();
    if (updated == _modelPreferences) return;
    _modelDictionaryStore.ensureWritable();
    if (recordUndo) {
      _modelPrefsUndoStack.add(_modelPreferences);
      if (_modelPrefsUndoStack.length > 40) {
        _modelPrefsUndoStack.removeAt(0);
      }
      _modelPrefsRedoStack.clear();
    }
    _modelPreferences = updated;
    notifyListeners();
    await _persistModelPreferences(updated);
  }

  /// Ajoute ou met à jour une règle technique dans le dictionnaire global.
  Future<void> upsertTechnicalRule(TechnicalModelingRule rule) {
    rule.validate();
    final rules = List<TechnicalModelingRule>.from(
      _modelPreferences.technicalRules,
    );
    final idx = rules.indexWhere((r) => r.id == rule.id);
    if (idx >= 0) {
      rules[idx] = rule;
    } else {
      rules.add(rule);
    }
    return updateModelPreferences(
      _modelPreferences.copyWith(technicalRules: rules),
    );
  }

  /// Supprime une règle technique du dictionnaire global par [ruleId].
  Future<void> deleteTechnicalRule(String ruleId) {
    final next = _modelPreferences.technicalRules
        .where((r) => r.id != ruleId)
        .toList();
    return updateModelPreferences(
      _modelPreferences.copyWith(technicalRules: next),
    );
  }

  /// Réinitialise le dictionnaire technique et les préférences globales par défaut.
  Future<void> resetModelPreferencesToDefaults() =>
      updateModelPreferences(BusinessObjectModelPreferences.defaults);

  /// Annule la dernière modification du dictionnaire technique global.
  Future<void> undoModelPreferences() async {
    _requireEditablePage();
    if (_modelPrefsUndoStack.isEmpty) return;
    final previous = _modelPrefsUndoStack.removeLast();
    _modelPrefsRedoStack.add(_modelPreferences);
    _modelPreferences = previous;
    notifyListeners();
    await _persistModelPreferences(previous);
  }

  /// Rétablit la dernière modification annulée du dictionnaire technique global.
  Future<void> redoModelPreferences() async {
    _requireEditablePage();
    if (_modelPrefsRedoStack.isEmpty) return;
    final next = _modelPrefsRedoStack.removeLast();
    _modelPrefsUndoStack.add(_modelPreferences);
    _modelPreferences = next;
    notifyListeners();
    await _persistModelPreferences(next);
  }

  /// Convertit rétroactivement les identifiants/énums du projet actif selon les règles globales.
  Future<bool> applyModelCaseToActiveProject({
    bool applyAttributeCase = true,
    bool applyEnumCase = true,
  }) async {
    final current = _project;
    if (current == null || current.businessObjects.isEmpty) return false;
    final attrCase = applyAttributeCase
        ? _modelPreferences.attributeCase
        : null;
    final enumCase = applyEnumCase ? _modelPreferences.enumCase : null;
    if (attrCase == null && enumCase == null) return false;

    List<BusinessAttribute> convertAttrs(List<BusinessAttribute> list) {
      final used = <String>{};
      return [
        for (final attr in list)
          () {
            final base = attrCase != null
                ? attrCase.formatIdentifier(attr.name)
                : attr.name;
            var candidate = base;
            var suffix = 2;
            while (!used.add(candidate)) {
              candidate = '${base}_$suffix';
              suffix++;
            }
            final nextEnumValues =
                enumCase != null && attr.enumValues.isNotEmpty
                ? [for (final v in attr.enumValues) enumCase.formatValue(v)]
                : attr.enumValues;
            return attr.copyWith(
              name: candidate,
              enumValues: nextEnumValues,
              children: attr.children.isEmpty
                  ? const []
                  : convertAttrs(attr.children),
            );
          }(),
      ];
    }

    final updatedObjects = [
      for (final obj in current.businessObjects)
        obj.copyWith(
          attributes: convertAttrs(obj.attributes),
          relations: attrCase == null
              ? obj.relations
              : [
                  for (final rel in obj.relations)
                    rel.copyWith(name: attrCase.formatIdentifier(rel.name)),
                ],
          lifecycleStates: enumCase == null
              ? obj.lifecycleStates
              : [
                  for (final st in obj.lifecycleStates)
                    st.copyWith(name: enumCase.formatValue(st.name)),
                ],
          lifecycleTransitions: enumCase == null
              ? obj.lifecycleTransitions
              : [
                  for (final tr in obj.lifecycleTransitions)
                    tr.copyWith(
                      fromState: enumCase.formatValue(tr.fromState),
                      toState: enumCase.formatValue(tr.toState),
                    ),
                ],
        ),
    ];

    if (listEquals(updatedObjects, current.businessObjects)) return false;
    await updateProject(current.copyWith(businessObjects: updatedObjects));
    return true;
  }

  Future<void> _persistModelPreferences(
    BusinessObjectModelPreferences prefs,
  ) async {
    final gen = ++_saveGeneration;
    _isSaving = true;
    notifyListeners();
    try {
      await _trackSave(
        'model_dictionary',
        'Conventions techniques',
        () => _modelDictionaryStore.save(prefs),
        retry: () => _persistModelPreferences(_modelPreferences),
      );
    } finally {
      if (gen == _saveGeneration) {
        _isSaving = false;
        notifyListeners();
      }
    }
  }

  /// Met à jour la grille tarifaire TJM d'entreprise et la persiste sur disque.
  Future<void> updateEnterpriseRateCard(
    EnterpriseRateCard updated, {
    bool recordUndo = true,
  }) async {
    _requireEditablePage();
    updated.validate();
    if (updated == _enterpriseRateCard) return;
    _enterpriseRateCardStore.ensureWritable();
    if (recordUndo) {
      _rateCardUndoStack.add(_enterpriseRateCard);
      if (_rateCardUndoStack.length > 40) {
        _rateCardUndoStack.removeAt(0);
      }
      _rateCardRedoStack.clear();
    }
    _enterpriseRateCard = updated;
    notifyListeners();
    await _persistEnterpriseRateCard(updated);
  }

  /// Réinitialise la grille tarifaire TJM d'entreprise aux valeurs par défaut.
  Future<void> resetEnterpriseRateCardToDefaults() =>
      updateEnterpriseRateCard(EnterpriseRateCard.defaults);

  /// Annule la dernière modification de la grille tarifaire d'entreprise.
  Future<void> undoEnterpriseRateCard() async {
    _requireEditablePage();
    if (_rateCardUndoStack.isEmpty) return;
    final previous = _rateCardUndoStack.removeLast();
    _rateCardRedoStack.add(_enterpriseRateCard);
    _enterpriseRateCard = previous;
    notifyListeners();
    await _persistEnterpriseRateCard(previous);
  }

  /// Rétablit la dernière modification annulée de la grille tarifaire d'entreprise.
  Future<void> redoEnterpriseRateCard() async {
    _requireEditablePage();
    if (_rateCardRedoStack.isEmpty) return;
    final next = _rateCardRedoStack.removeLast();
    _rateCardUndoStack.add(_enterpriseRateCard);
    _enterpriseRateCard = next;
    notifyListeners();
    await _persistEnterpriseRateCard(next);
  }

  Future<void> _persistEnterpriseRateCard(EnterpriseRateCard card) async {
    final gen = ++_saveGeneration;
    _isSaving = true;
    notifyListeners();
    try {
      await _trackSave(
        'rate_card',
        'Grille tarifaire',
        () => _enterpriseRateCardStore.save(card),
        retry: () => _persistEnterpriseRateCard(_enterpriseRateCard),
      );
    } finally {
      if (gen == _saveGeneration) {
        _isSaving = false;
        notifyListeners();
      }
    }
  }
}
