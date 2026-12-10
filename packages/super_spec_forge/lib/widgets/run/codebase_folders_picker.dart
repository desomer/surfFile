/// Sélecteur réutilisable de dossiers de code source locaux (lecture seule)
/// rattachés à un ticket et/ou aux services SI de son périmètre
/// ([CodebaseFoldersPicker]).
///
/// Tous les chemins sont persistés localement sur la machine dans
/// `<workspace>/.local/codebase_links.json` (ignoré par Git).
library;

import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../../models/domain_catalog.dart';
import '../../models/run/codebase_source_root.dart';
import '../../models/run/run_request.dart';
import '../../services/local_codebase_links_store.dart';

/// Panneau de gestion des dossiers de code source locaux consultables en
/// lecture seule par les agents techniques Three Amigos.
class CodebaseFoldersPicker extends StatelessWidget {
  /// Crée le sélecteur de dossiers de code source.
  const CodebaseFoldersPicker({
    required this.request,
    required this.domainCatalog,
    required this.localLinks,
    required this.onUpdateRequestDirectories,
    required this.onUpdateServiceDirectory,
    this.serviceIdsOverride,
    this.pickDirectory,
    this.enabled = true,
    this.compact = false,
    this.footerHint,
    super.key,
  });

  /// Ticket courant.
  final RunRequest request;

  /// Catalogue des domaines/services SI du workspace.
  final DomainCatalog domainCatalog;

  /// Table locale courante des liaisons machine.
  final LocalCodebaseLinks localLinks;

  /// Remplace la liste des dossiers explicitement attachés à [request].
  final Future<void> Function(List<String> nextPaths)
  onUpdateRequestDirectories;

  /// Met à jour (ou dissocie si `null`) le dossier local mappé à un service SI.
  final Future<void> Function(String serviceId, String? path)
  onUpdateServiceDirectory;

  /// Liste optionnelle de `serviceIds` en cours d'édition (ex. dans
  /// `RunRequestEditorView` avant sauvegarde du ticket).
  final List<String>? serviceIdsOverride;

  /// Sélecteur natif injectable (défaut : `ApplicationSelectorDialog.pickDirectoryNative`).
  final DirectoryPickerCallback? pickDirectory;

  /// Désactive les actions pendant un appel IA.
  final bool enabled;

  /// Mode compact adapté à la barre latérale de la fiche ticket.
  final bool compact;

  /// Texte d'aide supplémentaire optionnel (ex. liste des profils techniques actifs).
  final String? footerHint;

  DirectoryPickerCallback get _effectivePicker =>
      pickDirectory ?? ApplicationSelectorDialog.pickDirectoryNative;

  Future<void> _addRequestFolder(BuildContext context) async {
    final existing = localLinks.directoriesForRequest(request.id);
    final initial = existing.isNotEmpty ? existing.last : null;
    final picked = await _effectivePicker(initial);
    final trimmed = picked?.trim() ?? '';
    if (trimmed.isEmpty) return;
    await onUpdateRequestDirectories(<String>[...existing, trimmed]);
  }

  Future<void> _addManualPath(BuildContext context) async {
    final ctrl = TextEditingController();
    final submitted = await showDialog<String>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Ajouter un dossier de code source'),
        content: SizedBox(
          width: 460,
          child: TextField(
            key: const ValueKey('codebase-picker-manual-path-input'),
            controller: ctrl,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Chemin absolu du dossier local',
              hintText: r'Ex. C:\dev\src\mon-service',
              border: OutlineInputBorder(),
              isDense: true,
            ),
            onSubmitted: (v) => Navigator.of(dialogCtx).pop(v.trim()),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Annuler'),
          ),
          FilledButton(
            key: const ValueKey('codebase-picker-manual-path-confirm'),
            onPressed: () => Navigator.of(dialogCtx).pop(ctrl.text.trim()),
            child: const Text('Ajouter'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (submitted == null || submitted.isEmpty) return;
    final existing = localLinks.directoriesForRequest(request.id);
    await onUpdateRequestDirectories(<String>[...existing, submitted]);
  }

  Future<void> _removeRequestFolder(String pathToRemove) async {
    final existing = localLinks.directoriesForRequest(request.id);
    final targetKey = normalizeCodebasePathKey(pathToRemove);
    final next = <String>[
      for (final p in existing)
        if (normalizeCodebasePathKey(p) != targetKey) p,
    ];
    await onUpdateRequestDirectories(next);
  }

  Future<void> _pickServiceFolder(String serviceId, String? currentPath) async {
    final picked = await _effectivePicker(currentPath);
    final trimmed = picked?.trim() ?? '';
    if (trimmed.isEmpty) return;
    await onUpdateServiceDirectory(serviceId, trimmed);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final effectiveServiceIds = serviceIdsOverride ?? request.scope.serviceIds;
    final scopedServices = <Microservice>[
      for (final id in effectiveServiceIds)
        if (domainCatalog.serviceById(id) != null)
          domainCatalog.serviceById(id)!,
    ];
    final explicitDirs = localLinks.directoriesForRequest(request.id);
    final resolvedRoots = LocalCodebaseLinksStore.resolveRootsForRequest(
      request: request,
      links: localLinks,
      domainCatalog: domainCatalog,
      serviceIdsOverride: effectiveServiceIds,
    );
    final validCount = resolvedRoots.where((r) => r.existsOnDisk).length;

    return Column(
      key: const ValueKey('codebase-folders-picker'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: compact ? 8 : 10,
      children: [
        // Résumé sécurité & stockage local
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: colors.outlineVariant.withValues(alpha: 0.7),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              Icon(
                Icons.verified_user_outlined,
                size: 15,
                color: validCount > 0
                    ? colors.primary
                    : colors.onSurfaceVariant,
              ),
              Expanded(
                child: Text(
                  validCount > 0
                      ? '$validCount dossier(s) source prêt(s) en lecture seule · Stocké dans .local/ (hors Git) · Secrets (.env, clés) bloqués.'
                      : 'Lecture seule · Stocké localement sur ce PC (.local/, hors Git) · Secrets (.env, clés) bloqués.',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),

        // 1. Mapping local par service SI du périmètre
        if (scopedServices.isNotEmpty) ...[
          Text(
            'Services SI du périmètre (mapping local automatique)',
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: colors.onSurfaceVariant,
            ),
          ),
          for (final service in scopedServices)
            _ServiceMappingRow(
              key: ValueKey('codebase-picker-service-${service.id}'),
              service: service,
              mappedPath: localLinks.directoryForService(service.id),
              enabled: enabled,
              onPick: () => _pickServiceFolder(
                service.id,
                localLinks.directoryForService(service.id),
              ),
              onClear: () => onUpdateServiceDirectory(service.id, null),
            ),
        ],

        // 2. Dossiers attachés spécifiquement au ticket
        Wrap(
          spacing: 8,
          runSpacing: 6,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              scopedServices.isNotEmpty
                  ? 'Dossiers additionnels pour ce ticket (${explicitDirs.length})'
                  : 'Dossiers de code source attachés (${explicitDirs.length})',
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: colors.onSurfaceVariant,
              ),
            ),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                OutlinedButton.icon(
                  key: const ValueKey('codebase-picker-add-folder'),
                  onPressed: enabled ? () => _addRequestFolder(context) : null,
                  icon: const Icon(Icons.folder_open_rounded, size: 15),
                  label: const Text('Parcourir…'),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                  ),
                ),
                TextButton.icon(
                  key: const ValueKey('codebase-picker-add-manual'),
                  onPressed: enabled ? () => _addManualPath(context) : null,
                  icon: const Icon(Icons.edit_location_alt_outlined, size: 15),
                  label: const Text('Chemin…'),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),

        if (explicitDirs.isEmpty && scopedServices.isEmpty)
          Text(
            'Aucun dossier attaché. Ajoute un dossier local de code source pour que les intervenants techniques puissent inspecter le code réel.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
              fontStyle: FontStyle.italic,
            ),
          ),

        for (var i = 0; i < explicitDirs.length; i++)
          _FolderEntryTile(
            key: ValueKey('codebase-picker-folder-$i'),
            path: explicitDirs[i],
            enabled: enabled,
            removeKey: ValueKey('codebase-picker-remove-$i'),
            onRemove: () => _removeRequestFolder(explicitDirs[i]),
          ),

        if (footerHint != null && footerHint!.trim().isNotEmpty)
          Text(
            footerHint!.trim(),
            style: theme.textTheme.labelSmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}

class _ServiceMappingRow extends StatelessWidget {
  const _ServiceMappingRow({
    required this.service,
    required this.mappedPath,
    required this.enabled,
    required this.onPick,
    required this.onClear,
    super.key,
  });

  final Microservice service;
  final String? mappedPath;
  final bool enabled;
  final VoidCallback onPick;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final hasPath = mappedPath != null && mappedPath!.trim().isNotEmpty;
    final exists = hasPath && Directory(mappedPath!.trim()).existsSync();
    final isGit =
        exists &&
        (Directory(
              '${mappedPath!.trim()}${Platform.pathSeparator}.git',
            ).existsSync() ||
            File(
              '${mappedPath!.trim()}${Platform.pathSeparator}.git',
            ).existsSync());

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: hasPath && !exists
              ? colors.error.withValues(alpha: 0.6)
              : colors.outlineVariant,
        ),
      ),
      child: Row(
        spacing: 8,
        children: [
          Icon(
            Icons.dns_outlined,
            size: 16,
            color: hasPath && exists ? colors.primary : colors.onSurfaceVariant,
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Row(
                  spacing: 6,
                  children: [
                    Flexible(
                      child: Text(
                        service.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (isGit) _StatusBadge(label: 'Git', color: colors.tertiary),
                    if (hasPath && !exists)
                      _StatusBadge(label: 'Introuvable', color: colors.error),
                  ],
                ),
                Text(
                  hasPath ? mappedPath! : 'Aucun dossier local lié à ce service',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: hasPath
                        ? colors.onSurfaceVariant
                        : colors.onSurfaceVariant.withValues(alpha: 0.7),
                    fontStyle: hasPath ? FontStyle.normal : FontStyle.italic,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: hasPath
                ? 'Modifier le dossier local de ${service.name}'
                : 'Lier un dossier local à ${service.name}',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.folder_open_rounded, size: 16),
            onPressed: enabled ? onPick : null,
          ),
          if (hasPath)
            IconButton(
              tooltip: 'Dissocier le dossier local',
              visualDensity: VisualDensity.compact,
              icon: Icon(Icons.link_off_rounded, size: 16, color: colors.error),
              onPressed: enabled ? onClear : null,
            ),
        ],
      ),
    );
  }
}

class _FolderEntryTile extends StatelessWidget {
  const _FolderEntryTile({
    required this.path,
    required this.enabled,
    required this.removeKey,
    required this.onRemove,
    super.key,
  });

  final String path;
  final bool enabled;
  final Key removeKey;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final trimmed = path.trim();
    final exists = trimmed.isNotEmpty && Directory(trimmed).existsSync();
    final isGit =
        exists &&
        (Directory('$trimmed${Platform.pathSeparator}.git').existsSync() ||
            File('$trimmed${Platform.pathSeparator}.git').existsSync());

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: !exists
              ? colors.error.withValues(alpha: 0.6)
              : colors.outlineVariant,
        ),
      ),
      child: Row(
        spacing: 8,
        children: [
          Icon(
            exists ? Icons.folder_rounded : Icons.folder_off_outlined,
            size: 16,
            color: exists ? colors.primary : colors.error,
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Row(
                  spacing: 6,
                  children: [
                    Flexible(
                      child: Text(
                        _folderLabel(trimmed),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (isGit) _StatusBadge(label: 'Git', color: colors.tertiary),
                    if (!exists)
                      _StatusBadge(label: 'Introuvable', color: colors.error),
                  ],
                ),
                Text(
                  trimmed,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            key: removeKey,
            tooltip: 'Retirer ce dossier',
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.close_rounded, size: 16, color: colors.error),
            onPressed: enabled ? onRemove : null,
          ),
        ],
      ),
    );
  }

  static String _folderLabel(String path) {
    var cleaned = path.replaceAll('/', Platform.pathSeparator);
    while (cleaned.length > 3 && cleaned.endsWith(Platform.pathSeparator)) {
      cleaned = cleaned.substring(0, cleaned.length - 1);
    }
    final idx = cleaned.lastIndexOf(Platform.pathSeparator);
    return idx >= 0 && idx + 1 < cleaned.length
        ? cleaned.substring(idx + 1)
        : cleaned;
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
          fontSize: 10,
        ),
      ),
    );
  }
}
