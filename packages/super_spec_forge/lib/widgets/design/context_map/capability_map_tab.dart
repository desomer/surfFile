/// Onglet « Capability Map » de l'atelier d'urbanisme : carte visuelle des
/// Business Capabilities L1/L2 regroupées par classification stratégique
/// (`Core` / `Supporting` / `Generic`) et reliées aux Bounded Contexts
/// ([CapabilityMapTab]).
library;

import 'package:material_ui/material_ui.dart';

import '../../../ai/context_map_ai.dart';
import '../../../models/architecture_decision_record.dart';
import '../../../models/context_map_spec.dart';
import '../../../models/domain_catalog.dart';
import '../../../models/reverse_spec_moderation.dart';
import '../../../models/spec_forge_page_visibility.dart';
import '../../../models/system_capability.dart';
import '../../reverse_spec_moderation_badge.dart';
import '../../spec_forge_glass.dart';
import '../../spec_forge_prism_scope.dart';
import 'business_architecture_subviews.dart';
import 'context_map_filter_bar.dart';
import 'context_map_wizard_stepper.dart' show ContextMapFocusToggleButton;
import 'enterprise_capability_editor_dialog.dart';

enum _CapabilitySubView {
  capabilities,
  functionsProducts,
  valueStreamsProcesses,
}

/// Couleur sémantique associée à une classification stratégique DDD.
Color strategicTypeColor(CapabilityStrategicType type, ColorScheme colors) =>
    switch (type) {
      CapabilityStrategicType.core => colors.primary,
      CapabilityStrategicType.supporting => SpecForgeGlass.tone(Colors.amber.shade800, colors),
      CapabilityStrategicType.generic => colors.outline,
    };

/// Onglet visuel et CRUD de la Capability Map d'entreprise, des Fonctions &
/// Produits ainsi que des Value Streams & Processus métier.
class CapabilityMapTab extends StatefulWidget {
  /// Crée l'onglet Capability Map.
  const CapabilityMapTab({
    required this.catalog,
    required this.onCatalogChanged,
    this.adrCatalog,
    this.filters,
    this.filterDomainId,
    this.filterStrategicType,
    this.searchQuery = '',
    this.onSelectBoundedContext,
    this.onOpenServiceCapabilities,
    this.onOpenAdr,
    this.onOpenInPlan,
    this.focusedKeys = const <String>{},
    this.onToggleFocusItem,
    super.key,
  });

  /// Catalogue courant.
  final DomainCatalog catalog;

  /// Callback de persistance du catalogue mis à jour.
  final Future<void> Function(DomainCatalog next) onCatalogChanged;

  /// Catalogue ADR optionnel pour afficher les décisions applicables sur chaque capability.
  final AdrCatalog? adrCatalog;

  /// Filtres transverses globaux (prime sur les paramètres legacy individuels).
  final ContextMapFilterState? filters;

  /// Filtre domaine optionnel.
  final String? filterDomainId;

  /// Filtre stratégique optionnel.
  final CapabilityStrategicType? filterStrategicType;

  /// Filtre de recherche textuelle.
  final String searchQuery;

  /// Navigation vers un Bounded Context dans l'onglet dédié.
  final ValueChanged<String>? onSelectBoundedContext;

  /// Navigation vers les fonctions applicatives d'un applicatif (`domainId`, `serviceId`).
  final void Function(String domainId, String serviceId)?
      onOpenServiceCapabilities;

  /// Clés (`focusKey`) des éléments actuellement ciblés dans le focus IA.
  final Set<String> focusedKeys;

  /// Callback basculant l'inclusion d'un élément dans le focus prioritaire IA.
  final ValueChanged<ContextMapFocusItem>? onToggleFocusItem;

  /// Navigation vers une fiche ADR donnée (`adrId`).
  final ValueChanged<String>? onOpenAdr;

  /// Navigation vers la vue « Plan » pré-filtrée sur cette capability.
  final void Function({
    String? domainId,
    String? boundedContextId,
    String? searchQuery,
  })?
  onOpenInPlan;

  @override
  State<CapabilityMapTab> createState() => _CapabilityMapTabState();
}

class _CapabilityMapTabState extends State<CapabilityMapTab> {
  _CapabilitySubView _subView = _CapabilitySubView.capabilities;

  DomainCatalog get catalog => widget.catalog;
  Future<void> Function(DomainCatalog next) get onCatalogChanged =>
      widget.onCatalogChanged;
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
  ValueChanged<String>? get onSelectBoundedContext =>
      widget.onSelectBoundedContext;

  bool _matches(EnterpriseCapability cap) {
    final f = _effectiveFilters;
    if (f.strategicTypes.isNotEmpty &&
        !f.strategicTypes.contains(cap.strategicType)) {
      return false;
    }
    if (f.maturities.isNotEmpty && !f.maturities.contains(cap.maturity)) {
      return false;
    }
    if (f.domainIds.isNotEmpty) {
      final matchesDomain =
          cap.linkedDomainIds.any(f.domainIds.contains) ||
          cap.linkedBoundedContextIds.any(
            (bcId) => f.domainIds.contains(
              catalog.boundedContextById(bcId)?.domainId,
            ),
          );
      if (!matchesDomain) return false;
    }
    if (f.boundedContextIds.isNotEmpty) {
      if (!cap.linkedBoundedContextIds.any(f.boundedContextIds.contains)) {
        return false;
      }
    }
    if (!f.matchesOwnerTeam(cap.ownerTeam)) {
      return false;
    }
    if (f.unlinkedOnly && cap.linkedBoundedContextIds.isNotEmpty) {
      return false;
    }
    if (f.onlyPendingModeration) {
      final selfPending = catalog.reverseSpecModeration.hasPendingFor(
        ReverseSpecArtifactKind.capability,
        cap.id,
      );
      final childPending = catalog.enterpriseCapabilities.any(
        (c) =>
            c.parentCapabilityId == cap.id &&
            catalog.reverseSpecModeration.hasPendingFor(
              ReverseSpecArtifactKind.capability,
              c.id,
            ),
      );
      if (!selfPending && !childPending) return false;
    }
    final q = f.searchQuery.trim().toLowerCase();
    if (q.isEmpty) return true;
    return cap.name.toLowerCase().contains(q) ||
        cap.code.toLowerCase().contains(q) ||
        cap.description.toLowerCase().contains(q) ||
        cap.ownerTeam.toLowerCase().contains(q);
  }

  Future<void> _editCapability(
    BuildContext context, {
    EnterpriseCapability? existing,
    String? initialParentId,
  }) async {
    final result = await showEnterpriseCapabilityEditorDialog(
      context,
      catalog: catalog,
      existing: existing,
      initialParentId: initialParentId,
    );
    if (result == null) return;
    final list = List<EnterpriseCapability>.from(catalog.enterpriseCapabilities);
    final idx = list.indexWhere((c) => c.id == result.id);
    if (idx >= 0) {
      list[idx] = result;
    } else {
      list.add(result);
    }
    // Mettre aussi à jour capabilityIds sur les Bounded Contexts liés.
    final nextBcs = <BoundedContext>[
      for (final bc in catalog.boundedContexts)
        if (result.linkedBoundedContextIds.contains(bc.id) &&
            !bc.capabilityIds.contains(result.id))
          bc.copyWith(capabilityIds: [...bc.capabilityIds, result.id])
        else if (!result.linkedBoundedContextIds.contains(bc.id) &&
            bc.capabilityIds.contains(result.id))
          bc.copyWith(
            capabilityIds: bc.capabilityIds
                .where((id) => id != result.id)
                .toList(),
          )
        else
          bc,
    ];
    await onCatalogChanged(
      catalog.copyWith(
        enterpriseCapabilities: list,
        boundedContexts: nextBcs,
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> _deleteCapability(
    BuildContext context,
    EnterpriseCapability cap,
  ) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer cette capability ?'),
        content: Text(
          'La capability « ${cap.name} » sera retirée de la Capability Map.',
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
    final nextCaps = <EnterpriseCapability>[
      for (final c in catalog.enterpriseCapabilities)
        if (c.id != cap.id)
          c.parentCapabilityId == cap.id
              ? c.copyWith(clearParentCapabilityId: true)
              : c,
    ];
    final nextBcs = <BoundedContext>[
      for (final bc in catalog.boundedContexts)
        bc.capabilityIds.contains(cap.id)
            ? bc.copyWith(
                capabilityIds: bc.capabilityIds
                    .where((id) => id != cap.id)
                    .toList(),
              )
            : bc,
    ];
    await onCatalogChanged(
      catalog.copyWith(
        enterpriseCapabilities: nextCaps,
        boundedContexts: nextBcs,
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final prism = SpecForgePrismScope.of(context);
    final canEdit = prism.canEdit;
    final showSubViews = SpecForgePageVisibilityScope.isNotionVisible(
      context,
      descriptor: SpecForgePageVisibilityCatalog.contextMapWizard,
      notionId: ContextMapWizardNotions.capabilitySubViews,
    );
    final activeSubView = showSubViews
        ? _subView
        : _CapabilitySubView.capabilities;
    final all = catalog.enterpriseCapabilities.where(_matches).toList();
    final roots = all.where((c) => c.isRoot).toList();
    final childrenByParent = <String, List<EnterpriseCapability>>{};
    for (final cap in all) {
      if (!cap.isRoot) {
        childrenByParent
            .putIfAbsent(cap.parentCapabilityId!, () => <EnterpriseCapability>[])
            .add(cap);
      }
    }
    final orphanChildren = <EnterpriseCapability>[
      for (final entry in childrenByParent.entries)
        if (!roots.any((r) => r.id == entry.key)) ...entry.value,
    ];
    final displayedRoots = [...roots, ...orphanChildren];

    return Column(
      key: const ValueKey('context-map-capability-tab'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showSubViews || (canEdit && activeSubView == _CapabilitySubView.capabilities)) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (showSubViews)
                  SegmentedButton<_CapabilitySubView>(
                    key: const ValueKey('capability-subview-toggle'),
                    style: SegmentedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    segments: [
                      ButtonSegment(
                        value: _CapabilitySubView.capabilities,
                        icon: const Icon(Icons.grid_view_rounded, size: 15),
                        label: Text(
                          'Business Capabilities (${catalog.enterpriseCapabilities.length})',
                        ),
                      ),
                      ButtonSegment(
                        value: _CapabilitySubView.functionsProducts,
                        icon: const Icon(Icons.inventory_2_outlined, size: 15),
                        label: Text(
                          'Business Functions & Produits (${catalog.businessFunctions.length + catalog.products.length})',
                        ),
                      ),
                      ButtonSegment(
                        value: _CapabilitySubView.valueStreamsProcesses,
                        icon: const Icon(Icons.route_outlined, size: 15),
                        label: Text(
                          'Value Streams & Processus (${catalog.valueStreams.length + catalog.businessProcesses.length})',
                        ),
                      ),
                    ],
                    selected: {activeSubView},
                    onSelectionChanged: (s) => setState(() => _subView = s.first),
                  )
                else
                  const SizedBox.shrink(),
                if (canEdit && activeSubView == _CapabilitySubView.capabilities)
                  FilledButton.icon(
                    key: const ValueKey('capability-map-add-btn'),
                    onPressed: () => _editCapability(context),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Nouvelle Business Capability'),
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
        ],
        Expanded(
          child: switch (activeSubView) {
            _CapabilitySubView.functionsProducts => FunctionsAndProductsSubView(
              catalog: catalog,
              onCatalogChanged: onCatalogChanged,
              filters: _effectiveFilters,
              focusedKeys: widget.focusedKeys,
              onToggleFocusItem: widget.onToggleFocusItem,
            ),
            _CapabilitySubView.valueStreamsProcesses =>
              ValueStreamsAndProcessesSubView(
                catalog: catalog,
                onCatalogChanged: onCatalogChanged,
                filters: _effectiveFilters,
                focusedKeys: widget.focusedKeys,
                onToggleFocusItem: widget.onToggleFocusItem,
              ),
            _CapabilitySubView.capabilities => displayedRoots.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 10,
                        children: [
                          Icon(
                            Icons.grid_view_rounded,
                            size: 40,
                            color: colors.outline,
                          ),
                          Text(
                            'Aucune Business Capability déclarée.',
                            style: theme.textTheme.titleSmall,
                          ),
                          Text(
                            'Ajoutez vos Business Capabilities (couche Strategy ArchiMate, L1/L2) '
                            'ou demandez à l’assistant Business Architect de structurer la cartographie métier.',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 16,
                      children: [
                        for (final type in CapabilityStrategicType.values)
                          _buildStrategicBand(
                            context,
                            type,
                            displayedRoots
                                .where((c) => c.strategicType == type)
                                .toList(),
                            childrenByParent,
                          ),
                      ],
                    ),
                  ),
          },
        ),
      ],
    );
  }

  Widget _buildStrategicBand(
    BuildContext context,
    CapabilityStrategicType type,
    List<EnterpriseCapability> caps,
    Map<String, List<EnterpriseCapability>> childrenByParent,
  ) {
    if (caps.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isLight = SpecForgePrismScope.of(context).infoLevel.isLight;
    final accent = strategicTypeColor(type, colors);

    return Container(
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Row(
            spacing: 8,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${type.label} (${caps.length})',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: accent,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (!isLight)
                Expanded(
                  child: Text(
                    type.description,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          ),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final cap in caps)
                SizedBox(
                  width: 310,
                  child: _capabilityCard(
                    context,
                    cap,
                    childrenByParent[cap.id] ?? const <EnterpriseCapability>[],
                    accent,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _moderateCapability(
    String capId,
    ReverseSpecModerationStatus status, {
    String? reviewerNote,
  }) async {
    final nextReg = catalog.reverseSpecModeration.withStatus(
      kind: ReverseSpecArtifactKind.capability,
      artifactId: capId,
      status: status,
      reviewerNote: reviewerNote,
    );
    if (nextReg == catalog.reverseSpecModeration) return;
    await onCatalogChanged(
      catalog.copyWith(
        reverseSpecModeration: nextReg,
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  Widget _capabilityCard(
    BuildContext context,
    EnterpriseCapability cap,
    List<EnterpriseCapability> children,
    Color accent,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final modEntry = catalog.reverseSpecModeration.entryFor(
      ReverseSpecArtifactKind.capability,
      cap.id,
    );
    final modStyle = moderationCardDecoration(modEntry, colors);
    return PrismCardExpertScope(
      toggleKey: ValueKey('prism-card-expert-cap-${cap.id}'),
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
        final metaParts = <String>[
          if (showTechCodes) cap.code,
          cap.maturity.label,
          if (cap.ownerTeam.isNotEmpty) cap.ownerTeam,
        ];

        final capFocusItem = ContextMapFocusItem(
          kind: ContextMapFocusKind.capability,
          id: cap.id,
          label: cap.name,
          subtitle: cap.code,
        );
        final isFocused = widget.focusedKeys.contains(capFocusItem.focusKey);

        return Card(
          key: ValueKey('enterprise-cap-${cap.id}'),
          elevation: 0,
          clipBehavior: Clip.antiAlias,
          margin: EdgeInsets.zero,
          color: isFocused
              ? colors.primaryContainer.withValues(alpha: 0.22)
              : modStyle.cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: SpecForgeGlass.borderRadius,
            side: BorderSide(
              color: isFocused
                  ? colors.primary
                  : (modStyle.cardBorder ?? SpecForgeGlass.border(colors)),
              width: isFocused ? 1.8 : modStyle.borderWidth,
            ),
          ),
          child: InkWell(
            onTap: widget.onToggleFocusItem == null
                ? null
                : () => widget.onToggleFocusItem!(capFocusItem),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            cap.name,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            metaParts.join(' · '),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (widget.onToggleFocusItem != null)
                      ContextMapFocusToggleButton(
                        item: capFocusItem,
                        isFocused: isFocused,
                        onToggle: () => widget.onToggleFocusItem!(capFocusItem),
                      ),
                    expertToggle,
                    if (widget.onOpenInPlan != null)
                      IconButton(
                        key: ValueKey('cap-open-plan-${cap.id}'),
                        tooltip: 'Explorer dans le Plan interactif du SI',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => widget.onOpenInPlan!(
                          domainId: cap.linkedDomainIds.firstOrNull,
                          searchQuery: cap.name,
                        ),
                        icon: const Icon(Icons.layers_outlined, size: 16),
                      ),
                    if (cardCanEdit) ...[
                      IconButton(
                        tooltip: 'Ajouter une sous-capability L2',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _editCapability(
                          context,
                          initialParentId: cap.id,
                        ),
                        icon: const Icon(
                          Icons.subdirectory_arrow_right,
                          size: 16,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Modifier',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _editCapability(context, existing: cap),
                        icon: const Icon(Icons.edit_outlined, size: 16),
                      ),
                      IconButton(
                        tooltip: 'Supprimer',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _deleteCapability(context, cap),
                        icon: const Icon(Icons.delete_outline, size: 16),
                      ),
                    ],
                  ],
                ),
                if (modEntry != null)
                  ReverseSpecModerationBadge(
                    entry: modEntry,
                    showQuickApprove: cardCanEdit,
                    onModerate: cardCanEdit
                        ? (status, {reviewerNote}) => _moderateCapability(
                            cap.id,
                            status,
                            reviewerNote: reviewerNote,
                          )
                        : null,
                  ),
                if (cardIsExpert)
                  Text(
                    'id: ${cap.id} · code: ${cap.code}'
                    '${cap.parentCapabilityId != null ? ' · parent: ${cap.parentCapabilityId}' : ''}'
                    ' · ${cap.linkedDomainIds.length} dom. · ${cap.linkedBoundedContextIds.length} BC',
                    key: ValueKey('cap-expert-meta-${cap.id}'),
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontFamily: 'monospace',
                      fontSize: 10,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                if (cap.description.trim().isNotEmpty)
                  Text(
                    cap.description,
                    maxLines: cardIsExpert ? null : (cardIsLight ? 2 : 3),
                    overflow: cardIsExpert
                        ? TextOverflow.visible
                        : TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                if ((cardRoleExpert || cardIsExpert) &&
                    cap.linkedBoundedContextIds.isEmpty)
                  Container(
                    key: ValueKey('cap-orphan-badge-${cap.id}'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: colors.errorContainer.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      'Orpheline · 0 Bounded Context',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onErrorContainer,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                if (cap.linkedBoundedContextIds.isNotEmpty)
                  if (cardIsLight)
                    Text(
                      '${cap.linkedBoundedContextIds.length} Bounded Context(s) lié(s)',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: accent,
                        fontWeight: FontWeight.w600,
                      ),
                    )
                  else
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        for (final bcId in cap.linkedBoundedContextIds)
                          ActionChip(
                            visualDensity: VisualDensity.compact,
                            avatar: Icon(
                              Icons.workspaces_outline,
                              size: 14,
                              color: accent,
                            ),
                            label: Text(
                              catalog.boundedContextById(bcId)?.name ?? bcId,
                              style: theme.textTheme.labelSmall,
                            ),
                            onPressed: onSelectBoundedContext == null
                                ? null
                                : () => onSelectBoundedContext!(bcId),
                          ),
                      ],
                    ),
                if (cap.linkedSystemCapabilityIds.isNotEmpty)
                  if (cardIsLight)
                    Text(
                      '${cap.linkedSystemCapabilityIds.length} fonction(s) applicative(s) réalisante(s)',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.secondary,
                        fontWeight: FontWeight.w600,
                      ),
                    )
                  else
                    Wrap(
                      key: ValueKey('cap-realizations-${cap.id}'),
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        for (final sysCapId in cap.linkedSystemCapabilityIds)
                          Builder(
                            builder: (context) {
                              final match = catalog.systemCapabilityById(
                                sysCapId,
                              );
                              final label = match == null
                                  ? sysCapId
                                  : '${match.capability.name} · ${match.service.name}';
                              return ActionChip(
                                key: ValueKey(
                                  'cap-realization-chip-${cap.id}-$sysCapId',
                                ),
                                visualDensity: VisualDensity.compact,
                                avatar: Icon(
                                  Icons.account_tree_outlined,
                                  size: 13,
                                  color: match == null
                                      ? colors.error
                                      : colors.secondary,
                                ),
                                label: Text(
                                  label,
                                  style: theme.textTheme.labelSmall,
                                ),
                                tooltip: match == null
                                    ? 'Fonction applicative introuvable ($sysCapId)'
                                    : 'Réalisée par ${match.service.name} (${match.capability.code})',
                                onPressed: match == null ||
                                        widget.onOpenServiceCapabilities == null
                                    ? null
                                    : () => widget.onOpenServiceCapabilities!(
                                        match.service.domainId,
                                        match.service.id,
                                      ),
                              );
                            },
                          ),
                      ],
                    ),
                if (widget.adrCatalog != null)
                  Builder(
                    builder: (context) {
                      final adrs = widget.adrCatalog!.forCapability(
                        cap.id,
                        boundedContextIds: cap.linkedBoundedContextIds,
                      );
                      if (adrs.isEmpty) return const SizedBox.shrink();
                      return Wrap(
                        key: ValueKey('cap-adrs-${cap.id}'),
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          for (final adr in adrs)
                            ActionChip(
                              key: ValueKey('cap-adr-chip-${cap.id}-${adr.id}'),
                              visualDensity: VisualDensity.compact,
                              avatar: Icon(
                                Icons.gavel_rounded,
                                size: 13,
                                color: colors.tertiary,
                              ),
                              label: Text(
                                '${adr.code} · ${adr.title}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelSmall,
                              ),
                              tooltip:
                                  '${adr.code} (${adr.status.label}) : ${adr.title}',
                              onPressed: widget.onOpenAdr == null
                                  ? null
                                  : () => widget.onOpenAdr!(adr.id),
                            ),
                        ],
                      );
                    },
                  ),
                if (children.isNotEmpty) ...[
                  const Divider(height: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 6,
                    children: [
                      for (final sub in children)
                        Builder(
                          builder: (context) {
                            final subMod = catalog.reverseSpecModeration
                                .entryFor(
                                  ReverseSpecArtifactKind.capability,
                                  sub.id,
                                );
                            final subStyle = moderationCardDecoration(
                              subMod,
                              colors,
                            );
                            final subFocusItem = ContextMapFocusItem(
                              kind: ContextMapFocusKind.capability,
                              id: sub.id,
                              label: sub.name,
                              subtitle: sub.code,
                            );
                            final isSubFocused = widget.focusedKeys.contains(
                              subFocusItem.focusKey,
                            );
                            return Material(
                              color: isSubFocused
                                  ? colors.primaryContainer.withValues(
                                      alpha: 0.28,
                                    )
                                  : (subStyle.cardBg ??
                                        colors.surfaceContainerLow),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                                side: isSubFocused
                                    ? BorderSide(
                                        color: colors.primary,
                                        width: 1.5,
                                      )
                                    : (subStyle.cardBorder != null
                                          ? BorderSide(
                                              color: subStyle.cardBorder!,
                                              width: subStyle.borderWidth,
                                            )
                                          : BorderSide.none),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: widget.onToggleFocusItem == null
                                    ? null
                                    : () => widget.onToggleFocusItem!(
                                        subFocusItem,
                                      ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 6,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    spacing: 4,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  sub.name,
                                                  style: theme
                                                      .textTheme
                                                      .bodySmall
                                                      ?.copyWith(
                                                        fontWeight:
                                                            FontWeight.w600,
                                                      ),
                                                ),
                                                if (!cardIsLight)
                                                  Text(
                                                    '${showTechCodes && (cardIsExpert || cardRoleExpert) ? '${sub.code} · ' : ''}'
                                                    '${sub.strategicType.label} · ${sub.maturity.shortLabel}',
                                                    style: theme
                                                        .textTheme
                                                        .labelSmall
                                                        ?.copyWith(
                                                          color: colors
                                                              .onSurfaceVariant,
                                                        ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                          if (widget.onToggleFocusItem != null)
                                            ContextMapFocusToggleButton(
                                              item: subFocusItem,
                                              isFocused: isSubFocused,
                                              onToggle: () => widget
                                                  .onToggleFocusItem!(
                                                subFocusItem,
                                              ),
                                            ),
                                      if (cardCanEdit) ...[
                                        IconButton(
                                          visualDensity: VisualDensity.compact,
                                          icon: const Icon(
                                            Icons.edit_outlined,
                                            size: 15,
                                          ),
                                          onPressed: () => _editCapability(
                                            context,
                                            existing: sub,
                                          ),
                                        ),
                                        IconButton(
                                          visualDensity: VisualDensity.compact,
                                          icon: const Icon(
                                            Icons.delete_outline,
                                            size: 15,
                                          ),
                                          onPressed: () =>
                                              _deleteCapability(context, sub),
                                        ),
                                      ],
                                    ],
                                  ),
                                  if (subMod != null)
                                    ReverseSpecModerationBadge(
                                      entry: subMod,
                                      showQuickApprove: cardCanEdit,
                                      onModerate: cardCanEdit
                                          ? (status, {reviewerNote}) =>
                                                _moderateCapability(
                                                  sub.id,
                                                  status,
                                                  reviewerNote: reviewerNote,
                                                )
                                          : null,
                                    ),
                                ],
                              ),
                            ),
                          ),
                        );
                          },
                        ),
                    ],
                  ),
                ],
              ],
            ),
            ),
          ),
        );
      },
    );
  }
}

