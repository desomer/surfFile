/// Rail de navigation latéral éditable ([SuperNavigationRail]) basé sur `NavigationRail`.
///
/// Expose la région `destinations` (composants [SuperAction]) ainsi que les
/// propriétés natives éditables (`extended`, `minWidth`, `minExtendedWidth`,
/// `labelType`, `groupAlignment`, `elevation`, `backgroundColor`,
/// `indicatorColor`, `useIndicator`), tout en s'adaptant à la largeur allouée
/// par sa zone parente.
library;

import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import '../../../theme/theme_color.dart';

import '../super_component.dart';

import '../../../models/component_behavior.dart';
import '../../../models/component_tag_filter.dart';
import '../../../models/native_component_config.dart';
import '../../../models/native_property_descriptor.dart';
import '../../../models/registry.dart';
import '../../../models/super_action_config.dart';
import '../../../services/behaviors/behavior_dispatcher.dart';
import '../../../super_app.dart';
import '../../appearance/appearance_scope.dart';
import '../../editing/components/native_component_editor.dart';
import '../super_action.dart';
import '../super_layout/slot_implementation.dart';
import 'native_component_common.dart';

/// A native [NavigationRail] whose destinations are exclusively [SuperAction]
/// components converted into [NavigationRailDestination] entries.
class SuperNavigationRail extends SuperStatefulComponent<NativeComponentConfig?>
    implements NativePreferredSizeWidget {
  /// Descripteurs déclaratifs des propriétés éditables de [SuperNavigationRail].
  static const List<NativePropertyDescriptor> propertyDescriptors =
      superNavigationRailPropertyDescriptors;

  const SuperNavigationRail({
    this.id = 'root-navigationRail',
    this.label = 'Rail de navigation',
    this.destination,
    this.destinations = const [],
    this.selectedIndex = 0,
    this.onDestinationSelected,
    this.width = 72.0,
    this.minExtendedWidth = 256.0,
    this.extended = false,
    this.groupAlignment = -1.0,
    this.labelType,
    this.color,
    this.elevation,
    this.slots = const [],
    this.nativeConfig,
    this.onNativeSlotAdded,
    super.behaviours,
    super.key,
  }) : assert(width > 0 && width < double.infinity),
       assert(minExtendedWidth > 0 && minExtendedWidth < double.infinity),
       assert(selectedIndex >= 0);

  @override
  final String id;
  final String label;

  /// Shorthand for a single destination or the first destination entry.
  final SuperAction? destination;
  final List<SuperAction> destinations;
  final int selectedIndex;
  final ValueChanged<int>? onDestinationSelected;
  final double width;
  final double minExtendedWidth;
  final bool extended;
  final double groupAlignment;
  final NavigationRailLabelType? labelType;
  final Color? color;
  final double? elevation;
  final List<SlotImplementation> slots;
  final NativeComponentConfig? nativeConfig;
  @override
  NativeComponentConfig? get config => nativeConfig;
  final NativeSlotAddedCallback? onNativeSlotAdded;

  List<SuperAction> get _allDestinations => [?destination, ...destinations];

  NativeComponentConfig get _initialConfig =>
      nativeConfig ??
      NativeComponentConfig(
        regions: const {'destinations': true},
        placements: {
          if (_allDestinations.isNotEmpty)
            'destinations': [for (final item in _allDestinations) item.id],
        },
      );

  bool _extended(NativeComponentConfig config) =>
      config.boolProperty('extended') ?? extended;

  double _minWidth(NativeComponentConfig config) =>
      math.max(1.0, config.doubleProperty('minWidth') ?? width);

  double _minExtendedWidth(NativeComponentConfig config) => math.max(
    _minWidth(config),
    config.doubleProperty('minExtendedWidth') ?? minExtendedWidth,
  );

  double _currentWidthFor(NativeComponentConfig config) =>
      _extended(config) ? _minExtendedWidth(config) : _minWidth(config);

  double _groupAlignment(NativeComponentConfig config) =>
      (config.doubleProperty('groupAlignment') ?? groupAlignment).clamp(
        -1.0,
        1.0,
      );

  double? _elevation(NativeComponentConfig config) {
    final value = config.doubleProperty('elevation') ?? elevation;
    return value == null ? null : math.max(0.0, value);
  }

  bool _useIndicator(NativeComponentConfig config) =>
      config.boolProperty('useIndicator') ?? true;

  Color? _backgroundColor(NativeComponentConfig config) =>
      config.colorProperty('backgroundColor') ?? color;

  Color? _indicatorColor(
    NativeComponentConfig config, {
    required bool useIndicator,
  }) => useIndicator ? config.colorProperty('indicatorColor') : null;

  NavigationRailLabelType _labelType(
    NativeComponentConfig config, {
    required bool isExtended,
  }) {
    if (isExtended) return NavigationRailLabelType.none;
    return switch (config.stringProperty('labelType')) {
      'none' => NavigationRailLabelType.none,
      'selected' => NavigationRailLabelType.selected,
      'all' => NavigationRailLabelType.all,
      _ => labelType ?? NavigationRailLabelType.all,
    };
  }

  @override
  Size get preferredSize => Size.fromWidth(_currentWidthFor(_initialConfig));

  @override
  Size preferredSizeIn(BuildContext context) {
    final config =
        _controller(context)?.value ??
        AppearanceScope.of(context)
            .nativeComponent(id, fallback: _initialConfig);
    return Size.fromWidth(
      _currentWidthFor(config) + MediaQuery.paddingOf(context).left,
    );
  }

  ValueNotifier<NativeComponentConfig>? _controller(BuildContext context) {
    final registry = SuperApp.maybeOf(context)?.registry;
    return registry?.nativeComponentController(id, fallback: _initialConfig);
  }

  @override
  Listenable? sizeListenable(BuildContext context) => _controller(context);

  @override
  State<SuperNavigationRail> createState() => _SuperNavigationRailState();
}

class _SuperNavigationRailState extends State<SuperNavigationRail> {
  late final _localConfig = ValueNotifier(widget._initialConfig);
  late int _selectedIndex = widget.selectedIndex;

  @override
  void didUpdateWidget(SuperNavigationRail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedIndex != oldWidget.selectedIndex) {
      _selectedIndex = widget.selectedIndex;
    }
  }

  Map<String, SuperAction> get _suppliedActions => suppliedActionDestinationMap(
    widget._allDestinations,
    widget.slots,
    context,
  );

  List<SlotImplementation> get _slots =>
      buildActionDestinationSlots(widget._allDestinations, widget.slots);

  NativeComponentConfig _added(
    NativeComponentConfig config,
    String region,
    String id,
    SlotImplementation slot,
    List<SlotImplementation> siblings,
  ) {
    return widget.onNativeSlotAdded?.call(config, region, id, slot, siblings) ??
        config;
  }

  @override
  Widget build(BuildContext context) {
    final registry = SuperApp.maybeOf(context)?.registry;
    final controller = widget._controller(context) ?? _localConfig;

    return ValueListenableBuilder<NativeComponentConfig>(
      valueListenable: controller,
      builder: (context, config, _) {
        final effectiveExtended = widget._extended(config);
        final effectiveMinWidth = widget._minWidth(config);
        final effectiveMinExtendedWidth = widget._minExtendedWidth(config);
        final currentWidth = widget._currentWidthFor(config);
        final effectiveElevation = widget._elevation(config);
        final effectiveBackgroundColor = widget._backgroundColor(config);
        final effectiveUseIndicator = widget._useIndicator(config);
        final effectiveIndicatorColor = widget._indicatorColor(
          config,
          useIndicator: effectiveUseIndicator,
        );
        final regions = [
          NativeRegion(
            'destinations',
            'Destinations',
            axis: Axis.vertical,
            expand: true,
            emptySize: Size(currentWidth, 120),
            tagFilter: const ComponentTagFilter(include: {'action'}),
          ),
        ];

        return NativeComponentEditor(
          id: widget.id,
          behaviours: widget.behaviours,
          eventComponentType: 'navigationRail',
          readValue: () => _selectedIndex,
          eventData: () => {'value': _selectedIndex, 'index': _selectedIndex},
          label: widget.label,
          menuType: 'NavigationRail',
          keyPrefix: 'super-navigation-rail',
          settingsTitle: 'Configurer le rail de navigation',
          editSurface: true,
          config: config,
          onChanged: (value) => controller.value = value,
          registry: registry,
          slots: _slots,
          onSlotAdded: _added,
          regions: regions,
          propertyDescriptors: SuperNavigationRail.propertyDescriptors,
          isPropertyAvailable: (cfg, descriptor) =>
              descriptor.id != 'labelType' || !widget._extended(cfg),
          builder: (context, editor) {
            if (!editor.visible('destinations')) {
              return const SizedBox.shrink();
            }
            final slots = editor.slotsFor('destinations');
            final supplied = _suppliedActions;
            if (slots.isEmpty) {
              return Material(
                color:
                    effectiveBackgroundColor ??
                    Theme.of(context).colorScheme.surface,
                elevation: effectiveElevation ?? 0,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minWidth: currentWidth),
                  child: SafeArea(
                    right: false,
                    child: editor.region('destinations'),
                  ),
                ),
              );
            }
            final routeListenable = currentRouteListenable(context);
            return ListenableBuilder(
              listenable: Listenable.merge([
                ?routeListenable,
                for (final slot in slots)
                  if (registry != null)
                    registry.actionController(
                      slot.id,
                      fallback:
                          supplied[slot.id]?.config ??
                          const SuperActionConfig(),
                    ),
              ]),
              builder: (context, _) {
                final routeIndex = activeDestinationIndexForRoute(
                  context,
                  slots,
                  supplied,
                );
                final effectiveIndex = (routeIndex ?? _selectedIndex).clamp(
                  0,
                  slots.length - 1,
                );
                final effectiveLabelType = widget._labelType(
                  config,
                  isExtended: effectiveExtended,
                );
                final railDestinations = [
                  for (final slot in slots)
                    () {
                      final fallback =
                          supplied[slot.id]?.config ??
                          const SuperActionConfig();
                      final actionConfig =
                          registry
                              ?.actionController(slot.id, fallback: fallback)
                              .value ??
                          fallback;
                      return NavigationRailDestination(
                        icon: SuperActionNavigationScope(
                          part: SuperActionNavigationPart.icon,
                          child: editor.slotItem('destinations', slot),
                        ),
                        label: Text(
                          actionConfig.label,
                          key: ValueKey('super-action-label-${slot.id}'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: Registry.resolveEffectiveFontFamily(
                              actionConfig.fontFamily,
                            ),
                            fontSize: actionConfig.fontSize,
                            fontWeight: actionConfig.fontWeight,
                            fontStyle: actionConfig.italic == null
                                ? null
                                : (actionConfig.italic!
                                      ? FontStyle.italic
                                      : FontStyle.normal),
                            color: actionConfig.color.resolveTheme(context),
                            letterSpacing: actionConfig.letterSpacing,
                          ),
                        ),
                        disabled: !actionConfig.enabled,
                      );
                    }(),
                ];
                return LayoutBuilder(
                  builder: (context, constraints) {
                    final double resolvedMinWidth;
                    final double resolvedMinExtendedWidth;
                    if (constraints.hasTightWidth &&
                        constraints.maxWidth.isFinite) {
                      final targetWidth = math.max(1.0, constraints.maxWidth);
                      resolvedMinWidth = effectiveExtended
                          ? math.min(effectiveMinWidth, targetWidth)
                          : targetWidth;
                      resolvedMinExtendedWidth = math.max(
                        resolvedMinWidth,
                        targetWidth,
                      );
                    } else if (constraints.hasBoundedWidth &&
                        constraints.maxWidth.isFinite) {
                      final maxWidth = math.max(1.0, constraints.maxWidth);
                      resolvedMinWidth = math.min(effectiveMinWidth, maxWidth);
                      resolvedMinExtendedWidth = math.max(
                        resolvedMinWidth,
                        math.min(effectiveMinExtendedWidth, maxWidth),
                      );
                    } else {
                      resolvedMinWidth = effectiveMinWidth;
                      resolvedMinExtendedWidth = effectiveMinExtendedWidth;
                    }
                    return editor.region(
                      'destinations',
                      child: NavigationRail(
                        selectedIndex: effectiveIndex,
                        extended: effectiveExtended,
                        minWidth: resolvedMinWidth,
                        minExtendedWidth: resolvedMinExtendedWidth,
                        groupAlignment: widget._groupAlignment(config),
                        labelType: effectiveLabelType,
                        backgroundColor:
                            effectiveBackgroundColor ?? Colors.transparent,
                        elevation: effectiveElevation,
                        useIndicator: effectiveUseIndicator,
                        indicatorColor: effectiveIndicatorColor,
                        destinations: railDestinations,
                        onDestinationSelected: (index) {
                          final slot = slots[index];
                          final action = supplied[slot.id];
                          final fallback =
                              action?.config ?? const SuperActionConfig();
                          final actionConfig =
                              registry
                                  ?.actionController(
                                    slot.id,
                                    fallback: fallback,
                                  )
                                  .value ??
                              fallback;
                          if (!actionConfig.enabled) return;
                          final previousIndex = effectiveIndex;
                          setState(() => _selectedIndex = index);
                          widget.onDestinationSelected?.call(index);
                          executeSuperActionClick(
                            context,
                            slot.id,
                            onPressed: action?.onPressed,
                            behaviours: action?.behaviours,
                          );
                          unawaited(
                            BehaviorDispatcher.dispatch(
                              context,
                              componentId: widget.id,
                              componentType: 'navigationRail',
                              event: BehaviorEvent.onSelected,
                              data: {
                                'index': index,
                                'previousIndex': previousIndex,
                                'destinationId': slot.id,
                              },
                              behaviors: widget.behaviours,
                            ),
                          );
                          unawaited(
                            BehaviorDispatcher.dispatch(
                              context,
                              componentId: slot.id,
                              componentType: 'action',
                              event: BehaviorEvent.onSelected,
                              data: {
                                'index': index,
                                'previousIndex': previousIndex,
                              },
                              behaviors: action?.behaviours,
                            ),
                          );
                        },
                      ),
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }

  @override
  void dispose() {
    _localConfig.dispose();
    super.dispose();
  }
}
