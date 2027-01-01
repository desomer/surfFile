/// Fiche détaillée d'un appel d'API externe ou publication sortante :
/// bandeau de rattachement (« Systèmes & Services » + création rapide, Port
/// sortant, Environnement) et 4 onglets (`Mapping Modèle ↔ API` en double arbre,
/// `Contrat externe`, `Résilience & Auth`, `Aperçu ACL & Spec`)
/// ([OutboundMappingDetailView]).
library;

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_extensions/super_container_extensions.dart'
    show SuperCode, SuperCodeConfig;
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_schema_dsl/super_schema_dsl.dart';

import '../../models/domain_catalog.dart';
import '../../models/domain_contracts.dart';
import '../../models/domain_inbound_endpoints.dart' show EndpointPropertyMeta;
import '../../models/domain_outbound_mappings.dart';
import '../../models/schema_type_index.dart';
import '../../models/spec_forge_project.dart';
import '../../models/value_object_spec.dart';
import '../../services/endpoint_usecase_links_resolver.dart';
import '../../services/exporters/endpoint_openapi_exporter.dart';
import '../../services/exporters/outbound_acl_exporter.dart';
import '../../services/spec_forge_controller.dart';
import '../spec_split_handle.dart';
import 'capability_links_dialog.dart';
import 'contract_entry_view.dart';
import 'domain_inbound_endpoints_editor.dart'
    show HttpMethodBadge, httpStatusCodeColor;
import 'endpoint_usecases_rules_tab.dart';
import 'outbound_dual_tree_mapper.dart';
import 'schema_type_pill.dart';

/// Page de détail d'un appel sortant ouverte depuis [DomainOutboundMappingsEditor].
class OutboundMappingDetailView extends StatefulWidget {
  /// Crée la fiche détaillée de [call] dans [domainId].
  const OutboundMappingDetailView({
    required this.controller,
    required this.domainId,
    required this.document,
    required this.call,
    this.onJumpToUseCase,
    this.onJumpToSaga,
    this.onJumpToBusinessRule,
    super.key,
  });

  /// Contrôleur principal.
  final SpecForgeController controller;

  /// Identifiant du domaine propriétaire.
  final String domainId;

  /// Dernier document de mappings sortants du domaine.
  final DomainOutboundMappings document;

  /// Nœud de l'appel sortant affiché.
  final JsonNode call;

  /// Callback de navigation directe vers un Use Case Design.
  final ValueChanged<CapabilityUseCaseJumpTarget>? onJumpToUseCase;

  /// Callback de navigation directe vers une Saga Design `(domainId, sagaId)`.
  final void Function(String domainId, String sagaId)? onJumpToSaga;

  /// Callback de navigation directe vers une règle de gestion.
  final ValueChanged<CapabilityBusinessRuleJumpTarget>? onJumpToBusinessRule;

  @override
  State<OutboundMappingDetailView> createState() =>
      _OutboundMappingDetailViewState();
}

enum _PreviewFormat { aclMarkdown, yaml, json }

class _OutboundMappingDetailViewState extends State<OutboundMappingDetailView>
    with TickerProviderStateMixin {
  late final TabController _topTabs;
  late final TabController _contractSubTabs;

  // Contrôleurs onglet Résilience & Auth / Documentation
  late final TextEditingController _titleCtrl;
  late final TextEditingController _portNameCtrl;
  late final TextEditingController _portMethodCtrl;
  late final TextEditingController _graphqlEndpointCtrl;
  late final TextEditingController _descriptionCtrl;
  late final TextEditingController _authHeaderCtrl;
  late final TextEditingController _secretKeyCtrl;
  late final TextEditingController _timeoutCtrl;
  late final TextEditingController _retriesCtrl;
  late final TextEditingController _cbThresholdCtrl;
  late final TextEditingController _idempotencyCtrl;
  late final TextEditingController _versionCtrl;

  double _reqCodeFraction = 0.32;
  double _resCodeFraction = 0.32;
  _PreviewFormat _previewFormat = _PreviewFormat.aclMarkdown;
  String _syncedCallId = '';
  List<SpecForgeProject> _workspaceProjects = const <SpecForgeProject>[];
  bool _loadingWorkspaceProjects = false;

  FunctionalDomain? get _domain => widget.controller.domainCatalog.domains
      .where((d) => d.id == widget.domainId)
      .firstOrNull;

  DomainOutboundMappings get _effectiveDocument =>
      _domain?.outboundMappings ?? widget.document;

  JsonNode get _effectiveCall =>
      _effectiveDocument.callById(widget.call.id) ?? widget.call;

  OutboundCallDetails get _effectiveDetails =>
      _effectiveDocument.detailsFor(_effectiveCall.id);

  List<ValueObjectSpec> get _valueObjects => [
    for (final item in widget.controller.domainCatalog
        .resolvedValueObjectsForDomain(widget.domainId))
      item.spec,
  ];

  Set<String> get _externalTypes {
    final set = <String>{};
    final contracts = _domain?.contracts;
    if (contracts != null) {
      for (final g in contracts.groups) {
        for (final e in g.children) {
          set.add(DomainContracts.technicalNameOf(e));
          set.add(e.name);
        }
      }
    }
    for (final vo in _valueObjects) {
      set.add(vo.technicalName);
    }
    set.addAll(_effectiveDocument.schemaTypeNames);
    return set;
  }

  List<Microservice> get _availableServices => [
    for (final s in widget.controller.domainCatalog.microservices)
      if (s.domainId == widget.domainId || s.kind.isOffTheShelf) s,
  ];

  List<LogicalEnvironment> get _availableEnvironments {
    final configured = widget.controller.domainCatalog.environments
        .where((e) => e.domainId == widget.domainId)
        .toList();
    if (configured.isNotEmpty) return configured;
    return [
      LogicalEnvironment(
        id: 'default-prod',
        domainId: widget.domainId,
        environmentCode: 'prod',
        name: 'Prod',
      ),
      LogicalEnvironment(
        id: 'default-staging',
        domainId: widget.domainId,
        environmentCode: 'staging',
        name: 'Staging',
      ),
    ];
  }

  LogicalEnvironment get _activeEnvironment {
    final envs = _availableEnvironments;
    final id = _effectiveDetails.environmentId;
    if (id != null && id.isNotEmpty) {
      final found = envs
          .where((e) => e.id == id || e.environmentCode == id)
          .firstOrNull;
      if (found != null) return found;
    }
    return envs.first;
  }

  List<JsonNode> _parseSafely(String yaml) {
    if (yaml.trim().isEmpty) return const [];
    try {
      return Yaml2JsonSchemasParser(externalTypes: _externalTypes).parse(yaml);
    } on FormatException {
      return const [];
    }
  }

  @override
  void initState() {
    super.initState();
    _topTabs = TabController(length: 5, vsync: this);
    _contractSubTabs = TabController(length: 3, vsync: this);
    _titleCtrl = TextEditingController();
    _portNameCtrl = TextEditingController();
    _portMethodCtrl = TextEditingController();
    _graphqlEndpointCtrl = TextEditingController();
    _descriptionCtrl = TextEditingController();
    _authHeaderCtrl = TextEditingController();
    _secretKeyCtrl = TextEditingController();
    _timeoutCtrl = TextEditingController();
    _retriesCtrl = TextEditingController();
    _cbThresholdCtrl = TextEditingController();
    _idempotencyCtrl = TextEditingController();
    _versionCtrl = TextEditingController();
    _workspaceProjects = <SpecForgeProject>[
      if (widget.controller.project != null) widget.controller.project!,
      ...widget.controller.cachedWorkspaceProjects,
    ];
    _syncControllers(force: true);
    widget.controller.addListener(_onControllerChanged);
    unawaited(_loadWorkspaceProjects());
  }

  Future<void> _loadWorkspaceProjects() async {
    if (mounted) setState(() => _loadingWorkspaceProjects = true);
    try {
      final loaded = await widget.controller.loadAllWorkspaceProjects();
      if (!mounted) return;
      setState(() {
        _workspaceProjects = <SpecForgeProject>[
          if (widget.controller.project != null) widget.controller.project!,
          ...loaded,
        ];
        _loadingWorkspaceProjects = false;
      });
    } on Object {
      if (!mounted) return;
      setState(() => _loadingWorkspaceProjects = false);
    }
  }

  @override
  void didUpdateWidget(OutboundMappingDetailView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
    }
    if (oldWidget.call.id != widget.call.id ||
        oldWidget.domainId != widget.domainId) {
      _syncControllers(force: true);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    _topTabs.dispose();
    _contractSubTabs.dispose();
    _titleCtrl.dispose();
    _portNameCtrl.dispose();
    _portMethodCtrl.dispose();
    _graphqlEndpointCtrl.dispose();
    _descriptionCtrl.dispose();
    _authHeaderCtrl.dispose();
    _secretKeyCtrl.dispose();
    _timeoutCtrl.dispose();
    _retriesCtrl.dispose();
    _cbThresholdCtrl.dispose();
    _idempotencyCtrl.dispose();
    _versionCtrl.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) return;
    _syncControllers(force: false);
    setState(() {});
  }

  void _syncControllers({required bool force}) {
    final call = _effectiveCall;
    final d = _effectiveDetails;
    final switched = _syncedCallId != call.id;
    _syncedCallId = call.id;
    if (force || switched) {
      _titleCtrl.text = d.title;
      _portNameCtrl.text = d.outboundPortName;
      _portMethodCtrl.text = d.outboundPortMethod;
      _graphqlEndpointCtrl.text = d.effectiveGraphQlEndpoint;
      _descriptionCtrl.text = d.description;
      _authHeaderCtrl.text = d.resilience.authHeaderOrParam;
      _secretKeyCtrl.text = d.resilience.secretConfigKey;
      _timeoutCtrl.text = '${d.resilience.timeoutMs}';
      _retriesCtrl.text = '${d.resilience.maxRetries}';
      _cbThresholdCtrl.text = '${d.resilience.failureThreshold}';
      _idempotencyCtrl.text = d.resilience.idempotencyKeySource;
      _versionCtrl.text = d.version;
    }
  }

  Future<void> _saveDetails(OutboundCallDetails next) async {
    try {
      final doc = _effectiveDocument.withDetails(_effectiveCall.id, next);
      await widget.controller.updateDomainOutboundMappings(
        widget.domainId,
        doc,
      );
    } on Object catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text(e is FormatException ? e.message : '$e')),
      );
    }
  }

  Future<void> _changeMethod(String nextMethod) async {
    final call = _effectiveCall;
    if (DomainOutboundMappings.methodOf(call) == nextMethod) return;
    try {
      final doc = _effectiveDocument.edit(
        call,
        method: nextMethod,
        externalTypes: _externalTypes,
      );
      await widget.controller.updateDomainOutboundMappings(
        widget.domainId,
        doc,
      );
    } on Object catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text(e is FormatException ? e.message : '$e')),
      );
    }
  }

  Future<void> _cycleStage(ContractStage stage) async {
    final d = _effectiveDetails;
    final current = d.states[stage] ?? ContractStatus.pending;
    final next = switch (current) {
      ContractStatus.pending => ContractStatus.inProgress,
      ContractStatus.inProgress => ContractStatus.done,
      ContractStatus.done => ContractStatus.pending,
    };
    await _saveDetails(d.copyWith(states: {...d.states, stage: next}));
  }

  Future<void> _quickCreateExternalService() async {
    final created = await showDialog<
      ({String code, String name, String vendor, DomainSystemKind kind})
    >(
      context: context,
      builder: (_) => _QuickCreateExternalSystemDialog(
        suggestedCode: _effectiveCall.parent?.name ?? '',
      ),
    );
    if (created == null || !mounted) return;
    try {
      final service = await widget.controller.createDomainSystemService(
        domainId: widget.domainId,
        serviceCode: created.code,
        name: created.name,
        kind: created.kind,
        vendor: created.vendor,
      );
      if (!mounted) return;
      await _saveDetails(
        _effectiveDetails.copyWith(targetServiceId: service.id),
      );
    } on Object catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text(e is FormatException ? e.message : '$e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final domain = _domain;
    if (domain == null) {
      return const Center(child: Text('Domaine applicatif introuvable.'));
    }
    final call = _effectiveCall;
    final detail = _effectiveDetails;
    final isAsync = DomainOutboundMappings.isAsyncCall(call);
    final isGraphQl = DomainOutboundMappings.isGraphQlCall(call);
    final method = DomainOutboundMappings.methodOf(call);
    final choices = isAsync
        ? DomainOutboundMappings.asyncMethods
        : (isGraphQl
              ? DomainOutboundMappings.graphqlMethods
              : DomainOutboundMappings.httpMethods);
    final routePath = DomainOutboundMappings.openApiPathOf(call);
    final services = _availableServices;
    final linkedService = services
        .where((s) => s.id == detail.targetServiceId)
        .firstOrNull;
    final activeEnv = _activeEnvironment;
    final reqSections = _parseSafely(detail.requestSource);
    final resSections = _parseSafely(detail.responsesSource);
    final dependenciesSummary = EndpointUseCaseLinksResolver.resolveForOutbound(
      catalog: widget.controller.domainCatalog,
      domain: domain,
      call: call,
      details: detail,
      activeProject: widget.controller.project,
      workspaceProjects: _workspaceProjects,
      externalTypes: _externalTypes,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Onglets principaux
        Material(
          color: colors.surface,
          child: Container(
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: colors.outlineVariant)),
            ),
            child: TabBar(
              key: const ValueKey('outbound-detail-top-tabs'),
              controller: _topTabs,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              indicatorColor: colors.primary,
              labelColor: colors.onSurface,
              unselectedLabelColor: colors.onSurfaceVariant,
              indicatorWeight: 2.5,
              labelStyle: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
              tabs: [
                Tab(
                  key: const ValueKey('outbound-tab-mapping'),
                  height: 36,
                  text: 'Mapping Modèle ↔ API (${detail.totalMappingsCount})',
                ),
                const Tab(
                  key: ValueKey('outbound-tab-external-contract'),
                  height: 36,
                  text: 'Contrat externe',
                ),
                const Tab(
                  key: ValueKey('outbound-tab-resilience'),
                  height: 36,
                  text: 'Résilience & Auth',
                ),
                Tab(
                  key: const ValueKey('outbound-tab-acl-preview'),
                  height: 36,
                  text: isAsync
                      ? 'Aperçu ACL & AsyncAPI'
                      : (isGraphQl
                            ? 'Aperçu ACL & GraphQL'
                            : 'Aperçu ACL & OpenAPI'),
                ),
                Tab(
                  key: const ValueKey('outbound-tab-usecases-rules'),
                  height: 36,
                  text:
                      'Use Cases & RG (${dependenciesSummary.useCases.length} UC · ${dependenciesSummary.totalRulesCount} RG)',
                ),
              ],
            ),
          ),
        ),

        // 2. Bandeau d'identité & rattachement au Système externe
        Container(
          key: const ValueKey('outbound-detail-header-bar'),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            border: Border(bottom: BorderSide(color: colors.outlineVariant)),
          ),
          child: Row(
            spacing: 8,
            children: [
              Icon(
                isAsync
                    ? Icons.bolt_rounded
                    : (isGraphQl
                          ? Icons.graphic_eq_rounded
                          : Icons.call_made_rounded),
                size: 18,
                color: isGraphQl ? const Color(0xFFE10098) : colors.primary,
              ),
              PopupMenuButton<String>(
                key: const ValueKey('outbound-detail-method-picker'),
                initialValue: method,
                itemBuilder: (_) => [
                  for (final m in choices)
                    PopupMenuItem(
                      value: m,
                      child: HttpMethodBadge(method: m, compact: false),
                    ),
                ],
                onSelected: _changeMethod,
                child: HttpMethodBadge(method: method, compact: false),
              ),
              if (isGraphQl)
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xFFE10098).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: const Color(0xFFE10098).withValues(alpha: 0.45),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
                    child: Text(
                      detail.effectiveGraphQlEndpoint,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFFE10098),
                      ),
                    ),
                  ),
                ),
              Expanded(
                child: Row(
                  spacing: 8,
                  children: [
                    Flexible(
                      child: Text(
                        routePath,
                        key: const ValueKey('outbound-detail-route-path'),
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    // Sélecteur Système externe + création rapide
                    PopupMenuButton<String>(
                      key: const ValueKey('outbound-detail-system-picker'),
                      tooltip:
                          'Rattacher à un applicatif de « Applicatifs »',
                      itemBuilder: (_) => [
                        const PopupMenuItem(
                          value: '__none__',
                          child: Text('Aucun système rattaché'),
                        ),
                        for (final svc in services)
                          PopupMenuItem(
                            value: svc.id,
                            child: Text(
                              '${svc.name} (${svc.kind.shortLabel})',
                            ),
                          ),
                        const PopupMenuDivider(),
                        const PopupMenuItem(
                          value: '__create__',
                          child: Row(
                            spacing: 6,
                            children: [
                              Icon(Icons.add_circle_outline, size: 16),
                              Text('Nouveau système externe…'),
                            ],
                          ),
                        ),
                      ],
                      onSelected: (val) {
                        if (val == '__create__') {
                          unawaited(_quickCreateExternalService());
                        } else if (val == '__none__') {
                          unawaited(
                            _saveDetails(
                              detail.copyWith(clearTargetServiceId: true),
                            ),
                          );
                        } else {
                          unawaited(
                            _saveDetails(detail.copyWith(targetServiceId: val)),
                          );
                        }
                      },
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: linkedService != null
                              ? Colors.teal.withValues(alpha: 0.14)
                              : colors.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: linkedService != null
                                ? Colors.teal
                                : colors.outlineVariant,
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            spacing: 4,
                            children: [
                              Icon(
                                Icons.public_rounded,
                                size: 13,
                                color: linkedService != null
                                    ? Colors.teal.shade700
                                    : colors.onSurfaceVariant,
                              ),
                              Text(
                                linkedService?.name ?? 'Système externe…',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: linkedService != null
                                      ? Colors.teal.shade800
                                      : colors.onSurfaceVariant,
                                ),
                              ),
                              const Icon(Icons.arrow_drop_down, size: 14),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (detail.portSignature.isNotEmpty)
                      Flexible(
                        child: Text(
                          'Port: ${detail.portSignature}',
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontFamily: 'monospace',
                            color: colors.primary,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              ContractPhaseStatusStrip(
                keyPrefix: 'outbound-detail-stage',
                states: detail.states,
                onStageTap: _cycleStage,
              ),
              PopupMenuButton<LogicalEnvironment>(
                key: const ValueKey('outbound-detail-env-picker'),
                tooltip: 'Environnement actif',
                initialValue: activeEnv,
                itemBuilder: (_) => [
                  for (final env in _availableEnvironments)
                    PopupMenuItem(value: env, child: Text(env.name)),
                ],
                onSelected: (env) =>
                    _saveDetails(detail.copyWith(environmentId: env.id)),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xFF2196F3),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 4,
                      children: [
                        const Icon(
                          Icons.dns_rounded,
                          size: 14,
                          color: Colors.white,
                        ),
                        Text(
                          activeEnv.name,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const Icon(
                          Icons.arrow_drop_down,
                          size: 15,
                          color: Colors.white,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),

        // 3. Contenu des 4 onglets
        Expanded(
          child: TabBarView(
            controller: _topTabs,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              OutboundDualTreeMapper(
                domain: domain,
                catalog: widget.controller.domainCatalog,
                details: detail,
                requestSections: reqSections,
                responseSections: resSections,
                sharedSchemaTypes: _effectiveDocument.schemaTypes,
                onSaveDetails: _saveDetails,
              ),
              _buildExternalContractTab(
                theme,
                colors,
                domain,
                call,
                detail,
                isAsync: isAsync,
                isGraphQl: isGraphQl,
              ),
              _buildResilienceAndDocTab(
                theme,
                colors,
                domain,
                detail,
                isGraphQl: isGraphQl,
              ),
              _buildAclPreviewTab(
                theme,
                colors,
                domain,
                call,
                detail,
                reqSections,
                resSections,
                activeEnv,
                isAsync: isAsync,
                isGraphQl: isGraphQl,
              ),
              EndpointUseCasesRulesTab(
                key: ValueKey('outbound-usecases-rules-tab-${call.id}'),
                keyPrefix: 'outbound-links',
                summary: dependenciesSummary,
                explicitUseCaseIds: detail.linkedUseCaseIds,
                explicitBusinessRuleIds: detail.linkedBusinessRuleIds,
                loadingProjects: _loadingWorkspaceProjects,
                onJumpToUseCase: widget.onJumpToUseCase,
                onJumpToBusinessRule: widget.onJumpToBusinessRule,
                sagas: [...?domain.useCaseOrchestration?.sagas],
                explicitSagaIds: detail.linkedSagaIds,
                onSaveSagaLinks: (nextSagaIds) => _saveDetails(
                  detail.copyWith(linkedSagaIds: nextSagaIds),
                ),
                onJumpToSaga: widget.onJumpToSaga == null
                    ? null
                    : (saga) => widget.onJumpToSaga!(domain.id, saga.id),
                onSaveLinks: (nextUseCaseIds, nextRuleIds) => _saveDetails(
                  detail.copyWith(
                    linkedUseCaseIds: nextUseCaseIds,
                    linkedBusinessRuleIds: nextRuleIds,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildExternalContractTab(
    ThemeData theme,
    ColorScheme colors,
    FunctionalDomain domain,
    JsonNode call,
    OutboundCallDetails detail, {
    required bool isAsync,
    required bool isGraphQl,
  }) {
    final fallbackContracts = <DomainContracts>[
      for (final other in widget.controller.domainCatalog.domains)
        if (other.id != domain.id && other.contracts != null) other.contracts!,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          decoration: BoxDecoration(
            color: colors.surface,
            border: Border(bottom: BorderSide(color: colors.outlineVariant)),
          ),
          child: TabBar(
            key: const ValueKey('outbound-contract-sub-tabs'),
            controller: _contractSubTabs,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(
                key: const ValueKey('outbound-subtab-request'),
                height: 32,
                text: isAsync
                    ? 'Message publié'
                    : (isGraphQl ? 'Arguments & Headers' : 'External Request'),
              ),
              Tab(
                key: const ValueKey('outbound-subtab-responses'),
                height: 32,
                text: isAsync
                    ? 'Ack / DLQ'
                    : (isGraphQl ? 'Data & Errors' : 'External Responses'),
              ),
              const Tab(
                key: ValueKey('outbound-subtab-version'),
                height: 32,
                text: 'Version',
              ),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _contractSubTabs,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              _SimpleDslTreeSplit(
                key: ValueKey('outbound-ext-req-${call.id}'),
                repoId: 'outbound_ext_request',
                source: detail.requestSource,
                externalTypes: _externalTypes,
                contracts: domain.contracts,
                fallbackContracts: fallbackContracts,
                valueObjects: _valueObjects,
                sharedSchemaTypes: _effectiveDocument.schemaTypes,
                propertyMeta: detail.requestPropertyMeta,
                isResponseMode: false,
                fraction: _reqCodeFraction,
                onFractionChanged: (v) => setState(() => _reqCodeFraction = v),
                onSaveSource: (nextYaml) =>
                    _saveDetails(detail.copyWith(requestSource: nextYaml)),
              ),
              _SimpleDslTreeSplit(
                key: ValueKey('outbound-ext-res-${call.id}'),
                repoId: 'outbound_ext_responses',
                source: detail.responsesSource,
                externalTypes: _externalTypes,
                contracts: domain.contracts,
                fallbackContracts: fallbackContracts,
                valueObjects: _valueObjects,
                sharedSchemaTypes: _effectiveDocument.schemaTypes,
                propertyMeta: detail.responsePropertyMeta,
                isResponseMode: true,
                fraction: _resCodeFraction,
                onFractionChanged: (v) => setState(() => _resCodeFraction = v),
                onSaveSource: (nextYaml) =>
                    _saveDetails(detail.copyWith(responsesSource: nextYaml)),
              ),
              _buildVersionPane(theme, colors, detail),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildVersionPane(
    ThemeData theme,
    ColorScheme colors,
    OutboundCallDetails detail,
  ) {
    void bump(int idx) {
      final parts = detail.version.split('.').map(int.parse).toList();
      parts[idx] += 1;
      for (var i = idx + 1; i < parts.length; i++) {
        parts[i] = 0;
      }
      final next = parts.join('.');
      _versionCtrl.text = next;
      unawaited(_saveDetails(detail.copyWith(version: next)));
    }

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: colors.outlineVariant),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Wrap(
                spacing: 10,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 150,
                    child: TextField(
                      controller: _versionCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Version (x.y.z)',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  OutlinedButton(
                    key: const ValueKey('outbound-bump-patch-btn'),
                    onPressed: () => bump(2),
                    child: const Text('+ Patch'),
                  ),
                  OutlinedButton(
                    onPressed: () => bump(1),
                    child: const Text('+ Minor'),
                  ),
                  OutlinedButton(
                    onPressed: () => bump(0),
                    child: const Text('+ Major'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildResilienceAndDocTab(
    ThemeData theme,
    ColorScheme colors,
    FunctionalDomain domain,
    OutboundCallDetails detail, {
    required bool isGraphQl,
  }) {
    final res = detail.resilience;
    final configKeys = widget.controller.domainCatalog.configurationEntries
        .where((c) => c.domainId == domain.id)
        .map((c) => c.configKey)
        .toSet()
        .toList();
    final knownPorts = <String>{
      for (final uc in domain.useCaseOrchestration?.useCases ?? const [])
        for (final p in uc.outboundPorts)
          if (!p.toLowerCase().contains('repository')) p,
    }.toList();

    Future<void> saveAll() async {
      final timeout = int.tryParse(_timeoutCtrl.text.trim()) ?? res.timeoutMs;
      final retries = int.tryParse(_retriesCtrl.text.trim()) ?? res.maxRetries;
      final threshold =
          int.tryParse(_cbThresholdCtrl.text.trim()) ?? res.failureThreshold;
      final normalizedTimeout = timeout <= 0 ? 0 : timeout.clamp(50, 600000);
      final normalizedThreshold = res.circuitBreakerEnabled
          ? threshold.clamp(1, 1000)
          : threshold.clamp(0, 1000);
      await _saveDetails(
        detail.copyWith(
          title: _titleCtrl.text.trim(),
          outboundPortName: _portNameCtrl.text.trim(),
          outboundPortMethod: _portMethodCtrl.text.trim(),
          graphqlEndpoint: isGraphQl ? _graphqlEndpointCtrl.text.trim() : detail.graphqlEndpoint,
          description: _descriptionCtrl.text,
          resilience: res.copyWith(
            authHeaderOrParam: _authHeaderCtrl.text.trim(),
            secretConfigKey: _secretKeyCtrl.text.trim(),
            timeoutMs: normalizedTimeout,
            maxRetries: retries.clamp(0, 20),
            failureThreshold: normalizedThreshold,
            idempotencyKeySource: _idempotencyCtrl.text.trim(),
          ),
        ),
      );
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)
          ?..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text('Port sortant, résilience et auth enregistrés.'),
              behavior: SnackBarBehavior.floating,
              duration: Duration(seconds: 2),
            ),
          );
      }
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: colors.outlineVariant),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 12,
                    children: [
                      Row(
                        children: [
                          Text(
                            'Port sortant Hexagonal & Documentation',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const Spacer(),
                          FilledButton.icon(
                            key: const ValueKey('outbound-resilience-save-btn'),
                            onPressed: saveAll,
                            icon: const Icon(Icons.save_outlined, size: 16),
                            label: const Text('Enregistrer'),
                          ),
                        ],
                      ),
                      if (isGraphQl)
                        TextField(
                          key: const ValueKey(
                            'outbound-graphql-endpoint-field',
                          ),
                          controller: _graphqlEndpointCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Chemin endpoint GraphQL cible',
                            hintText: '/graphql',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                      Row(
                        spacing: 10,
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _titleCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Résumé de l’appel externe',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ),
                          Expanded(
                            child: TextField(
                              key: const ValueKey('outbound-port-name-field'),
                              controller: _portNameCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Port sortant (Driven Port)',
                                hintText: 'PaymentGatewayPort',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ),
                          Expanded(
                            child: TextField(
                              key: const ValueKey('outbound-port-method-field'),
                              controller: _portMethodCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Méthode du port',
                                hintText: 'createIntent',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (knownPorts.isNotEmpty)
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            Text(
                              'Ports Use Cases :',
                              style: theme.textTheme.labelSmall,
                            ),
                            for (final p in knownPorts)
                              ActionChip(
                                label: Text(p),
                                visualDensity: VisualDensity.compact,
                                onPressed: () =>
                                    setState(() => _portNameCtrl.text = p),
                              ),
                          ],
                        ),
                      TextField(
                        controller: _descriptionCtrl,
                        minLines: 2,
                        maxLines: 5,
                        decoration: const InputDecoration(
                          labelText: 'Documentation ACL / Notes d’intégration',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: colors.outlineVariant),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 12,
                    children: [
                      Text(
                        'Authentification Cliente & Résilience Réseau',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Row(
                        spacing: 10,
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: OutboundResiliencePolicy
                                      .supportedAuthSchemes
                                      .contains(res.authScheme)
                                  ? res.authScheme
                                  : 'bearerAuth',
                              decoration: const InputDecoration(
                                labelText: 'Schéma Auth client',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                              items: [
                                for (final s in OutboundResiliencePolicy
                                    .supportedAuthSchemes)
                                  DropdownMenuItem(value: s, child: Text(s)),
                              ],
                              onChanged: (v) {
                                if (v != null) {
                                  unawaited(
                                    _saveDetails(
                                      detail.copyWith(
                                        resilience: res.copyWith(authScheme: v),
                                      ),
                                    ),
                                  );
                                }
                              },
                            ),
                          ),
                          Expanded(
                            child: TextField(
                              controller: _authHeaderCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Header / Paramètre Auth',
                                hintText: 'Authorization, X-API-Key',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ),
                          Expanded(
                            child: TextField(
                              key: const ValueKey('outbound-secret-key-field'),
                              controller: _secretKeyCtrl,
                              decoration: const InputDecoration(
                                labelText:
                                    'Clé Secret / Config du domaine applicatif',
                                hintText: 'STRIPE_SECRET_KEY',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (configKeys.isNotEmpty)
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            for (final k in configKeys)
                              ActionChip(
                                label: Text(k),
                                visualDensity: VisualDensity.compact,
                                onPressed: () =>
                                    setState(() => _secretKeyCtrl.text = k),
                              ),
                          ],
                        ),
                      Row(
                        spacing: 10,
                        children: [
                          Expanded(
                            child: TextField(
                              key: const ValueKey('outbound-timeout-field'),
                              controller: _timeoutCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Timeout (ms)',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ),
                          Expanded(
                            child: TextField(
                              controller: _retriesCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Max Retries',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: OutboundResiliencePolicy
                                      .supportedBackoffs
                                      .contains(res.backoffStrategy)
                                  ? res.backoffStrategy
                                  : 'exponential',
                              decoration: const InputDecoration(
                                labelText: 'Backoff',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                              items: [
                                for (final b in OutboundResiliencePolicy
                                    .supportedBackoffs)
                                  DropdownMenuItem(value: b, child: Text(b)),
                              ],
                              onChanged: (v) {
                                if (v != null) {
                                  unawaited(
                                    _saveDetails(
                                      detail.copyWith(
                                        resilience: res.copyWith(
                                          backoffStrategy: v,
                                        ),
                                      ),
                                    ),
                                  );
                                }
                              },
                            ),
                          ),
                          Expanded(
                            child: TextField(
                              controller: _idempotencyCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Source clé d’idempotence',
                                hintText: 'Order.id',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ),
                        ],
                      ),
                      Row(
                        spacing: 12,
                        children: [
                          Switch(
                            value: res.circuitBreakerEnabled,
                            onChanged: (v) {
                              final nextThreshold =
                                  v && res.failureThreshold < 1
                                  ? 5
                                  : res.failureThreshold;
                              if (nextThreshold != res.failureThreshold) {
                                _cbThresholdCtrl.text = '$nextThreshold';
                              }
                              _saveDetails(
                                detail.copyWith(
                                  resilience: res.copyWith(
                                    circuitBreakerEnabled: v,
                                    failureThreshold: nextThreshold,
                                  ),
                                ),
                              );
                            },
                          ),
                          const Text('Circuit Breaker activé'),
                          const SizedBox(width: 12),
                          SizedBox(
                            width: 180,
                            child: TextField(
                              controller: _cbThresholdCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Seuil d’échecs',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAclPreviewTab(
    ThemeData theme,
    ColorScheme colors,
    FunctionalDomain domain,
    JsonNode call,
    OutboundCallDetails detail,
    List<JsonNode> reqSections,
    List<JsonNode> resSections,
    LogicalEnvironment activeEnv, {
    required bool isAsync,
    required bool isGraphQl,
  }) {
    final String rendered;
    if (_previewFormat == _PreviewFormat.aclMarkdown) {
      rendered = OutboundAclExporter.toAclMarkdown(
        call: call,
        details: detail,
        domain: domain,
        catalog: widget.controller.domainCatalog,
      );
    } else if (isGraphQl) {
      rendered = _previewFormat == _PreviewFormat.json
          ? OutboundAclExporter.buildGraphQlClientOperation(
              call: call,
              details: detail,
              requestSections: reqSections,
              responseSections: resSections,
              domain: domain,
              valueObjects: _valueObjects,
              sharedTypes: _effectiveDocument.schemaTypes,
            )
          : OutboundAclExporter.buildGraphQlSdl(
              call: call,
              details: detail,
              requestSections: reqSections,
              responseSections: resSections,
              domain: domain,
              environment: activeEnv,
              valueObjects: _valueObjects,
              sharedTypes: _effectiveDocument.schemaTypes,
            );
    } else {
      final contractDoc = OutboundAclExporter.buildExternalContractDocument(
        call: call,
        details: detail,
        requestSections: reqSections,
        responseSections: resSections,
        domain: domain,
        environment: activeEnv,
        valueObjects: _valueObjects,
      );
      rendered = _previewFormat == _PreviewFormat.json
          ? EndpointOpenApiExporter.toPrettyJson(contractDoc)
          : EndpointOpenApiExporter.toYaml(contractDoc);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            border: Border(bottom: BorderSide(color: colors.outlineVariant)),
          ),
          child: Row(
            spacing: 10,
            children: [
              SegmentedButton<_PreviewFormat>(
                key: const ValueKey('outbound-preview-format-toggle'),
                segments: [
                  const ButtonSegment(
                    value: _PreviewFormat.aclMarkdown,
                    label: Text('Fiche ACL (Markdown)'),
                  ),
                  ButtonSegment(
                    value: _PreviewFormat.yaml,
                    label: Text(
                      isAsync
                          ? 'AsyncAPI 3.0.0 (YAML)'
                          : (isGraphQl
                                ? 'GraphQL SDL (.graphql)'
                                : 'OpenAPI 3.0.3 (YAML)'),
                    ),
                  ),
                  ButtonSegment(
                    value: _PreviewFormat.json,
                    label: Text(isGraphQl ? 'Opération GraphQL' : 'JSON'),
                  ),
                ],
                selected: {_previewFormat},
                onSelectionChanged: (s) =>
                    setState(() => _previewFormat = s.first),
                showSelectedIcon: false,
                style: const ButtonStyle(
                  visualDensity: VisualDensity.compact,
                ),
              ),
              const Spacer(),
              FilledButton.tonalIcon(
                key: const ValueKey('outbound-preview-copy-btn'),
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: rendered));
                  if (!mounted) return;
                  ScaffoldMessenger.maybeOf(context)
                    ?..hideCurrentSnackBar()
                    ..showSnackBar(
                      const SnackBar(
                        content: Text('Aperçu copié dans le presse-papiers.'),
                        behavior: SnackBarBehavior.floating,
                        duration: Duration(seconds: 2),
                      ),
                    );
                },
                icon: const Icon(Icons.content_copy_rounded, size: 16),
                label: const Text('Copier'),
              ),
            ],
          ),
        ),
        Expanded(
          child: Container(
            color: colors.surface,
            padding: const EdgeInsets.all(14),
            child: SingleChildScrollView(
              child: SelectableText(
                rendered,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SimpleDslTreeSplit extends StatefulWidget {
  const _SimpleDslTreeSplit({
    required this.repoId,
    required this.source,
    required this.externalTypes,
    required this.contracts,
    required this.valueObjects,
    this.fallbackContracts = const <DomainContracts>[],
    this.sharedSchemaTypes = const <JsonNode>[],
    this.propertyMeta = const <String, EndpointPropertyMeta>{},
    required this.isResponseMode,
    required this.fraction,
    required this.onFractionChanged,
    required this.onSaveSource,
    super.key,
  });

  final String repoId;
  final String source;
  final Set<String> externalTypes;
  final DomainContracts? contracts;
  final List<DomainContracts> fallbackContracts;
  final List<ValueObjectSpec> valueObjects;
  final List<JsonNode> sharedSchemaTypes;
  final Map<String, EndpointPropertyMeta> propertyMeta;
  final bool isResponseMode;
  final double fraction;
  final ValueChanged<double> onFractionChanged;
  final Future<void> Function(String) onSaveSource;

  @override
  State<_SimpleDslTreeSplit> createState() => _SimpleDslTreeSplitState();
}

class _SimpleDslTreeSplitState extends State<_SimpleDslTreeSplit> {
  final _store = JsonRepositoryStore(Directory.systemTemp);
  final _treeController = SuperTreeViewController();
  final _searchCtrl = TextEditingController();
  late final JsonTextBinding _sourceBinding = JsonTextBinding(
    repositoryId: widget.repoId,
    path: 'source',
  );
  late final JsonTextBinding _errorBinding = JsonTextBinding(
    repositoryId: widget.repoId,
    path: 'error',
  );
  final _byPath = <String, SchemaTreeItem>{};
  final _splitKey = GlobalKey();
  double _dragOffset = SpecSplitHandle.width / 2;
  Timer? _timer;
  int _rev = 0;
  bool _suppress = false;
  bool _singleExpand = false;
  List<JsonNode> _parsedRoots = const [];

  List<Map<String, Object?>> _parseTree(String yaml) {
    final nodes = yaml.trim().isEmpty
        ? const <JsonNode>[]
        : Yaml2JsonSchemasParser(externalTypes: widget.externalTypes)
              .parse(yaml);
    _parsedRoots = nodes;
    return _buildFilteredTreeRows(nodes);
  }

  List<Map<String, Object?>> _buildFilteredTreeRows(List<JsonNode> nodes) {
    final query = _searchCtrl.text.trim().toLowerCase();
    final typeIndex = SchemaTypeIndex(
      contracts: widget.contracts,
      fallbackContracts: widget.fallbackContracts,
      valueObjects: widget.valueObjects,
      sharedSchemaTypes: widget.sharedSchemaTypes,
    );
    return SchemaTreeBuilder.buildDslSectionRows(
      sections: nodes,
      typeIndex: typeIndex,
      byNodePath: _byPath,
      query: query,
      extraMatcher: query.isEmpty
          ? null
          : (item) {
              final dsl = item.dslNode;
              if (dsl == null) return false;
              final meta =
                  widget.propertyMeta[dsl.path] ?? EndpointPropertyMeta.empty;
              return meta.description.toLowerCase().contains(query) ||
                  meta.example.toLowerCase().contains(query);
            },
    );
  }

  void _applyFilter() {
    final rows = _buildFilteredTreeRows(_parsedRoots);
    unawaited(_store.replaceArray(widget.repoId, 'nodes', rows));
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    List<Map<String, Object?>> tree = const [];
    var err = '';
    try {
      tree = _parseTree(widget.source);
    } on FormatException catch (e) {
      err = e.message;
    }
    _store.registerRepository(
      RepositoryImpl(
        id: widget.repoId,
        json: {'source': widget.source, 'error': err, 'nodes': tree},
        onChanged: (c) {
          if (c.path == 'source' && !_suppress) {
            final nextRev = ++_rev;
            _timer?.cancel();
            _timer = Timer(
              const Duration(milliseconds: 300),
              () => unawaited(_sync(nextRev)),
            );
          }
        },
      ),
    );
  }

  @override
  void didUpdateWidget(_SimpleDslTreeSplit oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source ||
        oldWidget.contracts != widget.contracts ||
        !listEquals(oldWidget.valueObjects, widget.valueObjects) ||
        !listEquals(oldWidget.sharedSchemaTypes, widget.sharedSchemaTypes)) {
      unawaited(_reload(widget.source));
    }
  }

  Future<void> _reload(String next) async {
    final draft = (await _store.readAttribute(_sourceBinding)).text;
    if (!mounted) return;
    if (draft != next) {
      _suppress = true;
      try {
        await _store.writeAttribute(_sourceBinding, next, expectedValue: draft);
      } finally {
        _suppress = false;
      }
    }
    try {
      final rows = _parseTree(next);
      await _store.replaceArray(widget.repoId, 'nodes', rows);
      await _store.updateValue(widget.repoId, 'error', (_) => '');
      if (mounted) setState(() {});
    } on FormatException catch (e) {
      await _store.updateValue(widget.repoId, 'error', (_) => e.message);
    }
  }

  Future<void> _sync(int rev) async {
    try {
      await _store.flushBindings();
      final text = (await _store.readAttribute(_sourceBinding)).text;
      if (!mounted || rev != _rev) return;
      final rows = _parseTree(text);
      await _store.replaceArray(widget.repoId, 'nodes', rows);
      await _store.updateValue(widget.repoId, 'error', (_) => '');
      if (mounted) setState(() {});
      if (text != widget.source) {
        await widget.onSaveSource(text);
      }
    } on FormatException catch (e) {
      if (mounted && rev == _rev) {
        await _store.updateValue(widget.repoId, 'error', (_) => e.message);
      }
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _searchCtrl.dispose();
    _store.dispose();
    super.dispose();
  }

  Widget _buildHeaderCell(
    ThemeData theme,
    ColorScheme colors,
    SchemaTreeItem item,
  ) {
    final node = item.dslNode;
    final isRoot = node != null && node.parent == null;
    if (isRoot && widget.isResponseMode) {
      final statusColor = httpStatusCodeColor(node.name);
      return Row(
        spacing: 8,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: statusColor.withValues(alpha: 0.55)),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              child: Text(
                node.name,
                style: TextStyle(
                  color: statusColor,
                  fontFamily: 'monospace',
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          if (node.type != 'null' &&
              node.type != Yaml2JsonSchemasParser.objectType)
            Flexible(
              child: SchemaTypePill(
                label: item.displayType,
                color: item.isRef ? Colors.teal : colors.primary,
                tooltip: item.displayType,
              ),
            )
          else
            Text(
              '${item.childCount} champ(s)',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
        ],
      );
    }
    if (isRoot && !widget.isResponseMode) {
      final icon = switch (node.name.toLowerCase()) {
        'path' || 'params' || 'parameters' => Icons.link_rounded,
        'query' => Icons.help_outline_rounded,
        'header' || 'headers' => Icons.http_rounded,
        'cookie' => Icons.cookie_outlined,
        'body' || 'payload' || 'arguments' => Icons.data_object_rounded,
        _ => Icons.folder_outlined,
      };
      return Row(
        spacing: 6,
        children: [
          Icon(icon, size: 15, color: colors.primary),
          Text(
            node.name,
            style: theme.textTheme.bodySmall?.copyWith(
              fontFamily: 'monospace',
              fontWeight: FontWeight.w700,
            ),
          ),
          if (node.type != 'null' &&
              node.type != Yaml2JsonSchemasParser.objectType)
            Flexible(
              child: SchemaTypePill(
                label: item.displayType,
                color: item.isRef ? Colors.teal : colors.primary,
                tooltip: item.displayType,
              ),
            ),
        ],
      );
    }

    final leadingIcon = item.isRecursiveRef
        ? Icons.loop_rounded
        : (item.hasChildren
              ? Icons.data_object_rounded
              : (item.isExpandedMember
                    ? Icons.subdirectory_arrow_right_rounded
                    : Icons.label_outline_rounded));
    final leadingColor = item.isRecursiveRef
        ? Colors.amber.shade700
        : (item.hasChildren && item.isRef
              ? Colors.teal
              : colors.onSurfaceVariant);

    return Row(
      spacing: 6,
      children: [
        Icon(leadingIcon, size: 14, color: leadingColor),
        Flexible(
          flex: 3,
          child: Text(
            item.required ? '${item.name}*' : item.name,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              fontFamily: 'monospace',
              fontWeight: item.required ? FontWeight.w700 : FontWeight.w500,
              color: item.isExpandedMember
                  ? colors.onSurface.withValues(alpha: 0.88)
                  : null,
            ),
          ),
        ),
        Flexible(
          flex: 4,
          child: SchemaTypePill(
            label: item.displayType,
            color: item.isRef ? Colors.teal : colors.primary,
            tooltip: item.displayType,
          ),
        ),
        if (item.isRecursiveRef)
          Tooltip(
            message:
                'Référence récursive vers ${item.recursiveTargetName ?? item.rawType} (développement interrompu pour éviter une boucle infinie)',
            child: const SchemaTypePill(
              label: '↻ récursif',
              color: Colors.amber,
            ),
          )
        else if (item.isDepthCapped)
          const Tooltip(
            message:
                'Profondeur maximale d’affichage atteinte pour ce sous-objet',
            child: SchemaTypePill(
              label: '… prof. max',
              color: Colors.blueGrey,
            ),
          ),
      ],
    );
  }

  Widget _buildDataCell(
    ThemeData theme,
    ColorScheme colors,
    SchemaTreeItem item,
  ) {
    final node = item.dslNode;
    if (node != null &&
        node.parent == null &&
        !widget.isResponseMode &&
        (node.type == 'null' ||
            node.type == Yaml2JsonSchemasParser.objectType)) {
      return Align(
        alignment: Alignment.centerLeft,
        child: Text(
          '${item.childCount} propriété(s)',
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      );
    }
    final meta = node == null
        ? EndpointPropertyMeta.empty
        : (widget.propertyMeta[node.path] ?? EndpointPropertyMeta.empty);
    final badges = <String>[
      if (item.defaultValue != null && item.defaultValue!.trim().isNotEmpty)
        '= ${item.defaultValue!.trim()}',
      if (item.enumValues.isNotEmpty) 'enum(${item.enumValues.join(', ')})',
      if (item.constraints.trim().isNotEmpty) item.constraints.trim(),
      if (node != null && node.properties.containsKey('default'))
        '= ${node.properties['default']}',
      if (node != null &&
          node.properties['enum'] is List &&
          (node.properties['enum'] as List).isNotEmpty)
        'enum(${(node.properties['enum'] as List).join(', ')})',
      if (meta.format.isNotEmpty) 'format:${meta.format}',
      if (meta.example.isNotEmpty) 'ex:${meta.example}',
    ];
    final effectiveDesc = meta.description.isNotEmpty
        ? meta.description
        : item.description;
    final fallbackHint = item.isRecursiveRef
        ? 'Référence récursive vers ${item.recursiveTargetName ?? item.rawType}'
        : (item.isDepthCapped
              ? 'Profondeur maximale atteinte'
              : (badges.isNotEmpty ? badges.join(' · ') : ''));

    return Row(
      spacing: 8,
      children: [
        Expanded(
          child: Text(
            effectiveDesc.isNotEmpty ? effectiveDesc : fallbackHint,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: effectiveDesc.isNotEmpty
                  ? colors.onSurface.withValues(alpha: 0.82)
                  : colors.onSurfaceVariant,
              fontStyle: item.isRecursiveRef ? FontStyle.italic : null,
            ),
          ),
        ),
        if (effectiveDesc.isNotEmpty && badges.isNotEmpty)
          Flexible(
            child: Text(
              badges.join(' · '),
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                fontFamily: 'monospace',
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return JsonRepositoryScope(
      store: _store,
      child: LayoutBuilder(
        builder: (_, bounds) {
          final available = math.max(
            0.0,
            bounds.maxWidth - SpecSplitHandle.width,
          );
          final codeW = available * widget.fraction.clamp(0.20, 0.70);
          return Row(
            key: _splitKey,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: codeW,
                child: SuperCode(
                  id: 'code-${widget.repoId}',
                  config: SuperCodeConfig(
                    binding: _sourceBinding,
                    errorBinding: _errorBinding,
                    style: SuperCodeStyle(
                      theme: theme.brightness == Brightness.dark
                          ? SuperCodeTheme.monokaiSublime
                          : SuperCodeTheme.atomOneLight,
                    ),
                  ),
                ),
              ),
              SpecSplitHandle(
                onDoubleTap: () => widget.onFractionChanged(0.32),
                onHorizontalDragDown: (d) {
                  final box =
                      _splitKey.currentContext?.findRenderObject()
                          as RenderBox?;
                  _dragOffset = box == null
                      ? SpecSplitHandle.width / 2
                      : (box.globalToLocal(d.globalPosition).dx - codeW).clamp(
                          0.0,
                          SpecSplitHandle.width,
                        );
                },
                onHorizontalDragUpdate: (d) {
                  final box =
                      _splitKey.currentContext?.findRenderObject()
                          as RenderBox?;
                  if (box == null || available <= 0) return;
                  widget.onFractionChanged(
                    ((box.globalToLocal(d.globalPosition).dx - _dragOffset) /
                            available)
                        .clamp(0.20, 0.70),
                  );
                },
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerLow,
                        border: Border(
                          bottom: BorderSide(color: colors.outlineVariant),
                        ),
                      ),
                      child: Row(
                        spacing: 6,
                        children: [
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: SizedBox(
                                width: 190,
                                height: 26,
                                child: TextField(
                                  key: ValueKey(
                                    'outbound-contract-search-${widget.repoId}',
                                  ),
                                  controller: _searchCtrl,
                                  onChanged: (_) => _applyFilter(),
                                  style: theme.textTheme.bodySmall,
                                  decoration: InputDecoration(
                                    hintText: 'Filtrer…',
                                    hintStyle: theme.textTheme.bodySmall
                                        ?.copyWith(
                                          color: colors.onSurfaceVariant,
                                        ),
                                    prefixIcon: const Icon(
                                      Icons.search,
                                      size: 14,
                                    ),
                                    prefixIconConstraints: const BoxConstraints(
                                      minWidth: 26,
                                    ),
                                    suffixIcon: _searchCtrl.text.isEmpty
                                        ? null
                                        : InkWell(
                                            onTap: () {
                                              _searchCtrl.clear();
                                              _applyFilter();
                                            },
                                            child: const Icon(
                                              Icons.close,
                                              size: 13,
                                            ),
                                          ),
                                    suffixIconConstraints: const BoxConstraints(
                                      minWidth: 22,
                                    ),
                                    isDense: true,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 5,
                                    ),
                                    border: const OutlineInputBorder(),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Tooltip(
                            message: 'Tout ouvrir',
                            child: InkWell(
                              borderRadius: BorderRadius.circular(4),
                              onTap: () {
                                if (_singleExpand) {
                                  setState(() => _singleExpand = false);
                                  _treeController.setSingleExpand(false);
                                }
                                _treeController.expandAll();
                              },
                              child: Padding(
                                padding: const EdgeInsets.all(4),
                                child: Icon(
                                  Icons.unfold_more_rounded,
                                  size: 16,
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                          Tooltip(
                            message: 'Tout fermer',
                            child: InkWell(
                              borderRadius: BorderRadius.circular(4),
                              onTap: _treeController.collapseAll,
                              child: Padding(
                                padding: const EdgeInsets.all(4),
                                child: Icon(
                                  Icons.unfold_less_rounded,
                                  size: 16,
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                          Tooltip(
                            message: 'Ouvrir un seul à la fois (accordéon)',
                            child: InkWell(
                              borderRadius: BorderRadius.circular(4),
                              onTap: () {
                                final next = !_singleExpand;
                                setState(() => _singleExpand = next);
                                _treeController.setSingleExpand(next);
                              },
                              child: Container(
                                padding: const EdgeInsets.all(4),
                                decoration: BoxDecoration(
                                  color: _singleExpand
                                      ? colors.primaryContainer
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Icon(
                                  Icons.view_agenda_outlined,
                                  size: 15,
                                  color: _singleExpand
                                      ? colors.onPrimaryContainer
                                      : colors.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, treeBounds) => SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: SizedBox(
                            width: math.max(520.0, treeBounds.maxWidth),
                            child: SuperTreeView(
                              id: 'tree-${widget.repoId}',
                              treeController: _treeController,
                              config: SuperTreeViewConfig(
                                binding: JsonTextBinding(
                                  repositoryId: widget.repoId,
                                  path: 'nodes',
                                ),
                                headerSize: (treeBounds.maxWidth * 0.45)
                                    .clamp(240.0, 420.0)
                                    .toDouble(),
                                rowHeight: 28,
                                placements: const {
                                  'header': ['header'],
                                  'data': ['data'],
                                },
                              ),
                              header: Builder(
                                builder: (ctx) {
                                  final item =
                                      _byPath[JsonListScope.maybeOf(
                                        ctx,
                                      )?.nodePath];
                                  if (item == null) {
                                    return const SizedBox.shrink();
                                  }
                                  return _buildHeaderCell(theme, colors, item);
                                },
                              ),
                              data: Builder(
                                builder: (ctx) {
                                  final item =
                                      _byPath[JsonListScope.maybeOf(
                                        ctx,
                                      )?.nodePath];
                                  if (item == null) {
                                    return const SizedBox.shrink();
                                  }
                                  return _buildDataCell(theme, colors, item);
                                },
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _QuickCreateExternalSystemDialog extends StatefulWidget {
  const _QuickCreateExternalSystemDialog({this.suggestedCode = ''});

  final String suggestedCode;

  @override
  State<_QuickCreateExternalSystemDialog> createState() =>
      _QuickCreateExternalSystemDialogState();
}

class _QuickCreateExternalSystemDialogState
    extends State<_QuickCreateExternalSystemDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _codeCtrl = TextEditingController(
    text: widget.suggestedCode
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9-]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), ''),
  );
  late final TextEditingController _nameCtrl = TextEditingController(
    text: widget.suggestedCode.isEmpty
        ? ''
        : '${widget.suggestedCode[0].toUpperCase()}${widget.suggestedCode.substring(1)}',
  );
  final TextEditingController _vendorCtrl = TextEditingController();
  DomainSystemKind _kind = DomainSystemKind.externalApp;

  @override
  void dispose() {
    _codeCtrl.dispose();
    _nameCtrl.dispose();
    _vendorCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Nouvel applicatif externe (« Applicatifs »)'),
      content: SizedBox(
        width: double.maxFinite,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 10,
            children: [
              DropdownButtonFormField<DomainSystemKind>(
                initialValue: _kind,
                decoration: const InputDecoration(
                  labelText: 'Catégorie',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                items: const [
                  DropdownMenuItem(
                    value: DomainSystemKind.externalApp,
                    child: Text('Application externe (API tierce / SaaS)'),
                  ),
                  DropdownMenuItem(
                    value: DomainSystemKind.dataStore,
                    child: Text('Base de données / Stockage (MongoDB, Postgres…)'),
                  ),
                  DropdownMenuItem(
                    value: DomainSystemKind.messaging,
                    child: Text('Broker / Bus / Gateway (Kafka, RabbitMQ…)'),
                  ),
                  DropdownMenuItem(
                    value: DomainSystemKind.openSourceTool,
                    child: Text('Tools openSource (Keycloak, Camunda…)'),
                  ),
                  DropdownMenuItem(
                    value: DomainSystemKind.microservice,
                    child: Text('(Micro)Service interne'),
                  ),
                  DropdownMenuItem(
                    value: DomainSystemKind.worker,
                    child: Text('Batch / Worker / CLI interne'),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _kind = v);
                },
              ),
              TextFormField(
                key: const ValueKey('quick-ext-system-code'),
                controller: _codeCtrl,
                decoration: const InputDecoration(
                  labelText: 'Code technique (kebab-case)',
                  hintText: 'ex. stripe-api',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                validator: (v) =>
                    RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$').hasMatch(
                      v?.trim() ?? '',
                    )
                    ? null
                    : 'Attendu en kebab-case (2+ caractères)',
              ),
              TextFormField(
                key: const ValueKey('quick-ext-system-name'),
                controller: _nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nom affiché',
                  hintText: 'ex. Stripe Payments API',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                validator: (v) => (v?.trim().length ?? 0) >= 2
                    ? null
                    : 'Minimum 2 caractères',
              ),
              TextFormField(
                controller: _vendorCtrl,
                decoration: const InputDecoration(
                  labelText: 'Éditeur / Fournisseur (optionnel)',
                  hintText: 'ex. Stripe Inc.',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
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
        FilledButton(
          key: const ValueKey('quick-ext-system-save'),
          onPressed: () {
            if (!(_formKey.currentState?.validate() ?? false)) return;
            Navigator.of(context).pop((
              code: _codeCtrl.text.trim(),
              name: _nameCtrl.text.trim(),
              vendor: _vendorCtrl.text.trim(),
              kind: _kind,
            ));
          },
          child: const Text('Créer et rattacher'),
        ),
      ],
    );
  }
}
