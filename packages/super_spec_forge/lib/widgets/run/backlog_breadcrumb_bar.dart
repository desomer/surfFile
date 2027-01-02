/// Fil d'Ariane en chevrons de sélection du backlog actif (Build & Run) et
/// dialogues de gestion du cycle de vie et de déplacement de tickets
/// ([BacklogBreadcrumbBar], [showBacklogEditDialog],
/// [showBacklogManagementDialog], [showMoveRequestBacklogDialog]).
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../models/run/requests_backlog.dart';
import '../../models/run/run_request.dart';
import '../../models/run/run_requests_ui_state.dart';
import '../../services/spec_forge_controller.dart';
import '../form_dialog.dart';
import '../spec_forge_glass.dart';

/// Barre de fil d'Ariane horizontale permettant de choisir le backlog actif
/// (Build ou Run) via un menu déroulant, d'afficher le contexte courant (vue,
/// ticket) et d'ouvrir la gestion du cycle de vie des backlogs.
class BacklogBreadcrumbBar extends StatefulWidget {
  /// Crée le fil d'Ariane connecté à [controller] pour l'espace [backlogScope].
  const BacklogBreadcrumbBar({
    required this.controller,
    required this.backlogScope,
    this.viewModeLabel,
    this.selectedRequestCode,
    this.subPageLabel,
    this.onBacklogRootTap,
    super.key,
  });

  /// Contrôleur principal.
  final SpecForgeController controller;

  /// Espace courant (`run` ou `build`).
  final RequestsBacklogScope backlogScope;

  /// Libellé du mode d'affichage actif (ex. `Liste & Fiche`, `Kanban`, `Matrice`).
  final String? viewModeLabel;

  /// Code du ticket actuellement sélectionné (optionnel, ex. `REQ-001`).
  final String? selectedRequestCode;

  /// Libellé éventuel d'une sous-page (ex. `Three Amigos`).
  final String? subPageLabel;

  /// Callback optionnelle lorsqu'on clique sur le segment backlog pour revenir
  /// depuis une sous-page (ex. `Three Amigos`).
  final VoidCallback? onBacklogRootTap;

  @override
  State<BacklogBreadcrumbBar> createState() => _BacklogBreadcrumbBarState();
}

class _BacklogBreadcrumbBarState extends State<BacklogBreadcrumbBar> {
  static const double _barHeight = 40;
  static const double _ribbonHeight = 30;
  static const double _chevronDepth = 10;

  final MenuController _menu = MenuController();

  Future<void> _createNewBacklog() async {
    final result = await showBacklogEditDialog(
      context,
      scope: widget.backlogScope,
    );
    if (result == null || !mounted) return;
    final created = await widget.controller.createBacklog(
      name: result.name,
      description: result.description,
      scope: widget.backlogScope,
      select: true,
    );
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Backlog « ${created.name} » créé et sélectionné.'),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
  }

  Future<void> _openManagementDialog() => showBacklogManagementDialog(
    context,
    controller: widget.controller,
    scope: widget.backlogScope,
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final registry = widget.controller.backlogRegistryFor(widget.backlogScope);
    final active = registry.effectiveActiveBacklog;
    final activeCatalog = widget.controller.catalogForBacklog(
      widget.backlogScope,
      active.id,
    );
    final activeBacklogs = registry.activeBacklogs;
    final archivedBacklogs = registry.archivedBacklogs;

    final trailingSegments = <_CrumbSegmentData>[
      if (widget.viewModeLabel != null && widget.viewModeLabel!.isNotEmpty)
        _CrumbSegmentData(
          label: widget.viewModeLabel!,
          onTap: widget.onBacklogRootTap,
        ),
      if (widget.selectedRequestCode != null &&
          widget.selectedRequestCode!.isNotEmpty)
        _CrumbSegmentData(
          label: widget.selectedRequestCode!,
          icon: Icons.confirmation_number_outlined,
          onTap: widget.subPageLabel != null ? widget.onBacklogRootTap : null,
        ),
      if (widget.subPageLabel != null && widget.subPageLabel!.isNotEmpty)
        _CrumbSegmentData(
          label: widget.subPageLabel!,
          icon: widget.subPageLabel == 'Édition'
              ? Icons.edit_outlined
              : Icons.groups_rounded,
          isAccent: true,
        ),
    ];

    final bgColor = active.isArchived
        ? colors.tertiaryContainer
        : colors.primary;
    final fgColor = active.isArchived
        ? colors.onTertiaryContainer
        : colors.onPrimary;

    return Container(
      key: const ValueKey('backlog-breadcrumb-bar'),
      height: _barHeight,
      decoration: BoxDecoration(
        color: SpecForgeGlass.fill(colors),
        border: Border(
          bottom: BorderSide(color: colors.outlineVariant.withValues(alpha: 0.7)),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Segment 1 : Sélecteur du backlog actif
                  ClipPath(
                    clipper: _ChevronClipper(
                      notchLeft: false,
                      tipRight: trailingSegments.isNotEmpty,
                      depth: _chevronDepth,
                    ),
                    child: Material(
                      color: bgColor,
                      child: MenuAnchor(
                        controller: _menu,
                        menuChildren: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
                            child: Text(
                              'Backlogs ${widget.backlogScope.shortLabel} actifs (${activeBacklogs.length})',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colors.onSurfaceVariant,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          for (final b in activeBacklogs)
                            _buildBacklogMenuItem(
                              context,
                              backlog: b,
                              isSelected: b.id == active.id,
                            ),
                          if (archivedBacklogs.isNotEmpty) ...[
                            const Divider(height: 8),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                              child: Text(
                                'Archivés (${archivedBacklogs.length})',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            for (final b in archivedBacklogs)
                              _buildBacklogMenuItem(
                                context,
                                backlog: b,
                                isSelected: b.id == active.id,
                              ),
                          ],
                          const Divider(height: 8),
                          MenuItemButton(
                            key: const ValueKey('backlog-menu-create'),
                            leadingIcon: const Icon(Icons.add_rounded, size: 17),
                            onPressed: () {
                              _menu.close();
                              unawaited(_createNewBacklog());
                            },
                            child: const Text('Nouveau backlog…'),
                          ),
                          MenuItemButton(
                            key: const ValueKey('backlog-menu-manage'),
                            leadingIcon: const Icon(
                              Icons.tune_rounded,
                              size: 17,
                            ),
                            onPressed: () {
                              _menu.close();
                              unawaited(_openManagementDialog());
                            },
                            child: const Text('Gérer les backlogs…'),
                          ),
                        ],
                        builder: (context, menu, _) => Tooltip(
                          message:
                              'Changer de backlog ${widget.backlogScope.shortLabel} (${active.name})',
                          child: InkWell(
                            key: const ValueKey('backlog-breadcrumb-selector'),
                            onTap: () =>
                                menu.isOpen ? menu.close() : menu.open(),
                            child: Container(
                              height: _ribbonHeight,
                              padding: EdgeInsets.only(
                                left: 10,
                                right: trailingSegments.isNotEmpty
                                    ? _chevronDepth + 8
                                    : 10,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                spacing: 6,
                                children: [
                                  Icon(
                                    active.isArchived
                                        ? Icons.archive_outlined
                                        : Icons.inbox_rounded,
                                    size: 15,
                                    color: fgColor,
                                  ),
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 230,
                                    ),
                                    child: Text(
                                      active.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.labelLarge
                                          ?.copyWith(
                                            color: fgColor,
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 1,
                                    ),
                                    decoration: BoxDecoration(
                                      color: fgColor.withValues(alpha: 0.16),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      '${activeCatalog.openRequestsCount}/${activeCatalog.requests.length}',
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            color: fgColor,
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                  ),
                                  if (active.isArchived)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 5,
                                        vertical: 1,
                                      ),
                                      decoration: BoxDecoration(
                                        color: fgColor.withValues(alpha: 0.2),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        'Archivé',
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              color: fgColor,
                                              fontWeight: FontWeight.w700,
                                              fontSize: 10,
                                            ),
                                      ),
                                    ),
                                  Icon(
                                    Icons.arrow_drop_down_rounded,
                                    size: 18,
                                    color: fgColor,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Segments suivants
                  for (var i = 0; i < trailingSegments.length; i++)
                    Transform.translate(
                      offset: Offset(-(_chevronDepth - 2) * (i + 1), 0),
                      child: _buildTrailingSegment(
                        context,
                        data: trailingSegments[i],
                        isLast: i == trailingSegments.length - 1,
                      ),
                    ),
                ],
              ),
            ),
          ),

          // Actions rapides gestion de cycle de vie
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 6,
              children: [
                TextButton.icon(
                  key: const ValueKey('backlog-quick-add-button'),
                  onPressed: _createNewBacklog,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: const Text('Nouveau'),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('backlog-manage-button'),
                  onPressed: _openManagementDialog,
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  icon: const Icon(Icons.tune_rounded, size: 15),
                  label: Text(
                    registry.backlogs.length > 1
                        ? 'Backlogs (${registry.backlogs.length})'
                        : 'Gérer les backlogs',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBacklogMenuItem(
    BuildContext context, {
    required RequestsBacklogDescriptor backlog,
    required bool isSelected,
  }) {
    final cat = widget.controller.catalogForBacklog(
      widget.backlogScope,
      backlog.id,
    );
    final colors = Theme.of(context).colorScheme;
    return MenuItemButton(
      key: ValueKey('backlog-option-${backlog.id}'),
      leadingIcon: Icon(
        isSelected
            ? Icons.check_rounded
            : (backlog.isArchived
                  ? Icons.archive_outlined
                  : Icons.inbox_outlined),
        size: 17,
        color: isSelected ? colors.primary : null,
      ),
      trailingIcon: Text(
        '${cat.openRequestsCount}/${cat.requests.length}',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: colors.onSurfaceVariant,
        ),
      ),
      onPressed: () {
        _menu.close();
        unawaited(
          widget.controller.selectBacklog(
            backlog.id,
            scope: widget.backlogScope,
          ),
        );
      },
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 260),
        child: Text(
          backlog.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: isSelected
              ? TextStyle(fontWeight: FontWeight.w700, color: colors.primary)
              : null,
        ),
      ),
    );
  }

  Widget _buildTrailingSegment(
    BuildContext context, {
    required _CrumbSegmentData data,
    required bool isLast,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final bg = data.isAccent
        ? colors.tertiaryContainer
        : (isLast
              ? colors.surfaceContainerHighest
              : colors.surfaceContainerHigh);
    final fg = data.isAccent
        ? colors.onTertiaryContainer
        : colors.onSurface;

    return ClipPath(
      clipper: _ChevronClipper(
        notchLeft: true,
        tipRight: !isLast,
        depth: _chevronDepth,
      ),
      child: Material(
        color: bg,
        child: InkWell(
          onTap: data.onTap,
          child: Container(
            height: _ribbonHeight,
            padding: EdgeInsets.only(
              left: _chevronDepth + 8,
              right: isLast ? 12 : _chevronDepth + 8,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 5,
              children: [
                if (data.icon != null)
                  Icon(data.icon, size: 14, color: fg),
                Text(
                  data.label,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: fg,
                    fontWeight: isLast ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CrumbSegmentData {
  const _CrumbSegmentData({
    required this.label,
    this.icon,
    this.onTap,
    this.isAccent = false,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool isAccent;
}

class _ChevronClipper extends CustomClipper<Path> {
  const _ChevronClipper({
    required this.notchLeft,
    required this.tipRight,
    required this.depth,
  });

  final bool notchLeft;
  final bool tipRight;
  final double depth;

  @override
  Path getClip(Size size) {
    final w = size.width;
    final h = size.height;
    final midY = h / 2;
    final path = Path();
    if (notchLeft) {
      path.moveTo(0, 0);
      path.lineTo(tipRight ? w - depth : w, 0);
      if (tipRight) {
        path.lineTo(w, midY);
        path.lineTo(w - depth, h);
      } else {
        path.lineTo(w, h);
      }
      path.lineTo(0, h);
      path.lineTo(depth, midY);
      path.close();
    } else {
      path.moveTo(0, 0);
      path.lineTo(tipRight ? w - depth : w, 0);
      if (tipRight) {
        path.lineTo(w, midY);
        path.lineTo(w - depth, h);
      } else {
        path.lineTo(w, h);
      }
      path.lineTo(0, h);
      path.close();
    }
    return path;
  }

  @override
  bool shouldReclip(covariant _ChevronClipper oldClipper) =>
      oldClipper.notchLeft != notchLeft ||
      oldClipper.tipRight != tipRight ||
      oldClipper.depth != depth;
}

/// Ouvre le dialogue de création ou d'édition des métadonnées d'un backlog.
Future<({String name, String description})?> showBacklogEditDialog(
  BuildContext context, {
  required RequestsBacklogScope scope,
  RequestsBacklogDescriptor? existing,
}) => showDialog<({String name, String description})>(
  context: context,
  builder: (_) => _BacklogEditDialog(scope: scope, existing: existing),
);

class _BacklogEditDialog extends StatefulWidget {
  const _BacklogEditDialog({required this.scope, this.existing});

  final RequestsBacklogScope scope;
  final RequestsBacklogDescriptor? existing;

  @override
  State<_BacklogEditDialog> createState() => _BacklogEditDialogState();
}

class _BacklogEditDialogState extends State<_BacklogEditDialog> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _descCtrl;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.existing?.name ?? '');
    _descCtrl = TextEditingController(text: widget.existing?.description ?? '');
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) return;
    Navigator.of(context).pop((name: name, description: _descCtrl.text.trim()));
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    return FormDialog(
      icon: Icons.drive_file_rename_outline_rounded,
      title: Text(
        isEdit
            ? 'Renommer / modifier le backlog ${widget.scope.shortLabel}'
            : 'Nouveau backlog ${widget.scope.shortLabel}',
      ),
      width: 488,
      required: {'Nom du backlog': _nameCtrl},
      content: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 12,
        children: [
          TextField(
            key: const ValueKey('backlog-edit-name-field'),
            controller: _nameCtrl,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Nom du backlog *',
              hintText: 'Ex. Sprint 14, Refonte Paiement, Dette Q3…',
              border: OutlineInputBorder(),
            ),
            onSubmitted: (_) => _submit(),
          ),
          TextField(
            key: const ValueKey('backlog-edit-description-field'),
            controller: _descCtrl,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Description / objectif (optionnel)',
              hintText: 'Périmètre, équipe ou jalon couvert par ce backlog…',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          key: const ValueKey('backlog-edit-submit-button'),
          onPressed: _submit,
          child: Text(isEdit ? 'Enregistrer' : 'Créer'),
        ),
      ],
    );
  }
}

/// Ouvre la fenêtre complète de gestion du cycle de vie des backlogs (création,
/// sélection, renommage/édition, archivage/restauration et suppression).
Future<void> showBacklogManagementDialog(
  BuildContext context, {
  required SpecForgeController controller,
  required RequestsBacklogScope scope,
}) => showDialog<void>(
  context: context,
  builder: (_) =>
      _BacklogManagementDialog(controller: controller, scope: scope),
);

class _BacklogManagementDialog extends StatefulWidget {
  const _BacklogManagementDialog({
    required this.controller,
    required this.scope,
  });

  final SpecForgeController controller;
  final RequestsBacklogScope scope;

  @override
  State<_BacklogManagementDialog> createState() =>
      _BacklogManagementDialogState();
}

class _BacklogManagementDialogState extends State<_BacklogManagementDialog> {
  RequestsBacklogStatus? _statusFilter;

  Future<void> _createBacklog() async {
    final res = await showBacklogEditDialog(context, scope: widget.scope);
    if (res == null || !mounted) return;
    await widget.controller.createBacklog(
      name: res.name,
      description: res.description,
      scope: widget.scope,
      select: true,
    );
  }

  Future<void> _editBacklog(RequestsBacklogDescriptor backlog) async {
    final res = await showBacklogEditDialog(
      context,
      scope: widget.scope,
      existing: backlog,
    );
    if (res == null || !mounted) return;
    await widget.controller.updateBacklogMetadata(
      backlogId: backlog.id,
      name: res.name,
      description: res.description,
      scope: widget.scope,
    );
  }

  Future<void> _confirmDelete(
    RequestsBacklogDescriptor backlog,
    int ticketsCount,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Supprimer ce backlog ?'),
        content: Text(
          ticketsCount > 0
              ? 'Voulez-vous supprimer définitivement le backlog « ${backlog.name} » et ses $ticketsCount ticket(s) ?'
              : 'Voulez-vous supprimer définitivement le backlog vide « ${backlog.name} » ?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            key: const ValueKey('backlog-delete-confirm-button'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await widget.controller.deleteBacklog(backlog.id, scope: widget.scope);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final registry = widget.controller.backlogRegistryFor(widget.scope);
        final activeId = registry.effectiveActiveBacklog.id;
        final activeCount = registry.activeBacklogs.length;
        final archivedCount = registry.archivedBacklogs.length;
        final displayed = switch (_statusFilter) {
          RequestsBacklogStatus.active => registry.activeBacklogs,
          RequestsBacklogStatus.archived => registry.archivedBacklogs,
          null => registry.backlogs,
        };

        return AlertDialog(
          key: const ValueKey('backlog-management-dialog'),
          title: Row(
            spacing: 10,
            children: [
              Icon(Icons.inbox_rounded, color: colors.primary),
              Expanded(
                child: Text(
                  'Gestion des backlogs ${widget.scope.shortLabel}',
                ),
              ),
              FilledButton.icon(
                key: const ValueKey('backlog-manage-create-button'),
                onPressed: _createBacklog,
                icon: const Icon(Icons.add_rounded, size: 17),
                label: const Text('Nouveau backlog'),
              ),
            ],
          ),
          content: SizedBox(
            width: 680,
            height: 440,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(
                      label: Text('Tous (${registry.backlogs.length})'),
                      selected: _statusFilter == null,
                      onSelected: (_) => setState(() => _statusFilter = null),
                    ),
                    ChoiceChip(
                      label: Text('Actifs ($activeCount)'),
                      selected: _statusFilter == RequestsBacklogStatus.active,
                      onSelected: (_) => setState(
                        () => _statusFilter = RequestsBacklogStatus.active,
                      ),
                    ),
                    ChoiceChip(
                      label: Text('Archivés ($archivedCount)'),
                      selected: _statusFilter == RequestsBacklogStatus.archived,
                      onSelected: (_) => setState(
                        () => _statusFilter = RequestsBacklogStatus.archived,
                      ),
                    ),
                  ],
                ),
                Expanded(
                  child: displayed.isEmpty
                      ? Center(
                          child: Text(
                            'Aucun backlog dans cette catégorie.',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        )
                      : ListView.separated(
                          itemCount: displayed.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final backlog = displayed[index];
                            final isCurrent = backlog.id == activeId;
                            final cat = widget.controller.catalogForBacklog(
                              widget.scope,
                              backlog.id,
                            );
                            final canArchive = registry.canArchive(backlog.id);
                            final canDelete = registry.canDelete(backlog.id);

                            return Card(
                              key: ValueKey('backlog-manage-item-${backlog.id}'),
                              elevation: 0,
                              color: isCurrent
                                  ? colors.primaryContainer.withValues(
                                      alpha: 0.28,
                                    )
                                  : SpecForgeGlass.fill(colors),
                              shape: RoundedRectangleBorder(
                                borderRadius: SpecForgeGlass.borderRadius,
                                side: BorderSide(
                                  color: isCurrent
                                      ? colors.primary
                                      : SpecForgeGlass.border(colors),
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  spacing: 12,
                                  children: [
                                    Icon(
                                      backlog.isArchived
                                          ? Icons.archive_outlined
                                          : Icons.inbox_rounded,
                                      color: backlog.isArchived
                                          ? colors.onSurfaceVariant
                                          : colors.primary,
                                    ),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        spacing: 4,
                                        children: [
                                          Wrap(
                                            spacing: 6,
                                            runSpacing: 4,
                                            crossAxisAlignment:
                                                WrapCrossAlignment.center,
                                            children: [
                                              Text(
                                                backlog.name,
                                                style: theme
                                                    .textTheme
                                                    .titleSmall
                                                    ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                              ),
                                              _StatusPill(
                                                label: backlog.status.label,
                                                color: backlog.isArchived
                                                    ? colors.outline
                                                    : SpecForgeGlass.tone(Colors.teal.shade700, colors),
                                              ),
                                              if (isCurrent)
                                                _StatusPill(
                                                  label: 'Sélectionné',
                                                  color: colors.primary,
                                                ),
                                              Text(
                                                '${cat.openRequestsCount} ouverte(s) / ${cat.requests.length} ticket(s)',
                                                style: theme
                                                    .textTheme
                                                    .labelSmall
                                                    ?.copyWith(
                                                      color: colors
                                                          .onSurfaceVariant,
                                                    ),
                                              ),
                                            ],
                                          ),
                                          if (backlog.description.isNotEmpty)
                                            Text(
                                              backlog.description,
                                              style: theme.textTheme.bodySmall
                                                  ?.copyWith(
                                                    color:
                                                        colors.onSurfaceVariant,
                                                  ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    Wrap(
                                      spacing: 4,
                                      children: [
                                        if (!isCurrent)
                                          TextButton(
                                            key: ValueKey(
                                              'backlog-open-${backlog.id}',
                                            ),
                                            onPressed: () {
                                              unawaited(
                                                widget.controller.selectBacklog(
                                                  backlog.id,
                                                  scope: widget.scope,
                                                ),
                                              );
                                              Navigator.of(context).pop();
                                            },
                                            child: const Text('Ouvrir'),
                                          ),
                                        IconButton(
                                          key: ValueKey(
                                            'backlog-edit-${backlog.id}',
                                          ),
                                          tooltip: 'Renommer / modifier',
                                          icon: const Icon(
                                            Icons.edit_outlined,
                                            size: 18,
                                          ),
                                          onPressed: () =>
                                              _editBacklog(backlog),
                                        ),
                                        if (backlog.isActive)
                                          IconButton(
                                            key: ValueKey(
                                              'backlog-archive-${backlog.id}',
                                            ),
                                            tooltip: canArchive
                                                ? 'Archiver ce backlog'
                                                : 'Impossible d’archiver le dernier backlog actif',
                                            icon: const Icon(
                                              Icons.archive_outlined,
                                              size: 18,
                                            ),
                                            onPressed: canArchive
                                                ? () => unawaited(
                                                    widget.controller
                                                        .archiveBacklog(
                                                          backlog.id,
                                                          scope: widget.scope,
                                                        ),
                                                  )
                                                : null,
                                          )
                                        else
                                          IconButton(
                                            key: ValueKey(
                                              'backlog-restore-${backlog.id}',
                                            ),
                                            tooltip: 'Restaurer ce backlog',
                                            icon: const Icon(
                                              Icons.unarchive_outlined,
                                              size: 18,
                                            ),
                                            onPressed: () => unawaited(
                                              widget.controller.restoreBacklog(
                                                backlog.id,
                                                scope: widget.scope,
                                              ),
                                            ),
                                          ),
                                        IconButton(
                                          key: ValueKey(
                                            'backlog-delete-${backlog.id}',
                                          ),
                                          tooltip: canDelete
                                              ? 'Supprimer définitivement'
                                              : 'Impossible de supprimer le dernier backlog actif',
                                          icon: Icon(
                                            Icons.delete_outline,
                                            size: 18,
                                            color: canDelete
                                                ? colors.error
                                                : null,
                                          ),
                                          onPressed: canDelete
                                              ? () => _confirmDelete(
                                                  backlog,
                                                  cat.requests.length,
                                                )
                                              : null,
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Fermer'),
            ),
          ],
        );
      },
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// Ouvre le dialogue permettant de choisir le backlog cible vers lequel
/// déplacer le ticket [request].
Future<String?> showMoveRequestBacklogDialog(
  BuildContext context, {
  required RunRequest request,
  required List<RequestsBacklogDescriptor> targetBacklogs,
}) => showDialog<String>(
  context: context,
  builder: (dialogContext) => AlertDialog(
    key: const ValueKey('move-request-backlog-dialog'),
    title: Text('Déplacer ${request.code} vers un autre backlog'),
    content: SizedBox(
      width: 420,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          Text(
            'Choisissez le backlog de destination pour « ${request.title} » :',
            style: Theme.of(dialogContext).textTheme.bodySmall,
          ),
          const SizedBox(height: 4),
          for (final backlog in targetBacklogs)
            ListTile(
              key: ValueKey('move-target-backlog-${backlog.id}'),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: BorderSide(
                  color: Theme.of(dialogContext).colorScheme.outlineVariant,
                ),
              ),
              leading: const Icon(Icons.inbox_rounded),
              title: Text(backlog.name),
              subtitle: backlog.description.isNotEmpty
                  ? Text(
                      backlog.description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    )
                  : null,
              onTap: () => Navigator.of(dialogContext).pop(backlog.id),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(dialogContext).pop(),
        child: const Text('Annuler'),
      ),
    ],
  ),
);
