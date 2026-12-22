/// Liste répétant une disposition pour chaque élément d'un tableau JSON.
///
/// ## Usage dans le designer
///
/// 1. Ajoutez le composant *SuperListView* (« Liste ») dans une disposition.
/// 2. Clic droit sur la liste, *Liste* : choisissez le repository et le
///    chemin du tableau, par exemple `clients`.
/// 3. Concevez la ligne : chaque ligne est un `SuperLayout` (« Ligne »)
///    partagé par tous les éléments. Placez-y des `SuperValue` liés à
///    `clients[?].nom` avec le repository « Hérité de la liste englobante ».
/// 4. Pour une sous-liste, placez une autre *SuperListView* dans la ligne,
///    liée à `clients[?].commandes` ; ses textes utilisent
///    `clients[?].commandes[?].ref`.
///
/// ## Sélection et maître / détail
///
/// Un clic sur une ligne la sélectionne (surlignage). La sélection est
/// mémorisée par chemin modèle de tableau dans le `JsonRepositoryBinding` du
/// repository, pas dans la liste : toutes les listes sur le même tableau
/// partagent la sélection. Un composant placé **hors** de la liste avec le
/// même chemin `clients[?].nom` affiche et modifie la ligne sélectionnée, et
/// une liste hors du maître sur `clients[?].commandes` affiche les commandes
/// du client sélectionné.
///
/// * aucune ligne n'est sélectionnée au départ ;
/// * *Ajouter* sélectionne l'élément ajouté ;
/// * *Supprimer* décale ou efface les sélections concernées ;
/// * une sélection hors du tableau après rechargement du fichier est effacée.
///
/// ## Usage en code
///
/// ```dart
/// SuperListView(
///   id: 'clients',
///   config: SuperListViewConfig(
///     binding: JsonTextBinding(repositoryId: id, path: 'clients'),
///     itemExtent: 80,
///   ),
///   template: SuperLayoutConfig(
///     placements: {SuperLayoutZone.center: ['nom']},
///   ),
///   slots: [
///     BuilderSlot(
///       id: 'nom',
///       label: 'Nom',
///       builder: (_) => const SuperValue(
///         id: 'nom',
///         config: SuperValueConfig(
///           binding: JsonTextBinding(path: 'clients[?].nom'),
///         ),
///       ),
///     ),
///   ],
/// )
/// ```
///
/// La liste a besoin d'un `JsonRepositoryScope` au-dessus d'elle. Avec un
/// `SuperApp`, ses réglages et sa disposition sont persistés dans
/// l'apparence sous [SuperListView.id].
library;

import 'dart:async' show unawaited;
import 'package:super_container_layout/services/platform/platform_io.dart';

import 'package:flutter/gestures.dart'
    show
        GestureBinding,
        PointerScrollEvent,
        PointerSignalEvent,
        kPrimaryButton,
        kSecondaryMouseButton;
import 'package:material_ui/material_ui.dart';

import 'super_component.dart';

import '../../models/behaviours/behavior_event.dart';
import '../../models/json_text_binding.dart';
import '../../models/super_layout_config.dart';
import '../../services/behaviors/behavior_dispatcher.dart';
import '../../services/behaviors/collection_view_transform.dart';
import '../../services/repositories/repository_array_creation.dart';
import '../appearance/appearance_scope.dart';
import '../../models/super_list_view_config.dart';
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
import 'sliding_row_indicator.dart';
import '../editing/components/super_list_view_editor.dart';
import 'super_layout/slot_implementation.dart';
import 'super_layout/super_layout.dart';
import 'super_layout/iterable_content.dart';
import '../editing/slots/editor_slot.dart';
import '../editing/slots/slot_size_editor.dart';
import '../surfaces/super_container.dart';

/// Répète une disposition [SuperLayout] pour chaque élément d'un tableau de
/// repository.
///
/// Chaque ligne expose son indice par un [JsonListScope] : une liaison
/// descendante `clients[?].nom` lit `clients[3].nom` dans la 4e ligne, et une
/// liste imbriquée sur `clients[?].commandes` répète sa propre ligne dans
/// chaque client.
///
/// Un clic sélectionne la ligne dans le [JsonArrayBinding] du chemin modèle :
/// une liaison placée hors de la liste, par exemple `clients[?].nom`, lit
/// alors la ligne sélectionnée.
class SuperListView extends SuperStatefulComponent<SuperListViewConfig>
    implements SliverCapableWidget {
  const SuperListView({
    required this.id,
    this.itemId,
    this.config = const SuperListViewConfig(),
    this.template = const SuperLayoutConfig(),
    this.templateStyle = const ContainerStyle(),
    this.slots = const [],
    this.onConfigChanged,
    super.behaviours,
    super.key,
  });

  /// ID sous lequel sont persistés les réglages et la disposition des lignes.
  @override
  final String id;

  /// ID technique distinct pour l'[IterableContent] des lignes.
  /// Si non spécifié, utilise [SuperListViewConfig.itemId] ou `'${id}-item'`.
  final String? itemId;

  /// Réglages initiaux, avant ceux enregistrés dans l'apparence.
  @override
  final SuperListViewConfig config;

  /// Disposition initiale des lignes, avant celle modifiée dans le designer.
  final SuperLayoutConfig template;

  /// Shared row surface style, before any persisted template override.
  final ContainerStyle templateStyle;

  /// Composants définis en code et disponibles dans la disposition des
  /// lignes.
  final List<SlotImplementation> slots;

  /// Appelé après une modification des réglages par la fenêtre d'édition.
  final ValueChanged<SuperListViewConfig>? onConfigChanged;

  @override
  State<SuperListView> createState() => _SuperListViewState();
}

class _SuperListViewState extends State<SuperListView>
    with TickerProviderStateMixin {
  static final ValueNotifier<bool> _inertEditMode = ValueNotifier<bool>(false);

  String get effectiveItemId =>
      widget.itemId ?? widget.config.itemId ?? '${widget.id}:item';

  late final ValueNotifier<SuperListViewConfig> _localConfig;
  late final ValueNotifier<SuperLayoutConfig> _localLayout;
  late final ValueNotifier<ContainerStyle> _localStyle;
  late final SlidingIndicatorMotion _hoverMotion = SlidingIndicatorMotion(
    vsync: this,
    slideDuration: const Duration(milliseconds: 300),
    hideDelay: const Duration(milliseconds: 100),
  );
  late final SlidingIndicatorMotion _selectionMotion = SlidingIndicatorMotion(
    vsync: this,
    slideDuration: const Duration(milliseconds: 500),
  );
  final ScrollController _scrollController = ScrollController();
  final ValueNotifier<int?> _hoveredRowNotifier = ValueNotifier<int?>(null);
  final Map<int, GlobalKey<_RowMeasureSubtreeState>> _rowBoxKeys = {};
  final Map<int, GlobalKey> _rowContentKeys = {};
  final GlobalKey<_RowMeasureSubtreeState> _viewportStackKey =
      GlobalKey<_RowMeasureSubtreeState>();
  final GlobalKey _scrollableHostKey = GlobalKey();
  late final CollectionViewTransformController _transformController =
      CollectionViewTransformController(onChanged: _handleTransformChanged);
  JsonRepositoryStore? _store;
  ResolvedJsonArraySource? _source;

  /// Sélection du tableau de la liste, puis celles utilisées par son chemin.
  JsonArrayBinding? _selection;
  List<JsonArrayBinding> _listened = const [];
  List<Object?>? _items;
  List<int> _visibleSourceIndices = const [];
  String? _error;
  bool _loading = false;
  bool _busy = false;
  int _generation = 0;

  void _handleTransformChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    widget.config.validate();
    _localConfig = ValueNotifier(widget.config);
    _localLayout = ValueNotifier(widget.template);
    _localStyle = ValueNotifier(widget.templateStyle);
  }

  @override
  void didUpdateWidget(SuperListView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.id != widget.id || oldWidget.config != widget.config) {
      _localConfig.value = widget.config;
    }
    if (oldWidget.id != widget.id || oldWidget.template != widget.template) {
      _localLayout.value = widget.template;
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
    _hoveredRowNotifier.dispose();
    _hoverMotion.dispose();
    _selectionMotion.dispose();
    _scrollController.dispose();
    _localConfig.dispose();
    _localLayout.dispose();
    _localStyle.dispose();
    super.dispose();
  }

  /// Chemin modèle du tableau, qui identifie sa sélection.
  String? get _template {
    final path = _configPath;
    return path == null ? null : JsonAttributePath(path).toString();
  }

  String? _configPath;

  bool get _collectionReadOnly => JsonTextBinding.isCalculatedPath(
    _source?.binding?.path ?? _configPath ?? '',
  );

  void _listen(List<JsonArrayBinding> arrays) {
    _listened = updateWatchedArrayBindings(
      _listened,
      arrays,
      _selectionChanged,
    );
  }

  void _observe(ResolvedJsonArraySource source, JsonRepositoryStore? store) {
    if (_source == source && identical(_store, store)) return;
    if (_source != source) {
      // Les lignes d'un autre tableau (indices parents décalés…) ne doivent
      // pas être affichées avec les nouveaux indices avant le rechargement.
      _items = null;
      _error = null;
      _rowBoxKeys.clear();
      _rowContentKeys.clear();
    }
    _source = source;
    if (!identical(_store, store)) {
      _store?.removeListener(_reload);
      _store = store?..addListener(_reload);
    }
    final binding = source.binding;
    _selection = binding == null || store == null
        ? null
        : store.bindingOf(binding.repositoryId!).array(_template!);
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

  void _selectionChanged() {
    if (mounted) setState(() {});
  }

  bool _isSelected(int index) {
    final source = _source;
    return source != null && _selection?.indexFor(source.parents) == index;
  }

  int? get _selectedRowIndex {
    final source = _source;
    if (source == null) return null;
    final idx = _selection?.indexFor(source.parents);
    final len = _items?.length ?? 0;
    if (idx == null || idx < 0 || idx >= len) return null;
    return idx;
  }

  int? get _selectedVisualRowIndex {
    final sourceIndex = _selectedRowIndex;
    if (sourceIndex == null) return null;
    final visualIndex = _visibleSourceIndices.indexOf(sourceIndex);
    return visualIndex >= 0 ? visualIndex : null;
  }

  void _setHoveredRow(int? index) {
    if (_hoveredRowNotifier.value != index) {
      _hoveredRowNotifier.value = index;
    }
  }

  ScrollPosition? get _primaryScrollPosition =>
      _scrollController.positions.lastOrNull;

  void _handleHorizontalPointerSignal(PointerSignalEvent event) {
    final position = _primaryScrollPosition;
    if (event is! PointerScrollEvent ||
        event.scrollDelta.dx != 0 ||
        event.scrollDelta.dy == 0 ||
        position == null) {
      return;
    }
    if (position.maxScrollExtent <= position.minScrollExtent) return;
    final target = (position.pixels + event.scrollDelta.dy).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (target == position.pixels) return;
    GestureBinding.instance.pointerSignalResolver.register(event, (
      PointerSignalEvent resolved,
    ) {
      final activePosition = _primaryScrollPosition;
      if (!mounted || activePosition == null) return;
      activePosition.pointerScroll(
        (resolved as PointerScrollEvent).scrollDelta.dy,
      );
    });
  }

  Widget _wrapWithScrollbar(
    BuildContext context,
    SuperListViewConfig config,
    Widget child,
  ) {
    final scrollAxis = config.wrap ? Axis.vertical : config.axis;
    Widget scrollView = wrapWithConfiguredScrollbar(
      context: context,
      scrollbarKey: ValueKey('super-list-scrollbar-${widget.id}'),
      controller: _scrollController,
      scrollAxis: scrollAxis,
      showScrollbar: config.showScrollbar,
      scrollbarStyle: config.scrollbarStyle,
      child: child,
    );
    if (scrollAxis == Axis.horizontal) {
      scrollView = Listener(
        onPointerSignal: _handleHorizontalPointerSignal,
        child: scrollView,
      );
    }
    return scrollView;
  }

  /// Converts an offset relative to the viewport stack into content
  /// coordinates, which do not change while scrolling.
  Offset _toContentOffset(Offset viewportOffset) {
    final position = _primaryScrollPosition;
    if (position == null || !position.hasPixels) return viewportOffset;
    return position.axis == Axis.vertical
        ? viewportOffset.translate(0, position.pixels)
        : viewportOffset.translate(position.pixels, 0);
  }

  Offset? _contentOffsetOf(RenderBox box) {
    final local = SlidingIndicatorScope.offsetWithin(
      box,
      _viewportStackKey.currentState?.activeRenderBox,
    );
    return local == null ? null : _toContentOffset(local);
  }

  /// Rectangle de la ligne [visualIndex] dans le repère du contenu, si elle est
  /// mise en page.
  Rect? _measuredItemRect(int visualIndex) {
    if (visualIndex < 0 || visualIndex >= _visibleSourceIndices.length) {
      return null;
    }
    final sourceIndex = _visibleSourceIndices[visualIndex];
    final rowBox = _rowBoxKeys[sourceIndex]?.currentState?.activeRenderBox;
    if (rowBox == null) return null;
    final contentOffset = _contentOffsetOf(rowBox);
    return contentOffset == null ? null : contentOffset & rowBox.size;
  }

  Rect? _computeItemRect(
    int? targetIndex,
    SuperListViewConfig config,
    Size viewport,
  ) {
    if (targetIndex == null || targetIndex < 0) return null;
    final measured = _measuredItemRect(targetIndex);
    if (measured != null) return measured;
    if (config.wrap) {
      return Rect.fromLTWH(0, 0, config.itemWidth, config.itemExtent);
    }
    final step = config.itemExtent + config.spacing;
    if (config.axis == Axis.vertical) {
      return Rect.fromLTWH(
        0,
        targetIndex * step,
        viewport.width,
        config.itemExtent,
      );
    }
    return Rect.fromLTWH(
      targetIndex * step,
      0,
      config.itemExtent,
      viewport.height,
    );
  }

  Widget _buildSelectionIndicator(
    BuildContext context,
    ContainerStyle currentRowStyle,
    int index,
  ) {
    final styles = resolveRowIndicatorStyle(
      context,
      currentRowStyle,
      isHover: false,
      fallbackRadius: 4,
      fallbackSelectedBorder: true,
    );
    return Padding(
      padding: styles.resolved.outerMargin,
      child: SuperContainer(
        key: ValueKey('super-list-selection-indicator-${widget.id}-$index'),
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
    int index,
  ) {
    final styles = resolveRowIndicatorStyle(
      context,
      currentRowStyle,
      isHover: true,
      fallbackRadius: 4,
    );
    return Padding(
      padding: styles.resolved.outerMargin,
      child: SuperContainer(
        key: ValueKey('super-list-hover-indicator-${widget.id}-$index'),
        style: styles.effective,
        fallbackColor: Colors.transparent,
        borderColor: Colors.transparent,
        child: const SizedBox.expand(),
      ),
    );
  }

  void _select(int index) {
    final source = _source;
    if (source == null) return;
    _selection?.select(source.parents, index);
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
      // Le fichier a changé hors de la liste : oublie une ligne disparue.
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
      // Les saisies en attente visent les indices actuels : les enregistrer
      // d'abord.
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
    final template = _template;
    return _change((store, binding) async {
      final initialItem = await RepositoryArrayCreationService.buildNewRow(
        store: store,
        repositoryId: binding.repositoryId!,
        arrayTemplatePath: template ?? binding.path,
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
      if (mounted && _source?.binding == binding) _select(count - 1);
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
      final template = _template;
      if (template != null) {
        store
            .bindingOf(binding.repositoryId!)
            .removed(template, _source!.parents, index);
      }
      return count;
    });
  }

  Future<void> _edit(ValueNotifier<SuperListViewConfig> configuration) =>
      runComponentEditorTransaction<SuperListViewConfig>(
        context: context,
        configuration: configuration,
        onConfigChanged: widget.onConfigChanged,
        showEditor: (initial) =>
            showSuperListViewEditor(context: context, config: initial),
      );

  SlotSizeConstraints _initialItemSize(SuperListViewConfig config) {
    if (config.itemSize case final dimensions?) return dimensions;
    final automatic =
        config.wrap && config.wrapSizing == ListWrapSizing.automatic;
    return SlotSizeConstraints(
      preferredWidth:
          automatic || (!config.wrap && config.axis == Axis.vertical)
          ? null
          : SlotDimension(
              config.wrap ? config.itemWidth : config.itemExtent,
              SlotSizeUnit.pixels,
            ),
      preferredHeight:
          automatic || (!config.wrap && config.axis == Axis.horizontal)
          ? null
          : SlotDimension(config.itemExtent, SlotSizeUnit.pixels),
    );
  }

  Size _parentLayoutSize(Size fallback) {
    final parent = context
        .findAncestorStateOfType<SuperLayoutState>()
        ?.context
        .findRenderObject();
    if (parent is! RenderBox) return fallback;
    final bounds = parent.constraints.biggest;
    return Size(
      bounds.width.isFinite ? bounds.width : fallback.width,
      bounds.height.isFinite ? bounds.height : fallback.height,
    );
  }

  SlotSizeDimensionDelegate _buildItemSizeDelegate(
    BuildContext target,
    ValueNotifier<SuperListViewConfig> configuration,
    Size viewport,
  ) {
    final initial = configuration.value.itemSize;
    return SlotSizeDimensionDelegate(
      context: context,
      slot: BuilderSlot(
        id: widget.id,
        label: 'Iterable Content',
        builder: (_) => const SizedBox(),
      ),
      saved: _initialItemSize(configuration.value),
      legacy: null,
      changes: configuration,
      measure: () {
        if (!target.mounted) return null;
        final box = target.findRenderObject();
        if (box is! RenderBox || !box.hasSize) return null;
        return (
          layout: _parentLayoutSize(viewport),
          zone: Offset.zero & viewport,
          slot: Offset.zero & box.size,
        );
      },
      onApply: (dimensions, _) {
        configuration.value = configuration.value.copyWith(
          itemSize: dimensions,
        );
        widget.onConfigChanged?.call(configuration.value);
      },
      onRestore: () {
        configuration.value = configuration.value.copyWith(
          itemSize: initial,
          clearItemSize: initial == null,
        );
        widget.onConfigChanged?.call(configuration.value);
      },
    );
  }

  Future<void> _editItemSize(
    BuildContext target,
    ValueNotifier<SuperListViewConfig> configuration,
    Size viewport,
  ) async {
    final initial = configuration.value.itemSize;
    await showSlotSizeEditor(
      context: context,
      target: target,
      slot: BuilderSlot(
        id: widget.id,
        label: 'Iterable Content',
        builder: (_) => const SizedBox(),
      ),
      saved: _initialItemSize(configuration.value),
      legacy: null,
      changes: configuration,
      measure: () {
        if (!target.mounted) return null;
        final box = target.findRenderObject();
        if (box is! RenderBox || !box.hasSize) return null;
        return (
          layout: _parentLayoutSize(viewport),
          zone: Offset.zero & viewport,
          slot: Offset.zero & box.size,
        );
      },
      onApply: (dimensions, _) {
        configuration.value = configuration.value.copyWith(
          itemSize: dimensions,
        );
        widget.onConfigChanged?.call(configuration.value);
      },
      onRestore: () {
        configuration.value = configuration.value.copyWith(
          itemSize: initial,
          clearItemSize: initial == null,
        );
        widget.onConfigChanged?.call(configuration.value);
      },
    );
  }

  Widget _row(
    BuildContext listContext,
    ValueNotifier<SuperLayoutConfig> layout,
    ValueNotifier<ContainerStyle> style,
    ValueNotifier<SuperListViewConfig> configuration,
    SuperListViewConfig config,
    JsonListScope? scope,
    int visualIndex,
    int? sourceIndex,
    Size viewport, {
    required bool editing,
    required bool animateIndicators,
  }) {
    final editController = StyleEditScope.controllerOf(listContext);
    final canEditList = editController?.value ?? true;
    final isSelectedRow = sourceIndex != null && _isSelected(sourceIndex);
    final rowEditable =
        canEditList &&
        (sourceIndex == null || visualIndex == 0 || isSelectedRow);
    final natural =
        config.itemSize != null ||
        (config.wrap && config.wrapSizing == ListWrapSizing.automatic);
    final dimensions = _initialItemSize(config);
    final content = ValueListenableBuilder<SuperLayoutConfig>(
      valueListenable: layout,
      builder: (context, value, _) => ValueListenableBuilder<ContainerStyle>(
        valueListenable: style,
        builder: (context, rowStyle, _) => IterableContent(
          id: effectiveItemId,
          label: 'Iterable Content',
          slots: widget.slots,
          config: value,
          style: rowStyle,
          editable: rowEditable,
          bindLayoutToRegistry: false,
          resolveSelectionAndHover:
              !animateIndicators ||
              (rowStyle.states?.selected?.properties.contains(
                        SurfaceStyleProperty.background,
                      ) !=
                      true &&
                  rowStyle.states?.hover?.properties.contains(
                        SurfaceStyleProperty.background,
                      ) !=
                      true),
          shrinkWrap: natural,
          sizeConstraints: dimensions,
          underlay: animateIndicators && sourceIndex != null
              ? SlidingIndicatorUnderlay(
                  hover: _buildHoverIndicator(context, rowStyle, sourceIndex),
                  selection: _buildSelectionIndicator(
                    context,
                    rowStyle,
                    sourceIndex,
                  ),
                )
              : null,
          onEditSize: rowEditable
              ? () => _editItemSize(context, configuration, viewport)
              : null,
          dimensionDelegateBuilder: rowEditable
              ? () => _buildItemSizeDelegate(context, configuration, viewport)
              : null,
          onChanged: (next) => layout.value = next,
          onStyleChanged: (next) => style.value = next,
        ),
      ),
    );
    final sizedRow = natural && config.allowRemove
        ? ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: kMinInteractiveDimension,
              minHeight: kMinInteractiveDimension,
            ),
            child: content,
          )
        : content;
    final keyedRow = sourceIndex == null
        ? sizedRow
        : KeyedSubtree(
            key: _rowContentKeys.putIfAbsent(sourceIndex, GlobalKey.new),
            child: sizedRow,
          );
    final row = editController != null
        ? StyleEditScope(
            controller: rowEditable ? editController : _inertEditMode,
            child: keyedRow,
          )
        : (rowEditable
              ? keyedRow
              : StyleEditScope(controller: _inertEditMode, child: keyedRow));
    final vertical = config.axis == Axis.vertical;
    final basis = dimensions.percentBasis == SlotPercentBasis.layout
        ? _parentLayoutSize(viewport)
        : viewport;
    double? resolve(SlotDimension? value, double extent) =>
        value?.resolve(extent);
    (double, double, double?) bounds(
      SlotDimension? minimum,
      SlotDimension? maximum,
      SlotDimension? preferred,
      double available,
      double limit,
    ) {
      final min = (resolve(minimum, available) ?? 0).clamp(0.0, limit);
      final max = (resolve(maximum, available) ?? limit).clamp(min, limit);
      final size = resolve(preferred, available)?.clamp(min, max);
      return (min, max, size);
    }

    final (minWidth, maxWidth, width) = bounds(
      dimensions.minWidth,
      dimensions.maxWidth,
      dimensions.preferredWidth,
      basis.width,
      !config.wrap && config.axis == Axis.horizontal
          ? double.infinity
          : viewport.width,
    );
    final (minHeight, maxHeight, height) = bounds(
      dimensions.minHeight,
      dimensions.maxHeight,
      dimensions.preferredHeight,
      basis.height,
      !config.wrap && config.axis == Axis.horizontal
          ? viewport.height
          : double.infinity,
    );
    final item = Padding(
      key: ValueKey('super-list-row-${widget.id}-${sourceIndex ?? 'template'}'),
      padding: config.wrap || config.itemSize != null
          ? EdgeInsets.zero
          : vertical
          ? EdgeInsets.only(bottom: config.spacing)
          : EdgeInsets.only(right: config.spacing),
      child: JsonListScope(
        selected: sourceIndex != null && _isSelected(sourceIndex),
        repositoryId: _source?.binding?.repositoryId ?? scope?.repositoryId,
        indices: [...?(_source?.rowBase ?? scope?.indices), sourceIndex ?? 0],
        arrayTemplate: _template,
        placeholder: sourceIndex == null || (scope?.placeholder ?? false),
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            if (sourceIndex != null &&
                _isSelected(sourceIndex) &&
                style.value.states?.hasSelected != true)
              Positioned.fill(
                key: ValueKey('super-list-selected-${widget.id}-$sourceIndex'),
                child: IgnorePointer(
                  child: animateIndicators
                      ? const SizedBox.shrink()
                      : DecoratedBox(
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.primary
                                .withValues(alpha: .12),
                            border: Border.all(
                              color: Theme.of(context).colorScheme.primary
                                  .withValues(alpha: .6),
                            ),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                ),
              ),
            // A Listener leaves the row's fields and buttons interactive.
            if (sourceIndex == null || (scope?.placeholder ?? false))
              row
            else
              MouseRegion(
                opaque: false,
                onEnter: (_) => _setHoveredRow(visualIndex),
                onExit: (_) {
                  if (_hoveredRowNotifier.value == visualIndex) {
                    _setHoveredRow(null);
                  }
                },
                child: _RowMeasureSubtree(
                  key: _rowBoxKeys.putIfAbsent(
                    sourceIndex,
                    GlobalKey<_RowMeasureSubtreeState>.new,
                  ),
                  child: Builder(
                    builder: (rowContext) => Listener(
                      behavior: HitTestBehavior.opaque,
                      onPointerDown: (event) {
                        final wasEditable = rowEditable;
                        final previousIndex = _selectedRowIndex;
                        _select(sourceIndex);
                        if (!editing && event.buttons == kPrimaryButton) {
                          final data = <String, Object?>{
                            'index': sourceIndex,
                            'previousIndex': ?previousIndex,
                          };
                          unawaited(
                            BehaviorDispatcher.dispatch(
                              listContext,
                              componentId: widget.id,
                              componentType: 'listView',
                              event: BehaviorEvent.onSelected,
                              behaviors: widget.behaviours,
                              data: data,
                            ),
                          );
                          unawaited(
                            BehaviorDispatcher.dispatch(
                              rowContext,
                              componentId: effectiveItemId,
                              componentType: 'iterableContent',
                              event: BehaviorEvent.onSelected,
                              data: data,
                            ),
                          );
                        }
                        if (editing &&
                            !wasEditable &&
                            event.buttons == kSecondaryMouseButton) {
                          final pos = event.position;
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (!mounted) return;
                            final rowCtx =
                                _rowBoxKeys[sourceIndex]?.currentContext;
                            if (rowCtx != null && rowCtx.mounted) {
                              EditorSlotState.openMenuFromContext(rowCtx, pos);
                            }
                          });
                        }
                      },
                      child: row,
                    ),
                  ),
                ),
              ),
            if (sourceIndex != null &&
                config.allowRemove &&
                !_collectionReadOnly)
              Positioned(
                top: 0,
                right: 0,
                child: IconButton(
                  key: ValueKey('super-list-remove-${widget.id}-$sourceIndex'),
                  tooltip: 'Supprimer l’élément',
                  visualDensity: VisualDensity.compact,
                  iconSize: 18,
                  onPressed: _busy ? null : () => _remove(sourceIndex),
                  icon: const Icon(Icons.delete_outline),
                ),
              ),
          ],
        ),
      ),
    );
    final rowWidth =
        width ??
        (!config.wrap && config.axis == Axis.vertical ? maxWidth : null);
    final rowHeight =
        height ??
        (!config.wrap && config.axis == Axis.horizontal ? maxHeight : null);
    final effectiveBoundedRowHeight =
        rowHeight ?? (maxHeight.isFinite ? maxHeight : null);
    final sized = ConstrainedBox(
      constraints: BoxConstraints(
        minWidth: minWidth,
        maxWidth: maxWidth.isFinite
            ? maxWidth
            : (width ?? viewport.width).clamp(minWidth, double.infinity),
        minHeight: minHeight,
        maxHeight: maxHeight,
      ),
      child: SizedBox(
        width: rowWidth,
        height: rowHeight,
        child: Padding(
          padding: dimensions.contentPadding,
          child: BoundedRowTemplateScope(
            rowHeight: effectiveBoundedRowHeight,
            child: SlotContentFitScope(
              fitWidth: rowWidth == null,
              fitHeight: rowHeight == null,
              child: Column(
                mainAxisSize: rowHeight == null
                    ? MainAxisSize.min
                    : MainAxisSize.max,
                crossAxisAlignment: rowWidth != null
                    ? CrossAxisAlignment.stretch
                    : CrossAxisAlignment.start,
                children: [
                  Flexible(
                    fit: natural && rowHeight == null
                        ? FlexFit.loose
                        : FlexFit.tight,
                    child: item,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return config.itemSize == null || config.wrap
        ? sized
        : Align(
            alignment: Alignment.topLeft,
            widthFactor: 1,
            heightFactor: 1,
            child: Padding(
              padding: vertical
                  ? EdgeInsets.only(bottom: config.spacing)
                  : EdgeInsets.only(right: config.spacing),
              child: sized,
            ),
          );
  }

  Widget _message(String text, {bool error = false}) {
    VibeDebugCapture.syncComponentDiagnostic(
      componentId: widget.id,
      sourceKey: 'super-list.error',
      active: error,
      category: DebugErrorCategory.binding,
      severity: _error != null ? DebugSeverity.error : DebugSeverity.warning,
      message: error ? text : null,
      source: 'SuperListView.binding',
      visibleInUi: true,
    );
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Text(
        text,
        key: ValueKey('super-list-message-${widget.id}'),
        style: error
            ? TextStyle(color: Theme.of(context).colorScheme.error)
            : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = SuperApp.maybeOf(context);
    final registry = app?.registry;
    final rowId = effectiveItemId;
    final configuration =
        registry?.listController(widget.id, fallback: widget.config) ??
        _localConfig;
    final layout =
        registry?.layoutController(widget.id, fallback: widget.template) ??
        _localLayout;
    final style = resolveRowStyleController(
      context,
      app: app,
      componentId: widget.id,
      rowId: rowId,
      fallback: widget.templateStyle,
      localStyle: _localStyle,
    );
    final scope = JsonListScope.maybeOf(context);
    final store = JsonRepositoryScope.maybeOf(context);
    final appearance = AppearanceScope.of(context);
    final behaviors = widget.behaviours ?? appearance.behaviorsFor(widget.id);
    final editing = StyleEditScope.controllerOf(context)?.value ?? false;

    return ValueListenableBuilder<SuperListViewConfig>(
      valueListenable: configuration,
      builder: (context, config, _) {
        final placeholder = scope?.placeholder ?? false;
        _configPath = config.binding?.path;
        if (!placeholder) {
          _observe(resolveJsonArraySource(config.binding, scope, store), store);
        }
        final items = placeholder ? null : _items;
        if (items != null) {
          final maxLen = items.length;
          _rowBoxKeys.removeWhere((k, _) => k >= maxLen);
          _rowContentKeys.removeWhere((k, _) => k >= maxLen);
        }
        _visibleSourceIndices = _transformController.resolveVisibleIndices(
          context: context,
          componentId: widget.id,
          componentType: 'listView',
          items: items,
          source: _source,
          arrayTemplate: _template,
          behaviors: behaviors,
          appearance: appearance,
          store: store,
          parentScope: scope,
          editing: editing,
        );
        final message = placeholder
            ? null
            : config.binding == null
            ? 'Liste non liée : choisissez un tableau dans les réglages.'
            : _error ??
                  (_source?.unselected == true
                      ? 'Aucune ligne sélectionnée.'
                      : items != null &&
                            (items.isEmpty || _visibleSourceIndices.isEmpty) &&
                            !_loading
                      ? config.emptyText
                      : null);
        // Sans donnée, la ligne de gabarit reste modifiable dans le designer.
        final template =
            (items == null || items.isEmpty) && (editing || placeholder);
        final count = template ? 1 : _visibleSourceIndices.length;
        final add =
            !placeholder &&
            config.allowAdd &&
            _source?.binding != null &&
            !_collectionReadOnly &&
            _error == null;
        final vertical = config.wrap || config.axis == Axis.vertical;
        final isSliver = SliverSlotScope.isSliver(context);

        Key itemKeyFor(int visualIndex) => visualIndex == count
            ? ValueKey('super-list-add-item-${widget.id}')
            : ValueKey(
                'super-list-item-${widget.id}-${template ? 'template' : _visibleSourceIndices[visualIndex]}',
              );

        int? findChildIndex(Key key) {
          if (key is! ValueKey<String>) return null;
          final value = key.value;
          if (add && value == 'super-list-add-item-${widget.id}') {
            return count;
          }
          final prefix = 'super-list-item-${widget.id}-';
          if (!value.startsWith(prefix)) return null;
          final suffix = value.substring(prefix.length);
          if (template) return suffix == 'template' ? 0 : null;
          final src = int.tryParse(suffix);
          if (src == null) return null;
          final idx = _visibleSourceIndices.indexOf(src);
          return idx >= 0 ? idx : null;
        }

        Widget buildItem(
          BuildContext context,
          int visualIndex,
          Size viewport,
        ) => SliverSlotScope(
          key: itemKeyFor(visualIndex),
          enabled: false,
          child: visualIndex == count
              ? Align(
                  widthFactor: config.wrap ? 1 : null,
                  heightFactor: config.wrap ? 1 : null,
                  alignment: vertical ? Alignment.centerLeft : Alignment.center,
                  child: TextButton.icon(
                    key: ValueKey('super-list-add-${widget.id}'),
                    onPressed: _busy ? null : _add,
                    icon: const Icon(Icons.add),
                    label: const Text('Ajouter'),
                  ),
                )
              : _row(
                  context,
                  layout,
                  style,
                  configuration,
                  config,
                  scope,
                  visualIndex,
                  template ? null : _visibleSourceIndices[visualIndex],
                  viewport,
                  editing: editing,
                  animateIndicators:
                      config.animateSelectionAndHover && !isSliver && !template,
                ),
        );

        final error = _error != null || config.binding == null;

        return EditorSlot(
          id: widget.id,
          exportConfig: () =>
              configuration.value.copyWith(template: layout.value),
          behaviors: widget.behaviours,
          eventComponentType: 'listView',
          readValue: () => _items ?? const [],
          label: 'Liste',
          menuType: 'ListView',
          scrollable: config.showScrollbar,
          menuTooltip: () => formatSuperListViewTooltip(
            title: editorComponentLabelOf(context)?.label ?? 'Liste',
            config: config,
          ),
          onEdit: () => _edit(configuration),
          child: isSliver
              ? SliverLayoutBuilder(
                  builder: (context, sliverConstraints) {
                    final scrollAxis = sliverConstraints.axis;
                    final mainExtent = sliverConstraints.viewportMainAxisExtent;
                    final crossExtent = sliverConstraints.crossAxisExtent;
                    final viewport = scrollAxis == Axis.horizontal
                        ? Size(
                            mainExtent.isFinite
                                ? mainExtent
                                : MediaQuery.sizeOf(context).width,
                            crossExtent.isFinite
                                ? crossExtent
                                : MediaQuery.sizeOf(context).height,
                          )
                        : Size(
                            crossExtent.isFinite
                                ? crossExtent
                                : MediaQuery.sizeOf(context).width,
                            mainExtent.isFinite
                                ? mainExtent
                                : MediaQuery.sizeOf(context).height,
                          );
                    Widget item(BuildContext context, int index) =>
                        buildItem(context, index, viewport);
                    final totalCount = count + (add ? 1 : 0);
                    final slivers = <Widget>[
                      if (message != null ||
                          (_error != null && config.binding != null))
                        SliverToBoxAdapter(
                          child: SliverSlotScope(
                            enabled: false,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (message != null)
                                  _message(message, error: error),
                                if (_error != null && config.binding != null)
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: TextButton.icon(
                                      onPressed: _reload,
                                      icon: const Icon(Icons.refresh),
                                      label: const Text('Recharger la liste'),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      if (totalCount > 0)
                        if (config.wrap)
                          SliverToBoxAdapter(
                            child: SliverSlotScope(
                              enabled: false,
                              child: Wrap(
                                key: ValueKey('super-list-${widget.id}'),
                                spacing: config.spacing,
                                runSpacing: config.spacing,
                                children: [
                                  for (
                                    var index = 0;
                                    index < totalCount;
                                    index++
                                  )
                                    if (index == count &&
                                        config.wrapSizing ==
                                            ListWrapSizing.fixed &&
                                        config.itemSize == null)
                                      SizedBox(
                                        width: config.itemWidth,
                                        height: config.itemExtent,
                                        child: item(context, index),
                                      )
                                    else
                                      item(context, index),
                                ],
                              ),
                            ),
                          )
                        else if (config.axis == scrollAxis)
                          config.itemSize == null
                              ? SliverFixedExtentList.builder(
                                  key: ValueKey('super-list-${widget.id}'),
                                  itemExtent:
                                      config.itemExtent + config.spacing,
                                  itemCount: totalCount,
                                  findChildIndexCallback: findChildIndex,
                                  itemBuilder: item,
                                )
                              : SliverList.builder(
                                  key: ValueKey('super-list-${widget.id}'),
                                  itemCount: totalCount,
                                  findChildIndexCallback: findChildIndex,
                                  itemBuilder: item,
                                )
                        else
                          SliverToBoxAdapter(
                            child: SliverSlotScope(
                              enabled: false,
                              child: SizedBox(
                                width: config.axis == Axis.vertical
                                    ? config.itemExtent
                                    : null,
                                height: config.axis == Axis.horizontal
                                    ? config.itemExtent
                                    : viewport.height,
                                child: ListView.builder(
                                  key: ValueKey('super-list-${widget.id}'),
                                  primary: false,
                                  scrollDirection: config.axis,
                                  itemExtent: config.itemSize == null
                                      ? config.itemExtent + config.spacing
                                      : null,
                                  itemCount: totalCount,
                                  findChildIndexCallback: findChildIndex,
                                  itemBuilder: item,
                                ),
                              ),
                            ),
                          ),
                    ];
                    if (slivers.isEmpty) {
                      return const SliverToBoxAdapter(child: SizedBox.shrink());
                    }
                    if (slivers.length == 1) return slivers.single;
                    return SliverMainAxisGroup(slivers: slivers);
                  },
                )
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final hasBoundedWidth = constraints.hasBoundedWidth;
                    final hasBoundedHeight = constraints.hasBoundedHeight;
                    final fill = vertical ? hasBoundedHeight : hasBoundedWidth;
                    final fallbackSize = _parentLayoutSize(
                      MediaQuery.sizeOf(context),
                    );
                    final viewport = Size(
                      hasBoundedWidth
                          ? constraints.maxWidth
                          : fallbackSize.width,
                      hasBoundedHeight
                          ? constraints.maxHeight
                          : fallbackSize.height,
                    );
                    Widget item(BuildContext context, int index) =>
                        buildItem(context, index, viewport);

                    final Widget rawList = config.wrap
                        ? SingleChildScrollView(
                            key: ValueKey('super-list-${widget.id}'),
                            controller: _scrollController,
                            primary: false,
                            child: Wrap(
                              spacing: config.spacing,
                              runSpacing: config.spacing,
                              children: [
                                for (
                                  var index = 0;
                                  index < count + (add ? 1 : 0);
                                  index++
                                )
                                  if (index == count &&
                                      config.wrapSizing ==
                                          ListWrapSizing.fixed &&
                                      config.itemSize == null)
                                    SizedBox(
                                      width: config.itemWidth,
                                      height: config.itemExtent,
                                      child: item(context, index),
                                    )
                                  else
                                    item(context, index),
                              ],
                            ),
                          )
                        : ListView.builder(
                            key: ValueKey('super-list-${widget.id}'),
                            controller: _scrollController,
                            primary: false,
                            shrinkWrap: !fill,
                            scrollDirection: config.axis,
                            itemExtent: config.itemSize == null
                                ? config.itemExtent + config.spacing
                                : null,
                            itemCount: count + (add ? 1 : 0),
                            findChildIndexCallback: findChildIndex,
                            itemBuilder: item,
                          );
                    final scrollableList = KeyedSubtree(
                      key: _scrollableHostKey,
                      child: _wrapWithScrollbar(context, config, rawList),
                    );
                    final Widget list = SlidingIndicatorScope(
                      hover: _hoverMotion,
                      selection: _selectionMotion,
                      contentOffsetOf: _contentOffsetOf,
                      child: _RowMeasureSubtree(
                        key: _viewportStackKey,
                        child: Stack(
                          clipBehavior: Clip.none,
                          fit: StackFit.passthrough,
                          children: [
                            if (config.animateSelectionAndHover && !template)
                              Positioned.fill(
                                child: IgnorePointer(
                                  child: ListenableBuilder(
                                    listenable: _scrollController,
                                    builder: (context, _) =>
                                        _ListIndicatorDriver(
                                          hoverMotion: _hoverMotion,
                                          selectionMotion: _selectionMotion,
                                          hoveredRowNotifier:
                                              _hoveredRowNotifier,
                                          selectedRow: _selectedVisualRowIndex,
                                          currentSelectedRow: () => mounted
                                              ? _selectedVisualRowIndex
                                              : null,
                                          measuredRect: _measuredItemRect,
                                          estimatedRect: (rowIdx) =>
                                              _computeItemRect(
                                                rowIdx,
                                                config,
                                                viewport,
                                              ),
                                        ),
                                  ),
                                ),
                              ),
                            scrollableList,
                          ],
                        ),
                      ),
                    );
                    final column = Column(
                      mainAxisSize: hasBoundedHeight
                          ? MainAxisSize.max
                          : MainAxisSize.min,
                      crossAxisAlignment: hasBoundedWidth
                          ? CrossAxisAlignment.stretch
                          : CrossAxisAlignment.start,
                      children: [
                        if (message != null) _message(message, error: error),
                        if (_error != null && config.binding != null)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                              onPressed: _reload,
                              icon: const Icon(Icons.refresh),
                              label: const Text('Recharger la liste'),
                            ),
                          ),
                        if (count > 0 || add)
                          if (hasBoundedHeight)
                            Expanded(child: list)
                          else if (vertical)
                            list
                          else
                            // Une liste horizontale a besoin d'une hauteur bornée.
                            SizedBox(height: config.itemExtent, child: list),
                      ],
                    );
                    return hasBoundedWidth
                        ? column
                        : SizedBox(width: viewport.width, child: column);
                  },
                ),
        );
      },
    );
  }
}

class _RowMeasureSubtree extends StatefulWidget {
  const _RowMeasureSubtree({required this.child, super.key});

  final Widget child;

  @override
  State<_RowMeasureSubtree> createState() => _RowMeasureSubtreeState();
}

class _RowMeasureSubtreeState extends State<_RowMeasureSubtree> {
  bool _active = true;

  RenderBox? get activeRenderBox {
    if (!mounted || !_active) return null;
    final ro = context.findRenderObject();
    return ro is RenderBox && ro.attached && ro.hasSize ? ro : null;
  }

  @override
  void activate() {
    super.activate();
    _active = true;
  }

  @override
  void deactivate() {
    _active = false;
    super.deactivate();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Pilote les indicateurs glissants de la liste : positionne les animations
/// sur la ligne sélectionnée et sur la ligne survolée. Les lignes peignent
/// ensuite l'indicateur dans leur propre surface.
class _ListIndicatorDriver extends StatelessWidget {
  const _ListIndicatorDriver({
    required this.hoverMotion,
    required this.selectionMotion,
    required this.hoveredRowNotifier,
    required this.selectedRow,
    required this.currentSelectedRow,
    required this.measuredRect,
    required this.estimatedRect,
  });

  final SlidingIndicatorMotion hoverMotion;
  final SlidingIndicatorMotion selectionMotion;
  final ValueNotifier<int?> hoveredRowNotifier;
  final int? selectedRow;
  final int? Function() currentSelectedRow;
  final Rect? Function(int index) measuredRect;
  final Rect? Function(int index) estimatedRect;

  void _track(
    SlidingIndicatorMotion motion,
    int? row,
    int? Function() currentRow,
  ) {
    if (row == null) {
      motion.show(null);
      return;
    }
    final measured = measuredRect(row);
    motion.show(measured ?? estimatedRect(row));
    if (measured != null) return;
    // A row built in this frame is measured once laid out.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (currentRow() != row) return;
      final rect = measuredRect(row);
      if (rect != null) motion.show(rect);
    });
  }

  @override
  Widget build(BuildContext context) {
    _track(selectionMotion, selectedRow, currentSelectedRow);
    return ValueListenableBuilder<int?>(
      valueListenable: hoveredRowNotifier,
      builder: (context, hoveredRow, _) {
        _track(hoverMotion, hoveredRow, () => hoveredRowNotifier.value);
        return const SizedBox.shrink();
      },
    );
  }
}
