/// Fenêtre modale d'aperçu et d'édition interactive `SuperDesigner` d'un écran
/// du Wizard UX ([UxSuperDesignerPreviewDialog]).
///
/// Héberge une instance complète de [SuperDesignerApp] connectée à un dossier
/// sandboxé persistant par projet/feature, avec bascule à chaud entre les deux
/// périmètres ([UxSuperDesignerPreviewScope.fullApp] et
/// [UxSuperDesignerPreviewScope.isolatedScreen]) et action de régénération
/// explicite depuis la spécification UX courante.
library;

import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:super_designer/super_designer.dart';

import '../../models/business_object_model_preferences.dart';
import '../../models/spec_forge_project.dart';
import '../../models/ux/ux_document_spec.dart';
import '../../models/ux/ux_screen_spec.dart';
import '../../services/ux_super_designer_preview_service.dart';

/// Affiche la modale d'aperçu `SuperDesigner` pour l'écran [screen] de [project].
Future<void> showUxSuperDesignerPreviewDialog(
  BuildContext context, {
  required Directory workspaceRoot,
  required SpecForgeProject project,
  required UxScreenSpec screen,
  UxSuperDesignerPreviewScope initialScope =
      UxSuperDesignerPreviewScope.fullApp,
  bool wholeProject = false,
  BusinessObjectModelPreferences? modelPreferences,
  DirectoryPickerCallback? pickDirectory,
}) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (_) => UxSuperDesignerPreviewDialog(
    workspaceRoot: workspaceRoot,
    project: project,
    screen: screen,
    initialScope: initialScope,
    wholeProject: wholeProject,
    modelPreferences: modelPreferences,
    pickDirectory: pickDirectory,
  ),
);

/// Affiche la modale d'aperçu `SuperDesigner` (mode A4 / PDF) pour le [document] de [project].
Future<void> showUxDocumentSuperDesignerPreviewDialog(
  BuildContext context, {
  required Directory workspaceRoot,
  required SpecForgeProject project,
  required UxDocumentSpec document,
  UxSuperDesignerPreviewScope initialScope =
      UxSuperDesignerPreviewScope.fullApp,
  bool wholeProject = false,
  BusinessObjectModelPreferences? modelPreferences,
  DirectoryPickerCallback? pickDirectory,
}) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (_) => UxSuperDesignerPreviewDialog.forDocument(
    workspaceRoot: workspaceRoot,
    project: project,
    document: document,
    initialScope: initialScope,
    wholeProject: wholeProject,
    modelPreferences: modelPreferences,
    pickDirectory: pickDirectory,
  ),
);

/// Boîte de dialogue modale plein cadre embarquant [SuperDesignerApp] pour un écran ou document UX.
class UxSuperDesignerPreviewDialog extends StatefulWidget {
  /// Crée la boîte de dialogue d'aperçu `SuperDesigner` pour un écran UX.
  const UxSuperDesignerPreviewDialog({
    required this.workspaceRoot,
    required this.project,
    required UxScreenSpec this.screen,
    this.initialScope = UxSuperDesignerPreviewScope.fullApp,
    this.wholeProject = false,
    this.modelPreferences,
    this.pickDirectory,
    super.key,
  }) : document = null;

  /// Crée la boîte de dialogue d'aperçu `SuperDesigner` pour un document A4 UX.
  const UxSuperDesignerPreviewDialog.forDocument({
    required this.workspaceRoot,
    required this.project,
    required UxDocumentSpec this.document,
    this.initialScope = UxSuperDesignerPreviewScope.fullApp,
    this.wholeProject = false,
    this.modelPreferences,
    this.pickDirectory,
    super.key,
  }) : screen = null;

  /// Dossier racine du workspace `super_spec_forge` où stocker les sandboxes.
  final Directory workspaceRoot;

  /// Projet de spécification courant.
  final SpecForgeProject project;

  /// Écran UX ciblé par l'aperçu (exclusif avec [document]).
  final UxScreenSpec? screen;

  /// Document UX A4 ciblé par l'aperçu (exclusif avec [screen]).
  final UxDocumentSpec? document;

  /// Périmètre initial à l'ouverture (`fullApp` par défaut).
  final UxSuperDesignerPreviewScope initialScope;

  /// Indique si le bac à sable consolide toutes les features du projet (`true`) ou cible la feature active (`false`).
  final bool wholeProject;

  /// Préférences de modélisation appliquées aux JSON Schemas et seeds.
  final BusinessObjectModelPreferences? modelPreferences;

  /// Sélecteur de dossier injectable (tests).
  final DirectoryPickerCallback? pickDirectory;

  String get _targetCode => document?.code ?? screen?.code ?? 'UX';
  String get _targetName => document?.name ?? screen?.name ?? 'Aperçu';
  bool get _isDocument => document != null;

  @override
  State<UxSuperDesignerPreviewDialog> createState() =>
      _UxSuperDesignerPreviewDialogState();
}

class _UxSuperDesignerPreviewDialogState
    extends State<UxSuperDesignerPreviewDialog> {
  late UxSuperDesignerPreviewScope _scope = widget.initialScope;
  late final SandboxedApplicationStore _isolatedAppStore =
      UxSuperDesignerPreviewService.createIsolatedApplicationStore();
  SuperDesignerSessionController _sessionController =
      SuperDesignerSessionController();

  UxSuperDesignerPreviewSession? _session;
  bool _loading = true;
  bool _closing = false;
  String? _error;
  int _mountGeneration = 0;

  @override
  void initState() {
    super.initState();
    _loadSession(scope: _scope, regenerate: false);
  }

  Future<void> _loadSession({
    required UxSuperDesignerPreviewScope scope,
    required bool regenerate,
  }) async {
    // Vide et démonte d'abord l'instance SuperDesignerApp active afin de libérer
    // proprement les stores disque sur Windows avant tout changement ou régénération.
    if (_session != null) {
      if (!regenerate) {
        try {
          await _sessionController.flush();
        } catch (_) {
          // Ignore les erreurs de sauvegarde transitoires lors du changement de vue.
        }
      }
      if (!mounted) return;
      setState(() {
        _session = null;
        _loading = true;
        _error = null;
      });
      await WidgetsBinding.instance.endOfFrame;
    } else if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final prepared = widget.document != null
          ? await UxSuperDesignerPreviewService.prepareDocumentSession(
              workspaceRoot: widget.workspaceRoot,
              project: widget.project,
              document: widget.document!,
              scope: scope,
              wholeProject: widget.wholeProject,
              regenerate: regenerate,
              modelPreferencesOverride: widget.modelPreferences,
              applicationStore: _isolatedAppStore,
            )
          : await UxSuperDesignerPreviewService.prepareSession(
              workspaceRoot: widget.workspaceRoot,
              project: widget.project,
              screen: widget.screen!,
              scope: scope,
              wholeProject: widget.wholeProject,
              regenerate: regenerate,
              modelPreferencesOverride: widget.modelPreferences,
              applicationStore: _isolatedAppStore,
            );
      if (!mounted) return;
      setState(() {
        _scope = scope;
        _sessionController = SuperDesignerSessionController();
        _session = prepared;
        _loading = false;
        _mountGeneration++;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$error';
      });
    }
  }

  Future<void> _confirmAndRegenerate() async {
    final kindLabel = widget._isDocument ? 'modèle de document A4' : 'schéma d’écran UX';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Régénérer depuis la spécification UX ?'),
        content: Text(
          'Le bac à sable « ${_scope.label} » sera reconstruit à partir de l’état actuel '
          'du $kindLabel « ${widget._targetCode} — ${widget._targetName} ».\n\n'
          'Les retouches visuelles et données saisies dans ce mode seront remplacées.',
        ),
        actions: [
          TextButton(
            key: const ValueKey('ux-preview-regenerate-cancel-btn'),
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            key: const ValueKey('ux-preview-regenerate-confirm-btn'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Régénérer'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _loadSession(scope: _scope, regenerate: true);
  }

  Future<void> _closeDialog() async {
    if (_closing) return;
    setState(() => _closing = true);
    try {
      await _sessionController.flush();
    } catch (_) {
      // Ne bloque jamais la fermeture de la modale.
    }
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _openSandboxInExplorer() async {
    final dir = _session?.applicationDirectory;
    if (dir == null || !Platform.isWindows || !await dir.exists()) return;
    await Process.start('explorer.exe', <String>[dir.path]);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final session = _session;

    return Dialog(
      key: const ValueKey('ux-super-designer-preview-dialog'),
      insetPadding: const EdgeInsets.all(20),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: SizedBox.expand(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeaderBar(theme, colors, session),
            Divider(height: 1, thickness: 1, color: colors.outlineVariant),
            Expanded(
              child: _buildBody(theme, colors, session),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeaderBar(
    ThemeData theme,
    ColorScheme colors,
    UxSuperDesignerPreviewSession? session,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      color: colors.surfaceContainerLow,
      child: Wrap(
        spacing: 10,
        runSpacing: 6,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                widget._isDocument
                    ? Icons.description_outlined
                    : Icons.preview_rounded,
                size: 20,
                color: colors.primary,
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  widget._targetCode,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colors.onPrimaryContainer,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 280),
                child: Text(
                  widget._targetName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (!widget.project.hasSingleDefaultFeature) ...[
                const SizedBox(width: 8),
                Container(
                  key: const ValueKey('ux-preview-feature-scope-badge'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: colors.tertiaryContainer,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    widget.wholeProject
                        ? 'Tout le projet (${widget.project.totalFeatureCount})'
                        : (widget.project.activeFeature.code.trim().isNotEmpty
                              ? widget.project.activeFeature.code.trim()
                              : widget.project.activeFeature.name),
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: colors.onTertiaryContainer,
                    ),
                  ),
                ),
              ],
              if (session != null) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: session.wasExistingSandbox
                        ? colors.secondaryContainer
                        : colors.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    session.wasExistingSandbox
                        ? 'Sandbox conservé · ${session.initialLocation}'
                        : 'Initialisé · ${session.initialLocation}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 11,
                      color: session.wasExistingSandbox
                          ? colors.onSecondaryContainer
                          : colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SegmentedButton<UxSuperDesignerPreviewScope>(
                key: const ValueKey('ux-preview-scope-selector'),
                showSelectedIcon: false,
                style: const ButtonStyle(
                  visualDensity: VisualDensity.compact,
                ),
                segments: <ButtonSegment<UxSuperDesignerPreviewScope>>[
                  ButtonSegment<UxSuperDesignerPreviewScope>(
                    value: UxSuperDesignerPreviewScope.fullApp,
                    icon: const Icon(Icons.alt_route_rounded, size: 15),
                    label: Text(
                      widget._isDocument
                          ? 'Document + Navigation UX'
                          : 'Écran + Navigation UX',
                    ),
                  ),
                  ButtonSegment<UxSuperDesignerPreviewScope>(
                    value: UxSuperDesignerPreviewScope.isolatedScreen,
                    icon: const Icon(Icons.crop_free_rounded, size: 15),
                    label: Text(
                      widget._isDocument ? 'Document isolé' : 'Écran isolé',
                    ),
                  ),
                ],
                selected: <UxSuperDesignerPreviewScope>{_scope},
                onSelectionChanged: _loading || _closing
                    ? null
                    : (selection) {
                        final next = selection.first;
                        if (next == _scope) return;
                        _loadSession(scope: next, regenerate: false);
                      },
              ),
              Tooltip(
                message:
                    'Reconstruire ce bac à sable depuis le schéma d’écran UX actuel',
                child: OutlinedButton.icon(
                  key: const ValueKey('ux-preview-regenerate-btn'),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: _loading || _closing
                      ? null
                      : _confirmAndRegenerate,
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: const Text('Régénérer depuis UX'),
                ),
              ),
              if (session != null && Platform.isWindows)
                IconButton(
                  tooltip:
                      'Ouvrir le dossier sandboxé (${session.applicationDirectory.path})',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.folder_open_rounded, size: 18),
                  onPressed: _openSandboxInExplorer,
                ),
              FilledButton.tonalIcon(
                key: const ValueKey('ux-preview-close-btn'),
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: _closing ? null : _closeDialog,
                icon: const Icon(Icons.close_rounded, size: 16),
                label: const Text('Fermer'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBody(
    ThemeData theme,
    ColorScheme colors,
    UxSuperDesignerPreviewSession? session,
  ) {
    if (_loading) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 12),
            Text('Préparation de l’aperçu SuperDesigner…'),
          ],
        ),
      );
    }

    if (_error != null || session == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline_rounded, size: 42, color: colors.error),
              const SizedBox(height: 10),
              Text(
                'Impossible de préparer l’aperçu SuperDesigner :\n${_error ?? ''}',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: () => _loadSession(scope: _scope, regenerate: false),
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('Réessayer'),
              ),
            ],
          ),
        ),
      );
    }

    return SuperDesignerApp(
      key: ValueKey('ux-preview-sd-app-$_mountGeneration'),
      persistRepository: true,
      embedded: true,
      applicationDirectory: session.applicationDirectory,
      applicationStore: session.applicationStore,
      initialLocation: session.initialLocation,
      sessionController: _sessionController,
      pickDirectory: widget.pickDirectory,
    );
  }
}
