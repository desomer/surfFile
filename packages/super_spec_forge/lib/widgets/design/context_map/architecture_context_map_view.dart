/// Atelier unifié d'urbanisme et d'architecture d'entreprise dans l'espace
/// Design : **Capability Map → Bounded Contexts → Context Map (DDD) →
/// Applicatifs / Microservices → Modèle C4**, couplé au chat IA Architecte
/// et à l'export Markdown/Mermaid ([ArchitectureContextMapView]).
library;

import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show VibeChatAttachment;

import '../../../models/domain_catalog.dart';
import '../../../models/system_capability.dart';
import '../../../services/context_map_sync_service.dart';
import '../../../services/exporters/context_map_markdown_exporter.dart';
import '../../../services/spec_forge_controller.dart';
import '../../spec_split_handle.dart';
import '../../workspace/markdown_viewer_dialog.dart';
import 'applications_mapping_tab.dart';
import 'architecture_context_map_chat_pane.dart';
import 'bounded_contexts_tab.dart';
import 'c4_model_tab.dart';
import 'capability_map_tab.dart';
import 'context_map_canvas_tab.dart';
import 'context_map_notions_help_dialog.dart';
import 'context_map_wizard_stepper.dart';

/// Vue unifiée de l'espace Design « Pour l’urbaniste & architecte » structurée
/// en 5 étapes de wizard en tête (sur le modèle du wizard Spec) couvrant
/// Capability Map → Bounded Contexts → Context Map → Applicatifs → Modèle C4.
class ArchitectureContextMapView extends StatefulWidget {
  /// Crée l'atelier connecté au [controller].
  const ArchitectureContextMapView({
    required this.controller,
    this.initialDomainId,
    this.initialStage,
    this.initialTabIndex = 2,
    this.onBack,
    this.onManageDomains,
    this.onOpenSystemsServices,
    this.pickAttachments,
    this.pasteAttachments,
    this.hasClipboardMedia,
    this.pasteClipboardMedia,
    this.markdownViewerSurfaceBuilder,
    this.markdownBrowserLauncher,
    super.key,
  });

  /// Contrôleur principal.
  final SpecForgeController controller;

  /// Identifiant optionnel du domaine pré-filtré à l'ouverture.
  final String? initialDomainId;

  /// Étape initiale explicitement demandée (prime sur [initialTabIndex]).
  final ContextMapWizardStage? initialStage;

  /// Index d'étape initial (`0`..`4`, par défaut `2` = Context Map).
  final int initialTabIndex;

  /// Callback de retour au menu Design.
  final VoidCallback? onBack;

  /// Callback ouvrant « Gestion des domaines applicatifs ».
  final VoidCallback? onManageDomains;

  /// Callback ouvrant « Applicatifs » contextualisé sur un domaine.
  final ValueChanged<String>? onOpenSystemsServices;

  /// Sélecteurs optionnels de pièces jointes / presse-papiers pour le chat IA.
  final Future<List<VibeChatAttachment>> Function()? pickAttachments;
  final Future<List<VibeChatAttachment>> Function()? pasteAttachments;
  final bool Function()? hasClipboardMedia;
  final Future<List<VibeChatAttachment>> Function()? pasteClipboardMedia;

  /// Substituts injectables du visualisateur Markdown (tests).
  final SpecMarkdownViewerSurfaceBuilder? markdownViewerSurfaceBuilder;
  final SpecMarkdownBrowserLauncher? markdownBrowserLauncher;

  @override
  State<ArchitectureContextMapView> createState() =>
      _ArchitectureContextMapViewState();
}

class _ArchitectureContextMapViewState
    extends State<ArchitectureContextMapView> {
  static const double _defaultChatFraction = 0.34;

  final GlobalKey _splitKey = GlobalKey();
  final TextEditingController _searchCtrl = TextEditingController();

  late ContextMapWizardStage _currentStage;
  double _chatFraction = _defaultChatFraction;
  double _dragOffset = SpecSplitHandle.width / 2;
  String? _filterDomainId;
  CapabilityStrategicType? _filterStrategicType;
  String? _selectedBoundedContextId;
  String _searchQuery = '';
  late int _lastHandledContextMapFocusRevision;

  @override
  void initState() {
    super.initState();
    _filterDomainId = widget.initialDomainId;
    _currentStage =
        widget.initialStage ??
        ContextMapWizardStage.values[widget.initialTabIndex.clamp(
          0,
          ContextMapWizardStage.values.length - 1,
        )];
    _lastHandledContextMapFocusRevision =
        widget.controller.contextMapFocusRevision;
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _selectStage(ContextMapWizardStage stage) {
    if (_currentStage == stage) return;
    setState(() => _currentStage = stage);
  }

  Future<void> _saveCatalog(DomainCatalog next) async {
    try {
      await widget.controller.updateDomainCatalog(next);
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              error is FormatException ? error.message : 'Erreur : $error',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
  }

  Future<void> _syncFromCatalog() async {
    final result = ContextMapSyncService.syncFromCatalog(
      widget.controller.domainCatalog,
      activeProject: widget.controller.project,
    );
    if (result.summary.hasChanges) {
      await _saveCatalog(result.catalog);
    }
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(result.summary.describe()),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _openMarkdownExport(DomainCatalog catalog) async {
    final markdown = ContextMapMarkdownExporter.exportFullDossier(
      catalog,
      workspaceTitle: widget.controller.project?.name,
    );
    await showSpecMarkdownViewerDialog(
      context,
      markdown: markdown,
      title: 'Urbanisme & Cartographie SI · Capability Map, Context Map & C4',
      filenameStem: 'context_map_architecture',
      surfaceBuilder: widget.markdownViewerSurfaceBuilder,
      openInBrowser: widget.markdownBrowserLauncher,
    );
  }

  void _cycleChatSize() {
    setState(() {
      if (_chatFraction <= 0) {
        _chatFraction = _defaultChatFraction;
      } else {
        _chatFraction = 0.0;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      key: const ValueKey('architecture-context-map-view'),
      listenable: widget.controller,
      builder: (context, _) {
        final focusRevision = widget.controller.contextMapFocusRevision;
        if (focusRevision != _lastHandledContextMapFocusRevision) {
          _lastHandledContextMapFocusRevision = focusRevision;
          final snap = widget.controller.contextMapFocusSnapshot;
          final matchedStage = ContextMapWizardStage.values
              .where((s) => s.name == snap.stageName)
              .firstOrNull;
          if (matchedStage != null) {
            _currentStage = matchedStage;
          }
          _filterDomainId = snap.focusedDomainId;
          _selectedBoundedContextId = snap.selectedBoundedContextId;
          _filterStrategicType = snap.strategicTypeFilter;
          _searchQuery = snap.searchQuery;
          if (_searchCtrl.text != _searchQuery) {
            _searchCtrl.text = _searchQuery;
          }
        }

        final catalog = widget.controller.domainCatalog;
        final colors = Theme.of(context).colorScheme;
        final focusedDomain = _filterDomainId == null
            ? null
            : catalog.domains
                  .where((d) => d.id == _filterDomainId)
                  .firstOrNull;
        final selectedBc = catalog.boundedContextById(
          _selectedBoundedContextId,
        );
        final nextStage = _currentStage.next;

        widget.controller.focusContextMap(
          stageName: _currentStage.name,
          domainId: focusedDomain?.id,
          updateDomainId: true,
          boundedContextId: selectedBc?.id,
          updateBoundedContextId: true,
          strategicType: _filterStrategicType,
          updateStrategicType: true,
          searchQuery: _searchQuery,
          updateSearchQuery: true,
          notify: false,
        );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ContextMapWizardStepper(
              catalog: catalog,
              currentStage: _currentStage,
              disabled: widget.controller.isSending,
              onSelectStage: _selectStage,
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  const dividerWidth = SpecSplitHandle.width;
                  const collapsedWidth = 38.0;
                  const minChat = 240.0;
                  const minWorkspace = 420.0;
                  final available = (constraints.maxWidth - dividerWidth).clamp(
                    0.0,
                    double.infinity,
                  );
                  final isCollapsed = _chatFraction <= 0.0;
                  final chatWidth = isCollapsed
                      ? 0.0
                      : (available <= minChat + minWorkspace
                            ? available * _chatFraction
                            : (available * _chatFraction).clamp(
                                minChat,
                                available - minWorkspace,
                              ));

                  return Row(
                    key: _splitKey,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (isCollapsed)
                        Container(
                          key: const ValueKey('context-map-chat-collapsed-bar'),
                          width: collapsedWidth,
                          color: colors.surfaceContainerLow,
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Column(
                            children: [
                              IconButton(
                                tooltip: 'Afficher le chat IA Architecte',
                                visualDensity: VisualDensity.compact,
                                onPressed: _cycleChatSize,
                                icon: const Icon(Icons.chevron_right_rounded),
                              ),
                              const SizedBox(height: 8),
                              Icon(
                                _currentStage.icon,
                                size: 16,
                                color: colors.onSurfaceVariant,
                              ),
                            ],
                          ),
                        )
                      else
                        SizedBox(
                          key: const ValueKey('context-map-chat-pane'),
                          width: chatWidth,
                          child: ArchitectureContextMapChatPane(
                            controller: widget.controller,
                            stage: _currentStage,
                            onAdvanceStage: nextStage == null
                                ? null
                                : () => _selectStage(nextStage),
                            focusedDomain: focusedDomain,
                            selectedBoundedContext: selectedBc,
                            onCollapse: _cycleChatSize,
                            pickAttachments: widget.pickAttachments,
                            pasteAttachments: widget.pasteAttachments,
                            hasClipboardMedia: widget.hasClipboardMedia,
                            pasteClipboardMedia: widget.pasteClipboardMedia,
                          ),
                        ),
                      SpecSplitHandle(
                        onDoubleTap: () =>
                            setState(() => _chatFraction = _defaultChatFraction),
                        onHorizontalDragDown: (details) {
                          final box =
                              _splitKey.currentContext?.findRenderObject()
                                  as RenderBox?;
                          if (box != null && !isCollapsed) {
                            final localX = box
                                .globalToLocal(details.globalPosition)
                                .dx;
                            _dragOffset = (localX - chatWidth).clamp(
                              0.0,
                              SpecSplitHandle.width,
                            );
                          } else {
                            _dragOffset = SpecSplitHandle.width / 2;
                          }
                        },
                        onHorizontalDragUpdate: (details) {
                          final box =
                              _splitKey.currentContext?.findRenderObject()
                                  as RenderBox?;
                          if (box == null || available <= 0) return;
                          final localX = box
                              .globalToLocal(details.globalPosition)
                              .dx;
                          final nextWidth = localX - _dragOffset;
                          final minFrac = available > minChat + minWorkspace
                              ? (minChat / available)
                              : 0.22;
                          final maxFrac = available > minChat + minWorkspace
                              ? ((available - minWorkspace) / available)
                              : 0.65;
                          setState(() {
                            if (isCollapsed) {
                              if (nextWidth > 60) {
                                _chatFraction = (nextWidth / available).clamp(
                                  minFrac,
                                  maxFrac,
                                );
                              }
                              return;
                            }
                            if (nextWidth < 140) {
                              _chatFraction = 0.0;
                            } else {
                              _chatFraction = (nextWidth / available).clamp(
                                minFrac,
                                maxFrac,
                              );
                            }
                          });
                        },
                      ),
                      Expanded(
                        child: _buildWorkspace(context, catalog, colors),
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

  Widget _buildWorkspace(
    BuildContext context,
    DomainCatalog catalog,
    ColorScheme colors,
  ) {
    final theme = Theme.of(context);
    final needsBootstrap =
        catalog.domains.isNotEmpty && catalog.boundedContexts.isEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // En-tête de l'étape active + actions + filtres
        Container(
          color: colors.surfaceContainerLow,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              Row(
                spacing: 12,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Icon(
                    _currentStage.icon,
                    size: 22,
                    color: colors.primary,
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _currentStage.shortLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '${catalog.enterpriseCapabilities.length} capability(s) · '
                          '${catalog.boundedContexts.length} Bounded Context(s) · '
                          '${catalog.contextMapRelations.length} relation(s) DDD · '
                          '${catalog.contextDependencies.length} dépendance(s) · '
                          '${catalog.microservices.length} applicatif(s) · '
                          '${catalog.c4Architecture.containers.length} conteneur(s) C4',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      ContextMapNotionsHelpButton(
                        buttonKey: const ValueKey('context-map-help-btn'),
                        stage: _currentStage,
                      ),
                      FilledButton.tonalIcon(
                        key: const ValueKey('context-map-sync-btn'),
                        onPressed: _syncFromCatalog,
                        icon: const Icon(Icons.sync_rounded, size: 17),
                        label: const Text('Synchroniser'),
                      ),
                      OutlinedButton.icon(
                        key: const ValueKey('context-map-export-md-btn'),
                        onPressed: () => _openMarkdownExport(catalog),
                        icon: const Icon(Icons.description_outlined, size: 17),
                        label: const Text('Aperçu & Export Mermaid'),
                      ),
                    ],
                  ),
                ],
              ),

              // Filtres transverses
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 220,
                    child: TextField(
                      key: const ValueKey('context-map-search-field'),
                      controller: _searchCtrl,
                      decoration: InputDecoration(
                        isDense: true,
                        prefixIcon: const Icon(Icons.search_rounded, size: 17),
                        hintText: 'Filtrer (nom, team, code)…',
                        border: const OutlineInputBorder(),
                        suffixIcon: _searchQuery.isEmpty
                            ? null
                            : IconButton(
                                icon: const Icon(Icons.close, size: 15),
                                onPressed: () {
                                  _searchCtrl.clear();
                                  setState(() => _searchQuery = '');
                                },
                              ),
                      ),
                      onChanged: (v) => setState(() => _searchQuery = v),
                    ),
                  ),
                  if (catalog.domains.isNotEmpty)
                    SizedBox(
                      width: 210,
                      child: DropdownButtonFormField<String?>(
                        isExpanded: true,
                        initialValue: catalog.domains.any(
                          (d) => d.id == _filterDomainId,
                        )
                            ? _filterDomainId
                            : null,
                        isDense: true,
                        decoration: const InputDecoration(
                          isDense: true,
                          labelText: 'Domaine',
                          border: OutlineInputBorder(),
                        ),
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text(
                              'Tous les domaines',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          for (final d in catalog.domains)
                            DropdownMenuItem<String?>(
                              value: d.id,
                              child: Text(
                                d.name,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (v) => setState(() => _filterDomainId = v),
                      ),
                    ),
                  SizedBox(
                    width: 170,
                    child: DropdownButtonFormField<CapabilityStrategicType?>(
                      isExpanded: true,
                      initialValue: _filterStrategicType,
                      isDense: true,
                      decoration: const InputDecoration(
                        isDense: true,
                        labelText: 'Classification DDD',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem<CapabilityStrategicType?>(
                          value: null,
                          child: Text('Toutes'),
                        ),
                        for (final t in CapabilityStrategicType.values)
                          DropdownMenuItem<CapabilityStrategicType?>(
                            value: t,
                            child: Text(t.label),
                          ),
                      ],
                      onChanged: (v) =>
                          setState(() => _filterStrategicType = v),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1),

        // Bandeau d'amorçage rapide si domaines existants sans Bounded Context
        if (needsBootstrap)
          Container(
            key: const ValueKey('context-map-bootstrap-banner'),
            color: colors.secondaryContainer.withValues(alpha: 0.6),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              spacing: 12,
              children: [
                Icon(
                  Icons.auto_awesome_outlined,
                  size: 18,
                  color: colors.onSecondaryContainer,
                ),
                Expanded(
                  child: Text(
                    '${catalog.domains.length} domaine(s) applicatif(s) détecté(s) sans Bounded Context. '
                    'Cliquez sur « Synchroniser » pour amorcer automatiquement Capability Map, '
                    'Bounded Contexts, APIs/Events et conteneurs C4.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSecondaryContainer,
                    ),
                  ),
                ),
                FilledButton.tonal(
                  onPressed: _syncFromCatalog,
                  child: const Text('Amorcer maintenant'),
                ),
              ],
            ),
          ),

        // Contenu de l'étape active
        Expanded(
          child: _buildStageBody(catalog),
        ),
      ],
    );
  }

  Widget _buildStageBody(DomainCatalog catalog) => switch (_currentStage) {
    ContextMapWizardStage.capabilityMap => CapabilityMapTab(
      catalog: catalog,
      onCatalogChanged: _saveCatalog,
      filterDomainId: _filterDomainId,
      filterStrategicType: _filterStrategicType,
      searchQuery: _searchQuery,
      onSelectBoundedContext: (bcId) {
        setState(() {
          _selectedBoundedContextId = bcId;
          _currentStage = ContextMapWizardStage.boundedContexts;
        });
      },
    ),
    ContextMapWizardStage.boundedContexts => BoundedContextsTab(
      catalog: catalog,
      selectedBoundedContextId: _selectedBoundedContextId,
      onSelectBoundedContext: (id) =>
          setState(() => _selectedBoundedContextId = id),
      onCatalogChanged: _saveCatalog,
      filterDomainId: _filterDomainId,
      filterStrategicType: _filterStrategicType,
      searchQuery: _searchQuery,
      onOpenSystemsServices: widget.onOpenSystemsServices,
      onOpenContextMapTab: () =>
          _selectStage(ContextMapWizardStage.contextMap),
      onManageDomains: widget.onManageDomains,
    ),
    ContextMapWizardStage.contextMap => ContextMapCanvasTab(
      catalog: catalog,
      onCatalogChanged: _saveCatalog,
      selectedBoundedContextId: _selectedBoundedContextId,
      onSelectBoundedContext: (id) =>
          setState(() => _selectedBoundedContextId = id),
      filterDomainId: _filterDomainId,
      filterStrategicType: _filterStrategicType,
      searchQuery: _searchQuery,
    ),
    ContextMapWizardStage.applications => ApplicationsMappingTab(
      catalog: catalog,
      onCatalogChanged: _saveCatalog,
      filterDomainId: _filterDomainId,
      filterStrategicType: _filterStrategicType,
      searchQuery: _searchQuery,
      onOpenSystemsServices: widget.onOpenSystemsServices,
      onSelectBoundedContext: (bcId) {
        setState(() {
          _selectedBoundedContextId = bcId;
          _currentStage = ContextMapWizardStage.boundedContexts;
        });
      },
    ),
    ContextMapWizardStage.c4Model => C4ModelTab(
      catalog: catalog,
      onCatalogChanged: _saveCatalog,
      onPreviewMermaid: () => _openMarkdownExport(catalog),
    ),
  };
}
