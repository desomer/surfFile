/// Fiche détaillée d'un point d'entrée entrant ouverte par clic sur sa route :
/// onglets `Definition` (`Request` / `Responses` / `Version`), `Documentation`,
/// `Parameters book` et `Swagger spec preview`, avec sélecteur d'environnement.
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

import '../../models/business_object_spec.dart';
import '../../models/domain_catalog.dart';
import '../../models/domain_contracts.dart';
import '../../models/domain_inbound_endpoints.dart';
import '../../models/spec_forge_project.dart';
import '../../models/value_object_spec.dart';
import '../../services/endpoint_usecase_links_resolver.dart';
import '../../services/exporters/endpoint_asyncapi_exporter.dart';
import '../../services/exporters/endpoint_graphql_exporter.dart';
import '../../services/exporters/endpoint_openapi_exporter.dart';
import '../../services/spec_forge_controller.dart';
import '../spec_split_handle.dart';
import 'capability_links_dialog.dart';
import 'contract_entry_view.dart';
import 'domain_inbound_endpoints_editor.dart';
import 'endpoint_usecases_rules_tab.dart';

/// Page de détail d'un endpoint entrant (`GET /root/price`, etc.).
class InboundEndpointDetailView extends StatefulWidget {
  /// Crée la fiche détaillée de [endpoint] dans le domaine [domainId].
  const InboundEndpointDetailView({
    required this.controller,
    required this.domainId,
    required this.document,
    required this.endpoint,
    this.onJumpToUseCase,
    this.onJumpToBusinessRule,
    super.key,
  });

  /// Contrôleur principal persistant les mises à jour dans le domaine.
  final SpecForgeController controller;

  /// Identifiant du domaine propriétaire.
  final String domainId;

  /// Dernier document d'endpoints du domaine.
  final DomainInboundEndpoints document;

  /// Nœud endpoint affiché.
  final JsonNode endpoint;

  /// Callback de navigation directe vers un Use Case Design.
  final ValueChanged<CapabilityUseCaseJumpTarget>? onJumpToUseCase;

  /// Callback de navigation directe vers une règle de gestion.
  final ValueChanged<CapabilityBusinessRuleJumpTarget>? onJumpToBusinessRule;

  @override
  State<InboundEndpointDetailView> createState() =>
      _InboundEndpointDetailViewState();
}

class _InboundEndpointDetailViewState extends State<InboundEndpointDetailView>
    with TickerProviderStateMixin {
  late final TabController _topTabs;
  late final TabController _defTabs;

  // Documentation controllers
  late final TextEditingController _titleCtrl;
  late final TextEditingController _operationIdCtrl;
  late final TextEditingController _tagsCtrl;
  late final TextEditingController _descriptionCtrl;
  late final TextEditingController _messageNameCtrl;
  late final TextEditingController _correlationIdCtrl;
  late final TextEditingController _graphqlEndpointCtrl;

  // Version tab controllers
  late final TextEditingController _versionCtrl;
  late final TextEditingController _changelogSummaryCtrl;
  late final TextEditingController _changelogAuthorCtrl;

  // Parameters book filters
  final TextEditingController _paramSearchCtrl = TextEditingController();
  String _paramLocationFilter = 'all';

  // Swagger preview format
  bool _swaggerAsJson = false;

  // Split fractions & collapse states
  double _requestCodeFraction = 0.30;
  bool _requestCodeCollapsed = false;
  double _responseCodeFraction = 0.30;
  bool _responseCodeCollapsed = false;

  String _syncedEndpointId = '';
  List<SpecForgeProject> _workspaceProjects = const <SpecForgeProject>[];
  bool _loadingWorkspaceProjects = false;

  FunctionalDomain? get _domain => widget.controller.domainCatalog.domains
      .where((d) => d.id == widget.domainId)
      .firstOrNull;

  DomainInboundEndpoints get _effectiveDocument =>
      _domain?.inboundEndpoints ?? widget.document;

  JsonNode get _effectiveEndpoint =>
      _effectiveDocument.endpointById(widget.endpoint.id) ?? widget.endpoint;

  EndpointDetails get _effectiveDetails =>
      _effectiveDocument.detailsFor(_effectiveEndpoint.id);

  List<ValueObjectSpec> get _valueObjects => [
    for (final item in widget.controller.domainCatalog
        .resolvedValueObjectsForDomain(widget.domainId))
      item.spec,
  ];

  /// Types de contrats et Value Objects du domaine utilisables dans le DSL.
  Set<String> get _externalTypes {
    final types = <String>{};
    final contracts = _domain?.contracts;
    if (contracts != null) {
      for (final group in contracts.groups) {
        for (final entry in group.children) {
          types.add(DomainContracts.technicalNameOf(entry));
          types.add(entry.name);
        }
      }
    }
    for (final vo in _valueObjects) {
      types.add(vo.technicalName);
    }
    types.addAll(_effectiveDocument.schemaTypeNames);
    return types;
  }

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
      LogicalEnvironment(
        id: 'default-dev',
        domainId: widget.domainId,
        environmentCode: 'dev',
        name: 'Dev',
      ),
    ];
  }

  LogicalEnvironment get _activeEnvironment {
    final envs = _availableEnvironments;
    final selectedId = _effectiveDetails.environmentId;
    if (selectedId != null && selectedId.isNotEmpty) {
      final matched = envs
          .where((e) => e.id == selectedId || e.environmentCode == selectedId)
          .firstOrNull;
      if (matched != null) return matched;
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
    _defTabs = TabController(length: 3, vsync: this);
    _titleCtrl = TextEditingController();
    _operationIdCtrl = TextEditingController();
    _tagsCtrl = TextEditingController();
    _descriptionCtrl = TextEditingController();
    _messageNameCtrl = TextEditingController();
    _correlationIdCtrl = TextEditingController();
    _graphqlEndpointCtrl = TextEditingController();
    _versionCtrl = TextEditingController();
    _changelogSummaryCtrl = TextEditingController();
    _changelogAuthorCtrl = TextEditingController();
    _workspaceProjects = <SpecForgeProject>[
      if (widget.controller.project != null) widget.controller.project!,
      ...widget.controller.cachedWorkspaceProjects,
    ];
    _syncTextControllers(force: true);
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
  void didUpdateWidget(InboundEndpointDetailView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
    }
    if (oldWidget.endpoint.id != widget.endpoint.id ||
        oldWidget.domainId != widget.domainId) {
      _syncTextControllers(force: true);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    _topTabs.dispose();
    _defTabs.dispose();
    _titleCtrl.dispose();
    _operationIdCtrl.dispose();
    _tagsCtrl.dispose();
    _descriptionCtrl.dispose();
    _messageNameCtrl.dispose();
    _correlationIdCtrl.dispose();
    _graphqlEndpointCtrl.dispose();
    _versionCtrl.dispose();
    _changelogSummaryCtrl.dispose();
    _changelogAuthorCtrl.dispose();
    _paramSearchCtrl.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) return;
    _syncTextControllers(force: false);
    setState(() {});
  }

  void _syncTextControllers({required bool force}) {
    final ep = _effectiveEndpoint;
    final detail = _effectiveDetails;
    final switched = _syncedEndpointId != ep.id;
    _syncedEndpointId = ep.id;
    if (force || switched) {
      _titleCtrl.text = detail.title;
      _operationIdCtrl.text = detail.operationId;
      _tagsCtrl.text = detail.tags.join(', ');
      _descriptionCtrl.text = detail.description;
      _messageNameCtrl.text = detail.messageName;
      _correlationIdCtrl.text = detail.correlationId;
      _graphqlEndpointCtrl.text = detail.effectiveGraphQlEndpoint;
      _versionCtrl.text = detail.version;
    } else {
      if (_versionCtrl.text != detail.version &&
          !_versionCtrl.selection.isValid) {
        _versionCtrl.text = detail.version;
      }
    }
  }

  Future<void> _saveDetails(EndpointDetails nextDetails) async {
    try {
      final nextDoc = _effectiveDocument.withDetails(
        _effectiveEndpoint.id,
        nextDetails,
      );
      await widget.controller.updateDomainInboundEndpoints(
        widget.domainId,
        nextDoc,
      );
    } on Object catch (e) {
      if (!mounted) return;
      final message = e is FormatException ? e.message : '$e';
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text(message)),
      );
    }
  }

  Future<void> _changeMethod(String nextMethod) async {
    final ep = _effectiveEndpoint;
    if (DomainInboundEndpoints.methodOf(ep) == nextMethod) return;
    try {
      final nextDoc = _effectiveDocument.edit(
        ep,
        method: nextMethod,
        externalTypes: _externalTypes,
      );
      await widget.controller.updateDomainInboundEndpoints(
        widget.domainId,
        nextDoc,
      );
    } on Object catch (e) {
      if (!mounted) return;
      final message = e is FormatException ? e.message : '$e';
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text(message)),
      );
    }
  }

  Future<void> _cycleStage(ContractStage stage) async {
    final detail = _effectiveDetails;
    final current = detail.states[stage] ?? ContractStatus.pending;
    final next = switch (current) {
      ContractStatus.pending => ContractStatus.inProgress,
      ContractStatus.inProgress => ContractStatus.done,
      ContractStatus.done => ContractStatus.pending,
    };
    await _saveDetails(detail.copyWith(states: {...detail.states, stage: next}));
  }

  Future<void> _copyEndpointSignature() async {
    final method = DomainInboundEndpoints.methodOf(_effectiveEndpoint);
    final routePath = DomainInboundEndpoints.openApiPathOf(_effectiveEndpoint);
    final text = '$method $routePath';
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Copié : $text'),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
  }

  Future<void> _editPropertyMeta({
    required String nodePath,
    required String nodeName,
    required String nodeType,
    required bool isResponse,
  }) async {
    final detail = _effectiveDetails;
    final current =
        (isResponse
            ? detail.responsePropertyMeta[nodePath]
            : detail.requestPropertyMeta[nodePath]) ??
        EndpointPropertyMeta.empty;
    final result = await showDialog<EndpointPropertyMeta>(
      context: context,
      builder: (_) => _PropertyMetaDialog(
        nodePath: nodePath,
        nodeName: nodeName,
        nodeType: nodeType,
        initial: current,
      ),
    );
    if (result == null || !mounted) return;
    if (isResponse) {
      final nextMap = Map<String, EndpointPropertyMeta>.of(
        detail.responsePropertyMeta,
      );
      if (result.isEmpty) {
        nextMap.remove(nodePath);
      } else {
        nextMap[nodePath] = result;
      }
      await _saveDetails(detail.copyWith(responsePropertyMeta: nextMap));
    } else {
      final nextMap = Map<String, EndpointPropertyMeta>.of(
        detail.requestPropertyMeta,
      );
      if (result.isEmpty) {
        nextMap.remove(nodePath);
      } else {
        nextMap[nodePath] = result;
      }
      await _saveDetails(detail.copyWith(requestPropertyMeta: nextMap));
    }
  }

  void _showDslHelpDialog() {
    final externalList = _externalTypes.toList()..sort();
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Aide syntaxe YAML DSL (yaml2jsonSchemas)'),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 10,
              children: [
                const Text(
                  'Décrivez les paramètres et payloads avec la syntaxe compacte :',
                ),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Theme.of(
                      dialogContext,
                    ).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const SelectableText(
                    'path:\n'
                    '  id: uuid!\n'
                    'query:\n'
                    '  currency: enum(EUR, USD) = EUR\n'
                    '  limit: int = 20\n'
                    'header:\n'
                    '  X-Correlation-Id: uuid?\n'
                    'cookie:\n'
                    '  sessionId: string?\n'
                    'body:\n'
                    '  amount: decimal!\n'
                    '  tags[]: string\n',
                    style: TextStyle(fontFamily: 'monospace', fontSize: 12),
                  ),
                ),
                const Text(
                  'Modificateurs : ! (requis), ? (nullable), [] (tableau), '
                  '= valeur (défaut), A | B (union), enum(a, b).\n'
                  'URL auto-synchronisée : {id:uuid}, :id(uuid), ?currency:string!&limit:int=20.',
                ),
                if (externalList.isNotEmpty) ...[
                  const Divider(),
                  Text(
                    'Modèles, DTO & Value Objects disponibles dans ce domaine applicatif (${externalList.length}) :',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final name in externalList.take(30))
                        Chip(
                          label: Text(
                            name,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11.5,
                            ),
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final endpoint = _effectiveEndpoint;
    final detail = _effectiveDetails;
    final isAsync = DomainInboundEndpoints.isAsyncEndpoint(endpoint);
    final isGraphQl = DomainInboundEndpoints.isGraphQlEndpoint(endpoint);
    final method = DomainInboundEndpoints.methodOf(endpoint);
    final methodChoices = isAsync
        ? DomainInboundEndpoints.asyncMethods
        : (isGraphQl
              ? DomainInboundEndpoints.graphqlMethods
              : DomainInboundEndpoints.httpMethods);
    final broker = detail.asyncProtocol.trim().isEmpty
        ? 'kafka'
        : detail.asyncProtocol.trim();
    final rawRoutePath = DomainInboundEndpoints.pathOf(endpoint);
    final routePath = DomainInboundEndpoints.openApiPathOf(endpoint);
    final activeEnv = _activeEnvironment;
    final requestSections = _parseSafely(detail.requestSource);
    final responseSections = _parseSafely(detail.responsesSource);
    final domain = _domain;
    final dependenciesSummary = domain == null
        ? null
        : EndpointUseCaseLinksResolver.resolveForInbound(
            catalog: widget.controller.domainCatalog,
            domain: domain,
            endpoint: endpoint,
            details: detail,
            activeProject: widget.controller.project,
            workspaceProjects: _workspaceProjects,
            externalTypes: _externalTypes,
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Barre d'onglets principale
        Material(
          color: colors.surface,
          child: Container(
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(color: colors.outlineVariant),
              ),
            ),
            child: TabBar(
              key: const ValueKey('inbound-detail-top-tabs'),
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
                const Tab(
                  key: ValueKey('inbound-tab-definition'),
                  height: 36,
                  text: 'Definition',
                ),
                const Tab(
                  key: ValueKey('inbound-tab-documentation'),
                  height: 36,
                  text: 'Documentation',
                ),
                const Tab(
                  key: ValueKey('inbound-tab-parameters-book'),
                  height: 36,
                  text: 'Parameters book',
                ),
                Tab(
                  key: const ValueKey('inbound-tab-swagger-preview'),
                  height: 36,
                  text: isAsync
                      ? 'AsyncAPI spec preview'
                      : (isGraphQl
                            ? 'GraphQL SDL preview'
                            : 'Swagger spec preview'),
                ),
                Tab(
                  key: const ValueKey('inbound-tab-usecases-rules'),
                  height: 36,
                  text: dependenciesSummary == null
                      ? 'Use Cases & RG'
                      : 'Use Cases & RG (${dependenciesSummary.useCases.length} UC · ${dependenciesSummary.totalRulesCount} RG)',
                ),
              ],
            ),
          ),
        ),

        // 2. Bandeau d'identité de l'endpoint + sélecteur d'environnement (Prod ▾)
        Container(
          key: const ValueKey('inbound-detail-header-bar'),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            border: Border(
              bottom: BorderSide(color: colors.outlineVariant),
            ),
          ),
          child: Row(
            spacing: 8,
            children: [
              Icon(
                isAsync
                    ? Icons.bolt_rounded
                    : (isGraphQl
                          ? Icons.graphic_eq_rounded
                          : Icons.hub_outlined),
                size: 18,
                color: isAsync
                    ? const Color(0xFF00796B)
                    : (isGraphQl
                          ? const Color(0xFFE10098)
                          : colors.onSurfaceVariant),
              ),
              PopupMenuButton<String>(
                key: const ValueKey('inbound-detail-method-picker'),
                tooltip: isAsync
                    ? 'Changer l’opération AsyncAPI'
                    : (isGraphQl
                          ? 'Changer l’opération GraphQL'
                          : 'Changer la méthode HTTP'),
                initialValue: method,
                itemBuilder: (_) => [
                  for (final m in methodChoices)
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
              if (isAsync)
                PopupMenuButton<String>(
                  key: const ValueKey('inbound-detail-broker-picker'),
                  tooltip: 'Changer le protocole broker AsyncAPI',
                  initialValue: broker,
                  itemBuilder: (_) => [
                    for (final proto in DomainInboundEndpoints.asyncProtocols)
                      PopupMenuItem(
                        value: proto,
                        child: Text(proto.toUpperCase()),
                      ),
                  ],
                  onSelected: (nextProto) => _saveDetails(
                    detail.copyWith(asyncProtocol: nextProto),
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: const Color(0xFF00796B).withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: const Color(0xFF00796B).withValues(alpha: 0.5),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            broker.toUpperCase(),
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF00796B),
                            ),
                          ),
                          const Icon(
                            Icons.arrow_drop_down,
                            size: 14,
                            color: Color(0xFF00796B),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              Expanded(
                child: Row(
                  spacing: 6,
                  children: [
                    Flexible(
                      child: Tooltip(
                        message: rawRoutePath == routePath
                            ? routePath
                            : 'OpenAPI : $routePath\nDSL : $rawRoutePath',
                        child: Text(
                          routePath,
                          key: const ValueKey('inbound-detail-route-path'),
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.w700,
                            decoration: detail.deprecated
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                        ),
                      ),
                    ),
                    Tooltip(
                      message: 'Copier $method $routePath',
                      child: InkWell(
                        key: const ValueKey('inbound-detail-copy-route-btn'),
                        borderRadius: BorderRadius.circular(16),
                        onTap: _copyEndpointSignature,
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: colors.surfaceContainerHighest,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.content_copy_rounded,
                            size: 14,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                    if (detail.title.isNotEmpty)
                      Flexible(
                        child: Text(
                          '— ${detail.title}',
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              ContractPhaseStatusStrip(
                keyPrefix: 'inbound-detail-stage',
                states: detail.states,
                onStageTap: _cycleStage,
              ),
              const SizedBox(width: 8),
              _EnvironmentPickerButton(
                key: const ValueKey('inbound-detail-env-picker'),
                active: activeEnv,
                environments: _availableEnvironments,
                onSelected: (env) =>
                    _saveDetails(detail.copyWith(environmentId: env.id)),
              ),
            ],
          ),
        ),

        // 3. Contenu des 4 onglets principaux
        Expanded(
          child: TabBarView(
            controller: _topTabs,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              _buildDefinitionTab(
                theme,
                colors,
                endpoint,
                detail,
                requestSections,
                responseSections,
              ),
              _buildDocumentationTab(
                theme,
                colors,
                endpoint,
                detail,
                requestSections,
                responseSections,
              ),
              _buildParametersBookTab(theme, colors, detail, requestSections),
              _buildSwaggerPreviewTab(
                theme,
                colors,
                endpoint,
                detail,
                requestSections,
                responseSections,
                activeEnv,
              ),
              if (dependenciesSummary == null)
                const Center(child: Text('Domaine applicatif introuvable.'))
              else
                EndpointUseCasesRulesTab(
                  key: ValueKey('inbound-usecases-rules-tab-${endpoint.id}'),
                  keyPrefix: 'inbound-links',
                  summary: dependenciesSummary,
                  explicitUseCaseIds: detail.linkedUseCaseIds,
                  explicitBusinessRuleIds: detail.linkedBusinessRuleIds,
                  loadingProjects: _loadingWorkspaceProjects,
                  onJumpToUseCase: widget.onJumpToUseCase,
                  onJumpToBusinessRule: widget.onJumpToBusinessRule,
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

  Widget _buildDefinitionTab(
    ThemeData theme,
    ColorScheme colors,
    JsonNode endpoint,
    EndpointDetails detail,
    List<JsonNode> requestSections,
    List<JsonNode> responseSections,
  ) {
    final isAsync = DomainInboundEndpoints.isAsyncEndpoint(endpoint);
    final isGraphQl = DomainInboundEndpoints.isGraphQlEndpoint(endpoint);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          decoration: BoxDecoration(
            color: colors.surface,
            border: Border(bottom: BorderSide(color: colors.outlineVariant)),
          ),
          child: TabBar(
            key: const ValueKey('inbound-definition-sub-tabs'),
            controller: _defTabs,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            indicatorColor: colors.primary,
            labelColor: colors.onSurface,
            unselectedLabelColor: colors.onSurfaceVariant,
            indicatorWeight: 2,
            labelStyle: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
            tabs: [
              Tab(
                key: const ValueKey('inbound-subtab-request'),
                height: 32,
                text: isAsync
                    ? 'Message'
                    : (isGraphQl ? 'Arguments & Headers' : 'Request'),
              ),
              Tab(
                key: const ValueKey('inbound-subtab-responses'),
                height: 32,
                text: isAsync
                    ? 'Reply / DLQ'
                    : (isGraphQl ? 'Data & Errors' : 'Responses'),
              ),
              const Tab(
                key: ValueKey('inbound-subtab-version'),
                height: 32,
                text: 'Version',
              ),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _defTabs,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              _EndpointSchemaSplitPane(
                key: ValueKey('request-pane-${endpoint.id}'),
                repoId: 'inbound_request',
                source: detail.requestSource,
                propertyMeta: detail.requestPropertyMeta,
                externalTypes: _externalTypes,
                contracts: _domain?.contracts,
                valueObjects: _valueObjects,
                isResponseMode: false,
                isAsync: isAsync,
                isGraphQl: isGraphQl,
                leftHeaderTitle: isAsync
                    ? 'Message parameters, headers, payload...'
                    : (isGraphQl
                          ? 'GraphQL headers, arguments...'
                          : 'Parameters query, header, cookie...'),
                codeFraction: _requestCodeFraction,
                collapsed: _requestCodeCollapsed,
                onCodeFractionChanged: (v) =>
                    setState(() => _requestCodeFraction = v),
                onCollapsedChanged: (v) =>
                    setState(() => _requestCodeCollapsed = v),
                onSaveSource: (nextYaml) =>
                    _saveDetails(detail.copyWith(requestSource: nextYaml)),
                onResetTemplate: () => _saveDetails(
                  detail.copyWith(
                    requestSource:
                        DomainInboundEndpoints.defaultRequestSourceForUrl(
                          DomainInboundEndpoints.pathOf(endpoint),
                          isAsync: isAsync,
                          isGraphQl: isGraphQl,
                        ),
                  ),
                ),
                onShowHelp: _showDslHelpDialog,
                onEditPropertyMeta: (path, name, type) => _editPropertyMeta(
                  nodePath: path,
                  nodeName: name,
                  nodeType: type,
                  isResponse: false,
                ),
              ),
              _EndpointSchemaSplitPane(
                key: ValueKey('responses-pane-${endpoint.id}'),
                repoId: 'inbound_responses',
                source: detail.responsesSource,
                propertyMeta: detail.responsePropertyMeta,
                externalTypes: _externalTypes,
                contracts: _domain?.contracts,
                valueObjects: _valueObjects,
                isResponseMode: true,
                isAsync: isAsync,
                isGraphQl: isGraphQl,
                leftHeaderTitle: isAsync
                    ? 'Reply / DLQ (reply, dlq...)'
                    : (isGraphQl
                          ? 'GraphQL Response (data, errors...)'
                          : 'Responses (200, 400, 404...)'),
                codeFraction: _responseCodeFraction,
                collapsed: _responseCodeCollapsed,
                onCodeFractionChanged: (v) =>
                    setState(() => _responseCodeFraction = v),
                onCollapsedChanged: (v) =>
                    setState(() => _responseCodeCollapsed = v),
                onSaveSource: (nextYaml) =>
                    _saveDetails(detail.copyWith(responsesSource: nextYaml)),
                onResetTemplate: () => _saveDetails(
                  detail.copyWith(
                    responsesSource: isAsync
                        ? EndpointDetails.defaultAsyncResponsesSource
                        : (isGraphQl
                              ? EndpointDetails.defaultGraphQlResponsesSource
                              : EndpointDetails.defaultResponsesSource),
                  ),
                ),
                onShowHelp: _showDslHelpDialog,
                onEditPropertyMeta: (path, name, type) => _editPropertyMeta(
                  nodePath: path,
                  nodeName: name,
                  nodeType: type,
                  isResponse: true,
                ),
              ),
              _buildVersionTab(theme, colors, detail),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildVersionTab(
    ThemeData theme,
    ColorScheme colors,
    EndpointDetails detail,
  ) {
    void bumpVersion(int partIndex) {
      final parts = detail.version.split('.').map(int.parse).toList();
      parts[partIndex] += 1;
      for (var i = partIndex + 1; i < parts.length; i++) {
        parts[i] = 0;
      }
      final next = parts.join('.');
      _versionCtrl.text = next;
      unawaited(_saveDetails(detail.copyWith(version: next)));
    }

    Future<void> addChangelogEntry() async {
      final summary = _changelogSummaryCtrl.text.trim();
      final versionText = _versionCtrl.text.trim();
      if (!ContractDetails.versionPattern.hasMatch(versionText)) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(content: Text('Version attendue au format x.y.z.')),
        );
        return;
      }
      if (summary.isEmpty) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(content: Text('Saisissez un résumé de modification.')),
        );
        return;
      }
      final entry = EndpointVersionEntry(
        version: versionText,
        date: DateTime.now().toUtc(),
        summary: summary,
        author: _changelogAuthorCtrl.text.trim(),
      );
      _changelogSummaryCtrl.clear();
      await _saveDetails(
        detail.copyWith(
          version: versionText,
          versions: [entry, ...detail.versions],
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 880),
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
                      Text(
                        'Versionnement & cycle de vie',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          SizedBox(
                            width: 150,
                            child: TextField(
                              key: const ValueKey('inbound-version-field'),
                              controller: _versionCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Version (x.y.z)',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                              onSubmitted: (value) {
                                final trimmed = value.trim();
                                if (ContractDetails.versionPattern.hasMatch(
                                  trimmed,
                                )) {
                                  unawaited(
                                    _saveDetails(
                                      detail.copyWith(version: trimmed),
                                    ),
                                  );
                                }
                              },
                            ),
                          ),
                          OutlinedButton(
                            key: const ValueKey('inbound-bump-patch-btn'),
                            onPressed: () => bumpVersion(2),
                            child: const Text('+ Patch'),
                          ),
                          OutlinedButton(
                            key: const ValueKey('inbound-bump-minor-btn'),
                            onPressed: () => bumpVersion(1),
                            child: const Text('+ Minor'),
                          ),
                          OutlinedButton(
                            key: const ValueKey('inbound-bump-major-btn'),
                            onPressed: () => bumpVersion(0),
                            child: const Text('+ Major'),
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Switch(
                                value: detail.deprecated,
                                onChanged: (v) => _saveDetails(
                                  detail.copyWith(deprecated: v),
                                ),
                              ),
                              const Text('Déprécié'),
                            ],
                          ),
                        ],
                      ),
                      const Divider(),
                      Row(
                        spacing: 12,
                        children: [
                          Text(
                            'Avancement :',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          ContractPhaseStatusStrip(
                            keyPrefix: 'inbound-version-stage',
                            states: detail.states,
                            onStageTap: _cycleStage,
                            iconSize: 18,
                          ),
                        ],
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
                        'Historique des versions (${detail.versions.length})',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Row(
                        spacing: 8,
                        children: [
                          Expanded(
                            flex: 3,
                            child: TextField(
                              key: const ValueKey('inbound-changelog-summary'),
                              controller: _changelogSummaryCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Note de version',
                                hintText: 'ex. Ajout du paramètre query currency',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ),
                          Expanded(
                            child: TextField(
                              controller: _changelogAuthorCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Auteur',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ),
                          FilledButton.icon(
                            key: const ValueKey('inbound-add-version-btn'),
                            onPressed: addChangelogEntry,
                            icon: const Icon(Icons.add, size: 16),
                            label: const Text('Consigner'),
                          ),
                        ],
                      ),
                      if (detail.versions.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Text(
                            'Aucune version consignée pour le moment.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        )
                      else
                        for (final (idx, entry) in detail.versions.indexed)
                          ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: Chip(
                              label: Text(
                                'v${entry.version}',
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              visualDensity: VisualDensity.compact,
                            ),
                            title: Text(entry.summary),
                            subtitle: Text(
                              '${entry.date.toLocal().toIso8601String().substring(0, 16).replaceFirst('T', ' ')}'
                              '${entry.author.isNotEmpty ? ' · ${entry.author}' : ''}',
                            ),
                            trailing: IconButton(
                              icon: const Icon(Icons.delete_outline, size: 18),
                              tooltip: 'Supprimer cette entrée',
                              onPressed: () {
                                final next = [...detail.versions]..removeAt(idx);
                                unawaited(
                                  _saveDetails(detail.copyWith(versions: next)),
                                );
                              },
                            ),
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

  Widget _buildDocumentationTab(
    ThemeData theme,
    ColorScheme colors,
    JsonNode endpoint,
    EndpointDetails detail,
    List<JsonNode> requestSections,
    List<JsonNode> responseSections,
  ) {
    Future<void> saveDocFields() async {
      final tags = _tagsCtrl.text
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      await _saveDetails(
        detail.copyWith(
          title: _titleCtrl.text.trim(),
          operationId: _operationIdCtrl.text.trim(),
          tags: tags,
          description: _descriptionCtrl.text,
          messageName: _messageNameCtrl.text.trim(),
          correlationId: _correlationIdCtrl.text.trim(),
          graphqlEndpoint: _graphqlEndpointCtrl.text.trim(),
        ),
      );
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)
          ?..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text('Documentation enregistrée.'),
              behavior: SnackBarBehavior.floating,
              duration: Duration(seconds: 2),
            ),
          );
      }
    }

    final isAsync = DomainInboundEndpoints.isAsyncEndpoint(endpoint);
    final isGraphQl = DomainInboundEndpoints.isGraphQlEndpoint(endpoint);
    final method = DomainInboundEndpoints.methodOf(endpoint);
    final routePath = DomainInboundEndpoints.openApiPathOf(endpoint);

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          Expanded(
            flex: 3,
            child: Card(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: colors.outlineVariant),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 12,
                  children: [
                    Row(
                      children: [
                        Text(
                          'Métadonnées & Documentation',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Spacer(),
                        FilledButton.icon(
                          key: const ValueKey('inbound-doc-save-btn'),
                          onPressed: saveDocFields,
                          icon: const Icon(Icons.save_outlined, size: 16),
                          label: const Text('Enregistrer'),
                        ),
                      ],
                    ),
                    Row(
                      spacing: 10,
                      children: [
                        Expanded(
                          flex: 2,
                          child: TextField(
                            key: const ValueKey('inbound-doc-title-field'),
                            controller: _titleCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Résumé (summary)',
                              isDense: true,
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        Expanded(
                          child: TextField(
                            key: const ValueKey('inbound-doc-operation-field'),
                            controller: _operationIdCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Operation ID',
                              isDense: true,
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    Row(
                      spacing: 10,
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue:
                                DomainInboundEndpoints.securitySchemes.contains(
                                  detail.security,
                                )
                                ? detail.security
                                : '',
                            decoration: const InputDecoration(
                              labelText: 'Sécurité',
                              isDense: true,
                              border: OutlineInputBorder(),
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: '',
                                child: Text('Non spécifiée'),
                              ),
                              DropdownMenuItem(
                                value: 'public',
                                child: Text('Public'),
                              ),
                              DropdownMenuItem(
                                value: 'bearerAuth',
                                child: Text('Bearer JWT'),
                              ),
                              DropdownMenuItem(
                                value: 'apiKey',
                                child: Text('API Key'),
                              ),
                              DropdownMenuItem(
                                value: 'oauth2',
                                child: Text('OAuth2'),
                              ),
                              DropdownMenuItem(
                                value: 'basicAuth',
                                child: Text('Basic Auth'),
                              ),
                            ],
                            onChanged: (value) {
                              if (value != null) {
                                unawaited(
                                  _saveDetails(
                                    detail.copyWith(security: value),
                                  ),
                                );
                              }
                            },
                          ),
                        ),
                        Expanded(
                          child: TextField(
                            controller: _tagsCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Tags (séparés par des virgules)',
                              isDense: true,
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (isGraphQl)
                      TextField(
                        key: const ValueKey('inbound-doc-graphql-endpoint-field'),
                        controller: _graphqlEndpointCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Chemin endpoint GraphQL',
                          hintText: '/graphql',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                      ),
                    if (isAsync)
                      Row(
                        spacing: 10,
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _messageNameCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Nom du message AsyncAPI',
                                hintText: 'ex. OrderCreatedEvent',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue:
                                  DomainInboundEndpoints.asyncContentTypes
                                      .contains(detail.contentType)
                                  ? detail.contentType
                                  : 'application/json',
                              decoration: const InputDecoration(
                                labelText: 'Content-Type',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                              items: [
                                for (final ct
                                    in DomainInboundEndpoints.asyncContentTypes)
                                  DropdownMenuItem(value: ct, child: Text(ct)),
                              ],
                              onChanged: (value) {
                                if (value != null) {
                                  unawaited(
                                    _saveDetails(
                                      detail.copyWith(contentType: value),
                                    ),
                                  );
                                }
                              },
                            ),
                          ),
                          Expanded(
                            child: TextField(
                              controller: _correlationIdCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Correlation ID',
                                hintText: r'$message.header#/correlationId',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ),
                        ],
                      ),
                    Expanded(
                      child: TextField(
                        key: const ValueKey('inbound-doc-description-field'),
                        controller: _descriptionCtrl,
                        maxLines: null,
                        expands: true,
                        textAlignVertical: TextAlignVertical.top,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 13,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Description Markdown',
                          hintText:
                              'Décrivez les règles métier, préconditions, erreurs et exemples d’appel…',
                          border: OutlineInputBorder(),
                          alignLabelWithHint: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Card(
              elevation: 0,
              color: colors.surfaceContainerLow,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: colors.outlineVariant),
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 12,
                  children: [
                    Row(
                      spacing: 8,
                      children: [
                        HttpMethodBadge(method: method, compact: false),
                        Expanded(
                          child: Text(
                            routePath,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      _titleCtrl.text.trim().isEmpty
                          ? 'Sans résumé'
                          : _titleCtrl.text.trim(),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (_descriptionCtrl.text.trim().isNotEmpty)
                      SelectableText(_descriptionCtrl.text.trim())
                    else
                      Text(
                        'Aucune description rédigée.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    const Divider(),
                    Text(
                      'Synthèse du contrat',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        Chip(
                          avatar: const Icon(Icons.input_rounded, size: 15),
                          label: Text(
                            '${DomainInboundEndpoints.countLeafProperties(requestSections)} prop. Request',
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                        for (final res in responseSections)
                          Chip(
                            label: Text(
                              'HTTP ${res.name}',
                              style: TextStyle(
                                color: httpStatusCodeColor(res.name),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            visualDensity: VisualDensity.compact,
                          ),
                        if (detail.security.isNotEmpty)
                          Chip(
                            avatar: const Icon(
                              Icons.lock_outline_rounded,
                              size: 15,
                            ),
                            label: Text(detail.security),
                            visualDensity: VisualDensity.compact,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildParametersBookTab(
    ThemeData theme,
    ColorScheme colors,
    EndpointDetails detail,
    List<JsonNode> requestSections,
  ) {
    final rows = <({String location, JsonNode node})>[];
    void collect(String location, JsonNode node) {
      if (node.children.isEmpty) {
        if (node.type != 'null' &&
            node.type != Yaml2JsonSchemasParser.objectType) {
          rows.add((location: location, node: node));
        }
        return;
      }
      for (final child in node.children) {
        collect(location, child);
      }
    }

    for (final section in requestSections) {
      final loc = section.name.toLowerCase();
      if (section.children.isEmpty &&
          section.type != 'null' &&
          section.type != Yaml2JsonSchemasParser.objectType) {
        rows.add((location: loc, node: section));
      } else {
        for (final child in section.children) {
          collect(loc, child);
        }
      }
    }

    final isAsync = DomainInboundEndpoints.isAsyncEndpoint(_effectiveEndpoint);
    final isGraphQl = DomainInboundEndpoints.isGraphQlEndpoint(
      _effectiveEndpoint,
    );
    final locations = isAsync
        ? const ['all', 'parameters', 'headers', 'payload']
        : (isGraphQl
              ? const ['all', 'headers', 'arguments']
              : const ['all', 'path', 'query', 'header', 'cookie', 'body']);
    final activeFilter = locations.contains(_paramLocationFilter)
        ? _paramLocationFilter
        : 'all';

    final query = _paramSearchCtrl.text.trim().toLowerCase();
    final filtered = rows.where((item) {
      if (activeFilter != 'all' && item.location != activeFilter) {
        return false;
      }
      if (query.isEmpty) return true;
      final meta =
          detail.requestPropertyMeta[item.node.path] ??
          EndpointPropertyMeta.empty;
      return item.node.path.toLowerCase().contains(query) ||
          item.node.type.toLowerCase().contains(query) ||
          meta.description.toLowerCase().contains(query);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 260,
                child: TextField(
                  key: const ValueKey('inbound-param-book-search'),
                  controller: _paramSearchCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search, size: 18),
                    hintText: 'Filtrer un paramètre…',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              for (final loc in locations)
                ChoiceChip(
                  label: Text(loc == 'all' ? 'Tous (${rows.length})' : loc),
                  selected: activeFilter == loc,
                  onSelected: (_) => setState(() => _paramLocationFilter = loc),
                ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Text(
                    rows.isEmpty
                        ? 'Aucun paramètre défini dans l’onglet Request.'
                        : 'Aucun paramètre ne correspond au filtre.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                )
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: DataTable(
                      columns: const [
                        DataColumn(label: Text('In')),
                        DataColumn(label: Text('Paramètre')),
                        DataColumn(label: Text('Type')),
                        DataColumn(label: Text('Requis')),
                        DataColumn(label: Text('Défaut / Enum')),
                        DataColumn(label: Text('Description')),
                        DataColumn(label: Text('Exemple')),
                        DataColumn(label: Text('')),
                      ],
                      rows: [
                        for (final item in filtered)
                          _buildParameterBookRow(colors, detail, item),
                      ],
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  DataRow _buildParameterBookRow(
    ColorScheme colors,
    EndpointDetails detail,
    ({String location, JsonNode node}) item,
  ) {
    final node = item.node;
    final meta =
        detail.requestPropertyMeta[node.path] ?? EndpointPropertyMeta.empty;
    final required =
        item.location == 'path' || node.properties['required'] == true;
    final isArray = node.properties['array'] == true;
    final nullable = node.properties['nullable'] == true;
    final typeText =
        '${node.type}${isArray ? '[]' : ''}${nullable ? '?' : ''}';
    final extra = <String>[
      if (node.properties.containsKey('default')) '= ${node.properties['default']}',
      if (node.properties['enum'] is List &&
          (node.properties['enum'] as List).isNotEmpty)
        'enum(${(node.properties['enum'] as List).join(', ')})',
    ].join(' · ');

    return DataRow(
      cells: [
        DataCell(
          Chip(
            label: Text(
              item.location.toUpperCase(),
              style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700),
            ),
            visualDensity: VisualDensity.compact,
          ),
        ),
        DataCell(
          Text(
            node.path.startsWith('${item.location}.')
                ? node.path.substring(item.location.length + 1)
                : node.name,
            style: const TextStyle(
              fontFamily: 'monospace',
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        DataCell(
          Text(
            typeText,
            style: TextStyle(fontFamily: 'monospace', color: colors.primary),
          ),
        ),
        DataCell(
          Icon(
            required ? Icons.check_circle : Icons.remove,
            size: 16,
            color: required ? Colors.green : colors.outline,
          ),
        ),
        DataCell(Text(extra)),
        DataCell(
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 260),
            child: Text(
              meta.description,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
        DataCell(
          Text(
            meta.example,
            style: const TextStyle(fontFamily: 'monospace'),
          ),
        ),
        DataCell(
          IconButton(
            icon: const Icon(Icons.edit_outlined, size: 16),
            tooltip: 'Éditer la description et l’exemple',
            onPressed: () => _editPropertyMeta(
              nodePath: node.path,
              nodeName: node.name,
              nodeType: node.type,
              isResponse: false,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSwaggerPreviewTab(
    ThemeData theme,
    ColorScheme colors,
    JsonNode endpoint,
    EndpointDetails detail,
    List<JsonNode> requestSections,
    List<JsonNode> responseSections,
    LogicalEnvironment activeEnv,
  ) {
    final isAsync = DomainInboundEndpoints.isAsyncEndpoint(endpoint);
    final isGraphQl = DomainInboundEndpoints.isGraphQlEndpoint(endpoint);
    final String rendered;
    if (isGraphQl) {
      rendered = EndpointGraphQlExporter.buildOperationSdl(
        endpoint: endpoint,
        details: detail,
        requestSections: requestSections,
        responseSections: responseSections,
        domain: _domain,
        environment: activeEnv,
        valueObjects: _valueObjects,
        sharedTypes: _effectiveDocument.schemaTypes,
      );
    } else {
      final specDoc = isAsync
          ? EndpointAsyncApiExporter.buildDocument(
              endpoint: endpoint,
              details: detail,
              messageSections: requestSections,
              replySections: responseSections,
              domain: _domain,
              environment: activeEnv,
              valueObjects: _valueObjects,
            )
          : EndpointOpenApiExporter.buildDocument(
              endpoint: endpoint,
              details: detail,
              requestSections: requestSections,
              responseSections: responseSections,
              domain: _domain,
              environment: activeEnv,
              valueObjects: _valueObjects,
            );
      rendered = _swaggerAsJson
          ? EndpointOpenApiExporter.toPrettyJson(specDoc)
          : EndpointOpenApiExporter.toYaml(specDoc);
    }
    final specLabel = isAsync
        ? 'AsyncAPI 3.0.0'
        : (isGraphQl ? 'GraphQL SDL' : 'OpenAPI 3.0.3');
    final serverText = isAsync
        ? 'Broker: ${EndpointAsyncApiExporter.serverPreviewUrl(protocol: detail.asyncProtocol, envCode: activeEnv.environmentCode, domainCode: _domain?.domainCode ?? 'events')}'
        : (isGraphQl
              ? 'Endpoint: ${EndpointGraphQlExporter.endpointPreviewUrl(graphqlEndpoint: detail.effectiveGraphQlEndpoint, envCode: activeEnv.environmentCode, domainCode: _domain?.domainCode ?? 'api')}'
              : 'Server: https://${activeEnv.environmentCode}.${_domain?.domainCode ?? 'api'}.local');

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
              Chip(
                avatar: Icon(
                  isAsync
                      ? Icons.bolt_rounded
                      : (isGraphQl
                            ? Icons.graphic_eq_rounded
                            : Icons.api_rounded),
                  size: 15,
                ),
                label: Text(specLabel),
                visualDensity: VisualDensity.compact,
              ),
              if (!isGraphQl)
                SegmentedButton<bool>(
                  key: const ValueKey('inbound-swagger-format-toggle'),
                  segments: const [
                    ButtonSegment<bool>(value: false, label: Text('YAML')),
                    ButtonSegment<bool>(value: true, label: Text('JSON')),
                  ],
                  selected: {_swaggerAsJson},
                  onSelectionChanged: (set) =>
                      setState(() => _swaggerAsJson = set.first),
                  showSelectedIcon: false,
                  style: const ButtonStyle(
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              Expanded(
                child: Text(
                  serverText,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontFamily: 'monospace',
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
              FilledButton.tonalIcon(
                key: const ValueKey('inbound-swagger-copy-btn'),
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: rendered));
                  if (!mounted) return;
                  ScaffoldMessenger.maybeOf(context)
                    ?..hideCurrentSnackBar()
                    ..showSnackBar(
                      SnackBar(
                        content: Text(
                          isGraphQl
                              ? 'Schéma $specLabel copié.'
                              : 'Spécification $specLabel (${_swaggerAsJson ? 'JSON' : 'YAML'}) copiée.',
                        ),
                        behavior: SnackBarBehavior.floating,
                        duration: const Duration(seconds: 2),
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
          child: _ReadOnlyCodePreview(
            key: ValueKey('swagger-preview-${endpoint.id}-$_swaggerAsJson'),
            text: rendered,
          ),
        ),
      ],
    );
  }
}

/// Bouton bleu de sélection d'environnement (ex. `Prod ▾`) aligné à droite du bandeau.
class _EnvironmentPickerButton extends StatelessWidget {
  const _EnvironmentPickerButton({
    required this.active,
    required this.environments,
    required this.onSelected,
    super.key,
  });

  final LogicalEnvironment active;
  final List<LogicalEnvironment> environments;
  final ValueChanged<LogicalEnvironment> onSelected;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<LogicalEnvironment>(
      tooltip: 'Changer l’environnement actif',
      initialValue: active,
      itemBuilder: (_) => [
        for (final env in environments)
          PopupMenuItem(
            value: env,
            child: Row(
              spacing: 8,
              children: [
                Icon(
                  env.id == active.id
                      ? Icons.check_circle
                      : Icons.dns_outlined,
                  size: 16,
                  color: env.id == active.id ? const Color(0xFF1E88E5) : null,
                ),
                Text(env.name),
              ],
            ),
          ),
      ],
      onSelected: onSelected,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0xFF2196F3),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              const Icon(Icons.dns_rounded, size: 15, color: Colors.white),
              Text(
                active.name,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Icon(Icons.arrow_drop_down, size: 16, color: Colors.white),
            ],
          ),
        ),
      ),
    );
  }
}

class _ResolvedContractModel {
  const _ResolvedContractModel({
    required this.canonicalKey,
    required this.technicalName,
    required this.object,
  });

  final String canonicalKey;
  final String technicalName;
  final BusinessObjectSpec object;
}

class _SchemaTreeItem {
  const _SchemaTreeItem({
    required this.name,
    required this.rawType,
    required this.displayType,
    this.dslNode,
    this.isExpandedMember = false,
    this.isRecursiveRef = false,
    this.isDepthCapped = false,
    this.recursiveTargetName,
    this.required = false,
    this.nullable = false,
    this.isArray = false,
    this.isRef = false,
    this.hasChildren = false,
    this.description = '',
    this.defaultValue,
    this.enumValues = const <String>[],
    this.constraints = '',
  });

  final JsonNode? dslNode;
  final String name;
  final String rawType;
  final String displayType;
  final bool isExpandedMember;
  final bool isRecursiveRef;
  final bool isDepthCapped;
  final String? recursiveTargetName;
  final bool required;
  final bool nullable;
  final bool isArray;
  final bool isRef;
  final bool hasChildren;
  final String description;
  final String? defaultValue;
  final List<String> enumValues;
  final String constraints;
}

class _SchemaTypeIndex {
  _SchemaTypeIndex({
    required DomainContracts? contracts,
    required List<ValueObjectSpec> valueObjects,
  }) {
    if (contracts != null) {
      for (final group in contracts.groups) {
        for (final entry in group.children) {
          final techName = DomainContracts.technicalNameOf(entry);
          final resolved = _ResolvedContractModel(
            canonicalKey: 'contract:${entry.id}',
            technicalName: techName,
            object: contracts.effectiveObjectFor(entry),
          );
          _contractById[entry.id] = resolved;
          _contractByExactName[techName] = resolved;
          _contractByExactName.putIfAbsent(entry.name, () => resolved);
          _contractByLowerName[techName.toLowerCase()] = resolved;
          _contractByLowerName.putIfAbsent(
            entry.name.toLowerCase(),
            () => resolved,
          );
        }
      }
    }
    for (final vo in valueObjects) {
      _voById[vo.id] = vo;
      _voByExactName[vo.technicalName] = vo;
      _voByExactName.putIfAbsent(vo.name, () => vo);
      _voByLowerName[vo.technicalName.toLowerCase()] = vo;
      _voByLowerName.putIfAbsent(vo.name.toLowerCase(), () => vo);
    }
  }

  final Map<String, _ResolvedContractModel> _contractById = {};
  final Map<String, _ResolvedContractModel> _contractByExactName = {};
  final Map<String, _ResolvedContractModel> _contractByLowerName = {};
  final Map<String, ValueObjectSpec> _voById = {};
  final Map<String, ValueObjectSpec> _voByExactName = {};
  final Map<String, ValueObjectSpec> _voByLowerName = {};

  _ResolvedContractModel? contractFor(String idOrName) {
    final trimmed = idOrName.trim();
    if (trimmed.isEmpty) return null;
    return _contractById[trimmed] ??
        _contractByExactName[trimmed] ??
        _contractByLowerName[trimmed.toLowerCase()];
  }

  ValueObjectSpec? valueObjectFor(String idOrName) {
    final trimmed = idOrName.trim();
    if (trimmed.isEmpty) return null;
    return _voById[trimmed] ??
        _voByExactName[trimmed] ??
        _voByLowerName[trimmed.toLowerCase()];
  }
}

/// Volet split réutilisable pour `Request` et `Responses` :
/// éditeur YAML `SuperCode` repliable à gauche + compteur `N properties` et
/// `SuperTreeView` des propriétés à droite.
class _EndpointSchemaSplitPane extends StatefulWidget {
  const _EndpointSchemaSplitPane({
    required this.repoId,
    required this.source,
    required this.propertyMeta,
    required this.externalTypes,
    required this.contracts,
    required this.valueObjects,
    required this.isResponseMode,
    required this.isAsync,
    this.isGraphQl = false,
    required this.leftHeaderTitle,
    required this.codeFraction,
    required this.collapsed,
    required this.onCodeFractionChanged,
    required this.onCollapsedChanged,
    required this.onSaveSource,
    required this.onResetTemplate,
    required this.onShowHelp,
    required this.onEditPropertyMeta,
    super.key,
  });

  final String repoId;
  final String source;
  final Map<String, EndpointPropertyMeta> propertyMeta;
  final Set<String> externalTypes;
  final DomainContracts? contracts;
  final List<ValueObjectSpec> valueObjects;
  final bool isResponseMode;
  final bool isAsync;
  final bool isGraphQl;
  final String leftHeaderTitle;
  final double codeFraction;
  final bool collapsed;
  final ValueChanged<double> onCodeFractionChanged;
  final ValueChanged<bool> onCollapsedChanged;
  final Future<void> Function(String) onSaveSource;
  final Future<void> Function() onResetTemplate;
  final VoidCallback onShowHelp;
  final void Function(String path, String name, String type) onEditPropertyMeta;

  @override
  State<_EndpointSchemaSplitPane> createState() =>
      _EndpointSchemaSplitPaneState();
}

class _EndpointSchemaSplitPaneState extends State<_EndpointSchemaSplitPane> {
  static const int _maxExpansionDepth = 8;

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
  final _byPath = <String, _SchemaTreeItem>{};
  final _splitRowKey = GlobalKey();
  double _dragOffset = SpecSplitHandle.width / 2;
  Timer? _syncTimer;
  int _syncRevision = 0;
  bool _suppressSync = false;
  bool _singleExpand = false;
  List<JsonNode> _parsedRoots = const [];

  static const _commonStatusCodes = <String>[
    '200',
    '201',
    '204',
    '400',
    '401',
    '403',
    '404',
    '409',
    '422',
    '500',
  ];

  static const _commonAsyncReplies = <String>['reply', 'ack', 'dlq', 'error'];
  static const _commonGraphQlSections = <String>['data', 'errors', 'extensions'];

  double? _splitX(Offset global) {
    final box = _splitRowKey.currentContext?.findRenderObject() as RenderBox?;
    return box?.globalToLocal(global).dx;
  }

  static bool _isExternalReferenceType(String type) =>
      type.isNotEmpty &&
      type != 'null' &&
      !Yaml2JsonSchemasParser.primitives.contains(type) &&
      type != Yaml2JsonSchemasParser.objectType &&
      type != Yaml2JsonSchemasParser.enumType &&
      type != Yaml2JsonSchemasParser.unionType &&
      !Yaml2JsonSchemasParser.compositions.contains(type);

  List<Map<String, Object?>> _parseAndBuildTree(String yaml) {
    final nodes = yaml.trim().isEmpty
        ? const <JsonNode>[]
        : Yaml2JsonSchemasParser(externalTypes: widget.externalTypes)
            .parse(yaml);
    _parsedRoots = nodes;
    return _buildFilteredTreeRows(nodes);
  }

  List<Map<String, Object?>> _buildFilteredTreeRows(List<JsonNode> nodes) {
    _byPath.clear();
    final query = _searchCtrl.text.trim().toLowerCase();
    final typeIndex = _SchemaTypeIndex(
      contracts: widget.contracts,
      valueObjects: widget.valueObjects,
    );

    bool matchesItem(_SchemaTreeItem item) {
      if (query.isEmpty) return true;
      final dsl = item.dslNode;
      final meta = dsl == null
          ? EndpointPropertyMeta.empty
          : (widget.propertyMeta[dsl.path] ?? EndpointPropertyMeta.empty);
      return item.name.toLowerCase().contains(query) ||
          item.rawType.toLowerCase().contains(query) ||
          item.displayType.toLowerCase().contains(query) ||
          item.description.toLowerCase().contains(query) ||
          meta.description.toLowerCase().contains(query) ||
          meta.example.toLowerCase().contains(query);
    }

    _SchemaTreeItem itemForDsl(JsonNode node, {required bool hasChildren}) {
      final req = node.properties['required'] == true;
      final nul = node.properties['nullable'] == true;
      final arr = node.properties['array'] == true;
      return _SchemaTreeItem(
        dslNode: node,
        name: node.name,
        rawType: node.type,
        displayType: '${node.type}${arr ? '[]' : ''}${nul ? '?' : ''}',
        required: req,
        nullable: nul,
        isArray: arr,
        isRef: _isExternalReferenceType(node.type),
        hasChildren: hasChildren,
      );
    }

    Map<String, Object?>? buildAttributeRow(
      BusinessAttribute attr,
      String path, {
      required Set<String> visitedKeys,
      required int depth,
      required bool ancestorMatched,
    }) {
      _ResolvedContractModel? targetContract;
      ValueObjectSpec? targetVo;
      late final String rawType;
      var isRef = false;

      switch (attr.type) {
        case BusinessAttributeType.reference:
          targetContract = typeIndex.contractFor(attr.referenceObjectId);
          rawType =
              targetContract?.technicalName ??
              (attr.referenceObjectId.trim().isNotEmpty
                  ? attr.referenceObjectId.trim()
                  : 'ref');
          isRef = true;
        case BusinessAttributeType.valueObject:
          targetVo = typeIndex.valueObjectFor(attr.valueObjectId);
          rawType =
              targetVo?.technicalName ??
              (attr.valueObjectId.trim().isNotEmpty
                  ? attr.valueObjectId.trim()
                  : 'vo');
          isRef = true;
        case BusinessAttributeType.object:
          rawType = 'object';
        case BusinessAttributeType.enumeration:
          rawType = 'enum';
        case BusinessAttributeType.string:
        case BusinessAttributeType.integer:
        case BusinessAttributeType.number:
        case BusinessAttributeType.boolean:
        case BusinessAttributeType.date:
        case BusinessAttributeType.datetime:
        case BusinessAttributeType.uuid:
        case BusinessAttributeType.email:
        case BusinessAttributeType.url:
        case BusinessAttributeType.json:
          rawType = attr.type.dslKeyword;
      }

      final displayType =
          '$rawType${attr.isArray ? '[]' : ''}${attr.nullable ? '?' : ''}';
      final effectiveDescription = attr.description.trim().isNotEmpty
          ? attr.description.trim()
          : (targetVo != null && targetVo.description.trim().isNotEmpty
                ? targetVo.description.trim()
                : '');

      var isRecursiveRef = false;
      var isDepthCapped = false;
      String? recursiveTargetName;
      List<BusinessAttribute> nestedAttrs = const <BusinessAttribute>[];
      var nextVisited = visitedKeys;

      if (targetContract != null && targetContract.object.attributes.isNotEmpty) {
        if (visitedKeys.contains(targetContract.canonicalKey)) {
          isRecursiveRef = true;
          recursiveTargetName = targetContract.technicalName;
        } else if (depth >= _maxExpansionDepth) {
          isDepthCapped = true;
          recursiveTargetName = targetContract.technicalName;
        } else {
          nestedAttrs = targetContract.object.attributes;
          nextVisited = <String>{...visitedKeys, targetContract.canonicalKey};
        }
      } else if (targetVo != null &&
          targetVo.isComposite &&
          targetVo.fields.isNotEmpty) {
        final voKey = 'vo:${targetVo.id}';
        if (visitedKeys.contains(voKey)) {
          isRecursiveRef = true;
          recursiveTargetName = targetVo.technicalName;
        } else if (depth >= _maxExpansionDepth) {
          isDepthCapped = true;
          recursiveTargetName = targetVo.technicalName;
        } else {
          nestedAttrs = targetVo.fields;
          nextVisited = <String>{...visitedKeys, voKey};
        }
      } else if (attr.type == BusinessAttributeType.object &&
          attr.children.isNotEmpty) {
        if (depth >= _maxExpansionDepth) {
          isDepthCapped = true;
        } else {
          nestedAttrs = attr.children;
        }
      }

      final preliminary = _SchemaTreeItem(
        name: attr.name,
        rawType: rawType,
        displayType: displayType,
        isExpandedMember: true,
        isRecursiveRef: isRecursiveRef,
        isDepthCapped: isDepthCapped,
        recursiveTargetName: recursiveTargetName,
        required: attr.required,
        nullable: attr.nullable,
        isArray: attr.isArray,
        isRef: isRef,
        hasChildren: nestedAttrs.isNotEmpty,
        description: effectiveDescription,
        defaultValue: attr.defaultValue,
        enumValues: attr.enumValues,
        constraints: attr.constraints,
      );
      final selfMatches = ancestorMatched || matchesItem(preliminary);

      final childRows = <Map<String, Object?>>[];
      var ci = 0;
      for (final childAttr in nestedAttrs) {
        final row = buildAttributeRow(
          childAttr,
          '$path.children[$ci]',
          visitedKeys: nextVisited,
          depth: depth + 1,
          ancestorMatched: selfMatches,
        );
        if (row != null) {
          childRows.add(row);
          ci++;
        }
      }

      if (!selfMatches && childRows.isEmpty) return null;
      _byPath[path] = preliminary;
      return {
        'name': attr.name,
        'type': rawType,
        'children': childRows,
      };
    }

    Map<String, Object?>? buildDslRow(
      JsonNode node,
      String path, {
      required bool ancestorMatched,
    }) {
      List<BusinessAttribute> expandedAttrs = const <BusinessAttribute>[];
      var expandedVisited = const <String>{};
      if (node.children.isEmpty && _isExternalReferenceType(node.type)) {
        final contract = typeIndex.contractFor(node.type);
        if (contract != null && contract.object.attributes.isNotEmpty) {
          expandedAttrs = contract.object.attributes;
          expandedVisited = <String>{contract.canonicalKey};
        } else {
          final vo = typeIndex.valueObjectFor(node.type);
          if (vo != null && vo.isComposite && vo.fields.isNotEmpty) {
            expandedAttrs = vo.fields;
            expandedVisited = <String>{'vo:${vo.id}'};
          }
        }
      }

      final item = itemForDsl(
        node,
        hasChildren: node.children.isNotEmpty || expandedAttrs.isNotEmpty,
      );
      final selfMatches = ancestorMatched || matchesItem(item);

      final childRows = <Map<String, Object?>>[];
      var ci = 0;
      if (node.children.isNotEmpty) {
        for (final child in node.children) {
          final childRow = buildDslRow(
            child,
            '$path.children[$ci]',
            ancestorMatched: selfMatches,
          );
          if (childRow != null) {
            childRows.add(childRow);
            ci++;
          }
        }
      } else if (expandedAttrs.isNotEmpty) {
        for (final attr in expandedAttrs) {
          final childRow = buildAttributeRow(
            attr,
            '$path.children[$ci]',
            visitedKeys: expandedVisited,
            depth: 1,
            ancestorMatched: selfMatches,
          );
          if (childRow != null) {
            childRows.add(childRow);
            ci++;
          }
        }
      }

      if (!selfMatches && childRows.isEmpty) return null;
      _byPath[path] = item;
      return {
        'name': node.name,
        'type': node.type,
        'children': childRows,
      };
    }

    final rows = <Map<String, Object?>>[];
    var ri = 0;
    for (final root in nodes) {
      final row = buildDslRow(root, 'nodes[$ri]', ancestorMatched: false);
      if (row != null) {
        rows.add(row);
        ri++;
      }
    }
    return rows;
  }

  void _applyFilter() {
    final rows = _buildFilteredTreeRows(_parsedRoots);
    unawaited(_store.replaceArray(widget.repoId, 'nodes', rows));
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    List<Map<String, Object?>> initialTree = const [];
    String initialError = '';
    try {
      initialTree = _parseAndBuildTree(widget.source);
    } on FormatException catch (e) {
      initialError = e.message;
    }
    _store.registerRepository(
      RepositoryImpl(
        id: widget.repoId,
        json: {
          'source': widget.source,
          'error': initialError,
          'nodes': initialTree,
        },
        onChanged: (change) {
          if (change.path == _sourceBinding.path) _scheduleSync();
        },
      ),
    );
  }

  @override
  void didUpdateWidget(_EndpointSchemaSplitPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source ||
        oldWidget.propertyMeta != widget.propertyMeta ||
        oldWidget.contracts != widget.contracts ||
        !listEquals(oldWidget.valueObjects, widget.valueObjects)) {
      unawaited(_refreshFromExternal(widget.source));
    }
  }

  Future<void> _refreshFromExternal(String nextSource) async {
    final currentDraft = (await _store.readAttribute(_sourceBinding)).text;
    if (!mounted) return;
    if (currentDraft != nextSource) {
      _suppressSync = true;
      try {
        await _store.writeAttribute(
          _sourceBinding,
          nextSource,
          expectedValue: currentDraft,
        );
      } finally {
        _suppressSync = false;
      }
    }
    try {
      final rows = _parseAndBuildTree(nextSource);
      if (!mounted) return;
      await _store.replaceArray(widget.repoId, 'nodes', rows);
      await _store.updateValue(widget.repoId, _errorBinding.path, (_) => '');
      if (mounted) setState(() {});
    } on FormatException catch (e) {
      if (!mounted) return;
      await _store.updateValue(
        widget.repoId,
        _errorBinding.path,
        (_) => e.message,
      );
    }
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    _searchCtrl.dispose();
    _store.dispose();
    super.dispose();
  }

  void _scheduleSync() {
    if (_suppressSync) return;
    final rev = ++_syncRevision;
    _syncTimer?.cancel();
    _syncTimer = Timer(const Duration(milliseconds: 300), () {
      unawaited(_sync(rev));
    });
  }

  Future<void> _sync(int rev) async {
    try {
      await _store.flushBindings();
      final text = (await _store.readAttribute(_sourceBinding)).text;
      if (!mounted || rev != _syncRevision) return;
      final rows = _parseAndBuildTree(text);
      await _store.replaceArray(widget.repoId, 'nodes', rows);
      await _store.updateValue(widget.repoId, _errorBinding.path, (_) => '');
      if (mounted) setState(() {});
      if (text != widget.source) {
        await widget.onSaveSource(text);
      }
    } on FormatException catch (e) {
      if (mounted && rev == _syncRevision) {
        await _store.updateValue(
          widget.repoId,
          _errorBinding.path,
          (_) => e.message,
        );
      }
    } on Exception catch (e) {
      if (mounted && rev == _syncRevision) {
        await _store.updateValue(widget.repoId, _errorBinding.path, (_) => '$e');
      }
    }
  }

  Future<void> _appendStatusCode(String code) async {
    final current = (await _store.readAttribute(_sourceBinding)).text;
    final trimmed = current.trimRight();
    final addition = '$code:\n  message: string!\n';
    final next = trimmed.isEmpty ? addition : '$trimmed\n$addition';
    _suppressSync = true;
    try {
      await _store.writeAttribute(
        _sourceBinding,
        next,
        expectedValue: current,
      );
    } finally {
      _suppressSync = false;
    }
    await _sync(++_syncRevision);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final propCount = DomainInboundEndpoints.countLeafProperties(_parsedRoots);
    final rightHeaderLabel = widget.isResponseMode
        ? (widget.isAsync
              ? '${_parsedRoots.length} channel(s) · $propCount properties'
              : (widget.isGraphQl
                    ? '${_parsedRoots.length} section(s) · $propCount fields'
                    : '${_parsedRoots.length} status · $propCount properties'))
        : '$propCount properties';

    final leftPane = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: colors.surfaceContainerHighest.withValues(alpha: 0.65),
            border: Border(bottom: BorderSide(color: colors.outlineVariant)),
          ),
          child: Row(
            spacing: 4,
            children: [
              Expanded(
                child: Text(
                  widget.leftHeaderTitle,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
              if (widget.isResponseMode)
                PopupMenuButton<String>(
                  tooltip: widget.isAsync
                      ? 'Ajouter une section AsyncAPI (reply, ack, dlq…)'
                      : (widget.isGraphQl
                            ? 'Ajouter une section GraphQL (data, errors, extensions)'
                            : 'Ajouter un code HTTP'),
                  icon: Icon(
                    Icons.add_circle_outline,
                    size: 16,
                    color: colors.onSurfaceVariant,
                  ),
                  iconSize: 16,
                  padding: EdgeInsets.zero,
                  itemBuilder: (_) => widget.isAsync
                      ? [
                          for (final section in _commonAsyncReplies)
                            PopupMenuItem(
                              value: section,
                              child: Text(
                                section,
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                        ]
                      : (widget.isGraphQl
                            ? [
                                for (final section in _commonGraphQlSections)
                                  PopupMenuItem(
                                    value: section,
                                    child: Text(
                                      section,
                                      style: const TextStyle(
                                        fontFamily: 'monospace',
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                              ]
                            : [
                                for (final code in _commonStatusCodes)
                                  PopupMenuItem(
                                    value: code,
                                    child: Text(
                                      'HTTP $code',
                                      style: TextStyle(
                                        fontFamily: 'monospace',
                                        fontWeight: FontWeight.w700,
                                        color: httpStatusCodeColor(code),
                                      ),
                                    ),
                                  ),
                              ]),
                  onSelected: _appendStatusCode,
                ),
              Tooltip(
                message: 'Réinitialiser le gabarit',
                child: InkWell(
                  key: ValueKey('reset-template-${widget.repoId}'),
                  borderRadius: BorderRadius.circular(4),
                  onTap: widget.onResetTemplate,
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      Icons.history,
                      size: 15,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
              Tooltip(
                message: 'Aide syntaxe DSL',
                child: InkWell(
                  key: ValueKey('help-dsl-${widget.repoId}'),
                  borderRadius: BorderRadius.circular(4),
                  onTap: widget.onShowHelp,
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      Icons.help_outline,
                      size: 15,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
              Tooltip(
                message: 'Replier le panneau DSL',
                child: InkWell(
                  key: ValueKey('collapse-dsl-${widget.repoId}'),
                  borderRadius: BorderRadius.circular(4),
                  onTap: () => widget.onCollapsedChanged(true),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      Icons.keyboard_double_arrow_left,
                      size: 16,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: SuperCode(
            id: 'super-code-${widget.repoId}',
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
      ],
    );

    final rightPane = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            border: Border(bottom: BorderSide(color: colors.outlineVariant)),
          ),
          child: Row(
            spacing: 6,
            children: [
              Icon(
                Icons.table_chart_outlined,
                size: 15,
                color: colors.onSurfaceVariant,
              ),
              Flexible(
                child: Text(
                  rightHeaderLabel,
                  key: ValueKey('properties-count-${widget.repoId}'),
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: SizedBox(
                    width: 190,
                    height: 26,
                    child: TextField(
                      key: ValueKey('schema-tree-search-${widget.repoId}'),
                      controller: _searchCtrl,
                      onChanged: (_) => _applyFilter(),
                      style: theme.textTheme.bodySmall,
                      decoration: InputDecoration(
                        hintText: 'Filtrer…',
                        hintStyle: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                        prefixIcon: const Icon(Icons.search, size: 14),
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
                                child: const Icon(Icons.close, size: 13),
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
                  key: ValueKey('schema-tree-expand-all-${widget.repoId}'),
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
                  key: ValueKey('schema-tree-collapse-all-${widget.repoId}'),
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
                  key: ValueKey('schema-tree-single-expand-${widget.repoId}'),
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
            builder: (context, bounds) => SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: math.max(580, bounds.maxWidth),
                child: SuperTreeView(
                  id: 'tree-${widget.repoId}',
                  treeController: _treeController,
                  config: SuperTreeViewConfig(
                    binding: JsonTextBinding(
                      repositoryId: widget.repoId,
                      path: 'nodes',
                    ),
                    headerSize: (bounds.maxWidth * 0.45)
                        .clamp(240.0, 420.0)
                        .toDouble(),
                    rowHeight: 28,
                    emptyText: widget.isResponseMode
                        ? 'Ajoutez un code HTTP (ex. 200:) dans le DSL.'
                        : 'Ajoutez des paramètres dans le DSL à gauche.',
                    placements: const {
                      'header': ['header'],
                      'data': ['data'],
                    },
                  ),
                  header: Builder(
                    builder: (context) {
                      final item =
                          _byPath[JsonListScope.maybeOf(context)?.nodePath];
                      if (item == null) return const SizedBox.shrink();
                      return _buildSchemaHeaderCell(theme, colors, item);
                    },
                  ),
                  data: Builder(
                    builder: (context) {
                      final item =
                          _byPath[JsonListScope.maybeOf(context)?.nodePath];
                      if (item == null) return const SizedBox.shrink();
                      return _buildSchemaDataCell(theme, colors, item);
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );

    return JsonRepositoryScope(
      store: _store,
      child: widget.collapsed
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  width: 34,
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLow,
                    border: Border(
                      right: BorderSide(color: colors.outlineVariant),
                    ),
                  ),
                  child: Column(
                    children: [
                      const SizedBox(height: 4),
                      Tooltip(
                        message: 'Afficher le panneau DSL',
                        child: IconButton(
                          key: ValueKey('expand-dsl-${widget.repoId}'),
                          icon: const Icon(
                            Icons.keyboard_double_arrow_right,
                            size: 18,
                          ),
                          padding: EdgeInsets.zero,
                          onPressed: () => widget.onCollapsedChanged(false),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(child: rightPane),
              ],
            )
          : LayoutBuilder(
              builder: (_, bounds) {
                const minCodeWidth = 200.0;
                const minTreeWidth = 300.0;
                final available = math.max(
                  0.0,
                  bounds.maxWidth - SpecSplitHandle.width,
                );
                final roomy = available > minCodeWidth + minTreeWidth;
                final minFraction = roomy ? minCodeWidth / available : 0.20;
                final maxFraction = roomy
                    ? (available - minTreeWidth) / available
                    : 0.72;
                final codeWidth =
                    available *
                    widget.codeFraction.clamp(minFraction, maxFraction);
                return Row(
                  key: _splitRowKey,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(width: codeWidth, child: leftPane),
                    SpecSplitHandle(
                      onDoubleTap: () => widget.onCodeFractionChanged(0.30),
                      onHorizontalDragDown: (details) {
                        final x = _splitX(details.globalPosition);
                        _dragOffset = x == null
                            ? SpecSplitHandle.width / 2
                            : (x - codeWidth).clamp(0.0, SpecSplitHandle.width);
                      },
                      onHorizontalDragUpdate: (details) {
                        final x = _splitX(details.globalPosition);
                        if (x == null || available <= 0) return;
                        widget.onCodeFractionChanged(
                          ((x - _dragOffset) / available).clamp(
                            minFraction,
                            maxFraction,
                          ),
                        );
                      },
                    ),
                    Expanded(child: rightPane),
                  ],
                );
              },
            ),
    );
  }

  Widget _buildSchemaHeaderCell(
    ThemeData theme,
    ColorScheme colors,
    _SchemaTreeItem item,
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
            _TypePill(
              label: item.displayType,
              color: item.isRef ? Colors.teal : colors.primary,
            )
          else
            Text(
              '${node.children.length} champ(s)',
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
        'body' || 'payload' => Icons.data_object_rounded,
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
            _TypePill(
              label: item.displayType,
              color: item.isRef ? Colors.teal : colors.primary,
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
        _TypePill(
          label: item.displayType,
          color: item.isRef ? Colors.teal : colors.primary,
        ),
        if (item.isRecursiveRef)
          Tooltip(
            message:
                'Référence récursive vers ${item.recursiveTargetName ?? item.rawType} (développement interrompu pour éviter une boucle infinie)',
            child: const _TypePill(
              label: '↻ récursif',
              color: Colors.amber,
            ),
          )
        else if (item.isDepthCapped)
          const Tooltip(
            message:
                'Profondeur maximale d’affichage atteinte pour ce sous-objet',
            child: _TypePill(
              label: '… prof. max',
              color: Colors.blueGrey,
            ),
          ),
      ],
    );
  }

  Widget _buildSchemaDataCell(
    ThemeData theme,
    ColorScheme colors,
    _SchemaTreeItem item,
  ) {
    final node = item.dslNode;
    if (node == null) {
      final badges = <String>[
        if (item.defaultValue != null && item.defaultValue!.trim().isNotEmpty)
          '= ${item.defaultValue!.trim()}',
        if (item.enumValues.isNotEmpty)
          'enum(${item.enumValues.join(', ')})',
        if (item.constraints.trim().isNotEmpty) item.constraints.trim(),
      ];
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
              item.description.isNotEmpty ? item.description : fallbackHint,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: item.description.isNotEmpty
                    ? colors.onSurface.withValues(alpha: 0.82)
                    : colors.onSurfaceVariant,
                fontStyle: item.isRecursiveRef ? FontStyle.italic : null,
              ),
            ),
          ),
          if (item.description.isNotEmpty && badges.isNotEmpty)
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

    final meta = widget.propertyMeta[node.path] ?? EndpointPropertyMeta.empty;
    final isRootEmptySection =
        node.parent == null &&
        !widget.isResponseMode &&
        (node.type == 'null' || node.type == Yaml2JsonSchemasParser.objectType);
    if (isRootEmptySection) {
      return Align(
        alignment: Alignment.centerLeft,
        child: Text(
          '${node.children.length} propriété(s)',
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      );
    }

    final badges = <String>[
      if (node.properties.containsKey('default'))
        '= ${node.properties['default']}',
      if (node.properties['enum'] is List &&
          (node.properties['enum'] as List).isNotEmpty)
        'enum(${(node.properties['enum'] as List).join(', ')})',
      if (meta.format.isNotEmpty) 'format:${meta.format}',
      if (meta.example.isNotEmpty) 'ex:${meta.example}',
    ];

    return InkWell(
      key: ValueKey('edit-prop-${widget.repoId}-${node.path}'),
      onTap: () => widget.onEditPropertyMeta(node.path, node.name, node.type),
      child: Row(
        spacing: 8,
        children: [
          Expanded(
            child: Text(
              meta.description.isNotEmpty
                  ? meta.description
                  : (badges.isEmpty ? 'Description…' : badges.join(' · ')),
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: meta.description.isNotEmpty
                    ? colors.onSurface
                    : colors.onSurfaceVariant,
              ),
            ),
          ),
          if (meta.description.isNotEmpty && badges.isNotEmpty)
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
          if (meta.deprecated)
            Text(
              'DEPRECATED',
              style: theme.textTheme.labelSmall?.copyWith(
                color: Colors.orange.shade800,
                fontWeight: FontWeight.w700,
              ),
            ),
          Icon(Icons.edit_outlined, size: 13, color: colors.onSurfaceVariant),
        ],
      ),
    );
  }
}

class _TypePill extends StatelessWidget {
  const _TypePill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ),
    );
  }
}

class _ReadOnlyCodePreview extends StatefulWidget {
  const _ReadOnlyCodePreview({required this.text, super.key});

  final String text;

  @override
  State<_ReadOnlyCodePreview> createState() => _ReadOnlyCodePreviewState();
}

class _ReadOnlyCodePreviewState extends State<_ReadOnlyCodePreview> {
  static const _repo = 'swagger_preview_repo';
  final _store = JsonRepositoryStore(Directory.systemTemp);
  final _binding = JsonTextBinding(repositoryId: _repo, path: 'spec');

  @override
  void initState() {
    super.initState();
    _store.registerRepository(
      RepositoryImpl(id: _repo, json: {'spec': widget.text}),
    );
  }

  @override
  void didUpdateWidget(_ReadOnlyCodePreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) {
      unawaited(_store.updateValue(_repo, 'spec', (_) => widget.text));
    }
  }

  @override
  void dispose() {
    _store.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return JsonRepositoryScope(
      store: _store,
      child: SuperCode(
        id: 'swagger-spec-readonly-code',
        config: SuperCodeConfig(
          binding: _binding,
          readOnly: true,
          style: SuperCodeStyle(
            theme: theme.brightness == Brightness.dark
                ? SuperCodeTheme.monokaiSublime
                : SuperCodeTheme.atomOneLight,
          ),
        ),
      ),
    );
  }
}

class _PropertyMetaDialog extends StatefulWidget {
  const _PropertyMetaDialog({
    required this.nodePath,
    required this.nodeName,
    required this.nodeType,
    required this.initial,
  });

  final String nodePath;
  final String nodeName;
  final String nodeType;
  final EndpointPropertyMeta initial;

  @override
  State<_PropertyMetaDialog> createState() => _PropertyMetaDialogState();
}

class _PropertyMetaDialogState extends State<_PropertyMetaDialog> {
  late final TextEditingController _descCtrl = TextEditingController(
    text: widget.initial.description,
  );
  late final TextEditingController _exampleCtrl = TextEditingController(
    text: widget.initial.example,
  );
  late final TextEditingController _formatCtrl = TextEditingController(
    text: widget.initial.format,
  );
  late bool _deprecated = widget.initial.deprecated;

  @override
  void dispose() {
    _descCtrl.dispose();
    _exampleCtrl.dispose();
    _formatCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('${widget.nodePath} (${widget.nodeType})'),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 10,
            children: [
              TextField(
                key: const ValueKey('prop-meta-description-field'),
                controller: _descCtrl,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Description',
                  border: OutlineInputBorder(),
                ),
              ),
              TextField(
                key: const ValueKey('prop-meta-example-field'),
                controller: _exampleCtrl,
                decoration: const InputDecoration(
                  labelText: 'Exemple',
                  hintText: 'ex. EUR, 42.50, 550e8400-e29b…',
                  border: OutlineInputBorder(),
                ),
              ),
              TextField(
                controller: _formatCtrl,
                decoration: const InputDecoration(
                  labelText: 'Format OpenAPI (optionnel)',
                  hintText: 'ex. uuid, date-time, int64, email',
                  border: OutlineInputBorder(),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Propriété dépréciée'),
                value: _deprecated,
                onChanged: (v) => setState(() => _deprecated = v),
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
          key: const ValueKey('prop-meta-save-btn'),
          onPressed: () => Navigator.of(context).pop(
            EndpointPropertyMeta(
              description: _descCtrl.text.trim(),
              example: _exampleCtrl.text.trim(),
              format: _formatCtrl.text.trim(),
              deprecated: _deprecated,
            ),
          ),
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}
