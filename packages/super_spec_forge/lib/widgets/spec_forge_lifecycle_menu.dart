/// Menu de `super_spec_forge` suivant la vie du projet
/// ([SpecForgeLifecycleMenu]), pages de rubrique
/// ([SpecForgeLifecycleSectionView]) et fil d'Ariane ([SpecForgeBreadcrumb]).
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/spec_forge_journey.dart';
import '../models/spec_forge_navigation_catalog.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_progress_map.dart';
import 'design_links_view.dart';
import 'spec_forge_prism_scope.dart';
import 'spec_forge_progress_mark.dart';

/// Opacité des fonds teintés par l'étape du projet.
const double _accentFillAlpha = 0.12;

String _plural(int count, String one, String many) =>
    '$count ${count > 1 ? many : one}';

/// Menu latéral permanent ; réduit à ses icônes, il s'ouvre au survol
/// par-dessus la page, sans en changer la largeur.
class SpecForgeLifecycleMenu extends StatefulWidget {
  /// Crée le menu ; [activePageId] est `null` sur une page de rubrique.
  const SpecForgeLifecycleMenu({
    required this.activeSection,
    required this.activePageId,
    required this.onOpenSection,
    required this.onOpenPage,
    this.readOnlyPageIds = const <String>{},
    this.project,
    this.gitChangesCount = 0,
    this.gitAheadCount = 0,
    this.gitBehindCount = 0,
    this.gitStatusError,
    this.pendingDecisionsCount = 0,
    this.journey,
    this.progressMap,
    this.isMcpRunning = false,
    super.key,
  });

  /// Largeur de fenêtre sous laquelle le menu et la barre se réduisent
  /// d'eux-mêmes, pour laisser aux ateliers leur largeur habituelle.
  static const double compactWidth = 1280;

  /// Durée de l'animation d'ouverture du menu réduit, dès son survol.
  static const Duration hoverAnimationDuration = Duration(milliseconds: 180);

  /// Délai avant de refermer le menu quitté par la souris.
  static const Duration hoverCloseDelay = Duration(milliseconds: 200);

  /// Rubrique active.
  final SpecForgeNavSection activeSection;

  /// Page active, ou `null` sur la page d'une rubrique.
  final String? activePageId;

  /// Ouvre la page d'une rubrique.
  final ValueChanged<SpecForgeNavSection> onOpenSection;

  /// Ouvre une page.
  final ValueChanged<SpecForgeNavPage> onOpenPage;

  /// Pages consultables mais non modifiables pour le rôle actif.
  final Set<String> readOnlyPageIds;

  /// Projet ouvert.
  final SpecForgeProject? project;

  /// Nombre de changements Git en attente.
  final int gitChangesCount;

  /// Commits locaux pas encore poussés sur la branche distante suivie.
  final int gitAheadCount;

  /// Commits distants pas encore récupérés, selon le dernier fetch.
  final int gitBehindCount;

  /// Motif affiché à la place du nombre si Git n'a pas pu être vérifié.
  final String? gitStatusError;

  /// Nombre de décisions en attente sur les spécifications.
  final int pendingDecisionsCount;

  /// Avancement par rubrique, ou `null` sans projet ouvert.
  final SpecForgeJourney? journey;

  /// Avancement par étape des features, ou `null` sans projet ouvert.
  final SpecProgressMap? progressMap;

  /// Indique si le serveur MCP est démarré.
  final bool isMcpRunning;

  @override
  State<SpecForgeLifecycleMenu> createState() => _SpecForgeLifecycleMenuState();
}

class _SpecForgeLifecycleMenuState extends State<SpecForgeLifecycleMenu>
    with SingleTickerProviderStateMixin {
  static const double _collapsedWidth = 64;
  static const double _expandedWidth = 256;

  bool? _userCollapsed;

  /// Affiche le menu complet par-dessus la page pendant le survol.
  final OverlayPortalController _hoverPanel = OverlayPortalController();
  Timer? _closeTimer;

  /// Zones survolées. Le menu complet recouvre le réduit, qui signale alors une
  /// sortie : on ne referme que si la souris a quitté les deux.
  bool _isOverMenu = false;
  bool _isOverPanel = false;

  /// Ouverture du menu survolé : 0 réduit, 1 complet.
  late final AnimationController _hoverAnimation = AnimationController(
    vsync: this,
    duration: SpecForgeLifecycleMenu.hoverAnimationDuration,
  )..addStatusListener((status) {
    if (status.isDismissed) _hidePanel();
  });
  late final CurvedAnimation _hoverWidth = CurvedAnimation(
    parent: _hoverAnimation,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );

  @override
  void dispose() {
    _closeTimer?.cancel();
    _hoverWidth.dispose();
    _hoverAnimation.dispose();
    super.dispose();
  }

  /// Retire le menu complet, qui ne signalera plus la sortie de la souris.
  void _hidePanel() {
    _isOverPanel = false;
    if (_hoverPanel.isShowing) _hoverPanel.hide();
  }

  void _handleHover(bool collapsed) {
    _closeTimer?.cancel();
    if (_isOverMenu || _isOverPanel) {
      if (!collapsed) return;
      _hoverPanel.show();
      _hoverAnimation.forward();
    } else if (_hoverPanel.isShowing) {
      _closeTimer = Timer(
        SpecForgeLifecycleMenu.hoverCloseDelay,
        _hoverAnimation.reverse,
      );
    }
  }

  void _setCollapsed(bool collapsed) {
    _closeTimer?.cancel();
    _hidePanel();
    _hoverAnimation.value = 0;
    setState(() => _userCollapsed = collapsed);
  }

  @override
  Widget build(BuildContext context) {
    final collapsed =
        _userCollapsed ??
        MediaQuery.sizeOf(context).width < SpecForgeLifecycleMenu.compactWidth;

    return OverlayPortal.overlayChildLayoutBuilder(
      controller: _hoverPanel,
      overlayChildBuilder: (context, info) => collapsed
          ? _buildHoverPanel(context, info)
          : const SizedBox.shrink(),
      child: MouseRegion(
        onEnter: (_) {
          _isOverMenu = true;
          _handleHover(collapsed);
        },
        onExit: (_) {
          _isOverMenu = false;
          _handleHover(collapsed);
        },
        child: SizedBox(
          key: const ValueKey('spec-forge-lifecycle-menu'),
          width: collapsed ? _collapsedWidth : _expandedWidth,
          child: _buildMenu(context, collapsed: collapsed),
        ),
      ),
    );
  }

  /// Menu complet, posé exactement sur le menu réduit, dont il s'élargit.
  Widget _buildHoverPanel(
    BuildContext context,
    OverlayChildLayoutInfo info,
  ) => Transform(
    transform: info.childPaintTransform,
    child: Align(
      alignment: Alignment.topLeft,
      child: AnimatedBuilder(
        animation: _hoverAnimation,
        builder: (context, menu) => MouseRegion(
          onEnter: (_) {
            _isOverPanel = true;
            _handleHover(true);
          },
          onExit: (_) {
            _isOverPanel = false;
            _handleHover(true);
          },
          // Pendant l'animation, un clic va à l'icône visée du menu réduit :
          // les entrées du menu complet ne sont pas à la même hauteur.
          opaque: _hoverAnimation.isCompleted,
          child: IgnorePointer(
            ignoring: !_hoverAnimation.isCompleted,
            child: Opacity(
              opacity: (_hoverAnimation.value * 2).clamp(0.0, 1.0),
              child: Material(
                key: const ValueKey('spec-forge-lifecycle-menu-hover'),
                elevation: 8,
                clipBehavior: Clip.hardEdge,
                child: SizedBox(
                  width:
                      _collapsedWidth +
                      (_expandedWidth - _collapsedWidth) * _hoverWidth.value,
                  height: info.childSize.height,
                  child: menu,
                ),
              ),
            ),
          ),
        ),
        // Mis en page à sa largeur finale : les libellés ne bougent pas.
        child: OverflowBox(
          alignment: Alignment.topLeft,
          minWidth: _expandedWidth,
          maxWidth: _expandedWidth,
          child: _buildMenu(context, collapsed: false, hovering: true),
        ),
      ),
    ),
  );

  /// Contenu du menu ; [hovering] pour le menu ouvert par le survol.
  Widget _buildMenu(
    BuildContext context, {
    required bool collapsed,
    bool hovering = false,
  }) => Material(
    color: Theme.of(context).colorScheme.surfaceContainerLow,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            children: [
              if (!collapsed)
                _ContextTile(
                  tileKey: const ValueKey('nav-project'),
                  caption: 'Projet',
                  value: widget.project?.name ?? 'Aucun projet ouvert',
                  icon: Icons.folder_open_outlined,
                  progressMap: widget.progressMap,
                  onTap: () =>
                      widget.onOpenPage(SpecForgeNavSection.home.pages.first),
                ),
              for (final scope in SpecForgeNavScope.values) ...[
                if (collapsed)
                  if (scope != SpecForgeNavScope.project)
                    const Divider(height: 16)
                  else
                    const SizedBox.shrink()
                else
                  _buildHeading(context, scope.label),
                for (final section in SpecForgeNavSection.values)
                  if (section.scope == scope)
                    ..._buildSection(context, section, collapsed),
              ],
            ],
          ),
        ),
        const Divider(height: 1),
        _buildFooter(collapsed: collapsed, hovering: hovering),
      ],
    ),
  );

  Widget _buildHeading(BuildContext context, String label, {double left = 12}) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(left, 14, 12, 4),
      child: Semantics(
        header: true,
        child: Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  List<Widget> _buildSection(
    BuildContext context,
    SpecForgeNavSection section,
    bool collapsed,
  ) {
    final active = section == widget.activeSection;
    final isTools = section == SpecForgeNavSection.tools;
    final gitCount = isTools ? widget.gitChangesCount : 0;
    final gitError = isTools ? widget.gitStatusError : null;
    final mcpRunning = isTools && widget.isMcpRunning;
    final decisions = section == SpecForgeNavSection.specify
        ? widget.pendingDecisionsCount
        : 0;
    final progress = SpecForgeJourney.trackedSections.contains(section)
        ? widget.journey?.progressOf(section)
        : null;
    final decisionsLabel =
        '${_plural(decisions, 'décision', 'décisions')} à prendre '
        'sur le projet';
    final gitLabel =
        gitError ??
        '${_plural(gitCount, 'fichier', 'fichiers')} avec des changements Git';
    final gitAhead = gitError == null && isTools ? widget.gitAheadCount : 0;
    final gitBehind = gitError == null && isTools ? widget.gitBehindCount : 0;
    final gitSyncLabel = <String>[
      if (gitAhead > 0)
        '${_plural(gitAhead, 'commit', 'commits')} à pousser (Push)',
      if (gitBehind > 0)
        '${_plural(gitBehind, 'commit', 'commits')} à récupérer (Pull)',
    ].join(' · ');
    final showGitCount = gitCount > 0 || gitError != null;
    final showGitBadge = showGitCount || gitSyncLabel.isNotEmpty;

    void openVersions() => widget.onOpenPage(
      section.pages.firstWhere((page) => page.area == SpecForgeNavArea.git),
    );

    final accent = section.accentFor(Theme.of(context).brightness);
    final isCurrentStage =
        progress != null && widget.journey?.currentSection == section;
    Widget icon = Icon(section.icon, size: 20, color: accent);
    if (collapsed && (decisions > 0 || showGitBadge)) {
      // Menu réduit : un point suffit, le nombre est dans l'infobulle.
      final colors = Theme.of(context).colorScheme;
      icon = Badge(
        smallSize: 8,
        backgroundColor: decisions > 0
            ? specForgeDecisionFill
            : gitError != null
            ? colors.error
            : colors.outline,
        child: icon,
      );
    }
    final showExpertTerms = SpecForgePrismScope.of(context).infoLevel.isExpert;
    return <Widget>[
      _MenuTile(
        tileKey: ValueKey('nav-section-${section.name}'),
        label: section.label,
        icon: icon,
        detail: isCurrentStage
            ? specForgeCurrentStageLabel
            : mcpRunning
            ? 'MCP actif'
            : null,
        detailColor: isCurrentStage
            ? accent
            : Theme.of(context).brightness == Brightness.dark
            ? const Color(0xFF4ADE80)
            : const Color(0xFF166534),
        trailing: <Widget>[
          if (decisions > 0)
            _CountBadge(
              key: const ValueKey('nav-specify-decisions-count'),
              count: decisions,
              tooltip: decisionsLabel,
              isDecision: true,
            ),
          if (!collapsed && gitSyncLabel.isNotEmpty)
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: openVersions,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: _GitSyncBadge(
                  key: const ValueKey('nav-git-sync'),
                  ahead: gitAhead,
                  behind: gitBehind,
                  tooltip: '$gitSyncLabel · Ouvrir Versions',
                ),
              ),
            ),
          if (!collapsed && showGitCount)
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: openVersions,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: gitError == null
                    ? _CountBadge(
                        key: const ValueKey('nav-git-count'),
                        count: gitCount,
                        icon: Icons.commit_outlined,
                        tooltip: '$gitLabel · Ouvrir Versions',
                      )
                    : Tooltip(
                        message: '$gitLabel · Ouvrir Versions',
                        child: Icon(
                          Icons.error_outline,
                          key: const ValueKey('nav-git-status-error'),
                          size: 16,
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
              ),
            ),
          if (progress != null)
            Tooltip(
              message: progress.label,
              child: SpecForgeProgressMark(
                key: ValueKey('nav-progress-${section.name}'),
                progress: progress,
                size: 16,
              ),
            ),
        ],
        collapsedTooltip: <String>[
          section.label,
          if (isCurrentStage) specForgeCurrentStageLabel,
          if (progress != null) progress.label,
          if (decisions > 0) decisionsLabel,
          if (showGitCount) gitLabel,
          if (gitSyncLabel.isNotEmpty) gitSyncLabel,
          if (mcpRunning) 'MCP actif',
        ].join(' · '),
        collapsed: collapsed,
        selected: active && (widget.activePageId == null || collapsed),
        emphasized: active,
        accent: accent,
        showAccentBar: active,
        // Menu réduit : un contour remplace le texte « Étape actuelle ».
        outlined: collapsed && isCurrentStage,
        onTap: () => widget.onOpenSection(section),
      ),
      if (active && !collapsed)
        for (final (index, page) in section.pages.indexed) ...[
          if (page.group case final group?
              when index == 0 || section.pages[index - 1].group != group)
            _buildHeading(context, group, left: 30),
          _buildPage(
            context, section, page, showExpertTerms, accent, decisions,
            decisionsLabel,
          ),
        ],
    ];
  }

  Widget _buildPage(
    BuildContext context,
    SpecForgeNavSection section,
    SpecForgeNavPage page,
    bool showExpertTerms,
    Color? accent,
    int decisions,
    String decisionsLabel,
  ) {
    final unavailable = _outOfScopeReason(section, page);
    return _MenuTile(
      tileKey: ValueKey('nav-page-${page.id}'),
      label: page.label,
      detail: showExpertTerms ? page.expertTerm : null,
      indent: 30,
      disabledTooltip: unavailable,
      trailing: <Widget>[
        if (unavailable == null && widget.readOnlyPageIds.contains(page.id))
          Tooltip(
            message: specForgeRoleReadOnlyLabel,
            child: Icon(
              Icons.visibility_outlined,
              key: ValueKey('nav-read-only-${page.id}'),
              size: 16,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        if (page.area == SpecForgeNavArea.remainingWork && decisions > 0)
          _CountBadge(
            key: const ValueKey('nav-decisions-count'),
            count: decisions,
            tooltip: decisionsLabel,
            isDecision: true,
          ),
        if (section == SpecForgeNavSection.specify)
          ?_buildPageProgress(context, page),
      ],
      selected: page.id == widget.activePageId,
      emphasized: page.id == widget.activePageId,
      accent: accent,
      onTap: unavailable == null ? () => widget.onOpenPage(page) : null,
    );
  }

  /// Raison pour laquelle [page] de « Spécifier » est sans objet sur la
  /// feature active (toutes ses étapes le sont, comme les écrans hors
  /// périmètre), sinon `null`.
  String? _outOfScopeReason(
    SpecForgeNavSection section,
    SpecForgeNavPage page,
  ) {
    final project = widget.project;
    if (project == null || section != SpecForgeNavSection.specify) return null;
    final row = widget.progressMap?.rowOf(project.activeFeature.id);
    if (row == null) return null;
    final cells = row.cells.where((cell) => cell.step.pageId == page.id);
    if (cells.isEmpty ||
        cells.any((cell) => cell.state != SpecProgressState.notApplicable)) {
      return null;
    }
    final feature = row.feature.code.isEmpty
        ? row.feature.name
        : row.feature.code;
    return 'Sans objet pour $feature';
  }

  /// Avancement de [page] sur la feature active : un décompte si la page mène
  /// plusieurs étapes, sinon une pastille ; `null` si rien n'est à mener.
  Widget? _buildPageProgress(BuildContext context, SpecForgeNavPage page) {
    final project = widget.project;
    if (project == null) return null;
    final row = widget.progressMap?.rowOf(project.activeFeature.id);
    final cells = row?.cellsOfPage(page.id);
    if (row == null || cells == null || cells.isEmpty) return null;
    final feature = row.feature.code.isEmpty
        ? row.feature.name
        : row.feature.code;
    final validated = cells
        .where((cell) => cell.state == SpecProgressState.validated)
        .length;
    final key = ValueKey('nav-page-progress-${page.id}');
    if (cells.length > 1) {
      return Tooltip(
        message:
            '${_plural(validated, 'étape validée', 'étapes validées')} '
            'sur ${cells.length} pour $feature',
        child: Text(
          '$validated / ${cells.length}',
          key: key,
          style: Theme.of(context).textTheme.labelMedium
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      );
    }
    final progress = switch (cells.single.state) {
      SpecProgressState.validated => SpecForgeSectionProgress.done,
      SpecProgressState.todo => SpecForgeSectionProgress.todo,
      _ => SpecForgeSectionProgress.inProgress,
    };
    return Tooltip(
      message: '${progress.label} pour $feature',
      child: SpecForgeProgressMark(key: key, progress: progress, size: 16),
    );
  }

  Widget _buildFooter({required bool collapsed, required bool hovering}) {
    // Ouvert par le survol, le menu reste réduit : le bouton le déplie.
    final expands = collapsed || hovering;
    final toggle = IconButton(
      key: const ValueKey('nav-collapse-btn'),
      tooltip: expands ? 'Déplier le menu' : 'Réduire le menu',
      icon: Icon(
        expands
            ? Icons.keyboard_double_arrow_right_rounded
            : Icons.keyboard_double_arrow_left_rounded,
      ),
      onPressed: () => _setCollapsed(!expands),
    );
    if (collapsed) {
      return toggle;
    }
    return Align(alignment: Alignment.centerRight, child: toggle);
  }
}

class _ContextTile extends StatelessWidget {
  const _ContextTile({
    required this.caption,
    required this.value,
    required this.icon,
    this.progressMap,
    this.onTap,
    this.tileKey,
  });

  final String caption;
  final String value;
  final IconData icon;

  /// Avancement affiché sous le nom, s'il y a des étapes à mener.
  final SpecProgressMap? progressMap;
  final VoidCallback? onTap;
  final Key? tileKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Material(
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: InkWell(
        key: tileKey,
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      caption,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (progressMap case final map? when map.stepsCount > 0)
                      _ProjectProgress(map: map),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(icon, size: 18, color: colors.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

/// Barre fine et décompte des étapes validées du projet.
class _ProjectProgress extends StatelessWidget {
  const _ProjectProgress({required this.map});

  final SpecProgressMap map;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final total = map.stepsCount;
    final validated = map.countOf(SpecProgressState.validated);
    return Tooltip(
      message:
          '${_plural(validated, 'étape validée', 'étapes validées')} '
          'sur $total dans le projet',
      child: Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Row(
          children: [
            Expanded(
              // Le décompte, juste à côté, donne la même information en texte.
              child: ExcludeSemantics(
                child: LinearProgressIndicator(
                  value: validated / total,
                  minHeight: 4,
                  borderRadius: BorderRadius.circular(2),
                  backgroundColor: colors.surfaceContainerHighest,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '$validated / $total',
              key: const ValueKey('nav-project-progress'),
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Nombre en fin de ligne : ambre pour une décision, neutre pour une info.
class _CountBadge extends StatelessWidget {
  const _CountBadge({
    required this.count,
    required this.tooltip,
    this.isDecision = false,
    this.icon,
    super.key,
  });

  final int count;
  final String tooltip;
  final bool isDecision;

  /// Pictogramme précédant le nombre pour en indiquer la nature.
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final backgroundColor = isDecision
        ? specForgeDecisionFill
        : colors.surfaceContainerHighest;
    final textColor = isDecision
        ? specForgeDecisionInk
        : colors.onSurfaceVariant;
    final text = count > 999 ? '999+' : '$count';
    return Tooltip(
      message: tooltip,
      child: icon == null
          ? Badge(
              label: Text(text),
              backgroundColor: backgroundColor,
              textColor: textColor,
            )
          : Badge(
              backgroundColor: backgroundColor,
              textColor: textColor,
              label: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(icon, size: 11, color: textColor),
                  const SizedBox(width: 2),
                  Text(text),
                ],
              ),
            ),
    );
  }
}

class _GitSyncBadge extends StatelessWidget {
  const _GitSyncBadge({
    required this.ahead,
    required this.behind,
    required this.tooltip,
    super.key,
  });

  final int ahead;
  final int behind;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final ink = behind > 0 ? colors.onTertiaryContainer : colors.onSurfaceVariant;
    return Tooltip(
      message: tooltip,
      child: Badge(
        backgroundColor: behind > 0
            ? colors.tertiaryContainer
            : colors.surfaceContainerHighest,
        textColor: ink,
        label: Text(
          <String>[
            if (ahead > 0) '↑$ahead',
            if (behind > 0) '↓$behind',
          ].join(' '),
        ),
      ),
    );
  }
}

class _MenuTile extends StatelessWidget {
  const _MenuTile({
    required this.tileKey,
    required this.label,
    required this.selected,
    required this.emphasized,
    required this.onTap,
    this.icon,
    this.detail,
    this.detailColor,
    this.indent = 0,
    this.collapsed = false,
    this.collapsedTooltip,
    this.trailing = const <Widget>[],
    this.disabledTooltip,
    this.accent,
    this.showAccentBar = false,
    this.outlined = false,
  });

  final Key tileKey;
  final String label;
  final String? detail;
  final Color? detailColor;
  final Widget? icon;
  final double indent;
  final bool collapsed;

  /// Infobulle du menu réduit ; [label] par défaut.
  final String? collapsedTooltip;

  /// Indicateurs affichés en fin de ligne, menu déplié.
  final List<Widget> trailing;
  final bool selected;
  final bool emphasized;

  /// `null` quand l'entrée est désactivée.
  final VoidCallback? onTap;

  /// Raison de la désactivation, affichée en infobulle.
  final String? disabledTooltip;

  /// Teinte de l'étape du projet ; `null` garde les couleurs du thème.
  final Color? accent;

  /// Affiche la barre verticale de l'étape active.
  final bool showAccentBar;

  /// Entoure la tuile de [accent].
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final accent = this.accent;
    final baseForeground = selected && accent == null
        ? colors.onSecondaryContainer
        : colors.onSurface;
    final foreground = onTap == null
        ? baseForeground.withValues(alpha: 0.38)
        : baseForeground;
    final leading = icon;
    final surface = Material(
      color: !selected
          ? Colors.transparent
          : accent?.withValues(alpha: _accentFillAlpha) ??
                colors.secondaryContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: outlined && accent != null
            ? BorderSide(color: accent, width: 1.5)
            : BorderSide.none,
      ),
      child: InkWell(
        key: tileKey,
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 36),
          child: Padding(
            padding: collapsed
                ? EdgeInsets.zero
                : const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            child: IconTheme.merge(
              data: IconThemeData(color: foreground),
              child: collapsed
                  ? Center(child: leading)
                  : Row(
                      children: [
                        if (leading != null) ...[
                          leading,
                          const SizedBox(width: 12),
                        ],
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                label,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: foreground,
                                  fontWeight: emphasized
                                      ? FontWeight.w700
                                      : FontWeight.w400,
                                ),
                              ),
                              if (detail != null)
                                Text(
                                  detail!,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color:
                                        detailColor ?? colors.onSurfaceVariant,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        for (final indicator in trailing) ...[
                          const SizedBox(width: 8),
                          indicator,
                        ],
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
    final tile = showAccentBar && accent != null
        ? Stack(
            fit: StackFit.passthrough,
            children: [
              surface,
              Positioned(
                left: 0,
                top: 6,
                bottom: 6,
                width: 4,
                child: IgnorePointer(
                  child: DecoratedBox(
                    key: const ValueKey('nav-section-accent-bar'),
                    decoration: BoxDecoration(
                      color: accent,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ),
            ],
          )
        : surface;
    return Padding(
      padding: EdgeInsets.only(left: indent, bottom: 2),
      child: Semantics(
        selected: selected,
        button: true,
        enabled: onTap != null,
        child: collapsed
            ? Tooltip(message: collapsedTooltip ?? label, child: tile)
            : disabledTooltip != null
            ? Tooltip(message: disabledTooltip, child: tile)
            : tile,
      ),
    );
  }
}

/// Page d'une rubrique : présente les cartes avec leurs compteurs,
/// alertes, sélecteurs et actions, sous les libellés du menu.
class SpecForgeLifecycleSectionView extends StatelessWidget {
  /// Crée la page de [section] à partir des cartes de [sources].
  const SpecForgeLifecycleSectionView({
    required this.section,
    required this.sources,
    required this.onOpenPage,
    this.readOnlyPageIds = const <String>{},
    this.showRoadmap = false,
    this.headerTrailing,
    this.remainingWorkSummary,
    this.progress,
    this.quote,
    super.key,
  });

  /// Rubrique affichée.
  final SpecForgeNavSection section;

  /// Sections fournissant les cartes à jour.
  final List<DesignLinkSection> sources;

  /// Pages dont le rôle actif ne permet que la consultation.
  final Set<String> readOnlyPageIds;

  /// Ouvre une page.
  final ValueChanged<SpecForgeNavPage> onOpenPage;

  /// Affiche la feuille de route à la place des pages de la rubrique.
  final bool showRoadmap;

  /// Contrôle affiché à droite du titre, ou dessous si la place manque.
  final Widget? headerTrailing;

  /// Résumé affiché sur la carte « Reste à faire ».
  final String? remainingWorkSummary;

  /// Avancement affiché sous les cartes ; la citation le suit alors au lieu de
  /// rester en bas de page, pour lui laisser la hauteur.
  final Widget? progress;

  /// Citation affichée en bas de page, sauf au niveau Light.
  final Widget? quote;

  List<DesignLinkSection> _buildPages() {
    final cards = <String, DesignLinkItem>{
      for (final source in sources)
        for (final item in source.items) item.id: item,
    };
    final selector = section == SpecForgeNavSection.design
        ? sources.map((s) => s.domainSelector).nonNulls.firstOrNull
        : null;
    final groups = <String?, List<DesignLinkItem>>{};
    for (final page in section.pages) {
      final card = cards[page.id];
      groups
          .putIfAbsent(page.group, () => <DesignLinkItem>[])
          .add(
            DesignLinkItem(
              id: page.id,
              label: page.label,
              icon: card?.icon ?? page.icon,
              subtitle:
                  card?.subtitle ??
                  (page.area == SpecForgeNavArea.remainingWork
                      ? remainingWorkSummary
                      : null) ??
                  page.description,
              metric: card?.metric,
              status: card?.status,
              highlightSubtitle: card?.highlightSubtitle ?? false,
              tooltip: card?.tooltip ?? page.description,
              cornerAction: card?.cornerAction,
              isDisabled: card?.isDisabled ?? false,
              isReadOnly: readOnlyPageIds.contains(page.id),
            ),
          );
    }
    return <DesignLinkSection>[
      for (final entry in groups.entries)
        DesignLinkSection(
          id: '${section.name}-${entry.key ?? 'pages'}',
          title: entry.key ?? 'Pages',
          domainSelector: entry.key == SpecForgeNavSection.designApiGroup
              ? selector
              : null,
          items: entry.value,
        ),
    ];
  }

  /// Cartes à venir, présentées comme inactives pour rester visibles à tous les
  /// niveaux d'information.
  List<DesignLinkSection> _buildRoadmap() => <DesignLinkSection>[
    for (final source in sources)
      if (source.items.any((item) => item.isComingSoon))
        DesignLinkSection(
          id: 'roadmap-${source.id}',
          title: source.title,
          items: <DesignLinkItem>[
            for (final item in source.items)
              if (item.isComingSoon)
                DesignLinkItem(
                  id: item.id,
                  label: item.label,
                  icon: item.icon,
                  subtitle: item.subtitle,
                  tooltip: item.tooltip,
                  isDisabled: true,
                ),
          ],
        ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final showQuote =
        quote != null && !SpecForgePrismScope.of(context).infoLevel.isLight;
    final progress = showRoadmap ? null : this.progress;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 24, 28, 0),
          child: Wrap(
            spacing: 48,
            runSpacing: 16,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    showRoadmap ? 'Feuille de route' : section.label,
                    key: const ValueKey('nav-section-title'),
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    showRoadmap ? 'Fonctionnalités à venir' : section.question,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              ?headerTrailing,
            ],
          ),
        ),
        Expanded(
          child: DesignLinksView(
            key: ValueKey('nav-cards-${section.name}-$showRoadmap'),
            keyPrefix: 'nav',
            showDefaultHeader: false,
            accent: section.accentFor(theme.brightness),
            sections: showRoadmap ? _buildRoadmap() : _buildPages(),
            footer: progress == null
                ? null
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      progress,
                      if (showQuote) ...[const SizedBox(height: 32), ?quote],
                    ],
                  ),
            onLinkTap: (item) {
              final page = SpecForgeNavSection.locate(item.id)?.page;
              if (page != null) {
                onOpenPage(page);
                return;
              }
              ScaffoldMessenger.maybeOf(context)
                ?..hideCurrentSnackBar()
                ..showSnackBar(
                  SnackBar(
                    content: Text('${item.label} — bientôt disponible'),
                    behavior: SnackBarBehavior.floating,
                    duration: const Duration(seconds: 2),
                  ),
                );
            },
          ),
        ),
        if (showQuote && !showRoadmap && progress == null)
          Padding(
            padding: const EdgeInsets.fromLTRB(28, 0, 28, 20),
            child: Align(alignment: Alignment.centerLeft, child: quote),
          ),
      ],
    );
  }
}

/// Élément du fil d'Ariane ; [onTap] est `null` pour la page courante et
/// [section] n'est renseignée que pour l'élément nommant la rubrique.
typedef SpecForgeCrumb = ({
  String label,
  VoidCallback? onTap,
  SpecForgeNavSection? section,
});

/// Construit le sélecteur inséré après le premier élément du fil d'Ariane ;
/// [maxLabelWidth] est la largeur restante pour son libellé.
typedef SpecForgeCrumbSelectorBuilder =
    Widget Function(BuildContext context, double maxLabelWidth);

/// Fil d'Ariane cliquable de la barre d'application.
class SpecForgeBreadcrumb extends StatelessWidget {
  /// Crée le fil d'Ariane depuis [crumbs].
  const SpecForgeBreadcrumb({required this.crumbs, this.selector, super.key});

  /// Éléments, du plus général au plus précis.
  final List<SpecForgeCrumb> crumbs;

  /// Sélecteur optionnel (feature active) placé après le premier élément.
  final SpecForgeCrumbSelectorBuilder? selector;

  /// Largeur des parties fixes du sélecteur (icônes, marges, bordure).
  static const double selectorChromeWidth = 64;

  static const double _chevronWidth = 16;
  static const double _crumbPadding = 12;
  static const double _stageIconSize = 16;
  static const double _stageIconGap = 4;

  /// Largeur de [text] rendu sur une ligne avec [style].
  static double textWidth(BuildContext context, String text, TextStyle? style) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: DefaultTextStyle.of(context).style.merge(style),
      ),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  TextStyle? _crumbStyle(TextStyle? style, int index) => style?.copyWith(
    fontWeight: index == crumbs.length - 1 ? FontWeight.w700 : FontWeight.w400,
  );

  Widget _crumb(BuildContext context, TextStyle? style, int index) {
    final crumb = crumbs[index];
    final accent = crumb.section?.accentFor(Theme.of(context).brightness);
    final label = Text(
      crumb.label,
      style: _crumbStyle(style, index)?.copyWith(color: accent),
    );
    final content = InkWell(
      key: ValueKey('nav-crumb-$index'),
      borderRadius: BorderRadius.circular(6),
      onTap: crumb.onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: _crumbPadding / 2,
          vertical: 6,
        ),
        child: accent == null
            ? label
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    crumb.section!.icon,
                    size: _stageIconSize,
                    color: accent,
                  ),
                  const SizedBox(width: _stageIconGap),
                  label,
                ],
              ),
      ),
    );
    if (accent == null) return content;
    return Material(
      key: const ValueKey('nav-crumb-stage'),
      color: accent.withValues(alpha: _accentFillAlpha),
      borderRadius: BorderRadius.circular(6),
      child: content,
    );
  }

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.titleSmall;
    final selector = this.selector;
    Widget row(double maxLabelWidth) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (index, _) in crumbs.indexed) ...[
          if (index > 0) const Icon(Icons.chevron_right_rounded, size: 16),
          _crumb(context, style, index),
          if (index == 0 && selector != null) ...[
            const Icon(Icons.chevron_right_rounded, size: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: selector(context, maxLabelWidth),
            ),
          ],
        ],
      ],
    );
    Widget scroller(double maxLabelWidth) => Align(
      alignment: Alignment.centerLeft,
      child: SingleChildScrollView(
        key: const ValueKey('spec-forge-breadcrumb'),
        scrollDirection: Axis.horizontal,
        // Garde la page courante visible lorsque le fil dépasse la largeur.
        reverse: true,
        child: row(maxLabelWidth),
      ),
    );
    if (selector == null) return scroller(0);
    return LayoutBuilder(
      builder: (context, constraints) {
        var crumbsWidth = _chevronWidth * crumbs.length + 8;
        for (final (index, crumb) in crumbs.indexed) {
          crumbsWidth +=
              textWidth(context, crumb.label, _crumbStyle(style, index)) +
              _crumbPadding;
          if (crumb.section?.lightAccent != null) {
            crumbsWidth += _stageIconSize + _stageIconGap;
          }
        }
        final remaining =
            constraints.maxWidth - crumbsWidth - selectorChromeWidth;
        return scroller(remaining.clamp(0.0, 480.0));
      },
    );
  }
}

/// Bouton de recherche globale de la barre d'application.
class SpecForgeSearchButton extends StatelessWidget {
  /// Crée le bouton ouvrant la recherche.
  const SpecForgeSearchButton({required this.onPressed, super.key});

  /// Ouvre la recherche globale.
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    // La barre est partagée avec les actions de page : le libellé ne s'affiche
    // que si la largeur le permet.
    if (MediaQuery.sizeOf(context).width <
        SpecForgeLifecycleMenu.compactWidth) {
      return IconButton(
        key: const ValueKey('spec-forge-search-btn'),
        tooltip: 'Rechercher partout (Ctrl+K)',
        visualDensity: VisualDensity.compact,
        iconSize: 20,
        icon: const Icon(Icons.search_rounded),
        onPressed: onPressed,
      );
    }
    return OutlinedButton.icon(
      key: const ValueKey('spec-forge-search-btn'),
      style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
      onPressed: onPressed,
      icon: const Icon(Icons.search_rounded, size: 18),
      label: const Text('Rechercher  Ctrl+K'),
    );
  }
}
