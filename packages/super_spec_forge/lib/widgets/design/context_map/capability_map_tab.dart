/// Onglet « Capability Map » de l'atelier d'urbanisme : carte visuelle des
/// Business Capabilities L1/L2 regroupées par classification stratégique
/// (`Core` / `Supporting` / `Generic`) et reliées aux Bounded Contexts
/// ([CapabilityMapTab]).
library;

import 'package:material_ui/material_ui.dart';
import 'package:shortid/shortid.dart';

import '../../../models/context_map_spec.dart';
import '../../../models/domain_catalog.dart';
import '../../../models/reverse_spec_moderation.dart';
import '../../../models/spec_forge_page_visibility.dart';
import '../../../models/system_capability.dart';
import '../../reverse_spec_moderation_badge.dart';
import '../../spec_forge_prism_scope.dart';
import 'business_architecture_subviews.dart';
import 'context_map_filter_bar.dart';

final RegExp _capCodeRegex = RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$');

enum _CapabilitySubView {
  capabilities,
  functionsProducts,
  valueStreamsProcesses,
}

/// Couleur sémantique associée à une classification stratégique DDD.
Color strategicTypeColor(CapabilityStrategicType type, ColorScheme colors) =>
    switch (type) {
      CapabilityStrategicType.core => colors.primary,
      CapabilityStrategicType.supporting => Colors.amber.shade800,
      CapabilityStrategicType.generic => colors.outline,
    };

/// Onglet visuel et CRUD de la Capability Map d'entreprise, des Fonctions &
/// Produits ainsi que des Value Streams & Processus métier.
class CapabilityMapTab extends StatefulWidget {
  /// Crée l'onglet Capability Map.
  const CapabilityMapTab({
    required this.catalog,
    required this.onCatalogChanged,
    this.filters,
    this.filterDomainId,
    this.filterStrategicType,
    this.searchQuery = '',
    this.onSelectBoundedContext,
    super.key,
  });

  /// Catalogue courant.
  final DomainCatalog catalog;

  /// Callback de persistance du catalogue mis à jour.
  final Future<void> Function(DomainCatalog next) onCatalogChanged;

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
        domainId: widget.filterDomainId,
        strategicType: widget.filterStrategicType,
      );
  ValueChanged<String>? get onSelectBoundedContext =>
      widget.onSelectBoundedContext;

  bool _matches(EnterpriseCapability cap) {
    final f = _effectiveFilters;
    if (f.strategicType != null && cap.strategicType != f.strategicType) {
      return false;
    }
    if (f.maturity != null && cap.maturity != f.maturity) {
      return false;
    }
    if (f.domainId != null && f.domainId!.isNotEmpty) {
      final matchesDomain =
          cap.linkedDomainIds.contains(f.domainId) ||
          cap.linkedBoundedContextIds.any(
            (bcId) => catalog.boundedContextById(bcId)?.domainId == f.domainId,
          );
      if (!matchesDomain) return false;
    }
    if (f.boundedContextId != null && f.boundedContextId!.isNotEmpty) {
      if (!cap.linkedBoundedContextIds.contains(f.boundedContextId)) {
        return false;
      }
    }
    if (f.ownerTeam != null && f.ownerTeam!.isNotEmpty) {
      if (cap.ownerTeam.trim().toLowerCase() !=
          f.ownerTeam!.trim().toLowerCase()) {
        return false;
      }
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
    final result = await showDialog<EnterpriseCapability>(
      context: context,
      builder: (_) => _EnterpriseCapabilityDialog(
        catalog: catalog,
        existing: existing,
        initialParentId: initialParentId,
      ),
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
            ),
            _CapabilitySubView.valueStreamsProcesses =>
              ValueStreamsAndProcessesSubView(
                catalog: catalog,
                onCatalogChanged: onCatalogChanged,
                filters: _effectiveFilters,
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

        return Card(
          key: ValueKey('enterprise-cap-${cap.id}'),
          elevation: 0,
          margin: EdgeInsets.zero,
          color: modStyle.cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: modStyle.cardBorder ?? colors.outlineVariant,
              width: modStyle.borderWidth,
            ),
          ),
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
                    expertToggle,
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
                            return Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color:
                                    subStyle.cardBg ??
                                    colors.surfaceContainerLow,
                                borderRadius: BorderRadius.circular(8),
                                border: subStyle.cardBorder != null
                                    ? Border.all(
                                        color: subStyle.cardBorder!,
                                        width: subStyle.borderWidth,
                                      )
                                    : null,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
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
                                              style: theme.textTheme.bodySmall
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.w600,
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
                            );
                          },
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _EnterpriseCapabilityDialog extends StatefulWidget {
  const _EnterpriseCapabilityDialog({
    required this.catalog,
    this.existing,
    this.initialParentId,
  });

  final DomainCatalog catalog;
  final EnterpriseCapability? existing;
  final String? initialParentId;

  @override
  State<_EnterpriseCapabilityDialog> createState() =>
      _EnterpriseCapabilityDialogState();
}

class _EnterpriseCapabilityDialogState
    extends State<_EnterpriseCapabilityDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _codeCtrl;
  late final TextEditingController _ownerCtrl;
  late final TextEditingController _descCtrl;
  late CapabilityStrategicType _strategicType;
  late CapabilityMaturity _maturity;
  String? _parentId;
  late Set<String> _selectedBcIds;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    _nameCtrl = TextEditingController(text: ex?.name ?? '');
    _codeCtrl = TextEditingController(text: ex?.code ?? '');
    _ownerCtrl = TextEditingController(text: ex?.ownerTeam ?? '');
    _descCtrl = TextEditingController(text: ex?.description ?? '');
    _strategicType = ex?.strategicType ?? CapabilityStrategicType.core;
    _maturity = ex?.maturity ?? CapabilityMaturity.existing;
    _parentId = ex?.parentCapabilityId ?? widget.initialParentId;
    _selectedBcIds = <String>{...?ex?.linkedBoundedContextIds};
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _codeCtrl.dispose();
    _ownerCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  void _autoSlug(String name) {
    if (widget.existing != null || _codeCtrl.text.trim().isNotEmpty) return;
    final slug = name
        .toLowerCase()
        .replaceAll(RegExp(r'[àâä]'), 'a')
        .replaceAll(RegExp(r'[éèêë]'), 'e')
        .replaceAll(RegExp(r'[îï]'), 'i')
        .replaceAll(RegExp(r'[ôö]'), 'o')
        .replaceAll(RegExp(r'[ùûü]'), 'u')
        .replaceAll('ç', 'c')
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    if (slug.length >= 2) _codeCtrl.text = slug;
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    final linkedDomains = <String>{
      for (final bcId in _selectedBcIds)
        if (widget.catalog.boundedContextById(bcId) != null)
          widget.catalog.boundedContextById(bcId)!.domainId,
    };
    final result = EnterpriseCapability(
      id: widget.existing?.id ?? 'ecap_${shortid.generate()}',
      code: _codeCtrl.text.trim(),
      name: _nameCtrl.text.trim(),
      description: _descCtrl.text.trim(),
      parentCapabilityId: _parentId,
      strategicType: _strategicType,
      maturity: _maturity,
      ownerTeam: _ownerCtrl.text.trim(),
      linkedDomainIds: linkedDomains.toList(),
      linkedBoundedContextIds: _selectedBcIds.toList(),
      linkedSystemCapabilityIds:
          widget.existing?.linkedSystemCapabilityIds ?? const <String>[],
    );
    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final parentCandidates = widget.catalog.enterpriseCapabilities
        .where((c) => c.id != widget.existing?.id && c.isRoot)
        .toList();
    return AlertDialog(
      title: Text(
        widget.existing == null
            ? 'Nouvelle capability d’entreprise'
            : 'Modifier la capability',
      ),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                TextFormField(
                  key: const ValueKey('ecap-name-field'),
                  controller: _nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nom métier *',
                    hintText: 'Ex. Gestion des commandes',
                  ),
                  onEditingComplete: () => _autoSlug(_nameCtrl.text),
                  validator: (v) => (v == null || v.trim().length < 2)
                      ? 'Au moins 2 caractères requis.'
                      : null,
                ),
                TextFormField(
                  key: const ValueKey('ecap-code-field'),
                  controller: _codeCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Code kebab-case *',
                    hintText: 'Ex. order-management',
                  ),
                  validator: (v) {
                    final s = v?.trim() ?? '';
                    if (s.length < 2 || !_capCodeRegex.hasMatch(s)) {
                      return 'Code kebab-case requis (ex. order-management).';
                    }
                    final dup = widget.catalog.enterpriseCapabilities.any(
                      (c) =>
                          c.id != widget.existing?.id &&
                          c.code.toLowerCase() == s.toLowerCase(),
                    );
                    if (dup) return 'Ce code existe déjà.';
                    return null;
                  },
                ),
                Row(
                  spacing: 12,
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<CapabilityStrategicType>(
                        isExpanded: true,
                        initialValue: _strategicType,
                        decoration: const InputDecoration(
                          labelText: 'Classification DDD',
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
                    Expanded(
                      child: DropdownButtonFormField<CapabilityMaturity>(
                        isExpanded: true,
                        initialValue: _maturity,
                        decoration: const InputDecoration(
                          labelText: 'Maturité',
                        ),
                        items: [
                          for (final m in CapabilityMaturity.values)
                            DropdownMenuItem(value: m, child: Text(m.label)),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _maturity = v);
                        },
                      ),
                    ),
                  ],
                ),
                if (parentCandidates.isNotEmpty)
                  DropdownButtonFormField<String?>(
                    initialValue: parentCandidates.any((c) => c.id == _parentId)
                        ? _parentId
                        : null,
                    decoration: const InputDecoration(
                      labelText: 'Capability parente L1 (optionnel)',
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('Aucune (Capability racine L1)'),
                      ),
                      for (final p in parentCandidates)
                        DropdownMenuItem<String?>(
                          value: p.id,
                          child: Text(p.name),
                        ),
                    ],
                    onChanged: (v) => setState(() => _parentId = v),
                  ),
                TextFormField(
                  controller: _ownerCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Owner Team / Direction métier',
                    hintText: 'Ex. Squad Checkout',
                  ),
                ),
                TextFormField(
                  controller: _descCtrl,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'Description',
                  ),
                ),
                if (widget.catalog.boundedContexts.isNotEmpty) ...[
                  Text(
                    'Bounded Contexts réalisant cette capability',
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final bc in widget.catalog.boundedContexts)
                        FilterChip(
                          label: Text(bc.name),
                          selected: _selectedBcIds.contains(bc.id),
                          onSelected: (selected) => setState(() {
                            if (selected) {
                              _selectedBcIds.add(bc.id);
                            } else {
                              _selectedBcIds.remove(bc.id);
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
          key: const ValueKey('ecap-save-btn'),
          onPressed: _submit,
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}
