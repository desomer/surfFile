/// Page dédiée **Documentation** accessible depuis l'accueil Spec
/// ([ProjectDocumentationView]) : rassemble les documents de spécification
/// des Features (`FEAT`) du projet (Spécification métier, UX & Parcours,
/// BDD / Gherkin & TDD, Estimation FinOps) et les dossiers techniques des
/// domaines applicatifs impactés, consultables par jalon d'itération.
library;

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:markdown_widget/markdown_widget.dart' as mdw;
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../ai/markdown_summary_ai.dart';
import '../models/spec_forge_stage.dart';
import '../models/spec_initiative.dart';
import '../services/exporters/technical_dossier_exporter.dart';
import '../services/project_documentation_builder.dart';
import '../services/spec_forge_controller.dart';
import '../services/spec_project_store.dart';
import 'spec_forge_prism_scope.dart';
import 'spec_split_handle.dart';
import 'workspace/markdown_summary_config_dialog.dart';
import 'workspace/markdown_viewer_dialog.dart';

enum _DocSelectionKind { feature, technicalDossier }

/// Vue « Documentation » affichant les documents de spécification de chaque
/// FEAT du projet ainsi que les dossiers techniques des domaines impactés
/// déclinés par jalon d'itération.
class ProjectDocumentationView extends StatefulWidget {
  /// Crée la vue Documentation connectée au [controller].
  const ProjectDocumentationView({
    required this.controller,
    this.onOpenProjects,
    this.pickDirectory,
    this.markdownViewerSurfaceBuilder,
    this.markdownBrowserLauncher,
    super.key,
  });

  /// Contrôleur principal portant le projet actif, les projets récents et le catalogue Design.
  final SpecForgeController controller;

  /// Callback optionnel pour ouvrir l'écran « Nouveau projet / évolution » si aucun projet n'est ouvert.
  final VoidCallback? onOpenProjects;

  /// Sélecteur optionnel de dossier système pour l'export `.md`.
  final DirectoryPickerCallback? pickDirectory;

  /// Constructeur optionnel pour remplacer la WebView dans le visualiseur Markdown (tests).
  final SpecMarkdownViewerSurfaceBuilder? markdownViewerSurfaceBuilder;

  /// Lanceur navigateur optionnel pour l'ouverture du `.html` généré (tests).
  final SpecMarkdownBrowserLauncher? markdownBrowserLauncher;

  @override
  State<ProjectDocumentationView> createState() =>
      _ProjectDocumentationViewState();
}

class _ProjectDocumentationViewState extends State<ProjectDocumentationView> {
  static const double _defaultNavFraction = 0.30;
  static const String _allDossierSectionId = '__all__';

  final GlobalKey _splitKey = GlobalKey();
  final TextEditingController _searchController = TextEditingController();

  double _navFraction = _defaultNavFraction;
  double _dragOffset = SpecSplitHandle.width / 2;

  String? _lastProjectId;
  _DocSelectionKind _selectionKind = _DocSelectionKind.feature;
  String? _selectedFeatureId;
  FeatureDocKind _selectedFeatureDocKind = FeatureDocKind.specification;
  String? _selectedDomainId;
  String _selectedJalonId = ImpactedDomainJalonEntry.currentStateId;
  String _selectedDossierSectionId = _allDossierSectionId;

  String _searchQuery = '';
  String? _selectedReleaseFilter;
  bool _showOtherDomains = false;
  bool _showToc = true;
  bool _exporting = false;
  Future<void> Function(String js)? _webViewJsRunner;

  bool _initializedSummaryOptions = false;
  MarkdownSummaryOptions _summaryOptions = MarkdownSummaryOptions.fromPrism(
    null,
  );
  StreamSubscription<GeminiStreamEvent>? _summarySubscription;
  final Map<String, String> _summariesByDocKey = <String, String>{};
  String? _summarizingDocKey;
  String _streamingSummaryBuffer = '';
  String? _summaryErrorDocKey;
  String? _summaryError;
  bool _showingSummary = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initializedSummaryOptions) {
      _initializedSummaryOptions = true;
      _summaryOptions = MarkdownSummaryOptions.fromPrism(
        SpecForgePrismScope.maybeOf(context),
      );
    }
  }

  @override
  void dispose() {
    unawaited(_summarySubscription?.cancel());
    _searchController.dispose();
    super.dispose();
  }

  void _syncSelectionForCatalog(ProjectDocumentationCatalog catalog) {
    final projectChanged = _lastProjectId != catalog.project.id;
    if (projectChanged) {
      _lastProjectId = catalog.project.id;
      _selectedReleaseFilter = null;
      _selectedFeatureId = catalog.project.activeFeatureId;
      _selectedFeatureDocKind = FeatureDocKind.specification;
      _selectedDossierSectionId = _allDossierSectionId;
      if (catalog.featureGroups.isNotEmpty) {
        _selectionKind = _DocSelectionKind.feature;
      } else if (catalog.impactedDomains.isNotEmpty) {
        _selectionKind = _DocSelectionKind.technicalDossier;
        _selectedDomainId = catalog.impactedDomains.first.domain.id;
        _selectedJalonId = catalog.impactedDomains.first.jalons.first.id;
      }
    }

    if (_selectedReleaseFilter != null &&
        !catalog.targetReleases.contains(_selectedReleaseFilter)) {
      _selectedReleaseFilter = null;
    }

    if (_selectionKind == _DocSelectionKind.feature) {
      final found = _selectedFeatureId == null
          ? null
          : catalog.findFeature(_selectedFeatureId!);
      if (found == null && catalog.featureGroups.isNotEmpty) {
        _selectedFeatureId = catalog.featureGroups.first.feature.id;
      }
    } else {
      final domainDoc = _selectedDomainId == null
          ? null
          : catalog.findDomain(_selectedDomainId!);
      if (domainDoc == null) {
        if (catalog.impactedDomains.isNotEmpty) {
          _selectedDomainId = catalog.impactedDomains.first.domain.id;
          _selectedJalonId = catalog.impactedDomains.first.jalons.first.id;
        } else if (catalog.featureGroups.isNotEmpty) {
          _selectionKind = _DocSelectionKind.feature;
          _selectedFeatureId = catalog.featureGroups.first.feature.id;
        }
      } else {
        final resolvedJalon = domainDoc.resolveJalon(_selectedJalonId);
        _selectedJalonId = resolvedJalon.id;
      }
    }
  }

  Future<void> _switchProject(String projectId) async {
    await widget.controller.openProject(projectId);
  }

  Future<void> _copyMarkdown(String markdown, String title) async {
    await Clipboard.setData(ClipboardData(text: markdown));
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Markdown copié — $title'),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
  }

  Future<void> _openHtmlViewer(
    BuildContext context, {
    required String markdown,
    required String title,
    required String filenameStem,
  }) {
    return showSpecMarkdownViewerDialog(
      context,
      markdown: markdown,
      title: title,
      filenameStem: filenameStem,
      surfaceBuilder: widget.markdownViewerSurfaceBuilder,
      openInBrowser: widget.markdownBrowserLauncher,
      initialShowToc: _showToc,
      initialFullscreen: true,
    );
  }

  Future<void> _openInExternalBrowser(
    BuildContext context, {
    required String markdown,
    required String title,
    required String filenameStem,
  }) async {
    final darkMode = Theme.of(context).brightness == Brightness.dark;
    final file = await writeStandaloneMarkdownHtmlFile(
      markdown: markdown,
      title: title,
      filenameStem: filenameStem,
      darkMode: darkMode,
      showToc: _showToc,
    );
    final launcher =
        widget.markdownBrowserLauncher ?? openHtmlFileInSystemBrowser;
    await launcher(file);
  }

  Future<void> _printDocument(
    BuildContext context, {
    required String markdown,
    required String title,
    required String filenameStem,
  }) async {
    final runner = _webViewJsRunner;
    if (runner != null) {
      unawaited(runner('window.print();'));
      return;
    }
    await _openInExternalBrowser(
      context,
      markdown: markdown,
      title: title,
      filenameStem: filenameStem,
    );
  }

  Future<void> _openSummarizeDialog({
    required String docKey,
    required String title,
    required String markdown,
  }) async {
    final chosen = await showMarkdownSummaryConfigDialog(
      context,
      title: title,
      markdown: markdown,
      initialOptions: _summaryOptions,
    );
    if (chosen == null || !mounted) return;
    _startSummarize(
      docKey: docKey,
      title: title,
      markdown: markdown,
      options: chosen,
    );
  }

  void _startSummarize({
    required String docKey,
    required String title,
    required String markdown,
    required MarkdownSummaryOptions options,
  }) {
    unawaited(_summarySubscription?.cancel());
    setState(() {
      _summaryOptions = options;
      _summarizingDocKey = docKey;
      _summaryErrorDocKey = null;
      _summaryError = null;
      _streamingSummaryBuffer = '';
      _showingSummary = true;
    });

    final service =
        SpecAiServiceScope.maybeOf(context) ?? widget.controller.aiService;
    final prompt = MarkdownSummaryAi.buildPrompt(
      title: title,
      markdown: markdown,
      options: options,
    );
    final stream = service.streamTurn(
      stage: SpecForgeStage.reviewExport,
      prompt: prompt,
      speedMode: VibeAiSpeedMode.fast,
      enforceJsonResponse: false,
      systemInstructionOverride: MarkdownSummaryAi.systemInstruction,
      staticGuideOverride: '',
    );

    _summarySubscription = stream.listen(
      (event) {
        if (!mounted || _summarizingDocKey != docKey) return;
        setState(() {
          if (event.accumulatedText.isNotEmpty) {
            _streamingSummaryBuffer = event.accumulatedText;
          } else if (event.deltaText.isNotEmpty) {
            _streamingSummaryBuffer += event.deltaText;
          }
        });
      },
      onError: (Object error) {
        if (!mounted || _summarizingDocKey != docKey) return;
        setState(() {
          _summarizingDocKey = null;
          _summaryErrorDocKey = docKey;
          _summaryError = 'Impossible de générer le résumé IA : $error';
        });
      },
      onDone: () {
        if (!mounted || _summarizingDocKey != docKey || _summaryError != null) {
          return;
        }
        final sanitized = MarkdownSummaryAi.sanitizeSummaryMarkdown(
          _streamingSummaryBuffer,
        );
        if (sanitized.isEmpty) {
          setState(() {
            _summarizingDocKey = null;
            _summaryErrorDocKey = docKey;
            _summaryError = 'L’IA a renvoyé un résumé vide.';
          });
          return;
        }
        setState(() {
          _summarizingDocKey = null;
          _summaryErrorDocKey = null;
          _summaryError = null;
          _summariesByDocKey[docKey] = sanitized;
        });
      },
      cancelOnError: true,
    );
  }

  void _cancelSummarize(String docKey) {
    unawaited(_summarySubscription?.cancel());
    _summarySubscription = null;
    setState(() {
      _summarizingDocKey = null;
      _summaryErrorDocKey = null;
      _summaryError = null;
      if (!_summariesByDocKey.containsKey(docKey)) {
        _showingSummary = false;
      }
    });
  }

  Future<void> _copySummaryPrompt({
    required String title,
    required String markdown,
  }) async {
    final prompt = MarkdownSummaryAi.buildCopyablePrompt(
      title: title,
      markdown: markdown,
      options: _summaryOptions,
    );
    await Clipboard.setData(ClipboardData(text: prompt));
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Prompt de résumé copié dans le presse-papiers.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _exportMarkdown({
    required String markdown,
    required String filenameStem,
    required String title,
  }) async {
    final picker =
        widget.pickDirectory ?? ApplicationSelectorDialog.pickDirectoryNative;
    final pickedPath = await picker(null);
    if (pickedPath == null || pickedPath.trim().isEmpty || !mounted) return;

    setState(() => _exporting = true);
    try {
      final dir = Directory(pickedPath.trim());
      await dir.create(recursive: true);
      final safeName = filenameStem
          .trim()
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9_-]+'), '-')
          .replaceAll(RegExp(r'^-+|-+$'), '');
      final fileName = '${safeName.isEmpty ? 'documentation' : safeName}.md';
      final file = File('${dir.path}${Platform.pathSeparator}$fileName');
      await file.writeAsString(markdown, flush: true);
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Document exporté : ${file.path}'),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 3),
          ),
        );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Erreur lors de l’export ($title) : $e'),
            behavior: SnackBarBehavior.floating,
          ),
        );
    } finally {
      if (mounted) {
        setState(() => _exporting = false);
      }
    }
  }

  static String _formatShortDate(DateTime date) {
    final local = date.toLocal();
    final dd = local.day.toString().padLeft(2, '0');
    final mm = local.month.toString().padLeft(2, '0');
    final yyyy = local.year.toString().padLeft(4, '0');
    return '$dd/$mm/$yyyy';
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final project = widget.controller.project;
        final recentProjects = widget.controller.recentProjects;

        if (project == null) {
          return _buildNoActiveProjectState(context, recentProjects);
        }

        final persistedSummary = recentProjects
            .where((p) => p.id == project.id)
            .firstOrNull;
        final catalog = ProjectDocumentationBuilder.buildCatalog(
          project: project,
          domainCatalog: widget.controller.domainCatalog,
          persistedImpactedDomainIds:
              persistedSummary?.impactedDomainIds ?? const <String>[],
        );
        _syncSelectionForCatalog(catalog);

        return Column(
          key: const ValueKey('project-documentation-view'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildTopBar(context, catalog, recentProjects),
            Expanded(
              child: LayoutBuilder(
                key: _splitKey,
                builder: (context, constraints) {
                  final totalWidth = constraints.maxWidth;
                  final available = math.max(
                    0.0,
                    totalWidth - SpecSplitHandle.width,
                  );
                  final collapsed = _navFraction <= 0;
                  final minFrac = available > 0
                      ? (240.0 / available).clamp(0.18, 0.45)
                      : 0.22;
                  final maxFrac = available > 0
                      ? (460.0 / available).clamp(minFrac, 0.55)
                      : 0.48;
                  final leadingWidth = collapsed
                      ? 40.0
                      : (available * _navFraction.clamp(minFrac, maxFrac));

                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (collapsed)
                        _buildCollapsedRail(context)
                      else
                        SizedBox(
                          key: const ValueKey('doc-navigation-pane'),
                          width: leadingWidth,
                          child: _buildNavigationPane(context, catalog),
                        ),
                      SpecSplitHandle(
                        key: const ValueKey('doc-split-handle'),
                        onDoubleTap: () =>
                            setState(() => _navFraction = _defaultNavFraction),
                        onHorizontalDragDown: (drag) {
                          final box =
                              _splitKey.currentContext?.findRenderObject()
                                  as RenderBox?;
                          _dragOffset = box == null || collapsed
                              ? SpecSplitHandle.width / 2
                              : (box.globalToLocal(drag.globalPosition).dx -
                                        leadingWidth)
                                    .clamp(0.0, SpecSplitHandle.width);
                        },
                        onHorizontalDragUpdate: (drag) {
                          final box =
                              _splitKey.currentContext?.findRenderObject()
                                  as RenderBox?;
                          if (box == null || available <= 0) return;
                          final width =
                              box.globalToLocal(drag.globalPosition).dx -
                              _dragOffset;
                          if (collapsed) {
                            if (width > 60) {
                              setState(
                                () => _navFraction = (width / available).clamp(
                                  minFrac,
                                  maxFrac,
                                ),
                              );
                            }
                          } else if (width < 150) {
                            setState(() => _navFraction = 0);
                          } else {
                            setState(
                              () => _navFraction = (width / available).clamp(
                                minFrac,
                                maxFrac,
                              ),
                            );
                          }
                        },
                      ),
                      Expanded(
                        child: _buildDocumentPane(context, catalog),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildNoActiveProjectState(
    BuildContext context,
    List<SpecProjectSummary> recentProjects,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Center(
      key: const ValueKey('project-documentation-empty-state'),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: colors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: colors.outlineVariant.withValues(alpha: 0.7),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 14,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.library_books_outlined,
                      size: 28,
                      color: colors.primary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Documentation projet & Dossiers techniques',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                Text(
                  'Sélectionnez un projet / évolution pour consulter les documents de spécification de ses FEAT ainsi que les dossiers techniques des domaines impactés par jalon.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                if (recentProjects.isNotEmpty) ...[
                  const Divider(height: 1),
                  Text(
                    'Projets / évolutions disponibles (${recentProjects.length})',
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 260),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: recentProjects.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 6),
                      itemBuilder: (context, index) {
                        final summary = recentProjects[index];
                        return ListTile(
                          key: ValueKey('doc-pick-project-${summary.id}'),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                            side: BorderSide(
                              color: colors.outlineVariant.withValues(
                                alpha: 0.65,
                              ),
                            ),
                          ),
                          tileColor: colors.surfaceContainerLowest,
                          leading: Icon(
                            Icons.folder_outlined,
                            color: colors.primary,
                          ),
                          title: Text(
                            summary.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: Text(
                            '${summary.featureCount} FEAT · ${summary.objectCount} obj. · ${summary.ruleCount} RG',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () => _switchProject(summary.id),
                        );
                      },
                    ),
                  ),
                ] else if (widget.onOpenProjects != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton.icon(
                      key: const ValueKey('doc-open-projects-btn'),
                      onPressed: widget.onOpenProjects,
                      icon: const Icon(Icons.create_new_folder_outlined),
                      label: const Text('Créer ou ouvrir un projet'),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar(
    BuildContext context,
    ProjectDocumentationCatalog catalog,
    List<SpecProjectSummary> recentProjects,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final project = catalog.project;

    final projectItems = <({String id, String name})>[
      for (final p in recentProjects) (id: p.id, name: p.name),
      if (!recentProjects.any((p) => p.id == project.id))
        (id: project.id, name: project.name),
    ];

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border(
          bottom: BorderSide(
            color: colors.outlineVariant.withValues(alpha: 0.7),
          ),
        ),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Icon(
                Icons.library_books_outlined,
                size: 20,
                color: colors.primary,
              ),
              if (projectItems.length > 1)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 320),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      key: const ValueKey('doc-project-selector'),
                      isDense: true,
                      isExpanded: true,
                      value: project.id,
                      borderRadius: BorderRadius.circular(8),
                      items: [
                        for (final item in projectItems)
                          DropdownMenuItem<String>(
                            value: item.id,
                            child: Text(
                              item.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                      ],
                      onChanged: (nextId) {
                        if (nextId != null && nextId != project.id) {
                          _switchProject(nextId);
                        }
                      },
                    ),
                  ),
                )
              else
                Text(
                  project.name,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              _DocStatChip(
                icon: Icons.account_tree_outlined,
                label: '${catalog.featureGroups.length} FEAT',
              ),
              _DocStatChip(
                icon: Icons.domain_outlined,
                label:
                    '${catalog.impactedDomains.length} domaine(s) impacté(s)',
              ),
              if (catalog.totalImpactedFrozenJalons > 0)
                _DocStatChip(
                  icon: Icons.flag_outlined,
                  label: '${catalog.totalImpactedFrozenJalons} jalon(s)',
                ),
            ],
          ),
          SizedBox(
            width: 260,
            child: TextField(
              key: const ValueKey('doc-search-field'),
              controller: _searchController,
              onChanged: (value) =>
                  setState(() => _searchQuery = value.trim().toLowerCase()),
              decoration: InputDecoration(
                isDense: true,
                hintText: 'Filtrer FEAT, domaine ou jalon…',
                prefixIcon: const Icon(Icons.search_rounded, size: 18),
                suffixIcon: _searchQuery.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Effacer le filtre',
                        icon: const Icon(Icons.close_rounded, size: 16),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      ),
                border: const OutlineInputBorder(),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCollapsedRail(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: 40,
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border(
          right: BorderSide(
            color: colors.outlineVariant.withValues(alpha: 0.65),
          ),
        ),
      ),
      child: Column(
        children: [
          const SizedBox(height: 8),
          IconButton(
            key: const ValueKey('doc-nav-expand-btn'),
            visualDensity: VisualDensity.compact,
            tooltip: 'Afficher le sommaire Documentation',
            onPressed: () =>
                setState(() => _navFraction = _defaultNavFraction),
            icon: const Icon(Icons.chevron_right_rounded),
          ),
          const SizedBox(height: 6),
          Icon(
            Icons.library_books_outlined,
            size: 16,
            color: colors.onSurfaceVariant,
          ),
        ],
      ),
    );
  }

  Widget _buildNavigationPane(
    BuildContext context,
    ProjectDocumentationCatalog catalog,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final filteredFeatures = catalog.featureGroups.where((group) {
      if (_selectedReleaseFilter != null &&
          group.targetRelease != _selectedReleaseFilter) {
        return false;
      }
      if (_searchQuery.isEmpty) return true;
      final hay =
          '${group.initiative.displayLabel} ${group.feature.displayLabel} ${group.targetRelease} ${group.feature.description}'
              .toLowerCase();
      return hay.contains(_searchQuery);
    }).toList(growable: false);

    bool matchesDomain(ImpactedDomainDocumentation doc) {
      if (_searchQuery.isEmpty) return true;
      final d = doc.domain;
      final jalonText = doc.jalons.map((j) => j.label).join(' ');
      final featText = doc.impactingFeatures
          .map((f) => f.displayLabel)
          .join(' ');
      final hay = '${d.name} ${d.domainCode} $jalonText $featText'
          .toLowerCase();
      return hay.contains(_searchQuery);
    }

    final filteredImpactedDomains = catalog.impactedDomains
        .where(matchesDomain)
        .toList(growable: false);
    final filteredOtherDomains = catalog.otherWorkspaceDomains
        .where(matchesDomain)
        .toList(growable: false);

    // Regroupe les FEAT filtrées par initiative dans leur ordre d'apparition.
    final initiativesOrder = <SpecInitiative>[];
    final featuresByInitiative = <String, List<FeatureDocumentationGroup>>{};
    for (final group in filteredFeatures) {
      final list = featuresByInitiative.putIfAbsent(group.initiative.id, () {
        initiativesOrder.add(group.initiative);
        return <FeatureDocumentationGroup>[];
      });
      list.add(group);
    }
    final showInitiativeHeaders =
        catalog.project.initiatives.length > 1 ||
        (initiativesOrder.isNotEmpty &&
            !initiativesOrder.first.isDefaultMetadata);

    return Container(
      color: colors.surfaceContainerLow.withValues(alpha: 0.45),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            // Section 1 : Spécifications des FEAT
            _NavSectionCard(
              key: const ValueKey('doc-section-features'),
              icon: Icons.description_outlined,
              title: 'Spécifications des FEAT',
              countBadge: '${filteredFeatures.length}',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 6,
                children: [
                  if (catalog.targetReleases.isNotEmpty)
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        FilterChip(
                          key: const ValueKey('doc-release-filter-all'),
                          visualDensity: VisualDensity.compact,
                          label: const Text('Tous les lots'),
                          selected: _selectedReleaseFilter == null,
                          onSelected: (_) =>
                              setState(() => _selectedReleaseFilter = null),
                        ),
                        for (final release in catalog.targetReleases)
                          FilterChip(
                            key: ValueKey('doc-release-filter-$release'),
                            visualDensity: VisualDensity.compact,
                            label: Text(release),
                            selected: _selectedReleaseFilter == release,
                            onSelected: (selected) => setState(
                              () => _selectedReleaseFilter = selected
                                  ? release
                                  : null,
                            ),
                          ),
                      ],
                    ),
                  if (filteredFeatures.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        'Aucune FEAT ne correspond au filtre courant.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    )
                  else
                    for (final init in initiativesOrder) ...[
                      if (showInitiativeHeaders)
                        Padding(
                          padding: const EdgeInsets.only(
                            top: 6,
                            bottom: 2,
                            left: 4,
                          ),
                          child: Text(
                            init.displayLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: colors.primary,
                            ),
                          ),
                        ),
                      for (final group
                          in featuresByInitiative[init.id] ??
                              const <FeatureDocumentationGroup>[])
                        _FeatureNavTile(
                          key: ValueKey('doc-feat-tile-${group.feature.id}'),
                          group: group,
                          selected:
                              _selectionKind == _DocSelectionKind.feature &&
                              _selectedFeatureId == group.feature.id,
                          onTap: () => setState(() {
                            _selectionKind = _DocSelectionKind.feature;
                            _selectedFeatureId = group.feature.id;
                          }),
                        ),
                    ],
                ],
              ),
            ),

            // Section 2 : Dossiers techniques impactés (par jalon)
            _NavSectionCard(
              key: const ValueKey('doc-section-technical-dossiers'),
              icon: Icons.menu_book_outlined,
              title: 'Dossiers techniques impactés (par jalon)',
              countBadge: '${filteredImpactedDomains.length}',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 10,
                children: [
                  if (filteredImpactedDomains.isEmpty)
                    Container(
                      key: const ValueKey('doc-no-impacted-domains'),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerLowest,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: colors.outlineVariant.withValues(alpha: 0.65),
                        ),
                      ),
                      child: Text(
                        catalog.impactedDomains.isEmpty
                            ? 'Aucun domaine applicatif n’est encore relié à ce projet (promotion vers Design, synchronisation d’objets, analyse d’impact ou Event Storming).'
                            : 'Aucun domaine impacté ne correspond au filtre courant.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    )
                  else
                    for (final domainDoc in filteredImpactedDomains)
                      _DomainJalonsCard(
                        key: ValueKey('doc-domain-card-${domainDoc.domain.id}'),
                        domainDoc: domainDoc,
                        selectedDomainId:
                            _selectionKind == _DocSelectionKind.technicalDossier
                            ? _selectedDomainId
                            : null,
                        selectedJalonId: _selectedJalonId,
                        onSelectJalon: (jalon) => setState(() {
                          _selectionKind = _DocSelectionKind.technicalDossier;
                          _selectedDomainId = domainDoc.domain.id;
                          _selectedJalonId = jalon.id;
                          _selectedDossierSectionId = _allDossierSectionId;
                        }),
                      ),
                  if (filteredOtherDomains.isNotEmpty) ...[
                    InkWell(
                      key: const ValueKey('doc-toggle-other-domains'),
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => setState(
                        () => _showOtherDomains = !_showOtherDomains,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 6,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              _showOtherDomains
                                  ? Icons.expand_less_rounded
                                  : Icons.expand_more_rounded,
                              size: 18,
                              color: colors.onSurfaceVariant,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'Autres domaines du workspace (${filteredOtherDomains.length})',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: colors.onSurfaceVariant,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (_showOtherDomains)
                      for (final domainDoc in filteredOtherDomains)
                        _DomainJalonsCard(
                          key: ValueKey(
                            'doc-domain-card-${domainDoc.domain.id}',
                          ),
                          domainDoc: domainDoc,
                          selectedDomainId:
                              _selectionKind ==
                                  _DocSelectionKind.technicalDossier
                              ? _selectedDomainId
                              : null,
                          selectedJalonId: _selectedJalonId,
                          onSelectJalon: (jalon) => setState(() {
                            _selectionKind = _DocSelectionKind.technicalDossier;
                            _selectedDomainId = domainDoc.domain.id;
                            _selectedJalonId = jalon.id;
                            _selectedDossierSectionId = _allDossierSectionId;
                          }),
                        ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDocumentPane(
    BuildContext context,
    ProjectDocumentationCatalog catalog,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    late final String docKey;
    late final IconData icon;
    late final String title;
    late final String badge;
    late final List<Widget> secondaryBadges;
    late final String markdown;
    late final String filenameStem;
    late final Widget subBar;

    final domainDoc =
        _selectionKind == _DocSelectionKind.technicalDossier &&
            _selectedDomainId != null
        ? catalog.findDomain(_selectedDomainId!)
        : null;

    if (domainDoc != null) {
      final jalon = domainDoc.resolveJalon(_selectedJalonId);
      final dossier = ProjectDocumentationBuilder.buildTechnicalDossier(
        domainDoc: domainDoc,
        jalon: jalon,
        domainCatalog: widget.controller.domainCatalog,
        adrCatalog: widget.controller.adrCatalog,
        activeProject: catalog.project,
      );

      final activeSection = _selectedDossierSectionId == _allDossierSectionId
          ? null
          : dossier.sections
                .where((s) => s.id == _selectedDossierSectionId)
                .firstOrNull;
      docKey =
          'dossier:${catalog.project.id}:${domainDoc.domain.id}:${jalon.id}:${activeSection?.id ?? _allDossierSectionId}';
      markdown = activeSection?.markdown ?? dossier.fullMarkdown;
      title = activeSection != null
          ? '${domainDoc.domain.name} · ${jalon.shortLabel} — ${activeSection.stepNumber}. ${activeSection.title}'
          : 'Dossier technique — ${domainDoc.domain.name} (${jalon.label})';
      badge = activeSection != null
          ? activeSection.badge
          : '${dossier.populatedStepsCount}/${dossier.sections.length} étapes';
      final baseStem = TechnicalDossierExporter.defaultMarkdownFileName(
        domainDoc.domain,
        snapshot: jalon.snapshot,
      ).replaceAll(RegExp(r'\.md$'), '');
      filenameStem = activeSection != null
          ? '${baseStem}_${activeSection.id}'
          : baseStem;
      icon = Icons.menu_book_outlined;
      secondaryBadges = [
        _DocStatChip(
          icon: Icons.domain_outlined,
          label: domainDoc.domain.domainCode,
        ),
        if (jalon.isActiveBaseline)
          const _DocStatChip(
            icon: Icons.verified_outlined,
            label: 'Jalon actif',
            highlighted: true,
          ),
        if (jalon.createdAt != null)
          _DocStatChip(
            icon: Icons.schedule_rounded,
            label: _formatShortDate(jalon.createdAt!),
          ),
        for (final feat in domainDoc.impactingFeatures)
          _DocStatChip(
            icon: Icons.bolt_rounded,
            label: feat.code.trim().isNotEmpty ? feat.code.trim() : feat.name,
          ),
      ];
      subBar = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Jalon :',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: colors.onSurfaceVariant,
                ),
              ),
              for (final entry in domainDoc.jalons)
                ChoiceChip(
                  key: ValueKey('doc-viewer-jalon-${entry.id}'),
                  visualDensity: VisualDensity.compact,
                  selected: jalon.id == entry.id,
                  avatar: Icon(
                    entry.isCurrent
                        ? Icons.edit_note_rounded
                        : Icons.flag_rounded,
                    size: 15,
                    color: jalon.id == entry.id
                        ? colors.onSecondaryContainer
                        : colors.primary,
                  ),
                  label: Text(
                    entry.isActiveBaseline
                        ? '${entry.shortLabel} ★'
                        : entry.shortLabel,
                  ),
                  onSelected: (_) => setState(() {
                    _selectedJalonId = entry.id;
                  }),
                ),
            ],
          ),
          // Sélecteur d'étape en puces avec retour à la ligne (sans menu
          // déroulant recouvrant la surface WebView2 native sous Windows).
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              ChoiceChip(
                key: const ValueKey('doc-dossier-section-all'),
                visualDensity: VisualDensity.compact,
                selected: activeSection == null,
                label: Text(
                  'Dossier complet (${dossier.populatedStepsCount}/${dossier.sections.length})',
                ),
                onSelected: (_) => setState(
                  () => _selectedDossierSectionId = _allDossierSectionId,
                ),
              ),
              for (final section in dossier.sections)
                ChoiceChip(
                  key: ValueKey('doc-dossier-section-${section.id}'),
                  visualDensity: VisualDensity.compact,
                  selected: activeSection?.id == section.id,
                  label: Text('${section.stepNumber}. ${section.title}'),
                  onSelected: (_) =>
                      setState(() => _selectedDossierSectionId = section.id),
                ),
            ],
          ),
          if (jalon.notes.trim().isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: colors.outlineVariant.withValues(alpha: 0.65),
                ),
              ),
              child: Text(
                'Notes du jalon : ${jalon.notes.trim()}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
        ],
      );
    } else {
      final featureGroup = _selectedFeatureId == null
          ? catalog.featureGroups.firstOrNull
          : (catalog.findFeature(_selectedFeatureId!) ??
                catalog.featureGroups.firstOrNull);
      if (featureGroup == null) {
        return Center(
          child: Text(
            'Sélectionnez une FEAT ou un dossier technique dans le sommaire.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        );
      }

      final meta = featureGroup.docFor(_selectedFeatureDocKind);
      docKey =
          'feat:${catalog.project.id}:${featureGroup.feature.id}:${_selectedFeatureDocKind.name}';
      markdown = ProjectDocumentationBuilder.buildFeatureMarkdown(
        project: catalog.project,
        group: featureGroup,
        kind: _selectedFeatureDocKind,
        companyGlossary: widget.controller.companyGlossary,
      );
      icon = Icons.description_outlined;
      title = meta.title;
      badge = meta.badge;
      filenameStem = meta.filenameStem;
      secondaryBadges = [
        if (featureGroup.targetRelease.isNotEmpty)
          _DocStatChip(
            icon: Icons.flag_outlined,
            label: featureGroup.targetRelease,
          ),
        _DocStatChip(
          icon: Icons.label_outline_rounded,
          label: featureGroup.feature.status.label,
        ),
      ];
      subBar = Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final docMeta in featureGroup.documents)
            ChoiceChip(
              key: ValueKey('doc-feat-kind-${docMeta.kind.name}'),
              visualDensity: VisualDensity.compact,
              selected: _selectedFeatureDocKind == docMeta.kind,
              avatar: Icon(
                _iconForFeatureDocKind(docMeta.kind),
                size: 15,
                color: _selectedFeatureDocKind == docMeta.kind
                    ? colors.onSecondaryContainer
                    : (docMeta.hasContent
                          ? colors.primary
                          : colors.onSurfaceVariant),
              ),
              label: Text('${docMeta.kind.label} (${docMeta.badge})'),
              onSelected: (_) =>
                  setState(() => _selectedFeatureDocKind = docMeta.kind),
            ),
        ],
      );
    }

    final summaryMarkdown = _summariesByDocKey[docKey];
    final hasSummary =
        summaryMarkdown != null && summaryMarkdown.trim().isNotEmpty;
    final isSummarizingDoc = _summarizingDocKey == docKey;
    final docSummaryError = _summaryErrorDocKey == docKey
        ? _summaryError
        : null;
    final effectiveShowingSummary =
        _showingSummary &&
        (hasSummary || isSummarizingDoc || docSummaryError != null);
    final activeMarkdown = (effectiveShowingSummary && hasSummary)
        ? summaryMarkdown
        : markdown;
    final activeTitle = (effectiveShowingSummary && hasSummary)
        ? 'Résumé — $title'
        : title;
    final activeFilenameStem = (effectiveShowingSummary && hasSummary)
        ? '${filenameStem}_resume'
        : filenameStem;

    // Une seule colonne stable garde la même instance SpecMarkdownWebViewPane
    // montée lors des changements de FEAT, de domaine ou de jalon.
    return Column(
      key: const ValueKey('doc-viewer-pane'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildViewerToolbar(
          context,
          docKey: docKey,
          icon: icon,
          title: activeTitle,
          originalTitle: title,
          badge: badge,
          secondaryBadges: secondaryBadges,
          originalMarkdown: markdown,
          activeMarkdown: activeMarkdown,
          filenameStem: activeFilenameStem,
          hasSummary: hasSummary,
          isSummarizing: isSummarizingDoc,
          hasSummaryError: docSummaryError != null,
          showingSummary: effectiveShowingSummary,
          subBar: subBar,
        ),
        Expanded(
          child: _buildDocumentBody(
            context,
            docKey: docKey,
            originalTitle: title,
            originalMarkdown: markdown,
            activeMarkdown: activeMarkdown,
            activeTitle: activeTitle,
            filenameStem: activeFilenameStem,
            isSummarizing: isSummarizingDoc,
            summaryError: docSummaryError,
            showingSummary: effectiveShowingSummary,
          ),
        ),
      ],
    );
  }

  Widget _buildViewerToolbar(
    BuildContext context, {
    required String docKey,
    required IconData icon,
    required String title,
    required String originalTitle,
    required String badge,
    required List<Widget> secondaryBadges,
    required String originalMarkdown,
    required String activeMarkdown,
    required String filenameStem,
    required bool hasSummary,
    required bool isSummarizing,
    required bool hasSummaryError,
    required bool showingSummary,
    required Widget subBar,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border(
          bottom: BorderSide(
            color: colors.outlineVariant.withValues(alpha: 0.7),
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Icon(icon, size: 18, color: colors.primary),
                  Text(
                    title,
                    key: const ValueKey('doc-active-title'),
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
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
                      badge,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSecondaryContainer,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  ...secondaryBadges,
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (hasSummary || isSummarizing || hasSummaryError) ...[
                    ChoiceChip(
                      key: const ValueKey('doc-view-original'),
                      label: const Text('Document'),
                      selected: !showingSummary,
                      visualDensity: VisualDensity.compact,
                      onSelected: (_) => setState(() => _showingSummary = false),
                    ),
                    ChoiceChip(
                      key: const ValueKey('doc-view-summary'),
                      label: Text(isSummarizing ? 'Résumé…' : 'Résumé'),
                      selected: showingSummary,
                      visualDensity: VisualDensity.compact,
                      onSelected: (_) => setState(() => _showingSummary = true),
                    ),
                  ],
                  FilledButton.tonalIcon(
                    key: const ValueKey('doc-summarize-btn'),
                    onPressed: isSummarizing
                        ? null
                        : () => _openSummarizeDialog(
                            docKey: docKey,
                            title: originalTitle,
                            markdown: originalMarkdown,
                          ),
                    icon: isSummarizing
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.auto_awesome_outlined, size: 16),
                    label: Text(hasSummary ? 'Résumer…' : 'Résumer'),
                  ),
                  FilterChip(
                    key: const ValueKey('doc-toggle-toc-btn'),
                    visualDensity: VisualDensity.compact,
                    avatar: const Icon(Icons.toc_rounded, size: 16),
                    label: const Text('Sommaire'),
                    selected: _showToc,
                    onSelected: (next) => setState(() => _showToc = next),
                  ),
                  OutlinedButton.icon(
                    key: const ValueKey('doc-copy-btn'),
                    onPressed: () => _copyMarkdown(activeMarkdown, title),
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    label: const Text('Copier'),
                  ),
                  OutlinedButton.icon(
                    key: const ValueKey('doc-export-md-btn'),
                    onPressed: _exporting
                        ? null
                        : () => _exportMarkdown(
                            markdown: activeMarkdown,
                            filenameStem: filenameStem,
                            title: title,
                          ),
                    icon: _exporting
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.download_rounded, size: 16),
                    label: const Text('Exporter .md'),
                  ),
                  OutlinedButton.icon(
                    key: const ValueKey('doc-open-browser-btn'),
                    onPressed: () => _openInExternalBrowser(
                      context,
                      markdown: activeMarkdown,
                      title: title,
                      filenameStem: filenameStem,
                    ),
                    icon: const Icon(Icons.open_in_browser_rounded, size: 16),
                    label: const Text('Navigateur'),
                  ),
                  IconButton.outlined(
                    key: const ValueKey('doc-print-btn'),
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Imprimer / Exporter en PDF',
                    onPressed: () => _printDocument(
                      context,
                      markdown: activeMarkdown,
                      title: title,
                      filenameStem: filenameStem,
                    ),
                    icon: const Icon(Icons.print_outlined, size: 18),
                  ),
                  IconButton.outlined(
                    key: const ValueKey('doc-fullscreen-viewer-btn'),
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Ouvrir en plein écran',
                    onPressed: () => _openHtmlViewer(
                      context,
                      markdown: activeMarkdown,
                      title: title,
                      filenameStem: filenameStem,
                    ),
                    icon: const Icon(Icons.fullscreen_rounded, size: 18),
                  ),
                ],
              ),
            ],
          ),
          subBar,
        ],
      ),
    );
  }

  Widget _buildDocumentBody(
    BuildContext context, {
    required String docKey,
    required String originalTitle,
    required String originalMarkdown,
    required String activeMarkdown,
    required String activeTitle,
    required String filenameStem,
    required bool isSummarizing,
    required String? summaryError,
    required bool showingSummary,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    if (showingSummary && (isSummarizing || summaryError != null)) {
      return _buildSummaryProgressOrError(
        context,
        theme: theme,
        colors: colors,
        docKey: docKey,
        originalTitle: originalTitle,
        originalMarkdown: originalMarkdown,
        summaryError: summaryError,
      );
    }

    return SpecMarkdownWebViewPane(
      key: const ValueKey('doc-webview-pane'),
      markdown: activeMarkdown,
      title: activeTitle,
      filenameStem: filenameStem,
      showToc: _showToc,
      surfaceBuilder: widget.markdownViewerSurfaceBuilder,
      openInBrowser: widget.markdownBrowserLauncher,
      onJsRunnerChanged: (runner) => _webViewJsRunner = runner,
    );
  }

  Widget _buildSummaryProgressOrError(
    BuildContext context, {
    required ThemeData theme,
    required ColorScheme colors,
    required String docKey,
    required String originalTitle,
    required String originalMarkdown,
    required String? summaryError,
  }) {
    if (summaryError != null) {
      return Center(
        key: const ValueKey('doc-summary-error'),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Card(
              elevation: 0,
              color: colors.errorContainer.withValues(alpha: 0.45),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.error_outline_rounded,
                      color: colors.error,
                      size: 36,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      summaryError,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onErrorContainer,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: [
                        FilledButton.icon(
                          key: const ValueKey('doc-summary-retry'),
                          onPressed: () => _startSummarize(
                            docKey: docKey,
                            title: originalTitle,
                            markdown: originalMarkdown,
                            options: _summaryOptions,
                          ),
                          icon: const Icon(Icons.refresh_rounded, size: 16),
                          label: const Text('Réessayer'),
                        ),
                        OutlinedButton.icon(
                          key: const ValueKey('doc-summary-copy-prompt'),
                          onPressed: () => _copySummaryPrompt(
                            title: originalTitle,
                            markdown: originalMarkdown,
                          ),
                          icon: const Icon(Icons.copy_rounded, size: 16),
                          label: const Text('Copier le prompt'),
                        ),
                        TextButton(
                          key: const ValueKey('doc-summary-back-original'),
                          onPressed: () =>
                              setState(() => _showingSummary = false),
                          child: const Text('Retour au document'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    final dark = theme.brightness == Brightness.dark;
    final mdBase = dark
        ? mdw.MarkdownConfig.darkConfig
        : mdw.MarkdownConfig.defaultConfig;
    final mdConfig = mdBase.copy(
      configs: [if (dark) mdw.PreConfig.darkConfig],
    );
    final previewText = _streamingSummaryBuffer.trim();

    return Column(
      key: const ValueKey('doc-summary-streaming'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const LinearProgressIndicator(minHeight: 3),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLowest,
            border: Border(bottom: BorderSide(color: colors.outlineVariant)),
          ),
          child: Row(
            children: [
              Icon(
                Icons.auto_awesome_rounded,
                size: 18,
                color: colors.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Génération du résumé en cours…',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      _summaryOptions.compactDescription,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                key: const ValueKey('doc-summary-cancel'),
                onPressed: () => _cancelSummarize(docKey),
                icon: const Icon(Icons.stop_circle_outlined, size: 16),
                label: const Text('Annuler'),
              ),
            ],
          ),
        ),
        Expanded(
          child: previewText.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(),
                      const SizedBox(height: 12),
                      Text(
                        'Analyse du document et rédaction du résumé…',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                )
              : SelectionArea(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 32,
                      vertical: 16,
                    ),
                    child: mdw.MarkdownBlock(
                      key: const ValueKey('doc-summary-streaming-body'),
                      data: previewText,
                      config: mdConfig,
                      selectable: false,
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  static IconData _iconForFeatureDocKind(FeatureDocKind kind) => switch (kind) {
    FeatureDocKind.specification => Icons.description_outlined,
    FeatureDocKind.ux => Icons.design_services_outlined,
    FeatureDocKind.qa => Icons.science_outlined,
    FeatureDocKind.cost => Icons.calculate_outlined,
  };
}

class _NavSectionCard extends StatelessWidget {
  const _NavSectionCard({
    required this.icon,
    required this.title,
    required this.countBadge,
    required this.child,
    super.key,
  });

  final IconData icon;
  final String title;
  final String countBadge;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: colors.outlineVariant.withValues(alpha: 0.7),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Row(
            children: [
              Icon(icon, size: 17, color: colors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: colors.secondaryContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  countBadge,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSecondaryContainer,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          child,
        ],
      ),
    );
  }
}

class _FeatureNavTile extends StatelessWidget {
  const _FeatureNavTile({
    required this.group,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final FeatureDocumentationGroup group;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Material(
      color: selected
          ? colors.primaryContainer.withValues(alpha: 0.55)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: selected
                  ? colors.primary.withValues(alpha: 0.65)
                  : colors.outlineVariant.withValues(alpha: 0.45),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 5,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.article_outlined,
                    size: 15,
                    color: selected ? colors.primary : colors.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      group.feature.displayLabel,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w600,
                        color: selected
                            ? colors.onPrimaryContainer
                            : colors.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  if (group.targetRelease.isNotEmpty)
                    _MiniPill(
                      label: group.targetRelease,
                      color: colors.tertiaryContainer,
                      textColor: colors.onTertiaryContainer,
                    ),
                  for (final doc in group.documents)
                    if (doc.hasContent)
                      _MiniPill(
                        label: doc.kind.shortLabel,
                        color: colors.secondaryContainer.withValues(alpha: 0.7),
                        textColor: colors.onSecondaryContainer,
                      ),
                  if (group.populatedDocumentsCount == 0)
                    _MiniPill(
                      label: 'À spécifier',
                      color: colors.surfaceContainerHighest,
                      textColor: colors.onSurfaceVariant,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DomainJalonsCard extends StatelessWidget {
  const _DomainJalonsCard({
    required this.domainDoc,
    required this.selectedDomainId,
    required this.selectedJalonId,
    required this.onSelectJalon,
    super.key,
  });

  final ImpactedDomainDocumentation domainDoc;
  final String? selectedDomainId;
  final String selectedJalonId;
  final ValueChanged<ImpactedDomainJalonEntry> onSelectJalon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final domain = domainDoc.domain;
    final isThisDomainSelected = selectedDomainId == domain.id;

    final reasonsTooltip = domainDoc.impactReasons.isEmpty
        ? 'Domaine du workspace'
        : 'Impact détecté via : ${domainDoc.impactReasons.join(', ')}';

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isThisDomainSelected
              ? colors.primary.withValues(alpha: 0.6)
              : colors.outlineVariant.withValues(alpha: 0.55),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          Tooltip(
            message: reasonsTooltip,
            child: Row(
              children: [
                Icon(
                  Icons.domain_rounded,
                  size: 16,
                  color: domainDoc.isDirectlyImpacted
                      ? colors.primary
                      : colors.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    domain.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  domain.domainCode,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontFamily: 'monospace',
                  ),
                ),
              ],
            ),
          ),
          if (domainDoc.impactingFeatures.isNotEmpty)
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final feat in domainDoc.impactingFeatures)
                  _MiniPill(
                    label: feat.code.trim().isNotEmpty
                        ? feat.code.trim()
                        : feat.name,
                    color: colors.primaryContainer.withValues(alpha: 0.7),
                    textColor: colors.onPrimaryContainer,
                  ),
              ],
            ),
          for (final jalon in domainDoc.jalons)
            _JalonNavTile(
              key: ValueKey('doc-domain-jalon-${domain.id}-${jalon.id}'),
              jalon: jalon,
              selected: isThisDomainSelected && selectedJalonId == jalon.id,
              onTap: () => onSelectJalon(jalon),
            ),
          if (domainDoc.frozenJalons.isEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 4, top: 2),
              child: Text(
                'Aucun jalon figé — état courant affiché',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _JalonNavTile extends StatelessWidget {
  const _JalonNavTile({
    required this.jalon,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final ImpactedDomainJalonEntry jalon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Material(
      color: selected
          ? colors.primaryContainer.withValues(alpha: 0.65)
          : colors.surfaceContainerLowest,
      borderRadius: BorderRadius.circular(7),
      child: InkWell(
        borderRadius: BorderRadius.circular(7),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(7),
            border: Border.all(
              color: selected
                  ? colors.primary.withValues(alpha: 0.7)
                  : colors.outlineVariant.withValues(alpha: 0.45),
            ),
          ),
          child: Row(
            children: [
              Icon(
                jalon.isCurrent ? Icons.edit_note_rounded : Icons.flag_rounded,
                size: 15,
                color: selected
                    ? colors.primary
                    : (jalon.isActiveBaseline
                          ? colors.tertiary
                          : colors.onSurfaceVariant),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            jalon.shortLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: selected
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                              color: selected
                                  ? colors.onPrimaryContainer
                                  : colors.onSurface,
                            ),
                          ),
                        ),
                        if (jalon.isActiveBaseline)
                          _MiniPill(
                            label: 'Actif',
                            color: colors.tertiaryContainer,
                            textColor: colors.onTertiaryContainer,
                          ),
                      ],
                    ),
                    Text(
                      jalon.metricsBadge,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DocStatChip extends StatelessWidget {
  const _DocStatChip({
    required this.icon,
    required this.label,
    this.highlighted = false,
  });

  final IconData icon;
  final String label;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: highlighted
            ? colors.tertiaryContainer
            : colors.surfaceContainerHighest.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 13,
            color: highlighted
                ? colors.onTertiaryContainer
                : colors.onSurfaceVariant,
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: highlighted
                  ? colors.onTertiaryContainer
                  : colors.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniPill extends StatelessWidget {
  const _MiniPill({
    required this.label,
    required this.color,
    required this.textColor,
  });

  final String label;
  final Color color;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          fontSize: 10.5,
          color: textColor,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
