/// Volet de chat IA dédié à la page Design « Systèmes & Services »
/// ([SystemsServicesChatPane]).
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../../ai/systems_services_ai.dart';
import '../../models/architecture_decision_record.dart';
import '../../models/collab/workshop_collab_target.dart';
import '../../models/domain_catalog.dart';
import '../../models/spec_forge_project.dart';
import '../../services/spec_forge_controller.dart';
import '../collab/workshop_collab_target_factory.dart';
import '../spec_ai_context_dialog.dart';
import '../spec_chat_widgets.dart';
import '../spec_stage_quick_actions.dart';
import 'applicatif_card.dart' show iconForApplicatifKind;

final RegExp _infraKindHintRegex = RegExp(
  r'\b(bigquery|cloud storage|s3|minio|mongodb|mongo|postgres|postgresql|mysql|mariadb|redis|elastic|elasticsearch|opensearch|sql|database|bdd|pubsub|pub/sub|kafka|rabbitmq|nats|broker|queue|gateway|secret manager|vault|keycloak|grafana|camunda|matomo|metabase|n8n)\b',
  caseSensitive: false,
);

/// Construit les actions rapides contextuelles du chat IA de l'atelier
/// « Applicatifs » ([SystemsServicesChatPane]) pour le domaine [domain] (ou
/// tous les domaines lorsque [domain] vaut `null`), en tenant compte d'un
/// éventuel focus multi-applicatifs ([focusedServices]).
List<SpecChatQuickAction> buildSystemsServicesQuickActions({
  required FunctionalDomain? domain,
  required DomainCatalog catalog,
  required Set<DomainSystemKind> activeFilterKinds,
  required ValueChanged<String> onSendPrompt,
  List<Microservice> focusedServices = const <Microservice>[],
  SpecForgeProject? activeProject,
  AdrCatalog? adrCatalog,
}) {
  final allScopedSystems = domain == null
      ? catalog.microservices
      : catalog.microservices.where((s) => s.domainId == domain.id).toList();
  final hasFocus = focusedServices.isNotEmpty;
  final targetSystems = hasFocus ? focusedServices : allScopedSystems;
  final hasSystems = targetSystems.isNotEmpty;

  final scopeTitle = domain == null
      ? 'tous les domaines du workspace'
      : '« ${domain.name} »';
  final focusTargetDesc = hasFocus
      ? 'les ${focusedServices.length} applicatif(s) ciblé(s) (${focusedServices.map((s) => '« ${s.name} »').join(', ')})'
      : scopeTitle;
  final sourceHint = activeProject != null
      ? (domain == null
            ? 'du projet « ${activeProject.name} » et de l’ensemble des domaines du workspace'
            : 'du projet « ${activeProject.name} » et du domaine applicatif « ${domain.name} »')
      : (domain == null
            ? 'de l’ensemble des domaines du workspace'
            : 'du domaine applicatif « ${domain.name} »');
  final focusLabel = activeFilterKinds.isEmpty
      ? 'Toutes les catégories'
      : (activeFilterKinds.length == 1
            ? activeFilterKinds.first.shortLabel
            : activeFilterKinds.map((k) => k.shortLabel).join(', '));
  final hasInfraOrWorkers = allScopedSystems.any(
    (s) => s.kind.isDataStore || s.kind.isMessaging || s.kind.isWorker,
  );
  final reclassifySuspects = targetSystems
      .where(
        (s) =>
            s.kind.isExternal &&
            _infraKindHintRegex.hasMatch(
              '${s.name} ${s.serviceCode} ${s.description}',
            ),
      )
      .toList();
  final incompleteMetadata = targetSystems
      .where(
        (s) =>
            s.description.trim().isEmpty ||
            (s.kind.isOffTheShelf && s.vendor.trim().isEmpty),
      )
      .toList();
  final unstackedInternals = catalog.techStacks.isEmpty
      ? const <Microservice>[]
      : targetSystems
            .where(
              (s) =>
                  !s.kind.isOffTheShelf &&
                  (s.techStackId == null || s.techStackId!.trim().isEmpty),
            )
            .toList();
  final hasDomainAdrs =
      adrCatalog != null &&
      (domain == null
          ? adrCatalog.records.any((a) => a.status == AdrStatus.accepted)
          : adrCatalog.acceptedForDomain(domain.id).isNotEmpty);

  return <SpecChatQuickAction>[
    SpecChatQuickAction(
      id: 'ss-qa-discover',
      label: hasFocus
          ? 'Enrichir (${focusedServices.length} ciblé${focusedServices.length > 1 ? 's' : ''})'
          : (!hasSystems
                ? 'Cartographier les applicatifs'
                : (activeFilterKinds.isNotEmpty
                      ? 'Enrichir ($focusLabel)'
                      : 'Enrichir les applicatifs')),
      tooltip: hasFocus
          ? 'Compléter et affiner les ${focusedServices.length} applicatif(s) ciblé(s) dans le focus IA'
          : 'Inventorier ou compléter les composants applicatifs, briques data/infra et systèmes externes sur le périmètre affiché',
      icon: Icons.apps_rounded,
      isPrimary: true,
      onPressed: () => onSendPrompt(
        hasFocus
            ? 'Enrichis et affine $focusTargetDesc (description de responsabilité, catégorie, fournisseur/stack) sans modifier les autres applicatifs.'
            : (activeFilterKinds.isNotEmpty
                  ? 'Enrichis uniquement les catégories « $focusLabel » à partir $sourceHint, en complétant les composants manquants sans dupliquer l’existant.'
                  : (hasSystems
                        ? 'Enrichis la cartographie des applicatifs à partir $sourceHint (Canaux, Backend, Données & Infra, Externes) en complétant les composants manquants sans dupliquer l’existant.'
                        : 'Cartographie les applications externes, Tools openSource, fronts (Web / Mobile), BFF, services/monolithe, workers, bases/stockages et brokers/bus à partir $sourceHint.')),
      ),
    ),
    SpecChatQuickAction(
      id: 'ss-qa-ext-oss',
      label: 'Externes & OSS (EXT-*)',
      tooltip:
          'Identifier les applications externes et outils open-source évoqués dans le projet pour alimenter les post-its EXT-* de l’Event Storming',
      icon: Icons.cloud_outlined,
      onPressed: () => onSendPrompt(
        'Identifie et complète les applications externes (`externalApp` : PSP, email/SMS, ERP, CRM, CIAM…) et Tools openSource (`openSourceTool`) évoqués dans $sourceHint (Event Storming, exigences, règles métier et ADR) pour préparer des post-its EXT-* complets.',
      ),
    ),
    SpecChatQuickAction(
      id: 'ss-qa-data-infra',
      label: hasInfraOrWorkers
          ? 'Compléter Données, Brokers & Workers'
          : 'Ajouter Données, Brokers & Workers',
      tooltip:
          'Recenser les bases de données/stockages (`dataStore`), brokers/bus/gateways (`messaging`) et batchs/workers/CLI (`worker`)',
      icon: Icons.storage_rounded,
      onPressed: () => onSendPrompt(
        'Identifie et complète les bases de données, caches et stockages (`dataStore`), les brokers/bus/gateways (`messaging`) et les batchs/workers/CLI internes (`worker`) nécessaires pour $scopeTitle en renseignant `vendor` et une description claire.',
      ),
    ),
    SpecChatQuickAction(
      id: 'ss-qa-slicing',
      label: 'Challenger découpage',
      tooltip:
          'Évaluer la cohérence du découpage entre Fronts Web/Mobile, BFF, (Micro)Services, Monolithe modulaire et Workers',
      icon: Icons.compare_arrows_rounded,
      onPressed: () => onSendPrompt(
        'Évalue et challenge le découpage entre Fronts Web/Mobile, BFF éventuel, (Micro)Services ou Monolithe modulaire et Workers/CLI pour $focusTargetDesc, et propose les ajustements réalistes.',
      ),
    ),
    if (hasSystems)
      SpecChatQuickAction(
        id: 'ss-qa-reclassify',
        label: reclassifySuspects.isNotEmpty
            ? 'Reclassifier (${reclassifySuspects.length} à vérifier)'
            : 'Vérifier les 10 catégories',
        tooltip:
            'Auditer le `kind` de chaque applicatif selon les 10 catégories (ex. reclasser BDD/stockage en `dataStore`, brokers en `messaging`, OSS en `openSourceTool`)',
        icon: Icons.category_outlined,
        onPressed: () => onSendPrompt(
          reclassifySuspects.isNotEmpty
              ? 'Audite la catégorie (`kind`) sur $focusTargetDesc selon les 10 catégories strictes (`dataStore`, `messaging`, `openSourceTool`, `worker`, `externalApp`, etc.) — en particulier : ${reclassifySuspects.map((s) => '« ${s.name} » (${s.serviceCode})').join(', ')} — et corrige leur `kind` dans `systems` en conservant leur `id`, `domainId` et `serviceCode`.'
              : 'Audite la catégorie (`kind`) de chaque applicatif sur $focusTargetDesc selon les 10 catégories strictes (`webFront`, `mobileApp`, `bff`, `microservice`, `monolith`, `worker`, `dataStore`, `messaging`, `externalApp`, `openSourceTool`) et corrige toute classification imprécise en conservant les `id` et `domainId`.',
        ),
      ),
    if (incompleteMetadata.isNotEmpty)
      SpecChatQuickAction(
        id: 'ss-qa-vendors-desc',
        label: 'Compléter éditeurs & desc. (${incompleteMetadata.length})',
        tooltip:
            'Renseigner `vendor` et une description de responsabilité sur les ${incompleteMetadata.length} applicatif(s) incomplet(s)',
        icon: Icons.edit_note_rounded,
        onPressed: () => onSendPrompt(
          'Complète le champ `vendor` (fournisseur/éditeur/projet pour `externalApp`, `dataStore`, `messaging`, `openSourceTool`) et une `description` précise de responsabilité pour les applicatifs incomplets : ${incompleteMetadata.take(8).map((s) => '« ${s.name} » (${s.serviceCode})').join(', ')}${incompleteMetadata.length > 8 ? '…' : ''}. Conserve leurs `id` et `domainId` existants.',
        ),
      ),
    if (unstackedInternals.isNotEmpty)
      SpecChatQuickAction(
        id: 'ss-qa-stacks',
        label: 'Associer stacks (${unstackedInternals.length})',
        tooltip:
            'Affecter les stacks techniques existantes du workspace aux ${unstackedInternals.length} composant(s) interne(s) sans stack',
        icon: Icons.layers_outlined,
        onPressed: () => onSendPrompt(
          'Associe une `techStackId` existante du workspace (sans en inventer) aux composants internes sans stack (${unstackedInternals.take(8).map((s) => '« ${s.name} »').join(', ')}${unstackedInternals.length > 8 ? '…' : ''}) en cohérence avec les ADR.',
        ),
      ),
    if (targetSystems.length >= 2 || hasDomainAdrs)
      SpecChatQuickAction(
        id: 'ss-qa-adr-dups',
        label: hasDomainAdrs ? 'Aligner ADR & doublons' : 'Nettoyer doublons',
        tooltip:
            'Croiser les ADR applicables (`inspect_adr`) pour vérifier la conformité des briques et nettoyer les doublons ou composants obsolètes',
        icon: Icons.fact_check_outlined,
        onPressed: () => onSendPrompt(
          'Consulte les ADR applicables (`inspect_adr`) pour vérifier la conformité de $focusTargetDesc, identifie les doublons ou briques obsolètes et propose les mises à jour ou suppressions (`systems` / `removeSystems`).',
        ),
      ),
  ];
}

/// Conversation unifiée avec l'Architecte Urbaniste SI pour recenser et
/// structurer les applications externes (`EXT-*`), fronts Web/Mobile, BFF,
/// microservices et applications monolithiques du domaine en cours (ou de tous
/// les domaines), avec focus multi-applicatifs optionnel.
class SystemsServicesChatPane extends StatefulWidget {
  /// Crée le volet de chat pour [domain] (ou tous les domaines si `null`).
  const SystemsServicesChatPane({
    required this.controller,
    required this.domain,
    required this.activeFilterKinds,
    required this.onCollapse,
    this.focusedServices = const <Microservice>[],
    this.onRemoveFocusedService,
    this.onClearFocusedServices,
    this.pickAttachments,
    this.pasteAttachments,
    this.hasClipboardMedia,
    this.pasteClipboardMedia,
    super.key,
  });

  /// Contrôleur principal.
  final SpecForgeController controller;

  /// Domaine fonctionnel sélectionné, ou `null` en mode « Tous les domaines ».
  final FunctionalDomain? domain;

  /// Catégories actuellement filtrées à droite (vide = toutes).
  final Set<DomainSystemKind> activeFilterKinds;

  /// Applicatifs explicitement ciblés pour le focus prioritaire IA.
  final List<Microservice> focusedServices;

  /// Retire un applicatif du focus prioritaire IA.
  final ValueChanged<String>? onRemoveFocusedService;

  /// Vide complètement le focus prioritaire IA.
  final VoidCallback? onClearFocusedServices;

  /// Callback repliant le volet de chat sur son rail latéral.
  final VoidCallback onCollapse;

  /// Sélecteurs injectables de pièces jointes et presse-papiers (tests).
  final Future<List<VibeChatAttachment>> Function()? pickAttachments;
  final Future<List<VibeChatAttachment>> Function()? pasteAttachments;
  final bool Function()? hasClipboardMedia;
  final Future<List<VibeChatAttachment>> Function()? pasteClipboardMedia;

  @override
  State<SystemsServicesChatPane> createState() =>
      _SystemsServicesChatPaneState();
}

class _SystemsServicesChatPaneState extends State<SystemsServicesChatPane> {
  static const String _keyPrefix = 'systems-services-chat';

  final ScrollController _scroll = ScrollController();
  int _lastCount = 0;

  SpecForgeController get _controller => widget.controller;

  String get _scopeId =>
      widget.domain?.id ?? SystemsServicesAiAgent.allDomainsScopeId;

  String get _scopeDisplayName => widget.domain?.name ?? 'Tous les domaines';

  List<String> get _focusedServiceIds => [
    for (final s in widget.focusedServices) s.id,
  ];

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  List<String> _quickPrompts() {
    final hasProject = _controller.project != null;
    final dom = widget.domain;
    final sourceHint = hasProject
        ? (dom == null
              ? 'du projet « ${_controller.project!.name} » et de tous les domaines du workspace'
              : 'du projet « ${_controller.project!.name} » et du domaine applicatif « ${dom.name} »')
        : (dom == null
              ? 'de l’ensemble des domaines du workspace'
              : 'du domaine applicatif « ${dom.name} »');
    return <String>[
      'Cartographie les applications externes, Tools openSource, fronts (Web / Mobile), BFF et services/monolithe à partir $sourceHint.',
      'Identifie les applications externes (PSP, email/SMS, ERP) et Tools openSource (Keycloak, Kafka, MinIO…) pour préparer les post-its EXT-* de l’Event Storming.',
      'Propose un découpage réaliste entre Fronts, BFF éventuel, Tools openSource et (Micro)Services ou Monolithe modulaire pour ${dom == null ? 'le workspace' : '« ${dom.name} »'}.',
    ];
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  void _send(
    String text, {
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    bool requestsMoreQuestions = false,
  }) {
    if (_controller.isSending) return;
    unawaited(
      _controller.sendSystemsServicesMessage(
        _scopeId,
        text,
        attachments: attachments,
        requestsMoreQuestions: requestsMoreQuestions,
        focusedServiceIds: _focusedServiceIds,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final messages = _controller.systemsServicesChat(_scopeId);
    if (messages.length != _lastCount) {
      _lastCount = messages.length;
      _scrollToBottom();
    }
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final busy = _controller.isSending;
    final sendingThis = _controller.isSendingSystemsServices(_scopeId);
    final prompts = _quickPrompts();
    final focusLabel = widget.focusedServices.isNotEmpty
        ? '${widget.focusedServices.length} applicatif${widget.focusedServices.length > 1 ? 's' : ''} ciblé${widget.focusedServices.length > 1 ? 's' : ''}'
        : (widget.activeFilterKinds.isEmpty
              ? 'Toutes les catégories'
              : (widget.activeFilterKinds.length == 1
                    ? widget.activeFilterKinds.first.label
                    : widget.activeFilterKinds
                          .map((k) => k.shortLabel)
                          .join(', ')));
    final domainsById = <String, FunctionalDomain>{
      for (final d in _controller.domainCatalog.domains) d.id: d,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          color: colors.surfaceContainerLow,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                spacing: 8,
                children: [
                  Icon(Icons.apps_rounded, size: 18, color: colors.primary),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Architecte Urbaniste · $_scopeDisplayName',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'Focus : $focusLabel',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: widget.focusedServices.isNotEmpty
                                ? colors.primary
                                : colors.onSurfaceVariant,
                            fontWeight: widget.focusedServices.isNotEmpty
                                ? FontWeight.w600
                                : FontWeight.normal,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (messages.isNotEmpty)
                    IconButton(
                      key: const ValueKey('$_keyPrefix-clear'),
                      tooltip: 'Effacer la conversation',
                      icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                      onPressed: busy
                          ? null
                          : () => _controller.clearSystemsServicesChat(
                              _scopeId,
                            ),
                    ),
                  IconButton(
                    key: const ValueKey('$_keyPrefix-collapse'),
                    tooltip: 'Masquer le chat IA',
                    icon: const Icon(Icons.chevron_left_rounded, size: 20),
                    onPressed: widget.onCollapse,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SpecChatContextButton(
                    keyPrefix: _keyPrefix,
                    onPressed: () {
                      final inspection = _controller
                          .inspectSystemsServicesAiContext(
                            _scopeId,
                            focusedServiceIds: _focusedServiceIds,
                          );
                      if (inspection != null) {
                        showSpecAiContextDialog(
                          context,
                          inspection: inspection,
                        );
                      }
                    },
                  ),
                  if (messages.isNotEmpty)
                    OutlinedButton.icon(
                      key: const ValueKey('$_keyPrefix-ask-more'),
                      onPressed: busy
                          ? null
                          : () => _send('', requestsMoreQuestions: true),
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      icon: const Icon(Icons.quiz_outlined, size: 15),
                      label: const Text('+ Questions'),
                    ),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1, thickness: 1),
        Expanded(
          child: messages.isEmpty && !sendingThis
              ? SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 12,
                    children: [
                      Text(
                        'Décrivez votre paysage applicatif ou utilisez une suggestion ci-dessous pour '
                        'définir les applications externes et Tools openSource (utilisables en `EXT-*` '
                        'dans l’Event Storming), les fronts Web/Mobile, les BFF, les microservices '
                        'et les applications monolithiques de $_scopeDisplayName. '
                        'Cliquez sur une ou plusieurs cartes à droite pour cibler un focus IA prioritaire.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final (i, prompt) in prompts.indexed)
                            ActionChip(
                              key: ValueKey('$_keyPrefix-quick-$i'),
                              label: Text(prompt),
                              onPressed: busy ? null : () => _send(prompt),
                            ),
                        ],
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.all(12),
                  itemCount: messages.length + (sendingThis ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (index == messages.length) {
                      return SpecStreamingBubble(
                        keyPrefix: _keyPrefix,
                        agentTitle: 'Architecte Urbaniste · $_scopeDisplayName',
                        status: _controller.streamingStatus,
                        partialText: _controller.streamingMessage,
                        toolTraces: _controller.streamingToolTraces,
                        startedAt: _controller.streamingStartedAt,
                        liveUsage: _controller.streamingLiveUsage,
                        streamedCharCount: _controller.streamingCharCount,
                        onStop: _controller.stopAiGeneration,
                      );
                    }
                    final message = messages[index];
                    return SpecChatMessageTile(
                      keyPrefix: _keyPrefix,
                      message: message,
                      sending: busy,
                      aiService: _controller.aiService,
                      onSubmitAskUser: (answers) =>
                          _controller.submitSystemsServicesAskUserAnswers(
                            _scopeId,
                            message.id,
                            answers,
                            focusedServiceIds: _focusedServiceIds,
                          ),
                      onAskMore: (answers) =>
                          _controller.submitSystemsServicesAskUserAnswers(
                            _scopeId,
                            message.id,
                            answers,
                            askMore: true,
                            focusedServiceIds: _focusedServiceIds,
                          ),
                      onSkipAskUser: () =>
                          _controller.skipSystemsServicesAskUser(
                            _scopeId,
                            message.id,
                            focusedServiceIds: _focusedServiceIds,
                          ),
                      onRetry: () => _controller.retryLastSystemsServicesTurn(
                        _scopeId,
                        focusedServiceIds: _focusedServiceIds,
                      ),
                    );
                  },
                ),
        ),
        if (widget.focusedServices.isNotEmpty)
          Container(
            key: const ValueKey('$_keyPrefix-focus-bar'),
            padding: const EdgeInsets.fromLTRB(12, 7, 8, 7),
            decoration: BoxDecoration(
              color: colors.primaryContainer.withValues(alpha: 0.32),
              border: Border(
                top: BorderSide(color: colors.primary.withValues(alpha: 0.35)),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 4,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.center_focus_strong_rounded,
                      size: 15,
                      color: colors.primary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Focus IA (${widget.focusedServices.length})',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    if (widget.onClearFocusedServices != null)
                      TextButton(
                        key: const ValueKey('$_keyPrefix-focus-clear'),
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: const Size(0, 24),
                        ),
                        onPressed: widget.onClearFocusedServices,
                        child: const Text('Tout retirer'),
                      ),
                  ],
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 80),
                  child: SingleChildScrollView(
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        for (final svc in widget.focusedServices)
                          InputChip(
                            key: ValueKey('$_keyPrefix-focus-chip-${svc.id}'),
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                            avatar: Icon(
                              iconForApplicatifKind(svc.kind),
                              size: 14,
                              color: colors.primary,
                            ),
                            label: Text(
                              widget.domain == null
                                  ? '${svc.name} · ${domainsById[svc.domainId]?.domainCode ?? svc.domainId}'
                                  : svc.name,
                              overflow: TextOverflow.ellipsis,
                            ),
                            onDeleted: widget.onRemoveFocusedService == null
                                ? null
                                : () => widget.onRemoveFocusedService!(svc.id),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        SpecChatQuickActionsBar(
          barKey: const ValueKey('$_keyPrefix-quick-actions'),
          sending: busy,
          actions: buildSystemsServicesQuickActions(
            domain: widget.domain,
            catalog: _controller.domainCatalog,
            activeFilterKinds: widget.activeFilterKinds,
            focusedServices: widget.focusedServices,
            activeProject: _controller.project,
            adrCatalog: _controller.adrCatalog,
            onSendPrompt: _send,
          ),
        ),
        SpecChatComposer(
          conversationUsages: messages.map((m) => m.usage),
          workshopCollab: WorkshopCollabTargetFactory.build(
            controller: _controller,
            scopeKey: 'systems_services:$_scopeId',
            workshopKind: SpecWorkshopKind.systemsServices,
            title: 'Applicatifs & Services · $_scopeDisplayName',
            contextInspectionBuilder: () =>
                _controller.inspectSystemsServicesAiContext(
                  _scopeId,
                  focusedServiceIds: _focusedServiceIds,
                ),
            onApplyToNativeAgent: (prompt) async => _send(prompt),
          ),
          keyPrefix: _keyPrefix,
          sending: busy,
          hintText: widget.focusedServices.isNotEmpty
              ? 'Agir sur ${widget.focusedServices.take(2).map((s) => s.name).join(', ')}${widget.focusedServices.length > 2 ? '…' : ''}…'
              : 'Définir les applicatifs de $_scopeDisplayName ($focusLabel)…',
          onSend: (text, attachments) => _send(text, attachments: attachments),
          onStop: _controller.stopAiGeneration,
          pickAttachments: widget.pickAttachments,
          pasteAttachments: widget.pasteAttachments,
          hasClipboardMedia: widget.hasClipboardMedia,
          pasteClipboardMedia: widget.pasteClipboardMedia,
        ),
      ],
    );
  }
}
