/// Onglet « Configuration Page en cours » de la boîte de dialogue Paramètres
/// permettant de paramétrer les notions visibles selon le profil métier
/// (`Product`, `Architect`, `Dev` × `Intermédiaire`, `Expert`)
/// ([SpecForgePageVisibilityTab]).
library;

import 'package:material_ui/material_ui.dart';

import '../models/spec_forge_page_visibility.dart';
import '../models/spec_forge_prism.dart';
import '../services/spec_forge_page_visibility_controller.dart';
import '../services/spec_forge_prism_controller.dart';

/// Contenu de l'onglet « Configuration Page en cours » dans [SpecForgeSettingsDialog].
class SpecForgePageVisibilityTab extends StatefulWidget {
  /// Crée le panneau de paramétrage de visibilité pour [descriptor].
  const SpecForgePageVisibilityTab({
    required this.descriptor,
    required this.visibilityController,
    this.prismController,
    super.key,
  });

  /// Descripteur de la page actuellement affichée.
  final SpecForgePageVisibilityDescriptor descriptor;

  /// Contrôleur réactif et persistant des surcharges de visibilité.
  final SpecForgePageVisibilityController visibilityController;

  /// Contrôleur du prisme actif (permet d'initialiser sur le profil actif et
  /// d'activer en un clic le profil en cours de configuration).
  final SpecForgePrismController? prismController;

  @override
  State<SpecForgePageVisibilityTab> createState() =>
      _SpecForgePageVisibilityTabState();
}

class _SpecForgePageVisibilityTabState
    extends State<SpecForgePageVisibilityTab> {
  late SpecForgeRole _selectedRole;
  late SpecForgeRoleLevel _selectedRoleLevel;

  SpecForgeProfileKey get _selectedProfile =>
      SpecForgeProfileKey(role: _selectedRole, roleLevel: _selectedRoleLevel);

  @override
  void initState() {
    super.initState();
    final initialPrism =
        widget.prismController?.value ?? SpecForgePrism.defaultPrism;
    _selectedRole = initialPrism.role;
    _selectedRoleLevel = initialPrism.roleLevel;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final listenable = widget.prismController == null
        ? widget.visibilityController
        : Listenable.merge([
            widget.visibilityController,
            widget.prismController!,
          ]);

    return ListenableBuilder(
      listenable: listenable,
      builder: (context, _) {
        final overrides = widget.visibilityController.value;
        final activePrism =
            widget.prismController?.value ?? SpecForgePrism.defaultPrism;
        final activeProfile = SpecForgeProfileKey.fromPrism(activePrism);
        final profile = _selectedProfile;
        final isActiveProfile = profile == activeProfile;
        final hasProfileOverrides = overrides.hasOverridesForProfile(
          widget.descriptor.pageId,
          profile,
        );
        final hasPageOverrides = overrides.hasOverridesForPage(
          widget.descriptor.pageId,
        );
        final grouped = widget.descriptor.groupedNotions;

        return Column(
          key: ValueKey('page-config-content-${widget.descriptor.pageId}'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: colors.outlineVariant),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.tune_rounded, size: 18, color: colors.primary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          widget.descriptor.title,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (hasProfileOverrides)
                        TextButton.icon(
                          key: const ValueKey('page-config-reset-profile-btn'),
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: () => widget.visibilityController
                              .resetProfile(widget.descriptor.pageId, profile),
                          icon: const Icon(Icons.restart_alt_rounded, size: 16),
                          label: const Text('Réinitialiser ce profil'),
                        ),
                      if (hasPageOverrides)
                        TextButton(
                          key: const ValueKey('page-config-reset-page-btn'),
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: () => widget.visibilityController
                              .resetPage(widget.descriptor.pageId),
                          child: const Text('Tout réinitialiser'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    widget.descriptor.subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 3,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Profil métier à paramétrer',
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 6),
                      SegmentedButton<SpecForgeRole>(
                        key: const ValueKey('page-config-role-selector'),
                        showSelectedIcon: false,
                        segments: [
                          for (final role in SpecForgeRole.values)
                            ButtonSegment<SpecForgeRole>(
                              value: role,
                              icon: Icon(role.icon, size: 16),
                              label: Text(
                                role.label,
                                key: ValueKey('page-config-role-${role.id}'),
                              ),
                            ),
                        ],
                        selected: <SpecForgeRole>{_selectedRole},
                        onSelectionChanged: (sel) {
                          if (sel.isNotEmpty) {
                            setState(() => _selectedRole = sel.first);
                          }
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Niveau métier',
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 6),
                      SegmentedButton<SpecForgeRoleLevel>(
                        key: const ValueKey('page-config-level-selector'),
                        showSelectedIcon: false,
                        segments: [
                          for (final level in SpecForgeRoleLevel.values)
                            ButtonSegment<SpecForgeRoleLevel>(
                              value: level,
                              icon: Icon(level.icon, size: 16),
                              label: Text(
                                level.label,
                                key: ValueKey('page-config-level-${level.id}'),
                              ),
                            ),
                        ],
                        selected: <SpecForgeRoleLevel>{_selectedRoleLevel},
                        onSelectionChanged: (sel) {
                          if (sel.isNotEmpty) {
                            setState(() => _selectedRoleLevel = sel.first);
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(
                  isActiveProfile
                      ? Icons.check_circle_outline_rounded
                      : Icons.info_outline_rounded,
                  size: 15,
                  color: isActiveProfile
                      ? colors.primary
                      : colors.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    isActiveProfile
                        ? 'Profil actif (${profile.label}) — vos changements s’appliquent en direct sur la page.'
                        : 'Vous configurez « ${profile.label} » (profil actif : ${activeProfile.label}).',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: isActiveProfile
                          ? colors.primary
                          : colors.onSurfaceVariant,
                      fontWeight: isActiveProfile
                          ? FontWeight.w600
                          : FontWeight.w400,
                    ),
                  ),
                ),
                if (!isActiveProfile && widget.prismController != null)
                  TextButton(
                    key: const ValueKey('page-config-activate-profile-btn'),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () {
                      final current = widget.prismController!.value;
                      widget.prismController!.setPrism(
                        current.copyWith(
                          role: _selectedRole,
                          roleLevel: _selectedRoleLevel,
                        ),
                      );
                    },
                    child: const Text('Activer ce profil'),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            for (final entry in grouped.entries) ...[
              _buildGroupCard(
                context,
                theme,
                colors,
                groupTitle: entry.key,
                notions: entry.value,
                profile: profile,
                overrides: overrides,
              ),
              const SizedBox(height: 10),
            ],
          ],
        );
      },
    );
  }

  Widget _buildGroupCard(
    BuildContext context,
    ThemeData theme,
    ColorScheme colors, {
    required String groupTitle,
    required List<PageVisibilityNotion> notions,
    required SpecForgeProfileKey profile,
    required SpecForgePageVisibilityOverrides overrides,
  }) {
    final visibleCount = notions
        .where((n) => overrides.isVisible(widget.descriptor, n.id, profile))
        .length;

    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    groupTitle,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '$visibleCount/${notions.length} visible(s)',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            for (var i = 0; i < notions.length; i++) ...[
              if (i > 0)
                Divider(
                  height: 1,
                  color: colors.outlineVariant.withValues(alpha: 0.5),
                ),
              _buildNotionRow(
                theme,
                colors,
                notion: notions[i],
                profile: profile,
                overrides: overrides,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildNotionRow(
    ThemeData theme,
    ColorScheme colors, {
    required PageVisibilityNotion notion,
    required SpecForgeProfileKey profile,
    required SpecForgePageVisibilityOverrides overrides,
  }) {
    final visible = overrides.isVisible(widget.descriptor, notion.id, profile);
    final isOverridden = overrides.isOverridden(
      widget.descriptor.pageId,
      profile,
      notion.id,
    );

    return SwitchListTile(
      key: ValueKey('page-config-notion-${notion.id}'),
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
      value: visible,
      onChanged: (next) => widget.visibilityController.setNotionVisible(
        descriptor: widget.descriptor,
        profile: profile,
        notionId: notion.id,
        visible: next,
      ),
      title: Row(
        children: [
          Flexible(
            child: Text(
              notion.label,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (isOverridden) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                'Modifié',
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: colors.onPrimaryContainer,
                ),
              ),
            ),
          ],
        ],
      ),
      subtitle: Text(
        notion.description,
        style: theme.textTheme.bodySmall?.copyWith(
          color: colors.onSurfaceVariant,
        ),
      ),
    );
  }
}
