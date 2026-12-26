/// Barre de fil d'Ariane réutilisable des pages Design, avec sélecteur du
/// domaine en cours ([DesignDomainBreadcrumbBar]).
library;

import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/domain_catalog.dart';
import '../../models/spec_initiative.dart';
import '../build/build_application_selector.dart'
    show iconForDomainSystemKind;

/// Construit le segment menu déroulant de sélection du service / applicatif
/// associé à un domaine dans un [DesignDomainBreadcrumbBar].
DesignBreadcrumbSegment buildDesignServiceBreadcrumbSegment({
  required List<Microservice> services,
  required Microservice? selectedService,
  required ValueChanged<String?> onServiceSelected,
  Key crumbKey = const ValueKey('design-service-crumb'),
  String optionKeyPrefix = 'design-service-option',
  String globalLabel = 'Domaine applicatif global',
  String globalTooltip = 'Cibler le domaine applicatif dans son ensemble',
  String tooltip = 'Choisir le service associé',
}) => DesignBreadcrumbSegment(
  key: crumbKey,
  icon: selectedService != null
      ? iconForDomainSystemKind(selectedService.kind)
      : Icons.domain_rounded,
  label: selectedService?.name ?? globalLabel,
  badge: selectedService?.kind.shortLabel,
  tooltip: tooltip,
  isAccent: selectedService != null,
  menuOptions: <DesignBreadcrumbMenuOption>[
    DesignBreadcrumbMenuOption(
      key: ValueKey('$optionKeyPrefix-domain'),
      icon: Icons.domain_rounded,
      label: globalLabel,
      tooltip: globalTooltip,
      selected: selectedService == null,
      onSelected: () => onServiceSelected(null),
    ),
    for (final service in services)
      DesignBreadcrumbMenuOption(
        key: ValueKey('$optionKeyPrefix-${service.id}'),
        icon: iconForDomainSystemKind(service.kind),
        label: '${service.name} (${service.kind.shortLabel})',
        tooltip:
            '${service.name} · ${service.serviceCode} · ${service.kind.label}',
        selected: selectedService?.id == service.id,
        onSelected: () => onServiceSelected(service.id),
      ),
  ],
);

/// Option sélectionnable dans un segment menu déroulant du fil d'Ariane.
@immutable
class DesignBreadcrumbMenuOption {
  /// Crée une option de menu du fil d'Ariane.
  const DesignBreadcrumbMenuOption({
    required this.label,
    required this.selected,
    required this.onSelected,
    this.key,
    this.icon,
    this.tooltip,
  });

  /// Clé optionnelle appliquée au widget de l'option.
  final Key? key;

  /// Libellé affiché dans le menu.
  final String label;

  /// Indique si cette option est actuellement active.
  final bool selected;

  /// Callback exécuté lors de la sélection de cette option.
  final VoidCallback onSelected;

  /// Icône optionnelle affichée dans le `ChoiceChip`.
  final IconData? icon;

  /// Infobulle optionnelle.
  final String? tooltip;
}

/// Segment cliquable, menu déroulant, actif ou secondaire du fil d'Ariane Design.
@immutable
class DesignBreadcrumbSegment {
  /// Crée un segment de fil d'Ariane.
  const DesignBreadcrumbSegment({
    required this.label,
    this.key,
    this.onTap,
    this.icon,
    this.badge,
    this.tooltip,
    this.menuOptions,
    this.isAccent = false,
    this.isParent = false,
    this.isSecondary = false,
    this.padding,
  });

  /// Clé optionnelle appliquée au widget du segment.
  final Key? key;

  /// Libellé affiché dans le chevron.
  final String label;

  /// Action exécutée au clic sur un segment parent, ou `null` si inactif.
  final VoidCallback? onTap;

  /// Icône optionnelle affichée à gauche du libellé.
  final IconData? icon;

  /// Badge compact optionnel affiché à droite du libellé (ex. `BFF`, `App Mobile`).
  final String? badge;

  /// Infobulle optionnelle affichée au survol du segment.
  final String? tooltip;

  /// Options de menu déroulant lorsque ce segment agit comme sélecteur interactif.
  final List<DesignBreadcrumbMenuOption>? menuOptions;

  /// Utilise une teinte d'accentuation (`tertiaryContainer`) pour distinguer le segment.
  final bool isAccent;

  /// Force le style de segment parent même sans [onTap].
  final bool isParent;

  /// Indique un segment secondaire non cliquable (ex. numéro de version).
  final bool isSecondary;

  /// Marges internes additionnelles autour du contenu dans la zone utile du chevron.
  final EdgeInsetsGeometry? padding;
}

/// Pilule déroulante réutilisable permettant d'afficher et de sélectionner le
/// domaine applicatif actif (même menu de `ChoiceChip` que [DesignDomainBreadcrumbBar]).
class DesignDomainSelectorPill extends StatelessWidget {
  /// Crée une pilule de sélection du domaine applicatif actif.
  const DesignDomainSelectorPill({
    required this.domains,
    required this.selectedDomain,
    this.onDomainSelected,
    this.triggerKey,
    this.optionKeyPrefix = 'design-domain-option',
    this.height = 30,
    super.key,
  });

  /// Domaines applicatifs disponibles dans le catalogue.
  final List<FunctionalDomain> domains;

  /// Domaine applicatif actuellement sélectionné, ou `null` si aucun.
  final FunctionalDomain? selectedDomain;

  /// Callback déclenché lorsqu'un autre domaine est choisi dans le menu.
  final ValueChanged<FunctionalDomain>? onDomainSelected;

  /// Clé optionnelle appliquée au déclencheur cliquable.
  final Key? triggerKey;

  /// Préfixe de clé appliqué aux `ChoiceChip` du menu déroulant.
  final String optionKeyPrefix;

  /// Hauteur de la pilule.
  final double height;

  @override
  Widget build(BuildContext context) => _HeaderChipSelectorPill<FunctionalDomain>(
    items: domains,
    selectedItem: selectedDomain,
    onItemSelected: onDomainSelected,
    icon: Icons.domain_rounded,
    emptyLabel: 'Aucun domaine applicatif',
    tooltip: 'Choisir un domaine applicatif',
    itemId: (domain) => domain.id,
    itemLabel: (domain) => domain.name,
    itemTooltip: (domain) => '${domain.name} · ${domain.domainCode}',
    triggerKey: triggerKey,
    optionKeyPrefix: optionKeyPrefix,
    height: height,
    maxLabelWidth: 220,
  );
}

/// Pilule déroulante réutilisable permettant d'afficher et de sélectionner la
/// feature (`FEAT`) active d'un projet avec le même style que
/// [DesignDomainSelectorPill].
class SpecFeatureSelectorPill extends StatelessWidget {
  /// Crée une pilule de sélection de la feature active.
  const SpecFeatureSelectorPill({
    required this.features,
    required this.selectedFeature,
    this.onFeatureSelected,
    this.triggerKey,
    this.optionKeyPrefix = 'spec-feature-option',
    this.height = 30,
    super.key,
  });

  /// Features disponibles dans le projet actif.
  final List<SpecFeatureSpec> features;

  /// Feature actuellement active, ou `null` si aucune.
  final SpecFeatureSpec? selectedFeature;

  /// Callback déclenché lorsqu'une autre feature est choisie dans le menu.
  final ValueChanged<SpecFeatureSpec>? onFeatureSelected;

  /// Clé optionnelle appliquée au déclencheur cliquable.
  final Key? triggerKey;

  /// Préfixe de clé appliqué aux `ChoiceChip` du menu déroulant.
  final String optionKeyPrefix;

  /// Hauteur de la pilule.
  final double height;

  @override
  Widget build(BuildContext context) => _HeaderChipSelectorPill<SpecFeatureSpec>(
    items: features,
    selectedItem: selectedFeature,
    onItemSelected: onFeatureSelected,
    icon: Icons.account_tree_rounded,
    emptyLabel: 'Aucune FEAT',
    tooltip: 'Choisir la FEAT active',
    itemId: (feature) => feature.id,
    itemLabel: (feature) => feature.displayLabel,
    itemTooltip: (feature) => feature.description.trim().isNotEmpty
        ? '${feature.displayLabel} · ${feature.description.trim()}'
        : feature.displayLabel,
    triggerKey: triggerKey,
    optionKeyPrefix: optionKeyPrefix,
    height: height,
    maxLabelWidth: 260,
  );
}

class _HeaderChipSelectorPill<T> extends StatefulWidget {
  const _HeaderChipSelectorPill({
    required this.items,
    required this.selectedItem,
    required this.onItemSelected,
    required this.icon,
    required this.emptyLabel,
    required this.tooltip,
    required this.itemId,
    required this.itemLabel,
    required this.itemTooltip,
    required this.optionKeyPrefix,
    required this.height,
    required this.maxLabelWidth,
    this.triggerKey,
  });

  final List<T> items;
  final T? selectedItem;
  final ValueChanged<T>? onItemSelected;
  final IconData icon;
  final String emptyLabel;
  final String tooltip;
  final String Function(T item) itemId;
  final String Function(T item) itemLabel;
  final String Function(T item) itemTooltip;
  final Key? triggerKey;
  final String optionKeyPrefix;
  final double height;
  final double maxLabelWidth;

  @override
  State<_HeaderChipSelectorPill<T>> createState() =>
      _HeaderChipSelectorPillState<T>();
}

class _HeaderChipSelectorPillState<T>
    extends State<_HeaderChipSelectorPill<T>> {
  final MenuController _menu = MenuController();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final selected = widget.selectedItem;
    final items = widget.items;
    final canOpen =
        selected != null &&
        items.isNotEmpty &&
        widget.onItemSelected != null;

    final pillBg = selected == null
        ? colors.surfaceContainerHighest
        : colors.primary;
    final pillFg = selected == null
        ? colors.onSurfaceVariant
        : colors.onPrimary;

    final maxMenuWidth = _breadcrumbMenuMaxWidth(context);
    final maxMenuHeight = _breadcrumbMenuMaxHeight(context);

    Widget buildPill(VoidCallback? onTap) => Material(
      color: pillBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(6),
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: 0.65)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: widget.triggerKey,
        mouseCursor: onTap == null
            ? SystemMouseCursors.basic
            : SystemMouseCursors.click,
        hoverColor: pillFg.withValues(alpha: 0.10),
        splashColor: pillFg.withValues(alpha: 0.16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: SizedBox(
            height: widget.height,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 6,
              children: [
                Icon(widget.icon, size: 16, color: pillFg),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: widget.maxLabelWidth),
                  child: Text(
                    selected != null
                        ? widget.itemLabel(selected)
                        : widget.emptyLabel,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: pillFg,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (canOpen)
                  Icon(
                    Icons.arrow_drop_down_rounded,
                    size: 18,
                    color: pillFg,
                  ),
              ],
            ),
          ),
        ),
      ),
    );

    if (!canOpen) {
      return buildPill(null);
    }

    final selectedId = widget.itemId(selected);

    return MenuAnchor(
      controller: _menu,
      style: _breadcrumbChipMenuStyle(maxMenuWidth, maxMenuHeight),
      menuChildren: [
        _BreadcrumbChipMenuPanel(
          maxWidth: maxMenuWidth,
          children: [
            for (final item in items)
              ChoiceChip(
                key: ValueKey('${widget.optionKeyPrefix}-${widget.itemId(item)}'),
                label: Text(
                  widget.itemLabel(item),
                  overflow: TextOverflow.ellipsis,
                ),
                tooltip: widget.itemTooltip(item),
                selected: widget.itemId(item) == selectedId,
                onSelected: (_) {
                  widget.onItemSelected!(item);
                  _menu.close();
                },
              ),
          ],
        ),
      ],
      builder: (context, menu, _) => Tooltip(
        message: widget.tooltip,
        child: buildPill(() => menu.isOpen ? menu.close() : menu.open()),
      ),
    );
  }
}

/// Fil d'Ariane horizontal des vues Design permettant de changer de domaine en
/// cours via un menu déroulant et de naviguer entre les niveaux de la page.
class DesignDomainBreadcrumbBar extends StatefulWidget {
  /// Crée une barre de fil d'Ariane contextualisée par [selectedDomain].
  const DesignDomainBreadcrumbBar({
    required this.domains,
    required this.selectedDomain,
    required this.onDomainSelected,
    required this.segments,
    this.domainCrumbKey = const ValueKey('design-domain-crumb'),
    this.allDomainsSelected = false,
    this.onAllDomainsSelected,
    this.allDomainsLabel = 'Tous les domaines',
    this.trailing,
    super.key,
  });

  /// Domaines disponibles dans le catalogue du workspace.
  final List<FunctionalDomain> domains;

  /// Domaine actuellement sélectionné (domaine en cours), ou `null` si vide.
  final FunctionalDomain? selectedDomain;

  /// Callback déclenché lorsqu'un autre domaine est choisi dans le menu.
  final ValueChanged<FunctionalDomain> onDomainSelected;

  /// Segments affichés après le domaine en cours.
  final List<DesignBreadcrumbSegment> segments;

  /// Clé de test du bouton de sélection du domaine.
  final Key? domainCrumbKey;

  /// Indique que la vue affiche tous les domaines sans contrainte.
  final bool allDomainsSelected;

  /// Callback optionnelle activant l'option « Tous les domaines » dans le menu.
  final VoidCallback? onAllDomainsSelected;

  /// Libellé affiché lorsque [allDomainsSelected] est vrai.
  final String allDomainsLabel;

  /// Action optionnelle affichée à droite de la barre.
  final Widget? trailing;

  @override
  State<DesignDomainBreadcrumbBar> createState() =>
      _DesignDomainBreadcrumbBarState();
}

class _DesignDomainBreadcrumbBarState extends State<DesignDomainBreadcrumbBar> {
  static const double _barHeight = 40;
  static const double _ribbonHeight = 32;
  static const double _chevronDepth = 11;
  static const double _outerRadius = 6;

  final MenuController _menu = MenuController();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final selected = widget.selectedDomain;
    final allSelected = widget.allDomainsSelected;
    final domains = widget.domains;
    final segments = widget.segments;
    final hasSegments = segments.isNotEmpty;
    final canOpenMenu = domains.isNotEmpty && (selected != null || allSelected);

    final domainBg = !canOpenMenu
        ? colors.surfaceContainerHighest
        : colors.primary;
    final domainFg = !canOpenMenu
        ? colors.onSurfaceVariant
        : colors.onPrimary;

    final maxMenuWidth = _breadcrumbMenuMaxWidth(context);
    final maxMenuHeight = _breadcrumbMenuMaxHeight(context);

    final ribbon = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: _ChevronRibbonRow(
          overlap: _chevronDepth,
          children: [
            _buildChevronShell(
              notchLeft: false,
              tipRight: hasSegments,
              backgroundColor: domainBg,
              borderColor: colors.outlineVariant.withValues(alpha: 0.65),
              separatorColor: colors.surfaceContainerLow,
              child: MenuAnchor(
                controller: _menu,
                style: _breadcrumbChipMenuStyle(maxMenuWidth, maxMenuHeight),
                menuChildren: [
                  _BreadcrumbChipMenuPanel(
                    maxWidth: maxMenuWidth,
                    children: [
                      if (widget.onAllDomainsSelected != null &&
                          domains.isNotEmpty)
                        ChoiceChip(
                          key: const ValueKey('design-domain-option-all'),
                          avatar: const Icon(Icons.public_rounded, size: 15),
                          label: Text(widget.allDomainsLabel),
                          tooltip:
                              'Afficher tous les éléments sans contrainte de domaine',
                          selected: allSelected,
                          onSelected: (_) {
                            widget.onAllDomainsSelected!();
                            _menu.close();
                          },
                        ),
                      for (final domain in domains)
                        ChoiceChip(
                          key: ValueKey('design-domain-option-${domain.id}'),
                          label: Text(
                            domain.name,
                            overflow: TextOverflow.ellipsis,
                          ),
                          tooltip: '${domain.name} · ${domain.domainCode}',
                          selected: !allSelected && domain.id == selected?.id,
                          onSelected: (_) {
                            widget.onDomainSelected(domain);
                            _menu.close();
                          },
                        ),
                    ],
                  ),
                ],
                builder: (context, menu, _) => Tooltip(
                  message: 'Choisir un domaine applicatif',
                  child: InkWell(
                    key: widget.domainCrumbKey,
                    mouseCursor: !canOpenMenu
                        ? SystemMouseCursors.basic
                        : SystemMouseCursors.click,
                    hoverColor: domainFg.withValues(alpha: 0.10),
                    splashColor: domainFg.withValues(alpha: 0.16),
                    onTap: !canOpenMenu
                        ? null
                        : () => menu.isOpen ? menu.close() : menu.open(),
                    child: Padding(
                      padding: EdgeInsets.only(
                        left: 10,
                        right: hasSegments ? _chevronDepth + 8 : 10,
                      ),
                      child: SizedBox(
                        height: _ribbonHeight,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          spacing: 6,
                          children: [
                            Icon(
                              allSelected
                                  ? Icons.public_rounded
                                  : Icons.domain_rounded,
                              size: 16,
                              color: domainFg,
                            ),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 220),
                              child: Text(
                                allSelected
                                    ? widget.allDomainsLabel
                                    : (selected?.name ??
                                          'Aucun domaine applicatif'),
                                style: theme.textTheme.labelLarge?.copyWith(
                                  color: domainFg,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (canOpenMenu)
                              Icon(
                                Icons.arrow_drop_down_rounded,
                                size: 18,
                                color: domainFg,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            for (var i = 0; i < segments.length; i++)
              _buildSegment(
                context,
                segment: segments[i],
                isLast: i == segments.length - 1,
              ),
          ],
        ),
      );

    return Container(
      height: _barHeight,
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      alignment: Alignment.centerLeft,
      child: widget.trailing == null
          ? ribbon
          : Row(
              children: [
                Expanded(child: ribbon),
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: widget.trailing!,
                ),
              ],
            ),
    );
  }

  Widget _buildSegment(
    BuildContext context, {
    required DesignBreadcrumbSegment segment,
    required bool isLast,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final tipRight = !isLast;
    final menuOptions = segment.menuOptions;
    final hasMenu = menuOptions != null && menuOptions.isNotEmpty;
    final isClickable = segment.onTap != null;

    final Color bg;
    final Color fg;
    final TextStyle? textStyle;

    if (segment.isSecondary) {
      bg = colors.surfaceContainer;
      fg = colors.onSurfaceVariant;
      textStyle = theme.textTheme.labelMedium?.copyWith(
        color: fg,
        fontWeight: FontWeight.w500,
        fontSize: 12,
        fontFeatures: const [FontFeature.tabularFigures()],
      );
    } else if (segment.isAccent) {
      bg = colors.tertiaryContainer;
      fg = colors.onTertiaryContainer;
      textStyle = theme.textTheme.labelLarge?.copyWith(
        color: fg,
        fontWeight: FontWeight.w600,
        fontSize: 13,
      );
    } else if (hasMenu || isClickable || segment.isParent) {
      bg = colors.secondaryContainer;
      fg = colors.onSecondaryContainer;
      textStyle = theme.textTheme.labelLarge?.copyWith(
        color: fg,
        fontWeight: FontWeight.w600,
        fontSize: 13,
      );
    } else {
      bg = colors.surfaceContainerHighest;
      fg = colors.onSurface;
      textStyle = theme.textTheme.labelLarge?.copyWith(
        color: fg,
        fontWeight: FontWeight.w600,
        fontSize: 13,
      );
    }

    final innerPadding =
        segment.padding ?? const EdgeInsets.symmetric(horizontal: 10);
    final content = Padding(
      padding: EdgeInsets.only(
        left: _chevronDepth,
        right: tipRight ? _chevronDepth : 0,
      ),
      child: Container(
        height: _ribbonHeight,
        alignment: Alignment.center,
        padding: innerPadding,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: [
            if (segment.icon != null) Icon(segment.icon, size: 15, color: fg),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 220),
              child: Text(
                segment.label,
                style: textStyle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (segment.badge != null && segment.badge!.isNotEmpty)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: fg.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  segment.badge!,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: fg,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            if (hasMenu)
              Icon(Icons.arrow_drop_down_rounded, size: 18, color: fg),
          ],
        ),
      ),
    );

    if (hasMenu) {
      return _buildChevronShell(
        notchLeft: true,
        tipRight: tipRight,
        backgroundColor: bg,
        borderColor: colors.outlineVariant.withValues(alpha: 0.65),
        separatorColor: colors.surfaceContainerLow,
        child: _BreadcrumbMenuSegment(
          triggerKey: segment.key,
          tooltip: segment.tooltip,
          foregroundColor: fg,
          options: menuOptions,
          child: content,
        ),
      );
    }

    return _buildChevronShell(
      notchLeft: true,
      tipRight: tipRight,
      backgroundColor: bg,
      borderColor: colors.outlineVariant.withValues(alpha: 0.65),
      separatorColor: colors.surfaceContainerLow,
      child: isClickable
          ? InkWell(
              key: segment.key,
              mouseCursor: SystemMouseCursors.click,
              hoverColor: fg.withValues(alpha: 0.08),
              splashColor: fg.withValues(alpha: 0.14),
              onTap: segment.onTap,
              child: content,
            )
          : KeyedSubtree(key: segment.key, child: content),
    );
  }

  Widget _buildChevronShell({
    required bool notchLeft,
    required bool tipRight,
    required Color backgroundColor,
    required Color borderColor,
    required Color separatorColor,
    required Widget child,
  }) {
    final clipper = _ChevronClipper(
      notchLeft: notchLeft,
      tipRight: tipRight,
      depth: _chevronDepth,
      radius: _outerRadius,
    );

    return ClipPath(
      clipper: clipper,
      child: CustomPaint(
        foregroundPainter: _ChevronBorderPainter(
          notchLeft: notchLeft,
          tipRight: tipRight,
          depth: _chevronDepth,
          radius: _outerRadius,
          borderColor: borderColor,
          separatorColor: separatorColor,
        ),
        child: Material(color: backgroundColor, child: child),
      ),
    );
  }
}

Path _buildChevronPath(
  Size size, {
  required bool notchLeft,
  required bool tipRight,
  required double depth,
  required double radius,
}) {
  final w = size.width;
  final h = size.height;
  final midY = h / 2;
  final r = math.min(radius, math.min(w, h) / 2);
  final d = math.min(depth, w / 2);

  final path = Path();
  if (notchLeft) {
    path.moveTo(0, 0);
  } else {
    path.moveTo(0, r);
    path.quadraticBezierTo(0, 0, r, 0);
  }

  if (tipRight) {
    path
      ..lineTo(w - d, 0)
      ..lineTo(w, midY)
      ..lineTo(w - d, h);
  } else {
    path
      ..lineTo(w - r, 0)
      ..quadraticBezierTo(w, 0, w, r)
      ..lineTo(w, h - r)
      ..quadraticBezierTo(w, h, w - r, h);
  }

  if (notchLeft) {
    path
      ..lineTo(0, h)
      ..lineTo(d, midY)
      ..close();
  } else {
    path
      ..lineTo(r, h)
      ..quadraticBezierTo(0, h, 0, h - r)
      ..close();
  }
  return path;
}

double _breadcrumbMenuMaxWidth(BuildContext context) {
  final viewportWidth = MediaQuery.sizeOf(context).width;
  return math.min(960.0, math.max(280.0, viewportWidth - 32.0));
}

double _breadcrumbMenuMaxHeight(BuildContext context) {
  final viewportHeight = MediaQuery.sizeOf(context).height;
  return math.min(440.0, math.max(200.0, viewportHeight - 120.0));
}

MenuStyle _breadcrumbChipMenuStyle(double maxWidth, double maxHeight) =>
    MenuStyle(
      maximumSize: WidgetStatePropertyAll<Size>(Size(maxWidth + 24, maxHeight)),
      padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
        EdgeInsets.all(10),
      ),
    );

class _BreadcrumbChipMenuPanel extends StatelessWidget {
  const _BreadcrumbChipMenuPanel({
    required this.maxWidth,
    required this.children,
  });

  final double maxWidth;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(maxWidth: maxWidth),
    child: Wrap(spacing: 8, runSpacing: 8, children: children),
  );
}

class _BreadcrumbMenuSegment extends StatefulWidget {
  const _BreadcrumbMenuSegment({
    required this.foregroundColor,
    required this.options,
    required this.child,
    this.triggerKey,
    this.tooltip,
  });

  final Key? triggerKey;
  final String? tooltip;
  final Color foregroundColor;
  final List<DesignBreadcrumbMenuOption> options;
  final Widget child;

  @override
  State<_BreadcrumbMenuSegment> createState() => _BreadcrumbMenuSegmentState();
}

class _BreadcrumbMenuSegmentState extends State<_BreadcrumbMenuSegment> {
  final MenuController _menu = MenuController();

  @override
  Widget build(BuildContext context) {
    final maxMenuWidth = _breadcrumbMenuMaxWidth(context);
    final maxMenuHeight = _breadcrumbMenuMaxHeight(context);

    return MenuAnchor(
      controller: _menu,
      style: _breadcrumbChipMenuStyle(maxMenuWidth, maxMenuHeight),
      menuChildren: [
        _BreadcrumbChipMenuPanel(
          maxWidth: maxMenuWidth,
          children: [
            for (final option in widget.options)
              ChoiceChip(
                key: option.key,
                avatar: option.icon != null
                    ? Icon(option.icon, size: 15)
                    : null,
                label: Text(option.label, overflow: TextOverflow.ellipsis),
                tooltip: option.tooltip,
                selected: option.selected,
                onSelected: (_) {
                  option.onSelected();
                  _menu.close();
                },
              ),
          ],
        ),
      ],
      builder: (context, menu, _) {
        final trigger = InkWell(
          key: widget.triggerKey,
          mouseCursor: SystemMouseCursors.click,
          hoverColor: widget.foregroundColor.withValues(alpha: 0.10),
          splashColor: widget.foregroundColor.withValues(alpha: 0.16),
          onTap: () => menu.isOpen ? menu.close() : menu.open(),
          child: widget.child,
        );
        if (widget.tooltip == null || widget.tooltip!.isEmpty) {
          return trigger;
        }
        return Tooltip(message: widget.tooltip!, child: trigger);
      },
    );
  }
}

class _ChevronClipper extends CustomClipper<Path> {
  const _ChevronClipper({
    required this.notchLeft,
    required this.tipRight,
    required this.depth,
    required this.radius,
  });

  final bool notchLeft;
  final bool tipRight;
  final double depth;
  final double radius;

  @override
  Path getClip(Size size) => _buildChevronPath(
    size,
    notchLeft: notchLeft,
    tipRight: tipRight,
    depth: depth,
    radius: radius,
  );

  @override
  bool shouldReclip(_ChevronClipper oldClipper) =>
      oldClipper.notchLeft != notchLeft ||
      oldClipper.tipRight != tipRight ||
      oldClipper.depth != depth ||
      oldClipper.radius != radius;
}

class _ChevronBorderPainter extends CustomPainter {
  const _ChevronBorderPainter({
    required this.notchLeft,
    required this.tipRight,
    required this.depth,
    required this.radius,
    required this.borderColor,
    required this.separatorColor,
  });

  final bool notchLeft;
  final bool tipRight;
  final double depth;
  final double radius;
  final Color borderColor;
  final Color separatorColor;

  @override
  void paint(Canvas canvas, Size size) {
    final outerPath = _buildChevronPath(
      size,
      notchLeft: notchLeft,
      tipRight: tipRight,
      depth: depth,
      radius: radius,
    );
    final outerPaint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..isAntiAlias = true;
    canvas.drawPath(outerPath, outerPaint);

    if (notchLeft) {
      final d = math.min(depth, size.width / 2);
      final seamPath = Path()
        ..moveTo(0, 0)
        ..lineTo(d, size.height / 2)
        ..lineTo(0, size.height);
      final seamPaint = Paint()
        ..color = separatorColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeJoin = StrokeJoin.miter
        ..isAntiAlias = true;
      canvas.drawPath(seamPath, seamPaint);
    }
  }

  @override
  bool shouldRepaint(_ChevronBorderPainter oldDelegate) =>
      oldDelegate.notchLeft != notchLeft ||
      oldDelegate.tipRight != tipRight ||
      oldDelegate.depth != depth ||
      oldDelegate.radius != radius ||
      oldDelegate.borderColor != borderColor ||
      oldDelegate.separatorColor != separatorColor;
}

/// Aligne horizontalement les chevrons avec un chevauchement négatif exact [overlap]
/// afin que chaque encoche épouse la pointe du segment précédent sans jour.
class _ChevronRibbonRow extends MultiChildRenderObjectWidget {
  const _ChevronRibbonRow({required this.overlap, required super.children});

  final double overlap;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderChevronRibbonRow(overlap);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderChevronRibbonRow renderObject,
  ) {
    renderObject.overlap = overlap;
  }
}

class _ChevronRibbonParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderChevronRibbonRow extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _ChevronRibbonParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _ChevronRibbonParentData> {
  _RenderChevronRibbonRow(this._overlap);

  double _overlap;
  double get overlap => _overlap;
  set overlap(double value) {
    if (_overlap == value) return;
    _overlap = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _ChevronRibbonParentData) {
      child.parentData = _ChevronRibbonParentData();
    }
  }

  @override
  double computeMinIntrinsicWidth(double height) {
    var total = 0.0;
    var index = 0;
    var child = firstChild;
    while (child != null) {
      final childWidth = child.getMinIntrinsicWidth(height);
      total += index == 0 ? childWidth : math.max(0.0, childWidth - _overlap);
      child = childAfter(child);
      index++;
    }
    return total;
  }

  @override
  double computeMaxIntrinsicWidth(double height) {
    var total = 0.0;
    var index = 0;
    var child = firstChild;
    while (child != null) {
      final childWidth = child.getMaxIntrinsicWidth(height);
      total += index == 0 ? childWidth : math.max(0.0, childWidth - _overlap);
      child = childAfter(child);
      index++;
    }
    return total;
  }

  @override
  double computeMinIntrinsicHeight(double width) {
    var maxHeight = 0.0;
    var child = firstChild;
    while (child != null) {
      maxHeight = math.max(maxHeight, child.getMinIntrinsicHeight(width));
      child = childAfter(child);
    }
    return maxHeight;
  }

  @override
  double computeMaxIntrinsicHeight(double width) {
    var maxHeight = 0.0;
    var child = firstChild;
    while (child != null) {
      maxHeight = math.max(maxHeight, child.getMaxIntrinsicHeight(width));
      child = childAfter(child);
    }
    return maxHeight;
  }

  @override
  void performLayout() {
    final childConstraints = BoxConstraints(
      minHeight: 0,
      maxHeight: constraints.maxHeight,
    );

    var cursorX = 0.0;
    var maxHeight = 0.0;
    var index = 0;
    var child = firstChild;

    while (child != null) {
      child.layout(childConstraints, parentUsesSize: true);
      final data = child.parentData! as _ChevronRibbonParentData;
      final x = index == 0 ? 0.0 : math.max(0.0, cursorX - _overlap);
      data.offset = Offset(x, 0);
      cursorX = x + child.size.width;
      maxHeight = math.max(maxHeight, child.size.height);
      child = data.nextSibling;
      index++;
    }

    size = constraints.constrain(Size(cursorX, maxHeight));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    defaultPaint(context, offset);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
