/// Contrôle de barre d'outils et panneau popover permettant d'enregistrer,
/// charger, mettre à jour, renommer, définir par défaut et supprimer des
/// profils de vue du visualiseur « Design > Plan ». Ce menu « Vues » réunit aussi
/// les vues rapides et la Vue IA ([PlanViewProfilesControl]).
library;

import 'package:material_ui/material_ui.dart';

import '../../../models/architecture_plan_graph.dart';
import 'plan_lenses.dart';

/// Données saisies dans le dialogue de création ou d'édition d'un profil de vue.
@immutable
class PlanViewProfileFormResult {
  /// Crée le résultat validé du formulaire de profil.
  const PlanViewProfileFormResult({
    required this.name,
    required this.description,
    required this.isDefault,
  });

  /// Nom du profil (non vide, déjà nettoyé).
  final String name;

  /// Description optionnelle du profil.
  final String description;

  /// Indique si le profil doit être chargé par défaut à l'ouverture du Plan.
  final bool isDefault;
}

/// Bouton compact intégré à la barre d'outils d'`ArchitecturePlanView` ouvrant
/// un panneau de gestion des profils de vue sauvegardés.
class PlanViewProfilesControl extends StatefulWidget {
  /// Crée le contrôle de gestion des profils de vue.
  const PlanViewProfilesControl({
    required this.profiles,
    required this.activeProfile,
    required this.isDirty,
    required this.canResetView,
    required this.currentSummary,
    required this.suggestedProfileName,
    required this.onApplyProfile,
    required this.onSaveNewProfile,
    required this.onOverwriteProfile,
    required this.onUpdateProfileMetadata,
    required this.onToggleDefaultProfile,
    required this.onDeleteProfile,
    required this.onResetView,
    required this.onApplyLens,
    required this.onComposeWithAi,
    this.compact = false,
    super.key,
  });

  /// Liste ordonnée des profils enregistrés dans le workspace.
  final List<PlanViewProfile> profiles;

  /// Profil actuellement appliqué, ou `null` si aucun profil n'est actif.
  final PlanViewProfile? activeProfile;

  /// Vrai si un profil est actif mais que la vue courante a été modifiée.
  final bool isDirty;

  /// Vrai si la vue courante diffère de l'état vierge par défaut.
  final bool canResetView;

  /// Résumé textuel court des paramètres actuels de la vue.
  final String currentSummary;

  /// Nom par défaut suggéré lors de l'enregistrement d'un nouveau profil.
  final String suggestedProfileName;

  /// Applique [profile] à la vue Plan.
  final ValueChanged<PlanViewProfile> onApplyProfile;

  /// Crée et sauvegarde un nouveau profil à partir de l'état courant.
  final Future<void> Function(PlanViewProfileFormResult form) onSaveNewProfile;

  /// Met à jour un profil existant avec l'état courant de la vue.
  final Future<void> Function(PlanViewProfile profile) onOverwriteProfile;

  /// Met à jour les métadonnées (nom, description, défaut) d'un profil existant.
  final Future<void> Function(
    PlanViewProfile profile,
    PlanViewProfileFormResult form,
  )
  onUpdateProfileMetadata;

  /// Active ou désactive le statut « par défaut à l'ouverture » d'un profil.
  final Future<void> Function(PlanViewProfile profile) onToggleDefaultProfile;

  /// Supprime un profil sauvegardé.
  final Future<void> Function(PlanViewProfile profile) onDeleteProfile;

  /// Réinitialise la vue Plan sur son état standard L1 sans filtres.
  final VoidCallback onResetView;

  /// Applique une vue rapide (« Lens »).
  final ValueChanged<PlanLensPreset> onApplyLens;

  /// Ouvre la composition d'une vue en langage naturel.
  final VoidCallback onComposeWithAi;

  /// Réduit le bouton à son icône lorsqu'aucun profil n'est actif.
  final bool compact;

  @override
  State<PlanViewProfilesControl> createState() =>
      _PlanViewProfilesControlState();
}

class _PlanViewProfilesControlState extends State<PlanViewProfilesControl> {
  final MenuController _menuController = MenuController();

  Future<void> _openCreateDialog() async {
    _menuController.close();
    final result = await _showProfileFormDialog(
      context: context,
      title: 'Enregistrer le profil de vue',
      confirmLabel: 'Enregistrer',
      initialName: widget.suggestedProfileName,
      initialDescription: '',
      initialIsDefault: widget.profiles.isEmpty,
      existingNamesLower: {
        for (final p in widget.profiles) p.name.trim().toLowerCase(),
      },
      capturedSummary: widget.currentSummary,
    );
    if (result == null || !mounted) return;
    await widget.onSaveNewProfile(result);
  }

  Future<void> _openEditDialog(PlanViewProfile profile) async {
    _menuController.close();
    final result = await _showProfileFormDialog(
      context: context,
      title: 'Modifier le profil de vue',
      confirmLabel: 'Enregistrer',
      initialName: profile.name,
      initialDescription: profile.description,
      initialIsDefault: profile.isDefault,
      existingNamesLower: {
        for (final p in widget.profiles)
          if (p.id != profile.id) p.name.trim().toLowerCase(),
      },
    );
    if (result == null || !mounted) return;
    await widget.onUpdateProfileMetadata(profile, result);
  }

  Future<void> _confirmDelete(PlanViewProfile profile) async {
    _menuController.close();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Supprimer le profil de vue'),
        content: Text(
          'Voulez-vous supprimer le profil « ${profile.name} » du workspace ?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            key: const ValueKey('plan-profile-confirm-delete-btn'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await widget.onDeleteProfile(profile);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final active = widget.activeProfile;
    final hasActive = active != null;
    final count = widget.profiles.length;

    final buttonLabel = hasActive
        ? active.name
        : (count > 0 ? 'Vues ($count)' : 'Vues');

    final backgroundColor = hasActive
        ? colors.secondaryContainer.withValues(alpha: 0.78)
        : colors.surface;
    final foregroundColor = hasActive
        ? colors.onSecondaryContainer
        : colors.onSurface;
    final borderColor = hasActive ? colors.secondary : colors.outlineVariant;

    final tooltipMessage = hasActive
        ? 'Profil actif : ${active.name}${widget.isDirty ? ' (modifié)' : ''}\n${active.summaryLine}'
        : 'Vues rapides, Vue IA et profils de vue enregistrés';

    return MenuAnchor(
      controller: _menuController,
      alignmentOffset: const Offset(0, 6),
      style: MenuStyle(
        padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
          EdgeInsets.zero,
        ),
        shape: WidgetStatePropertyAll<OutlinedBorder>(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: colors.outlineVariant),
          ),
        ),
      ),
      menuChildren: <Widget>[
        Flex(
          direction: MediaQuery.sizeOf(context).width >= 780
              ? Axis.horizontal
              : Axis.vertical,
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PlanLensesList(
              onApplyLens: (preset) {
                _menuController.close();
                widget.onApplyLens(preset);
              },
              onResetStandard: () {
                _menuController.close();
                widget.onResetView();
              },
              onComposeWithAi: () {
                _menuController.close();
                widget.onComposeWithAi();
              },
            ),
            _PlanProfilesPopover(
              profiles: widget.profiles,
              activeProfile: active,
              isDirty: widget.isDirty,
              canResetView: widget.canResetView,
              currentSummary: widget.currentSummary,
              onApply: (profile) {
                _menuController.close();
                widget.onApplyProfile(profile);
              },
              onSaveNew: _openCreateDialog,
              onUpdateActive: active == null
                  ? null
                  : () async {
                      _menuController.close();
                      await widget.onOverwriteProfile(active);
                    },
              onOverwrite: (profile) async {
                _menuController.close();
                await widget.onOverwriteProfile(profile);
              },
              onEdit: _openEditDialog,
              onToggleDefault: (profile) async {
                await widget.onToggleDefaultProfile(profile);
              },
              onDelete: _confirmDelete,
              onResetView: () {
                _menuController.close();
                widget.onResetView();
              },
            ),
          ],
        ),
      ],
      builder: (context, menuController, _) {
        return Tooltip(
          message: tooltipMessage,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              key: const ValueKey('plan-view-profiles-btn'),
              borderRadius: BorderRadius.circular(8),
              onTap: () {
                if (menuController.isOpen) {
                  menuController.close();
                } else {
                  menuController.open();
                }
              },
              child: Container(
                height: 32,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: backgroundColor,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: borderColor),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      hasActive
                          ? Icons.bookmark_rounded
                          : Icons.bookmarks_outlined,
                      size: 15,
                      color: foregroundColor,
                    ),
                    if (hasActive || !widget.compact) ...[
                      const SizedBox(width: 6),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 150),
                        child: Text(
                          buttonLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: hasActive
                                ? FontWeight.w600
                                : FontWeight.w500,
                            color: foregroundColor,
                          ),
                        ),
                      ),
                    ],
                    if (hasActive && widget.isDirty) ...[
                      const SizedBox(width: 5),
                      Container(
                        key: const ValueKey('plan-profile-dirty-dot'),
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: colors.primary,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ],
                    const SizedBox(width: 2),
                    Icon(
                      menuController.isOpen
                          ? Icons.arrow_drop_up_rounded
                          : Icons.arrow_drop_down_rounded,
                      size: 18,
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
  }
}

class _PlanProfilesPopover extends StatelessWidget {
  const _PlanProfilesPopover({
    required this.profiles,
    required this.activeProfile,
    required this.isDirty,
    required this.canResetView,
    required this.currentSummary,
    required this.onApply,
    required this.onSaveNew,
    required this.onUpdateActive,
    required this.onOverwrite,
    required this.onEdit,
    required this.onToggleDefault,
    required this.onDelete,
    required this.onResetView,
  });

  final List<PlanViewProfile> profiles;
  final PlanViewProfile? activeProfile;
  final bool isDirty;
  final bool canResetView;
  final String currentSummary;
  final ValueChanged<PlanViewProfile> onApply;
  final VoidCallback onSaveNew;
  final VoidCallback? onUpdateActive;
  final ValueChanged<PlanViewProfile> onOverwrite;
  final ValueChanged<PlanViewProfile> onEdit;
  final ValueChanged<PlanViewProfile> onToggleDefault;
  final ValueChanged<PlanViewProfile> onDelete;
  final VoidCallback onResetView;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return SizedBox(
      key: const ValueKey('plan-view-profiles-popover'),
      width: 392,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 500),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.bookmarks_outlined,
                    size: 17,
                    color: colors.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Profils de vue',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '${profiles.length}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Vue actuelle : $currentSummary',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  fontSize: 11.5,
                ),
              ),
              const SizedBox(height: 10),
              if (activeProfile != null && isDirty && onUpdateActive != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: FilledButton.tonalIcon(
                    key: const ValueKey('plan-profile-update-active-btn'),
                    onPressed: onUpdateActive,
                    icon: const Icon(Icons.save_rounded, size: 16),
                    label: Text(
                      'Mettre à jour « ${activeProfile!.name} »',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  FilledButton.icon(
                    key: const ValueKey('plan-profile-save-new-btn'),
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: onSaveNew,
                    icon: const Icon(Icons.bookmark_add_outlined, size: 16),
                    label: Text(
                      activeProfile != null
                          ? 'Enregistrer sous…'
                          : 'Enregistrer la vue…',
                    ),
                  ),
                  if (activeProfile != null || canResetView)
                    OutlinedButton.icon(
                      key: const ValueKey('plan-profile-reset-view-btn'),
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: onResetView,
                      icon: const Icon(Icons.restart_alt_rounded, size: 16),
                      label: const Text('Réinitialiser'),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Divider(height: 1, color: colors.outlineVariant),
              const SizedBox(height: 8),
              if (profiles.isEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: colors.outlineVariant.withValues(alpha: 0.6),
                    ),
                  ),
                  child: Text(
                    'Aucun profil enregistré.\nConfigurez le regroupement, le niveau L1–L6, les filtres et le zoom puis enregistrez cette vue pour la retrouver en un clic.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                )
              else
                Flexible(
                  child: SingleChildScrollView(
                    primary: false,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final profile in profiles)
                          _PlanProfileTile(
                            profile: profile,
                            isActive: activeProfile?.id == profile.id,
                            isDirty: activeProfile?.id == profile.id && isDirty,
                            onApply: () => onApply(profile),
                            onOverwrite: () => onOverwrite(profile),
                            onEdit: () => onEdit(profile),
                            onToggleDefault: () => onToggleDefault(profile),
                            onDelete: () => onDelete(profile),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlanProfileTile extends StatelessWidget {
  const _PlanProfileTile({
    required this.profile,
    required this.isActive,
    required this.isDirty,
    required this.onApply,
    required this.onOverwrite,
    required this.onEdit,
    required this.onToggleDefault,
    required this.onDelete,
  });

  final PlanViewProfile profile;
  final bool isActive;
  final bool isDirty;
  final VoidCallback onApply;
  final VoidCallback onOverwrite;
  final VoidCallback onEdit;
  final VoidCallback onToggleDefault;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: isActive
            ? colors.primaryContainer.withValues(alpha: 0.32)
            : colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          key: ValueKey('plan-profile-item-${profile.id}'),
          borderRadius: BorderRadius.circular(8),
          onTap: onApply,
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: isActive
                    ? colors.primary.withValues(alpha: 0.65)
                    : colors.outlineVariant.withValues(alpha: 0.65),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Icon(
                  isActive
                      ? Icons.check_circle_rounded
                      : Icons.bookmark_outline_rounded,
                  size: 16,
                  color: isActive ? colors.primary : colors.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 2,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            profile.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: colors.onSurface,
                            ),
                          ),
                          if (profile.isDefault)
                            _SmallBadge(
                              label: 'Par défaut',
                              background: colors.tertiaryContainer,
                              foreground: colors.onTertiaryContainer,
                            ),
                          if (isDirty)
                            _SmallBadge(
                              label: 'Modifié',
                              background: colors.primaryContainer,
                              foreground: colors.onPrimaryContainer,
                            ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        profile.summaryLine,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 11,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      if (profile.description.trim().isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          profile.description.trim(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 11,
                            fontStyle: FontStyle.italic,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  key: ValueKey('plan-profile-default-${profile.id}'),
                  tooltip: profile.isDefault
                      ? 'Retirer comme profil par défaut'
                      : 'Définir comme profil par défaut',
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(
                    minWidth: 28,
                    minHeight: 28,
                  ),
                  padding: EdgeInsets.zero,
                  iconSize: 16,
                  onPressed: onToggleDefault,
                  icon: Icon(
                    profile.isDefault
                        ? Icons.star_rounded
                        : Icons.star_outline_rounded,
                    color: profile.isDefault
                        ? colors.tertiary
                        : colors.onSurfaceVariant,
                  ),
                ),
                IconButton(
                  key: ValueKey('plan-profile-overwrite-${profile.id}'),
                  tooltip: 'Enregistrer la vue actuelle dans ce profil',
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(
                    minWidth: 28,
                    minHeight: 28,
                  ),
                  padding: EdgeInsets.zero,
                  iconSize: 16,
                  onPressed: onOverwrite,
                  icon: Icon(
                    Icons.save_outlined,
                    color: colors.onSurfaceVariant,
                  ),
                ),
                IconButton(
                  key: ValueKey('plan-profile-edit-${profile.id}'),
                  tooltip: 'Renommer / modifier le profil',
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(
                    minWidth: 28,
                    minHeight: 28,
                  ),
                  padding: EdgeInsets.zero,
                  iconSize: 16,
                  onPressed: onEdit,
                  icon: Icon(
                    Icons.edit_outlined,
                    color: colors.onSurfaceVariant,
                  ),
                ),
                IconButton(
                  key: ValueKey('plan-profile-delete-${profile.id}'),
                  tooltip: 'Supprimer le profil',
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(
                    minWidth: 28,
                    minHeight: 28,
                  ),
                  padding: EdgeInsets.zero,
                  iconSize: 16,
                  onPressed: onDelete,
                  icon: Icon(Icons.delete_outline_rounded, color: colors.error),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SmallBadge extends StatelessWidget {
  const _SmallBadge({
    required this.label,
    required this.background,
    required this.foreground,
  });

  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: foreground,
        ),
      ),
    );
  }
}

Future<PlanViewProfileFormResult?> _showProfileFormDialog({
  required BuildContext context,
  required String title,
  required String confirmLabel,
  required String initialName,
  required String initialDescription,
  required bool initialIsDefault,
  required Set<String> existingNamesLower,
  String? capturedSummary,
}) {
  return showDialog<PlanViewProfileFormResult>(
    context: context,
    builder: (dialogContext) => _PlanProfileFormDialog(
      title: title,
      confirmLabel: confirmLabel,
      initialName: initialName,
      initialDescription: initialDescription,
      initialIsDefault: initialIsDefault,
      existingNamesLower: existingNamesLower,
      capturedSummary: capturedSummary,
    ),
  );
}

class _PlanProfileFormDialog extends StatefulWidget {
  const _PlanProfileFormDialog({
    required this.title,
    required this.confirmLabel,
    required this.initialName,
    required this.initialDescription,
    required this.initialIsDefault,
    required this.existingNamesLower,
    this.capturedSummary,
  });

  final String title;
  final String confirmLabel;
  final String initialName;
  final String initialDescription;
  final bool initialIsDefault;
  final Set<String> existingNamesLower;
  final String? capturedSummary;

  @override
  State<_PlanProfileFormDialog> createState() => _PlanProfileFormDialogState();
}

class _PlanProfileFormDialogState extends State<_PlanProfileFormDialog> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _descriptionCtrl;
  late bool _isDefault;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.initialName);
    _descriptionCtrl = TextEditingController(text: widget.initialDescription);
    _isDefault = widget.initialIsDefault;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descriptionCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final trimmedName = _nameCtrl.text.trim();
    if (trimmedName.isEmpty) {
      setState(() => _errorText = 'Le nom du profil est requis.');
      return;
    }
    if (widget.existingNamesLower.contains(trimmedName.toLowerCase())) {
      setState(() => _errorText = 'Un profil portant ce nom existe déjà.');
      return;
    }
    Navigator.of(context).pop(
      PlanViewProfileFormResult(
        name: trimmedName,
        description: _descriptionCtrl.text.trim(),
        isDefault: _isDefault,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return AlertDialog(
      title: Text(widget.title),
      content: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 360, maxWidth: 440),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const ValueKey('plan-profile-name-field'),
              controller: _nameCtrl,
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'Nom du profil',
                hintText: 'Ex. Vue Core L1, Cartographie FinOps…',
                border: const OutlineInputBorder(),
                errorText: _errorText,
              ),
              onChanged: (_) {
                if (_errorText != null) {
                  setState(() => _errorText = null);
                }
              },
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('plan-profile-description-field'),
              controller: _descriptionCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Description (optionnelle)',
                hintText: 'Contexte d’usage ou public cible…',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            CheckboxListTile(
              key: const ValueKey('plan-profile-default-checkbox'),
              value: _isDefault,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              dense: true,
              title: const Text('Profil par défaut à l’ouverture du Plan'),
              onChanged: (value) => setState(() => _isDefault = value ?? false),
            ),
            if (widget.capturedSummary != null) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: colors.outlineVariant),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.tune_rounded,
                      size: 15,
                      color: colors.onSurfaceVariant,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Paramètres capturés : ${widget.capturedSummary}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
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
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          key: const ValueKey('plan-profile-dialog-save-btn'),
          onPressed: _submit,
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}
