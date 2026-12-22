/// Composant de barre d'onglets et vues associées ([SuperTab]).
///
/// Fonctionne en mode statique (zones `tab_0`, `tab_1`, ...) ou dynamique lié à un tableau JSON via [JsonListScope].
library;

import 'dart:async' show unawaited;
import 'package:super_container_layout/services/platform/platform_io.dart';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

import '../../theme/theme_color.dart';

import 'super_component.dart';

import '../../models/behaviours/behavior_event.dart';
import '../../models/component_tag_filter.dart';
import '../../models/json_text_binding.dart';
import '../../models/native_component_config.dart';
import '../../models/registry.dart';
import '../../models/super_action_config.dart';
import '../../models/super_tab_config.dart';
import '../../services/behaviors/behavior_dispatcher.dart';
import '../../services/diagnostics/debug_entry.dart';
import '../../services/inspection/vibe_debug_capture.dart';
import '../../services/inspection/vibe_mounted_slot_index.dart';
import '../../services/repositories/json_list_scope.dart';
import '../../services/repositories/json_repository_binding.dart';
import '../../services/repositories/json_repository_scope.dart';
import '../../services/repositories/json_repository_store.dart';
import '../../services/repositories/json_text_controller_binding.dart';
import '../../services/repositories/repository_array_creation.dart';
import '../../super_app.dart';
import '../../theme/appearance.dart';
import '../../theme/container_style.dart';
import '../appearance/appearance_scope.dart';
import '../editing/ai/vibe_scope_helpers.dart';
import '../editing/ai/vibe_work_highlight.dart';
import '../editing/components/native_component_editor.dart';
import '../editing/components/super_tab_editor.dart';
import '../editing/slots/editor_slot.dart';
import '../surfaces/styled_surface.dart';
import 'component_common.dart';
import 'json_collection_common.dart';
import 'super_action.dart';
import 'super_layout/slot_implementation.dart';

/// Composant spécifique d'onglets (`TabBar` + `TabBarView`) dont les onglets
/// sont pilotés par des composants [SuperAction] et qui supporte deux modes :
/// - [SuperTabMode.static] : onglets fixes dans la zone `'tabs'`, chacun avec
///   sa propre zone de contenu `'content:<tabSlotId>'` ;
/// - [SuperTabMode.dynamic] : onglets générés dynamiquement depuis un tableau
///   JSON de repository, partageant un onglet gabarit (`'tabs'`) et une zone
///   de contenu gabarit (`'content'`) sous un [JsonListScope].
class SuperTab extends SuperStatefulComponent<SuperTabConfig?> {
  const SuperTab({
    this.id = 'root-tab',
    this.label = 'Onglets',
    this.tab,
    this.tabs = const [],
    this.tabViews = const {},
    this.children = const [],
    this.slots = const [],
    this.config,
    this.onTabSelected,
    this.onConfigChanged,
    super.behaviours,
    super.key,
  });

  @override
  final String id;
  final String label;

  /// Raccourci pour un premier onglet [SuperAction].
  final SuperAction? tab;

  /// Liste d'onglets [SuperAction] fournis en code.
  final List<SuperAction> tabs;

  /// Contenus fournis en code par identifiant d'onglet (`tab.id`).
  final Map<String, List<Widget>> tabViews;

  /// Contenus fournis en code par position d'onglet (`children[i]` pour le
  /// `i`-ème onglet). En mode dynamique, utilisés comme contenu gabarit.
  final List<Widget> children;

  /// Catalogue additionnel de slots disponibles dans ce composant.
  final List<SlotImplementation> slots;

  /// Configuration initiale avant celle persistée dans l'apparence.
  @override
  final SuperTabConfig? config;

  /// Appelé lorsqu'un onglet est sélectionné.
  final ValueChanged<int>? onTabSelected;

  /// Appelé lorsque la configuration est modifiée via la boîte de dialogue.
  final ValueChanged<SuperTabConfig>? onConfigChanged;

  List<SuperAction> get _allTabs => [?tab, ...tabs];

  SuperTabConfig get _initialConfig {
    if (config != null) return config!;
    final allTabs = _allTabs;
    final placements = <String, List<String>>{
      if (allTabs.isNotEmpty)
        SuperTabConfig.tabsZone: [for (final item in allTabs) item.id],
    };
    for (var i = 0; i < allTabs.length; i++) {
      final tabId = allTabs[i].id;
      final contentZone = SuperTabConfig.contentZoneFor(tabId);
      final ids = <String>[
        if (i < children.length) 'tab-child:$i',
        if (tabViews[tabId] case final list?)
          for (var j = 0; j < list.length; j++) 'tab-view:$tabId:$j',
      ];
      if (ids.isNotEmpty) {
        placements[contentZone] = ids;
      }
    }
    return SuperTabConfig(placements: placements);
  }

  @override
  State<SuperTab> createState() => _SuperTabState();
}

class _SuperTabState extends State<SuperTab> with TickerProviderStateMixin {
  late final ValueNotifier<SuperTabConfig> _localConfig = ValueNotifier(
    widget._initialConfig,
  );
  late final TextEditingController _staticBindingText = TextEditingController(
    text: '${widget._initialConfig.initialIndex}',
  );

  TabController? _tabController;
  SuperTabConfig? _previewConfig;
  late int _selectedIndex = widget._initialConfig.initialIndex;
  int _lastValidIndex = 0;

  // Liaison repository en mode statique (index actif)
  JsonTextControllerBinding? _staticBinding;
  JsonTextBinding? _requestedStaticBinding;
  JsonRepositoryStore? _requestedStaticStore;
  String? _requestedStaticResolveError;
  bool _requestedStaticPlaceholder = false;
  int _staticBindingGeneration = 0;
  String? _staticBindingError;
  List<JsonArrayBinding> _staticSelections = const [];
  Future<void>? _pendingStaticFlush;
  bool _syncingFromStaticBinding = false;

  // Liaison repository en mode dynamique (tableau JSON)
  JsonRepositoryStore? _dynamicStore;
  ResolvedJsonArraySource? _dynamicSource;
  String? _dynamicConfigPath;
  JsonArrayBinding? _dynamicSelection;
  List<JsonArrayBinding> _dynamicListened = const [];
  List<Object?>? _dynamicItems;
  String? _dynamicError;
  bool _dynamicLoading = false;
  bool _dynamicBusy = false;
  int _dynamicGeneration = 0;
  int _lastHandledHighlightRevision = -1;
  SuperTabConfig? _lastObservedConfig;
  int? _pendingAutoTabIndex;
  bool _autoTabSwitchScheduled = false;
  final Object _vibeTabToken = Object();
  int? _inspectionOverrideIndex;

  @override
  void initState() {
    super.initState();
    _lastValidIndex = _selectedIndex;
    _registerMountedTab();
    VibeWorkHighlightController.instance.addListener(
      _onVibeWorkHighlightChanged,
    );
  }

  @override
  void didUpdateWidget(SuperTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.id != widget.id) {
      _localConfig.value = widget._initialConfig;
      _selectedIndex = widget._initialConfig.initialIndex;
      _lastValidIndex = _selectedIndex;
      _lastObservedConfig = null;
      _pendingAutoTabIndex = null;
      _inspectionOverrideIndex = null;
      _disposeStaticBinding();
      _disposeDynamicBinding();
      _registerMountedTab();
    }
  }

  @override
  void dispose() {
    VibeMountedSlotIndex.instance.unregisterTab(_vibeTabToken);
    VibeDebugCapture.clearComponentDiagnostics(widget.id);
    VibeWorkHighlightController.instance.removeListener(
      _onVibeWorkHighlightChanged,
    );
    _tabController?.removeListener(_handleTabControllerTick);
    _tabController?.dispose();
    _disposeStaticBinding();
    _disposeDynamicBinding();
    _staticBindingText.dispose();
    _localConfig.dispose();
    super.dispose();
  }

  void _registerMountedTab() {
    VibeMountedSlotIndex.instance.registerTab(
      VibeMountedTabEntry(
        token: _vibeTabToken,
        componentId: widget.id,
        tabContext: () => mounted ? context : null,
        readSnapshot: _readMountedTabSnapshot,
        selectTab: _selectTabForInspection,
        restoreTab: _restoreTabAfterInspection,
      ),
    );
  }

  static String _extractDynamicTabLabel(
    Object? rawItem,
    String baseLabel,
    int index,
  ) {
    if (rawItem is Map) {
      for (final key in const <String>[
        'label',
        'title',
        'name',
        'nom',
        'titre',
      ]) {
        final value = rawItem[key];
        if (value is String && value.trim().isNotEmpty) {
          return value.trim();
        }
      }
    }
    return '$baseLabel #${index + 1}';
  }

  VibeMountedTabSnapshot? _readMountedTabSnapshot() {
    if (!mounted) return null;
    final registry = context
        .getInheritedWidgetOfExactType<SuperAppScope>()
        ?.app
        .registry;
    final config =
        _previewConfig ??
        registry
            ?.tabController(widget.id, fallback: widget._initialConfig)
            .value ??
        _localConfig.value;
    if (config.mode == SuperTabMode.dynamic) {
      final items = _dynamicItems;
      final count = items?.length ?? 0;
      final templateId = config.tabSlotIds.firstOrNull ?? 'tab';
      final baseLabel = config.tabSlotIds.isNotEmpty
          ? _resolveTabLabel(config.tabSlotIds.first, config, registry)
          : 'Onglet';
      final selectedFromStore = _dynamicSource == null
          ? null
          : _dynamicSelection?.indexFor(_dynamicSource!.parents);
      final active = count == 0
          ? 0
          : (_inspectionOverrideIndex ?? selectedFromStore ?? _selectedIndex)
                .clamp(0, count - 1);
      return VibeMountedTabSnapshot(
        componentId: widget.id,
        isDynamic: true,
        activeIndex: active,
        tabs: [
          for (var i = 0; i < count; i++)
            VibeMountedTabItem(
              index: i,
              tabId: '$templateId[$i]',
              label: _extractDynamicTabLabel(items![i], baseLabel, i),
              contentZone: SuperTabConfig.dynamicContentZone,
            ),
        ],
      );
    }
    final tabIds = config.tabSlotIds;
    final active = tabIds.isEmpty
        ? 0
        : (_inspectionOverrideIndex ?? _selectedIndex).clamp(
            0,
            tabIds.length - 1,
          );
    return VibeMountedTabSnapshot(
      componentId: widget.id,
      isDynamic: false,
      activeIndex: active,
      tabs: [
        for (final (i, tabId) in tabIds.indexed)
          VibeMountedTabItem(
            index: i,
            tabId: tabId,
            label: _resolveTabLabel(tabId, config, registry),
            contentZone: SuperTabConfig.contentZoneFor(tabId),
          ),
      ],
    );
  }

  void _replaceTabControllerImmediate(int length, int targetIndex) {
    final safeLength = length < 0 ? 0 : length;
    final clamped = safeLength == 0 ? 0 : targetIndex.clamp(0, safeLength - 1);
    _tabController?.removeListener(_handleTabControllerTick);
    _tabController?.dispose();
    _tabController = safeLength > 0
        ? (TabController(
            length: safeLength,
            initialIndex: clamped,
            animationDuration: Duration.zero,
            vsync: this,
          )..addListener(_handleTabControllerTick))
        : null;
  }

  bool _selectTabForInspection(int targetIndex) {
    final snap = _readMountedTabSnapshot();
    if (snap == null || targetIndex < 0 || targetIndex >= snap.tabCount) {
      return false;
    }
    setState(() {
      _inspectionOverrideIndex = targetIndex;
      _selectedIndex = targetIndex;
      _lastValidIndex = targetIndex;
      _replaceTabControllerImmediate(snap.tabCount, targetIndex);
    });
    return true;
  }

  void _restoreTabAfterInspection(int initialIndex) {
    if (!mounted) return;
    final snap = _readMountedTabSnapshot();
    final maxCount = snap?.tabCount ?? (_tabController?.length ?? 0);
    final clamped = maxCount > 0
        ? initialIndex.clamp(0, maxCount - 1)
        : (initialIndex < 0 ? 0 : initialIndex);
    setState(() {
      _inspectionOverrideIndex = null;
      _selectedIndex = clamped;
      _lastValidIndex = clamped;
      _tabController?.removeListener(_handleTabControllerTick);
      _tabController?.dispose();
      _tabController = maxCount > 0
          ? (TabController(length: maxCount, initialIndex: clamped, vsync: this)
              ..addListener(_handleTabControllerTick))
          : null;
    });
  }

  bool _subtreeContainsTarget(
    List<String> rootIds,
    String targetId,
    Appearance? appearance,
  ) {
    if (rootIds.contains(targetId)) return true;
    if (appearance == null || rootIds.isEmpty) return false;
    final visited = <String>{};
    final pending = <String>[...rootIds];
    while (pending.isNotEmpty) {
      final id = pending.removeLast();
      if (!visited.add(id)) continue;
      if (id == targetId) return true;
      final config = appearance.components[id];
      if (config != null) {
        pending.addAll(VibeScopeHelpers.childrenOfComponent(config));
      }
    }
    return false;
  }

  int? _resolveTabIndexForTargets(
    SuperTabConfig config,
    Appearance? appearance,
    List<String> orderedTargets,
  ) {
    if (config.mode != SuperTabMode.static || orderedTargets.isEmpty) {
      return null;
    }
    final tabIds = config.tabSlotIds;
    if (tabIds.isEmpty) return null;

    for (final targetId in orderedTargets) {
      for (var index = 0; index < tabIds.length; index++) {
        final contentZone = SuperTabConfig.contentZoneFor(tabIds[index]);
        if (_subtreeContainsTarget(
          config.slotsOf(contentZone),
          targetId,
          appearance,
        )) {
          return index;
        }
      }
    }
    for (final targetId in orderedTargets) {
      final tabIndex = tabIds.indexOf(targetId);
      if (tabIndex >= 0) return tabIndex;
    }
    return null;
  }

  int? _resolveTabIndexFromConfigDiff(
    SuperTabConfig previous,
    SuperTabConfig next,
  ) {
    if (next.mode != SuperTabMode.static) return null;
    final tabIds = next.tabSlotIds;
    for (var index = 0; index < tabIds.length; index++) {
      final zone = SuperTabConfig.contentZoneFor(tabIds[index]);
      final prevSlots = previous.slotsOf(zone);
      final nextSlots = next.slotsOf(zone);
      if (nextSlots.any((id) => !prevSlots.contains(id))) {
        return index;
      }
    }
    return null;
  }

  void _selectTabIndexForAi(int targetIndex) {
    if (!mounted || targetIndex < 0) return;
    final controller = _tabController;
    final maxLen = controller?.length ?? 0;
    if (maxLen > 0 && targetIndex >= maxLen) return;
    if (targetIndex == _selectedIndex &&
        (controller == null || controller.index == targetIndex)) {
      return;
    }
    setState(() {
      _selectedIndex = targetIndex;
      _lastValidIndex = targetIndex;
      if (controller != null && controller.index != targetIndex) {
        controller.animateTo(targetIndex);
      }
    });
  }

  void _scheduleAutoTabSwitch(int targetIndex) {
    _pendingAutoTabIndex = targetIndex;
    if (_autoTabSwitchScheduled) return;
    _autoTabSwitchScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _autoTabSwitchScheduled = false;
      final index = _pendingAutoTabIndex;
      _pendingAutoTabIndex = null;
      if (mounted && index != null) {
        _selectTabIndexForAi(index);
      }
    });
  }

  void _onVibeWorkHighlightChanged() {
    if (!mounted) return;
    final highlights = VibeWorkHighlightController.instance;
    if (highlights.suppressAutoTabSwitch) {
      _lastHandledHighlightRevision = highlights.focusRevision;
      return;
    }
    if (highlights.focusRevision == _lastHandledHighlightRevision) return;
    _lastHandledHighlightRevision = highlights.focusRevision;
    final targets = highlights.orderedActiveTargets;
    if (targets.isEmpty) return;

    final registry = context
        .getInheritedWidgetOfExactType<SuperAppScope>()
        ?.app
        .registry;
    final config =
        _previewConfig ??
        registry
            ?.tabController(widget.id, fallback: widget._initialConfig)
            .value ??
        _localConfig.value;
    final appearance = context
        .getInheritedWidgetOfExactType<AppearanceScope>()
        ?.notifier
        ?.value;
    final targetIndex = _resolveTabIndexForTargets(config, appearance, targets);
    if (targetIndex != null && targetIndex != _selectedIndex) {
      _selectTabIndexForAi(targetIndex);
    }
  }

  void _ensureTabController(int length, int targetIndex) {
    final safeLength = length < 0 ? 0 : length;
    final clamped = safeLength == 0 ? 0 : targetIndex.clamp(0, safeLength - 1);
    if (_tabController == null || _tabController!.length != safeLength) {
      _tabController?.removeListener(_handleTabControllerTick);
      _tabController?.dispose();
      _tabController = safeLength > 0
          ? (TabController(
              length: safeLength,
              initialIndex: clamped,
              vsync: this,
            )..addListener(_handleTabControllerTick))
          : null;
      _selectedIndex = clamped;
      _lastValidIndex = clamped;
    } else if (_tabController!.index != clamped &&
        !_tabController!.indexIsChanging) {
      _tabController!.index = clamped;
      _selectedIndex = clamped;
      _lastValidIndex = clamped;
    }
  }

  void _handleTabControllerTick() {
    final controller = _tabController;
    if (controller == null || !mounted) return;
    if (!controller.indexIsChanging && controller.index != _selectedIndex) {
      setState(() {
        _selectedIndex = controller.index;
        _lastValidIndex = controller.index;
      });
    }
  }

  Map<String, SuperAction> get _suppliedActions {
    final actions = <String, SuperAction>{
      for (final action in widget._allTabs) action.id: action,
    };
    for (final slot in widget.slots) {
      if (slot is BuilderSlot) {
        try {
          final built = slot.builder(context);
          if (built is SuperAction) {
            actions.putIfAbsent(slot.id, () => built);
            if (built.id.isNotEmpty) {
              actions.putIfAbsent(built.id, () => built);
            }
          }
        } on Object {
          // Ignore les builders dependant d'un InheritedWidget non monte.
        }
      }
    }
    return actions;
  }

  List<SlotImplementation> get _providedSlots => [
    for (final action in widget._allTabs)
      BuilderSlot(
        id: action.id,
        label: action.config.label,
        tags: const {'action', 'button', 'input'},
        sizing: SlotSizing.intrinsic,
        builder: (_) => action,
      ),
    for (final (index, child) in widget.children.indexed)
      BuilderSlot(
        id: 'tab-child:$index',
        label: 'child ${index + 1}',
        builder: (_) => child,
      ),
    for (final entry in widget.tabViews.entries)
      for (final (index, child) in entry.value.indexed)
        BuilderSlot(
          id: 'tab-view:${entry.key}:$index',
          label: '${entry.key} ${index + 1}',
          builder: (_) => child,
        ),
    ...widget.slots,
  ];

  // --- Liaison en mode Statique (index actif) ---

  void _disposeStaticBinding() {
    _staticBindingGeneration++;
    for (final selection in _staticSelections) {
      selection.removeListener(_staticSelectionChanged);
    }
    _staticSelections = const [];
    _staticBinding?.removeListener(_staticBindingChanged);
    _staticBinding?.dispose();
    _staticBinding = null;
    _requestedStaticBinding = null;
    _requestedStaticStore = null;
    _requestedStaticResolveError = null;
    _requestedStaticPlaceholder = false;
    _staticBindingError = null;
  }

  void _staticSelectionChanged() {
    if (mounted) setState(() {});
  }

  void _listenStaticSelections(List<JsonArrayBinding> selections) {
    if (listEquals(_staticSelections, selections)) return;
    for (final selection in _staticSelections) {
      selection.removeListener(_staticSelectionChanged);
    }
    _staticSelections = selections;
    for (final selection in selections) {
      selection.addListener(_staticSelectionChanged);
    }
  }

  void _setStaticIndexFromBinding(String text) {
    final parsed = int.tryParse(text.trim());
    if (parsed == null || parsed < 0 || parsed == _selectedIndex) return;
    _syncingFromStaticBinding = true;
    try {
      setState(() {
        _selectedIndex = parsed;
        _lastValidIndex = parsed;
        if (_tabController != null && _tabController!.length > 0) {
          final clamped = parsed.clamp(0, _tabController!.length - 1);
          if (_tabController!.index != clamped) {
            _tabController!.animateTo(clamped);
          }
        }
      });
    } finally {
      _syncingFromStaticBinding = false;
    }
  }

  void _staticBindingChanged() {
    if (!mounted) return;
    final binding = _staticBinding;
    if (binding != null && !binding.loading && binding.error == null) {
      _setStaticIndexFromBinding(_staticBindingText.text);
    }
    setState(() {});
  }

  void _writeStaticBoundIndex(int index) {
    if (_syncingFromStaticBinding || (_staticBinding?.isReadOnly ?? false)) {
      return;
    }
    final text = '$index';
    if (_staticBindingText.text != text) {
      _staticBindingText.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    }
    unawaited(_staticBinding?.flush());
  }

  void _observeStaticBinding(
    SuperTabConfig config,
    JsonListScope? scope,
    JsonRepositoryStore? store,
  ) {
    if (config.mode != SuperTabMode.static) {
      if (_staticBinding != null || _requestedStaticBinding != null) {
        _disposeStaticBinding();
      }
      return;
    }
    ({
      JsonTextBinding? binding,
      String? error,
      bool placeholder,
      List<JsonArrayBinding> selections,
    })
    resolved;
    final raw = config.binding;
    if (raw == null) {
      resolved = (
        binding: null,
        error: null,
        placeholder: false,
        selections: const [],
      );
    } else if (scope?.placeholder ?? false) {
      resolved = (
        binding: null,
        error: null,
        placeholder: true,
        selections: const [],
      );
    } else {
      try {
        final result = JsonListScope.resolveSelected(raw, scope, store);
        resolved = (
          binding: result.binding,
          error: null,
          placeholder: result.binding == null,
          selections: result.arrays,
        );
      } on FormatException catch (error) {
        resolved = (
          binding: null,
          error: error.message,
          placeholder: false,
          selections: const [],
        );
      }
    }

    _listenStaticSelections(resolved.selections);
    if (_requestedStaticBinding == resolved.binding &&
        _requestedStaticResolveError == resolved.error &&
        _requestedStaticPlaceholder == resolved.placeholder &&
        identical(_requestedStaticStore, store)) {
      return;
    }
    _requestedStaticBinding = resolved.binding;
    _requestedStaticResolveError = resolved.error;
    _requestedStaticPlaceholder = resolved.placeholder;
    _requestedStaticStore = store;
    final generation = ++_staticBindingGeneration;
    final existingBinding = _staticBinding;
    if (existingBinding != null) {
      existingBinding.removeListener(_staticBindingChanged);
      if (existingBinding.hasPendingWrite) {
        _pendingStaticFlush = existingBinding.flush();
      }
      existingBinding.dispose();
      _staticBinding = null;
    }
    _staticBindingError = store == null && resolved.binding != null
        ? 'Service de repositories indisponible.'
        : resolved.error;
    if (resolved.error == null && resolved.binding != null && store != null) {
      final cached = store.peekAttribute(resolved.binding!);
      if (cached != null) {
        if (_staticBindingText.text != cached.text) {
          _staticBindingText.value = TextEditingValue(
            text: cached.text,
            selection: TextSelection.collapsed(offset: cached.text.length),
          );
        }
        final parsed = int.tryParse(cached.text.trim());
        if (parsed != null && parsed >= 0 && parsed != _selectedIndex) {
          _selectedIndex = parsed;
          _lastValidIndex = parsed;
        }
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || generation != _staticBindingGeneration) return;
      final flushed = _pendingStaticFlush;
      if (flushed != null) {
        await flushed;
        if (identical(_pendingStaticFlush, flushed)) {
          _pendingStaticFlush = null;
        }
      }
      if (!mounted || generation != _staticBindingGeneration) return;
      final previousError = _staticBindingError;
      final previousIndex = _selectedIndex;
      _staticBindingError = resolved.error;
      if (resolved.binding != null) {
        if (store == null) {
          _staticBindingError = 'Service de repositories indisponible.';
        } else {
          final created = JsonTextControllerBinding(
            store: store,
            binding: resolved.binding!,
            controller: _staticBindingText,
            componentId: widget.id,
            onChanged: (text) {
              if (!mounted) return;
              _setStaticIndexFromBinding(text);
            },
          )..addListener(_staticBindingChanged);
          _staticBinding = created;
          if (!created.loading && created.error == null) {
            _setStaticIndexFromBinding(_staticBindingText.text);
          }
        }
      }
      if (mounted &&
          (_staticBindingError != previousError ||
              _selectedIndex != previousIndex ||
              (_staticBinding?.loading ?? false) ||
              _staticBinding?.error != null)) {
        setState(() {});
      }
    });
  }

  // --- Liaison en mode Dynamique (tableau JSON) ---

  void _disposeDynamicBinding() {
    _dynamicGeneration++;
    _dynamicStore?.removeListener(_reloadDynamic);
    _dynamicStore = null;
    _listenDynamic(const []);
    _dynamicSelection = null;
    _dynamicSource = null;
    _dynamicItems = null;
    _dynamicError = null;
    _dynamicLoading = false;
  }

  String? get _dynamicTemplatePath {
    final path = _dynamicConfigPath;
    return path == null ? null : JsonAttributePath(path).toString();
  }

  void _listenDynamic(List<JsonArrayBinding> arrays) {
    _dynamicListened = updateWatchedArrayBindings(
      _dynamicListened,
      arrays,
      _dynamicSelectionChanged,
    );
  }

  void _dynamicSelectionChanged() {
    if (!mounted) return;
    final source = _dynamicSource;
    final selected = source == null
        ? null
        : _dynamicSelection?.indexFor(source.parents);
    if (selected != null && selected != _selectedIndex) {
      _selectedIndex = selected;
      _lastValidIndex = selected;
      if (_tabController != null &&
          selected >= 0 &&
          selected < _tabController!.length &&
          _tabController!.index != selected) {
        _tabController!.animateTo(selected);
      }
    }
    setState(() {});
  }

  void _observeDynamic(
    SuperTabConfig config,
    JsonListScope? scope,
    JsonRepositoryStore? store,
  ) {
    if (config.mode != SuperTabMode.dynamic) {
      if (_dynamicSource != null || _dynamicStore != null) {
        _disposeDynamicBinding();
      }
      return;
    }
    _dynamicConfigPath = config.binding?.path;
    if (scope?.placeholder ?? false) return;
    final source = resolveJsonArraySource(config.binding, scope, store);
    if (_dynamicSource == source && identical(_dynamicStore, store)) return;
    if (_dynamicSource != source) {
      _dynamicItems = null;
      _dynamicError = null;
    }
    _dynamicSource = source;
    if (!identical(_dynamicStore, store)) {
      _dynamicStore?.removeListener(_reloadDynamic);
      _dynamicStore = store?..addListener(_reloadDynamic);
    }
    final binding = source.binding;
    final templatePath = _dynamicTemplatePath;
    _dynamicSelection = binding == null || store == null || templatePath == null
        ? null
        : store.bindingOf(binding.repositoryId!).array(templatePath);
    _listenDynamic([?_dynamicSelection, ...source.arrays]);
    var seededFromCache = false;
    if (binding != null && store != null && !store.hasActiveMutations) {
      final cached = store.peekArray(binding.repositoryId!, binding.path);
      if (cached != null) {
        _dynamicItems = cached;
        _dynamicError = null;
        _dynamicLoading = false;
        seededFromCache = true;
        final selected = _dynamicSelection?.indexFor(source.parents);
        if (selected != null && selected >= cached.length) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _dynamicSelection?.clear();
          });
        } else if (selected == null && cached.isNotEmpty) {
          final initial = _selectedIndex.clamp(0, cached.length - 1);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted &&
                _dynamicSelection?.indexFor(source.parents) == null) {
              _dynamicSelection?.select(source.parents, initial);
            }
          });
        }
      }
    }
    if (binding == null || store == null) {
      _dynamicItems = null;
      _dynamicLoading = false;
      _dynamicError =
          source.error ??
          (store == null && source.unselected
              ? 'Service de repositories indisponible.'
              : null);
    } else if (!seededFromCache) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _reloadDynamic();
      });
    }
  }

  void _selectDynamicIndex(int index) {
    final source = _dynamicSource;
    if (source != null) {
      _dynamicSelection?.select(source.parents, index);
    }
  }

  Future<void> _reloadDynamic() async {
    final generation = ++_dynamicGeneration;
    final binding = _dynamicSource?.binding;
    final store = _dynamicStore;
    if (binding == null || store == null) {
      final nextError =
          _dynamicSource?.error ??
          (store == null && _dynamicSource?.unselected == true
              ? 'Service de repositories indisponible.'
              : null);
      if (_dynamicItems != null ||
          _dynamicLoading ||
          _dynamicError != nextError) {
        setState(() {
          _dynamicItems = null;
          _dynamicLoading = false;
          _dynamicError = nextError;
        });
      }
      return;
    }
    if (_dynamicItems == null && !_dynamicLoading) {
      setState(() => _dynamicLoading = true);
    }
    try {
      final items = await store.readArray(binding.repositoryId!, binding.path);
      if (!mounted || generation != _dynamicGeneration) return;
      final selected = _dynamicSelection?.indexFor(_dynamicSource!.parents);
      if (selected != null && selected >= items.length) {
        _dynamicSelection!.clear();
      } else if (selected == null && items.isNotEmpty) {
        final initial = _selectedIndex.clamp(0, items.length - 1);
        _dynamicSelection?.select(_dynamicSource!.parents, initial);
      }
      if (!JsonRepositoryStore.jsonEquals(_dynamicItems, items) ||
          _dynamicError != null ||
          _dynamicLoading) {
        setState(() {
          _dynamicItems = items;
          _dynamicError = null;
          _dynamicLoading = false;
        });
      }
    } on FormatException catch (error) {
      if (mounted &&
          generation == _dynamicGeneration &&
          (_dynamicError != error.message || _dynamicLoading)) {
        setState(() {
          _dynamicError = error.message;
          _dynamicLoading = false;
        });
      }
    } on FileSystemException {
      const readError = 'Impossible de lire le repository lié.';
      if (mounted &&
          generation == _dynamicGeneration &&
          (_dynamicError != readError || _dynamicLoading)) {
        setState(() {
          _dynamicError = readError;
          _dynamicLoading = false;
        });
      }
    }
  }

  Future<void> _changeDynamicArray(
    Future<int> Function(JsonRepositoryStore, JsonTextBinding) action,
  ) async {
    final binding = _dynamicSource?.binding;
    final store = _dynamicStore;
    if (binding == null ||
        store == null ||
        _dynamicBusy ||
        JsonTextBinding.isCalculatedPath(binding.path)) {
      return;
    }
    setState(() => _dynamicBusy = true);
    try {
      await store.flushBindings();
      await action(store, binding);
    } on FormatException catch (error) {
      if (mounted) setState(() => _dynamicError = error.message);
    } on FileSystemException {
      if (mounted) {
        setState(
          () => _dynamicError = 'Impossible d’enregistrer le repository lié.',
        );
      }
    } finally {
      if (mounted) setState(() => _dynamicBusy = false);
    }
  }

  Future<void> _addDynamicTab() {
    final length = _dynamicItems?.length ?? 0;
    final appearance = AppearanceScope.controllerOf(context)?.value;
    final existing = _dynamicItems;
    final templatePath = _dynamicTemplatePath;
    return _changeDynamicArray((store, binding) async {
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
      if (mounted && _dynamicSource?.binding == binding) {
        final nextIndex = count - 1;
        _selectedIndex = nextIndex;
        _lastValidIndex = nextIndex;
        _selectDynamicIndex(nextIndex);
      }
      return count;
    });
  }

  Future<void> _removeDynamicTab(int index) async {
    final items = _dynamicItems;
    if (items == null || index < 0 || index >= items.length) return;
    final expected = items[index];
    await _changeDynamicArray((store, binding) async {
      final count = await store.removeArrayItem(
        binding.repositoryId!,
        binding.path,
        index,
        expectedItem: expected,
        componentId: widget.id,
      );
      final templatePath = _dynamicTemplatePath;
      if (templatePath != null) {
        store
            .bindingOf(binding.repositoryId!)
            .removed(templatePath, _dynamicSource!.parents, index);
      }
      if (mounted && _selectedIndex >= count && count > 0) {
        _selectedIndex = count - 1;
        _lastValidIndex = _selectedIndex;
        _selectDynamicIndex(_selectedIndex);
      }
      return count;
    });
  }

  // --- Pont avec NativeComponentEditor ---

  String _resolveTabLabel(
    String tabSlotId,
    SuperTabConfig config,
    Registry? registry,
  ) {
    final supplied = _suppliedActions[tabSlotId];
    final fallback = supplied?.config ?? const SuperActionConfig();
    final actionConfig =
        registry?.actionController(tabSlotId, fallback: fallback).value ??
        fallback;
    if (actionConfig.label.trim().isNotEmpty &&
        actionConfig.label != 'Action') {
      return actionConfig.label.trim();
    }
    if (config.slotLabels[tabSlotId] case final custom?
        when custom.trim().isNotEmpty) {
      return custom.trim();
    }
    if (actionConfig.label.trim().isNotEmpty) {
      return actionConfig.label.trim();
    }
    return tabSlotId;
  }

  List<NativeRegion> _buildRegions(SuperTabConfig config, Registry? registry) {
    if (config.mode == SuperTabMode.dynamic) {
      return const [
        NativeRegion(
          SuperTabConfig.tabsZone,
          'Onglet gabarit',
          required: true,
          single: true,
          axis: Axis.horizontal,
          expand: false,
          stretch: false,
          emptySize: Size(double.infinity, kTextTabBarHeight),
          tagFilter: ComponentTagFilter(include: {'action'}),
          menuDestination: EditorMenuDestination.style,
        ),
        NativeRegion(
          SuperTabConfig.dynamicContentZone,
          'Contenu gabarit',
          required: true,
          axis: Axis.vertical,
          expand: true,
          stretch: true,
          editableFlow: true,
          emptySize: Size(double.infinity, 160),
        ),
      ];
    }
    final tabIds = config.tabSlotIds;
    return [
      const NativeRegion(
        SuperTabConfig.tabsZone,
        'Onglets',
        required: true,
        axis: Axis.horizontal,
        expand: false,
        stretch: false,
        emptySize: Size(double.infinity, kTextTabBarHeight),
        tagFilter: ComponentTagFilter(include: {'action'}),
        menuDestination: EditorMenuDestination.style,
      ),
      for (final tabId in tabIds)
        NativeRegion(
          SuperTabConfig.contentZoneFor(tabId),
          'Contenu · ${_resolveTabLabel(tabId, config, registry)}',
          required: true,
          axis: Axis.vertical,
          expand: true,
          stretch: true,
          editableFlow: true,
          emptySize: const Size(double.infinity, 160),
        ),
    ];
  }

  NativeComponentConfig _toNativeConfig(
    SuperTabConfig config,
    Set<String> activeRegionIds,
  ) => buildNativeComponentConfigFromRegions(
    activeRegionIds: activeRegionIds,
    placements: config.placements,
    slotTypes: config.slotTypes,
    zoneAxes: config.zoneAxes,
    zoneFlows: config.zoneFlows,
    slotPreferredSizes: config.slotPreferredSizes,
    slotSizeConstraints: config.slotSizeConstraints,
    slotLabels: config.slotLabels,
  );

  SuperTabConfig _fromNativeConfig(
    SuperTabConfig current,
    NativeComponentConfig native,
    Set<String> activeRegionIds,
  ) {
    final preservedPlacements = <String, List<String>>{
      for (final entry in current.placements.entries)
        if (!activeRegionIds.contains(entry.key)) entry.key: entry.value,
      ...native.placements,
    };
    final allPlacedIds = preservedPlacements.values
        .expand((ids) => ids)
        .toSet();
    final mergedTypes = <String, String>{
      for (final entry in current.slotTypes.entries)
        if (allPlacedIds.contains(entry.key)) entry.key: entry.value,
      ...native.slotTypes,
    };
    final mergedAxes = <String, Axis>{
      for (final entry in current.zoneAxes.entries)
        if (!activeRegionIds.contains(entry.key)) entry.key: entry.value,
      ...native.regionAxes,
    };
    final mergedFlows = {
      for (final entry in current.zoneFlows.entries)
        if (!activeRegionIds.contains(entry.key)) entry.key: entry.value,
      ...native.regionFlows,
    };
    final mergedSizes = <String, Size?>{
      for (final entry in current.slotPreferredSizes.entries)
        if (allPlacedIds.contains(entry.key) &&
            !activeRegionIds.any((r) => current.slotsOf(r).contains(entry.key)))
          entry.key: entry.value,
      ...native.slotPreferredSizes,
    };
    final mergedConstraints = {
      for (final entry in current.slotSizeConstraints.entries)
        if (allPlacedIds.contains(entry.key) &&
            !activeRegionIds.any((r) => current.slotsOf(r).contains(entry.key)))
          entry.key: entry.value,
      ...native.slotSizeConstraints,
    };
    final mergedLabels = <String, String>{
      for (final entry in current.slotLabels.entries)
        if (allPlacedIds.contains(entry.key) &&
            !activeRegionIds.any((r) => current.slotsOf(r).contains(entry.key)))
          entry.key: entry.value,
      ...native.slotLabels,
    };

    return current.copyWith(
      placements: preservedPlacements,
      slotTypes: mergedTypes,
      zoneAxes: mergedAxes,
      zoneFlows: mergedFlows,
      slotPreferredSizes: mergedSizes,
      slotSizeConstraints: mergedConstraints,
      slotLabels: mergedLabels,
    );
  }

  Future<void> _handleSlotRemoved(
    ValueNotifier<SuperTabConfig> controller,
    Registry? registry,
    String region,
    SlotImplementation slot,
  ) => purgeRemovedComponentSlots<SuperTabConfig>(
    context: context,
    controller: controller,
    registry: registry,
    ownerKind: EditorConfigKind.tab,
    removedIds: controller.value.slotsRemovedWith(slot.id),
    slotTypeOf: controller.value.slotTypeOf,
    nextConfig: controller.value.withoutSlot(slot.id),
  );

  Future<void> _openSettings(ValueNotifier<SuperTabConfig> controller) =>
      runComponentEditorTransaction<SuperTabConfig>(
        context: context,
        configuration: controller,
        onConfigChanged: (result) {
          _selectedIndex = result.initialIndex;
          _lastValidIndex = result.initialIndex;
          widget.onConfigChanged?.call(result);
        },
        showEditor: (initial) =>
            showSuperTabEditor(context: context, config: initial),
      );

  Future<void> _openTabBarStyleEditor(
    ValueNotifier<SuperTabConfig> controller,
  ) => runComponentEditorTransaction<SuperTabConfig>(
    context: context,
    configuration: controller,
    onConfigChanged: (result) {
      _selectedIndex = result.initialIndex;
      _lastValidIndex = result.initialIndex;
      widget.onConfigChanged?.call(result);
    },
    onFinally: () {
      if (mounted) setState(() => _previewConfig = null);
    },
    showEditor: (initial) => showSuperTabBarStyleEditor(
      context: context,
      config: initial,
      label: configLabelForTabBar(initial),
      onPreviewChanged: (draft) {
        if (mounted) setState(() => _previewConfig = draft);
      },
    ),
  );

  String configLabelForTabBar(SuperTabConfig config) =>
      config.mode == SuperTabMode.dynamic ? 'Onglet gabarit' : 'Onglets';

  Decoration? _buildTabIndicator(BuildContext context, SuperTabConfig config) {
    final scheme = Theme.of(context).colorScheme;
    final color = config.indicatorColor.resolveTheme(context) ?? scheme.primary;
    return switch (config.indicatorKind) {
      SuperTabIndicatorKind.none => const BoxDecoration(),
      SuperTabIndicatorKind.box => BoxDecoration(
        color:
            config.indicatorColor.resolveTheme(context) ??
            scheme.primaryContainer,
        borderRadius: BorderRadius.circular(config.indicatorRadius),
      ),
      SuperTabIndicatorKind.underline =>
        config.indicatorRadius > 0
            ? UnderlineTabIndicator(
                borderRadius: BorderRadius.circular(config.indicatorRadius),
                borderSide: BorderSide(
                  width: config.indicatorWeight,
                  color: color,
                ),
              )
            : null,
    };
  }

  Widget _wrapTabBarSurface(
    BuildContext context,
    SuperTabConfig config,
    Widget child,
  ) {
    final colors = Theme.of(context).colorScheme;
    final style = config.tabBarStyle;
    final renderStyle = style.copyWith(margin: 0, marginInsets: null);
    return Padding(
      padding: style.outerMargin,
      child: StyledSurface(
        key: ValueKey('super-tab-surface-${widget.id}'),
        style: renderStyle,
        fallbackColor: colors.surface,
        borderColor: colors.outlineVariant,
        child: Padding(padding: style.contentPadding, child: child),
      ),
    );
  }

  TabBar _buildTabBarWidget({
    required BuildContext context,
    required SuperTabConfig config,
    required TabController tabController,
    required List<Widget> tabs,
    required ValueChanged<int> onTap,
    bool hasBoundedWidth = true,
  }) => TabBar(
    key: ValueKey('super-tab-bar-${widget.id}'),
    controller: tabController,
    isScrollable: config.isScrollable || !hasBoundedWidth,
    tabAlignment: config.tabAlignment,
    indicator: _buildTabIndicator(context, config),
    indicatorSize: config.indicatorSize,
    indicatorColor: config.indicatorColor.resolveTheme(context),
    indicatorWeight: config.indicatorKind == SuperTabIndicatorKind.none
        ? 0
        : config.indicatorWeight,
    indicatorPadding: EdgeInsets.symmetric(
      horizontal: config.indicatorHorizontalPadding,
      vertical: config.indicatorVerticalPadding,
    ),
    labelColor: config.labelColor.resolveTheme(context),
    unselectedLabelColor: config.unselectedLabelColor.resolveTheme(context),
    overlayColor: config.overlayColor.resolveTheme(context) != null
        ? WidgetStatePropertyAll(config.overlayColor.resolveTheme(context))
        : null,
    labelPadding: config.labelHorizontalPadding != null
        ? EdgeInsets.symmetric(horizontal: config.labelHorizontalPadding!)
        : null,
    dividerColor: config.dividerColor.resolveTheme(context),
    dividerHeight: config.dividerHeight,
    tabs: tabs,
    onTap: onTap,
  );

  Widget _buildContentRegion(
    NativeComponentEditorState editor,
    String zoneId, {
    required bool shrinkWidth,
    required bool shrinkHeight,
  }) {
    final zoneAxis = editor.axisOf(zoneId);
    Widget region = editor.region(
      zoneId,
      expand: !(zoneAxis == Axis.vertical ? shrinkHeight : shrinkWidth),
      stretch: !(zoneAxis == Axis.vertical ? shrinkWidth : shrinkHeight),
    );
    if (shrinkWidth || shrinkHeight) {
      region = SlotContentFitScope(
        fitWidth: shrinkWidth,
        fitHeight: shrinkHeight,
        child: region,
      );
    }
    return region;
  }

  void _handleRegionSelected(String? regionId, SuperTabConfig config) {
    if (regionId == null || config.mode != SuperTabMode.static) return;
    final tabId = SuperTabConfig.tabSlotIdOfZone(regionId);
    if (tabId == null) return;
    final index = config.tabSlotIds.indexOf(tabId);
    if (index >= 0 && index != _selectedIndex) {
      setState(() {
        _selectedIndex = index;
        _lastValidIndex = index;
        if (_tabController != null && index < _tabController!.length) {
          _tabController!.animateTo(index);
        }
      });
    }
  }

  Widget _buildStaticTabs(
    BuildContext context,
    NativeComponentEditorState editor,
    SuperTabConfig config,
    Registry? registry,
    BoxConstraints constraints,
  ) {
    final staticBindingReadOnly =
        JsonTextBinding.isCalculatedPath(config.binding?.path ?? '') ||
        (_staticBinding?.isReadOnly ?? false);
    final fitScope = SlotContentFitScope.maybeOf(context);
    final hasBoundedWidth = constraints.hasBoundedWidth;
    final shrinkWidth =
        !hasBoundedWidth ||
        (!constraints.hasTightWidth && (fitScope?.fitWidth ?? false));
    final shrinkHeight =
        !constraints.hasBoundedHeight ||
        (!constraints.hasTightHeight && (fitScope?.fitHeight ?? false));
    final crossAxisAlignment = hasBoundedWidth
        ? CrossAxisAlignment.stretch
        : CrossAxisAlignment.start;
    final tabSlots = editor.slotsFor(SuperTabConfig.tabsZone);
    final supplied = _suppliedActions;

    if (tabSlots.isEmpty) {
      _ensureTabController(0, 0);
      final barPlaceholder = _wrapTabBarSurface(
        context,
        config,
        SizedBox(
          height: kTextTabBarHeight,
          child: editor.region(SuperTabConfig.tabsZone),
        ),
      );
      final emptyMessage = Center(
        child: Text(
          'Ajoutez une Action dans la zone « Onglets » pour créer un onglet.',
          key: ValueKey('super-tab-empty-${widget.id}'),
          textAlign: TextAlign.center,
        ),
      );
      final emptyBody = shrinkHeight
          ? SizedBox(height: 160, child: emptyMessage)
          : Expanded(child: emptyMessage);
      return Column(
        mainAxisSize: shrinkHeight ? MainAxisSize.min : MainAxisSize.max,
        crossAxisAlignment: crossAxisAlignment,
        children: config.tabBarPosition == SuperTabBarPosition.bottom
            ? [emptyBody, barPlaceholder]
            : [barPlaceholder, emptyBody],
      );
    }

    return ListenableBuilder(
      listenable: Listenable.merge([
        for (final slot in tabSlots)
          if (registry != null)
            registry.actionController(
              slot.id,
              fallback: supplied[slot.id]?.config ?? const SuperActionConfig(),
            ),
      ]),
      builder: (context, _) {
        final effectiveIndex = (_inspectionOverrideIndex ?? _selectedIndex)
            .clamp(0, tabSlots.length - 1);
        _ensureTabController(tabSlots.length, effectiveIndex);
        final tabController = _tabController!;

        final tabs = [
          for (final (index, slot) in tabSlots.indexed)
            Tab(
              key: ValueKey('super-tab-item-${slot.id}'),
              child: SuperActionNavigationScope(
                part: SuperActionNavigationPart.tab,
                selected: index == effectiveIndex,
                child: editor.slotItem(SuperTabConfig.tabsZone, slot),
              ),
            ),
        ];

        final tabBar = _wrapTabBarSurface(
          context,
          config,
          editor.region(
            SuperTabConfig.tabsZone,
            child: _buildTabBarWidget(
              context: context,
              config: config,
              tabController: tabController,
              tabs: tabs,
              hasBoundedWidth: hasBoundedWidth,
              onTap: (index) {
                if (staticBindingReadOnly) {
                  final boundIndex =
                      int.tryParse(_staticBindingText.text.trim()) ??
                      _lastValidIndex;
                  final restore = boundIndex.clamp(0, tabSlots.length - 1);
                  if (tabController.index != restore) {
                    tabController.index = restore;
                  }
                  return;
                }
                final slot = tabSlots[index];
                final action = supplied[slot.id];
                final fallback = action?.config ?? const SuperActionConfig();
                final actionConfig =
                    registry
                        ?.actionController(slot.id, fallback: fallback)
                        .value ??
                    fallback;
                if (!actionConfig.enabled) {
                  final restore = _lastValidIndex.clamp(0, tabSlots.length - 1);
                  if (tabController.index != restore) {
                    tabController.index = restore;
                  }
                  return;
                }
                final previousIndex = _selectedIndex;
                setState(() {
                  _inspectionOverrideIndex = null;
                  _selectedIndex = index;
                  _lastValidIndex = index;
                });
                if (config.binding != null) {
                  _writeStaticBoundIndex(index);
                }
                widget.onTabSelected?.call(index);
                unawaited(
                  BehaviorDispatcher.dispatch(
                    context,
                    componentId: widget.id,
                    componentType: 'tab',
                    event: BehaviorEvent.onSelected,
                    behaviors: widget.behaviours,
                    data: {
                      'index': index,
                      'previousIndex': previousIndex,
                      'tabId': slot.id,
                    },
                  ),
                );
                unawaited(
                  BehaviorDispatcher.dispatch(
                    context,
                    componentId: slot.id,
                    componentType: 'action',
                    event: BehaviorEvent.onSelected,
                    behaviors: action?.behaviours,
                    data: {'index': index, 'previousIndex': previousIndex},
                  ),
                );
                executeSuperActionClick(
                  context,
                  slot.id,
                  onPressed: action?.onPressed,
                  behaviours: action?.behaviours,
                );
              },
            ),
          ),
        );
        final effectiveTabBar = staticBindingReadOnly
            ? IgnorePointer(child: tabBar)
            : tabBar;

        final activeSlot = tabSlots[effectiveIndex];
        final tabBarView = shrinkHeight
            ? KeyedSubtree(
                key: ValueKey('super-tab-view-${widget.id}'),
                child: KeyedSubtree(
                  key: ValueKey('super-tab-content-${activeSlot.id}'),
                  child: _buildContentRegion(
                    editor,
                    SuperTabConfig.contentZoneFor(activeSlot.id),
                    shrinkWidth: shrinkWidth,
                    shrinkHeight: shrinkHeight,
                  ),
                ),
              )
            : Expanded(
                child: TabBarView(
                  key: ValueKey('super-tab-view-${widget.id}'),
                  controller: tabController,
                  physics: staticBindingReadOnly
                      ? const NeverScrollableScrollPhysics()
                      : null,
                  children: [
                    for (final slot in tabSlots)
                      _KeepAliveTabPage(
                        key: ValueKey('super-tab-content-${slot.id}'),
                        child: _buildContentRegion(
                          editor,
                          SuperTabConfig.contentZoneFor(slot.id),
                          shrinkWidth: shrinkWidth,
                          shrinkHeight: shrinkHeight,
                        ),
                      ),
                  ],
                ),
              );

        final activeError = _staticBindingError ?? _staticBinding?.error;
        VibeDebugCapture.syncComponentDiagnostic(
          componentId: widget.id,
          sourceKey: 'super-tab.staticError',
          active: activeError != null,
          category: DebugErrorCategory.binding,
          severity: DebugSeverity.error,
          message: activeError,
          source: 'SuperTab.binding',
          visibleInUi: true,
        );
        return Column(
          mainAxisSize: shrinkHeight ? MainAxisSize.min : MainAxisSize.max,
          crossAxisAlignment: crossAxisAlignment,
          children: [
            if (activeError != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Text(
                  activeError,
                  key: ValueKey('super-tab-error-${widget.id}'),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            if (config.tabBarPosition == SuperTabBarPosition.bottom) ...[
              tabBarView,
              effectiveTabBar,
            ] else ...[
              effectiveTabBar,
              tabBarView,
            ],
          ],
        );
      },
    );
  }

  Widget _buildDynamicTabs(
    BuildContext context,
    NativeComponentEditorState editor,
    SuperTabConfig config,
    Registry? registry,
    JsonListScope? scope,
    BoxConstraints constraints,
  ) {
    final fitScope = SlotContentFitScope.maybeOf(context);
    final hasBoundedWidth = constraints.hasBoundedWidth;
    final shrinkWidth =
        !hasBoundedWidth ||
        (!constraints.hasTightWidth && (fitScope?.fitWidth ?? false));
    final shrinkHeight =
        !constraints.hasBoundedHeight ||
        (!constraints.hasTightHeight && (fitScope?.fitHeight ?? false));
    final crossAxisAlignment = hasBoundedWidth
        ? CrossAxisAlignment.stretch
        : CrossAxisAlignment.start;
    final placeholder = scope?.placeholder ?? false;
    final items = placeholder ? null : _dynamicItems;
    final editing = editor.editing;
    final templateMode =
        (items == null || items.isEmpty) && (editing || placeholder);
    final count = templateMode ? 1 : (items?.length ?? 0);
    final canAdd =
        !placeholder &&
        config.allowAdd &&
        _dynamicSource?.binding != null &&
        !JsonTextBinding.isCalculatedPath(
          _dynamicSource?.binding?.path ?? config.binding?.path ?? '',
        ) &&
        _dynamicError == null;

    final message = placeholder
        ? null
        : config.binding == null
        ? 'Onglets dynamiques non liés : choisissez un tableau dans les réglages.'
        : _dynamicError ??
              (_dynamicSource?.unselected == true
                  ? 'Aucune ligne parente sélectionnée.'
                  : items != null && items.isEmpty && !_dynamicLoading
                  ? config.emptyText
                  : null);

    final templateTabSlots = editor.slotsFor(SuperTabConfig.tabsZone);
    final templateSlot = templateTabSlots.firstOrNull;
    final supplied = _suppliedActions;

    if (templateSlot == null || count == 0) {
      _ensureTabController(0, 0);
      final barRegion = SizedBox(
        height: kTextTabBarHeight,
        child: editor.region(SuperTabConfig.tabsZone),
      );
      final barArea = _wrapTabBarSurface(
        context,
        config,
        Row(
          mainAxisSize: hasBoundedWidth ? MainAxisSize.max : MainAxisSize.min,
          children: [
            if (hasBoundedWidth)
              Expanded(child: barRegion)
            else
              Flexible(fit: FlexFit.loose, child: barRegion),
            if (canAdd)
              IconButton(
                key: ValueKey('super-tab-add-${widget.id}'),
                tooltip: 'Ajouter un onglet',
                onPressed: _dynamicBusy ? null : _addDynamicTab,
                icon: const Icon(Icons.add),
              ),
          ],
        ),
      );
      final contentRegion = _buildContentRegion(
        editor,
        SuperTabConfig.dynamicContentZone,
        shrinkWidth: shrinkWidth,
        shrinkHeight: shrinkHeight,
      );
      final isTabRedError =
          message != null && (_dynamicError != null || config.binding == null);
      VibeDebugCapture.syncComponentDiagnostic(
        componentId: widget.id,
        sourceKey: 'super-tab.dynamicError',
        active: isTabRedError,
        category: DebugErrorCategory.binding,
        severity: _dynamicError != null
            ? DebugSeverity.error
            : DebugSeverity.warning,
        message: isTabRedError ? message : null,
        source: 'SuperTab.binding',
        visibleInUi: true,
      );
      final contentArea = shrinkHeight
          ? contentRegion
          : Expanded(child: contentRegion);
      return Column(
        mainAxisSize: shrinkHeight ? MainAxisSize.min : MainAxisSize.max,
        crossAxisAlignment: crossAxisAlignment,
        children: [
          if (message != null)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                message,
                key: ValueKey('super-tab-message-${widget.id}'),
                style: _dynamicError != null || config.binding == null
                    ? TextStyle(color: Theme.of(context).colorScheme.error)
                    : null,
              ),
            ),
          if (config.tabBarPosition == SuperTabBarPosition.bottom) ...[
            contentArea,
            barArea,
          ] else ...[
            barArea,
            contentArea,
          ],
        ],
      );
    }

    final selectedFromStore = _dynamicSource == null
        ? null
        : _dynamicSelection?.indexFor(_dynamicSource!.parents);
    final effectiveIndex =
        (_inspectionOverrideIndex ?? selectedFromStore ?? _selectedIndex).clamp(
          0,
          count - 1,
        );
    _ensureTabController(count, effectiveIndex);
    final tabController = _tabController!;

    JsonListScope wrapScope(int index, Widget child) => JsonListScope(
      selected: !templateMode && index == effectiveIndex,
      repositoryId:
          _dynamicSource?.binding?.repositoryId ?? scope?.repositoryId,
      indices: [
        ...?(_dynamicSource?.rowBase ?? scope?.indices),
        templateMode ? 0 : index,
      ],
      arrayTemplate: _dynamicTemplatePath,
      placeholder: templateMode || placeholder,
      child: child,
    );

    final tabs = [
      for (var i = 0; i < count; i++)
        Tab(
          key: ValueKey(
            'super-tab-dynamic-item-${widget.id}-${templateMode ? 'template' : i}',
          ),
          child: wrapScope(
            i,
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: SuperActionNavigationScope(
                    part: SuperActionNavigationPart.tab,
                    selected: i == effectiveIndex,
                    child: i == 0
                        ? editor.slotItem(SuperTabConfig.tabsZone, templateSlot)
                        : templateSlot,
                  ),
                ),
                if (!templateMode &&
                    config.allowRemove &&
                    !JsonTextBinding.isCalculatedPath(
                      _dynamicSource?.binding?.path ??
                          config.binding?.path ??
                          '',
                    ))
                  IconButton(
                    key: ValueKey('super-tab-remove-${widget.id}-$i'),
                    tooltip: 'Supprimer l’onglet',
                    visualDensity: VisualDensity.compact,
                    iconSize: 16,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 24,
                      minHeight: 24,
                    ),
                    onPressed: _dynamicBusy ? null : () => _removeDynamicTab(i),
                    icon: const Icon(Icons.close),
                  ),
              ],
            ),
          ),
        ),
    ];

    final tabBarRegion = editor.region(
      SuperTabConfig.tabsZone,
      child: _buildTabBarWidget(
        context: context,
        config: config,
        tabController: tabController,
        tabs: tabs,
        hasBoundedWidth: hasBoundedWidth,
        onTap: (index) {
          final previousIndex = _selectedIndex;
          setState(() {
            _inspectionOverrideIndex = null;
            _selectedIndex = index;
            _lastValidIndex = index;
          });
          if (!templateMode) {
            _selectDynamicIndex(index);
          }
          widget.onTabSelected?.call(index);
          if (!templateMode) {
            unawaited(
              BehaviorDispatcher.dispatch(
                context,
                componentId: widget.id,
                componentType: 'tab',
                event: BehaviorEvent.onSelected,
                behaviors: widget.behaviours,
                data: {
                  'index': index,
                  'previousIndex': previousIndex,
                  'tabId': templateSlot.id,
                },
              ),
            );
          }
          final action = supplied[templateSlot.id];
          executeSuperActionClick(
            context,
            templateSlot.id,
            onPressed: action?.onPressed,
            behaviours: action?.behaviours,
          );
        },
      ),
    );

    final tabBarRow = _wrapTabBarSurface(
      context,
      config,
      Row(
        mainAxisSize: hasBoundedWidth ? MainAxisSize.max : MainAxisSize.min,
        children: [
          if (hasBoundedWidth)
            Expanded(child: tabBarRegion)
          else
            Flexible(fit: FlexFit.loose, child: tabBarRegion),
          if (canAdd)
            IconButton(
              key: ValueKey('super-tab-add-${widget.id}'),
              tooltip: 'Ajouter un onglet',
              onPressed: _dynamicBusy ? null : _addDynamicTab,
              icon: const Icon(Icons.add),
            ),
        ],
      ),
    );

    final dynamicContent = RepaintBoundary(
      key: ValueKey(
        'super-tab-dynamic-content-${widget.id}-${templateMode ? 'template' : 'active'}',
      ),
      child: wrapScope(
        effectiveIndex,
        _buildContentRegion(
          editor,
          SuperTabConfig.dynamicContentZone,
          shrinkWidth: shrinkWidth,
          shrinkHeight: shrinkHeight,
        ),
      ),
    );
    final tabBarView = shrinkHeight
        ? KeyedSubtree(
            key: ValueKey('super-tab-view-${widget.id}'),
            child: dynamicContent,
          )
        : Expanded(
            key: ValueKey('super-tab-view-${widget.id}'),
            child: dynamicContent,
          );

    final isTabRedError =
        message != null && (_dynamicError != null || config.binding == null);
    VibeDebugCapture.syncComponentDiagnostic(
      componentId: widget.id,
      sourceKey: 'super-tab.dynamicError',
      active: isTabRedError,
      category: DebugErrorCategory.binding,
      severity: _dynamicError != null
          ? DebugSeverity.error
          : DebugSeverity.warning,
      message: isTabRedError ? message : null,
      source: 'SuperTab.binding',
      visibleInUi: true,
    );

    return Column(
      mainAxisSize: shrinkHeight ? MainAxisSize.min : MainAxisSize.max,
      crossAxisAlignment: crossAxisAlignment,
      children: [
        if (message != null)
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text(
              message,
              key: ValueKey('super-tab-message-${widget.id}'),
              style: _dynamicError != null || config.binding == null
                  ? TextStyle(color: Theme.of(context).colorScheme.error)
                  : null,
            ),
          ),
        if (config.tabBarPosition == SuperTabBarPosition.bottom) ...[
          tabBarView,
          tabBarRow,
        ] else ...[
          tabBarRow,
          tabBarView,
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final registry = SuperApp.maybeOf(context)?.registry;
    final controller =
        registry?.tabController(widget.id, fallback: widget._initialConfig) ??
        _localConfig;
    final listScope = JsonListScope.maybeOf(context);
    final repositoryStore = JsonRepositoryScope.maybeOf(context);

    final appearance = AppearanceScope.controllerOf(context)?.value;

    return ValueListenableBuilder<SuperTabConfig>(
      valueListenable: controller,
      builder: (context, savedConfig, _) {
        final config = _previewConfig ?? savedConfig;
        final previousConfig = _lastObservedConfig;
        _lastObservedConfig = config;

        final highlights = VibeWorkHighlightController.instance;
        int? autoSwitchIndex;
        if (highlights.suppressAutoTabSwitch) {
          _lastHandledHighlightRevision = highlights.focusRevision;
        } else if (highlights.focusRevision != _lastHandledHighlightRevision) {
          _lastHandledHighlightRevision = highlights.focusRevision;
          if (highlights.orderedActiveTargets.isNotEmpty) {
            autoSwitchIndex = _resolveTabIndexForTargets(
              config,
              appearance,
              highlights.orderedActiveTargets,
            );
          }
        } else if (previousConfig != null &&
            previousConfig != config &&
            highlights.hasActiveHighlights) {
          autoSwitchIndex =
              _resolveTabIndexForTargets(
                config,
                appearance,
                highlights.orderedActiveTargets,
              ) ??
              _resolveTabIndexFromConfigDiff(previousConfig, config);
        }
        if (autoSwitchIndex != null && autoSwitchIndex != _selectedIndex) {
          _scheduleAutoTabSwitch(autoSwitchIndex);
        }

        _observeStaticBinding(config, listScope, repositoryStore);
        _observeDynamic(config, listScope, repositoryStore);

        final regions = _buildRegions(config, registry);
        final activeRegionIds = {for (final r in regions) r.id};
        final nativeConfig = _toNativeConfig(config, activeRegionIds);

        return NativeComponentEditor(
          id: widget.id,
          exportConfig: () => controller.value,
          behaviours: widget.behaviours,
          eventComponentType: 'tab',
          readValue: () => _selectedIndex,
          label: widget.label,
          menuType: 'Tab',
          menuIcon: Icons.tab_outlined,
          keyPrefix: 'super-tab',
          settingsTitle: 'Configurer les onglets',
          editSurface: true,
          config: nativeConfig,
          menuTooltip: (_) => formatSuperTabTooltip(
            title: editorComponentLabelOf(context)?.label ?? widget.label,
            config: config,
          ),
          regionTooltip: (_, region) => region == SuperTabConfig.tabsZone
              ? formatContainerStyleTooltip(
                  title: 'Zone Onglets',
                  style: config.tabBarStyle,
                )
              : null,
          onChanged: (nextNative) {
            controller.value = _fromNativeConfig(
              controller.value,
              nextNative,
              activeRegionIds,
            );
          },
          onConfigure: () => _openSettings(controller),
          onEditRegion: (region) => region == SuperTabConfig.tabsZone
              ? _openTabBarStyleEditor(controller)
              : _openSettings(controller),
          onRegionSelected: (regionId) =>
              _handleRegionSelected(regionId, controller.value),
          onSlotRemoved: (region, slot) =>
              _handleSlotRemoved(controller, registry, region, slot),
          registry: registry,
          slots: _providedSlots,
          regions: regions,
          builder: (context, editor) => LayoutBuilder(
            builder: (context, constraints) {
              if (config.mode == SuperTabMode.dynamic) {
                return _buildDynamicTabs(
                  context,
                  editor,
                  config,
                  registry,
                  listScope,
                  constraints,
                );
              }
              return _buildStaticTabs(
                context,
                editor,
                config,
                registry,
                constraints,
              );
            },
          ),
        );
      },
    );
  }
}

class _KeepAliveTabPage extends StatefulWidget {
  const _KeepAliveTabPage({required this.child, super.key});

  final Widget child;

  @override
  State<_KeepAliveTabPage> createState() => _KeepAliveTabPageState();
}

class _KeepAliveTabPageState extends State<_KeepAliveTabPage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return RepaintBoundary(child: widget.child);
  }
}
