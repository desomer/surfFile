/// Bouton « Vues » du visualiseur « Design > Plan » et sa fenêtre
/// ([PlanViewProfilesControl]) : décrire une vue à l'IA, appliquer une vue prête à
/// l'emploi, ou enregistrer, reprendre et gérer ses propres vues.
library;

import 'package:material_ui/material_ui.dart';

import '../../../models/architecture_plan_graph.dart';
import '../../wizard_dialog_widgets.dart';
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
/// la fenêtre des vues.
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
  /// Redessine la fenêtre ouverte lorsque les profils changent sous elle.
  final _changes = ValueNotifier<int>(0);
  bool _isOpen = false;

  @override
  void didUpdateWidget(PlanViewProfilesControl oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isOpen) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _changes.value++;
    });
  }

  @override
  void dispose() {
    _changes.dispose();
    super.dispose();
  }

  Future<void> _openViews() async {
    _isOpen = true;
    // L'action choisie s'exécute une fois la fenêtre fermée.
    final action = await showDialog<VoidCallback>(
      context: context,
      builder: (dialogContext) {
        void closeWith(VoidCallback action) =>
            Navigator.of(dialogContext).pop(action);
        return ValueListenableBuilder<int>(
          valueListenable: _changes,
          builder: (_, _, _) => _PlanViewsDialog(
            profiles: widget.profiles,
            activeProfile: widget.activeProfile,
            isDirty: widget.isDirty,
            canResetView: widget.canResetView,
            currentSummary: widget.currentSummary,
            onApply: (profile) =>
                closeWith(() => widget.onApplyProfile(profile)),
            onSaveNew: () => closeWith(_openCreateDialog),
            onOverwrite: (profile) =>
                closeWith(() => widget.onOverwriteProfile(profile)),
            onEdit: _openEditDialog,
            onToggleDefault: widget.onToggleDefaultProfile,
            onDelete: _confirmDelete,
            onResetView: () => closeWith(widget.onResetView),
            onApplyLens: (preset) =>
                closeWith(() => widget.onApplyLens(preset)),
            onComposeWithAi: () => closeWith(widget.onComposeWithAi),
          ),
        );
      },
    );
    _isOpen = false;
    if (mounted) action?.call();
  }

  Future<void> _openCreateDialog() async {
    final result = await _showProfileFormDialog(
      context: context,
      title: 'Enregistrer la vue',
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
    final result = await _showProfileFormDialog(
      context: context,
      title: 'Modifier la vue',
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
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Supprimer la vue ?'),
        content: Text('« ${profile.name} » sera retirée du workspace.'),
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
        ? 'Vue active : ${active.name}${widget.isDirty ? ' (modifiée)' : ''}\n${active.summaryLine}'
        : 'Choisir, décrire ou enregistrer une vue du plan';

    return Tooltip(
      message: tooltipMessage,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: const ValueKey('plan-view-profiles-btn'),
          borderRadius: BorderRadius.circular(8),
          onTap: _openViews,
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
                  hasActive ? Icons.bookmark_rounded : Icons.bookmarks_outlined,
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
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Fenêtre de choix d'une vue : IA, vues enregistrées, vues prêtes à l'emploi et
/// réglages de la vue actuelle.
class _PlanViewsDialog extends StatelessWidget {
  const _PlanViewsDialog({
    required this.profiles,
    required this.activeProfile,
    required this.isDirty,
    required this.canResetView,
    required this.currentSummary,
    required this.onApply,
    required this.onSaveNew,
    required this.onOverwrite,
    required this.onEdit,
    required this.onToggleDefault,
    required this.onDelete,
    required this.onResetView,
    required this.onApplyLens,
    required this.onComposeWithAi,
  });

  final List<PlanViewProfile> profiles;
  final PlanViewProfile? activeProfile;
  final bool isDirty;
  final bool canResetView;
  final String currentSummary;
  final ValueChanged<PlanViewProfile> onApply;
  final VoidCallback onSaveNew;
  final ValueChanged<PlanViewProfile> onOverwrite;
  final ValueChanged<PlanViewProfile> onEdit;
  final ValueChanged<PlanViewProfile> onToggleDefault;
  final ValueChanged<PlanViewProfile> onDelete;
  final VoidCallback onResetView;
  final ValueChanged<PlanLensPreset> onApplyLens;
  final VoidCallback onComposeWithAi;

  @override
  Widget build(BuildContext context) {
    void close() => Navigator.of(context).pop();
    return WizardDialog(
      key: const ValueKey('plan-view-profiles-popover'),
      icon: Icons.auto_awesome_mosaic_rounded,
      title: 'Que voulez-vous voir ?',
      subtitle: 'Vues du plan interactif',
      onClose: close,
      bodyBuilder: (context, wide) {
        final current = _CurrentViewPanel(
          activeProfile: activeProfile,
          isDirty: isDirty,
          canResetView: canResetView,
          summary: currentSummary,
          hasProfiles: profiles.isNotEmpty,
          onSaveNew: onSaveNew,
          onOverwrite: onOverwrite,
          onResetView: onResetView,
        );
        final views = _buildViews(context);
        if (!wide) {
          return SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [...views, const SizedBox(height: 22), current],
            ),
          );
        }
        final colors = Theme.of(context).colorScheme;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: views,
                ),
              ),
            ),
            Container(
              width: 300,
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                border: Border(left: BorderSide(color: colors.outlineVariant)),
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: current,
              ),
            ),
          ],
        );
      },
      footer: WizardFooter(
        message: 'Un clic sur une vue l’applique aussitôt au plan.',
        actions: [TextButton(onPressed: close, child: const Text('Fermer'))],
      ),
    );
  }

  List<Widget> _buildViews(BuildContext context) => [
    _AiViewCard(onTap: onComposeWithAi),
    if (profiles.isNotEmpty) ...[
      const SizedBox(height: 22),
      _SectionTitle('Vos vues (${profiles.length})'),
      WizardCardGrid(
        minCardWidth: 300,
        children: [
          for (final profile in profiles)
            _PlanProfileCard(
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
    ],
    const SizedBox(height: 22),
    const _SectionTitle('Vues prêtes à l’emploi'),
    WizardCardGrid(
      minCardWidth: 300,
      children: [
        for (final preset in PlanLensPreset.builtIn)
          _ViewCard(
            key: ValueKey('plan-lens-${preset.id}'),
            icon: preset.icon,
            title: preset.label,
            description: preset.description,
            onTap: () => onApplyLens(preset),
          ),
      ],
    ),
  ];
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(
      text,
      style: Theme.of(context).textTheme.titleSmall
          ?.copyWith(fontWeight: FontWeight.w700),
    ),
  );
}

/// Invite à décrire une vue avec ses mots.
class _AiViewCard extends StatelessWidget {
  const _AiViewCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return WizardCard(
      key: const ValueKey('plan-nl-lens-btn'),
      isSelected: true,
      onTap: onTap,
      child: Row(
        children: [
          WizardIconBadge(
            icon: Icons.auto_awesome_rounded,
            background: colors.primary,
            foreground: colors.onPrimary,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Décrire la vue à l’IA',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  'Ex. « Quel est l’impact si Budget API tombe ? »',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Icon(Icons.arrow_forward_rounded, size: 20, color: colors.primary),
        ],
      ),
    );
  }
}

/// Carte d'une vue, qui s'applique au clic.
class _ViewCard extends StatelessWidget {
  const _ViewCard({
    required this.icon,
    required this.title,
    required this.description,
    required this.onTap,
    this.badges = const [],
    this.actions = const [],
    this.isSelected = false,
    super.key,
  });

  final IconData icon;
  final String title;
  final String description;
  final VoidCallback onTap;
  final List<Widget> badges;
  final List<Widget> actions;
  final bool isSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return WizardCard(
      isSelected: isSelected,
      onTap: onTap,
      child: Row(
        children: [
          WizardIconBadge(
            icon: icon,
            background: isSelected ? colors.primary : colors.secondaryContainer,
            foreground: isSelected
                ? colors.onPrimary
                : colors.onSecondaryContainer,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  description,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                if (badges.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Wrap(spacing: 6, runSpacing: 4, children: badges),
                  ),
              ],
            ),
          ),
          ...actions,
        ],
      ),
    );
  }
}

enum _ProfileAction { overwrite, edit, delete }

class _PlanProfileCard extends StatelessWidget {
  const _PlanProfileCard({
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
    final colors = Theme.of(context).colorScheme;
    final description = profile.description.trim();
    return _ViewCard(
      key: ValueKey('plan-profile-item-${profile.id}'),
      icon: isActive ? Icons.check_rounded : Icons.bookmark_rounded,
      title: profile.name,
      description: description.isEmpty
          ? profile.summaryLine
          : '$description\n${profile.summaryLine}',
      isSelected: isActive,
      onTap: onApply,
      badges: [
        if (profile.isDefault)
          _SmallBadge(
            label: 'À l’ouverture',
            background: colors.tertiaryContainer,
            foreground: colors.onTertiaryContainer,
          ),
        if (isDirty)
          _SmallBadge(
            label: 'Modifiée',
            background: colors.primaryContainer,
            foreground: colors.onPrimaryContainer,
          ),
      ],
      actions: [
        IconButton(
          key: ValueKey('plan-profile-default-${profile.id}'),
          tooltip: profile.isDefault
              ? 'Ne plus afficher à l’ouverture du plan'
              : 'Afficher à l’ouverture du plan',
          visualDensity: VisualDensity.compact,
          iconSize: 20,
          onPressed: onToggleDefault,
          icon: Icon(
            profile.isDefault ? Icons.star_rounded : Icons.star_outline_rounded,
            color: profile.isDefault
                ? colors.tertiary
                : colors.onSurfaceVariant,
          ),
        ),
        PopupMenuButton<_ProfileAction>(
          key: ValueKey('plan-profile-menu-${profile.id}'),
          tooltip: 'Autres actions',
          iconSize: 20,
          onSelected: (action) => switch (action) {
            _ProfileAction.overwrite => onOverwrite(),
            _ProfileAction.edit => onEdit(),
            _ProfileAction.delete => onDelete(),
          },
          itemBuilder: (context) => [
            PopupMenuItem(
              key: ValueKey('plan-profile-overwrite-${profile.id}'),
              value: _ProfileAction.overwrite,
              child: const Text('Remplacer par la vue actuelle'),
            ),
            PopupMenuItem(
              key: ValueKey('plan-profile-edit-${profile.id}'),
              value: _ProfileAction.edit,
              child: const Text('Renommer ou décrire…'),
            ),
            PopupMenuItem(
              key: ValueKey('plan-profile-delete-${profile.id}'),
              value: _ProfileAction.delete,
              child: Text('Supprimer…', style: TextStyle(color: colors.error)),
            ),
          ],
        ),
      ],
    );
  }
}

/// Réglages affichés et ce qu'on peut en faire.
class _CurrentViewPanel extends StatelessWidget {
  const _CurrentViewPanel({
    required this.activeProfile,
    required this.isDirty,
    required this.canResetView,
    required this.summary,
    required this.hasProfiles,
    required this.onSaveNew,
    required this.onOverwrite,
    required this.onResetView,
  });

  final PlanViewProfile? activeProfile;
  final bool isDirty;
  final bool canResetView;
  final String summary;
  final bool hasProfiles;
  final VoidCallback onSaveNew;
  final ValueChanged<PlanViewProfile> onOverwrite;
  final VoidCallback onResetView;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final active = activeProfile;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: colors.onSurfaceVariant,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Vue actuelle',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              active == null
                  ? 'Non enregistrée'
                  : isDirty
                  ? 'D’après « ${active.name} », modifiée'
                  : active.name,
              style: muted,
            ),
          ],
        ),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final part in summary.split(' · '))
              _SmallBadge(
                label: part,
                background: colors.surfaceContainerHighest,
                foreground: colors.onSurface,
              ),
          ],
        ),
        const SizedBox(height: 2),
        if (active != null && isDirty)
          FilledButton.icon(
            key: const ValueKey('plan-profile-update-active-btn'),
            onPressed: () => onOverwrite(active),
            icon: const Icon(Icons.save_rounded, size: 18),
            label: const Text('Enregistrer les changements'),
          ),
        FilledButton.tonalIcon(
          key: const ValueKey('plan-profile-save-new-btn'),
          onPressed: onSaveNew,
          icon: const Icon(Icons.bookmark_add_outlined, size: 18),
          label: Text(
            active == null
                ? 'Enregistrer cette vue…'
                : 'Enregistrer une copie…',
          ),
        ),
        if (active != null || canResetView)
          TextButton.icon(
            key: const ValueKey('plan-profile-reset-view-btn'),
            onPressed: onResetView,
            icon: const Icon(Icons.restart_alt_rounded, size: 18),
            label: const Text('Revenir à la vue standard'),
          ),
        if (!hasProfiles)
          const WizardAssurance(
            icon: Icons.lightbulb_outline_rounded,
            text:
                'Enregistrez vos réglages pour les retrouver en un clic, ou à '
                'chaque ouverture du plan.',
          ),
      ],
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
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(fontWeight: FontWeight.w600, color: foreground),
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
      setState(() => _errorText = 'Donnez un nom à la vue.');
      return;
    }
    if (widget.existingNamesLower.contains(trimmedName.toLowerCase())) {
      setState(() => _errorText = 'Une vue porte déjà ce nom.');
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
                labelText: 'Nom de la vue',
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
              title: const Text('Afficher à l’ouverture du plan'),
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
                        'Réglages enregistrés : ${widget.capturedSummary}',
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
