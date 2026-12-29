/// Arbre hiérarchique (`SuperTreeView`) à 2 zones éditables (`Header` et `Data`)
/// lié à un repository JSON.
///
/// ## Fonctionnement
///
/// * **Deux zones par ligne** :
///   - `Header` (`SuperTreeViewConfig.headerZone`) : colonne d'en-tête à gauche,
///     indentée selon la profondeur du nœud et redimensionnable à la souris ;
///   - `Data` (`SuperTreeViewConfig.dataZone`) : colonne de données à droite,
///     occupant l'espace restant.
/// * **Liaison Repository (`JsonTextBinding`)** :
///   Lit un tableau (ou un objet) JSON de nœuds récursifs où chaque nœud peut
///   contenir une liste d'enfants sous la clé [SuperTreeViewConfig.childrenKey]
///   (par défaut `'children'`).
/// * **Résolution automatique par nœud (`JsonListScope`)** :
///   Chaque ligne enveloppe ses zones `Header` et `Data` dans un [JsonListScope]
///   portant le chemin concret du nœud (`nodes[0]`, `nodes[0].children[1]`, etc.).
///   Un `SuperValue` placé dans `Header` ou `Data` avec le repository hérité et
///   un chemin relatif (`key`, `data`) ou modèle (`nodes[?].key`) lit et modifie
///   directement l'attribut du nœud courant.
library;

import 'dart:async' show unawaited;
import 'package:super_container_layout/services/platform/platform_io.dart';

import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:material_ui/material_ui.dart';

import 'super_component.dart';

import '../../models/behaviours/behavior_event.dart';
import '../../models/json_text_binding.dart';
import '../../models/native_component_config.dart';
import '../../models/registry.dart';
import '../../models/super_tree_view_config.dart';
import '../../services/behaviors/behavior_dispatcher.dart';
import '../../services/diagnostics/debug_entry.dart';
import '../../services/inspection/vibe_debug_capture.dart';
import '../../services/repositories/json_list_scope.dart';
import '../../services/repositories/json_repository_binding.dart';
import '../../services/repositories/json_repository_scope.dart';
import '../../services/repositories/json_repository_store.dart';
import '../../super_app.dart';
import '../../theme/container_style.dart';
import 'component_common.dart';
import 'json_collection_common.dart';
import '../editing/components/native_component_editor.dart';
import '../editing/components/super_tree_view_editor.dart';
import '../surfaces/super_container.dart';
import 'super_layout/iterable_content.dart';
import 'super_layout/slot_implementation.dart';
import 'internal_widget/treeview/tree_view.dart';

/// Données associées à un nœud affiché dans un [SuperTreeView].
@immutable
class SuperTreeNodeItem {
  const SuperTreeNodeItem({
    required this.nodePath,
    required this.rootIndex,
    this.attributes = const {},
    this.isTemplate = false,
    this.isFirstRow = false,
    this.revision = 0,
  });

  /// Chemin JSON concret du nœud dans le repository (ex: `nodes[0].children[1]`).
  final String nodePath;

  /// Indice du nœud racine auquel appartient ce nœud.
  final int rootIndex;

  /// Attributs JSON bruts du nœud.
  final Map<String, Object?> attributes;

  /// Vrai lorsqu'il s'agit d'une ligne de gabarit (arbre vide ou non lié en édition).
  final bool isTemplate;

  /// Vrai pour la toute première ligne de l'arbre, qui porte les régions
  /// interactives du designer (`NativeComponentEditorState.region`).
  final bool isFirstRow;

  /// Compteur de révision permettant d'invalider le cache de ligne de [TreeView].
  final int revision;

  SuperTreeNodeItem withRevision(int nextRevision) => SuperTreeNodeItem(
    nodePath: nodePath,
    rootIndex: rootIndex,
    attributes: attributes,
    isTemplate: isTemplate,
    isFirstRow: isFirstRow,
    revision: nextRevision,
  );
}

/// Contrôleur impératif d'expansion pour [SuperTreeView] (tout ouvrir, tout
/// fermer et mode accordéon « un seul à la fois »).
class SuperTreeViewController {
  /// Crée un contrôleur d'expansion pour [SuperTreeView].
  ///
  /// Lorsque [singleExpand] vaut `true`, le mode accordéon (« un seul nœud
  /// ouvert à la fois » par niveau) est actif dès le premier affichage.
  SuperTreeViewController({this._singleExpand = false});

  _SuperTreeViewState? _state;
  bool _singleExpand;

  /// Indique si le mode « un seul nœud ouvert à la fois » (accordéon) est actif.
  bool get singleExpand => _singleExpand;

  /// Active ou désactive le mode « un seul à la fois » (accordéon).
  ///
  /// Lors de l'activation, referme immédiatement les frères surnuméraires déjà
  /// ouverts à chaque niveau de l'arbre.
  void setSingleExpand(bool enabled) {
    _singleExpand = enabled;
    if (enabled) {
      _state?._enforceSingleExpand();
    }
  }

  /// Déplie tous les nœuds de l'arbre.
  void expandAll() => _state?._setAllExpanded(true);

  /// Replie tous les nœuds de l'arbre.
  void collapseAll() => _state?._setAllExpanded(false);

  /// Force le rafraîchissement des lignes de l'arbre lorsque des décorateurs
  /// visuels externes changent sans modifier les nœuds JSON du repository.
  void refresh() => _state?._invalidateAllRows();

  void _attach(_SuperTreeViewState state) {
    _state = state;
    if (_singleExpand) {
      state._enforceSingleExpand(notify: false);
    }
  }

  void _detach(_SuperTreeViewState state) {
    if (_state == state) _state = null;
  }
}

/// Composant `SuperTreeView` avec 2 zones (`Header` et `Data`) lié à un repository.
class SuperTreeView extends SuperStatefulComponent<SuperTreeViewConfig?> {
  const SuperTreeView({
    this.id = 'root-tree-view',
    this.itemId,
    this.label = 'TreeView',
    this.header,
    this.headers = const [],
    this.data,
    this.datas = const [],
    this.slots = const [],
    this.config,
    this.templateStyle = const ContainerStyle(),
    this.onNodeSelected,
    this.onConfigChanged,
    this.treeController,
    this.scrollPhysics,
    this.showScrollbar = true,
    this.sliver = false,
    this.renderToken,
    super.behaviours,
    super.key,
  });

  @override
  final String id;

  /// ID technique distinct pour l'[IterableContent] des lignes.
  /// Si non spécifié, utilise [SuperTreeViewConfig.itemId] ou [id].
  final String? itemId;

  final String label;

  /// Raccourci pour un widget dans la zone `Header`.
  final Widget? header;
  final List<Widget> headers;

  /// Raccourci pour un widget dans la zone `Data`.
  final Widget? data;
  final List<Widget> datas;

  /// Catalogue additionnel de slots disponibles dans les zones `Header` et `Data`.
  final List<SlotImplementation> slots;

  /// Configuration initiale avant celle enregistrée dans l'apparence.
  @override
  final SuperTreeViewConfig? config;

  /// Style initial partagé par les lignes (`IterableContent`), avant celui
  /// enregistré dans l'apparence.
  final ContainerStyle templateStyle;

  /// Appelé avec le `nodePath` lorsqu'un nœud est sélectionné.
  final ValueChanged<String>? onNodeSelected;

  /// Appelé lorsque la configuration est modifiée.
  final ValueChanged<SuperTreeViewConfig>? onConfigChanged;

  /// Contrôleur optionnel pilotant l'ouverture/fermeture des nœuds.
  final SuperTreeViewController? treeController;

  /// Physique de défilement optionnelle transmise à [TreeView]
  /// (ex: [NeverScrollableScrollPhysics] lorsque l'arbre est intégré dans une [ListView]).
  final ScrollPhysics? scrollPhysics;

  /// Affiche la barre de défilement verticale de l'arbre.
  final bool showScrollbar;

  /// Si vrai, rend l'arbre directement en tant que sliver virtualisé pour
  /// intégration dans un [CustomScrollView] / [SliverMainAxisGroup] sans
  /// `shrinkWrap` (mode exécution hors éditeur visuel).
  final bool sliver;

  /// Jeton optionnel dont le changement force le recalcul des lignes en cache
  /// lors d'une mise à jour de décorateurs externes (ex. pastilles de diff).
  final Object? renderToken;

  SuperTreeViewConfig get _initialConfig {
    if (config != null) {
      return itemId != null && config!.itemId == null
          ? config!.copyWith(itemId: itemId)
          : config!;
    }
    final headerIds = <String>[
      if (header != null) 'header',
      for (var i = 0; i < headers.length; i++) 'header:$i',
    ];
    final dataIds = <String>[
      if (data != null) 'data',
      for (var i = 0; i < datas.length; i++) 'data:$i',
    ];
    return SuperTreeViewConfig(
      itemId: itemId,
      placements: {
        if (headerIds.isNotEmpty) SuperTreeViewConfig.headerZone: headerIds,
        if (dataIds.isNotEmpty) SuperTreeViewConfig.dataZone: dataIds,
      },
    );
  }

  @override
  State<SuperTreeView> createState() => _SuperTreeViewState();
}

class _SuperTreeViewState extends State<SuperTreeView> {
  late final ValueNotifier<SuperTreeViewConfig> _localConfig = ValueNotifier(
    widget._initialConfig,
  );
  late final ValueNotifier<ContainerStyle> _localStyle = ValueNotifier(
    widget.templateStyle,
  );

  JsonRepositoryStore? _store;
  ResolvedJsonArraySource? _source;
  String? _configPath;
  JsonArrayBinding? _selection;
  List<JsonArrayBinding> _listened = const [];
  List<Object?>? _rawNodes;
  bool _singleRootObject = false;
  String? _error;
  bool _loading = false;
  int _generation = 0;
  int _renderRevision = 0;

  String? _selectedNodePath;
  String? _appliedBgPath;
  Color? _appliedBgColor;
  final Map<String, bool> _expandedByPath = {};
  bool? _defaultExpandedOverride;
  final Map<String, TreeNodeData<SuperTreeNodeItem>> _nodeByPath = {};
  List<TreeNodeData<SuperTreeNodeItem>> _cachedTreeNodes = const [];
  Object? _cachedTreeSign;

  @override
  void initState() {
    super.initState();
    widget.treeController?._attach(this);
  }

  static String _parentPathOf(String nodePath) {
    final lastDot = nodePath.lastIndexOf('.');
    return lastDot < 0 ? '' : nodePath.substring(0, lastDot);
  }

  void _setAllExpanded(bool expanded) {
    _defaultExpandedOverride = expanded;
    _expandedByPath.clear();
    for (final entry in _nodeByPath.entries) {
      final node = entry.value;
      node.toggleGeneration++;
      node.isToogleRequested = false;
      node.isInvisibleRequested = false;
      node.timeChange = 0;
      node.isExpanded = expanded;
      _expandedByPath[entry.key] = expanded;
    }
    if (mounted) {
      setState(() {});
    }
  }

  void _collapseSiblingsOf(String keepPath) {
    final parent = _parentPathOf(keepPath);
    final siblings = _nodeByPath[parent]?.children ?? _cachedTreeNodes;
    var changed = false;
    for (final node in siblings) {
      final path = node.data.nodePath;
      if (path == keepPath) continue;
      if (node.isExpanded || node.isToogleRequested) {
        node.toggleGeneration++;
        node.isToogleRequested = false;
        node.isInvisibleRequested = false;
        node.timeChange = 0;
        node.isExpanded = false;
        _expandedByPath[path] = false;
        changed = true;
      }
    }
    if (changed && mounted) {
      setState(() {});
    }
  }

  void _enforceSingleExpand({bool notify = true}) {
    var changed = false;

    void enforceLevel(List<TreeNodeData<SuperTreeNodeItem>> siblings) {
      var seenExpanded = false;
      for (final node in siblings) {
        final children = node.children;
        if (children == null || children.isEmpty) continue;
        if (node.isExpanded && !node.isToogleRequested) {
          if (seenExpanded) {
            node.toggleGeneration++;
            node.isToogleRequested = false;
            node.isInvisibleRequested = false;
            node.timeChange = 0;
            node.isExpanded = false;
            _expandedByPath[node.data.nodePath] = false;
            changed = true;
          } else {
            seenExpanded = true;
          }
        }
        enforceLevel(children);
      }
    }

    enforceLevel(_cachedTreeNodes);
    if (changed && notify && mounted) {
      setState(() {});
    }
  }

  void _invalidateAllRows() {
    if (!mounted) return;
    setState(() => _renderRevision++);
  }

  static const List<NativeRegion> _regions = [
    NativeRegion(
      SuperTreeViewConfig.headerZone,
      'Header',
      required: true,
      axis: Axis.horizontal,
      expand: true,
      stretch: true,
      editableFlow: true,
      emptySize: Size(double.infinity, 28),
    ),
    NativeRegion(
      SuperTreeViewConfig.dataZone,
      'Data',
      required: true,
      axis: Axis.horizontal,
      expand: true,
      stretch: true,
      editableFlow: true,
      emptySize: Size(double.infinity, 28),
    ),
  ];

  @override
  void didUpdateWidget(SuperTreeView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.treeController != widget.treeController) {
      oldWidget.treeController?._detach(this);
      widget.treeController?._attach(this);
    }
    final oldCfg = oldWidget.config;
    final newCfg = widget.config;
    if (oldWidget.id != widget.id || oldCfg != newCfg) {
      _localConfig.value = widget._initialConfig;
      final onlyHeaderSizeChanged =
          oldWidget.id == widget.id &&
          oldCfg != null &&
          newCfg != null &&
          oldCfg.copyWith(headerSize: newCfg.headerSize) == newCfg;
      if (!onlyHeaderSizeChanged) {
        _renderRevision++;
      }
    }
    if (oldWidget.id != widget.id ||
        oldWidget.templateStyle != widget.templateStyle) {
      _localStyle.value = widget.templateStyle;
      _renderRevision++;
    }
    if (oldWidget.renderToken != widget.renderToken) {
      _renderRevision++;
    }
  }

  @override
  void dispose() {
    widget.treeController?._detach(this);
    VibeDebugCapture.clearComponentDiagnostics(widget.id);
    _generation++;
    _store?.removeListener(_reload);
    _listen(const []);
    _localConfig.dispose();
    _localStyle.dispose();
    super.dispose();
  }

  List<SlotImplementation> get _slots => [
    if (widget.header case final child?)
      BuilderSlot(id: 'header', label: 'Header', builder: (_) => child),
    for (final (index, child) in widget.headers.indexed)
      BuilderSlot(
        id: 'header:$index',
        label: 'Header ${index + 1}',
        builder: (_) => child,
      ),
    if (widget.data case final child?)
      BuilderSlot(id: 'data', label: 'Data', builder: (_) => child),
    for (final (index, child) in widget.datas.indexed)
      BuilderSlot(
        id: 'data:$index',
        label: 'Data ${index + 1}',
        builder: (_) => child,
      ),
    ...widget.slots,
  ];

  String? get _templatePath {
    final path = _configPath;
    return path == null ? null : JsonAttributePath(path).toString();
  }

  void _listen(List<JsonArrayBinding> arrays) {
    _listened = updateWatchedArrayBindings(
      _listened,
      arrays,
      _selectionChanged,
    );
  }

  void _invalidateSelectedNodes(String? previousPath, String? nextPath) {
    void bump(String? path) {
      if (path == null) return;
      final node = _nodeByPath[path];
      if (node != null) {
        node.data = node.data.withRevision(node.data.revision + 1);
      }
    }

    if (previousPath != nextPath) {
      bump(previousPath);
      bump(nextPath);
    }
  }

  void _selectionChanged() {
    if (!mounted) return;
    final source = _source;
    if (source != null && _selection != null) {
      final path = _selection!.nodePathFor(source.parents);
      if (path != _selectedNodePath) {
        final previous = _selectedNodePath;
        setState(() {
          _selectedNodePath = path;
          _invalidateSelectedNodes(previous, path);
        });
      }
    }
  }

  void _observe(
    SuperTreeViewConfig config,
    JsonListScope? scope,
    JsonRepositoryStore? store,
  ) {
    _configPath = config.binding?.path;
    if (scope?.placeholder ?? false) return;
    final source = resolveJsonArraySource(config.binding, scope, store);
    if (_source == source && identical(_store, store)) return;
    if (_source != source) {
      _rawNodes = null;
      _error = null;
    }
    _source = source;
    if (!identical(_store, store)) {
      _store?.removeListener(_reload);
      _store = store?..addListener(_reload);
    }
    final binding = source.binding;
    final template = _templatePath;
    _selection = binding == null || store == null || template == null
        ? null
        : store.bindingOf(binding.repositoryId!).array(template);
    _listen([?_selection, ...source.arrays]);
    var seededFromCache = false;
    if (binding != null && store != null && !store.hasActiveMutations) {
      final cached = store.peekTreeNodes(binding.repositoryId!, binding.path);
      if (cached != null) {
        _rawNodes = cached.nodes;
        _singleRootObject = cached.singleRootObject;
        _error = null;
        _loading = false;
        _renderRevision++;
        seededFromCache = true;
      }
    }
    if (binding == null || store == null) {
      _rawNodes = null;
      _singleRootObject = false;
      _loading = false;
      _error =
          source.error ??
          (store == null && source.unselected
              ? 'Service de repositories indisponible.'
              : null);
      _renderRevision++;
    } else if (!seededFromCache) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _reload();
      });
    }
  }

  Future<void> _reload() async {
    final generation = ++_generation;
    final binding = _source?.binding;
    final store = _store;
    if (binding == null || store == null) {
      final nextError =
          _source?.error ??
          (store == null && _source?.unselected == true
              ? 'Service de repositories indisponible.'
              : null);
      if (_rawNodes != null ||
          _singleRootObject ||
          _loading ||
          _error != nextError) {
        setState(() {
          _rawNodes = null;
          _singleRootObject = false;
          _loading = false;
          _error = nextError;
          _renderRevision++;
        });
      }
      return;
    }
    if (_rawNodes == null && !_loading) {
      setState(() => _loading = true);
    }
    try {
      final loaded = await store.readTreeNodes(
        binding.repositoryId!,
        binding.path,
      );
      if (!mounted || generation != _generation) return;
      if (!JsonRepositoryStore.jsonEquals(_rawNodes, loaded.nodes) ||
          _singleRootObject != loaded.singleRootObject ||
          _error != null ||
          _loading) {
        setState(() {
          _rawNodes = loaded.nodes;
          _singleRootObject = loaded.singleRootObject;
          _error = null;
          _loading = false;
          _renderRevision++;
        });
      }
    } on FormatException catch (error) {
      if (mounted &&
          generation == _generation &&
          (_error != error.message || _loading)) {
        setState(() {
          _error = error.message;
          _loading = false;
          _renderRevision++;
        });
      }
    } on FileSystemException {
      const readError = 'Impossible de lire le repository lié.';
      if (mounted &&
          generation == _generation &&
          (_error != readError || _loading)) {
        setState(() {
          _error = readError;
          _loading = false;
          _renderRevision++;
        });
      }
    }
  }

  String? get _currentSelectedNodePath {
    if (_selectedNodePath != null) return _selectedNodePath;
    final source = _source;
    if (source == null || _selection == null) return null;
    return _selection!.nodePathFor(source.parents);
  }

  bool _isNodeSelected(SuperTreeNodeItem item) {
    if (item.isTemplate) return false;
    final current = _currentSelectedNodePath;
    return current != null && current == item.nodePath;
  }

  void _selectNode(
    SuperTreeNodeItem item, {
    BuildContext? treeContext,
    BuildContext? rowContext,
    String? rowId,
    bool editing = false,
  }) {
    if (item.isTemplate) return;
    final previousPath = _currentSelectedNodePath;
    if (_selectedNodePath != item.nodePath) {
      final previous = _selectedNodePath;
      setState(() {
        _selectedNodePath = item.nodePath;
        _invalidateSelectedNodes(previous, item.nodePath);
      });
    }
    final source = _source;
    if (source != null) {
      _selection?.select(
        source.parents,
        item.rootIndex,
        nodePath: item.nodePath,
      );
    }
    widget.onNodeSelected?.call(item.nodePath);
    if (!editing && treeContext != null) {
      final data = <String, Object?>{
        'nodePath': item.nodePath,
        'rootIndex': item.rootIndex,
        'previousNodePath': ?previousPath,
      };
      unawaited(
        BehaviorDispatcher.dispatch(
          treeContext,
          componentId: widget.id,
          componentType: 'treeView',
          event: BehaviorEvent.onSelected,
          behaviors: widget.behaviours,
          data: data,
        ),
      );
      if (rowId != null && rowId != widget.id && rowContext != null) {
        unawaited(
          BehaviorDispatcher.dispatch(
            rowContext,
            componentId: rowId,
            componentType: 'iterableContent',
            event: BehaviorEvent.onSelected,
            data: data,
          ),
        );
      }
    }
  }

  TreeNodeData<SuperTreeNodeItem> _obtainNode({
    required String nodePath,
    required int rootIndex,
    required Map<String, Object?> attributes,
    required bool isTemplate,
    required bool isFirstRow,
    required bool isExpanded,
    required List<TreeNodeData<SuperTreeNodeItem>> children,
  }) {
    final existing = _nodeByPath[nodePath];
    if (existing != null) {
      existing.isExpanded = isExpanded;
      existing.children = children;
      existing.data = SuperTreeNodeItem(
        nodePath: nodePath,
        rootIndex: rootIndex,
        attributes: attributes,
        isTemplate: isTemplate,
        isFirstRow: isFirstRow,
        revision: existing.data.revision + 1,
      );
      return existing;
    }
    final created = TreeNodeData<SuperTreeNodeItem>(
      isExpanded: isExpanded,
      data: SuperTreeNodeItem(
        nodePath: nodePath,
        rootIndex: rootIndex,
        attributes: attributes,
        isTemplate: isTemplate,
        isFirstRow: isFirstRow,
        revision: 1,
      ),
      children: children,
    );
    _nodeByPath[nodePath] = created;
    return created;
  }

  List<TreeNodeData<SuperTreeNodeItem>> _ensureTreeNodes(
    SuperTreeViewConfig config, {
    required bool templateMode,
    required bool editing,
  }) {
    final sign = (
      _renderRevision,
      templateMode,
      editing,
      config.childrenKey,
      config.initiallyExpanded,
      _source?.binding,
      _singleRootObject,
    );
    if (_cachedTreeSign == sign) {
      return _cachedTreeNodes;
    }
    _cachedTreeSign = sign;
    _appliedBgPath = null;
    _appliedBgColor = null;

    final activePaths = <String>{};

    if (templateMode) {
      final childPath = 'template[0].${config.childrenKey}[0]';
      activePaths
        ..add('template[0]')
        ..add(childPath);
      final childNode = _obtainNode(
        nodePath: childPath,
        rootIndex: 0,
        attributes: const {},
        isTemplate: true,
        isFirstRow: false,
        isExpanded: true,
        children: const [],
      );
      final rootNode = _obtainNode(
        nodePath: 'template[0]',
        rootIndex: 0,
        attributes: const {},
        isTemplate: true,
        isFirstRow: true,
        isExpanded: true,
        children: [childNode],
      );
      _nodeByPath.removeWhere((path, _) => !activePaths.contains(path));
      _cachedTreeNodes = [rootNode];
      return _cachedTreeNodes;
    }

    final rawList = _rawNodes;
    final basePath = _source?.binding?.path;
    if (rawList == null || rawList.isEmpty || basePath == null) {
      _nodeByPath.clear();
      _cachedTreeNodes = const [];
      return _cachedTreeNodes;
    }

    var firstRowAssigned = false;

    TreeNodeData<SuperTreeNodeItem> buildNode(
      Object? rawNode,
      String currentPath,
      int rootIndex,
    ) {
      activePaths.add(currentPath);
      final isFirst = !firstRowAssigned;
      firstRowAssigned = true;

      final map = rawNode is Map<String, Object?>
          ? rawNode
          : rawNode is Map
          ? <String, Object?>{
              for (final entry in rawNode.entries)
                entry.key.toString(): entry.value,
            }
          : const <String, Object?>{};

      final rawChildren = map[config.childrenKey];
      final List<TreeNodeData<SuperTreeNodeItem>> childNodes;
      if (rawChildren is List && rawChildren.isNotEmpty) {
        childNodes = List<TreeNodeData<SuperTreeNodeItem>>.generate(
          rawChildren.length,
          (i) => buildNode(
            rawChildren[i],
            '$currentPath.${config.childrenKey}[$i]',
            rootIndex,
          ),
          growable: false,
        );
      } else {
        childNodes = const [];
      }

      final expanded =
          _expandedByPath[currentPath] ??
          _defaultExpandedOverride ??
          config.initiallyExpanded;

      return _obtainNode(
        nodePath: currentPath,
        rootIndex: rootIndex,
        attributes: map,
        isTemplate: false,
        isFirstRow: isFirst,
        isExpanded: expanded,
        children: childNodes,
      );
    }

    final result = <TreeNodeData<SuperTreeNodeItem>>[];
    for (var i = 0; i < rawList.length; i++) {
      final path = _singleRootObject ? basePath : '$basePath[$i]';
      result.add(buildNode(rawList[i], path, i));
    }
    _nodeByPath.removeWhere((path, _) => !activePaths.contains(path));
    _cachedTreeNodes = result;
    if (widget.treeController?.singleExpand ?? false) {
      _enforceSingleExpand(notify: false);
    }
    return _cachedTreeNodes;
  }

  NativeComponentConfig _toNativeConfig(SuperTreeViewConfig config) =>
      buildNativeComponentConfigFromRegions(
        activeRegionIds: {
          SuperTreeViewConfig.headerZone,
          SuperTreeViewConfig.dataZone,
        },
        placements: config.placements,
        slotTypes: config.slotTypes,
        zoneAxes: config.zoneAxes,
        zoneFlows: config.zoneFlows,
        slotPreferredSizes: config.slotPreferredSizes,
        slotSizeConstraints: config.slotSizeConstraints,
        slotLabels: config.slotLabels,
      );

  SuperTreeViewConfig _fromNativeConfig(
    SuperTreeViewConfig current,
    NativeComponentConfig native,
  ) {
    return current.copyWith(
      placements: native.placements,
      slotTypes: native.slotTypes,
      zoneAxes: native.regionAxes,
      zoneFlows: native.regionFlows,
      slotPreferredSizes: native.slotPreferredSizes,
      slotSizeConstraints: native.slotSizeConstraints,
      slotLabels: native.slotLabels,
    );
  }

  Future<void> _handleSlotRemoved(
    ValueNotifier<SuperTreeViewConfig> controller,
    Registry? registry,
    String region,
    SlotImplementation slot,
  ) => purgeRemovedComponentSlots<SuperTreeViewConfig>(
    context: context,
    controller: controller,
    registry: registry,
    ownerKind: EditorConfigKind.treeView,
    removedIds: controller.value.slotsRemovedWith(slot.id),
    slotTypeOf: controller.value.slotTypeOf,
    nextConfig: controller.value.withoutSlot(slot.id),
  );

  Future<void> _openSettings(ValueNotifier<SuperTreeViewConfig> controller) =>
      runComponentEditorTransaction<SuperTreeViewConfig>(
        context: context,
        configuration: controller,
        onConfigChanged: (result) {
          _renderRevision++;
          widget.onConfigChanged?.call(result);
        },
        showEditor: (initial) =>
            showSuperTreeViewEditor(context: context, config: initial),
      );

  Widget _buildZoneContent(
    BuildContext context,
    NativeComponentEditorState editor,
    SuperTreeViewConfig config,
    SuperTreeNodeItem item,
    String zoneId,
  ) => buildRepeatedRegionZoneContent(
    context: context,
    editor: editor,
    zoneId: zoneId,
    isInteractiveRegion:
        item.isTemplate || (editor.canEdit && item.isFirstRow),
    slotPreferredSizes: config.slotPreferredSizes,
    slotSizeConstraints: config.slotSizeConstraints,
  );

  Widget _buildRowWrapper(
    BuildContext context,
    ValueNotifier<ContainerStyle> style,
    String rowId,
    JsonListScope? parentScope,
    TreeNodeData<SuperTreeNodeItem> node,
    Widget rowContent, {
    required bool animateSelectionAndHover,
    required bool editing,
  }) {
    final item = node.data;
    final selected = _isNodeSelected(item);
    final placeholder = item.isTemplate || (parentScope?.placeholder ?? false);
    final iterableRow = ValueListenableBuilder<ContainerStyle>(
      valueListenable: style,
      builder: (context, rowStyle, _) => IterableContent(
        id: rowId,
        label: 'Iterable Content',
        style: rowStyle,
        resolveSelectionAndHover: !animateSelectionAndHover,
        onStyleChanged: (next) => style.value = next,
        child: rowContent,
      ),
    );
    final interactive = placeholder
        ? iterableRow
        : Builder(
            builder: (rowContext) => Listener(
              behavior: HitTestBehavior.translucent,
              onPointerDown: (event) {
                if (event.buttons == kPrimaryButton) {
                  _selectNode(
                    item,
                    treeContext: context,
                    rowContext: rowContext,
                    rowId: rowId,
                    editing: editing,
                  );
                }
              },
              child: iterableRow,
            ),
          );
    return JsonListScope(
      key: ValueKey('super-tree-row-${widget.id}-${item.nodePath}'),
      selected: selected,
      repositoryId: _source?.binding?.repositoryId ?? parentScope?.repositoryId,
      indices: [...?(_source?.rowBase ?? parentScope?.indices), item.rootIndex],
      nodePath: item.isTemplate ? null : item.nodePath,
      treeTemplatePath: _templatePath,
      arrayTemplate: _templatePath,
      placeholder: placeholder,
      child: interactive,
    );
  }

  Widget _buildSelectionIndicator(
    BuildContext context,
    ContainerStyle currentRowStyle,
  ) {
    final styles = resolveRowIndicatorStyle(
      context,
      currentRowStyle,
      isHover: false,
    );
    return Padding(
      padding: styles.resolved.outerMargin,
      child: SuperContainer(
        key: ValueKey('super-tree-selection-indicator-${widget.id}'),
        style: styles.effective,
        fallbackColor: Colors.transparent,
        borderColor: Colors.transparent,
        child: const SizedBox.expand(),
      ),
    );
  }

  Widget _buildHoverIndicator(
    BuildContext context,
    ContainerStyle currentRowStyle,
  ) {
    final styles = resolveRowIndicatorStyle(
      context,
      currentRowStyle,
      isHover: true,
    );
    return Padding(
      padding: styles.resolved.outerMargin,
      child: SuperContainer(
        key: ValueKey('super-tree-hover-indicator-${widget.id}'),
        style: styles.effective,
        fallbackColor: Colors.transparent,
        borderColor: Colors.transparent,
        child: const SizedBox.expand(),
      ),
    );
  }

  Widget _buildDirectZoneContent(
    BuildContext context,
    SuperTreeViewConfig config,
    String zoneId,
  ) {
    final slotById = <String, SlotImplementation>{
      for (final s in _slots) s.id: s,
    };
    final placedIds = config.placements[zoneId] ?? const <String>[];
    final slots = <SlotImplementation>[
      for (final id in placedIds) ?slotById[id],
    ];
    if (slots.isEmpty) {
      return const SizedBox.shrink();
    }
    if (slots.length == 1) {
      return slots.first.build(context);
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final slot in slots) Expanded(child: slot.build(context)),
      ],
    );
  }

  Widget _buildSliverTree(
    BuildContext context, {
    required SuperTreeViewConfig config,
    required ValueNotifier<ContainerStyle> style,
    required ContainerStyle currentRowStyle,
    required String rowId,
    required JsonListScope? listScope,
  }) {
    final placeholder = listScope?.placeholder ?? false;
    final items = placeholder ? null : _rawNodes;
    final templateMode = (items == null || items.isEmpty) && placeholder;
    final message = placeholder
        ? null
        : config.binding == null
        ? 'TreeView non lié : choisissez un repository dans les réglages.'
        : _error ??
              (_source?.unselected == true
                  ? 'Aucune ligne parente sélectionnée.'
                  : items != null && items.isEmpty && !_loading
                  ? config.emptyText
                  : null);

    final treeNodes = _ensureTreeNodes(
      config,
      templateMode: templateMode,
      editing: false,
    );

    final hasCustomSelectedStyle = currentRowStyle.states?.hasSelected == true;
    final animateIndicators = config.animateSelectionAndHover;
    final shouldApplyStaticBg = !animateIndicators && !hasCustomSelectedStyle;
    final targetBgPath = shouldApplyStaticBg ? _currentSelectedNodePath : null;
    final targetBgColor = shouldApplyStaticBg
        ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.14)
        : null;
    if (_appliedBgPath != targetBgPath || _appliedBgColor != targetBgColor) {
      if (_appliedBgPath != null) {
        _nodeByPath[_appliedBgPath]?.bgColor = null;
      }
      if (targetBgPath != null) {
        final targetNode = _nodeByPath[targetBgPath];
        if (targetNode != null && !targetNode.data.isTemplate) {
          targetNode.bgColor = targetBgColor;
        }
      }
      _appliedBgPath = targetBgPath;
      _appliedBgColor = targetBgColor;
    }

    if (treeNodes.isEmpty) {
      return SliverToBoxAdapter(
        child: message == null
            ? const SizedBox.shrink()
            : Padding(
                padding: const EdgeInsets.all(8),
                child: Text(
                  message,
                  key: ValueKey('super-tree-message-${widget.id}'),
                  style: _error != null || config.binding == null
                      ? TextStyle(color: Theme.of(context).colorScheme.error)
                      : null,
                ),
              ),
      );
    }

    final rowExtraExtent =
        currentRowStyle.contentPadding.vertical +
        currentRowStyle.outerMargin.vertical;

    return TreeView<SuperTreeNodeItem>(
      key: ValueKey('super-tree-${widget.id}'),
      sliver: true,
      rowHeight: config.rowHeight,
      rowExtraExtent: rowExtraExtent,
      indentSize: config.indent,
      showConnectors: config.showConnectors,
      showCheckboxes: config.showCheckboxes,
      animateSelectionAndHover: false,
      scrollPhysics: widget.scrollPhysics,
      showScrollbar: false,
      canHoverNode: (node) => !node.data.isTemplate,
      enableContextMenu: true,
      onToggleNode: (node) {
        if (!node.data.isTemplate) {
          final expanded = !node.isToogleRequested && node.isExpanded;
          _expandedByPath[node.data.nodePath] = expanded;
          if (expanded && (widget.treeController?.singleExpand ?? false)) {
            _collapseSiblingsOf(node.data.nodePath);
          }
          unawaited(
            BehaviorDispatcher.dispatch(
              context,
              componentId: widget.id,
              componentType: 'treeView',
              event: expanded
                  ? BehaviorEvent.onExpanded
                  : BehaviorEvent.onCollapsed,
              behaviors: widget.behaviours,
              data: {
                'nodePath': node.data.nodePath,
                'rootIndex': node.data.rootIndex,
                'expanded': expanded,
              },
            ),
          );
        }
      },
      isRowCached: (node) => node.data.revision,
      getNodes: () => TreeViewData<SuperTreeNodeItem>(
        nodes: treeNodes,
        headerSize: config.headerSize,
      ),
      rowWrapper: (node, rowContent) => _buildRowWrapper(
        context,
        style,
        rowId,
        listScope,
        node,
        rowContent,
        animateSelectionAndHover: false,
        editing: false,
      ),
      getHeader: (node) => _buildDirectZoneContent(
        context,
        config,
        SuperTreeViewConfig.headerZone,
      ),
      getDataRow: (node) => _buildDirectZoneContent(
        context,
        config,
        SuperTreeViewConfig.dataZone,
      ),
      isSelected: (node, _, _) => _isNodeSelected(node.data),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = SuperApp.maybeOf(context);
    final registry = app?.registry;
    final controller =
        registry?.treeViewController(
          widget.id,
          fallback: widget._initialConfig,
        ) ??
        _localConfig;
    final listScope = JsonListScope.maybeOf(context);
    final repositoryStore = JsonRepositoryScope.maybeOf(context);

    return ValueListenableBuilder<SuperTreeViewConfig>(
      valueListenable: controller,
      builder: (context, config, _) {
        final rowId = widget.itemId ?? config.itemId ?? widget.id;
        final style = resolveRowStyleController(
          context,
          app: app,
          componentId: widget.id,
          rowId: rowId,
          fallback: widget.templateStyle,
          localStyle: _localStyle,
        );

        _observe(config, listScope, repositoryStore);
        if (widget.sliver) {
          return ValueListenableBuilder<ContainerStyle>(
            valueListenable: style,
            builder: (context, currentRowStyle, _) => _buildSliverTree(
              context,
              config: config,
              style: style,
              currentRowStyle: currentRowStyle,
              rowId: rowId,
              listScope: listScope,
            ),
          );
        }
        final nativeConfig = _toNativeConfig(config);

        return ValueListenableBuilder<ContainerStyle>(
          valueListenable: style,
          builder: (context, currentRowStyle, _) => NativeComponentEditor(
            behaviours: widget.behaviours,
            eventComponentType: 'treeView',
            readValue: () => _rawNodes ?? const [],
            exportConfig: () => controller.value,
            id: widget.id,
            label: widget.label,
            menuType: 'TreeView',
            menuIcon: Icons.account_tree_outlined,
            keyPrefix: 'super-tree-view',
            settingsTitle: 'Configurer le TreeView',
            editSurface: true,
            config: nativeConfig,
            onChanged: (nextNative) {
              final updated = _fromNativeConfig(controller.value, nextNative);
              controller.value = updated;
              _renderRevision++;
              widget.onConfigChanged?.call(updated);
            },
            onSlotRemoved: (region, slot) =>
                _handleSlotRemoved(controller, registry, region, slot),
            onConfigure: () => _openSettings(controller),
            menuTooltip: (_) =>
                formatSuperTreeViewTooltip(title: widget.label, config: config),
            registry: registry,
            slots: _slots,
            regions: _regions,
            builder: (context, editor) {
              final placeholder = listScope?.placeholder ?? false;
              final items = placeholder ? null : _rawNodes;
              final editing = editor.editing;
              final templateMode =
                  (items == null || items.isEmpty) && (editing || placeholder);

              final message = placeholder
                  ? null
                  : config.binding == null
                  ? 'TreeView non lié : choisissez un repository dans les réglages.'
                  : _error ??
                        (_source?.unselected == true
                            ? 'Aucune ligne parente sélectionnée.'
                            : items != null && items.isEmpty && !_loading
                            ? config.emptyText
                            : null);

              final isTreeRedError =
                  message != null && (_error != null || config.binding == null);
              VibeDebugCapture.syncComponentDiagnostic(
                componentId: widget.id,
                sourceKey: 'super-tree.error',
                active: isTreeRedError,
                category: DebugErrorCategory.binding,
                severity: _error != null
                    ? DebugSeverity.error
                    : DebugSeverity.warning,
                message: isTreeRedError ? message : null,
                source: 'SuperTreeView.binding',
                visibleInUi: true,
              );
              final treeNodes = _ensureTreeNodes(
                config,
                templateMode: templateMode,
                editing: editing,
              );

              final hasCustomSelectedStyle =
                  currentRowStyle.states?.hasSelected == true;
              final animateIndicators = config.animateSelectionAndHover;
              final shouldApplyStaticBg =
                  !animateIndicators && !hasCustomSelectedStyle;
              final targetBgPath = shouldApplyStaticBg
                  ? _currentSelectedNodePath
                  : null;
              final targetBgColor = shouldApplyStaticBg
                  ? Theme.of(context).colorScheme.primary.withValues(
                      alpha: 0.14,
                    )
                  : null;
              if (_appliedBgPath != targetBgPath ||
                  _appliedBgColor != targetBgColor) {
                if (_appliedBgPath != null) {
                  _nodeByPath[_appliedBgPath]?.bgColor = null;
                }
                if (targetBgPath != null) {
                  final targetNode = _nodeByPath[targetBgPath];
                  if (targetNode != null && !targetNode.data.isTemplate) {
                    targetNode.bgColor = targetBgColor;
                  }
                }
                _appliedBgPath = targetBgPath;
                _appliedBgColor = targetBgColor;
              }

              final rowExtraExtent =
                  currentRowStyle.contentPadding.vertical +
                  currentRowStyle.outerMargin.vertical;

              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (message != null)
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: Text(
                        message,
                        key: ValueKey('super-tree-message-${widget.id}'),
                        style: _error != null || config.binding == null
                            ? TextStyle(
                                color: Theme.of(context).colorScheme.error,
                              )
                            : null,
                      ),
                    ),
                  if (treeNodes.isNotEmpty)
                    Flexible(
                      fit: FlexFit.loose,
                      child: TreeView<SuperTreeNodeItem>(
                        key: ValueKey('super-tree-${widget.id}'),
                        rowHeight: config.rowHeight,
                        rowExtraExtent: rowExtraExtent,
                        indentSize: config.indent,
                        showConnectors: config.showConnectors,
                        showCheckboxes: config.showCheckboxes,
                        animateSelectionAndHover: animateIndicators,
                        scrollPhysics: widget.scrollPhysics,
                        showScrollbar: widget.showScrollbar,
                        selectionIndicatorBuilder: (ctx, _) =>
                            _buildSelectionIndicator(ctx, currentRowStyle),
                        hoverIndicatorBuilder: (ctx, _) =>
                            _buildHoverIndicator(ctx, currentRowStyle),
                        canHoverNode: (node) => !node.data.isTemplate,
                        enableContextMenu: !editing,
                        onToggleNode: (node) {
                          if (!node.data.isTemplate) {
                            final expanded =
                                !node.isToogleRequested && node.isExpanded;
                            _expandedByPath[node.data.nodePath] = expanded;
                            if (expanded &&
                                (widget.treeController?.singleExpand ??
                                    false)) {
                              _collapseSiblingsOf(node.data.nodePath);
                            }
                            if (!editing) {
                              unawaited(
                                BehaviorDispatcher.dispatch(
                                  context,
                                  componentId: widget.id,
                                  componentType: 'treeView',
                                  event: expanded
                                      ? BehaviorEvent.onExpanded
                                      : BehaviorEvent.onCollapsed,
                                  behaviors: widget.behaviours,
                                  data: {
                                    'nodePath': node.data.nodePath,
                                    'rootIndex': node.data.rootIndex,
                                    'expanded': expanded,
                                  },
                                ),
                              );
                            }
                          }
                        },
                        isRowCached: (node) => node.data.revision,
                        getNodes: () => TreeViewData<SuperTreeNodeItem>(
                          nodes: treeNodes,
                          headerSize: config.headerSize,
                        ),
                        rowWrapper: (node, rowContent) => _buildRowWrapper(
                          context,
                          style,
                          rowId,
                          listScope,
                          node,
                          rowContent,
                          animateSelectionAndHover: animateIndicators,
                          editing: editing,
                        ),
                        getHeader: (node) => _buildZoneContent(
                          context,
                          editor,
                          config,
                          node.data,
                          SuperTreeViewConfig.headerZone,
                        ),
                        getDataRow: (node) => _buildZoneContent(
                          context,
                          editor,
                          config,
                          node.data,
                          SuperTreeViewConfig.dataZone,
                        ),
                        isSelected: (node, _, _) => _isNodeSelected(node.data),
                      ),
                    ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}
