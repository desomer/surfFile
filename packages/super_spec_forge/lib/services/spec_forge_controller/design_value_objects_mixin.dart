part of '../spec_forge_controller.dart';

String _valueObjectsScopeKey(ValueObjectScope scope, String? domainId) =>
    scope == ValueObjectScope.shared ? 'shared' : 'domain:${domainId ?? ''}';

String _truncateAuditDetails(String raw) =>
    raw.length <= 2000 ? raw : '${raw.substring(0, 1997)}...';

/// Catalogue de Value Objects, évolution de domaine, snapshots d’itération et incréments de version.
mixin _SpecForgeDesignValueObjectsMixin
    on
        _SpecForgeControllerBase,
        _SpecForgeAiCoreMixin,
        _SpecForgeDesignDomainsMixin {
  /// Retourne l'historique du chat IA du catalogue des Value Objects pour [scope]/[domainId].
  List<SpecChatMessage> valueObjectsChat({
    required ValueObjectScope scope,
    String? domainId,
  }) {
    if (scope == ValueObjectScope.shared) {
      return _domainCatalog.sharedValueObjectsChat;
    }
    return _domainCatalog.domains
            .where((d) => d.id == domainId)
            .firstOrNull
            ?.valueObjectsChat ??
        const <SpecChatMessage>[];
  }

  /// Indique si un tour IA Value Objects est en cours pour [scope]/[domainId].
  bool isSendingValueObjects({
    required ValueObjectScope scope,
    String? domainId,
  }) =>
      _isSending &&
      _sendingValueObjectsKey == _valueObjectsScopeKey(scope, domainId);

  /// Crée ou met à jour un [ValueObjectSpec] dans la portée [scope] (`shared` ou `domain`).
  Future<void> upsertValueObject(
    ValueObjectSpec vo, {
    required ValueObjectScope scope,
    String? domainId,
  }) async {
    vo.validate();
    final now = DateTime.now().toUtc();
    if (scope == ValueObjectScope.shared) {
      final list = List<ValueObjectSpec>.from(
        _domainCatalog.sharedValueObjects,
      );
      final idx = list.indexWhere((item) => item.id == vo.id);
      if (idx >= 0) {
        list[idx] = vo;
      } else {
        list.add(vo);
      }
      await updateDomainCatalog(
        _domainCatalog.copyWith(sharedValueObjects: list, updatedAt: now),
      );
      return;
    }
    if (domainId == null ||
        !_domainCatalog.domains.any((d) => d.id == domainId)) {
      throw FormatException('Domaine introuvable : $domainId');
    }
    await updateDomainCatalog(
      _domainCatalog.copyWith(
        domains: [
          for (final d in _domainCatalog.domains)
            if (d.id == domainId)
              d.copyWith(
                valueObjects: [
                  for (final item in d.valueObjects)
                    if (item.id == vo.id) vo else item,
                  if (!d.valueObjects.any((item) => item.id == vo.id)) vo,
                ],
              )
            else
              d,
        ],
        updatedAt: now,
      ),
    );
  }

  /// Supprime le Value Object [voId] de la portée [scope]/[domainId].
  Future<void> deleteValueObject(
    String voId, {
    required ValueObjectScope scope,
    String? domainId,
  }) async {
    final now = DateTime.now().toUtc();
    if (scope == ValueObjectScope.shared) {
      await updateDomainCatalog(
        _domainCatalog.copyWith(
          sharedValueObjects: [
            for (final vo in _domainCatalog.sharedValueObjects)
              if (vo.id != voId) vo,
          ],
          updatedAt: now,
        ),
      );
      return;
    }
    if (domainId == null) return;
    await updateDomainCatalog(
      _domainCatalog.copyWith(
        domains: [
          for (final d in _domainCatalog.domains)
            if (d.id == domainId)
              d.copyWith(
                valueObjects: [
                  for (final vo in d.valueObjects)
                    if (vo.id != voId) vo,
                ],
              )
            else
              d,
        ],
        updatedAt: now,
      ),
    );
  }

  /// Importe une sélection de [presets] (en ignorant les doublons de `technicalName`)
  /// dans la portée [scope]/[domainId] et retourne le nombre d'ajouts effectifs.
  Future<int> importValueObjectPresets(
    List<ValueObjectSpec> presets, {
    required ValueObjectScope scope,
    String? domainId,
  }) async {
    final existing = scope == ValueObjectScope.shared
        ? _domainCatalog.sharedValueObjects
        : (_domainCatalog.domains
                  .where((d) => d.id == domainId)
                  .firstOrNull
                  ?.valueObjects ??
              const <ValueObjectSpec>[]);
    final takenTech = {for (final v in existing) v.technicalName.toLowerCase()};
    final takenIds = {
      for (final v in existing) v.id,
      for (final v in _domainCatalog.sharedValueObjects) v.id,
    };
    final toAdd = <ValueObjectSpec>[];
    for (final preset in presets) {
      if (!takenTech.add(preset.technicalName.toLowerCase())) continue;
      var id = preset.id;
      if (takenIds.contains(id)) {
        id = 'vo_${shortid.generate()}';
      }
      takenIds.add(id);
      toAdd.add(preset.copyWith(id: id));
    }
    if (toAdd.isEmpty) return 0;
    final now = DateTime.now().toUtc();
    if (scope == ValueObjectScope.shared) {
      await updateDomainCatalog(
        _domainCatalog.copyWith(
          sharedValueObjects: [...existing, ...toAdd],
          updatedAt: now,
        ),
      );
    } else if (domainId != null) {
      await updateDomainCatalog(
        _domainCatalog.copyWith(
          domains: [
            for (final d in _domainCatalog.domains)
              if (d.id == domainId)
                d.copyWith(valueObjects: [...d.valueObjects, ...toAdd])
              else
                d,
          ],
          updatedAt: now,
        ),
      );
    }
    return toAdd.length;
  }

  /// Déplace un Value Object [voId] entre le Shared Kernel et un domaine.
  Future<void> moveValueObjectScope(
    String voId, {
    required ValueObjectScope fromScope,
    String? fromDomainId,
    required ValueObjectScope toScope,
    String? toDomainId,
  }) async {
    if (fromScope == toScope && fromDomainId == toDomainId) return;
    final sourceList = fromScope == ValueObjectScope.shared
        ? _domainCatalog.sharedValueObjects
        : (_domainCatalog.domains
                  .where((d) => d.id == fromDomainId)
                  .firstOrNull
                  ?.valueObjects ??
              const <ValueObjectSpec>[]);
    final target = sourceList.where((v) => v.id == voId).firstOrNull;
    if (target == null) return;

    var nextShared = List<ValueObjectSpec>.from(
      _domainCatalog.sharedValueObjects,
    );
    var nextDomains = List<FunctionalDomain>.from(_domainCatalog.domains);

    if (fromScope == ValueObjectScope.shared) {
      nextShared = [
        for (final v in nextShared)
          if (v.id != voId) v,
      ];
    } else {
      nextDomains = [
        for (final d in nextDomains)
          if (d.id == fromDomainId)
            d.copyWith(
              valueObjects: [
                for (final v in d.valueObjects)
                  if (v.id != voId) v,
              ],
            )
          else
            d,
      ];
    }

    if (toScope == ValueObjectScope.shared) {
      nextShared.add(target);
    } else {
      if (toDomainId == null || !nextDomains.any((d) => d.id == toDomainId)) {
        throw FormatException('Domaine cible introuvable : $toDomainId');
      }
      nextDomains = [
        for (final d in nextDomains)
          if (d.id == toDomainId)
            d.copyWith(valueObjects: [...d.valueObjects, target])
          else
            d,
      ];
    }

    await updateDomainCatalog(
      _domainCatalog.copyWith(
        sharedValueObjects: nextShared,
        domains: nextDomains,
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  /// Crée (ou réutilise) [valueObject] dans [scope] et remplace atomiquement
  /// l'attribut à [attributePath] du modèle [entryId] par ce Value Object.
  Future<void> promoteAttributeToValueObject({
    required String domainId,
    required String entryId,
    required List<String> attributePath,
    required ValueObjectSpec valueObject,
    required ValueObjectScope scope,
    bool createIfMissing = true,
  }) async {
    final domain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    final contracts = domain?.contracts;
    final entry = contracts?.entryById(entryId);
    if (domain == null || contracts == null || entry == null) return;

    var catalog = _domainCatalog;
    var effectiveVoId = valueObject.id;

    if (createIfMissing) {
      valueObject.validate();
      final existingList = scope == ValueObjectScope.shared
          ? catalog.sharedValueObjects
          : domain.valueObjects;
      final existingSameTech = existingList
          .where(
            (v) =>
                v.id == valueObject.id ||
                v.technicalName.toLowerCase() ==
                    valueObject.technicalName.toLowerCase(),
          )
          .firstOrNull;
      if (existingSameTech != null) {
        effectiveVoId = existingSameTech.id;
      } else if (scope == ValueObjectScope.shared) {
        catalog = catalog.copyWith(
          sharedValueObjects: [...catalog.sharedValueObjects, valueObject],
        );
      } else {
        catalog = catalog.copyWith(
          domains: [
            for (final d in catalog.domains)
              if (d.id == domainId)
                d.copyWith(valueObjects: [...d.valueObjects, valueObject])
              else
                d,
          ],
        );
      }
    }

    final currentObject = contracts.objectFor(entry);
    final updatedObject = ValueObjectPrimitiveDetector.replaceAttributeAtPath(
      currentObject,
      attributePath,
      valueObjectId: effectiveVoId,
    );
    final updatedContracts = contracts.withModel(
      entryId,
      object: updatedObject,
    );
    await updateDomainCatalog(
      catalog.copyWith(
        domains: [
          for (final d in catalog.domains)
            if (d.id == domainId)
              d.copyWith(contracts: updatedContracts)
            else
              d,
        ],
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  /// Remplace l'attribut à [attributePath] du modèle [entryId] par un VO existant [valueObjectId].
  Future<void> replaceAttributeWithExistingValueObject({
    required String domainId,
    required String entryId,
    required List<String> attributePath,
    required String valueObjectId,
  }) async {
    final domain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    final contracts = domain?.contracts;
    final entry = contracts?.entryById(entryId);
    if (domain == null || contracts == null || entry == null) return;
    final updatedObject = ValueObjectPrimitiveDetector.replaceAttributeAtPath(
      contracts.objectFor(entry),
      attributePath,
      valueObjectId: valueObjectId,
    );
    await updateDomainModelObject(domainId, updatedObject);
  }

  /// Analyse l'évolution et les impacts transitifs des artefacts Design de [domainId]
  /// vis-à-vis de sa baseline active (ou de [baselineOverride] s'il est fourni).
  DomainEvolutionReport analyzeDomainEvolution(
    String domainId, {
    DomainIterationSnapshot? baselineOverride,
  }) {
    final domain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    if (domain == null) {
      return DomainEvolutionReport(
        domainId: domainId,
        baseline: baselineOverride,
      );
    }
    return DesignEvolutionAnalyzer.analyzeDomain(
      domain: domain,
      catalog: _domainCatalog,
      baselineOverride: baselineOverride,
    );
  }

  /// Capture un nouveau jalon d'itération ([DomainIterationSnapshot]) pour [domainId],
  /// l'active optionnellement comme baseline et consigne l'opération dans le journal d'audit.
  /// [origin] désigne la feature dont la clôture crée le jalon.
  Future<DomainIterationSnapshot> createDomainIterationSnapshot(
    String domainId, {
    required String label,
    String notes = '',
    bool activateAsBaseline = true,
    SnapshotOrigin? origin,
  }) async {
    final domain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    if (domain == null) {
      throw StateError('Le domaine sélectionné n’existe plus.');
    }
    final nextIterationNumber =
        domain.iterationSnapshots
            .map((s) => s.iterationNumber)
            .fold<int>(0, (a, b) => a > b ? a : b) +
        1;
    final existingIds = {for (final s in domain.iterationSnapshots) s.id};
    var snapshotId = 'snap_${shortid.generate()}';
    while (existingIds.contains(snapshotId)) {
      snapshotId = 'snap_${shortid.generate()}';
    }
    final now = DateTime.now().toUtc();
    final snapshot = DomainIterationSnapshot.capture(
      id: snapshotId,
      iterationNumber: nextIterationNumber,
      label: label.trim(),
      notes: notes.trim(),
      createdAt: now,
      domain: domain,
      catalog: _domainCatalog,
      origin: origin,
    );
    final updatedDomain = domain.copyWith(
      iterationSnapshots: [...domain.iterationSnapshots, snapshot],
      activeBaselineSnapshotId: activateAsBaseline
          ? snapshot.id
          : domain.activeBaselineSnapshotId,
    );
    final event = AuditLogEntry(
      id: 'audit_${shortid.generate()}',
      recordedAt: now,
      actorUsername: 'local-user',
      domainId: domain.id,
      actionType: DomainAuditAction.create,
      targetKey: snapshot.id,
      details: _truncateAuditDetails(
        'Jalon d’itération #${snapshot.iterationNumber} « ${snapshot.label} » capturé '
        '(${snapshot.valueObjects.length} VO, ${snapshot.models.length} modèle(s), '
        '${snapshot.useCases.length} UC, ${snapshot.sagas.length} Saga(s))'
        '${activateAsBaseline ? ' [baseline active]' : ''}.',
      ),
    );
    await updateDomainCatalog(
      _domainCatalog.copyWith(
        domains: [
          for (final d in _domainCatalog.domains)
            if (d.id == domainId) updatedDomain else d,
        ],
        auditLog: [..._domainCatalog.auditLog, event],
        updatedAt: now,
      ),
    );
    return snapshot;
  }

  /// Définit (ou désactive lorsque [snapshotId] vaut `null`) le jalon d'itération
  /// servant de baseline active sur le domaine [domainId].
  Future<void> setActiveBaselineSnapshot(
    String domainId,
    String? snapshotId,
  ) async {
    final domain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    if (domain == null) {
      throw StateError('Le domaine sélectionné n’existe plus.');
    }
    final cleanId = snapshotId?.trim();
    final effectiveId = (cleanId == null || cleanId.isEmpty) ? null : cleanId;
    if (effectiveId != null &&
        !domain.iterationSnapshots.any((s) => s.id == effectiveId)) {
      throw FormatException(
        'Snapshot de baseline introuvable dans ${domain.domainCode} : $effectiveId',
      );
    }
    if (domain.activeBaselineSnapshotId == effectiveId) return;
    final updatedDomain = effectiveId == null
        ? domain.copyWith(clearActiveBaselineSnapshotId: true)
        : domain.copyWith(activeBaselineSnapshotId: effectiveId);
    await updateDomainCatalog(
      _domainCatalog.copyWith(
        domains: [
          for (final d in _domainCatalog.domains)
            if (d.id == domainId) updatedDomain else d,
        ],
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  /// Supprime le snapshot d'itération [snapshotId] du domaine [domainId].
  ///
  /// Si ce snapshot était la baseline active, bascule automatiquement sur le
  /// dernier jalon restant (ou désactive la baseline s'il n'en reste aucun).
  Future<void> deleteDomainIterationSnapshot(
    String domainId,
    String snapshotId,
  ) async {
    final domain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    if (domain == null) {
      throw StateError('Le domaine sélectionné n’existe plus.');
    }
    final target = domain.iterationSnapshots
        .where((s) => s.id == snapshotId)
        .firstOrNull;
    if (target == null) return;

    final remaining = [
      for (final s in domain.iterationSnapshots)
        if (s.id != snapshotId) s,
    ];
    String? nextBaselineId = domain.activeBaselineSnapshotId;
    var clearBaseline = false;
    if (domain.activeBaselineSnapshotId == snapshotId) {
      if (remaining.isEmpty) {
        nextBaselineId = null;
        clearBaseline = true;
      } else {
        var latest = remaining.first;
        for (final candidate in remaining.skip(1)) {
          if (candidate.iterationNumber > latest.iterationNumber ||
              (candidate.iterationNumber == latest.iterationNumber &&
                  !candidate.createdAt.isBefore(latest.createdAt))) {
            latest = candidate;
          }
        }
        nextBaselineId = latest.id;
      }
    }

    final now = DateTime.now().toUtc();
    final updatedDomain = domain.copyWith(
      iterationSnapshots: remaining,
      activeBaselineSnapshotId: nextBaselineId,
      clearActiveBaselineSnapshotId: clearBaseline,
    );
    final event = AuditLogEntry(
      id: 'audit_${shortid.generate()}',
      recordedAt: now,
      actorUsername: 'local-user',
      domainId: domain.id,
      actionType: DomainAuditAction.delete,
      targetKey: target.id,
      details: _truncateAuditDetails(
        'Jalon d’itération #${target.iterationNumber} « ${target.label} » supprimé.',
      ),
    );
    await updateDomainCatalog(
      _domainCatalog.copyWith(
        domains: [
          for (final d in _domainCatalog.domains)
            if (d.id == domainId) updatedDomain else d,
        ],
        auditLog: [..._domainCatalog.auditLog, event],
        updatedAt: now,
      ),
    );
  }

  /// Met à jour (ou fait défiler lorsque [status] vaut `null`) le statut
  /// d'avancement de l'étape [stage] sur le Value Object [voId].
  Future<void> updateValueObjectStageStatus({
    required String voId,
    required ValueObjectScope scope,
    String? domainId,
    required ContractStage stage,
    ContractStatus? status,
  }) async {
    final now = DateTime.now().toUtc();
    if (scope == ValueObjectScope.shared) {
      final target = _domainCatalog.sharedValueObjects
          .where((v) => v.id == voId)
          .firstOrNull;
      if (target == null) {
        throw StateError('Value Object partagé introuvable : $voId');
      }
      final resolvedStatus =
          status ?? nextContractStatus(target.statusOf(stage));
      final nextStates = Map<ContractStage, ContractStatus>.from(target.states)
        ..[stage] = resolvedStatus;
      final updatedVo = target.copyWith(states: nextStates);
      await updateDomainCatalog(
        _domainCatalog.copyWith(
          sharedValueObjects: [
            for (final v in _domainCatalog.sharedValueObjects)
              if (v.id == voId) updatedVo else v,
          ],
          updatedAt: now,
        ),
      );
      return;
    }

    final domain = domainId == null
        ? null
        : _domainCatalog.domains.where((d) => d.id == domainId).firstOrNull;
    if (domain == null) {
      throw StateError('Le domaine sélectionné n’existe plus.');
    }
    final target = domain.valueObjects.where((v) => v.id == voId).firstOrNull;
    if (target == null) {
      throw StateError(
        'Value Object introuvable dans ${domain.domainCode} : $voId',
      );
    }
    final resolvedStatus = status ?? nextContractStatus(target.statusOf(stage));
    final nextStates = Map<ContractStage, ContractStatus>.from(target.states)
      ..[stage] = resolvedStatus;
    final updatedVo = target.copyWith(states: nextStates);
    await updateDomainCatalog(
      _domainCatalog.copyWith(
        domains: [
          for (final d in _domainCatalog.domains)
            if (d.id == domainId)
              d.copyWith(
                valueObjects: [
                  for (final v in d.valueObjects)
                    if (v.id == voId) updatedVo else v,
                ],
              )
            else
              d,
        ],
        updatedAt: now,
      ),
    );
  }

  /// Met à jour la version sémantique `x.y.z` d'un artefact Design ([ValueObjectSpec],
  /// [ContractDetails], [ApplicationUseCaseSpec] ou [OrchestrationSagaSpec]) sans
  /// altérer ses indicateurs d'avancement ([ContractStage]).
  Future<void> applyDesignArtifactVersionBump({
    required String domainId,
    required DesignArtifactKind kind,
    required String artifactId,
    required String newVersion,
    ValueObjectScope? valueObjectScope,
  }) async {
    final cleanVersion = newVersion.trim();
    if (!ContractDetails.versionPattern.hasMatch(cleanVersion)) {
      throw FormatException(
        'La version doit être au format x.y.z : $newVersion',
      );
    }
    final domain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    if (domain == null) {
      throw StateError('Le domaine sélectionné n’existe plus.');
    }
    final now = DateTime.now().toUtc();

    switch (kind) {
      case DesignArtifactKind.valueObject:
        final resolvedScope =
            valueObjectScope ??
            (domain.valueObjects.any((v) => v.id == artifactId)
                ? ValueObjectScope.domain
                : ValueObjectScope.shared);
        if (resolvedScope == ValueObjectScope.shared) {
          final target = _domainCatalog.sharedValueObjects
              .where((v) => v.id == artifactId)
              .firstOrNull;
          if (target == null) {
            throw StateError('Value Object partagé introuvable : $artifactId');
          }
          if (target.version == cleanVersion) return;
          final updatedVo = target.copyWith(version: cleanVersion);
          final event = AuditLogEntry(
            id: 'audit_${shortid.generate()}',
            recordedAt: now,
            actorUsername: 'local-user',
            domainId: domain.id,
            actionType: DomainAuditAction.update,
            targetKey: target.id,
            details: _truncateAuditDetails(
              'Version du Value Object partagé « ${target.technicalName} » '
              'incrémentée : v${target.version} → v$cleanVersion.',
            ),
          );
          await updateDomainCatalog(
            _domainCatalog.copyWith(
              sharedValueObjects: [
                for (final v in _domainCatalog.sharedValueObjects)
                  if (v.id == artifactId) updatedVo else v,
              ],
              auditLog: [..._domainCatalog.auditLog, event],
              updatedAt: now,
            ),
          );
          return;
        }

        final target = domain.valueObjects
            .where((v) => v.id == artifactId)
            .firstOrNull;
        if (target == null) {
          throw StateError(
            'Value Object introuvable dans ${domain.domainCode} : $artifactId',
          );
        }
        if (target.version == cleanVersion) return;
        final updatedVo = target.copyWith(version: cleanVersion);
        final event = AuditLogEntry(
          id: 'audit_${shortid.generate()}',
          recordedAt: now,
          actorUsername: 'local-user',
          domainId: domain.id,
          actionType: DomainAuditAction.update,
          targetKey: target.id,
          details: _truncateAuditDetails(
            'Version du Value Object « ${target.technicalName} » '
            'incrémentée : v${target.version} → v$cleanVersion.',
          ),
        );
        await updateDomainCatalog(
          _domainCatalog.copyWith(
            domains: [
              for (final d in _domainCatalog.domains)
                if (d.id == domainId)
                  d.copyWith(
                    valueObjects: [
                      for (final v in d.valueObjects)
                        if (v.id == artifactId) updatedVo else v,
                    ],
                  )
                else
                  d,
            ],
            auditLog: [..._domainCatalog.auditLog, event],
            updatedAt: now,
          ),
        );

      case DesignArtifactKind.model:
        final contracts = domain.contracts;
        final node = contracts?.entryById(artifactId);
        if (contracts == null || node == null) {
          throw StateError('Entrée de contrat introuvable : $artifactId');
        }
        final prevDetail =
            contracts.details[node.id] ?? ContractDetails.defaults;
        if (prevDetail.version == cleanVersion) return;
        final nextDetail = prevDetail.copyWith(version: cleanVersion);
        final nextContracts = contracts.edit(node, node.type, nextDetail);
        final event = AuditLogEntry(
          id: 'audit_${shortid.generate()}',
          recordedAt: now,
          actorUsername: 'local-user',
          domainId: domain.id,
          actionType: DomainAuditAction.update,
          targetKey: node.id,
          details: _truncateAuditDetails(
            'Version du modèle « ${node.name} » incrémentée : '
            'v${prevDetail.version} → v$cleanVersion.',
          ),
        );
        await updateDomainCatalog(
          _domainCatalog.copyWith(
            domains: [
              for (final d in _domainCatalog.domains)
                if (d.id == domainId)
                  d.copyWith(contracts: nextContracts)
                else
                  d,
            ],
            auditLog: [..._domainCatalog.auditLog, event],
            updatedAt: now,
          ),
        );

      case DesignArtifactKind.useCase:
        final orchestration = domain.useCaseOrchestration;
        final target = orchestration?.useCases
            .where((uc) => uc.id == artifactId)
            .firstOrNull;
        if (orchestration == null || target == null) {
          throw StateError('Use Case introuvable : $artifactId');
        }
        if (target.version == cleanVersion) return;
        final updatedUc = target.copyWith(version: cleanVersion);
        final nextOrchestration = orchestration.copyWith(
          useCases: [
            for (final uc in orchestration.useCases)
              if (uc.id == artifactId) updatedUc else uc,
          ],
        );
        final event = AuditLogEntry(
          id: 'audit_${shortid.generate()}',
          recordedAt: now,
          actorUsername: 'local-user',
          domainId: domain.id,
          actionType: DomainAuditAction.update,
          targetKey: target.id,
          details: _truncateAuditDetails(
            'Version du Use Case « ${target.name} » incrémentée : '
            'v${target.version} → v$cleanVersion.',
          ),
        );
        await updateDomainCatalog(
          _domainCatalog.copyWith(
            domains: [
              for (final d in _domainCatalog.domains)
                if (d.id == domainId)
                  d.copyWith(useCaseOrchestration: nextOrchestration)
                else
                  d,
            ],
            auditLog: [..._domainCatalog.auditLog, event],
            updatedAt: now,
          ),
        );

      case DesignArtifactKind.saga:
        final orchestration = domain.useCaseOrchestration;
        final target = orchestration?.sagas
            .where((s) => s.id == artifactId)
            .firstOrNull;
        if (orchestration == null || target == null) {
          throw StateError('Saga introuvable : $artifactId');
        }
        if (target.version == cleanVersion) return;
        final updatedSaga = target.copyWith(version: cleanVersion);
        final nextOrchestration = orchestration.copyWith(
          sagas: [
            for (final s in orchestration.sagas)
              if (s.id == artifactId) updatedSaga else s,
          ],
        );
        final event = AuditLogEntry(
          id: 'audit_${shortid.generate()}',
          recordedAt: now,
          actorUsername: 'local-user',
          domainId: domain.id,
          actionType: DomainAuditAction.update,
          targetKey: target.id,
          details: _truncateAuditDetails(
            'Version de la Saga « ${target.name} » incrémentée : '
            'v${target.version} → v$cleanVersion.',
          ),
        );
        await updateDomainCatalog(
          _domainCatalog.copyWith(
            domains: [
              for (final d in _domainCatalog.domains)
                if (d.id == domainId)
                  d.copyWith(useCaseOrchestration: nextOrchestration)
                else
                  d,
            ],
            auditLog: [..._domainCatalog.auditLog, event],
            updatedAt: now,
          ),
        );
    }
  }

  Future<bool> _updateValueObjectsChat(
    ValueObjectScope scope,
    String? domainId,
    List<SpecChatMessage> Function(List<SpecChatMessage> chat) transform,
  ) async {
    final now = DateTime.now().toUtc();
    if (scope == ValueObjectScope.shared) {
      await updateDomainCatalog(
        _domainCatalog.copyWith(
          sharedValueObjectsChat: transform(
            _domainCatalog.sharedValueObjectsChat,
          ),
          updatedAt: now,
        ),
        recordUndo: false,
      );
      return true;
    }
    final domain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    if (domain == null) return false;
    await updateDomainCatalog(
      _domainCatalog.copyWith(
        domains: [
          for (final d in _domainCatalog.domains)
            if (d.id == domainId)
              d.copyWith(valueObjectsChat: transform(d.valueObjectsChat))
            else
              d,
        ],
        updatedAt: now,
      ),
      recordUndo: false,
    );
    return true;
  }

  /// Envoie un message à l'agent IA du Catalogue des Value Objects.
  Future<void> sendValueObjectsMessage({
    required ValueObjectScope scope,
    String? domainId,
    required String text,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    bool requestsMoreQuestions = false,
  }) async {
    if (_isSending) return;
    final trimmed = text.trim();
    if (trimmed.isEmpty && attachments.isEmpty && !requestsMoreQuestions) {
      return;
    }
    final effectiveText = trimmed.isNotEmpty
        ? trimmed
        : (requestsMoreQuestions
              ? 'Pose-moi des questions pour concevoir et affiner les Value Objects hexagonaux.'
              : 'Analyse les pièces jointes et complète le catalogue des Value Objects.');
    await _runValueObjectsTurn(
      scope: scope,
      domainId: domainId,
      userDisplayText: effectiveText,
      promptInput: effectiveText,
      attachments: attachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: requestsMoreQuestions,
    );
  }

  /// Soumet les réponses d'un questionnaire du chat Value Objects.
  Future<void> submitValueObjectsAskUserAnswers({
    required ValueObjectScope scope,
    String? domainId,
    required String messageId,
    required Map<String, Object?> answers,
    bool usedDefaults = false,
    bool askMore = false,
  }) async {
    if (_isSending) return;
    final target = valueObjectsChat(
      scope: scope,
      domainId: domainId,
    ).where((m) => m.id == messageId).firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final summary =
        'Réponses enregistrées :\n${askUser.formatDisplaySummary(answers, usedDefaults: usedDefaults)}';
    await _runValueObjectsTurn(
      scope: scope,
      domainId: domainId,
      userDisplayText: askMore
          ? '$summary\n(+ questions complémentaires demandées)'
          : summary,
      promptInput: _buildAskUserPromptInput(summary, answers),
      afterAskUserReply: !askMore,
      forceFollowUpQuestions: askMore,
      answered: target.copyWith(
        askUserAnswers: answers,
        askUserUsedDefaults: usedDefaults,
        askUserRequestedMore: askMore,
      ),
    );
  }

  /// Ignore un questionnaire du chat Value Objects en appliquant les valeurs par défaut.
  Future<void> skipValueObjectsAskUser({
    required ValueObjectScope scope,
    String? domainId,
    required String messageId,
  }) async {
    if (_isSending) return;
    final target = valueObjectsChat(
      scope: scope,
      domainId: domainId,
    ).where((m) => m.id == messageId).firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final defaults = askUser.defaultAnswers();
    await _runValueObjectsTurn(
      scope: scope,
      domainId: domainId,
      userDisplayText: 'Valeurs par défaut appliquées.',
      promptInput:
          'Valeurs par défaut retenues :\n${askUser.formatDisplaySummary(defaults, usedDefaults: true)}',
      afterAskUserReply: true,
      answered: target.copyWith(
        askUserAnswers: defaults,
        askUserUsedDefaults: true,
        askUserDismissed: true,
      ),
    );
  }

  /// Relance le dernier tour en erreur du chat Value Objects.
  Future<void> retryLastValueObjectsTurn({
    required ValueObjectScope scope,
    String? domainId,
  }) async {
    if (_isSending) return;
    final lastUser = valueObjectsChat(scope: scope, domainId: domainId)
        .lastWhere(
          (m) => m.isUser,
          orElse: () => SpecChatMessage(
            id: '',
            isUser: true,
            text: 'La tentative précédente a échoué. Corrige le format JSON et mets à jour le catalogue des Value Objects.',
          ),
        );
    await _runValueObjectsTurn(
      scope: scope,
      domainId: domainId,
      userDisplayText: 'Reprise de la génération suite à erreur…',
      promptInput:
          '${(lastUser.promptText ?? lastUser.text).trim()}\n\nNOTE DE REPRISE : corrige l’erreur précédente et renvoie strictement un JSON valide.',
      attachments: lastUser.attachments,
      afterAskUserReply: false,
    );
  }

  /// Efface l'historique du chat Value Objects pour [scope]/[domainId].
  Future<void> clearValueObjectsChat({
    required ValueObjectScope scope,
    String? domainId,
  }) async {
    if (_refusePageEdit()) return;
    if (_isSending) return;
    _lastSentAiContexts.remove(
      _valueObjectsContextKey(scope: scope, domainId: domainId),
    );
    await _updateValueObjectsChat(scope, domainId, (_) => const []);
  }

  Future<void> _runValueObjectsTurn({
    required ValueObjectScope scope,
    String? domainId,
    required String userDisplayText,
    required String promptInput,
    required bool afterAskUserReply,
    bool forceFollowUpQuestions = false,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    SpecChatMessage? answered,
  }) async {
    if (_refusePageEdit()) return;
    final initialDomain = scope == ValueObjectScope.domain
        ? _domainCatalog.domains.where((d) => d.id == domainId).firstOrNull
        : null;
    if (scope == ValueObjectScope.domain && initialDomain == null) return;

    String buildPrompt({required bool afterReply}) {
      final currentDomain = scope == ValueObjectScope.domain
          ? _domainCatalog.domains.where((d) => d.id == domainId).firstOrNull
          : null;
      return ValueObjectsAiAgent.buildTurnPrompt(
        catalog: _domainCatalog,
        scope: scope,
        domain: currentDomain,
        history: valueObjectsChat(scope: scope, domainId: domainId),
        userInput: promptInput,
        modelPreferences: _modelPreferences,
        questioningLevel: _questioningLevel,
        afterAskUserReply: afterReply,
        forceFollowUpQuestions: forceFollowUpQuestions,
        activeProject: _project,
        companyGlossary: _companyGlossary,
        glossaryGovernance: _glossaryGovernance,
      );
    }

    var currentPrompt = buildPrompt(afterReply: afterAskUserReply);
    final userMessage = SpecChatMessage(
      id: 'vomsg_${shortid.generate()}',
      isUser: true,
      text: userDisplayText,
      promptText: promptInput,
      attachments: attachments,
      requestsMoreQuestions: forceFollowUpQuestions,
    );
    final turnToolTraces = <VibeToolTrace>[];
    final priorCauses = <String>[];
    Future<bool> append(SpecChatMessage message) =>
        _updateValueObjectsChat(scope, domainId, (chat) => [...chat, message]);

    final activeProject = _project;
    final activeTools = activeProject != null
        ? ValueObjectsAiAgent.toolNames
        : ValueObjectsAiAgent.workspaceToolNames;
    final registry =
        _customToolRegistry ??
        SpecForgeToolRegistry.build(
          readProject: () => _project,
          readCompanyGlossary: () => _companyGlossary,
          readGlossaryGovernance: () => _glossaryGovernance,
          readDomainCatalog: () => _domainCatalog,
          readModelPreferences: () => _modelPreferences,
          readAdrCatalog: () => _adrCatalog,
          readRunCatalog: () => _runCatalog,
          readBuildCatalog: () => requestsCatalogFor(RequestsBacklogScope.build),
          readWorkshopCollabIndex: () => _workshopCollabIndex,
          readWorkshopCollabCache: () => _workshopCollabSessionsCache,
          onUpdateProject: (_) async {},
          onNavigateStage: (_) async {},
          toolNames: activeTools,
        );

    _isSending = true;
    _sendingValueObjectsKey = _valueObjectsScopeKey(scope, domainId);
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingStage = null;
    _streamingMessage = null;
    _streamingStatus = scope == ValueObjectScope.shared
        ? 'Conception des Value Objects (Shared Kernel)…'
        : 'Conception des Value Objects (${initialDomain!.name})…';
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();

    try {
      await _runDomainCatalogUndoBatch(() async {
      final started = await _updateValueObjectsChat(
        scope,
        domainId,
        (chat) => [
          for (final message in chat)
            if (message.id == answered?.id) answered! else message,
          userMessage,
        ],
      );
      if (!started) return;

      for (
        var attempt = 0;
        attempt < SpecForgeController.maxRecoveryAttempts;
        attempt++
      ) {
        if (_stopRequested) break;
        if (attempt > 0) {
          _streamingMessage = null;
          _streamingStatus =
              'Reprise automatique (${attempt + 1}/${SpecForgeController.maxRecoveryAttempts})…';
          notifyListeners();
        }
        final parser = SpecStreamParser();
        SpecAgentResponse? parsedResponse;
        try {
          final response = await _streamAgentResponse(
            parser: parser,
            stage: SpecForgeStage.businessObjects,
            prompt: currentPrompt,
            attachments: attachments,
            registry: registry,
            toolTraces: turnToolTraces,
            patchStatus: 'Mise à jour du catalogue des Value Objects…',
            systemInstructionOverride: ValueObjectsAiAgent.systemInstruction,
            staticGuideOverride: ValueObjectsAiAgent.staticGuide,
            allowedToolNames: activeTools,
            contextScopeKey: _valueObjectsContextKey(
              scope: scope,
              domainId: domainId,
            ),
            contextTitle: scope == ValueObjectScope.shared
                ? 'Architecte Value Objects · Shared Kernel'
                : 'Architecte Value Objects · ${initialDomain!.name}',
          );
          final traces = List<VibeToolTrace>.unmodifiable(turnToolTraces);
          if (response == null) {
            final partial = parser.snapshot().message?.trim() ?? '';
            await append(
              SpecChatMessage(
                id: 'vomsg_${shortid.generate()}',
                isUser: false,
                usage: _consumeActiveTurnUsage(),
                text: partial.isNotEmpty
                    ? '$partial\n\n[Réflexion IA interrompue par l’utilisateur.]'
                    : 'Réflexion IA interrompue par l’utilisateur.',
                toolTraces: traces,
              ),
            );
            return;
          }
          parsedResponse = response;

          var nextCatalog = _domainCatalog;
          var patchSummary = '';
          final patch = response.specPatch;
          if (patch != null && patch.isNotEmpty) {
            final previousDomainVoIds =
                scope == ValueObjectScope.domain && domainId != null
                ? {
                    for (final vo
                        in nextCatalog.domains
                                .where((d) => d.id == domainId)
                                .firstOrNull
                                ?.valueObjects ??
                            const <ValueObjectSpec>[])
                      vo.id,
                  }
                : const <String>{};
            final applied = ValueObjectsAiAgent.applyPatch(
              nextCatalog,
              scope: scope,
              domainId: domainId,
              patch: patch,
            );
            var patchedCatalog = applied.catalog;
            final activeServiceId = scope == ValueObjectScope.domain
                ? activeDesignBackendServiceIdFor(domainId)
                : null;
            if (activeServiceId != null && domainId != null) {
              patchedCatalog = patchedCatalog.copyWith(
                domains: [
                  for (final d in patchedCatalog.domains)
                    if (d.id == domainId)
                      d.copyWith(
                        valueObjects: [
                          for (final vo in d.valueObjects)
                            if (!previousDomainVoIds.contains(vo.id) &&
                                vo.serviceId == null)
                              vo.copyWith(serviceId: activeServiceId)
                            else
                              vo,
                        ],
                      )
                    else
                      d,
                ],
              );
            }
            nextCatalog = patchedCatalog;
            patchSummary = applied.summary;
          }
          final assistantMessage = SpecChatMessage(
            id: 'vomsg_${shortid.generate()}',
            isUser: false,
            usage: _consumeActiveTurnUsage(),
            text: response.message,
            toolTraces: traces,
            askUser: response.askUser,
            appliedPatchSummary: patchSummary,
          );
          if (scope == ValueObjectScope.shared) {
            await updateDomainCatalog(
              nextCatalog.copyWith(
                sharedValueObjectsChat: [
                  ...nextCatalog.sharedValueObjectsChat,
                  assistantMessage,
                ],
                updatedAt: DateTime.now().toUtc(),
              ),
            );
          } else {
            await updateDomainCatalog(
              nextCatalog.copyWith(
                domains: [
                  for (final item in nextCatalog.domains)
                    if (item.id == domainId)
                      item.copyWith(
                        valueObjectsChat: [
                          ...item.valueObjectsChat,
                          assistantMessage,
                        ],
                      )
                    else
                      item,
                ],
                updatedAt: DateTime.now().toUtc(),
              ),
            );
          }
          return;
        } catch (error, stack) {
          final cause = _describeErrorCause(error);
          priorCauses.add(
            'Tentative ${attempt + 1} (${error.runtimeType}) : $cause',
          );
          saveError(
            '[SpecForge Value Objects IA] Tentative ${attempt + 1}/${SpecForgeController.maxRecoveryAttempts} : $cause',
            stack,
          );
          final isValidationError =
              error is FormatException ||
              error is ArgumentError ||
              error is StateError;
          if (attempt < SpecForgeController.maxRecoveryAttempts - 1 &&
              isValidationError) {
            final retryProject =
                _project ??
                SpecForgeProject.fromIdea(
                  idea: initialDomain?.name ?? 'Shared Kernel',
                  name: initialDomain?.name ?? 'Shared Kernel',
                  id: 'vo_retry_${domainId ?? 'shared'}',
                );
            currentPrompt = SpecDeltaRecovery.buildDeltaRetryPrompt(
              refreshedTurnPrompt: buildPrompt(afterReply: afterAskUserReply),
              priorCauses: priorCauses,
              salvage: SpecSalvageOutcome.none(
                retryProject,
                wasTruncated: parsedResponse == null,
              ),
              rawFailedResponse: parser.rawText,
            );
            continue;
          }
          _lastError = cause;
          await append(
            SpecChatMessage(
              id: 'vomsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text:
                  'Erreur lors de l’appel à l’assistant Value Objects '
                  '(${attempt + 1}/${SpecForgeController.maxRecoveryAttempts} tentative(s)) :\n'
                  '${priorCauses.length > 1 ? priorCauses.join('\n') : cause}',
              toolTraces: List<VibeToolTrace>.unmodifiable(turnToolTraces),
              failedResponse: parser.rawText.isEmpty ? null : parser.rawText,
            ),
          );
          return;
        } finally {
          _activeStreamSubscription = null;
          _activeStreamCompleter = null;
        }
      }
      });
    } finally {
      _activeStreamSubscription = null;
      _activeStreamCompleter = null;
      _stopRequested = false;
      _activeTurnUsage = null;
      _isSending = false;
      _sendingValueObjectsKey = null;
      _sendingStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }
}
