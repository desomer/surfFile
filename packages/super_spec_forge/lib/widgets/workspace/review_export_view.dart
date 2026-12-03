/// Atelier de l'étape 5 : Audit de cohérence et prévisualisation/export des livrables ([ReviewExportView]).
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/spec_coherence_issue.dart';
import '../../models/spec_forge_page_visibility.dart';
import '../../models/spec_forge_prism.dart';
import '../../models/spec_forge_project.dart';
import '../../models/spec_forge_stage.dart';
import '../../services/exporters/event_storming_dsl_codec.dart';
import '../../services/exporters/spec_json_exporter.dart';
import '../../services/exporters/spec_json_schema_html_builder.dart';
import '../../services/exporters/spec_markdown_exporter.dart';
import '../../services/exporters/spec_markdown_html_builder.dart';
import '../../services/exporters/spec_super_designer_exporter.dart';
import '../../services/spec_coherence_analyzer.dart';
import '../../services/spec_forge_controller.dart';
import '../spec_forge_prism_scope.dart';
import 'json_schema_viewer_dialog.dart';
import 'markdown_viewer_dialog.dart';
import 'promote_business_objects_dialog.dart';

/// Vue de revue globale, audit de cohérence et export multi-formats.
class ReviewExportView extends StatefulWidget {
  /// Crée la vue connectée au [controller].
  const ReviewExportView({
    required this.controller,
    this.onContinueToUxWizard,
    this.onContinueToQaWizard,
    this.onOpenDesignModelsContracts,
    this.markdownViewerSurfaceBuilder,
    this.markdownBrowserLauncher,
    super.key,
  });

  /// Contrôleur principal.
  final SpecForgeController controller;

  /// Callback optionnel permettant d'enchaîner directement vers le Wizard UX & Parcours.
  final VoidCallback? onContinueToUxWizard;

  /// Callback optionnel permettant d'enchaîner directement vers le Wizard BDD / Gherkin & TDD.
  final VoidCallback? onContinueToQaWizard;

  /// Callback optionnel permettant d'ouvrir directement Design › Modèles & Contrats sur un domaine.
  final ValueChanged<String?>? onOpenDesignModelsContracts;

  /// Constructeur optionnel pour remplacer la WebView dans le visualisateur Markdown (tests).
  final SpecMarkdownViewerSurfaceBuilder? markdownViewerSurfaceBuilder;

  /// Lanceur navigateur optionnel pour l'ouverture du `.html` généré (tests).
  final SpecMarkdownBrowserLauncher? markdownBrowserLauncher;

  @override
  State<ReviewExportView> createState() => _ReviewExportViewState();
}

class _ReviewExportViewState extends State<ReviewExportView>
    with TickerProviderStateMixin {
  TabController? _tabController;
  final List<TabController> _pendingDisposeTabControllers = <TabController>[];
  bool _showHiddenIssues = false;

  TabController _ensureTabController(int length) {
    final current = _tabController;
    if (current != null && current.length == length) {
      return current;
    }
    final nextIndex = current == null
        ? 0
        : current.index.clamp(0, length - 1);
    final next = TabController(
      length: length,
      initialIndex: nextIndex,
      vsync: this,
    );
    _tabController = next;
    if (current != null) {
      _pendingDisposeTabControllers.add(current);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_pendingDisposeTabControllers.remove(current)) {
          current.dispose();
        }
      });
    }
    return next;
  }

  @override
  void dispose() {
    for (final ctrl in _pendingDisposeTabControllers) {
      ctrl.dispose();
    }
    _pendingDisposeTabControllers.clear();
    _tabController?.dispose();
    super.dispose();
  }

  static bool _isTechnicalIssue(SpecCoherenceIssue issue) {
    final code = issue.code.toUpperCase();
    return code.startsWith('COH-MOD-') ||
        code == 'COH-OBJ-008' ||
        code == 'COH-OBJ-009' ||
        code == 'COH-OBJ-010' ||
        code == 'COH-OBJ-011';
  }

  static bool _isStageVisibleInProfile(
    BuildContext context,
    SpecForgeStage stage,
  ) {
    final notionId = SpecWizardNotions.forStage(stage);
    if (notionId == null) return true;
    return SpecForgePageVisibilityScope.isNotionVisible(
      context,
      descriptor: SpecForgePageVisibilityCatalog.specWizard,
      notionId: notionId,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final project = widget.controller.project;
        if (project == null) return const SizedBox.shrink();

        final prism = SpecForgePrismScope.of(context);
        final isLight = prism.infoLevel.isLight;
        final canEdit = prism.canEdit;
        final showTechnicalInfo =
            !isLight &&
            SpecForgePageVisibilityScope.isNotionVisible(
              context,
              descriptor: SpecForgePageVisibilityCatalog.specWizard,
              notionId: SpecWizardNotions.objectsTechnicalNamesSchema,
            );
        final showTechnicalExports =
            !isLight &&
            SpecForgePageVisibilityScope.isNotionVisible(
              context,
              descriptor: SpecForgePageVisibilityCatalog.specWizard,
              notionId: SpecWizardNotions.reviewTechnicalExports,
            );
        final showSchemaTab =
            !isLight &&
            SpecForgePageVisibilityScope.isNotionVisible(
              context,
              descriptor: SpecForgePageVisibilityCatalog.specWizard,
              notionId: SpecWizardNotions.objectsRepositoriesTab,
            );
        final showEventStormingTab =
            project.isStageEnabled(SpecForgeStage.eventStorming) &&
            showTechnicalExports &&
            SpecForgePageVisibilityScope.isNotionVisible(
              context,
              descriptor: SpecForgePageVisibilityCatalog.specWizard,
              notionId: SpecWizardNotions.stageEventStorming,
            );
        final showPromoteToDesign =
            canEdit &&
            !isLight &&
            SpecForgePageVisibilityScope.isNotionVisible(
              context,
              descriptor: SpecForgePageVisibilityCatalog.specWizard,
              notionId: SpecWizardNotions.reviewPromoteToDesign,
            );
        final showQaHandoff =
            widget.onContinueToQaWizard != null &&
            !isLight &&
            !(prism.role == SpecForgeRole.product &&
                prism.roleLevel.isIntermediate);

        final localIssues = SpecCoherenceAnalyzer.analyze(
          project,
          companyGlossary: widget.controller.companyGlossary,
          modelPreferences: widget.controller.modelPreferences,
        );
        final aiIssues = project.coherenceIssues
            .where((i) => i.source == 'ai')
            .toList();
        final allIssues = [...localIssues, ...aiIssues];

        final primaryIssues = <SpecCoherenceIssue>[];
        final hiddenByPrismIssues = <SpecCoherenceIssue>[];
        for (final issue in allIssues) {
          final stageVisible = _isStageVisibleInProfile(context, issue.stage);
          final isFilteredTechnical =
              !showTechnicalInfo &&
              (_isTechnicalIssue(issue) || !stageVisible) &&
              issue.severity != CoherenceSeverity.error;
          final isFilteredLightInfo =
              isLight && issue.severity == CoherenceSeverity.info;
          if (isFilteredTechnical || isFilteredLightInfo) {
            hiddenByPrismIssues.add(issue);
          } else {
            primaryIssues.add(issue);
          }
        }
        final displayedIssues = _showHiddenIssues
            ? allIssues
            : primaryIssues;

        final markdown = SpecMarkdownExporter.export(
          project,
          companyGlossary: widget.controller.companyGlossary,
        );
        final yamlSchema = SpecSuperDesignerExporter.toYamlLightSchema(project);
        final bundle = SpecSuperDesignerExporter.toBundle(
          project,
          modelPreferencesOverride: widget.controller.modelPreferences,
        );
        final bundlePreview = const JsonEncoder.withIndent('  ').convert({
          'repositoriesJsonSchemas': bundle.repositoriesJsonSchemas,
          'repositoriesSeedData': bundle.repositoriesSeedData,
        });
        final fullJson = SpecJsonExporter.export(project);
        final eventStormingYamlPreview = project.eventStorming.documents.isEmpty
            ? '# Aucun document Event Storming (.es.yaml) modélisé.'
            : [
                for (final doc in project.eventStorming.documents)
                  '# === ${doc.fileName} (${doc.meta.boundedContext}) ===\n'
                      '${EventStormingDslCodec.toYaml(doc)}',
              ].join('\n');

        final theme = Theme.of(context);
        final colors = theme.colorScheme;
        final isStageValidated =
            project.stageStateFor(SpecForgeStage.reviewExport).status ==
            SpecStageStatus.validated;

        final tabCount =
            2 +
            (showEventStormingTab ? 1 : 0) +
            (showTechnicalExports ? 2 : 0) +
            (showSchemaTab ? 1 : 0);
        final tabController = _ensureTabController(tabCount);

        return Column(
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
                  Text(
                    'Revue, Cohérence & Export',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (widget.onContinueToUxWizard != null)
                        FilledButton.tonalIcon(
                          key: const ValueKey('spec-review-continue-to-ux-btn'),
                          onPressed: widget.onContinueToUxWizard,
                          icon: const Icon(
                            Icons.design_services_rounded,
                            size: 16,
                          ),
                          label: const Text('Poursuivre vers le Wizard UX'),
                        ),
                      if (showQaHandoff)
                        OutlinedButton.icon(
                          key: const ValueKey('spec-review-continue-to-qa-btn'),
                          onPressed: widget.onContinueToQaWizard,
                          icon: const Icon(Icons.science_rounded, size: 16),
                          label: const Text('BDD / TDD'),
                        ),
                      if (showPromoteToDesign)
                        Tooltip(
                          message: project.businessObjects.isEmpty
                              ? 'Définissez au moins un objet métier pour le promouvoir vers Design'
                              : 'Promouvoir des objets métier vers un domaine de l’espace Design',
                          child: FilledButton.tonalIcon(
                            key: const ValueKey(
                              'spec-review-promote-to-design-btn',
                            ),
                            onPressed:
                                (project.businessObjects.isEmpty ||
                                    widget.controller.isSending)
                                ? null
                                : () => _openPromoteDialog(context),
                            icon: const Icon(
                              Icons.rocket_launch_rounded,
                              size: 16,
                            ),
                            label: const Text('Promouvoir vers Design'),
                          ),
                        ),
                      FilledButton.icon(
                        key: const ValueKey('spec-review-export-disk-btn'),
                        onPressed: () => _exportAllDialog(
                          context,
                          project: project,
                          markdown: markdown,
                          yamlSchema: yamlSchema,
                          fullJson: fullJson,
                          showTechnicalExports: showTechnicalExports,
                          showPromoteToDesign: showPromoteToDesign,
                        ),
                        icon: const Icon(Icons.save_alt_rounded, size: 16),
                        label: const Text('Exporter sur disque'),
                      ),
                      if (canEdit)
                        Tooltip(
                          message: isStageValidated
                              ? 'Étape Revue & Export clôturée — cliquer pour repasser en cours'
                              : 'Clôturer et valider l’étape Revue & Export sans changer de wizard',
                          child: isStageValidated
                              ? OutlinedButton.icon(
                                  key: const ValueKey(
                                    'spec-review-close-stage-btn',
                                  ),
                                  onPressed: widget.controller.isSending
                                      ? null
                                      : () => widget.controller
                                            .setSpecStageStatus(
                                              SpecForgeStage.reviewExport,
                                              SpecStageStatus.inProgress,
                                            ),
                                  icon: Icon(
                                    Icons.check_circle_rounded,
                                    size: 16,
                                    color: colors.primary,
                                  ),
                                  label: const Text('Étape clôturée'),
                                )
                              : FilledButton.tonalIcon(
                                  key: const ValueKey(
                                    'spec-review-close-stage-btn',
                                  ),
                                  onPressed: widget.controller.isSending
                                      ? null
                                      : () => widget.controller
                                            .setSpecStageStatus(
                                              SpecForgeStage.reviewExport,
                                              SpecStageStatus.validated,
                                            ),
                                  icon: const Icon(
                                    Icons.check_rounded,
                                    size: 16,
                                  ),
                                  label: const Text('Clôturer l’étape'),
                                ),
                        )
                      else if (isStageValidated)
                        Chip(
                          key: const ValueKey(
                            'spec-review-stage-closed-readonly-badge',
                          ),
                          avatar: Icon(
                            Icons.check_circle_rounded,
                            size: 16,
                            color: colors.primary,
                          ),
                          label: const Text('Étape clôturée'),
                          visualDensity: VisualDensity.compact,
                        ),
                    ],
                  ),
                ],
              ),
            ),
            TabBar(
              controller: tabController,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: [
                Tab(
                  key: const ValueKey('spec-review-coherence-tab'),
                  text: 'Cohérence (${displayedIssues.length})',
                ),
                Tab(
                  key: const ValueKey('spec-review-md-tab'),
                  text: showTechnicalInfo
                      ? 'Cahier des charges (.md)'
                      : 'Cahier des charges',
                ),
                if (showEventStormingTab)
                  Tab(
                    key: const ValueKey('spec-review-es-tab'),
                    text:
                        'Event Storming (.es.yaml · ${project.eventStorming.documents.length})',
                  ),
                if (showTechnicalExports)
                  const Tab(
                    key: ValueKey('spec-review-yaml-tab'),
                    text: 'YAML super_designer',
                  ),
                if (showSchemaTab)
                  const Tab(
                    key: ValueKey('spec-review-schema-tab'),
                    text: 'JSON Schema & Seed',
                  ),
                if (showTechnicalExports)
                  const Tab(
                    key: ValueKey('spec-review-json-tab'),
                    text: 'JSON Complet',
                  ),
              ],
            ),
            Expanded(
              child: TabBarView(
                controller: tabController,
                children: [
                  KeyedSubtree(
                    key: const ValueKey('spec-review-coherence-content'),
                    child: _CoherenceTab(
                      issues: displayedIssues,
                      hiddenCount: hiddenByPrismIssues.length,
                      showingAll: _showHiddenIssues,
                      onToggleShowAll: () => setState(
                        () => _showHiddenIssues = !_showHiddenIssues,
                      ),
                      isStageVisible: (stage) =>
                          _isStageVisibleInProfile(context, stage),
                      onJumpToStage: (stage) =>
                          widget.controller.goToStage(stage),
                    ),
                  ),
                  KeyedSubtree(
                    key: const ValueKey('spec-review-md-content'),
                    child: _ExportCodeTab(
                      content: markdown,
                      filename: showTechnicalInfo
                          ? '${_safeName(project.name)}_cdc.md'
                          : 'Cahier des charges — ${project.name}',
                      colors: colors,
                      extraActions: [
                        FilledButton.tonalIcon(
                          key: const ValueKey('spec-review-open-md-viewer'),
                          onPressed: () => showSpecMarkdownViewerDialog(
                            context,
                            markdown: markdown,
                            title: 'Cahier des charges — ${project.name}',
                            filenameStem: '${_safeName(project.name)}_cdc',
                            exportDirectory: Directory(
                              '${widget.controller.store.rootDirectory.path}${Platform.pathSeparator}exports${Platform.pathSeparator}${_safeName(project.id)}',
                            ),
                            openInBrowser: widget.markdownBrowserLauncher,
                            surfaceBuilder: widget.markdownViewerSurfaceBuilder,
                          ),
                          icon: const Icon(Icons.preview_rounded, size: 16),
                          label: const Text('Ouvrir le visualisateur'),
                        ),
                        OutlinedButton.icon(
                          key: const ValueKey('spec-review-open-md-browser'),
                          onPressed: () async {
                            final isDark =
                                Theme.of(context).brightness == Brightness.dark;
                            final file = await writeStandaloneMarkdownHtmlFile(
                              markdown: markdown,
                              title: 'Cahier des charges — ${project.name}',
                              filenameStem: '${_safeName(project.name)}_cdc',
                              darkMode: isDark,
                            );
                            final launcher =
                                widget.markdownBrowserLauncher ??
                                openHtmlFileInSystemBrowser;
                            await launcher(file);
                          },
                          icon: const Icon(
                            Icons.open_in_browser_rounded,
                            size: 16,
                          ),
                          label: const Text('Navigateur'),
                        ),
                      ],
                    ),
                  ),
                  if (showEventStormingTab)
                    KeyedSubtree(
                      key: const ValueKey('spec-review-es-content'),
                      child: _ExportCodeTab(
                        content: eventStormingYamlPreview,
                        filename: project.eventStorming.documents.length == 1
                            ? project.eventStorming.documents.first.fileName
                            : '${_safeName(project.name)}.es.yaml',
                        colors: colors,
                      ),
                    ),
                  if (showTechnicalExports)
                    KeyedSubtree(
                      key: const ValueKey('spec-review-yaml-content'),
                      child: _ExportCodeTab(
                        content: yamlSchema,
                        filename: '${_safeName(project.name)}_schema.yaml',
                        colors: colors,
                      ),
                    ),
                  if (showSchemaTab)
                    KeyedSubtree(
                      key: const ValueKey('spec-review-schema-content'),
                      child: _ExportCodeTab(
                        content: bundlePreview,
                        filename:
                            '${_safeName(project.name)}_repositories.json',
                        colors: colors,
                        extraActions: [
                          FilledButton.tonalIcon(
                            key: const ValueKey(
                              'spec-review-open-schema-viewer',
                            ),
                            onPressed: () => showSpecJsonSchemaViewerDialog(
                              context,
                              bundle: bundle,
                              title: 'JSON Schema & Seed — ${project.name}',
                              filenameStem:
                                  '${_safeName(project.name)}_repositories_schema',
                              exportDirectory: Directory(
                                '${widget.controller.store.rootDirectory.path}${Platform.pathSeparator}exports${Platform.pathSeparator}${_safeName(project.id)}',
                              ),
                              openInBrowser: widget.markdownBrowserLauncher,
                              htmlSurfaceBuilder:
                                  widget.markdownViewerSurfaceBuilder,
                            ),
                            icon: const Icon(Icons.schema_outlined, size: 16),
                            label: const Text('Ouvrir le visualisateur'),
                          ),
                          OutlinedButton.icon(
                            key: const ValueKey(
                              'spec-review-open-schema-browser',
                            ),
                            onPressed: () async {
                              final isDark =
                                  Theme.of(context).brightness ==
                                  Brightness.dark;
                              final file =
                                  await writeStandaloneJsonSchemaHtmlFile(
                                    bundle: bundle,
                                    title:
                                        'JSON Schema & Seed — ${project.name}',
                                    filenameStem:
                                        '${_safeName(project.name)}_repositories_schema',
                                    darkMode: isDark,
                                  );
                              final launcher =
                                  widget.markdownBrowserLauncher ??
                                  openHtmlFileInSystemBrowser;
                              await launcher(file);
                            },
                            icon: const Icon(
                              Icons.open_in_browser_rounded,
                              size: 16,
                            ),
                            label: const Text('Navigateur'),
                          ),
                        ],
                      ),
                    ),
                  if (showTechnicalExports)
                    KeyedSubtree(
                      key: const ValueKey('spec-review-json-content'),
                      child: _ExportCodeTab(
                        content: fullJson,
                        filename: '${_safeName(project.name)}_spec.json',
                        colors: colors,
                      ),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _exportAllDialog(
    BuildContext context, {
    required SpecForgeProject project,
    required String markdown,
    required String yamlSchema,
    required String fullJson,
    required bool showTechnicalExports,
    required bool showPromoteToDesign,
  }) async {
    final defaultDir =
        '${widget.controller.store.rootDirectory.path}${Platform.pathSeparator}exports${Platform.pathSeparator}${_safeName(project.id)}';
    final pathCtrl = TextEditingController(text: defaultDir);
    var includeSandboxedApp = showPromoteToDesign;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Exporter les livrables'),
          content: SizedBox(
            width: double.maxFinite,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: pathCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Dossier de destination',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  showTechnicalExports
                      ? 'Fichiers générés : Cahier des charges (.md / .html), documentation JSON Schema (.html), schéma YAML et spécification JSON complète.'
                      : 'Fichiers générés : Cahier des charges (.md et .html consultable dans le navigateur).',
                  style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                    color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                  ),
                ),
                if (showPromoteToDesign) ...[
                  const SizedBox(height: 12),
                  CheckboxListTile(
                    key: const ValueKey('spec-review-export-sandbox-checkbox'),
                    contentPadding: EdgeInsets.zero,
                    value: includeSandboxedApp,
                    onChanged: (v) =>
                        setDialogState(() => includeSandboxedApp = v ?? true),
                    title: const Text(
                      'Créer aussi un dossier d’application super_designer',
                    ),
                    subtitle: const Text(
                      'Génère app.json + repositories/ avec JSON Schemas et données de seed prêts à ouvrir.',
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Exporter'),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true && pathCtrl.text.trim().isNotEmpty) {
      final dir = Directory(pathCtrl.text.trim());
      await dir.create(recursive: true);
      final sep = Platform.pathSeparator;
      await File(
        '${dir.path}${sep}cahier_des_charges.md',
      ).writeAsString(markdown, flush: true);
      final htmlAssets = await SpecMarkdownHtmlBuilder.loadAssets();
      final html = SpecMarkdownHtmlBuilder.buildHtml(
        markdown: markdown,
        title: 'Cahier des charges — ${project.name}',
        assets: htmlAssets,
      );
      await File(
        '${dir.path}${sep}cahier_des_charges.html',
      ).writeAsString(html, flush: true);

      if (showTechnicalExports) {
        final schemaDocHtml = SpecJsonSchemaHtmlBuilder.buildHtml(
          bundle: SpecSuperDesignerExporter.toBundle(project),
          title: 'JSON Schema & Seed — ${project.name}',
          assets: htmlAssets,
        );
        await File(
          '${dir.path}${sep}repositories_schema_doc.html',
        ).writeAsString(schemaDocHtml, flush: true);
        await File(
          '${dir.path}${sep}schema_light.yaml',
        ).writeAsString(yamlSchema, flush: true);
        await File(
          '${dir.path}${sep}specification_complete.json',
        ).writeAsString(fullJson, flush: true);

        if (project.eventStorming.hasContent) {
          final esDir = Directory('${dir.path}${sep}event_storming');
          await EventStormingDslCodec.writeAllToDirectory(
            project.eventStorming,
            esDir,
          );
        }
      }

      if (includeSandboxedApp) {
        final appDir = Directory('${dir.path}${sep}super_designer_app');
        await SpecSuperDesignerExporter.exportToSandboxedApplication(
          project,
          appDir,
        );
      }

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Exports enregistrés dans ${dir.path}')),
        );
      }
    }
    pathCtrl.dispose();
  }

  Future<void> _openPromoteDialog(BuildContext context) async {
    final result = await PromoteBusinessObjectsDialog.show(
      context,
      controller: widget.controller,
    );
    if (result == null || !context.mounted) return;
    final details = <String>[
      if (result.createdCount > 0) '${result.createdCount} créé(s)',
      if (result.updatedCount > 0) '${result.updatedCount} mis à jour',
      if (result.skippedCount > 0) '${result.skippedCount} ignoré(s)',
    ];
    final summaryText = details.isEmpty
        ? 'Aucune modification appliquée.'
        : 'Promotion vers Design terminée (${details.join(', ')}).';
    final openCallback = widget.onOpenDesignModelsContracts;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(summaryText),
          behavior: SnackBarBehavior.floating,
          showCloseIcon: true,
          action: openCallback != null && result.firstPromotedDomainId != null
              ? SnackBarAction(
                  label: 'Ouvrir dans Design',
                  onPressed: () => openCallback(result.firstPromotedDomainId),
                )
              : null,
        ),
      );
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

class _CoherenceTab extends StatelessWidget {
  const _CoherenceTab({
    required this.issues,
    required this.hiddenCount,
    required this.showingAll,
    required this.onToggleShowAll,
    required this.isStageVisible,
    required this.onJumpToStage,
  });

  final List<SpecCoherenceIssue> issues;
  final int hiddenCount;
  final bool showingAll;
  final VoidCallback onToggleShowAll;
  final bool Function(SpecForgeStage stage) isStageVisible;
  final ValueChanged<SpecForgeStage> onJumpToStage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final hiddenBanner = hiddenCount > 0
        ? Container(
            key: const ValueKey('spec-review-hidden-issues-banner'),
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: colors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.filter_alt_outlined,
                  size: 16,
                  color: colors.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    showingAll
                        ? '$hiddenCount diagnostic(s) technique(s) ou suggestion(s) affiché(s) en complément'
                        : '$hiddenCount diagnostic(s) technique(s) ou suggestion(s) masqué(s) par le prisme actif',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
                TextButton(
                  key: const ValueKey('spec-review-toggle-hidden-issues-btn'),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: onToggleShowAll,
                  child: Text(showingAll ? 'Masquer' : 'Afficher tout'),
                ),
              ],
            ),
          )
        : null;

    if (issues.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.verified_rounded, size: 48, color: colors.primary),
                const SizedBox(height: 12),
                Text(
                  'Aucune anomalie détectée',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Cadrage, cahier des charges, objets métiers et règles de gestion sont cohérents.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                if (hiddenBanner != null) ...[
                  const SizedBox(height: 16),
                  hiddenBanner,
                ],
              ],
            ),
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: issues.length + (hiddenBanner != null ? 1 : 0),
      itemBuilder: (context, index) {
        if (hiddenBanner != null && index == 0) {
          return hiddenBanner;
        }
        final issue = issues[hiddenBanner != null ? index - 1 : index];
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
        return PrismCardExpertScope(
          key: ValueKey('review-issue-card-${issue.id}'),
          toggleKey: ValueKey('prism-card-expert-issue-${issue.id}'),
          builder: (cardCtx, expertToggle, isLocalExpert) {
            final cardPrism = SpecForgePrismScope.of(cardCtx);
            final cardIsLight = cardPrism.infoLevel.isLight;
            final cardIsExpert = cardPrism.infoLevel.isExpert;
            final cardShowTech =
                !cardIsLight &&
                SpecForgePageVisibilityScope.isNotionVisible(
                  cardCtx,
                  descriptor: SpecForgePageVisibilityCatalog.specWizard,
                  notionId: SpecWizardNotions.objectsTechnicalNamesSchema,
                );
            final cardColors = Theme.of(cardCtx).colorScheme;
            final cardTheme = Theme.of(cardCtx);
            final canJump = isLocalExpert || isStageVisible(issue.stage);

            return Card(
              elevation: 0,
              margin: const EdgeInsets.only(bottom: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(
                  color: isLocalExpert
                      ? cardColors.primary.withValues(alpha: 0.65)
                      : cardColors.outlineVariant,
                ),
              ),
              child: ListTile(
                leading: Icon(icon, color: tint),
                title: Text(
                  cardShowTech
                      ? '${issue.code} · ${issue.title}'
                      : issue.title,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      issue.description,
                      maxLines: cardIsLight ? 2 : null,
                      overflow: cardIsLight ? TextOverflow.ellipsis : null,
                    ),
                    if (!cardIsLight && issue.suggestion.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          'Suggestion : ${issue.suggestion}',
                          style: cardTheme.textTheme.bodySmall?.copyWith(
                            color: cardColors.primary,
                          ),
                        ),
                      ),
                    if (cardIsExpert && cardShowTech)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          'id=${issue.id} · code=${issue.code} · source=${issue.source} · stage=${issue.stage.name}'
                          '${issue.targetRef.isNotEmpty ? ' · ref=${issue.targetRef}' : ''}',
                          key: ValueKey('review-issue-expert-meta-${issue.id}'),
                          style: cardTheme.textTheme.labelSmall?.copyWith(
                            fontFamily: 'monospace',
                            fontSize: 10.5,
                            color: cardColors.onSurfaceVariant,
                          ),
                        ),
                      ),
                  ],
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    expertToggle,
                    if (canJump)
                      TextButton(
                        onPressed: () => onJumpToStage(issue.stage),
                        child: Text('Voir ${issue.stage.shortLabel}'),
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _ExportCodeTab extends StatelessWidget {
  const _ExportCodeTab({
    required this.content,
    required this.filename,
    required this.colors,
    this.extraActions = const <Widget>[],
  });

  final String content;
  final String filename;
  final ColorScheme colors;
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
