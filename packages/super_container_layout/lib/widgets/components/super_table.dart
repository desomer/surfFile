/// Tableau multi-colonnes (`SuperTable`) avec colonnes figées, en-tête, pied,
/// `IterableContent` de ligne (`CwTableRow`) et liaison à un repository JSON.
///
/// ## Fonctionnement
///
/// * **Zones par colonne** :
///   Chaque colonne définie dans [SuperTableConfig.columns] expose :
///   - une zone de cellule `cell:<colId>` répétée pour chaque ligne du tableau ;
///   - une zone d'en-tête `header:<colId>` (affichant par défaut le titre de la
///     colonne si aucun composant n'y est placé) lorsque
///     [SuperTableConfig.showHeaderRow] est actif ;
///   - une zone de pied `bottom:<colId>` lorsque
///     [SuperTableConfig.showBottomRow] est actif.
/// * **IterableContent & CwTableRow** :
///   Chaque ligne de données est enveloppée dans un [IterableContent] (éditable
///   dans le designer) et un [CwTableRow] qui applique le [ContainerStyle] de
///   la ligne (couleurs, bordures, états `hover` / `selected`, marges et
///   paddings) de manière synchronisée entre les colonnes figées à gauche et
///   le corps défilant à droite.
/// * **Liaison Repository (`JsonTextBinding`) & Maître / Détail** :
///   Chaque ligne de données expose son indice et son chemin via un
///   [JsonListScope]. Un `SuperValue` placé dans une cellule avec le repository
///   hérité et un chemin relatif (`nom`) ou modèle (`clients[?].nom`) lit et
///   modifie l'élément de la ligne courante. Un clic sur une ligne met à jour
///   la sélection partagée dans le `JsonArrayBinding` du repository.
library;

import 'dart:async' show scheduleMicrotask, unawaited;
import 'package:super_container_layout/services/platform/platform_io.dart';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'super_component.dart';

import '../../models/behaviours/behavior_event.dart';
import '../../models/json_text_binding.dart';
import '../../models/native_component_config.dart';
import '../../models/registry.dart';
import '../../models/super_table_config.dart';
import '../../services/behaviors/behavior_dispatcher.dart';
import '../../services/behaviors/collection_view_transform.dart';
import '../../services/diagnostics/debug_entry.dart';
import '../../services/inspection/vibe_debug_capture.dart';
import '../../services/repositories/json_list_scope.dart';
import '../../services/repositories/json_repository_binding.dart';
import '../../services/repositories/json_repository_scope.dart';
import '../../services/repositories/repository_array_creation.dart';
import '../appearance/appearance_scope.dart';
import 'component_common.dart';
import 'json_collection_common.dart';
import '../../services/repositories/json_repository_store.dart';
import '../../super_app.dart';
import '../../theme/container_style.dart';
import '../../theme/style_extras.dart';
import '../editing/components/native_component_editor.dart';
import '../editing/components/super_table_editor.dart';
import '../editing/slots/editable_surface.dart';
import '../surfaces/super_container.dart';
import 'internal_widget/array/cw_table_layout.dart';
import 'internal_widget/array/cw_table_row.dart';
import 'super_layout/iterable_content.dart';
import 'super_layout/slot_implementation.dart';

/// Composant `SuperTable` avec `IterableContent` de ligne et liaison repository.
class SuperTable extends SuperStatefulComponent<SuperTableConfig?> {
  const SuperTable({
    this.id = 'root-table',
    this.itemId,
    this.label = 'Table',
    this.headers = const {},
    this.cells = const {},
    this.bottoms = const {},
    this.slots = const [],
    this.config,
    this.templateStyle = const ContainerStyle(),
    this.onRowSelected,
    this.onHeaderActionTap,
    this.onConfigChanged,
    super.behaviours,
    super.key,
  });

  /// ID sous lequel sont persistés les réglages et la disposition de la table.
  @override
  final String id;

  /// ID technique distinct pour l'[IterableContent] des lignes.
  /// Si non spécifié, utilise [SuperTableConfig.itemId] ou [id].
  final String? itemId;

  final String label;

  /// Widgets fournis en code pour les en-têtes, par identifiant de colonne (`col.id`).
  final Map<String, Widget> headers;

  /// Widgets fournis en code pour les cellules de données, par identifiant de colonne (`col.id`).
  final Map<String, Widget> cells;

  /// Widgets fournis en code pour les cellules de pied, par identifiant de colonne (`col.id`).
  final Map<String, Widget> bottoms;

  /// Catalogue additionnel de slots disponibles dans les zones des colonnes.
  final List<SlotImplementation> slots;

  /// Configuration initiale avant celle enregistrée dans l'apparence.
  @override
  final SuperTableConfig? config;

  /// Style initial partagé par les lignes (`IterableContent`), avant celui
  /// enregistré dans l'apparence.
  final ContainerStyle templateStyle;

  /// Appelé avec l'indice de donnée lorsqu'une ligne est sélectionnée.
  final ValueChanged<int>? onRowSelected;

  /// Appelé lorsque l'utilisateur clique sur le bouton d'action d'un en-tête de colonne.
  final void Function(int colIndex, Offset globalPosition)? onHeaderActionTap;

  /// Appelé lorsque la configuration est modifiée.
  final ValueChanged<SuperTableConfig>? onConfigChanged;

  SuperTableConfig get _initialConfig {
    if (config != null) {
      return itemId != null && config!.itemId == null
          ? config!.copyWith(itemId: itemId)
          : config!;
    }
    final placements = <String, List<String>>{};
    for (final colId in headers.keys) {
      placements[SuperTableConfig.headerZoneFor(colId)] = ['header:$colId'];
    }
    for (final colId in cells.keys) {
      placements[SuperTableConfig.cellZoneFor(colId)] = ['cell:$colId'];
    }
    for (final colId in bottoms.keys) {
      placements[SuperTableConfig.bottomZoneFor(colId)] = ['bottom:$colId'];
    }
    return SuperTableConfig(
      itemId: itemId,
      showBottomRow: bottoms.isNotEmpty,
      placements: placements,
    );
  }

  @override
  State<SuperTable> createState() => _SuperTableState();
}

class _SuperTableState extends State<SuperTable> {
  late final ValueNotifier<SuperTableConfig> _localConfig = ValueNotifier(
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
  List<Object?>? _items;
  List<int> _visibleSourceIndices = const [];
  String? _error;
  bool _loading = false;
  bool _busy = false;
  int _generation = 0;
  final Map<int, GlobalKey> _bodyRowKeys = {};
  final Map<int, GlobalKey> _frozenRowKeys = {};
  int? _pointerDownSelectedRow;
  int? _suppressTapRow;
  late final CollectionViewTransformController _transformController =
      CollectionViewTransformController(onChanged: _handleTransformChanged);

  void _handleTransformChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(SuperTable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.id != widget.id || oldWidget.config != widget.config) {
      _localConfig.value = widget._initialConfig;
    }
    if (oldWidget.id != widget.id ||
        oldWidget.templateStyle != widget.templateStyle) {
      _localStyle.value = widget.templateStyle;
    }
  }

  @override
  void dispose() {
    VibeDebugCapture.clearComponentDiagnostics(widget.id);
    _generation++;
    _transformController.dispose();
    _store?.removeListener(_reload);
    _listen(const []);
    _localConfig.dispose();
    _localStyle.dispose();
    super.dispose();
  }

  List<SlotImplementation> get _slots => [
    for (final entry in widget.headers.entries)
      BuilderSlot(
        id: 'header:${entry.key}',
        label: 'En-tête ${entry.key}',
        builder: (_) => entry.value,
      ),
    for (final entry in widget.cells.entries)
      BuilderSlot(
        id: 'cell:${entry.key}',
        label: 'Cellule ${entry.key}',
        builder: (_) => entry.value,
      ),
    for (final entry in widget.bottoms.entries)
      BuilderSlot(
        id: 'bottom:${entry.key}',
        label: 'Pied ${entry.key}',
        builder: (_) => entry.value,
      ),
    ...widget.slots,
  ];

  String? get _templatePath {
    final path = _configPath;
    return path == null ? null : JsonAttributePath(path).toString();
  }

  bool get _collectionReadOnly => JsonTextBinding.isCalculatedPath(
    _source?.binding?.path ?? _configPath ?? '',
  );

  void _listen(List<JsonArrayBinding> arrays) {
    _listened = updateWatchedArrayBindings(_listened, arrays, _selectionChanged);
  }

  void _selectionChanged() {
    if (mounted) setState(() {});
  }

  int? get _selectedDataIndex {
    final source = _source;
    if (source == null || _selection == null) return null;
    return _selection!.indexFor(source.parents);
  }

  bool _isSelected(int index) => _selectedDataIndex == index;

  void _selectRow(int dataIndex) {
    final source = _source;
    if (source != null) {
      final basePath = source.binding?.path;
      _selection?.select(
        source.parents,
        dataIndex,
        nodePath: basePath == null ? null : '$basePath[$dataIndex]',
      );
    }
    widget.onRowSelected?.call(dataIndex);
  }

  BuildContext? _rowContextFor(int dataIndex) {
    final bodyCtx = _bodyRowKeys[dataIndex]?.currentContext;
    if (bodyCtx != null && bodyCtx.mounted) return bodyCtx;
    final frozenCtx = _frozenRowKeys[dataIndex]?.currentContext;
    if (frozenCtx != null && frozenCtx.mounted) return frozenCtx;
    return null;
  }

  void _dispatchRowSelected(
    BuildContext tableContext, {
    required String rowId,
    required int dataIndex,
    required int? previousIndex,
  }) {
    if (_suppressTapRow == dataIndex) {
      _suppressTapRow = null;
      return;
    }
    _pointerDownSelectedRow = dataIndex;
    final data = <String, Object?>{
      'index': dataIndex,
      'previousIndex': ?previousIndex,
    };
    unawaited(
      BehaviorDispatcher.dispatch(
        tableContext,
        componentId: widget.id,
        componentType: 'table',
        event: BehaviorEvent.onSelected,
        behaviors: widget.behaviours,
        data: data,
      ),
    );
    if (rowId != widget.id) {
      final rowContext = _rowContextFor(dataIndex);
      if (rowContext != null) {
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

  void _observe(
    SuperTableConfig config,
    JsonListScope? scope,
    JsonRepositoryStore? store,
  ) {
    _configPath = config.binding?.path;
    if (scope?.placeholder ?? false) return;
    final source = resolveJsonArraySource(config.binding, scope, store);
    if (_source == source && identical(_store, store)) return;
    if (_source != source) {
      _items = null;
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
      final cached = store.peekArray(binding.repositoryId!, binding.path);
      if (cached != null) {
        _items = cached;
        _error = null;
        _loading = false;
        seededFromCache = true;
        final selected = _selection?.indexFor(source.parents);
        if (selected != null && selected >= cached.length) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _selection?.clear();
          });
        }
      }
    }
    if (binding == null || store == null) {
      _items = null;
      _loading = false;
      _error =
          source.error ??
          (store == null && source.unselected
              ? 'Service de repositories indisponible.'
              : null);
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
      if (_items != null || _loading || _error != nextError) {
        setState(() {
          _items = null;
          _loading = false;
          _error = nextError;
        });
      }
      return;
    }
    if (_items == null && !_loading) {
      setState(() => _loading = true);
    }
    try {
      final items = await store.readArray(binding.repositoryId!, binding.path);
      if (!mounted || generation != _generation) return;
      final selected = _selection?.indexFor(_source!.parents);
      if (selected != null && selected >= items.length) _selection!.clear();
      if (!JsonRepositoryStore.jsonEquals(_items, items) ||
          _error != null ||
          _loading) {
        setState(() {
          _items = items;
          _error = null;
          _loading = false;
        });
      }
    } on FormatException catch (error) {
      if (mounted &&
          generation == _generation &&
          (_error != error.message || _loading)) {
        setState(() {
          _error = error.message;
          _loading = false;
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
        });
      }
    }
  }

  Future<void> _change(
    Future<int> Function(JsonRepositoryStore, JsonTextBinding) action,
  ) async {
    final binding = _source?.binding;
    final store = _store;
    if (binding == null || store == null || _busy || _collectionReadOnly) {
      return;
    }
    setState(() => _busy = true);
    try {
      await store.flushBindings();
      await action(store, binding);
    } on FormatException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on FileSystemException {
      if (mounted) {
        setState(() => _error = 'Impossible d’enregistrer le repository lié.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _add() {
    final length = _items?.length ?? 0;
    final appearance = AppearanceScope.controllerOf(context)?.value;
    final existing = _items;
    final templatePath = _templatePath;
    return _change((store, binding) async {
      final initialItem = await RepositoryArrayCreationService.buildNewRow(
        store: store,
        repositoryId: binding.repositoryId!,
        arrayTemplatePath: templatePath ?? binding.path,
        appearance: appearance,
        existingItems: existing,
      );
      final count = await store.appendArrayItem(
        binding.repositoryId!,
        binding.path,
        expectedLength: length,
        componentId: widget.id,
        initialItem: initialItem,
      );
      if (mounted && _source?.binding == binding) _selectRow(count - 1);
      return count;
    });
  }

  Future<void> _remove(int index) async {
    final items = _items;
    if (items == null || index >= items.length) return;
    final expected = items[index];
    final confirmed = await confirmRemoveCollectionItemDialog(context, index);
    if (!confirmed || !mounted) return;
    await _change((store, binding) async {
      final count = await store.removeArrayItem(
        binding.repositoryId!,
        binding.path,
        index,
        expectedItem: expected,
        componentId: widget.id,
      );
      final template = _templatePath;
      if (template != null) {
        store
            .bindingOf(binding.repositoryId!)
            .removed(template, _source!.parents, index);
      }
      return count;
    });
  }

  List<NativeRegion> _buildRegions(SuperTableConfig config) => [
    for (final col in config.columns) ...[
      if (config.showHeaderRow)
        NativeRegion(
          SuperTableConfig.headerZoneFor(col.id),
          'En-tête ${col.title.isEmpty ? col.id : col.title}',
          axis: Axis.horizontal,
          expand: true,
          stretch: true,
          editableFlow: true,
          emptySize: Size(col.width, config.headerRowHeight),
        ),
      NativeRegion(
        SuperTableConfig.cellZoneFor(col.id),
        col.title.isEmpty ? col.id : col.title,
        required: true,
        axis: Axis.horizontal,
        expand: true,
        stretch: true,
        editableFlow: true,
        emptySize: Size(col.width, config.rowHeight),
      ),
      if (config.showBottomRow)
        NativeRegion(
          SuperTableConfig.bottomZoneFor(col.id),
          'Pied ${col.title.isEmpty ? col.id : col.title}',
          axis: Axis.horizontal,
          expand: true,
          stretch: true,
          editableFlow: true,
          emptySize: Size(col.width, config.bottomRowHeight),
        ),
    ],
  ];

  NativeComponentConfig _toNativeConfig(SuperTableConfig config) =>
      buildNativeComponentConfigFromRegions(
        activeRegionIds: {
          for (final col in config.columns) ...[
            if (config.showHeaderRow) SuperTableConfig.headerZoneFor(col.id),
            SuperTableConfig.cellZoneFor(col.id),
            if (config.showBottomRow) SuperTableConfig.bottomZoneFor(col.id),
          ],
        },
        placements: config.placements,
        slotTypes: config.slotTypes,
        zoneAxes: config.zoneAxes,
        zoneFlows: config.zoneFlows,
        slotPreferredSizes: config.slotPreferredSizes,
        slotSizeConstraints: config.slotSizeConstraints,
        slotLabels: config.slotLabels,
      );

  SuperTableConfig _fromNativeConfig(
    SuperTableConfig current,
    NativeComponentConfig native,
  ) {
    return current.copyWith(
      placements: {...current.placements, ...native.placements},
      slotTypes: {...current.slotTypes, ...native.slotTypes},
      zoneAxes: {...current.zoneAxes, ...native.regionAxes},
      zoneFlows: {...current.zoneFlows, ...native.regionFlows},
      slotPreferredSizes: {
        ...current.slotPreferredSizes,
        ...native.slotPreferredSizes,
      },
      slotSizeConstraints: {
        ...current.slotSizeConstraints,
        ...native.slotSizeConstraints,
      },
      slotLabels: {...current.slotLabels, ...native.slotLabels},
    );
  }

  Future<void> _handleSlotRemoved(
    ValueNotifier<SuperTableConfig> controller,
    Registry? registry,
    String region,
    SlotImplementation slot,
  ) => purgeRemovedComponentSlots<SuperTableConfig>(
    context: context,
    controller: controller,
    registry: registry,
    ownerKind: EditorConfigKind.table,
    removedIds: controller.value.slotsRemovedWith(slot.id),
    slotTypeOf: controller.value.slotTypeOf,
    nextConfig: controller.value.withoutSlot(slot.id),
  );

  Future<void> _openSettings(ValueNotifier<SuperTableConfig> controller) =>
      runComponentEditorTransaction<SuperTableConfig>(
        context: context,
        configuration: controller,
        onConfigChanged: widget.onConfigChanged,
        showEditor: (initial) =>
            showSuperTableEditor(context: context, config: initial),
      );

  Widget _buildZoneContent(
    BuildContext context,
    NativeComponentEditorState editor,
    SuperTableConfig config,
    String zoneId, {
    required bool isInteractiveRegion,
  }) => buildRepeatedRegionZoneContent(
    context: context,
    editor: editor,
    zoneId: zoneId,
    isInteractiveRegion: isInteractiveRegion,
    slotPreferredSizes: config.slotPreferredSizes,
    slotSizeConstraints: config.slotSizeConstraints,
  );

  void _updateZoneStyle(
    ValueNotifier<SuperTableConfig> controller,
    String zoneId,
    ContainerStyle nextStyle,
  ) {
    final updated = controller.value.withZoneStyle(zoneId, nextStyle);
    if (updated == controller.value) return;
    controller.value = updated;
    widget.onConfigChanged?.call(updated);
  }

  Widget _buildHeaderCell(
    BuildContext context,
    ValueNotifier<SuperTableConfig> controller,
    NativeComponentEditorState editor,
    SuperTableConfig config,
    int colIndex,
  ) {
    if (colIndex < 0 || colIndex >= config.columns.length) {
      return const SizedBox.shrink();
    }
    final col = config.columns[colIndex];
    final zoneId = SuperTableConfig.headerZoneFor(col.id);
    final slots = editor.slotsFor(zoneId);
    final label = 'En-tête ${col.title.isEmpty ? col.id : col.title}';
    return EditableSurface(
      key: ValueKey('super-table-header-cell-${widget.id}-${col.id}'),
      singleChild: false,
      label: label,
      menuType: 'En-tête',
      menuIcon: Icons.table_rows_outlined,
      style: config.zoneStyleOf(zoneId),
      fallbackColor: Colors.transparent,
      borderColor: Colors.transparent,
      onStyleChanged: (next) => _updateZoneStyle(controller, zoneId, next),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (slots.isEmpty && col.title.isNotEmpty)
            IgnorePointer(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    col.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ),
          _buildZoneContent(
            context,
            editor,
            config,
            zoneId,
            isInteractiveRegion: true,
          ),
        ],
      ),
    );
  }

  Widget _buildBottomCell(
    BuildContext context,
    ValueNotifier<SuperTableConfig> controller,
    NativeComponentEditorState editor,
    SuperTableConfig config,
    int colIndex,
  ) {
    if (colIndex < 0 || colIndex >= config.columns.length) {
      return const SizedBox.shrink();
    }
    final col = config.columns[colIndex];
    final zoneId = SuperTableConfig.bottomZoneFor(col.id);
    final label = 'Pied ${col.title.isEmpty ? col.id : col.title}';
    return EditableSurface(
      key: ValueKey('super-table-bottom-cell-${widget.id}-${col.id}'),
      singleChild: false,
      label: label,
      menuType: 'Pied',
      menuIcon: Icons.table_rows_outlined,
      style: config.zoneStyleOf(zoneId),
      fallbackColor: Colors.transparent,
      borderColor: Colors.transparent,
      onStyleChanged: (next) => _updateZoneStyle(controller, zoneId, next),
      child: _buildZoneContent(
        context,
        editor,
        config,
        zoneId,
        isInteractiveRegion: true,
      ),
    );
  }

  Widget _buildBodyCell(
    BuildContext context,
    NativeComponentEditorState editor,
    SuperTableConfig config,
    int visualIndex,
    int colIndex, {
    required bool templateMode,
  }) {
    if (colIndex < 0 || colIndex >= config.columns.length) {
      return const SizedBox.shrink();
    }
    final sourceIndex =
        templateMode ||
            visualIndex < 0 ||
            visualIndex >= _visibleSourceIndices.length
        ? visualIndex
        : _visibleSourceIndices[visualIndex];
    final col = config.columns[colIndex];
    final zoneId = SuperTableConfig.cellZoneFor(col.id);
    final isLastCol = colIndex == config.columns.length - 1;
    final showRemove =
        !templateMode &&
        config.allowRemove &&
        isLastCol &&
        !_collectionReadOnly;
    final content = BoundedRowTemplateScope(
      rowHeight: config.rowHeight,
      child: _buildZoneContent(
        context,
        editor,
        config,
        zoneId,
        isInteractiveRegion:
            templateMode || (editor.canEdit && visualIndex == 0),
      ),
    );
    if (!showRemove) {
      return content;
    }
    return Row(
      children: [
        Expanded(child: content),
        IconButton(
          key: ValueKey('super-table-remove-${widget.id}-$sourceIndex'),
          tooltip: 'Supprimer l’élément',
          visualDensity: VisualDensity.compact,
          iconSize: 18,
          onPressed: _busy ? null : () => _remove(sourceIndex),
          icon: const Icon(Icons.delete_outline),
        ),
      ],
    );
  }

  Widget _buildTableRow(
    BuildContext context,
    ValueNotifier<ContainerStyle> style,
    String rowId,
    JsonListScope? parentScope,
    SuperTableConfig config, {
    required int row,
    required int rowCountTop,
    required int totalRowCount,
    required int rowCountBottom,
    required int freezeCount,
    required bool isStartCols,
    required bool templateMode,
    required List<Object?>? items,
    required Widget child,
    required FrozenTableViewState tableState,
  }) {
    final isHeader = row < rowCountTop;
    final isBottom = row >= totalRowCount - rowCountBottom;
    if (isHeader || isBottom) {
      return CwTableRow(
        key: ValueKey(
          'super-table-fixed-row-${widget.id}-${isStartCols ? 'L' : 'R'}-$row',
        ),
        info: CwRowInfo(
          row: row,
          isStartCols: isStartCols,
          nbColFreeze: freezeCount,
          propsRow: null,
          tableState: tableState,
          data: null,
          style: null,
          isHeader: true,
        ),
        child: child,
      );
    }

    final visualIndex = row - rowCountTop;
    final dataIndex =
        templateMode ||
            visualIndex < 0 ||
            visualIndex >= _visibleSourceIndices.length
        ? visualIndex
        : _visibleSourceIndices[visualIndex];
    final selected = !templateMode && _isSelected(dataIndex);
    final placeholder = templateMode || (parentScope?.placeholder ?? false);
    final itemData = !templateMode && items != null && dataIndex < items.length
        ? items[dataIndex]
        : null;
    final basePath = _source?.binding?.path;

    final rowScopeKey = templateMode
        ? null
        : (isStartCols ? _frozenRowKeys : _bodyRowKeys).putIfAbsent(
            dataIndex,
            GlobalKey.new,
          );

    return JsonListScope(
      key: ValueKey(
        'super-table-row-${widget.id}-${isStartCols ? 'L' : 'R'}-${templateMode ? 'template' : dataIndex}',
      ),
      selected: selected,
      repositoryId: _source?.binding?.repositoryId ?? parentScope?.repositoryId,
      indices: [
        ...?(_source?.rowBase ?? parentScope?.indices),
        templateMode ? 0 : dataIndex,
      ],
      nodePath: templateMode || basePath == null
          ? null
          : '$basePath[$dataIndex]',
      treeTemplatePath: _templatePath,
      arrayTemplate: _templatePath,
      placeholder: placeholder,
      child: KeyedSubtree(
        key: rowScopeKey,
        child: ValueListenableBuilder<ContainerStyle>(
          valueListenable: style,
          builder: (context, rowStyle, _) => IterableContent(
            id: rowId,
            label: 'Iterable Content',
            style: rowStyle,
            decorate: false,
            applyPadding: false,
            applyMargin: false,
            resolveSelectionAndHover: false,
            onStyleChanged: (next) => style.value = next,
            child: CwTableRow(
              info: CwRowInfo(
                row: row,
                isStartCols: isStartCols,
                nbColFreeze: freezeCount,
                propsRow: null,
                tableState: tableState,
                data: itemData,
                style: rowStyle,
                isHeader: false,
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }

  ContainerStyle _adaptRowStyleForEdge(
    ContainerStyle style, {
    required bool isStartCols,
    required int freezeCount,
  }) {
    final hasLeftEdge = isStartCols || freezeCount == 0;
    final hasRightEdge = !isStartCols || freezeCount == 0;
    if (hasLeftEdge && hasRightEdge) {
      return style;
    }
    final r = style.radii ?? Quad.all(style.radius);
    final bw = style.sideWidths;
    return style.copyWith(
      radii: Quad(
        hasLeftEdge ? r.top : 0,
        hasRightEdge ? r.right : 0,
        hasRightEdge ? r.bottom : 0,
        hasLeftEdge ? r.left : 0,
      ),
      borderWidths: Quad(
        bw.top,
        hasRightEdge ? bw.right : 0,
        bw.bottom,
        hasLeftEdge ? bw.left : 0,
      ),
    );
  }

  Widget _buildSelectionIndicator(
    BuildContext context,
    ContainerStyle currentRowStyle, {
    required bool isStartCols,
    required int freezeCount,
  }) {
    final styles = resolveRowIndicatorStyle(
      context,
      currentRowStyle,
      isHover: false,
    );
    final effectiveStyle = _adaptRowStyleForEdge(
      styles.effective,
      isStartCols: isStartCols,
      freezeCount: freezeCount,
    );
    final hasLeftEdge = isStartCols || freezeCount == 0;
    final hasRightEdge = !isStartCols || freezeCount == 0;
    final m = styles.resolved.outerMargin;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        hasLeftEdge ? m.left : 0,
        m.top,
        hasRightEdge ? m.right : 0,
        m.bottom,
      ),
      child: SuperContainer(
        key: ValueKey(
          isStartCols
              ? 'super-table-selection-indicator-left-${widget.id}'
              : 'super-table-selection-indicator-${widget.id}',
        ),
        style: effectiveStyle,
        fallbackColor: Colors.transparent,
        borderColor: Colors.transparent,
        child: const SizedBox.expand(),
      ),
    );
  }

  Widget _buildHoverIndicator(
    BuildContext context,
    ContainerStyle currentRowStyle, {
    required bool isStartCols,
    required int freezeCount,
  }) {
    final styles = resolveRowIndicatorStyle(
      context,
      currentRowStyle,
      isHover: true,
    );
    final effectiveStyle = _adaptRowStyleForEdge(
      styles.effective,
      isStartCols: isStartCols,
      freezeCount: freezeCount,
    );
    final hasLeftEdge = isStartCols || freezeCount == 0;
    final hasRightEdge = !isStartCols || freezeCount == 0;
    final m = styles.resolved.outerMargin;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        hasLeftEdge ? m.left : 0,
        m.top,
        hasRightEdge ? m.right : 0,
        m.bottom,
      ),
      child: SuperContainer(
        key: ValueKey(
          isStartCols
              ? 'super-table-hover-indicator-left-${widget.id}'
              : 'super-table-hover-indicator-${widget.id}',
        ),
        style: effectiveStyle,
        fallbackColor: Colors.transparent,
        borderColor: Colors.transparent,
        child: const SizedBox.expand(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = SuperApp.maybeOf(context);
    final registry = app?.registry;
    final controller =
        registry?.tableController(widget.id, fallback: widget._initialConfig) ??
        _localConfig;
    final listScope = JsonListScope.maybeOf(context);
    final repositoryStore = JsonRepositoryScope.maybeOf(context);
    final appearance = AppearanceScope.of(context);
    final behaviors = widget.behaviours ?? appearance.behaviorsFor(widget.id);

    return ValueListenableBuilder<SuperTableConfig>(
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
        final nativeConfig = _toNativeConfig(config);
        final regions = _buildRegions(config);

        return ValueListenableBuilder<ContainerStyle>(
          valueListenable: style,
          builder: (context, currentRowStyle, _) => NativeComponentEditor(
            behaviours: widget.behaviours,
            eventComponentType: 'table',
            readValue: () => _items ?? const [],
            exportConfig: () => controller.value,
            id: widget.id,
            label: widget.label,
            menuType: 'Table',
            menuIcon: Icons.table_chart_outlined,
            keyPrefix: 'super-table',
            settingsTitle: 'Configurer la Table',
            editSurface: true,
            config: nativeConfig,
            onChanged: (nextNative) {
              final updated = _fromNativeConfig(controller.value, nextNative);
              controller.value = updated;
              widget.onConfigChanged?.call(updated);
            },
            onSlotRemoved: (region, slot) =>
                _handleSlotRemoved(controller, registry, region, slot),
            onConfigure: () => _openSettings(controller),
            menuTooltip: (_) =>
                formatSuperTableTooltip(title: widget.label, config: config),
            registry: registry,
            slots: _slots,
            regions: regions,
            builder: (context, editor) {
              final placeholder = listScope?.placeholder ?? false;
              final items = placeholder ? null : _items;
              final editing = editor.editing;
              _visibleSourceIndices = _transformController.resolveVisibleIndices(
                context: context,
                componentId: widget.id,
                componentType: 'table',
                items: items,
                source: _source,
                arrayTemplate: _templatePath,
                behaviors: behaviors,
                appearance: appearance,
                store: repositoryStore,
                parentScope: listScope,
                editing: editing,
              );
              final templateMode =
                  (items == null || items.isEmpty) && (editing || placeholder);
              final dataRowCount = templateMode
                  ? 1
                  : _visibleSourceIndices.length;

              final message = placeholder
                  ? null
                  : config.binding == null
                  ? 'Table non liée : choisissez un tableau dans les réglages.'
                  : _error ??
                        (_source?.unselected == true
                            ? 'Aucune ligne parente sélectionnée.'
                            : items != null &&
                                  (items.isEmpty ||
                                      _visibleSourceIndices.isEmpty) &&
                                  !_loading
                            ? config.emptyText
                            : null);

              final rowCountTop = config.showHeaderRow ? 1 : 0;
              final rowCountBottom = config.showBottomRow ? 1 : 0;
              final totalRowCount = rowCountTop + dataRowCount + rowCountBottom;
              final freezeCount = config.colFreezeLeftCount.clamp(
                0,
                config.columns.length,
              );

              double rowLeftInset =
                  currentRowStyle.outerMargin.left +
                  currentRowStyle.contentPadding.left;
              double rowRightInset =
                  currentRowStyle.outerMargin.right +
                  currentRowStyle.contentPadding.right;
              double rowExtraExtent =
                  currentRowStyle.contentPadding.vertical +
                  currentRowStyle.outerMargin.vertical;
              if (!config.animateSelectionAndHover &&
                  currentRowStyle.states != null) {
                for (final candidate in [
                  if (currentRowStyle.states!.hover != null)
                    currentRowStyle.states!.resolve(
                      currentRowStyle,
                      isHovered: true,
                    ),
                  if (currentRowStyle.states!.hasSelected)
                    currentRowStyle.states!.resolve(
                      currentRowStyle,
                      isSelected: true,
                    ),
                ]) {
                  rowLeftInset = math.max(
                    rowLeftInset,
                    candidate.outerMargin.left + candidate.contentPadding.left,
                  );
                  rowRightInset = math.max(
                    rowRightInset,
                    candidate.outerMargin.right +
                        candidate.contentPadding.right,
                  );
                  rowExtraExtent = math.max(
                    rowExtraExtent,
                    candidate.contentPadding.vertical +
                        candidate.outerMargin.vertical,
                  );
                }
              }
              final effectiveDataRowHeight = config.rowHeight + rowExtraExtent;
              final rowWidthBorderL = freezeCount > 0 ? rowLeftInset : 0.0;
              final rowWidthBorderR = freezeCount > 0
                  ? rowRightInset
                  : rowLeftInset + rowRightInset;

              final selectedData = templateMode ? null : _selectedDataIndex;
              final selectedVisual = selectedData == null
                  ? -1
                  : _visibleSourceIndices.indexOf(selectedData);
              final initialSelectedTableRow =
                  selectedVisual >= 0 && selectedVisual < dataRowCount
                  ? selectedVisual + rowCountTop
                  : null;

              final canAdd =
                  !placeholder &&
                  config.allowAdd &&
                  _source?.binding != null &&
                  !_collectionReadOnly &&
                  _error == null;

              return LayoutBuilder(
                builder: (context, constraints) {
                  final hasBoundedHeight = constraints.hasBoundedHeight;
                  final naturalTableHeight =
                      (rowCountTop * config.headerRowHeight) +
                      (math.max(1, dataRowCount) * effectiveDataRowHeight) +
                      (rowCountBottom * config.bottomRowHeight) +
                      16.0;
                  final fallbackHeight = naturalTableHeight.clamp(120.0, 500.0);

                  final tableWidget = Listener(
                    behavior: HitTestBehavior.translucent,
                    onPointerUp: (_) {
                      final downRow = _pointerDownSelectedRow;
                      if (downRow == null) return;
                      _pointerDownSelectedRow = null;
                      _suppressTapRow = downRow;
                      scheduleMicrotask(() {
                        if (_suppressTapRow == downRow) {
                          _suppressTapRow = null;
                        }
                      });
                    },
                    onPointerCancel: (_) {
                      _pointerDownSelectedRow = null;
                      _suppressTapRow = null;
                    },
                    child: FrozenTableView(
                      key: ValueKey('super-table-view-${widget.id}'),
                      rowCount: totalRowCount,
                      colCount: config.columns.length,
                      rowCountTop: rowCountTop,
                      rowCountBottom: rowCountBottom,
                      colFreezeLeftCount: freezeCount,
                      rowWidthBorderL: rowWidthBorderL,
                      rowWidthBorderR: rowWidthBorderR,
                      rowLeadingInset: rowLeftInset,
                      initialSelectedRow: initialSelectedTableRow,
                      animateSelectionAndHover: config.animateSelectionAndHover,
                      selectionIndicatorBuilder: (ctx, _, isStartCols) =>
                          _buildSelectionIndicator(
                            ctx,
                            currentRowStyle,
                            isStartCols: isStartCols,
                            freezeCount: freezeCount,
                          ),
                      hoverIndicatorBuilder: (ctx, _, isStartCols) =>
                          _buildHoverIndicator(
                            ctx,
                            currentRowStyle,
                            isStartCols: isStartCols,
                            freezeCount: freezeCount,
                          ),
                      canHoverRow: (tableRow) =>
                          !templateMode &&
                          tableRow >= rowCountTop &&
                          tableRow < totalRowCount - rowCountBottom,
                      onRowTap: (tableRow) {
                        final visualIndex = tableRow - rowCountTop;
                        if (!templateMode &&
                            visualIndex >= 0 &&
                            visualIndex < _visibleSourceIndices.length) {
                          final dataIndex = _visibleSourceIndices[visualIndex];
                          final previousIndex = _selectedDataIndex;
                          _selectRow(dataIndex);
                          if (!editing) {
                            _dispatchRowSelected(
                              context,
                              rowId: rowId,
                              dataIndex: dataIndex,
                              previousIndex: previousIndex,
                            );
                          }
                        }
                      },
                    onHeaderActionTap: widget.onHeaderActionTap,
                    onColumnWidthsChanged: (widths) {
                      final updated = controller.value.withColumnWidths(widths);
                      controller.value = updated;
                      widget.onConfigChanged?.call(updated);
                    },
                    getColWidth: (col, _, _, _) =>
                        col >= 0 && col < config.columns.length
                        ? config.columns[col].width
                        : SuperTableColumnConfig.defaultWidth,
                    getColFillPercent: (col) =>
                        col >= 0 && col < config.columns.length
                        ? config.columns[col].fillPercent
                        : SuperTableColumnConfig.defaultFillPercent,
                    getRowHeight: (row) {
                      if (row < rowCountTop) return config.headerRowHeight;
                      if (row >= totalRowCount - rowCountBottom) {
                        return config.bottomRowHeight;
                      }
                      return effectiveDataRowHeight;
                    },
                    buildTopCell: (row, col) => _buildHeaderCell(
                      context,
                      controller,
                      editor,
                      config,
                      col,
                    ),
                    buildBottomCell: (row, col) => _buildBottomCell(
                      context,
                      controller,
                      editor,
                      config,
                      col,
                    ),
                    buildLeftCell: (row, col) {
                      if (row < rowCountTop) {
                        return _buildHeaderCell(
                          context,
                          controller,
                          editor,
                          config,
                          col,
                        );
                      }
                      if (row >= totalRowCount - rowCountBottom) {
                        return _buildBottomCell(
                          context,
                          controller,
                          editor,
                          config,
                          col,
                        );
                      }
                      return _buildBodyCell(
                        context,
                        editor,
                        config,
                        row - rowCountTop,
                        col,
                        templateMode: templateMode,
                      );
                    },
                    buildBodyCell: (row, col) => _buildBodyCell(
                      context,
                      editor,
                      config,
                      row - rowCountTop,
                      col,
                      templateMode: templateMode,
                    ),
                    buildRow: (row, isStartCols, child, tableState) =>
                        _buildTableRow(
                          context,
                          style,
                          rowId,
                          listScope,
                          config,
                          row: row,
                          rowCountTop: rowCountTop,
                          totalRowCount: totalRowCount,
                          rowCountBottom: rowCountBottom,
                          freezeCount: freezeCount,
                          isStartCols: isStartCols,
                          templateMode: templateMode,
                          items: items,
                          child: child,
                          tableState: tableState,
                        ),
                    ),
                  );

                  final isTableRedError =
                      message != null &&
                      (_error != null || config.binding == null);
                  VibeDebugCapture.syncComponentDiagnostic(
                    componentId: widget.id,
                    sourceKey: 'super-table.error',
                    active: isTableRedError,
                    category: DebugErrorCategory.binding,
                    severity: _error != null
                        ? DebugSeverity.error
                        : DebugSeverity.warning,
                    message: isTableRedError ? message : null,
                    source: 'SuperTable.binding',
                    visibleInUi: true,
                  );

                  return Column(
                    mainAxisSize: hasBoundedHeight
                        ? MainAxisSize.max
                        : MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (message != null)
                        Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text(
                            message,
                            key: ValueKey('super-table-message-${widget.id}'),
                            style: isTableRedError
                                ? TextStyle(
                                    color: Theme.of(context).colorScheme.error,
                                  )
                                : null,
                          ),
                        ),
                      if (_error != null && config.binding != null)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: _reload,
                            icon: const Icon(Icons.refresh),
                            label: const Text('Recharger la table'),
                          ),
                        ),
                      if (totalRowCount > 0)
                        if (hasBoundedHeight)
                          Expanded(child: tableWidget)
                        else
                          SizedBox(height: fallbackHeight, child: tableWidget),
                      if (canAdd)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            key: ValueKey('super-table-add-${widget.id}'),
                            onPressed: _busy ? null : _add,
                            icon: const Icon(Icons.add),
                            label: const Text('Ajouter'),
                          ),
                        ),
                    ],
                  );
                },
              );
            },
          ),
        );
      },
    );
  }
}
