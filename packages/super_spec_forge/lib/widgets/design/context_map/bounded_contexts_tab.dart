/// Onglet « Bounded Contexts » de l'atelier d'urbanisme : vue maître-détail
/// de tous les Bounded Contexts (sous-entités de [FunctionalDomain]), avec
/// édition complète de l'Owner Team, Core/Supporting/Generic, Applicatifs,
/// Capabilities, API exposées, Events publiés, Relations DDD et Dépendances
/// ([BoundedContextsTab]).
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shortid/shortid.dart';

import '../../../models/architecture_decision_record.dart';
import '../../../models/context_map_spec.dart';
import '../../../models/domain_catalog.dart';
import '../../../models/domain_inbound_endpoints.dart';
import '../../../models/domain_outbound_mappings.dart';
import '../../../models/reverse_spec_moderation.dart';
import '../../../models/spec_forge_page_visibility.dart';
import '../../../ai/context_map_ai.dart';
import '../../../models/system_capability.dart';
import '../../../services/context_map_moderation_tracker.dart';
import '../../../services/spec_forge_controller.dart';
import '../../reverse_spec_moderation_badge.dart';
import '../../spec_forge_prism_scope.dart';
import '../../spec_split_handle.dart';
import 'capability_map_tab.dart' show strategicTypeColor;
import 'context_map_filter_bar.dart';
import 'context_map_wizard_stepper.dart' show ContextMapFocusToggleButton;

final RegExp _bcCodeRegex = RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$');
final RegExp _httpMethodPrefixRegex = RegExp(
  r'^(?:(?:GET|POST|PUT|PATCH|DELETE|HEAD|OPTIONS)(?:\s*/\s*(?:GET|POST|PUT|PATCH|DELETE|HEAD|OPTIONS))*)\s+',
  caseSensitive: false,
);
final RegExp _genericSegmentRegex = RegExp(
  r'^(?:v\d+|api|rest|http|https)$',
  caseSensitive: false,
);

/// Callback ouvrant une page Design (« Points d’entrée entrants » ou
/// « Mapping sortant ») contextualisée sur un domaine, un applicatif backend
/// optionnel et des filtres initiaux (recherche texte et protocole).
typedef BoundedContextDesignPageCallback =
    void Function(
      String domainId,
      String? serviceId, {
      String? searchQuery,
      String? protocolFilter,
    });

/// Vue maître-détail des [BoundedContext] du workspace.
class BoundedContextsTab extends StatefulWidget {
  /// Crée l'onglet Bounded Contexts.
  const BoundedContextsTab({
    required this.catalog,
    required this.selectedBoundedContextId,
    required this.onSelectBoundedContext,
    required this.onCatalogChanged,
    this.adrCatalog,
    this.controller,
    this.filters,
    this.filterDomainId,
    this.filterStrategicType,
    this.searchQuery = '',
    this.onOpenSystemsServices,
    this.onOpenInboundEntryPoints,
    this.onOpenOutboundMapping,
    this.onOpenContextMapTab,
    this.onOpenAdr,
    this.onOpenInPlan,
    this.onManageDomains,
    this.focusedKeys = const <String>{},
    this.onToggleFocusItem,
    super.key,
  });

  /// Catalogue courant.
  final DomainCatalog catalog;

  /// Catalogue ADR optionnel pour afficher les décisions applicables au contexte.
  final AdrCatalog? adrCatalog;

  /// Contrôleur optionnel utilisé pour mémoriser la largeur du split.
  final SpecForgeController? controller;

  /// Identifiant du Bounded Context actuellement sélectionné.
  final String? selectedBoundedContextId;

  /// Callback lors de la sélection d'un Bounded Context.
  final ValueChanged<String?> onSelectBoundedContext;

  /// Callback de persistance du catalogue mis à jour.
  final Future<void> Function(DomainCatalog next) onCatalogChanged;

  /// Clés (`focusKey`) des éléments actuellement ciblés dans le focus IA.
  final Set<String> focusedKeys;

  /// Callback basculant l'inclusion d'un élément dans le focus prioritaire IA.
  final ValueChanged<ContextMapFocusItem>? onToggleFocusItem;

  /// Filtres transverses globaux.
  final ContextMapFilterState? filters;

  /// Filtre domaine optionnel.
  final String? filterDomainId;

  /// Filtre stratégique optionnel.
  final CapabilityStrategicType? filterStrategicType;

  /// Filtre de recherche.
  final String searchQuery;

  /// Raccourci vers la page Design « Applicatifs » pour un domaine donné.
  final ValueChanged<String>? onOpenSystemsServices;

  /// Raccourci vers la page Design « Points d’entrée entrants » contextualisée
  /// sur un domaine, un applicatif backend optionnel et les filtres initiaux.
  final BoundedContextDesignPageCallback? onOpenInboundEntryPoints;

  /// Raccourci vers la page Design « Mapping sortant » contextualisée sur un
  /// domaine, un applicatif backend optionnel et les filtres initiaux.
  final BoundedContextDesignPageCallback? onOpenOutboundMapping;

  /// Raccourci vers l'onglet Context Map (relations DDD & dépendances).
  final VoidCallback? onOpenContextMapTab;

  /// Raccourci vers une fiche ADR donnée (`adrId`).
  final ValueChanged<String>? onOpenAdr;

  /// Raccourci vers la vue « Plan » pré-filtrée sur ce Bounded Context.
  final void Function({
    String? domainId,
    String? boundedContextId,
    String? searchQuery,
  })?
  onOpenInPlan;

  /// Raccourci vers « Gestion des domaines applicatifs ».
  final VoidCallback? onManageDomains;

  @override
  State<BoundedContextsTab> createState() => _BoundedContextsTabState();
}

class _BoundedContextsTabState extends State<BoundedContextsTab> {
  static const double _defaultMasterWidth = 320.0;
  static const double _minMasterWidth = 200.0;
  static const double _minDetailWidth = 320.0;

  final GlobalKey _masterSplitKey = GlobalKey();
  double _masterDragOffset = SpecSplitHandle.width / 2;
  double? _localMasterWidth;

  DomainCatalog get catalog => widget.catalog;
  String? get selectedBoundedContextId => widget.selectedBoundedContextId;
  ValueChanged<String?> get onSelectBoundedContext =>
      widget.onSelectBoundedContext;
  Future<void> Function(DomainCatalog next) get onCatalogChanged =>
      widget.onCatalogChanged;
  ValueChanged<String>? get onOpenSystemsServices =>
      widget.onOpenSystemsServices;
  BoundedContextDesignPageCallback? get onOpenInboundEntryPoints =>
      widget.onOpenInboundEntryPoints;
  BoundedContextDesignPageCallback? get onOpenOutboundMapping =>
      widget.onOpenOutboundMapping;
  VoidCallback? get onOpenContextMapTab => widget.onOpenContextMapTab;
  VoidCallback? get onManageDomains => widget.onManageDomains;

  ContextMapFilterState get _effectiveFilters =>
      widget.filters ??
      ContextMapFilterState(
        searchQuery: widget.searchQuery,
        domainIds:
            widget.filterDomainId != null && widget.filterDomainId!.isNotEmpty
            ? <String>{widget.filterDomainId!}
            : const <String>{},
        strategicTypes: widget.filterStrategicType != null
            ? <CapabilityStrategicType>{widget.filterStrategicType!}
            : const <CapabilityStrategicType>{},
      );

  bool _matches(BoundedContext bc) {
    final f = _effectiveFilters;
    if (f.domainIds.isNotEmpty && !f.domainIds.contains(bc.domainId)) {
      return false;
    }
    if (f.boundedContextIds.isNotEmpty &&
        !f.boundedContextIds.contains(bc.id)) {
      return false;
    }
    if (f.strategicTypes.isNotEmpty &&
        !f.strategicTypes.contains(bc.strategicType)) {
      return false;
    }
    if (!f.matchesOwnerTeam(bc.ownerTeam)) {
      return false;
    }
    if (f.systemKinds.isNotEmpty) {
      final hasMatchingKind = bc.systemIds.any((id) {
        final kind = catalog.serviceById(id)?.kind;
        return kind != null && f.systemKinds.contains(kind);
      });
      if (!hasMatchingKind) return false;
    }
    if (f.unlinkedOnly && bc.systemIds.isNotEmpty) {
      return false;
    }
    if (f.onlyPendingModeration &&
        !ContextMapModerationTracker.isBoundedContextOrNestedPending(
          catalog.reverseSpecModeration,
          bc,
        )) {
      return false;
    }
    final q = f.searchQuery.trim().toLowerCase();
    if (q.isEmpty) return true;
    return bc.name.toLowerCase().contains(q) ||
        bc.code.toLowerCase().contains(q) ||
        bc.ownerTeam.toLowerCase().contains(q) ||
        bc.description.toLowerCase().contains(q) ||
        bc.exposedApis.any((a) => a.name.toLowerCase().contains(q)) ||
        bc.publishedEvents.any((e) => e.name.toLowerCase().contains(q));
  }

  Future<void> _editBoundedContext(
    BuildContext context, {
    BoundedContext? existing,
  }) async {
    if (catalog.domains.isEmpty) {
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Créez d’abord un domaine applicatif dans « Gestion des domaines applicatifs ».',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      return;
    }
    final result = await showDialog<BoundedContext>(
      context: context,
      builder: (_) => _BoundedContextEditDialog(
        catalog: catalog,
        existing: existing,
        initialDomainId: _effectiveFilters.singleDomainId,
      ),
    );
    if (result == null) return;
    final list = List<BoundedContext>.from(catalog.boundedContexts);
    final idx = list.indexWhere((b) => b.id == result.id);
    if (idx >= 0) {
      list[idx] = result;
    } else {
      list.add(result);
    }
    await onCatalogChanged(
      catalog.copyWith(
        boundedContexts: list,
        updatedAt: DateTime.now().toUtc(),
      ),
    );
    onSelectBoundedContext(result.id);
  }

  Future<void> _deleteBoundedContext(
    BuildContext context,
    BoundedContext bc,
  ) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer ce Bounded Context ?'),
        content: Text(
          'Le Bounded Context « ${bc.name} » ainsi que ses relations DDD et '
          'dépendances associées seront supprimés.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    final next = catalog
        .withoutBoundedContext(bc.id)
        .copyWith(updatedAt: DateTime.now().toUtc());
    await onCatalogChanged(next);
    if (selectedBoundedContextId == bc.id) {
      onSelectBoundedContext(null);
    }
  }

  Future<void> _editApi(
    BuildContext context,
    BoundedContext bc, {
    ExposedApiSpec? existing,
  }) async {
    final result = await showDialog<ExposedApiSpec>(
      context: context,
      builder: (_) => _ExposedApiDialog(
        catalog: catalog,
        bc: bc,
        existing: existing,
      ),
    );
    if (result == null) return;
    final apis = List<ExposedApiSpec>.from(bc.exposedApis);
    final idx = apis.indexWhere((a) => a.id == result.id);
    if (idx >= 0) {
      apis[idx] = result;
    } else {
      apis.add(result);
    }
    await _replaceBc(bc.copyWith(exposedApis: apis));
  }

  Future<void> _deleteApi(BoundedContext bc, ExposedApiSpec api) async {
    await _replaceBc(
      bc.copyWith(
        exposedApis: bc.exposedApis.where((a) => a.id != api.id).toList(),
      ),
    );
  }

  Future<void> _editEvent(
    BuildContext context,
    BoundedContext bc, {
    PublishedEventSpec? existing,
  }) async {
    final result = await showDialog<PublishedEventSpec>(
      context: context,
      builder: (_) => _PublishedEventDialog(
        catalog: catalog,
        bc: bc,
        existing: existing,
      ),
    );
    if (result == null) return;
    final events = List<PublishedEventSpec>.from(bc.publishedEvents);
    final idx = events.indexWhere((e) => e.id == result.id);
    if (idx >= 0) {
      events[idx] = result;
    } else {
      events.add(result);
    }
    await _replaceBc(bc.copyWith(publishedEvents: events));
  }

  Future<void> _deleteEvent(BoundedContext bc, PublishedEventSpec ev) async {
    await _replaceBc(
      bc.copyWith(
        publishedEvents: bc.publishedEvents
            .where((e) => e.id != ev.id)
            .toList(),
      ),
    );
  }

  Future<void> _replaceBc(BoundedContext updated) async {
    await onCatalogChanged(
      catalog.copyWith(
        boundedContexts: [
          for (final item in catalog.boundedContexts)
            if (item.id == updated.id) updated else item,
        ],
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final prism = SpecForgePrismScope.of(context);
    final isLight = prism.infoLevel.isLight;
    final isExpert = prism.infoLevel.isExpert;
    final canEdit = prism.canEdit;
    final filtered = catalog.boundedContexts.where(_matches).toList();
    final selected = filtered
            .where((bc) => bc.id == selectedBoundedContextId)
            .firstOrNull ??
        filtered.firstOrNull;

    if (catalog.domains.isEmpty) {
      return Center(
        key: const ValueKey('context-map-bc-empty-domains'),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 12,
            children: [
              Icon(Icons.domain_disabled_rounded, size: 42, color: colors.outline),
              Text(
                'Aucun domaine applicatif défini dans ce workspace.',
                style: theme.textTheme.titleSmall,
              ),
              if (onManageDomains != null && canEdit)
                FilledButton.icon(
                  onPressed: onManageDomains,
                  icon: const Icon(Icons.domain_rounded, size: 18),
                  label: const Text('Gérer les domaines applicatifs'),
                ),
            ],
          ),
        ),
      );
    }

    return LayoutBuilder(
      key: const ValueKey('context-map-bounded-contexts-tab'),
      builder: (context, constraints) {
        const dividerWidth = SpecSplitHandle.width;
        final availableWidth =
            (constraints.maxWidth - dividerWidth).clamp(0.0, double.infinity);
        final double minMasterWidth;
        final double maxMasterWidth;
        if (availableWidth <= _minMasterWidth + _minDetailWidth) {
          minMasterWidth = availableWidth * 0.22;
          maxMasterWidth = availableWidth * 0.65;
        } else {
          minMasterWidth = _minMasterWidth;
          maxMasterWidth = availableWidth - _minDetailWidth;
        }
        final defaultWidth = availableWidth >= 720
            ? _defaultMasterWidth
            : (availableWidth * 0.36).clamp(
                minMasterWidth,
                _defaultMasterWidth,
              );
        final storedWidth =
            widget.controller?.panelWidth(
              SpecForgeController.boundedContextsMasterPanelKey,
            ) ??
            _localMasterWidth;
        final listWidth = (storedWidth ?? defaultWidth)
            .clamp(minMasterWidth, maxMasterWidth)
            .toDouble();

        return Row(
          key: _masterSplitKey,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              key: const ValueKey('bounded-contexts-master-pane'),
              width: listWidth,
              child: Container(
            color: colors.surfaceContainerLow.withValues(alpha: 0.55),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 8, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Bounded Contexts (${filtered.length})',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (canEdit)
                        IconButton(
                          key: const ValueKey('bounded-context-add-btn'),
                          tooltip: 'Nouveau Bounded Context',
                          onPressed: () => _editBoundedContext(context),
                          icon: const Icon(Icons.add_rounded),
                        ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: filtered.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(
                              canEdit
                                  ? 'Aucun Bounded Context.\nAjoutez-en un ou cliquez sur « Synchroniser ».'
                                  : 'Aucun Bounded Context.',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.all(8),
                          itemCount: filtered.length,
                          itemBuilder: (context, index) {
                            final bc = filtered[index];
                            final isSelected = selected?.id == bc.id;
                            final accent = strategicTypeColor(
                              bc.strategicType,
                              colors,
                            );
                            final domain = catalog.domains
                                .where((d) => d.id == bc.domainId)
                                .firstOrNull;
                            final bcMod = catalog.reverseSpecModeration
                                .entryFor(
                                  ReverseSpecArtifactKind.boundedContext,
                                  bc.id,
                                );
                            final nestedPendingCount =
                                ContextMapModerationTracker.pendingCountForBoundedContext(
                                  catalog.reverseSpecModeration,
                                  bc,
                                );
                            final bcModStyle = moderationCardDecoration(
                              bcMod,
                              colors,
                            );
                            final hasPendingMod = nestedPendingCount > 0;
                            final pendingBorder =
                                bcModStyle.cardBorder ??
                                (hasPendingMod
                                    ? Colors.amber.withValues(alpha: 0.65)
                                    : null);
                            final bcFocusItem = ContextMapFocusItem(
                              kind: ContextMapFocusKind.boundedContext,
                              id: bc.id,
                              label: bc.name,
                              subtitle: bc.code,
                            );
                            final isBcFocused = widget.focusedKeys.contains(
                              bcFocusItem.focusKey,
                            );
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Material(
                                color: isSelected
                                    ? colors.secondaryContainer
                                    : (isBcFocused
                                          ? colors.primaryContainer.withValues(
                                              alpha: 0.25,
                                            )
                                          : (bcModStyle.cardBg ??
                                                colors.surface)),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  side: BorderSide(
                                    color: isBcFocused
                                        ? colors.primary
                                        : (isSelected
                                              ? accent
                                              : (pendingBorder ??
                                                    colors.outlineVariant)),
                                    width: isBcFocused
                                        ? 1.8
                                        : (isSelected
                                              ? 1.5
                                              : (pendingBorder != null
                                                    ? 1.5
                                                    : 1)),
                                  ),
                                ),
                                child: InkWell(
                                  key: ValueKey('bc-list-item-${bc.id}'),
                                  borderRadius: BorderRadius.circular(10),
                                  onTap: () {
                                    onSelectBoundedContext(bc.id);
                                    widget.onToggleFocusItem?.call(bcFocusItem);
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.all(10),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      spacing: 4,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                bc.name,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: theme
                                                    .textTheme
                                                    .titleSmall
                                                    ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                              ),
                                            ),
                                            if (widget.onToggleFocusItem !=
                                                null)
                                              ContextMapFocusToggleButton(
                                                item: bcFocusItem,
                                                isFocused: isBcFocused,
                                                onToggle: () =>
                                                    widget.onToggleFocusItem!(
                                                      bcFocusItem,
                                                    ),
                                              ),
                                            if (hasPendingMod) ...[
                                              const SizedBox(width: 4),
                                              Tooltip(
                                                message:
                                                    '$nestedPendingCount élément(s) à valider sur ce Bounded Context',
                                                child: Container(
                                                  key: ValueKey(
                                                    'bc-list-pending-${bc.id}',
                                                  ),
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 5,
                                                        vertical: 2,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color:
                                                        theme.brightness ==
                                                            Brightness.dark
                                                        ? const Color(
                                                            0xFF4A3208,
                                                          )
                                                        : const Color(
                                                            0xFFFFF3CD,
                                                          ),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          6,
                                                        ),
                                                  ),
                                                  child: Text(
                                                    '$nestedPendingCount à valider',
                                                    style: theme
                                                        .textTheme
                                                        .labelSmall
                                                        ?.copyWith(
                                                          fontSize: 10,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          color:
                                                              theme.brightness ==
                                                                  Brightness
                                                                      .dark
                                                              ? const Color(
                                                                  0xFFFFD54F,
                                                                )
                                                              : const Color(
                                                                  0xFF8A5300,
                                                                ),
                                                        ),
                                                  ),
                                                ),
                                              ),
                                            ],
                                            const SizedBox(width: 4),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 6,
                                                    vertical: 2,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: accent.withValues(
                                                  alpha: 0.14,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                              child: Text(
                                                bc.strategicType.label,
                                                style: theme
                                                    .textTheme
                                                    .labelSmall
                                                    ?.copyWith(
                                                      color: accent,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        Text(
                                          '${domain?.name ?? bc.domainId}'
                                          '${bc.ownerTeam.isEmpty ? '' : ' · ${bc.ownerTeam}'}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                                color: colors.onSurfaceVariant,
                                              ),
                                        ),
                                        if (isExpert)
                                          Text(
                                            '${bc.code} · id:${bc.id}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                                  fontFamily: 'monospace',
                                                  fontSize: 10,
                                                  color:
                                                      colors.onSurfaceVariant,
                                                ),
                                          ),
                                        if (!isLight)
                                          Text(
                                            '${bc.exposedApis.length} API · '
                                            '${bc.publishedEvents.length} Event(s) · '
                                            '${bc.systemIds.length} App.',
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                                  color:
                                                      colors.onSurfaceVariant,
                                                ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                          ),
                        ),
                ],
              ),
            ),
          ),
          SpecSplitHandle(
            key: const ValueKey('bounded-contexts-master-split-handle'),
            onDoubleTap: () => setState(() {
              _localMasterWidth = null;
              final ctrl = widget.controller;
              if (ctrl != null) {
                unawaited(
                        ctrl.clearPanelWidth(
                          SpecForgeController.boundedContextsMasterPanelKey,
                        ),
                );
              }
            }),
            onHorizontalDragDown: (details) {
              final box =
                        _masterSplitKey.currentContext?.findRenderObject()
                            as RenderBox?;
              if (box != null) {
                final localX = box.globalToLocal(details.globalPosition).dx;
                _masterDragOffset = (localX - listWidth).clamp(
                        0.0,
                        SpecSplitHandle.width,
                );
              } else {
                _masterDragOffset = SpecSplitHandle.width / 2;
              }
            },
            onHorizontalDragUpdate: (details) {
              final box =
                        _masterSplitKey.currentContext?.findRenderObject()
                            as RenderBox?;
              if (box == null || availableWidth <= 0) return;
              final localX = box.globalToLocal(details.globalPosition).dx;
              final nextWidth = (localX - _masterDragOffset)
                        .clamp(minMasterWidth, maxMasterWidth)
                        .toDouble();
              setState(() {
                _localMasterWidth = nextWidth;
                widget.controller?.setPanelWidth(
                        SpecForgeController.boundedContextsMasterPanelKey,
                        nextWidth,
                );
              });
            },
            onHorizontalDragEnd: (_) {
              final ctrl = widget.controller;
              if (ctrl != null) {
                unawaited(ctrl.persistPanelWidths());
              }
            },
          ),
          Expanded(
            child: selected == null
                ? Center(
                          child: Text(
                            canEdit
                                ? 'Sélectionnez ou créez un Bounded Context.'
                                : 'Sélectionnez un Bounded Context.',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                    ),
                        )
                : _buildDetail(context, selected),
          ),
        ],
      );
      },
    );
  }

  Widget _buildDetail(BuildContext context, BoundedContext bc) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final accent = strategicTypeColor(bc.strategicType, colors);
    final domain = catalog.domains
        .where((d) => d.id == bc.domainId)
        .firstOrNull;
    final relations = catalog.contextMapRelations
        .where(
          (r) =>
              r.upstreamContextId == bc.id || r.downstreamContextId == bc.id,
        )
        .toList();
    final dependencies = catalog.contextDependencies
        .where((d) => d.sourceContextId == bc.id || d.targetContextId == bc.id)
        .toList();

    return PrismCardExpertScope(
      toggleKey: ValueKey('prism-card-expert-bc-${bc.id}'),
      builder: (cardCtx, expertToggle, isLocalExpert) {
        final cardPrism = SpecForgePrismScope.of(cardCtx);
        final cardIsLight = cardPrism.infoLevel.isLight;
        final cardIsExpert = cardPrism.infoLevel.isExpert;
        final cardRoleExpert = cardPrism.roleLevel.isExpert;
        final cardCanEdit = cardPrism.canEdit;
        final showTechCodes =
            !cardIsLight &&
            (isLocalExpert ||
                cardIsExpert ||
                SpecForgePageVisibilityScope.isNotionVisible(
                  cardCtx,
                  descriptor: SpecForgePageVisibilityCatalog.contextMapWizard,
                  notionId: ContextMapWizardNotions.technicalCodesAndIds,
                ));
        final showApisAndEvents =
            isLocalExpert ||
            cardIsExpert ||
            SpecForgePageVisibilityScope.isNotionVisible(
              cardCtx,
              descriptor: SpecForgePageVisibilityCatalog.contextMapWizard,
              notionId: ContextMapWizardNotions.bcApisAndEvents,
            );
        final showRelationsSummary =
            !cardIsLight &&
            (isLocalExpert ||
                cardIsExpert ||
                SpecForgePageVisibilityScope.isNotionVisible(
                  cardCtx,
                  descriptor: SpecForgePageVisibilityCatalog.contextMapWizard,
                  notionId: ContextMapWizardNotions.bcRelationsSummary,
                ));

        return SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              // En-tête fiche Bounded Context
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 6,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              bc.name,
                              style: theme.textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Chip(
                              visualDensity: VisualDensity.compact,
                              backgroundColor: accent.withValues(alpha: 0.14),
                              label: Text(
                                bc.strategicType.label,
                                style: TextStyle(
                                  color: accent,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            if (!cardIsLight || bc.ownerTeam.isNotEmpty)
                              Chip(
                                visualDensity: VisualDensity.compact,
                                backgroundColor:
                                    (cardRoleExpert || cardIsExpert) &&
                                        bc.ownerTeam.isEmpty
                                    ? colors.errorContainer.withValues(
                                        alpha: 0.65,
                                      )
                                    : null,
                                avatar: const Icon(
                                  Icons.groups_outlined,
                                  size: 16,
                                ),
                                label: Text(
                                  bc.ownerTeam.isEmpty
                                      ? 'Owner Team non assignée'
                                      : 'Owner Team : ${bc.ownerTeam}',
                                ),
                              ),
                            ReverseSpecModerationBadge(
                              entry: catalog.reverseSpecModeration.entryFor(
                                ReverseSpecArtifactKind.boundedContext,
                                bc.id,
                              ),
                              showQuickApprove: cardCanEdit,
                              onModerate: cardCanEdit
                                  ? (status, {reviewerNote}) async {
                                      final nextReg = catalog
                                          .reverseSpecModeration
                                          .withStatus(
                                            kind: ReverseSpecArtifactKind
                                                .boundedContext,
                                            artifactId: bc.id,
                                            status: status,
                                            reviewerNote: reviewerNote,
                                          );
                                      await onCatalogChanged(
                                        catalog.copyWith(
                                          reverseSpecModeration: nextReg,
                                        ),
                                      );
                                    }
                                  : null,
                            ),
                          ],
                        ),
                        Text(
                          showTechCodes
                              ? 'Code : ${bc.code} · Domaine applicatif : ${domain?.name ?? bc.domainId}'
                              : 'Domaine applicatif : ${domain?.name ?? bc.domainId}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        if (cardIsExpert)
                          Text(
                            'id: ${bc.id} · domainId: ${bc.domainId} · ${bc.capabilityIds.length} capability(s) · ${bc.systemIds.length} applicatif(s)',
                            key: ValueKey('bc-expert-meta-${bc.id}'),
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontFamily: 'monospace',
                              fontSize: 10,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        if (bc.description.trim().isNotEmpty)
                          Text(
                            bc.description,
                            style: theme.textTheme.bodyMedium,
                          ),
                        if (!cardIsLight &&
                            bc.ubiquitousLanguageSummary.trim().isNotEmpty)
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: colors.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              spacing: 8,
                              children: [
                                Icon(
                                  Icons.menu_book_outlined,
                                  size: 16,
                                  color: colors.primary,
                                ),
                                Expanded(
                                  child: Text(
                                    'Langage ubiquitaire : ${bc.ubiquitousLanguageSummary}',
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      expertToggle,
                      if (widget.onOpenInPlan != null) ...[
                        const SizedBox(width: 6),
                        Tooltip(
                          message: 'Voir dans le Plan interactif du SI',
                          child: OutlinedButton.icon(
                            key: ValueKey('bc-open-plan-btn-${bc.id}'),
                            onPressed: () => widget.onOpenInPlan!(
                              domainId: bc.domainId,
                              boundedContextId: bc.id,
                            ),
                            icon: const Icon(Icons.layers_outlined, size: 16),
                            label: const Text('Plan SI'),
                          ),
                        ),
                      ],
                      if (cardCanEdit) ...[
                        const SizedBox(width: 6),
                        OutlinedButton.icon(
                          key: const ValueKey('bc-detail-edit-btn'),
                          onPressed: () =>
                              _editBoundedContext(context, existing: bc),
                          icon: const Icon(Icons.edit_outlined, size: 16),
                          label: const Text('Modifier'),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          tooltip: 'Supprimer ce Bounded Context',
                          onPressed: () => _deleteBoundedContext(context, bc),
                          icon: Icon(Icons.delete_outline, color: colors.error),
                        ),
                      ],
                    ],
                  ),
                ],
              ),

              // Applicatifs & Capabilities rattachés
              _sectionCard(
                context,
                title: 'Applicatifs / Microservices (${bc.systemIds.length})',
                icon: Icons.apps_rounded,
                action: onOpenSystemsServices == null
                    ? null
                    : TextButton.icon(
                        onPressed: () => onOpenSystemsServices!(bc.domainId),
                        icon: const Icon(Icons.open_in_new, size: 15),
                        label: const Text('Ouvrir Applicatifs'),
                      ),
                child: bc.systemIds.isEmpty
                    ? Text(
                        cardCanEdit
                            ? 'Aucun applicatif rattaché. Modifiez ce Bounded Context pour associer ses services.'
                            : 'Aucun applicatif rattaché.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      )
                    : Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          for (final sysId in bc.systemIds)
                            Chip(
                              avatar: const Icon(Icons.dns_outlined, size: 15),
                              label: Text(
                                () {
                                  final s = catalog.serviceById(sysId);
                                  if (s == null) return sysId;
                                  if (cardIsLight) return s.name;
                                  if (cardIsExpert) {
                                    return '${s.name} (${s.kind.shortLabel} · ${s.serviceCode})';
                                  }
                                  return '${s.name} (${s.kind.shortLabel})';
                                }(),
                              ),
                            ),
                        ],
                      ),
              ),

              // API exposées
              if (showApisAndEvents)
                _sectionCard(
                  context,
                  title: 'API exposées (${bc.exposedApis.length})',
                  icon: Icons.api_rounded,
                  action: cardCanEdit
                      ? FilledButton.tonalIcon(
                          key: const ValueKey('bc-add-api-btn'),
                          onPressed: () => _editApi(context, bc),
                          icon: const Icon(Icons.add_rounded, size: 16),
                          label: const Text('Ajouter une API'),
                        )
                      : null,
                  child: bc.exposedApis.isEmpty
                      ? Text(
                          'Aucune API exposée déclarée.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        )
                      : Column(
                          spacing: 8,
                          children: [
                            for (final api in bc.exposedApis)
                              Builder(
                                builder: (context) {
                                  final apiModEntry = catalog
                                      .reverseSpecModeration
                                      .entryFor(
                                        ReverseSpecArtifactKind.exposedApi,
                                        api.id,
                                      );
                                  final apiModStyle = moderationCardDecoration(
                                    apiModEntry,
                                    colors,
                                  );
                                  final tile = ListTile(
                                    dense: true,
                                    contentPadding: apiModStyle.cardBg != null
                                        ? const EdgeInsets.symmetric(
                                            horizontal: 8,
                                          )
                                        : EdgeInsets.zero,
                                    leading: Chip(
                                      visualDensity: VisualDensity.compact,
                                      label: Text(api.protocol),
                                    ),
                                    title: Wrap(
                                      spacing: 8,
                                      runSpacing: 4,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Text(
                                          api.name,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        if (apiModEntry != null)
                                          ReverseSpecModerationBadge(
                                            entry: apiModEntry,
                                            compact: true,
                                            showQuickApprove: cardCanEdit,
                                            onModerate: cardCanEdit
                                                ? (
                                                    status, {
                                                    reviewerNote,
                                                  }) async {
                                                    final nextReg = catalog
                                                        .reverseSpecModeration
                                                        .withStatus(
                                                          kind:
                                                              ReverseSpecArtifactKind
                                                                  .exposedApi,
                                                          artifactId: api.id,
                                                          status: status,
                                                          reviewerNote:
                                                              reviewerNote,
                                                        );
                                                    await onCatalogChanged(
                                                      catalog.copyWith(
                                                        reverseSpecModeration:
                                                            nextReg,
                                                      ),
                                                    );
                                                  }
                                                : null,
                                          ),
                                      ],
                                    ),
                                    subtitle: cardIsLight
                                        ? null
                                        : Text(
                                            [
                                              if (cardIsExpert) 'id: ${api.id}',
                                              if (api.endpoint.isNotEmpty)
                                                api.endpoint,
                                              if (api.sla.isNotEmpty)
                                                'SLA: ${api.sla}',
                                              if (api.description.isNotEmpty)
                                                api.description,
                                            ].join(' · '),
                                          ),
                                    trailing: () {
                                      final linkWidget = _buildApiDesignLink(
                                        context,
                                        bc,
                                        api,
                                      );
                                      if (linkWidget == null && !cardCanEdit) {
                                        return null;
                                      }
                                      return Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          ?linkWidget,
                                          if (linkWidget != null && cardCanEdit)
                                            const SizedBox(width: 4),
                                          if (cardCanEdit) ...[
                                            IconButton(
                                              icon: const Icon(
                                                Icons.edit_outlined,
                                                size: 17,
                                              ),
                                              onPressed: () => _editApi(
                                                context,
                                                bc,
                                                existing: api,
                                              ),
                                            ),
                                            IconButton(
                                              icon: const Icon(
                                                Icons.delete_outline,
                                                size: 17,
                                              ),
                                              onPressed: () =>
                                                  _deleteApi(bc, api),
                                            ),
                                          ],
                                        ],
                                      );
                                    }(),
                                  );
                                  if (apiModStyle.cardBg == null &&
                                      apiModStyle.cardBorder == null) {
                                    return tile;
                                  }
                                  return Container(
                                    decoration: BoxDecoration(
                                      color: apiModStyle.cardBg,
                                      borderRadius: BorderRadius.circular(10),
                                      border: apiModStyle.cardBorder != null
                                          ? Border.all(
                                              color: apiModStyle.cardBorder!,
                                              width: apiModStyle.borderWidth,
                                            )
                                          : null,
                                    ),
                                    child: tile,
                                  );
                                },
                              ),
                          ],
                        ),
                ),

              // Events publiés
              if (showApisAndEvents)
                _sectionCard(
                  context,
                  title: 'Events publiés (${bc.publishedEvents.length})',
                  icon: Icons.bolt_rounded,
                  action: cardCanEdit
                      ? FilledButton.tonalIcon(
                          key: const ValueKey('bc-add-event-btn'),
                          onPressed: () => _editEvent(context, bc),
                          icon: const Icon(Icons.add_rounded, size: 16),
                          label: const Text('Ajouter un Event'),
                        )
                      : null,
                  child: bc.publishedEvents.isEmpty
                      ? Text(
                          'Aucun événement publié déclaré.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        )
                      : Column(
                          spacing: 8,
                          children: [
                            for (final ev in bc.publishedEvents)
                              Builder(
                                builder: (context) {
                                  final evModEntry = catalog
                                      .reverseSpecModeration
                                      .entryFor(
                                        ReverseSpecArtifactKind.publishedEvent,
                                        ev.id,
                                      );
                                  final evModStyle = moderationCardDecoration(
                                    evModEntry,
                                    colors,
                                  );
                                  final tile = ListTile(
                                    dense: true,
                                    contentPadding: evModStyle.cardBg != null
                                        ? const EdgeInsets.symmetric(
                                            horizontal: 8,
                                          )
                                        : EdgeInsets.zero,
                                    leading: Icon(
                                      Icons.campaign_outlined,
                                      color: Colors.deepOrange.shade700,
                                    ),
                                    title: Wrap(
                                      spacing: 8,
                                      runSpacing: 4,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Text(
                                          ev.name,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        if (evModEntry != null)
                                          ReverseSpecModerationBadge(
                                            entry: evModEntry,
                                            compact: true,
                                            showQuickApprove: cardCanEdit,
                                            onModerate: cardCanEdit
                                                ? (
                                                    status, {
                                                    reviewerNote,
                                                  }) async {
                                                    final nextReg = catalog
                                                        .reverseSpecModeration
                                                        .withStatus(
                                                          kind:
                                                              ReverseSpecArtifactKind
                                                                  .publishedEvent,
                                                          artifactId: ev.id,
                                                          status: status,
                                                          reviewerNote:
                                                              reviewerNote,
                                                        );
                                                    await onCatalogChanged(
                                                      catalog.copyWith(
                                                        reverseSpecModeration:
                                                            nextReg,
                                                      ),
                                                    );
                                                  }
                                                : null,
                                          ),
                                      ],
                                    ),
                                    subtitle: cardIsLight
                                        ? null
                                        : Text(
                                            [
                                              if (cardIsExpert) 'id: ${ev.id}',
                                              if (ev.channel.isNotEmpty)
                                                'Canal: ${ev.channel}',
                                              if (ev.payloadSummary.isNotEmpty)
                                                'Payload: ${ev.payloadSummary.join(', ')}',
                                              if (ev.description.isNotEmpty)
                                                ev.description,
                                            ].join(' · '),
                                          ),
                                    trailing: () {
                                      final linkWidget = _buildEventDesignLink(
                                        context,
                                        bc,
                                        ev,
                                      );
                                      if (linkWidget == null && !cardCanEdit) {
                                        return null;
                                      }
                                      return Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          ?linkWidget,
                                          if (linkWidget != null && cardCanEdit)
                                            const SizedBox(width: 4),
                                          if (cardCanEdit) ...[
                                            IconButton(
                                              icon: const Icon(
                                                Icons.edit_outlined,
                                                size: 17,
                                              ),
                                              onPressed: () => _editEvent(
                                                context,
                                                bc,
                                                existing: ev,
                                              ),
                                            ),
                                            IconButton(
                                              icon: const Icon(
                                                Icons.delete_outline,
                                                size: 17,
                                              ),
                                              onPressed: () =>
                                                  _deleteEvent(bc, ev),
                                            ),
                                          ],
                                        ],
                                      );
                                    }(),
                                  );
                                  if (evModStyle.cardBg == null &&
                                      evModStyle.cardBorder == null) {
                                    return tile;
                                  }
                                  return Container(
                                    decoration: BoxDecoration(
                                      color: evModStyle.cardBg,
                                      borderRadius: BorderRadius.circular(10),
                                      border: evModStyle.cardBorder != null
                                          ? Border.all(
                                              color: evModStyle.cardBorder!,
                                              width: evModStyle.borderWidth,
                                            )
                                          : null,
                                    ),
                                    child: tile,
                                  );
                                },
                              ),
                          ],
                        ),
                ),

              // Relations DDD & Dépendances résumées
              if (showRelationsSummary)
                _sectionCard(
                  context,
                  title:
                      'Relations DDD (${relations.length}) & Dépendances (${dependencies.length})',
                  icon: Icons.hub_outlined,
                  action: onOpenContextMapTab == null
                      ? null
                      : TextButton.icon(
                          onPressed: onOpenContextMapTab,
                          icon: const Icon(
                            Icons.account_tree_outlined,
                            size: 16,
                          ),
                          label: const Text('Voir dans le Context Map'),
                        ),
                  child: (relations.isEmpty && dependencies.isEmpty)
                      ? Text(
                          'Aucune relation DDD ou dépendance connectée à ce Bounded Context.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 6,
                          children: [
                            for (final rel in relations)
                              Text(
                                '• [DDD ${rel.relationType.shortCode}] '
                                '${catalog.boundedContextById(rel.upstreamContextId)?.name ?? rel.upstreamContextId} '
                                '${rel.relationType.isSymmetric ? '↔' : '→'} '
                                '${catalog.boundedContextById(rel.downstreamContextId)?.name ?? rel.downstreamContextId} '
                                '(${rel.dependencyMode.shortLabel})',
                                style: theme.textTheme.bodySmall,
                              ),
                            for (final dep in dependencies)
                              Text(
                                '• [Dépendance ${dep.mode.shortLabel} · ${dep.criticality.label}] '
                                '${catalog.boundedContextById(dep.sourceContextId)?.name ?? dep.sourceContextId} → '
                                '${dep.targetSystemId != null ? (catalog.serviceById(dep.targetSystemId)?.name ?? dep.targetSystemId!) : (catalog.boundedContextById(dep.targetContextId)?.name ?? dep.targetContextId ?? '')}'
                                '${dep.contractOrEvent.isEmpty ? '' : ' (${dep.contractOrEvent})'}',
                                style: theme.textTheme.bodySmall,
                              ),
                          ],
                        ),
                ),

              // Décisions d'architecture (ADR) applicables
              if (widget.adrCatalog != null)
                Builder(
                  builder: (context) {
                    final adrs = widget.adrCatalog!.forBoundedContext(
                      bc.id,
                      serviceIds: bc.systemIds,
                    );
                    if (adrs.isEmpty) return const SizedBox.shrink();
                    return _sectionCard(
                      context,
                      title: 'Décisions d’architecture applicables (${adrs.length})',
                      icon: Icons.gavel_rounded,
                      child: Wrap(
                        key: ValueKey('bc-adrs-${bc.id}'),
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          for (final adr in adrs)
                            ActionChip(
                              key: ValueKey('bc-adr-chip-${bc.id}-${adr.id}'),
                              visualDensity: VisualDensity.compact,
                              avatar: Icon(
                                Icons.gavel_rounded,
                                size: 14,
                                color: colors.tertiary,
                              ),
                              label: Text(
                                '${adr.code} · ${adr.title} (${adr.status.label})',
                              ),
                              tooltip: adr.decision.isNotEmpty
                                  ? adr.decision
                                  : adr.title,
                              onPressed: widget.onOpenAdr == null
                                  ? null
                                  : () => widget.onOpenAdr!(adr.id),
                            ),
                        ],
                      ),
                    );
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  String _domainName(String domainId) =>
      catalog.domains
          .where((d) => d.id == domainId)
          .map((d) => d.name)
          .firstOrNull ??
      domainId;

  List<_DesignPageTarget> _fallbackTargetsForBc(
    BoundedContext bc, {
    String? preferredDomainId,
  }) {
    final backendServices = <Microservice>[
      for (final sysId in bc.systemIds)
        if (catalog.serviceById(sysId) case final s?
            when s.kind.isBackend &&
                (preferredDomainId == null || s.domainId == preferredDomainId))
          s,
    ];
    if (backendServices.isNotEmpty) {
      return [
        for (final s in backendServices)
          _DesignPageTarget(
            domainId: s.domainId,
            serviceId: s.id,
            serviceName: s.name,
            domainName: _domainName(s.domainId),
          ),
      ];
    }
    final targetDomainId = preferredDomainId ?? bc.domainId;
    final domain = catalog.domains
        .where((d) => d.id == targetDomainId)
        .firstOrNull;
    if (domain != null) {
      return [
        _DesignPageTarget(
          domainId: domain.id,
          domainName: domain.name,
        ),
      ];
    }
    return const <_DesignPageTarget>[];
  }

  List<_DesignPageTarget> _resolveTargetsForApi(
    BoundedContext bc,
    ExposedApiSpec api,
  ) {
    final ownerSvc = catalog.serviceById(api.ownerServiceId);
    if (ownerSvc != null) {
      return [
        _DesignPageTarget(
          domainId: ownerSvc.domainId,
          serviceId: ownerSvc.kind.isBackend ? ownerSvc.id : null,
          serviceName: ownerSvc.name,
          domainName: _domainName(ownerSvc.domainId),
        ),
      ];
    }
    final linkedId = api.linkedInboundEndpointName?.trim();
    if (linkedId != null && linkedId.isNotEmpty) {
      final orderedDomains = [
        ...catalog.domains.where((d) => d.id == bc.domainId),
        ...catalog.domains.where((d) => d.id != bc.domainId),
      ];
      for (final domain in orderedDomains) {
        final inbound = domain.inboundEndpoints;
        final ep = inbound?.endpointById(linkedId);
        if (ep != null) {
          final svc = catalog.serviceById(inbound!.detailsFor(ep.id).serviceId);
          if (svc != null) {
            return [
              _DesignPageTarget(
                domainId: svc.domainId,
                serviceId: svc.kind.isBackend ? svc.id : null,
                serviceName: svc.name,
                domainName: _domainName(svc.domainId),
              ),
            ];
          }
          return _fallbackTargetsForBc(bc, preferredDomainId: domain.id);
        }
      }
    }
    return _fallbackTargetsForBc(bc);
  }

  ({bool isInbound, List<_DesignPageTarget> targets}) _resolveTargetsForEvent(
    BoundedContext bc,
    PublishedEventSpec ev,
  ) {
    final sourceRef = ev.linkedSourceRef?.trim();
    var isInbound = false;
    String? refDomainId;
    String? refEntryId;
    if (sourceRef != null && sourceRef.isNotEmpty) {
      final parts = sourceRef.split(':');
      if (parts.length >= 3) {
        final kind = parts[0];
        final domId = parts[1];
        final entryId = parts.sublist(2).join(':');
        if (catalog.domains.any((d) => d.id == domId)) {
          if (kind == 'inbound') {
            isInbound = true;
            refDomainId = domId;
            refEntryId = entryId;
          } else if (kind == 'outbound') {
            refDomainId = domId;
            refEntryId = entryId;
          }
        }
      }
    }

    final ownerSvc = catalog.serviceById(ev.ownerServiceId);
    if (ownerSvc != null) {
      return (
        isInbound: isInbound,
        targets: [
          _DesignPageTarget(
            domainId: ownerSvc.domainId,
            serviceId: ownerSvc.kind.isBackend ? ownerSvc.id : null,
            serviceName: ownerSvc.name,
            domainName: _domainName(ownerSvc.domainId),
          ),
        ],
      );
    }

    if (refDomainId != null && refEntryId != null) {
      final domain = catalog.domains
          .where((d) => d.id == refDomainId)
          .firstOrNull;
      if (domain != null) {
        String? refServiceId;
        if (isInbound) {
          final inbound = domain.inboundEndpoints;
          if (inbound?.endpointById(refEntryId) != null) {
            refServiceId = inbound!.detailsFor(refEntryId).serviceId;
          }
        } else {
          final outbound = domain.outboundMappings;
          if (outbound?.callById(refEntryId) != null) {
            refServiceId = outbound!.detailsFor(refEntryId).serviceId;
          }
        }
        final svc = catalog.serviceById(refServiceId);
        if (svc != null) {
          return (
            isInbound: isInbound,
            targets: [
              _DesignPageTarget(
                domainId: svc.domainId,
                serviceId: svc.kind.isBackend ? svc.id : null,
                serviceName: svc.name,
                domainName: _domainName(svc.domainId),
              ),
            ],
          );
        }
        return (
          isInbound: isInbound,
          targets: _fallbackTargetsForBc(bc, preferredDomainId: domain.id),
        );
      }
    }

    return (isInbound: isInbound, targets: _fallbackTargetsForBc(bc));
  }

  static String _protocolFilterForApi(ExposedApiSpec api) {
    final proto = api.protocol.trim().toLowerCase();
    if (proto == 'rest' || proto == 'http' || proto == 'https') {
      return 'rest';
    }
    if (proto.contains('graphql') || proto == 'gql') {
      return 'graphql';
    }
    if (proto.contains('async') ||
        proto.contains('kafka') ||
        proto.contains('pubsub') ||
        proto.contains('pub/sub') ||
        proto.contains('amqp') ||
        proto.contains('rabbit') ||
        proto.contains('mqtt') ||
        proto.contains('nats') ||
        proto == 'event') {
      return 'asyncapi';
    }
    return 'all';
  }

  static List<String> _apiSearchCandidates(
    ExposedApiSpec api, {
    String? linkedEndpointPath,
  }) {
    final candidates = <String>[];
    final seen = <String>{};
    void addCandidate(String? raw) {
      final cleaned = raw?.trim();
      if (cleaned == null || cleaned.length < 2) return;
      final key = cleaned.toLowerCase();
      if (seen.add(key)) candidates.add(cleaned);
    }

    addCandidate(linkedEndpointPath);

    final rawEndpoint = api.endpoint.trim();
    if (rawEndpoint.isNotEmpty) {
      final specificSuffixes = <String>[];
      final prefixes = <String>[];
      final fallbackSegments = <String>[];

      for (final part in rawEndpoint.split(RegExp(r'[,;\n]+'))) {
        final route = part
            .trim()
            .replaceFirst(_httpMethodPrefixRegex, '')
            .trim();
        if (route.isEmpty) continue;
        final hasPatternChars = route.contains(RegExp(r'[*|:{]'));
        if (!hasPatternChars) {
          addCandidate(route);
        } else {
          final beforeAlt = route.split('|').first.trim();
          final withoutWildcard = beforeAlt.replaceAll('*', '').trim();
          final paramIdx = withoutWildcard.indexOf(RegExp(r'[:{]'));
          if (paramIdx >= 0) {
            final prefix = withoutWildcard
                .substring(0, paramIdx)
                .replaceAll(RegExp(r'/+$'), '')
                .trim();
            if (prefix.length >= 3 &&
                !_genericSegmentRegex.hasMatch(
                  prefix.replaceAll('/', ''),
                )) {
              prefixes.add(prefix);
            }
            final segments = withoutWildcard
                .split('/')
                .where((s) => s.isNotEmpty)
                .toList();
            final lastParamSegIdx = segments.lastIndexWhere(
              (s) => s.startsWith(':') || s.startsWith('{'),
            );
            if (lastParamSegIdx >= 0 && lastParamSegIdx < segments.length - 1) {
              final tail = segments.sublist(lastParamSegIdx + 1).join('/');
              if (tail.length >= 3 && !_genericSegmentRegex.hasMatch(tail)) {
                specificSuffixes.add('/$tail');
              }
            }
          } else if (withoutWildcard.length >= 3) {
            prefixes.add(withoutWildcard.replaceAll(RegExp(r'/+$'), ''));
          }
        }
        for (final rawSeg in route.split(RegExp(r'[/|*?&\s]+'))) {
          final seg = rawSeg.trim();
          if (seg.length < 4 ||
              seg.startsWith(':') ||
              seg.startsWith('{') ||
              _genericSegmentRegex.hasMatch(seg)) {
            continue;
          }
          fallbackSegments.add(seg);
        }
      }

      for (final s in specificSuffixes) {
        addCandidate(s);
      }
      for (final p in prefixes) {
        addCandidate(p);
      }
      for (final seg in fallbackSegments) {
        addCandidate(seg);
      }
    }

    addCandidate(api.name);
    return candidates;
  }

  static List<String> _eventSearchCandidates(
    PublishedEventSpec ev, {
    String? linkedPath,
  }) {
    final candidates = <String>[];
    final seen = <String>{};
    void addCandidate(String? raw) {
      final cleaned = raw?.trim();
      if (cleaned == null || cleaned.length < 2) return;
      final key = cleaned.toLowerCase();
      if (seen.add(key)) candidates.add(cleaned);
    }

    addCandidate(linkedPath);
    addCandidate(ev.name);
    addCandidate(ev.channel);
    final channel = ev.channel.trim();
    if (channel.contains(RegExp(r'[*:{]'))) {
      final staticPrefix = channel
          .split(RegExp(r'[*:{]'))
          .first
          .replaceAll(RegExp(r'[./]+$'), '')
          .trim();
      if (staticPrefix.length >= 3) {
        addCandidate(staticPrefix);
      }
    }
    return candidates;
  }

  bool _inboundDocumentMatchesQuery({
    required FunctionalDomain domain,
    required String? serviceId,
    required String protocolFilter,
    required String query,
  }) {
    final doc = domain.inboundEndpoints;
    if (doc == null || doc.endpoints.isEmpty) return false;
    final q = query.trim().toLowerCase();
    for (final root in doc.roots) {
      final groupName = DomainInboundEndpoints.isEndpoint(root)
          ? null
          : root.name;
      final endpoints = DomainInboundEndpoints.isEndpoint(root)
          ? [root]
          : root.children.where(DomainInboundEndpoints.isEndpoint);
      for (final ep in endpoints) {
        final detail = doc.detailsFor(ep.id);
        if (!detail.matchesService(serviceId)) continue;
        final isAsync = DomainInboundEndpoints.isAsyncEndpoint(ep);
        final isGraphQl = DomainInboundEndpoints.isGraphQlEndpoint(ep);
        if (protocolFilter == 'rest' && (isAsync || isGraphQl)) continue;
        if (protocolFilter == 'asyncapi' && !isAsync) continue;
        if (protocolFilter == 'graphql' && !isGraphQl) continue;
        if (DomainInboundEndpoints.pathOf(ep).toLowerCase().contains(q) ||
            DomainInboundEndpoints.openApiPathOf(ep)
                .toLowerCase()
                .contains(q) ||
            (groupName ?? '').toLowerCase().contains(q) ||
            detail.title.toLowerCase().contains(q) ||
            detail.operationId.toLowerCase().contains(q) ||
            detail.messageName.toLowerCase().contains(q) ||
            detail.asyncProtocol.toLowerCase().contains(q) ||
            detail.tags.any((t) => t.toLowerCase().contains(q))) {
          return true;
        }
      }
    }
    return false;
  }

  bool _outboundDocumentMatchesQuery({
    required FunctionalDomain domain,
    required String? serviceId,
    required String protocolFilter,
    required String query,
  }) {
    final doc = domain.outboundMappings;
    if (doc == null || doc.calls.isEmpty) return false;
    final q = query.trim().toLowerCase();
    for (final root in doc.roots) {
      final groupName = DomainOutboundMappings.isCall(root) ? null : root.name;
      final calls = DomainOutboundMappings.isCall(root)
          ? [root]
          : root.children.where(DomainOutboundMappings.isCall);
      for (final call in calls) {
        final detail = doc.detailsFor(call.id);
        if (!detail.matchesService(serviceId)) continue;
        final isAsync = DomainOutboundMappings.isAsyncCall(call);
        final isGraphQl = DomainOutboundMappings.isGraphQlCall(call);
        if (protocolFilter == 'rest' && (isAsync || isGraphQl)) continue;
        if (protocolFilter == 'asyncapi' && !isAsync) continue;
        if (protocolFilter == 'graphql' && !isGraphQl) continue;
        final targetSvc = catalog.serviceById(detail.targetServiceId);
        if (DomainOutboundMappings.pathOf(call).toLowerCase().contains(q) ||
            (groupName ?? '').toLowerCase().contains(q) ||
            (targetSvc?.name ?? '').toLowerCase().contains(q) ||
            detail.title.toLowerCase().contains(q) ||
            detail.messageName.toLowerCase().contains(q) ||
            detail.asyncProtocol.toLowerCase().contains(q) ||
            detail.portSignature.toLowerCase().contains(q)) {
          return true;
        }
      }
    }
    return false;
  }

  ({String? searchQuery, String protocolFilter}) _resolveApiFilters(
    ExposedApiSpec api,
    _DesignPageTarget target,
  ) {
    final protocolFilter = _protocolFilterForApi(api);
    final domain = catalog.domains
        .where((d) => d.id == target.domainId)
        .firstOrNull;
    String? linkedPath;
    final linkedId = api.linkedInboundEndpointName?.trim();
    if (domain != null && linkedId != null && linkedId.isNotEmpty) {
      final ep = domain.inboundEndpoints?.endpointById(linkedId);
      if (ep != null) {
        linkedPath = DomainInboundEndpoints.openApiPathOf(ep);
      }
    }
    final candidates = _apiSearchCandidates(
      api,
      linkedEndpointPath: linkedPath,
    );
    if (domain != null &&
        (domain.inboundEndpoints?.endpoints.isNotEmpty ?? false)) {
      for (final candidate in candidates) {
        if (_inboundDocumentMatchesQuery(
          domain: domain,
          serviceId: target.serviceId,
          protocolFilter: protocolFilter,
          query: candidate,
        )) {
          return (searchQuery: candidate, protocolFilter: protocolFilter);
        }
      }
    }
    return (
      searchQuery: candidates.firstOrNull,
      protocolFilter: protocolFilter,
    );
  }

  ({String? searchQuery, String protocolFilter}) _resolveEventFilters(
    PublishedEventSpec ev,
    _DesignPageTarget target, {
    required bool isInbound,
  }) {
    const protocolFilter = 'asyncapi';
    final domain = catalog.domains
        .where((d) => d.id == target.domainId)
        .firstOrNull;
    String? linkedPath;
    final sourceRef = ev.linkedSourceRef?.trim();
    if (domain != null && sourceRef != null && sourceRef.isNotEmpty) {
      final parts = sourceRef.split(':');
      if (parts.length >= 3 && parts[1] == domain.id) {
        final entryId = parts.sublist(2).join(':');
        if (isInbound) {
          final ep = domain.inboundEndpoints?.endpointById(entryId);
          if (ep != null) linkedPath = DomainInboundEndpoints.pathOf(ep);
        } else {
          final call = domain.outboundMappings?.callById(entryId);
          if (call != null) linkedPath = DomainOutboundMappings.pathOf(call);
        }
      }
    }
    final candidates = _eventSearchCandidates(ev, linkedPath: linkedPath);
    if (domain != null) {
      final hasItems = isInbound
          ? (domain.inboundEndpoints?.endpoints.isNotEmpty ?? false)
          : (domain.outboundMappings?.calls.isNotEmpty ?? false);
      if (hasItems) {
        for (final candidate in candidates) {
          final matched = isInbound
              ? _inboundDocumentMatchesQuery(
                  domain: domain,
                  serviceId: target.serviceId,
                  protocolFilter: protocolFilter,
                  query: candidate,
                )
              : _outboundDocumentMatchesQuery(
                  domain: domain,
                  serviceId: target.serviceId,
                  protocolFilter: protocolFilter,
                  query: candidate,
                );
          if (matched) {
            return (searchQuery: candidate, protocolFilter: protocolFilter);
          }
        }
      }
    }
    final fallback = ev.channel.trim().isNotEmpty
        ? ev.channel.trim()
        : candidates.firstOrNull;
    return (searchQuery: fallback, protocolFilter: protocolFilter);
  }

  Widget? _buildApiDesignLink(
    BuildContext context,
    BoundedContext bc,
    ExposedApiSpec api,
  ) {
    final callback = onOpenInboundEntryPoints;
    if (callback == null) return null;
    final targets = _resolveTargetsForApi(bc, api);
    if (targets.isEmpty) return null;
    return _buildDesignPageLink(
      context,
      key: ValueKey('bc-api-inbound-link-${api.id}'),
      bc: bc,
      targets: targets,
      icon: Icons.hub_outlined,
      shortLabel: 'Points d’entrée',
      pageTitle: 'Points d’entrée entrants',
      onOpenTarget: (target) {
        final filters = _resolveApiFilters(api, target);
        callback(
          target.domainId,
          target.serviceId,
          searchQuery: filters.searchQuery,
          protocolFilter: filters.protocolFilter,
        );
      },
    );
  }

  Widget? _buildEventDesignLink(
    BuildContext context,
    BoundedContext bc,
    PublishedEventSpec ev,
  ) {
    final resolved = _resolveTargetsForEvent(bc, ev);
    final callback = resolved.isInbound
        ? onOpenInboundEntryPoints
        : onOpenOutboundMapping;
    if (callback == null || resolved.targets.isEmpty) return null;
    return _buildDesignPageLink(
      context,
      key: ValueKey(
        resolved.isInbound
            ? 'bc-event-inbound-link-${ev.id}'
            : 'bc-event-outbound-link-${ev.id}',
      ),
      bc: bc,
      targets: resolved.targets,
      icon: resolved.isInbound ? Icons.hub_outlined : Icons.map_outlined,
      shortLabel: resolved.isInbound ? 'Points d’entrée' : 'Mapping sortant',
      pageTitle: resolved.isInbound
          ? 'Points d’entrée entrants'
          : 'Mapping sortant',
      onOpenTarget: (target) {
        final filters = _resolveEventFilters(
          ev,
          target,
          isInbound: resolved.isInbound,
        );
        callback(
          target.domainId,
          target.serviceId,
          searchQuery: filters.searchQuery,
          protocolFilter: filters.protocolFilter,
        );
      },
    );
  }

  Widget _buildDesignPageLink(
    BuildContext context, {
    required Key key,
    required BoundedContext bc,
    required List<_DesignPageTarget> targets,
    required IconData icon,
    required String shortLabel,
    required String pageTitle,
    required ValueChanged<_DesignPageTarget> onOpenTarget,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final bgColor = colors.primaryContainer.withValues(alpha: 0.35);
    final borderColor = colors.primary.withValues(alpha: 0.35);

    if (targets.length == 1) {
      final target = targets.single;
      final chipText = target.serviceName != null
          ? '$shortLabel · ${target.serviceName}'
          : shortLabel;
      final tooltip = target.serviceName != null
          ? 'Ouvrir « $pageTitle » de ${target.serviceName} (${target.domainName})'
          : 'Ouvrir « $pageTitle » (${target.domainName})';
      return ActionChip(
        key: key,
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        avatar: Icon(icon, size: 14, color: colors.primary),
        backgroundColor: bgColor,
        side: BorderSide(color: borderColor),
        label: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 220),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            children: [
              Flexible(
                child: Text(
                  chipText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Icon(Icons.open_in_new, size: 12, color: colors.primary),
            ],
          ),
        ),
        labelStyle: theme.textTheme.labelSmall?.copyWith(
          color: colors.primary,
          fontWeight: FontWeight.w600,
        ),
        tooltip: tooltip,
        onPressed: () => onOpenTarget(target),
      );
    }

    final distinctDomainIds = {for (final t in targets) t.domainId};
    final hasBcDomain = catalog.domains.any((d) => d.id == bc.domainId);

    return PopupMenuButton<_DesignPageTarget>(
      key: key,
      tooltip: 'Ouvrir « $pageTitle » d’un applicatif associé',
      padding: EdgeInsets.zero,
      onSelected: onOpenTarget,
      itemBuilder: (menuCtx) => [
        for (final target in targets)
          PopupMenuItem<_DesignPageTarget>(
            key: ValueKey(
              'bc-design-link-option-${target.domainId}-${target.serviceId ?? 'global'}',
            ),
            value: target,
            child: Row(
              spacing: 8,
              children: [
                Icon(Icons.dns_outlined, size: 16, color: colors.primary),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        target.serviceName ?? target.domainName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (distinctDomainIds.length > 1)
                        Text(
                          target.domainName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                Icon(Icons.open_in_new, size: 14, color: colors.onSurfaceVariant),
              ],
            ),
          ),
        if (hasBcDomain) ...[
          const PopupMenuDivider(),
          PopupMenuItem<_DesignPageTarget>(
            key: ValueKey('bc-design-link-option-${bc.domainId}-global'),
            value: _DesignPageTarget(
              domainId: bc.domainId,
              domainName: _domainName(bc.domainId),
            ),
            child: Row(
              spacing: 8,
              children: [
                Icon(icon, size: 16, color: colors.onSurfaceVariant),
                Expanded(
                  child: Text(
                    'Domaine global (${_domainName(bc.domainId)})',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: borderColor),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            Icon(icon, size: 14, color: colors.primary),
            Text(
              '$shortLabel (${targets.length})',
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
            Icon(Icons.arrow_drop_down, size: 16, color: colors.primary),
          ],
        ),
      ),
    );
  }

  Widget _sectionCard(
    BuildContext context, {
    required String title,
    required IconData icon,
    required Widget child,
    Widget? action,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: colors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                ?action,
              ],
            ),
            child,
          ],
        ),
      ),
    );
  }
}

class _DesignPageTarget {
  const _DesignPageTarget({
    required this.domainId,
    required this.domainName,
    this.serviceId,
    this.serviceName,
  });

  final String domainId;
  final String domainName;
  final String? serviceId;
  final String? serviceName;
}

class _BoundedContextEditDialog extends StatefulWidget {
  const _BoundedContextEditDialog({
    required this.catalog,
    this.existing,
    this.initialDomainId,
  });

  final DomainCatalog catalog;
  final BoundedContext? existing;
  final String? initialDomainId;

  @override
  State<_BoundedContextEditDialog> createState() =>
      _BoundedContextEditDialogState();
}

class _BoundedContextEditDialogState extends State<_BoundedContextEditDialog> {
  final _formKey = GlobalKey<FormState>();
  late String _domainId;
  late final TextEditingController _nameCtrl;
  late final TextEditingController _codeCtrl;
  late final TextEditingController _ownerTeamCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _ubiqCtrl;
  late CapabilityStrategicType _strategicType;
  late Set<String> _systemIds;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    _domainId =
        ex?.domainId ??
        (widget.initialDomainId != null &&
                widget.catalog.domains.any(
                  (d) => d.id == widget.initialDomainId,
                )
            ? widget.initialDomainId!
            : widget.catalog.domains.first.id);
    _nameCtrl = TextEditingController(text: ex?.name ?? '');
    _codeCtrl = TextEditingController(text: ex?.code ?? '');
    _ownerTeamCtrl = TextEditingController(text: ex?.ownerTeam ?? '');
    _descCtrl = TextEditingController(text: ex?.description ?? '');
    _ubiqCtrl = TextEditingController(
      text: ex?.ubiquitousLanguageSummary ?? '',
    );
    _strategicType = ex?.strategicType ?? CapabilityStrategicType.core;
    _systemIds = <String>{...?ex?.systemIds};
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _codeCtrl.dispose();
    _ownerTeamCtrl.dispose();
    _descCtrl.dispose();
    _ubiqCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    final ex = widget.existing;
    final next = BoundedContext(
      id: ex?.id ?? 'bc_${shortid.generate()}',
      domainId: _domainId,
      code: _codeCtrl.text.trim(),
      name: _nameCtrl.text.trim(),
      description: _descCtrl.text.trim(),
      ownerTeam: _ownerTeamCtrl.text.trim(),
      strategicType: _strategicType,
      ubiquitousLanguageSummary: _ubiqCtrl.text.trim(),
      systemIds: _systemIds.toList(),
      capabilityIds: ex?.capabilityIds ?? const <String>[],
      exposedApis: ex?.exposedApis ?? const <ExposedApiSpec>[],
      publishedEvents: ex?.publishedEvents ?? const <PublishedEventSpec>[],
      canvasX: ex?.canvasX,
      canvasY: ex?.canvasY,
      isActive: ex?.isActive ?? true,
    );
    Navigator.of(context).pop(next);
  }

  @override
  Widget build(BuildContext context) {
    final domainServices = widget.catalog.microservices
        .where((s) => s.domainId == _domainId)
        .toList();
    return AlertDialog(
      title: Text(
        widget.existing == null
            ? 'Nouveau Bounded Context'
            : 'Modifier le Bounded Context',
      ),
      content: SizedBox(
        width: 540,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                DropdownButtonFormField<String>(
                  key: const ValueKey('bc-domain-field'),
                  isExpanded: true,
                  initialValue: _domainId,
                  decoration: const InputDecoration(
                    labelText: 'Domaine applicatif parent *',
                  ),
                  items: [
                    for (final d in widget.catalog.domains)
                      DropdownMenuItem(value: d.id, child: Text(d.name)),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _domainId = v);
                  },
                ),
                TextFormField(
                  key: const ValueKey('bc-name-field'),
                  controller: _nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nom du Bounded Context *',
                    hintText: 'Ex. Checkout & Commandes',
                  ),
                  validator: (v) => (v == null || v.trim().length < 2)
                      ? 'Au moins 2 caractères requis.'
                      : null,
                ),
                TextFormField(
                  key: const ValueKey('bc-code-field'),
                  controller: _codeCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Code kebab-case *',
                    hintText: 'Ex. checkout-orders',
                  ),
                  validator: (v) {
                    final s = v?.trim() ?? '';
                    if (s.length < 2 || !_bcCodeRegex.hasMatch(s)) {
                      return 'Code kebab-case requis (2 à 64 caractères).';
                    }
                    final dup = widget.catalog.boundedContexts.any(
                      (b) =>
                          b.id != widget.existing?.id &&
                          b.domainId == _domainId &&
                          b.code.toLowerCase() == s.toLowerCase(),
                    );
                    if (dup) return 'Code déjà utilisé dans ce domaine.';
                    return null;
                  },
                ),
                Row(
                  spacing: 12,
                  children: [
                    Expanded(
                      child: TextFormField(
                        key: const ValueKey('bc-owner-team-field'),
                        controller: _ownerTeamCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Owner Team',
                          hintText: 'Ex. Squad Checkout',
                        ),
                      ),
                    ),
                    Expanded(
                      child: DropdownButtonFormField<CapabilityStrategicType>(
                        key: const ValueKey('bc-strategic-type-field'),
                        isExpanded: true,
                        initialValue: _strategicType,
                        decoration: const InputDecoration(
                          labelText: 'Core / Supporting / Generic',
                        ),
                        items: [
                          for (final t in CapabilityStrategicType.values)
                            DropdownMenuItem(value: t, child: Text(t.label)),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _strategicType = v);
                        },
                      ),
                    ),
                  ],
                ),
                TextFormField(
                  controller: _descCtrl,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'Responsabilité / Frontière métier',
                  ),
                ),
                TextFormField(
                  controller: _ubiqCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Langage ubiquitaire (concepts clés)',
                    hintText: 'Ex. Commande, PanierValidé, LigneCommande',
                  ),
                ),
                if (domainServices.isNotEmpty) ...[
                  Text(
                    'Applicatifs / Microservices rattachés',
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final svc in domainServices)
                        FilterChip(
                          label: Text('${svc.name} (${svc.kind.shortLabel})'),
                          selected: _systemIds.contains(svc.id),
                          onSelected: (selected) => setState(() {
                            if (selected) {
                              _systemIds.add(svc.id);
                            } else {
                              _systemIds.remove(svc.id);
                            }
                          }),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          key: const ValueKey('bc-save-btn'),
          onPressed: _submit,
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}

class _ExposedApiDialog extends StatefulWidget {
  const _ExposedApiDialog({
    required this.catalog,
    required this.bc,
    this.existing,
  });

  final DomainCatalog catalog;
  final BoundedContext bc;
  final ExposedApiSpec? existing;

  @override
  State<_ExposedApiDialog> createState() => _ExposedApiDialogState();
}

class _ExposedApiDialogState extends State<_ExposedApiDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _protocolCtrl;
  late final TextEditingController _endpointCtrl;
  late final TextEditingController _slaCtrl;
  late final TextEditingController _descCtrl;
  String? _ownerServiceId;
  bool _isPublic = false;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    _nameCtrl = TextEditingController(text: ex?.name ?? '');
    _protocolCtrl = TextEditingController(text: ex?.protocol ?? 'REST');
    _endpointCtrl = TextEditingController(text: ex?.endpoint ?? '');
    _slaCtrl = TextEditingController(text: ex?.sla ?? '');
    _descCtrl = TextEditingController(text: ex?.description ?? '');
    _ownerServiceId = ex?.ownerServiceId;
    _isPublic = ex?.isPublic ?? false;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _protocolCtrl.dispose();
    _endpointCtrl.dispose();
    _slaCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final services = widget.catalog.microservices
        .where((s) => s.domainId == widget.bc.domainId)
        .toList();
    return AlertDialog(
      title: Text(
        widget.existing == null ? 'Nouvelle API exposée' : 'Modifier l’API',
      ),
      content: SizedBox(
        width: 480,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 12,
            children: [
              TextFormField(
                key: const ValueKey('bc-api-name-field'),
                controller: _nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nom de l’API *',
                  hintText: 'Ex. Orders API v1',
                ),
                validator: (v) => (v == null || v.trim().length < 2)
                    ? 'Au moins 2 caractères requis.'
                    : null,
              ),
              Row(
                spacing: 12,
                children: [
                  SizedBox(
                    width: 130,
                    child: TextFormField(
                      controller: _protocolCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Protocole *',
                        hintText: 'REST, gRPC…',
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Requis.'
                          : null,
                    ),
                  ),
                  Expanded(
                    child: TextFormField(
                      key: const ValueKey('bc-api-endpoint-field'),
                      controller: _endpointCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Endpoint / Route',
                        hintText: 'Ex. POST /api/v1/orders',
                      ),
                    ),
                  ),
                ],
              ),
              if (services.isNotEmpty)
                DropdownButtonFormField<String?>(
                  initialValue: services.any((s) => s.id == _ownerServiceId)
                      ? _ownerServiceId
                      : null,
                  decoration: const InputDecoration(
                    labelText: 'Applicatif porteur (optionnel)',
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('Non spécifié'),
                    ),
                    for (final s in services)
                      DropdownMenuItem<String?>(value: s.id, child: Text(s.name)),
                  ],
                  onChanged: (v) => setState(() => _ownerServiceId = v),
                ),
              TextFormField(
                controller: _slaCtrl,
                decoration: const InputDecoration(
                  labelText: 'SLA (optionnel)',
                  hintText: 'Ex. 99.9% · p95 < 200ms',
                ),
              ),
              TextFormField(
                controller: _descCtrl,
                minLines: 2,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Description'),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('API exposée publiquement'),
                value: _isPublic,
                onChanged: (v) => setState(() => _isPublic = v),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          key: const ValueKey('bc-api-save-btn'),
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.of(context).pop(
              ExposedApiSpec(
                id: widget.existing?.id ?? 'api_${shortid.generate()}',
                name: _nameCtrl.text.trim(),
                protocol: _protocolCtrl.text.trim(),
                endpoint: _endpointCtrl.text.trim(),
                description: _descCtrl.text.trim(),
                ownerServiceId: _ownerServiceId,
                linkedInboundEndpointName:
                    widget.existing?.linkedInboundEndpointName,
                isPublic: _isPublic,
                sla: _slaCtrl.text.trim(),
              ),
            );
          },
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}

class _PublishedEventDialog extends StatefulWidget {
  const _PublishedEventDialog({
    required this.catalog,
    required this.bc,
    this.existing,
  });

  final DomainCatalog catalog;
  final BoundedContext bc;
  final PublishedEventSpec? existing;

  @override
  State<_PublishedEventDialog> createState() => _PublishedEventDialogState();
}

class _PublishedEventDialogState extends State<_PublishedEventDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _channelCtrl;
  late final TextEditingController _payloadCtrl;
  late final TextEditingController _descCtrl;
  String? _ownerServiceId;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    _nameCtrl = TextEditingController(text: ex?.name ?? '');
    _channelCtrl = TextEditingController(text: ex?.channel ?? '');
    _payloadCtrl = TextEditingController(
      text: ex?.payloadSummary.join(', ') ?? '',
    );
    _descCtrl = TextEditingController(text: ex?.description ?? '');
    _ownerServiceId = ex?.ownerServiceId;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _channelCtrl.dispose();
    _payloadCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final services = widget.catalog.microservices
        .where((s) => s.domainId == widget.bc.domainId)
        .toList();
    return AlertDialog(
      title: Text(
        widget.existing == null
            ? 'Nouvel Event publié'
            : 'Modifier l’Event publié',
      ),
      content: SizedBox(
        width: 480,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 12,
            children: [
              TextFormField(
                key: const ValueKey('bc-event-name-field'),
                controller: _nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nom de l’événement *',
                  hintText: 'Ex. OrderSubmitted',
                ),
                validator: (v) => (v == null || v.trim().length < 2)
                    ? 'Au moins 2 caractères requis.'
                    : null,
              ),
              TextFormField(
                key: const ValueKey('bc-event-channel-field'),
                controller: _channelCtrl,
                decoration: const InputDecoration(
                  labelText: 'Canal / Topic',
                  hintText: 'Ex. orders.events.v1',
                ),
              ),
              TextFormField(
                controller: _payloadCtrl,
                decoration: const InputDecoration(
                  labelText: 'Champs clés du payload (séparés par virgule)',
                  hintText: 'orderId, customerId, totalAmount',
                ),
              ),
              if (services.isNotEmpty)
                DropdownButtonFormField<String?>(
                  initialValue: services.any((s) => s.id == _ownerServiceId)
                      ? _ownerServiceId
                      : null,
                  decoration: const InputDecoration(
                    labelText: 'Applicatif émetteur (optionnel)',
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('Non spécifié'),
                    ),
                    for (final s in services)
                      DropdownMenuItem<String?>(value: s.id, child: Text(s.name)),
                  ],
                  onChanged: (v) => setState(() => _ownerServiceId = v),
                ),
              TextFormField(
                controller: _descCtrl,
                minLines: 2,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Description'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          key: const ValueKey('bc-event-save-btn'),
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            final fields = _payloadCtrl.text
                .split(',')
                .map((s) => s.trim())
                .where((s) => s.isNotEmpty)
                .toList();
            Navigator.of(context).pop(
              PublishedEventSpec(
                id: widget.existing?.id ?? 'evt_${shortid.generate()}',
                name: _nameCtrl.text.trim(),
                channel: _channelCtrl.text.trim(),
                description: _descCtrl.text.trim(),
                payloadSummary: fields,
                ownerServiceId: _ownerServiceId,
                linkedSourceRef: widget.existing?.linkedSourceRef,
              ),
            );
          },
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}
