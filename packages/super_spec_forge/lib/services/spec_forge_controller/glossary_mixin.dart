part of '../spec_forge_controller.dart';

List<BusinessAttribute> _renameAttributeAtPath(
  List<BusinessAttribute> attrs,
  List<String> idPath,
  String newName, {
  required VoidCallback onRenamed,
}) {
  if (idPath.isEmpty) return attrs;
  final head = idPath.first;
  final tail = idPath.sublist(1);
  return <BusinessAttribute>[
    for (final attr in attrs)
      if (attr.id == head)
        tail.isEmpty
            ? () {
                onRenamed();
                return attr.copyWith(name: newName);
              }()
            : attr.copyWith(
                children: _renameAttributeAtPath(
                  attr.children,
                  tail,
                  newName,
                  onRenamed: onRenamed,
                ),
              )
      else
        attr,
  ];
}

String? _groupNameForContractEntry(DomainContracts contracts, String entryId) {
  for (final group in contracts.groups) {
    if (group.children.any((c) => c.id == entryId)) return group.name;
  }
  return null;
}

String? _renameContractEntryInDslSource(
  String source, {
  required String? groupName,
  required String oldName,
  required String newName,
}) {
  final lines = source.split('\n');
  String? currentGroup;
  var replaced = false;
  final entryPattern = RegExp('^(\\s+)${RegExp.escape(oldName)}(\\s*:.*)\$');
  final groupPattern = RegExp(r'^([A-Za-z_][A-Za-z0-9_-]*)\s*:\s*$');

  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    final rawNoCr = line.endsWith('\r')
        ? line.substring(0, line.length - 1)
        : line;
    final groupMatch = groupPattern.firstMatch(rawNoCr);
    if (groupMatch != null) {
      currentGroup = groupMatch.group(1);
      continue;
    }
    if (!replaced && (groupName == null || currentGroup == groupName)) {
      final m = entryPattern.firstMatch(rawNoCr);
      if (m != null) {
        final suffix = line.endsWith('\r') ? '\r' : '';
        lines[i] = '${m.group(1)}$newName${m.group(2)}$suffix';
        replaced = true;
        break;
      }
    }
  }
  return replaced ? lines.join('\n') : null;
}

/// Glossaire d’entreprise et gouvernance anti-synonymes toxiques (scan, remédiation et chats IA).
mixin _SpecForgeGlossaryMixin
    on
        _SpecForgeControllerBase,
        _SpecForgeWorkspaceMixin,
        _SpecForgeAiCoreMixin,
        _SpecForgeDesignDomainsMixin,
        _SpecForgeDesignValueObjectsMixin {
  /// Indique si un Undo est disponible sur le glossaire d'entreprise.
  bool get canUndoGlossary => _glossaryUndoStack.isNotEmpty;

  /// Indique si un Redo est disponible sur le glossaire d'entreprise.
  bool get canRedoGlossary => _glossaryRedoStack.isNotEmpty;

  /// Indique si un Undo est disponible sur la Gouvernance Glossaire Design.
  bool get canUndoGlossaryGovernance => _glossaryGovernanceUndoStack.isNotEmpty;

  /// Indique si un Redo est disponible sur la Gouvernance Glossaire Design.
  bool get canRedoGlossaryGovernance => _glossaryGovernanceRedoStack.isNotEmpty;

  /// Met à jour le glossaire d'entreprise et le persiste sur disque.
  Future<void> updateCompanyGlossary(
    CompanyGlossary updated, {
    bool recordUndo = true,
  }) async {
    _requireEditablePage();
    updated.validate();
    if (updated == _companyGlossary) return;
    _glossaryStore.ensureWritable();
    if (recordUndo) {
      _pushGlossaryUndo(_companyGlossary);
    }
    _companyGlossary = updated;
    notifyListeners();
    await _persistGlossary(updated);
  }

  /// Ajoute ou met à jour un terme dans le glossaire d'entreprise.
  Future<void> upsertCompanyGlossaryTerm(CompanyGlossaryTerm term) =>
      updateCompanyGlossary(_companyGlossary.upsertTerm(term));

  /// Supprime un terme du glossaire d'entreprise par [termId].
  Future<void> deleteCompanyGlossaryTerm(String termId) =>
      updateCompanyGlossary(_companyGlossary.removeTerm(termId));

  /// Annule la dernière modification du glossaire d'entreprise.
  Future<void> undoCompanyGlossary() async {
    _requireEditablePage();
    if (_glossaryUndoStack.isEmpty) return;
    final previous = _glossaryUndoStack.removeLast();
    _glossaryRedoStack.add(_companyGlossary);
    _companyGlossary = previous;
    notifyListeners();
    await _persistGlossary(previous);
  }

  /// Rétablit la dernière modification annulée du glossaire d'entreprise.
  Future<void> redoCompanyGlossary() async {
    _requireEditablePage();
    if (_glossaryRedoStack.isEmpty) return;
    final next = _glossaryRedoStack.removeLast();
    _glossaryUndoStack.add(_companyGlossary);
    _companyGlossary = next;
    notifyListeners();
    await _persistGlossary(next);
  }

  /// Importe des termes sélectionnés du glossaire d'entreprise dans le lexique du projet actif.
  Future<({int added, int updated})> importCompanyGlossaryToProject({
    required List<String> termIds,
    bool overwriteExisting = false,
    bool includeConventions = false,
  }) async {
    final current = _project;
    if (current == null) {
      return (added: 0, updated: 0);
    }
    final wanted = termIds.toSet();
    final selected = [
      for (final t in _companyGlossary.terms)
        if (wanted.contains(t.id)) t,
    ];
    if (selected.isEmpty && !includeConventions) {
      return (added: 0, updated: 0);
    }

    final nextTerms = List<LexiconTerm>.from(current.lexicon.terms);
    var added = 0;
    var updated = 0;

    for (final cgTerm in selected) {
      final lexCandidate = cgTerm.toLexiconTerm();
      final byId = nextTerms.indexWhere((t) => t.id == lexCandidate.id);
      final idx = byId >= 0
          ? byId
          : nextTerms.indexWhere(
              (t) => t.term.toLowerCase() == lexCandidate.term.toLowerCase(),
            );
      if (idx >= 0) {
        if (overwriteExisting) {
          final existing = nextTerms[idx];
          nextTerms[idx] = lexCandidate.copyWith(id: existing.id);
          updated++;
        }
      } else {
        final existingIds = {for (final t in nextTerms) t.id};
        final safeId = existingIds.contains(lexCandidate.id)
            ? 'term_${shortid.generate()}'
            : lexCandidate.id;
        nextTerms.add(lexCandidate.copyWith(id: safeId));
        added++;
      }
    }

    var nextConventions = current.lexicon.conventions;
    if (includeConventions && _companyGlossary.conventions.isNotEmpty) {
      final seen = {for (final c in nextConventions) c.toLowerCase()};
      nextConventions = [
        ...nextConventions,
        for (final c in _companyGlossary.conventions)
          if (seen.add(c.toLowerCase())) c,
      ];
    }

    final nextLexicon = current.lexicon.copyWith(
      terms: nextTerms,
      conventions: nextConventions,
    );
    if (nextLexicon != current.lexicon) {
      await updateProject(current.copyWith(lexicon: nextLexicon));
    }
    return (added: added, updated: updated);
  }

  /// Promeut un terme du lexique projet vers le glossaire d'entreprise global.
  Future<({bool created, CompanyGlossaryTerm term})>
  promoteLexiconTermToCompanyGlossary(
    LexiconTerm term, {
    CompanyGlossaryStatus status = CompanyGlossaryStatus.approved,
    String owner = '',
    String technicalNameHint = '',
    List<String> forbiddenTerms = const <String>[],
  }) async {
    final now = DateTime.now().toUtc();
    final existingIdx = _companyGlossary.terms.indexWhere(
      (t) => t.id == term.id || t.term.toLowerCase() == term.term.toLowerCase(),
    );
    if (existingIdx >= 0) {
      final prev = _companyGlossary.terms[existingIdx];
      final merged = prev.copyWith(
        definition: term.definition.trim().isNotEmpty
            ? term.definition.trim()
            : prev.definition,
        synonyms: [...prev.synonyms, ...term.synonyms],
        forbiddenTerms: [...prev.forbiddenTerms, ...forbiddenTerms],
        domain: term.domain.trim().isNotEmpty
            ? term.domain.trim()
            : prev.domain,
        owner: owner.trim().isNotEmpty ? owner.trim() : prev.owner,
        technicalNameHint: technicalNameHint.trim().isNotEmpty
            ? technicalNameHint.trim()
            : prev.technicalNameHint,
        examples: [...prev.examples, ...term.examples],
        status: status,
        createdAt: prev.createdAt ?? now,
        updatedAt: now,
      );
      await upsertCompanyGlossaryTerm(merged);
      return (created: false, term: merged);
    }

    final newId = term.id.startsWith('cg_')
        ? term.id
        : 'cg_${shortid.generate()}';
    final createdTerm = CompanyGlossaryTerm.fromLexiconTerm(
      term,
      idOverride: newId,
      status: status,
      owner: owner,
      technicalNameHint: technicalNameHint,
      forbiddenTerms: forbiddenTerms,
      now: now,
    );
    await upsertCompanyGlossaryTerm(createdTerm);
    return (created: true, term: createdTerm);
  }

  /// Envoie un message utilisateur à l'agent IA dédié au glossaire d'entreprise.
  Future<void> sendGlossaryMessage(
    String text, {
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    String Function(String)? applyFocus,
  }) async {
    if (_isSending) return;
    final trimmed = text.trim();
    if (trimmed.isEmpty && attachments.isEmpty) return;
    final effectiveText = trimmed.isNotEmpty
        ? trimmed
        : 'Analyse les pièces jointes et propose les termes à intégrer au glossaire d’entreprise.';
    await _runGlossaryTurn(
      userDisplayText: effectiveText,
      promptInput: applyFocus?.call(effectiveText) ?? effectiveText,
      attachments: attachments,
      afterAskUserReply: false,
    );
  }

  /// Soumet les réponses d'un questionnaire `VibeAskUserCard` dans le chat du glossaire.
  Future<void> submitGlossaryAskUserAnswers(
    String messageId,
    Map<String, Object?> answers, {
    bool usedDefaults = false,
    String Function(String)? applyFocus,
  }) async {
    if (_refusePageEdit()) return;
    if (_isSending) return;
    final idx = _glossaryChatMessages.indexWhere((m) => m.id == messageId);
    if (idx < 0) return;
    final targetMsg = _glossaryChatMessages[idx];
    final askUser = targetMsg.askUser;
    if (askUser == null) return;

    final updatedMsg = targetMsg.copyWith(
      askUserAnswers: answers,
      askUserUsedDefaults: usedDefaults,
    );
    final updatedMessages = List<SpecChatMessage>.from(_glossaryChatMessages)
      ..[idx] = updatedMsg;
    _glossaryChatMessages = List<SpecChatMessage>.unmodifiable(updatedMessages);
    notifyListeners();

    final summary =
        'Arbitrage enregistré :\n${askUser.formatDisplaySummary(answers, usedDefaults: usedDefaults)}';
    final prompt = _buildAskUserPromptInput(summary, answers);
    await _runGlossaryTurn(
      userDisplayText: summary,
      promptInput: applyFocus?.call(prompt) ?? prompt,
      afterAskUserReply: true,
    );
  }

  /// Ignore un questionnaire dans le chat du glossaire en appliquant les valeurs par défaut.
  Future<void> skipGlossaryAskUser(
    String messageId, {
    String Function(String)? applyFocus,
  }) async {
    if (_refusePageEdit()) return;
    if (_isSending) return;
    final idx = _glossaryChatMessages.indexWhere((m) => m.id == messageId);
    if (idx < 0) return;
    final targetMsg = _glossaryChatMessages[idx];
    final askUser = targetMsg.askUser;
    if (askUser == null) return;

    final defaults = askUser.defaultAnswers();
    final updatedMessages = List<SpecChatMessage>.from(_glossaryChatMessages)
      ..[idx] = targetMsg.copyWith(
        askUserAnswers: defaults,
        askUserUsedDefaults: true,
        askUserDismissed: true,
      );
    _glossaryChatMessages = List<SpecChatMessage>.unmodifiable(updatedMessages);
    notifyListeners();

    final summary =
        'Valeurs par défaut retenues :\n${askUser.formatDisplaySummary(defaults, usedDefaults: true)}';
    await _runGlossaryTurn(
      userDisplayText: 'Valeurs par défaut appliquées.',
      promptInput: applyFocus?.call(summary) ?? summary,
      afterAskUserReply: true,
    );
  }

  /// Relance le dernier tour en erreur du chat du glossaire.
  Future<void> retryLastGlossaryTurn() async {
    if (_isSending) return;
    var retryText =
        'La tentative précédente a échoué. Corrige le format JSON et mets à jour le glossaire.';
    var lastAttachments = const <VibeChatAttachment>[];
    for (var i = _glossaryChatMessages.length - 1; i >= 0; i--) {
      if (_glossaryChatMessages[i].isUser) {
        retryText =
            (_glossaryChatMessages[i].promptText ??
                    _glossaryChatMessages[i].text)
                .trim();
        lastAttachments = _glossaryChatMessages[i].attachments;
        break;
      }
    }
    await _runGlossaryTurn(
      userDisplayText: 'Reprise de la génération suite à erreur…',
      promptInput:
          '$retryText\n\nNOTE DE REPRISE : renvoie strictement un JSON valide.',
      attachments: lastAttachments,
      afterAskUserReply: false,
    );
  }

  /// Efface l'historique du chat IA dédié au glossaire d'entreprise.
  Future<void> clearGlossaryChat() async {
    if (_refusePageEdit()) return;
    if (_isSending) return;
    _glossaryChatMessages = const <SpecChatMessage>[];
    _lastSentAiContexts.remove(_glossaryContextKey);
    notifyListeners();
    await _saveGlossaryChat();
  }

  // ---------------------------------------------------------------------------
  // Gouvernance Glossaire Design (anti-synonymes toxiques contrats & modèles)
  // ---------------------------------------------------------------------------

  /// Met à jour le registre de Gouvernance Glossaire et le persiste sur disque.
  Future<void> updateGlossaryGovernance(
    GlossaryGovernanceCatalog updated, {
    bool recordUndo = true,
  }) async {
    _requireEditablePage();
    updated.validate();
    if (updated == _glossaryGovernance) return;
    _glossaryGovernanceStore.ensureWritable();
    if (recordUndo) {
      _pushGlossaryGovernanceUndo(_glossaryGovernance);
    }
    _glossaryGovernance = updated;
    notifyListeners();
    await _persistGlossaryGovernance(updated);
  }

  /// Met à jour la politique et les options morphologiques de la Gouvernance Glossaire.
  Future<void> updateGlossaryGovernancePolicy(
    GlossaryGovernancePolicy policy,
  ) => updateGlossaryGovernance(
    _glossaryGovernance.copyWith(
      policy: policy,
      updatedAt: DateTime.now().toUtc(),
    ),
  );

  /// Ajoute ou met à jour une règle anti-synonyme toxique.
  Future<void> upsertGlossaryGovernanceRule(GlossaryToxicSynonymRule rule) =>
      updateGlossaryGovernance(_glossaryGovernance.upsertRule(rule));

  /// Supprime une règle anti-synonyme toxique par [ruleId].
  Future<void> deleteGlossaryGovernanceRule(String ruleId) =>
      updateGlossaryGovernance(_glossaryGovernance.removeRule(ruleId));

  /// Ajoute ou met à jour une exception par Domaine applicatif ou Bounded Context.
  Future<void> upsertGlossaryGovernanceException(
    GlossaryContextException exception,
  ) => updateGlossaryGovernance(_glossaryGovernance.upsertException(exception));

  /// Supprime une exception de contexte par [exceptionId].
  Future<void> deleteGlossaryGovernanceException(String exceptionId) =>
      updateGlossaryGovernance(
        _glossaryGovernance.removeException(exceptionId),
      );

  /// Retire (ignore) une violation spécifique de manière persistée (supporte Undo/Redo).
  Future<void> dismissGlossaryViolation(String violationId) =>
      updateGlossaryGovernance(
        _glossaryGovernance.dismissViolation(violationId),
      );

  /// Restaure une violation précédemment retirée par [violationId].
  Future<void> restoreGlossaryViolation(String violationId) =>
      updateGlossaryGovernance(
        _glossaryGovernance.restoreDismissedViolation(violationId),
      );

  /// Restaure toutes les violations retirées.
  Future<void> restoreAllDismissedGlossaryViolations() =>
      updateGlossaryGovernance(_glossaryGovernance.clearDismissedViolations());

  /// Annule la dernière modification de la Gouvernance Glossaire.
  Future<void> undoGlossaryGovernance() async {
    _requireEditablePage();
    if (_glossaryGovernanceUndoStack.isEmpty) return;
    final previous = _glossaryGovernanceUndoStack.removeLast();
    _glossaryGovernanceRedoStack.add(_glossaryGovernance);
    _glossaryGovernance = previous;
    notifyListeners();
    await _persistGlossaryGovernance(previous);
  }

  /// Rétablit la dernière modification annulée de la Gouvernance Glossaire.
  Future<void> redoGlossaryGovernance() async {
    _requireEditablePage();
    if (_glossaryGovernanceRedoStack.isEmpty) return;
    final next = _glossaryGovernanceRedoStack.removeLast();
    _glossaryGovernanceUndoStack.add(_glossaryGovernance);
    _glossaryGovernance = next;
    notifyListeners();
    await _persistGlossaryGovernance(next);
  }

  /// Exécute le scanner anti-synonymes toxiques sur les projets, le [domainCatalog]
  /// et les règles du Dictionnaire technique ([modelPreferences]).
  GlossaryGovernanceReport scanGlossaryGovernanceWorkspace({
    List<SpecForgeProject>? projects,
  }) {
    final effectiveProjects = <SpecForgeProject>[
      if (projects != null)
        ...projects
      else ...<SpecForgeProject>[?_project, ...cachedWorkspaceProjects],
    ];
    return GlossaryGovernanceAnalyzer.scanWorkspace(
      catalog: _glossaryGovernance,
      projects: effectiveProjects,
      domainCatalog: _domainCatalog,
      modelPreferences: _modelPreferences,
    );
  }

  /// Contrôle ponctuel d'un identifiant (garde-fou temps réel lors de la modélisation).
  GlossaryIdentifierCheckResult checkGlossaryIdentifier({
    required String identifier,
    required GlossaryModelingScope scope,
    required GlossaryTargetKind targetKind,
    BusinessAttributeType? attributeType,
    String locationLabel = '',
    String? domainId,
    String? domainName,
    String? boundedContextId,
    String? boundedContextName,
    bool ignoreScopePolicy = false,
  }) {
    var resolvedDomainName = domainName;
    var resolvedBcId = boundedContextId;
    var resolvedBcName = boundedContextName;
    if (domainId != null && domainId.trim().isNotEmpty) {
      final dom = _domainCatalog.domains
          .where((d) => d.id == domainId.trim())
          .firstOrNull;
      resolvedDomainName ??= dom?.name;
      if (resolvedBcId == null) {
        final bc = _domainCatalog.boundedContexts
            .where((b) => b.domainId == domainId.trim())
            .firstOrNull;
        resolvedBcId = bc?.id;
        resolvedBcName ??= bc?.name;
      }
    }
    return GlossaryGovernanceAnalyzer.checkIdentifier(
      catalog: _glossaryGovernance,
      identifier: identifier,
      scope: scope,
      targetKind: targetKind,
      modelPreferences: _modelPreferences,
      attributeType: attributeType,
      locationLabel: locationLabel,
      domainId: domainId,
      domainName: resolvedDomainName,
      boundedContextId: resolvedBcId,
      boundedContextName: resolvedBcName,
      ignoreScopePolicy: ignoreScopePolicy,
    );
  }

  /// Remédie une violation détectée en renommant directement l'élément ciblé
  /// (Objet Spec, Attribut/Relation Spec, Contrat/Champ DSL Design ou Value Object).
  ///
  /// Retourne `true` si la modification a été appliquée et persistée.
  Future<bool> remediateGlossaryViolation(
    GlossaryViolation violation, {
    String? replacementName,
  }) async {
    final targetName = (replacementName ?? violation.suggestedReplacement)
        .trim();
    if (targetName.isEmpty || targetName == violation.identifier.trim()) {
      return false;
    }

    switch (violation.targetKind) {
      case GlossaryTargetKind.specBusinessObjectName:
      case GlossaryTargetKind.specBusinessObjectTechnicalName:
      case GlossaryTargetKind.specAttributeName:
      case GlossaryTargetKind.specRelationName:
        return _remediateSpecViolation(violation, targetName);
      case GlossaryTargetKind.designContractEntryName:
      case GlossaryTargetKind.designContractEntryTitle:
      case GlossaryTargetKind.designContractAttributeName:
      case GlossaryTargetKind.designContractRelationName:
        return _remediateDesignContractViolation(violation, targetName);
      case GlossaryTargetKind.designValueObjectTechnicalName:
      case GlossaryTargetKind.designValueObjectName:
      case GlossaryTargetKind.designValueObjectFieldName:
        return _remediateValueObjectViolation(violation, targetName);
    }
  }

  /// Remédie en lot toutes les violations auto-remédiables fournies.
  /// Retourne le nombre de corrections appliquées.
  Future<int> remediateGlossaryViolationsBatch(
    List<GlossaryViolation> violations,
  ) async {
    var fixed = 0;
    for (final v in violations) {
      if (!v.canAutoRemediate) continue;
      try {
        final ok = await remediateGlossaryViolation(v);
        if (ok) fixed++;
      } catch (_) {
        // Ignore une cible déjà modifiée ou devenue invalide et continue le lot.
      }
    }
    return fixed;
  }

  Future<bool> _remediateSpecViolation(
    GlossaryViolation violation,
    String targetName,
  ) async {
    final projectId = violation.projectId;
    final objectId = violation.objectId;
    if (projectId == null || objectId == null) return false;

    final isActive = _project != null && _project!.id == projectId;
    final SpecForgeProject? project = isActive
        ? _project
        : (_workspaceProjectsCache[projectId]?.project ??
              await _store.loadProject(projectId));
    if (project == null) return false;

    final targetFeatureId = violation.featureId ?? project.activeFeatureId;
    var changed = false;

    BusinessObjectSpec transformObject(BusinessObjectSpec obj) {
      if (obj.id != objectId) return obj;
      switch (violation.targetKind) {
        case GlossaryTargetKind.specBusinessObjectName:
          changed = true;
          final nextTech =
              GlossaryGovernanceAnalyzer.normalizeText(obj.technicalName) ==
                  GlossaryGovernanceAnalyzer.normalizeText(obj.name)
              ? BusinessAttribute.toPascalCaseDslIdentifier(targetName)
              : obj.technicalName;
          return obj.copyWith(name: targetName, technicalName: nextTech);
        case GlossaryTargetKind.specBusinessObjectTechnicalName:
          final safeTech = BusinessAttribute.isValidDslIdentifier(targetName)
              ? targetName
              : BusinessAttribute.toPascalCaseDslIdentifier(targetName);
          changed = true;
          final syncName =
              GlossaryGovernanceAnalyzer.normalizeText(obj.name) ==
              GlossaryGovernanceAnalyzer.normalizeText(obj.technicalName);
          return obj.copyWith(
            technicalName: safeTech,
            name: syncName ? safeTech : obj.name,
          );
        case GlossaryTargetKind.specAttributeName:
          if (violation.attributePath.isEmpty) return obj;
          final safeAttr = BusinessAttribute.isValidDslIdentifier(targetName)
              ? targetName
              : BusinessAttribute.normalizeDslIdentifier(targetName);
          final nextAttrs = _renameAttributeAtPath(
            obj.attributes,
            violation.attributePath,
            safeAttr,
            onRenamed: () => changed = true,
          );
          return obj.copyWith(attributes: nextAttrs);
        case GlossaryTargetKind.specRelationName:
          if (violation.relationId == null) return obj;
          final safeRel = BusinessAttribute.isValidDslIdentifier(targetName)
              ? targetName
              : BusinessAttribute.normalizeDslIdentifier(targetName);
          final nextRels = <BusinessRelation>[
            for (final rel in obj.relations)
              if (rel.id == violation.relationId)
                () {
                  changed = true;
                  return BusinessRelation(
                    id: rel.id,
                    name: safeRel,
                    targetObjectId: rel.targetObjectId,
                    cardinality: rel.cardinality,
                    description: rel.description,
                    inverseName: rel.inverseName,
                    required: rel.required,
                  );
                }()
              else
                rel,
          ];
          return obj.copyWith(relations: nextRels);
        default:
          return obj;
      }
    }

    final updatedInitiatives = <SpecInitiative>[
      for (final init in project.initiatives)
        init.copyWith(
          features: <SpecFeatureSpec>[
            for (final feat in init.features)
              if (feat.id == targetFeatureId)
                feat.copyWith(
                  businessObjects: <BusinessObjectSpec>[
                    for (final obj in feat.businessObjects)
                      transformObject(obj),
                  ],
                )
              else
                feat,
          ],
        ),
    ];

    if (!changed) return false;
    final guarded = ClosedFeatureGuard.restore(
      project,
      project.copyWith(
        initiatives: updatedInitiatives,
        updatedAt: DateTime.now().toUtc(),
      ),
    );
    if (guarded.blocked.isNotEmpty) {
      closedFeatureRefusals.value++;
      return false;
    }
    final updatedProject = guarded.project;

    if (isActive) {
      await updateProject(updatedProject);
    } else {
      await _store.saveProject(updatedProject);
      _workspaceProjectsCache[updatedProject.id] = (
        updatedAt: updatedProject.updatedAt,
        project: updatedProject,
      );
      notifyListeners();
    }
    return true;
  }

  Future<bool> _remediateDesignContractViolation(
    GlossaryViolation violation,
    String targetName,
  ) async {
    final domainId = violation.domainId;
    final entryId = violation.contractEntryId;
    if (domainId == null || entryId == null) return false;
    final domain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    final contracts = domain?.contracts;
    if (contracts == null) return false;
    final entry = contracts.entryById(entryId);
    if (entry == null) return false;

    switch (violation.targetKind) {
      case GlossaryTargetKind.designContractEntryName:
        final safeName = BusinessAttribute.isValidDslIdentifier(targetName)
            ? targetName
            : BusinessAttribute.toPascalCaseDslIdentifier(targetName);
        final groupName = _groupNameForContractEntry(contracts, entryId);
        final updatedSource = _renameContractEntryInDslSource(
          contracts.source,
          groupName: groupName,
          oldName: entry.name,
          newName: safeName,
        );
        if (updatedSource == null || updatedSource == contracts.source) {
          return false;
        }
        var nextDoc = contracts.patch(updatedSource);
        final existingObj = nextDoc.objects[entryId];
        if (existingObj != null) {
          nextDoc = nextDoc.withModel(
            entryId,
            object: existingObj.copyWith(technicalName: safeName),
          );
        }
        await updateDomainContracts(domainId, nextDoc);
        return true;

      case GlossaryTargetKind.designContractEntryTitle:
        final currentDetails =
            contracts.details[entryId] ?? ContractDetails.defaults;
        final nextDoc = contracts.edit(
          entry,
          entry.type,
          currentDetails.copyWith(title: targetName),
        );
        await updateDomainContracts(domainId, nextDoc);
        return true;

      case GlossaryTargetKind.designContractAttributeName:
        if (violation.attributePath.isEmpty) return false;
        final modelObj = contracts.objectFor(entry);
        final safeAttr = BusinessAttribute.isValidDslIdentifier(targetName)
            ? targetName
            : BusinessAttribute.normalizeDslIdentifier(targetName);
        var changed = false;
        final nextAttrs = _renameAttributeAtPath(
          modelObj.attributes,
          violation.attributePath,
          safeAttr,
          onRenamed: () => changed = true,
        );
        if (!changed) return false;
        final nextDoc = contracts.withModel(
          entryId,
          object: modelObj.copyWith(attributes: nextAttrs),
        );
        await updateDomainContracts(domainId, nextDoc);
        return true;

      case GlossaryTargetKind.designContractRelationName:
        if (violation.relationId == null) return false;
        final modelObj = contracts.objectFor(entry);
        final safeRel = BusinessAttribute.isValidDslIdentifier(targetName)
            ? targetName
            : BusinessAttribute.normalizeDslIdentifier(targetName);
        var changed = false;
        final nextRels = <BusinessRelation>[
          for (final rel in modelObj.relations)
            if (rel.id == violation.relationId)
              () {
                changed = true;
                return BusinessRelation(
                  id: rel.id,
                  name: safeRel,
                  targetObjectId: rel.targetObjectId,
                  cardinality: rel.cardinality,
                  description: rel.description,
                  inverseName: rel.inverseName,
                  required: rel.required,
                );
              }()
            else
              rel,
        ];
        if (!changed) return false;
        final nextDoc = contracts.withModel(
          entryId,
          object: modelObj.copyWith(relations: nextRels),
        );
        await updateDomainContracts(domainId, nextDoc);
        return true;

      default:
        return false;
    }
  }

  Future<bool> _remediateValueObjectViolation(
    GlossaryViolation violation,
    String targetName,
  ) async {
    final voId = violation.valueObjectId;
    if (voId == null) return false;

    final scope = violation.isSharedValueObject
        ? ValueObjectScope.shared
        : ValueObjectScope.domain;
    ValueObjectSpec? targetVo;
    if (scope == ValueObjectScope.shared) {
      targetVo = _domainCatalog.sharedValueObjects
          .where((v) => v.id == voId)
          .firstOrNull;
    } else if (violation.domainId != null) {
      final dom = _domainCatalog.domains
          .where((d) => d.id == violation.domainId)
          .firstOrNull;
      targetVo = dom?.valueObjects.where((v) => v.id == voId).firstOrNull;
    }
    if (targetVo == null) return false;

    ValueObjectSpec updated;
    switch (violation.targetKind) {
      case GlossaryTargetKind.designValueObjectTechnicalName:
        final safeTech = BusinessAttribute.isValidDslIdentifier(targetName)
            ? targetName
            : BusinessAttribute.toPascalCaseDslIdentifier(targetName);
        final nextName =
            GlossaryGovernanceAnalyzer.normalizeText(targetVo.name) ==
                GlossaryGovernanceAnalyzer.normalizeText(targetVo.technicalName)
            ? safeTech
            : targetVo.name;
        updated = targetVo.copyWith(technicalName: safeTech, name: nextName);
      case GlossaryTargetKind.designValueObjectName:
        updated = targetVo.copyWith(name: targetName);
      case GlossaryTargetKind.designValueObjectFieldName:
        if (violation.attributePath.isEmpty) return false;
        final safeField = BusinessAttribute.isValidDslIdentifier(targetName)
            ? targetName
            : BusinessAttribute.normalizeDslIdentifier(targetName);
        var changed = false;
        final nextFields = _renameAttributeAtPath(
          targetVo.fields,
          violation.attributePath,
          safeField,
          onRenamed: () => changed = true,
        );
        if (!changed) return false;
        updated = targetVo.copyWith(fields: nextFields);
      default:
        return false;
    }

    await upsertValueObject(
      updated,
      scope: scope,
      domainId: violation.domainId,
    );
    return true;
  }

  /// Envoie un message à l'agent IA d'audit sémantique et de Gouvernance Glossaire.
  Future<void> sendGlossaryGovernanceMessage(
    String text, {
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    String Function(String)? applyFocus,
  }) async {
    if (_isSending) return;
    final trimmed = text.trim();
    if (trimmed.isEmpty && attachments.isEmpty) return;
    final effectiveText = trimmed.isNotEmpty
        ? trimmed
        : 'Audite les pièces jointes et les objets du workspace pour détecter les synonymes toxiques.';
    await _runGlossaryGovernanceTurn(
      userDisplayText: effectiveText,
      promptInput: applyFocus?.call(effectiveText) ?? effectiveText,
      attachments: attachments,
      afterAskUserReply: false,
    );
  }

  /// Soumet les réponses d'un questionnaire `VibeAskUserCard` dans le chat de Gouvernance Glossaire.
  Future<void> submitGlossaryGovernanceAskUserAnswers(
    String messageId,
    Map<String, Object?> answers, {
    bool usedDefaults = false,
    String Function(String)? applyFocus,
  }) async {
    if (_isSending) return;
    final idx = _glossaryGovernanceChatMessages.indexWhere(
      (m) => m.id == messageId,
    );
    if (idx < 0) return;
    final targetMsg = _glossaryGovernanceChatMessages[idx];
    final askUser = targetMsg.askUser;
    if (askUser == null) return;

    final updatedMessages =
        List<SpecChatMessage>.from(_glossaryGovernanceChatMessages)
          ..[idx] = targetMsg.copyWith(
            askUserAnswers: answers,
            askUserUsedDefaults: usedDefaults,
          );
    _glossaryGovernanceChatMessages = List<SpecChatMessage>.unmodifiable(
      updatedMessages,
    );
    notifyListeners();

    final summary =
        'Arbitrage enregistré :\n${askUser.formatDisplaySummary(answers, usedDefaults: usedDefaults)}';
    final prompt = _buildAskUserPromptInput(summary, answers);
    await _runGlossaryGovernanceTurn(
      userDisplayText: summary,
      promptInput: applyFocus?.call(prompt) ?? prompt,
      afterAskUserReply: true,
    );
  }

  /// Ignore un questionnaire dans le chat de Gouvernance Glossaire en appliquant les valeurs par défaut.
  Future<void> skipGlossaryGovernanceAskUser(
    String messageId, {
    String Function(String)? applyFocus,
  }) async {
    if (_isSending) return;
    final idx = _glossaryGovernanceChatMessages.indexWhere(
      (m) => m.id == messageId,
    );
    if (idx < 0) return;
    final targetMsg = _glossaryGovernanceChatMessages[idx];
    final askUser = targetMsg.askUser;
    if (askUser == null) return;

    final defaults = askUser.defaultAnswers();
    final updatedMessages =
        List<SpecChatMessage>.from(_glossaryGovernanceChatMessages)
          ..[idx] = targetMsg.copyWith(
            askUserAnswers: defaults,
            askUserUsedDefaults: true,
            askUserDismissed: true,
          );
    _glossaryGovernanceChatMessages = List<SpecChatMessage>.unmodifiable(
      updatedMessages,
    );
    notifyListeners();

    final summary =
        'Valeurs par défaut retenues :\n${askUser.formatDisplaySummary(defaults, usedDefaults: true)}';
    await _runGlossaryGovernanceTurn(
      userDisplayText: 'Valeurs par défaut appliquées.',
      promptInput: applyFocus?.call(summary) ?? summary,
      afterAskUserReply: true,
    );
  }

  /// Relance le dernier tour en erreur du chat de Gouvernance Glossaire.
  Future<void> retryLastGlossaryGovernanceTurn() async {
    if (_isSending) return;
    var retryText =
        'La tentative précédente a échoué. Corrige le format JSON et mets à jour la Gouvernance Glossaire.';
    var lastAttachments = const <VibeChatAttachment>[];
    for (var i = _glossaryGovernanceChatMessages.length - 1; i >= 0; i--) {
      if (_glossaryGovernanceChatMessages[i].isUser) {
        retryText =
            (_glossaryGovernanceChatMessages[i].promptText ??
                    _glossaryGovernanceChatMessages[i].text)
                .trim();
        lastAttachments = _glossaryGovernanceChatMessages[i].attachments;
        break;
      }
    }
    await _runGlossaryGovernanceTurn(
      userDisplayText: 'Reprise de la génération suite à erreur…',
      promptInput:
          '$retryText\n\nNOTE DE REPRISE : renvoie strictement un JSON valide.',
      attachments: lastAttachments,
      afterAskUserReply: false,
    );
  }

  /// Efface l'historique du chat IA dédié à la Gouvernance Glossaire.
  Future<void> clearGlossaryGovernanceChat() async {
    if (_refusePageEdit()) return;
    if (_isSending) return;
    _glossaryGovernanceChatMessages = const <SpecChatMessage>[];
    _lastSentAiContexts.remove(_glossaryGovernanceContextKey);
    notifyListeners();
    await _saveGlossaryGovernanceChat();
  }

  Future<void> _runGlossaryGovernanceTurn({
    required String userDisplayText,
    required String promptInput,
    required bool afterAskUserReply,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
  }) async {
    if (_refusePageEdit()) return;
    final baseCatalog = _glossaryGovernance;
    final userMessage = SpecChatMessage(
      id: 'ggmsg_${shortid.generate()}',
      isUser: true,
      text: userDisplayText,
      promptText: promptInput,
      attachments: attachments,
    );
    _glossaryGovernanceChatMessages = List<SpecChatMessage>.unmodifiable([
      ..._glossaryGovernanceChatMessages,
      userMessage,
    ]);
    _isSending = true;
    _sendingGlossaryGovernance = true;
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingStage = null;
    _streamingMessage = null;
    _streamingStatus = 'Audit sémantique des synonymes toxiques…';
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();

    final workspaceProjects = await loadAllWorkspaceProjects();
    final allProjects = <SpecForgeProject>[?_project, ...workspaceProjects];
    final report = GlossaryGovernanceAnalyzer.scanWorkspace(
      catalog: baseCatalog,
      projects: allProjects,
      domainCatalog: _domainCatalog,
      modelPreferences: _modelPreferences,
    );
    final vocabSample =
        GlossaryGovernanceAnalyzer.buildWorkspaceVocabularySample(
          projects: allProjects,
          domainCatalog: _domainCatalog,
        );

    var currentPrompt = GlossaryGovernanceAiAgent.buildTurnPrompt(
      catalog: baseCatalog,
      report: report,
      vocabularySample: vocabSample,
      history: _glossaryGovernanceChatMessages,
      userInput: promptInput,
      questioningLevel: _questioningLevel,
      afterAskUserReply: afterAskUserReply,
      companyGlossary: _companyGlossary,
      modelPreferences: _modelPreferences,
      domainCatalog: _domainCatalog,
    );

    final turnToolTraces = <VibeToolTrace>[];
    final effectiveTools = _project != null
        ? GlossaryGovernanceAiAgent.toolNames
        : GlossaryGovernanceAiAgent.workspaceToolNames;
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
          readWorkspaceProjects: () => _recentProjects,
          onLoadWorkspaceProject: (projectId) => _store.loadProject(projectId),
          onHybridSearchWorkspace: hybridSearchWorkspace,
          onFindSimilarWorkspaceItems: findSimilarWorkspaceItems,
          onUpdateProject: (_) async {},
          onNavigateStage: (_) async {},
          toolNames: effectiveTools,
        );

    try {
      for (var attempt = 0; attempt < 2; attempt++) {
        if (_stopRequested) break;
        final parser = SpecStreamParser();
        try {
          final response = await _streamAgentResponse(
            parser: parser,
            stage: SpecForgeStage.businessObjects,
            prompt: currentPrompt,
            attachments: attachments,
            registry: registry,
            toolTraces: turnToolTraces,
            patchStatus: 'Mise à jour de la Gouvernance Glossaire…',
            systemInstructionOverride:
                GlossaryGovernanceAiAgent.systemInstruction,
            staticGuideOverride: GlossaryGovernanceAiAgent.staticGuide,
            allowedToolNames: effectiveTools,
            contextScopeKey: _glossaryGovernanceContextKey,
            contextTitle: 'Assistant Gouvernance Glossaire IA',
          );
          final traces = List<VibeToolTrace>.unmodifiable(turnToolTraces);

          if (response == null) {
            final partial = parser.snapshot().message?.trim() ?? '';
            final stoppedMsg = SpecChatMessage(
              id: 'ggmsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text: partial.isNotEmpty
                  ? '$partial\n\n[Réflexion IA interrompue par l’utilisateur.]'
                  : 'Réflexion IA interrompue par l’utilisateur.',
              toolTraces: traces,
            );
            _glossaryGovernanceChatMessages =
                List<SpecChatMessage>.unmodifiable([
                  ..._glossaryGovernanceChatMessages,
                  stoppedMsg,
                ]);
            await _saveGlossaryGovernanceChat();
            return;
          }

          var patchSummary = '';
          if (response.specPatch != null && response.specPatch!.isNotEmpty) {
            final applied = GlossaryGovernanceAiAgent.applyPatch(
              _glossaryGovernance,
              response.specPatch!,
            );
            if (applied.catalog != _glossaryGovernance) {
              _pushGlossaryGovernanceUndo(_glossaryGovernance);
              _glossaryGovernance = applied.catalog;
              patchSummary = applied.summary;
              await _persistGlossaryGovernance(_glossaryGovernance);
            }
          }

          final assistantMsg = SpecChatMessage(
            id: 'ggmsg_${shortid.generate()}',
            isUser: false,
            usage: _consumeActiveTurnUsage(),
            text: response.message,
            askUser: response.askUser,
            appliedPatchSummary: patchSummary,
            toolTraces: traces,
          );
          _glossaryGovernanceChatMessages = List<SpecChatMessage>.unmodifiable([
            ..._glossaryGovernanceChatMessages,
            assistantMsg,
          ]);
          await _saveGlossaryGovernanceChat();
          return;
        } catch (error, stack) {
          final cause = _describeErrorCause(error);
          saveError(
            '[SpecForge Gouvernance Glossaire IA] Tentative ${attempt + 1} : $cause',
            stack,
          );
          if (attempt == 0 &&
              (error is FormatException ||
                  error is ArgumentError ||
                  error is StateError)) {
            currentPrompt =
                '$currentPrompt\n\nErreur JSON précédente ($cause). Renvoie uniquement un objet JSON valide.';
            continue;
          }
          final errMsg = SpecChatMessage(
            id: 'ggmsg_${shortid.generate()}',
            isUser: false,
            usage: _consumeActiveTurnUsage(),
            text: 'Erreur lors de l’audit sémantique : $cause',
            failedResponse: parser.rawText.isEmpty ? null : parser.rawText,
          );
          _glossaryGovernanceChatMessages = List<SpecChatMessage>.unmodifiable([
            ..._glossaryGovernanceChatMessages,
            errMsg,
          ]);
          _lastError = cause;
          await _saveGlossaryGovernanceChat();
          return;
        } finally {
          _activeStreamSubscription = null;
          _activeStreamCompleter = null;
        }
      }
    } finally {
      _activeStreamSubscription = null;
      _activeStreamCompleter = null;
      _stopRequested = false;
      _activeTurnUsage = null;
      _isSending = false;
      _sendingGlossaryGovernance = false;
      _sendingStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }

  Future<void> _runGlossaryTurn({
    required String userDisplayText,
    required String promptInput,
    required bool afterAskUserReply,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
  }) async {
    if (_refusePageEdit()) return;
    final baseGlossary = _companyGlossary;
    final userMessage = SpecChatMessage(
      id: 'cgmsg_${shortid.generate()}',
      isUser: true,
      text: userDisplayText,
      promptText: promptInput,
      attachments: attachments,
    );
    _glossaryChatMessages = List<SpecChatMessage>.unmodifiable([
      ..._glossaryChatMessages,
      userMessage,
    ]);
    _isSending = true;
    _sendingGlossary = true;
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingStage = null;
    _streamingMessage = null;
    _streamingStatus = 'Analyse du glossaire d’entreprise…';
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();

    var currentPrompt = CompanyGlossaryAiAgent.buildTurnPrompt(
      glossary: baseGlossary,
      history: _glossaryChatMessages,
      userInput: promptInput,
      questioningLevel: _questioningLevel,
      afterAskUserReply: afterAskUserReply,
    );

    final turnToolTraces = <VibeToolTrace>[];
    final effectiveTools = _project != null
        ? CompanyGlossaryAiAgent.toolNames
        : CompanyGlossaryAiAgent.workspaceToolNames;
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
          readWorkspaceProjects: () => _recentProjects,
          onLoadWorkspaceProject: (projectId) => _store.loadProject(projectId),
          onHybridSearchWorkspace: hybridSearchWorkspace,
          onFindSimilarWorkspaceItems: findSimilarWorkspaceItems,
          onUpdateProject: (_) async {},
          onNavigateStage: (_) async {},
          toolNames: effectiveTools,
        );

    try {
      for (var attempt = 0; attempt < 2; attempt++) {
        if (_stopRequested) break;
        final parser = SpecStreamParser();
        try {
          final response = await _streamAgentResponse(
            parser: parser,
            stage: SpecForgeStage.lexicon,
            prompt: currentPrompt,
            attachments: attachments,
            registry: registry,
            toolTraces: turnToolTraces,
            patchStatus: 'Mise à jour du glossaire…',
            systemInstructionOverride: CompanyGlossaryAiAgent.systemInstruction,
            staticGuideOverride: CompanyGlossaryAiAgent.staticGuide,
            allowedToolNames: effectiveTools,
            contextScopeKey: _glossaryContextKey,
            contextTitle: 'Assistant Glossaire IA',
          );
          final traces = List<VibeToolTrace>.unmodifiable(turnToolTraces);

          if (response == null) {
            final partial = parser.snapshot().message?.trim() ?? '';
            final stoppedMsg = SpecChatMessage(
              id: 'cgmsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text: partial.isNotEmpty
                  ? '$partial\n\n[Réflexion IA interrompue par l’utilisateur.]'
                  : 'Réflexion IA interrompue par l’utilisateur.',
              toolTraces: traces,
            );
            _glossaryChatMessages = List<SpecChatMessage>.unmodifiable([
              ..._glossaryChatMessages,
              stoppedMsg,
            ]);
            await _saveGlossaryChat();
            return;
          }

          var patchSummary = '';
          if (response.specPatch != null && response.specPatch!.isNotEmpty) {
            final applied = CompanyGlossaryAiAgent.applyPatch(
              _companyGlossary,
              response.specPatch!,
            );
            if (applied.glossary != _companyGlossary) {
              _pushGlossaryUndo(_companyGlossary);
              _companyGlossary = applied.glossary;
              patchSummary = applied.summary;
              await _persistGlossary(_companyGlossary);
            }
          }

          final assistantMsg = SpecChatMessage(
            id: 'cgmsg_${shortid.generate()}',
            isUser: false,
            usage: _consumeActiveTurnUsage(),
            text: response.message,
            askUser: response.askUser,
            appliedPatchSummary: patchSummary,
            toolTraces: traces,
          );
          _glossaryChatMessages = List<SpecChatMessage>.unmodifiable([
            ..._glossaryChatMessages,
            assistantMsg,
          ]);
          await _saveGlossaryChat();
          return;
        } catch (error, stack) {
          final cause = _describeErrorCause(error);
          saveError(
            '[SpecForge Glossaire IA] Tentative ${attempt + 1} : $cause',
            stack,
          );
          if (attempt == 0 &&
              (error is FormatException ||
                  error is ArgumentError ||
                  error is StateError)) {
            currentPrompt =
                '$currentPrompt\n\nErreur JSON précédente ($cause). Renvoie uniquement un objet JSON valide.';
            continue;
          }
          final errMsg = SpecChatMessage(
            id: 'cgmsg_${shortid.generate()}',
            isUser: false,
            usage: _consumeActiveTurnUsage(),
            text: 'Erreur lors de l’analyse du glossaire : $cause',
            failedResponse: parser.rawText.isEmpty ? null : parser.rawText,
          );
          _glossaryChatMessages = List<SpecChatMessage>.unmodifiable([
            ..._glossaryChatMessages,
            errMsg,
          ]);
          _lastError = cause;
          await _saveGlossaryChat();
          return;
        } finally {
          _activeStreamSubscription = null;
          _activeStreamCompleter = null;
        }
      }
    } finally {
      _activeStreamSubscription = null;
      _activeStreamCompleter = null;
      _stopRequested = false;
      _activeTurnUsage = null;
      _isSending = false;
      _sendingGlossary = false;
      _sendingStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }

  void _pushGlossaryUndo(CompanyGlossary snapshot) {
    _glossaryUndoStack.add(snapshot);
    if (_glossaryUndoStack.length > 40) {
      _glossaryUndoStack.removeAt(0);
    }
    _glossaryRedoStack.clear();
  }

  Future<void> _saveGlossaryChat() => _trackSave(
    'glossary:chat',
    'Conversation du glossaire',
    () => _glossaryStore.saveChatMessages(_glossaryChatMessages),
  );

  Future<void> _saveGlossaryGovernanceChat() => _trackSave(
    'glossary_governance:chat',
    'Conversation de la gouvernance du glossaire',
    () => _glossaryGovernanceStore.saveChatMessages(
      _glossaryGovernanceChatMessages,
    ),
  );

  Future<void> _persistGlossary(CompanyGlossary glossary) async {
    final gen = ++_saveGeneration;
    _isSaving = true;
    notifyListeners();
    try {
      await _trackSave(
        'glossary',
        'Glossaire d’entreprise',
        () => _glossaryStore.saveGlossary(glossary),
        retry: () => _persistGlossary(_companyGlossary),
      );
      _scheduleSearchIndexGlossarySync(glossary);
    } finally {
      if (gen == _saveGeneration) {
        _isSaving = false;
        notifyListeners();
      }
    }
  }

  void _pushGlossaryGovernanceUndo(GlossaryGovernanceCatalog snapshot) {
    _glossaryGovernanceUndoStack.add(snapshot);
    if (_glossaryGovernanceUndoStack.length > 40) {
      _glossaryGovernanceUndoStack.removeAt(0);
    }
    _glossaryGovernanceRedoStack.clear();
  }

  Future<void> _persistGlossaryGovernance(
    GlossaryGovernanceCatalog catalog,
  ) async {
    final gen = ++_saveGeneration;
    _isSaving = true;
    notifyListeners();
    try {
      await _trackSave(
        'glossary_governance',
        'Gouvernance du glossaire',
        () => _glossaryGovernanceStore.saveCatalog(catalog),
        retry: () => _persistGlossaryGovernance(_glossaryGovernance),
      );
    } finally {
      if (gen == _saveGeneration) {
        _isSaving = false;
        notifyListeners();
      }
    }
  }
}
