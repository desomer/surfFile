part of '../spec_forge_controller.dart';

/// Exécution de la clôture et de la réouverture d'une feature, calculées par
/// [FeatureClosureEngine].
mixin _SpecForgeFeatureClosureMixin
    on
        _SpecForgeControllerBase,
        _SpecForgeProjectMixin,
        _SpecForgeRunRequestsMixin {
  bool _isClosingFeature = false;

  /// Vrai pendant l'écriture d'une clôture ou d'une réouverture.
  bool get isClosingFeature => _isClosingFeature;

  /// Rassemble verdicts proposés, alertes et demandes de la feature [featureId]
  /// du projet ouvert, sans rien écrire.
  FeatureClosurePreparation prepareFeatureClosure(String featureId) {
    final project = _project;
    if (project == null) {
      throw const FeatureClosureException('Ouvrez d’abord un projet.');
    }
    return FeatureClosureEngine.prepare(
      project: project,
      featureId: featureId,
      catalog: _domainCatalog,
      backlogs: [
        for (final scope in RequestsBacklogScope.values)
          for (final backlog in backlogsFor(scope))
            (
              scope: scope,
              backlogId: backlog.id,
              catalog: catalogForBacklog(scope, backlog.id),
            ),
      ],
    );
  }

  /// Clôt la feature [featureId] selon [decision] et retourne son constat.
  ///
  /// Ordre d'écriture : demandes, domaines, puis feature. Une erreur laisse donc
  /// la feature ouverte, et relancer retrouve les demandes et jalons déjà créés.
  /// Lève [FeatureClosureException] si la décision est incomplète ou périmée.
  Future<FeatureClosureRecord> closeFeature(
    String featureId,
    FeatureClosureDecision decision,
  ) => _runClosure(() async {
    final preparation = prepareFeatureClosure(featureId);
    FeatureClosureEngine.check(preparation, decision);
    final projectId = preparation.project.id;

    final createdIds = await _writeClosureRequests(preparation, decision);

    final applied = FeatureClosureEngine.applyToCatalog(
      _domainCatalog,
      preparation,
      decision,
    );
    if (applied.catalog != _domainCatalog) {
      await updateDomainCatalog(
        applied.catalog.copyWith(
          auditLog: [
            ...applied.catalog.auditLog,
            for (final MapEntry(key: domainId, value: snapshotId)
                in applied.snapshotIdsByDomain.entries)
              AuditLogEntry(
                id: 'audit_${shortid.generate()}',
                recordedAt: DateTime.now().toUtc(),
                actorUsername: 'local-user',
                domainId: domainId,
                actionType: DomainAuditAction.create,
                targetKey: snapshotId,
                details:
                    'Jalon de clôture de ${preparation.feature.code.isEmpty ? 'la feature' : preparation.feature.code}.',
              ),
          ],
        ),
      );
    }

    // Le projet a pu être modifié pendant ces écritures : le constat ne vaut
    // que si la feature est restée telle qu'elle a été constatée.
    final current = _project;
    if (current == null ||
        current.id != projectId ||
        current.featureById(featureId) != preparation.feature) {
      throw const FeatureClosureException(
        'La feature a changé pendant la clôture : elle reste ouverte. '
        'Vérifiez le constat puis relancez.',
      );
    }
    final record = FeatureClosureEngine.buildRecord(
      preparation,
      decision,
      snapshotIdsByDomain: applied.snapshotIdsByDomain,
      createdRequestIds: createdIds,
    );
    await _saveClosureState(
      current,
      preparation.feature.copyWith(
        status: decision.outcome == FeatureClosureOutcome.delivered
            ? SpecPortfolioStatus.delivered
            : SpecPortfolioStatus.abandoned,
        closures: [...preparation.feature.closures, record],
      ),
    );
    return record;
  });

  /// Rouvre la feature close [featureId]. Le constat est conservé et daté ; les
  /// jalons et les demandes ne sont pas défaits.
  Future<void> reopenFeature(String featureId) => _runClosure(() async {
    final project = _project;
    final feature = project?.featureById(featureId);
    if (project == null || feature == null || !feature.status.isClosed) {
      throw const FeatureClosureException('Cette feature n’est pas close.');
    }
    final last = feature.currentClosure;
    await _saveClosureState(
      project,
      feature.copyWith(
        status: SpecPortfolioStatus.inProgress,
        closures: [
          for (final closure in feature.closures)
            identical(closure, last)
                ? closure.copyWith(reopenedAt: DateTime.now().toUtc())
                : closure,
        ],
      ),
    );
  });

  Future<T> _runClosure<T>(Future<T> Function() action) async {
    if (_isClosingFeature) {
      throw const FeatureClosureException('Une clôture est déjà en cours.');
    }
    if (_isSending) {
      throw const FeatureClosureException(
        'L’assistant IA travaille sur le projet : attendez la fin de sa réponse.',
      );
    }
    _isClosingFeature = true;
    notifyListeners();
    try {
      return await action();
    } finally {
      _isClosingFeature = false;
      notifyListeners();
    }
  }

  /// Enregistre [updated] ; en cas d'échec, la feature retrouve son état.
  Future<void> _saveClosureState(
    SpecForgeProject current,
    SpecFeatureSpec updated,
  ) async {
    final before = current.featureById(updated.id)!;
    SpecForgeProject withFeature(
      SpecForgeProject project,
      SpecFeatureSpec feature,
    ) => project.copyWith(
      initiatives: [
        for (final initiative in project.initiatives)
          initiative.copyWith(
            features: [
              for (final f in initiative.features)
                f.id == feature.id ? feature : f,
            ],
          ),
      ],
    );

    final next = withFeature(current, updated);
    next.validate();
    _replaceProject(next);
    notifyListeners();
    try {
      await _persistProject(next);
    } catch (_) {
      final latest = _project;
      if (latest != null && latest.id == next.id) {
        _replaceProject(
          identical(latest, next)
              ? current
              : withFeature(
                  latest,
                  latest
                      .featureById(updated.id)!
                      .copyWith(
                        status: before.status,
                        closures: before.closures,
                      ),
                ),
        );
      }
      rethrow;
    }
    // Annuler une modification antérieure effacerait le constat : une clôture
    // ne se défait que par une réouverture.
    _undoStack.clear();
    _redoStack.clear();
  }

  /// Crée les demandes reportées et ferme celles qui ont été cochées (résolues,
  /// ou rejetées pour un abandon). Chaque
  /// backlog n'est enregistré qu'une fois, et seulement s'il change.
  Future<List<String>> _writeClosureRequests(
    FeatureClosurePreparation preparation,
    FeatureClosureDecision decision,
  ) async {
    final now = DateTime.now().toUtc();
    final wanted = FeatureClosureEngine.deferredRequests(
      preparation,
      decision,
      now: now,
    );
    final wantedIds = {for (final request in wanted) request.id};
    final author = decision.author.trim();
    final label = preparation.feature.displayLabel;

    RunRequest withStatus(
      RunRequest request,
      RunRequestStatus status,
      String reason,
      RequestsBacklogScope scope,
    ) => request.copyWith(
      status: status,
      statusChangedAt: now,
      resolvedAt: status == RunRequestStatus.resolved ? now : null,
      updatedAt: now,
      activities: [
        ...request.activities,
        RunRequestActivityEntry(
          id: 'act_${shortid.generate()}',
          kind: RunRequestActivityKind.statusChange,
          author: author.isEmpty ? scope.defaultAuthor : author,
          message:
              'Statut : « ${request.status.label} » → « ${status.label} » ($reason).',
          timestamp: now,
        ),
      ],
    );

    final activeBuildId = activeBacklogFor(RequestsBacklogScope.build).id;
    // Une tentative interrompue a pu créer ces demandes dans un autre backlog.
    final alreadyCreated = <String>{
      for (final backlog in backlogsFor(RequestsBacklogScope.build))
        for (final request in catalogForBacklog(
          RequestsBacklogScope.build,
          backlog.id,
        ).requests)
          if (wantedIds.contains(request.id)) request.id,
    };

    for (final scope in RequestsBacklogScope.values) {
      for (final backlog in backlogsFor(scope)) {
        final before = catalogForBacklog(scope, backlog.id);
        var next = before;
        for (final request in before.requests) {
          if (!request.status.isOpen) {
            // Écartée par une tentative précédente, mais à nouveau reportée.
            if (wantedIds.contains(request.id)) {
              next = next.upsertRequest(
                withStatus(
                  request,
                  RunRequestStatus.newRequest,
                  'reprise de la clôture',
                  scope,
                ),
              );
            }
            continue;
          }
          if (decision.resolvedRequestIds.contains(request.id)) {
            next = next.upsertRequest(
              withStatus(
                request,
                decision.outcome == FeatureClosureOutcome.abandoned
                    ? RunRequestStatus.rejected
                    : RunRequestStatus.resolved,
                decision.outcome == FeatureClosureOutcome.abandoned
                    ? 'abandon de $label'
                    : 'clôture de $label',
                scope,
              ),
            );
          } else if (FeatureClosureEngine.isCreatedBy(
                request,
                preparation.closureId,
              ) &&
              !wantedIds.contains(request.id)) {
            // Le verdict ou le regroupement a changé depuis la tentative.
            next = next.upsertRequest(
              withStatus(
                request,
                RunRequestStatus.rejected,
                'remplacée à la reprise de la clôture',
                scope,
              ),
            );
          }
        }
        if (scope == RequestsBacklogScope.build && backlog.id == activeBuildId) {
          for (final request in wanted) {
            if (alreadyCreated.contains(request.id)) continue;
            next = next.upsertRequest(
              request.copyWith(
                code: next.nextRequestCode(),
                activities: [
                  RunRequestActivityEntry(
                    id: 'act_${shortid.generate()}',
                    kind: RunRequestActivityKind.created,
                    author: author.isEmpty ? scope.defaultAuthor : author,
                    message: 'Demande créée à la clôture de $label.',
                    timestamp: now,
                  ),
                ],
              ),
            );
          }
        }
        if (!identical(next, before)) {
          await _saveBacklogCatalog(scope, backlog, next);
        }
      }
    }
    return [for (final request in wanted) request.id];
  }

  Future<void> _saveBacklogCatalog(
    RequestsBacklogScope scope,
    RequestsBacklogDescriptor backlog,
    RunCatalog updated,
  ) async {
    if (backlog.id == activeBacklogFor(scope).id) {
      await _updateRequestsCatalogFor(
        scope,
        scope == RequestsBacklogScope.run
            ? _withRunTasks(updated)
            : updated,
      );
      return;
    }
    updated.validate();
    final store = _storeFor(scope);
    if (scope == RequestsBacklogScope.run && backlog.usesRootStorage) {
      await store.saveCatalog(_withRunTasks(updated));
    } else {
      await store.saveCatalogForBacklog(backlog, updated);
    }
    _catalogMapFor(scope)[backlog.id] = updated;
    notifyListeners();
  }

  /// Les tâches récurrentes sont communes aux backlogs Run et tenues à part.
  RunCatalog _withRunTasks(RunCatalog catalog) => RunCatalog(
    tasks: _runRecurringTasks,
    requests: catalog.requests,
    kanbanWipLimits: catalog.kanbanWipLimits,
    savedViews: catalog.savedViews,
    updatedAt: catalog.updatedAt,
  );
}
