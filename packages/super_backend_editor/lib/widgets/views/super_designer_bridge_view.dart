/// Vue du pont d'intégration et d'export vers `super_designer` /
/// `super_container_layout` ([SuperDesignerBridgeView]).
///
/// Permet de configurer les options [SuperDesignerBridgeOptions] (transport
/// HTTP local réel vs transport virtuel en mémoire `https://super.backend`,
/// inclusion des datasources SCRUD, des providers CQRS et des repositories JSON
/// accompagnés de leurs `.schema.json` et seeds SQLite), d'exporter de manière
/// atomique vers un répertoire cible et de prévisualiser/copier en direct chaque
/// fichier généré par [SuperDesignerBackendBridge.buildBundle].
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_backend/super_backend.dart';

import '../../models/backend_domain_project.dart';
import '../../services/bridge/super_designer_backend_bridge.dart';
import '../../services/runtime/provisioned_backend_service.dart';

const JsonEncoder _prettyJson = JsonEncoder.withIndent('  ');

/// Filtre de catégorie dans l'aperçu du bundle `super_designer`.
enum _BundleFileCategory {
  all('Tous'),
  providers('providers/'),
  datasources('datasources/'),
  repositories('repositories/'),
  schemas('.schema.json');

  const _BundleFileCategory(this.label);

  final String label;
}

@immutable
class _PreviewBundleEntry {
  const _PreviewBundleEntry({
    required this.relativePath,
    required this.category,
    required this.payload,
  });

  final String relativePath;
  final _BundleFileCategory category;
  final Map<String, Object?> payload;
}

/// Vue de configuration, d'aperçu temps réel et d'export d'un bundle
/// d'intégration `super_designer` (`providers/`, `datasources/`, `repositories/`).
class SuperDesignerBridgeView extends StatefulWidget {
  /// Crée la vue du pont `super_designer` pour [project] et [backendService].
  const SuperDesignerBridgeView({
    required this.project,
    required this.backendService,
    this.onSaveExportPath,
    super.key,
  });

  /// Projet de domaine courant dont les collections et endpoints sont exportés.
  final BackendDomainProject project;

  /// Service d'exécution SCRUD interrogé pour extraire les entités SQLite actuelles.
  final ProvisionedBackendService backendService;

  /// Callback optionnel persistant le chemin cible dans `overlay.superDesignerExportPath`.
  final ValueChanged<String>? onSaveExportPath;

  @override
  State<SuperDesignerBridgeView> createState() =>
      _SuperDesignerBridgeViewState();
}

class _SuperDesignerBridgeViewState extends State<SuperDesignerBridgeView> {
  late final TextEditingController _targetDirController;
  SuperDesignerBridgeOptions _options = const SuperDesignerBridgeOptions();
  _BundleFileCategory _selectedCategory = _BundleFileCategory.all;
  String? _selectedPreviewPath;

  Map<String, List<Map<String, Object?>>> _liveEntitiesByCollection =
      const <String, List<Map<String, Object?>>>{};
  SuperDesignerBridgeExportResult? _lastExportResult;
  String? _exportError;
  bool _loadingSeeds = false;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    _targetDirController = TextEditingController(
      text: _resolveInitialTargetDirectory(widget.project),
    );
    unawaited(_loadCurrentCollectionSeeds());
  }

  @override
  void didUpdateWidget(covariant SuperDesignerBridgeView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.project.domainCode != widget.project.domainCode) {
      _targetDirController.text = _resolveInitialTargetDirectory(
        widget.project,
      );
      _lastExportResult = null;
      _exportError = null;
      unawaited(_loadCurrentCollectionSeeds());
    } else if (oldWidget.project.overlay.superDesignerExportPath !=
            widget.project.overlay.superDesignerExportPath &&
        widget.project.overlay.superDesignerExportPath != null &&
        widget.project.overlay.superDesignerExportPath!.trim().isNotEmpty) {
      _targetDirController.text = widget.project.overlay.superDesignerExportPath!;
    } else if (oldWidget.backendService != widget.backendService ||
        oldWidget.project.overlay.collections !=
            widget.project.overlay.collections) {
      unawaited(_loadCurrentCollectionSeeds());
    }
  }

  @override
  void dispose() {
    _targetDirController.dispose();
    super.dispose();
  }

  static String _resolveInitialTargetDirectory(BackendDomainProject project) {
    final configured = project.overlay.superDesignerExportPath?.trim();
    if (configured != null && configured.isNotEmpty) {
      return configured;
    }
    final sep = Platform.pathSeparator;
    String baseDir;
    try {
      baseDir = Directory.current.parent.path;
    } on Object {
      baseDir = '.';
    }
    return '$baseDir${sep}super_designer_${project.domainCode}';
  }

  Future<Map<String, List<Map<String, Object?>>>> _fetchCurrentEntities() async {
    if (widget.backendService.designSpec != widget.project.designSpec ||
        widget.backendService.overlay != widget.project.overlay) {
      widget.backendService.updateConfiguration(
        designSpec: widget.project.designSpec,
        overlay: widget.project.overlay,
      );
    }

    final byCollection = <String, List<Map<String, Object?>>>{};
    for (final col in widget.project.overlay.collections) {
      if (!col.enabled) continue;
      try {
        final page = await widget.backendService.search(
          col.collectionName,
          request: ScrudSearchRequest(
            pagination: const ScrudPagination(
              pageSize: ScrudPagination.maxPageSize,
            ),
          ),
        );
        byCollection[col.collectionName] = page.items;
      } on Object {
        // Si le store n'est pas encore ouvert ou vide, conserve une liste vide.
        byCollection[col.collectionName] = const <Map<String, Object?>>[];
      }
    }
    return Map<String, List<Map<String, Object?>>>.unmodifiable(byCollection);
  }

  Future<void> _loadCurrentCollectionSeeds() async {
    if (!mounted) return;
    setState(() => _loadingSeeds = true);
    try {
      final entities = await _fetchCurrentEntities();
      if (!mounted) return;
      setState(() => _liveEntitiesByCollection = entities);
    } finally {
      if (mounted) setState(() => _loadingSeeds = false);
    }
  }

  Future<void> _handleExport() async {
    if (_exporting) return;
    final targetPath = _targetDirController.text.trim();
    if (targetPath.isEmpty) {
      setState(
        () => _exportError =
            'Veuillez renseigner un dossier cible valide avant d’exporter.',
      );
      return;
    }

    setState(() {
      _exporting = true;
      _exportError = null;
    });

    try {
      final entities = await _fetchCurrentEntities();
      final result = await SuperDesignerBackendBridge.exportToDirectory(
        targetDirectory: Directory(targetPath),
        project: widget.project,
        options: _options,
        existingEntitiesByCollection: entities,
      );
      widget.onSaveExportPath?.call(targetPath);
      if (!mounted) return;
      setState(() {
        _liveEntitiesByCollection = entities;
        _lastExportResult = result;
      });
      final totalFiles =
          result.providerFilesWritten.length +
          result.datasourceFilesWritten.length +
          result.repositoryFilesWritten.length;
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'Export réussi : $totalFiles fichier(s) écrit(s) dans $targetPath.',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
    } on FileSystemException catch (e) {
      if (!mounted) return;
      setState(() => _exportError = 'Erreur système de fichiers : ${e.message}');
    } on FormatException catch (e) {
      if (!mounted) return;
      setState(() => _exportError = 'Configuration invalide : ${e.message}');
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => _exportError = 'Échec de l’export : $e');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  List<_PreviewBundleEntry> _buildPreviewEntries(
    SuperDesignerBridgeExportResult bundle,
  ) {
    final entries = <_PreviewBundleEntry>[];

    final providerIds = bundle.providersJson.keys.toList()..sort();
    for (final id in providerIds) {
      entries.add(
        _PreviewBundleEntry(
          relativePath: 'providers/$id.json',
          category: _BundleFileCategory.providers,
          payload: bundle.providersJson[id]!,
        ),
      );
    }

    final datasourceIds = bundle.datasourcesJson.keys.toList()..sort();
    for (final id in datasourceIds) {
      entries.add(
        _PreviewBundleEntry(
          relativePath: 'datasources/$id.json',
          category: _BundleFileCategory.datasources,
          payload: bundle.datasourcesJson[id]!,
        ),
      );
    }

    final repoIds = bundle.repositoriesJson.keys.toList()..sort();
    for (final id in repoIds) {
      entries.add(
        _PreviewBundleEntry(
          relativePath: 'repositories/$id.json',
          category: _BundleFileCategory.repositories,
          payload: bundle.repositoriesJson[id]!,
        ),
      );
      final schema = bundle.repositorySchemasJson[id];
      if (schema != null) {
        entries.add(
          _PreviewBundleEntry(
            relativePath: 'repositories/$id.schema.json',
            category: _BundleFileCategory.schemas,
            payload: schema,
          ),
        );
      }
    }

    return entries;
  }

  @override
  Widget build(BuildContext context) {
    SuperDesignerBridgeExportResult? liveBundle;
    String? bundleError;
    try {
      liveBundle = SuperDesignerBackendBridge.buildBundle(
        project: widget.project,
        options: _options,
        existingEntitiesByCollection: _liveEntitiesByCollection,
      );
    } on Object catch (e) {
      bundleError = '$e';
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 720) {
          return SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _buildConfigurationCard(),
                const SizedBox(height: 12),
                SizedBox(
                  height: 520,
                  child: _buildLivePreviewPane(liveBundle, bundleError),
                ),
              ],
            ),
          );
        }

        final configWidth = constraints.maxWidth >= 1040 ? 410.0 : 330.0;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            SizedBox(
              width: configWidth,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(12),
                child: _buildConfigurationCard(),
              ),
            ),
            const VerticalDivider(width: 1),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: _buildLivePreviewPane(liveBundle, bundleError),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildConfigurationCard() {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final server = widget.project.overlay.server;
    final host = server.host.trim().isEmpty ? '127.0.0.1' : server.host.trim();
    final liveOrigin = 'http://$host:${server.port}';

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (_exporting || _loadingSeeds)
              const Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: LinearProgressIndicator(minHeight: 2),
              ),
            Row(
              children: <Widget>[
                Icon(Icons.hub_outlined, size: 20, color: scheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Pont SuperDesigner',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Recharger les seeds SQLite actuelles',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.sync_rounded, size: 18),
                  onPressed: _loadingSeeds ? null : _loadCurrentCollectionSeeds,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Génère les datasources SCRUD, les providers HTTP CQRS et les '
              'repositories JSON prêts à l’emploi dans SuperDesigner.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              key: const ValueKey('bridge-target-dir-field'),
              controller: _targetDirController,
              decoration: const InputDecoration(
                isDense: true,
                labelText: 'Dossier cible SuperDesigner',
                hintText: r'C:\projets\mon_app_designer',
                prefixIcon: Icon(Icons.folder_open_rounded, size: 18),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            const Divider(height: 1),
            SwitchListTile(
              key: const ValueKey('bridge-opt-live-http'),
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text('Cibler le serveur HTTP local ($liveOrigin)'),
              subtitle: Text(
                _options.useLiveLocalHttpUrl
                    ? 'Actif : requêtes HTTP réelles vers $liveOrigin${server.apiPrefix}'
                    : 'Transport virtuel en mémoire (https://super.backend)',
              ),
              value: _options.useLiveLocalHttpUrl,
              onChanged: (val) => setState(
                () => _options = _options.copyWith(useLiveLocalHttpUrl: val),
              ),
            ),
            SwitchListTile(
              key: const ValueKey('bridge-opt-scrud'),
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text(
                'Inclure les Datasources SCRUD (5 providers par collection)',
              ),
              value: _options.includeScrudDatasources,
              onChanged: (val) => setState(
                () =>
                    _options = _options.copyWith(includeScrudDatasources: val),
              ),
            ),
            SwitchListTile(
              key: const ValueKey('bridge-opt-cqrs'),
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text(
                'Inclure les Providers CQRS (Commands & Queries)',
              ),
              value: _options.includeCqrsProviders,
              onChanged: (val) => setState(
                () => _options = _options.copyWith(includeCqrsProviders: val),
              ),
            ),
            SwitchListTile(
              key: const ValueKey('bridge-opt-repos'),
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text(
                'Inclure les Repositories JSON & .schema.json avec seeds SQLite actuelles',
              ),
              value: _options.includeRepositorySchemasAndSeeds,
              onChanged: (val) => setState(
                () => _options = _options.copyWith(
                  includeRepositorySchemasAndSeeds: val,
                ),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              key: const ValueKey('bridge-export-btn'),
              onPressed: _exporting ? null : _handleExport,
              icon: const Icon(Icons.rocket_launch_rounded, size: 18),
              label: const Text('Exporter vers SuperDesigner'),
            ),
            if (_exportError != null) ...<Widget>[
              const SizedBox(height: 12),
              Container(
                key: const ValueKey('bridge-export-error-banner'),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: scheme.errorContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Icon(
                      Icons.error_outline_rounded,
                      size: 18,
                      color: scheme.onErrorContainer,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _exportError!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onErrorContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (_lastExportResult != null) ...<Widget>[
              const SizedBox(height: 12),
              _ExportSummaryBanner(
                key: const ValueKey('bridge-export-summary-banner'),
                result: _lastExportResult!,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildLivePreviewPane(
    SuperDesignerBridgeExportResult? bundle,
    String? bundleError,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    if (bundleError != null || bundle == null) {
      return Card(
        margin: EdgeInsets.zero,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Impossible de générer l’aperçu du bundle : ${bundleError ?? 'erreur inconnue'}',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(color: scheme.error),
            ),
          ),
        ),
      );
    }

    final allEntries = _buildPreviewEntries(bundle);
    final filteredEntries = _selectedCategory == _BundleFileCategory.all
        ? allEntries
        : allEntries
              .where((e) => e.category == _selectedCategory)
              .toList(growable: false);

    final selectedEntry =
        filteredEntries
            .where((e) => e.relativePath == _selectedPreviewPath)
            .firstOrNull ??
        filteredEntries.firstOrNull;

    final formattedJson = selectedEntry != null
        ? _prettyJson.convert(selectedEntry.payload)
        : '';

    return Card(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Icon(
                      Icons.preview_rounded,
                      size: 19,
                      color: scheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Aperçu en direct du bundle (${allEntries.length} fichier(s))',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    for (final category in _BundleFileCategory.values)
                      FilterChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(
                          '${category.label} (${_countForCategory(allEntries, category)})',
                        ),
                        selected: _selectedCategory == category,
                        onSelected: (_) =>
                            setState(() => _selectedCategory = category),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: filteredEntries.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'Aucun artefact généré avec les options sélectionnées.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  )
                : LayoutBuilder(
                    builder: (context, inner) {
                      final fileListWidth = inner.maxWidth >= 620
                          ? 250.0
                          : (inner.maxWidth * 0.40).clamp(150.0, 230.0);
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          SizedBox(
                            width: fileListWidth,
                            child: ListView.separated(
                              padding: const EdgeInsets.all(8),
                              itemCount: filteredEntries.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 4),
                              itemBuilder: (context, index) {
                                final item = filteredEntries[index];
                                final isSelected =
                                    selectedEntry?.relativePath ==
                                    item.relativePath;
                                return Material(
                                  key: ValueKey(
                                    'bridge-preview-file-${item.relativePath}',
                                  ),
                                  color: isSelected
                                      ? scheme.primaryContainer.withValues(
                                          alpha: 0.5,
                                        )
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(8),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(8),
                                    onTap: () => setState(
                                      () => _selectedPreviewPath =
                                          item.relativePath,
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 7,
                                      ),
                                      child: Row(
                                        children: <Widget>[
                                          Icon(
                                            _iconForCategory(item.category),
                                            size: 15,
                                            color: isSelected
                                                ? scheme.primary
                                                : scheme.onSurfaceVariant,
                                          ),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: Text(
                                              item.relativePath,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontFamily: 'Consolas',
                                                fontSize: 11.5,
                                                fontWeight: isSelected
                                                    ? FontWeight.w700
                                                    : FontWeight.w400,
                                              ),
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
                          const VerticalDivider(width: 1),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 6,
                                  ),
                                  child: Row(
                                    children: <Widget>[
                                      Expanded(
                                        child: Text(
                                          selectedEntry?.relativePath ?? '',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontFamily: 'Consolas',
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                      OutlinedButton.icon(
                                        key: const ValueKey(
                                          'bridge-copy-json-btn',
                                        ),
                                        onPressed: selectedEntry == null
                                            ? null
                                            : () {
                                                unawaited(
                                                  Clipboard.setData(
                                                    ClipboardData(
                                                      text: formattedJson,
                                                    ),
                                                  ),
                                                );
                                                ScaffoldMessenger.maybeOf(
                                                  context,
                                                )?.showSnackBar(
                                                  SnackBar(
                                                    content: Text(
                                                      'Contenu de ${selectedEntry.relativePath} copié.',
                                                    ),
                                                    behavior: SnackBarBehavior
                                                        .floating,
                                                  ),
                                                );
                                              },
                                        icon: const Icon(
                                          Icons.copy_rounded,
                                          size: 15,
                                        ),
                                        label: const Text('Copier'),
                                      ),
                                    ],
                                  ),
                                ),
                                const Divider(height: 1),
                                Expanded(
                                  child: ColoredBox(
                                    color: scheme.surfaceContainerLowest,
                                    child: SingleChildScrollView(
                                      padding: const EdgeInsets.all(12),
                                      child: SelectableText(
                                        formattedJson,
                                        style: const TextStyle(
                                          fontFamily: 'Consolas',
                                          fontSize: 12,
                                          height: 1.4,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  static int _countForCategory(
    List<_PreviewBundleEntry> all,
    _BundleFileCategory category,
  ) {
    if (category == _BundleFileCategory.all) return all.length;
    return all.where((e) => e.category == category).length;
  }

  static IconData _iconForCategory(_BundleFileCategory category) =>
      switch (category) {
        _BundleFileCategory.providers => Icons.http_rounded,
        _BundleFileCategory.datasources => Icons.dataset_linked_outlined,
        _BundleFileCategory.repositories => Icons.inventory_2_outlined,
        _BundleFileCategory.schemas => Icons.rule_folder_outlined,
        _BundleFileCategory.all => Icons.insert_drive_file_outlined,
      };
}

class _ExportSummaryBanner extends StatelessWidget {
  const _ExportSummaryBanner({required this.result, super.key});

  final SuperDesignerBridgeExportResult result;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF1B3B26) : const Color(0xFFE6F4EA);
    final fg = isDark ? const Color(0xFF81C995) : const Color(0xFF137333);
    final allWritten = <String>[
      ...result.providerFilesWritten,
      ...result.datasourceFilesWritten,
      ...result.repositoryFilesWritten,
    ];

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: fg.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.check_circle_outline_rounded, size: 18, color: fg),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Export terminé (${allWritten.length} fichier(s) écrit(s))',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: fg,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '• ${result.providerFilesWritten.length} provider(s) HTTP\n'
            '• ${result.datasourceFilesWritten.length} datasource(s) SCRUD\n'
            '• ${result.repositoryFilesWritten.length} fichier(s) repositories & .schema.json\n'
            'Dossier : ${result.targetDirectoryPath}',
            style: theme.textTheme.bodySmall?.copyWith(color: fg),
          ),
        ],
      ),
    );
  }
}
