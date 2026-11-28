/// Shell Desktop principal de `super_backend_editor` ([BackendEditorShell]) :
/// barre d'application contextuelle (sélecteur de domaine, environnement actif,
/// statut du serveur HTTP local, import/ré-import Design, IA et paramètres de
/// thème), `NavigationRail` à 6 sections et volet latéral d'assistant IA
/// redimensionnable.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show AppThemeSettings, ThemeSettingsDialog;

import '../models/backend_coherence_issue.dart';
import '../models/backend_domain_project.dart';
import '../models/backend_overlay_config.dart';
import '../models/domain_design_spec.dart';
import '../services/backend_editor_controller.dart';
import 'ai/backend_ai_chat_pane.dart';
import 'dialogs/import_domain_design_dialog.dart';
import 'dialogs/reimport_diff_preview_dialog.dart';
import 'views/api_playground_view.dart';
import 'views/business_logic_studio_view.dart';
import 'views/data_studio_view.dart';
import 'views/design_explorer_view.dart';
import 'views/domain_overview_view.dart';
import 'views/super_designer_bridge_view.dart';

IconData _iconForSection(BackendEditorSection section, {required bool selected}) =>
    switch (section) {
      BackendEditorSection.overview =>
        selected ? Icons.dashboard_rounded : Icons.dashboard_outlined,
      BackendEditorSection.designExplorer =>
        selected ? Icons.architecture_rounded : Icons.architecture_outlined,
      BackendEditorSection.dataStudio =>
        selected ? Icons.storage_rounded : Icons.storage_outlined,
      BackendEditorSection.businessLogic =>
        selected ? Icons.code_rounded : Icons.code_outlined,
      BackendEditorSection.apiPlayground =>
        selected ? Icons.http_rounded : Icons.http_outlined,
      BackendEditorSection.superDesignerBridge =>
        selected ? Icons.cable_rounded : Icons.cable_outlined,
    };

/// Shell principal de l'atelier Desktop `SuperBackendEditor`.
class BackendEditorShell extends StatefulWidget {
  /// Crée le shell connecté au [controller].
  const BackendEditorShell({
    required this.controller,
    this.themeSettings,
    this.defaultSeedColor = const Color(0xFF0F766E),
    this.onThemeSettingsChanged,
    this.initialSpecForgeWorkspacePath,
    super.key,
  });

  /// Contrôleur réactif orchestrant les domaines, le runtime et l'IA.
  final BackendEditorController controller;

  /// Paramètres de thème réactifs (mode clair/sombre/système et couleur seed).
  final ValueListenable<AppThemeSettings>? themeSettings;

  /// Couleur seed par défaut utilisée pour la réinitialisation.
  final Color defaultSeedColor;

  /// Callback appelé lors de la modification des paramètres de thème.
  final ValueChanged<AppThemeSettings>? onThemeSettingsChanged;

  /// Chemin initial optionnel proposé dans le dialogue d'import `SuperSpecForge`.
  final String? initialSpecForgeWorkspacePath;

  @override
  State<BackendEditorShell> createState() => _BackendEditorShellState();
}

class _BackendEditorShellState extends State<BackendEditorShell> {
  bool _showAiPane = false;
  double _aiPaneWidth = 390;

  Future<void> _openImportFlow() async {
    final selection = await showImportDomainDesignDialog(
      context,
      importer: widget.controller.importer,
      initialSpecForgeWorkspacePath: widget.initialSpecForgeWorkspacePath,
    );
    if (selection == null || !mounted) return;

    try {
      final preview = await widget.controller.prepareImportOrPreview(
        selection.spec,
        sourceLabel: selection.sourceLabel,
        notes: selection.notes,
      );
      if (!mounted) return;

      if (preview != null) {
        final confirmed = await showReimportDiffPreviewDialog(
          context,
          preview: preview,
        );
        if (!confirmed || !mounted) return;
      }

      await widget.controller.commitImport(
        selection.spec,
        sourceLabel: selection.sourceLabel,
        notes: selection.notes,
      );
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              preview == null
                  ? 'Domaine « ${selection.spec.domain.name} » importé avec succès.'
                  : 'Domaine « ${selection.spec.domain.name} » mis à jour sans perte de câblage.',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Échec de l’import Design : $error'),
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
  }

  Future<void> _promptSwitchWorkspace(BuildContext context) async {
    final textController = TextEditingController(
      text: widget.controller.workspaceStore.rootDirectory.path,
    );
    final chosenPath = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Dossier Workspace Backend'),
        content: SizedBox(
          width: 480,
          child: TextField(
            key: const ValueKey('shell-workspace-path-field'),
            controller: textController,
            decoration: const InputDecoration(
              labelText: 'Chemin du dossier workspace',
              border: OutlineInputBorder(),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Annuler'),
          ),
          FilledButton(
            key: const ValueKey('shell-workspace-confirm-btn'),
            onPressed: () =>
                Navigator.of(dialogContext).pop(textController.text.trim()),
            child: const Text('Ouvrir'),
          ),
        ],
      ),
    );
    textController.dispose();
    if (chosenPath == null || chosenPath.isEmpty || !mounted) return;
    await widget.controller.switchWorkspaceDirectory(Directory(chosenPath));
  }

  String? _resolveFocusedTargetForAi() {
    final ctrl = widget.controller;
    return switch (ctrl.activeSection) {
      BackendEditorSection.dataStudio => ctrl.focusedCollectionId,
      BackendEditorSection.businessLogic => ctrl.focusedScriptPath,
      BackendEditorSection.apiPlayground => ctrl.focusedEndpointId,
      _ => null,
    };
  }

  void _openCollectionForModel(ImportedContractEntry model) {
    final project = widget.controller.activeProject;
    if (project == null) return;
    final col = project.overlay.collections
        .where((c) => c.contractEntryId == model.entryId)
        .firstOrNull;
    widget.controller.selectSection(
      BackendEditorSection.dataStudio,
      collectionId: col?.id ?? model.entryId,
    );
  }

  void _openEndpointForUseCase(ImportedUseCaseSpec useCase) {
    final project = widget.controller.activeProject;
    if (project == null) return;
    final ep = project.overlay.endpoints
        .where((e) => e.useCaseId == useCase.id)
        .firstOrNull;
    widget.controller.selectSection(
      BackendEditorSection.apiPlayground,
      endpointId: ep?.id,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;
        final project = ctrl.activeProject;
        final colors = Theme.of(context).colorScheme;

        return Scaffold(
          key: const ValueKey('backend-editor-shell'),
          appBar: _buildAppBar(context, ctrl, project, colors),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (ctrl.isBusy) const LinearProgressIndicator(minHeight: 2),
              if (ctrl.lastError != null)
                MaterialBanner(
                  backgroundColor: colors.errorContainer,
                  content: Text(
                    ctrl.lastError!,
                    style: TextStyle(color: colors.onErrorContainer),
                  ),
                  leading: Icon(
                    Icons.error_outline_rounded,
                    color: colors.onErrorContainer,
                  ),
                  actions: [
                    TextButton(
                      onPressed: ctrl.clearError,
                      child: Text(
                        'Fermer',
                        style: TextStyle(color: colors.onErrorContainer),
                      ),
                    ),
                  ],
                ),
              Expanded(
                child: ctrl.isInitializing
                    ? const Center(child: CircularProgressIndicator())
                    : project == null
                    ? _buildEmptyWorkspaceState(context, colors)
                    : _buildActiveStudioBody(context, ctrl, project, colors),
              ),
            ],
          ),
        );
      },
    );
  }

  PreferredSizeWidget _buildAppBar(
    BuildContext context,
    BackendEditorController ctrl,
    BackendDomainProject? project,
    ColorScheme colors,
  ) {
    final errorCount = ctrl.coherenceIssues
        .where((i) => i.severity == BackendIssueSeverity.error)
        .length;
    final warningCount = ctrl.coherenceIssues
        .where((i) => i.severity == BackendIssueSeverity.warning)
        .length;

    return AppBar(
      titleSpacing: 14,
      title: Row(
        children: [
          Icon(Icons.dns_rounded, size: 20, color: colors.primary),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              project == null
                  ? 'SuperBackendEditor'
                  : 'SuperBackendEditor › ${project.domainName}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (ctrl.domainSummaries.length > 1 && project != null) ...[
            const SizedBox(width: 12),
            DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                key: const ValueKey('shell-domain-selector'),
                value: project.domainCode,
                isDense: true,
                items: [
                  for (final summary in ctrl.domainSummaries)
                    DropdownMenuItem<String>(
                      value: summary.domainCode,
                      child: Text(summary.domainCode),
                    ),
                ],
                onChanged: (nextCode) {
                  if (nextCode != null && nextCode != project.domainCode) {
                    unawaited(ctrl.selectDomain(nextCode));
                  }
                },
              ),
            ),
          ],
          if (project != null && project.designSpec.environments.isNotEmpty) ...[
            const SizedBox(width: 12),
            _buildEnvironmentChipSelector(project, ctrl, colors),
          ],
        ],
      ),
      actions: [
        if (project != null && (errorCount > 0 || warningCount > 0))
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: ActionChip(
              key: const ValueKey('shell-coherence-badge'),
              avatar: Icon(
                errorCount > 0
                    ? Icons.error_outline_rounded
                    : Icons.warning_amber_rounded,
                size: 16,
                color: errorCount > 0 ? colors.error : Colors.orange,
              ),
              label: Text(
                errorCount > 0
                    ? '$errorCount err · $warningCount avert.'
                    : '$warningCount avert.',
              ),
              onPressed: () => ctrl.selectSection(BackendEditorSection.overview),
            ),
          ),
        if (project != null)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ActionChip(
              key: const ValueKey('shell-http-status-chip'),
              avatar: Icon(
                ctrl.isHttpServerRunning
                    ? Icons.play_circle_fill_rounded
                    : Icons.stop_circle_outlined,
                size: 16,
                color: ctrl.isHttpServerRunning
                    ? Colors.green
                    : colors.onSurfaceVariant,
              ),
              label: Text(
                ctrl.isHttpServerRunning
                    ? (ctrl.httpServerBaseUri?.toString() ?? 'HTTP actif')
                    : 'HTTP :${project.overlay.server.port} (arrêté)',
              ),
              tooltip: ctrl.isHttpServerRunning
                  ? 'Arrêter le serveur HTTP local'
                  : 'Démarrer le serveur HTTP local',
              onPressed: () => unawaited(ctrl.toggleHttpServer()),
            ),
          ),
        FilledButton.tonalIcon(
          key: const ValueKey('shell-import-design-btn'),
          onPressed: _openImportFlow,
          icon: const Icon(Icons.file_download_outlined, size: 18),
          label: Text(project == null ? 'Importer Design' : 'Importer / Maj'),
        ),
        const SizedBox(width: 6),
        if (project != null)
          IconButton(
            key: const ValueKey('shell-toggle-ai-btn'),
            tooltip: _showAiPane
                ? 'Masquer l’assistant IA Backend'
                : 'Ouvrir l’assistant IA Backend',
            isSelected: _showAiPane,
            icon: const Icon(Icons.auto_awesome_outlined),
            selectedIcon: Icon(
              Icons.auto_awesome_rounded,
              color: colors.primary,
            ),
            onPressed: () => setState(() => _showAiPane = !_showAiPane),
          ),
        IconButton(
          key: const ValueKey('shell-workspace-btn'),
          tooltip:
              'Workspace : ${ctrl.workspaceStore.rootDirectory.path}',
          icon: const Icon(Icons.folder_open_rounded),
          onPressed: () => _promptSwitchWorkspace(context),
        ),
        if (widget.themeSettings != null &&
            widget.onThemeSettingsChanged != null)
          IconButton(
            key: const ValueKey('shell-settings-btn'),
            tooltip: 'Paramètres',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => ThemeSettingsDialog.show(
              context,
              settingsListenable: widget.themeSettings!,
              defaultSeedColor: widget.defaultSeedColor,
              onChanged: widget.onThemeSettingsChanged!,
            ),
          ),
        const SizedBox(width: 8),
      ],
    );
  }

  Widget _buildEnvironmentChipSelector(
    BackendDomainProject project,
    BackendEditorController ctrl,
    ColorScheme colors,
  ) {
    final envs = project.designSpec.environments;
    final activeId =
        project.overlay.activeEnvironmentId ?? envs.first.id;
    final currentValidId = envs.any((e) => e.id == activeId)
        ? activeId
        : envs.first.id;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          key: const ValueKey('shell-env-selector'),
          value: currentValidId,
          isDense: true,
          items: [
            for (final env in envs)
              DropdownMenuItem<String>(
                value: env.id,
                child: Text('Env : ${env.environmentCode}'),
              ),
          ],
          onChanged: (envId) => unawaited(ctrl.selectActiveEnvironment(envId)),
        ),
      ),
    );
  }

  Widget _buildEmptyWorkspaceState(BuildContext context, ColorScheme colors) {
    final theme = Theme.of(context);
    return Center(
      key: const ValueKey('shell-empty-state'),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: Card(
          margin: const EdgeInsets.all(24),
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(
                  radius: 30,
                  backgroundColor: colors.primaryContainer,
                  child: Icon(
                    Icons.dns_rounded,
                    size: 32,
                    color: colors.onPrimaryContainer,
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  'Bienvenue dans SuperBackendEditor',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Importez la spécification Design d’un domaine fonctionnel depuis un '
                  'workspace SuperSpecForge (domains/catalog.json, état courant ou jalon '
                  'd’itération) ou un fichier portable .domain-design.json pour provisionner '
                  'automatiquement SQLite, les handlers QuickJS, le serveur HTTP REST/CQRS '
                  'et le pont SuperDesigner.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 24),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  alignment: WrapAlignment.center,
                  children: [
                    FilledButton.icon(
                      key: const ValueKey('empty-import-design-btn'),
                      onPressed: _openImportFlow,
                      icon: const Icon(Icons.file_download_outlined),
                      label: const Text('Importer une spec Design de domaine'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _promptSwitchWorkspace(context),
                      icon: const Icon(Icons.folder_open_rounded),
                      label: const Text('Changer de dossier workspace'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActiveStudioBody(
    BuildContext context,
    BackendEditorController ctrl,
    BackendDomainProject project,
    ColorScheme colors,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final extendedRail = constraints.maxWidth >= 1280;
        final maxAiWidth = (constraints.maxWidth * 0.45).clamp(300.0, 560.0);
        final effectiveAiWidth = _aiPaneWidth.clamp(300.0, maxAiWidth);

        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            NavigationRail(
              key: const ValueKey('shell-navigation-rail'),
              extended: extendedRail,
              selectedIndex: ctrl.activeSection.index,
              onDestinationSelected: (index) =>
                  ctrl.selectSection(BackendEditorSection.values[index]),
              labelType: extendedRail
                  ? NavigationRailLabelType.none
                  : NavigationRailLabelType.all,
              destinations: [
                for (final section in BackendEditorSection.values)
                  NavigationRailDestination(
                    icon: Icon(
                      _iconForSection(section, selected: false),
                      key: ValueKey('nav-rail-${section.name}'),
                    ),
                    selectedIcon: Icon(
                      _iconForSection(section, selected: true),
                      key: ValueKey('nav-rail-${section.name}'),
                    ),
                    label: Text(section.label),
                  ),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(
              child: _buildActiveSectionView(context, ctrl, project),
            ),
            if (_showAiPane) ...[
              MouseRegion(
                cursor: SystemMouseCursors.resizeLeftRight,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragUpdate: (details) {
                    setState(() {
                      _aiPaneWidth = (_aiPaneWidth - details.delta.dx).clamp(
                        300.0,
                        maxAiWidth,
                      );
                    });
                  },
                  child: Container(
                    width: 6,
                    color: colors.outlineVariant.withValues(alpha: 0.45),
                  ),
                ),
              ),
              SizedBox(
                width: effectiveAiWidth,
                child: BackendAiChatPane(
                  key: ValueKey('ai-chat-pane-${project.domainCode}'),
                  project: project,
                  aiService: ctrl.aiService,
                  messages: ctrl.chatMessages,
                  onMessagesChanged: (next) =>
                      unawaited(ctrl.updateChatMessages(next)),
                  focusedTargetId: _resolveFocusedTargetForAi(),
                  onCollapse: () => setState(() => _showAiPane = false),
                  onApplySuggestion: (suggestion) async {
                    final summary = await ctrl.applyAiSuggestion(suggestion);
                    if (!context.mounted) return;
                    ScaffoldMessenger.maybeOf(context)
                      ?..hideCurrentSnackBar()
                      ..showSnackBar(
                        SnackBar(
                          content: Text(summary),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                  },
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildActiveSectionView(
    BuildContext context,
    BackendEditorController ctrl,
    BackendDomainProject project,
  ) {
    final service = ctrl.backendService;
    final engine = ctrl.quickJsEngine;
    final router = ctrl.httpRouter;
    final server = ctrl.httpServer;

    return switch (ctrl.activeSection) {
      BackendEditorSection.overview => DomainOverviewView(
        key: ValueKey('view-overview-${project.domainCode}'),
        project: project,
        coherenceIssues: ctrl.coherenceIssues,
        collectionRowCounts: ctrl.collectionRowCounts,
        isHttpServerRunning: ctrl.isHttpServerRunning,
        httpServerBaseUri: ctrl.httpServerBaseUri,
        onReimportRequested: _openImportFlow,
        onSelectActiveEnvironment: (envId) =>
            unawaited(ctrl.selectActiveEnvironment(envId)),
        onSavePlainEnvOverride: (envId, key, val) =>
            unawaited(ctrl.savePlainEnvOverride(envId, key, val)),
        onSaveLocalSecret: (envId, key, val) =>
            unawaited(ctrl.saveLocalSecret(envId, key, val)),
        onNavigateToIssue: ctrl.navigateToCoherenceIssue,
      ),
      BackendEditorSection.designExplorer => DesignExplorerView(
        key: ValueKey('view-design-explorer-${project.domainCode}'),
        designSpec: project.designSpec,
        onOpenCollectionForModel: _openCollectionForModel,
        onOpenEndpointForUseCase: _openEndpointForUseCase,
      ),
      BackendEditorSection.dataStudio =>
        service == null
            ? const Center(child: CircularProgressIndicator())
            : DataStudioView(
                key: ValueKey('view-data-studio-${project.domainCode}'),
                project: project,
                backendService: service,
                initialSelectedCollectionId: ctrl.focusedCollectionId,
                onUpdateCollectionConfig: (cfg) =>
                    unawaited(ctrl.upsertCollectionConfig(cfg)),
                onSeedCollection: (colName, {required count, required clearExisting}) =>
                    ctrl.seedCollection(
                      colName,
                      count: count,
                      clearExisting: clearExisting,
                    ),
                onDataMutated: () => unawaited(ctrl.refreshCountsAndCoherence()),
              ),
      BackendEditorSection.businessLogic =>
        engine == null
            ? const Center(child: CircularProgressIndicator())
            : BusinessLogicStudioView(
                key: ValueKey('view-business-logic-${project.domainCode}'),
                project: project,
                quickJsEngine: engine,
                initialSelectedScriptPath: ctrl.focusedScriptPath,
                onLoadScript: ctrl.loadScript,
                onSaveScript: (path, source) => ctrl.saveScript(path, source),
                onUpsertScriptBinding: (BackendScriptBinding binding, {String? initialJsSource}) async {
                  final js =
                      initialJsSource ??
                      await ctrl.loadScript(binding.scriptPath) ??
                      '';
                  await ctrl.saveScript(
                    binding.scriptPath,
                    js,
                    binding: binding,
                  );
                },
              ),
      BackendEditorSection.apiPlayground =>
        (router == null || server == null)
            ? const Center(child: CircularProgressIndicator())
            : ApiPlaygroundView(
                key: ValueKey('view-api-playground-${project.domainCode}'),
                project: project,
                router: router,
                httpServer: server,
                initialSelectedEndpointId: ctrl.focusedEndpointId,
                onUpdateServerConfig: (cfg) =>
                    unawaited(ctrl.updateServerConfig(cfg)),
                onUpdateEndpointConfig: (cfg) =>
                    unawaited(ctrl.upsertEndpointConfig(cfg)),
                onToggleServer: ctrl.toggleHttpServer,
              ),
      BackendEditorSection.superDesignerBridge =>
        service == null
            ? const Center(child: CircularProgressIndicator())
            : SuperDesignerBridgeView(
                key: ValueKey('view-bridge-${project.domainCode}'),
                project: project,
                backendService: service,
                onSaveExportPath: (path) =>
                    unawaited(ctrl.saveSuperDesignerExportPath(path)),
              ),
    };
  }
}
