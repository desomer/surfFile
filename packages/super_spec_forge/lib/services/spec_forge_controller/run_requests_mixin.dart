part of '../spec_forge_controller.dart';

Future<bool> _defaultSystemOpen(
  String target, {
  required bool isLocalFile,
}) async {
  try {
    if (Platform.isWindows) {
      final result = await Process.run('cmd', <String>[
        '/c',
        'start',
        '',
        target,
      ], runInShell: false);
      return result.exitCode == 0;
    }
    if (Platform.isMacOS) {
      final result = await Process.run('open', <String>[target]);
      return result.exitCode == 0;
    }
    if (Platform.isLinux) {
      final result = await Process.run('xdg-open', <String>[target]);
      return result.exitCode == 0;
    }
  } catch (_) {}
  return false;
}

/// Gestion des demandes Run & Build, multi-backlogs, sous-tâches, relations, pièces jointes, promotions et seeders.
mixin _SpecForgeRunRequestsMixin
    on
        _SpecForgeControllerBase,
        _SpecForgeProjectMixin,
        _SpecForgeArchitectureAdrMixin,
        _SpecForgeRunTasksMixin {
  /// Valide, persiste et publie le catalogue Backlog de build [updated]
  /// (backlog Build actif).
  Future<void> updateBuildBacklogCatalog(RunCatalog updated) async {
    _requireEditablePage();
    updated.validate();
    if (_buildBacklogCatalog == updated) return;
    _buildBacklogStore.ensureWritable();
    final active = activeBacklogFor(RequestsBacklogScope.build);
    _buildBacklogCatalogsById[active.id] = updated;
    await _buildBacklogStore.saveCatalogForBacklog(active, updated);
    _syncActiveBacklogCache(RequestsBacklogScope.build);
    notifyListeners();
  }

  Future<void> _updateRequestsCatalogFor(
    RequestsBacklogScope scope,
    RunCatalog updated,
  ) => switch (scope) {
    RequestsBacklogScope.run => updateRunCatalog(updated),
    RequestsBacklogScope.build => updateBuildBacklogCatalog(updated),
  };

  // ===========================================================================
  // Gestion des Demandes (`RunRequest`) Run / Build & Chat IA Demandes
  // ===========================================================================

  /// Ajoute ou met à jour une demande [request] dans le backlog [scope]
  /// (`run` par défaut ou `build`), en journalisant automatiquement les
  /// créations, changements de statut et requalifications (`type`, `impact`,
  /// `complexity`, `risk`).
  Future<RunRequest> upsertRunRequest(
    RunRequest request, {
    String? author,
    RequestsBacklogScope scope = RequestsBacklogScope.run,
  }) async {
    final effectiveAuthor = (author == null || author.trim().isEmpty)
        ? scope.defaultAuthor
        : author.trim();
    final catalog = requestsCatalogFor(scope);
    final now = DateTime.now().toUtc();
    final existing = catalog.requestById(request.id);
    final effectiveCode = request.code.trim().isNotEmpty
        ? request.code.trim()
        : (existing?.code.trim().isNotEmpty == true
              ? existing!.code
              : catalog.nextRequestCode());

    final nextActivities = List<RunRequestActivityEntry>.from(
      request.activities.isNotEmpty
          ? request.activities
          : (existing?.activities ?? const <RunRequestActivityEntry>[]),
    );
    DateTime nextStatusChangedAt;
    DateTime? nextResolvedAt = request.resolvedAt;

    if (existing == null) {
      nextStatusChangedAt = request.statusChangedAt;
      if (request.status == RunRequestStatus.resolved &&
          nextResolvedAt == null) {
        nextResolvedAt = now;
      }
      if (nextActivities.isEmpty) {
        nextActivities.add(
          RunRequestActivityEntry(
            id: 'act_${shortid.generate()}',
            kind: RunRequestActivityKind.created,
            author: effectiveAuthor,
            message:
                'Demande créée (${request.type.label} · Impact B:${request.impact.business.yamlLabel}/T:${request.impact.technical.yamlLabel} · C:${request.complexity.label} · R:${request.risk.label}).',
            timestamp: now,
          ),
        );
      }
    } else {
      final statusChanged = existing.status != request.status;
      nextStatusChangedAt = statusChanged ? now : existing.statusChangedAt;
      if (statusChanged) {
        nextActivities.add(
          RunRequestActivityEntry(
            id: 'act_${shortid.generate()}',
            kind: RunRequestActivityKind.statusChange,
            author: effectiveAuthor,
            message:
                'Statut : « ${existing.status.label} » → « ${request.status.label} ».',
            timestamp: now,
          ),
        );
        if (request.status == RunRequestStatus.resolved) {
          nextResolvedAt = now;
        } else if (request.status.isOpen) {
          nextResolvedAt = null;
        }
      }
      final qualDiffs = <String>[];
      if (existing.type != request.type) {
        qualDiffs.add('Type ${existing.type.label} → ${request.type.label}');
      }
      if (existing.impact.business != request.impact.business) {
        qualDiffs.add(
          'Impact Business ${existing.impact.business.yamlLabel} → ${request.impact.business.yamlLabel}',
        );
      }
      if (existing.impact.technical != request.impact.technical) {
        qualDiffs.add(
          'Impact Technique ${existing.impact.technical.yamlLabel} → ${request.impact.technical.yamlLabel}',
        );
      }
      if (existing.complexity != request.complexity) {
        qualDiffs.add(
          'Complexité ${existing.complexity.label} → ${request.complexity.label}',
        );
      }
      if (existing.risk != request.risk) {
        qualDiffs.add('Risque ${existing.risk.label} → ${request.risk.label}');
      }
      if (qualDiffs.isNotEmpty) {
        nextActivities.add(
          RunRequestActivityEntry(
            id: 'act_${shortid.generate()}',
            kind: RunRequestActivityKind.qualificationChange,
            author: effectiveAuthor,
            message: qualDiffs.join(' · '),
            timestamp: now,
          ),
        );
      }
    }

    final normalized = request.copyWith(
      code: effectiveCode,
      activities: nextActivities,
      statusChangedAt: nextStatusChangedAt,
      resolvedAt: nextResolvedAt,
      clearResolvedAt: nextResolvedAt == null,
      createdAt: existing?.createdAt ?? request.createdAt,
      updatedAt: now,
    );
    normalized.validate();
    await _updateRequestsCatalogFor(scope, catalog.upsertRequest(normalized));
    return normalized;
  }

  /// Crée de manière atomique un lot de User Stories ([requests]) dans le backlog
  /// actif pour [scope] en attribuant des codes uniques si manquants et en
  /// journalisant leur création.
  Future<List<RunRequest>> createUserStoriesBatch(
    List<RunRequest> requests, {
    RequestsBacklogScope scope = RequestsBacklogScope.build,
    String? author,
  }) async {
    if (requests.isEmpty) return const <RunRequest>[];
    final effectiveAuthor = (author == null || author.trim().isEmpty)
        ? 'Wizard User Stories'
        : author.trim();
    final now = DateTime.now().toUtc();
    var workingCatalog = requestsCatalogFor(scope);
    final saved = <RunRequest>[];

    for (final req in requests) {
      final existing = workingCatalog.requestById(req.id);
      final code = req.code.trim().isNotEmpty
          ? req.code.trim()
          : (existing?.code.trim().isNotEmpty == true
                ? existing!.code
                : workingCatalog.nextRequestCode());
      final activities = List<RunRequestActivityEntry>.from(req.activities);
      if (activities.isEmpty) {
        activities.add(
          RunRequestActivityEntry(
            id: 'act_${shortid.generate()}',
            kind: RunRequestActivityKind.created,
            author: effectiveAuthor,
            message:
                'User Story générée depuis la Feature Spec (${req.links.tracedArtifactsCount} artefact(s) Spec/UX/BDD lié(s)).',
            timestamp: now,
          ),
        );
      }
      final normalized = req.copyWith(
        code: code,
        activities: activities,
        createdAt: existing?.createdAt ?? req.createdAt,
        updatedAt: now,
      );
      normalized.validate();
      workingCatalog = workingCatalog.upsertRequest(normalized);
      saved.add(normalized);
    }

    await _updateRequestsCatalogFor(scope, workingCatalog);
    return saved;
  }

  /// Supprime la demande identifiée par [requestId] dans le backlog [scope].
  Future<void> deleteRunRequest(
    String requestId, {
    RequestsBacklogScope scope = RequestsBacklogScope.run,
  }) async {
    final catalog = requestsCatalogFor(scope);
    if (catalog.requestById(requestId) == null) return;
    await _updateRequestsCatalogFor(scope, catalog.deleteRequest(requestId));
  }

  /// Met à jour rapidement le statut de cycle de vie de la demande [requestId]
  /// (avec mise à jour de `statusChangedAt`, `resolvedAt` et journalisation).
  Future<RunRequest?> updateRunRequestStatus(
    String requestId,
    RunRequestStatus status, {
    String? triageNotes,
    String? author,
    RequestsBacklogScope scope = RequestsBacklogScope.run,
  }) async {
    final existing = requestsCatalogFor(scope).requestById(requestId);
    if (existing == null) return null;
    if (existing.status == status && triageNotes == null) return existing;
    return upsertRunRequest(
      existing.copyWith(
        status: status,
        triageNotes: triageNotes ?? existing.triageNotes,
      ),
      author: author,
      scope: scope,
    );
  }

  /// Ajoute un commentaire de triage horodaté au fil d'activité de [requestId].
  Future<RunRequest?> addRunRequestComment(
    String requestId,
    String comment, {
    String? author,
    RequestsBacklogScope scope = RequestsBacklogScope.run,
  }) async {
    final trimmed = comment.trim();
    if (trimmed.isEmpty) return null;
    final catalog = requestsCatalogFor(scope);
    final existing = catalog.requestById(requestId);
    if (existing == null) return null;
    final now = DateTime.now().toUtc();
    final effectiveAuthor = (author == null || author.trim().isEmpty)
        ? scope.defaultAuthor
        : author.trim();
    final updated = existing.copyWith(
      activities: <RunRequestActivityEntry>[
        ...existing.activities,
        RunRequestActivityEntry(
          id: 'act_${shortid.generate()}',
          kind: RunRequestActivityKind.comment,
          author: effectiveAuthor,
          message: trimmed,
          timestamp: now,
        ),
      ],
      updatedAt: now,
    );
    await _updateRequestsCatalogFor(scope, catalog.upsertRequest(updated));
    return updated;
  }

  /// Ajoute une sous-tâche / item de checklist à la demande [requestId].
  Future<RunRequest?> addRunRequestSubtask(
    String requestId,
    String title, {
    String owner = '',
    SpecForgeTaskTarget? wizardTarget,
    RequestsBacklogScope scope = RequestsBacklogScope.run,
  }) async {
    final trimmed = title.trim();
    if (trimmed.isEmpty) return null;
    final catalog = requestsCatalogFor(scope);
    final existing = catalog.requestById(requestId);
    if (existing == null) return null;
    final now = DateTime.now().toUtc();
    final subtask = RunRequestSubtask(
      id: 'sub_${shortid.generate()}',
      title: trimmed,
      owner: owner.trim(),
      wizardTarget: wizardTarget,
    );
    final updated = existing.copyWith(
      subtasks: <RunRequestSubtask>[...existing.subtasks, subtask],
      activities: <RunRequestActivityEntry>[
        ...existing.activities,
        RunRequestActivityEntry(
          id: 'act_${shortid.generate()}',
          kind: RunRequestActivityKind.subtaskChange,
          message: 'Sous-tâche ajoutée : « $trimmed ».',
          timestamp: now,
        ),
      ],
      updatedAt: now,
    );
    await _updateRequestsCatalogFor(scope, catalog.upsertRequest(updated));
    return updated;
  }

  /// Met à jour l'atelier SpecForge explicitement lié à la sous-tâche [subtaskId].
  Future<RunRequest?> updateRunRequestSubtaskTarget(
    String requestId,
    String subtaskId,
    SpecForgeTaskTarget? wizardTarget, {
    RequestsBacklogScope scope = RequestsBacklogScope.run,
  }) async {
    final catalog = requestsCatalogFor(scope);
    final existing = catalog.requestById(requestId);
    if (existing == null) return null;
    final idx = existing.subtasks.indexWhere((s) => s.id == subtaskId);
    if (idx < 0) return existing;
    final target = existing.subtasks[idx];
    if (target.wizardTarget == wizardTarget) return existing;
    final nextSubtasks = List<RunRequestSubtask>.from(existing.subtasks)
      ..[idx] = wizardTarget == null
          ? target.copyWith(clearWizardTarget: true)
          : target.copyWith(wizardTarget: wizardTarget);
    final updated = existing.copyWith(
      subtasks: nextSubtasks,
      updatedAt: DateTime.now().toUtc(),
    );
    await _updateRequestsCatalogFor(scope, catalog.upsertRequest(updated));
    return updated;
  }

  /// Inverse l'état `done` d'une sous-tâche de [requestId].
  Future<RunRequest?> toggleRunRequestSubtask(
    String requestId,
    String subtaskId, {
    RequestsBacklogScope scope = RequestsBacklogScope.run,
  }) async {
    final catalog = requestsCatalogFor(scope);
    final existing = catalog.requestById(requestId);
    if (existing == null) return null;
    final idx = existing.subtasks.indexWhere((s) => s.id == subtaskId);
    if (idx < 0) return existing;
    final target = existing.subtasks[idx];
    final nextDone = !target.done;
    final nextSubtasks = List<RunRequestSubtask>.from(existing.subtasks)
      ..[idx] = target.copyWith(done: nextDone);
    final now = DateTime.now().toUtc();
    final updated = existing.copyWith(
      subtasks: nextSubtasks,
      activities: <RunRequestActivityEntry>[
        ...existing.activities,
        RunRequestActivityEntry(
          id: 'act_${shortid.generate()}',
          kind: RunRequestActivityKind.subtaskChange,
          message: nextDone
              ? 'Sous-tâche terminée : « ${target.title} ».'
              : 'Sous-tâche rouverte : « ${target.title} ».',
          timestamp: now,
        ),
      ],
      updatedAt: now,
    );
    await _updateRequestsCatalogFor(scope, catalog.upsertRequest(updated));
    return updated;
  }

  /// Supprime une sous-tâche de [requestId].
  Future<RunRequest?> deleteRunRequestSubtask(
    String requestId,
    String subtaskId, {
    RequestsBacklogScope scope = RequestsBacklogScope.run,
  }) async {
    final catalog = requestsCatalogFor(scope);
    final existing = catalog.requestById(requestId);
    if (existing == null) return null;
    final removed = existing.subtasks
        .where((s) => s.id == subtaskId)
        .firstOrNull;
    if (removed == null) return existing;
    final now = DateTime.now().toUtc();
    final updated = existing.copyWith(
      subtasks: existing.subtasks.where((s) => s.id != subtaskId).toList(),
      activities: <RunRequestActivityEntry>[
        ...existing.activities,
        RunRequestActivityEntry(
          id: 'act_${shortid.generate()}',
          kind: RunRequestActivityKind.subtaskChange,
          message: 'Sous-tâche supprimée : « ${removed.title} ».',
          timestamp: now,
        ),
      ],
      updatedAt: now,
    );
    await _updateRequestsCatalogFor(scope, catalog.upsertRequest(updated));
    return updated;
  }

  /// Crée un lien typé ([kind]) entre [sourceRequestId] et [targetRequestId].
  Future<RunRequest?> addRunRequestRelation(
    String sourceRequestId,
    String targetRequestId,
    RunRequestLinkKind kind, {
    RequestsBacklogScope scope = RequestsBacklogScope.run,
  }) async {
    if (sourceRequestId == targetRequestId) return null;
    final catalog = requestsCatalogFor(scope);
    final source = catalog.requestById(sourceRequestId);
    final target = catalog.requestById(targetRequestId);
    if (source == null || target == null) return null;
    final relation = RunRequestRelation(
      targetRequestId: targetRequestId,
      kind: kind,
    );
    if (source.links.relations.contains(relation)) return source;
    final now = DateTime.now().toUtc();
    final updated = source.copyWith(
      links: source.links.copyWith(
        relations: <RunRequestRelation>[...source.links.relations, relation],
      ),
      activities: <RunRequestActivityEntry>[
        ...source.activities,
        RunRequestActivityEntry(
          id: 'act_${shortid.generate()}',
          kind: RunRequestActivityKind.linkChange,
          message: 'Lien ajouté : ${kind.label} ${target.displayLabel}.',
          timestamp: now,
        ),
      ],
      updatedAt: now,
    );
    await _updateRequestsCatalogFor(scope, catalog.upsertRequest(updated));
    return updated;
  }

  /// Supprime un lien typé entre [sourceRequestId] et [targetRequestId] (dans un sens ou l'autre).
  Future<void> removeRunRequestRelation(
    String sourceRequestId,
    String targetRequestId,
    RunRequestLinkKind kind, {
    RequestsBacklogScope scope = RequestsBacklogScope.run,
  }) async {
    final now = DateTime.now().toUtc();
    var catalog = requestsCatalogFor(scope);
    final source = catalog.requestById(sourceRequestId);
    final target = catalog.requestById(targetRequestId);
    if (source != null) {
      final filtered = source.links.relations
          .where(
            (r) => !(r.targetRequestId == targetRequestId && r.kind == kind),
          )
          .toList();
      if (filtered.length != source.links.relations.length) {
        catalog = catalog.upsertRequest(
          source.copyWith(
            links: source.links.copyWith(relations: filtered),
            updatedAt: now,
          ),
        );
      }
    }
    if (target != null) {
      final inverse = kind.inverse;
      final filtered = target.links.relations
          .where(
            (r) => !(r.targetRequestId == sourceRequestId && r.kind == inverse),
          )
          .toList();
      if (filtered.length != target.links.relations.length) {
        catalog = catalog.upsertRequest(
          target.copyWith(
            links: target.links.copyWith(relations: filtered),
            updatedAt: now,
          ),
        );
      }
    }
    await _updateRequestsCatalogFor(scope, catalog);
  }

  /// Met à jour les limites WIP par colonne Kanban dans le catalogue [scope].
  Future<void> updateRunKanbanWipLimits(
    Map<RunRequestStatus, int> limits, {
    RequestsBacklogScope scope = RequestsBacklogScope.run,
  }) => _updateRequestsCatalogFor(
    scope,
    requestsCatalogFor(scope).withKanbanWipLimits(limits),
  );

  /// Ajoute ou met à jour une vue de filtres sauvegardée dans le catalogue [scope].
  Future<void> upsertRunRequestSavedView(
    RunRequestSavedView view, {
    RequestsBacklogScope scope = RequestsBacklogScope.run,
  }) => _updateRequestsCatalogFor(
    scope,
    requestsCatalogFor(scope).upsertSavedView(view),
  );

  /// Supprime la vue sauvegardée [viewId] du catalogue [scope].
  Future<void> deleteRunRequestSavedView(
    String viewId, {
    RequestsBacklogScope scope = RequestsBacklogScope.run,
  }) => _updateRequestsCatalogFor(
    scope,
    requestsCatalogFor(scope).deleteSavedView(viewId),
  );

  /// Met à jour l'état UI de l'atelier Demandes pour [scope]
  /// (onglets, filtres, sélection, Kanban, Matrice).
  ///
  /// Lorsque [fromAiTool] vaut `true`, incrémente la révision UI du [scope]
  /// pour que `RunRequestsView` synchronise immédiatement ses champs et onglets.
  void updateRunRequestsUiState(
    RunRequestsUiState next, {
    bool fromAiTool = false,
    bool notify = true,
    RequestsBacklogScope scope = RequestsBacklogScope.run,
  }) {
    final activeId = activeBacklogFor(scope).id;
    final current = requestsUiStateFor(scope);
    final changed = current != next;
    _uiStateMapFor(scope)[activeId] = next;
    if (fromAiTool) {
      _uiRevisionMapFor(scope)[activeId] =
          (_uiRevisionMapFor(scope)[activeId] ?? 0) + 1;
    }
    _syncActiveBacklogCache(scope);
    if (notify && (changed || fromAiTool)) {
      notifyListeners();
    }
  }

  void _setLastAiAffectedRequestId(
    RequestsBacklogScope scope,
    String? requestId,
  ) {
    final activeId = activeBacklogFor(scope).id;
    _lastAiAffectedMapFor(scope)[activeId] = requestId;
    _syncActiveBacklogCache(scope);
  }

  // ---------------------------------------------------------------------------
  // Cycle de vie multi-backlogs (Run & Build) & déplacement de tickets
  // ---------------------------------------------------------------------------

  /// Sélectionne le backlog [backlogId] dans l'espace [scope] et persiste le
  /// choix dans le registre.
  Future<void> selectBacklog(
    String backlogId, {
    required RequestsBacklogScope scope,
  }) async {
    final registry = backlogRegistryFor(scope);
    final target = registry.byId(backlogId);
    if (target == null || registry.activeBacklogId == target.id) return;
    final nextRegistry = registry.withActive(target.id);
    _setRegistryFor(scope, nextRegistry);
    _syncActiveBacklogCache(scope);
    await _storeFor(scope).saveBacklogRegistry(nextRegistry);
    notifyListeners();
  }

  /// Crée un nouveau backlog dans l'espace [scope] avec son propre dossier de
  /// persistance (`<folder>/backlogs/<slug>/`).
  Future<RequestsBacklogDescriptor> createBacklog({
    required String name,
    String description = '',
    required RequestsBacklogScope scope,
    bool select = true,
  }) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      throw const FormatException('Le nom du backlog est requis.');
    }
    final registry = backlogRegistryFor(scope);
    final existingSlugs = <String>{
      for (final b in registry.backlogs)
        if (b.folderSlug != null && b.folderSlug!.isNotEmpty) b.folderSlug!,
    };
    final now = DateTime.now().toUtc();
    final descriptor = RequestsBacklogDescriptor(
      id: 'bkl_${shortid.generate()}',
      name: trimmedName,
      description: description.trim(),
      status: RequestsBacklogStatus.active,
      folderSlug: RunCatalogStore.allocateFolderSlug(
        trimmedName,
        existingSlugs,
      ),
      createdAt: now,
      updatedAt: now,
    );
    descriptor.validate();

    final nextRegistry = registry.upsert(
      descriptor,
      nextActiveId: select ? descriptor.id : registry.activeBacklogId,
    );
    _catalogMapFor(scope)[descriptor.id] = RunCatalog.empty;
    _chatMapFor(scope)[descriptor.id] = const <SpecChatMessage>[];
    _uiStateMapFor(scope)[descriptor.id] = RunRequestsUiState.initial;
    _setRegistryFor(scope, nextRegistry);
    _syncActiveBacklogCache(scope);

    final store = _storeFor(scope);
    await store.saveBacklogRegistry(nextRegistry);
    await store.saveCatalogForBacklog(descriptor, RunCatalog(updatedAt: now));
    notifyListeners();
    return descriptor;
  }

  /// Met à jour le nom et la description du backlog [backlogId] de [scope].
  Future<RequestsBacklogDescriptor?> updateBacklogMetadata({
    required String backlogId,
    required String name,
    String? description,
    required RequestsBacklogScope scope,
  }) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      throw const FormatException('Le nom du backlog est requis.');
    }
    final registry = backlogRegistryFor(scope);
    final existing = registry.byId(backlogId);
    if (existing == null) return null;
    final updated = existing.copyWith(
      name: trimmedName,
      description: description != null
          ? description.trim()
          : existing.description,
      updatedAt: DateTime.now().toUtc(),
    );
    updated.validate();
    final nextRegistry = registry.upsert(updated);
    _setRegistryFor(scope, nextRegistry);
    await _storeFor(scope).saveBacklogRegistry(nextRegistry);
    notifyListeners();
    return updated;
  }

  /// Archive le backlog [backlogId] de [scope] (refusé s'il est le dernier actif).
  Future<RequestsBacklogDescriptor?> archiveBacklog(
    String backlogId, {
    required RequestsBacklogScope scope,
  }) async {
    final registry = backlogRegistryFor(scope);
    if (!registry.canArchive(backlogId)) return null;
    final existing = registry.byId(backlogId)!;
    final now = DateTime.now().toUtc();
    final archived = existing.copyWith(
      status: RequestsBacklogStatus.archived,
      archivedAt: now,
      updatedAt: now,
    );
    final nextActiveId = registry.activeBacklogId == backlogId
        ? registry.activeBacklogs.firstWhere((b) => b.id != backlogId).id
        : registry.activeBacklogId;
    final nextRegistry = registry.upsert(archived, nextActiveId: nextActiveId);
    _setRegistryFor(scope, nextRegistry);
    _syncActiveBacklogCache(scope);
    await _storeFor(scope).saveBacklogRegistry(nextRegistry);
    notifyListeners();
    return archived;
  }

  /// Restaure (désarchive) le backlog [backlogId] de [scope].
  Future<RequestsBacklogDescriptor?> restoreBacklog(
    String backlogId, {
    required RequestsBacklogScope scope,
    bool select = false,
  }) async {
    final registry = backlogRegistryFor(scope);
    final existing = registry.byId(backlogId);
    if (existing == null || existing.isActive) return existing;
    final now = DateTime.now().toUtc();
    final restored = existing.copyWith(
      status: RequestsBacklogStatus.active,
      clearArchivedAt: true,
      updatedAt: now,
    );
    final nextRegistry = registry.upsert(
      restored,
      nextActiveId: select ? restored.id : registry.activeBacklogId,
    );
    _setRegistryFor(scope, nextRegistry);
    _syncActiveBacklogCache(scope);
    await _storeFor(scope).saveBacklogRegistry(nextRegistry);
    notifyListeners();
    return restored;
  }

  /// Supprime définitivement le backlog [backlogId] et ses fichiers disque dans
  /// [scope] (refusé s'il est le dernier backlog actif).
  Future<bool> deleteBacklog(
    String backlogId, {
    required RequestsBacklogScope scope,
  }) async {
    final registry = backlogRegistryFor(scope);
    if (!registry.canDelete(backlogId)) return false;
    final target = registry.byId(backlogId)!;
    final nextRegistry = registry.remove(backlogId);

    _catalogMapFor(scope).remove(backlogId);
    _chatMapFor(scope).remove(backlogId);
    _uiStateMapFor(scope).remove(backlogId);
    _uiRevisionMapFor(scope).remove(backlogId);
    _lastAiAffectedMapFor(scope).remove(backlogId);
    _setRegistryFor(scope, nextRegistry);
    _syncActiveBacklogCache(scope);

    final store = _storeFor(scope);
    // Le registre d'abord : un dossier non supprimé reste alors sans effet.
    await store.saveBacklogRegistry(nextRegistry);
    await store.deleteBacklogStorage(target);
    notifyListeners();
    return true;
  }

  /// Déplace le ticket [requestId] du backlog actif de [scope] vers le backlog
  /// cible [targetBacklogId] du même espace, en évitant les collisions de code
  /// et en journalisant le transfert.
  Future<RunRequest?> moveRunRequestToBacklog({
    required String requestId,
    required String targetBacklogId,
    required RequestsBacklogScope scope,
  }) async {
    final registry = backlogRegistryFor(scope);
    final source = registry.effectiveActiveBacklog;
    final target = registry.byId(targetBacklogId);
    if (target == null || target.id == source.id) return null;

    final sourceCat =
        _catalogMapFor(scope)[source.id] ?? requestsCatalogFor(scope);
    final existing = sourceCat.requestById(requestId);
    if (existing == null) return null;

    final targetCat = _catalogMapFor(scope)[target.id] ?? RunCatalog.empty;
    final targetCodes = <String>{
      for (final r in targetCat.requests) r.code.trim().toUpperCase(),
    };
    final targetIds = <String>{for (final r in targetCat.requests) r.id};
    final nextCode =
        existing.code.trim().isEmpty ||
            targetCodes.contains(existing.code.trim().toUpperCase())
        ? targetCat.nextRequestCode()
        : existing.code;

    // Retire les relations pointant vers des demandes qui ne sont pas dans le backlog cible.
    final keptRelations = existing.links.relations
        .where((rel) => targetIds.contains(rel.targetRequestId))
        .toList();
    final now = DateTime.now().toUtc();
    final moved = existing.copyWith(
      code: nextCode,
      links: existing.links.copyWith(relations: keptRelations),
      activities: <RunRequestActivityEntry>[
        ...existing.activities,
        RunRequestActivityEntry(
          id: 'act_${shortid.generate()}',
          kind: RunRequestActivityKind.linkChange,
          author: scope.defaultAuthor,
          message:
              'Déplacé depuis « ${source.name} » vers « ${target.name} »'
              '${nextCode != existing.code ? ' (nouveau code : $nextCode)' : ''}.',
          timestamp: now,
        ),
      ],
      updatedAt: now,
    );
    moved.validate();

    final nextSourceCat = sourceCat.deleteRequest(existing.id);
    final nextTargetCat = targetCat.upsertRequest(moved);

    _catalogMapFor(scope)[source.id] = nextSourceCat;
    _catalogMapFor(scope)[target.id] = nextTargetCat;

    final store = _storeFor(scope);
    if (scope == RequestsBacklogScope.run && source.usesRootStorage) {
      await store.saveCatalog(
        RunCatalog(
          tasks: _runRecurringTasks,
          requests: nextSourceCat.requests,
          kanbanWipLimits: nextSourceCat.kanbanWipLimits,
          savedViews: nextSourceCat.savedViews,
          updatedAt: now,
        ),
      );
    } else {
      await store.saveCatalogForBacklog(source, nextSourceCat);
    }
    if (scope == RequestsBacklogScope.run && target.usesRootStorage) {
      await store.saveCatalog(
        RunCatalog(
          tasks: _runRecurringTasks,
          requests: nextTargetCat.requests,
          kanbanWipLimits: nextTargetCat.kanbanWipLimits,
          savedViews: nextTargetCat.savedViews,
          updatedAt: now,
        ),
      );
    } else {
      await store.saveCatalogForBacklog(target, nextTargetCat);
    }

    _syncActiveBacklogCache(scope);
    notifyListeners();
    return moved;
  }

  /// Sauvegarde une image ou un document dans `<backlog>/attachments/` du
  /// backlog actif de [scope] (dédupliqué par hash, versionné dans Git).
  Future<BacklogStoredAttachment> saveBacklogAttachment({
    required RequestsBacklogScope scope,
    required Uint8List bytes,
    required String fileName,
    String mimeType = '',
  }) => _storeFor(scope).saveAttachmentForBacklog(
    activeBacklogFor(scope),
    bytes: bytes,
    fileName: fileName,
    mimeType: mimeType,
  );

  /// Convertit un [VibeChatAttachment] (issu du sélecteur de fichiers ou du
  /// presse-papiers) en pièce jointe persistée dans `<backlog>/attachments/`.
  Future<BacklogStoredAttachment> saveBacklogVibeAttachment({
    required RequestsBacklogScope scope,
    required VibeChatAttachment attachment,
  }) async {
    var bytes = attachment.bytes;
    if (bytes.isEmpty &&
        attachment.path != null &&
        attachment.path!.trim().isNotEmpty) {
      final file = File(attachment.path!.trim());
      if (await file.exists()) {
        bytes = await file.readAsBytes();
      }
    }
    if (bytes.isEmpty) {
      throw FormatException(
        'Impossible de lire le contenu de « ${attachment.name} ».',
      );
    }
    return saveBacklogAttachment(
      scope: scope,
      bytes: bytes,
      fileName: attachment.name,
      mimeType: attachment.mimeType,
    );
  }

  /// Résout de manière sécurisée un lien relatif `attachments/...` du backlog
  /// actif de [scope] vers son [File] local, ou `null` si invalide.
  File? resolveBacklogAttachmentFile({
    required RequestsBacklogScope scope,
    required String href,
  }) =>
      _storeFor(scope)
          .resolveAttachmentForBacklog(activeBacklogFor(scope), href);

  /// Ouvre un lien Markdown cliqué (document local `attachments/...` avec
  /// l'application système par défaut ou URL `http(s)://` dans le navigateur).
  Future<bool> openBacklogMarkdownLink({
    required RequestsBacklogScope scope,
    required String href,
    Future<bool> Function(String target, {required bool isLocalFile})? launcher,
  }) async {
    final trimmed = href.trim();
    if (trimmed.isEmpty) return false;
    final lower = trimmed.toLowerCase();
    final effectiveLauncher = launcher ?? _defaultSystemOpen;

    if (lower.startsWith('http://') || lower.startsWith('https://')) {
      return effectiveLauncher(trimmed, isLocalFile: false);
    }
    final file = resolveBacklogAttachmentFile(scope: scope, href: trimmed);
    if (file == null || !await file.exists()) return false;
    return effectiveLauncher(file.path, isLocalFile: true);
  }

  /// Crée une [SpecInitiative] dans le projet Spec actif (ou [targetProjectId])
  /// à partir de la demande [requestId] du backlog [scope] et enregistre le lien.
  Future<SpecInitiative?> promoteRunRequestToInitiative(
    String requestId, {
    String? targetProjectId,
    RequestsBacklogScope scope = RequestsBacklogScope.run,
  }) async {
    final req = requestsCatalogFor(scope).requestById(requestId);
    if (req == null) return null;
    if (targetProjectId != null &&
        targetProjectId.trim().isNotEmpty &&
        _project?.id != targetProjectId) {
      await openProject(targetProjectId);
    }
    final activeProject = _project;
    if (activeProject == null) return null;

    final priority = switch (req.impact.business) {
      RunImpactLevel.critical ||
      RunImpactLevel.high => RequirementPriority.must,
      RunImpactLevel.medium => RequirementPriority.should,
      RunImpactLevel.low => RequirementPriority.could,
    };
    final descBuffer = StringBuffer()
      ..writeln(
        'Origine ${scope.shortLabel} : ${req.code} (${req.type.label}) · '
        'Impact Business=${req.impact.business.yamlLabel}, '
        'Technique=${req.impact.technical.yamlLabel} · '
        'Complexité=${req.complexity.label} · Risque=${req.risk.label}.',
      );
    if (req.description.trim().isNotEmpty) {
      descBuffer
        ..writeln()
        ..writeln(req.description.trim());
    }
    if (req.acceptanceCriteria.trim().isNotEmpty) {
      descBuffer
        ..writeln()
        ..writeln('Critères attendus : ${req.acceptanceCriteria.trim()}');
    }

    final created = await addInitiative(
      name: req.title,
      description: descBuffer.toString().trim(),
      owner: req.ownerRole,
      priority: priority,
      status: SpecPortfolioStatus.draft,
    );
    if (created == null) return null;

    final updated = req.copyWith(
      status:
          req.status == RunRequestStatus.newRequest ||
              req.status == RunRequestStatus.triage
          ? RunRequestStatus.planned
          : req.status,
      links: req.links.copyWith(
        projectId: activeProject.id,
        initiativeId: created.id,
      ),
      updatedAt: DateTime.now().toUtc(),
    );
    await _updateRequestsCatalogFor(
      scope,
      requestsCatalogFor(scope).upsertRequest(updated),
    );
    return created;
  }

  /// Crée un nouveau projet Spec à partir de la demande [requestId] du backlog [scope]
  /// et lie la demande.
  Future<SpecForgeProject?> promoteRunRequestToProject(
    String requestId, {
    RequestsBacklogScope scope = RequestsBacklogScope.run,
  }) async {
    final req = requestsCatalogFor(scope).requestById(requestId);
    if (req == null) return null;
    final ideaBuffer = StringBuffer()
      ..writeln('${req.code} [${req.type.label}] — ${req.title}')
      ..writeln(
        'Impact Business: ${req.impact.business.yamlLabel} | '
        'Impact Technique: ${req.impact.technical.yamlLabel} | '
        'Complexité: ${req.complexity.label} | Risque: ${req.risk.label}',
      );
    if (req.description.trim().isNotEmpty) {
      ideaBuffer
        ..writeln()
        ..writeln(req.description.trim());
    }
    if (req.acceptanceCriteria.trim().isNotEmpty) {
      ideaBuffer
        ..writeln()
        ..writeln('Critères de succès : ${req.acceptanceCriteria.trim()}');
    }

    await createProjectFromIdea(
      name: req.title,
      idea: ideaBuffer.toString().trim(),
      autoKickoff: false,
    );
    final created = _project;
    if (created == null) return null;

    final updated = req.copyWith(
      status:
          req.status == RunRequestStatus.newRequest ||
              req.status == RunRequestStatus.triage
          ? RunRequestStatus.planned
          : req.status,
      links: req.links.copyWith(
        projectId: created.id,
        initiativeId: created.initiatives.firstOrNull?.id,
      ),
      updatedAt: DateTime.now().toUtc(),
    );
    await _updateRequestsCatalogFor(
      scope,
      requestsCatalogFor(scope).upsertRequest(updated),
    );
    return created;
  }

  /// Crée un [ArchitectureDecisionRecord] pré-rempli depuis la demande [requestId]
  /// du backlog [scope] et enregistre son identifiant dans `links.adrIds`.
  Future<ArchitectureDecisionRecord?> promoteRunRequestToAdr(
    String requestId, {
    RequestsBacklogScope scope = RequestsBacklogScope.run,
  }) async {
    final req = requestsCatalogFor(scope).requestById(requestId);
    if (req == null) return null;
    final now = DateTime.now().toUtc();
    final primaryDomainId = req.scope.domainIds.firstOrNull;
    final category = switch (req.type) {
      RunRequestType.architecture => AdrCategory.architecture,
      RunRequestType.aiInitiative => AdrCategory.architecture,
      RunRequestType.incident ||
      RunRequestType.technicalEnhancement => AdrCategory.infrastructure,
      RunRequestType.technicalDebt => AdrCategory.stack,
      _ => AdrCategory.architecture,
    };

    final contextBuf = StringBuffer()
      ..writeln(
        'Issu de la demande ${scope.shortLabel} ${req.code} (${req.type.label}) · '
        'Impact Business=${req.impact.business.yamlLabel}, '
        'Technique=${req.impact.technical.yamlLabel}, '
        'Complexité=${req.complexity.label}, Risque=${req.risk.label}.',
      );
    if (req.description.trim().isNotEmpty) {
      contextBuf
        ..writeln()
        ..writeln(req.description.trim());
    }
    if (req.triageNotes.trim().isNotEmpty) {
      contextBuf
        ..writeln()
        ..writeln('Notes de triage : ${req.triageNotes.trim()}');
    }

    final created = await upsertAdr(
      ArchitectureDecisionRecord(
        id: 'adr_${shortid.generate()}',
        number: _adrCatalog.nextNumber,
        title: req.title,
        status: AdrStatus.proposed,
        scope: primaryDomainId != null ? AdrScope.domain : AdrScope.workspace,
        domainId: primaryDomainId,
        kind:
            req.type == RunRequestType.technicalDebt ||
                scope == RequestsBacklogScope.build
            ? AdrKind.build
            : AdrKind.functional,
        category: category,
        context: contextBuf.toString().trim(),
        decision: req.acceptanceCriteria.trim().isNotEmpty
            ? req.acceptanceCriteria.trim()
            : 'À statuer suite au cadrage de la demande ${req.code}.',
        risks: <String>[
          'Risque évalué : ${req.risk.label} (${req.risk.labelFr})',
        ],
        createdAt: now,
        updatedAt: now,
      ),
    );

    final nextAdrIds = <String>[
      ...req.links.adrIds,
      if (!req.links.adrIds.contains(created.id)) created.id,
    ];
    final updated = req.copyWith(
      links: req.links.copyWith(adrIds: nextAdrIds),
      updatedAt: now,
    );
    await _updateRequestsCatalogFor(
      scope,
      requestsCatalogFor(scope).upsertRequest(updated),
    );
    return created;
  }

  /// Pré-remplit des demandes réalistes couvrant les 7 typologies dans le backlog
  /// [scope] si absentes.
  Future<int> seedDefaultRunRequests({
    RequestsBacklogScope scope = RequestsBacklogScope.run,
  }) async {
    final currentCatalog = requestsCatalogFor(scope);
    final existingCodes = {
      for (final req in currentCatalog.requests) req.code.trim().toUpperCase(),
    };
    final now = DateTime.now().toUtc();
    final firstDomainId = _domainCatalog.domains.firstOrNull?.id;
    final firstEnvId = _domainCatalog.environments.firstOrNull?.id;
    final firstServiceId = _domainCatalog.microservices.firstOrNull?.id;
    final firstTaskId = scope == RequestsBacklogScope.run
        ? _runCatalog.tasks.firstOrNull?.id
        : null;
    final idReq1 = 'runreq_${shortid.generate()}';
    final idReq2 = 'runreq_${shortid.generate()}';
    final idReq3 = 'runreq_${shortid.generate()}';
    final idReq4 = 'runreq_${shortid.generate()}';
    final idReq5 = 'runreq_${shortid.generate()}';
    final idReq6 = 'runreq_${shortid.generate()}';

    final templates = <RunRequest>[
      RunRequest(
        id: idReq1,
        code: 'REQ-001',
        title: 'Timeout intermittent sur le paiement 3DS en période de pic',
        description: 'Entre 12h et 13h30, 3,4 % des appels au prestataire 3DS expirent au-delà de 5 secondes, provoquant des abandons panier.',
        type: RunRequestType.incident,
        status: RunRequestStatus.inProgress,
        impact: const RunRequestImpact(
          business: RunImpactLevel.critical,
          technical: RunImpactLevel.high,
        ),
        complexity: RunRequestLevel.medium,
        risk: RunRequestLevel.high,
        requester: 'Support N2 / Ops Paiement',
        ownerRole: 'SRE / Backend',
        acceptanceCriteria: 'Taux d’erreur 3DS < 0,2 % et mise en place d’un circuit-breaker avec fallback propre.',
        triageNotes: 'Incident prioritaire : forte perte de conversion. Corréler avec le pool de connexions sortantes.',
        tags: const <String>['paiement', 'slo', 'incident'],
        scope: RunTaskScope(
          level: firstServiceId != null
              ? RunTaskScopeLevel.service
              : RunTaskScopeLevel.global,
          domainIds: firstDomainId != null ? [firstDomainId] : const <String>[],
          environmentIds: firstEnvId != null ? [firstEnvId] : const <String>[],
          serviceIds: firstServiceId != null
              ? [firstServiceId]
              : const <String>[],
          itLayers: const <ItScopeLayer>[
            ItScopeLayer.backend,
            ItScopeLayer.network,
            ItScopeLayer.observability,
          ],
          scopeNotes: 'Production · pics horaires midi',
        ),
        links: RunRequestLinks(
          runTaskIds: firstTaskId != null ? [firstTaskId] : const <String>[],
          externalRef: 'INC-2026-0412',
        ),
        subtasks: <RunRequestSubtask>[
          RunRequestSubtask(
            id: 'sub_${shortid.generate()}',
            title: 'Analyser les traces P99 du prestataire 3DS',
            done: true,
            owner: 'SRE',
          ),
          RunRequestSubtask(
            id: 'sub_${shortid.generate()}',
            title:
                'Augmenter le pool HTTP sortant et activer le circuit-breaker',
            done: false,
            owner: 'Backend',
          ),
        ],
        typeDetails: RunRequestTypeDetails(
          incidentSeverity: 'SEV1',
          incidentStartedAt: now.subtract(const Duration(hours: 6)),
          affectedUsers: '3,4 % des paiements carte en pic midi',
          workaround: 'Retry automatique sur le second nœud PSP',
          rootCause: 'Saturation du pool de sockets sortants sous pic',
        ),
        slaTargetHours: 4,
        activities: <RunRequestActivityEntry>[
          RunRequestActivityEntry(
            id: 'act_${shortid.generate()}',
            kind: RunRequestActivityKind.created,
            author: 'Alerte APM',
            message: 'Incident détecté et créé automatiquement.',
            timestamp: now.subtract(const Duration(hours: 6)),
          ),
          RunRequestActivityEntry(
            id: 'act_${shortid.generate()}',
            kind: RunRequestActivityKind.comment,
            author: 'SRE On-Call',
            message: 'Workaround actif, correctif circuit-breaker en cours de revue.',
            timestamp: now.subtract(const Duration(hours: 2)),
          ),
        ],
        statusChangedAt: now.subtract(const Duration(hours: 5)),
        createdAt: now.subtract(const Duration(hours: 6)),
        updatedAt: now,
      ),
      RunRequest(
        id: idReq2,
        code: 'REQ-002',
        title:
            'Export CSV tronqué au-delà de 10 000 lignes dans le back-office',
        description: 'Les gestionnaires ne reçoivent que les 10 000 premières lignes lors d’un export comptable mensuel sans message d’avertissement.',
        type: RunRequestType.defect,
        status: RunRequestStatus.qualified,
        impact: const RunRequestImpact(
          business: RunImpactLevel.high,
          technical: RunImpactLevel.low,
        ),
        complexity: RunRequestLevel.low,
        risk: RunRequestLevel.low,
        requester: 'Équipe Finance',
        ownerRole: 'Dev Backend',
        acceptanceCriteria: 'Streaming paginé complet jusqu’à 250 000 lignes avec indicateur de progression.',
        triageNotes: 'Quick win clair : pagination hardcodée côté contrôleur.',
        tags: const <String>['export', 'backoffice'],
        scope: RunTaskScope(
          level: RunTaskScopeLevel.global,
          itLayers: const <ItScopeLayer>[
            ItScopeLayer.backend,
            ItScopeLayer.frontend,
          ],
        ),
        typeDetails: const RunRequestTypeDetails(
          affectedVersion: 'v3.14.2',
          reproductionSteps:
              'Back-office > Exports > Période > 3 mois > Télécharger CSV',
          expectedBehavior:
              'Export complet avec toutes les écritures comptables',
          actualBehavior: 'Fichier arrêté silencieusement à la ligne 10 000',
        ),
        statusChangedAt: now.subtract(const Duration(days: 2)),
        createdAt: now.subtract(const Duration(days: 3)),
        updatedAt: now,
      ),
      RunRequest(
        id: idReq3,
        code: 'REQ-003',
        title: 'Notifications proactives clients en cas de retard de livraison',
        description: 'Alerter automatiquement les clients par email/push dès qu’un transporteur signale un dépassement de créneau > 2h.',
        type: RunRequestType.productEnhancement,
        status: RunRequestStatus.planned,
        impact: const RunRequestImpact(
          business: RunImpactLevel.high,
          technical: RunImpactLevel.medium,
        ),
        complexity: RunRequestLevel.medium,
        risk: RunRequestLevel.low,
        requester: 'Product Management',
        ownerRole: 'Product / Squad Livraison',
        acceptanceCriteria: 'Baisse de 30 % des appels entrants au service client liés aux retards.',
        triageNotes: 'Candidat idéal pour promotion en Initiative Spec.',
        tags: const <String>['produit', 'notifications'],
        scope: RunTaskScope(
          level: RunTaskScopeLevel.global,
          itLayers: const <ItScopeLayer>[
            ItScopeLayer.messaging,
            ItScopeLayer.backend,
          ],
        ),
        links: RunRequestLinks(
          relations: <RunRequestRelation>[
            RunRequestRelation(
              targetRequestId: idReq5,
              kind: RunRequestLinkKind.isBlockedBy,
            ),
          ],
        ),
        typeDetails: const RunRequestTypeDetails(
          businessValue: '-30 % de tickets support WISMO (Where Is My Order)',
          targetUsers: 'Clients B2C et service client',
          successMetrics: 'Taux d’ouverture > 65 %, réduction appels -30 %',
        ),
        statusChangedAt: now.subtract(const Duration(days: 4)),
        createdAt: now.subtract(const Duration(days: 6)),
        updatedAt: now,
      ),
      RunRequest(
        id: idReq4,
        code: 'REQ-004',
        title: 'Résorption de la dette sur l’ancien moteur de règles synchrone',
        description: 'Découpler le module legacy de validation tarification qui bloque les montées de version SDK et double le temps de build CI.',
        type: RunRequestType.technicalDebt,
        status: RunRequestStatus.triage,
        impact: const RunRequestImpact(
          business: RunImpactLevel.medium,
          technical: RunImpactLevel.high,
        ),
        complexity: RunRequestLevel.high,
        risk: RunRequestLevel.medium,
        requester: 'Lead Tech',
        ownerRole: 'Architect / Dev',
        acceptanceCriteria: 'Suppression du package legacy et couverture de non-régression >= 90 %.',
        triageNotes: 'À séquencer en 2 lots pour maîtriser le risque.',
        tags: const <String>['legacy', 'refactoring'],
        scope: RunTaskScope(
          level: RunTaskScopeLevel.global,
          itLayers: const <ItScopeLayer>[ItScopeLayer.backend],
        ),
        links: RunRequestLinks(
          relations: <RunRequestRelation>[
            RunRequestRelation(
              targetRequestId: idReq1,
              kind: RunRequestLinkKind.causes,
            ),
          ],
        ),
        typeDetails: const RunRequestTypeDetails(
          currentPainPoint: 'Couplage synchrone fort et temps de build CI x2',
          targetApproach:
              'Extraction en module pur testable + façade anti-corruption',
          estimatedEffortDays: 12,
        ),
        statusChangedAt: now.subtract(const Duration(days: 10)),
        createdAt: now.subtract(const Duration(days: 12)),
        updatedAt: now,
      ),
      RunRequest(
        id: idReq5,
        code: 'REQ-005',
        title:
            'Passage à un bus événementiel Outbox pour la synchronisation ERP',
        description: 'Remplacer les appels synchrones fragiles vers l’ERP par un pattern Transactional Outbox + reprise idempotente.',
        type: RunRequestType.architecture,
        status: RunRequestStatus.qualified,
        impact: const RunRequestImpact(
          business: RunImpactLevel.high,
          technical: RunImpactLevel.critical,
        ),
        complexity: RunRequestLevel.high,
        risk: RunRequestLevel.high,
        requester: 'Comité Architecture',
        ownerRole: 'Architect',
        acceptanceCriteria:
            'Zéro perte de commande lors des maintenances ERP et ADR validé.',
        triageNotes: 'Nécessite un ADR dédié avant conception détaillée.',
        tags: const <String>['outbox', 'erp', 'adr'],
        scope: RunTaskScope(
          level: RunTaskScopeLevel.global,
          itLayers: const <ItScopeLayer>[
            ItScopeLayer.database,
            ItScopeLayer.messaging,
            ItScopeLayer.backend,
          ],
        ),
        typeDetails: const RunRequestTypeDetails(
          architecturalDrivers:
              'Résilience, zéro perte de commande, découplage ERP',
          impactedContracts: 'OrderConfirmed v2, ErpSyncEvent',
          migrationStrategy:
              'Dual-write contrôlé puis bascule progressive par pays',
        ),
        statusChangedAt: now.subtract(const Duration(days: 5)),
        createdAt: now.subtract(const Duration(days: 8)),
        updatedAt: now,
      ),
      RunRequest(
        id: idReq6,
        code: 'REQ-006',
        title: 'Assistant IA de pré-triage et corrélation des tickets support N1/N2',
        description: 'Classifier automatiquement les tickets entrants, détecter les doublons d’incidents et suggérer le runbook Ishikawa associé.',
        type: RunRequestType.aiInitiative,
        status: RunRequestStatus.newRequest,
        impact: const RunRequestImpact(
          business: RunImpactLevel.high,
          technical: RunImpactLevel.medium,
        ),
        complexity: RunRequestLevel.medium,
        risk: RunRequestLevel.medium,
        requester: 'Direction Opérations & IA',
        ownerRole: 'AI / SRE',
        acceptanceCriteria: 'Précision de classification > 85 % avec validation humaine sur les incidents critiques.',
        triageNotes: 'Vérifier la gouvernance des données PII avant pilote.',
        tags: const <String>['ia', 'triage', 'support'],
        scope: RunTaskScope(
          level: RunTaskScopeLevel.global,
          itLayers: const <ItScopeLayer>[
            ItScopeLayer.observability,
            ItScopeLayer.security,
          ],
        ),
        typeDetails: const RunRequestTypeDetails(
          aiUseCase: 'Pré-classification, détection de doublons et suggestion de runbook',
          dataPrivacyPii:
              'Anonymisation des emails/noms clients avant envoi LLM',
          humanInTheLoop: true,
          evaluationMetrics:
              'F1-score > 0.85 sur jeu de 500 tickets historiques',
        ),
        statusChangedAt: now.subtract(const Duration(days: 1)),
        createdAt: now.subtract(const Duration(days: 1)),
        updatedAt: now,
      ),
    ];

    var nextCatalog = currentCatalog;
    var added = 0;
    for (final template in templates) {
      if (existingCodes.contains(template.code.toUpperCase())) continue;
      nextCatalog = nextCatalog.upsertRequest(template);
      added++;
    }
    if (added > 0) {
      await _updateRequestsCatalogFor(scope, nextCatalog);
    }
    return added;
  }
}
