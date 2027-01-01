/// Atelier à deux volets des points d'entrée entrants : source YAML `SuperCode`
/// (endpoints) à gauche et catalogue détaillé `SuperTreeView` à droite.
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
import '../../models/domain_inbound_endpoints.dart';
import '../../models/reverse_spec_moderation.dart';
import '../reverse_spec_moderation_badge.dart';
import '../spec_chat_focus.dart';
import '../spec_forge_prism_scope.dart';
import '../spec_split_handle.dart';
import 'contract_entry_view.dart';

const _repo = 'domain_inbound_endpoints';

/// Couleur associée à une méthode HTTP, opération AsyncAPI ou opération GraphQL.
Color httpMethodColor(String method) => switch (method.toUpperCase()) {
  'GET' => const Color(0xFF2E7D32),
  'POST' => const Color(0xFF1565C0),
  'PUT' => const Color(0xFFEF6C00),
  'PATCH' => const Color(0xFF6A1B9A),
  'DELETE' => const Color(0xFFC62828),
  'HEAD' => const Color(0xFF00695C),
  'OPTIONS' => const Color(0xFF455A64),
  'SUBSCRIBE' => const Color(0xFF00796B),
  'RECEIVE' => const Color(0xFF00838F),
  'PUBLISH' => const Color(0xFF5E35B1),
  'SEND' => const Color(0xFF3949AB),
  'QUERY' => const Color(0xFFE10098),
  'MUTATION' => const Color(0xFFAD1457),
  'SUBSCRIPTION' => const Color(0xFF7B1FA2),
  _ => Colors.indigo,
};

/// Couleur associée à un code statut HTTP (`2xx` vert, `3xx` bleu, `4xx` orange, `5xx` rouge).
Color httpStatusCodeColor(String code) {
  if (code.startsWith('2')) return const Color(0xFF2E7D32);
  if (code.startsWith('3')) return const Color(0xFF1565C0);
  if (code.startsWith('4')) return const Color(0xFFEF6C00);
  if (code.startsWith('5')) return const Color(0xFFC62828);
  return Colors.blueGrey;
}

/// Badge compact coloré affichant une méthode HTTP (optionnellement cliquable).
class HttpMethodBadge extends StatelessWidget {
  /// Crée un badge de méthode HTTP.
  const HttpMethodBadge({
    required this.method,
    this.compact = true,
    this.showDropdownIcon = false,
    super.key,
  });

  /// Méthode HTTP (`GET`, `POST`, `PUT`, `PATCH`, `DELETE`, `HEAD`, `OPTIONS`).
  final String method;

  /// Mode compact pour les lignes d'arbre.
  final bool compact;

  /// Affiche une petite flèche indiquant un menu déroulant.
  final bool showDropdownIcon;

  @override
  Widget build(BuildContext context) {
    final normalized = method.toUpperCase();
    final color = httpMethodColor(normalized);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(compact ? 6 : 8),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 6 : 8,
          vertical: compact ? 1.5 : 3,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              normalized,
              style: TextStyle(
                color: Colors.white,
                fontSize: compact ? 10.5 : 11.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.4,
              ),
            ),
            if (showDropdownIcon)
              const Icon(Icons.arrow_drop_down, color: Colors.white, size: 13),
          ],
        ),
      ),
    );
  }
}

/// Nœud affiché dans l'arbre des endpoints : groupe, route ou sous-détail.
class _TreeRowItem {
  const _TreeRowItem.group(this.node)
    : kind = _TreeRowKind.group,
      endpoint = null,
      detailNode = null,
      sectionLabel = null;

  const _TreeRowItem.endpoint(this.node)
    : kind = _TreeRowKind.endpoint,
      endpoint = node,
      detailNode = null,
      sectionLabel = null;

  const _TreeRowItem.section({
    required this.endpoint,
    required this.sectionLabel,
  }) : kind = _TreeRowKind.section,
       node = null,
       detailNode = null;

  const _TreeRowItem.property({
    required this.endpoint,
    required this.detailNode,
    required this.sectionLabel,
  }) : kind = _TreeRowKind.property,
       node = null;

  final _TreeRowKind kind;
  final JsonNode? node;
  final JsonNode? endpoint;
  final JsonNode? detailNode;
  final String? sectionLabel;
}

enum _TreeRowKind { group, endpoint, section, property }

/// Éditeur isolé par domaine des points d'entrée entrants : DSL YAML à gauche,
/// `SuperTreeView` détaillé à droite.
class DomainInboundEndpointsEditor extends StatefulWidget {
  /// Crée l'éditeur à deux volets.
  const DomainInboundEndpointsEditor({
    required this.document,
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

  /// Part initiale du volet DSL, rétablie par double-clic sur la poignée.
  static const defaultCodeFraction = 0.30;

  /// Document DSL courant du domaine.
  final DomainInboundEndpoints document;

  /// Services backend du domaine disponibles pour rattacher les endpoints.
  final List<Microservice> backendServices;

  /// Identifiant du service backend sélectionné dans le fil d'Ariane (`null` = Domaine global).
  final String? selectedServiceId;

  /// Requête de recherche pré-remplie à l'ouverture dans la barre de filtres.
  final String? initialSearchQuery;

  /// Filtre de protocole initial (`'all'`, `'rest'` ou `'asyncapi'`).
  final String? initialProtocolFilter;

  /// Registre optionnel de modération Reverse Spec / Reverse Design.
  final ReverseSpecModerationRegistry? moderationRegistry;

  /// Callback de modération d'un endpoint entrant par son `node.id`.
  final Future<void> Function(
    String artifactId,
    ReverseSpecModerationStatus status, {
    String? reviewerNote,
  })?
  onModerateArtifact;

  /// Callback retirant une entrée de modération par son `node.id`.
  final ValueChanged<String>? onDismissArtifact;

  /// Types externes connus du domaine (contrats, DTO, Value Objects).
  final Set<String> externalTypes;

  /// Part de la largeur occupée par le volet DSL.
  final double codeFraction;

  /// Callback de mise à jour de la fraction du split.
  final ValueChanged<double> onCodeFractionChanged;

  /// Persiste la nouvelle version du document dans le domaine.
  final Future<void> Function(DomainInboundEndpoints) onSave;

  /// Ouvre la fiche détaillée de l'endpoint d'ID donné.
  final ValueChanged<String> onOpen;

  @override
  State<DomainInboundEndpointsEditor> createState() =>
      _DomainInboundEndpointsEditorState();
}

class _DomainInboundEndpointsEditorState
    extends State<DomainInboundEndpointsEditor> {
  final _store = JsonRepositoryStore(Directory.systemTemp);
  final _treeController = SuperTreeViewController(singleExpand: true);
  final _searchCtrl = TextEditingController();
  final _source = JsonTextBinding(repositoryId: _repo, path: 'source');
  final _error = JsonTextBinding(repositoryId: _repo, path: 'error');
  final _byPath = <String, _TreeRowItem>{};
  final _endpointSummaryCache =
      <String, ({int requestProps, List<String> responseCodes})>{};
  static const int _maxDslCacheEntries = 1024;
  static final Map<(String, String), List<JsonNode>> _sharedDslCache = {};
  Set<String> _cachedExternalTypes = const <String>{};
  String _externalTypesKey = '';
  Yaml2JsonSchemasParser? _dslParser;
  int _treeRevision = 0;
  String _protocolFilter = 'all';
  String? _methodFilter;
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
      _methodFilter != null;

  void _syncExternalTypesCache() {
    final next = <String>{
      ...widget.externalTypes,
      ...widget.document.schemaTypeNames,
    };
    if (_dslParser != null &&
        _cachedExternalTypes.length == next.length &&
        _cachedExternalTypes.containsAll(next)) {
      return;
    }
    _cachedExternalTypes = Set<String>.unmodifiable(next);
    final sorted = _cachedExternalTypes.toList()..sort();
    _externalTypesKey = sorted.join('\x00');
    _dslParser = Yaml2JsonSchemasParser(externalTypes: _cachedExternalTypes);
  }

  void _refreshTree() {
    unawaited(_store.replaceArray(_repo, 'nodes', _tree()));
    if (mounted) setState(() {});
  }

  void _resetFilters() {
    _searchCtrl.clear();
    _protocolFilter = 'all';
    _methodFilter = null;
    _refreshTree();
  }

  bool _matchesEndpointQuick(JsonNode node, EndpointDetails detail) {
    if (!detail.matchesService(widget.selectedServiceId)) return false;

    final isAsync = DomainInboundEndpoints.isAsyncEndpoint(node);
    final isGraphQl = DomainInboundEndpoints.isGraphQlEndpoint(node);
    if (_protocolFilter == 'rest' && (isAsync || isGraphQl)) return false;
    if (_protocolFilter == 'asyncapi' && !isAsync) return false;
    if (_protocolFilter == 'graphql' && !isGraphQl) return false;

    final method = DomainInboundEndpoints.methodOf(node);
    if (_methodFilter != null && method != _methodFilter) return false;
    return true;
  }

  bool _matchesEndpointQuery(
    JsonNode node, {
    required EndpointDetails detail,
    required String query,
    required String? groupName,
    required List<JsonNode> reqSections,
    required List<JsonNode> resSections,
  }) {
    if (query.isEmpty) return true;
    final method = DomainInboundEndpoints.methodOf(node);
    if (method.toLowerCase().contains(query)) return true;
    if (DomainInboundEndpoints.pathOf(node).toLowerCase().contains(query)) {
      return true;
    }
    if (DomainInboundEndpoints.openApiPathOf(node)
        .toLowerCase()
        .contains(query)) {
      return true;
    }
    if ((groupName ?? '').toLowerCase().contains(query)) return true;
    if (detail.title.toLowerCase().contains(query)) return true;
    if (detail.operationId.toLowerCase().contains(query)) return true;
    if (detail.messageName.toLowerCase().contains(query)) return true;
    if (detail.asyncProtocol.toLowerCase().contains(query)) return true;
    if (detail.graphqlEndpoint.toLowerCase().contains(query)) return true;
    if (detail.tags.any((t) => t.toLowerCase().contains(query))) return true;

    bool matchesNodes(List<JsonNode> nodes) {
      for (final n in nodes) {
        if (n.name.toLowerCase().contains(query) ||
            n.type.toLowerCase().contains(query)) {
          return true;
        }
        if (matchesNodes(n.children)) return true;
      }
      return false;
    }

    return matchesNodes(reqSections) || matchesNodes(resSections);
  }

  double? _splitX(Offset global) {
    final box = _splitRowKey.currentContext?.findRenderObject() as RenderBox?;
    return box?.globalToLocal(global).dx;
  }

  List<JsonNode> _tryParseDsl(String yaml) {
    if (yaml.trim().isEmpty) return const [];
    _syncExternalTypesCache();
    final key = (_externalTypesKey, yaml);
    final cached = _sharedDslCache[key];
    if (cached != null) return cached;
    List<JsonNode> parsed;
    try {
      parsed = _dslParser!.parse(yaml);
    } on FormatException {
      parsed = const [];
    }
    if (_sharedDslCache.length >= _maxDslCacheEntries) {
      _sharedDslCache.remove(_sharedDslCache.keys.first);
    }
    _sharedDslCache[key] = parsed;
    return parsed;
  }

  List<Map<String, Object?>> _tree() {
    _treeRevision++;
    _byPath.clear();
    _endpointSummaryCache.clear();
    _syncExternalTypesCache();
    final query = _searchCtrl.text.trim().toLowerCase();

    Map<String, Object?> buildPropertyRow(
      JsonNode endpoint,
      JsonNode propNode,
      String sectionLabel,
      String path,
    ) {
      _byPath[path] = _TreeRowItem.property(
        endpoint: endpoint,
        detailNode: propNode,
        sectionLabel: sectionLabel,
      );
      if (propNode.children.isEmpty) {
        return const <String, Object?>{};
      }
      return {
        'children': [
          for (final (i, child) in propNode.children.indexed)
            buildPropertyRow(
              endpoint,
              child,
              sectionLabel,
              '$path.children[$i]',
            ),
        ],
      };
    }

    Map<String, Object?>? buildEndpointRow(
      JsonNode node,
      String path, {
      String? groupName,
    }) {
      final detail = widget.document.detailsFor(node.id);
      if (!_matchesEndpointQuick(node, detail)) {
        return null;
      }
      final reqSections = _tryParseDsl(detail.requestSource);
      final resSections = _tryParseDsl(detail.responsesSource);
      if (!_matchesEndpointQuery(
        node,
        detail: detail,
        query: query,
        groupName: groupName,
        reqSections: reqSections,
        resSections: resSections,
      )) {
        return null;
      }
      _byPath[path] = _TreeRowItem.endpoint(node);
      final reqPropsCount = DomainInboundEndpoints.countLeafProperties(
        reqSections,
      );
      final resCodes = [for (final s in resSections) s.name];
      _endpointSummaryCache[node.id] = (
        requestProps: reqPropsCount,
        responseCodes: resCodes,
      );

      final subRows = <Map<String, Object?>>[];
      var subIndex = 0;

      // Sections non vides issues du DSL Request de l'endpoint.
      for (final section in reqSections) {
        final hasContent =
            section.children.isNotEmpty ||
            (section.type != 'null' &&
                section.type != Yaml2JsonSchemasParser.objectType);
        if (!hasContent) continue;
        final sectionPath = '$path.children[$subIndex]';
        subIndex++;
        if (section.children.isEmpty) {
          subRows.add(
            buildPropertyRow(node, section, 'request', sectionPath),
          );
        } else {
          _byPath[sectionPath] = _TreeRowItem.section(
            endpoint: node,
            sectionLabel: 'request:${section.name}',
          );
          subRows.add({
            'children': [
              for (final (ci, child) in section.children.indexed)
                buildPropertyRow(
                  node,
                  child,
                  'request:${section.name}',
                  '$sectionPath.children[$ci]',
                ),
            ],
          });
        }
      }

      // Codes statut issus du DSL Responses de l'endpoint.
      for (final statusNode in resSections) {
        final statusPath = '$path.children[$subIndex]';
        subIndex++;
        _byPath[statusPath] = _TreeRowItem.section(
          endpoint: node,
          sectionLabel: 'response:${statusNode.name}',
        );
        subRows.add(
          statusNode.children.isEmpty
              ? const <String, Object?>{}
              : {
                  'children': [
                    for (final (ci, child) in statusNode.children.indexed)
                      buildPropertyRow(
                        node,
                        child,
                        'response:${statusNode.name}',
                        '$statusPath.children[$ci]',
                      ),
                  ],
                },
        );
      }

      // Fallback : si le DSL de liste déclare des sections inline sur l'endpoint
      // alors que Request/Responses sont encore vierges, on les affiche aussi.
      if (subRows.isEmpty && node.children.isNotEmpty) {
        for (final inlineChild in node.children) {
          final inlinePath = '$path.children[$subIndex]';
          subIndex++;
          subRows.add(
            buildPropertyRow(node, inlineChild, 'inline', inlinePath),
          );
        }
      }

      return subRows.isEmpty
          ? const <String, Object?>{}
          : {'children': subRows};
    }

    final result = <Map<String, Object?>>[];
    var rootIdx = 0;
    for (final root in widget.document.roots) {
      if (DomainInboundEndpoints.isSchemaType(root)) continue;
      if (DomainInboundEndpoints.isEndpoint(root)) {
        final row = buildEndpointRow(root, 'nodes[$rootIdx]');
        if (row != null) {
          result.add(row);
          rootIdx++;
        }
      } else {
        final groupPath = 'nodes[$rootIdx]';
        final matchedChildren = <Map<String, Object?>>[];
        var childIdx = 0;
        for (final child in root.children) {
          final childRow = buildEndpointRow(
            child,
            '$groupPath.children[$childIdx]',
            groupName: root.name,
          );
          if (childRow != null) {
            matchedChildren.add(childRow);
            childIdx++;
          }
        }
        if (matchedChildren.isNotEmpty || !_hasActiveFilters) {
          _byPath[groupPath] = _TreeRowItem.group(root);
          result.add(
            matchedChildren.isEmpty
                ? const <String, Object?>{}
                : {'children': matchedChildren},
          );
          rootIdx++;
        }
      }
    }
    return result;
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
  void didUpdateWidget(DomainInboundEndpointsEditor oldWidget) {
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
        oldWidget.selectedServiceId != widget.selectedServiceId ||
        initialFiltersChanged) {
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
    EndpointDetails? detail,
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
              parsed.endpointById(node.id) ??
                  (throw FormatException('Endpoint introuvable : ${node.path}.')),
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
    final result = await showDialog<({String method, EndpointDetails details})>(
      context: context,
      builder: (_) => _EndpointMetaForm(
        node: node,
        details: widget.document.detailsFor(node.id),
        backendServices: widget.backendServices,
      ),
    );
    if (mounted && result != null) {
      await _commit(node: node, method: result.method, detail: result.details);
    }
  }

  void _showEndpointsDslHelpDialog() {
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
              Text('Aide syntaxe DSL — Endpoints & paramètres URL'),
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
                    'Les paramètres déclarés dans l’URL alimentent automatiquement '
                    'les sections path: et query: de l’onglet Request, et sont '
                    'normalisés en OpenAPI 3.0.3 dans Swagger spec preview.',
                  ),
                  Text(
                    '1. Paramètres de chemin OpenAPI 3.0.3 (avec type inline)',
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
                      'pricing:\n'
                      '  GET /root/price/{sku}:              # → path.sku: string!\n'
                      '  GET /root/price/{sku:uuid}:         # → path.sku: uuid!\n'
                      '  GET /orders/{id:int}/items/{ref}:   # → id: int!, ref: string!\n'
                      '  GET /legacy/:sku(uuid):             # compatible style Postman',
                      style: TextStyle(fontFamily: 'monospace', fontSize: 12),
                    ),
                  ),
                  Text(
                    '2. Query params dans l’URL (après ? séparés par &)',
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
                      'pricing:\n'
                      '  GET /root/price?currency&limit:int=20:\n'
                      '  GET /root/price/{sku:uuid}?currency:string!&includeTax:bool=false&tags[]:string:\n'
                      '  GET /search?q!&page=1&sort=asc:',
                      style: TextStyle(fontFamily: 'monospace', fontSize: 12),
                    ),
                  ),
                  Text(
                    '3. Canaux & messages entrants AsyncAPI 3.0.0 (consommateurs uniquement)',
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
                      'events:\n'
                      '  SUBSCRIBE orders.{orderId:uuid}.created:   # consommateur entrant\n'
                      '  RECEIVE payments.authorized:               # action AsyncAPI receive',
                      style: TextStyle(fontFamily: 'monospace', fontSize: 12),
                    ),
                  ),
                  Text(
                    'Règles rapides :\n'
                    '• Sans espace autour de : dans l’URL ({id:uuid}, limit:int=20) pour rester valide en YAML sans guillemets.\n'
                    '• Modificateurs : ! (requis), ? (nullable), [] (tableau), =valeur (défaut).\n'
                    '• REST génère une spec OpenAPI 3.0.3 ; SUBSCRIBE/RECEIVE génèrent une spec AsyncAPI 3.0.0 (les publications sortantes PUBLISH/SEND relèvent des ports sortants).',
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
              Icon(Icons.code_rounded, size: 15, color: colors.onSurfaceVariant),
              Expanded(
                child: Text(
                  'Endpoints DSL (REST & AsyncAPI)',
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Tooltip(
                message: 'Aide syntaxe DSL — Endpoints, path & query params',
                child: InkWell(
                  key: const ValueKey('inbound-list-dsl-help-btn'),
                  borderRadius: BorderRadius.circular(4),
                  onTap: _showEndpointsDslHelpDialog,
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
            id: 'domain-inbound-endpoints-source',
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

    final allEndpoints = widget.document.endpoints;
    final asyncTotal = allEndpoints
        .where(DomainInboundEndpoints.isAsyncEndpoint)
        .length;
    final graphqlTotal = allEndpoints
        .where(DomainInboundEndpoints.isGraphQlEndpoint)
        .length;
    final restTotal = allEndpoints.length - asyncTotal - graphqlTotal;
    final availableMethods = <String>{
      for (final ep in allEndpoints) DomainInboundEndpoints.methodOf(ep),
    };
    final visibleEndpointCount = _endpointSummaryCache.length;

    final treeToolbar = Container(
      key: const ValueKey('inbound-tree-toolbar'),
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
            width: 200,
            height: 28,
            child: TextField(
              key: const ValueKey('inbound-tree-search'),
              controller: _searchCtrl,
              onChanged: (_) => _refreshTree(),
              style: theme.textTheme.bodySmall,
              decoration: InputDecoration(
                hintText: 'Filtrer routes, champs…',
                hintStyle: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
                prefixIcon: const Icon(Icons.search, size: 15),
                prefixIconConstraints: const BoxConstraints(minWidth: 28),
                suffixIcon: _searchCtrl.text.isEmpty
                    ? null
                    : InkWell(
                        key: const ValueKey('inbound-tree-search-clear'),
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
            key: const ValueKey('inbound-filter-protocol-all'),
            label: Text('Tous (${allEndpoints.length})'),
            selected: _protocolFilter == 'all',
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            onSelected: (_) {
              _protocolFilter = 'all';
              _refreshTree();
            },
          ),
          ChoiceChip(
            key: const ValueKey('inbound-filter-protocol-rest'),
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
            key: const ValueKey('inbound-filter-protocol-asyncapi'),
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
            key: const ValueKey('inbound-filter-protocol-graphql'),
            label: Text('GraphQL ($graphqlTotal)'),
            selected: _protocolFilter == 'graphql',
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            onSelected: (_) {
              _protocolFilter = 'graphql';
              _refreshTree();
            },
          ),
          PopupMenuButton<String>(
            key: const ValueKey('inbound-filter-method'),
            tooltip: 'Filtrer par méthode HTTP, AsyncAPI ou GraphQL',
            initialValue: _methodFilter ?? '',
            itemBuilder: (_) => [
              const PopupMenuItem(value: '', child: Text('Toutes les méthodes')),
              const PopupMenuDivider(),
              for (final method in DomainInboundEndpoints.allMethods)
                if (availableMethods.isEmpty ||
                    availableMethods.contains(method) ||
                    _methodFilter == method)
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
                        color: _methodFilter == null
                            ? colors.onSurface
                            : httpMethodColor(_methodFilter!),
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
              message: 'Réinitialiser les filtres ($visibleEndpointCount/${allEndpoints.length})',
              child: InkWell(
                key: const ValueKey('inbound-tree-reset-filters'),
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
                        '$visibleEndpointCount/${allEndpoints.length}',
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
              key: const ValueKey('inbound-tree-expand-all'),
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
              key: const ValueKey('inbound-tree-collapse-all'),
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
            message:
                'Ouvrir un seul nœud à la fois (accordéon : ouvrir un élément referme les autres)',
            child: FilterChip(
              key: const ValueKey('inbound-tree-single-expand'),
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
                width: math.max(920, bounds.maxWidth),
                child: SuperTreeView(
                  id: 'domain-inbound-endpoints-tree',
                  treeController: _treeController,
                  renderToken: _treeRevision,
                  config: SuperTreeViewConfig(
                    binding: JsonTextBinding(
                      repositoryId: _repo,
                      path: 'nodes',
                    ),
                    headerSize: (bounds.maxWidth * 0.42)
                        .clamp(280.0, 420.0)
                        .toDouble(),
                    rowHeight: 30,
                    emptyText: _hasActiveFilters
                        ? 'Aucun endpoint ne correspond aux filtres.'
                        : 'Déclarez un endpoint dans le DSL (ex. GET /root/price:).',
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
                      return _buildHeaderCell(context, theme, colors, item);
                    },
                  ),
                  data: Builder(
                    builder: (context) {
                      final item =
                          _byPath[JsonListScope.maybeOf(context)?.nodePath];
                      if (item == null) return const SizedBox.shrink();
                      return _buildDataCell(context, theme, colors, item);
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
                key: const ValueKey('domain-inbound-code-pane'),
                width: codeWidth,
                child: code,
              ),
              SpecSplitHandle(
                key: const ValueKey('domain-inbound-split-handle'),
                onDoubleTap: () => widget.onCodeFractionChanged(
                  DomainInboundEndpointsEditor.defaultCodeFraction,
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
    BuildContext context,
    ThemeData theme,
    ColorScheme colors,
    _TreeRowItem item,
  ) {
    switch (item.kind) {
      case _TreeRowKind.group:
        final node = item.node!;
        return Row(
          spacing: 6,
          children: [
            Icon(Icons.folder_outlined, size: 15, color: colors.primary),
            Expanded(
              child: Text(
                node.name,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        );

      case _TreeRowKind.endpoint:
        final node = item.node!;
        final method = DomainInboundEndpoints.methodOf(node);
        final isAsync = DomainInboundEndpoints.isAsyncEndpoint(node);
        final isGraphQl = DomainInboundEndpoints.isGraphQlEndpoint(node);
        final methodChoices = isAsync
            ? DomainInboundEndpoints.asyncMethods
            : (isGraphQl
                  ? DomainInboundEndpoints.graphqlMethods
                  : DomainInboundEndpoints.httpMethods);
        final rawRoutePath = DomainInboundEndpoints.pathOf(node);
        final routePath = DomainInboundEndpoints.openApiPathOf(node);
        final detail = widget.document.detailsFor(node.id);
        return Row(
          children: [
            SpecChatFocusToggle(itemId: node.id),
            PopupMenuButton<String>(
              key: ValueKey('method-${node.path}'),
              tooltip: isAsync
                  ? 'Modifier l’opération AsyncAPI de $routePath'
                  : (isGraphQl
                        ? 'Modifier l’opération GraphQL de $routePath'
                        : 'Modifier la méthode HTTP de $routePath'),
              enabled: !_saving && SpecForgePrismScope.of(context).canEdit,
              initialValue: method,
              itemBuilder: (_) => [
                for (final m in methodChoices)
                  PopupMenuItem(
                    value: m,
                    child: HttpMethodBadge(method: m),
                  ),
              ],
              onSelected: (nextMethod) {
                if (nextMethod == method) return;
                _commit(node: node, method: nextMethod);
              },
              child: HttpMethodBadge(method: method, showDropdownIcon: true),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: Tooltip(
                  message: rawRoutePath == routePath
                      ? 'Ouvrir $method $routePath'
                      : 'OpenAPI : $routePath\nDSL : $rawRoutePath',
                  child: InkWell(
                    key: ValueKey('open-endpoint-${node.path}'),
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
            ),
          ],
        );

      case _TreeRowKind.section:
        final label = item.sectionLabel ?? '';
        final isResponse = label.startsWith('response:');
        final sectionName = label.contains(':')
            ? label.substring(label.indexOf(':') + 1)
            : label;
        if (isResponse) {
          final statusColor = httpStatusCodeColor(sectionName);
          return Row(
            spacing: 6,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(color: statusColor.withValues(alpha: 0.5)),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1,
                  ),
                  child: Text(
                    sectionName,
                    style: TextStyle(
                      color: statusColor,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
              ),
              Text(
                'Response',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          );
        }
        return Row(
          spacing: 6,
          children: [
            Icon(Icons.tune_rounded, size: 14, color: colors.secondary),
            Text(
              sectionName,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
                fontFamily: 'monospace',
              ),
            ),
          ],
        );

      case _TreeRowKind.property:
        final prop = item.detailNode!;
        final required = prop.properties['required'] == true;
        final nullable = prop.properties['nullable'] == true;
        final isArray = prop.properties['array'] == true;
        final typeLabel =
            '${prop.type}${isArray ? '[]' : ''}${nullable ? '?' : ''}';
        return Row(
          spacing: 6,
          children: [
            Icon(
              prop.children.isNotEmpty
                  ? Icons.data_object_rounded
                  : Icons.subdirectory_arrow_right_rounded,
              size: 13,
              color: colors.onSurfaceVariant,
            ),
            Flexible(
              child: Text(
                required ? '${prop.name}*' : prop.name,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontFamily: 'monospace',
                  fontWeight: required ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                color: colors.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                child: Text(
                  typeLabel,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontFamily: 'monospace',
                    color: colors.primary,
                  ),
                ),
              ),
            ),
          ],
        );
    }
  }

  Widget _buildDataCell(
    BuildContext context,
    ThemeData theme,
    ColorScheme colors,
    _TreeRowItem item,
  ) {
    switch (item.kind) {
      case _TreeRowKind.group:
        final node = item.node!;
        return Align(
          alignment: Alignment.centerLeft,
          child: Text(
            '${node.children.length} route(s)',
            style: theme.textTheme.bodySmall,
          ),
        );

      case _TreeRowKind.endpoint:
        final node = item.node!;
        final isAsync = DomainInboundEndpoints.isAsyncEndpoint(node);
        final isGraphQl = DomainInboundEndpoints.isGraphQlEndpoint(node);
        final detail = widget.document.detailsFor(node.id);
        final summary = _endpointSummaryCache[node.id];
        final reqProps = summary?.requestProps ?? 0;
        final resCodes = summary?.responseCodes ?? const <String>[];
        final hasAuth =
            detail.security.isNotEmpty && detail.security != 'public';
        final broker = detail.asyncProtocol.trim().isEmpty
            ? 'kafka'
            : detail.asyncProtocol.trim();
        return InkWell(
          key: ValueKey('edit-endpoint-${node.path}'),
          onTap: _saving || !SpecForgePrismScope.of(context).canEdit
              ? null
              : () => _editMeta(node),
          child: Row(
            spacing: 8,
            children: [
              Expanded(
                child: Tooltip(
                  waitDuration: const Duration(milliseconds: 450),
                  showDuration: const Duration(seconds: 10),
                  preferBelow: false,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  decoration: const BoxDecoration(color: Colors.transparent),
                  richMessage: WidgetSpan(
                    child: _EndpointTitleTooltipCard(
                      node: node,
                      detail: detail,
                      requestPropsCount: reqProps,
                      responseCodes: resCodes,
                    ),
                  ),
                  child: Text(
                    key: ValueKey('endpoint-title-${node.path}'),
                    detail.title.isEmpty ? 'Résumé…' : detail.title,
                    overflow: TextOverflow.ellipsis,
                    style: detail.title.isEmpty
                        ? theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          )
                        : null,
                  ),
                ),
              ),
              if (widget.moderationRegistry != null)
                Builder(
                  builder: (context) {
                    final modEntry = widget.moderationRegistry!.entryFor(
                      ReverseSpecArtifactKind.inboundEndpoint,
                      node.id,
                    );
                    if (modEntry == null) return const SizedBox.shrink();
                    return ReverseSpecModerationBadge(
                      key: ValueKey('inbound-moderation-badge-${node.id}'),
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
              if (isAsync)
                _MiniChip(
                  label: broker.toUpperCase(),
                  color: const Color(0xFF00796B),
                ),
              if (isGraphQl)
                _MiniChip(
                  label: detail.effectiveGraphQlEndpoint,
                  color: const Color(0xFFE10098),
                ),
              if (detail.deprecated)
                _MiniChip(
                  label: 'DEPRECATED',
                  color: Colors.orange.shade800,
                ),
              if (hasAuth)
                Tooltip(
                  message: 'Sécurité : ${detail.security}',
                  child: Icon(
                    Icons.lock_outline_rounded,
                    size: 14,
                    color: colors.primary,
                  ),
                ),
              if (reqProps > 0)
                _MiniChip(
                  label: '$reqProps prop.',
                  color: colors.secondary,
                ),
              for (final code in resCodes.take(3))
                _MiniChip(
                  label: code,
                  color: httpStatusCodeColor(code),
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

      case _TreeRowKind.section:
        final endpoint = item.endpoint!;
        final detail = widget.document.detailsFor(endpoint.id);
        final label = item.sectionLabel ?? '';
        final isResponse = label.startsWith('response:');
        final sectionName = label.contains(':')
            ? label.substring(label.indexOf(':') + 1)
            : label;
        final meta = isResponse
            ? detail.responsePropertyMeta[sectionName]
            : detail.requestPropertyMeta[sectionName];
        final desc = meta?.description ?? '';
        return Align(
          alignment: Alignment.centerLeft,
          child: Text(
            desc.isNotEmpty
                ? desc
                : (isResponse ? 'Schéma de réponse $sectionName' : 'Paramètres $sectionName'),
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        );

      case _TreeRowKind.property:
        final endpoint = item.endpoint!;
        final prop = item.detailNode!;
        final detail = widget.document.detailsFor(endpoint.id);
        final isResponse = (item.sectionLabel ?? '').startsWith('response:');
        final meta = isResponse
            ? detail.responsePropertyMeta[prop.path]
            : detail.requestPropertyMeta[prop.path];
        final parts = <String>[
          if (prop.properties.containsKey('default'))
            '= ${prop.properties['default']}',
          if (prop.properties['enum'] is List &&
              (prop.properties['enum'] as List).isNotEmpty)
            'enum(${(prop.properties['enum'] as List).join(', ')})',
          if (meta != null && meta.description.isNotEmpty) meta.description,
          if (meta != null && meta.example.isNotEmpty) 'ex: ${meta.example}',
        ];
        return Align(
          alignment: Alignment.centerLeft,
          child: Text(
            parts.join(' · '),
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        );
    }
  }
}

class _MiniChip extends StatelessWidget {
  const _MiniChip({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ),
    );
  }
}

class _EndpointTitleTooltipCard extends StatelessWidget {
  const _EndpointTitleTooltipCard({
    required this.node,
    required this.detail,
    required this.requestPropsCount,
    required this.responseCodes,
  });

  final JsonNode node;
  final EndpointDetails detail;
  final int requestPropsCount;
  final List<String> responseCodes;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final method = DomainInboundEndpoints.methodOf(node);
    final routePath = DomainInboundEndpoints.pathOf(node);
    final methodColor = httpMethodColor(method);

    return Material(
      type: MaterialType.transparency,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 270, maxWidth: 420),
        child: Card(
          elevation: 8,
          shadowColor: colors.shadow.withValues(alpha: 0.35),
          color: colors.surfaceContainerHighest,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: methodColor.withValues(alpha: 0.55),
              width: 1.2,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: DefaultTextStyle(
              style:
                  theme.textTheme.bodySmall?.copyWith(color: colors.onSurface) ??
                  const TextStyle(fontSize: 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  Row(
                    spacing: 8,
                    children: [
                      HttpMethodBadge(method: method),
                      Expanded(
                        child: Text(
                          routePath,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Text(
                        'v${detail.version}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  if (detail.title.isNotEmpty)
                    Text(
                      detail.title,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  if (detail.description.isNotEmpty)
                    Text(
                      detail.description,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      _MiniChip(
                        label: '$requestPropsCount propriété(s) Request',
                        color: colors.secondary,
                      ),
                      for (final code in responseCodes)
                        _MiniChip(
                          label: 'HTTP $code',
                          color: httpStatusCodeColor(code),
                        ),
                      if (detail.security.isNotEmpty)
                        _MiniChip(
                          label: detail.security,
                          color: colors.primary,
                        ),
                    ],
                  ),
                  Text(
                    'Cliquer sur la route soulignée pour ouvrir la définition complète',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EndpointMetaForm extends StatefulWidget {
  const _EndpointMetaForm({
    required this.node,
    required this.details,
    this.backendServices = const <Microservice>[],
  });

  final JsonNode node;
  final EndpointDetails details;
  final List<Microservice> backendServices;

  @override
  State<_EndpointMetaForm> createState() => _EndpointMetaFormState();
}

class _EndpointMetaFormState extends State<_EndpointMetaForm> {
  final _form = GlobalKey<FormState>();
  late final bool _isAsync = DomainInboundEndpoints.isAsyncEndpoint(
    widget.node,
  );
  late final bool _isGraphQl = DomainInboundEndpoints.isGraphQlEndpoint(
    widget.node,
  );
  late String _method = DomainInboundEndpoints.methodOf(widget.node);
  late String? _serviceId =
      widget.backendServices.any((s) => s.id == widget.details.serviceId)
      ? widget.details.serviceId
      : null;
  late String _title = widget.details.title;
  late String _operationId = widget.details.operationId;
  late String _version = widget.details.version;
  late String _security = widget.details.security;
  late String _asyncProtocol = widget.details.asyncProtocol.isEmpty
      ? 'kafka'
      : widget.details.asyncProtocol;
  late String _messageName = widget.details.messageName;
  late String _contentType = widget.details.contentType.isEmpty
      ? 'application/json'
      : widget.details.contentType;
  late String _correlationId = widget.details.correlationId;
  late String _graphqlEndpoint = widget.details.effectiveGraphQlEndpoint;
  late bool _deprecated = widget.details.deprecated;
  late final _states = Map<ContractStage, ContractStatus>.of(
    widget.details.states,
  );

  @override
  Widget build(BuildContext context) {
    final methodChoices = _isAsync
        ? DomainInboundEndpoints.asyncMethods
        : (_isGraphQl
              ? DomainInboundEndpoints.graphqlMethods
              : DomainInboundEndpoints.httpMethods);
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
                  initialValue: methodChoices.contains(_method)
                      ? _method
                      : methodChoices.first,
                  decoration: InputDecoration(
                    labelText: _isAsync
                        ? 'Opération AsyncAPI'
                        : (_isGraphQl ? 'Opération GraphQL' : 'Méthode HTTP'),
                  ),
                  items: [
                    for (final method in methodChoices)
                      DropdownMenuItem(
                        value: method,
                        child: HttpMethodBadge(method: method),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) _method = value;
                  },
                ),
                if (_isGraphQl)
                  TextFormField(
                    initialValue: _graphqlEndpoint,
                    decoration: const InputDecoration(
                      labelText: 'Chemin endpoint GraphQL (ex. /graphql)',
                    ),
                    onChanged: (value) => _graphqlEndpoint = value.trim(),
                  ),
                if (_isAsync) ...[
                  DropdownButtonFormField<String>(
                    initialValue:
                        DomainInboundEndpoints.asyncProtocols.contains(
                          _asyncProtocol,
                        )
                        ? _asyncProtocol
                        : 'kafka',
                    decoration: const InputDecoration(
                      labelText: 'Protocole broker (AsyncAPI)',
                    ),
                    items: [
                      for (final proto in DomainInboundEndpoints.asyncProtocols)
                        DropdownMenuItem(
                          value: proto,
                          child: Text(proto.toUpperCase()),
                        ),
                    ],
                    onChanged: (value) {
                      if (value != null) _asyncProtocol = value;
                    },
                  ),
                  TextFormField(
                    initialValue: _messageName,
                    decoration: const InputDecoration(
                      labelText: 'Nom du message AsyncAPI',
                      hintText: 'ex. OrderCreatedEvent',
                    ),
                    onChanged: (value) => _messageName = value.trim(),
                  ),
                  DropdownButtonFormField<String>(
                    initialValue:
                        DomainInboundEndpoints.asyncContentTypes.contains(
                          _contentType,
                        )
                        ? _contentType
                        : 'application/json',
                    decoration: const InputDecoration(labelText: 'Content-Type'),
                    items: [
                      for (final ct in DomainInboundEndpoints.asyncContentTypes)
                        DropdownMenuItem(value: ct, child: Text(ct)),
                    ],
                    onChanged: (value) {
                      if (value != null) _contentType = value;
                    },
                  ),
                  TextFormField(
                    initialValue: _correlationId,
                    decoration: const InputDecoration(
                      labelText: 'Correlation ID (AsyncAPI)',
                      hintText: r'ex. $message.header#/correlationId',
                    ),
                    onChanged: (value) => _correlationId = value.trim(),
                  ),
                ],
                TextFormField(
                  initialValue: _title,
                  decoration: const InputDecoration(labelText: 'Résumé / Titre'),
                  onChanged: (value) => _title = value,
                ),
                if (widget.backendServices.isNotEmpty)
                  DropdownButtonFormField<String?>(
                    key: const ValueKey('inbound-meta-service-dropdown'),
                    initialValue: _serviceId,
                    decoration: const InputDecoration(
                      labelText: 'Service associé',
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
                    onChanged: (value) => setState(() => _serviceId = value),
                  ),
                TextFormField(
                  initialValue: _operationId,
                  decoration: InputDecoration(
                    labelText: _isAsync
                        ? 'Operation ID (AsyncAPI)'
                        : 'Operation ID (OpenAPI)',
                    hintText: _isAsync ? 'ex. onOrderCreated' : 'ex. getRootPrice',
                  ),
                  onChanged: (value) => _operationId = value.trim(),
                ),
                DropdownButtonFormField<String>(
                  initialValue:
                      DomainInboundEndpoints.securitySchemes.contains(_security)
                      ? _security
                      : '',
                  decoration: const InputDecoration(labelText: 'Sécurité'),
                  items: const [
                    DropdownMenuItem(value: '', child: Text('Non spécifiée')),
                    DropdownMenuItem(value: 'public', child: Text('Public')),
                    DropdownMenuItem(
                      value: 'bearerAuth',
                      child: Text('Bearer JWT (bearerAuth)'),
                    ),
                    DropdownMenuItem(
                      value: 'apiKey',
                      child: Text('API Key (apiKey)'),
                    ),
                    DropdownMenuItem(value: 'oauth2', child: Text('OAuth2')),
                    DropdownMenuItem(
                      value: 'basicAuth',
                      child: Text('Basic Auth'),
                    ),
                  ],
                  onChanged: (value) => _security = value ?? '',
                ),
                TextFormField(
                  initialValue: _version,
                  decoration: const InputDecoration(labelText: 'Version'),
                  validator: (s) =>
                      ContractDetails.versionPattern.hasMatch(s?.trim() ?? '')
                      ? null
                      : 'Version attendue : x.y.z',
                  onChanged: (value) => _version = value.trim(),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Endpoint déprécié'),
                  value: _deprecated,
                  onChanged: (value) => setState(() => _deprecated = value),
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
                    onChanged: (value) {
                      if (value != null) _states[stage] = value;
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
                operationId: _operationId.trim(),
                version: _version,
                security: _security,
                asyncProtocol: _isAsync ? _asyncProtocol : '',
                messageName: _isAsync ? _messageName : '',
                contentType: _isAsync
                    ? _contentType
                    : (_isGraphQl ? 'application/json' : ''),
                correlationId: _isAsync ? _correlationId : '',
                graphqlEndpoint: _isGraphQl ? _graphqlEndpoint : '',
                deprecated: _deprecated,
                states: _states,
                serviceId: _serviceId,
                clearServiceId:
                    widget.backendServices.isNotEmpty && _serviceId == null,
              ),
            ));
          },
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}
