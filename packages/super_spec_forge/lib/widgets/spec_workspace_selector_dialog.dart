/// Boîte de dialogue de sélection et création de dossier Workspace Git ([SpecWorkspaceSelectorDialog]).
library;

import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../services/spec_forge_controller.dart';
import '../services/spec_storage_slug.dart';
import '../services/spec_workspace_store.dart';
import 'feature_closure_view.dart' show formatClosureDate;
import 'wizard_dialog_widgets.dart';

/// Formulaire déplié sous les deux grandes cartes.
enum _WorkspaceForm { openPath, create }

/// Signature injectable permettant d'ouvrir un dossier dans l'explorateur de
/// fichiers du système d'exploitation.
typedef DirectoryExplorerLauncher = Future<void> Function(String directoryPath);

/// Ouvre [directoryPath] dans l'explorateur de fichiers natif du système
/// d'exploitation (Explorateur Windows, Finder macOS ou gestionnaire XDG Linux).
Future<void> openDirectoryInOsFileExplorer(String directoryPath) async {
  final trimmed = directoryPath.trim();
  if (trimmed.isEmpty) {
    throw const FileSystemException('Chemin de dossier vide.');
  }
  final directory = Directory(trimmed);
  if (!await directory.exists()) {
    throw FileSystemException('Dossier introuvable.', trimmed);
  }
  var resolvedPath = directory.absolute.path;
  if (Platform.isWindows) {
    resolvedPath = resolvedPath.replaceAll('/', r'\');
    await Process.start('explorer.exe', <String>[
      resolvedPath,
    ], mode: ProcessStartMode.detached);
    return;
  }
  if (Platform.isMacOS) {
    await Process.start('open', <String>[
      resolvedPath,
    ], mode: ProcessStartMode.detached);
    return;
  }
  if (Platform.isLinux) {
    await Process.start('xdg-open', <String>[
      resolvedPath,
    ], mode: ProcessStartMode.detached);
    return;
  }
  throw UnsupportedError(
    'Ouverture dans l’explorateur non prise en charge sur cette plateforme.',
  );
}

/// Dialogue permettant de basculer vers un autre dossier Workspace Git
/// ou d'en initialiser un nouveau.
class SpecWorkspaceSelectorDialog extends StatefulWidget {
  /// Crée le dialogue connecté au [controller].
  const SpecWorkspaceSelectorDialog({
    required this.controller,
    this.pickDirectory,
    this.openInFileExplorer,
    super.key,
  });

  /// Contrôleur principal gérant le workspace actif.
  final SpecForgeController controller;

  /// Sélecteur de dossier injectable (Windows natif par défaut si `null`).
  final DirectoryPickerCallback? pickDirectory;

  /// Lanceur injectable de l'explorateur de fichiers OS (natif par défaut).
  final DirectoryExplorerLauncher? openInFileExplorer;

  /// Ouvre le dialogue modal et retourne `true` si le workspace a changé.
  static Future<bool> show(
    BuildContext context, {
    required SpecForgeController controller,
    DirectoryPickerCallback? pickDirectory,
    DirectoryExplorerLauncher? openInFileExplorer,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => SpecWorkspaceSelectorDialog(
        controller: controller,
        pickDirectory: pickDirectory,
        openInFileExplorer: openInFileExplorer,
      ),
    );
    return result == true;
  }

  @override
  State<SpecWorkspaceSelectorDialog> createState() =>
      _SpecWorkspaceSelectorDialogState();
}

class _SpecWorkspaceSelectorDialogState
    extends State<SpecWorkspaceSelectorDialog> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    void close() => Navigator.of(context).pop(false);
    return WizardDialog(
      key: const ValueKey('workspace-selector-dialog'),
      icon: Icons.folder_copy_rounded,
      title: 'Où travaillez-vous ?',
      subtitle: 'Un workspace réunit vos projets dans un dossier Git',
      maxWidth: 920,
      fillHeight: false,
      onClose: _busy ? null : close,
      bodyBuilder: (context, _) => SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: SpecWorkspaceSelectorContent(
          controller: widget.controller,
          pickDirectory: widget.pickDirectory,
          openInFileExplorer: widget.openInFileExplorer,
          onBusyChanged: (busy) {
            if (mounted && _busy != busy) {
              setState(() => _busy = busy);
            }
          },
          onWorkspaceChanged: () {
            if (mounted) {
              Navigator.of(context).pop(true);
            }
          },
        ),
      ),
      footer: WizardFooter(
        message: _busy
            ? 'Ouverture du workspace…'
            : 'Changer de workspace ne déplace ni ne supprime aucun fichier.',
        actions: [
          TextButton(
            onPressed: _busy ? null : close,
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
  }
}

/// Contenu réutilisable permettant de basculer vers un autre dossier Workspace
/// Git ou d'en initialiser un nouveau (utilisé dans [SpecWorkspaceSelectorDialog]
/// et dans la rubrique Workspace de `SpecForgeSettingsDialog`).
class SpecWorkspaceSelectorContent extends StatefulWidget {
  /// Crée le panneau de sélection de workspace connecté au [controller].
  const SpecWorkspaceSelectorContent({
    required this.controller,
    this.pickDirectory,
    this.openInFileExplorer,
    this.onWorkspaceChanged,
    this.onBusyChanged,
    super.key,
  });

  /// Contrôleur principal gérant le workspace actif.
  final SpecForgeController controller;

  /// Sélecteur de dossier injectable (Windows natif par défaut si `null`).
  final DirectoryPickerCallback? pickDirectory;

  /// Lanceur injectable de l'explorateur de fichiers OS (natif par défaut).
  final DirectoryExplorerLauncher? openInFileExplorer;

  /// Callback appelé après un changement ou une création réussie de workspace.
  final VoidCallback? onWorkspaceChanged;

  /// Callback optionnel notifié lorsque l'état occupé évolue.
  final ValueChanged<bool>? onBusyChanged;

  @override
  State<SpecWorkspaceSelectorContent> createState() =>
      _SpecWorkspaceSelectorContentState();
}

class _SpecWorkspaceSelectorContentState
    extends State<SpecWorkspaceSelectorContent> {
  _WorkspaceForm? _form;
  bool _busy = false;
  String? _error;

  /// Dossier non vide que l'utilisateur peut transformer en workspace.
  Directory? _pendingInitDirectory;

  late final TextEditingController _openPathController;
  late final TextEditingController _createNameController;
  late final TextEditingController _createPathController;
  bool _createPathManuallyEdited = false;

  /// Chemins des workspaces récents dont le dossier n'existe plus sur disque.
  Set<String> _missingRecentPaths = const <String>{};

  @override
  void initState() {
    super.initState();
    final currentPath = widget.controller.workspaceDirectory.path;
    _openPathController = TextEditingController(text: currentPath);
    _createNameController = TextEditingController(text: 'Mes spécifications');
    final parentPath = Directory(currentPath).parent.path;
    _createPathController = TextEditingController(
      text: '$parentPath${Platform.pathSeparator}mes-specifications',
    );
    _refreshMissingRecents();
  }

  Future<void> _refreshMissingRecents() async {
    final entries = widget.controller.recentWorkspaces;
    final exists = await Future.wait(
      entries.map((e) => Directory(e.path).exists()),
    );
    final missing = <String>{
      for (var i = 0; i < entries.length; i++)
        if (!exists[i]) entries[i].path,
    };
    if (mounted) setState(() => _missingRecentPaths = missing);
  }

  /// Demande confirmation du retrait de [entry]. Retourne `null` si annulé,
  /// sinon `true` si le dossier doit aussi être supprimé du disque.
  Future<bool?> _confirmRemoveRecent(
    SpecWorkspaceEntry entry, {
    required bool isMissing,
  }) {
    var deleteDirectory = false;
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          final colors = Theme.of(dialogContext).colorScheme;
          return AlertDialog(
            key: const ValueKey('workspace-remove-confirm-dialog'),
            title: const Text('Retirer ce workspace ?'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('« ${entry.name} » sera retiré de la liste des récents.'),
                const SizedBox(height: 4),
                Text(
                  entry.path,
                  style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontFamily: 'monospace',
                    fontSize: 12,
                  ),
                ),
                if (!isMissing) ...[
                  const SizedBox(height: 12),
                  CheckboxListTile(
                    key: const ValueKey('workspace-remove-delete-dir-checkbox'),
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: deleteDirectory,
                    onChanged: (v) =>
                        setDialogState(() => deleteDirectory = v ?? false),
                    title: const Text('Supprimer aussi le dossier'),
                    subtitle: deleteDirectory
                        ? Text(
                            'Le dossier et tout son contenu (projets, '
                            'historique Git…) seront définitivement supprimés.',
                            style: TextStyle(color: colors.error),
                          )
                        : null,
                  ),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Annuler'),
              ),
              FilledButton(
                key: const ValueKey('workspace-remove-confirm-btn'),
                style: deleteDirectory
                    ? FilledButton.styleFrom(
                        backgroundColor: colors.error,
                        foregroundColor: colors.onError,
                      )
                    : null,
                onPressed: () =>
                    Navigator.of(dialogContext).pop(deleteDirectory),
                child: Text(deleteDirectory ? 'Supprimer' : 'Retirer'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _removeRecent(
    SpecWorkspaceEntry entry, {
    required bool isMissing,
  }) async {
    if (_busy) return;
    final deleteDirectory = await _confirmRemoveRecent(
      entry,
      isMissing: isMissing,
    );
    if (deleteDirectory == null || !mounted) return;
    setState(() {
      _setBusy(true);
      _error = null;
      _pendingInitDirectory = null;
    });
    try {
      await widget.controller.removeRecentWorkspace(
        entry.path,
        deleteDirectory: deleteDirectory,
      );
    } catch (err) {
      if (mounted) setState(() => _error = err.toString());
    } finally {
      if (mounted) setState(() => _setBusy(false));
    }
    await _refreshMissingRecents();
  }

  Future<void> _removeMissingRecents() async {
    if (_busy) return;
    final count = _missingRecentPaths.length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Retirer les dossiers introuvables ?'),
        content: Text(
          '$count workspace${count > 1 ? 's' : ''} introuvable'
          '${count > 1 ? 's' : ''} sera retiré de la liste des récents.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            key: const ValueKey('workspace-remove-missing-confirm-btn'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Retirer'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _setBusy(true);
      _error = null;
      _pendingInitDirectory = null;
    });
    try {
      await widget.controller.removeMissingRecentWorkspaces();
    } catch (err) {
      if (mounted) setState(() => _error = err.toString());
    } finally {
      if (mounted) setState(() => _setBusy(false));
    }
    await _refreshMissingRecents();
  }

  @override
  void dispose() {
    _openPathController.dispose();
    _createNameController.dispose();
    _createPathController.dispose();
    super.dispose();
  }

  Future<void> _browseFor(TextEditingController target) async {
    final picker =
        widget.pickDirectory ?? ApplicationSelectorDialog.pickDirectoryNative;
    final initial = target.text.trim().isNotEmpty
        ? target.text.trim()
        : widget.controller.workspaceDirectory.path;
    final picked = await picker(initial);
    if (!mounted || picked == null || picked.trim().isEmpty) return;
    setState(() {
      target.text = picked.trim();
      if (identical(target, _createPathController)) {
        _createPathManuallyEdited = true;
      }
      _error = null;
      _pendingInitDirectory = null;
    });
  }

  void _setBusy(bool value) {
    _busy = value;
    widget.onBusyChanged?.call(value);
  }

  Future<void> _openDirectory(
    Directory dir, {
    bool initializeNonEmpty = false,
  }) async {
    if (_busy) return;
    setState(() {
      _setBusy(true);
      _error = null;
      _pendingInitDirectory = null;
    });
    try {
      await widget.controller.switchWorkspace(
        dir,
        initializeNonEmpty: initializeNonEmpty,
      );
      if (mounted) {
        widget.onWorkspaceChanged?.call();
      }
    } on NonEmptyNonWorkspaceException catch (err) {
      if (mounted) {
        setState(() {
          _error = err.message;
          _pendingInitDirectory = dir;
        });
      }
    } catch (err) {
      if (mounted) {
        setState(() => _error = err.toString());
      }
    } finally {
      if (mounted) {
        setState(() => _setBusy(false));
      }
    }
  }

  Future<void> _createWorkspace() async {
    if (_busy) return;
    final name = _createNameController.text.trim();
    final path = _createPathController.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Le nom du workspace est requis.');
      return;
    }
    if (path.isEmpty) {
      setState(() => _error = 'Le dossier de destination est requis.');
      return;
    }
    setState(() {
      _setBusy(true);
      _error = null;
    });
    try {
      await widget.controller.createWorkspace(Directory(path), name: name);
      if (mounted) {
        widget.onWorkspaceChanged?.call();
      }
    } catch (err) {
      if (mounted) {
        setState(() => _error = err.toString());
      }
    } finally {
      if (mounted) {
        setState(() => _setBusy(false));
      }
    }
  }

  void _onCreateNameChanged(String value) {
    if (_createPathManuallyEdited) return;
    final currentPath = widget.controller.workspaceDirectory.path;
    final parentPath = Directory(currentPath).parent.path;
    final slug = SpecStorageSlug.slugify(value, fallback: 'spec-workspace');
    _createPathController.text = '$parentPath${Platform.pathSeparator}$slug';
  }

  Future<void> _openInOsFileExplorer(String path) async {
    if (_busy) return;
    final trimmed = path.trim();
    if (trimmed.isEmpty) {
      setState(() => _error = 'Aucun dossier à ouvrir dans l’explorateur.');
      return;
    }
    setState(() {
      _error = null;
      _pendingInitDirectory = null;
    });
    final launcher = widget.openInFileExplorer ?? openDirectoryInOsFileExplorer;
    try {
      await launcher(trimmed);
    } catch (err) {
      if (mounted) {
        setState(
          () => _error =
              'Impossible d’ouvrir le dossier dans l’explorateur : $err',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final currentPath = widget.controller.workspaceDirectory.path;
    // L'index d'origine identifie chaque carte ; le dossier actif est au-dessus.
    final others = [
      for (final (index, entry) in widget.controller.recentWorkspaces.indexed)
        if (entry.path.toLowerCase() != currentPath.toLowerCase())
          (index, entry),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildCurrent(context, currentPath),
        const SizedBox(height: 14),
        WizardCardGrid(
          minCardWidth: 260,
          children: [
            _ChoiceCard(
              key: const ValueKey('workspace-choice-open'),
              icon: Icons.folder_open_rounded,
              title: 'Ouvrir un dossier',
              message: 'Un workspace ou un dépôt Git déjà sur ce poste',
              isSelected: _form == _WorkspaceForm.openPath,
              onTap: _busy ? null : () => _toggleForm(_WorkspaceForm.openPath),
            ),
            _ChoiceCard(
              key: const ValueKey('workspace-choice-create'),
              icon: Icons.create_new_folder_rounded,
              title: 'Nouveau',
              message: 'Un dossier vierge pour de nouveaux projets',
              isSelected: _form == _WorkspaceForm.create,
              onTap: _busy ? null : () => _toggleForm(_WorkspaceForm.create),
            ),
          ],
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 180),
          alignment: Alignment.topCenter,
          child: switch (_form) {
            null => const SizedBox(width: double.infinity),
            final form => Padding(
              padding: const EdgeInsets.only(top: 14),
              child: form == _WorkspaceForm.openPath
                  ? _buildOpenForm()
                  : _buildCreateForm(),
            ),
          },
        ),
        if (_error != null) ...[
          const SizedBox(height: 14),
          _buildError(context, _error!),
        ],
        const SizedBox(height: 22),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          children: [
            Text(
              others.isEmpty
                  ? 'Workspaces récents'
                  : 'Workspaces récents (${others.length})',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            if (_missingRecentPaths.isNotEmpty)
              TextButton.icon(
                key: const ValueKey('workspace-remove-missing-btn'),
                onPressed: _busy ? null : _removeMissingRecents,
                icon: const Icon(Icons.cleaning_services_rounded, size: 16),
                label: Text(
                  'Retirer les introuvables (${_missingRecentPaths.length})',
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        if (others.isEmpty)
          Text(
            'Les autres workspaces que vous ouvrirez apparaîtront ici.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          )
        else
          WizardCardGrid(
            minCardWidth: 380,
            children: [
              for (final (index, entry) in others)
                _buildRecent(context, index, entry),
            ],
          ),
      ],
    );
  }

  void _toggleForm(_WorkspaceForm form) => setState(() {
    _form = _form == form ? null : form;
    _error = null;
    _pendingInitDirectory = null;
  });

  Widget _buildCurrent(BuildContext context, String path) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.primaryContainer.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.primary, width: 1.5),
      ),
      child: Row(
        children: [
          WizardIconBadge(
            icon: Icons.folder_special_rounded,
            background: colors.primary,
            foreground: colors.onPrimary,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Vous êtes ici',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  widget.controller.workspaceMetadata?.name ??
                      'Workspace actif',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SelectableText(
                  path,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          IconButton(
            key: const ValueKey('workspace-open-in-explorer-btn'),
            tooltip: 'Afficher dans l’explorateur de fichiers',
            onPressed: _busy ? null : () => _openInOsFileExplorer(path),
            icon: const Icon(Icons.open_in_new_rounded, size: 20),
          ),
        ],
      ),
    );
  }

  Widget _buildRecent(
    BuildContext context,
    int index,
    SpecWorkspaceEntry entry,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isMissing = _missingRecentPaths.contains(entry.path);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: colors.onSurfaceVariant,
    );
    return WizardCard(
      key: ValueKey('workspace-recent-tile-$index'),
      onTap: _busy || isMissing
          ? null
          : () => _openDirectory(Directory(entry.path)),
      child: Row(
        children: [
          WizardIconBadge(
            icon: isMissing ? Icons.folder_off_rounded : Icons.folder_rounded,
            background: isMissing
                ? colors.errorContainer
                : colors.secondaryContainer,
            foreground: isMissing
                ? colors.onErrorContainer
                : colors.onSecondaryContainer,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: isMissing ? colors.onSurfaceVariant : null,
                  ),
                ),
                Tooltip(
                  message: entry.path,
                  child: Text(
                    entry.path,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: muted,
                  ),
                ),
                Text(
                  isMissing
                      ? 'Dossier introuvable'
                      : 'Ouvert le ${formatClosureDate(entry.lastOpenedAt)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: isMissing
                      ? muted?.copyWith(color: colors.error)
                      : muted,
                ),
              ],
            ),
          ),
          if (!isMissing)
            IconButton(
              key: ValueKey('workspace-recent-explorer-btn-$index'),
              tooltip: 'Afficher dans l’explorateur de fichiers',
              visualDensity: VisualDensity.compact,
              iconSize: 18,
              onPressed: _busy ? null : () => _openInOsFileExplorer(entry.path),
              icon: const Icon(Icons.open_in_new_rounded),
            ),
          IconButton(
            key: ValueKey('workspace-recent-remove-btn-$index'),
            tooltip: 'Retirer de la liste…',
            visualDensity: VisualDensity.compact,
            iconSize: 18,
            onPressed: _busy
                ? null
                : () => _removeRecent(entry, isMissing: isMissing),
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
    );
  }

  Widget _buildPathField({
    required Key fieldKey,
    required Key browseKey,
    required TextEditingController controller,
    required String label,
    ValueChanged<String>? onChanged,
  }) => TextField(
    key: fieldKey,
    controller: controller,
    enabled: !_busy,
    onChanged: onChanged,
    decoration: InputDecoration(
      labelText: label,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      suffixIcon: Padding(
        padding: const EdgeInsets.only(right: 6),
        child: TextButton.icon(
          key: browseKey,
          onPressed: _busy ? null : () => _browseFor(controller),
          icon: const Icon(Icons.folder_open_rounded, size: 16),
          label: const Text('Parcourir…'),
        ),
      ),
    ),
  );

  Widget _buildOpenForm() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 12,
    children: [
      _buildPathField(
        fieldKey: const ValueKey('workspace-open-path-field'),
        browseKey: const ValueKey('workspace-open-browse-btn'),
        controller: _openPathController,
        label: 'Dossier à ouvrir',
      ),
      Align(
        alignment: Alignment.centerRight,
        child: FilledButton.icon(
          key: const ValueKey('workspace-open-submit-btn'),
          onPressed: _busy ? null : _openTypedPath,
          iconAlignment: IconAlignment.end,
          icon: const Icon(Icons.arrow_forward_rounded, size: 18),
          label: const Text('Ouvrir ce dossier'),
        ),
      ),
    ],
  );

  void _openTypedPath() {
    final raw = _openPathController.text.trim();
    if (raw.isEmpty) {
      setState(() => _error = 'Indiquez un chemin de dossier.');
      return;
    }
    _openDirectory(Directory(raw));
  }

  Widget _buildCreateForm() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 12,
    children: [
      TextField(
        key: const ValueKey('workspace-create-name-field'),
        controller: _createNameController,
        enabled: !_busy,
        onChanged: _onCreateNameChanged,
        decoration: InputDecoration(
          labelText: 'Nom du workspace',
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      _buildPathField(
        fieldKey: const ValueKey('workspace-create-path-field'),
        browseKey: const ValueKey('workspace-create-browse-btn'),
        controller: _createPathController,
        label: 'Dossier cible (créé si inexistant)',
        onChanged: (_) => _createPathManuallyEdited = true,
      ),
      Align(
        alignment: Alignment.centerRight,
        child: FilledButton.icon(
          key: const ValueKey('workspace-create-submit-btn'),
          onPressed: _busy ? null : _createWorkspace,
          iconAlignment: IconAlignment.end,
          icon: const Icon(Icons.arrow_forward_rounded, size: 18),
          label: const Text('Créer et ouvrir'),
        ),
      ),
    ],
  );

  Widget _buildError(BuildContext context, String error) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final pending = _pendingInitDirectory;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.errorContainer,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Row(
            spacing: 10,
            children: [
              Icon(
                Icons.error_outline_rounded,
                size: 18,
                color: colors.onErrorContainer,
              ),
              Expanded(
                child: Text(
                  error,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onErrorContainer,
                  ),
                ),
              ),
            ],
          ),
          if (pending != null)
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.tonal(
                key: const ValueKey('workspace-confirm-init-nonempty'),
                onPressed: _busy
                    ? null
                    : () => _openDirectory(pending, initializeNonEmpty: true),
                child: const Text('Initialiser un workspace ici'),
              ),
            ),
        ],
      ),
    );
  }
}

/// Grande carte qui déplie un formulaire.
class _ChoiceCard extends StatelessWidget {
  const _ChoiceCard({
    required this.icon,
    required this.title,
    required this.message,
    required this.isSelected,
    required this.onTap,
    super.key,
  });

  final IconData icon;
  final String title;
  final String message;
  final bool isSelected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Semantics(
      button: true,
      expanded: isSelected,
      child: WizardCard(
        isSelected: isSelected,
        onTap: onTap,
        child: Row(
          children: [
            WizardIconBadge(
              icon: icon,
              background: isSelected
                  ? colors.primary
                  : colors.secondaryContainer,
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
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    message,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            AnimatedRotation(
              turns: isSelected ? 0.5 : 0,
              duration: const Duration(milliseconds: 180),
              child: Icon(
                Icons.expand_more_rounded,
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
