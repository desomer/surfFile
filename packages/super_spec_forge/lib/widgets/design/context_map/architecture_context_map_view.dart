/// Atelier unifié d'urbanisme et d'architecture d'entreprise dans l'espace
/// Design : **Capability Map → Bounded Contexts → Context Map (DDD) →
/// Applicatifs / Microservices → Modèle C4**, couplé au chat IA Architecte
/// et à l'export Markdown/Mermaid ([ArchitectureContextMapView]).
library;

import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show VibeChatAttachment;

import '../../../models/domain_catalog.dart';
import '../../../models/spec_forge_page_visibility.dart';
import '../../../services/context_map_moderation_tracker.dart';
import '../../../services/context_map_sync_service.dart';
import '../../../services/exporters/context_map_markdown_exporter.dart';
import '../../../services/spec_forge_controller.dart';
import '../../reverse_spec_moderation_badge.dart';
import '../../spec_forge_prism_scope.dart';
import '../../spec_split_handle.dart';
import '../../workspace/markdown_viewer_dialog.dart';
import 'applications_mapping_tab.dart';
import 'architecture_context_map_chat_pane.dart';
import 'bounded_contexts_tab.dart';
import 'c4_model_tab.dart';
import 'capability_map_tab.dart';
import 'context_map_canvas_tab.dart';
import 'context_map_filter_bar.dart';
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
    this.onOpenServiceCapabilities,
    this.onOpenInboundEntryPoints,
    this.onOpenOutboundMapping,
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

  /// Callback ouvrant directement « Fonctions applicatives » d'un applicatif
  /// donné (`domainId`, `serviceId`).
  final void Function(String domainId, String serviceId)?
      onOpenServiceCapabilities;

  /// Callback ouvrant « Points d’entrée entrants » contextualisé sur un domaine,
  /// un applicatif backend optionnel et les filtres initiaux.
  final BoundedContextDesignPageCallback? onOpenInboundEntryPoints;

  /// Callback ouvrant « Mapping sortant » contextualisé sur un domaine, un
  /// applicatif backend optionnel et les filtres initiaux.
  final BoundedContextDesignPageCallback? onOpenOutboundMapping;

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
  ContextMapFilterState _filters = ContextMapFilterState.empty;
  String? _selectedBoundedContextId;
  late int _lastHandledContextMapFocusRevision;

  @override
  void initState() {
    super.initState();
    _filters = ContextMapFilterState(domainId: widget.initialDomainId);
    _selectedBoundedContextId =
        widget.controller.contextMapFocusSnapshot.selectedBoundedContextId;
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
          _selectedBoundedContextId = snap.selectedBoundedContextId;
          _filters = _filters.copyWith(
            domainId: snap.focusedDomainId,
            clearDomainId: snap.focusedDomainId == null,
            strategicType: snap.strategicTypeFilter,
            clearStrategicType: snap.strategicTypeFilter == null,
            searchQuery: snap.searchQuery,
          );
          if (_searchCtrl.text != _filters.searchQuery) {
            _searchCtrl.text = _filters.searchQuery;
          }
        }

        final catalog = widget.controller.domainCatalog;
        final colors = Theme.of(context).colorScheme;
        final prism = SpecForgePrismScope.of(context);
        final showAiChatByProfile =
            SpecForgePageVisibilityScope.isNotionVisible(
              context,
              descriptor: SpecForgePageVisibilityCatalog.contextMapWizard,
              notionId: ContextMapWizardNotions.aiChatPane,
            );
        final visibleStages = ContextMapWizardStage.values.where((stage) {
          final notionId = ContextMapWizardNotions.forStageName(stage.name);
          if (notionId == null) return true;
          return SpecForgePageVisibilityScope.isNotionVisible(
            context,
            descriptor: SpecForgePageVisibilityCatalog.contextMapWizard,
            notionId: notionId,
          );
        }).toList();
        final isCurrentStageHidden = !visibleStages.contains(_currentStage);
        final effectiveFilters = _filters.sanitizedFor(catalog);
        final focusedDomain = effectiveFilters.domainId == null
            ? null
            : catalog.domains
                  .where((d) => d.id == effectiveFilters.domainId)
                  .firstOrNull;
        final selectedBc = catalog.boundedContextById(
          effectiveFilters.boundedContextId ?? _selectedBoundedContextId,
        );
        ContextMapWizardStage? nextStage;
        for (final candidate in visibleStages) {
          if (candidate.index > _currentStage.index) {
            nextStage = candidate;
            break;
          }
        }
        final activeStepNumber = visibleStages.contains(_currentStage)
            ? visibleStages.indexOf(_currentStage) + 1
            : _currentStage.stepNumber;
        final totalSteps = visibleStages.isEmpty
            ? ContextMapWizardStage.values.length
            : visibleStages.length;

        widget.controller.focusContextMap(
          stageName: _currentStage.name,
          domainId: focusedDomain?.id,
          updateDomainId: true,
          boundedContextId: selectedBc?.id,
          updateBoundedContextId: true,
          strategicType: effectiveFilters.strategicType,
          updateStrategicType: true,
          searchQuery: effectiveFilters.searchQuery,
          updateSearchQuery: true,
          notify: false,
        );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ContextMapFilterBar(
              catalog: catalog,
              filters: effectiveFilters,
              searchController: _searchCtrl,
              onFiltersChanged: (next) => setState(() => _filters = next),
            ),
            ContextMapWizardStepper(
              catalog: catalog,
              currentStage: _currentStage,
              disabled: widget.controller.isSending,
              onSelectStage: _selectStage,
            ),
            if (isCurrentStageHidden)
              Container(
                key: const ValueKey('context-map-hidden-stage-banner'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: colors.secondaryContainer.withValues(alpha: 0.75),
                  border: Border(
                    bottom: BorderSide(color: colors.outlineVariant),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.visibility_off_outlined,
                      size: 16,
                      color: colors.onSecondaryContainer,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'L’étape « ${_currentStage.shortLabel} » est masquée dans la configuration du profil ${SpecForgeProfileKey.fromPrism(prism).label}.',
                        style: TextStyle(
                          fontSize: 12,
                          color: colors.onSecondaryContainer,
                        ),
                      ),
                    ),
                    if (visibleStages.isNotEmpty)
                      TextButton(
                        key: const ValueKey(
                          'context-map-jump-visible-stage-btn',
                        ),
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: widget.controller.isSending
                            ? null
                            : () => _selectStage(visibleStages.first),
                        child: Text('Aller à ${visibleStages.first.shortLabel}'),
                      ),
                  ],
                ),
              ),
            Expanded(
              child: !showAiChatByProfile
                  ? _buildWorkspace(context, catalog, effectiveFilters, colors)
                  : LayoutBuilder(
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

                  return SpecChatSplitRow(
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
                            stepNumber: activeStepNumber,
                            totalSteps: totalSteps,
                            onAdvanceStage: nextStage == null
                                ? null
                                : () => _selectStage(nextStage!),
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
                        child: _buildWorkspace(
                          context,
                          catalog,
                          effectiveFilters,
                          colors,
                        ),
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
    ContextMapFilterState filters,
    ColorScheme colors,
  ) {
    final theme = Theme.of(context);
    final prism = SpecForgePrismScope.of(context);
    final isLight = prism.infoLevel.isLight;
    final isExpert = prism.infoLevel.isExpert;
    final isRoleExpert = prism.roleLevel.isExpert;
    final canEdit = prism.canEdit;
    final needsBootstrap =
        catalog.domains.isNotEmpty && catalog.boundedContexts.isEmpty;
    final orphanCaps = catalog.enterpriseCapabilities
        .where((c) => c.linkedBoundedContextIds.isEmpty)
        .length;
    final orphanServices = catalog.microservices
        .where(
          (s) =>
              !s.kind.isExternal &&
              catalog.boundedContextsForService(s.id).isEmpty,
        )
        .length;
    final bcsWithoutOwner = catalog.boundedContexts
        .where((bc) => bc.ownerTeam.trim().isEmpty)
        .length;
    final totalGaps = orphanCaps + orphanServices + bcsWithoutOwner;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // En-tête de l'étape active + actions
        Container(
          color: colors.surfaceContainerLow,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Row(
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
                    if (isLight)
                      Text(
                        '${ContextMapWizardStepper.itemCountForStage(catalog, _currentStage)} élément(s)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      )
                    else
                      Text(
                        '${catalog.enterpriseCapabilities.length} Business Capability(s) · '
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
                  if (isExpert || isRoleExpert)
                    Tooltip(
                      message:
                          'Gouvernance SI : $orphanCaps capability(s) sans BC · '
                          '$orphanServices applicatif(s) interne(s) sans BC · '
                          '$bcsWithoutOwner BC sans Owner Team',
                      child: Container(
                        key: const ValueKey('context-map-expert-coverage-chip'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: totalGaps > 0
                              ? colors.errorContainer.withValues(alpha: 0.65)
                              : colors.tertiaryContainer.withValues(
                                  alpha: 0.65,
                                ),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          spacing: 5,
                          children: [
                            Icon(
                              totalGaps > 0
                                  ? Icons.warning_amber_rounded
                                  : Icons.verified_outlined,
                              size: 14,
                              color: totalGaps > 0
                                  ? colors.onErrorContainer
                                  : colors.onTertiaryContainer,
                            ),
                            Text(
                              totalGaps > 0
                                  ? '$totalGaps écart(s) SI'
                                  : 'Alignement SI OK',
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: totalGaps > 0
                                    ? colors.onErrorContainer
                                    : colors.onTertiaryContainer,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ContextMapNotionsHelpButton(
                    buttonKey: const ValueKey('context-map-help-btn'),
                    stage: _currentStage,
                  ),
                  if (canEdit)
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
        ),
        const Divider(height: 1),

        // Bandeau d'amorçage rapide si domaines existants sans Bounded Context
        if (needsBootstrap && canEdit)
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

        // Bandeau de modération (IA, Reverse Spec, Reverse Design) pour l'étape courante
        _buildModerationBanner(context, catalog, filters, canEdit: canEdit),

        // Contenu de l'étape active
        Expanded(
          child: _buildStageBody(catalog, filters),
        ),
      ],
    );
  }

  Widget _buildModerationBanner(
    BuildContext context,
    DomainCatalog catalog,
    ContextMapFilterState filters, {
    required bool canEdit,
  }) {
    final pruned = ContextMapModerationTracker.pruneToExisting(catalog);
    final stageKinds = ContextMapWizardStepper.artifactKindsForStage(
      _currentStage,
    );
    final stageEntries = pruned.entriesForKinds(stageKinds);
    final totalWizardPending = pruned.pendingCountForKinds(
      ContextMapModerationTracker.allWizardKinds,
    );
    final stagePending = pruned.pendingCountForKinds(stageKinds);
    final otherStagesPending = totalWizardPending - stagePending;

    if (stageEntries.isNotEmpty) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
        child: ReverseSpecModerationBanner(
          registry: pruned,
          kinds: stageKinds,
          onlyPendingFilter: filters.onlyPendingModeration,
          onToggleOnlyPending: (v) => setState(
            () => _filters = _filters.copyWith(onlyPendingModeration: v),
          ),
          onApproveAll: canEdit
              ? () => widget.controller.approveAllDesignReverseSpecArtifacts(
                  stageKinds,
                )
              : null,
          onClearApproved: canEdit
              ? () => widget.controller
                    .clearApprovedDesignReverseSpecArtifacts(stageKinds)
              : null,
          approveAllLabel: otherStagesPending > 0
              ? 'Valider cette étape ($stagePending)'
              : 'Tout valider',
          extraAction: canEdit && otherStagesPending > 0
              ? OutlinedButton.icon(
                  key: const ValueKey('context-map-approve-all-wizard-btn'),
                  onPressed: () =>
                      widget.controller.approveAllDesignReverseSpecArtifacts(
                        ContextMapModerationTracker.allWizardKinds,
                      ),
                  icon: const Icon(Icons.done_all_rounded, size: 15),
                  label: Text('Tout valider ($totalWizardPending)'),
                )
              : null,
        ),
      );
    }

    if (otherStagesPending > 0) {
      final stagesWithPending = [
        for (final stage in ContextMapWizardStage.values)
          if (stage != _currentStage)
            (
              stage: stage,
              count: ContextMapWizardStepper.pendingModerationCountForStage(
                catalog,
                stage,
                prunedRegistry: pruned,
              ),
            ),
      ].where((s) => s.count > 0).toList();
      final theme = Theme.of(context);
      final isDark = theme.brightness == Brightness.dark;
      final bg = isDark ? const Color(0xFF3E2B0A) : const Color(0xFFFFF8E1);
      final fg = isDark ? const Color(0xFFFFD54F) : const Color(0xFF8A5300);
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
        child: Container(
          key: const ValueKey('context-map-other-stages-pending-banner'),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: fg.withValues(alpha: 0.4)),
          ),
          child: Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.rate_review_outlined, size: 16, color: fg),
                  const SizedBox(width: 8),
                  Text(
                    '$otherStagesPending élément(s) à valider sur d’autres étapes :',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: fg,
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
                  for (final item in stagesWithPending)
                    ActionChip(
                      key: ValueKey(
                        'context-map-jump-pending-${item.stage.name}',
                      ),
                      visualDensity: VisualDensity.compact,
                      avatar: Icon(item.stage.icon, size: 14),
                      label: Text('${item.stage.shortLabel} (${item.count})'),
                      onPressed: () => _selectStage(item.stage),
                    ),
                  if (canEdit)
                    FilledButton.tonalIcon(
                      key: const ValueKey('context-map-approve-all-wizard-btn'),
                      onPressed: () => widget.controller
                          .approveAllDesignReverseSpecArtifacts(
                            ContextMapModerationTracker.allWizardKinds,
                          ),
                      icon: const Icon(Icons.done_all_rounded, size: 15),
                      label: Text('Tout valider ($totalWizardPending)'),
                    ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    return const SizedBox.shrink();
  }

  Widget _buildStageBody(
    DomainCatalog catalog,
    ContextMapFilterState filters,
  ) => switch (_currentStage) {
    ContextMapWizardStage.capabilityMap => CapabilityMapTab(
      catalog: catalog,
      onCatalogChanged: _saveCatalog,
      filters: filters,
      onSelectBoundedContext: (bcId) {
        setState(() {
          _selectedBoundedContextId = bcId;
          _currentStage = ContextMapWizardStage.boundedContexts;
        });
      },
    ),
    ContextMapWizardStage.boundedContexts => BoundedContextsTab(
      catalog: catalog,
      selectedBoundedContextId:
          filters.boundedContextId ?? _selectedBoundedContextId,
      onSelectBoundedContext: (id) =>
          setState(() => _selectedBoundedContextId = id),
      onCatalogChanged: _saveCatalog,
      filters: filters,
      onOpenSystemsServices: widget.onOpenSystemsServices,
      onOpenInboundEntryPoints: widget.onOpenInboundEntryPoints,
      onOpenOutboundMapping: widget.onOpenOutboundMapping,
      onOpenContextMapTab: () =>
          _selectStage(ContextMapWizardStage.contextMap),
      onManageDomains: widget.onManageDomains,
    ),
    ContextMapWizardStage.contextMap => ContextMapCanvasTab(
      catalog: catalog,
      onCatalogChanged: _saveCatalog,
      selectedBoundedContextId:
          filters.boundedContextId ?? _selectedBoundedContextId,
      onSelectBoundedContext: (id) =>
          setState(() => _selectedBoundedContextId = id),
      filters: filters,
    ),
    ContextMapWizardStage.applications => ApplicationsMappingTab(
      catalog: catalog,
      onCatalogChanged: _saveCatalog,
      filters: filters,
      onOpenSystemsServices: widget.onOpenSystemsServices,
      onOpenServiceCapabilities: widget.onOpenServiceCapabilities,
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
      filters: filters,
      onPreviewMermaid: () => _openMarkdownExport(catalog),
    ),
  };
}
