/// Atelier Niveau 0 du « Mapping sortant » : source YAML `SuperCode` (appels
/// externes REST & publications AsyncAPI `PUBLISH`/`SEND`) à gauche et
/// `SuperTreeView` filtrable à droite ([DomainOutboundMappingsEditor]).
library;

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:super_container_extensions/super_container_extensions.dart'
    show SuperCode, SuperCodeConfig;
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_schema_dsl/super_schema_dsl.dart';

import '../../models/domain_catalog.dart';
import '../../models/domain_contracts.dart';
import '../../models/domain_outbound_mappings.dart';
import '../../models/reverse_spec_moderation.dart';
import '../reverse_spec_moderation_badge.dart';
import '../spec_chat_focus.dart';
import '../spec_forge_prism_scope.dart';
import '../spec_split_handle.dart';
import 'contract_entry_view.dart';
import 'domain_inbound_endpoints_editor.dart'
    show HttpMethodBadge, httpMethodColor, httpStatusCodeColor;

const _repo = 'domain_outbound_mappings';

enum _OutboundRowKind { group, call, mappingRule, errorRule }

class _OutboundTreeRow {
  const _OutboundTreeRow.group(this.node)
    : kind = _OutboundRowKind.group,
      call = null,
      fieldRule = null,
      isResponseRule = false,
      errorRule = null;

  const _OutboundTreeRow.call(this.node)
    : kind = _OutboundRowKind.call,
      call = node,
      fieldRule = null,
      isResponseRule = false,
      errorRule = null;

  const _OutboundTreeRow.mappingRule({
    required this.call,
    required this.fieldRule,
    required this.isResponseRule,
  }) : kind = _OutboundRowKind.mappingRule,
       node = null,
       errorRule = null;

  const _OutboundTreeRow.errorRule({
    required this.call,
    required this.errorRule,
  }) : kind = _OutboundRowKind.errorRule,
       node = null,
       fieldRule = null,
       isResponseRule = false;

  final _OutboundRowKind kind;
  final JsonNode? node;
  final JsonNode? call;
  final OutboundFieldMappingRule? fieldRule;
  final bool isResponseRule;
  final OutboundErrorMappingRule? errorRule;
}

/// Éditeur isolé par domaine du catalogue des appels sortants : DSL YAML à
/// gauche et `SuperTreeView` enrichi (système cible, port sortant, modèles et
/// aperçu des règles ACL) à droite.
class DomainOutboundMappingsEditor extends StatefulWidget {
  /// Crée l'éditeur Niveau 0 de Mapping sortant.
  const DomainOutboundMappingsEditor({
    required this.document,
    required this.domain,
    required this.catalog,
    required this.onSave,
    required this.onOpen,
    required this.codeFraction,
    required this.onCodeFractionChanged,
    this.externalTypes = const <String>{},
    this.backendServices = const <Microservice>[],
    this.selectedServiceId,
    this.initialSearchQuery,
    this.initialProtocolFilter,
    this.moderationRegistry,
    this.onModerateArtifact,
    this.onDismissArtifact,
    super.key,
  });

  /// Part initiale du volet DSL.
  static const defaultCodeFraction = 0.30;

  /// Document DSL courant du domaine.
  final DomainOutboundMappings document;

  /// Services backend du domaine propriétaires des appels sortants.
  final List<Microservice> backendServices;

  /// Identifiant du service backend sélectionné dans le fil d'Ariane (`null` = Domaine global).
  final String? selectedServiceId;

  /// Requête de recherche pré-remplie à l'ouverture dans la barre de filtres.
  final String? initialSearchQuery;

  /// Filtre de protocole initial (`'all'`, `'rest'` ou `'asyncapi'`).
  final String? initialProtocolFilter;

  /// Registre optionnel de modération Reverse Spec / Reverse Design.
  final ReverseSpecModerationRegistry? moderationRegistry;

  /// Callback de modération d'un appel sortant par son `node.id`.
  final Future<void> Function(
    String artifactId,
    ReverseSpecModerationStatus status, {
    String? reviewerNote,
  })?
  onModerateArtifact;

  /// Callback retirant une entrée de modération par son `node.id`.
  final ValueChanged<String>? onDismissArtifact;

  /// Domaine fonctionnel propriétaire (pour résoudre modèles & ports).
  final FunctionalDomain domain;

  /// Catalogue complet (pour résoudre les systèmes externes).
  final DomainCatalog catalog;

  /// Types externes reconnus dans le DSL.
  final Set<String> externalTypes;

  /// Largeur relative du volet DSL.
  final double codeFraction;

  /// Mise à jour de la largeur relative du volet DSL.
  final ValueChanged<double> onCodeFractionChanged;

  /// Sauvegarde une nouvelle version du document.
  final Future<void> Function(DomainOutboundMappings) onSave;

  /// Ouvre la fiche complète (double arbre Modèle ↔ API) de l'appel d'ID donné.
  final ValueChanged<String> onOpen;

  @override
  State<DomainOutboundMappingsEditor> createState() =>
      _DomainOutboundMappingsEditorState();
}

class _DomainOutboundMappingsEditorState
    extends State<DomainOutboundMappingsEditor> {
  final _store = JsonRepositoryStore(Directory.systemTemp);
  final _treeController = SuperTreeViewController(singleExpand: true);
  final _searchCtrl = TextEditingController();
  final _source = JsonTextBinding(repositoryId: _repo, path: 'source');
  final _error = JsonTextBinding(repositoryId: _repo, path: 'error');
  final _byPath = <String, _OutboundTreeRow>{};
  int _visibleCallsCount = 0;
  int _treeRevision = 0;

  String _protocolFilter = 'all';
  String? _methodFilter;
  String? _serviceFilterId;
  bool _singleExpand = true;

  Timer? _sourceSyncTimer;
  int _sourceSyncRevision = 0;
  bool _suppressSourceSync = false;
  bool _saving = false;
  final _splitRowKey = GlobalKey();
  double _dragOffset = SpecSplitHandle.width / 2;

  bool get _hasActiveFilters =>
      _searchCtrl.text.trim().isNotEmpty ||
      _protocolFilter != 'all' ||
      _methodFilter != null ||
      _serviceFilterId != null;

  List<Microservice> get _availableServices => [
    for (final s in widget.catalog.microservices)
      if (s.domainId == widget.domain.id || s.kind.isOffTheShelf) s,
  ];

  Microservice? _serviceFor(OutboundCallDetails detail, String? groupName) {
    if (detail.targetServiceId != null) {
      final byId = widget.catalog.microservices
          .where((s) => s.id == detail.targetServiceId)
          .firstOrNull;
      if (byId != null) return byId;
    }
    if (groupName != null && groupName.isNotEmpty) {
      final lower = groupName.toLowerCase();
      return _availableServices
          .where(
            (s) =>
                s.serviceCode.toLowerCase() == lower ||
                s.name.toLowerCase() == lower,
          )
          .firstOrNull;
    }
    return null;
  }

  String? _modelShortName(String? entryId) {
    if (entryId == null || entryId.isEmpty) return null;
    if (entryId.startsWith('vo:')) {
      final voId = entryId.substring(3);
      for (final vo in widget.catalog.resolvedValueObjectsForDomain(
        widget.domain.id,
      )) {
        if (vo.spec.id == voId) return vo.spec.technicalName;
      }
      return voId;
    }
    final entry = widget.domain.contracts?.entryById(entryId);
    return entry == null ? null : DomainContracts.technicalNameOf(entry);
  }

  double? _splitX(Offset global) {
    final box = _splitRowKey.currentContext?.findRenderObject() as RenderBox?;
    return box?.globalToLocal(global).dx;
  }

  void _refreshTree() {
    unawaited(_store.replaceArray(_repo, 'nodes', _tree()));
    if (mounted) setState(() {});
  }

  void _resetFilters() {
    _searchCtrl.clear();
    _protocolFilter = 'all';
    _methodFilter = null;
    _serviceFilterId = null;
    _refreshTree();
  }

  bool _matchesCall(JsonNode node, {String? groupName}) {
    final detail = widget.document.detailsFor(node.id);
    if (!detail.matchesService(widget.selectedServiceId)) return false;

    final isAsync = DomainOutboundMappings.isAsyncCall(node);
    final isGraphQl = DomainOutboundMappings.isGraphQlCall(node);
    if (_protocolFilter == 'rest' && (isAsync || isGraphQl)) return false;
    if (_protocolFilter == 'asyncapi' && !isAsync) return false;
    if (_protocolFilter == 'graphql' && !isGraphQl) return false;

    final method = DomainOutboundMappings.methodOf(node);
    if (_methodFilter != null && method != _methodFilter) return false;

    final svc = _serviceFor(detail, groupName);
    if (_serviceFilterId != null && svc?.id != _serviceFilterId) {
      return false;
    }

    final query = _searchCtrl.text.trim().toLowerCase();
    if (query.isEmpty) return true;

    if (method.toLowerCase().contains(query)) return true;
    if (DomainOutboundMappings.pathOf(node).toLowerCase().contains(query)) {
      return true;
    }
    if ((groupName ?? '').toLowerCase().contains(query)) return true;
    if ((svc?.name ?? '').toLowerCase().contains(query)) return true;
    if (detail.title.toLowerCase().contains(query)) return true;
    if (detail.messageName.toLowerCase().contains(query)) return true;
    if (detail.asyncProtocol.toLowerCase().contains(query)) return true;
    if (detail.graphqlEndpoint.toLowerCase().contains(query)) return true;
    if (detail.portSignature.toLowerCase().contains(query)) return true;
    if ((_modelShortName(detail.requestDomainEntryId) ?? '')
        .toLowerCase()
        .contains(query)) {
      return true;
    }
    if ((_modelShortName(detail.responseDomainEntryId) ?? '')
        .toLowerCase()
        .contains(query)) {
      return true;
    }
    for (final r in detail.requestMappings) {
      if (r.sourcePath.toLowerCase().contains(query) ||
          r.targetPath.toLowerCase().contains(query)) {
        return true;
      }
    }
    for (final r in detail.responseMappings) {
      if (r.sourcePath.toLowerCase().contains(query) ||
          r.targetPath.toLowerCase().contains(query)) {
        return true;
      }
    }
    for (final e in detail.errorMappings) {
      if (e.externalStatusOrCode.toLowerCase().contains(query) ||
          e.domainErrorName.toLowerCase().contains(query)) {
        return true;
      }
    }
    return false;
  }

  List<Map<String, Object?>> _tree() {
    _byPath.clear();
    _visibleCallsCount = 0;

    Map<String, Object?>? buildCallRow(
      JsonNode node,
      String path, {
      String? groupName,
    }) {
      if (!_matchesCall(node, groupName: groupName)) return null;
      _visibleCallsCount++;
      _byPath[path] = _OutboundTreeRow.call(node);
      final detail = widget.document.detailsFor(node.id);

      final children = <Map<String, Object?>>[];
      var ci = 0;
      for (final rule in detail.requestMappings) {
        final childPath = '$path.children[$ci]';
        ci++;
        _byPath[childPath] = _OutboundTreeRow.mappingRule(
          call: node,
          fieldRule: rule,
          isResponseRule: false,
        );
        children.add({
          'name': '${rule.sourcePath} → ${rule.targetPath}',
          'type': 'request_mapping',
          'children': const <Map<String, Object?>>[],
        });
      }
      for (final rule in detail.responseMappings) {
        final childPath = '$path.children[$ci]';
        ci++;
        _byPath[childPath] = _OutboundTreeRow.mappingRule(
          call: node,
          fieldRule: rule,
          isResponseRule: true,
        );
        children.add({
          'name': '${rule.sourcePath} → ${rule.targetPath}',
          'type': 'response_mapping',
          'children': const <Map<String, Object?>>[],
        });
      }
      for (final err in detail.errorMappings) {
        final childPath = '$path.children[$ci]';
        ci++;
        _byPath[childPath] = _OutboundTreeRow.errorRule(
          call: node,
          errorRule: err,
        );
        children.add({
          'name':
              '${err.externalStatusOrCode} → ${err.domainErrorName.isEmpty ? err.fallbackStrategy : err.domainErrorName}',
          'type': 'error_mapping',
          'children': const <Map<String, Object?>>[],
        });
      }

      return {
        'name': node.name,
        'type': node.type,
        'children': children,
      };
    }

    final rows = <Map<String, Object?>>[];
    var rootIdx = 0;
    for (final root in widget.document.roots) {
      if (DomainOutboundMappings.isSchemaType(root)) continue;
      if (DomainOutboundMappings.isCall(root)) {
        final row = buildCallRow(root, 'nodes[$rootIdx]');
        if (row != null) {
          rows.add(row);
          rootIdx++;
        }
      } else {
        final groupPath = 'nodes[$rootIdx]';
        final childRows = <Map<String, Object?>>[];
        var childIdx = 0;
        for (final child in root.children) {
          final r = buildCallRow(
            child,
            '$groupPath.children[$childIdx]',
            groupName: root.name,
          );
          if (r != null) {
            childRows.add(r);
            childIdx++;
          }
        }
        if (childRows.isNotEmpty || !_hasActiveFilters) {
          _byPath[groupPath] = _OutboundTreeRow.group(root);
          rows.add({
            'name': root.name,
            'type': root.type,
            'children': childRows,
          });
          rootIdx++;
        }
      }
    }
    return rows;
  }

  static String _normalizeProtocolFilter(String? raw) => switch (raw) {
    'rest' || 'asyncapi' || 'graphql' => raw!,
    _ => 'all',
  };

  @override
  void initState() {
    super.initState();
    _protocolFilter = _normalizeProtocolFilter(widget.initialProtocolFilter);
    final initialQuery = widget.initialSearchQuery?.trim();
    if (initialQuery != null && initialQuery.isNotEmpty) {
      _searchCtrl.text = initialQuery;
    }
    _store.registerRepository(
      RepositoryImpl(
        id: _repo,
        json: {'source': widget.document.source, 'error': '', 'nodes': _tree()},
        onChanged: (change) {
          if (change.path == _source.path) _scheduleSourceSync();
        },
      ),
    );
  }

  @override
  void didUpdateWidget(DomainOutboundMappingsEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    final initialFiltersChanged =
        oldWidget.initialSearchQuery != widget.initialSearchQuery ||
        oldWidget.initialProtocolFilter != widget.initialProtocolFilter;
    if (initialFiltersChanged) {
      _protocolFilter = _normalizeProtocolFilter(widget.initialProtocolFilter);
      _searchCtrl.text = widget.initialSearchQuery?.trim() ?? '';
    }
    if (oldWidget.moderationRegistry != widget.moderationRegistry) {
      _treeRevision++;
    }
    if (oldWidget.document != widget.document ||
        oldWidget.catalog != widget.catalog ||
        oldWidget.domain != widget.domain ||
        oldWidget.selectedServiceId != widget.selectedServiceId ||
        initialFiltersChanged) {
      _treeRevision++;
      unawaited(_store.replaceArray(_repo, 'nodes', _tree()));
      if (oldWidget.document.source != widget.document.source) {
        unawaited(_syncExternalSource(widget.document.source));
      }
    }
  }

  Future<void> _syncExternalSource(String nextSource) async {
    final currentDraft = (await _store.readAttribute(_source)).text;
    if (!mounted || currentDraft == nextSource) return;
    _suppressSourceSync = true;
    try {
      await _store.writeAttribute(
        _source,
        nextSource,
        expectedValue: currentDraft,
      );
    } finally {
      _suppressSourceSync = false;
    }
  }

  @override
  void dispose() {
    _sourceSyncTimer?.cancel();
    _searchCtrl.dispose();
    _store.dispose();
    super.dispose();
  }

  Future<void> _showError(String? message) async {
    if (!mounted) return;
    await _store.updateValue(_repo, _error.path, (_) => message ?? '');
  }

  static String _failure(Object error) => switch (error) {
    FormatException(:final message) => message,
    FileSystemException(:final message) =>
      'Enregistrement impossible : $message',
    StateError(:final message) => 'Enregistrement impossible : $message',
    _ => 'Enregistrement impossible : $error',
  };

  void _scheduleSourceSync() {
    if (_suppressSourceSync) return;
    final revision = ++_sourceSyncRevision;
    _sourceSyncTimer?.cancel();
    _sourceSyncTimer = Timer(const Duration(milliseconds: 300), () {
      unawaited(_syncSource(revision));
    });
  }

  Future<void> _syncSource(int revision) async {
    try {
      await _store.flushBindings();
      final source = (await _store.readAttribute(_source)).text;
      if (!mounted || revision != _sourceSyncRevision) return;
      if (source != widget.document.source) {
        await widget.onSave(
          widget.document.patch(
            source,
            externalTypes: widget.externalTypes,
            defaultServiceId: widget.selectedServiceId,
          ),
        );
      }
      if (mounted && revision == _sourceSyncRevision) await _showError(null);
    } on StateError catch (error) {
      if (mounted && revision == _sourceSyncRevision) {
        await _showError(_failure(error));
      }
    } on Exception catch (error) {
      if (mounted && revision == _sourceSyncRevision) {
        await _showError(_failure(error));
      }
    }
  }

  Future<void> _commit({
    JsonNode? node,
    String? method,
    OutboundCallDetails? detail,
  }) async {
    if (_saving) return;
    _sourceSyncTimer?.cancel();
    final revision = ++_sourceSyncRevision;
    setState(() => _saving = true);
    try {
      await _store.flushBindings();
      final draft = (await _store.readAttribute(_source)).text;
      if (!mounted) return;
      final current = widget.document;
      final parsed = draft == current.source
          ? current
          : current.patch(
              draft,
              externalTypes: widget.externalTypes,
              defaultServiceId: widget.selectedServiceId,
            );
      final next = node == null
          ? parsed
          : parsed.edit(
              parsed.callById(node.id) ??
                  (throw FormatException(
                    'Appel sortant introuvable : ${node.path}.',
                  )),
              method: method,
              detail: detail,
              externalTypes: widget.externalTypes,
            );
      if (next != current) {
        await widget.onSave(next);
      }
      if (mounted && next.source != draft) {
        _suppressSourceSync = true;
        try {
          await _store.writeAttribute(
            _source,
            next.source,
            expectedValue: draft,
          );
        } finally {
          _suppressSourceSync = false;
        }
      }
      await _showError(null);
    } on StateError catch (error) {
      await _showError(_failure(error));
    } on Exception catch (error) {
      await _showError(_failure(error));
    } finally {
      if (mounted) {
        setState(() => _saving = false);
        if (revision != _sourceSyncRevision) {
          _scheduleSourceSync();
        }
      }
    }
  }

  Future<void> _editMeta(JsonNode node) async {
    final result =
        await showDialog<({String method, OutboundCallDetails details})>(
          context: context,
          builder: (_) => _OutboundQuickMetaDialog(
            node: node,
            details: widget.document.detailsFor(node.id),
            services: _availableServices,
            backendServices: widget.backendServices,
          ),
        );
    if (mounted && result != null) {
      await _commit(node: node, method: result.method, detail: result.details);
    }
  }

  void _showOutboundDslHelpDialog() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        final theme = Theme.of(dialogContext);
        final colors = theme.colorScheme;
        return AlertDialog(
          title: const Row(
            spacing: 8,
            children: [
              Icon(Icons.help_outline_rounded, size: 20),
              Text('Aide syntaxe DSL — Mapping sortant (REST & AsyncAPI)'),
            ],
          ),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 12,
                children: [
                  const Text(
                    'Déclarez ici les appels d’API externes et les publications '
                    'd’événements sortants regroupés par système tiers ou port sortant. '
                    'Cliquez ensuite sur une route pour ouvrir le double arbre de mapping Modèle ↔ API.',
                  ),
                  Text(
                    '1. Appels d’API externes HTTP / REST (OpenAPI 3.0.3)',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const SelectableText(
                      'stripe:\n'
                      '  POST /v1/payment_intents:\n'
                      '  GET /v1/payment_intents/{intentId:string}?expand:string:\n'
                      'sap-erp:\n'
                      '  PUT /api/orders/{orderRef:string}:',
                      style: TextStyle(fontFamily: 'monospace', fontSize: 12),
                    ),
                  ),
                  Text(
                    '2. Publications sortantes AsyncAPI 3.0.0 (PUBLISH / SEND uniquement)',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const SelectableText(
                      'pricing-events:\n'
                      '  PUBLISH pricing.{region:string}.updated:\n'
                      'notifications:\n'
                      '  SEND mailer.transactional.send:',
                      style: TextStyle(fontFamily: 'monospace', fontSize: 12),
                    ),
                  ),
                  Text(
                    '• Seuls les appels sortants (HTTP REST + PUBLISH/SEND) sont autorisés ici ; SUBSCRIBE/RECEIVE relèvent des Points d’entrée entrants.\n'
                    '• Si le nom de la rubrique correspond au code d’un applicatif de « Applicatifs » (ex. stripe), le rattachement visuel est automatique.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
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
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final code = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: colors.surfaceContainerHighest.withValues(alpha: 0.65),
            border: Border(bottom: BorderSide(color: colors.outlineVariant)),
          ),
          child: Row(
            spacing: 6,
            children: [
              Icon(
                Icons.call_made_rounded,
                size: 15,
                color: colors.onSurfaceVariant,
              ),
              Expanded(
                child: Text(
                  'Appels externes DSL (REST & PUBLISH/SEND)',
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Tooltip(
                message: 'Aide syntaxe DSL — Mapping sortant',
                child: InkWell(
                  key: const ValueKey('outbound-list-dsl-help-btn'),
                  borderRadius: BorderRadius.circular(4),
                  onTap: _showOutboundDslHelpDialog,
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      Icons.help_outline,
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
            id: 'domain-outbound-mappings-source',
            config: SuperCodeConfig(
              binding: _source,
              errorBinding: _error,
              readOnly: _saving || !SpecForgePrismScope.of(context).canEdit,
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

    final allCalls = widget.document.calls;
    final asyncTotal = allCalls
        .where(DomainOutboundMappings.isAsyncCall)
        .length;
    final graphqlTotal = allCalls
        .where(DomainOutboundMappings.isGraphQlCall)
        .length;
    final restTotal = allCalls.length - asyncTotal - graphqlTotal;
    final services = _availableServices;
    final activeFilterService = services
        .where((s) => s.id == _serviceFilterId)
        .firstOrNull;

    final treeToolbar = Container(
      key: const ValueKey('outbound-tree-toolbar'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 195,
            height: 28,
            child: TextField(
              key: const ValueKey('outbound-tree-search'),
              controller: _searchCtrl,
              onChanged: (_) => _refreshTree(),
              style: theme.textTheme.bodySmall,
              decoration: InputDecoration(
                hintText: 'Filtrer appels, ports, champs…',
                hintStyle: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
                prefixIcon: const Icon(Icons.search, size: 15),
                prefixIconConstraints: const BoxConstraints(minWidth: 28),
                suffixIcon: _searchCtrl.text.isEmpty
                    ? null
                    : InkWell(
                        key: const ValueKey('outbound-tree-search-clear'),
                        onTap: () {
                          _searchCtrl.clear();
                          _refreshTree();
                        },
                        child: const Icon(Icons.close, size: 14),
                      ),
                suffixIconConstraints: const BoxConstraints(minWidth: 24),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 6,
                ),
                border: const OutlineInputBorder(),
              ),
            ),
          ),
          ChoiceChip(
            key: const ValueKey('outbound-filter-protocol-all'),
            label: Text('Tous (${allCalls.length})'),
            selected: _protocolFilter == 'all',
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            onSelected: (_) {
              _protocolFilter = 'all';
              _refreshTree();
            },
          ),
          ChoiceChip(
            key: const ValueKey('outbound-filter-protocol-rest'),
            label: Text('REST ($restTotal)'),
            selected: _protocolFilter == 'rest',
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            onSelected: (_) {
              _protocolFilter = 'rest';
              _refreshTree();
            },
          ),
          ChoiceChip(
            key: const ValueKey('outbound-filter-protocol-asyncapi'),
            label: Text('AsyncAPI ($asyncTotal)'),
            selected: _protocolFilter == 'asyncapi',
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            onSelected: (_) {
              _protocolFilter = 'asyncapi';
              _refreshTree();
            },
          ),
          ChoiceChip(
            key: const ValueKey('outbound-filter-protocol-graphql'),
            label: Text('GraphQL ($graphqlTotal)'),
            selected: _protocolFilter == 'graphql',
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            onSelected: (_) {
              _protocolFilter = 'graphql';
              _refreshTree();
            },
          ),
          if (services.isNotEmpty)
            PopupMenuButton<String>(
              key: const ValueKey('outbound-filter-service'),
              tooltip: 'Filtrer par système externe',
              initialValue: _serviceFilterId ?? '',
              itemBuilder: (_) => [
                const PopupMenuItem(
                  value: '',
                  child: Text('Tous les systèmes'),
                ),
                const PopupMenuDivider(),
                for (final svc in services)
                  PopupMenuItem(
                    value: svc.id,
                    child: Text('${svc.name} (${svc.kind.shortLabel})'),
                  ),
              ],
              onSelected: (val) {
                _serviceFilterId = val.isEmpty ? null : val;
                _refreshTree();
              },
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: activeFilterService == null
                      ? colors.surfaceContainerHighest.withValues(alpha: 0.6)
                      : colors.primaryContainer,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: activeFilterService == null
                        ? colors.outlineVariant
                        : colors.primary,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 4,
                    children: [
                      Icon(
                        Icons.public_rounded,
                        size: 14,
                        color: activeFilterService == null
                            ? colors.onSurfaceVariant
                            : colors.onPrimaryContainer,
                      ),
                      Text(
                        activeFilterService?.name ?? 'Système',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const Icon(Icons.arrow_drop_down, size: 15),
                    ],
                  ),
                ),
              ),
            ),
          PopupMenuButton<String>(
            key: const ValueKey('outbound-filter-method'),
            tooltip: 'Filtrer par méthode / opération',
            initialValue: _methodFilter ?? '',
            itemBuilder: (_) => [
              const PopupMenuItem(value: '', child: Text('Toutes les méthodes')),
              const PopupMenuDivider(),
              for (final method in DomainOutboundMappings.allMethods)
                PopupMenuItem(
                  value: method,
                  child: HttpMethodBadge(method: method),
                ),
            ],
            onSelected: (value) {
              _methodFilter = value.isEmpty ? null : value;
              _refreshTree();
            },
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: _methodFilter == null
                    ? colors.surfaceContainerHighest.withValues(alpha: 0.6)
                    : httpMethodColor(_methodFilter!).withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: _methodFilter == null
                      ? colors.outlineVariant
                      : httpMethodColor(_methodFilter!),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 4,
                  children: [
                    Icon(
                      Icons.filter_list_rounded,
                      size: 14,
                      color: _methodFilter == null
                          ? colors.onSurfaceVariant
                          : httpMethodColor(_methodFilter!),
                    ),
                    Text(
                      _methodFilter ?? 'Méthode',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Icon(Icons.arrow_drop_down, size: 15),
                  ],
                ),
              ),
            ),
          ),
          if (_hasActiveFilters)
            Tooltip(
              message: 'Réinitialiser les filtres ($_visibleCallsCount/${allCalls.length})',
              child: InkWell(
                key: const ValueKey('outbound-tree-reset-filters'),
                borderRadius: BorderRadius.circular(6),
                onTap: _resetFilters,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 4,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 3,
                    children: [
                      Icon(
                        Icons.filter_alt_off_outlined,
                        size: 14,
                        color: colors.primary,
                      ),
                      Text(
                        '$_visibleCallsCount/${allCalls.length}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          SizedBox(
            height: 20,
            child: VerticalDivider(
              width: 8,
              thickness: 1,
              color: colors.outlineVariant,
            ),
          ),
          Tooltip(
            message: 'Tout ouvrir (déplier tous les nœuds)',
            child: InkWell(
              key: const ValueKey('outbound-tree-expand-all'),
              borderRadius: BorderRadius.circular(6),
              onTap: () {
                if (_singleExpand) {
                  setState(() => _singleExpand = false);
                  _treeController.setSingleExpand(false);
                }
                _treeController.expandAll();
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 3,
                  children: [
                    Icon(
                      Icons.unfold_more_rounded,
                      size: 16,
                      color: colors.onSurfaceVariant,
                    ),
                    Text(
                      'Tout ouvrir',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Tooltip(
            message: 'Tout fermer (replier tous les nœuds)',
            child: InkWell(
              key: const ValueKey('outbound-tree-collapse-all'),
              borderRadius: BorderRadius.circular(6),
              onTap: _treeController.collapseAll,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 3,
                  children: [
                    Icon(
                      Icons.unfold_less_rounded,
                      size: 16,
                      color: colors.onSurfaceVariant,
                    ),
                    Text(
                      'Tout fermer',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Tooltip(
            message: 'Ouvrir un seul nœud à la fois (accordéon)',
            child: FilterChip(
              key: const ValueKey('outbound-tree-single-expand'),
              avatar: const Icon(Icons.view_agenda_outlined, size: 14),
              label: const Text('Un seul à la fois'),
              selected: _singleExpand,
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              onSelected: (value) {
                setState(() => _singleExpand = value);
                _treeController.setSingleExpand(value);
              },
            ),
          ),
        ],
      ),
    );

    final tree = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        treeToolbar,
        Expanded(
          child: LayoutBuilder(
            builder: (context, bounds) => SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: math.max(1220, bounds.maxWidth),
                child: SuperTreeView(
                  id: 'domain-outbound-mappings-tree',
                  treeController: _treeController,
                  renderToken: _treeRevision,
                  config: SuperTreeViewConfig(
                    binding: JsonTextBinding(
                      repositoryId: _repo,
                      path: 'nodes',
                    ),
                    headerSize: (bounds.maxWidth * 0.36)
                        .clamp(260.0, 380.0)
                        .toDouble(),
                    rowHeight: 30,
                    emptyText: _hasActiveFilters
                        ? 'Aucun appel sortant ne correspond aux filtres.'
                        : 'Déclarez un appel externe dans le DSL (ex. POST /v1/payment_intents:).',
                    placements: const {
                      'header': ['header'],
                      'data': ['data'],
                    },
                  ),
                  header: Builder(
                    builder: (context) {
                      final row =
                          _byPath[JsonListScope.maybeOf(context)?.nodePath];
                      if (row == null) return const SizedBox.shrink();
                      return _buildHeaderCell(theme, colors, row);
                    },
                  ),
                  data: Builder(
                    builder: (context) {
                      final row =
                          _byPath[JsonListScope.maybeOf(context)?.nodePath];
                      if (row == null) return const SizedBox.shrink();
                      return _buildDataCell(theme, colors, row);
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
      child: LayoutBuilder(
        builder: (_, bounds) {
          const minCodeWidth = 240.0;
          const minTreeWidth = 360.0;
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
              available * widget.codeFraction.clamp(minFraction, maxFraction);
          return Row(
            key: _splitRowKey,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                key: const ValueKey('domain-outbound-code-pane'),
                width: codeWidth,
                child: code,
              ),
              SpecSplitHandle(
                key: const ValueKey('domain-outbound-split-handle'),
                onDoubleTap: () => widget.onCodeFractionChanged(
                  DomainOutboundMappingsEditor.defaultCodeFraction,
                ),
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
              Expanded(child: tree),
            ],
          );
        },
      ),
    );
  }

  Widget _buildHeaderCell(
    ThemeData theme,
    ColorScheme colors,
    _OutboundTreeRow row,
  ) {
    switch (row.kind) {
      case _OutboundRowKind.group:
        final node = row.node!;
        final matchedSvc = _serviceFor(OutboundCallDetails.defaults, node.name);
        return Row(
          spacing: 6,
          children: [
            Icon(
              matchedSvc != null ? Icons.public_rounded : Icons.folder_outlined,
              size: 15,
              color: colors.primary,
            ),
            Flexible(
              child: Text(
                node.name,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            if (matchedSvc != null)
              _PillBadge(
                label: matchedSvc.name,
                color: Colors.teal.shade700,
              ),
          ],
        );

      case _OutboundRowKind.call:
        final node = row.node!;
        final method = DomainOutboundMappings.methodOf(node);
        final isAsync = DomainOutboundMappings.isAsyncCall(node);
        final isGraphQl = DomainOutboundMappings.isGraphQlCall(node);
        final choices = isAsync
            ? DomainOutboundMappings.asyncMethods
            : (isGraphQl
                  ? DomainOutboundMappings.graphqlMethods
                  : DomainOutboundMappings.httpMethods);
        final routePath = DomainOutboundMappings.openApiPathOf(node);
        final detail = widget.document.detailsFor(node.id);
        return Row(
          children: [
            SpecChatFocusToggle(itemId: node.id),
            PopupMenuButton<String>(
              key: ValueKey('outbound-method-${node.path}'),
              tooltip: 'Modifier la méthode / opération',
              enabled: !_saving && SpecForgePrismScope.of(context).canEdit,
              initialValue: method,
              itemBuilder: (_) => [
                for (final m in choices)
                  PopupMenuItem(value: m, child: HttpMethodBadge(method: m)),
              ],
              onSelected: (next) {
                if (next != method) _commit(node: node, method: next);
              },
              child: HttpMethodBadge(method: method, showDropdownIcon: true),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: InkWell(
                  key: ValueKey('open-outbound-${node.path}'),
                  onTap: () => widget.onOpen(node.id),
                  child: Text(
                    routePath,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.w600,
                      decoration: detail.deprecated
                          ? TextDecoration.lineThrough
                          : TextDecoration.underline,
                      color: detail.deprecated
                          ? colors.onSurfaceVariant
                          : colors.onSurface,
                    ),
                  ),
                ),
              ),
            ),
          ],
        );

      case _OutboundRowKind.mappingRule:
        final rule = row.fieldRule!;
        return Row(
          spacing: 6,
          children: [
            Icon(
              row.isResponseRule
                  ? Icons.arrow_back_rounded
                  : Icons.arrow_forward_rounded,
              size: 13,
              color: row.isResponseRule ? Colors.teal : colors.primary,
            ),
            Flexible(
              child: Text(
                '${rule.sourcePath} → ${rule.targetPath}',
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontFamily: 'monospace',
                ),
              ),
            ),
          ],
        );

      case _OutboundRowKind.errorRule:
        final err = row.errorRule!;
        return Row(
          spacing: 6,
          children: [
            Icon(
              Icons.warning_amber_rounded,
              size: 14,
              color: httpStatusCodeColor(err.externalStatusOrCode),
            ),
            Flexible(
              child: Text(
                '${err.externalStatusOrCode} → ${err.domainErrorName.isEmpty ? err.fallbackStrategy : err.domainErrorName}',
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        );
    }
  }

  Widget _buildDataCell(
    ThemeData theme,
    ColorScheme colors,
    _OutboundTreeRow row,
  ) {
    switch (row.kind) {
      case _OutboundRowKind.group:
        final node = row.node!;
        return Align(
          alignment: Alignment.centerLeft,
          child: Text(
            '${node.children.length} appel(s) sortant(s)',
            style: theme.textTheme.bodySmall,
          ),
        );

      case _OutboundRowKind.call:
        final node = row.node!;
        final detail = widget.document.detailsFor(node.id);
        final svc = _serviceFor(detail, node.parent?.name);
        final reqModel = _modelShortName(detail.requestDomainEntryId);
        final resModel = _modelShortName(detail.responseDomainEntryId);
        final modelLabel = (reqModel != null || resModel != null)
            ? '${reqModel ?? '—'} → ${resModel ?? 'void'}'
            : null;
        final totalMappings = detail.totalMappingsCount;

        return InkWell(
          key: ValueKey('edit-outbound-${node.path}'),
          onTap: _saving || !SpecForgePrismScope.of(context).canEdit
              ? null
              : () => _editMeta(node),
          child: Row(
            spacing: 6,
            children: [
              Expanded(
                child: Text(
                  detail.title.isEmpty ? 'Résumé…' : detail.title,
                  overflow: TextOverflow.ellipsis,
                  style: detail.title.isEmpty
                      ? theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        )
                      : null,
                ),
              ),
              if (widget.moderationRegistry != null)
                Builder(
                  builder: (context) {
                    final modEntry = widget.moderationRegistry!.entryFor(
                      ReverseSpecArtifactKind.outboundCall,
                      node.id,
                    );
                    if (modEntry == null) return const SizedBox.shrink();
                    return ReverseSpecModerationBadge(
                      key: ValueKey('outbound-moderation-badge-${node.id}'),
                      entry: modEntry,
                      showOrigin: false,
                      showQuickApprove: true,
                      onModerate: widget.onModerateArtifact == null
                          ? null
                          : (status, {reviewerNote}) => widget
                                .onModerateArtifact!(
                                  node.id,
                                  status,
                                  reviewerNote: reviewerNote,
                                ),
                      onDismiss: widget.onDismissArtifact == null
                          ? null
                          : () => widget.onDismissArtifact!(node.id),
                    );
                  },
                ),
              if (svc != null)
                _PillBadge(
                  label: svc.name,
                  color: Colors.teal.shade700,
                ),
              if (detail.portSignature.isNotEmpty)
                _PillBadge(
                  label: detail.portSignature,
                  color: colors.primary,
                ),
              if (modelLabel != null)
                _PillBadge(
                  label: modelLabel,
                  color: Colors.indigo,
                ),
              _PillBadge(
                label: '$totalMappings ACL',
                color: totalMappings > 0
                    ? Colors.green.shade700
                    : colors.outline,
              ),
              for (final stage in ContractStage.values)
                Tooltip(
                  message:
                      '${contractStageLabels[stage]} : '
                      '${contractStatusLabels[detail.states[stage] ?? ContractStatus.pending]}',
                  child: Icon(
                    contractStageIcons[stage],
                    size: 15,
                    color: contractStatusColor(detail.states[stage], colors),
                  ),
                ),
              Text(detail.version, style: theme.textTheme.bodySmall),
              const Icon(Icons.edit_outlined, size: 14),
            ],
          ),
        );

      case _OutboundRowKind.mappingRule:
        final rule = row.fieldRule!;
        return Row(
          spacing: 6,
          children: [
            _PillBadge(
              label: row.isResponseRule ? 'Retour' : 'Aller',
              color: row.isResponseRule ? Colors.teal : colors.primary,
            ),
            _PillBadge(
              label: rule.transformationSummary,
              color: colors.secondary,
            ),
            if (rule.notes.isNotEmpty)
              Expanded(
                child: Text(
                  rule.notes,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        );

      case _OutboundRowKind.errorRule:
        final err = row.errorRule!;
        return Row(
          spacing: 6,
          children: [
            _PillBadge(
              label: err.retryable ? 'Retryable' : 'Non-retryable',
              color: err.retryable
                  ? Colors.orange.shade800
                  : Colors.red.shade700,
            ),
            Expanded(
              child: Text(
                [
                  if (err.fallbackStrategy.isNotEmpty) err.fallbackStrategy,
                  if (err.description.isNotEmpty) err.description,
                ].join(' · '),
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
          ],
        );
    }
  }
}

class _PillBadge extends StatelessWidget {
  const _PillBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 155),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.13),
          borderRadius: BorderRadius.circular(5),
          border: Border.all(color: color.withValues(alpha: 0.4)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ),
      ),
    );
  }
}

class _OutboundQuickMetaDialog extends StatefulWidget {
  const _OutboundQuickMetaDialog({
    required this.node,
    required this.details,
    required this.services,
    this.backendServices = const <Microservice>[],
  });

  final JsonNode node;
  final OutboundCallDetails details;
  final List<Microservice> services;
  final List<Microservice> backendServices;

  @override
  State<_OutboundQuickMetaDialog> createState() =>
      _OutboundQuickMetaDialogState();
}

class _OutboundQuickMetaDialogState extends State<_OutboundQuickMetaDialog> {
  final _form = GlobalKey<FormState>();
  late final bool _isAsync = DomainOutboundMappings.isAsyncCall(widget.node);
  late final bool _isGraphQl = DomainOutboundMappings.isGraphQlCall(widget.node);
  late String _method = DomainOutboundMappings.methodOf(widget.node);
  late String _title = widget.details.title;
  late String _graphqlEndpoint = widget.details.effectiveGraphQlEndpoint;
  late String? _ownerServiceId =
      widget.backendServices.any((s) => s.id == widget.details.serviceId)
      ? widget.details.serviceId
      : null;
  late String? _serviceId = widget.details.targetServiceId;
  late String _portName = widget.details.outboundPortName;
  late String _portMethod = widget.details.outboundPortMethod;
  late String _version = widget.details.version;
  late bool _deprecated = widget.details.deprecated;
  late final _states = Map<ContractStage, ContractStatus>.of(
    widget.details.states,
  );

  @override
  Widget build(BuildContext context) {
    final choices = _isAsync
        ? DomainOutboundMappings.asyncMethods
        : (_isGraphQl
              ? DomainOutboundMappings.graphqlMethods
              : DomainOutboundMappings.httpMethods);
    return AlertDialog(
      title: Text(widget.node.name),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 10,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: choices.contains(_method)
                      ? _method
                      : choices.first,
                  decoration: InputDecoration(
                    labelText: _isAsync
                        ? 'Opération AsyncAPI sortante'
                        : (_isGraphQl
                              ? 'Opération GraphQL sortante'
                              : 'Méthode HTTP'),
                  ),
                  items: [
                    for (final m in choices)
                      DropdownMenuItem(
                        value: m,
                        child: HttpMethodBadge(method: m),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) _method = v;
                  },
                ),
                if (_isGraphQl)
                  TextFormField(
                    initialValue: _graphqlEndpoint,
                    decoration: const InputDecoration(
                      labelText: 'Chemin endpoint GraphQL (ex. /graphql)',
                    ),
                    onChanged: (v) => _graphqlEndpoint = v.trim(),
                  ),
                if (widget.backendServices.isNotEmpty)
                  DropdownButtonFormField<String?>(
                    key: const ValueKey('outbound-meta-owner-service-dropdown'),
                    initialValue: _ownerServiceId,
                    decoration: const InputDecoration(
                      labelText: 'Service associé (émetteur)',
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('Domaine applicatif global (partagé)'),
                      ),
                      for (final svc in widget.backendServices)
                        DropdownMenuItem<String?>(
                          value: svc.id,
                          child: Text('${svc.name} (${svc.kind.shortLabel})'),
                        ),
                    ],
                    onChanged: (v) => setState(() => _ownerServiceId = v),
                  ),
                DropdownButtonFormField<String>(
                  initialValue:
                      widget.services.any((s) => s.id == _serviceId)
                      ? _serviceId!
                      : '',
                  decoration: const InputDecoration(
                    labelText: 'Système externe (« Applicatifs »)',
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: '',
                      child: Text('Non rattaché'),
                    ),
                    for (final svc in widget.services)
                      DropdownMenuItem(
                        value: svc.id,
                        child: Text('${svc.name} (${svc.kind.shortLabel})'),
                      ),
                  ],
                  onChanged: (v) =>
                      _serviceId = (v == null || v.isEmpty) ? null : v,
                ),
                TextFormField(
                  initialValue: _title,
                  decoration: const InputDecoration(labelText: 'Résumé / Titre'),
                  onChanged: (v) => _title = v,
                ),
                Row(
                  spacing: 8,
                  children: [
                    Expanded(
                      child: TextFormField(
                        initialValue: _portName,
                        decoration: const InputDecoration(
                          labelText: 'Port sortant',
                          hintText: 'PaymentGatewayPort',
                        ),
                        onChanged: (v) => _portName = v.trim(),
                      ),
                    ),
                    Expanded(
                      child: TextFormField(
                        initialValue: _portMethod,
                        decoration: const InputDecoration(
                          labelText: 'Méthode du port',
                          hintText: 'createIntent',
                        ),
                        onChanged: (v) => _portMethod = v.trim(),
                      ),
                    ),
                  ],
                ),
                TextFormField(
                  initialValue: _version,
                  decoration: const InputDecoration(labelText: 'Version'),
                  validator: (s) =>
                      ContractDetails.versionPattern.hasMatch(s?.trim() ?? '')
                      ? null
                      : 'Version attendue : x.y.z',
                  onChanged: (v) => _version = v.trim(),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Appel déprécié'),
                  value: _deprecated,
                  onChanged: (v) => setState(() => _deprecated = v),
                ),
                for (final stage in ContractStage.values)
                  DropdownButtonFormField<ContractStatus>(
                    initialValue: _states[stage] ?? ContractStatus.pending,
                    decoration: InputDecoration(
                      labelText: contractStageLabels[stage],
                      icon: Icon(contractStageIcons[stage]),
                    ),
                    items: [
                      for (final status in ContractStatus.values)
                        DropdownMenuItem(
                          value: status,
                          child: Text(contractStatusLabels[status]!),
                        ),
                    ],
                    onChanged: (v) {
                      if (v != null) _states[stage] = v;
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: () {
            if (!(_form.currentState?.validate() ?? false)) return;
            Navigator.of(context).pop((
              method: _method,
              details: widget.details.copyWith(
                title: _title.trim(),
                targetServiceId: _serviceId,
                clearTargetServiceId: _serviceId == null,
                serviceId: _ownerServiceId,
                clearServiceId:
                    widget.backendServices.isNotEmpty &&
                    _ownerServiceId == null,
                outboundPortName: _portName,
                outboundPortMethod: _portMethod,
                graphqlEndpoint: _isGraphQl ? _graphqlEndpoint : '',
                version: _version,
                deprecated: _deprecated,
                states: _states,
              ),
            ));
          },
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}
