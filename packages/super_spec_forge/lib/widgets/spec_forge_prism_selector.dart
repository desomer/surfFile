/// Bouton-pilule d'`AppBar` et panneau popover rapide permettant de choisir
/// le prisme de visualisation/utilisation ([SpecForgeRole] × [SpecForgeInfoLevel])
/// dans `super_spec_forge` ([SpecForgePrismAppBarButton]).
library;

import 'package:material_ui/material_ui.dart';

import '../models/spec_forge_prism.dart';
import '../services/spec_forge_prism_controller.dart';

/// Bouton compact intégré à l'`AppBar` affichant le prisme actif
/// (icône + `Rôle · Niveau`) et ouvrant un popover de sélection rapide.
class SpecForgePrismAppBarButton extends StatefulWidget {
  /// Crée le sélecteur d'`AppBar` piloté par [controller].
  const SpecForgePrismAppBarButton({required this.controller, super.key});

  /// Contrôleur réactif du prisme actif.
  final SpecForgePrismController controller;

  @override
  State<SpecForgePrismAppBarButton> createState() =>
      _SpecForgePrismAppBarButtonState();
}

class _SpecForgePrismAppBarButtonState
    extends State<SpecForgePrismAppBarButton> {
  final MenuController _menuController = MenuController();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<SpecForgePrism>(
      valueListenable: widget.controller,
      builder: (context, prism, _) {
        final theme = Theme.of(context);
        final colors = theme.colorScheme;
        final isCustomized = !prism.isDefault;
        final backgroundColor = isCustomized
            ? colors.primaryContainer.withValues(alpha: 0.85)
            : colors.surfaceContainerHighest.withValues(alpha: 0.85);
        final foregroundColor = isCustomized
            ? colors.onPrimaryContainer
            : colors.onSurface;
        final borderColor = isCustomized
            ? colors.primary.withValues(alpha: 0.45)
            : colors.outlineVariant;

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
            _PrismPopoverPanel(
              controller: widget.controller,
              onClose: _menuController.close,
            ),
          ],
          builder: (context, menuController, _) {
            return Tooltip(
              message: prism.tooltip,
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  key: const ValueKey('spec-forge-prism-btn'),
                  borderRadius: BorderRadius.circular(10),
                  onTap: () {
                    if (menuController.isOpen) {
                      menuController.close();
                    } else {
                      menuController.open();
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: backgroundColor,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: borderColor),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          prism.isReadOnly
                              ? Icons.visibility_outlined
                              : Icons.filter_tilt_shift_rounded,
                          key: prism.isReadOnly
                              ? const ValueKey('spec-forge-prism-reader-icon')
                              : null,
                          size: 14,
                          color: foregroundColor,
                        ),
                        const SizedBox(width: 4),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 168),
                          child: Text(
                            prism.compactLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: foregroundColor,
                            ),
                          ),
                        ),
                        Icon(
                          menuController.isOpen
                              ? Icons.arrow_drop_up_rounded
                              : Icons.arrow_drop_down_rounded,
                          size: 16,
                          color: foregroundColor,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _PrismPopoverPanel extends StatelessWidget {
  const _PrismPopoverPanel({
    required this.controller,
    required this.onClose,
  });

  final SpecForgePrismController controller;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return ValueListenableBuilder<SpecForgePrism>(
      valueListenable: controller,
      builder: (context, prism, _) {
        return SizedBox(
          key: const ValueKey('spec-forge-prism-popover'),
          width: 344,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.filter_tilt_shift_rounded,
                      size: 18,
                      color: colors.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Prisme d’affichage',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (!prism.isDefault)
                      TextButton(
                        key: const ValueKey('spec-forge-prism-reset-btn'),
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: controller.reset,
                        child: const Text('Réinitialiser'),
                      ),
                    IconButton(
                      key: const ValueKey('spec-forge-prism-close-btn'),
                      tooltip: 'Fermer',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints.tightFor(
                        width: 24,
                        height: 24,
                      ),
                      iconSize: 16,
                      onPressed: onClose,
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'Mon rôle',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    for (var i = 0; i < SpecForgeRole.values.length; i++) ...[
                      if (i > 0) const SizedBox(width: 6),
                      Expanded(
                        child: _PrismChoiceTile(
                          buttonKey: ValueKey(
                            'spec-forge-prism-role-${SpecForgeRole.values[i].id}',
                          ),
                          icon: SpecForgeRole.values[i].icon,
                          label: SpecForgeRole.values[i].label,
                          selected: prism.role == SpecForgeRole.values[i],
                          onTap: () =>
                              controller.setRole(SpecForgeRole.values[i]),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  prism.role.description,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Niveau métier (${prism.role.label})',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    for (
                      var i = 0;
                      i < SpecForgeRoleLevel.values.length;
                      i++
                    ) ...[
                      if (i > 0) const SizedBox(width: 6),
                      Expanded(
                        child: _PrismChoiceTile(
                          buttonKey: ValueKey(
                            'spec-forge-prism-role-level-${SpecForgeRoleLevel.values[i].id}',
                          ),
                          icon: SpecForgeRoleLevel.values[i].icon,
                          label: SpecForgeRoleLevel.values[i].label,
                          selected:
                              prism.roleLevel == SpecForgeRoleLevel.values[i],
                          onTap: () => controller.setRoleLevel(
                            SpecForgeRoleLevel.values[i],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  prism.roleLevel.description,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Divider(height: 1),
                ),
                Text(
                  'Niveau d’information IHM',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    for (
                      var i = 0;
                      i < SpecForgeInfoLevel.values.length;
                      i++
                    ) ...[
                      if (i > 0) const SizedBox(width: 6),
                      Expanded(
                        child: _PrismChoiceTile(
                          buttonKey: ValueKey(
                            'spec-forge-prism-level-${SpecForgeInfoLevel.values[i].id}',
                          ),
                          icon: SpecForgeInfoLevel.values[i].icon,
                          label: SpecForgeInfoLevel.values[i].label,
                          selected:
                              prism.infoLevel == SpecForgeInfoLevel.values[i],
                          onTap: () => controller.setInfoLevel(
                            SpecForgeInfoLevel.values[i],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  prism.infoLevel.description,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Divider(height: 1),
                ),
                Text(
                  'Mode d’utilisation',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    for (
                      var i = 0;
                      i < SpecForgeInteractionMode.values.length;
                      i++
                    ) ...[
                      if (i > 0) const SizedBox(width: 6),
                      Expanded(
                        child: _PrismChoiceTile(
                          buttonKey: ValueKey(
                            'spec-forge-prism-mode-${SpecForgeInteractionMode.values[i].id}',
                          ),
                          icon: SpecForgeInteractionMode.values[i].icon,
                          label: SpecForgeInteractionMode.values[i].label,
                          selected:
                              prism.interactionMode ==
                              SpecForgeInteractionMode.values[i],
                          onTap: () => controller.setInteractionMode(
                            SpecForgeInteractionMode.values[i],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  prism.interactionMode.description,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                SwitchListTile(
                  key: const ValueKey('spec-forge-prism-chat-ai-toggle'),
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text('Chat AI'),
                  value: prism.showAiChat,
                  onChanged: controller.setShowAiChat,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _PrismChoiceTile extends StatelessWidget {
  const _PrismChoiceTile({
    required this.buttonKey,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final Key buttonKey;
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        key: buttonKey,
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          decoration: BoxDecoration(
            color: selected
                ? colors.primaryContainer
                : colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? colors.primary : colors.outlineVariant,
              width: selected ? 1.4 : 1.0,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 18,
                color: selected
                    ? colors.onPrimaryContainer
                    : colors.onSurfaceVariant,
              ),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected
                      ? colors.onPrimaryContainer
                      : colors.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
