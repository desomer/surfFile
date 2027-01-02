/// Fenêtre modale d'aperçu et d'édition interactive `SuperDesigner` d'un écran,
/// document ou cadre du Wizard UX ([UxSuperDesignerPreviewDialog]).
///
/// Héberge une instance complète de [SuperDesignerApp] connectée au dossier
/// sandboxé persistant du projet, avec action de régénération explicite depuis
/// la spécification UX courante.
library;

import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:super_designer/super_designer.dart';

import '../../models/business_object_model_preferences.dart';
import '../../models/spec_forge_project.dart';
import '../../models/ux/ux_document_spec.dart';
import '../../models/ux/ux_screen_spec.dart';
import '../../models/ux/ux_shell_spec.dart';
import '../../services/ux_super_designer_preview_service.dart';
import '../spec_forge_glass.dart';
import 'ux_super_designer_ai_context_dialog.dart';

/// Affiche la modale d'aperçu `SuperDesigner` pour l'écran [screen] de [project].
Future<void> showUxSuperDesignerPreviewDialog(
  BuildContext context, {
  required Directory workspaceRoot,
  required SpecForgeProject project,
  required UxScreenSpec screen,
  bool wholeProject = true,
  BusinessObjectModelPreferences? modelPreferences,
  DirectoryPickerCallback? pickDirectory,
}) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (_) => UxSuperDesignerPreviewDialog(
    workspaceRoot: workspaceRoot,
    project: project,
    screen: screen,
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
  bool wholeProject = true,
  BusinessObjectModelPreferences? modelPreferences,
  DirectoryPickerCallback? pickDirectory,
}) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (_) => UxSuperDesignerPreviewDialog.forDocument(
    workspaceRoot: workspaceRoot,
    project: project,
    document: document,
    wholeProject: wholeProject,
    modelPreferences: modelPreferences,
    pickDirectory: pickDirectory,
  ),
);

/// Affiche la modale d'aperçu `SuperDesigner` pour un cadre applicatif [shell] de [project].
Future<void> showUxShellSuperDesignerPreviewDialog(
  BuildContext context, {
  required Directory workspaceRoot,
  required SpecForgeProject project,
  UxShellSpec? shell,
  bool wholeProject = true,
  BusinessObjectModelPreferences? modelPreferences,
  DirectoryPickerCallback? pickDirectory,
}) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (_) => UxSuperDesignerPreviewDialog.forShell(
    workspaceRoot: workspaceRoot,
    project: project,
    shell: shell,
    wholeProject: wholeProject,
    modelPreferences: modelPreferences,
    pickDirectory: pickDirectory,
  ),
);

/// Boîte de dialogue modale plein cadre embarquant [SuperDesignerApp] pour un écran, document ou cadre UX.
class UxSuperDesignerPreviewDialog extends StatefulWidget {
  /// Crée la boîte de dialogue d'aperçu `SuperDesigner` pour un écran UX.
  const UxSuperDesignerPreviewDialog({
    required this.workspaceRoot,
    required this.project,
    required UxScreenSpec this.screen,
    this.wholeProject = true,
    this.modelPreferences,
    this.pickDirectory,
    this.aiResponseGenerator,
    super.key,
  }) : document = null,
       shell = null,
       _isShellMode = false;

  /// Crée la boîte de dialogue d'aperçu `SuperDesigner` pour un document A4 UX.
  const UxSuperDesignerPreviewDialog.forDocument({
    required this.workspaceRoot,
    required this.project,
    required UxDocumentSpec this.document,
    this.wholeProject = true,
    this.modelPreferences,
    this.pickDirectory,
    this.aiResponseGenerator,
    super.key,
  }) : screen = null,
       shell = null,
       _isShellMode = false;

  /// Crée la boîte de dialogue d'aperçu `SuperDesigner` pour un cadre applicatif (Shell).
  const UxSuperDesignerPreviewDialog.forShell({
    required this.workspaceRoot,
    required this.project,
    this.shell,
    this.wholeProject = true,
    this.modelPreferences,
    this.pickDirectory,
    this.aiResponseGenerator,
    super.key,
  }) : screen = null,
       document = null,
       _isShellMode = true;

  /// Dossier racine du workspace `super_spec_forge` où stocker le sandbox.
  final Directory workspaceRoot;

  /// Projet de spécification courant.
  final SpecForgeProject project;

  /// Écran UX ciblé par l'aperçu (exclusif avec [document] et [shell]).
  final UxScreenSpec? screen;

  /// Document UX A4 ciblé par l'aperçu (exclusif avec [screen] et [shell]).
  final UxDocumentSpec? document;

  /// Cadre applicatif ciblé par l'aperçu en mode Shell.
  final UxShellSpec? shell;

  final bool _isShellMode;

  /// Indique si le bac à sable consolide toutes les features du projet (`true`) ou cible la feature active (`false`).
  final bool wholeProject;

  /// Préférences de modélisation appliquées aux JSON Schemas et seeds.
  final BusinessObjectModelPreferences? modelPreferences;

  /// Sélecteur de dossier injectable (tests).
  final DirectoryPickerCallback? pickDirectory;

  /// Générateur de réponse IA injectable transmis à [SuperDesignerApp] (tests).
  final Future<String> Function(String prompt)? aiResponseGenerator;

  String get _targetCode =>
      _isShellMode ? 'CADRE' : (document?.code ?? screen?.code ?? 'UX');
  String get _targetName => _isShellMode
      ? (shell?.name ?? 'Cadre applicatif')
      : (document?.name ?? screen?.name ?? 'Aperçu');
  bool get _isDocument => document != null;

  @override
  State<UxSuperDesignerPreviewDialog> createState() =>
      _UxSuperDesignerPreviewDialogState();
}

class _UxSuperDesignerPreviewDialogState
    extends State<UxSuperDesignerPreviewDialog> {
  late final SandboxedApplicationStore _isolatedAppStore =
      UxSuperDesignerPreviewService.createIsolatedApplicationStore();
  final SuperDesignerSessionController _sessionController =
      SuperDesignerSessionController();

  UxSuperDesignerPreviewSession? _session;
  bool _loading = true;
  bool _closing = false;
  bool _fullscreen = false;
  String? _error;
  int _mountGeneration = 0;

  @override
  void initState() {
    super.initState();
    _loadSession(regenerateScope: UxPreviewRegenerateScope.none);
  }

  @override
  void dispose() {
    _sessionController.stopAutoImprove();
    _sessionController.dispose();
    super.dispose();
  }

  Future<void> _loadSession({
    UxPreviewRegenerateScope regenerateScope = UxPreviewRegenerateScope.none,
    String? targetPageIdOverride,
  }) async {
    final isFullRegenerate =
        regenerateScope == UxPreviewRegenerateScope.wholeProject;
    // Vide et démonte d'abord l'instance SuperDesignerApp active afin de libérer
    // proprement les stores disque sur Windows avant toute régénération.
    if (_session != null) {
      if (!isFullRegenerate) {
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
      final prepared = widget._isShellMode
          ? await UxSuperDesignerPreviewService.prepareShellSession(
              workspaceRoot: widget.workspaceRoot,
              project: widget.project,
              shell: widget.shell,
              wholeProject: widget.wholeProject,
              regenerateScope: regenerateScope,
              modelPreferencesOverride: widget.modelPreferences,
              applicationStore: _isolatedAppStore,
            )
          : (widget.document != null
                ? await UxSuperDesignerPreviewService.prepareDocumentSession(
                    workspaceRoot: widget.workspaceRoot,
                    project: widget.project,
                    document: widget.document!,
                    wholeProject: widget.wholeProject,
                    regenerateScope: regenerateScope,
                    targetPageIdOverride: targetPageIdOverride,
                    modelPreferencesOverride: widget.modelPreferences,
                    applicationStore: _isolatedAppStore,
                  )
                : await UxSuperDesignerPreviewService.prepareSession(
                    workspaceRoot: widget.workspaceRoot,
                    project: widget.project,
                    screen: widget.screen!,
                    wholeProject: widget.wholeProject,
                    regenerateScope: regenerateScope,
                    targetPageIdOverride: targetPageIdOverride,
                    modelPreferencesOverride: widget.modelPreferences,
                    applicationStore: _isolatedAppStore,
                  ));
      if (!mounted) return;
      setState(() {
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

  String get _activeFeatureShortLabel {
    final code = widget.project.activeFeature.code.trim();
    return code.isNotEmpty ? code : 'la FEAT';
  }

  String get _currentTargetButtonLabel => widget._isShellMode
      ? 'Régénérer ce cadre'
      : (widget._isDocument ? 'Régénérer ce document' : 'Régénérer cet écran');

  bool get _canRegenerateActiveFeature =>
      !widget.project.hasSingleDefaultFeature && widget.wholeProject;

  Future<void> _openRegenerateChoicesDialog() async {
    if (_loading || _closing || _sessionController.vibeAutomation.isRunning) {
      return;
    }
    final livePage = !widget._isShellMode
        ? _sessionController.resolveActiveSpecBridgePage()
        : null;
    final activeCode = (livePage != null && livePage.code.trim().isNotEmpty)
        ? livePage.code.trim()
        : widget._targetCode;
    final activeName = (livePage != null && livePage.name.trim().isNotEmpty)
        ? livePage.name.trim()
        : widget._targetName;

    final feature = widget.project.activeFeature;
    final featureCode = feature.code.trim();
    final featureDisplay = featureCode.isNotEmpty
        ? '$featureCode — ${feature.name}'
        : feature.name;
    final featurePageCount =
        feature.uxSpec.screens.length + feature.uxSpec.documents.length;
    final countHint = featurePageCount > 0
        ? ' ($featurePageCount écran${featurePageCount > 1 ? 's' : ''}/document${featurePageCount > 1 ? 's' : ''})'
        : '';

    final chosen = await showDialog<UxPreviewRegenerateScope>(
      context: context,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        final colors = theme.colorScheme;
        return AlertDialog(
          key: const ValueKey('ux-preview-regenerate-choices-dialog'),
          title: Row(
            children: [
              Icon(Icons.refresh_rounded, size: 20, color: colors.primary),
              const SizedBox(width: 8),
              const Expanded(
                child: Text('Régénérer depuis la spécification UX'),
              ),
            ],
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Choisis le périmètre à reconstruire dans le bac à sable :',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                _RegenerateChoiceTile(
                  key: const ValueKey(
                    'ux-preview-regenerate-choice-currentTarget',
                  ),
                  icon: Icons.refresh_rounded,
                  title: _currentTargetButtonLabel,
                  description:
                      'Reconstruit uniquement « $activeCode — $activeName ». '
                      'Conserve les autres écrans, features et données des repositories.',
                  onTap: () => Navigator.of(
                    ctx,
                  ).pop(UxPreviewRegenerateScope.currentTarget),
                ),
                if (_canRegenerateActiveFeature) ...[
                  const SizedBox(height: 8),
                  _RegenerateChoiceTile(
                    key: const ValueKey(
                      'ux-preview-regenerate-choice-activeFeature',
                    ),
                    icon: Icons.layers_outlined,
                    title: 'Régénérer $_activeFeatureShortLabel',
                    description:
                        'Reconstruit toutes les pages de « $featureDisplay »$countHint. '
                        'Conserve les autres features et données des repositories.',
                    onTap: () => Navigator.of(
                      ctx,
                    ).pop(UxPreviewRegenerateScope.activeFeature),
                  ),
                ],
                const SizedBox(height: 8),
                _RegenerateChoiceTile(
                  key: const ValueKey(
                    'ux-preview-regenerate-choice-wholeProject',
                  ),
                  icon: Icons.restart_alt_rounded,
                  title: 'Tout régénérer',
                  description:
                      'Réinitialise intégralement le bac à sable (toutes les pages, cadres, '
                      'thème et données seed). Les retouches locales seront perdues.',
                  isDestructive: true,
                  onTap: () => Navigator.of(
                    ctx,
                  ).pop(UxPreviewRegenerateScope.wholeProject),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              key: const ValueKey('ux-preview-regenerate-choices-cancel-btn'),
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Annuler'),
            ),
          ],
        );
      },
    );
    if (chosen == null || !mounted) return;
    await _confirmAndRegenerate(chosen);
  }

  void _startAutoImprove() {
    if (_loading || _closing || _session == null) return;
    if (_sessionController.vibeAutomation.isRunning) {
      _sessionController.stopAutoImprove();
      return;
    }
    unawaited(_sessionController.startAutoImprove());
  }

  Future<void> _confirmAndRegenerate(UxPreviewRegenerateScope scope) async {
    final livePage = !widget._isShellMode
        ? _sessionController.resolveActiveSpecBridgePage()
        : null;
    final activePageId = livePage?.pageId;
    final activeCode = (livePage != null && livePage.code.trim().isNotEmpty)
        ? livePage.code.trim()
        : widget._targetCode;
    final activeName = (livePage != null && livePage.name.trim().isNotEmpty)
        ? livePage.name.trim()
        : widget._targetName;

    final feature = widget.project.activeFeature;
    final featureCode = feature.code.trim();
    final featureDisplay = featureCode.isNotEmpty
        ? '$featureCode — ${feature.name}'
        : feature.name;
    final featurePageCount =
        feature.uxSpec.screens.length + feature.uxSpec.documents.length;

    final String title;
    final String body;
    final String confirmLabel;
    final bool isDestructive;

    switch (scope) {
      case UxPreviewRegenerateScope.currentTarget:
        final kindLabel = widget._isShellMode
            ? 'le cadre applicatif UX'
            : (widget._isDocument
                  ? 'le document A4 UX'
                  : 'l’écran UX en cours');
        title = widget._isShellMode
            ? 'Régénérer uniquement ce cadre ?'
            : (widget._isDocument
                  ? 'Régénérer uniquement ce document ?'
                  : 'Régénérer uniquement cet écran ?');
        body =
            'Seul $kindLabel « $activeCode — $activeName » sera reconstruit '
            'à partir de la spécification UX actuelle.\n\n'
            'Les retouches visuelles des autres écrans, les autres features et '
            'les données saisies dans les repositories seront conservées.';
        confirmLabel = 'Régénérer';
        isDestructive = false;
      case UxPreviewRegenerateScope.activeFeature:
        title = 'Régénérer la feature $_activeFeatureShortLabel ?';
        final countHint = featurePageCount > 0
            ? ' ($featurePageCount écran${featurePageCount > 1 ? 's' : ''}/document${featurePageCount > 1 ? 's' : ''})'
            : '';
        body =
            'Toutes les pages de la feature active « $featureDisplay »$countHint '
            'seront reconstruites à partir de leur spécification UX actuelle.\n\n'
            'Les écrans des autres features ainsi que les données saisies dans '
            'les repositories seront conservés.';
        confirmLabel = 'Régénérer $_activeFeatureShortLabel';
        isDestructive = false;
      case UxPreviewRegenerateScope.wholeProject:
        title = 'Tout régénérer depuis la spécification UX ?';
        final scopeNote =
            widget.wholeProject && !widget.project.hasSingleDefaultFeature
            ? 'de toutes les features (${widget.project.totalFeatureCount}) du projet'
            : 'du projet';
        body =
            'L’intégralité du bac à sable sera supprimée puis reconstruite à '
            'partir de la spécification UX $scopeNote :\n'
            '• tous les écrans et documents A4 ;\n'
            '• tous les cadres applicatifs (Shells) et le thème ;\n'
            '• toutes les données des repositories (réinitialisées depuis les seeds).\n\n'
            'Toutes les retouches visuelles et données saisies dans l’aperçu seront perdues.';
        confirmLabel = 'Tout régénérer';
        isDestructive = true;
      case UxPreviewRegenerateScope.none:
        return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final colors = Theme.of(ctx).colorScheme;
        return AlertDialog(
          key: ValueKey('ux-preview-regenerate-confirm-dialog-${scope.name}'),
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(
              key: const ValueKey('ux-preview-regenerate-cancel-btn'),
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              key: const ValueKey('ux-preview-regenerate-confirm-btn'),
              style: isDestructive
                  ? FilledButton.styleFrom(
                      backgroundColor: colors.error,
                      foregroundColor: colors.onError,
                    )
                  : null,
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(confirmLabel),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) return;
    await _loadSession(
      regenerateScope: scope,
      targetPageIdOverride: activePageId,
    );
  }

  Future<void> _closeDialog() async {
    if (_closing) return;
    setState(() => _closing = true);
    _sessionController.stopAutoImprove();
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
      insetPadding: _fullscreen ? EdgeInsets.zero : const EdgeInsets.all(20),
      constraints: _fullscreen ? const BoxConstraints() : null,
      clipBehavior: Clip.antiAlias,
      shape: _fullscreen
          ? const RoundedRectangleBorder()
          : RoundedRectangleBorder(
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
      color: SpecForgeGlass.fill(colors),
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
          ListenableBuilder(
            listenable: _sessionController.vibeAutomation,
            builder: (context, _) {
              final autoRunning = _sessionController.vibeAutomation.isRunning;
              final autoProgress = _sessionController.vibeAutomation.progress;
              return Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Tooltip(
                    message:
                        'Voir le contexte IA généré par SuperSpecForge et utilisé par SuperDesigner (lecture seule)',
                    child: OutlinedButton.icon(
                      key: const ValueKey('ux-preview-ai-context-btn'),
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: _loading || _closing || session == null
                          ? null
                          : () => showUxSuperDesignerAiContextDialog(
                              context,
                              session: session,
                              sessionController: _sessionController,
                            ),
                      icon: const Icon(Icons.data_object_rounded, size: 16),
                      label: const Text('Contexte IA'),
                    ),
                  ),
                  Tooltip(
                    message:
                        'Régénérer depuis la spécification UX (écran courant, feature active ou tout le projet)',
                    child: OutlinedButton.icon(
                      key: const ValueKey('ux-preview-regenerate-btn'),
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: _loading || _closing || autoRunning
                          ? null
                          : _openRegenerateChoicesDialog,
                      icon: const Icon(Icons.refresh_rounded, size: 16),
                      label: const Text('Régénérer'),
                    ),
                  ),
                  Tooltip(
                    message: autoRunning
                        ? (autoProgress.currentStep != null
                              ? 'Amélioration auto en cours — Étape '
                                    '${autoProgress.displayStepNumber}/${autoProgress.totalSteps} : '
                                    '${autoProgress.currentStep!.label} (cliquer pour arrêter)'
                              : 'Arrêter la séquence d’amélioration auto')
                        : 'Lance automatiquement la suite de tâches IA du chat SuperDesigner : '
                              'Préparer depuis la spec → Compléter → Améliorer → Audit & correction → '
                              'Rendre interactif → Données réalistes',
                    child: autoRunning
                        ? OutlinedButton.icon(
                            key: const ValueKey('ux-preview-auto-improve-btn'),
                            style: OutlinedButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              foregroundColor: colors.error,
                              side: BorderSide(
                                color: colors.error.withValues(alpha: 0.6),
                              ),
                            ),
                            onPressed: _closing
                                ? null
                                : _sessionController.stopAutoImprove,
                            icon: SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: colors.error,
                              ),
                            ),
                            label: Text(
                              autoProgress.totalSteps > 0
                                  ? 'Arrêter (${autoProgress.displayStepNumber}/${autoProgress.totalSteps})'
                                  : 'Arrêter…',
                            ),
                          )
                        : FilledButton.tonalIcon(
                            key: const ValueKey('ux-preview-auto-improve-btn'),
                            style: FilledButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                            ),
                            onPressed: _loading || _closing || session == null
                                ? null
                                : _startAutoImprove,
                            icon: const Icon(
                              Icons.auto_awesome_rounded,
                              size: 16,
                            ),
                            label: const Text('Amélioration auto'),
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
                  IconButton.outlined(
                    key: const ValueKey('ux-preview-fullscreen-btn'),
                    tooltip: _fullscreen
                        ? 'Quitter le plein écran'
                        : 'Plein écran',
                    visualDensity: VisualDensity.compact,
                    onPressed: _closing
                        ? null
                        : () => setState(() => _fullscreen = !_fullscreen),
                    icon: Icon(
                      _fullscreen
                          ? Icons.fullscreen_exit_rounded
                          : Icons.fullscreen_rounded,
                      size: 18,
                    ),
                  ),
                ],
              );
            },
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
                onPressed: () =>
                    _loadSession(regenerateScope: UxPreviewRegenerateScope.none),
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
      customDesignGuide: session.customDesignGuide,
      pickDirectory: widget.pickDirectory,
      aiResponseGenerator: widget.aiResponseGenerator,
    );
  }
}

class _RegenerateChoiceTile extends StatelessWidget {
  const _RegenerateChoiceTile({
    required this.icon,
    required this.title,
    required this.description,
    required this.onTap,
    this.isDestructive = false,
    super.key,
  });

  final IconData icon;
  final String title;
  final String description;
  final VoidCallback onTap;
  final bool isDestructive;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final accent = isDestructive ? colors.error : colors.primary;
    final borderColor = isDestructive
        ? colors.error.withValues(alpha: 0.45)
        : colors.outlineVariant;
    final bgColor = isDestructive
        ? colors.errorContainer.withValues(alpha: 0.22)
        : colors.surfaceContainerLow;

    return Material(
      color: bgColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: borderColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(icon, size: 18, color: accent),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: isDestructive ? colors.error : colors.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      description,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
