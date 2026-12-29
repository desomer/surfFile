/// Nouveau menu de `super_spec_forge` suivant la vie du projet
/// ([SpecForgeLifecycleMenu]), pages de rubrique
/// ([SpecForgeLifecycleSectionView]) et fil d'Ariane ([SpecForgeBreadcrumb]).
library;

import 'package:material_ui/material_ui.dart';

import '../models/spec_forge_navigation_catalog.dart';
import '../models/spec_forge_project.dart';
import 'design_links_view.dart';
import 'spec_forge_prism_scope.dart';

/// Menu latéral permanent du mode `lifecycle`.
class SpecForgeLifecycleMenu extends StatefulWidget {
  /// Crée le menu ; [activePageId] est `null` sur une page de rubrique.
  const SpecForgeLifecycleMenu({
    required this.activeSection,
    required this.activePageId,
    required this.onOpenSection,
    required this.onOpenPage,
    required this.onUseClassicMenu,
    this.project,
    this.gitChangesCount = 0,
    this.pendingDecisionsCount = 0,
    this.isMcpRunning = false,
    super.key,
  });

  /// Largeur de fenêtre sous laquelle le menu et la barre se réduisent
  /// d'eux-mêmes, pour laisser aux ateliers leur largeur habituelle.
  static const double compactWidth = 1280;

  /// Rubrique active.
  final SpecForgeNavSection activeSection;

  /// Page active, ou `null` sur la page d'une rubrique.
  final String? activePageId;

  /// Ouvre la page d'une rubrique.
  final ValueChanged<SpecForgeNavSection> onOpenSection;

  /// Ouvre une page.
  final ValueChanged<SpecForgeNavPage> onOpenPage;

  /// Réaffiche le menu historique.
  final VoidCallback onUseClassicMenu;

  /// Projet ouvert.
  final SpecForgeProject? project;

  /// Nombre de changements Git en attente.
  final int gitChangesCount;

  /// Nombre de décisions en attente sur les spécifications.
  final int pendingDecisionsCount;

  /// Indique si le serveur MCP est démarré.
  final bool isMcpRunning;

  @override
  State<SpecForgeLifecycleMenu> createState() => _SpecForgeLifecycleMenuState();
}

class _SpecForgeLifecycleMenuState extends State<SpecForgeLifecycleMenu> {
  bool? _userCollapsed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final collapsed =
        _userCollapsed ??
        MediaQuery.sizeOf(context).width < SpecForgeLifecycleMenu.compactWidth;

    return Material(
      color: colors.surfaceContainerLow,
      child: SizedBox(
        key: const ValueKey('spec-forge-lifecycle-menu'),
        width: collapsed ? 64 : 256,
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
                      onTap: () => widget.onOpenPage(
                        SpecForgeNavSection.home.pages.first,
                      ),
                    ),
                  for (final scope in SpecForgeNavScope.values) ...[
                    if (collapsed)
                      if (scope != SpecForgeNavScope.project)
                        const Divider(height: 16)
                      else
                        const SizedBox.shrink()
                    else
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 14, 12, 4),
                        child: Text(
                          scope.label,
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                color: colors.onSurfaceVariant,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ),
                    for (final section in SpecForgeNavSection.values)
                      if (section.scope == scope)
                        ..._buildSection(context, section, collapsed),
                  ],
                ],
              ),
            ),
            const Divider(height: 1),
            _buildFooter(context, collapsed),
          ],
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
    Widget icon = Icon(section.icon, size: 20);
    final gitCount = isTools ? widget.gitChangesCount : 0;
    if (isTools && widget.isMcpRunning) {
      icon = Badge(
        backgroundColor: const Color(0xFF22C55E),
        smallSize: 8,
        child: icon,
      );
    } else if (collapsed && gitCount > 0) {
      // Menu réduit : un point suffit, le nombre est dans l'infobulle.
      icon = Badge(smallSize: 8, child: icon);
    }
    final showExpertTerms = SpecForgePrismScope.of(context).infoLevel.isExpert;
    return <Widget>[
      _MenuTile(
        tileKey: ValueKey('nav-section-${section.name}'),
        label: section.label,
        icon: icon,
        badgeCount: gitCount,
        collapsed: collapsed,
        selected: active && (widget.activePageId == null || collapsed),
        emphasized: active,
        onTap: () => widget.onOpenSection(section),
      ),
      if (active && !collapsed)
        for (final page in section.pages)
          _MenuTile(
            tileKey: ValueKey('nav-page-${page.id}'),
            label: page.label,
            detail: showExpertTerms ? page.expertTerm : null,
            indent: 30,
            badgeKey: const ValueKey('nav-decisions-count'),
            badgeCount: page.area == SpecForgeNavArea.remainingWork
                ? widget.pendingDecisionsCount
                : 0,
            selected: page.id == widget.activePageId,
            emphasized: page.id == widget.activePageId,
            onTap: () => widget.onOpenPage(page),
          ),
    ];
  }

  Widget _buildFooter(BuildContext context, bool collapsed) {
    final toggle = IconButton(
      key: const ValueKey('nav-collapse-btn'),
      tooltip: collapsed ? 'Déplier le menu' : 'Réduire le menu',
      icon: Icon(
        collapsed
            ? Icons.keyboard_double_arrow_right_rounded
            : Icons.keyboard_double_arrow_left_rounded,
      ),
      onPressed: () => setState(() => _userCollapsed = !collapsed),
    );
    const classicKey = ValueKey('nav-use-classic-btn');
    if (collapsed) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            key: classicKey,
            tooltip: 'Revenir au menu précédent',
            icon: const Icon(Icons.swap_horiz_rounded),
            onPressed: widget.onUseClassicMenu,
          ),
          toggle,
        ],
      );
    }
    return Row(
      children: [
        Expanded(
          child: TextButton.icon(
            key: classicKey,
            onPressed: widget.onUseClassicMenu,
            icon: const Icon(Icons.swap_horiz_rounded, size: 18),
            label: const Text('Menu précédent'),
          ),
        ),
        toggle,
      ],
    );
  }
}

class _ContextTile extends StatelessWidget {
  const _ContextTile({
    required this.caption,
    required this.value,
    required this.icon,
    this.onTap,
    this.tileKey,
  });

  final String caption;
  final String value;
  final IconData icon;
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
                  ],
                ),
              ),
              Icon(icon, size: 18, color: colors.onSurfaceVariant),
            ],
          ),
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
    this.indent = 0,
    this.collapsed = false,
    this.badgeCount = 0,
    this.badgeKey = const ValueKey('nav-git-count'),
  });

  final Key tileKey;
  final String label;
  final String? detail;
  final Widget? icon;
  final double indent;
  final bool collapsed;

  /// Nombre affiché en fin de ligne, s'il n'est pas nul.
  final int badgeCount;
  final Key badgeKey;
  final bool selected;
  final bool emphasized;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final foreground = selected
        ? colors.onSecondaryContainer
        : colors.onSurface;
    final leading = icon;
    final tile = Material(
      color: selected ? colors.secondaryContainer : Colors.transparent,
      borderRadius: BorderRadius.circular(8),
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
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (badgeCount > 0) ...[
                          const SizedBox(width: 8),
                          Badge.count(key: badgeKey, count: badgeCount),
                        ],
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
    return Padding(
      padding: EdgeInsets.only(left: indent, bottom: 2),
      child: Semantics(
        selected: selected,
        button: true,
        child: collapsed
            ? Tooltip(
                message: badgeCount > 0
                    ? '$label · $badgeCount changement(s) Git'
                    : label,
                child: tile,
              )
            : tile,
      ),
    );
  }
}

/// Page d'une rubrique : réutilise les cartes historiques avec leurs compteurs,
/// alertes, sélecteurs et actions, sous leurs nouveaux libellés.
class SpecForgeLifecycleSectionView extends StatelessWidget {
  /// Crée la page de [section] à partir des [sources] du menu historique.
  const SpecForgeLifecycleSectionView({
    required this.section,
    required this.sources,
    required this.onOpenPage,
    this.showRoadmap = false,
    this.headerTrailing,
    this.remainingWorkSummary,
    this.progress,
    this.quote,
    super.key,
  });

  /// Rubrique affichée.
  final SpecForgeNavSection section;

  /// Sections du menu historique fournissant les cartes à jour.
  final List<DesignLinkSection> sources;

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
              highlightSubtitle: card?.highlightSubtitle ?? false,
              tooltip: card?.tooltip ?? page.description,
              cornerAction: card?.cornerAction,
              isDisabled: card?.isDisabled ?? false,
            ),
          );
    }
    return <DesignLinkSection>[
      for (final entry in groups.entries)
        DesignLinkSection(
          id: '${section.name}-${entry.key ?? 'pages'}',
          title: entry.key ?? 'Pages',
          domainSelector: entry.key == 'Backend' ? selector : null,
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

/// Élément du fil d'Ariane ; [onTap] est `null` pour la page courante.
typedef SpecForgeCrumb = ({String label, VoidCallback? onTap});

/// Fil d'Ariane cliquable de la barre d'application.
class SpecForgeBreadcrumb extends StatelessWidget {
  /// Crée le fil d'Ariane depuis [crumbs].
  const SpecForgeBreadcrumb({required this.crumbs, super.key});

  /// Éléments, du plus général au plus précis.
  final List<SpecForgeCrumb> crumbs;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.titleSmall;
    return Align(
      alignment: Alignment.centerLeft,
      child: SingleChildScrollView(
        key: const ValueKey('spec-forge-breadcrumb'),
        scrollDirection: Axis.horizontal,
        // Garde la page courante visible lorsque le fil dépasse la largeur.
        reverse: true,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (index, crumb) in crumbs.indexed) ...[
              if (index > 0) const Icon(Icons.chevron_right_rounded, size: 16),
              InkWell(
                key: ValueKey('nav-crumb-$index'),
                borderRadius: BorderRadius.circular(6),
                onTap: crumb.onTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 6,
                  ),
                  child: Text(
                    crumb.label,
                    style: style?.copyWith(
                      fontWeight: index == crumbs.length - 1
                          ? FontWeight.w700
                          : FontWeight.w400,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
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
