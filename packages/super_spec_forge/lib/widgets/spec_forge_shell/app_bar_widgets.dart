part of '../spec_forge_shell.dart';

class _AiSettingsAppBarButton extends StatefulWidget {
  const _AiSettingsAppBarButton({required this.controller});

  final SpecForgeController controller;

  @override
  State<_AiSettingsAppBarButton> createState() =>
      _AiSettingsAppBarButtonState();
}

class _AiSettingsAppBarButtonState extends State<_AiSettingsAppBarButton> {
  final MenuController _menuController = MenuController();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final provider = widget.controller.aiProvider;
    final mode = widget.controller.speedMode;
    final level = widget.controller.questioningLevel;

    return MenuAnchor(
      controller: _menuController,
      alignmentOffset: const Offset(0, 6),
      style: MenuStyle(
        padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
          EdgeInsets.zero,
        ),
        shape: WidgetStatePropertyAll<OutlinedBorder>(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: colors.outlineVariant),
          ),
        ),
      ),
      menuChildren: <Widget>[
        _AiSettingsPopoverPanel(controller: widget.controller),
      ],
      builder: (context, menuController, _) {
        return IconButton(
          key: const ValueKey('spec-appbar-ai-settings-btn'),
          tooltip:
              'Réglages IA — ${provider.shortLabel} : ${mode.label} · Questionnement : ${level.label}',
          visualDensity: VisualDensity.compact,
          iconSize: 20,
          icon: const Icon(Icons.auto_awesome_rounded),
          onPressed: () {
            if (menuController.isOpen) {
              menuController.close();
            } else {
              menuController.open();
            }
          },
        );
      },
    );
  }
}

class _AiSettingsPopoverPanel extends StatelessWidget {
  const _AiSettingsPopoverPanel({required this.controller});

  final SpecForgeController controller;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final theme = Theme.of(context);
        final colors = theme.colorScheme;
        final provider = controller.aiProvider;
        final mode = controller.speedMode;
        final level = controller.questioningLevel;

        return SizedBox(
          width: 320,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.auto_awesome_rounded,
                      size: 16,
                      color: colors.primary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Réglages IA',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      provider.shortLabel,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  'Niveau IA',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final m in VibeAiSpeedMode.values)
                      Tooltip(
                        message: m.tooltip,
                        child: ChoiceChip(
                          key: ValueKey('spec-ai-speed-mode-${m.name}'),
                          label: Text(m.label),
                          selected: m == mode,
                          visualDensity: VisualDensity.compact,
                          onSelected: (_) => controller.setSpeedMode(m),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  mode.tooltip,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const Divider(height: 20),
                Row(
                  children: [
                    const Icon(Icons.help_outline_rounded, size: 15),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Niveau de questionnement',
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      level.label,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                Slider(
                  key: const ValueKey('spec-ai-questioning-slider'),
                  value: level.index.toDouble(),
                  min: 0,
                  max: (VibeQuestioningLevel.values.length - 1).toDouble(),
                  divisions: VibeQuestioningLevel.values.length - 1,
                  label: level.label,
                  onChanged: (v) => controller.setQuestioningLevel(
                    VibeQuestioningLevel.fromSliderValue(v),
                  ),
                ),
                Text(
                  level.tooltip,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SpecBackNavigationEntry {
  const _SpecBackNavigationEntry({
    required this.specLinkId,
    required this.tooltip,
    this.uxStage,
    this.qaStage,
    this.focusedJourneyId,
    this.focusedRouteId,
    this.focusedScreenId,
    this.focusedDocumentId,
    this.focusedScreenZone,
    this.focusedScreenTabIndex,
    this.designDomainId,
  });

  final String specLinkId;

  /// Domaine d'où la page a été ouverte : le retour y ramène.
  final String? designDomainId;
  final String tooltip;
  final UxForgeStage? uxStage;
  final QaForgeStage? qaStage;
  final String? focusedJourneyId;
  final String? focusedRouteId;
  final String? focusedScreenId;
  final String? focusedDocumentId;
  final UxLayoutZoneName? focusedScreenZone;
  final int? focusedScreenTabIndex;
}

class _DesignBackNavigationEntry {
  const _DesignBackNavigationEntry({
    required this.designLinkId,
    required this.tooltip,
    this.domainId,
    this.adrId,
    this.serviceId,
    this.contextMapStage,
    this.entryId,
    this.showEntryUsages = false,
  });

  final String designLinkId;
  final String tooltip;
  final String? domainId;
  final String? adrId;
  final String? serviceId;
  final ContextMapWizardStage? contextMapStage;
  final String? entryId;
  final bool showEntryUsages;
}

class _ActiveFeatureAppBarMenu extends StatelessWidget {
  const _ActiveFeatureAppBarMenu({
    required this.project,
    required this.disabled,
    required this.onManagePortfolio,
    required this.onSelectFeature,
    this.isWholeProjectSelected = false,
    this.wholeProjectOptionLabel,
    this.wholeProjectPillLabel,
    this.wholeProjectTooltipLabel,
    this.onSelectWholeProject,
    this.maxLabelWidth,
  });

  final SpecForgeProject project;
  final bool disabled;
  final VoidCallback onManagePortfolio;
  final ValueChanged<String> onSelectFeature;
  final bool isWholeProjectSelected;
  final String? wholeProjectOptionLabel;
  final String? wholeProjectPillLabel;
  final String? wholeProjectTooltipLabel;
  final VoidCallback? onSelectWholeProject;

  /// Largeur disponible pour le libellé complet de la feature ; `null` garde
  /// le code seul.
  final double? maxLabelWidth;

  static const String _manageActionValue = '__manage_portfolio__';
  static const String _wholeProjectActionValue = '__whole_project_scope__';

  /// Largeur en deçà de laquelle un libellé complet tronqué cède la place au code.
  static const double _minFullLabelWidth = 180;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final activeFeat = project.activeFeature;
    final labelStyle = theme.textTheme.labelMedium?.copyWith(
      fontWeight: FontWeight.w700,
      color: isWholeProjectSelected
          ? colors.onPrimaryContainer
          : colors.onSecondaryContainer,
    );
    final compactLabel = isWholeProjectSelected
        ? (wholeProjectPillLabel ?? 'Tout le projet')
        : (activeFeat.code.trim().isNotEmpty
              ? activeFeat.code.trim()
              : activeFeat.name);
    final available = maxLabelWidth;
    final showFullLabel =
        available != null &&
        !isWholeProjectSelected &&
        activeFeat.displayLabel != compactLabel &&
        (available >= _minFullLabelWidth ||
            SpecForgeBreadcrumb.textWidth(
                  context,
                  activeFeat.displayLabel,
                  labelStyle,
                ) <=
                available);
    final showWholeProject =
        wholeProjectOptionLabel != null && onSelectWholeProject != null;
    final maxMenuWidth = (MediaQuery.sizeOf(context).width - 32).clamp(
      280.0,
      640.0,
    );
    final minMenuWidth = maxMenuWidth < 420.0 ? maxMenuWidth : 420.0;

    return PopupMenuButton<String>(
      key: const ValueKey('spec-appbar-feature-switcher'),
      enabled: !disabled,
      constraints: BoxConstraints(
        minWidth: minMenuWidth,
        maxWidth: maxMenuWidth,
      ),
      tooltip: isWholeProjectSelected
          ? 'Portée active : ${wholeProjectTooltipLabel ?? 'Tout le projet (${project.name})'} — basculer vers une feature ou gérer les initiatives'
          : 'Feature active : ${activeFeat.displayLabel} — changer de feature ou gérer les initiatives',
      onSelected: (value) {
        if (value == _manageActionValue) {
          onManagePortfolio();
        } else if (value == _wholeProjectActionValue) {
          onSelectWholeProject?.call();
        } else {
          onSelectFeature(value);
        }
      },
      itemBuilder: (context) => <PopupMenuEntry<String>>[
        if (showWholeProject) ...[
          CheckedPopupMenuItem<String>(
            key: const ValueKey('spec-appbar-whole-project-scope-item'),
            value: _wholeProjectActionValue,
            checked: isWholeProjectSelected,
            child: Row(
              children: [
                Icon(Icons.layers_outlined, size: 17, color: colors.primary),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    wholeProjectOptionLabel!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: colors.primary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const PopupMenuDivider(),
        ],
        PopupMenuItem<String>(
          value: _manageActionValue,
          child: Row(
            children: [
              Icon(Icons.account_tree_rounded, size: 18, color: colors.primary),
              const SizedBox(width: 8),
              const Flexible(
                child: Text(
                  'Gérer les Initiatives & Features…',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        const PopupMenuDivider(),
        for (final init in project.initiatives) ...[
          PopupMenuItem<String>(
            enabled: false,
            height: 28,
            child: Text(
              init.displayLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: colors.primary,
              ),
            ),
          ),
          for (final feat in init.features)
            CheckedPopupMenuItem<String>(
              key: ValueKey('spec-appbar-feature-item-${feat.id}'),
              value: feat.id,
              checked:
                  !isWholeProjectSelected && feat.id == project.activeFeatureId,
              child: Text(
                feat.displayLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: isWholeProjectSelected
              ? colors.primaryContainer.withValues(alpha: 0.85)
              : colors.secondaryContainer.withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isWholeProjectSelected
                ? colors.primary.withValues(alpha: 0.55)
                : colors.secondary.withValues(alpha: 0.4),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isWholeProjectSelected
                  ? Icons.layers_outlined
                  : Icons.account_tree_rounded,
              size: 15,
              color: isWholeProjectSelected
                  ? colors.onPrimaryContainer
                  : colors.onSecondaryContainer,
            ),
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: showFullLabel ? available : 160,
              ),
              child: Text(
                showFullLabel ? activeFeat.displayLabel : compactLabel,
                key: const ValueKey('spec-appbar-feature-switcher-label'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: labelStyle,
              ),
            ),
            const SizedBox(width: 2),
            Icon(
              Icons.arrow_drop_down_rounded,
              size: 18,
              color: isWholeProjectSelected
                  ? colors.onPrimaryContainer
                  : colors.onSecondaryContainer,
            ),
          ],
        ),
      ),
    );
  }
}
