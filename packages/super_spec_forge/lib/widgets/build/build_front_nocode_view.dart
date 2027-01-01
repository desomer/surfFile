/// Atelier **Construire › Application no code** ([BuildFrontNoCodeView]) gérant les liens
/// entre les écrans Frontend d'un domaine, leurs objets métier / contrats
/// (`DomainContracts` → repositories JSON & JSON Schemas) et l'initialisation
/// d'un dossier de specs par page chargeable dans `super_designer`.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../../models/domain_catalog.dart';
import '../../models/front_nocode_bridge_config.dart';
import '../../models/frontend_design_spec.dart';
import '../../services/exporters/front_nocode_spec_folder_exporter.dart';
import '../../services/front_nocode_bridge_resolver.dart';
import '../../services/frontend_mockup_store.dart';
import '../../services/spec_forge_controller.dart';
import '../design/design_domain_breadcrumb.dart';
import '../workspace/json_schema_viewer_dialog.dart';

/// Vue principale de **Construire › Application no code** connectée au [SpecForgeController].
class BuildFrontNoCodeView extends StatefulWidget {
  /// Crée l'atelier Front NoCode vers `super_designer`.
  const BuildFrontNoCodeView({
    required this.controller,
    this.initialDomainId,
    this.onManageDomains,
    this.onOpenFrontendScreens,
    this.pickDirectory,
    this.onExportedFolder,
    this.nowProvider,
    super.key,
  });

  /// Contrôleur principal exposant le catalogue de domaines et sa persistance.
  final SpecForgeController controller;

  /// Domaine sélectionné par défaut à l'ouverture.
  final String? initialDomainId;

  /// Callback ouvrant la gestion des domaines si aucun domaine n'existe.
  final VoidCallback? onManageDomains;

  /// Callback ouvrant l'atelier Concevoir › Écrans et formulaires.
  final VoidCallback? onOpenFrontendScreens;

  /// Sélecteur de dossier injectable (natif Windows par défaut).
  final DirectoryPickerCallback? pickDirectory;

  /// Callback optionnelle appelée après l'export réussi d'un dossier de specs.
  final ValueChanged<FrontNoCodeFolderExportResult>? onExportedFolder;

  /// Fournisseur d'horodatage injectable pour les tests.
  final DateTime Function()? nowProvider;

  @override
  State<BuildFrontNoCodeView> createState() => _BuildFrontNoCodeViewState();
}

class _BuildFrontNoCodeViewState extends State<BuildFrontNoCodeView> {
  final TextEditingController _dirController = TextEditingController();
  final TextEditingController _contractSearchController =
      TextEditingController();
  final TextEditingController _notesController = TextEditingController();
  final TextEditingController _slugController = TextEditingController();

  String? _selectedDomainId;
  final Map<String, String?> _selectedAppIdByDomain = <String, String?>{};
  String? _selectedScreenId;
  String? _syncedDirKey;
  String? _syncedScreenKey;
  bool _exporting = false;
  bool _extraReposExpanded = false;
  String? _statusMessage;
  bool _statusIsError = false;

  @override
  void initState() {
    super.initState();
    _selectedDomainId =
        widget.initialDomainId ?? widget.controller.activeDesignDomainId;
    _contractSearchController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _dirController.dispose();
    _contractSearchController.dispose();
    _notesController.dispose();
    _slugController.dispose();
    super.dispose();
  }

  FunctionalDomain? _resolveDomain(DomainCatalog catalog) {
    if (catalog.domains.isEmpty) return null;
    final desired = _selectedDomainId ?? widget.controller.activeDesignDomainId;
    if (desired != null) {
      for (final d in catalog.domains) {
        if (d.id == desired) return d;
      }
    }
    return catalog.domains.first;
  }

  List<Microservice> _frontendAppsFor(
    DomainCatalog catalog,
    FunctionalDomain domain,
  ) => catalog.microservices
      .where((m) => m.domainId == domain.id && m.kind.isFrontend)
      .toList();

  String? _effectiveAppId(DomainCatalog catalog, FunctionalDomain domain) {
    final apps = _frontendAppsFor(catalog, domain);
    final selected = _selectedAppIdByDomain[domain.id];
    if (selected != null && apps.any((a) => a.id == selected)) {
      return selected;
    }
    return null;
  }

  void _syncDirectoryController(FunctionalDomain domain, String? appId) {
    final key = '${domain.id}::${appId ?? ''}';
    if (_syncedDirKey == key) return;
    _syncedDirKey = key;
    final stored = domain.frontNoCodeBridge?.exportDirectoryFor(appId);
    final defaultPath = _defaultExportDir(domain, appId);
    _dirController.text = stored ?? defaultPath;
  }

  void _syncScreenControllers(
    FunctionalDomain domain,
    FrontendScreenDesignSpec? screen,
    FrontNoCodePageLink? link,
  ) {
    final key = '${domain.id}::${screen?.id ?? ''}';
    if (_syncedScreenKey == key) return;
    _syncedScreenKey = key;
    _notesController.text = link?.notesForDesigner ?? '';
    _slugController.text = link?.pageSlugOverride ?? '';
  }

  String _defaultExportDir(FunctionalDomain domain, String? appId) {
    final sep = Platform.pathSeparator;
    final root = widget.controller.store.rootDirectory.path;
    final appSuffix = appId != null && appId.trim().isNotEmpty
        ? '$sep$appId'
        : '';
    return '$root${sep}exports${sep}front_nocode$sep${domain.domainCode}$appSuffix';
  }

  Future<void> _saveConfig(
    FunctionalDomain domain,
    FrontNoCodeBridgeConfig config,
  ) async {
    await widget.controller.updateDomainFrontNoCodeBridge(domain.id, config);
  }

  Future<void> _updatePageLink(
    FunctionalDomain domain,
    FrontendScreenDesignSpec screen,
    FrontNoCodePageLink Function(FrontNoCodePageLink current) transform,
    List<FrontNoCodeContractCandidate> candidates,
  ) async {
    final base = domain.frontNoCodeBridge ?? FrontNoCodeBridgeConfig.empty;
    final current =
        base.pageLinks[screen.id] ??
        FrontNoCodeBridgeResolver.suggestLinkForScreen(screen, candidates);
    final updated = transform(current);
    await _saveConfig(domain, base.withPageLink(updated));
  }

  Future<void> _pickExportDirectory(
    FunctionalDomain domain,
    String? appId,
  ) async {
    final current = _dirController.text.trim();
    final picker =
        widget.pickDirectory ?? ApplicationSelectorDialog.pickDirectoryNative;
    final chosen = await picker(current.isEmpty ? null : current);
    if (chosen == null || chosen.trim().isEmpty || !mounted) return;
    final trimmed = chosen.trim();
    _dirController.text = trimmed;
    final base = domain.frontNoCodeBridge ?? FrontNoCodeBridgeConfig.empty;
    await _saveConfig(domain, base.withExportDirectory(appId, trimmed));
  }

  Future<void> _autoDetectAllLinks(
    FunctionalDomain domain,
    String? appId,
  ) async {
    final updated = FrontNoCodeBridgeResolver.autoDetectLinks(
      domain: domain,
      applicationId: appId,
      overwriteExisting: true,
    );
    await _saveConfig(domain, updated);
    if (!mounted) return;
    setState(() {
      _statusMessage =
          'Liens écrans ↔ objets métier auto-détectés depuis les slots et contrats du domaine.';
      _statusIsError = false;
    });
  }

  Future<void> _exportFolder({
    required FunctionalDomain domain,
    required DomainCatalog catalog,
    required String? appId,
  }) async {
    final path = _dirController.text.trim();
    if (path.isEmpty) {
      setState(() {
        _statusMessage = 'Indique un dossier de destination avant d’exporter.';
        _statusIsError = true;
      });
      return;
    }

    setState(() {
      _exporting = true;
      _statusMessage = null;
      _statusIsError = false;
    });

    try {
      final now = (widget.nowProvider?.call() ?? DateTime.now()).toUtc();
      var config = (domain.frontNoCodeBridge ?? FrontNoCodeBridgeConfig.empty)
          .withExportDirectory(appId, path);
      final mockupStore = FrontendMockupStore(
        widget.controller.store.rootDirectory,
      );
      final result = await FrontNoCodeSpecFolderExporter.exportToDirectory(
        domain: domain,
        catalog: catalog,
        targetDirectory: Directory(path),
        applicationId: appId,
        configOverride: config,
        modelPreferences: widget.controller.modelPreferences,
        mockupStore: mockupStore,
        now: now,
      );

      config = config.copyWith(lastExportedAt: result.exportedAt);
      await _saveConfig(domain, config);
      widget.onExportedFolder?.call(result);

      if (!mounted) return;
      setState(() {
        _exporting = false;
        _statusMessage =
            'Dossier initialisé : ${result.pageCount} page(s) (1 sous-dossier/page) · '
            '${result.repositoryCount} repository(ies) & JSON Schema(s) → ${result.outputDirectory.path}';
        _statusIsError = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _exporting = false;
        _statusMessage = 'Échec de l’initialisation du dossier : $error';
        _statusIsError = true;
      });
    }
  }

  Future<void> _openInExplorer(String path) async {
    final dir = Directory(path.trim());
    if (!await dir.exists()) return;
    if (Platform.isWindows) {
      await Process.start('explorer.exe', <String>[dir.path]);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final catalog = widget.controller.domainCatalog;
        final domain = _resolveDomain(catalog);
        if (domain == null) {
          return _buildEmptyDomainsState(context);
        }

        final frontendApps = _frontendAppsFor(catalog, domain);
        final appId = _effectiveAppId(catalog, domain);
        final selectedApp = appId == null
            ? null
            : frontendApps.where((a) => a.id == appId).firstOrNull;
        _syncDirectoryController(domain, appId);

        final frontend = domain.frontendDesign ?? FrontendDesignSpec.empty;
        final screens = frontend.screensForApplication(appId);
        final candidates = FrontNoCodeBridgeResolver.listContractCandidates(
          domain,
        );
        final config = domain.frontNoCodeBridge ?? FrontNoCodeBridgeConfig.empty;

        FrontendScreenDesignSpec? selectedScreen;
        if (screens.isNotEmpty) {
          selectedScreen = screens
              .where((s) => s.id == _selectedScreenId)
              .firstOrNull;
          selectedScreen ??= screens.first;
        }
        final selectedLink = selectedScreen == null
            ? null
            : (config.pageLinks[selectedScreen.id] ??
                  FrontNoCodeBridgeResolver.suggestLinkForScreen(
                    selectedScreen,
                    candidates,
                  ));
        _syncScreenControllers(domain, selectedScreen, selectedLink);

        final resolved = FrontNoCodeBridgeResolver.resolve(
          domain: domain,
          catalog: catalog,
          applicationId: appId,
          configOverride: config,
          modelPreferences: widget.controller.modelPreferences,
        );

        final theme = Theme.of(context);
        final colors = theme.colorScheme;

        return Column(
          key: const ValueKey('build-front-nocode-view'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DesignDomainBreadcrumbBar(
              domains: catalog.domains,
              selectedDomain: domain,
              onDomainSelected: (next) {
                widget.controller.setActiveDesignDomainId(next.id);
                setState(() {
                  _selectedDomainId = next.id;
                  _selectedScreenId = null;
                  _syncedDirKey = null;
                  _syncedScreenKey = null;
                });
              },
              segments: <DesignBreadcrumbSegment>[
                if (frontendApps.isNotEmpty)
                  buildDesignServiceBreadcrumbSegment(
                    services: frontendApps,
                    selectedService: selectedApp,
                    globalLabel: 'Tous les Fronts du domaine',
                    tooltip: 'Filtrer par applicatif Front du domaine',
                    onServiceSelected: (nextAppId) {
                      setState(() {
                        _selectedAppIdByDomain[domain.id] = nextAppId;
                        _selectedScreenId = null;
                        _syncedDirKey = null;
                        _syncedScreenKey = null;
                      });
                    },
                  ),
                const DesignBreadcrumbSegment(
                  icon: Icons.dashboard_customize_outlined,
                  label: 'Front NoCode → SuperDesigner',
                ),
              ],
            ),
            _buildExportHeaderBar(
              context,
              domain: domain,
              catalog: catalog,
              appId: appId,
              resolved: resolved,
              colors: colors,
            ),
            if (_statusMessage != null)
              Container(
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: _statusIsError
                      ? colors.errorContainer
                      : colors.secondaryContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Icon(
                      _statusIsError
                          ? Icons.error_outline_rounded
                          : Icons.check_circle_outline_rounded,
                      size: 16,
                      color: _statusIsError
                          ? colors.onErrorContainer
                          : colors.onSecondaryContainer,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: SelectableText(
                        _statusMessage!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: _statusIsError
                              ? colors.onErrorContainer
                              : colors.onSecondaryContainer,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, size: 16),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => setState(() => _statusMessage = null),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: screens.isEmpty
                  ? _buildNoScreensState(context, domain)
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          width: 340,
                          child: _buildPagesMasterList(
                            context,
                            domain: domain,
                            screens: screens,
                            selectedScreen: selectedScreen!,
                            config: config,
                            candidates: candidates,
                            resolved: resolved,
                          ),
                        ),
                        VerticalDivider(
                          width: 1,
                          thickness: 1,
                          color: colors.outlineVariant,
                        ),
                        Expanded(
                          child: _buildPageDetailPane(
                            context,
                            domain: domain,
                            screen: selectedScreen,
                            link: selectedLink!,
                            candidates: candidates,
                            resolved: resolved,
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

  Widget _buildExportHeaderBar(
    BuildContext context, {
    required FunctionalDomain domain,
    required DomainCatalog catalog,
    required String? appId,
    required FrontNoCodeResolvedBundle resolved,
    required ColorScheme colors,
  }) {
    final theme = Theme.of(context);
    final dirPath = _dirController.text.trim();
    final dirExists = dirPath.isNotEmpty && Directory(dirPath).existsSync();
    final hasManifest =
        dirExists &&
        SpecBridgeFolderStore.manifestFileFor(Directory(dirPath)).existsSync();

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.folder_special_outlined,
                    size: 18,
                    color: colors.primary,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Dossier de specs SuperDesigner (1 sous-dossier par page)',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _StatChip(
                    icon: Icons.web_stories_outlined,
                    label: '${resolved.bundle.pages.length} page(s)',
                  ),
                  _StatChip(
                    icon: Icons.storage_outlined,
                    label:
                        '${resolved.bundle.repositories.length} repo(s) / schéma(s)',
                  ),
                  if (hasManifest)
                    const _StatChip(
                      icon: Icons.check_circle_outline,
                      label: 'Initialisé',
                      accent: true,
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('front-nocode-dir-field'),
                  controller: _dirController,
                  decoration: const InputDecoration(
                    isDense: true,
                    labelText: 'Dossier cible du pont Spec ↔ SuperDesigner',
                    hintText: r'C:\...\front_nocode\<domaine>',
                    border: OutlineInputBorder(),
                  ),
                  onSubmitted: (value) {
                    final base =
                        domain.frontNoCodeBridge ??
                        FrontNoCodeBridgeConfig.empty;
                    _saveConfig(domain, base.withExportDirectory(appId, value));
                  },
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                key: const ValueKey('front-nocode-browse-btn'),
                onPressed: _exporting
                    ? null
                    : () => _pickExportDirectory(domain, appId),
                icon: const Icon(Icons.folder_open_rounded, size: 16),
                label: const Text('Parcourir…'),
              ),
              const SizedBox(width: 8),
              Tooltip(
                message: 'Auto-détecter les liens écrans ↔ objets métier',
                child: OutlinedButton.icon(
                  key: const ValueKey('front-nocode-autodetect-btn'),
                  onPressed: _exporting
                      ? null
                      : () => _autoDetectAllLinks(domain, appId),
                  icon: const Icon(Icons.auto_fix_high_rounded, size: 16),
                  label: const Text('Auto-lier'),
                ),
              ),
              const SizedBox(width: 8),
              if (resolved.bundle.repositories.isNotEmpty) ...[
                OutlinedButton.icon(
                  key: const ValueKey('front-nocode-schemas-preview-btn'),
                  onPressed: () {
                    final previewBundle =
                        FrontNoCodeBridgeResolver.toSchemaPreviewBundle(
                          resolved.bundle,
                        );
                    showSpecJsonSchemaViewerDialog(
                      context,
                      bundle: previewBundle,
                      title: 'JSON Schemas & Repositories — ${domain.name}',
                      filenameStem: '${domain.domainCode}_front_nocode_schemas',
                      exportDirectory: Directory(
                        dirPath.isEmpty
                            ? _defaultExportDir(domain, appId)
                            : dirPath,
                      ),
                    );
                  },
                  icon: const Icon(Icons.schema_outlined, size: 16),
                  label: const Text('Schémas'),
                ),
                const SizedBox(width: 8),
              ],
              if (dirExists && Platform.isWindows) ...[
                IconButton(
                  tooltip: 'Ouvrir le dossier dans l’Explorateur',
                  onPressed: () => _openInExplorer(dirPath),
                  icon: const Icon(Icons.launch_rounded, size: 18),
                ),
                const SizedBox(width: 4),
              ],
              FilledButton.icon(
                key: const ValueKey('front-nocode-export-btn'),
                onPressed: _exporting
                    ? null
                    : () => _exportFolder(
                        domain: domain,
                        catalog: catalog,
                        appId: appId,
                      ),
                icon: _exporting
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        hasManifest
                            ? Icons.sync_rounded
                            : Icons.create_new_folder_rounded,
                        size: 16,
                      ),
                label: Text(
                  hasManifest
                      ? 'Synchroniser le dossier'
                      : 'Initialiser le dossier',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPagesMasterList(
    BuildContext context, {
    required FunctionalDomain domain,
    required List<FrontendScreenDesignSpec> screens,
    required FrontendScreenDesignSpec selectedScreen,
    required FrontNoCodeBridgeConfig config,
    required List<FrontNoCodeContractCandidate> candidates,
    required FrontNoCodeResolvedBundle resolved,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 12, 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Pages / Écrans (${screens.length})',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '1 dossier / page',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
            itemCount: screens.length,
            separatorBuilder: (_, _) => const SizedBox(height: 6),
            itemBuilder: (context, index) {
              final screen = screens[index];
              final isSelected = screen.id == selectedScreen.id;
              final link =
                  config.pageLinks[screen.id] ??
                  FrontNoCodeBridgeResolver.suggestLinkForScreen(
                    screen,
                    candidates,
                  );
              final resolvedPage = resolved.bundle.pages
                  .where((p) => p.screenId == screen.id)
                  .firstOrNull;
              final linkedCount = link.effectiveContractIds
                  .where((id) => candidates.any((c) => c.entryId == id))
                  .length;

              return Material(
                color: isSelected
                    ? colors.primaryContainer.withValues(alpha: 0.45)
                    : colors.surface,
                borderRadius: BorderRadius.circular(10),
                child: InkWell(
                  key: ValueKey('front-nocode-page-tile-${screen.id}'),
                  borderRadius: BorderRadius.circular(10),
                  onTap: () {
                    setState(() {
                      _selectedScreenId = screen.id;
                      _syncedScreenKey = null;
                    });
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isSelected
                            ? colors.primary
                            : colors.outlineVariant,
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Checkbox(
                          key: ValueKey('front-nocode-page-check-${screen.id}'),
                          value: link.includeInExport,
                          visualDensity: VisualDensity.compact,
                          onChanged: (checked) {
                            _updatePageLink(
                              domain,
                              screen,
                              (cur) => cur.copyWith(
                                includeInExport: checked ?? true,
                              ),
                              candidates,
                            );
                          },
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                screen.code.isNotEmpty
                                    ? '${screen.code} — ${screen.name}'
                                    : screen.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${screen.routePath.isEmpty ? '/' : screen.routePath} · ${screen.pattern.label}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: [
                                  if (resolvedPage != null)
                                    _MiniBadge(
                                      text: 'pages/${resolvedPage.slug}',
                                      background: colors.surfaceContainerHighest,
                                      foreground: colors.onSurfaceVariant,
                                    ),
                                  _MiniBadge(
                                    text: linkedCount == 0
                                        ? 'Aucun objet lié'
                                        : '$linkedCount objet(s) métier',
                                    background: linkedCount == 0
                                        ? colors.errorContainer.withValues(
                                            alpha: 0.7,
                                          )
                                        : colors.secondaryContainer,
                                    foreground: linkedCount == 0
                                        ? colors.onErrorContainer
                                        : colors.onSecondaryContainer,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        if (candidates.isNotEmpty) ...[
          Divider(height: 1, color: colors.outlineVariant),
          ExpansionTile(
            initiallyExpanded: _extraReposExpanded,
            onExpansionChanged: (v) => setState(() => _extraReposExpanded = v),
            dense: true,
            title: Text(
              'Repos globaux additionnels (${config.extraRepositoryContractIds.length})',
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 160),
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                  children: [
                    for (final c in candidates)
                      CheckboxListTile(
                        dense: true,
                        visualDensity: VisualDensity.compact,
                        contentPadding: EdgeInsets.zero,
                        value: config.extraRepositoryContractIds.contains(
                          c.entryId,
                        ),
                        title: Text(
                          '${c.object.name} (${c.defaultRepoAlias})',
                          style: theme.textTheme.bodySmall,
                        ),
                        onChanged: (checked) {
                          final next = List<String>.from(
                            config.extraRepositoryContractIds,
                          );
                          if (checked == true) {
                            if (!next.contains(c.entryId)) next.add(c.entryId);
                          } else {
                            next.remove(c.entryId);
                          }
                          _saveConfig(
                            domain,
                            config.copyWith(extraRepositoryContractIds: next),
                          );
                        },
                      ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildPageDetailPane(
    BuildContext context, {
    required FunctionalDomain domain,
    required FrontendScreenDesignSpec screen,
    required FrontNoCodePageLink link,
    required List<FrontNoCodeContractCandidate> candidates,
    required FrontNoCodeResolvedBundle resolved,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final resolvedPage = resolved.bundle.pages
        .where((p) => p.screenId == screen.id)
        .firstOrNull;
    final query = _contractSearchController.text.trim().toLowerCase();
    final filteredCandidates = candidates.where((c) {
      if (query.isEmpty) return true;
      return c.object.name.toLowerCase().contains(query) ||
          c.object.technicalName.toLowerCase().contains(query) ||
          c.groupName.toLowerCase().contains(query) ||
          c.defaultRepoAlias.toLowerCase().contains(query);
    }).toList();

    return DefaultTabController(
      length: 3,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        screen.code.isNotEmpty
                            ? '${screen.code} — ${screen.name}'
                            : screen.name,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${screen.technicalName} · route ${screen.routePath.isEmpty ? '/' : screen.routePath} · ${screen.slots.length} slot(s) · ${screen.formFields.length} champ(s)',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  width: 220,
                  child: TextField(
                    key: const ValueKey('front-nocode-slug-field'),
                    controller: _slugController,
                    decoration: InputDecoration(
                      isDense: true,
                      labelText: 'Sous-dossier pages/<slug>',
                      hintText: resolvedPage?.slug ?? 'auto',
                      border: const OutlineInputBorder(),
                    ),
                    onSubmitted: (value) {
                      _updatePageLink(
                        domain,
                        screen,
                        (cur) => cur.copyWith(
                          pageSlugOverride: value.trim().isEmpty
                              ? null
                              : value.trim(),
                          clearPageSlugOverride: value.trim().isEmpty,
                        ),
                        candidates,
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: 'Objets métier → Repos & JSON Schemas'),
              Tab(text: 'Aperçu page_spec.md'),
              Tab(text: 'Notes SuperDesigner'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                _buildObjectLinksTab(
                  context,
                  domain: domain,
                  screen: screen,
                  link: link,
                  candidates: candidates,
                  filteredCandidates: filteredCandidates,
                  resolved: resolved,
                  resolvedPage: resolvedPage,
                ),
                _buildMarkdownPreviewTab(
                  context,
                  markdown:
                      resolvedPage?.specMarkdown ??
                      '_Coche la page pour l’inclure dans l’export et générer sa fiche._',
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Consignes complémentaires injectées dans page_spec.md et dans Vibe IA de SuperDesigner :',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Expanded(
                        child: TextField(
                          key: const ValueKey('front-nocode-notes-field'),
                          controller: _notesController,
                          maxLines: null,
                          expands: true,
                          textAlignVertical: TextAlignVertical.top,
                          decoration: const InputDecoration(
                            border: OutlineInputBorder(),
                            hintText:
                                'Ex. Afficher un bandeau KPI en haut, activer le filtrage live sur le statut, utiliser un tiroir latéral pour l’édition...',
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Align(
                        alignment: Alignment.centerRight,
                        child: FilledButton.tonalIcon(
                          key: const ValueKey('front-nocode-save-notes-btn'),
                          onPressed: () {
                            _updatePageLink(
                              domain,
                              screen,
                              (cur) => cur.copyWith(
                                notesForDesigner: _notesController.text.trim(),
                              ),
                              candidates,
                            );
                          },
                          icon: const Icon(Icons.save_outlined, size: 16),
                          label: const Text('Enregistrer les notes'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildObjectLinksTab(
    BuildContext context, {
    required FunctionalDomain domain,
    required FrontendScreenDesignSpec screen,
    required FrontNoCodePageLink link,
    required List<FrontNoCodeContractCandidate> candidates,
    required List<FrontNoCodeContractCandidate> filteredCandidates,
    required FrontNoCodeResolvedBundle resolved,
    required SpecBridgePageSpec? resolvedPage,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final linkedIds = link.effectiveContractIds;

    if (candidates.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Aucun objet métier / contrat défini dans Concevoir › Modèles et contrats pour le domaine « ${domain.name} ».',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _contractSearchController,
                  decoration: const InputDecoration(
                    isDense: true,
                    prefixIcon: Icon(Icons.search, size: 18),
                    hintText:
                        'Rechercher un objet métier ou DTO dans le domaine…',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                '${linkedIds.length} lié(s) / ${candidates.length} dispo',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: ListView.separated(
              itemCount: filteredCandidates.length,
              separatorBuilder: (_, _) => const SizedBox(height: 6),
              itemBuilder: (context, index) {
                final c = filteredCandidates[index];
                final isLinked = linkedIds.contains(c.entryId);
                final isPrimary =
                    link.primaryContractId == c.entryId ||
                    (link.primaryContractId == null &&
                        linkedIds.isNotEmpty &&
                        linkedIds.first == c.entryId);
                final repoSpec = resolved.bundle.repositories.values
                    .where((r) => r.contractEntryId == c.entryId)
                    .firstOrNull;
                final alias =
                    repoSpec?.alias ??
                    link.repoAliasOverrides[c.entryId] ??
                    c.defaultRepoAlias;
                final collection = repoSpec?.collectionKey ?? c.collectionKey;

                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: isLinked
                        ? colors.secondaryContainer.withValues(alpha: 0.35)
                        : colors.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isLinked
                          ? colors.secondary
                          : colors.outlineVariant,
                    ),
                  ),
                  child: Row(
                    children: [
                      Checkbox(
                        key: ValueKey('front-nocode-link-contract-${c.entryId}'),
                        value: isLinked,
                        visualDensity: VisualDensity.compact,
                        onChanged: (checked) {
                          _updatePageLink(
                            domain,
                            screen,
                            (cur) {
                              final next = List<String>.from(
                                cur.effectiveContractIds,
                              );
                              var nextPrimary = cur.primaryContractId;
                              if (checked == true) {
                                if (!next.contains(c.entryId)) {
                                  next.add(c.entryId);
                                }
                                nextPrimary ??= c.entryId;
                              } else {
                                next.remove(c.entryId);
                                if (nextPrimary == c.entryId) {
                                  nextPrimary = next.isEmpty
                                      ? null
                                      : next.first;
                                }
                              }
                              return cur.copyWith(
                                primaryContractId: nextPrimary,
                                clearPrimaryContractId: nextPrimary == null,
                                linkedContractIds: next,
                              );
                            },
                            candidates,
                          );
                        },
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  c.object.name,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                _MiniBadge(
                                  text: c.groupName,
                                  background: colors.surfaceContainerHighest,
                                  foreground: colors.onSurfaceVariant,
                                ),
                                _MiniBadge(
                                  text: 'v${c.version}',
                                  background: colors.surfaceContainerHighest,
                                  foreground: colors.onSurfaceVariant,
                                ),
                                if (isLinked && isPrimary)
                                  _MiniBadge(
                                    text: 'Principal',
                                    background: colors.primaryContainer,
                                    foreground: colors.onPrimaryContainer,
                                  ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'repo: $alias · collection: $alias.$collection · ${c.object.attributes.length} attribut(s) · ${c.businessRules.length} règle(s)',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (isLinked && !isPrimary)
                        TextButton(
                          key: ValueKey('front-nocode-set-primary-${c.entryId}'),
                          onPressed: () {
                            _updatePageLink(
                              domain,
                              screen,
                              (cur) => cur.copyWith(
                                primaryContractId: c.entryId,
                                linkedContractIds: cur.effectiveContractIds,
                              ),
                              candidates,
                            );
                          },
                          child: const Text('Définir principal'),
                        ),
                      if (repoSpec != null)
                        IconButton(
                          tooltip: 'Copier le JSON Schema de $alias',
                          icon: const Icon(Icons.copy_rounded, size: 16),
                          onPressed: () {
                            Clipboard.setData(
                              ClipboardData(
                                text: const JsonEncoder.withIndent(
                                  '  ',
                                ).convert(repoSpec.jsonSchema),
                              ),
                            );
                            ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                              SnackBar(
                                content: Text(
                                  'JSON Schema de « $alias » copié dans le presse-papiers',
                                ),
                                duration: const Duration(seconds: 2),
                              ),
                            );
                          },
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMarkdownPreviewTab(
    BuildContext context, {
    required String markdown,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: colors.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: colors.outlineVariant),
        ),
        child: SingleChildScrollView(
          child: SelectableText(
            markdown,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyDomainsState(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.domain_disabled_outlined, size: 42),
            const SizedBox(height: 12),
            const Text(
              'Aucun domaine fonctionnel configuré dans le workspace.',
              textAlign: TextAlign.center,
            ),
            if (widget.onManageDomains != null) ...[
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: widget.onManageDomains,
                icon: const Icon(Icons.add_rounded, size: 16),
                label: const Text('Créer un domaine'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildNoScreensState(BuildContext context, FunctionalDomain domain) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.web_asset_off_outlined, size: 44),
            const SizedBox(height: 12),
            Text(
              'Aucun écran Frontend défini dans « ${domain.name} »',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Crée d’abord des écrans dans Concevoir › Écrans et formulaires pour générer un dossier de specs par page vers SuperDesigner.',
              textAlign: TextAlign.center,
            ),
            if (widget.onOpenFrontendScreens != null) ...[
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: widget.onOpenFrontendScreens,
                icon: const Icon(Icons.open_in_new_rounded, size: 16),
                label: const Text('Ouvrir Écrans, Vues & Formulaires'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  const _StatChip({
    required this.icon,
    required this.label,
    this.accent = false,
  });

  final IconData icon;
  final String label;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: accent
            ? colors.primaryContainer
            : colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 13,
            color: accent
                ? colors.onPrimaryContainer
                : colors.onSurfaceVariant,
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: accent
                  ? colors.onPrimaryContainer
                  : colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniBadge extends StatelessWidget {
  const _MiniBadge({
    required this.text,
    required this.background,
    required this.foreground,
  });

  final String text;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: foreground,
        ),
      ),
    );
  }
}
