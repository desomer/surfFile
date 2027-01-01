/// Briques transverses de conception Frontend : sélecteur d'applicatif Front
/// cible ([FrontendApplicationScopeSelector]), éditeur de référence Figma MCP
/// ([FigmaReferenceEditorCard]) et galerie de maquettes locales avec analyse IA
/// ([MockupSnapshotsGalleryCard]).
library;

import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show VibeChatAttachment;

import '../../../models/domain_catalog.dart';
import '../../../models/frontend_design_spec.dart';
import '../../../services/spec_forge_controller.dart';
import '../../build/build_application_selector.dart'
    show iconForDomainSystemKind;

/// Signature injectable permettant d'ouvrir une URL HTTP/HTTPS dans le navigateur externe.
typedef ExternalUrlLauncher = Future<void> Function(String url);

/// Portée interne libérant proprement une liste de [ChangeNotifier] uniquement
/// lorsque la route de dialogue a terminé son animation de fermeture.
class DialogControllersScope extends StatefulWidget {
  /// Crée une portée propriétaire de [controllers] autour de [child].
  const DialogControllersScope({
    required this.controllers,
    required this.child,
    super.key,
  });

  /// Contrôleurs (`TextEditingController`, etc.) à libérer au démontage du dialogue.
  final List<ChangeNotifier> controllers;

  /// Arbre de widgets du dialogue.
  final Widget child;

  @override
  State<DialogControllersScope> createState() => _DialogControllersScopeState();
}

class _DialogControllersScopeState extends State<DialogControllersScope> {
  @override
  void dispose() {
    for (final controller in widget.controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Vérifie qu'une chaîne [rawUrl] correspond à une URL absolue `http` ou `https` valide.
bool isValidHttpOrHttpsUrl(String rawUrl) {
  final trimmed = rawUrl.trim();
  if (trimmed.isEmpty) return false;
  final uri = Uri.tryParse(trimmed);
  if (uri == null || uri.host.trim().isEmpty) return false;
  final scheme = uri.scheme.toLowerCase();
  return scheme == 'http' || scheme == 'https';
}

/// Ouvre [url] dans le navigateur système par défaut après validation stricte du schéma `http`/`https`.
Future<void> launchExternalHttpUrl(String url) async {
  final trimmed = url.trim();
  if (!isValidHttpOrHttpsUrl(trimmed)) {
    throw FormatException('URL HTTP/HTTPS invalide : $url');
  }
  final normalized = Uri.parse(trimmed).toString();
  if (Platform.isWindows) {
    await Process.start('rundll32', <String>[
      'url.dll,FileProtocolHandler',
      normalized,
    ], runInShell: false);
    return;
  }
  if (Platform.isMacOS) {
    await Process.start('open', <String>[normalized], runInShell: false);
    return;
  }
  await Process.start('xdg-open', <String>[normalized], runInShell: false);
}

/// Retourne la couleur d'accentuation associée à un [FigmaSyncStatus].
Color figmaSyncStatusColor(FigmaSyncStatus status, ColorScheme colors) =>
    switch (status) {
      FigmaSyncStatus.readyForDev => Colors.green.shade700,
      FigmaSyncStatus.outdated => Colors.orange.shade800,
      FigmaSyncStatus.draft => colors.primary,
    };

/// Retourne l'icône associée à un [FigmaSyncStatus].
IconData figmaSyncStatusIcon(FigmaSyncStatus status) => switch (status) {
  FigmaSyncStatus.readyForDev => Icons.verified_outlined,
  FigmaSyncStatus.outdated => Icons.warning_amber_rounded,
  FigmaSyncStatus.draft => Icons.design_services_outlined,
};

/// Sélecteur compact d'applicatif Frontend cible (Web ou Mobile) pour filtrer
/// ou rattacher les composants UI et écrans d'un domaine fonctionnel.
class FrontendApplicationScopeSelector extends StatelessWidget {
  /// Crée le sélecteur de portée applicative Frontend.
  const FrontendApplicationScopeSelector({
    required this.applications,
    required this.selectedApplicationId,
    required this.onChanged,
    this.dropdownKey,
    super.key,
  });

  /// Applicatifs du domaine (seuls ceux dont `kind.isFrontend` vaut `true` sont proposés).
  final List<Microservice> applications;

  /// Identifiant de l'applicatif Front sélectionné, ou `null` pour `'Tous les fronts (Partagé)'`.
  final String? selectedApplicationId;

  /// Callback invoqué lors d'un changement de portée applicative.
  final ValueChanged<String?> onChanged;

  /// Clé optionnelle appliquée au `DropdownButton` (`ValueKey('frontend-app-scope-selector')` par défaut).
  final Key? dropdownKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final frontApps = applications
        .where((service) => service.kind.isFrontend)
        .toList(growable: false);
    final effectiveValue =
        frontApps.any((app) => app.id == selectedApplicationId)
        ? selectedApplicationId
        : null;

    return Tooltip(
      message: 'Filtrer par applicatif Frontend cible du domaine applicatif',
      child: Container(
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: effectiveValue != null
                ? colors.secondary
                : colors.outlineVariant,
          ),
          color: effectiveValue != null
              ? colors.secondaryContainer.withValues(alpha: 0.45)
              : colors.surface,
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String?>(
            key: dropdownKey ?? const ValueKey('frontend-app-scope-selector'),
            value: effectiveValue,
            isDense: true,
            style: theme.textTheme.labelMedium?.copyWith(
              color: colors.onSurface,
            ),
            selectedItemBuilder: (context) => [
              const Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 6,
                children: [
                  Icon(Icons.devices_rounded, size: 14),
                  Text('Tous les fronts (Partagé)'),
                ],
              ),
              for (final app in frontApps)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 220),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 6,
                    children: [
                      Icon(iconForDomainSystemKind(app.kind), size: 14),
                      Flexible(
                        child: Text(
                          app.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          app.kind.shortLabel,
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
            items: [
              const DropdownMenuItem<String?>(
                value: null,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 6,
                  children: [
                    Icon(Icons.devices_rounded, size: 14),
                    Text('Tous les fronts (Partagé)'),
                  ],
                ),
              ),
              for (final app in frontApps)
                DropdownMenuItem<String?>(
                  value: app.id,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 6,
                    children: [
                      Icon(iconForDomainSystemKind(app.kind), size: 14),
                      Flexible(
                        child: Text(
                          '${app.name} (${app.kind.shortLabel})',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
            onChanged: onChanged,
          ),
        ),
      ),
    );
  }
}

/// Carte d'édition d'une référence Figma MCP ([FigmaNodeReference]) avec
/// extraction temps réel de `fileKey` et `nodeId`, statut de synchronisation
/// et ouverture externe sécurisée.
class FigmaReferenceEditorCard extends StatefulWidget {
  /// Crée une carte d'édition de référence Figma préfixée par [keyPrefix].
  const FigmaReferenceEditorCard({
    required this.keyPrefix,
    required this.reference,
    required this.onSaved,
    this.title = 'Référence Figma (MCP)',
    this.subtitle,
    this.urlLauncher,
    this.preview,
    super.key,
  });

  /// Préfixe stable utilisé pour toutes les clés de test internes.
  final String keyPrefix;

  /// Référence Figma courante (`null` lorsqu'aucune référence n'est enregistrée).
  final FigmaNodeReference? reference;

  /// Callback appelé lors de l'application (`FigmaNodeReference`) ou de l'effacement (`null`).
  final ValueChanged<FigmaNodeReference?> onSaved;

  /// Titre affiché en en-tête de la carte.
  final String title;

  /// Sous-titre explicatif optionnel.
  final String? subtitle;

  /// Lanceur d'URL externe injectable pour les tests de widgets.
  final ExternalUrlLauncher? urlLauncher;

  /// Aperçu facultatif de la référence enregistrée.
  final Widget? preview;

  @override
  State<FigmaReferenceEditorCard> createState() =>
      _FigmaReferenceEditorCardState();
}

class _FigmaReferenceEditorCardState extends State<FigmaReferenceEditorCard> {
  late final TextEditingController _urlController;
  late final TextEditingController _frameNameController;
  late final TextEditingController _notesController;
  late FigmaSyncStatus _status;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    final ref = widget.reference;
    _urlController = TextEditingController(text: ref?.url ?? '');
    _frameNameController = TextEditingController(text: ref?.frameName ?? '');
    _notesController = TextEditingController(text: ref?.notes ?? '');
    _status = ref?.status ?? FigmaSyncStatus.draft;
  }

  @override
  void didUpdateWidget(FigmaReferenceEditorCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.reference != oldWidget.reference) {
      final ref = widget.reference;
      _urlController.text = ref?.url ?? '';
      _frameNameController.text = ref?.frameName ?? '';
      _notesController.text = ref?.notes ?? '';
      _status = ref?.status ?? FigmaSyncStatus.draft;
      _validationError = null;
    }
  }

  @override
  void dispose() {
    _urlController.dispose();
    _frameNameController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  ({String fileKey, String nodeId}) _resolvedCoordinates() {
    final rawUrl = _urlController.text.trim();
    final parsed = FigmaNodeReference.parseFigmaUrl(rawUrl);
    final ref = widget.reference;
    final unchangedUrl = ref != null && rawUrl == ref.url.trim();
    final fileKey = parsed.fileKey.isNotEmpty
        ? parsed.fileKey
        : (unchangedUrl ? ref.fileKey : '');
    final nodeId = parsed.nodeId.isNotEmpty
        ? parsed.nodeId
        : (unchangedUrl ? ref.nodeId : '');
    return (fileKey: fileKey, nodeId: nodeId);
  }

  bool get _hasDraftInput =>
      _urlController.text.trim().isNotEmpty ||
      _frameNameController.text.trim().isNotEmpty ||
      _notesController.text.trim().isNotEmpty;

  void _apply() {
    final rawUrl = _urlController.text.trim();
    if (rawUrl.isNotEmpty && !isValidHttpOrHttpsUrl(rawUrl)) {
      setState(() {
        _validationError =
            'L’URL Figma doit commencer par http:// ou https://.';
      });
      return;
    }
    final coords = _resolvedCoordinates();
    final candidate = FigmaNodeReference(
      url: rawUrl,
      fileKey: coords.fileKey,
      nodeId: coords.nodeId,
      frameName: _frameNameController.text.trim(),
      status: _status,
      notes: _notesController.text.trim(),
    );
    if (candidate.isEmpty) {
      setState(() => _validationError = null);
      widget.onSaved(null);
      return;
    }
    try {
      candidate.validate();
      setState(() => _validationError = null);
      widget.onSaved(candidate);
    } on FormatException catch (error) {
      setState(() => _validationError = error.message);
    }
  }

  void _clear() {
    setState(() {
      _urlController.clear();
      _frameNameController.clear();
      _notesController.clear();
      _status = FigmaSyncStatus.draft;
      _validationError = null;
    });
    widget.onSaved(null);
  }

  Future<void> _openInFigma() async {
    final rawUrl = _urlController.text.trim();
    if (!isValidHttpOrHttpsUrl(rawUrl)) return;
    final launcher = widget.urlLauncher ?? launchExternalHttpUrl;
    try {
      await launcher(rawUrl);
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Impossible d’ouvrir Figma : $error'),
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final prefix = widget.keyPrefix;
    final coords = _resolvedCoordinates();
    final canOpen = isValidHttpOrHttpsUrl(_urlController.text);
    final statusColor = figmaSyncStatusColor(_status, colors);

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Row(
              spacing: 8,
              children: [
                Icon(
                  figmaSyncStatusIcon(_status),
                  size: 18,
                  color: statusColor,
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.title,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (widget.subtitle != null)
                        Text(
                          widget.subtitle!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: statusColor.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Text(
                    _status.label,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: statusColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            TextField(
              key: ValueKey('$prefix-figma-url-field'),
              controller: _urlController,
              onChanged: (_) => setState(() => _validationError = null),
              decoration: InputDecoration(
                labelText: 'URL Figma (fichier, frame ou composant)',
                hintText: 'https://www.figma.com/design/AbCdEf12345/Design-System?node-id=12-34',
                isDense: true,
                border: const OutlineInputBorder(),
                errorText: _validationError,
                prefixIcon: const Icon(Icons.link_rounded, size: 18),
              ),
            ),
            if (coords.fileKey.isNotEmpty || coords.nodeId.isNotEmpty)
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (coords.fileKey.isNotEmpty)
                    Chip(
                      key: ValueKey('$prefix-figma-file-key-badge'),
                      visualDensity: VisualDensity.compact,
                      avatar: const Icon(
                        Icons.insert_drive_file_outlined,
                        size: 14,
                      ),
                      label: Text('fileKey: ${coords.fileKey}'),
                    ),
                  if (coords.nodeId.isNotEmpty)
                    Chip(
                      key: ValueKey('$prefix-figma-node-id-badge'),
                      visualDensity: VisualDensity.compact,
                      avatar: const Icon(Icons.account_tree_outlined, size: 14),
                      label: Text('nodeId: ${coords.nodeId}'),
                    ),
                ],
              ),
            Row(
              spacing: 12,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    key: ValueKey('$prefix-figma-frame-field'),
                    controller: _frameNameController,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'Nom de la frame / composant Figma',
                      hintText: 'ex. OrderCard / Default',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                Flexible(
                  child: SegmentedButton<FigmaSyncStatus>(
                    key: ValueKey('$prefix-figma-status'),
                    style: const ButtonStyle(
                      visualDensity: VisualDensity.compact,
                    ),
                    segments: [
                      for (final status in FigmaSyncStatus.values)
                        ButtonSegment<FigmaSyncStatus>(
                          value: status,
                          label: Text(status.label),
                        ),
                    ],
                    selected: <FigmaSyncStatus>{_status},
                    onSelectionChanged: (selection) {
                      if (selection.isEmpty) return;
                      setState(() => _status = selection.first);
                    },
                  ),
                ),
              ],
            ),
            TextField(
              key: ValueKey('$prefix-figma-notes-field'),
              controller: _notesController,
              maxLines: 2,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Notes d’alignement Figma / Dev',
                hintText: 'Variables liées, états interactifs, contraintes…',
                isDense: true,
                border: OutlineInputBorder(),
              ),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.end,
              children: [
                OutlinedButton.icon(
                  key: ValueKey('$prefix-figma-open-btn'),
                  onPressed: canOpen ? _openInFigma : null,
                  icon: const Icon(Icons.open_in_new_rounded, size: 16),
                  label: const Text('Ouvrir dans Figma'),
                ),
                TextButton.icon(
                  key: ValueKey('$prefix-figma-clear-btn'),
                  onPressed: (widget.reference != null || _hasDraftInput)
                      ? _clear
                      : null,
                  icon: const Icon(Icons.clear_rounded, size: 16),
                  label: const Text('Effacer'),
                ),
                FilledButton.tonalIcon(
                  key: ValueKey('$prefix-figma-save-btn'),
                  onPressed: _apply,
                  icon: const Icon(Icons.check_rounded, size: 16),
                  label: const Text('Appliquer'),
                ),
              ],
            ),
            ?widget.preview,
          ],
        ),
      ),
    );
  }
}

/// Galerie de captures de maquettes locales ([FrontendMockupSnapshot]) avec
/// import fichier, collage presse-papiers (`image/*`), aperçu zoomable et
/// déclenchement en 1 clic de l'analyse visuelle par l'Architecte Frontend IA.
class MockupSnapshotsGalleryCard extends StatefulWidget {
  /// Crée la galerie de maquettes préfixée par [keyPrefix].
  const MockupSnapshotsGalleryCard({
    required this.keyPrefix,
    required this.controller,
    required this.mockups,
    required this.onMockupsChanged,
    required this.onAnalyzeWithAi,
    this.title = 'Maquettes & Captures visuelles',
    this.pickAttachments,
    this.pasteAttachments,
    super.key,
  });

  /// Préfixe stable utilisé pour toutes les clés de test internes.
  final String keyPrefix;

  /// Contrôleur fournissant le magasin local [FrontendMockupStore] et l'état d'envoi IA.
  final SpecForgeController controller;

  /// Liste immuable des maquettes associées à l'élément courant.
  final List<FrontendMockupSnapshot> mockups;

  /// Callback persistant la nouvelle liste de maquettes après ajout ou suppression.
  final ValueChanged<List<FrontendMockupSnapshot>> onMockupsChanged;

  /// Callback déclenchant l'analyse visuelle IA avec les [mockups] courants.
  final ValueChanged<List<FrontendMockupSnapshot>> onAnalyzeWithAi;

  /// Titre affiché en en-tête de la carte.
  final String title;

  /// Sélecteur optionnel de fichiers injectable pour les tests.
  final Future<List<VibeChatAttachment>> Function()? pickAttachments;

  /// Lecteur optionnel du presse-papiers injectable pour les tests.
  final Future<List<VibeChatAttachment>> Function()? pasteAttachments;

  @override
  State<MockupSnapshotsGalleryCard> createState() =>
      _MockupSnapshotsGalleryCardState();
}

class _MockupSnapshotsGalleryCardState
    extends State<MockupSnapshotsGalleryCard> {
  String? _importError;
  bool _importing = false;

  static bool _isImageAttachment(VibeChatAttachment attachment) {
    final mime = attachment.mimeType.trim().toLowerCase();
    if (mime.startsWith('image/')) return true;
    final lowerName = attachment.name.trim().toLowerCase();
    return lowerName.endsWith('.png') ||
        lowerName.endsWith('.jpg') ||
        lowerName.endsWith('.jpeg') ||
        lowerName.endsWith('.webp') ||
        lowerName.endsWith('.gif') ||
        lowerName.endsWith('.bmp') ||
        lowerName.endsWith('.svg');
  }

  Future<void> _importFrom(
    Future<List<VibeChatAttachment>> Function() loader, {
    required String emptyImageMessage,
  }) async {
    if (_importing) return;
    setState(() {
      _importing = true;
      _importError = null;
    });
    try {
      final attachments = await loader();
      if (!mounted) return;
      if (attachments.isEmpty) {
        setState(() => _importing = false);
        return;
      }
      final imageAttachments = attachments
          .where(_isImageAttachment)
          .toList(growable: false);
      if (imageAttachments.isEmpty) {
        setState(() {
          _importing = false;
          _importError = emptyImageMessage;
        });
        return;
      }
      final next = List<FrontendMockupSnapshot>.from(widget.mockups);
      final existingIds = <String>{for (final item in next) item.id};
      for (final attachment in imageAttachments) {
        final saved = await widget.controller
            .attachFrontendMockupFromAttachment(attachment);
        if (existingIds.add(saved.id)) {
          next.add(saved);
        }
      }
      if (!mounted) return;
      setState(() {
        _importing = false;
        _importError = null;
      });
      widget.onMockupsChanged(next);
    } on FormatException catch (error) {
      if (mounted) {
        setState(() {
          _importing = false;
          _importError = error.message;
        });
      }
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _importing = false;
          _importError = 'Import impossible : $error';
        });
      }
    }
  }

  void _deleteSnapshot(String snapshotId) {
    final next = <FrontendMockupSnapshot>[
      for (final item in widget.mockups)
        if (item.id != snapshotId) item,
    ];
    widget.onMockupsChanged(next);
  }

  File? _resolveExistingFile(FrontendMockupSnapshot snapshot) {
    try {
      final file = widget.controller.frontendMockupStore.resolveFile(snapshot);
      return file.existsSync() ? file : null;
    } on Object {
      return null;
    }
  }

  Future<void> _openZoomDialog(FrontendMockupSnapshot snapshot) async {
    final file = _resolveExistingFile(snapshot);
    await showDialog<void>(
      context: context,
      builder: (dialogCtx) {
        final theme = Theme.of(dialogCtx);
        final colors = theme.colorScheme;
        return Dialog(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920, maxHeight: 720),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.image_outlined, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              snapshot.label,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              snapshot.relativePath,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        key: ValueKey(
                          '${widget.keyPrefix}-mockup-zoom-close-btn',
                        ),
                        tooltip: 'Fermer',
                        onPressed: () => Navigator.of(dialogCtx).pop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: file != null
                          ? InteractiveViewer(
                              minScale: 0.5,
                              maxScale: 4.0,
                              child: Center(
                                child: Image.file(
                                  file,
                                  fit: BoxFit.contain,
                                  errorBuilder: (_, _, _) =>
                                      _buildMissingPreview(
                                        theme,
                                        colors,
                                        snapshot,
                                      ),
                                ),
                              ),
                            )
                          : _buildMissingPreview(theme, colors, snapshot),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildMissingPreview(
    ThemeData theme,
    ColorScheme colors,
    FrontendMockupSnapshot snapshot,
  ) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: [
            Icon(
              Icons.image_not_supported_outlined,
              size: 28,
              color: colors.onSurfaceVariant,
            ),
            Text(
              snapshot.label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final prefix = widget.keyPrefix;
    final mockups = widget.mockups;
    final canAnalyze = mockups.isNotEmpty && !widget.controller.isSending;

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 8,
                  children: [
                    Icon(
                      Icons.collections_outlined,
                      size: 18,
                      color: colors.primary,
                    ),
                    Flexible(
                      child: Text(
                        '${widget.title} (${mockups.length})',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    OutlinedButton.icon(
                      key: ValueKey('$prefix-mockup-add-file-btn'),
                      onPressed: _importing
                          ? null
                          : () => _importFrom(
                              widget.pickAttachments ??
                                  VibeChatAttachment.pickFiles,
                              emptyImageMessage: 'Aucune image valide sélectionnée (formats image/* attendus).',
                            ),
                      icon: const Icon(
                        Icons.add_photo_alternate_outlined,
                        size: 16,
                      ),
                      label: const Text('Importer image'),
                    ),
                    OutlinedButton.icon(
                      key: ValueKey('$prefix-mockup-paste-btn'),
                      onPressed: _importing
                          ? null
                          : () => _importFrom(
                              widget.pasteAttachments ??
                                  VibeChatAttachment.fromClipboard,
                              emptyImageMessage: 'Aucune image trouvée dans le presse-papiers.',
                            ),
                      icon: const Icon(Icons.content_paste_rounded, size: 16),
                      label: const Text('Coller'),
                    ),
                    FilledButton.icon(
                      key: ValueKey('$prefix-mockup-analyze-ai-btn'),
                      onPressed: canAnalyze
                          ? () => widget.onAnalyzeWithAi(mockups)
                          : null,
                      icon: const Icon(Icons.auto_awesome_outlined, size: 16),
                      label: const Text('Analyser avec l’IA'),
                    ),
                  ],
                ),
              ],
            ),
            if (_importError != null)
              Text(
                _importError!,
                style: theme.textTheme.bodySmall?.copyWith(color: colors.error),
              ),
            if (mockups.isEmpty)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Aucune maquette enregistrée. Importez un fichier image ou collez une capture depuis le presse-papiers pour documenter le rendu attendu et l’analyser avec l’IA.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              )
            else
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final snapshot in mockups)
                    _buildSnapshotTile(context, snapshot),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSnapshotTile(
    BuildContext context,
    FrontendMockupSnapshot snapshot,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final file = _resolveExistingFile(snapshot);

    return SizedBox(
      width: 196,
      child: Material(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            InkWell(
              key: ValueKey(
                '${widget.keyPrefix}-mockup-preview-${snapshot.id}',
              ),
              onTap: () => _openZoomDialog(snapshot),
              child: SizedBox(
                height: 118,
                child: file != null
                    ? Image.file(
                        file,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) =>
                            _buildMissingPreview(theme, colors, snapshot),
                      )
                    : _buildMissingPreview(theme, colors, snapshot),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Tooltip(
                      message: '${snapshot.label}\n${snapshot.relativePath}',
                      child: Text(
                        snapshot.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    key: ValueKey(
                      '${widget.keyPrefix}-mockup-delete-${snapshot.id}',
                    ),
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Supprimer la maquette',
                    onPressed: () => _deleteSnapshot(snapshot.id),
                    icon: Icon(
                      Icons.delete_outline_rounded,
                      size: 17,
                      color: colors.error,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
