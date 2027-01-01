/// Atelier de l'étape UX 6 : Audit de cohérence Métier↔UX, traçabilité et export vers SuperDesigner ([UxReviewExportView]).
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../../models/business_object_model_preferences.dart';
import '../../models/company_glossary.dart';
import '../../models/spec_coherence_issue.dart';
import '../../models/spec_forge_project.dart';
import '../../models/ux/ux_coherence_issue.dart';
import '../../models/ux/ux_forge_stage.dart';
import '../../services/exporters/spec_super_designer_exporter.dart';
import '../../services/exporters/ux_markdown_exporter.dart';
import '../../services/identity_memo.dart';
import '../../services/spec_forge_controller.dart';
import '../../services/ux_coherence_analyzer.dart';
import '../../services/ux_project_aggregator.dart';
import '../../services/ux_super_designer_preview_service.dart';
import '../spec_chat_focus.dart';
import '../workspace/json_schema_viewer_dialog.dart';
import '../workspace/markdown_viewer_dialog.dart';
import 'ux_stage_close_button.dart';

/// Vue d'audit de cohérence Métier↔UX, de prévisualisation des livrables UX et d'export SuperDesigner.
class UxReviewExportView extends StatefulWidget {
  /// Crée la vue connectée au [controller].
  const UxReviewExportView({
    required this.controller,
    this.buildFocusedWorkspace,
    this.markdownViewerSurfaceBuilder,
    this.markdownBrowserLauncher,
    super.key,
  });

  /// Contrôleur principal.
  final SpecForgeController controller;

  /// Assemble le volet IA avec la revue et ses diagnostics ciblables.
  final SpecChatFocusWorkspaceBuilder? buildFocusedWorkspace;

  /// Constructeur optionnel pour remplacer la WebView dans le visualisateur Markdown (tests).
  final SpecMarkdownViewerSurfaceBuilder? markdownViewerSurfaceBuilder;

  /// Lanceur navigateur optionnel pour l'ouverture du `.html` généré (tests).
  final SpecMarkdownBrowserLauncher? markdownBrowserLauncher;

  @override
  State<UxReviewExportView> createState() => _UxReviewExportViewState();
}

/// Projection UX du projet entier, constats et livrables qui en découlent.
typedef _UxReview = ({
  SpecForgeProject project,
  List<UxCoherenceIssue> allIssues,
  SuperDesignerExportBundle bundle,
  String uxMarkdown,
  String designMd,
  String sdPrompt,
  String bundlePreview,
  String uxJson,
});

class _UxReviewExportViewState extends State<UxReviewExportView> {
  final _reviewMemo = IdentityMemo<_UxReview?>();
  final _featureIssuesMemo = IdentityMemo<List<UxCoherenceIssue>>();

  SpecForgeController get controller => widget.controller;
  SpecChatFocusWorkspaceBuilder? get buildFocusedWorkspace =>
      widget.buildFocusedWorkspace;
  SpecMarkdownViewerSurfaceBuilder? get markdownViewerSurfaceBuilder =>
      widget.markdownViewerSurfaceBuilder;
  SpecMarkdownBrowserLauncher? get markdownBrowserLauncher =>
      widget.markdownBrowserLauncher;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => _buildContent(context),
    );
  }

  _UxReview? _computeReview(
    CompanyGlossary companyGlossary,
    BusinessObjectModelPreferences modelPreferences,
  ) {
    final project = controller.consolidatedUxProject;
    if (project == null) return null;
    final localIssues = UxCoherenceAnalyzer.analyze(
      project,
      companyGlossary: companyGlossary,
    );
    final localIds = <String>{for (final issue in localIssues) issue.id};
    final bundle = SpecSuperDesignerExporter.toRepositoriesBundle(
      project,
      modelPreferencesOverride: modelPreferences,
      seedCount: 1,
    );
    const encoder = JsonEncoder.withIndent('  ');
    return (
      project: project,
      allIssues: <UxCoherenceIssue>[
        ...localIssues,
        for (final issue in project.uxSpec.coherenceIssues)
          if (issue.source == 'ai' && !localIds.contains(issue.id)) issue,
      ],
      bundle: bundle,
      uxMarkdown: UxMarkdownExporter.export(project),
      designMd: SpecSuperDesignerExporter.toDesignMarkdown(project),
      sdPrompt: SpecSuperDesignerExporter.toSuperDesignerChatPrompt(project),
      bundlePreview: encoder.convert({
        'repositoriesJsonSchemas': bundle.repositoriesJsonSchemas,
        'repositoriesSeedData': bundle.repositoriesSeedData,
      }),
      uxJson: encoder.convert(project.uxSpec.toJson()),
    );
  }

  Widget _buildContent(BuildContext context) {
    final rawProject = controller.project;
    final companyGlossary = controller.companyGlossary;
    final modelPreferences = controller.modelPreferences;
    final review = _reviewMemo.resolve([
      rawProject,
      companyGlossary,
      modelPreferences,
    ], () => _computeReview(companyGlossary, modelPreferences));
    if (rawProject == null || review == null) return const SizedBox.shrink();
    final (
      :project,
      :allIssues,
      :bundle,
      :uxMarkdown,
      :designMd,
      :sdPrompt,
      :bundlePreview,
      :uxJson,
    ) = review;
    final previewDirectory =
        UxSuperDesignerPreviewService.resolveSandboxDirectory(
          workspaceRoot: controller.store.rootDirectory,
          project: rawProject,
        );

    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final sep = Platform.pathSeparator;
    final exportDirPath =
        '${controller.store.rootDirectory.path}${sep}exports$sep${_safeName(project.id)}';
    final exportDirectory = Directory(exportDirPath);
    final projectStem = _safeName(project.name);

    Widget markdownDeliverable({
      required String keySuffix,
      required String fileStem,
      required String title,
      required String content,
    }) {
      return _UxExportCodeTab(
        content: content,
        filename: '$fileStem.md',
        copyButtonKey: ValueKey('ux-review-copy-$keySuffix'),
        colors: colors,
        extraActions: [
          FilledButton.tonalIcon(
            key: ValueKey('ux-review-open-$keySuffix-viewer'),
            onPressed: () => showSpecMarkdownViewerDialog(
              context,
              markdown: content,
              title: '$title — ${project.name}',
              filenameStem: '${projectStem}_${_safeName(fileStem)}',
              exportDirectory: exportDirectory,
              openInBrowser: markdownBrowserLauncher,
              surfaceBuilder: markdownViewerSurfaceBuilder,
            ),
            icon: const Icon(Icons.preview_rounded, size: 16),
            label: const Text('Ouvrir le visualisateur'),
          ),
        ],
      );
    }

    final workspace = DefaultTabController(
      key: const ValueKey('ux-review-export-view'),
      length: 3,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
            child: Wrap(
              spacing: 10,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Audit UX, Traçabilité & Export SuperDesigner',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (!rawProject.hasSingleDefaultFeature)
                      Container(
                        key: const ValueKey('ux-review-scope-badge'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: colors.tertiaryContainer,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'Tout le projet (${rawProject.totalFeatureCount} FEAT)',
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: colors.onTertiaryContainer,
                          ),
                        ),
                      ),
                  ],
                ),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    UxStageCloseButton(
                      key: const ValueKey('ux-review-close-stage-btn'),
                      controller: controller,
                      stage: UxForgeStage.uxReviewExport,
                    ),
                    FilledButton.icon(
                      key: const ValueKey('ux-export-all-btn'),
                      onPressed: () => _exportMockupsDialog(
                        context,
                        project: rawProject,
                        defaultExportDir: exportDirPath,
                      ),
                      icon: const Icon(Icons.save_alt_rounded, size: 16),
                      label: const Text('Exporter les maquettes'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: 'Cohérence UX (${allIssues.length})'),
              const Tab(text: 'Livrables'),
              const Tab(text: 'Catalogue exporté'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                _UxCoherenceTab(
                  issues: allIssues,
                  onJumpToStage: (stage) => controller.goToUxStage(stage),
                ),
                _UxDeliverablesTab(
                  documents: {
                    'Prompt SuperDesigner': markdownDeliverable(
                      keySuffix: 'sd-prompt',
                      fileStem: 'prompt_super_designer',
                      title: 'Prompt Chat SuperDesigner',
                      content: sdPrompt,
                    ),
                    'JSON Schema & Repositories (${bundle.repositoriesSeedData.length})':
                        _UxExportCodeTab(
                          content: bundlePreview,
                          filename:
                              'json_schemas/*.schema.json + repositories/*.json',
                          copyButtonKey: const ValueKey(
                            'ux-review-copy-repos-bundle',
                          ),
                          colors: colors,
                          extraActions: [
                            FilledButton.tonalIcon(
                              key: const ValueKey(
                                'ux-review-open-repos-schema-viewer',
                              ),
                              onPressed: () => showSpecJsonSchemaViewerDialog(
                                context,
                                bundle: bundle,
                                title:
                                    'JSON Schema & Repositories — ${project.name}',
                                filenameStem: '${projectStem}_repositories_schema',
                                exportDirectory: exportDirectory,
                                openInBrowser: markdownBrowserLauncher,
                                htmlSurfaceBuilder: markdownViewerSurfaceBuilder,
                              ),
                              icon: const Icon(Icons.schema_outlined, size: 16),
                              label: const Text('Ouvrir le visualisateur'),
                            ),
                          ],
                        ),
                    'Spécification UX (.md)': markdownDeliverable(
                      keySuffix: 'ux-md',
                      fileStem: 'specification_ux',
                      title: 'Spécification UX',
                      content: uxMarkdown,
                    ),
                    'Spécification UX (.json)': _UxExportCodeTab(
                      content: uxJson,
                      filename: 'specification_ux.json',
                      copyButtonKey: const ValueKey('ux-review-copy-ux-json'),
                      colors: colors,
                    ),
                    'Charte DESIGN.md': markdownDeliverable(
                      keySuffix: 'design-md',
                      fileStem: 'DESIGN',
                      title: 'DESIGN.md',
                      content: designMd,
                    ),
                  },
                ),
                _SavedCatalogTab(
                  key: ValueKey(previewDirectory.path),
                  directory: previewDirectory,
                ),
              ],
            ),
          ),
        ],
      ),
    );
    final buildFocused = buildFocusedWorkspace;
    if (buildFocused == null) return workspace;

    // L'export reste consolidé, mais le chat peut être limité à la feature.
    Object signature(UxCoherenceIssue issue) => (
      issue.source,
      issue.stage,
      issue.code,
      issue.targetRef,
      issue.title,
      issue.description,
    );
    final featureIssues =
        controller.uxScopeMode == UxWorkspaceScopeMode.activeFeature &&
            rawProject.totalFeatureCount > 1
        ? {
            for (final issue in _featureIssuesMemo.resolve(
              [rawProject, companyGlossary],
              () => UxCoherenceAnalyzer.analyze(
                rawProject,
                companyGlossary: companyGlossary,
              ),
            ))
              signature(issue),
            for (final issue in rawProject.uxSpec.coherenceIssues)
              if (issue.source == 'ai') signature(issue),
          }
        : null;
    return buildFocused(workspace, {
      for (final issue in allIssues)
        if (featureIssues == null || featureIssues.contains(signature(issue)))
          issue.id: '${issue.code} · ${issue.title}',
    });
  }

  Future<void> _exportMockupsDialog(
    BuildContext context, {
    required SpecForgeProject project,
    required String defaultExportDir,
  }) async {
    final path = await showDialog<String>(
      context: context,
      builder: (_) => _UxExportOptionsDialog(defaultDir: defaultExportDir),
    );

    if (path == null || !context.mounted) return;

    String message;
    try {
      final dir = await UxSuperDesignerPreviewService.exportSavedPreview(
        workspaceRoot: controller.store.rootDirectory,
        project: project,
        exportDirectory: Directory(path),
      );
      message = 'Maquettes exportées dans ${dir.path}';
    } on FileSystemException catch (error) {
      message = 'Export impossible : ${error.message}';
    }
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  static String _safeName(String input) {
    final clean = input
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_-]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return clean.isEmpty ? 'spec' : clean;
  }
}

class _UxExportOptionsDialog extends StatefulWidget {
  const _UxExportOptionsDialog({required this.defaultDir});

  final String defaultDir;

  @override
  State<_UxExportOptionsDialog> createState() => _UxExportOptionsDialogState();
}

class _UxExportOptionsDialogState extends State<_UxExportOptionsDialog> {
  late final TextEditingController _pathCtrl = TextEditingController(
    text: widget.defaultDir,
  );

  @override
  void dispose() {
    _pathCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Exporter les maquettes SuperDesigner'),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const ValueKey('ux-export-dir-field'),
              controller: _pathCtrl,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Dossier de destination',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Les maquettes enregistrées dans Écrans et Documents seront copiées dans super_designer_app, avec leurs retouches et leurs données, sans régénération.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('ux-export-cancel-btn'),
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        FilledButton(
          key: const ValueKey('ux-export-confirm-btn'),
          onPressed: _pathCtrl.text.trim().isEmpty
              ? null
              : () => Navigator.pop(context, _pathCtrl.text.trim()),
          child: const Text('Exporter'),
        ),
      ],
    );
  }
}

class _UxCoherenceTab extends StatelessWidget {
  const _UxCoherenceTab({required this.issues, required this.onJumpToStage});

  final List<UxCoherenceIssue> issues;
  final ValueChanged<UxForgeStage> onJumpToStage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    if (issues.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.verified_rounded, size: 48, color: colors.primary),
            const SizedBox(height: 12),
            Text(
              'Aucune anomalie UX détectée',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Parcours, navigation, écrans et traçabilité Métier↔UX sont cohérents.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: issues.length,
      itemBuilder: (context, index) {
        final issue = issues[index];
        final (icon, tint) = switch (issue.severity) {
          CoherenceSeverity.error => (
            Icons.error_outline_rounded,
            colors.error,
          ),
          CoherenceSeverity.warning => (
            Icons.warning_amber_rounded,
            colors.tertiary,
          ),
          CoherenceSeverity.info => (
            Icons.info_outline_rounded,
            colors.primary,
          ),
        };
        return Card(
          key: ValueKey('ux-coherence-issue-${issue.id}'),
          elevation: 0,
          margin: const EdgeInsets.only(bottom: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: colors.outlineVariant),
          ),
          child: ListTile(
            leading: Icon(icon, color: tint),
            title: Text(
              '${issue.code} · ${issue.title}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(issue.description),
                if (issue.suggestion.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      'Suggestion : ${issue.suggestion}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.primary,
                      ),
                    ),
                  ),
              ],
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SpecChatFocusToggle(itemId: issue.id),
                TextButton(
                  key: ValueKey('ux-coherence-jump-${issue.id}'),
                  onPressed: () => onJumpToStage(issue.stage),
                  child: Text('Voir ${issue.stage.shortLabel}'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _UxDeliverablesTab extends StatefulWidget {
  const _UxDeliverablesTab({required this.documents});

  final Map<String, Widget> documents;

  @override
  State<_UxDeliverablesTab> createState() => _UxDeliverablesTabState();
}

class _UxDeliverablesTabState extends State<_UxDeliverablesTab> {
  int _selected = 0;

  @override
  Widget build(BuildContext context) {
    final documents = widget.documents.entries.toList();
    final selected = documents[_selected];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Align(
            alignment: Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: DropdownButton<int>(
                key: const ValueKey('ux-review-deliverable-selector'),
                isExpanded: true,
                value: _selected,
                items: [
                  for (var i = 0; i < documents.length; i++)
                    DropdownMenuItem(
                      value: i,
                      child: Text(
                        documents[i].key,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (index) {
                  if (index != null) setState(() => _selected = index);
                },
              ),
            ),
          ),
        ),
        Expanded(
          child: KeyedSubtree(
            key: ValueKey(selected.key),
            child: selected.value,
          ),
        ),
      ],
    );
  }
}

class _UxExportCodeTab extends StatelessWidget {
  const _UxExportCodeTab({
    required this.content,
    required this.filename,
    required this.colors,
    this.copyButtonKey,
    this.extraActions = const <Widget>[],
  });

  final String content;
  final String filename;
  final ColorScheme colors;
  final Key? copyButtonKey;
  final List<Widget> extraActions;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          color: colors.surfaceContainerLow,
          child: Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                filename,
                style: Theme.of(context).textTheme.labelMedium
                    ?.copyWith(color: colors.onSurfaceVariant),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ...extraActions,
                  OutlinedButton.icon(
                    key: copyButtonKey,
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: content));
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Copié dans le presse-papiers'),
                          ),
                        );
                      }
                    },
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    label: const Text('Copier'),
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: SelectableText(
              content,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 13,
                height: 1.45,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SavedCatalogTab extends StatefulWidget {
  const _SavedCatalogTab({required this.directory, super.key});

  final Directory directory;

  @override
  State<_SavedCatalogTab> createState() => _SavedCatalogTabState();
}

class _SavedCatalogTabState extends State<_SavedCatalogTab> {
  late final _catalog = _loadCatalog();

  Future<EditorPageCatalog?> _loadCatalog() async {
    final directory = widget.directory;
    final inspection = await SandboxedApplicationStore().inspectDirectory(
      directory,
    );
    if (!inspection.hasAppearance) return null;
    if (inspection.manifest == null) {
      throw const FormatException('Manifeste de la maquette invalide.');
    }
    // L'inspection du catalogue ne doit pas migrer ni réécrire l'apparence.
    final file = SandboxedApplicationStore.appearanceFileFor(directory);
    final decoded = jsonDecode(await file.readAsString());
    if (decoded is! Map<String, Object?>) {
      throw const FormatException('Apparence de la maquette invalide.');
    }
    return decoded.containsKey('pageCatalog')
        ? EditorPageCatalog.fromJson(decoded['pageCatalog'])
        : const EditorPageCatalog.empty();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FutureBuilder<EditorPageCatalog?>(
      future: _catalog,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        final catalog = snapshot.data;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'Maquettes incluses dans l’export',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            if (snapshot.hasError)
              Text(
                'Impossible de lire le catalogue : ${snapshot.error}',
                style: TextStyle(color: theme.colorScheme.error),
              )
            else if (catalog == null)
              const Text(
                'Aucune maquette enregistrée. Ouvrez d’abord un aperçu depuis Écrans ou Documents.',
              )
            else ...[
              const Text(
                'Les pages enregistrées ci-dessous seront copiées au prochain export, sans régénération.',
              ),
              const SizedBox(height: 16),
              Text(
                'Catalogue de pages (${catalog.pages.length})',
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              if (catalog.pages.isEmpty)
                const Text('Aucune page enregistrée dans le catalogue.')
              else
                for (final page in catalog.pages)
                  _SuperDesignerPageCard(
                    page: page,
                    isHome: catalog.homePageId == page.id,
                  ),
            ],
          ],
        );
      },
    );
  }
}

class _SuperDesignerPageCard extends StatelessWidget {
  const _SuperDesignerPageCard({
    required this.page,
    required this.isHome,
  });

  final EditorPageConfig page;
  final bool isHome;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(
      key: ValueKey('ux-super-designer-page-card-${page.id}'),
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: colors.primaryContainer,
              child: Icon(
                page.pageType.icon,
                size: 18,
                color: colors.onPrimaryContainer,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        page.name,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (isHome)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: colors.secondaryContainer,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'Accueil',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.onSecondaryContainer,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 10,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        page.path,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                          color: colors.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        '• ${page.pageType.label}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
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
