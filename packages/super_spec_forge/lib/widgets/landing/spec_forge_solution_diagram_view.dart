/// Vue interactive de l'onglet « Solution » de `SpecForge` : schéma de workflow
/// à 3 couloirs par persona (Product, Architecte, Product Engineer), socle
/// transverse, flèches courbes dynamiques, repères visuels `+ SpecForge` pour
/// les zones complémentaires ajoutées et cartes flottantes détaillées au survol
/// ([SpecForgeSolutionDiagramView]).
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'spec_forge_solution_nodes.dart';

/// Schéma interactif de la solution `SpecForge` affiché dans l'onglet « Solution »
/// de la page de présentation produit.
class SpecForgeSolutionDiagramView extends StatefulWidget {
  /// Crée le schéma interactif de la solution SpecForge.
  const SpecForgeSolutionDiagramView({
    this.onOpenDestination,
    super.key,
  });

  /// Callback optionnel déclenché lors du clic sur un bouton de raccourci
  /// dans une carte flottante pour ouvrir l'écran SpecForge correspondant.
  final ValueChanged<SpecForgeSolutionDestination>? onOpenDestination;

  @override
  State<SpecForgeSolutionDiagramView> createState() =>
      _SpecForgeSolutionDiagramViewState();
}

class _SpecForgeSolutionDiagramViewState
    extends State<SpecForgeSolutionDiagramView> {
  static const Duration _hoverCloseDelay = Duration(milliseconds: 220);
  static const double _popoverWidth = 420;
  static const double _popoverMaxHeight = 460;
  static const double _popoverMargin = 14;

  final GlobalKey _viewportStackKey = GlobalKey();
  final Map<String, GlobalKey> _nodeKeys = <String, GlobalKey>{
    for (final node in SpecForgeSolutionCatalog.nodes) node.id: GlobalKey(),
  };

  SolutionPersonaLane? _selectedLaneFilter;
  String? _hoveredNodeId;
  String? _pinnedNodeId;
  bool _isHoveringPopover = false;
  Rect? _activeAnchorRect;
  Size _viewportSize = Size.zero;
  Timer? _hoverCloseTimer;

  String? get _activeNodeId => _pinnedNodeId ?? _hoveredNodeId;

  @override
  void dispose() {
    _hoverCloseTimer?.cancel();
    super.dispose();
  }

  void _cancelHoverClose() {
    _hoverCloseTimer?.cancel();
    _hoverCloseTimer = null;
  }

  Rect? _measureNodeInViewport(String nodeId) {
    final stackContext = _viewportStackKey.currentContext;
    final nodeContext = _nodeKeys[nodeId]?.currentContext;
    if (stackContext == null || nodeContext == null) return null;
    final stackBox = stackContext.findRenderObject() as RenderBox?;
    final nodeBox = nodeContext.findRenderObject() as RenderBox?;
    if (stackBox == null ||
        nodeBox == null ||
        !stackBox.hasSize ||
        !nodeBox.hasSize) {
      return null;
    }
    final topLeftGlobal = nodeBox.localToGlobal(Offset.zero);
    final topLeftLocal = stackBox.globalToLocal(topLeftGlobal);
    _viewportSize = stackBox.size;
    return topLeftLocal & nodeBox.size;
  }

  void _refreshActiveAnchor() {
    final id = _activeNodeId;
    if (id == null) return;
    final rect = _measureNodeInViewport(id);
    if (rect != null && mounted) {
      setState(() => _activeAnchorRect = rect);
    }
  }

  void _handleNodeHoverEnter(String nodeId) {
    _cancelHoverClose();
    if (_pinnedNodeId != null && _pinnedNodeId != nodeId) {
      // L'utilisateur a épinglé une fiche : on ne l'écrase pas par un simple survol.
      return;
    }
    final rect = _measureNodeInViewport(nodeId);
    setState(() {
      _hoveredNodeId = nodeId;
      _activeAnchorRect = rect;
    });
  }

  void _handleNodeHoverExit(String nodeId) {
    if (_pinnedNodeId != null) return;
    _cancelHoverClose();
    _hoverCloseTimer = Timer(_hoverCloseDelay, () {
      if (!mounted || _isHoveringPopover || _pinnedNodeId != null) return;
      if (_hoveredNodeId == nodeId) {
        setState(() {
          _hoveredNodeId = null;
          _activeAnchorRect = null;
        });
      }
    });
  }

  void _handleNodeTap(String nodeId) {
    _cancelHoverClose();
    if (_pinnedNodeId == nodeId) {
      setState(() {
        _pinnedNodeId = null;
        _hoveredNodeId = null;
        _activeAnchorRect = null;
      });
      return;
    }
    final rect = _measureNodeInViewport(nodeId);
    setState(() {
      _pinnedNodeId = nodeId;
      _hoveredNodeId = nodeId;
      _activeAnchorRect = rect;
    });
  }

  void _handlePopoverHoverEnter() {
    _cancelHoverClose();
    _isHoveringPopover = true;
  }

  void _handlePopoverHoverExit() {
    _isHoveringPopover = false;
    if (_pinnedNodeId != null) return;
    _cancelHoverClose();
    _hoverCloseTimer = Timer(_hoverCloseDelay, () {
      if (!mounted || _isHoveringPopover || _pinnedNodeId != null) return;
      setState(() {
        _hoveredNodeId = null;
        _activeAnchorRect = null;
      });
    });
  }

  void _dismissPopover() {
    _cancelHoverClose();
    if (_pinnedNodeId == null && _hoveredNodeId == null) return;
    setState(() {
      _pinnedNodeId = null;
      _hoveredNodeId = null;
      _isHoveringPopover = false;
      _activeAnchorRect = null;
    });
  }

  Color _laneAccentColor(
    SolutionPersonaLane lane,
    ColorScheme colors,
    bool isDark,
  ) => switch (lane) {
    SolutionPersonaLane.product =>
      isDark ? const Color(0xFFFFB74D) : const Color(0xFFD97706),
    SolutionPersonaLane.architect => colors.primary,
    SolutionPersonaLane.engineer =>
      isDark ? const Color(0xFF4DD0E1) : const Color(0xFF0E7490),
    SolutionPersonaLane.transverse => colors.tertiary,
  };

  Offset _computePopoverOffset(SolutionNodeSpec node, Rect anchor, Size viewport) {
    final cardW = math.min(_popoverWidth, viewport.width - _popoverMargin * 2);
    final cardH = math.min(
      _popoverMaxHeight,
      viewport.height - _popoverMargin * 2,
    );

    double left;
    double top;

    if (node.lane == SolutionPersonaLane.transverse) {
      // Pour le socle transverse en bas : placer juste au-dessus du bloc.
      left = anchor.center.dx - cardW / 2;
      top = anchor.top - cardH - 12;
      if (top < _popoverMargin) {
        top = anchor.bottom + 12;
      }
    } else if (node.lane == SolutionPersonaLane.engineer) {
      // Colonne de droite : ouvrir la carte à gauche du bloc.
      left = anchor.left - cardW - 14;
      top = anchor.top - 12;
      if (left < _popoverMargin) {
        left = anchor.center.dx - cardW / 2;
        top = anchor.bottom + 12;
      }
    } else {
      // Colonnes Product & Architecte : ouvrir à droite du bloc si la place suffit.
      left = anchor.right + 14;
      top = anchor.top - 12;
      if (left + cardW + _popoverMargin > viewport.width) {
        left = anchor.left - cardW - 14;
      }
      if (left < _popoverMargin) {
        left = anchor.center.dx - cardW / 2;
        top = anchor.bottom + 12;
      }
    }

    final maxLeft = math.max(_popoverMargin, viewport.width - cardW - _popoverMargin);
    final maxTop = math.max(_popoverMargin, viewport.height - cardH - _popoverMargin);
    return Offset(
      left.clamp(_popoverMargin, maxLeft),
      top.clamp(_popoverMargin, maxTop),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final activeId = _activeNodeId;
    final activeNode =
        activeId != null ? SpecForgeSolutionCatalog.findById(activeId) : null;
    final connectedIds = activeId != null
        ? SpecForgeSolutionCatalog.connectedNodeIds(activeId)
        : const <String>{};

    return Column(
      key: const ValueKey('solution-diagram-root'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildTopToolbar(theme, colors, isDark),
        Divider(
          height: 1,
          thickness: 1,
          color: colors.outlineVariant.withValues(alpha: 0.6),
        ),
        Expanded(
          child: Stack(
            key: _viewportStackKey,
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: _dismissPopover,
                  child: NotificationListener<ScrollNotification>(
                    onNotification: (_) {
                      if (_activeNodeId != null) {
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          _refreshActiveAnchor();
                        });
                      }
                      return false;
                    },
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        const sideMargin = 16.0;
                        final targetWidth = math.max(
                          SpecForgeSolutionCatalog.canvasWidth,
                          constraints.maxWidth - sideMargin * 2,
                        );
                        final layout = _SolutionResponsiveLayout.compute(
                          targetWidth,
                        );
                        final needsHorizontalScroll =
                            layout.canvasWidth >
                            constraints.maxWidth - sideMargin * 2 + 0.5;
                        final surface = _buildCanvasSurface(
                          layout: layout,
                          theme: theme,
                          colors: colors,
                          isDark: isDark,
                          activeId: activeId,
                          connectedIds: connectedIds,
                        );
                        return SingleChildScrollView(
                          key: const ValueKey('solution-diagram-v-scroll'),
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          child: needsHorizontalScroll
                              ? SingleChildScrollView(
                                  key: const ValueKey(
                                    'solution-diagram-h-scroll',
                                  ),
                                  scrollDirection: Axis.horizontal,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: sideMargin,
                                  ),
                                  child: surface,
                                )
                              : Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: sideMargin,
                                  ),
                                  child: Center(child: surface),
                                ),
                        );
                      },
                    ),
                  ),
                ),
              ),
              if (activeNode != null && _activeAnchorRect != null)
                Builder(
                  builder: (context) {
                    final viewport = _viewportSize == Size.zero
                        ? MediaQuery.sizeOf(context)
                        : _viewportSize;
                    final offset = _computePopoverOffset(
                      activeNode,
                      _activeAnchorRect!,
                      viewport,
                    );
                    final maxCardWidth = math.min(
                      _popoverWidth,
                      math.max(260.0, viewport.width - _popoverMargin * 2),
                    );
                    final availableHeight = math.max(
                      180.0,
                      viewport.height - offset.dy - _popoverMargin,
                    );
                    final maxCardHeight = math.min(
                      _popoverMaxHeight,
                      availableHeight,
                    );
                    return Positioned(
                      left: offset.dx,
                      top: offset.dy,
                      child: MouseRegion(
                        onEnter: (_) => _handlePopoverHoverEnter(),
                        onExit: (_) => _handlePopoverHoverExit(),
                        child: _SolutionFloatingDetailCard(
                          key: ValueKey('solution-popover-${activeNode.id}'),
                          node: activeNode,
                          accentColor: _laneAccentColor(
                            activeNode.lane,
                            colors,
                            isDark,
                          ),
                          isPinned: _pinnedNodeId == activeNode.id,
                          maxWidth: maxCardWidth,
                          maxHeight: maxCardHeight,
                          onClose: _dismissPopover,
                          onSelectRelatedNode: _handleNodeTap,
                          onOpenDestination: widget.onOpenDestination,
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTopToolbar(
    ThemeData theme,
    ColorScheme colors,
    bool isDark,
  ) {
    final amberBg = isDark
        ? const Color(0xFFFFB74D).withValues(alpha: 0.24)
        : const Color(0xFFFAD7B2);
    final amberBorder = isDark
        ? const Color(0xFFFFB74D).withValues(alpha: 0.7)
        : const Color(0xFFD97706);

    return Container(
      color: colors.surfaceContainerLow,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      child: Wrap(
        spacing: 20,
        runSpacing: 10,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Workflow interactif & cartographie de la solution SpecForge',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colors.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Survolez chaque bloc ou passerelle de flux pour afficher le détail · Cliquez pour épingler et accéder aux raccourcis.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _buildFilterChip(
                label: 'Tous les personas',
                selected: _selectedLaneFilter == null,
                chipKey: const ValueKey('solution-filter-all'),
                onTap: () => setState(() => _selectedLaneFilter = null),
                colors: colors,
                theme: theme,
              ),
              for (final lane in const <SolutionPersonaLane>[
                SolutionPersonaLane.product,
                SolutionPersonaLane.architect,
                SolutionPersonaLane.engineer,
              ])
                _buildFilterChip(
                  label: lane.label,
                  icon: lane.icon,
                  accent: _laneAccentColor(lane, colors, isDark),
                  selected: _selectedLaneFilter == lane,
                  chipKey: ValueKey('solution-filter-${lane.id}'),
                  onTap: () => setState(() {
                    _selectedLaneFilter =
                        _selectedLaneFilter == lane ? null : lane;
                  }),
                  colors: colors,
                  theme: theme,
                ),
            ],
          ),
          Wrap(
            key: const ValueKey('solution-diagram-legend'),
            spacing: 14,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _LegendItem(
                swatchColor: amberBg,
                borderColor: amberBorder,
                label: 'Point d’entrée',
              ),
              _LegendItem(
                swatchColor: colors.surfaceContainerLowest,
                borderColor: colors.outline,
                label: 'Bloc du schéma',
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: colors.primaryContainer,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: colors.primary.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Text(
                      '+ SpecForge',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: colors.onPrimaryContainer,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Zone complémentaire ajoutée',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip({
    required String label,
    required bool selected,
    required Key chipKey,
    required VoidCallback onTap,
    required ColorScheme colors,
    required ThemeData theme,
    IconData? icon,
    Color? accent,
  }) {
    final effectiveAccent = accent ?? colors.primary;
    return Material(
      key: chipKey,
      color: selected
          ? effectiveAccent.withValues(alpha: 0.16)
          : colors.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(999),
        side: BorderSide(
          color: selected
              ? effectiveAccent
              : colors.outlineVariant.withValues(alpha: 0.8),
          width: selected ? 1.4 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 14,
                  color: selected ? effectiveAccent : colors.onSurfaceVariant,
                ),
                const SizedBox(width: 5),
              ],
              Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? colors.onSurface : colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCanvasSurface({
    required _SolutionResponsiveLayout layout,
    required ThemeData theme,
    required ColorScheme colors,
    required bool isDark,
    required String? activeId,
    required Set<String> connectedIds,
  }) {
    final canvasBg = isDark
        ? colors.surfaceContainerLowest
        : const Color(0xFFFAFAFC);

    return Container(
      key: const ValueKey('solution-diagram-canvas'),
      width: layout.canvasWidth,
      height: SpecForgeSolutionCatalog.canvasHeight,
      decoration: BoxDecoration(
        color: canvasBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: colors.outlineVariant.withValues(alpha: 0.8),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.05),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _SolutionCanvasPainter(
                layout: layout,
                colors: colors,
                isDark: isDark,
                activeNodeId: activeId,
                selectedLaneFilter: _selectedLaneFilter,
                laneAccentResolver: (lane) =>
                    _laneAccentColor(lane, colors, isDark),
              ),
            ),
          ),
          // Libellé du socle transverse au-dessus des cartes inférieures.
          Positioned(
            left: layout.outerPad,
            top: SpecForgeSolutionCatalog.transverseDividerY + 10,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.layers_outlined,
                  size: 14,
                  color: colors.tertiary,
                ),
                const SizedBox(width: 6),
                Text(
                  'SOCLE TRANSVERSE SPECFORGE · ACTIF SUR LES 3 PERSONAS',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.9,
                    color: colors.tertiary,
                  ),
                ),
              ],
            ),
          ),
          for (final node in SpecForgeSolutionCatalog.nodes)
            Positioned.fromRect(
              rect: layout.rectFor(node),
              child: _buildNodeCard(
                node: node,
                theme: theme,
                colors: colors,
                isDark: isDark,
                activeId: activeId,
                connectedIds: connectedIds,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildNodeCard({
    required SolutionNodeSpec node,
    required ThemeData theme,
    required ColorScheme colors,
    required bool isDark,
    required String? activeId,
    required Set<String> connectedIds,
  }) {
    final accent = _laneAccentColor(node.lane, colors, isDark);
    final isActive = activeId == node.id;
    final isConnected = activeId != null && connectedIds.contains(node.id);
    final matchesLaneFilter =
        _selectedLaneFilter == null ||
        node.lane == _selectedLaneFilter ||
        node.lane == SolutionPersonaLane.transverse ||
        node.kind == SolutionNodeKind.flowGateway;

    double opacity = 1.0;
    if (!matchesLaneFilter) {
      opacity = 0.28;
    } else if (activeId != null && !isConnected) {
      opacity = 0.45;
    }

    final Color backgroundColor;
    final Color borderColor;
    final double borderRadius;
    double borderWidth = isActive ? 2.2 : (isConnected ? 1.6 : 1.15);

    switch (node.kind) {
      case SolutionNodeKind.personaHeader:
        backgroundColor = isActive
            ? accent.withValues(alpha: isDark ? 0.24 : 0.14)
            : colors.surfaceContainerLow;
        borderColor = isActive ? accent : accent.withValues(alpha: 0.65);
        borderRadius = 14;
      case SolutionNodeKind.entryPoint:
        backgroundColor = isDark
            ? const Color(0xFFFFB74D).withValues(alpha: isActive ? 0.30 : 0.20)
            : (isActive ? const Color(0xFFF6C690) : const Color(0xFFFAD7B2));
        borderColor = isActive
            ? (isDark ? const Color(0xFFFFCC80) : const Color(0xFFB45309))
            : (isDark
                  ? const Color(0xFFFFB74D).withValues(alpha: 0.65)
                  : const Color(0xFFD97706));
        borderRadius = node.id == 'issue_qualification' ? 18 : 10;
      case SolutionNodeKind.coreStep:
        backgroundColor = isActive
            ? Color.lerp(
                colors.surfaceContainerLowest,
                accent,
                isDark ? 0.16 : 0.08,
              )!
            : (isDark
                  ? colors.surfaceContainerLow
                  : colors.surfaceContainerLowest);
        borderColor = isActive
            ? accent
            : (isConnected ? accent.withValues(alpha: 0.7) : colors.outline);
        borderRadius = node.id == 'spec_process' ? 16 : 10;
      case SolutionNodeKind.addedZone:
        backgroundColor = isActive
            ? Color.lerp(
                colors.surfaceContainerLow,
                accent,
                isDark ? 0.20 : 0.12,
              )!
            : Color.lerp(
                colors.surfaceContainerLow,
                accent,
                isDark ? 0.08 : 0.045,
              )!;
        borderColor = isActive
            ? accent
            : accent.withValues(alpha: isDark ? 0.55 : 0.45);
        borderRadius = 12;
      case SolutionNodeKind.flowGateway:
        backgroundColor = isActive
            ? accent
            : Color.lerp(
                colors.surfaceContainerHigh,
                accent,
                isDark ? 0.22 : 0.14,
              )!;
        borderColor = accent;
        borderRadius = 14;
        borderWidth = isActive ? 2.0 : 1.3;
    }

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 160),
      opacity: opacity,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => _handleNodeHoverEnter(node.id),
        onExit: (_) => _handleNodeHoverExit(node.id),
        child: GestureDetector(
          onTap: () => _handleNodeTap(node.id),
          child: AnimatedContainer(
            key: _nodeKeys[node.id],
            duration: const Duration(milliseconds: 160),
            decoration: BoxDecoration(
              color: backgroundColor,
              borderRadius: BorderRadius.circular(borderRadius),
              border: Border.all(color: borderColor, width: borderWidth),
              boxShadow: [
                if (isActive)
                  BoxShadow(
                    color: accent.withValues(alpha: isDark ? 0.34 : 0.22),
                    blurRadius: 14,
                    offset: const Offset(0, 4),
                  )
                else
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.18 : 0.04),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
              ],
            ),
            child: KeyedSubtree(
              key: ValueKey('solution-node-${node.id}'),
              child: switch (node.kind) {
                SolutionNodeKind.personaHeader => _buildPersonaHeaderContent(
                  node,
                  theme,
                  colors,
                  accent,
                ),
                SolutionNodeKind.flowGateway => _buildFlowGatewayContent(
                  node,
                  theme,
                  colors,
                  accent,
                  isActive,
                ),
                _ => _buildStandardNodeContent(
                  node,
                  theme,
                  colors,
                  accent,
                  isDark,
                ),
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPersonaHeaderContent(
    SolutionNodeSpec node,
    ThemeData theme,
    ColorScheme colors,
    Color accent,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(node.icon, size: 17, color: accent),
          ),
          const SizedBox(width: 9),
          Flexible(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  node.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: colors.onSurface,
                  ),
                ),
                Flexible(
                  child: Text(
                    node.shortSubtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 10.5,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFlowGatewayContent(
    SolutionNodeSpec node,
    ThemeData theme,
    ColorScheme colors,
    Color accent,
    bool isActive,
  ) {
    final fg = isActive ? colors.onPrimary : colors.onSurface;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            node.icon,
            size: 16,
            color: isActive ? colors.onPrimary : accent,
          ),
          const SizedBox(height: 2),
          Flexible(
            child: Text(
              node.shortSubtitle,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                height: 1.15,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStandardNodeContent(
    SolutionNodeSpec node,
    ThemeData theme,
    ColorScheme colors,
    Color accent,
    bool isDark,
  ) {
    final titleColor = node.kind == SolutionNodeKind.entryPoint && !isDark
        ? const Color(0xFF3E2206)
        : colors.onSurface;
    final subtitleColor = node.kind == SolutionNodeKind.entryPoint && !isDark
        ? const Color(0xFF5C3812)
        : colors.onSurfaceVariant;
    final iconColor = node.kind == SolutionNodeKind.entryPoint && !isDark
        ? const Color(0xFFB45309)
        : accent;

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(node.icon, size: 17, color: iconColor),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  node.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    height: 1.18,
                    color: titleColor,
                  ),
                ),
              ),
              if (node.isAddedZone) ...[
                const SizedBox(width: 6),
                Container(
                  key: ValueKey('solution-added-badge-${node.id}'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: isDark ? 0.24 : 0.14),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: accent.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Text(
                    '+ SpecForge',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      color: isDark ? accent : colors.onSurface,
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (node.shortSubtitle.isNotEmpty) ...[
            const SizedBox(height: 4),
            Flexible(
              child: Text(
                node.shortSubtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 11.5,
                  height: 1.25,
                  color: subtitleColor,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({
    required this.swatchColor,
    required this.borderColor,
    required this.label,
  });

  final Color swatchColor;
  final Color borderColor;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            color: swatchColor,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: borderColor, width: 1.2),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// Carte flottante détaillée affichée au survol ou au clic sur une zone du schéma.
class _SolutionFloatingDetailCard extends StatelessWidget {
  const _SolutionFloatingDetailCard({
    required this.node,
    required this.accentColor,
    required this.isPinned,
    required this.maxWidth,
    required this.maxHeight,
    required this.onClose,
    required this.onSelectRelatedNode,
    this.onOpenDestination,
    super.key,
  });

  final SolutionNodeSpec node;
  final Color accentColor;
  final bool isPinned;
  final double maxWidth;
  final double maxHeight;
  final VoidCallback onClose;
  final ValueChanged<String> onSelectRelatedNode;
  final ValueChanged<SpecForgeSolutionDestination>? onOpenDestination;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: maxWidth,
        maxHeight: maxHeight,
      ),
      child: Material(
        elevation: 10,
        shadowColor: Colors.black.withValues(alpha: isDark ? 0.55 : 0.22),
        color: colors.surfaceContainerHigh,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: accentColor.withValues(alpha: 0.65),
            width: 1.4,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // En-tête : badges Persona / Complément + bouton fermer/épinglé.
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: accentColor.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      node.lane.icon,
                                      size: 12,
                                      color: accentColor,
                                    ),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        node.lane.fullTitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                              color: isDark
                                                  ? accentColor
                                                  : colors.onSurface,
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (node.isAddedZone)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colors.primaryContainer,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    '+ SpecForge',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: colors.onPrimaryContainer,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        if (isPinned)
                          Padding(
                            padding: const EdgeInsets.only(right: 4, top: 2),
                            child: Icon(
                              Icons.push_pin_rounded,
                              size: 15,
                              color: accentColor,
                            ),
                          ),
                        InkWell(
                          key: const ValueKey('solution-popover-close-btn'),
                          borderRadius: BorderRadius.circular(999),
                          onTap: onClose,
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: Icon(
                              Icons.close_rounded,
                              size: 16,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    // Titre complet + icône.
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: accentColor.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(node.icon, size: 20, color: accentColor),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            node.title,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                              height: 1.25,
                              color: colors.onSurface,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    // Explication détaillée.
                    Text(
                      node.detailedSummary,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 12.5,
                        height: 1.48,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Ce que SpecForge propose concrètement :',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colors.onSurface,
                      ),
                    ),
                    const SizedBox(height: 6),
                    for (var i = 0; i < node.capabilities.length; i++) ...[
                      if (i > 0) const SizedBox(height: 5),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Icon(
                              Icons.check_circle_outline_rounded,
                              size: 13.5,
                              color: accentColor,
                            ),
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              node.capabilities[i],
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 12,
                                height: 1.38,
                                color: colors.onSurface,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (node.upstreamIds.isNotEmpty ||
                        node.downstreamIds.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Divider(
                        height: 1,
                        color: colors.outlineVariant.withValues(alpha: 0.7),
                      ),
                      const SizedBox(height: 10),
                      if (node.upstreamIds.isNotEmpty)
                        _buildLinksRow(
                          theme: theme,
                          colors: colors,
                          label: 'Alimenté par :',
                          ids: node.upstreamIds,
                          icon: Icons.south_east_rounded,
                        ),
                      if (node.upstreamIds.isNotEmpty &&
                          node.downstreamIds.isNotEmpty)
                        const SizedBox(height: 6),
                      if (node.downstreamIds.isNotEmpty)
                        _buildLinksRow(
                          theme: theme,
                          colors: colors,
                          label: 'Alimente :',
                          ids: node.downstreamIds,
                          icon: Icons.arrow_forward_rounded,
                        ),
                    ],
                  ],
                ),
              ),
            ),
            if (node.actions.isNotEmpty && onOpenDestination != null) ...[
              Divider(
                height: 1,
                color: colors.outlineVariant.withValues(alpha: 0.7),
              ),
              Container(
                color: colors.surfaceContainerHighest.withValues(alpha: 0.45),
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final action in node.actions)
                      action.primary
                          ? FilledButton.tonalIcon(
                              key: ValueKey(
                                'solution-action-${node.id}-${action.destination.name}',
                              ),
                              onPressed: () {
                                onClose();
                                onOpenDestination!(action.destination);
                              },
                              icon: Icon(action.icon, size: 15),
                              label: Text(action.label),
                              style: FilledButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                              ),
                            )
                          : OutlinedButton.icon(
                              key: ValueKey(
                                'solution-action-${node.id}-${action.destination.name}',
                              ),
                              onPressed: () {
                                onClose();
                                onOpenDestination!(action.destination);
                              },
                              icon: Icon(action.icon, size: 15),
                              label: Text(action.label),
                              style: OutlinedButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                              ),
                            ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildLinksRow({
    required ThemeData theme,
    required ColorScheme colors,
    required String label,
    required List<String> ids,
    required IconData icon,
  }) {
    return Wrap(
      spacing: 6,
      runSpacing: 5,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            fontWeight: FontWeight.w700,
            color: colors.onSurfaceVariant,
          ),
        ),
        for (final id in ids)
          if (SpecForgeSolutionCatalog.findById(id) case final related?)
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => onSelectRelatedNode(related.id),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: colors.outlineVariant.withValues(alpha: 0.8),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 11, color: colors.primary),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        related.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 10.5,
                          color: colors.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}

/// Géométrie responsive du schéma « Solution » qui étire proprement les 3
/// couloirs et le socle transverse sur toute la largeur disponible de l'écran.
class _SolutionResponsiveLayout {
  const _SolutionResponsiveLayout({
    required this.canvasWidth,
    required this.outerPad,
    required this.divider1X,
    required this.divider2X,
    required this.rects,
  });

  factory _SolutionResponsiveLayout.compute(double canvasWidth) {
    final outerPad = canvasWidth >= 1600 ? 32.0 : 24.0;
    final gatewayWidth = canvasWidth >= 1600 ? 114.0 : 98.0;
    final gatewayGap = (canvasWidth * 0.115).clamp(156.0, 240.0);
    final laneWidth = (canvasWidth - outerPad * 2 - gatewayGap * 2) / 3;

    final lane1Left = outerPad;
    final divider1X = lane1Left + laneWidth + gatewayGap / 2;
    final lane2Left = lane1Left + laneWidth + gatewayGap;
    final divider2X = lane2Left + laneWidth + gatewayGap / 2;
    final lane3Left = lane2Left + laneWidth + gatewayGap;

    final personaHeaderWidth = math.min(
      laneWidth - 16,
      math.max(276.0, laneWidth * 0.64),
    );

    const transverseGap = 22.0;
    final transverseCardWidth =
        (canvasWidth - outerPad * 2 - transverseGap * 2) / 3;
    const transverseOrder = <String>[
      'transverse_agents_mcp',
      'transverse_local_git',
      'transverse_prism_ui',
      'transverse_collab_workshops',
      'transverse_moderation',
      'transverse_si_impact',
    ];

    final rects = <String, Rect>{};
    for (final node in SpecForgeSolutionCatalog.nodes) {
      final base = node.rect;
      if (node.kind == SolutionNodeKind.flowGateway) {
        final centerX = node.id == 'gateway_promotion' ? divider1X : divider2X;
        rects[node.id] = Rect.fromLTWH(
          centerX - gatewayWidth / 2,
          base.top,
          gatewayWidth,
          base.height,
        );
        continue;
      }

      if (node.lane == SolutionPersonaLane.transverse) {
        final index = transverseOrder.indexOf(node.id);
        final safeIndex = index < 0 ? 0 : index;
        final left = outerPad + safeIndex % 3 * (transverseCardWidth + transverseGap);
        rects[node.id] = Rect.fromLTWH(
          left,
          base.top,
          transverseCardWidth,
          base.height,
        );
        continue;
      }

      final laneLeft = switch (node.lane) {
        SolutionPersonaLane.product => lane1Left,
        SolutionPersonaLane.architect => lane2Left,
        SolutionPersonaLane.engineer => lane3Left,
        SolutionPersonaLane.transverse => lane1Left,
      };

      if (node.kind == SolutionNodeKind.personaHeader) {
        final left = laneLeft + (laneWidth - personaHeaderWidth) / 2;
        rects[node.id] = Rect.fromLTWH(
          left,
          base.top,
          personaHeaderWidth,
          base.height,
        );
      } else {
        rects[node.id] = Rect.fromLTWH(
          laneLeft,
          base.top,
          laneWidth,
          base.height,
        );
      }
    }

    return _SolutionResponsiveLayout(
      canvasWidth: canvasWidth,
      outerPad: outerPad,
      divider1X: divider1X,
      divider2X: divider2X,
      rects: rects,
    );
  }

  final double canvasWidth;
  final double outerPad;
  final double divider1X;
  final double divider2X;
  final Map<String, Rect> rects;

  Rect rectFor(SolutionNodeSpec node) => rects[node.id] ?? node.rect;
}

/// Peintre du fond quadrillé, des séparateurs de couloirs en pointillés et
/// des flèches courbes reliant les blocs du schéma « Solution ».
class _SolutionCanvasPainter extends CustomPainter {
  const _SolutionCanvasPainter({
    required this.layout,
    required this.colors,
    required this.isDark,
    required this.activeNodeId,
    required this.selectedLaneFilter,
    required this.laneAccentResolver,
  });

  final _SolutionResponsiveLayout layout;
  final ColorScheme colors;
  final bool isDark;
  final String? activeNodeId;
  final SolutionPersonaLane? selectedLaneFilter;
  final Color Function(SolutionPersonaLane lane) laneAccentResolver;

  @override
  void paint(Canvas canvas, Size size) {
    _paintBlueprintGrid(canvas, size);
    _paintLaneDividers(canvas, size);
    _paintEdges(canvas);
  }

  void _paintBlueprintGrid(Canvas canvas, Size size) {
    const step = 24.0;
    final gridPaint = Paint()
      ..color = colors.outlineVariant.withValues(alpha: isDark ? 0.14 : 0.30)
      ..strokeWidth = 0.7;

    for (double x = step; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = step; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
  }

  void _paintLaneDividers(Canvas canvas, Size size) {
    final dividerPaint = Paint()
      ..color = colors.outline.withValues(alpha: isDark ? 0.42 : 0.55)
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke;

    _drawDashedLine(
      canvas,
      Offset(layout.divider1X, 16),
      Offset(
        layout.divider1X,
        SpecForgeSolutionCatalog.transverseDividerY - 12,
      ),
      dividerPaint,
      dashLength: 7,
      gapLength: 6,
    );
    _drawDashedLine(
      canvas,
      Offset(layout.divider2X, 16),
      Offset(
        layout.divider2X,
        SpecForgeSolutionCatalog.transverseDividerY - 12,
      ),
      dividerPaint,
      dashLength: 7,
      gapLength: 6,
    );

    final horizontalDividerPaint = Paint()
      ..color = colors.tertiary.withValues(alpha: isDark ? 0.35 : 0.42)
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;
    _drawDashedLine(
      canvas,
      const Offset(18, SpecForgeSolutionCatalog.transverseDividerY),
      Offset(size.width - 18, SpecForgeSolutionCatalog.transverseDividerY),
      horizontalDividerPaint,
      dashLength: 6,
      gapLength: 5,
    );
  }

  void _paintEdges(Canvas canvas) {
    for (final edge in SpecForgeSolutionCatalog.edges) {
      final fromNode = SpecForgeSolutionCatalog.findById(edge.fromId);
      final toNode = SpecForgeSolutionCatalog.findById(edge.toId);
      if (fromNode == null || toNode == null) continue;

      final isHighlighted =
          activeNodeId != null &&
          (edge.fromId == activeNodeId || edge.toId == activeNodeId);
      final matchesFilter =
          selectedLaneFilter == null ||
          fromNode.lane == selectedLaneFilter ||
          toNode.lane == selectedLaneFilter;

      final Color strokeColor;
      final double strokeWidth;

      if (isHighlighted) {
        final activeNode = SpecForgeSolutionCatalog.findById(activeNodeId!);
        strokeColor = laneAccentResolver(
          activeNode?.lane ?? fromNode.lane,
        );
        strokeWidth = 2.5;
      } else if (!matchesFilter) {
        strokeColor = colors.outline.withValues(alpha: 0.16);
        strokeWidth = 1.1;
      } else if (activeNodeId != null) {
        strokeColor = colors.outline.withValues(alpha: 0.22);
        strokeWidth = 1.2;
      } else if (edge.isAddedFlow) {
        strokeColor = colors.primary.withValues(alpha: isDark ? 0.55 : 0.48);
        strokeWidth = 1.45;
      } else {
        strokeColor = colors.onSurfaceVariant.withValues(
          alpha: isDark ? 0.65 : 0.72,
        );
        strokeWidth = 1.65;
      }

      final start = _anchorPoint(
        layout.rectFor(fromNode),
        edge.fromSide,
        edge.fromOffset,
      );
      final end = _anchorPoint(
        layout.rectFor(toNode),
        edge.toSide,
        edge.toOffset,
      );

      final (ctrl1, ctrl2) = _controlPoints(
        start: start,
        end: end,
        fromSide: edge.fromSide,
        toSide: edge.toSide,
        bend: edge.curveBend,
      );

      final path = Path()
        ..moveTo(start.dx, start.dy)
        ..cubicTo(ctrl1.dx, ctrl1.dy, ctrl2.dx, ctrl2.dy, end.dx, end.dy);

      final paint = Paint()
        ..color = strokeColor
        ..strokeWidth = strokeWidth
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;

      if (edge.isAddedFlow && !isHighlighted) {
        _drawDashedPath(canvas, path, paint, dashLength: 5.5, gapLength: 4.5);
      } else {
        canvas.drawPath(path, paint);
      }

      // Pointe de flèche alignée avec la tangente finale de la courbe de Bézier.
      final tangent = Offset(end.dx - ctrl2.dx, end.dy - ctrl2.dy);
      final angle = tangent.distance > 0.001
          ? math.atan2(tangent.dy, tangent.dx)
          : math.atan2(end.dy - start.dy, end.dx - start.dx);
      _drawArrowhead(
        canvas,
        tip: end,
        angle: angle,
        color: strokeColor,
        size: isHighlighted ? 9.5 : 8.0,
      );
    }
  }

  Offset _anchorPoint(Rect rect, SolutionAnchorSide side, double offset) {
    return switch (side) {
      SolutionAnchorSide.top => Offset(
        rect.center.dx + rect.width * offset,
        rect.top,
      ),
      SolutionAnchorSide.bottom => Offset(
        rect.center.dx + rect.width * offset,
        rect.bottom,
      ),
      SolutionAnchorSide.left => Offset(
        rect.left,
        rect.center.dy + rect.height * offset,
      ),
      SolutionAnchorSide.right => Offset(
        rect.right,
        rect.center.dy + rect.height * offset,
      ),
    };
  }

  (Offset, Offset) _controlPoints({
    required Offset start,
    required Offset end,
    required SolutionAnchorSide fromSide,
    required SolutionAnchorSide toSide,
    required double bend,
  }) {
    final dx = (end.dx - start.dx).abs();
    final dy = (end.dy - start.dy).abs();

    if (fromSide == SolutionAnchorSide.left &&
        toSide == SolutionAnchorSide.left) {
      final pull = math.min(20.0, bend.abs() > 0 ? bend.abs() : 16.0);
      return (
        Offset(math.max(4.0, start.dx - pull), start.dy),
        Offset(math.max(4.0, end.dx - pull), end.dy),
      );
    }
    if (fromSide == SolutionAnchorSide.right &&
        toSide == SolutionAnchorSide.right) {
      final pull = math.min(18.0, bend.abs() > 0 ? bend.abs() : 16.0);
      return (
        Offset(
          math.min(layout.canvasWidth - 4.0, start.dx + pull),
          start.dy,
        ),
        Offset(
          math.min(layout.canvasWidth - 4.0, end.dx + pull),
          end.dy,
        ),
      );
    }

    final handleH = (dx * 0.5).clamp(16.0, 56.0);
    final handleV = (dy * 0.45).clamp(18.0, 56.0);

    Offset shift(Offset p, SolutionAnchorSide side) => switch (side) {
      SolutionAnchorSide.top => Offset(p.dx + bend, p.dy - handleV),
      SolutionAnchorSide.bottom => Offset(p.dx + bend, p.dy + handleV),
      SolutionAnchorSide.left => Offset(p.dx - handleH, p.dy + bend),
      SolutionAnchorSide.right => Offset(p.dx + handleH, p.dy + bend),
    };

    return (shift(start, fromSide), shift(end, toSide));
  }

  void _drawArrowhead(
    Canvas canvas, {
    required Offset tip,
    required double angle,
    required Color color,
    required double size,
  }) {
    const spread = 0.44;
    final p1 = Offset(
      tip.dx - size * math.cos(angle - spread),
      tip.dy - size * math.sin(angle - spread),
    );
    final p2 = Offset(
      tip.dx - size * math.cos(angle + spread),
      tip.dy - size * math.sin(angle + spread),
    );
    final arrowPath = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(p1.dx, p1.dy)
      ..lineTo(p2.dx, p2.dy)
      ..close();
    canvas.drawPath(
      arrowPath,
      Paint()
        ..color = color
        ..style = PaintingStyle.fill,
    );
  }

  void _drawDashedLine(
    Canvas canvas,
    Offset start,
    Offset end,
    Paint paint, {
    required double dashLength,
    required double gapLength,
  }) {
    final total = (end - start).distance;
    if (total <= 0) return;
    final dir = (end - start) / total;
    double drawn = 0;
    while (drawn < total) {
      final segEnd = math.min(drawn + dashLength, total);
      canvas.drawLine(start + dir * drawn, start + dir * segEnd, paint);
      drawn += dashLength + gapLength;
    }
  }

  void _drawDashedPath(
    Canvas canvas,
    Path path,
    Paint paint, {
    required double dashLength,
    required double gapLength,
  }) {
    for (final metric in path.computeMetrics()) {
      double distance = 0;
      while (distance < metric.length) {
        final next = math.min(distance + dashLength, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance += dashLength + gapLength;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SolutionCanvasPainter oldDelegate) =>
      oldDelegate.layout.canvasWidth != layout.canvasWidth ||
      oldDelegate.colors != colors ||
      oldDelegate.isDark != isDark ||
      oldDelegate.activeNodeId != activeNodeId ||
      oldDelegate.selectedLaneFilter != selectedLaneFilter;
}
