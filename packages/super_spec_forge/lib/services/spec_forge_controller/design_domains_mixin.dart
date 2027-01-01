part of '../spec_forge_controller.dart';

SpecForgeProject _applyRuleLinksToProject(
  SpecForgeProject project,
  Map<String, Set<String>> ruleIdsByObjectId,
) {
  final objectsById = <String, BusinessObjectSpec>{
    for (final obj in project.businessObjects) obj.id: obj,
  };
  var anyChanged = false;
  final nextRules = <BusinessRuleSpec>[];
  for (final rule in project.businessRules) {
    var nextTargets = List<String>.from(rule.targetObjectIds);
    var ruleChanged = false;
    for (final entry in ruleIdsByObjectId.entries) {
      final obj = objectsById[entry.key];
      if (obj == null) continue;
      final objIdLower = obj.id.trim().toLowerCase();
      final techLower = obj.technicalName.trim().toLowerCase();
      final nameLower = obj.name.trim().toLowerCase();
      bool matchesObj(String raw) {
        final norm = raw.trim().toLowerCase();
        return norm.isNotEmpty &&
            (norm == objIdLower || norm == techLower || norm == nameLower);
      }

      final shouldLink = entry.value.contains(rule.id);
      final currentlyLinked = nextTargets.any(matchesObj);
      if (shouldLink && !currentlyLinked) {
        nextTargets.add(obj.id);
        ruleChanged = true;
      } else if (!shouldLink && currentlyLinked) {
        nextTargets = nextTargets.where((t) => !matchesObj(t)).toList();
        ruleChanged = true;
      }
    }
    if (ruleChanged) {
      anyChanged = true;
      nextRules.add(rule.copyWith(targetObjectIds: nextTargets));
    } else {
      nextRules.add(rule);
    }
  }
  return anyChanged ? project.copyWith(businessRules: nextRules) : project;
}

/// Catalogue de domaines, contrats, promotion/synchronisation Spec ↔ Design, modèles et couche Domaine IA.
mixin _SpecForgeDesignDomainsMixin
    on
        _SpecForgeControllerBase,
        _SpecForgeWorkspaceMixin,
        _SpecForgeAiCoreMixin {
  /// Historique du chat IA du modèle [entryId] du domaine [domainId].
  List<SpecChatMessage> domainModelChat(String domainId, String entryId) =>
      _domainContractsOf(domainId)?.chats[entryId] ?? const [];

  /// Vrai lorsqu'un tour IA du modèle [entryId] du domaine [domainId] est en cours.
  bool isSendingDomainModel(String domainId, String entryId) =>
      _isSending && _sendingDomainModelKey == '$domainId/$entryId';

  /// Historique du chat IA de la couche Domain de l'entrée [entryId] du domaine [domainId].
  List<SpecChatMessage> domainLayerChat(String domainId, String entryId) =>
      _domainContractsOf(domainId)?.domainLayerChats[entryId] ?? const [];

  /// Vrai lorsqu'un tour IA de la couche Domain de [entryId] dans [domainId] est en cours.
  bool isSendingDomainLayer(String domainId, String entryId) =>
      _isSending && _sendingDomainLayerKey == '$domainId/$entryId';

  /// Onglet actif consulté sur la page Couche Domain de [entryId] dans [domainId].
  DomainLayerTab domainLayerActiveTab(String domainId, String entryId) =>
      _domainLayerActiveTab['$domainId/$entryId'] ?? DomainLayerTab.invariants;

  /// Mémorise l'onglet actif consulté sur la page Couche Domain de [entryId].
  void setDomainLayerActiveTab(
    String domainId,
    String entryId,
    DomainLayerTab tab,
  ) {
    final key = '$domainId/$entryId';
    if (_domainLayerActiveTab[key] == tab) return;
    _domainLayerActiveTab[key] = tab;
    notifyListeners();
  }

  /// Chemin d'IDs de l'attribut sélectionné dans la fiche du modèle [entryId]
  /// (vide = objet entier), piloté par l'arbre ou l'outil `focus_stage_or_object`.
  List<String> domainModelAttributePath(String domainId, String entryId) =>
      _domainModelFocus['$domainId/$entryId']?.attributePath ?? const [];

  /// Filtre de l'arbre de la fiche du modèle [entryId], piloté par l'interface
  /// ou l'outil `filter_business_objects`.
  String domainModelFilter(String domainId, String entryId) =>
      _domainModelFocus['$domainId/$entryId']?.filter ?? '';

  /// Sélectionne l'attribut [attributePath] (vide = objet entier) dans la fiche.
  void focusDomainModelAttribute(
    String domainId,
    String entryId,
    List<String> attributePath,
  ) => _setDomainModelFocus(
    domainId,
    entryId,
    attributePath: List.unmodifiable(attributePath),
  );

  /// Vrai si l'arbre des fiches affiche aussi les attributs des sous-objets
  /// (réglage commun à toutes les fiches, le temps de la session).
  bool get showDomainModelSubObjects => _showDomainModelSubObjects;

  /// Affiche ou masque les attributs des sous-objets dans l'arbre des fiches.
  void setShowDomainModelSubObjects(bool value) {
    if (_showDomainModelSubObjects == value) return;
    _showDomainModelSubObjects = value;
    notifyListeners();
  }

  /// Met à jour le filtre de l'arbre de la fiche du modèle [entryId].
  void setDomainModelFilter(String domainId, String entryId, String query) =>
      _setDomainModelFocus(domainId, entryId, filter: query);

  void _setDomainModelFocus(
    String domainId,
    String entryId, {
    List<String>? attributePath,
    String? filter,
  }) {
    final key = '$domainId/$entryId';
    final current = _domainModelFocus[key];
    final next = (
      attributePath: attributePath ?? current?.attributePath ?? const [],
      filter: filter ?? current?.filter ?? '',
    );
    if (current != null &&
        listEquals(current.attributePath, next.attributePath) &&
        current.filter == next.filter) {
      return;
    }
    _domainModelFocus[key] = next;
    notifyListeners();
  }

  /// Identifiant du domaine fonctionnel actif dans l'espace Design, s'il
  /// existe toujours dans [domainCatalog], sinon `null`.
  String? get activeDesignDomainId {
    final id = _activeDesignDomainId;
    if (id == null) return null;
    return _domainCatalog.domains.any((d) => d.id == id) ? id : null;
  }

  /// Domaine fonctionnel actif dans l'espace Design (ou premier domaine du
  /// catalogue par défaut).
  FunctionalDomain? get activeDesignDomain {
    final id = activeDesignDomainId;
    if (id != null) {
      return _domainCatalog.domains.where((d) => d.id == id).firstOrNull;
    }
    return _domainCatalog.domains.firstOrNull;
  }

  /// Définit le domaine fonctionnel actif dans l'espace Design.
  void setActiveDesignDomainId(String? domainId) {
    final normalized =
        domainId != null && _domainCatalog.domains.any((d) => d.id == domainId)
        ? domainId
        : null;
    if (_activeDesignDomainId == normalized) return;
    _activeDesignDomainId = normalized;
    notifyListeners();
  }

  /// Retourne l'identifiant du service backend actif dans les vues Design
  /// « Pour le concepteur backend » pour [domainId], ou `null` pour « Domaine global ».
  String? activeDesignBackendServiceIdFor(String? domainId) {
    if (domainId == null) return null;
    final stored = _activeDesignBackendServiceByDomain[domainId];
    if (stored == null) return null;
    final services = _domainCatalog.backendServicesForDomain(domainId);
    return services.any((s) => s.id == stored) ? stored : null;
  }

  /// Définit le service backend actif dans les vues Design pour [domainId]
  /// (`null` pour « Domaine global »).
  void setActiveDesignBackendServiceId(String domainId, String? serviceId) {
    final normalized =
        serviceId != null &&
            _domainCatalog
                .backendServicesForDomain(domainId)
                .any((s) => s.id == serviceId)
        ? serviceId
        : null;
    if (_activeDesignBackendServiceByDomain[domainId] == normalized) return;
    _activeDesignBackendServiceByDomain[domainId] = normalized;
    notifyListeners();
  }

  /// Retourne l'identifiant de l'applicatif frontend actif dans les vues Design
  /// « Pour le concepteur frontend » pour [domainId], ou `null` pour « Tous les fronts ».
  String? activeDesignFrontendServiceIdFor(String? domainId) {
    if (domainId == null) return null;
    final stored = _activeDesignFrontendServiceByDomain[domainId];
    if (stored == null) return null;
    final services = _domainCatalog.frontendServicesForDomain(domainId);
    return services.any((s) => s.id == stored) ? stored : null;
  }

  /// Définit l'applicatif frontend actif dans les vues Design pour [domainId]
  /// (`null` pour « Tous les fronts »).
  void setActiveDesignFrontendServiceId(String domainId, String? serviceId) {
    final normalized =
        serviceId != null &&
            _domainCatalog
                .frontendServicesForDomain(domainId)
                .any((s) => s.id == serviceId)
        ? serviceId
        : null;
    if (_activeDesignFrontendServiceByDomain[domainId] == normalized) return;
    _activeDesignFrontendServiceByDomain[domainId] = normalized;
    notifyListeners();
  }

  /// Met à jour la configuration du pont Construire › Application no code d'un domaine.
  Future<void> updateDomainFrontNoCodeBridge(
    String domainId,
    FrontNoCodeBridgeConfig config,
  ) {
    if (!_domainCatalog.domains.any((d) => d.id == domainId)) {
      throw StateError('Le domaine sélectionné n’existe plus.');
    }
    config.validate();
    return updateDomainCatalog(
      _domainCatalog.copyWith(
        domains: [
          for (final domain in _domainCatalog.domains)
            if (domain.id == domainId)
              domain.copyWith(frontNoCodeBridge: config)
            else
              domain,
        ],
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  /// Met à jour le document de contrats sans modifier les autres domaines.
  Future<void> updateDomainContracts(
    String domainId,
    DomainContracts document, {
    bool recordUndo = true,
  }) {
    if (!_domainCatalog.domains.any((d) => d.id == domainId)) {
      throw StateError('Le domaine sélectionné n’existe plus.');
    }
    return updateDomainCatalog(
      _domainCatalog.copyWith(
        domains: [
          for (final domain in _domainCatalog.domains)
            if (domain.id == domainId)
              ContractRenameService.applyContracts(domain, document)
            else
              domain,
        ],
        updatedAt: DateTime.now().toUtc(),
      ),
      recordUndo: recordUndo,
    );
  }

  /// Met à jour le document des points d'entrée entrants d'un domaine.
  Future<void> updateDomainInboundEndpoints(
    String domainId,
    DomainInboundEndpoints document, {
    bool recordUndo = true,
  }) {
    if (!_domainCatalog.domains.any((d) => d.id == domainId)) {
      throw StateError('Le domaine sélectionné n’existe plus.');
    }
    return updateDomainCatalog(
      _domainCatalog.copyWith(
        domains: [
          for (final domain in _domainCatalog.domains)
            if (domain.id == domainId)
              domain.copyWith(inboundEndpoints: document)
            else
              domain,
        ],
        updatedAt: DateTime.now().toUtc(),
      ),
      recordUndo: recordUndo,
    );
  }

  /// Met à jour le document de mapping sortant (ACL) d'un domaine.
  Future<void> updateDomainOutboundMappings(
    String domainId,
    DomainOutboundMappings document, {
    bool recordUndo = true,
  }) {
    if (!_domainCatalog.domains.any((d) => d.id == domainId)) {
      throw StateError('Le domaine sélectionné n’existe plus.');
    }
    return updateDomainCatalog(
      _domainCatalog.copyWith(
        domains: [
          for (final domain in _domainCatalog.domains)
            if (domain.id == domainId)
              domain.copyWith(outboundMappings: document)
            else
              domain,
        ],
        updatedAt: DateTime.now().toUtc(),
      ),
      recordUndo: recordUndo,
    );
  }

  /// Crée rapidement un système ou une application externe dans « Systèmes & Services »
  /// rattaché à [domainId] et consigne l'événement d'audit associé.
  Future<Microservice> createDomainSystemService({
    required String domainId,
    required String serviceCode,
    required String name,
    DomainSystemKind kind = DomainSystemKind.externalApp,
    String vendor = '',
    String description = '',
  }) async {
    if (!_domainCatalog.domains.any((d) => d.id == domainId)) {
      throw StateError('Le domaine sélectionné n’existe plus.');
    }
    final trimmedCode = serviceCode.trim();
    if (_domainCatalog.microservices.any(
      (s) => s.domainId == domainId && s.serviceCode == trimmedCode,
    )) {
      throw const FormatException(
        'Ce code de système existe déjà dans ce domaine.',
      );
    }
    final service = Microservice(
      id: 'service_${shortid.generate()}',
      domainId: domainId,
      serviceCode: trimmedCode,
      name: name.trim(),
      kind: kind,
      vendor: vendor.trim(),
      description: description.trim(),
    );
    service.validate();
    final now = DateTime.now().toUtc();
    final audit = AuditLogEntry(
      id: 'audit_${shortid.generate()}',
      recordedAt: now,
      actorUsername: 'local-user',
      domainId: domainId,
      targetKey: service.serviceCode,
      actionType: DomainAuditAction.create,
      details: 'Système « ${service.name} » (${service.kind.shortLabel}) créé.',
    );
    await updateDomainCatalog(
      _domainCatalog.copyWith(
        microservices: [..._domainCatalog.microservices, service],
        auditLog: [..._domainCatalog.auditLog, audit],
        updatedAt: now,
      ),
    );
    return service;
  }

  /// Crée et persiste un nouveau [FunctionalDomain] dans le catalogue actif.
  Future<FunctionalDomain> createFunctionalDomain({
    required String domainCode,
    required String name,
    String description = '',
    bool isActive = true,
    String? techStackId,
    bool assignDefaultTechStack = true,
  }) async {
    final trimmedCode = domainCode.trim();
    if (_domainCatalog.domains.any((d) => d.domainCode == trimmedCode)) {
      throw const FormatException('Ce code de domaine existe déjà.');
    }
    final resolvedStackId = techStackId?.trim().isNotEmpty == true
        ? techStackId!.trim()
        : (assignDefaultTechStack
              ? _domainCatalog.techStacks.firstOrNull?.id
              : null);
    final domain = FunctionalDomain(
      id: 'domain_${shortid.generate()}',
      domainCode: trimmedCode,
      name: name.trim(),
      description: description.trim(),
      isActive: isActive,
      techStackId: resolvedStackId,
    );
    domain.validate();
    final now = DateTime.now().toUtc();
    final event = AuditLogEntry(
      id: 'audit_${shortid.generate()}',
      recordedAt: now,
      actorUsername: 'local-user',
      domainId: domain.id,
      actionType: DomainAuditAction.create,
      details: 'Domaine créé.',
    );
    await updateDomainCatalog(
      _domainCatalog.copyWith(
        domains: [..._domainCatalog.domains, domain],
        auditLog: [..._domainCatalog.auditLog, event],
        updatedAt: now,
      ),
    );
    return domain;
  }

  /// Promeut une sélection d'objets métiers du projet courant vers les domaines
  /// fonctionnels choisis de l'espace Design et persiste le catalogue mis à jour.
  ///
  /// Lorsque [ruleIdsByObjectId] est fourni, met aussi à jour les liaisons
  /// `targetObjectIds` des règles de gestion dans la Spec de façon atomique
  /// avant d'exécuter la promotion vers Design.
  Future<PromotionExecutionResult> promoteBusinessObjectsToDesign(
    List<ObjectPromotionChoice> choices, {
    Map<String, Set<String>>? ruleIdsByObjectId,
  }) async {
    _requireEditablePage();
    final currentProject = _project;
    if (currentProject == null) {
      throw StateError('Aucun projet actif pour la promotion.');
    }
    final effectiveProject =
        ruleIdsByObjectId == null || ruleIdsByObjectId.isEmpty
        ? currentProject
        : _applyRuleLinksToProject(currentProject, ruleIdsByObjectId);
    final result = SpecDesignPromoter.promote(
      project: effectiveProject,
      catalog: _domainCatalog,
      choices: choices,
      modelPreferences: _modelPreferences,
    );
    var nextCatalog = result.updatedCatalog;
    final changedDomainIds = {
      for (final s in result.domainSummaries)
        if (s.hasChanges) s.domainId,
    };
    if (changedDomainIds.isNotEmpty &&
        nextCatalog.domains.any(
          (d) =>
              changedDomainIds.contains(d.id) &&
              d.acknowledgedSpecDriftSignature != null,
        )) {
      nextCatalog = nextCatalog.copyWith(
        domains: [
          for (final d in nextCatalog.domains)
            changedDomainIds.contains(d.id) &&
                    d.acknowledgedSpecDriftSignature != null
                ? d.copyWith(clearAcknowledgedSpecDriftSignature: true)
                : d,
        ],
      );
    }
    if (effectiveProject != currentProject) {
      await updateProject(effectiveProject);
    }
    if (nextCatalog != _domainCatalog) {
      await updateDomainCatalog(nextCatalog);
    }
    return result;
  }

  /// Mémorise (ou efface si [signature] est nul/vide) de manière persistante
  /// l'acquittement de la dérive Spec ↔ Design sur le domaine [domainId].
  Future<void> acknowledgeDomainSpecDrift(
    String domainId,
    String? signature,
  ) async {
    final normalized = signature?.trim();
    final nextValue = (normalized == null || normalized.isEmpty)
        ? null
        : normalized;
    var changed = false;
    final nextDomains = <FunctionalDomain>[
      for (final domain in _domainCatalog.domains)
        if (domain.id == domainId)
          (() {
            if (domain.acknowledgedSpecDriftSignature == nextValue) {
              return domain;
            }
            changed = true;
            return nextValue == null
                ? domain.copyWith(clearAcknowledgedSpecDriftSignature: true)
                : domain.copyWith(acknowledgedSpecDriftSignature: nextValue);
          })()
        else
          domain,
    ];
    if (!changed) return;
    await updateDomainCatalog(_domainCatalog.copyWith(domains: nextDomains));
  }

  /// Simule sans effet de bord la synchronisation d'une sélection d'objets métiers
  /// (depuis d'autres Features ou un domaine Design) dans la Feature active.
  List<FeatureObjectSyncPreview> previewBusinessObjectSyncIntoActiveFeature(
    List<FeatureObjectSyncChoice> choices,
  ) {
    final currentProject = _project;
    if (currentProject == null) {
      throw StateError('Aucun projet actif pour l’aperçu de synchronisation.');
    }
    return FeatureObjectSyncEngine.previewSync(
      project: currentProject,
      catalog: _domainCatalog,
      modelPreferences: _modelPreferences,
      choices: choices,
    );
  }

  /// Synchronise une sélection d'objets métiers (depuis d'autres Features du
  /// portefeuille ou depuis un domaine Design) dans la Feature active, enregistre
  /// un point d'annulation Undo/Redo et persiste le projet mis à jour.
  Future<FeatureObjectSyncResult> syncBusinessObjectsIntoActiveFeature(
    List<FeatureObjectSyncChoice> choices,
  ) async {
    final currentProject = _project;
    if (currentProject == null) {
      throw StateError('Aucun projet actif pour la synchronisation.');
    }
    final result = FeatureObjectSyncEngine.executeSync(
      project: currentProject,
      catalog: _domainCatalog,
      modelPreferences: _modelPreferences,
      choices: choices,
    );
    if (result.hasChanges) {
      await updateProject(result.updatedProject);
    }
    return result;
  }

  /// Prévisualise sans effet de bord le remplacement / fusion ciblé d'un objet
  /// métier existant dans la Feature active depuis un candidat similaire.
  TargetObjectReplacePreview previewReplaceBusinessObjectInActiveFeature(
    TargetObjectReplaceRequest request,
  ) {
    final currentProject = _project;
    if (currentProject == null) {
      throw StateError('Aucun projet actif pour la prévisualisation.');
    }
    return BusinessObjectReplaceEngine.preview(
      project: currentProject,
      domainCatalog: _domainCatalog,
      request: request,
    );
  }

  /// Exécute le remplacement / fusion ciblé d'un objet métier existant dans la
  /// Feature active (avec propagation multi-features, import des sous-objets /
  /// RG Design, mise à jour bidirectionnelle `SpecOriginBaseline` et Undo/Redo).
  Future<TargetObjectReplaceResult> replaceBusinessObjectInActiveFeature(
    TargetObjectReplaceRequest request,
  ) async {
    final currentProject = _project;
    if (currentProject == null) {
      throw StateError('Aucun projet actif pour le remplacement.');
    }
    final result = BusinessObjectReplaceEngine.execute(
      project: currentProject,
      domainCatalog: _domainCatalog,
      request: request,
    );
    await updateProject(result.updatedProject);
    if (result.updatedCatalog != null) {
      await updateDomainCatalog(result.updatedCatalog!);
    }
    return result;
  }

  DomainContracts? _domainContractsOf(String domainId) => _domainCatalog.domains
      .where((domain) => domain.id == domainId)
      .firstOrNull
      ?.contracts;

  /// Enregistre le détail (attributs) d'un modèle du domaine [domainId] ;
  /// [object] porte l'ID de l'entrée du catalogue.
  Future<void> updateDomainModelObject(
    String domainId,
    BusinessObjectSpec object,
  ) {
    final contracts = _domainContractsOf(domainId);
    if (contracts == null) {
      throw StateError('Le domaine sélectionné n’existe plus.');
    }
    return updateDomainContracts(
      domainId,
      contracts.withModel(object.id, object: object),
    );
  }

  /// Enregistre la spécification de la couche Domain (Architecture Hexagonale)
  /// de l'entrée [entryId] du domaine [domainId].
  Future<void> updateDomainModelLayer(
    String domainId,
    String entryId,
    HexagonalDomainLayerSpec layer,
  ) {
    final contracts = _domainContractsOf(domainId);
    if (contracts == null || contracts.entryById(entryId) == null) {
      throw StateError('Le modèle sélectionné n’existe plus.');
    }
    return updateDomainContracts(
      domainId,
      contracts.withDomainLayer(entryId, layer: layer),
    );
  }

  /// Enregistre les règles de gestion (`RG-xxx`) rattachées à l'entrée
  /// [entryId] du domaine [domainId].
  Future<void> updateDomainModelBusinessRules(
    String domainId,
    String entryId,
    List<BusinessRuleSpec> rules,
  ) {
    final contracts = _domainContractsOf(domainId);
    if (contracts == null || contracts.entryById(entryId) == null) {
      throw StateError('Le modèle sélectionné n’existe plus.');
    }
    return updateDomainContracts(
      domainId,
      contracts.withBusinessRules(entryId, rules),
    );
  }

  Future<bool> _updateDomainLayerChat(
    String domainId,
    String entryId,
    List<SpecChatMessage> Function(List<SpecChatMessage> chat) update,
  ) async {
    final contracts = _domainContractsOf(domainId);
    if (contracts?.entryById(entryId) == null) return false;
    await updateDomainContracts(
      domainId,
      contracts!.withDomainLayer(
        entryId,
        chat: update(contracts.domainLayerChats[entryId] ?? const []),
      ),
      recordUndo: false,
    );
    return true;
  }

  /// Remplace l'historique du chat d'un modèle ; `false` si l'entrée a disparu.
  Future<bool> _updateDomainModelChat(
    String domainId,
    String entryId,
    List<SpecChatMessage> Function(List<SpecChatMessage> chat) update,
  ) async {
    final contracts = _domainContractsOf(domainId);
    if (contracts?.entryById(entryId) == null) return false;
    await updateDomainContracts(
      domainId,
      contracts!.withModel(
        entryId,
        chat: update(contracts.chats[entryId] ?? const []),
      ),
      recordUndo: false,
    );
    return true;
  }

  /// Envoie un message à l'agent IA du modèle [entryId] du domaine [domainId] ;
  /// [requestsMoreQuestions] demande des questions complémentaires (« + Questions »).
  Future<void> sendDomainModelMessage(
    String domainId,
    String entryId,
    String text, {
    bool requestsMoreQuestions = false,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
  }) async {
    if (_isSending) return;
    final trimmed = text.trim();
    if (trimmed.isEmpty && !requestsMoreQuestions && attachments.isEmpty) {
      return;
    }
    final effectiveText = trimmed.isNotEmpty
        ? trimmed
        : (requestsMoreQuestions
              ? 'Pose-moi des questions complémentaires pour approfondir ce modèle.'
              : 'Analyse les pièces jointes et propose les attributs du modèle.');
    await _runDomainModelTurn(
      domainId,
      entryId,
      userDisplayText: effectiveText,
      promptInput: effectiveText,
      attachments: attachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: requestsMoreQuestions,
    );
  }

  /// Soumet les réponses d'un questionnaire du chat d'un modèle de domaine ;
  /// [askMore] enchaîne sur des questions complémentaires.
  Future<void> submitDomainModelAskUserAnswers(
    String domainId,
    String entryId,
    String messageId,
    Map<String, Object?> answers, {
    bool usedDefaults = false,
    bool askMore = false,
  }) async {
    if (_isSending) return;
    final target = domainModelChat(
      domainId,
      entryId,
    ).where((m) => m.id == messageId).firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final summary =
        'Réponses enregistrées :\n${askUser.formatDisplaySummary(answers, usedDefaults: usedDefaults)}';
    await _runDomainModelTurn(
      domainId,
      entryId,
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

  /// Ignore un questionnaire du chat d'un modèle en appliquant les valeurs par défaut.
  Future<void> skipDomainModelAskUser(
    String domainId,
    String entryId,
    String messageId,
  ) async {
    if (_isSending) return;
    final target = domainModelChat(
      domainId,
      entryId,
    ).where((m) => m.id == messageId).firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final defaults = askUser.defaultAnswers();
    await _runDomainModelTurn(
      domainId,
      entryId,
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

  /// Relance le dernier tour en erreur du chat d'un modèle de domaine.
  Future<void> retryLastDomainModelTurn(String domainId, String entryId) async {
    if (_isSending) return;
    final lastUser = domainModelChat(domainId, entryId).lastWhere(
      (m) => m.isUser,
      orElse: () => SpecChatMessage(
        id: '',
        isUser: true,
        text: 'La tentative précédente a échoué. Corrige le format JSON et mets à jour le modèle.',
      ),
    );
    await _runDomainModelTurn(
      domainId,
      entryId,
      userDisplayText: 'Reprise de la génération suite à erreur…',
      promptInput:
          '${(lastUser.promptText ?? lastUser.text).trim()}\n\nNOTE DE REPRISE : corrige l’erreur précédente et renvoie strictement un JSON valide.',
      attachments: lastUser.attachments,
      afterAskUserReply: false,
    );
  }

  /// Efface l'historique du chat IA d'un modèle de domaine.
  Future<void> clearDomainModelChat(String domainId, String entryId) async {
    if (_refusePageEdit()) return;
    if (_isSending) return;
    _lastSentAiContexts.remove(_domainModelContextKey(domainId, entryId));
    await _updateDomainModelChat(domainId, entryId, (_) => const []);
  }

  /// Tour IA sur le détail d'un modèle, avec les mêmes mécanismes que l'étape
  /// Objets métier (outils, traces, scope sélectionné, reprises automatiques)
  /// appliqués au projet temporaire de la fiche. Le document est relu à
  /// chaque écriture : une saisie DSL pendant la réponse n'est pas écrasée,
  /// et une entrée supprimée entre-temps termine le tour sans rien enregistrer.
  Future<void> _runDomainModelTurn(
    String domainId,
    String entryId, {
    required String userDisplayText,
    required String promptInput,
    required bool afterAskUserReply,
    bool forceFollowUpQuestions = false,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    SpecChatMessage? answered,
  }) async {
    if (_refusePageEdit()) return;
    final contracts = _domainContractsOf(domainId);
    final entry = contracts?.entryById(entryId);
    if (contracts == null || entry == null) return;
    final domainName = _domainCatalog.domains
        .firstWhere((d) => d.id == domainId)
        .name;

    SpecForgeProject? readModelProject() {
      final current = _domainContractsOf(domainId);
      final currentEntry = current?.entryById(entryId);
      if (current == null || currentEntry == null) return null;
      return DomainModelAiAgent.modelProject(
        current,
        currentEntry,
        domainId: domainId,
        modelPreferences: _modelPreferences,
      );
    }

    String buildPrompt(
      DomainContracts document,
      JsonNode target, {
      required bool afterReply,
    }) => DomainModelAiAgent.buildTurnPrompt(
      domainName: domainName,
      domainId: domainId,
      contracts: document,
      entry: target,
      history: document.chats[entryId] ?? const <SpecChatMessage>[],
      userInput: promptInput,
      modelPreferences: _modelPreferences,
      questioningLevel: _questioningLevel,
      afterAskUserReply: afterReply,
      forceFollowUpQuestions: forceFollowUpQuestions,
      companyGlossary: _companyGlossary,
      glossaryGovernance: _glossaryGovernance,
      adrCatalog: _adrCatalog,
      domainCatalog: _domainCatalog,
      valueObjects: _domainCatalog.resolvedValueObjectsForDomain(domainId),
      focusedAttributePath: domainModelAttributePath(domainId, entryId),
      filter: domainModelFilter(domainId, entryId),
    );

    var currentPrompt = buildPrompt(
      contracts,
      entry,
      afterReply: afterAskUserReply,
    );
    final userMessage = SpecChatMessage(
      id: 'dmmsg_${shortid.generate()}',
      isUser: true,
      text: userDisplayText,
      promptText: promptInput,
      attachments: attachments,
      requestsMoreQuestions: forceFollowUpQuestions,
    );
    final turnToolTraces = <VibeToolTrace>[];
    final priorCauses = <String>[];
    Future<bool> append(SpecChatMessage message) =>
        _updateDomainModelChat(domainId, entryId, (chat) => [...chat, message]);

    final registry =
        _customToolRegistry ??
        SpecForgeToolRegistry.build(
          readProject: readModelProject,
          readCompanyGlossary: () => _companyGlossary,
          readGlossaryGovernance: () => _glossaryGovernance,
          readDomainCatalog: () => _domainCatalog,
          readModelPreferences: () => _modelPreferences,
          readAdrCatalog: () => _adrCatalog,
          readRunCatalog: () => _runCatalog,
          readBuildCatalog: () => requestsCatalogFor(RequestsBacklogScope.build),
          readWorkshopCollabIndex: () => _workshopCollabIndex,
          readWorkshopCollabCache: () => _workshopCollabSessionsCache,
          onUpdateProject: (updated) async {
            final object = updated.businessObjects
                .where((o) => o.id == entryId)
                .firstOrNull;
            if (object != null) {
              await updateDomainModelObject(domainId, object);
            }
          },
          onNavigateStage: (_) async {},
          onFocusObject: (objectId) {
            if (objectId == entryId) {
              focusDomainModelAttribute(domainId, entryId, const []);
            }
          },
          onFocusSelection: ({objectId, attributePath = const <String>[]}) {
            if (objectId == entryId) {
              focusDomainModelAttribute(domainId, entryId, attributePath);
            }
          },
          onFilterBusinessObjects: (query) =>
              setDomainModelFilter(domainId, entryId, query),
          toolNames: DomainModelAiAgent.toolNames,
          coherenceIssueFilter: DomainModelAiAgent.coherenceIssueFilterFor(
            entryId,
          ),
        );

    _isSending = true;
    _sendingDomainModelKey = '$domainId/$entryId';
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingStage = null;
    _streamingMessage = null;
    _streamingStatus = 'Analyse du modèle ${entry.name}…';
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();

    try {
      await _runDomainCatalogUndoBatch(() async {
      final started = await _updateDomainModelChat(
        domainId,
        entryId,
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
            patchStatus: 'Mise à jour des attributs…',
            systemInstructionOverride: DomainModelAiAgent.systemInstruction,
            staticGuideOverride: DomainModelAiAgent.staticGuide,
            contextScopeKey: _domainModelContextKey(domainId, entryId),
            contextTitle: 'Assistant IA · ${entry.name}',
          );
          final traces = List<VibeToolTrace>.unmodifiable(turnToolTraces);
          if (response == null) {
            final partial = parser.snapshot().message?.trim() ?? '';
            await append(
              SpecChatMessage(
                id: 'dmmsg_${shortid.generate()}',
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

          final current = _domainContractsOf(domainId);
          final currentEntry = current?.entryById(entryId);
          if (current == null || currentEntry == null) return;
          var next = current;
          var patchSummary = '';
          final patch = response.specPatch;
          if (patch != null && patch.isNotEmpty) {
            final applied = DomainModelAiAgent.applyPatch(
              current.objectFor(currentEntry),
              patch,
              referenceTargets: current.referenceTargetsOf(currentEntry),
              valueObjects: _domainCatalog.valueObjectsForDomain(domainId),
            );
            final appliedRules = DomainModelAiAgent.applyBusinessRulesPatch(
              current.businessRulesFor(currentEntry),
              patch,
              objectId: entryId,
            );
            final parts = <String>[
              if (applied.summary.isNotEmpty) applied.summary,
              if (appliedRules.summary.isNotEmpty) appliedRules.summary,
            ];
            if (applied.summary.isNotEmpty) {
              next = next.withModel(entryId, object: applied.object);
            }
            if (appliedRules.summary.isNotEmpty) {
              next = next.withBusinessRules(entryId, appliedRules.rules);
            }
            patchSummary = parts.join(', ');
          }
          final assistantMessage = SpecChatMessage(
            id: 'dmmsg_${shortid.generate()}',
            isUser: false,
            usage: _consumeActiveTurnUsage(),
            text: response.message,
            toolTraces: traces,
            askUser: response.askUser,
            appliedPatchSummary: patchSummary,
          );
          await updateDomainContracts(
            domainId,
            next.withModel(
              entryId,
              chat: [...?next.chats[entryId], assistantMessage],
            ),
          );
          return;
        } catch (error, stack) {
          final cause = _describeErrorCause(error);
          priorCauses.add(
            'Tentative ${attempt + 1} (${error.runtimeType}) : $cause',
          );
          saveError(
            '[SpecForge Modèle IA] Tentative ${attempt + 1}/${SpecForgeController.maxRecoveryAttempts} : $cause',
            stack,
          );
          final isValidationError =
              error is FormatException ||
              error is ArgumentError ||
              error is StateError;
          final document = _domainContractsOf(domainId);
          final target = document?.entryById(entryId);
          final project = readModelProject();
          if (attempt < SpecForgeController.maxRecoveryAttempts - 1 &&
              isValidationError &&
              document != null &&
              target != null &&
              project != null) {
            currentPrompt = SpecDeltaRecovery.buildDeltaRetryPrompt(
              refreshedTurnPrompt: buildPrompt(
                document,
                target,
                afterReply: afterAskUserReply,
              ),
              priorCauses: priorCauses,
              salvage: SpecSalvageOutcome.none(
                project,
                wasTruncated: parsedResponse == null,
              ),
              rawFailedResponse: parser.rawText,
            );
            continue;
          }
          _lastError = cause;
          await append(
            SpecChatMessage(
              id: 'dmmsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text:
                  'Erreur lors de l’appel à l’assistant du modèle '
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
      _sendingDomainModelKey = null;
      _sendingStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }

  /// Envoie un message à l'agent IA de la couche Domain de l'entrée [entryId] du domaine [domainId].
  Future<void> sendDomainLayerMessage(
    String domainId,
    String entryId,
    String text, {
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    bool requestsMoreQuestions = false,
  }) async {
    if (_isSending) return;
    final trimmed = text.trim();
    if (trimmed.isEmpty && attachments.isEmpty && !requestsMoreQuestions) {
      return;
    }
    final activeTab = domainLayerActiveTab(domainId, entryId);
    final effectiveText = trimmed.isNotEmpty
        ? trimmed
        : (requestsMoreQuestions
              ? 'Pose-moi des questions complémentaires pour affiner la couche Domain (${activeTab.label}).'
              : 'Analyse les pièces jointes et propose les éléments de la couche Domain.');
    await _runDomainLayerTurn(
      domainId,
      entryId,
      userDisplayText: effectiveText,
      promptInput: effectiveText,
      attachments: attachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: requestsMoreQuestions,
    );
  }

  /// Soumet les réponses d'un questionnaire du chat de la couche Domain.
  Future<void> submitDomainLayerAskUserAnswers(
    String domainId,
    String entryId,
    String messageId,
    Map<String, Object?> answers, {
    bool usedDefaults = false,
    bool askMore = false,
  }) async {
    if (_isSending) return;
    final target = domainLayerChat(
      domainId,
      entryId,
    ).where((m) => m.id == messageId).firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final summary =
        'Réponses enregistrées :\n${askUser.formatDisplaySummary(answers, usedDefaults: usedDefaults)}';
    await _runDomainLayerTurn(
      domainId,
      entryId,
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

  /// Ignore un questionnaire du chat de la couche Domain en appliquant les valeurs par défaut.
  Future<void> skipDomainLayerAskUser(
    String domainId,
    String entryId,
    String messageId,
  ) async {
    if (_isSending) return;
    final target = domainLayerChat(
      domainId,
      entryId,
    ).where((m) => m.id == messageId).firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final defaults = askUser.defaultAnswers();
    await _runDomainLayerTurn(
      domainId,
      entryId,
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

  /// Relance le dernier tour en erreur du chat de la couche Domain.
  Future<void> retryLastDomainLayerTurn(String domainId, String entryId) async {
    if (_isSending) return;
    final lastUser = domainLayerChat(domainId, entryId).lastWhere(
      (m) => m.isUser,
      orElse: () => SpecChatMessage(
        id: '',
        isUser: true,
        text: 'La tentative précédente a échoué. Corrige le format JSON et mets à jour la couche Domain.',
      ),
    );
    await _runDomainLayerTurn(
      domainId,
      entryId,
      userDisplayText: 'Reprise de la génération suite à erreur…',
      promptInput:
          '${(lastUser.promptText ?? lastUser.text).trim()}\n\nNOTE DE REPRISE : corrige l’erreur précédente et renvoie strictement un JSON valide.',
      attachments: lastUser.attachments,
      afterAskUserReply: false,
    );
  }

  /// Efface l'historique du chat IA de la couche Domain d'un modèle.
  Future<void> clearDomainLayerChat(String domainId, String entryId) async {
    if (_refusePageEdit()) return;
    if (_isSending) return;
    _lastSentAiContexts.remove(_domainLayerContextKey(domainId, entryId));
    await _updateDomainLayerChat(domainId, entryId, (_) => const []);
  }

  Future<void> _runDomainLayerTurn(
    String domainId,
    String entryId, {
    required String userDisplayText,
    required String promptInput,
    required bool afterAskUserReply,
    bool forceFollowUpQuestions = false,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    SpecChatMessage? answered,
  }) async {
    if (_refusePageEdit()) return;
    final contracts = _domainContractsOf(domainId);
    final entry = contracts?.entryById(entryId);
    if (contracts == null || entry == null) return;
    final domainName = _domainCatalog.domains
        .firstWhere((d) => d.id == domainId)
        .name;

    SpecForgeProject? readModelProject() {
      final current = _domainContractsOf(domainId);
      final currentEntry = current?.entryById(entryId);
      if (current == null || currentEntry == null) return null;
      return DomainModelAiAgent.modelProject(
        current,
        currentEntry,
        domainId: domainId,
        modelPreferences: _modelPreferences,
      );
    }

    String buildPrompt(
      DomainContracts document,
      JsonNode target, {
      required bool afterReply,
    }) => DomainLayerAiAgent.buildTurnPrompt(
      domainName: domainName,
      contracts: document,
      entry: target,
      activeTab: domainLayerActiveTab(domainId, entryId),
      history: document.domainLayerChats[entryId] ?? const <SpecChatMessage>[],
      userInput: promptInput,
      modelPreferences: _modelPreferences,
      questioningLevel: _questioningLevel,
      afterAskUserReply: afterReply,
      forceFollowUpQuestions: forceFollowUpQuestions,
      domainId: domainId,
      companyGlossary: _companyGlossary,
      adrCatalog: _adrCatalog,
      domainCatalog: _domainCatalog,
    );

    var currentPrompt = buildPrompt(
      contracts,
      entry,
      afterReply: afterAskUserReply,
    );
    final userMessage = SpecChatMessage(
      id: 'dlmsg_${shortid.generate()}',
      isUser: true,
      text: userDisplayText,
      promptText: promptInput,
      attachments: attachments,
      requestsMoreQuestions: forceFollowUpQuestions,
    );
    final turnToolTraces = <VibeToolTrace>[];
    final priorCauses = <String>[];
    Future<bool> append(SpecChatMessage message) =>
        _updateDomainLayerChat(domainId, entryId, (chat) => [...chat, message]);

    final registry =
        _customToolRegistry ??
        SpecForgeToolRegistry.build(
          readProject: readModelProject,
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
          toolNames: DomainLayerAiAgent.toolNames,
        );

    _isSending = true;
    _sendingDomainLayerKey = '$domainId/$entryId';
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingStage = null;
    _streamingMessage = null;
    _streamingStatus = 'Conception de la couche Domain (${entry.name})…';
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();

    try {
      await _runDomainCatalogUndoBatch(() async {
      final started = await _updateDomainLayerChat(
        domainId,
        entryId,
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
            stage: SpecForgeStage.businessRules,
            prompt: currentPrompt,
            attachments: attachments,
            registry: registry,
            toolTraces: turnToolTraces,
            patchStatus: 'Mise à jour de la couche Domain…',
            systemInstructionOverride: DomainLayerAiAgent.systemInstruction,
            staticGuideOverride: DomainLayerAiAgent.staticGuide,
            contextScopeKey: _domainLayerContextKey(domainId, entryId),
            contextTitle: 'Architecte Domain · ${entry.name}',
          );
          final traces = List<VibeToolTrace>.unmodifiable(turnToolTraces);
          if (response == null) {
            final partial = parser.snapshot().message?.trim() ?? '';
            await append(
              SpecChatMessage(
                id: 'dlmsg_${shortid.generate()}',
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

          final current = _domainContractsOf(domainId);
          final currentEntry = current?.entryById(entryId);
          if (current == null || currentEntry == null) return;
          var next = current;
          var patchSummary = '';
          final patch = response.specPatch;
          if (patch != null && patch.isNotEmpty) {
            final applied = DomainLayerAiAgent.applyPatch(
              current.domainLayerFor(currentEntry),
              patch,
              modelObject: current.objectFor(currentEntry),
            );
            if (applied.summary.isNotEmpty) {
              next = next.withDomainLayer(entryId, layer: applied.layer);
              patchSummary = applied.summary;
            }
          }
          final assistantMessage = SpecChatMessage(
            id: 'dlmsg_${shortid.generate()}',
            isUser: false,
            usage: _consumeActiveTurnUsage(),
            text: response.message,
            toolTraces: traces,
            askUser: response.askUser,
            appliedPatchSummary: patchSummary,
          );
          await updateDomainContracts(
            domainId,
            next.withDomainLayer(
              entryId,
              chat: [...?next.domainLayerChats[entryId], assistantMessage],
            ),
          );
          return;
        } catch (error, stack) {
          final cause = _describeErrorCause(error);
          priorCauses.add(
            'Tentative ${attempt + 1} (${error.runtimeType}) : $cause',
          );
          saveError(
            '[SpecForge Domain Layer IA] Tentative ${attempt + 1}/${SpecForgeController.maxRecoveryAttempts} : $cause',
            stack,
          );
          final isValidationError =
              error is FormatException ||
              error is ArgumentError ||
              error is StateError;
          final document = _domainContractsOf(domainId);
          final target = document?.entryById(entryId);
          final project = readModelProject();
          if (attempt < SpecForgeController.maxRecoveryAttempts - 1 &&
              isValidationError &&
              document != null &&
              target != null &&
              project != null) {
            currentPrompt = SpecDeltaRecovery.buildDeltaRetryPrompt(
              refreshedTurnPrompt: buildPrompt(
                document,
                target,
                afterReply: afterAskUserReply,
              ),
              priorCauses: priorCauses,
              salvage: SpecSalvageOutcome.none(
                project,
                wasTruncated: parsedResponse == null,
              ),
              rawFailedResponse: parser.rawText,
            );
            continue;
          }
          _lastError = cause;
          await append(
            SpecChatMessage(
              id: 'dlmsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text:
                  'Erreur lors de l’appel à l’assistant Couche Domain '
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
      _sendingDomainLayerKey = null;
      _sendingStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }

  // ---------------------------------------------------------------------------
  // Chat IA « Gestion des domaines applicatifs »
  // ---------------------------------------------------------------------------

  /// Historique du chat IA dédié à la gestion et refonte des domaines applicatifs.
  List<SpecChatMessage> get domainManagementChatMessages =>
      _domainCatalog.domainsChat;

  /// Vrai lorsqu'un tour IA de l'atelier « Gestion des domaines applicatifs » est en cours.
  bool get isSendingDomainManagementChat =>
      _isSending && _sendingDomainManagementChat;

  Future<void> _setDomainManagementChatMessages(
    List<SpecChatMessage> next,
  ) async {
    await updateDomainCatalog(
      _domainCatalog.copyWith(
        domainsChat: List<SpecChatMessage>.unmodifiable(next),
        updatedAt: DateTime.now().toUtc(),
      ),
      recordUndo: false,
    );
  }

  /// Envoie un message à l'Architecte IA des domaines applicatifs.
  Future<void> sendDomainManagementMessage(
    String text, {
    String? selectedDomainId,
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
              ? 'Pose-moi des questions complémentaires pour affiner le découpage et la gouvernance des domaines applicatifs.'
              : 'Analyse les pièces jointes et propose une restructuration des domaines applicatifs.');
    await _runDomainManagementTurn(
      userDisplayText: effectiveText,
      promptInput: effectiveText,
      selectedDomainId: selectedDomainId,
      attachments: attachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: requestsMoreQuestions,
    );
  }

  /// Soumet les réponses d'un questionnaire du chat « Gestion des domaines applicatifs ».
  Future<void> submitDomainManagementAskUserAnswers(
    String messageId,
    Map<String, Object?> answers, {
    String? selectedDomainId,
    bool usedDefaults = false,
    bool askMore = false,
  }) async {
    if (_isSending) return;
    final target = domainManagementChatMessages
        .where((m) => m.id == messageId)
        .firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final summary =
        'Réponses enregistrées :\n${askUser.formatDisplaySummary(answers, usedDefaults: usedDefaults)}';
    await _runDomainManagementTurn(
      userDisplayText: askMore
          ? '$summary\n(+ questions complémentaires demandées)'
          : summary,
      promptInput: _buildAskUserPromptInput(summary, answers),
      selectedDomainId: selectedDomainId,
      afterAskUserReply: !askMore,
      forceFollowUpQuestions: askMore,
      answered: target.copyWith(
        askUserAnswers: answers,
        askUserUsedDefaults: usedDefaults,
        askUserRequestedMore: askMore,
      ),
    );
  }

  /// Ignore un questionnaire du chat « Gestion des domaines applicatifs » avec les valeurs par défaut.
  Future<void> skipDomainManagementAskUser(
    String messageId, {
    String? selectedDomainId,
  }) async {
    if (_isSending) return;
    final target = domainManagementChatMessages
        .where((m) => m.id == messageId)
        .firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final defaults = askUser.defaultAnswers();
    await _runDomainManagementTurn(
      userDisplayText: 'Valeurs par défaut appliquées.',
      promptInput:
          'Valeurs par défaut retenues :\n${askUser.formatDisplaySummary(defaults, usedDefaults: true)}',
      selectedDomainId: selectedDomainId,
      afterAskUserReply: true,
      answered: target.copyWith(
        askUserAnswers: defaults,
        askUserUsedDefaults: true,
        askUserDismissed: true,
      ),
    );
  }

  /// Relance le dernier tour en erreur du chat « Gestion des domaines applicatifs ».
  Future<void> retryLastDomainManagementTurn({
    String? selectedDomainId,
  }) async {
    if (_isSending) return;
    final lastUser = domainManagementChatMessages.lastWhere(
      (m) => m.isUser,
      orElse: () => SpecChatMessage(
        id: '',
        isUser: true,
        text: 'La tentative précédente a échoué. Corrige le format JSON et mets à jour les domaines applicatifs.',
      ),
    );
    await _runDomainManagementTurn(
      userDisplayText: 'Reprise de la génération suite à erreur…',
      promptInput:
          '${(lastUser.promptText ?? lastUser.text).trim()}\n\nNOTE DE REPRISE : corrige l’erreur précédente et renvoie strictement un JSON valide.',
      selectedDomainId: selectedDomainId,
      attachments: lastUser.attachments,
      afterAskUserReply: false,
    );
  }

  /// Efface l'historique du chat IA « Gestion des domaines applicatifs ».
  Future<void> clearDomainManagementChat() async {
    if (_refusePageEdit()) return;
    if (_isSending) return;
    _lastSentAiContexts.remove(_domainManagementContextKey);
    await _setDomainManagementChatMessages(const <SpecChatMessage>[]);
  }

  Future<void> _runDomainManagementTurn({
    required String userDisplayText,
    required String promptInput,
    required bool afterAskUserReply,
    String? selectedDomainId,
    bool forceFollowUpQuestions = false,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    SpecChatMessage? answered,
  }) async {
    if (_refusePageEdit()) return;
    String buildPrompt({required bool afterReply}) =>
        DomainManagementAiAgent.buildTurnPrompt(
          catalog: _domainCatalog,
          history: domainManagementChatMessages,
          userInput: promptInput,
          questioningLevel: _questioningLevel,
          afterAskUserReply: afterReply,
          selectedDomainId: selectedDomainId,
          forceFollowUpQuestions: forceFollowUpQuestions,
          activeProject: _project,
          companyGlossary: _companyGlossary,
          adrCatalog: _adrCatalog,
        );

    var currentPrompt = buildPrompt(afterReply: afterAskUserReply);
    final userMessage = SpecChatMessage(
      id: 'dommsg_${shortid.generate()}',
      isUser: true,
      text: userDisplayText,
      promptText: promptInput,
      attachments: attachments,
      requestsMoreQuestions: forceFollowUpQuestions,
    );
    final turnToolTraces = <VibeToolTrace>[];
    final priorCauses = <String>[];
    Future<void> append(SpecChatMessage message) =>
        _setDomainManagementChatMessages([
          ...domainManagementChatMessages,
          message,
        ]);

    final activeTools = _project != null
        ? DomainManagementAiAgent.toolNames
        : DomainManagementAiAgent.workspaceToolNames;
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
    _sendingDomainManagementChat = true;
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingStage = null;
    _streamingMessage = null;
    _streamingStatus = 'Analyse des domaines applicatifs…';
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();

    try {
      await _runDomainCatalogUndoBatch(() async {
      await _setDomainManagementChatMessages([
        for (final message in domainManagementChatMessages)
          if (message.id == answered?.id) answered! else message,
        userMessage,
      ]);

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
            stage: SpecForgeStage.specifications,
            prompt: currentPrompt,
            attachments: attachments,
            registry: registry,
            toolTraces: turnToolTraces,
            patchStatus: 'Mise à jour des domaines applicatifs…',
            systemInstructionOverride:
                DomainManagementAiAgent.systemInstruction,
            staticGuideOverride: DomainManagementAiAgent.staticGuide,
            allowedToolNames: activeTools,
            contextScopeKey: _domainManagementContextKey,
            contextTitle: 'Architecte Domaines Applicatifs',
          );
          final traces = List<VibeToolTrace>.unmodifiable(turnToolTraces);
          if (response == null) {
            final partial = parser.snapshot().message?.trim() ?? '';
            await append(
              SpecChatMessage(
                id: 'dommsg_${shortid.generate()}',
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
            final applied = DomainManagementAiAgent.applyPatch(
              nextCatalog,
              patch: patch,
              selectedDomainId: selectedDomainId,
            );
            nextCatalog = applied.catalog;
            patchSummary = applied.summary;
          }
          final assistantMessage = SpecChatMessage(
            id: 'dommsg_${shortid.generate()}',
            isUser: false,
            usage: _consumeActiveTurnUsage(),
            text: response.message,
            toolTraces: traces,
            askUser: response.askUser,
            appliedPatchSummary: patchSummary,
          );
          await updateDomainCatalog(
            nextCatalog.copyWith(
              domainsChat: [
                ...nextCatalog.domainsChat,
                assistantMessage,
              ],
              updatedAt: DateTime.now().toUtc(),
            ),
          );
          return;
        } catch (error, stack) {
          final cause = _describeErrorCause(error);
          priorCauses.add(
            'Tentative ${attempt + 1} (${error.runtimeType}) : $cause',
          );
          saveError(
            '[SpecForge Domaines IA] Tentative ${attempt + 1}/${SpecForgeController.maxRecoveryAttempts} : $cause',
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
                  idea: 'Domaines applicatifs',
                  name: 'Domaines applicatifs',
                  id: 'domains_retry',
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
              id: 'dommsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text:
                  'Erreur lors de l’appel à l’assistant Domaines applicatifs '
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
      _sendingDomainManagementChat = false;
      _sendingStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }

  // ---------------------------------------------------------------------------
  // Chat IA du catalogue « Modèles & Contrats » (niveau 0 d'un domaine)
  // ---------------------------------------------------------------------------

  /// Historique du chat IA du catalogue « Modèles & Contrats » de [domainId].
  List<SpecChatMessage> domainContractsChat(String domainId) =>
      _domainContractsOf(domainId)?.catalogChatMessages ??
      const <SpecChatMessage>[];

  /// Vrai lorsqu'un tour IA du catalogue « Modèles & Contrats » est en cours pour [domainId].
  bool isSendingDomainContracts(String domainId) =>
      _isSending && _sendingDomainContractsDomainId == domainId;

  Future<void> _setDomainContractsChatMessages(
    String domainId,
    List<SpecChatMessage> messages,
  ) async {
    final current = _domainContractsOf(domainId) ?? DomainContracts.empty;
    await updateDomainContracts(
      domainId,
      current.withCatalogChatMessages(messages),
      recordUndo: false,
    );
  }

  /// Met à jour directement en masse ou de façon ciblée les états (et
  /// optionnellement la version / le service backend) des contrats de [domainId].
  Future<DomainContractsStateUpdateResult> bulkUpdateDomainContractStates(
    String domainId, {
    List<String> contractRefs = const <String>[],
    String? matchGroup,
    String? matchType,
    Object? matchService,
    bool hasMatchService = false,
    bool applyToAll = false,
    Map<ContractStage, ContractStatus> states =
        const <ContractStage, ContractStatus>{},
    String? version,
    Object? serviceRef,
    bool hasServiceUpdate = false,
  }) async {
    final domain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    if (domain == null) {
      throw StateError('Le domaine sélectionné n’existe plus.');
    }
    final current = domain.contracts ?? DomainContracts.empty;
    final result = DomainContractsAiAgent.applyStateUpdates(
      current,
      contractRefs: contractRefs,
      matchGroup: matchGroup,
      matchType: matchType,
      matchService: matchService,
      hasMatchService: hasMatchService,
      applyToAll: applyToAll,
      states: states,
      version: version,
      serviceRef: serviceRef,
      hasServiceUpdate: hasServiceUpdate,
      backendServices: _domainCatalog.backendServicesForDomain(domainId),
    );
    if (result.hasChanges) {
      await updateDomainContracts(domainId, result.document);
    }
    return result;
  }

  /// Envoie un message au chat IA du catalogue « Modèles & Contrats » de [domainId].
  Future<void> sendDomainContractsMessage(
    String domainId,
    String text, {
    String? selectedServiceId,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    bool requestsMoreQuestions = false,
    String Function(String)? applyFocus,
  }) async {
    if (_isSending) return;
    final trimmed = text.trim();
    if (trimmed.isEmpty && attachments.isEmpty && !requestsMoreQuestions) {
      return;
    }
    final effectiveText = trimmed.isNotEmpty
        ? trimmed
        : (requestsMoreQuestions
              ? 'Pose-moi des questions complémentaires pour affiner le catalogue Modèles & Contrats et leurs états.'
              : 'Analyse les pièces jointes et mets à jour le catalogue Modèles & Contrats.');
    await _runDomainContractsTurn(
      domainId: domainId,
      userDisplayText: effectiveText,
      promptInput: applyFocus?.call(effectiveText) ?? effectiveText,
      selectedServiceId: selectedServiceId,
      attachments: attachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: requestsMoreQuestions,
    );
  }

  /// Soumet les réponses d'un questionnaire du chat « Modèles & Contrats ».
  Future<void> submitDomainContractsAskUserAnswers(
    String domainId,
    String messageId,
    Map<String, Object?> answers, {
    String? selectedServiceId,
    bool usedDefaults = false,
    bool askMore = false,
    String Function(String)? applyFocus,
  }) async {
    if (_isSending) return;
    final target = domainContractsChat(domainId)
        .where((m) => m.id == messageId)
        .firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final summary =
        'Réponses enregistrées :\n${askUser.formatDisplaySummary(answers, usedDefaults: usedDefaults)}';
    final prompt = _buildAskUserPromptInput(summary, answers);
    await _runDomainContractsTurn(
      domainId: domainId,
      userDisplayText: askMore
          ? '$summary\n(+ questions complémentaires demandées)'
          : summary,
      promptInput: applyFocus?.call(prompt) ?? prompt,
      selectedServiceId: selectedServiceId,
      afterAskUserReply: !askMore,
      forceFollowUpQuestions: askMore,
      answered: target.copyWith(
        askUserAnswers: answers,
        askUserUsedDefaults: usedDefaults,
        askUserRequestedMore: askMore,
      ),
    );
  }

  /// Ignore un questionnaire du chat « Modèles & Contrats » avec les valeurs par défaut.
  Future<void> skipDomainContractsAskUser(
    String domainId,
    String messageId, {
    String? selectedServiceId,
    String Function(String)? applyFocus,
  }) async {
    if (_isSending) return;
    final target = domainContractsChat(domainId)
        .where((m) => m.id == messageId)
        .firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final defaults = askUser.defaultAnswers();
    final prompt =
        'Valeurs par défaut retenues :\n${askUser.formatDisplaySummary(defaults, usedDefaults: true)}';
    await _runDomainContractsTurn(
      domainId: domainId,
      userDisplayText: 'Valeurs par défaut appliquées.',
      promptInput: applyFocus?.call(prompt) ?? prompt,
      selectedServiceId: selectedServiceId,
      afterAskUserReply: true,
      answered: target.copyWith(
        askUserAnswers: defaults,
        askUserUsedDefaults: true,
        askUserDismissed: true,
      ),
    );
  }

  /// Relance le dernier tour en erreur du chat « Modèles & Contrats ».
  Future<void> retryLastDomainContractsTurn(
    String domainId, {
    String? selectedServiceId,
  }) async {
    if (_isSending) return;
    final lastUser = domainContractsChat(domainId).lastWhere(
      (m) => m.isUser,
      orElse: () => SpecChatMessage(
        id: '',
        isUser: true,
        text: 'La tentative précédente a échoué. Corrige le format JSON et mets à jour le catalogue Modèles & Contrats.',
      ),
    );
    await _runDomainContractsTurn(
      domainId: domainId,
      userDisplayText: 'Reprise de la génération suite à erreur…',
      promptInput:
          '${(lastUser.promptText ?? lastUser.text).trim()}\n\nNOTE DE REPRISE : corrige l’erreur précédente et renvoie strictement un JSON valide.',
      selectedServiceId: selectedServiceId,
      attachments: lastUser.attachments,
      afterAskUserReply: false,
    );
  }

  /// Efface l'historique du chat IA catalogue « Modèles & Contrats » de [domainId].
  Future<void> clearDomainContractsChat(String domainId) async {
    if (_refusePageEdit()) return;
    if (_isSending) return;
    _lastSentAiContexts.remove(_domainContractsContextKey(domainId));
    await _setDomainContractsChatMessages(domainId, const <SpecChatMessage>[]);
  }

  Future<void> _runDomainContractsTurn({
    required String domainId,
    required String userDisplayText,
    required String promptInput,
    required bool afterAskUserReply,
    String? selectedServiceId,
    bool forceFollowUpQuestions = false,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    SpecChatMessage? answered,
  }) async {
    if (_refusePageEdit()) return;
    FunctionalDomain? readDomain() => _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    final initialDomain = readDomain();
    if (initialDomain == null) return;

    String buildPrompt({required bool afterReply}) {
      final liveDomain = readDomain() ?? initialDomain;
      final driftReport = _project == null
          ? null
          : SpecDesignDriftAnalyzer.analyzeDomain(
              project: _project!,
              domain: liveDomain,
              catalog: _domainCatalog,
            );
      return DomainContractsAiAgent.buildTurnPrompt(
        domain: liveDomain,
        catalog: _domainCatalog,
        history: domainContractsChat(domainId),
        userInput: promptInput,
        modelPreferences: _modelPreferences,
        questioningLevel: _questioningLevel,
        afterAskUserReply: afterReply,
        selectedServiceId: selectedServiceId,
        forceFollowUpQuestions: forceFollowUpQuestions,
        activeProject: _project,
        companyGlossary: _companyGlossary,
        glossaryGovernance: _glossaryGovernance,
        adrCatalog: _adrCatalog,
        specDriftReport: driftReport,
      );
    }

    var currentPrompt = buildPrompt(afterReply: afterAskUserReply);
    final userMessage = SpecChatMessage(
      id: 'dcmsg_${shortid.generate()}',
      isUser: true,
      text: userDisplayText,
      promptText: promptInput,
      attachments: attachments,
      requestsMoreQuestions: forceFollowUpQuestions,
    );
    final turnToolTraces = <VibeToolTrace>[];
    final priorCauses = <String>[];
    Future<void> append(SpecChatMessage message) =>
        _setDomainContractsChatMessages(domainId, [
          ...domainContractsChat(domainId),
          message,
        ]);

    final activeTools = _project != null
        ? DomainContractsAiAgent.toolNames
        : DomainContractsAiAgent.workspaceToolNames;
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
          readActiveDesignDomainId: () => domainId,
          onUpdateDomainContracts: updateDomainContracts,
          onUpdateDomainCatalog: updateDomainCatalog,
          onUpdateProject: (_) async {},
          onNavigateStage: (_) async {},
          toolNames: activeTools,
        );

    _isSending = true;
    _sendingDomainContractsDomainId = domainId;
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingStage = null;
    _streamingMessage = null;
    _streamingStatus = 'Analyse du catalogue Modèles & Contrats…';
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();

    try {
      await _runDomainCatalogUndoBatch(() async {
      await _setDomainContractsChatMessages(domainId, [
        for (final message in domainContractsChat(domainId))
          if (message.id == answered?.id) answered! else message,
        userMessage,
      ]);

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
            patchStatus: 'Mise à jour du catalogue Modèles & Contrats…',
            systemInstructionOverride: DomainContractsAiAgent.systemInstruction,
            staticGuideOverride: DomainContractsAiAgent.staticGuide,
            allowedToolNames: activeTools,
            contextScopeKey: _domainContractsContextKey(domainId),
            contextTitle:
                'Architecte Modèles & Contrats · ${(readDomain() ?? initialDomain).name}',
          );
          final traces = List<VibeToolTrace>.unmodifiable(turnToolTraces);
          if (response == null) {
            final partial = parser.snapshot().message?.trim() ?? '';
            await append(
              SpecChatMessage(
                id: 'dcmsg_${shortid.generate()}',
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

          // Relire l'état le plus récent (les outils IA ont pu modifier les états).
          final liveDomain = readDomain() ?? initialDomain;
          var nextDoc = liveDomain.contracts ?? DomainContracts.empty;
          var patchSummary = '';
          final patch = response.specPatch;
          if (patch != null && patch.isNotEmpty) {
            final applied = DomainContractsAiAgent.applyPatch(
              nextDoc,
              patch: patch,
              backendServices: _domainCatalog.backendServicesForDomain(domainId),
              defaultServiceId: selectedServiceId,
              glossaryGovernance: _glossaryGovernance,
              domainId: liveDomain.id,
              domainName: liveDomain.name,
            );
            nextDoc = applied.document;
            patchSummary = applied.summary;
          }
          final assistantMessage = SpecChatMessage(
            id: 'dcmsg_${shortid.generate()}',
            isUser: false,
            usage: _consumeActiveTurnUsage(),
            text: response.message,
            toolTraces: traces,
            askUser: response.askUser,
            appliedPatchSummary: patchSummary,
          );
          await updateDomainContracts(
            domainId,
            nextDoc.withCatalogChatMessages([
              ...nextDoc.catalogChatMessages,
              assistantMessage,
            ]),
          );
          return;
        } catch (error, stack) {
          final cause = _describeErrorCause(error);
          priorCauses.add(
            'Tentative ${attempt + 1} (${error.runtimeType}) : $cause',
          );
          saveError(
            '[SpecForge Contrats IA] Tentative ${attempt + 1}/${SpecForgeController.maxRecoveryAttempts} : $cause',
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
                  idea: 'Modèles & Contrats',
                  name: initialDomain.name,
                  id: 'contracts_retry_$domainId',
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
              id: 'dcmsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text:
                  'Erreur lors de l’appel à l’assistant Modèles & Contrats '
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
      _sendingDomainContractsDomainId = null;
      _sendingStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }
}
