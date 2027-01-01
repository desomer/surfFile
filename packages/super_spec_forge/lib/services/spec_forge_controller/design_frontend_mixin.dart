part of '../spec_forge_controller.dart';

// ---------------------------------------------------------------------------
// Conception Frontend de domaine (Design System, Composants, Écrans, Maquettes & IA)
// ---------------------------------------------------------------------------

String _frontendDesignScopeKey(
  String domainId,
  FrontendDesignWorkspaceMode mode,
) => '$domainId:${mode.name}';

/// Conception Frontend de domaine : Design System, composants, écrans, navigation, maquettes et chat IA.
mixin _SpecForgeDesignFrontendMixin
    on _SpecForgeControllerBase, _SpecForgeAiCoreMixin {
  /// Magasin local de maquettes visuelles ancré sur le [workspaceDirectory] actif.
  FrontendMockupStore get frontendMockupStore =>
      FrontendMockupStore(workspaceDirectory);

  /// Retourne la spécification Frontend du domaine [domainId] ([FrontendDesignSpec.empty] si absente).
  FrontendDesignSpec frontendDesignForDomain(String domainId) =>
      _domainCatalog.domains
          .where((d) => d.id == domainId)
          .firstOrNull
          ?.frontendDesign ??
      FrontendDesignSpec.empty;

  /// Retourne l'historique du chat IA Frontend pour [domainId] et l'atelier [mode].
  List<SpecChatMessage> frontendDesignChat({
    required String domainId,
    required FrontendDesignWorkspaceMode mode,
  }) {
    final spec = frontendDesignForDomain(domainId);
    return switch (mode) {
      FrontendDesignWorkspaceMode.designSystem => spec.designSystemChat,
      FrontendDesignWorkspaceMode.screensAndForms => spec.screensChat,
      FrontendDesignWorkspaceMode.navigationAndGuards => spec.navigationChat,
    };
  }

  /// Indique si un tour IA de conception Frontend est en cours pour [domainId] et [mode].
  bool isSendingFrontendDesign({
    required String domainId,
    required FrontendDesignWorkspaceMode mode,
  }) =>
      _isSending &&
      _sendingFrontendDesignKey == _frontendDesignScopeKey(domainId, mode);

  /// Valide et persiste la spécification Frontend [nextSpec] sur le domaine [domainId].
  Future<void> updateFrontendDesign(
    String domainId,
    FrontendDesignSpec nextSpec, {
    bool recordUndo = true,
  }) async {
    nextSpec.validate();
    final existingDomain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    if (existingDomain == null) {
      throw FormatException('Domaine introuvable : $domainId');
    }
    final previousMockups = <FrontendMockupSnapshot>[
      if (existingDomain.frontendDesign != null) ...[
        for (final c in existingDomain.frontendDesign!.components) ...c.mockups,
        for (final s in existingDomain.frontendDesign!.screens) ...s.mockups,
      ],
    ];
    final now = DateTime.now().toUtc();
    await updateDomainCatalog(
      _domainCatalog.copyWith(
        domains: [
          for (final d in _domainCatalog.domains)
            if (d.id == domainId) d.copyWith(frontendDesign: nextSpec) else d,
        ],
        updatedAt: now,
      ),
      recordUndo: recordUndo,
    );
    if (previousMockups.isNotEmpty) {
      final store = frontendMockupStore;
      for (final snapshot in previousMockups) {
        await store.deleteSnapshotFileIfUnreferenced(snapshot, _domainCatalog);
      }
    }
  }

  /// Met à jour les tokens du Design System Frontend du domaine [domainId].
  Future<void> updateFrontendTokens(
    String domainId,
    FrontendDesignTokensSpec tokens,
  ) async {
    tokens.validate();
    final current = frontendDesignForDomain(domainId);
    await updateFrontendDesign(domainId, current.copyWith(tokens: tokens));
  }

  /// Crée ou met à jour un composant UI [component] dans le Design System du domaine [domainId].
  Future<void> upsertFrontendComponent(
    String domainId,
    FrontendUiComponentSpec component,
  ) async {
    component.validate();
    final current = frontendDesignForDomain(domainId);
    final list = List<FrontendUiComponentSpec>.from(current.components);
    final idx = list.indexWhere((item) => item.id == component.id);
    if (idx >= 0) {
      list[idx] = component;
    } else {
      list.add(component);
    }
    await updateFrontendDesign(domainId, current.copyWith(components: list));
  }

  /// Supprime le composant UI [componentId] du domaine [domainId] et nettoie ses maquettes orphelines.
  Future<void> deleteFrontendComponent(
    String domainId,
    String componentId,
  ) async {
    final current = frontendDesignForDomain(domainId);
    final removed = current.componentById(componentId);
    if (removed == null) return;
    final nextComponents = <FrontendUiComponentSpec>[
      for (final item in current.components)
        if (item.id != componentId) item,
    ];
    final nextScreens = <FrontendScreenDesignSpec>[
      for (final screen in current.screens)
        if (screen.slots.any((slot) => slot.componentId == componentId))
          screen.copyWith(
            slots: [
              for (final slot in screen.slots)
                if (slot.componentId == componentId)
                  slot.copyWith(clearComponentId: true)
                else
                  slot,
            ],
          )
        else
          screen,
    ];
    await updateFrontendDesign(
      domainId,
      current.copyWith(components: nextComponents, screens: nextScreens),
    );
    final store = frontendMockupStore;
    for (final mockup in removed.mockups) {
      await store.deleteSnapshotFileIfUnreferenced(mockup, _domainCatalog);
    }
  }

  /// Crée ou met à jour un écran Frontend [screen] dans le domaine [domainId].
  Future<void> upsertFrontendScreen(
    String domainId,
    FrontendScreenDesignSpec screen,
  ) async {
    screen.validate();
    final current = frontendDesignForDomain(domainId);
    final list = List<FrontendScreenDesignSpec>.from(current.screens);
    final idx = list.indexWhere((item) => item.id == screen.id);
    if (idx >= 0) {
      list[idx] = screen;
    } else {
      list.add(screen);
    }
    await updateFrontendDesign(domainId, current.copyWith(screens: list));
  }

  /// Supprime l'écran Frontend [screenId] du domaine [domainId] et nettoie ses maquettes orphelines.
  Future<void> deleteFrontendScreen(String domainId, String screenId) async {
    final current = frontendDesignForDomain(domainId);
    final removed = current.screenById(screenId);
    if (removed == null) return;
    final nextScreens = <FrontendScreenDesignSpec>[
      for (final item in current.screens)
        if (item.id != screenId) item,
    ];
    final nextRoutes = <FrontendRouteSpec>[
      for (final route in current.navigation.routes)
        if (route.linkedScreenId == screenId)
          route.copyWith(clearLinkedScreenId: true)
        else
          route,
    ];
    await updateFrontendDesign(
      domainId,
      current.copyWith(
        screens: nextScreens,
        navigation: current.navigation.copyWith(routes: nextRoutes),
      ),
    );
    final store = frontendMockupStore;
    for (final mockup in removed.mockups) {
      await store.deleteSnapshotFileIfUnreferenced(mockup, _domainCatalog);
    }
  }

  /// Met à jour la spécification complète de navigation Frontend du domaine [domainId].
  Future<void> updateFrontendNavigation(
    String domainId,
    FrontendNavigationSpec navigation,
  ) async {
    navigation.validate();
    final current = frontendDesignForDomain(domainId);
    await updateFrontendDesign(
      domainId,
      current.copyWith(navigation: navigation),
    );
  }

  /// Crée ou met à jour un shell applicatif [shell] dans le domaine [domainId].
  Future<void> upsertFrontendShell(
    String domainId,
    FrontendShellSpec shell,
  ) async {
    shell.validate();
    final current = frontendDesignForDomain(domainId);
    final list = List<FrontendShellSpec>.from(current.navigation.shells);
    final idx = list.indexWhere((s) => s.id == shell.id);
    if (idx >= 0) {
      list[idx] = shell;
    } else {
      list.add(shell);
    }
    await updateFrontendNavigation(
      domainId,
      current.navigation.copyWith(shells: list),
    );
  }

  /// Supprime le shell [shellId] et détache ses références sur les routes du domaine.
  Future<void> deleteFrontendShell(String domainId, String shellId) async {
    final current = frontendDesignForDomain(domainId);
    if (current.navigation.shellById(shellId) == null) return;
    final nextShells = <FrontendShellSpec>[
      for (final s in current.navigation.shells)
        if (s.id != shellId) s,
    ];
    final nextRoutes = <FrontendRouteSpec>[
      for (final r in current.navigation.routes)
        if (r.shellId == shellId) r.copyWith(clearShellId: true) else r,
    ];
    await updateFrontendNavigation(
      domainId,
      current.navigation.copyWith(shells: nextShells, routes: nextRoutes),
    );
  }

  /// Crée ou met à jour une route Frontend [route] dans le domaine [domainId].
  Future<void> upsertFrontendRoute(
    String domainId,
    FrontendRouteSpec route,
  ) async {
    route.validate();
    final current = frontendDesignForDomain(domainId);
    final list = List<FrontendRouteSpec>.from(current.navigation.routes);
    final idx = list.indexWhere((r) => r.id == route.id);
    if (idx >= 0) {
      list[idx] = route;
    } else {
      list.add(route);
    }
    await updateFrontendNavigation(
      domainId,
      current.navigation.copyWith(routes: list),
    );
  }

  /// Supprime la route [routeId] et nettoie les références parentales, shells et politique d'erreur.
  Future<void> deleteFrontendRoute(String domainId, String routeId) async {
    final current = frontendDesignForDomain(domainId);
    if (current.navigation.routeById(routeId) == null) return;
    final nextRoutes = <FrontendRouteSpec>[
      for (final r in current.navigation.routes)
        if (r.id != routeId)
          (r.parentRouteId == routeId ? r.copyWith(parentRouteId: '') : r),
    ];
    final nextShells = <FrontendShellSpec>[
      for (final s in current.navigation.shells)
        s.copyWith(
          homeRouteId: s.homeRouteId == routeId ? '' : s.homeRouteId,
          postLoginRouteId: s.postLoginRouteId == routeId
              ? ''
              : s.postLoginRouteId,
        ),
    ];
    final nextGuards = <FrontendRouteGuardSpec>[
      for (final g in current.navigation.guards)
        g.redirectRouteId == routeId ? g.copyWith(redirectRouteId: '') : g,
    ];
    final policy = current.navigation.errorPolicy;
    final nextPolicy = policy.copyWith(
      notFoundRouteId: policy.notFoundRouteId == routeId
          ? ''
          : policy.notFoundRouteId,
      forbiddenRouteId: policy.forbiddenRouteId == routeId
          ? ''
          : policy.forbiddenRouteId,
      unauthorizedRedirectRouteId: policy.unauthorizedRedirectRouteId == routeId
          ? ''
          : policy.unauthorizedRedirectRouteId,
    );
    await updateFrontendNavigation(
      domainId,
      current.navigation.copyWith(
        shells: nextShells,
        routes: nextRoutes,
        guards: nextGuards,
        errorPolicy: nextPolicy,
      ),
    );
  }

  /// Crée ou met à jour un guard de navigation [guard] dans le domaine [domainId].
  Future<void> upsertFrontendGuard(
    String domainId,
    FrontendRouteGuardSpec guard,
  ) async {
    guard.validate();
    final current = frontendDesignForDomain(domainId);
    final list = List<FrontendRouteGuardSpec>.from(current.navigation.guards);
    final idx = list.indexWhere((g) => g.id == guard.id);
    if (idx >= 0) {
      list[idx] = guard;
    } else {
      list.add(guard);
    }
    await updateFrontendNavigation(
      domainId,
      current.navigation.copyWith(guards: list),
    );
  }

  /// Supprime le guard [guardId] et le retire de toutes les routes du domaine.
  Future<void> deleteFrontendGuard(String domainId, String guardId) async {
    final current = frontendDesignForDomain(domainId);
    if (current.navigation.guardById(guardId) == null) return;
    final nextGuards = <FrontendRouteGuardSpec>[
      for (final g in current.navigation.guards)
        if (g.id != guardId) g,
    ];
    final nextRoutes = <FrontendRouteSpec>[
      for (final r in current.navigation.routes)
        if (r.guardIds.contains(guardId))
          r.copyWith(
            guardIds: [
              for (final id in r.guardIds)
                if (id != guardId) id,
            ],
          )
        else
          r,
    ];
    await updateFrontendNavigation(
      domainId,
      current.navigation.copyWith(guards: nextGuards, routes: nextRoutes),
    );
  }

  /// Active ou désactive le guard [guardId] sur la route [routeId] (matrice Routes × Guards).
  Future<void> toggleFrontendRouteGuard(
    String domainId, {
    required String routeId,
    required String guardId,
  }) async {
    final current = frontendDesignForDomain(domainId);
    final route = current.navigation.routeById(routeId);
    if (route == null) return;
    final nextGuardIds = List<String>.from(route.guardIds);
    if (nextGuardIds.contains(guardId)) {
      nextGuardIds.remove(guardId);
    } else {
      nextGuardIds.add(guardId);
    }
    await upsertFrontendRoute(domainId, route.copyWith(guardIds: nextGuardIds));
  }

  /// Crée ou met à jour un deep link [deepLink] dans le domaine [domainId].
  Future<void> upsertFrontendDeepLink(
    String domainId,
    FrontendDeepLinkSpec deepLink,
  ) async {
    deepLink.validate();
    final current = frontendDesignForDomain(domainId);
    final list = List<FrontendDeepLinkSpec>.from(current.navigation.deepLinks);
    final idx = list.indexWhere((d) => d.id == deepLink.id);
    if (idx >= 0) {
      list[idx] = deepLink;
    } else {
      list.add(deepLink);
    }
    await updateFrontendNavigation(
      domainId,
      current.navigation.copyWith(deepLinks: list),
    );
  }

  /// Supprime le deep link [deepLinkId] du domaine [domainId].
  Future<void> deleteFrontendDeepLink(
    String domainId,
    String deepLinkId,
  ) async {
    final current = frontendDesignForDomain(domainId);
    final nextLinks = <FrontendDeepLinkSpec>[
      for (final d in current.navigation.deepLinks)
        if (d.id != deepLinkId) d,
    ];
    if (nextLinks.length == current.navigation.deepLinks.length) return;
    await updateFrontendNavigation(
      domainId,
      current.navigation.copyWith(deepLinks: nextLinks),
    );
  }

  /// Met à jour la politique d'erreurs de navigation (404/403/401/500) du domaine [domainId].
  Future<void> updateFrontendNavigationErrorPolicy(
    String domainId,
    FrontendNavigationErrorPolicy policy,
  ) async {
    policy.validate();
    final current = frontendDesignForDomain(domainId);
    await updateFrontendNavigation(
      domainId,
      current.navigation.copyWith(errorPolicy: policy),
    );
  }

  /// Enregistre atomiquement des octets d'image [bytes] dans le magasin de maquettes du workspace.
  Future<FrontendMockupSnapshot> attachFrontendMockupFromBytes({
    required Uint8List bytes,
    required String label,
    String fileName = 'mockup.png',
    String mimeType = 'image/png',
  }) => frontendMockupStore.saveFromBytes(
    bytes: bytes,
    label: label,
    fileName: fileName,
    mimeType: mimeType,
  );

  /// Convertit et persiste une pièce jointe [attachment] en [FrontendMockupSnapshot] local.
  Future<FrontendMockupSnapshot> attachFrontendMockupFromAttachment(
    VibeChatAttachment attachment, {
    String? label,
  }) => frontendMockupStore.saveFromAttachment(attachment, label: label);

  /// Promeut de manière non destructive la Spec UX du projet actif vers la conception Frontend de [domainId].
  Future<FrontendPromotionResult?> promoteActiveUxToFrontendDesign({
    required String domainId,
    String? targetApplicationId,
  }) async {
    final currentProject = _project;
    if (currentProject == null) return null;
    if (!_domainCatalog.domains.any((d) => d.id == domainId)) {
      throw FormatException('Domaine introuvable : $domainId');
    }
    final currentSpec = frontendDesignForDomain(domainId);
    final result = FrontendDesignPromoter.promoteFromProject(
      project: currentProject,
      current: currentSpec,
      targetApplicationId: targetApplicationId,
    );
    if (result.updatedSpec != currentSpec) {
      await updateFrontendDesign(domainId, result.updatedSpec);
    }
    return result;
  }

  Future<bool> _updateFrontendDesignChat(
    String domainId,
    FrontendDesignWorkspaceMode mode,
    List<SpecChatMessage> Function(List<SpecChatMessage> chat) transform,
  ) async {
    final domain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    if (domain == null) return false;
    final current = domain.frontendDesign ?? FrontendDesignSpec.empty;
    final nextSpec = switch (mode) {
      FrontendDesignWorkspaceMode.designSystem => current.copyWith(
        designSystemChat: transform(current.designSystemChat),
      ),
      FrontendDesignWorkspaceMode.screensAndForms => current.copyWith(
        screensChat: transform(current.screensChat),
      ),
      FrontendDesignWorkspaceMode.navigationAndGuards => current.copyWith(
        navigationChat: transform(current.navigationChat),
      ),
    };
    await updateFrontendDesign(domainId, nextSpec, recordUndo: false);
    return true;
  }

  /// Envoie un message (et d'éventuelles maquettes jointes ou référencées) à l'Architecte Frontend IA.
  Future<void> sendFrontendDesignMessage({
    required String domainId,
    required FrontendDesignWorkspaceMode mode,
    String? targetApplicationId,
    String? focusedScreenId,
    Set<String>? scopedScreenIds,
    required String text,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    List<FrontendMockupSnapshot> referencedMockups =
        const <FrontendMockupSnapshot>[],
    bool requestsMoreQuestions = false,
    String Function(String)? applyFocus,
  }) async {
    if (_isSending) return;
    final store = frontendMockupStore;
    final mergedAttachments = <VibeChatAttachment>[...attachments];
    final loadedMockupLabels = <String>[];
    for (final snapshot in referencedMockups) {
      final loaded = await store.toChatAttachment(snapshot);
      if (loaded == null) continue;
      final alreadyIncluded = mergedAttachments.any(
        (existing) =>
            (existing.path != null && existing.path == loaded.path) ||
            (existing.name == loaded.name &&
                listEquals(existing.bytes, loaded.bytes)),
      );
      if (!alreadyIncluded) {
        mergedAttachments.add(loaded);
      }
      loadedMockupLabels.add('${snapshot.label} (${snapshot.id})');
    }
    if (_isSending) return;

    final trimmed = text.trim();
    if (trimmed.isEmpty &&
        mergedAttachments.isEmpty &&
        !requestsMoreQuestions) {
      return;
    }
    final effectiveText = trimmed.isNotEmpty
        ? trimmed
        : (requestsMoreQuestions
              ? switch (mode) {
                  FrontendDesignWorkspaceMode.designSystem => 'Pose-moi des questions pour concevoir et affiner le Design System et les composants UI.',
                  FrontendDesignWorkspaceMode.screensAndForms => 'Pose-moi des questions pour concevoir et affiner les écrans, vues et formulaires Frontend.',
                  FrontendDesignWorkspaceMode.navigationAndGuards => 'Pose-moi des questions pour concevoir et affiner les shells, routes typées, guards et deep links.',
                }
              : 'Analyse visuellement les maquettes jointes et complète le Design System, les composants UI et/ou les écrans Frontend.');
    final promptInput = loadedMockupLabels.isEmpty
        ? effectiveText
        : '$effectiveText\n\nMaquettes référencées jointes : ${loadedMockupLabels.join(', ')}';

    await _runFrontendDesignTurn(
      domainId: domainId,
      mode: mode,
      targetApplicationId: targetApplicationId,
      focusedScreenId: focusedScreenId,
      scopedScreenIds: scopedScreenIds,
      userDisplayText: effectiveText,
      promptInput: applyFocus?.call(promptInput) ?? promptInput,
      attachments: mergedAttachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: requestsMoreQuestions,
    );
  }

  /// Soumet les réponses d'un questionnaire du chat Conception Frontend.
  Future<void> submitFrontendDesignAskUserAnswers({
    required String domainId,
    required FrontendDesignWorkspaceMode mode,
    String? targetApplicationId,
    String? focusedScreenId,
    Set<String>? scopedScreenIds,
    required String messageId,
    required Map<String, Object?> answers,
    bool usedDefaults = false,
    bool askMore = false,
    String Function(String)? applyFocus,
  }) async {
    if (_isSending) return;
    final target = frontendDesignChat(
      domainId: domainId,
      mode: mode,
    ).where((m) => m.id == messageId).firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final summary =
        'Réponses enregistrées :\n${askUser.formatDisplaySummary(answers, usedDefaults: usedDefaults)}';
    final prompt = _buildAskUserPromptInput(summary, answers);
    await _runFrontendDesignTurn(
      domainId: domainId,
      mode: mode,
      targetApplicationId: targetApplicationId,
      focusedScreenId: focusedScreenId,
      scopedScreenIds: scopedScreenIds,
      userDisplayText: askMore
          ? '$summary\n(+ questions complémentaires demandées)'
          : summary,
      promptInput: applyFocus?.call(prompt) ?? prompt,
      afterAskUserReply: !askMore,
      forceFollowUpQuestions: askMore,
      answered: target.copyWith(
        askUserAnswers: answers,
        askUserUsedDefaults: usedDefaults,
        askUserRequestedMore: askMore,
      ),
    );
  }

  /// Ignore un questionnaire du chat Conception Frontend en appliquant ses valeurs par défaut.
  Future<void> skipFrontendDesignAskUser({
    required String domainId,
    required FrontendDesignWorkspaceMode mode,
    String? targetApplicationId,
    String? focusedScreenId,
    Set<String>? scopedScreenIds,
    required String messageId,
    String Function(String)? applyFocus,
  }) async {
    if (_isSending) return;
    final target = frontendDesignChat(
      domainId: domainId,
      mode: mode,
    ).where((m) => m.id == messageId).firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final defaults = askUser.defaultAnswers();
    final prompt =
        'Valeurs par défaut retenues :\n${askUser.formatDisplaySummary(defaults, usedDefaults: true)}';
    await _runFrontendDesignTurn(
      domainId: domainId,
      mode: mode,
      targetApplicationId: targetApplicationId,
      focusedScreenId: focusedScreenId,
      scopedScreenIds: scopedScreenIds,
      userDisplayText: 'Valeurs par défaut appliquées.',
      promptInput: applyFocus?.call(prompt) ?? prompt,
      afterAskUserReply: true,
      answered: target.copyWith(
        askUserAnswers: defaults,
        askUserUsedDefaults: true,
        askUserDismissed: true,
      ),
    );
  }

  /// Relance le dernier tour en erreur du chat Conception Frontend.
  Future<void> retryLastFrontendDesignTurn({
    required String domainId,
    required FrontendDesignWorkspaceMode mode,
    String? targetApplicationId,
    String? focusedScreenId,
    Set<String>? scopedScreenIds,
  }) async {
    if (_isSending) return;
    final lastUser = frontendDesignChat(domainId: domainId, mode: mode)
        .lastWhere(
          (m) => m.isUser,
          orElse: () => SpecChatMessage(
            id: '',
            isUser: true,
            text: 'La tentative précédente a échoué. Corrige le format JSON et mets à jour la conception Frontend.',
          ),
        );
    await _runFrontendDesignTurn(
      domainId: domainId,
      mode: mode,
      targetApplicationId: targetApplicationId,
      focusedScreenId: focusedScreenId,
      scopedScreenIds: scopedScreenIds,
      userDisplayText: 'Reprise de la génération suite à erreur…',
      promptInput:
          '${(lastUser.promptText ?? lastUser.text).trim()}\n\nNOTE DE REPRISE : corrige l’erreur précédente et renvoie strictement un JSON valide.',
      attachments: lastUser.attachments,
      afterAskUserReply: false,
    );
  }

  /// Efface l'historique du chat Conception Frontend pour [domainId] et [mode].
  Future<void> clearFrontendDesignChat({
    required String domainId,
    required FrontendDesignWorkspaceMode mode,
  }) async {
    if (_refusePageEdit()) return;
    if (_isSending) return;
    _lastSentAiContexts.remove(_frontendDesignContextKey(domainId, mode));
    await _updateFrontendDesignChat(domainId, mode, (_) => const []);
  }

  Future<void> _runFrontendDesignTurn({
    required String domainId,
    required FrontendDesignWorkspaceMode mode,
    String? targetApplicationId,
    String? focusedScreenId,
    Set<String>? scopedScreenIds,
    required String userDisplayText,
    required String promptInput,
    required bool afterAskUserReply,
    bool forceFollowUpQuestions = false,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    SpecChatMessage? answered,
  }) async {
    if (_refusePageEdit()) return;
    final initialDomain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    if (initialDomain == null) return;

    String buildPrompt({required bool afterReply}) {
      final currentDomain = _domainCatalog.domains
          .where((d) => d.id == domainId)
          .firstOrNull;
      if (currentDomain == null) return '';
      return FrontendDesignAiAgent.buildTurnPrompt(
        catalog: _domainCatalog,
        domain: currentDomain,
        mode: mode,
        targetApplicationId: targetApplicationId,
        focusedScreenId: focusedScreenId,
        scopedScreenIds: scopedScreenIds,
        history: frontendDesignChat(domainId: domainId, mode: mode),
        userInput: promptInput,
        modelPreferences: _modelPreferences,
        questioningLevel: _questioningLevel,
        afterAskUserReply: afterReply,
        forceFollowUpQuestions: forceFollowUpQuestions,
        activeProject: _project,
        companyGlossary: _companyGlossary,
        adrCatalog: _adrCatalog,
      );
    }

    var currentPrompt = buildPrompt(afterReply: afterAskUserReply);
    final userMessage = SpecChatMessage(
      id: 'femsg_${shortid.generate()}',
      isUser: true,
      text: userDisplayText,
      promptText: promptInput,
      attachments: attachments,
      requestsMoreQuestions: forceFollowUpQuestions,
    );
    final turnToolTraces = <VibeToolTrace>[];
    final priorCauses = <String>[];
    Future<bool> append(SpecChatMessage message) =>
        _updateFrontendDesignChat(domainId, mode, (chat) => [...chat, message]);

    final activeProject = _project;
    final activeTools = activeProject != null
        ? FrontendDesignAiAgent.toolNames
        : FrontendDesignAiAgent.workspaceToolNames;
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
    _sendingFrontendDesignKey = _frontendDesignScopeKey(domainId, mode);
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingStage = null;
    _streamingMessage = null;
    _streamingStatus = switch (mode) {
      FrontendDesignWorkspaceMode.designSystem =>
        'Conception Design System & Composants (${initialDomain.name})…',
      FrontendDesignWorkspaceMode.screensAndForms =>
        'Conception Écrans & Formulaires (${initialDomain.name})…',
      FrontendDesignWorkspaceMode.navigationAndGuards =>
        'Conception Navigation, Shell & Guards (${initialDomain.name})…',
    };
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();

    try {
      await _runDomainCatalogUndoBatch(() async {
      final started = await _updateFrontendDesignChat(
        domainId,
        mode,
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
            stage: SpecForgeStage.specifications,
            prompt: currentPrompt,
            attachments: attachments,
            registry: registry,
            toolTraces: turnToolTraces,
            patchStatus: 'Mise à jour de la conception Frontend…',
            systemInstructionOverride:
                FrontendDesignAiAgent.systemInstructionFor(mode),
            staticGuideOverride: FrontendDesignAiAgent.staticGuideFor(mode),
            allowedToolNames: activeTools,
            contextScopeKey: _frontendDesignContextKey(domainId, mode),
            contextTitle:
                'Architecte Frontend (${mode.label}) · ${initialDomain.name}',
          );
          final traces = List<VibeToolTrace>.unmodifiable(turnToolTraces);
          if (response == null) {
            final partial = parser.snapshot().message?.trim() ?? '';
            await append(
              SpecChatMessage(
                id: 'femsg_${shortid.generate()}',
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

          var nextSpec = frontendDesignForDomain(domainId);
          var patchSummary = '';
          final patch = response.specPatch;
          if (patch != null && patch.isNotEmpty) {
            final applied = FrontendDesignAiAgent.applyPatch(
              current: nextSpec,
              patch: patch,
              defaultApplicationId: targetApplicationId,
            );
            nextSpec = applied.updatedSpec;
            patchSummary = applied.summary;
          }
          final assistantMessage = SpecChatMessage(
            id: 'femsg_${shortid.generate()}',
            isUser: false,
            usage: _consumeActiveTurnUsage(),
            text: response.message,
            toolTraces: traces,
            askUser: response.askUser,
            appliedPatchSummary: patchSummary,
          );
          final finalSpec = switch (mode) {
            FrontendDesignWorkspaceMode.designSystem => nextSpec.copyWith(
              designSystemChat: [
                ...nextSpec.designSystemChat,
                assistantMessage,
              ],
            ),
            FrontendDesignWorkspaceMode.screensAndForms => nextSpec.copyWith(
              screensChat: [...nextSpec.screensChat, assistantMessage],
            ),
            FrontendDesignWorkspaceMode.navigationAndGuards =>
              nextSpec.copyWith(
                navigationChat: [...nextSpec.navigationChat, assistantMessage],
              ),
          };
          await updateFrontendDesign(domainId, finalSpec);
          return;
        } catch (error, stack) {
          final cause = _describeErrorCause(error);
          priorCauses.add(
            'Tentative ${attempt + 1} (${error.runtimeType}) : $cause',
          );
          saveError(
            '[SpecForge Frontend Design IA] Tentative ${attempt + 1}/${SpecForgeController.maxRecoveryAttempts} : $cause',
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
                  idea: initialDomain.name,
                  name: initialDomain.name,
                  id: 'fe_retry_$domainId',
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
              id: 'femsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text:
                  'Erreur lors de l’appel à l’Architecte Frontend '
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
      _sendingFrontendDesignKey = null;
      _sendingStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }
}
