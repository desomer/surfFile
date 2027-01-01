/// Bouton « Vues » et sa fenêtre ([SavedViewsControl]), communs aux pages dont on
/// peut enregistrer les réglages : plan interactif et Context Map.
library;

import 'package:material_ui/material_ui.dart';

import '../wizard_dialog_widgets.dart';

/// Vue enregistrée, telle qu'elle est présentée à l'utilisateur.
@immutable
class SavedView {
  /// Crée la vue.
  const SavedView({
    required this.id,
    required this.name,
    required this.summary,
    this.description = '',
    this.isDefault = false,
  });

  /// Identifiant stable.
  final String id;

  /// Nom donné par l'utilisateur.
  final String name;

  /// Réglages principaux, séparés par « · ».
  final String summary;

  /// Contexte d'usage, éventuellement vide.
  final String description;

  /// Vrai si la vue s'affiche à l'ouverture de la page.
  final bool isDefault;
}

/// Saisie validée d'une vue.
@immutable
class SavedViewForm {
  /// Crée la saisie.
  const SavedViewForm({
    required this.name,
    required this.description,
    required this.isDefault,
  });

  /// Nom, non vide et nettoyé.
  final String name;

  /// Contexte d'usage, éventuellement vide.
  final String description;

  /// Vrai pour afficher la vue à l'ouverture de la page.
  final bool isDefault;
}

/// Textes et clés propres à une page.
@immutable
class SavedViewsTexts {
  /// Crée les textes.
  const SavedViewsTexts({
    required this.keyPrefix,
    required this.subtitle,
    required this.tooltip,
    required this.defaultLabel,
    required this.saveHint,
    required this.nameHint,
  });

  /// Préfixe des clés de widgets.
  final String keyPrefix;

  /// Sous-titre de la fenêtre.
  final String subtitle;

  /// Infobulle du bouton lorsqu'aucune vue n'est active.
  final String tooltip;

  /// Choix de la vue affichée à l'ouverture.
  final String defaultLabel;

  /// Intérêt d'enregistrer une première vue.
  final String saveHint;

  /// Exemples de noms.
  final String nameHint;
}

/// Construit une partie de la fenêtre propre à la page. `closeWith` ferme la
/// fenêtre, puis exécute l'action choisie.
typedef SavedViewsSectionBuilder = Widget Function(
  BuildContext context,
  void Function(VoidCallback action) closeWith,
);

/// Bouton qui ouvre la fenêtre des vues.
class SavedViewsControl extends StatefulWidget {
  /// Crée le bouton.
  const SavedViewsControl({
    required this.texts,
    required this.views,
    required this.activeView,
    required this.isDirty,
    required this.canResetView,
    required this.currentSummary,
    required this.suggestedName,
    required this.onApply,
    required this.onSaveNew,
    required this.onOverwrite,
    required this.onUpdate,
    required this.onToggleDefault,
    required this.onDelete,
    required this.onReset,
    this.headerBuilder,
    this.catalogBuilder,
    this.compact = false,
    super.key,
  });

  /// Textes propres à la page.
  final SavedViewsTexts texts;

  /// Vues enregistrées, dans l'ordre d'affichage.
  final List<SavedView> views;

  /// Vue appliquée, ou `null`.
  final SavedView? activeView;

  /// Vrai si les réglages ont changé depuis [activeView].
  final bool isDirty;

  /// Vrai si les réglages diffèrent de la vue standard.
  final bool canResetView;

  /// Réglages actuels, séparés par « · ».
  final String currentSummary;

  /// Nom proposé pour une nouvelle vue.
  final String suggestedName;

  /// Applique une vue.
  final ValueChanged<SavedView> onApply;

  /// Enregistre les réglages actuels dans une nouvelle vue.
  final Future<void> Function(SavedViewForm form) onSaveNew;

  /// Remplace une vue par les réglages actuels.
  final Future<void> Function(SavedView view) onOverwrite;

  /// Renomme ou décrit une vue.
  final Future<void> Function(SavedView view, SavedViewForm form) onUpdate;

  /// Choisit ou retire la vue d'ouverture.
  final Future<void> Function(SavedView view) onToggleDefault;

  /// Supprime une vue.
  final Future<void> Function(SavedView view) onDelete;

  /// Revient à la vue standard.
  final VoidCallback onReset;

  /// Partie affichée avant les vues enregistrées.
  final SavedViewsSectionBuilder? headerBuilder;

  /// Vues proposées par la page, affichées après les vues enregistrées.
  final SavedViewsSectionBuilder? catalogBuilder;

  /// Réduit le bouton à son icône lorsqu'aucune vue n'est active.
  final bool compact;

  @override
  State<SavedViewsControl> createState() => _SavedViewsControlState();
}

class _SavedViewsControlState extends State<SavedViewsControl> {
  /// Redessine la fenêtre ouverte lorsque les profils changent sous elle.
  final _changes = ValueNotifier<int>(0);
  bool _isOpen = false;

  @override
  void didUpdateWidget(SavedViewsControl oldWidget) {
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
          builder: (_, _, _) => _SavedViewsDialog(
            profiles: widget.views,
            activeProfile: widget.activeView,
            isDirty: widget.isDirty,
            canResetView: widget.canResetView,
            currentSummary: widget.currentSummary,
            onApply: (profile) => closeWith(() => widget.onApply(profile)),
            onSaveNew: () => closeWith(_openCreateDialog),
            onOverwrite: (profile) =>
                closeWith(() => widget.onOverwrite(profile)),
            onEdit: _openEditDialog,
            onToggleDefault: widget.onToggleDefault,
            onDelete: _confirmDelete,
            onResetView: () => closeWith(widget.onReset),
            texts: widget.texts,
            header: widget.headerBuilder?.call(dialogContext, closeWith),
            catalog: widget.catalogBuilder?.call(dialogContext, closeWith),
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
      initialName: widget.suggestedName,
      initialDescription: '',
      initialIsDefault: widget.views.isEmpty,
      existingNamesLower: {
        for (final p in widget.views) p.name.trim().toLowerCase(),
      },
      capturedSummary: widget.currentSummary,
      texts: widget.texts,
    );
    if (result == null || !mounted) return;
    await widget.onSaveNew(result);
  }

  Future<void> _openEditDialog(SavedView profile) async {
    final result = await _showProfileFormDialog(
      context: context,
      title: 'Modifier la vue',
      confirmLabel: 'Enregistrer',
      initialName: profile.name,
      initialDescription: profile.description,
      initialIsDefault: profile.isDefault,
      existingNamesLower: {
        for (final p in widget.views)
          if (p.id != profile.id) p.name.trim().toLowerCase(),
      },
      texts: widget.texts,
    );
    if (result == null || !mounted) return;
    await widget.onUpdate(profile, result);
  }

  Future<void> _confirmDelete(SavedView profile) async {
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
            key: ValueKey(
              '${widget.texts.keyPrefix}-profile-confirm-delete-btn',
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await widget.onDelete(profile);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final active = widget.activeView;
    final hasActive = active != null;
    final count = widget.views.length;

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
        ? 'Vue active : ${active.name}${widget.isDirty ? ' (modifiée)' : ''}\n${active.summary}'
        : widget.texts.tooltip;

    return Tooltip(
      message: tooltipMessage,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: ValueKey('${widget.texts.keyPrefix}-view-profiles-btn'),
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
                    key: ValueKey(
                      '${widget.texts.keyPrefix}-profile-dirty-dot',
                    ),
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

/// Fenêtre de choix d'une vue : vues enregistrées, vues proposées par la page et
/// réglages de la vue actuelle.
class _SavedViewsDialog extends StatelessWidget {
  const _SavedViewsDialog({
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
    required this.texts,
    this.header,
    this.catalog,
  });

  final List<SavedView> profiles;
  final SavedView? activeProfile;
  final bool isDirty;
  final bool canResetView;
  final String currentSummary;
  final ValueChanged<SavedView> onApply;
  final VoidCallback onSaveNew;
  final ValueChanged<SavedView> onOverwrite;
  final ValueChanged<SavedView> onEdit;
  final ValueChanged<SavedView> onToggleDefault;
  final ValueChanged<SavedView> onDelete;
  final VoidCallback onResetView;
  final SavedViewsTexts texts;
  final Widget? header;
  final Widget? catalog;

  @override
  Widget build(BuildContext context) {
    void close() => Navigator.of(context).pop();
    return WizardDialog(
      key: ValueKey('${texts.keyPrefix}-view-profiles-popover'),
      icon: Icons.auto_awesome_mosaic_rounded,
      title: 'Que voulez-vous voir ?',
      subtitle: texts.subtitle,
      // Sans vues proposées, une grande fenêtre resterait vide.
      maxHeight: catalog == null ? 560 : 780,
      onClose: close,
      bodyBuilder: (context, wide) {
        final current = _CurrentViewPanel(
          activeProfile: activeProfile,
          isDirty: isDirty,
          canResetView: canResetView,
          summary: currentSummary,
          texts: texts,
          showHint: profiles.isEmpty && catalog != null,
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
        message: profiles.isEmpty && catalog == null
            ? 'Vos vues sont conservées dans le workspace.'
            : 'Un clic sur une vue l’applique aussitôt.',
        actions: [TextButton(onPressed: close, child: const Text('Fermer'))],
      ),
    );
  }

  List<Widget> _buildViews(BuildContext context) => [
    if (header case final header?) ...[header, const SizedBox(height: 22)],
    if (profiles.isEmpty && catalog == null)
      WizardEmptyState(
        icon: Icons.bookmark_add_outlined,
        title: 'Aucune vue enregistrée',
        message: texts.saveHint,
      ),
    if (profiles.isNotEmpty) ...[
      ViewSectionTitle('Vos vues (${profiles.length})'),
      WizardCardGrid(
        minCardWidth: 300,
        children: [
          for (final profile in profiles)
            _SavedViewCard(
              texts: texts,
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
    if (catalog case final catalog?) ...[
      if (profiles.isNotEmpty) const SizedBox(height: 22),
      catalog,
    ],
  ];
}

/// Titre d'un groupe de vues.
class ViewSectionTitle extends StatelessWidget {
  /// Crée le titre.
  const ViewSectionTitle(this.text, {super.key});

  /// Texte affiché.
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

/// Carte d'une vue, qui s'applique au clic.
class ViewCard extends StatelessWidget {
  /// Crée la carte.
  const ViewCard({
    required this.icon,
    required this.title,
    required this.description,
    required this.onTap,
    this.badges = const [],
    this.actions = const [],
    this.isSelected = false,
    super.key,
  });

  /// Pictogramme.
  final IconData icon;

  /// Nom de la vue.
  final String title;

  /// Ce que la vue montre.
  final String description;

  /// Applique la vue.
  final VoidCallback onTap;

  /// Repères sous la description.
  final List<Widget> badges;

  /// Actions à droite.
  final List<Widget> actions;

  /// Vrai pour la vue active.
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

class _SavedViewCard extends StatelessWidget {
  const _SavedViewCard({
    required this.texts,
    required this.profile,
    required this.isActive,
    required this.isDirty,
    required this.onApply,
    required this.onOverwrite,
    required this.onEdit,
    required this.onToggleDefault,
    required this.onDelete,
  });

  final SavedViewsTexts texts;
  final SavedView profile;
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
    return ViewCard(
      key: ValueKey('${texts.keyPrefix}-profile-item-${profile.id}'),
      icon: isActive ? Icons.check_rounded : Icons.bookmark_rounded,
      title: profile.name,
      description: description.isEmpty
          ? profile.summary
          : '$description\n${profile.summary}',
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
          key: ValueKey('${texts.keyPrefix}-profile-default-${profile.id}'),
          tooltip: profile.isDefault
              ? 'Ne plus afficher à l’ouverture'
              : texts.defaultLabel,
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
          key: ValueKey('${texts.keyPrefix}-profile-menu-${profile.id}'),
          tooltip: 'Autres actions',
          iconSize: 20,
          onSelected: (action) => switch (action) {
            _ProfileAction.overwrite => onOverwrite(),
            _ProfileAction.edit => onEdit(),
            _ProfileAction.delete => onDelete(),
          },
          itemBuilder: (context) => [
            PopupMenuItem(
              key: ValueKey(
                '${texts.keyPrefix}-profile-overwrite-${profile.id}',
              ),
              value: _ProfileAction.overwrite,
              child: const Text('Remplacer par la vue actuelle'),
            ),
            PopupMenuItem(
              key: ValueKey('${texts.keyPrefix}-profile-edit-${profile.id}'),
              value: _ProfileAction.edit,
              child: const Text('Renommer ou décrire…'),
            ),
            PopupMenuItem(
              key: ValueKey('${texts.keyPrefix}-profile-delete-${profile.id}'),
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
    required this.texts,
    required this.showHint,
    required this.onSaveNew,
    required this.onOverwrite,
    required this.onResetView,
  });

  final SavedView? activeProfile;
  final bool isDirty;
  final bool canResetView;
  final String summary;
  final SavedViewsTexts texts;
  final bool showHint;
  final VoidCallback onSaveNew;
  final ValueChanged<SavedView> onOverwrite;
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
            key: ValueKey('${texts.keyPrefix}-profile-update-active-btn'),
            onPressed: () => onOverwrite(active),
            icon: const Icon(Icons.save_rounded, size: 18),
            label: const Text('Enregistrer les changements'),
          ),
        FilledButton.tonalIcon(
          key: ValueKey('${texts.keyPrefix}-profile-save-new-btn'),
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
            key: ValueKey('${texts.keyPrefix}-profile-reset-view-btn'),
            onPressed: onResetView,
            icon: const Icon(Icons.restart_alt_rounded, size: 18),
            label: const Text('Revenir à la vue standard'),
          ),
        if (showHint)
          WizardAssurance(
            icon: Icons.lightbulb_outline_rounded,
            text: texts.saveHint,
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

Future<SavedViewForm?> _showProfileFormDialog({
  required BuildContext context,
  required String title,
  required String confirmLabel,
  required String initialName,
  required String initialDescription,
  required bool initialIsDefault,
  required Set<String> existingNamesLower,
  required SavedViewsTexts texts,
  String? capturedSummary,
}) {
  return showDialog<SavedViewForm>(
    context: context,
    builder: (dialogContext) => _SavedViewFormDialog(
      title: title,
      confirmLabel: confirmLabel,
      initialName: initialName,
      initialDescription: initialDescription,
      initialIsDefault: initialIsDefault,
      existingNamesLower: existingNamesLower,
      capturedSummary: capturedSummary,
      texts: texts,
    ),
  );
}

class _SavedViewFormDialog extends StatefulWidget {
  const _SavedViewFormDialog({
    required this.title,
    required this.confirmLabel,
    required this.initialName,
    required this.initialDescription,
    required this.initialIsDefault,
    required this.existingNamesLower,
    required this.texts,
    this.capturedSummary,
  });

  final String title;
  final String confirmLabel;
  final String initialName;
  final String initialDescription;
  final bool initialIsDefault;
  final Set<String> existingNamesLower;
  final SavedViewsTexts texts;
  final String? capturedSummary;

  @override
  State<_SavedViewFormDialog> createState() => _SavedViewFormDialogState();
}

class _SavedViewFormDialogState extends State<_SavedViewFormDialog> {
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
      SavedViewForm(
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
              key: ValueKey('${widget.texts.keyPrefix}-profile-name-field'),
              controller: _nameCtrl,
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'Nom de la vue',
                hintText: widget.texts.nameHint,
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
              key: ValueKey(
                '${widget.texts.keyPrefix}-profile-description-field',
              ),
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
              key: ValueKey(
                '${widget.texts.keyPrefix}-profile-default-checkbox',
              ),
              value: _isDefault,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              dense: true,
              title: Text(widget.texts.defaultLabel),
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
          key: ValueKey('${widget.texts.keyPrefix}-profile-dialog-save-btn'),
          onPressed: _submit,
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}
