/// Vue interactive de l'onglet « Vue d’ensemble » de `SpecForge` : schéma
/// d'architecture global codé en Flutter (`Native IA Desktop App`, serveurs MCP
/// et agents externes Miro / IcePanel / Build Agent, index SQLite hybride
/// FTS5 + Vecteurs RRF, stockage Git-Native et dépôts sources) avec fiches
/// détaillées en français au survol et épinglage au clic
/// ([SpecForgeOverviewDiagramView]).
library;

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show PathMetric;

import 'package:material_ui/material_ui.dart';

import 'spec_forge_ideal_workflow_schema.dart';
import 'spec_forge_overview_nodes.dart';
import 'spec_forge_solution_nodes.dart';

/// Schéma d'architecture global interactif affiché dans l'onglet
/// « Vue d’ensemble » de `SuperSpecForgeLandingView`.
class SpecForgeOverviewDiagramView extends StatefulWidget {
  /// Délai de maintien du survol avant ouverture automatique de la fiche détaillée.
  static const Duration hoverOpenDelay = Duration(milliseconds: 500);

  /// Crée la vue interactive « Vue d’ensemble ».
  const SpecForgeOverviewDiagramView({
    this.onOpenDestination,
    super.key,
  });

  /// Callback optionnel déclenché lors du clic sur un bouton de raccourci
  /// dans une fiche flottante pour ouvrir l'écran SpecForge correspondant.
  final ValueChanged<SpecForgeSolutionDestination>? onOpenDestination;

  @override
  State<SpecForgeOverviewDiagramView> createState() =>
      _SpecForgeOverviewDiagramViewState();
}

class _SpecForgeOverviewDiagramViewState
    extends State<SpecForgeOverviewDiagramView> {
  static const Duration _hoverCloseDelay = Duration(milliseconds: 220);
  static const double _popoverWidth = 430;
  static const double _popoverMaxHeight = 470;
  static const double _popoverMargin = 14;

  final GlobalKey _viewportStackKey = GlobalKey();
  final Map<String, GlobalKey> _nodeKeys = <String, GlobalKey>{
    for (final node in SpecForgeOverviewCatalog.nodes) node.id: GlobalKey(),
  };

  OverviewNodeCategory? _selectedCategoryFilter;
  bool _rationaleExpanded = false;
  bool _idealWorkflowExpanded = false;
  String? _hoveredNodeId;
  String? _pendingHoverNodeId;
  String? _pinnedNodeId;
  bool _isHoveringPopover = false;
  Rect? _activeAnchorRect;
  Size _viewportSize = Size.zero;
  Timer? _hoverOpenTimer;
  Timer? _hoverCloseTimer;

  String? get _activeNodeId => _pinnedNodeId ?? _hoveredNodeId;

  @override
  void dispose() {
    _hoverOpenTimer?.cancel();
    _hoverCloseTimer?.cancel();
    super.dispose();
  }

  void _cancelHoverOpen() {
    _hoverOpenTimer?.cancel();
    _hoverOpenTimer = null;
    _pendingHoverNodeId = null;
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
    final bottomRightGlobal = nodeBox.localToGlobal(
      Offset(nodeBox.size.width, nodeBox.size.height),
    );
    final topLeftLocal = stackBox.globalToLocal(topLeftGlobal);
    final bottomRightLocal = stackBox.globalToLocal(bottomRightGlobal);
    _viewportSize = stackBox.size;
    return Rect.fromPoints(topLeftLocal, bottomRightLocal);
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
    if (_pinnedNodeId != null && _pinnedNodeId != nodeId) {
      return;
    }
    if (_hoveredNodeId == nodeId) {
      _cancelHoverClose();
      return;
    }
    _cancelHoverOpen();
    _cancelHoverClose();
    if (_hoveredNodeId != null && _pinnedNodeId == null) {
      setState(() {
        _hoveredNodeId = null;
        _activeAnchorRect = null;
      });
    }
    _pendingHoverNodeId = nodeId;
    _hoverOpenTimer = Timer(SpecForgeOverviewDiagramView.hoverOpenDelay, () {
      if (!mounted || _pendingHoverNodeId != nodeId) return;
      if (_pinnedNodeId != null && _pinnedNodeId != nodeId) return;
      final rect = _measureNodeInViewport(nodeId);
      setState(() {
        _pendingHoverNodeId = null;
        _hoveredNodeId = nodeId;
        _activeAnchorRect = rect;
      });
    });
  }

  void _handleNodeHoverExit(String nodeId) {
    if (_pendingHoverNodeId == nodeId) {
      _cancelHoverOpen();
    }
    if (_pinnedNodeId != null) return;
    if (_hoveredNodeId != nodeId) return;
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
    _cancelHoverOpen();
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
    _cancelHoverOpen();
    _cancelHoverClose();
    if (_pinnedNodeId == null && _hoveredNodeId == null) return;
    setState(() {
      _pinnedNodeId = null;
      _hoveredNodeId = null;
      _isHoveringPopover = false;
      _activeAnchorRect = null;
    });
  }

  Color _categoryAccentColor(
    OverviewNodeCategory category,
    ColorScheme colors,
    bool isDark,
  ) => switch (category) {
    OverviewNodeCategory.aiWorkshop =>
      isDark ? const Color(0xFFFF9E5E) : const Color(0xFFEA580C),
    OverviewNodeCategory.mcpConnector =>
      isDark ? const Color(0xFFFF8A50) : const Color(0xFFD9531E),
    OverviewNodeCategory.coreModule =>
      isDark ? const Color(0xFFF6C445) : const Color(0xFFCA8A04),
    OverviewNodeCategory.storage =>
      isDark ? const Color(0xFF4DD0E1) : const Color(0xFF0E7490),
    OverviewNodeCategory.externalActor => colors.primary,
  };

  Offset _computePopoverOffset(Rect anchor, Size viewport) {
    final cardW = math.min(_popoverWidth, viewport.width - _popoverMargin * 2);
    final cardH = math.min(
      _popoverMaxHeight,
      viewport.height - _popoverMargin * 2,
    );

    double left;
    double top;

    if (anchor.center.dx > viewport.width * 0.56) {
      // Bloc côté droit : ouvrir la fiche à gauche.
      left = anchor.left - cardW - 14;
      top = anchor.top - 10;
    } else {
      // Bloc côté gauche/centre : ouvrir la fiche à droite si la place suffit.
      left = anchor.right + 14;
      top = anchor.top - 10;
    }

    if (left < _popoverMargin || left + cardW + _popoverMargin > viewport.width) {
      left = anchor.center.dx - cardW / 2;
      top = anchor.bottom + 12;
      if (top + cardH + _popoverMargin > viewport.height) {
        top = anchor.top - cardH - 12;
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
        activeId != null ? SpecForgeOverviewCatalog.findById(activeId) : null;
    final connectedIds = activeId != null
        ? SpecForgeOverviewCatalog.connectedNodeIds(activeId)
        : const <String>{};

    return Column(
      key: const ValueKey('overview-diagram-root'),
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
                        const verticalMargin = 12.0;
                        final availableWidth = math.max(
                          1.0,
                          constraints.maxWidth - sideMargin * 2,
                        );
                        final availableHeight = math.max(
                          1.0,
                          constraints.maxHeight - verticalMargin * 2,
                        );
                        final widthScale =
                            availableWidth /
                            SpecForgeOverviewCatalog.canvasWidth;
                        final heightScale =
                            (_rationaleExpanded || _idealWorkflowExpanded)
                                ? 1.0
                                : availableHeight /
                                      SpecForgeOverviewCatalog.canvasHeight;
                        final scale = math
                            .min(1.0, math.min(widthScale, heightScale))
                            .clamp(0.76, 1.0);
                        final scaledWidth =
                            SpecForgeOverviewCatalog.canvasWidth * scale;
                        final scaledHeight =
                            SpecForgeOverviewCatalog.canvasHeight * scale;
                        final needsHorizontalScroll =
                            scaledWidth > availableWidth + 0.5;
                        final surface = SizedBox(
                          width: scaledWidth,
                          height: scaledHeight,
                          child: FittedBox(
                            fit: BoxFit.contain,
                            child: _buildCanvasSurface(
                              theme: theme,
                              colors: colors,
                              isDark: isDark,
                              activeId: activeId,
                              connectedIds: connectedIds,
                            ),
                          ),
                        );
                        final sectionMaxWidth = math.max(
                          scaledWidth,
                          math.min(
                            availableWidth,
                            SpecForgeOverviewCatalog.canvasWidth,
                          ),
                        );
                        final rationaleSection = ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: sectionMaxWidth,
                          ),
                          child: _buildEnterpriseRationaleBanner(
                            theme: theme,
                            colors: colors,
                            isDark: isDark,
                            availableWidth: availableWidth,
                          ),
                        );
                        final idealWorkflowSection = ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: sectionMaxWidth,
                          ),
                          child: SpecForgeIdealWorkflowSchema(
                            expanded: _idealWorkflowExpanded,
                            onToggleExpanded: () => setState(
                              () => _idealWorkflowExpanded =
                                  !_idealWorkflowExpanded,
                            ),
                            availableWidth: availableWidth,
                            onOpenDestination: widget.onOpenDestination,
                          ),
                        );
                        final impactCostSection = ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: sectionMaxWidth,
                          ),
                          child: _buildImpactAndCostSection(
                            theme: theme,
                            colors: colors,
                            isDark: isDark,
                            availableWidth: availableWidth,
                          ),
                        );
                        return SingleChildScrollView(
                          key: const ValueKey('overview-diagram-v-scroll'),
                          padding: const EdgeInsets.symmetric(
                            vertical: verticalMargin,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: sideMargin,
                                ),
                                child: Center(child: rationaleSection),
                              ),
                              const SizedBox(height: 14),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: sideMargin,
                                ),
                                child: Center(child: idealWorkflowSection),
                              ),
                              const SizedBox(height: 14),
                              needsHorizontalScroll
                                  ? SingleChildScrollView(
                                      key: const ValueKey(
                                        'overview-diagram-h-scroll',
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
                              const SizedBox(height: 18),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: sideMargin,
                                ),
                                child: Center(child: impactCostSection),
                              ),
                              const SizedBox(height: 12),
                            ],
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
                        child: _OverviewFloatingDetailCard(
                          key: ValueKey('overview-popover-${activeNode.id}'),
                          node: activeNode,
                          accentColor: _categoryAccentColor(
                            activeNode.category,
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

  Widget _buildEnterpriseRationaleBanner({
    required ThemeData theme,
    required ColorScheme colors,
    required bool isDark,
    required double availableWidth,
  }) {
    final amberAccent = isDark
        ? const Color(0xFFF6C445)
        : const Color(0xFFB45309);
    final useTwoColumns = availableWidth >= 780;

    final architectHubCard = _OverviewPillarCard(
      key: const ValueKey('overview-rationale-architect-hub'),
      icon: Icons.architecture_rounded,
      accentColor: amberAccent,
      badge: 'VISION TRANSVERSE SI',
      title: 'Architect Hub — La carte vivante au-dessus de vos dépôts',
      points: const <String>[
        'Fédère Business Capabilities, Value Streams, Bounded Contexts, Context Map, C4 et Plan façon IcePanel à l’échelle de tout le SI.',
        'Impose un Glossaire d’entreprise, un Dictionnaire technique et des ADR (MADR) Acceptés opposables à chaque squad et chaque agent IA.',
        'Éclaire les impacts inter-services, doublons d’architecture et risques de régression avant d’écrire la moindre ligne de code.',
      ],
    );

    final domainsRepoCard = _OverviewPillarCard(
      key: const ValueKey('overview-rationale-domains-repo'),
      icon: Icons.schema_outlined,
      accentColor: colors.primary,
      badge: 'CONTRATS POLYREPO',
      title: 'Domains Spec Repository — Le registre unique des contrats',
      points: const <String>[
        'Centralise modèles DDD, Value Objects, règles RG-xxx, Sagas, APIs OpenAPI (Inbound) et clients/événements AsyncAPI (Outbound/ACL) sans imposer un monorepo.',
        'Supprime les synonymes toxiques et dérives de nommage entre Frontend, BFF et microservices, avec pilotage des évolutions en mode Delta (vN → vN+1).',
        'Fournit via MCP et OpenSpec (specs/) un contexte typé et sobre aux Build Agents — sans saturer leur fenêtre ni déclencher d’appels MCP anarchiques.',
      ],
    );

    return Container(
      key: const ValueKey('overview-enterprise-rationale'),
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: colors.outlineVariant.withValues(alpha: 0.72),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: amberAccent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.hub_outlined,
                  size: 18,
                  color: amberAccent,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Pourquoi un Architect Hub et un Domains Spec Repository dans un SI d’envergure ou multi-dépôts ?',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: colors.onSurface,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'À l’échelle d’une entreprise polyrepo, disperser les spécifications dans chaque dépôt Git rend les agents IA aveugles aux frontières entre équipes : ils dupliquent les règles métier, inventent des synonymes incompatibles et érodent l’urbanisation. Centraliser la vérité d’architecture et de domaines dans un référentiel Git dédié supprime cet angle mort tout en laissant chaque équipe libre de ses dépôts de code.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        height: 1.42,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              TextButton.icon(
                key: const ValueKey('overview-rationale-toggle'),
                onPressed: () => setState(
                  () => _rationaleExpanded = !_rationaleExpanded,
                ),
                icon: Icon(
                  _rationaleExpanded
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  size: 18,
                ),
                label: Text(_rationaleExpanded ? 'Réduire' : 'Détailler'),
              ),
            ],
          ),
          if (_rationaleExpanded) ...[
            const SizedBox(height: 12),
            if (useTwoColumns)
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: architectHubCard),
                    const SizedBox(width: 12),
                    Expanded(child: domainsRepoCard),
                  ],
                ),
              )
            else ...[
              architectHubCard,
              const SizedBox(height: 10),
              domainsRepoCard,
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildImpactAndCostSection({
    required ThemeData theme,
    required ColorScheme colors,
    required bool isDark,
    required double availableWidth,
  }) {
    final amberAccent = isDark
        ? const Color(0xFFF6C445)
        : const Color(0xFFB45309);
    final cyanAccent = isDark
        ? const Color(0xFF4DD0E1)
        : const Color(0xFF0E7490);
    final orangeAccent = isDark
        ? const Color(0xFFFF9E5E)
        : const Color(0xFFEA580C);
    final useThreeColumns = availableWidth >= 960;

    final impactsCard = _OverviewPillarCard(
      key: const ValueKey('overview-impact-cost-impacts'),
      icon: Icons.radar_rounded,
      accentColor: amberAccent,
      badge: '01 · IMPACTS SUR LE SI',
      title: 'Révéler les dépendances cachées avant le Sprint 1',
      points: const <String>[
        'L’Architect Hub et le Domains Spec Repository croisent chaque nouvelle Feature avec vos domaines, applicatifs, Business Capabilities, contrats Inbound/Outbound et features sœurs déjà en production.',
        'Les ADR (MADR) Acceptés applicables remontent automatiquement via la recherche hybride SQLite (FTS5 + Vecteurs RRF), même sans mot-clé identique — faisant émerger dès le cadrage les contraintes de sécurité, Sagas, conformité ou résilience.',
        'La vue Impact sur le SI fige un bilan arbitrable (Valider / Écarter) des actifs touchés et des risques de régression avant d’engager les squads.',
      ],
    );

    final similaritiesCard = _OverviewPillarCard(
      key: const ValueKey('overview-impact-cost-similarities'),
      icon: Icons.compare_arrows_rounded,
      accentColor: cyanAccent,
      badge: '02 · SIMILITUDES & RÉUTILISATION',
      title: 'Éviter de rechiffrer et recoder ce qui existe déjà',
      points: const <String>[
        'En comparant sémantiquement vos objets métier, Value Objects du Shared Kernel, règles RG-xxx et capacités inter-dépôts, SpecForge détecte les briques proches ou quasi-doublons dans tout le SI.',
        'L’équipe arbitre objectivement entre Réutiliser un actif existant, l’Étendre en mode Delta (vN → vN+1), l’isoler derrière un adaptateur ACL, ou créer un vrai développement neuf.',
        'Cet arbitrage coupe à la racine la dette silencieuse : moins de services redondants, moins de migrations coûteuses et une surface de test maîtrisée.',
      ],
    );

    final costCard = _OverviewPillarCard(
      key: const ValueKey('overview-impact-cost-effort'),
      icon: Icons.euro_rounded,
      accentColor: colors.primary,
      badge: '03 · COÛT & EFFORT RÉEL',
      title: 'Transformer le périmètre vivant en budget défendable',
      points: const <String>[
        'L’amorçage FinOps pré-remplit le WBS PERT 3 points (Optimiste / Probable / Pessimiste) depuis les artefacts réels : exigences, objets métier, écrans UX, suites BDD/TDD, hotspots Event Storming et impacts SI.',
        'L’effort réel reflète ce qui est réutilisé vs créé, intègre le coût caché imposé par les ADR verrouillés (observabilité, chiffrement, reprise sur erreur) et provisionne les risques en EMV.',
        'Couplé à votre Grille TJM et au gain mesuré des prompts Hexagonaux / No-Code, vous obtenez un CAPEX, un OPEX Run (Cloud, licences, API LLM) et un TCO à 1, 3 et 5 ans auditables.',
      ],
    );

    final onOpen = widget.onOpenDestination;

    return Container(
      key: const ValueKey('overview-impact-cost-section'),
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: colors.outlineVariant.withValues(alpha: 0.72),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: orangeAccent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.insights_rounded,
                  size: 19,
                  color: orangeAccent,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: orangeAccent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        'DE LA CARTOGRAPHIE AU CHIFFRAGE RÉEL',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: orangeAccent,
                          letterSpacing: 0.35,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Comment Architect Hub, Domains Spec Repository et ADR objectivent vos impacts, vos similitudes et l’effort réel',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: colors.onSurface,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Dans un SI complexe, la majorité des dérapages budgétaires viennent de trois angles morts : un impact collatéral découvert en cours de build, une fonctionnalité réinventée alors qu’elle existe ailleurs, ou une décision d’architecture (ADR) oubliée au chiffrage. En adossant l’estimation au patrimoine vivant du workspace et à l’index hybride SQLite, le chiffrage cesse d’être une estimation « au doigt mouillé » pour devenir un calcul tracé sur la réalité du SI.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (useThreeColumns)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: impactsCard),
                  const SizedBox(width: 12),
                  Expanded(child: similaritiesCard),
                  const SizedBox(width: 12),
                  Expanded(child: costCard),
                ],
              ),
            )
          else ...[
            impactsCard,
            const SizedBox(height: 10),
            similaritiesCard,
            const SizedBox(height: 10),
            costCard,
          ],
          const SizedBox(height: 14),
          Container(
            key: const ValueKey('overview-impact-cost-equation'),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: amberAccent.withValues(alpha: isDark ? 0.1 : 0.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: amberAccent.withValues(alpha: 0.38),
              ),
            ),
            child: Wrap(
              spacing: 16,
              runSpacing: 10,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Icon(
                          Icons.verified_outlined,
                          size: 18,
                          color: amberAccent,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: RichText(
                          text: TextSpan(
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurface,
                              height: 1.42,
                            ),
                            children: [
                              TextSpan(
                                text:
                                    'L’équation décisionnelle en comité d’investissement : ',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: amberAccent,
                                ),
                              ),
                              const TextSpan(
                                text:
                                    'Actifs SI impactés (Architect Hub) + Contrats à étendre ou réutiliser (Domains Spec Repository) + Contraintes non négociables (ADR Acceptés) = ',
                              ),
                              const TextSpan(
                                text:
                                    'effort réel à fournir, provisions de risques EMV justifiées et TCO 1–5 ans défendable.',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (onOpen != null)
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        key: const ValueKey('overview-cta-si-impact'),
                        onPressed: () =>
                            onOpen(SpecForgeSolutionDestination.specSiImpact),
                        icon: const Icon(Icons.radar_rounded, size: 15),
                        label: const Text('Impact sur le SI'),
                      ),
                      OutlinedButton.icon(
                        key: const ValueKey('overview-cta-adr'),
                        onPressed: () =>
                            onOpen(SpecForgeSolutionDestination.designAdr),
                        icon: const Icon(Icons.gavel_rounded, size: 15),
                        label: const Text('Registre ADR'),
                      ),
                      FilledButton.icon(
                        key: const ValueKey('overview-cta-cost'),
                        onPressed: () =>
                            onOpen(SpecForgeSolutionDestination.specCostWizard),
                        icon: const Icon(Icons.calculate_outlined, size: 15),
                        label: const Text('Chiffrage & TCO'),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopToolbar(
    ThemeData theme,
    ColorScheme colors,
    bool isDark,
  ) {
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
                  'Architecture globale & écosystème SpecForge',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colors.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Maintenez le survol sur un bloc pour lire l’explication détaillée · Cliquez pour l’ouvrir immédiatement et épingler les raccourcis.',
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
                label: 'Tout afficher',
                selected: _selectedCategoryFilter == null,
                chipKey: const ValueKey('overview-filter-all'),
                onTap: () => setState(() => _selectedCategoryFilter = null),
                colors: colors,
                theme: theme,
              ),
              for (final category in OverviewNodeCategory.values)
                _buildFilterChip(
                  label: category.label,
                  icon: category.icon,
                  accent: _categoryAccentColor(category, colors, isDark),
                  selected: _selectedCategoryFilter == category,
                  chipKey: ValueKey('overview-filter-${category.id}'),
                  onTap: () => setState(() {
                    _selectedCategoryFilter =
                        _selectedCategoryFilter == category ? null : category;
                  }),
                  colors: colors,
                  theme: theme,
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
      color: selected
          ? effectiveAccent.withValues(alpha: 0.16)
          : colors.surfaceContainerHighest.withValues(alpha: 0.45),
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        key: chipKey,
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected
                  ? effectiveAccent.withValues(alpha: 0.72)
                  : colors.outlineVariant.withValues(alpha: 0.6),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 14,
                  color: selected ? effectiveAccent : colors.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? effectiveAccent : colors.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCanvasSurface({
    required ThemeData theme,
    required ColorScheme colors,
    required bool isDark,
    required String? activeId,
    required Set<String> connectedIds,
  }) {
    final canvasBg = isDark
        ? colors.surfaceContainerLowest
        : const Color(0xFFFAFAFC);
    final gridColor = colors.outlineVariant.withValues(
      alpha: isDark ? 0.18 : 0.32,
    );
    final appFrameFill = isDark
        ? const Color(0xFFF6C445).withValues(alpha: 0.09)
        : const Color(0xFFFFF7CC);
    final appFrameBorder = isDark
        ? const Color(0xFFF6C445).withValues(alpha: 0.55)
        : const Color(0xFF4B5563);

    return Container(
      width: SpecForgeOverviewCatalog.canvasWidth,
      height: SpecForgeOverviewCatalog.canvasHeight,
      decoration: BoxDecoration(
        color: canvasBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.7)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // 1. Grille discrète + cadre pointillé Desktop App + flèches
          Positioned.fill(
            child: CustomPaint(
              painter: _OverviewCanvasPainter(
                gridColor: gridColor,
                appFrameRect: SpecForgeOverviewCatalog.desktopAppFrameRect,
                appFrameFill: appFrameFill,
                appFrameBorder: appFrameBorder,
                edges: SpecForgeOverviewCatalog.edges,
                nodes: SpecForgeOverviewCatalog.nodes,
                activeNodeId: activeId,
                defaultArrowColor: colors.onSurfaceVariant.withValues(
                  alpha: isDark ? 0.65 : 0.72,
                ),
                highlightArrowColor: isDark
                    ? const Color(0xFFFFB74D)
                    : const Color(0xFFEA580C),
                labelBgColor: isDark
                    ? colors.surfaceContainerHigh
                    : Colors.white.withValues(alpha: 0.94),
                labelTextColor: colors.onSurface,
                labelBorderColor: colors.outlineVariant.withValues(alpha: 0.8),
              ),
            ),
          ),

          // 2. Étiquette du cadre Desktop App
          Positioned(
            left: SpecForgeOverviewCatalog.desktopAppFrameRect.left + 8,
            top: SpecForgeOverviewCatalog.desktopAppFrameRect.top - 22,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.desktop_windows_outlined,
                  size: 14,
                  color: isDark
                      ? const Color(0xFFF6C445)
                      : colors.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Text(
                  'Native IA Desktop App · SpecForge',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: isDark
                        ? const Color(0xFFF6C445)
                        : colors.onSurface,
                  ),
                ),
              ],
            ),
          ),

          // 3. Blocs interactifs
          for (final node in SpecForgeOverviewCatalog.nodes)
            _buildPositionedNode(
              node: node,
              theme: theme,
              colors: colors,
              isDark: isDark,
              activeId: activeId,
              connectedIds: connectedIds,
            ),

          // 4. Cylindre 3D Git accolé à droite de Git-Native Storage
          Positioned.fromRect(
            rect: SpecForgeOverviewCatalog.gitCylinderRect,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              onEnter: (_) => _handleNodeHoverEnter('git_traceability'),
              onExit: (_) => _handleNodeHoverExit('git_traceability'),
              child: GestureDetector(
                onTap: () => _handleNodeTap('git_traceability'),
                child: CustomPaint(
                  painter: _GitCylinderPainter(
                    fillColor: isDark
                        ? const Color(0xFFD9A326)
                        : const Color(0xFFFCD34D),
                    topColor: isDark
                        ? const Color(0xFFF6C445)
                        : const Color(0xFFFDE68A),
                    borderColor: isDark
                        ? const Color(0xFFFFE082)
                        : const Color(0xFF374151),
                    highlighted: activeId == 'git_traceability',
                  ),
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        'Git',
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: isDark
                              ? const Color(0xFF1F1600)
                              : const Color(0xFF1F2937),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPositionedNode({
    required OverviewNodeSpec node,
    required ThemeData theme,
    required ColorScheme colors,
    required bool isDark,
    required String? activeId,
    required Set<String> connectedIds,
  }) {
    final isSelected = activeId == node.id;
    final isConnected = activeId != null && connectedIds.contains(node.id);
    final matchesFilter =
        _selectedCategoryFilter == null ||
        _selectedCategoryFilter == node.category;

    double opacity = 1.0;
    if (!matchesFilter && !isSelected) {
      opacity = 0.28;
    } else if (activeId != null && !isConnected) {
      opacity = 0.48;
    }

    final palette = _nodePalette(node, colors, isDark, isSelected);
    final radius = node.isPill ? 999.0 : 18.0;

    return Positioned(
      key: ValueKey('overview-node-${node.id}'),
      left: node.rect.left,
      top: node.rect.top,
      width: node.rect.width,
      height: node.rect.height + (node.showExternalMcpBadge ? 14 : 0),
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 160),
        opacity: opacity,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => _handleNodeHoverEnter(node.id),
          onExit: (_) => _handleNodeHoverExit(node.id),
          child: GestureDetector(
            onTap: () => _handleNodeTap(node.id),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: 0,
                  top: 0,
                  right: 0,
                  height: node.rect.height,
                  child: CustomPaint(
                    painter: node.isDashed
                        ? _DashedRRectBorderPainter(
                            color: palette.border,
                            strokeWidth: isSelected ? 2.2 : 1.4,
                            radius: radius,
                          )
                        : null,
                    child: AnimatedContainer(
                      key: _nodeKeys[node.id],
                      duration: const Duration(milliseconds: 150),
                      padding: EdgeInsets.symmetric(
                        horizontal: node.isVertical ? 6 : 10,
                        vertical: node.isPill ? 4 : 6,
                      ),
                      decoration: BoxDecoration(
                        color: palette.background,
                        borderRadius: BorderRadius.circular(radius),
                        border: node.isDashed
                            ? null
                            : Border.all(
                                color: palette.border,
                                width: isSelected ? 2.2 : 1.35,
                              ),
                        boxShadow: isSelected
                            ? <BoxShadow>[
                                BoxShadow(
                                  color: palette.glow.withValues(alpha: 0.35),
                                  blurRadius: 14,
                                  spreadRadius: 1,
                                ),
                              ]
                            : <BoxShadow>[
                                BoxShadow(
                                  color: Colors.black.withValues(
                                    alpha: isDark ? 0.2 : 0.06,
                                  ),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                      ),
                      child: _buildNodeContent(
                        node: node,
                        theme: theme,
                        titleColor: palette.title,
                        subtitleColor: palette.subtitle,
                        iconColor: palette.icon,
                      ),
                    ),
                  ),
                ),
                if (node.showExternalMcpBadge)
                  Positioned(
                    bottom: 0,
                    left: (node.rect.width - 56) / 2,
                    width: 56,
                    height: 22,
                    child: Container(
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFFE06D2B)
                            : const Color(0xFFFB923C),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: isDark
                              ? const Color(0xFFFFD0B0)
                              : const Color(0xFF7C2D12),
                          width: 1.2,
                        ),
                      ),
                      child: Text(
                        'MCP',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: isDark ? Colors.white : const Color(0xFF1F2937),
                          letterSpacing: 0.3,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNodeContent({
    required OverviewNodeSpec node,
    required ThemeData theme,
    required Color titleColor,
    required Color subtitleColor,
    required Color iconColor,
  }) {
    if (node.isVertical) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(node.icon, size: 18, color: iconColor),
          const SizedBox(height: 10),
          Text(
            node.title,
            textAlign: TextAlign.center,
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: titleColor,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            node.shortSubtitle,
            textAlign: TextAlign.center,
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: subtitleColor,
              height: 1.2,
            ),
          ),
        ],
      );
    }

    if (node.isPill) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(node.icon, size: 14, color: iconColor),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  node.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: titleColor,
                    height: 1.15,
                  ),
                ),
              ),
            ],
          ),
          if (node.shortSubtitle.isNotEmpty) ...[
            const SizedBox(height: 1),
            Flexible(
              child: Text(
                node.shortSubtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 10,
                  color: subtitleColor,
                  height: 1.15,
                ),
              ),
            ),
          ],
        ],
      );
    }

    final isCompactCard = node.rect.height < 74;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(node.icon, size: isCompactCard ? 14 : 16, color: iconColor),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                node.title,
                maxLines: isCompactCard ? 1 : 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: theme.textTheme.labelLarge?.copyWith(
                  fontSize: isCompactCard ? 12.5 : 13,
                  fontWeight: FontWeight.w800,
                  color: titleColor,
                  height: 1.15,
                ),
              ),
            ),
          ],
        ),
        if (node.shortSubtitle.isNotEmpty) ...[
          SizedBox(height: isCompactCard ? 2 : 4),
          Flexible(
            child: Text(
              node.shortSubtitle,
              maxLines: node.rect.height >= 180
                  ? 6
                  : (isCompactCard ? 1 : 2),
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: isCompactCard ? 10.5 : 11,
                color: subtitleColor,
                height: 1.22,
              ),
            ),
          ),
        ],
      ],
    );
  }

  _OverviewNodePalette _nodePalette(
    OverviewNodeSpec node,
    ColorScheme colors,
    bool isDark,
    bool isSelected,
  ) {
    switch (node.category) {
      case OverviewNodeCategory.aiWorkshop:
      case OverviewNodeCategory.mcpConnector:
        return _OverviewNodePalette(
          background: isDark
              ? const Color(0xFFB8541B)
              : const Color(0xFFFB923C),
          border: isSelected
              ? (isDark ? const Color(0xFFFFE0B2) : const Color(0xFF7C2D12))
              : (isDark ? const Color(0xFFFFA970) : const Color(0xFF9A3412)),
          title: isDark ? Colors.white : const Color(0xFF1F2937),
          subtitle: isDark
              ? Colors.white.withValues(alpha: 0.88)
              : const Color(0xFF374151),
          icon: isDark ? Colors.white : const Color(0xFF431407),
          glow: const Color(0xFFFB923C),
        );
      case OverviewNodeCategory.coreModule:
        return _OverviewNodePalette(
          background: isDark
              ? const Color(0xFF423412)
              : const Color(0xFFFCD34D),
          border: isSelected
              ? (isDark ? const Color(0xFFFFE082) : const Color(0xFF78350F))
              : (isDark ? const Color(0xFFD4A72C) : const Color(0xFF374151)),
          title: isDark ? const Color(0xFFFFF3C4) : const Color(0xFF1F2937),
          subtitle: isDark
              ? const Color(0xFFE7D39A)
              : const Color(0xFF374151),
          icon: isDark ? const Color(0xFFF6C445) : const Color(0xFF92400E),
          glow: const Color(0xFFF6C445),
        );
      case OverviewNodeCategory.storage:
        if (node.id == 'git_traceability') {
          return _OverviewNodePalette(
            background: isDark
                ? colors.surfaceContainerHigh.withValues(alpha: 0.85)
                : Colors.white.withValues(alpha: 0.92),
            border: isSelected
                ? colors.primary
                : (isDark ? colors.outline : const Color(0xFF374151)),
            title: colors.onSurface,
            subtitle: colors.onSurfaceVariant,
            icon: isDark ? const Color(0xFFF6C445) : const Color(0xFFB45309),
            glow: const Color(0xFFF6C445),
          );
        }
        return _OverviewNodePalette(
          background: isDark
              ? const Color(0xFF3E3110)
              : const Color(0xFFFCD34D),
          border: isSelected
              ? const Color(0xFF4DD0E1)
              : (isDark ? const Color(0xFF4DD0E1).withValues(alpha: 0.7) : const Color(0xFF374151)),
          title: isDark ? const Color(0xFFFFF3C4) : const Color(0xFF1F2937),
          subtitle: isDark ? const Color(0xFF80DEEA) : const Color(0xFF0E7490),
          icon: isDark ? const Color(0xFF4DD0E1) : const Color(0xFF0E7490),
          glow: const Color(0xFF4DD0E1),
        );
      case OverviewNodeCategory.externalActor:
        return _OverviewNodePalette(
          background: isDark
              ? colors.surfaceContainerHigh.withValues(alpha: 0.9)
              : Colors.white,
          border: isSelected
              ? colors.primary
              : (isDark ? colors.outline : const Color(0xFF374151)),
          title: colors.onSurface,
          subtitle: colors.onSurfaceVariant,
          icon: colors.primary,
          glow: colors.primary,
        );
    }
  }
}

@immutable
class _OverviewNodePalette {
  const _OverviewNodePalette({
    required this.background,
    required this.border,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.glow,
  });

  final Color background;
  final Color border;
  final Color title;
  final Color subtitle;
  final Color icon;
  final Color glow;
}

class _OverviewCanvasPainter extends CustomPainter {
  const _OverviewCanvasPainter({
    required this.gridColor,
    required this.appFrameRect,
    required this.appFrameFill,
    required this.appFrameBorder,
    required this.edges,
    required this.nodes,
    required this.activeNodeId,
    required this.defaultArrowColor,
    required this.highlightArrowColor,
    required this.labelBgColor,
    required this.labelTextColor,
    required this.labelBorderColor,
  });

  final Color gridColor;
  final Rect appFrameRect;
  final Color appFrameFill;
  final Color appFrameBorder;
  final List<OverviewEdgeSpec> edges;
  final List<OverviewNodeSpec> nodes;
  final String? activeNodeId;
  final Color defaultArrowColor;
  final Color highlightArrowColor;
  final Color labelBgColor;
  final Color labelTextColor;
  final Color labelBorderColor;

  @override
  void paint(Canvas canvas, Size size) {
    _paintGrid(canvas, size);
    _paintDesktopAppFrame(canvas);
    _paintEdges(canvas);
  }

  void _paintGrid(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = gridColor
      ..strokeWidth = 0.7;
    const step = 28.0;
    for (double x = step; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = step; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  void _paintDesktopAppFrame(Canvas canvas) {
    final rrect = RRect.fromRectAndRadius(
      appFrameRect,
      const Radius.circular(24),
    );
    canvas.drawRRect(rrect, Paint()..color = appFrameFill);
    final borderPath = Path()..addRRect(rrect);
    _drawDashedPath(
      canvas,
      borderPath,
      Paint()
        ..color = appFrameBorder
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
      dashLength: 8,
      gapLength: 6,
    );
  }

  void _paintEdges(Canvas canvas) {
    final byId = <String, OverviewNodeSpec>{
      for (final n in nodes) n.id: n,
    };

    for (final edge in edges) {
      final from = byId[edge.fromId];
      final to = byId[edge.toId];
      if (from == null || to == null) continue;

      final start = _anchorOffset(from, edge.fromAlignment);
      final end = _anchorOffset(to, edge.toAlignment);
      final isHighlighted =
          activeNodeId != null &&
          (edge.fromId == activeNodeId || edge.toId == activeNodeId);
      final isDimmed = activeNodeId != null && !isHighlighted;

      final color = isHighlighted
          ? highlightArrowColor
          : defaultArrowColor.withValues(alpha: isDimmed ? 0.25 : 0.85);
      final paint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = isHighlighted ? 2.4 : 1.6
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;

      final path = _buildEdgePath(start, end, edge);
      if (edge.style == OverviewEdgeStyle.dashed) {
        _drawDashedPath(canvas, path, paint, dashLength: 6, gapLength: 5);
      } else {
        canvas.drawPath(path, paint);
      }

      // Pointes de flèche orientées le long des tangentes réelles.
      final metrics = path.computeMetrics().toList();
      if (metrics.isNotEmpty) {
        final endMetric = metrics.last;
        final endTangent = endMetric.getTangentForOffset(endMetric.length);
        if (endTangent != null) {
          _drawArrowHead(
            canvas,
            endTangent.position,
            endTangent.vector,
            color,
            isHighlighted ? 9.5 : 8.0,
          );
        }
        if (edge.bidirectional) {
          final startMetric = metrics.first;
          final startTangent = startMetric.getTangentForOffset(0);
          if (startTangent != null) {
            _drawArrowHead(
              canvas,
              startTangent.position,
              -startTangent.vector,
              color,
              isHighlighted ? 9.5 : 8.0,
            );
          }
        }
        if (edge.label != null && edge.label!.isNotEmpty) {
          final midMetric = metrics[metrics.length ~/ 2];
          final midTangent = midMetric.getTangentForOffset(
            midMetric.length * 0.5,
          );
          if (midTangent != null) {
            _drawEdgeLabel(
              canvas,
              midTangent.position,
              edge.label!,
              isHighlighted: isHighlighted,
              isDimmed: isDimmed,
            );
          }
        }
      }
    }
  }

  Offset _anchorOffset(OverviewNodeSpec node, Alignment alignment) {
    final rect = node.rect;
    final dx = rect.center.dx + (rect.width / 2) * alignment.x;
    var dy = rect.center.dy + (rect.height / 2) * alignment.y;
    if (node.showExternalMcpBadge && alignment.y > 0.8) {
      dy += 14;
    }
    return Offset(dx, dy);
  }

  Path _buildEdgePath(Offset start, Offset end, OverviewEdgeSpec edge) {
    final path = Path()..moveTo(start.dx, start.dy);
    if (edge.controlPoints.isNotEmpty) {
      for (final pt in edge.controlPoints) {
        path.lineTo(pt.dx, pt.dy);
      }
      path.lineTo(end.dx, end.dy);
      return path;
    }
    if (edge.curveBend != 0) {
      final mid = Offset(
        (start.dx + end.dx) / 2,
        (start.dy + end.dy) / 2 + edge.curveBend,
      );
      path.quadraticBezierTo(mid.dx, mid.dy, end.dx, end.dy);
      return path;
    }
    final midY = (start.dy + end.dy) / 2;
    path.cubicTo(start.dx, midY, end.dx, midY, end.dx, end.dy);
    return path;
  }

  void _drawArrowHead(
    Canvas canvas,
    Offset tip,
    Offset direction,
    Color color,
    double size,
  ) {
    final len = direction.distance;
    if (len < 0.001) return;
    final ux = direction.dx / len;
    final uy = direction.dy / len;
    final perpX = -uy;
    final perpY = ux;

    final base = Offset(tip.dx - ux * size, tip.dy - uy * size);
    final left = Offset(
      base.dx + perpX * (size * 0.56),
      base.dy + perpY * (size * 0.56),
    );
    final right = Offset(
      base.dx - perpX * (size * 0.56),
      base.dy - perpY * (size * 0.56),
    );

    final head = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(left.dx, left.dy)
      ..lineTo(right.dx, right.dy)
      ..close();
    canvas.drawPath(head, Paint()..color = color);
  }

  void _drawEdgeLabel(
    Canvas canvas,
    Offset center,
    String text, {
    required bool isHighlighted,
    required bool isDimmed,
  }) {
    final textPainter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: 10,
          fontWeight: isHighlighted ? FontWeight.w700 : FontWeight.w600,
          color: isHighlighted
              ? highlightArrowColor
              : labelTextColor.withValues(alpha: isDimmed ? 0.35 : 0.9),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final padH = 6.0;
    final padV = 2.5;
    final pillRect = Rect.fromCenter(
      center: center,
      width: textPainter.width + padH * 2,
      height: textPainter.height + padV * 2,
    );
    final pillRRect = RRect.fromRectAndRadius(
      pillRect,
      const Radius.circular(999),
    );
    canvas.drawRRect(
      pillRRect,
      Paint()
        ..color = labelBgColor.withValues(alpha: isDimmed ? 0.45 : 0.95),
    );
    canvas.drawRRect(
      pillRRect,
      Paint()
        ..color = isHighlighted
            ? highlightArrowColor.withValues(alpha: 0.75)
            : labelBorderColor.withValues(alpha: isDimmed ? 0.3 : 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
    textPainter.paint(
      canvas,
      Offset(
        pillRect.left + padH,
        pillRect.top + padV,
      ),
    );
  }

  static void _drawDashedPath(
    Canvas canvas,
    Path source,
    Paint paint, {
    required double dashLength,
    required double gapLength,
  }) {
    for (final PathMetric metric in source.computeMetrics()) {
      double distance = 0;
      while (distance < metric.length) {
        final next = math.min(distance + dashLength, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance += dashLength + gapLength;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _OverviewCanvasPainter oldDelegate) =>
      oldDelegate.activeNodeId != activeNodeId ||
      oldDelegate.appFrameFill != appFrameFill ||
      oldDelegate.defaultArrowColor != defaultArrowColor ||
      oldDelegate.highlightArrowColor != highlightArrowColor;
}

class _DashedRRectBorderPainter extends CustomPainter {
  const _DashedRRectBorderPainter({
    required this.color,
    required this.strokeWidth,
    required this.radius,
  });

  final Color color;
  final double strokeWidth;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          rect.deflate(strokeWidth / 2),
          Radius.circular(radius),
        ),
      );
    _OverviewCanvasPainter._drawDashedPath(
      canvas,
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth,
      dashLength: 7,
      gapLength: 5,
    );
  }

  @override
  bool shouldRepaint(covariant _DashedRRectBorderPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.strokeWidth != strokeWidth ||
      oldDelegate.radius != radius;
}

class _GitCylinderPainter extends CustomPainter {
  const _GitCylinderPainter({
    required this.fillColor,
    required this.topColor,
    required this.borderColor,
    required this.highlighted,
  });

  final Color fillColor;
  final Color topColor;
  final Color borderColor;
  final bool highlighted;

  @override
  void paint(Canvas canvas, Size size) {
    final ellipseH = 18.0;
    final bodyTop = ellipseH / 2;
    final bodyBottom = size.height - ellipseH / 2;

    final bodyPath = Path()
      ..moveTo(1, bodyTop)
      ..lineTo(1, bodyBottom)
      ..arcTo(
        Rect.fromLTWH(1, size.height - ellipseH - 1, size.width - 2, ellipseH),
        math.pi,
        -math.pi,
        false,
      )
      ..lineTo(size.width - 1, bodyTop)
      ..close();

    final topOval = Rect.fromLTWH(1, 1, size.width - 2, ellipseH);
    final strokePaint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = highlighted ? 2.2 : 1.4;

    canvas.drawPath(bodyPath, Paint()..color = fillColor);
    canvas.drawPath(bodyPath, strokePaint);
    canvas.drawOval(topOval, Paint()..color = topColor);
    canvas.drawOval(topOval, strokePaint);
  }

  @override
  bool shouldRepaint(covariant _GitCylinderPainter oldDelegate) =>
      oldDelegate.fillColor != fillColor ||
      oldDelegate.borderColor != borderColor ||
      oldDelegate.highlighted != highlighted;
}

class _OverviewPillarCard extends StatelessWidget {
  const _OverviewPillarCard({
    required this.icon,
    required this.accentColor,
    required this.badge,
    required this.title,
    required this.points,
    super.key,
  });

  final IconData icon;
  final Color accentColor;
  final String badge;
  final String title;
  final List<String> points;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: accentColor.withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: accentColor),
              const SizedBox(width: 6),
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    badge,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: accentColor,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            title,
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w800,
              color: colors.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          for (final point in points)
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: Icon(Icons.circle, size: 5.5, color: accentColor),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      point,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurface,
                        height: 1.38,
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
}

class _OverviewFloatingDetailCard extends StatelessWidget {
  const _OverviewFloatingDetailCard({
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

  final OverviewNodeSpec node;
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
    final related = SpecForgeOverviewCatalog.relatedNodes(node.id);

    return Material(
      elevation: 10,
      color: colors.surfaceContainerHigh,
      shadowColor: Colors.black.withValues(alpha: 0.32),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: accentColor.withValues(alpha: 0.7), width: 1.4),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: maxWidth,
          maxHeight: maxHeight,
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(node.icon, size: 18, color: accentColor),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: accentColor.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                node.category.label,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: accentColor,
                                ),
                              ),
                            ),
                            if (isPinned) ...[
                              const SizedBox(width: 6),
                              Icon(
                                Icons.push_pin_rounded,
                                size: 13,
                                color: colors.onSurfaceVariant,
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          node.title,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: colors.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    key: ValueKey('overview-popover-close-${node.id}'),
                    tooltip: 'Fermer la fiche',
                    visualDensity: VisualDensity.compact,
                    iconSize: 18,
                    onPressed: onClose,
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        node.detailedSummary,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurface,
                          height: 1.45,
                        ),
                      ),
                      if (node.capabilities.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Text(
                          'Fonctionnalités clés',
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 6),
                        for (final item in node.capabilities)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 5),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Icon(
                                    Icons.circle,
                                    size: 6,
                                    color: accentColor,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    item,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: colors.onSurface,
                                      height: 1.38,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                      if (node.technicalNote != null) ...[
                        const SizedBox(height: 8),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: accentColor.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: accentColor.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.info_outline_rounded,
                                size: 15,
                                color: accentColor,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  node.technicalNote!,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontSize: 11.5,
                                    color: colors.onSurface,
                                    height: 1.38,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (related.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Text(
                          'Éléments reliés',
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final rel in related)
                              ActionChip(
                                visualDensity: VisualDensity.compact,
                                materialTapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap,
                                avatar: Icon(rel.icon, size: 14),
                                label: Text(
                                  rel.title,
                                  style: theme.textTheme.labelSmall,
                                ),
                                onPressed: () => onSelectRelatedNode(rel.id),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              if (node.actions.isNotEmpty && onOpenDestination != null) ...[
                const SizedBox(height: 12),
                Divider(
                  height: 1,
                  color: colors.outlineVariant.withValues(alpha: 0.6),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final action in node.actions)
                      action.primary
                          ? FilledButton.icon(
                              key: ValueKey(
                                'overview-action-${node.id}-${action.destination.name}',
                              ),
                              onPressed: () =>
                                  onOpenDestination!(action.destination),
                              icon: Icon(action.icon, size: 15),
                              label: Text(action.label),
                            )
                          : OutlinedButton.icon(
                              key: ValueKey(
                                'overview-action-${node.id}-${action.destination.name}',
                              ),
                              onPressed: () =>
                                  onOpenDestination!(action.destination),
                              icon: Icon(action.icon, size: 15),
                              label: Text(action.label),
                            ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
