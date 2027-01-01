/// Boîte de dialogue de sélection et création de dossier Workspace Git ([SpecWorkspaceSelectorDialog]).
library;

import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../services/spec_forge_controller.dart';
import '../services/spec_storage_slug.dart';
import '../services/spec_workspace_store.dart';

enum _WorkspaceDialogMode { recent, openPath, create }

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
    final colors = Theme.of(context).colorScheme;
    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.folder_copy_rounded, color: colors.primary),
          const SizedBox(width: 10),
          const Expanded(child: Text('Dossier Workspace (dépôt Git)')),
        ],
      ),
      content: SizedBox(
        width: double.maxFinite,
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
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('Fermer'),
        ),
      ],
    );
  }
}

/// Contenu réutilisable permettant de basculer vers un autre dossier Workspace
/// Git ou d'en initialiser un nouveau (utilisé dans [SpecWorkspaceSelectorDialog]
/// et dans l'onglet Workspace de `SpecForgeSettingsDialog`).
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
  _WorkspaceDialogMode _mode = _WorkspaceDialogMode.recent;
  bool _busy = false;
  String? _error;
  bool _pendingNonEmptyConfirm = false;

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
    if (widget.controller.recentWorkspaces.isEmpty) {
      _mode = _WorkspaceDialogMode.openPath;
    }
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
      _pendingNonEmptyConfirm = false;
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
      _pendingNonEmptyConfirm = false;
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
      _pendingNonEmptyConfirm = false;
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
      _pendingNonEmptyConfirm = false;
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
          _pendingNonEmptyConfirm = true;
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
      _pendingNonEmptyConfirm = false;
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
    final colors = theme.colorScheme;
    final currentDir = widget.controller.workspaceDirectory;
    final currentName =
        widget.controller.workspaceMetadata?.name ?? 'Workspace actif';
    final recents = widget.controller.recentWorkspaces;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Dossier actif : $currentName',
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Tooltip(
                    message: 'Ouvrir ce dossier dans l’explorateur de fichiers',
                    child: OutlinedButton.icon(
                      key: const ValueKey('workspace-open-in-explorer-btn'),
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: _busy
                          ? null
                          : () => _openInOsFileExplorer(currentDir.path),
                      icon: const Icon(Icons.open_in_new_rounded, size: 15),
                      label: const Text('Ouvrir dans l’explorateur'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              SelectableText(
                currentDir.path,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  fontFamily: 'monospace',
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Contient workspace.json, .gitignore, glossary/, dictionary/ et projects/<slug>/.',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        SegmentedButton<_WorkspaceDialogMode>(
          segments: const [
            ButtonSegment(
              value: _WorkspaceDialogMode.recent,
              icon: Icon(Icons.history_rounded, size: 16),
              label: Text('Récents'),
            ),
            ButtonSegment(
              value: _WorkspaceDialogMode.openPath,
              icon: Icon(Icons.folder_open_rounded, size: 16),
              label: Text('Ouvrir un dossier'),
            ),
            ButtonSegment(
              value: _WorkspaceDialogMode.create,
              icon: Icon(Icons.create_new_folder_outlined, size: 16),
              label: Text('Nouveau'),
            ),
          ],
          selected: {_mode},
          onSelectionChanged: _busy
              ? null
              : (selection) => setState(() {
                  _mode = selection.first;
                  _error = null;
                  _pendingNonEmptyConfirm = false;
                }),
        ),
        const SizedBox(height: 14),
        if (_mode == _WorkspaceDialogMode.recent) ...[
          if (recents.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Text(
                'Aucun autre workspace récent mémorisé.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            )
          else ...[
            if (_missingRecentPaths.isNotEmpty)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  key: const ValueKey('workspace-remove-missing-btn'),
                  onPressed: _busy ? null : _removeMissingRecents,
                  icon: const Icon(Icons.cleaning_services_rounded, size: 16),
                  label: Text(
                    'Retirer les dossiers introuvables '
                    '(${_missingRecentPaths.length})',
                  ),
                ),
              ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 240),
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: recents.length,
                itemBuilder: (context, index) {
                  final entry = recents[index];
                  final isCurrent =
                      entry.path.toLowerCase() == currentDir.path.toLowerCase();
                  final isMissing =
                      !isCurrent && _missingRecentPaths.contains(entry.path);
                  return ListTile(
                    key: ValueKey('workspace-recent-tile-$index'),
                    dense: true,
                    leading: Icon(
                      isCurrent
                          ? Icons.check_circle_rounded
                          : isMissing
                          ? Icons.folder_off_rounded
                          : Icons.folder_rounded,
                      color: isCurrent
                          ? colors.primary
                          : isMissing
                          ? colors.error
                          : null,
                    ),
                    title: Text(
                      entry.name,
                      style: isMissing
                          ? TextStyle(color: colors.onSurfaceVariant)
                          : null,
                    ),
                    subtitle: Text(
                      isMissing
                          ? 'Dossier introuvable · ${entry.path}'
                          : entry.path,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: isMissing ? TextStyle(color: colors.error) : null,
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!isMissing)
                          IconButton(
                            key: ValueKey(
                              'workspace-recent-explorer-btn-$index',
                            ),
                            tooltip: 'Ouvrir dans l’explorateur de fichiers',
                            visualDensity: VisualDensity.compact,
                            iconSize: 18,
                            onPressed: _busy
                                ? null
                                : () => _openInOsFileExplorer(entry.path),
                            icon: const Icon(Icons.open_in_new_rounded),
                          ),
                        if (!isCurrent)
                          IconButton(
                            key: ValueKey('workspace-recent-remove-btn-$index'),
                            tooltip: 'Retirer de la liste…',
                            visualDensity: VisualDensity.compact,
                            iconSize: 18,
                            onPressed: _busy
                                ? null
                                : () => _removeRecent(
                                    entry,
                                    isMissing: isMissing,
                                  ),
                            icon: const Icon(Icons.close_rounded),
                          ),
                        const SizedBox(width: 4),
                        if (isCurrent)
                          const Chip(label: Text('Actif'))
                        else if (!isMissing)
                          TextButton(
                            onPressed: _busy
                                ? null
                                : () => _openDirectory(Directory(entry.path)),
                            child: const Text('Ouvrir'),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ] else if (_mode == _WorkspaceDialogMode.openPath) ...[
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('workspace-open-path-field'),
                  controller: _openPathController,
                  enabled: !_busy,
                  decoration: const InputDecoration(
                    labelText: 'Chemin du dossier workspace ou dépôt Git',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                key: const ValueKey('workspace-open-browse-btn'),
                onPressed: _busy ? null : () => _browseFor(_openPathController),
                icon: const Icon(Icons.folder_open_rounded, size: 16),
                label: const Text('Parcourir…'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              key: const ValueKey('workspace-open-submit-btn'),
              onPressed: _busy
                  ? null
                  : () {
                      final raw = _openPathController.text.trim();
                      if (raw.isEmpty) {
                        setState(
                          () => _error = 'Indiquez un chemin de dossier.',
                        );
                        return;
                      }
                      _openDirectory(Directory(raw));
                    },
              icon: const Icon(Icons.login_rounded, size: 16),
              label: const Text('Ouvrir ce dossier'),
            ),
          ),
        ] else ...[
          TextField(
            key: const ValueKey('workspace-create-name-field'),
            controller: _createNameController,
            enabled: !_busy,
            onChanged: _onCreateNameChanged,
            decoration: const InputDecoration(
              labelText: 'Nom du workspace',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('workspace-create-path-field'),
                  controller: _createPathController,
                  enabled: !_busy,
                  onChanged: (_) => _createPathManuallyEdited = true,
                  decoration: const InputDecoration(
                    labelText: 'Dossier cible (créé si inexistant)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                key: const ValueKey('workspace-create-browse-btn'),
                onPressed: _busy
                    ? null
                    : () => _browseFor(_createPathController),
                icon: const Icon(Icons.folder_open_rounded, size: 16),
                label: const Text('Parcourir…'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              key: const ValueKey('workspace-create-submit-btn'),
              onPressed: _busy ? null : _createWorkspace,
              icon: const Icon(Icons.create_new_folder_rounded, size: 16),
              label: const Text('Créer et ouvrir'),
            ),
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: colors.errorContainer,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _error!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onErrorContainer,
                  ),
                ),
                if (_pendingNonEmptyConfirm) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton.tonal(
                      key: const ValueKey('workspace-confirm-init-nonempty'),
                      onPressed: _busy
                          ? null
                          : () => _openDirectory(
                              Directory(_openPathController.text.trim()),
                              initializeNonEmpty: true,
                            ),
                      child: const Text('Initialiser un workspace ici'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}
