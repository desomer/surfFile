/// Vue Design « Dossier technique & OpenSpec » ([OpenSpecSddView]) combinant :
/// 1. **Dossier technique** consolidant l'ensemble des étapes de Design
///    (Urbanisme & Architecture, Conception Backend, Infrastructure & Frontend),
/// 2. **Arborescence specs/ & Export** (`domains/`, `use-cases/`,
///    `infrastructure/`, `architecture/`),
/// 3. **Codebase · Prompt IA** (inspiré de `ReverseEngineeringView`).
library;

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../../ai/openspec_codebase_prompt.dart';
import '../../models/domain_catalog.dart';
import '../../models/spec_forge_project.dart';
import '../../services/exporters/openspec_sdd_exporter.dart';
import '../../services/exporters/technical_dossier_exporter.dart';
import '../../services/spec_forge_controller.dart';
import '../build/markdown_rules_preview.dart';
import '../spec_split_handle.dart';
import '../workspace/markdown_viewer_dialog.dart';
import 'api_contract_native_viewer.dart';
import 'design_domain_breadcrumb.dart';
import 'iteration_snapshot_dialogs.dart';
import 'json_schema_native_viewer.dart';

/// Atelier **Design › Dossier technique & OpenSpec**.
class OpenSpecSddView extends StatefulWidget {
  /// Crée la vue OpenSpec connectée au [controller].
  const OpenSpecSddView({
    required this.controller,
    required this.onBack,
    required this.onManageDomains,
    this.initialDomainId,
    this.onDomainChanged,
    this.pickDirectory,
    this.onExportedFolder,
    this.onCopiedFile,
    this.nowProvider,
    this.markdownViewerSurfaceBuilder,
    this.markdownBrowserLauncher,
    super.key,
  });

  /// Contrôleur principal portant le catalogue des domaines, ADR et projet actif.
  final SpecForgeController controller;

  /// Callback de retour vers la rubrique du menu.
  final VoidCallback onBack;

  /// Callback ouvrant la gestion des domaines lorsqu'aucun domaine n'existe.
  final VoidCallback onManageDomains;

  /// Identifiant optionnel du domaine sélectionné à l'ouverture.
  final String? initialDomainId;

  /// Notifie le parent lorsqu'un autre domaine est sélectionné.
  final ValueChanged<String?>? onDomainChanged;

  /// Sélecteur de dossier injectable (natif Windows par défaut).
  final DirectoryPickerCallback? pickDirectory;

  /// Callback optionnelle déclenchée après un export disque réussi.
  final ValueChanged<OpenSpecFolderExportResult>? onExportedFolder;

  /// Callback optionnelle déclenchée lors de la copie (tests).
  final ValueChanged<String>? onCopiedFile;

  /// Fournisseur d'horodatage injectable pour les tests déterministes.
  final DateTime Function()? nowProvider;

  /// Substitut optionnel de la WebView dans le visualiseur Markdown (tests).
  final SpecMarkdownViewerSurfaceBuilder? markdownViewerSurfaceBuilder;

  /// Lanceur navigateur optionnel pour le visualiseur Markdown (tests).
  final SpecMarkdownBrowserLauncher? markdownBrowserLauncher;

  @override
  State<OpenSpecSddView> createState() => _OpenSpecSddViewState();
}

class _OpenSpecSddViewState extends State<OpenSpecSddView>
    with SingleTickerProviderStateMixin {
  static const double _defaultTreeFraction = 0.28;
  static const String _allDossierSectionId = '__all__';

  late final TabController _tabController;
  final GlobalKey _splitKey = GlobalKey();
  final GlobalKey _dossierSplitKey = GlobalKey();
  double _treeFraction = _defaultTreeFraction;
  double _dossierFraction = _defaultTreeFraction;
  double _dragOffset = SpecSplitHandle.width / 2;
  double _dossierDragOffset = SpecSplitHandle.width / 2;

  // Contrôleurs de l'onglet Codebase (style ReverseEngineeringView).
  final _formKey = GlobalKey<FormState>();
  final _specsRootCtrl = TextEditingController(text: 'specs');
  final _includedPathsCtrl = TextEditingController();
  final _excludedPathsCtrl = TextEditingController(
    text: '.git\nnode_modules\nvendor\nbuild\ndist\n.dart_tool',
  );
  final _instructionsCtrl = TextEditingController();

  // Contrôleurs de l'onglet Arborescence specs/ & Export.
  final _exportDirCtrl = TextEditingController();

  OpenSpecCodebaseMode _codebaseMode = OpenSpecCodebaseMode.syncFromCodebase;
  String? _selectedDomainId;
  String? _syncedDirKey;
  String _selectedDossierSectionId = _allDossierSectionId;
  bool _showRawDossierMarkdown = false;
  bool _exportingDossier = false;
  String? _dossierExportStatus;
  bool _dossierExportIsError = false;
  String _selectedFileId = 'arch_context';
  bool _showRawMarkdown = false;
  bool _copyingPrompt = false;
  String? _promptFeedback;
  bool _promptCopyFailed = false;
  bool _exporting = false;
  String? _exportStatus;
  bool _exportIsError = false;

  // Générations coûteuses mémorisées : une sélection (clic sur un fichier ou
  // une étape) ne doit pas régénérer tout le bundle / dossier.
  List<Object?>? _bundleInputs;
  OpenSpecSddBundle? _bundleCache;
  List<Object?>? _dossierInputs;
  TechnicalDossierDocument? _dossierCache;

  static bool _sameInputs(List<Object?>? previous, List<Object?> next) {
    if (previous == null || previous.length != next.length) return false;
    for (var i = 0; i < next.length; i++) {
      if (!identical(previous[i], next[i])) return false;
    }
    return true;
  }

  OpenSpecSddBundle _bundleFor(
    DomainCatalog catalog,
    FunctionalDomain domain,
    Microservice? selectedService,
    SpecForgeProject? project,
  ) {
    final adrCatalog = widget.controller.adrCatalog;
    final inputs = <Object?>[
      catalog,
      domain,
      selectedService,
      project,
      adrCatalog,
    ];
    final cached = _bundleCache;
    if (cached != null && _sameInputs(_bundleInputs, inputs)) return cached;
    _bundleInputs = inputs;
    return _bundleCache = OpenSpecSddExporter.buildBundle(
      domain: domain,
      catalog: catalog,
      adrCatalog: adrCatalog,
      activeProject: project,
      selectedService: selectedService,
      generatedAt: widget.nowProvider?.call(),
    );
  }

  TechnicalDossierDocument _dossierFor(
    DomainCatalog catalog,
    FunctionalDomain domain,
    Microservice? selectedService,
    SpecForgeProject? project,
  ) {
    final adrCatalog = widget.controller.adrCatalog;
    final inputs = <Object?>[
      catalog,
      domain,
      selectedService,
      project,
      adrCatalog,
    ];
    final cached = _dossierCache;
    if (cached != null && _sameInputs(_dossierInputs, inputs)) return cached;
    _dossierInputs = inputs;
    return _dossierCache = TechnicalDossierExporter.buildDossier(
      domain: domain,
      catalog: catalog,
      adrCatalog: adrCatalog,
      activeProject: project,
      selectedService: selectedService,
      generatedAt: widget.nowProvider?.call(),
    );
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _selectedDomainId =
        widget.initialDomainId ?? widget.controller.activeDesignDomainId;
  }

  @override
  void didUpdateWidget(OpenSpecSddView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialDomainId != null &&
        widget.initialDomainId != oldWidget.initialDomainId) {
      _selectedDomainId = widget.initialDomainId;
      _syncedDirKey = null;
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _specsRootCtrl.dispose();
    _includedPathsCtrl.dispose();
    _excludedPathsCtrl.dispose();
    _instructionsCtrl.dispose();
    _exportDirCtrl.dispose();
    super.dispose();
  }

  FunctionalDomain? _resolveSelectedDomain(DomainCatalog catalog) {
    final domains = catalog.domains;
    if (domains.isEmpty) return null;
    final effectiveId =
        _selectedDomainId ?? widget.controller.activeDesignDomainId;
    return domains.where((d) => d.id == effectiveId).firstOrNull ??
        domains.first;
  }

  void _selectDomain(FunctionalDomain domain) {
    if (domain.id == _selectedDomainId &&
        widget.controller.activeDesignDomainId == domain.id) {
      return;
    }
    setState(() {
      _selectedDomainId = domain.id;
      _syncedDirKey = null;
      _exportStatus = null;
      _promptFeedback = null;
    });
    widget.controller.setActiveDesignDomainId(domain.id);
    widget.onDomainChanged?.call(domain.id);
  }

  void _syncDefaultExportDir(
    FunctionalDomain domain,
    Microservice? selectedService,
  ) {
    final key = '${domain.id}::${selectedService?.id ?? ''}';
    if (_syncedDirKey == key) return;
    _syncedDirKey = key;
    final sep = Platform.pathSeparator;
    final root = widget.controller.store.rootDirectory.path;
    final suffix = selectedService != null
        ? '${domain.domainCode}$sep${selectedService.serviceCode}'
        : domain.domainCode;
    _exportDirCtrl.text = '$root${sep}exports${sep}openspec$sep$suffix';
  }

  String _buildCodebasePrompt(
    DomainCatalog catalog,
    FunctionalDomain? selected,
    Microservice? selectedService,
    SpecForgeProject? project,
  ) => buildOpenSpecCodebasePrompt(
    mode: _codebaseMode,
    specsRootPath: _specsRootCtrl.text,
    includedPaths: _includedPathsCtrl.text,
    excludedPaths: _excludedPathsCtrl.text,
    instructions: _instructionsCtrl.text,
    domains: selected == null
        ? const <FunctionalDomain>[]
        : <FunctionalDomain>[selected],
    selectedService: selectedService,
    catalog: catalog,
    adrCatalog: widget.controller.adrCatalog,
    activeProject: project,
  );

  Future<void> _copyCodebasePrompt(String prompt) async {
    if (_formKey.currentState != null && !_formKey.currentState!.validate()) {
      return;
    }
    setState(() {
      _copyingPrompt = true;
      _promptFeedback = null;
    });
    try {
      await Clipboard.setData(ClipboardData(text: prompt));
      widget.onCopiedFile?.call(prompt);
      if (!mounted) return;
      setState(() {
        _promptCopyFailed = false;
        _promptFeedback = 'Prompt Codebase copié dans le presse-papiers.';
      });
    } on PlatformException catch (error) {
      if (!mounted) return;
      setState(() {
        _promptCopyFailed = true;
        _promptFeedback =
            'Copie impossible : ${error.message ?? error.code}';
      });
    } finally {
      if (mounted) {
        setState(() => _copyingPrompt = false);
      }
    }
  }

  Future<void> _browseDirectory() async {
    final current = _exportDirCtrl.text.trim();
    final picker =
        widget.pickDirectory ?? ApplicationSelectorDialog.pickDirectoryNative;
    final chosen = await picker(current.isEmpty ? null : current);
    if (chosen == null || chosen.trim().isEmpty || !mounted) return;
    setState(() {
      _exportDirCtrl.text = chosen.trim();
      _exportStatus = null;
    });
  }

  Future<void> _exportBundle(OpenSpecSddBundle bundle) async {
    final rawPath = _exportDirCtrl.text.trim();
    if (rawPath.isEmpty) {
      setState(() {
        _exportStatus = 'Veuillez indiquer un dossier de destination.';
        _exportIsError = true;
      });
      return;
    }
    setState(() {
      _exporting = true;
      _exportStatus = null;
      _exportIsError = false;
    });
    try {
      final result = await OpenSpecSddExporter.exportToDirectory(
        bundle: bundle,
        outputDirectory: Directory(rawPath),
        exportedAt: widget.nowProvider?.call(),
      );
      widget.onExportedFolder?.call(result);
      if (!mounted) return;
      setState(() {
        _exporting = false;
        _exportIsError = false;
        _exportStatus =
            '${result.exportedFiles.length} fichier(s) exporté(s) dans ${result.outputDirectory.path}';
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _exporting = false;
        _exportIsError = true;
        _exportStatus = 'Échec de l’export specs/ : $error';
      });
    }
  }

  Future<void> _copyEntryContent(OpenSpecFileEntry entry) async {
    await Clipboard.setData(ClipboardData(text: entry.content));
    widget.onCopiedFile?.call(entry.content);
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('${entry.relativePath} copié dans le presse-papiers'),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
  }

  String _previewMarkdownForEntry(OpenSpecFileEntry entry) {
    final lower = entry.relativePath.toLowerCase();
    if (lower.endsWith('.yaml') || lower.endsWith('.yml')) {
      return '```yaml\n${entry.content.trimRight()}\n```\n';
    }
    return entry.content;
  }

  void _openFullViewer(BuildContext context, OpenSpecFileEntry entry) {
    unawaited(
      showSpecMarkdownViewerDialog(
        context,
        markdown: _previewMarkdownForEntry(entry),
        title: entry.relativePath,
        filenameStem: 'openspec_${entry.id}',
        surfaceBuilder: widget.markdownViewerSurfaceBuilder,
        openInBrowser: widget.markdownBrowserLauncher,
      ),
    );
  }

  Future<void> _copyDossierMarkdown(String markdown, String label) async {
    await Clipboard.setData(ClipboardData(text: markdown));
    widget.onCopiedFile?.call(markdown);
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('$label copié dans le presse-papiers'),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
  }

  void _openDossierViewer(
    BuildContext context, {
    required String markdown,
    required String title,
    required String stem,
  }) {
    unawaited(
      showSpecMarkdownViewerDialog(
        context,
        markdown: markdown,
        title: title,
        filenameStem: stem,
        surfaceBuilder: widget.markdownViewerSurfaceBuilder,
        openInBrowser: widget.markdownBrowserLauncher,
      ),
    );
  }

  Future<void> _exportDossierMarkdown({
    required TechnicalDossierDocument dossier,
    required FunctionalDomain domain,
    Microservice? selectedService,
  }) async {
    final rawPath = _exportDirCtrl.text.trim();
    if (rawPath.isEmpty) {
      setState(() {
        _dossierExportStatus = 'Veuillez indiquer un dossier de destination.';
        _dossierExportIsError = true;
      });
      return;
    }
    setState(() {
      _exportingDossier = true;
      _dossierExportStatus = null;
      _dossierExportIsError = false;
    });
    try {
      final file = await TechnicalDossierExporter.exportMarkdownToDirectory(
        dossier: dossier,
        domain: domain,
        outputDirectory: Directory(rawPath),
        selectedService: selectedService,
      );
      if (!mounted) return;
      setState(() {
        _exportingDossier = false;
        _dossierExportIsError = false;
        _dossierExportStatus = 'Dossier technique exporté : ${file.path}';
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _exportingDossier = false;
        _dossierExportIsError = true;
        _dossierExportStatus = 'Échec de l’export : $error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) => _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final catalog = widget.controller.domainCatalog;
    final domains = catalog.domains;
    final selected = _resolveSelectedDomain(catalog);
    final backendServices = selected == null
        ? const <Microservice>[]
        : catalog.backendServicesForDomain(selected.id);
    final selectedServiceId = widget.controller.activeDesignBackendServiceIdFor(
      selected?.id,
    );
    final selectedService = selectedServiceId == null
        ? null
        : backendServices.where((s) => s.id == selectedServiceId).firstOrNull;
    final project = widget.controller.project;

    return Column(
      key: const ValueKey('openspec-sdd-view'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DesignDomainBreadcrumbBar(
          domains: domains,
          selectedDomain: selected,
          onDomainSelected: _selectDomain,
          segments: [
            if (selected != null && backendServices.isNotEmpty)
              buildDesignServiceBreadcrumbSegment(
                services: backendServices,
                selectedService: selectedService,
                onServiceSelected: (serviceId) {
                  widget.controller.setActiveDesignBackendServiceId(
                    selected.id,
                    serviceId,
                  );
                  setState(() {
                    _syncedDirKey = null;
                    _promptFeedback = null;
                  });
                },
              ),
            const DesignBreadcrumbSegment(
              key: ValueKey('openspec-crumb'),
              label: 'Dossier technique & OpenSpec',
            ),
          ],
        ),
        if (selected != null)
          DomainIterationSnapshotBar(
            controller: widget.controller,
            domain: selected,
            compact: true,
          ),
        Container(
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            border: Border(
              bottom: BorderSide(
                color: colors.outlineVariant.withValues(alpha: 0.7),
              ),
            ),
          ),
          child: TabBar(
            key: const ValueKey('openspec-tabs'),
            controller: _tabController,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: const [
              Tab(
                key: ValueKey('openspec-tab-dossier'),
                icon: Icon(Icons.menu_book_outlined, size: 18),
                text: 'Dossier technique',
              ),
              Tab(
                key: ValueKey('openspec-tab-tree'),
                icon: Icon(Icons.folder_copy_outlined, size: 18),
                text: 'Arborescence specs/ & Export',
              ),
              Tab(
                key: ValueKey('openspec-tab-codebase'),
                icon: Icon(Icons.terminal_rounded, size: 18),
                text: 'Codebase · Prompt IA',
              ),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              Builder(
                builder: (context) => selected == null
                    ? _buildNoDomainPlaceholder(context)
                    : _buildTechnicalDossierTab(
                        context,
                        catalog,
                        selected,
                        selectedService,
                        project,
                      ),
              ),
              Builder(
                builder: (context) => selected == null
                    ? _buildNoDomainPlaceholder(context)
                    : _buildTreeExportTab(
                        context,
                        catalog,
                        selected,
                        selectedService,
                        project,
                      ),
              ),
              Builder(
                builder: (context) => _buildCodebaseTab(
                  context,
                  catalog,
                  selected,
                  selectedService,
                  project,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildNoDomainPlaceholder(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 12,
          children: [
            Text(
              'Ajoutez un domaine applicatif pour générer le Dossier technique et l’arborescence specs/.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            FilledButton.tonalIcon(
              key: const ValueKey('openspec-manage-domains-btn'),
              onPressed: widget.onManageDomains,
              icon: const Icon(Icons.domain),
              label: const Text('Gestion des domaines applicatifs'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTechnicalDossierTab(
    BuildContext context,
    DomainCatalog catalog,
    FunctionalDomain domain,
    Microservice? selectedService,
    SpecForgeProject? project,
  ) {
    _syncDefaultExportDir(domain, selectedService);

    final dossier = _dossierFor(catalog, domain, selectedService, project);

    final selectedSection = _selectedDossierSectionId == _allDossierSectionId
        ? null
        : dossier.sections
              .where((s) => s.id == _selectedDossierSectionId)
              .firstOrNull;
    final activeTitle = selectedSection == null
        ? '${dossier.title} (Complet)'
        : '${selectedSection.stepNumber}. ${selectedSection.title}';
    final activeBadge = selectedSection == null
        ? '${dossier.populatedStepsCount}/${dossier.sections.length} étapes'
        : selectedSection.badge;
    final activeMarkdown = selectedSection == null
        ? dossier.fullMarkdown
        : selectedSection.markdown;
    final activeStem = selectedSection == null
        ? 'dossier_technique_${domain.domainCode}'
        : 'dossier_technique_${domain.domainCode}_${selectedSection.id}';

    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 900;
        final leftPane = _buildDossierLeftColumn(
          context,
          dossier,
          domain,
          selectedService,
        );
        final rightPane = _buildDossierRightColumn(
          context,
          title: activeTitle,
          badge: activeBadge,
          markdown: activeMarkdown,
          stem: activeStem,
        );

        if (isNarrow) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(height: 360, child: leftPane),
              const Divider(height: 1),
              Expanded(child: rightPane),
            ],
          );
        }

        const minLeading = 240.0;
        const minTrailing = 380.0;
        final colors = Theme.of(context).colorScheme;
        final collapsed = _dossierFraction <= 0;
        final available = math.max(
          0.0,
          constraints.maxWidth - SpecSplitHandle.width,
        );
        final roomy = available > minLeading + minTrailing;
        final minFrac = roomy ? minLeading / available : 0.2;
        final maxFrac = roomy ? (available - minTrailing) / available : 0.65;
        final leadingWidth = collapsed
            ? 38.0
            : available * _dossierFraction.clamp(minFrac, maxFrac);

        return Row(
          key: _dossierSplitKey,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (collapsed)
              Container(
                key: const ValueKey('openspec-dossier-collapsed'),
                width: 38,
                color: colors.surfaceContainerLow,
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(
                  spacing: 8,
                  children: [
                    IconButton(
                      key: const ValueKey('openspec-dossier-expand-btn'),
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Afficher le sommaire du dossier technique',
                      onPressed: () => setState(
                        () => _dossierFraction = _defaultTreeFraction,
                      ),
                      icon: const Icon(Icons.chevron_right_rounded),
                    ),
                    Icon(
                      Icons.menu_book_outlined,
                      size: 16,
                      color: colors.onSurfaceVariant,
                    ),
                  ],
                ),
              )
            else
              SizedBox(
                key: const ValueKey('openspec-dossier-pane'),
                width: leadingWidth,
                child: leftPane,
              ),
            SpecSplitHandle(
              key: const ValueKey('openspec-dossier-split-handle'),
              onDoubleTap: () =>
                  setState(() => _dossierFraction = _defaultTreeFraction),
              onHorizontalDragDown: (drag) {
                final box =
                    _dossierSplitKey.currentContext?.findRenderObject()
                        as RenderBox?;
                _dossierDragOffset = box == null || collapsed
                    ? SpecSplitHandle.width / 2
                    : (box.globalToLocal(drag.globalPosition).dx - leadingWidth)
                          .clamp(0.0, SpecSplitHandle.width);
              },
              onHorizontalDragUpdate: (drag) {
                final box =
                    _dossierSplitKey.currentContext?.findRenderObject()
                        as RenderBox?;
                if (box == null || available <= 0) return;
                final width =
                    box.globalToLocal(drag.globalPosition).dx -
                    _dossierDragOffset;
                if (collapsed) {
                  if (width > 60) {
                    setState(
                      () => _dossierFraction = (width / available).clamp(
                        minFrac,
                        maxFrac,
                      ),
                    );
                  }
                } else if (width < 140) {
                  setState(() => _dossierFraction = 0);
                } else {
                  setState(
                    () => _dossierFraction = (width / available).clamp(
                      minFrac,
                      maxFrac,
                    ),
                  );
                }
              },
            ),
            Expanded(child: rightPane),
          ],
        );
      },
    );
  }

  Widget _buildDossierLeftColumn(
    BuildContext context,
    TechnicalDossierDocument dossier,
    FunctionalDomain domain,
    Microservice? selectedService,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: colors.outlineVariant.withValues(alpha: 0.7),
              ),
            ),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _MetricChip(
                  label:
                      '${dossier.populatedStepsCount}/${dossier.sections.length} étapes',
                  icon: Icons.menu_book_outlined,
                ),
                _MetricChip(
                  label: domain.name,
                  icon: Icons.domain_outlined,
                ),
                if (selectedService != null)
                  _MetricChip(
                    label: selectedService.name,
                    icon: Icons.apps_rounded,
                  ),
              ],
            ),
          ),
          Container(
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
              spacing: 4,
              children: [
                Text(
                  'Étapes de Design',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                _DossierSectionTile(
                  key: const ValueKey('openspec-dossier-section-all'),
                  icon: Icons.auto_stories_outlined,
                  label: 'Dossier complet (toutes les étapes)',
                  badge: '${dossier.populatedStepsCount}/${dossier.sections.length}',
                  selected: _selectedDossierSectionId == _allDossierSectionId,
                  hasContent: dossier.populatedStepsCount > 0,
                  onTap: () => setState(
                    () => _selectedDossierSectionId = _allDossierSectionId,
                  ),
                ),
                for (final group in TechnicalDossierGroup.values) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 8, bottom: 2, left: 4),
                    child: Text(
                      group.label,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colors.primary,
                      ),
                    ),
                  ),
                  for (final section in dossier.sections.where(
                    (s) => s.group == group,
                  ))
                    _DossierSectionTile(
                      key: ValueKey('openspec-dossier-section-${section.id}'),
                      icon: _iconForDossierStep(section.id),
                      label: '${section.stepNumber}. ${section.title}',
                      badge: section.badge,
                      selected: _selectedDossierSectionId == section.id,
                      hasContent: section.itemCount > 0,
                      onTap: () => setState(
                        () => _selectedDossierSectionId = section.id,
                      ),
                    ),
                ],
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: colors.outlineVariant.withValues(alpha: 0.7),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                Text(
                  'Exporter le Dossier technique',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const ValueKey('openspec-dossier-export-dir'),
                        controller: _exportDirCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Dossier cible',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.outlined(
                      key: const ValueKey('openspec-dossier-browse-btn'),
                      tooltip: 'Choisir un dossier…',
                      onPressed: _browseDirectory,
                      icon: const Icon(Icons.folder_open_rounded),
                    ),
                  ],
                ),
                FilledButton.icon(
                  key: const ValueKey('openspec-dossier-export-md-btn'),
                  onPressed: _exportingDossier
                      ? null
                      : () => _exportDossierMarkdown(
                          dossier: dossier,
                          domain: domain,
                          selectedService: selectedService,
                        ),
                  icon: _exportingDossier
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.download_rounded),
                  label: Text(
                    _exportingDossier
                        ? 'Export en cours…'
                        : 'Exporter le dossier (.md)',
                  ),
                ),
                if (_dossierExportStatus != null)
                  Container(
                    key: const ValueKey('openspec-dossier-export-status'),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: _dossierExportIsError
                          ? colors.errorContainer
                          : colors.primaryContainer.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      _dossierExportStatus!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: _dossierExportIsError
                            ? colors.onErrorContainer
                            : colors.onPrimaryContainer,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDossierRightColumn(
    BuildContext context, {
    required String title,
    required String badge,
    required String markdown,
    required String stem,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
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
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.menu_book_outlined,
                    size: 18,
                    color: colors.primary,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      title,
                      key: const ValueKey('openspec-dossier-active-title'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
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
                ],
              ),
              Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SegmentedButton<bool>(
                    key: const ValueKey('openspec-dossier-view-toggle'),
                    segments: const [
                      ButtonSegment<bool>(
                        value: false,
                        icon: Icon(Icons.visibility_outlined, size: 16),
                        label: Text('Aperçu'),
                      ),
                      ButtonSegment<bool>(
                        value: true,
                        icon: Icon(Icons.code_rounded, size: 16),
                        label: Text('Markdown'),
                      ),
                    ],
                    selected: <bool>{_showRawDossierMarkdown},
                    onSelectionChanged: (sel) {
                      setState(() => _showRawDossierMarkdown = sel.first);
                    },
                  ),
                  OutlinedButton.icon(
                    key: const ValueKey('openspec-dossier-copy-btn'),
                    onPressed: () => _copyDossierMarkdown(markdown, title),
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    label: const Text('Copier'),
                  ),
                  FilledButton.tonalIcon(
                    key: const ValueKey('openspec-dossier-viewer-btn'),
                    onPressed: () => _openDossierViewer(
                      context,
                      markdown: markdown,
                      title: title,
                      stem: stem,
                    ),
                    icon: const Icon(Icons.open_in_new_rounded, size: 16),
                    label: const Text('Visualiseur HTML / Mermaid'),
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: _showRawDossierMarkdown
                ? Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerLowest,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: colors.outlineVariant.withValues(alpha: 0.75),
                      ),
                    ),
                    child: SingleChildScrollView(
                      child: SelectableText(
                        markdown,
                        key: const ValueKey('openspec-dossier-raw-markdown'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontFamily: 'monospace',
                          height: 1.45,
                        ),
                      ),
                    ),
                  )
                : MarkdownRulesPreview(
                    key: ValueKey(
                      'openspec-dossier-preview-$_selectedDossierSectionId',
                    ),
                    markdown: markdown,
                    label: title,
                    onOpenFullViewer: () => _openDossierViewer(
                      context,
                      markdown: markdown,
                      title: title,
                      stem: stem,
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  static IconData _iconForDossierStep(String id) => switch (id) {
    'domain_management' => Icons.domain_rounded,
    'systems_services' => Icons.apps_rounded,
    'architecture_decisions' => Icons.gavel_rounded,
    'context_map' => Icons.account_tree_rounded,
    'models_contracts' => Icons.data_object_rounded,
    'value_objects' => Icons.diamond_outlined,
    'outbound_mapping' => Icons.map_outlined,
    'usecase_orchestration' => Icons.check_circle_outline_rounded,
    'inbound_entry_points' => Icons.hub_outlined,
    'infra_adapters' => Icons.dns_outlined,
    'frontend_design' => Icons.dashboard_customize_outlined,
    _ => Icons.description_outlined,
  };

  Widget _buildCodebaseTab(
    BuildContext context,
    DomainCatalog catalog,
    FunctionalDomain? selected,
    Microservice? selectedService,
    SpecForgeProject? project,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final prompt = _buildCodebasePrompt(
      catalog,
      selected,
      selectedService,
      project,
    );

    return Align(
      alignment: Alignment.topCenter,
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: colors.primaryContainer,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      Icons.integration_instructions_outlined,
                      color: colors.onPrimaryContainer,
                      size: 26,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'OpenSpec · Codebase & Specs',
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Préparer un prompt agentique pour synchroniser ou vérifier le codebase avec specs/ (domains, use-cases, architecture).',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(color: colors.outlineVariant),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Form(
                    key: _formKey,
                    onChanged: () => setState(() => _promptFeedback = null),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 16,
                      children: [
                        const Text(
                          'Copiez ce prompt dans une IA ayant accès à votre dépôt (Copilot, Claude Code, Cursor). '
                          'L’agent travaille avec l’arborescence specs/ (domains/, use-cases/, architecture/context.md, '
                          'containers.md, components.md, adr/) et les ADR acceptés de SuperSpecForge.',
                        ),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: DropdownButton<OpenSpecCodebaseMode>(
                            key: const ValueKey('openspec-mode-dropdown'),
                            value: _codebaseMode,
                            underline: const SizedBox.shrink(),
                            items: [
                              for (final mode in OpenSpecCodebaseMode.values)
                                DropdownMenuItem<OpenSpecCodebaseMode>(
                                  value: mode,
                                  child: Text(mode.label),
                                ),
                            ],
                            onChanged: (next) {
                              if (next == null) return;
                              setState(() {
                                _codebaseMode = next;
                                _promptFeedback = null;
                              });
                            },
                          ),
                        ),
                        Text(
                          _codebaseMode.description,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        TextFormField(
                          key: const ValueKey('openspec-specs-root-field'),
                          controller: _specsRootCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Dossier cible des specs dans le dépôt',
                            helperText:
                                'Ex. specs (contiendra domains/, use-cases/ et architecture/).',
                          ),
                        ),
                        TextFormField(
                          key: const ValueKey('openspec-included-paths'),
                          controller: _includedPathsCtrl,
                          minLines: 1,
                          maxLines: 4,
                          decoration: const InputDecoration(
                            labelText: 'Chemins inclus (optionnel, un par ligne)',
                            helperText: 'Vide : tout le dépôt, hors exclusions.',
                          ),
                        ),
                        TextFormField(
                          key: const ValueKey('openspec-excluded-paths'),
                          controller: _excludedPathsCtrl,
                          minLines: 2,
                          maxLines: 4,
                          decoration: const InputDecoration(
                            labelText: 'Chemins exclus (un par ligne)',
                            helperText: 'Les exclusions priment sur les chemins inclus.',
                          ),
                        ),
                        TextFormField(
                          key: const ValueKey('openspec-instructions'),
                          controller: _instructionsCtrl,
                          minLines: 2,
                          maxLines: 5,
                          decoration: const InputDecoration(
                            labelText:
                                'Contexte métier et consignes complémentaires',
                            hintText:
                                'Stack cible, conventions de nommage, modules prioritaires…',
                          ),
                        ),
                        ExpansionTile(
                          key: const ValueKey('openspec-prompt-preview'),
                          tilePadding: EdgeInsets.zero,
                          title: const Text('Aperçu du prompt Codebase'),
                          children: [
                            Align(
                              alignment: Alignment.centerLeft,
                              child: SelectableText(
                                prompt,
                                key: const ValueKey('openspec-prompt-text'),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontFamily: 'monospace',
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          alignment: WrapAlignment.end,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 12,
                          runSpacing: 8,
                          children: [
                            if (_promptFeedback != null)
                              Text(
                                _promptFeedback!,
                                key: const ValueKey('openspec-copy-feedback'),
                                style: TextStyle(
                                  color: _promptCopyFailed
                                      ? colors.error
                                      : colors.primary,
                                ),
                              ),
                            OutlinedButton.icon(
                              key: const ValueKey('openspec-open-tree-tab-btn'),
                              onPressed: () => _tabController.animateTo(1),
                              icon: const Icon(
                                Icons.folder_copy_outlined,
                                size: 18,
                              ),
                              label: const Text('Voir l’arborescence specs/'),
                            ),
                            FilledButton.icon(
                              key: const ValueKey('openspec-copy-prompt-btn'),
                              onPressed: _copyingPrompt
                                  ? null
                                  : () => _copyCodebasePrompt(prompt),
                              icon: const Icon(Icons.copy_rounded, size: 18),
                              label: const Text('Copier le prompt'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTreeExportTab(
    BuildContext context,
    DomainCatalog catalog,
    FunctionalDomain domain,
    Microservice? selectedService,
    SpecForgeProject? project,
  ) {
    _syncDefaultExportDir(domain, selectedService);

    final bundle = _bundleFor(catalog, domain, selectedService, project);

    final selectedEntry =
        bundle.files.where((f) => f.id == _selectedFileId).firstOrNull ??
        bundle.files.first;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 900;
        final leftPane = _buildTreeLeftColumn(context, bundle, selectedEntry);
        final rightPane = _buildTreeRightColumn(context, selectedEntry);

        if (isNarrow) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(height: 360, child: leftPane),
              const Divider(height: 1),
              Expanded(child: rightPane),
            ],
          );
        }

        const minLeading = 240.0;
        const minTrailing = 380.0;
        final colors = Theme.of(context).colorScheme;
        final collapsed = _treeFraction <= 0;
        final available = math.max(
          0.0,
          constraints.maxWidth - SpecSplitHandle.width,
        );
        final roomy = available > minLeading + minTrailing;
        final minFrac = roomy ? minLeading / available : 0.2;
        final maxFrac = roomy ? (available - minTrailing) / available : 0.65;
        final leadingWidth = collapsed
            ? 38.0
            : available * _treeFraction.clamp(minFrac, maxFrac);

        return Row(
          key: _splitKey,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (collapsed)
              Container(
                key: const ValueKey('openspec-tree-collapsed'),
                width: 38,
                color: colors.surfaceContainerLow,
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(
                  spacing: 8,
                  children: [
                    IconButton(
                      key: const ValueKey('openspec-tree-expand-btn'),
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Afficher l’arborescence specs/',
                      onPressed: () =>
                          setState(() => _treeFraction = _defaultTreeFraction),
                      icon: const Icon(Icons.chevron_right_rounded),
                    ),
                    Icon(
                      Icons.folder_copy_outlined,
                      size: 16,
                      color: colors.onSurfaceVariant,
                    ),
                  ],
                ),
              )
            else
              SizedBox(
                key: const ValueKey('openspec-tree-pane'),
                width: leadingWidth,
                child: leftPane,
              ),
            SpecSplitHandle(
              key: const ValueKey('openspec-split-handle'),
              onDoubleTap: () =>
                  setState(() => _treeFraction = _defaultTreeFraction),
              onHorizontalDragDown: (drag) {
                final box =
                    _splitKey.currentContext?.findRenderObject() as RenderBox?;
                _dragOffset = box == null || collapsed
                    ? SpecSplitHandle.width / 2
                    : (box.globalToLocal(drag.globalPosition).dx - leadingWidth)
                          .clamp(0.0, SpecSplitHandle.width);
              },
              onHorizontalDragUpdate: (drag) {
                final box =
                    _splitKey.currentContext?.findRenderObject() as RenderBox?;
                if (box == null || available <= 0) return;
                final width =
                    box.globalToLocal(drag.globalPosition).dx - _dragOffset;
                if (collapsed) {
                  if (width > 60) {
                    setState(
                      () => _treeFraction = (width / available).clamp(
                        minFrac,
                        maxFrac,
                      ),
                    );
                  }
                } else if (width < 140) {
                  setState(() => _treeFraction = 0);
                } else {
                  setState(
                    () => _treeFraction = (width / available).clamp(
                      minFrac,
                      maxFrac,
                    ),
                  );
                }
              },
            ),
            Expanded(child: rightPane),
          ],
        );
      },
    );
  }

  Widget _buildTreeLeftColumn(
    BuildContext context,
    OpenSpecSddBundle bundle,
    OpenSpecFileEntry selectedEntry,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: colors.outlineVariant.withValues(alpha: 0.7),
              ),
            ),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _MetricChip(
                  label: '${bundle.domainsCount} modèle(s)',
                  icon: Icons.data_object_rounded,
                ),
                _MetricChip(
                  label: '${bundle.useCasesCount} use case(s)',
                  icon: Icons.check_circle_outline_rounded,
                ),
                _MetricChip(
                  label: '${bundle.contractsCount} contrat(s)',
                  icon: Icons.api_rounded,
                ),
                _MetricChip(
                  label: '${bundle.infrastructureCount} infra',
                  icon: Icons.dns_outlined,
                ),
                _MetricChip(
                  label: '${bundle.adrCount} ADR',
                  icon: Icons.gavel_rounded,
                ),
              ],
            ),
          ),
          _buildTreeCard(theme, colors, bundle, selectedEntry),
          _buildExportCard(theme, colors, bundle),
        ],
      ),
    );
  }

  Widget _buildTreeCard(
    ThemeData theme,
    ColorScheme colors,
    OpenSpecSddBundle bundle,
    OpenSpecFileEntry selectedEntry,
  ) {
    final domainEntries = bundle.files
        .where((f) => f.folderGroup == 'domains')
        .toList(growable: false);
    final domainFolders = <String, List<OpenSpecFileEntry>>{};
    for (final entry in domainEntries) {
      final parts = entry.relativePath.split('/');
      final folder = parts.length > 2 ? parts[2] : 'domain';
      domainFolders.putIfAbsent(folder, () => <OpenSpecFileEntry>[]).add(entry);
    }
    final useCaseEntries = bundle.files
        .where((f) => f.folderGroup == 'use-cases')
        .toList(growable: false);
    final restContractEntries = bundle.files
        .where((f) => f.folderGroup == 'contracts/rest')
        .toList(growable: false);
    final graphqlContractEntries = bundle.files
        .where((f) => f.folderGroup == 'contracts/graphql')
        .toList(growable: false);
    final eventContractEntries = bundle.files
        .where((f) => f.folderGroup == 'contracts/events')
        .toList(growable: false);
    final asyncApiContractEntries = bundle.files
        .where((f) => f.folderGroup == 'contracts/asyncapi')
        .toList(growable: false);
    final infraEntries = bundle.files
        .where((f) => f.folderGroup == 'infrastructure')
        .toList(growable: false);
    final archEntries = bundle.files
        .where((f) => f.folderGroup == 'architecture')
        .toList(growable: false);
    final adrEntries = bundle.files
        .where((f) => f.folderGroup == 'architecture/adr')
        .toList(growable: false);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.7)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 2,
        children: [
          Text(
            'Arborescence specs/',
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          const _FolderRow(label: 'specs/', depth: 0),
          const _FolderRow(label: 'domains/', depth: 1),
          for (final folderEntry in domainFolders.entries) ...[
            _FolderRow(
              label: '${folderEntry.key}/',
              depth: 2,
            ),
            for (final entry in folderEntry.value)
              _FileTile(
                entry: entry,
                depth: 3,
                selected: selectedEntry.id == entry.id,
                onTap: () => setState(() => _selectedFileId = entry.id),
              ),
          ],
          const _FolderRow(label: 'use-cases/', depth: 1),
          for (final entry in useCaseEntries) ...[
            _FolderRow(
              label: '${entry.relativePath.split('/')[2]}/',
              depth: 2,
            ),
            _FileTile(
              entry: entry,
              depth: 3,
              selected: selectedEntry.id == entry.id,
              onTap: () => setState(() => _selectedFileId = entry.id),
            ),
          ],
          const _FolderRow(label: 'contracts/', depth: 1),
          const _FolderRow(label: 'rest/', depth: 2),
          for (final entry in restContractEntries)
            _FileTile(
              entry: entry,
              depth: 3,
              selected: selectedEntry.id == entry.id,
              onTap: () => setState(() => _selectedFileId = entry.id),
            ),
          if (graphqlContractEntries.isNotEmpty) ...[
            const _FolderRow(label: 'graphql/', depth: 2),
            for (final entry in graphqlContractEntries)
              _FileTile(
                entry: entry,
                depth: 3,
                selected: selectedEntry.id == entry.id,
                onTap: () => setState(() => _selectedFileId = entry.id),
              ),
          ],
          const _FolderRow(label: 'events/', depth: 2),
          for (final entry in eventContractEntries)
            _FileTile(
              entry: entry,
              depth: 3,
              selected: selectedEntry.id == entry.id,
              onTap: () => setState(() => _selectedFileId = entry.id),
            ),
          const _FolderRow(label: 'asyncapi/', depth: 2),
          for (final entry in asyncApiContractEntries)
            _FileTile(
              entry: entry,
              depth: 3,
              selected: selectedEntry.id == entry.id,
              onTap: () => setState(() => _selectedFileId = entry.id),
            ),
          const _FolderRow(label: 'infrastructure/', depth: 1),
          for (final entry in infraEntries) ...[
            _FolderRow(
              label: '${entry.relativePath.split('/')[2]}/',
              depth: 2,
            ),
            _FileTile(
              entry: entry,
              depth: 3,
              selected: selectedEntry.id == entry.id,
              onTap: () => setState(() => _selectedFileId = entry.id),
            ),
          ],
          const _FolderRow(label: 'architecture/', depth: 1),
          for (final entry in archEntries)
            _FileTile(
              entry: entry,
              depth: 2,
              selected: selectedEntry.id == entry.id,
              onTap: () => setState(() => _selectedFileId = entry.id),
            ),
          const _FolderRow(label: 'adr/', depth: 2),
          for (final entry in adrEntries)
            _FileTile(
              entry: entry,
              depth: 3,
              selected: selectedEntry.id == entry.id,
              onTap: () => setState(() => _selectedFileId = entry.id),
            ),
        ],
      ),
    );
  }

  Widget _buildExportCard(
    ThemeData theme,
    ColorScheme colors,
    OpenSpecSddBundle bundle,
  ) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.7)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Text(
            'Exporter le dossier specs/',
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('openspec-export-dir-field'),
                  controller: _exportDirCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Dossier cible (dépôt Git ou dossier specs)',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.outlined(
                key: const ValueKey('openspec-browse-dir-btn'),
                tooltip: 'Choisir un dossier…',
                onPressed: _browseDirectory,
                icon: const Icon(Icons.folder_open_rounded),
              ),
            ],
          ),
          FilledButton.icon(
            key: const ValueKey('openspec-export-btn'),
            onPressed: _exporting ? null : () => _exportBundle(bundle),
            icon: _exporting
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.drive_folder_upload_rounded),
            label: Text(_exporting ? 'Export en cours…' : 'Exporter specs/'),
          ),
          if (_exportStatus != null)
            Container(
              key: const ValueKey('openspec-export-status'),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: _exportIsError
                    ? colors.errorContainer
                    : colors.primaryContainer.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                _exportStatus!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: _exportIsError
                      ? colors.onErrorContainer
                      : colors.onPrimaryContainer,
                ),
              ),
            ),
        ],
      ),
    );
  }

  static bool _isApiContractEntry(OpenSpecFileEntry entry) =>
      entry.kind == OpenSpecFileKind.contractRest ||
      entry.kind == OpenSpecFileKind.contractGraphQl ||
      entry.kind == OpenSpecFileKind.contractAsyncApi ||
      entry.kind == OpenSpecFileKind.contractEvent;

  static bool _isJsonSchemaEntry(OpenSpecFileEntry entry) =>
      entry.kind == OpenSpecFileKind.domainSchemas;

  Widget _buildTreeRightColumn(
    BuildContext context,
    OpenSpecFileEntry entry,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isContract = _isApiContractEntry(entry);
    final isJsonSchema = _isJsonSchemaEntry(entry);
    final hasNativeViewer = isContract || isJsonSchema;
    final lowerPath = entry.relativePath.toLowerCase();
    final isYaml = lowerPath.endsWith('.yaml') || lowerPath.endsWith('.yml');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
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
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.description_outlined,
                    size: 18,
                    color: colors.primary,
                  ),
                  const SizedBox(width: 8),
                  SelectableText(
                    entry.relativePath,
                    key: const ValueKey('openspec-active-file-path'),
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 8),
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
                      entry.kind.label,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSecondaryContainer,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SegmentedButton<bool>(
                    key: const ValueKey('openspec-view-mode-toggle'),
                    segments: [
                      ButtonSegment<bool>(
                        value: false,
                        icon: const Icon(Icons.visibility_outlined, size: 16),
                        label: Text(
                          hasNativeViewer ? 'Visualiseur natif' : 'Aperçu',
                        ),
                      ),
                      ButtonSegment<bool>(
                        value: true,
                        icon: const Icon(Icons.code_rounded, size: 16),
                        label: Text(isYaml ? 'YAML' : 'Markdown'),
                      ),
                    ],
                    selected: <bool>{_showRawMarkdown},
                    onSelectionChanged: (sel) {
                      setState(() => _showRawMarkdown = sel.first);
                    },
                  ),
                  OutlinedButton.icon(
                    key: const ValueKey('openspec-copy-btn'),
                    onPressed: () => _copyEntryContent(entry),
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    label: const Text('Copier'),
                  ),
                  FilledButton.tonalIcon(
                    key: const ValueKey('openspec-viewer-btn'),
                    onPressed: () => _openFullViewer(context, entry),
                    icon: const Icon(Icons.open_in_new_rounded, size: 16),
                    label: const Text('Visualiseur'),
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: _showRawMarkdown
                ? Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerLowest,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: colors.outlineVariant.withValues(alpha: 0.75),
                      ),
                    ),
                    child: SingleChildScrollView(
                      child: SelectableText(
                        entry.content,
                        key: const ValueKey('openspec-raw-markdown'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontFamily: 'monospace',
                          height: 1.45,
                        ),
                      ),
                    ),
                  )
                : (isContract
                      ? ApiContractNativeViewer(
                          key: ValueKey('openspec-contract-viewer-${entry.id}'),
                          yamlSource: entry.content,
                          fileLabel: entry.relativePath,
                        )
                      : (isJsonSchema
                            ? JsonSchemaNativeViewer(
                                key: ValueKey(
                                  'openspec-schema-viewer-${entry.id}',
                                ),
                                yamlSource: entry.content,
                                fileLabel: entry.relativePath,
                              )
                            : MarkdownRulesPreview(
                                key: ValueKey('openspec-preview-${entry.id}'),
                                markdown: _previewMarkdownForEntry(entry),
                                label: entry.relativePath,
                                onOpenFullViewer: () =>
                                    _openFullViewer(context, entry),
                              ))),
          ),
        ),
      ],
    );
  }
}

class _MetricChip extends StatelessWidget {
  const _MetricChip({required this.label, required this.icon});

  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: colors.onSurfaceVariant),
          const SizedBox(width: 5),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: colors.onSurfaceVariant,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _FolderRow extends StatelessWidget {
  const _FolderRow({required this.label, required this.depth});

  final String label;
  final int depth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: EdgeInsets.only(left: depth * 12.0, top: 4, bottom: 2),
      child: Row(
        children: [
          Icon(Icons.folder_outlined, size: 15, color: colors.primary),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                fontFamily: 'monospace',
                fontWeight: FontWeight.w600,
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FileTile extends StatelessWidget {
  const _FileTile({
    required this.entry,
    required this.depth,
    required this.selected,
    required this.onTap,
  });

  final OpenSpecFileEntry entry;
  final int depth;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final displayName = entry.relativePath.split('/').last;

    return Padding(
      padding: EdgeInsets.only(left: depth * 12.0, top: 1, bottom: 1),
      child: Material(
        color: selected
            ? colors.primaryContainer.withValues(alpha: 0.65)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          key: ValueKey('openspec-file-${entry.id}'),
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(
              children: [
                Icon(
                  Icons.description_outlined,
                  size: 15,
                  color: selected ? colors.primary : colors.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontFamily: 'monospace',
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected
                          ? colors.onPrimaryContainer
                          : colors.onSurface,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: selected
                        ? colors.primary.withValues(alpha: 0.14)
                        : colors.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    entry.kind.shortTag,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 10,
                      color: selected
                          ? colors.primary
                          : colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DossierSectionTile extends StatelessWidget {
  const _DossierSectionTile({
    required this.icon,
    required this.label,
    required this.badge,
    required this.selected,
    required this.hasContent,
    required this.onTap,
    super.key,
  });

  final IconData icon;
  final String label;
  final String badge;
  final bool selected;
  final bool hasContent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final muted = !hasContent && !selected;

    return Material(
      color: selected
          ? colors.primaryContainer.withValues(alpha: 0.65)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            children: [
              Icon(
                icon,
                size: 15,
                color: selected
                    ? colors.primary
                    : (muted
                          ? colors.onSurfaceVariant.withValues(alpha: 0.5)
                          : colors.onSurfaceVariant),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected
                        ? colors.onPrimaryContainer
                        : (muted
                              ? colors.onSurfaceVariant.withValues(alpha: 0.7)
                              : colors.onSurface),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: selected
                      ? colors.primary.withValues(alpha: 0.14)
                      : colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Text(
                  badge,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 10,
                    color: selected ? colors.primary : colors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
