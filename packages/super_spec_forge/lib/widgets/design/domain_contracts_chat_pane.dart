/// Volet de chat IA dédié au catalogue « Modèles & Contrats » d'un domaine
/// applicatif ([DomainContractsChatPane]) : audit, complétion DSL/DTO, actions
/// rapides contextuelles et changement d'états des objets (direct ou via IA).
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_schema_dsl/super_schema_dsl.dart';

import '../../models/collab/workshop_collab_target.dart';
import '../../models/domain_catalog.dart';
import '../../models/domain_contracts.dart';
import '../../models/domain_layer_spec.dart';
import '../../services/spec_design_drift_analyzer.dart';
import '../../services/spec_forge_controller.dart';
import '../collab/workshop_collab_target_factory.dart';
import '../spec_ai_context_dialog.dart';
import '../spec_chat_widgets.dart';
import '../spec_chat_focus.dart';
import '../spec_forge_glass.dart';
import '../spec_forge_prism_scope.dart';
import '../spec_stage_quick_actions.dart';
import 'contract_entry_view.dart';

/// Conversation unifiée avec l'Architecte Catalogue Modèles & Contrats pour
/// auditer, enrichir le DSL (`models`, `components`, `dto`, `message`), gérer
/// les titres/versions/services et faire évoluer les états d'avancement des objets.
class DomainContractsChatPane extends StatefulWidget {
  /// Crée le volet de chat IA connecté à [controller] pour [domain].
  const DomainContractsChatPane({
    required this.controller,
    required this.domain,
    required this.onCollapse,
    this.selectedServiceId,
    this.specDriftReport,
    this.pickAttachments,
    this.pasteAttachments,
    this.hasClipboardMedia,
    this.pasteClipboardMedia,
    super.key,
  });

  /// Contrôleur principal.
  final SpecForgeController controller;

  /// Domaine applicatif actuellement consulté.
  final FunctionalDomain domain;

  /// Filtre service backend actif dans le fil d'Ariane (`null` = Domaine global).
  final String? selectedServiceId;

  /// Rapport de dérive amont Spec ↔ Design pour ce domaine.
  final DomainSpecDriftReport? specDriftReport;

  /// Callback repliant le volet de chat sur son rail latéral gauche.
  final VoidCallback onCollapse;

  /// Sélecteurs injectables de pièces jointes et presse-papiers (tests).
  final Future<List<VibeChatAttachment>> Function()? pickAttachments;
  final Future<List<VibeChatAttachment>> Function()? pasteAttachments;
  final bool Function()? hasClipboardMedia;
  final Future<List<VibeChatAttachment>> Function()? pasteClipboardMedia;

  @override
  State<DomainContractsChatPane> createState() =>
      _DomainContractsChatPaneState();
}

class _DomainContractsChatPaneState extends State<DomainContractsChatPane> {
  static const String _keyPrefix = 'domain-contracts-chat';

  final ScrollController _scroll = ScrollController();
  int _lastCount = 0;

  SpecForgeController get _controller => widget.controller;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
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
      _controller.sendDomainContractsMessage(
        widget.domain.id,
        text,
        selectedServiceId: widget.selectedServiceId,
        attachments: attachments,
        requestsMoreQuestions: requestsMoreQuestions,
        applyFocus: SpecChatFocus.read(context).addToPrompt,
      ),
    );
  }

  List<String> _emptyStatePrompts(
    DomainContracts document,
    List<Microservice> backendServices,
  ) {
    final entries = <JsonNode>[
      for (final g in document.groups) ...g.children,
    ];
    final hasProject = _controller.project != null;
    if (entries.isEmpty) {
      return <String>[
        hasProject
            ? 'Propose le catalogue initial Modèles, Composants et DTOs pour « ${widget.domain.name} » à partir du projet actif « ${_controller.project!.name} ».'
            : 'Aide-moi à concevoir le catalogue initial Modèles, Composants et DTOs du domaine « ${widget.domain.name} » en me posant des questions de cadrage.',
        'Crée la structure de base (models, components, dto, message) avec titres, versions 0.1.0 et états de départ.',
      ];
    }

    final missingTitlesCount = entries
        .where(
          (e) => (document.details[e.id]?.title.trim() ?? '').isEmpty,
        )
        .length;
    final hasDrift = widget.specDriftReport?.hasAnyDrift ?? false;
    final modelsCount = entries.where((e) => e.type == 'model').length;

    return <String>[
      'Audite le catalogue de ${entries.length} contrat(s) avec `audit_domain_contracts_catalog` (types DSL, titres, couverture DTO, Couche Domain, gouvernance Glossaire et cohérence des états).',
      'Évalue la complétude réelle des contrats et mets à jour leurs états d’avancement (`design`, `validation`, `code`, `delivery`) de façon cohérente.',
      if (modelsCount > 0)
        'Propose les DTOs manquants (`createxdto`, `updatexdto`, `xresponsedto`, `xlistitemdto`, `xquerydto`) pour les $modelsCount modèle(s) du domaine.',
      if (hasDrift)
        'Analyse la dérive amont Spec ↔ Design et propose les ajustements de contrats et d’états à appliquer.',
      if (missingTitlesCount > 0)
        'Complète les titres métier manquants ($missingTitlesCount contrat(s)) et harmonise les versions${backendServices.isNotEmpty ? ' et services backend' : ''}.',
    ];
  }

  List<SpecChatQuickAction> _buildQuickActions({
    required DomainContracts document,
    required List<Microservice> backendServices,
    required bool canEdit,
  }) {
    final entries = <JsonNode>[
      for (final g in document.groups) ...g.children,
    ];
    final modelsCount = entries.where((e) => e.type == 'model').length;
    final missingTitles = entries
        .where((e) => (document.details[e.id]?.title.trim() ?? '').isEmpty)
        .length;
    final hasDrift = widget.specDriftReport?.hasAnyDrift ?? false;
    final missingDomainLayer = entries
        .where(
          (e) =>
              HexagonalDomainLayerSpec.isEligibleType(e.type) &&
              document.domainLayerFor(e).totalItemsCount == 0,
        )
        .length;

    return <SpecChatQuickAction>[
      SpecChatQuickAction(
        id: 'domain-contracts-qa-audit',
        label: 'Auditer',
        tooltip:
            'Lance un audit complet du catalogue (types DSL, titres, DTOs manquants, Couche Domain, états et Gouvernance Glossaire).',
        icon: Icons.fact_check_outlined,
        isPrimary: true,
        onPressed: () => _send(
          'Exécute `audit_domain_contracts_catalog` et présente un audit structuré du catalogue « ${widget.domain.name} » (types DSL, DTOs manquants, Couches Domain absentes, titres, cohérence des états et dérives Spec).',
        ),
      ),
      if (entries.isNotEmpty)
        SpecChatQuickAction(
          id: 'domain-contracts-qa-states',
          label: 'États des objets…',
          tooltip:
              'Changer en masse ou sur une sélection les états d’avancement (Conception, Validation, Code, Livraison) et versions des contrats, directement ou via l’IA.',
          icon: Icons.published_with_changes_rounded,
          isPrimary: true,
          onPressed: () => unawaited(
            _openBulkStatesDialog(
              document: document,
              backendServices: backendServices,
              canEdit: canEdit,
            ),
          ),
        ),
      if (entries.isEmpty)
        SpecChatQuickAction(
          id: 'domain-contracts-qa-seed',
          label: 'Proposer contrats',
          tooltip:
              'Génère un premier catalogue cohérent (models, components, dto, message) à partir du domaine et du projet actif.',
          icon: Icons.auto_awesome_outlined,
          onPressed: () => _send(
            'Propose un premier catalogue complet de Modèles, Composants et DTOs pour « ${widget.domain.name} » avec leurs titres métier et versions initiales.',
          ),
        )
      else if (modelsCount > 0)
        SpecChatQuickAction(
          id: 'domain-contracts-qa-dtos',
          label: 'Compléter DTOs',
          tooltip:
              'Identifie et ajoute les DTOs manquants (createxdto, updatexdto, xresponsedto, xlistitemdto, xquerydto) pour les modèles existants.',
          icon: Icons.add_box_outlined,
          onPressed: () => _send(
            'Identifie les modèles sans couverture DTO complète et ajoute les DTOs pertinents (`createxdto`, `updatexdto`, `xresponsedto`, `xlistitemdto`) avec leurs titres métier.',
          ),
        ),
      if (hasDrift)
        SpecChatQuickAction(
          id: 'domain-contracts-qa-drift',
          label: 'Aligner dérive Spec',
          tooltip:
              'Examine les contrats modifiés en amont côté Spec et propose les ajustements de catalogue et de statuts.',
          icon: Icons.sync_problem_rounded,
          onPressed: () => _send(
            'Inspecte les contrats présentant une dérive amont Spec ↔ Design (`onlyDrifted: true`), explique les impacts et propose les mises à jour de contrats et de statuts (ex. repasser Validation/Code en cours ou à faire).',
          ),
        ),
      if (missingTitles > 0 || (missingDomainLayer > 0 && entries.isNotEmpty))
        SpecChatQuickAction(
          id: 'domain-contracts-qa-enrich',
          label: missingTitles > 0
              ? 'Titres ($missingTitles)'
              : 'Synthèse états',
          tooltip: missingTitles > 0
              ? 'Complète automatiquement les $missingTitles titre(s) métier manquant(s) et vérifie le rattachement aux services.'
              : 'Évalue la complétude des contrats (attributs, Couche Domain, RG) et aligne leurs états d’avancement.',
          icon: missingTitles > 0
              ? Icons.label_outline_rounded
              : Icons.tune_rounded,
          onPressed: () => _send(
            missingTitles > 0
                ? 'Complète les $missingTitles titre(s) métier manquant(s) dans le catalogue et vérifie la cohérence des types DSL et des services backend associés.'
                : 'Inspecte la complétude de chaque contrat (attributs, Couche Domain, RG) via `inspect_domain_contracts_catalog` puis mets à jour les états (`design`, `validation`, `code`, `delivery`) de façon réaliste.',
          ),
        ),
    ];
  }

  Future<void> _openBulkStatesDialog({
    required DomainContracts document,
    required List<Microservice> backendServices,
    required bool canEdit,
  }) async {
    final result = await showDialog<_BulkStatesDialogResult>(
      context: context,
      builder: (dialogCtx) => _BulkContractStatesDialog(
        domainName: widget.domain.name,
        document: document,
        backendServices: backendServices,
        initialServiceId: widget.selectedServiceId,
        canEditDirectly: canEdit,
      ),
    );
    if (!mounted || result == null) return;

    if (result.delegateToAi) {
      _send(result.aiPrompt);
      return;
    }

    try {
      final applied = await _controller.bulkUpdateDomainContractStates(
        widget.domain.id,
        contractRefs: result.contractIds,
        matchGroup: result.matchGroup,
        matchType: result.matchType,
        matchService: result.matchService,
        hasMatchService: result.hasMatchService,
        applyToAll: result.applyToAll,
        states: result.states,
        version: result.version,
        serviceRef: result.serviceRef,
        hasServiceUpdate: result.hasServiceUpdate,
      );
      if (!mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              applied.hasChanges
                  ? '${applied.updatedCount} contrat(s) mis à jour.'
                  : 'Aucun changement à appliquer sur les contrats ciblés.',
            ),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 3),
          ),
        );
    } on Exception catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Impossible de mettre à jour les états : $error'),
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final document = widget.domain.contracts ?? DomainContracts.empty;
    final backendServices = _controller.domainCatalog.backendServicesForDomain(
      widget.domain.id,
    );
    final domainId = widget.domain.id;
    final serviceId = widget.selectedServiceId;
    final focus = SpecChatFocus.watch(context);
    final selectedService = serviceId == null
        ? null
        : backendServices
              .where((s) => s.id == widget.selectedServiceId)
              .firstOrNull;
    final messages = _controller.domainContractsChat(widget.domain.id);
    if (messages.length != _lastCount) {
      _lastCount = messages.length;
      _scrollToBottom();
    }
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final canEdit = SpecForgePrismScope.of(context).canEdit;
    final busy = _controller.isSending;
    final sendingThis = _controller.isSendingDomainContracts(widget.domain.id);
    final totalContracts = document.groups.fold<int>(
      0,
      (sum, g) => sum + g.children.length,
    );
    final subtitle = selectedService != null
        ? '${widget.domain.name} · ${selectedService.name} ($totalContracts)'
        : '${widget.domain.name} · $totalContracts contrat(s)';
    final emptyPrompts = _emptyStatePrompts(document, backendServices);
    final quickActions = _buildQuickActions(
      document: document,
      backendServices: backendServices,
      canEdit: canEdit,
    );

    return Column(
      key: const ValueKey('$_keyPrefix-pane'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          color: SpecForgeGlass.fill(colors),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                spacing: 8,
                children: [
                  Icon(Icons.schema_outlined, size: 18, color: colors.primary),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Architecte Modèles & Contrats',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.onSurfaceVariant,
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
                          : () => _controller.clearDomainContractsChat(
                              widget.domain.id,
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
                          .inspectDomainContractsAiContext(
                            widget.domain.id,
                            selectedServiceId: widget.selectedServiceId,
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
                        'Pilotez le catalogue Modèles & Contrats avec l’IA : '
                        'ajoutez ou refactorisez des modèles, composants, DTOs et messages, '
                        'auditez la cohérence du DSL et faites évoluer en 1 clic ou en masse '
                        'les états d’avancement (Conception, Validation, Code, Livraison) et versions.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final (i, prompt) in emptyPrompts.indexed)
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
                        agentTitle: 'Architecte Modèles & Contrats',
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
                          _controller.submitDomainContractsAskUserAnswers(
                            widget.domain.id,
                            message.id,
                            answers,
                            selectedServiceId: widget.selectedServiceId,
                                        applyFocus: focus.addToPrompt,
                          ),
                      onAskMore: (answers) =>
                          _controller.submitDomainContractsAskUserAnswers(
                            widget.domain.id,
                            message.id,
                            answers,
                            selectedServiceId: widget.selectedServiceId,
                            askMore: true,
                            applyFocus: focus.addToPrompt,
                          ),
                      onSkipAskUser: () =>
                          _controller.skipDomainContractsAskUser(
                            widget.domain.id,
                            message.id,
                            selectedServiceId: widget.selectedServiceId,
                            applyFocus: focus.addToPrompt,
                          ),
                      onRetry: () => _controller.retryLastDomainContractsTurn(
                        widget.domain.id,
                        selectedServiceId: widget.selectedServiceId,
                      ),
                    );
                  },
                ),
        ),
        SpecChatComposer(
          quickActions: SpecChatQuickActionsBar(
            barKey: const ValueKey('$_keyPrefix-quick-actions'),
            actions: quickActions,
            sending: busy,
          ),
          conversationUsages: messages.map((m) => m.usage),
          workshopCollab: WorkshopCollabTargetFactory.build(
            controller: _controller,
            scopeKey: focus.items.isEmpty || serviceId == null
                ? 'domain_contracts:$domainId'
                : 'domain_contracts:$domainId:service:$serviceId',
            workshopKind: SpecWorkshopKind.domainModel,
            title: 'Modèles & Contrats · ${widget.domain.name}',
            contextInspectionBuilder: () =>
                _controller.inspectDomainContractsAiContext(
                  domainId,
                  selectedServiceId: serviceId,
                ),
            onApplyToNativeAgent: (prompt) =>
                _controller.sendDomainContractsMessage(
                  domainId,
                  prompt,
                  selectedServiceId: serviceId,
                  applyFocus: focus.addToPrompt,
                ),
          ),
          keyPrefix: _keyPrefix,
          sending: busy,
          hintText:
              'Ajouter un DTO, auditer le catalogue ou changer les états des objets…',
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

enum _BulkTargetScope { all, byGroup, byType, byService, manualSelection }

class _BulkStatesDialogResult {
  const _BulkStatesDialogResult({
    this.delegateToAi = false,
    this.aiPrompt = '',
    this.contractIds = const <String>[],
    this.matchGroup,
    this.matchType,
    this.matchService,
    this.hasMatchService = false,
    this.applyToAll = false,
    this.states = const <ContractStage, ContractStatus>{},
    this.version,
    this.serviceRef,
    this.hasServiceUpdate = false,
  });

  final bool delegateToAi;
  final String aiPrompt;
  final List<String> contractIds;
  final String? matchGroup;
  final String? matchType;
  final Object? matchService;
  final bool hasMatchService;
  final bool applyToAll;
  final Map<ContractStage, ContractStatus> states;
  final String? version;
  final Object? serviceRef;
  final bool hasServiceUpdate;
}

class _BulkContractStatesDialog extends StatefulWidget {
  const _BulkContractStatesDialog({
    required this.domainName,
    required this.document,
    required this.backendServices,
    required this.canEditDirectly,
    this.initialServiceId,
  });

  final String domainName;
  final DomainContracts document;
  final List<Microservice> backendServices;
  final String? initialServiceId;
  final bool canEditDirectly;

  @override
  State<_BulkContractStatesDialog> createState() =>
      _BulkContractStatesDialogState();
}

class _BulkContractStatesDialogState extends State<_BulkContractStatesDialog> {
  _BulkTargetScope _scope = _BulkTargetScope.all;
  String? _selectedGroup;
  String? _selectedType;
  String _selectedMatchService = '';
  final Set<String> _manualIds = <String>{};
  final Map<ContractStage, ContractStatus?> _stageOverrides =
      <ContractStage, ContractStatus?>{
        for (final st in ContractStage.values) st: null,
      };
  final TextEditingController _versionCtrl = TextEditingController();
  bool _updateService = false;
  String _nextServiceValue = '';
  String? _versionError;

  List<JsonNode> get _allEntries => <JsonNode>[
    for (final g in widget.document.groups) ...g.children,
  ];

  @override
  void initState() {
    super.initState();
    _selectedGroup = widget.document.groups
        .where((g) => g.children.isNotEmpty)
        .map((g) => g.name)
        .firstOrNull;
    _selectedType = _allEntries.map((e) => e.type).firstOrNull;
    if (widget.initialServiceId != null) {
      _scope = _BulkTargetScope.byService;
      _selectedMatchService = widget.initialServiceId!;
    }
  }

  @override
  void dispose() {
    _versionCtrl.dispose();
    super.dispose();
  }

  List<JsonNode> _matchedEntries() {
    final entries = _allEntries;
    switch (_scope) {
      case _BulkTargetScope.all:
        return entries;
      case _BulkTargetScope.byGroup:
        if (_selectedGroup == null) return const <JsonNode>[];
        return entries
            .where((e) => e.parent?.name == _selectedGroup)
            .toList(growable: false);
      case _BulkTargetScope.byType:
        if (_selectedType == null) return const <JsonNode>[];
        return entries
            .where((e) => e.type == _selectedType)
            .toList(growable: false);
      case _BulkTargetScope.byService:
        return entries.where((e) {
          final svcId = widget.document.details[e.id]?.serviceId;
          return _selectedMatchService.isEmpty
              ? svcId == null
              : svcId == _selectedMatchService;
        }).toList(growable: false);
      case _BulkTargetScope.manualSelection:
        return entries
            .where((e) => _manualIds.contains(e.id))
            .toList(growable: false);
    }
  }

  Map<ContractStage, ContractStatus> get _effectiveStates =>
      <ContractStage, ContractStatus>{
        for (final entry in _stageOverrides.entries)
          if (entry.value != null) entry.key: entry.value!,
      };

  bool get _hasAnyMutation =>
      _effectiveStates.isNotEmpty ||
      _versionCtrl.text.trim().isNotEmpty ||
      _updateService;

  void _applyDirect() {
    final versionText = _versionCtrl.text.trim();
    if (versionText.isNotEmpty &&
        !ContractDetails.versionPattern.hasMatch(versionText)) {
      setState(
        () => _versionError = 'Format attendu : x.y.z (ex. 1.0.0)',
      );
      return;
    }
    Navigator.of(context).pop(
      _BulkStatesDialogResult(
        contractIds: _scope == _BulkTargetScope.manualSelection
            ? _manualIds.toList(growable: false)
            : const <String>[],
        matchGroup: _scope == _BulkTargetScope.byGroup ? _selectedGroup : null,
        matchType: _scope == _BulkTargetScope.byType ? _selectedType : null,
        matchService: _scope == _BulkTargetScope.byService
            ? (_selectedMatchService.isEmpty ? 'global' : _selectedMatchService)
            : null,
        hasMatchService: _scope == _BulkTargetScope.byService,
        applyToAll: _scope == _BulkTargetScope.all,
        states: _effectiveStates,
        version: versionText.isEmpty ? null : versionText,
        serviceRef: _updateService
            ? (_nextServiceValue.isEmpty ? 'global' : _nextServiceValue)
            : null,
        hasServiceUpdate: _updateService,
      ),
    );
  }

  void _delegateToAi() {
    final matched = _matchedEntries();
    final scopeDesc = switch (_scope) {
      _BulkTargetScope.all => 'tous les contrats du domaine',
      _BulkTargetScope.byGroup => 'les contrats de la rubrique « $_selectedGroup »',
      _BulkTargetScope.byType => 'les contrats de type « $_selectedType »',
      _BulkTargetScope.byService =>
        _selectedMatchService.isEmpty
            ? 'les contrats partagés du Domaine applicatif global'
            : 'les contrats du service « ${widget.backendServices.where((s) => s.id == _selectedMatchService).map((s) => s.name).firstOrNull ?? _selectedMatchService} »',
      _BulkTargetScope.manualSelection =>
        'les contrats sélectionnés (${matched.map((e) => e.name).join(', ')})',
    };
    final desiredStates = _effectiveStates;
    final prompt = desiredStates.isEmpty
        ? 'Inspecte la complétude réelle (attributs, Couche Domain, RG, dérive Spec) de $scopeDesc via `inspect_domain_contracts_catalog`, puis mets à jour leurs états d’avancement (`design`, `validation`, `code`, `delivery`) de manière cohérente via `update_domain_contract_states`.'
        : 'Mets à jour $scopeDesc en appliquant les états suivants via `update_domain_contract_states` : '
              '${desiredStates.entries.map((e) => '${contractStageLabels[e.key]}=${contractStatusLabels[e.value]}').join(', ')}'
              '${_versionCtrl.text.trim().isNotEmpty ? ' et version ${_versionCtrl.text.trim()}' : ''}.';
    Navigator.of(context).pop(
      _BulkStatesDialogResult(delegateToAi: true, aiPrompt: prompt),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final matched = _matchedEntries();
    final nonEmptyGroups = widget.document.groups
        .where((g) => g.children.isNotEmpty)
        .map((g) => g.name)
        .toList();
    final presentTypes = <String>{
      for (final e in _allEntries) e.type,
    }.toList()..sort();

    return AlertDialog(
      key: const ValueKey('domain-contracts-bulk-states-dialog'),
      title: Row(
        spacing: 8,
        children: [
          Icon(Icons.published_with_changes_rounded, color: colors.primary),
          Expanded(
            child: Text(
              'Changer les états des objets — ${widget.domainName}',
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 14,
            children: [
              // 1. Périmètre ciblé
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '1. Périmètre ciblé',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Container(
                        key: const ValueKey(
                          'domain-contracts-bulk-matched-count',
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: colors.primaryContainer,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '${matched.length} objet(s) ciblé(s)',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.onPrimaryContainer,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      ChoiceChip(
                        key: const ValueKey('bulk-scope-all'),
                        label: Text('Tous (${_allEntries.length})'),
                        selected: _scope == _BulkTargetScope.all,
                        onSelected: (_) =>
                            setState(() => _scope = _BulkTargetScope.all),
                      ),
                      if (nonEmptyGroups.isNotEmpty)
                        ChoiceChip(
                          key: const ValueKey('bulk-scope-group'),
                          label: const Text('Par rubrique'),
                          selected: _scope == _BulkTargetScope.byGroup,
                          onSelected: (_) => setState(
                            () => _scope = _BulkTargetScope.byGroup,
                          ),
                        ),
                      if (presentTypes.isNotEmpty)
                        ChoiceChip(
                          key: const ValueKey('bulk-scope-type'),
                          label: const Text('Par type'),
                          selected: _scope == _BulkTargetScope.byType,
                          onSelected: (_) =>
                              setState(() => _scope = _BulkTargetScope.byType),
                        ),
                      if (widget.backendServices.isNotEmpty)
                        ChoiceChip(
                          key: const ValueKey('bulk-scope-service'),
                          label: const Text('Par service'),
                          selected: _scope == _BulkTargetScope.byService,
                          onSelected: (_) => setState(
                            () => _scope = _BulkTargetScope.byService,
                          ),
                        ),
                      ChoiceChip(
                        key: const ValueKey('bulk-scope-manual'),
                        label: Text('Sélection (${_manualIds.length})'),
                        selected: _scope == _BulkTargetScope.manualSelection,
                        onSelected: (_) => setState(
                          () => _scope = _BulkTargetScope.manualSelection,
                        ),
                      ),
                    ],
                  ),
                  if (_scope == _BulkTargetScope.byGroup &&
                      nonEmptyGroups.isNotEmpty)
                    DropdownButtonFormField<String>(
                      key: const ValueKey('bulk-group-dropdown'),
                      initialValue: _selectedGroup,
                      decoration: const InputDecoration(
                        labelText: 'Rubrique DSL',
                        isDense: true,
                      ),
                      items: [
                        for (final g in nonEmptyGroups)
                          DropdownMenuItem(value: g, child: Text(g)),
                      ],
                      onChanged: (v) => setState(() => _selectedGroup = v),
                    ),
                  if (_scope == _BulkTargetScope.byType &&
                      presentTypes.isNotEmpty)
                    DropdownButtonFormField<String>(
                      key: const ValueKey('bulk-type-dropdown'),
                      initialValue: _selectedType,
                      decoration: const InputDecoration(
                        labelText: 'Type DSL',
                        isDense: true,
                      ),
                      items: [
                        for (final t in presentTypes)
                          DropdownMenuItem(value: t, child: Text(t)),
                      ],
                      onChanged: (v) => setState(() => _selectedType = v),
                    ),
                  if (_scope == _BulkTargetScope.byService)
                    DropdownButtonFormField<String>(
                      key: const ValueKey('bulk-service-dropdown'),
                      initialValue: _selectedMatchService,
                      decoration: const InputDecoration(
                        labelText: 'Service backend filtré',
                        isDense: true,
                      ),
                      items: [
                        const DropdownMenuItem(
                          value: '',
                          child: Text('Domaine applicatif global (partagé)'),
                        ),
                        for (final svc in widget.backendServices)
                          DropdownMenuItem(
                            value: svc.id,
                            child: Text(svc.name),
                          ),
                      ],
                      onChanged: (v) =>
                          setState(() => _selectedMatchService = v ?? ''),
                    ),
                  if (_scope == _BulkTargetScope.manualSelection)
                    Container(
                      constraints: const BoxConstraints(maxHeight: 160),
                      decoration: BoxDecoration(
                        border: Border.all(color: colors.outlineVariant),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: ListView(
                        shrinkWrap: true,
                        children: [
                          for (final entry in _allEntries)
                            CheckboxListTile(
                              key: ValueKey('bulk-manual-${entry.id}'),
                              dense: true,
                              controlAffinity: ListTileControlAffinity.leading,
                              value: _manualIds.contains(entry.id),
                              title: Text(
                                entry.name,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                '${entry.parent?.name ?? ''} · ${entry.type}',
                                style: theme.textTheme.labelSmall,
                              ),
                              onChanged: (checked) => setState(() {
                                if (checked == true) {
                                  _manualIds.add(entry.id);
                                } else {
                                  _manualIds.remove(entry.id);
                                }
                              }),
                            ),
                        ],
                      ),
                    ),
                ],
              ),

              const Divider(height: 1),

              // 2. États d'avancement à appliquer
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  Text(
                    '2. États d’avancement à appliquer',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  for (final stage in ContractStage.values)
                    Row(
                      spacing: 8,
                      children: [
                        Icon(
                          contractStageIcons[stage],
                          size: 16,
                          color: _stageOverrides[stage] == null
                              ? colors.onSurfaceVariant
                              : contractStatusColor(
                                  _stageOverrides[stage],
                                  colors,
                                ),
                        ),
                        SizedBox(
                          width: 96,
                          child: Text(
                            contractStageLabels[stage] ?? stage.name,
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Wrap(
                            spacing: 4,
                            runSpacing: 4,
                            children: [
                              ChoiceChip(
                                key: ValueKey('bulk-stage-${stage.name}-keep'),
                                label: const Text('Inchangé'),
                                visualDensity: VisualDensity.compact,
                                selected: _stageOverrides[stage] == null,
                                onSelected: (_) => setState(
                                  () => _stageOverrides[stage] = null,
                                ),
                              ),
                              for (final status in ContractStatus.values)
                                ChoiceChip(
                                  key: ValueKey(
                                    'bulk-stage-${stage.name}-${status.name}',
                                  ),
                                  label: Text(
                                    contractStatusLabels[status] ?? status.name,
                                  ),
                                  visualDensity: VisualDensity.compact,
                                  selected: _stageOverrides[stage] == status,
                                  onSelected: (_) => setState(
                                    () => _stageOverrides[stage] = status,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                ],
              ),

              const Divider(height: 1),

              // 3. Version / service optionnels
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 12,
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('bulk-version-field'),
                      controller: _versionCtrl,
                      decoration: InputDecoration(
                        labelText: 'Version (optionnelle)',
                        hintText: 'ex. 1.0.0 (vide = inchangée)',
                        errorText: _versionError,
                        isDense: true,
                      ),
                      onChanged: (_) => setState(() => _versionError = null),
                    ),
                  ),
                  if (widget.backendServices.isNotEmpty)
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 4,
                        children: [
                          CheckboxListTile(
                            key: const ValueKey('bulk-update-service-toggle'),
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            title: Text(
                              'Changer aussi le service',
                              style: theme.textTheme.bodySmall,
                            ),
                            value: _updateService,
                            onChanged: (v) =>
                                setState(() => _updateService = v == true),
                          ),
                          if (_updateService)
                            DropdownButtonFormField<String>(
                              key: const ValueKey('bulk-target-service-dropdown'),
                              initialValue: _nextServiceValue,
                              decoration: const InputDecoration(isDense: true),
                              items: [
                                const DropdownMenuItem(
                                  value: '',
                                  child: Text('Domaine global (partagé)'),
                                ),
                                for (final svc in widget.backendServices)
                                  DropdownMenuItem(
                                    value: svc.id,
                                    child: Text(svc.name),
                                  ),
                              ],
                              onChanged: (v) => setState(
                                () => _nextServiceValue = v ?? '',
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        OutlinedButton.icon(
          key: const ValueKey('bulk-states-ask-ai-btn'),
          onPressed: matched.isEmpty ? null : _delegateToAi,
          icon: const Icon(Icons.auto_awesome_outlined, size: 16),
          label: const Text('Évaluer avec l’IA'),
        ),
        if (widget.canEditDirectly)
          FilledButton.icon(
            key: const ValueKey('bulk-states-apply-btn'),
            onPressed: matched.isEmpty || !_hasAnyMutation
                ? null
                : _applyDirect,
            icon: const Icon(Icons.check_rounded, size: 16),
            label: Text('Appliquer (${matched.length})'),
          ),
      ],
    );
  }
}
