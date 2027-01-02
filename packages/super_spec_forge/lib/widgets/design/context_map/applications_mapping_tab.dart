/// Onglet / Étape 4 « Applicatifs ↔ Bounded Contexts » de l'atelier
/// d'urbanisme : relie visuellement les Applications / Microservices existants
/// aux Bounded Contexts et Business Capabilities (liste + matrice croisée
/// Capabilities × Applicatifs) avant la projection C4 ([ApplicationsMappingTab]).
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:shortid/shortid.dart';

import '../../../ai/context_map_ai.dart';
import '../../../models/context_map_spec.dart';
import '../../../models/domain_catalog.dart';
import '../../../models/reverse_spec_moderation.dart';
import '../../../models/spec_forge_page_visibility.dart';
import '../../../models/system_capability.dart';
import '../../../services/context_map_moderation_tracker.dart';
import '../../reverse_spec_moderation_badge.dart';
import '../../spec_forge_glass.dart';
import '../../spec_forge_prism_scope.dart';
import '../applicatif_card.dart' show ApplicatifCapabilitiesChip;
import '../system_service_edit_dialog.dart';
import 'capability_map_tab.dart' show strategicTypeColor;
import 'context_map_filter_bar.dart';
import 'context_map_wizard_stepper.dart' show ContextMapFocusToggleButton;

enum _ApplicationsViewMode { list, matrix }

/// Vue dédiée à l'étape 4 (Applicatifs / Microservices) du stepper Context Map :
/// affiche l'inventaire des applicatifs, leurs Bounded Contexts et Business
/// Capabilities rattachées, des actions rapides sur les orphelins, ainsi qu'une
/// matrice croisée Capabilities × Applicatifs.
class ApplicationsMappingTab extends StatefulWidget {
  /// Crée la vue de rattachement Applicatifs ↔ Bounded Contexts.
  const ApplicationsMappingTab({
    required this.catalog,
    required this.onCatalogChanged,
    this.filters,
    this.filterDomainId,
    this.filterStrategicType,
    this.searchQuery = '',
    this.onOpenSystemsServices,
    this.onOpenServiceCapabilities,
    this.onSelectBoundedContext,
    this.onSelectCapability,
    this.focusedKeys = const <String>{},
    this.onToggleFocusItem,
    super.key,
  });

  /// Catalogue courant.
  final DomainCatalog catalog;

  /// Callback de persistance du catalogue mis à jour.
  final Future<void> Function(DomainCatalog next) onCatalogChanged;

  /// Filtres transverses globaux.
  final ContextMapFilterState? filters;

  /// Filtre domaine optionnel.
  final String? filterDomainId;

  /// Filtre stratégique optionnel (filtre les BC affichés en rattachement).
  final CapabilityStrategicType? filterStrategicType;

  /// Filtre texte.
  final String searchQuery;

  /// Ouvre l'atelier complet « Applicatifs » pour un domaine donné.
  final ValueChanged<String>? onOpenSystemsServices;

  /// Ouvre directement la page « Fonctions applicatives » d'un applicatif donné
  /// (`domainId`, `serviceId`).
  final void Function(String domainId, String serviceId)?
      onOpenServiceCapabilities;

  /// Navigation vers un Bounded Context donné.
  final ValueChanged<String>? onSelectBoundedContext;

  /// Navigation vers la Capability Map (filtrée/centrée sur une capability).
  final ValueChanged<String>? onSelectCapability;

  /// Clés (`focusKey`) des éléments ciblés dans le focus prioritaire IA.
  final Set<String> focusedKeys;

  /// Callback basculant l'inclusion d'un élément dans le focus prioritaire IA.
  final ValueChanged<ContextMapFocusItem>? onToggleFocusItem;

  @override
  State<ApplicationsMappingTab> createState() => _ApplicationsMappingTabState();
}

class _ApplicationsMappingTabState extends State<ApplicationsMappingTab> {
  _ApplicationsViewMode _viewMode = _ApplicationsViewMode.list;
  bool _matrixHideInfra = false;
  bool _matrixHideExternal = false;

  DomainCatalog get catalog => widget.catalog;
  Future<void> Function(DomainCatalog next) get onCatalogChanged =>
      widget.onCatalogChanged;

  Future<void> _editService(
    BuildContext context,
    Microservice service,
    FunctionalDomain domain,
  ) async {
    final result = await showSystemServiceEditDialog(
      context: context,
      catalog: catalog,
      domain: domain,
      existing: service,
    );
    if (result == null) return;
    await onCatalogChanged(
      catalog.copyWith(
        microservices: [
          for (final item in catalog.microservices)
            if (item.id == result.service.id) result.service else item,
        ],
        boundedContexts: result.applyBoundedContexts(
          catalog.boundedContexts,
          domainId: domain.id,
        ),
        enterpriseCapabilities: result.applyEnterpriseCapabilities(
          catalog.enterpriseCapabilities,
        ),
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> _quickAttachToBc(
    BuildContext context,
    Microservice service,
    BoundedContext targetBc,
  ) async {
    if (targetBc.systemIds.contains(service.id)) return;
    final nextBcs = <BoundedContext>[
      for (final bc in catalog.boundedContexts)
        if (bc.id == targetBc.id)
          bc.copyWith(systemIds: [...bc.systemIds, service.id])
        else
          bc,
    ];
    await onCatalogChanged(
      catalog.copyWith(
        boundedContexts: nextBcs,
        updatedAt: DateTime.now().toUtc(),
      ),
    );
    if (!context.mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            '« ${service.name} » rattaché au Bounded Context « ${targetBc.name} ».',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _quickCreateBcForService(
    BuildContext context,
    Microservice service,
    FunctionalDomain domain,
  ) async {
    final existingCodes = catalog
        .boundedContextsForDomain(domain.id)
        .map((bc) => bc.code.toLowerCase())
        .toSet();
    var code = service.serviceCode.toLowerCase();
    var suffix = 2;
    while (existingCodes.contains(code)) {
      code = '${service.serviceCode.toLowerCase()}-$suffix';
      suffix++;
    }
    final created = BoundedContext(
      id: 'bc_${shortid.generate()}',
      domainId: domain.id,
      code: code,
      name: service.name,
      description: service.description,
      systemIds: <String>[service.id],
    );
    await onCatalogChanged(
      catalog.copyWith(
        boundedContexts: [...catalog.boundedContexts, created],
        updatedAt: DateTime.now().toUtc(),
      ),
    );
    if (!context.mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            'Bounded Context « ${created.name} » créé et relié à « ${service.name} ».',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final f =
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
    final q = f.searchQuery.trim().toLowerCase();

    final services = catalog.microservices.where((s) {
      if (f.domainIds.isNotEmpty && !f.domainIds.contains(s.domainId)) {
        return false;
      }
      if (f.systemKinds.isNotEmpty && !f.systemKinds.contains(s.kind)) {
        return false;
      }
      final linkedBcs = catalog.boundedContextsForService(s.id);
      if (f.boundedContextIds.isNotEmpty &&
          !linkedBcs.any((bc) => f.boundedContextIds.contains(bc.id))) {
        return false;
      }
      if (f.strategicTypes.isNotEmpty) {
        final matchesBcType = linkedBcs.any(
          (bc) => f.strategicTypes.contains(bc.strategicType),
        );
        final matchesCapType = s.capabilities.any(
          (c) => f.strategicTypes.contains(c.strategicType),
        );
        if (!matchesBcType && !matchesCapType) return false;
      }
      if (f.ownerTeams.isNotEmpty) {
        final matchesTeam = linkedBcs.any(
          (bc) => f.matchesOwnerTeam(bc.ownerTeam),
        );
        if (!matchesTeam) return false;
      }
      if (f.maturities.isNotEmpty &&
          !s.capabilities.any((c) => f.maturities.contains(c.maturity))) {
        return false;
      }
      if (f.unlinkedOnly && (s.kind.isExternal || linkedBcs.isNotEmpty)) {
        return false;
      }
      if (f.onlyPendingModeration) {
        final selfPending = catalog.reverseSpecModeration.hasPendingFor(
          ReverseSpecArtifactKind.system,
          s.id,
        );
        final fnPending =
            ContextMapModerationTracker.pendingFunctionsCountForService(
              catalog.reverseSpecModeration,
              s,
            ) >
            0;
        if (!selfPending && !fnPending) return false;
      }
      if (q.isEmpty) return true;
      return s.name.toLowerCase().contains(q) ||
          s.serviceCode.toLowerCase().contains(q) ||
          s.kind.label.toLowerCase().contains(q) ||
          s.vendor.toLowerCase().contains(q) ||
          s.description.toLowerCase().contains(q);
    }).toList();

    final orphanCount = services
        .where(
          (s) =>
              !s.kind.isExternal &&
              catalog.boundedContextsForService(s.id).isEmpty,
        )
        .length;

    return Column(
      key: const ValueKey('context-map-applications-tab'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Wrap(
            spacing: 12,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Applicatifs (Application Components) ↔ Bounded Contexts',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '${services.length} applicatif(s)'
                    '${orphanCount > 0 ? ' · $orphanCount interne(s) non rattaché(s) à un Bounded Context' : ' · tous les internes sont rattachés'}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SegmentedButton<_ApplicationsViewMode>(
                    key: const ValueKey('apps-mapping-view-toggle'),
                    style: SegmentedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    segments: const [
                      ButtonSegment<_ApplicationsViewMode>(
                        value: _ApplicationsViewMode.list,
                        icon: Icon(Icons.view_agenda_outlined, size: 15),
                        label: Text('Liste'),
                      ),
                      ButtonSegment<_ApplicationsViewMode>(
                        value: _ApplicationsViewMode.matrix,
                        icon: Icon(Icons.grid_on_rounded, size: 15),
                        label: Text('Matrice Cap. × Apps'),
                      ),
                    ],
                    selected: <_ApplicationsViewMode>{_viewMode},
                    onSelectionChanged: (s) =>
                        setState(() => _viewMode = s.first),
                  ),
                  if (widget.onOpenSystemsServices != null &&
                      catalog.domains.isNotEmpty)
                    FilledButton.tonalIcon(
                      key: const ValueKey('context-map-open-systems-btn'),
                      onPressed: () => widget.onOpenSystemsServices!(
                        f.domainIds.firstOrNull ?? catalog.domains.first.id,
                      ),
                      icon: const Icon(Icons.open_in_new, size: 16),
                      label: const Text('Ouvrir l’atelier Applicatifs'),
                    ),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: _viewMode == _ApplicationsViewMode.matrix
              ? _buildCapabilitiesMatrix(context, services, f)
              : services.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 10,
                      children: [
                        Icon(
                          Icons.apps_outlined,
                          size: 40,
                          color: colors.outline,
                        ),
                        Text(
                          'Aucun applicatif recensé.',
                          style: theme.textTheme.titleSmall,
                        ),
                        Text(
                          'Déclarez vos Fronts, BFF, Microservices, Tools OSS et Apps externes '
                          'dans l’atelier Applicatifs.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: services.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final svc = services[index];
                    final domain = catalog.domains
                        .where((d) => d.id == svc.domainId)
                        .firstOrNull;
                    final domainBcs = catalog
                        .boundedContextsForDomain(svc.domainId)
                        .where(
                          (bc) =>
                              f.strategicTypes.isEmpty ||
                              f.strategicTypes.contains(bc.strategicType),
                        )
                        .toList();
                    final techStack = catalog.techStackForService(svc);
                    final assignedBcs = domainBcs
                        .where((bc) => bc.systemIds.contains(svc.id))
                        .toList();

                    return PrismCardExpertScope(
                      toggleKey: ValueKey('prism-card-expert-app-${svc.id}'),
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
                                  descriptor: SpecForgePageVisibilityCatalog
                                      .contextMapWizard,
                                  notionId: ContextMapWizardNotions
                                      .technicalCodesAndIds,
                                ));
                        final subtitleParts = <String>[
                          if (showTechCodes) svc.serviceCode,
                          if (domain != null) domain.name,
                          if (!cardIsLight && techStack != null) techStack.name,
                          if (svc.vendor.isNotEmpty) svc.vendor,
                        ];

                        final svcMod = catalog.reverseSpecModeration.entryFor(
                          ReverseSpecArtifactKind.system,
                          svc.id,
                        );
                        final svcModStyle = moderationCardDecoration(
                          svcMod,
                          colors,
                        );
                        final pendingFnCount =
                            ContextMapModerationTracker.pendingFunctionsCountForService(
                              catalog.reverseSpecModeration,
                              svc,
                            );

                        final svcFocusItem = ContextMapFocusItem(
                          kind: ContextMapFocusKind.application,
                          id: svc.id,
                          label: svc.name,
                          subtitle: svc.serviceCode,
                        );
                        final isSvcFocused = widget.focusedKeys.contains(
                          svcFocusItem.focusKey,
                        );

                        return Card(
                          key: ValueKey('app-mapping-card-${svc.id}'),
                          elevation: 0,
                          clipBehavior: Clip.antiAlias,
                          margin: EdgeInsets.zero,
                          color: isSvcFocused
                              ? colors.primaryContainer.withValues(alpha: 0.22)
                              : svcModStyle.cardBg,
                          shape: RoundedRectangleBorder(
                            borderRadius: SpecForgeGlass.borderRadius,
                            side: BorderSide(
                              color: isSvcFocused
                                  ? colors.primary
                                  : (svcModStyle.cardBorder ??
                                        SpecForgeGlass.border(colors)),
                              width: isSvcFocused
                                  ? 1.8
                                  : svcModStyle.borderWidth,
                            ),
                          ),
                          child: InkWell(
                            onTap: widget.onToggleFocusItem == null
                                ? null
                                : () => widget.onToggleFocusItem!(svcFocusItem),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                spacing: 8,
                                children: [
                                Row(
                                  spacing: 8,
                                  children: [
                                    Chip(
                                      visualDensity: VisualDensity.compact,
                                      label: Text(svc.kind.shortLabel),
                                    ),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Wrap(
                                            spacing: 8,
                                            runSpacing: 4,
                                            crossAxisAlignment:
                                                WrapCrossAlignment.center,
                                            children: [
                                              Text(
                                                svc.name,
                                                style: theme
                                                    .textTheme
                                                    .titleSmall
                                                    ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                              ),
                                              if (svcMod != null)
                                                ReverseSpecModerationBadge(
                                                  entry: svcMod,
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
                                                                        .system,
                                                                artifactId:
                                                                    svc.id,
                                                                status: status,
                                                                reviewerNote:
                                                                    reviewerNote,
                                                              );
                                                          await onCatalogChanged(
                                                            catalog.copyWith(
                                                              reverseSpecModeration:
                                                                  nextReg,
                                                              updatedAt:
                                                                  DateTime.now()
                                                                      .toUtc(),
                                                            ),
                                                          );
                                                        }
                                                      : null,
                                                ),
                                              if (pendingFnCount > 0)
                                                Tooltip(
                                                  message:
                                                      '$pendingFnCount fonction(s) applicative(s) en attente de modération sur cet applicatif',
                                                  child: Container(
                                                    key: ValueKey(
                                                      'app-pending-fn-${svc.id}',
                                                    ),
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                          horizontal: 7,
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
                                                            8,
                                                          ),
                                                    ),
                                                    child: Text(
                                                      '$pendingFnCount fn. à modérer',
                                                      style: theme
                                                          .textTheme
                                                          .labelSmall
                                                          ?.copyWith(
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
                                          ),
                                          if (subtitleParts.isNotEmpty)
                                            Text(
                                              subtitleParts.join(' · '),
                                              style: theme.textTheme.labelSmall
                                                  ?.copyWith(
                                                    color:
                                                        colors.onSurfaceVariant,
                                                  ),
                                            ),
                                          if (cardIsExpert)
                                            Text(
                                              'id: ${svc.id} · code: ${svc.serviceCode} · kind: ${svc.kind.name} · ${svc.capabilities.length} fn.',
                                              key: ValueKey(
                                                'app-expert-meta-${svc.id}',
                                              ),
                                              style: theme.textTheme.labelSmall
                                                  ?.copyWith(
                                                    fontFamily: 'monospace',
                                                    fontSize: 10,
                                                    color:
                                                        colors.onSurfaceVariant,
                                                  ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    if ((cardRoleExpert || cardIsExpert) &&
                                        !svc.kind.isExternal &&
                                        assignedBcs.isEmpty)
                                      Container(
                                        key: ValueKey(
                                          'app-orphan-badge-${svc.id}',
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: colors.errorContainer
                                              .withValues(alpha: 0.6),
                                          borderRadius: BorderRadius.circular(
                                            999,
                                          ),
                                        ),
                                        child: Text(
                                          'Non rattaché',
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                                color: colors.onErrorContainer,
                                                fontWeight: FontWeight.w600,
                                              ),
                                        ),
                                      ),
                                    if (widget.onToggleFocusItem != null)
                                      ContextMapFocusToggleButton(
                                        item: svcFocusItem,
                                        isFocused: isSvcFocused,
                                        onToggle: () => widget
                                            .onToggleFocusItem!(svcFocusItem),
                                      ),
                                    if (cardCanEdit && domain != null)
                                      IconButton(
                                        key: ValueKey(
                                          'app-mapping-edit-btn-${svc.id}',
                                        ),
                                        tooltip: 'Modifier l’applicatif',
                                        visualDensity: VisualDensity.compact,
                                        icon: const Icon(
                                          Icons.edit_outlined,
                                          size: 16,
                                        ),
                                        onPressed: () => _editService(
                                          context,
                                          svc,
                                          domain,
                                        ),
                                      ),
                                    expertToggle,
                                    if (widget.onOpenServiceCapabilities != null)
                                      ApplicatifCapabilitiesChip(
                                        key: ValueKey(
                                          'app-mapping-capabilities-btn-${svc.id}',
                                        ),
                                        service: svc,
                                        onPressed: () =>
                                            widget.onOpenServiceCapabilities!(
                                              svc.domainId,
                                              svc.id,
                                            ),
                                      ),
                                    if (widget.onOpenSystemsServices != null)
                                      IconButton(
                                        tooltip: 'Ouvrir dans Applicatifs',
                                        icon: const Icon(
                                          Icons.open_in_new,
                                          size: 16,
                                        ),
                                        onPressed: () =>
                                            widget.onOpenSystemsServices!(
                                              svc.domainId,
                                            ),
                                      ),
                                  ],
                                ),
                                if (!cardIsLight &&
                                    svc.description.trim().isNotEmpty)
                                  Text(
                                    svc.description,
                                    style: theme.textTheme.bodySmall,
                                  ),
                                if (domainBcs.isEmpty)
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        'Aucun Bounded Context dans le domaine « ${domain?.name ?? svc.domainId} ».',
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              color: colors.onSurfaceVariant,
                                            ),
                                      ),
                                      if (cardCanEdit &&
                                          domain != null &&
                                          !svc.kind.isExternal)
                                        ActionChip(
                                          key: ValueKey(
                                            'app-quick-create-bc-${svc.id}',
                                          ),
                                          visualDensity: VisualDensity.compact,
                                          avatar: const Icon(
                                            Icons.add_circle_outline_rounded,
                                            size: 14,
                                          ),
                                          label: const Text('Créer un BC'),
                                          onPressed: () =>
                                              _quickCreateBcForService(
                                                context,
                                                svc,
                                                domain,
                                              ),
                                        ),
                                    ],
                                  )
                                else if (assignedBcs.isEmpty)
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        'Aucun Bounded Context rattaché.',
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              color: colors.onSurfaceVariant,
                                            ),
                                      ),
                                      if (cardCanEdit &&
                                          domain != null &&
                                          !svc.kind.isExternal) ...[
                                        PopupMenuButton<BoundedContext>(
                                          key: ValueKey(
                                            'app-quick-attach-bc-${svc.id}',
                                          ),
                                          tooltip:
                                              'Rattacher à un Bounded Context existant',
                                          onSelected: (bc) => _quickAttachToBc(
                                            context,
                                            svc,
                                            bc,
                                          ),
                                          itemBuilder: (_) => [
                                            for (final bc in domainBcs)
                                              PopupMenuItem<BoundedContext>(
                                                value: bc,
                                                child: Text(
                                                  '${bc.name} (${bc.strategicType.label})',
                                                ),
                                              ),
                                          ],
                                          child: Chip(
                                            visualDensity:
                                                VisualDensity.compact,
                                            avatar: const Icon(
                                              Icons.link_rounded,
                                              size: 14,
                                            ),
                                            label: const Text(
                                              'Rattacher à un BC',
                                            ),
                                          ),
                                        ),
                                        ActionChip(
                                          key: ValueKey(
                                            'app-quick-create-bc-${svc.id}',
                                          ),
                                          visualDensity: VisualDensity.compact,
                                          avatar: const Icon(
                                            Icons.add_circle_outline_rounded,
                                            size: 14,
                                          ),
                                          label: const Text('Créer un BC'),
                                          onPressed: () =>
                                              _quickCreateBcForService(
                                                context,
                                                svc,
                                                domain,
                                              ),
                                        ),
                                      ],
                                    ],
                                  )
                                else
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        'Bounded Contexts :',
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              color: colors.onSurfaceVariant,
                                            ),
                                      ),
                                      for (final bc in assignedBcs)
                                        ActionChip(
                                          key: ValueKey(
                                            'app-map-bc-${svc.id}-${bc.id}',
                                          ),
                                          visualDensity: VisualDensity.compact,
                                          avatar: CircleAvatar(
                                            radius: 6,
                                            backgroundColor: strategicTypeColor(
                                              bc.strategicType,
                                              colors,
                                            ),
                                          ),
                                          label: Text(bc.name),
                                          onPressed:
                                              widget.onSelectBoundedContext ==
                                                  null
                                              ? null
                                              : () => widget
                                                    .onSelectBoundedContext!(
                                                      bc.id,
                                                    ),
                                        ),
                                    ],
                                  ),
                                Builder(
                                  builder: (context) {
                                    final realizedCaps = catalog
                                        .enterpriseCapabilitiesForService(
                                          svc.id,
                                        );
                                    if (realizedCaps.isEmpty) {
                                      return const SizedBox.shrink();
                                    }
                                    final svcCapIds = <String>{
                                      for (final c in svc.capabilities) c.id,
                                    };
                                    return Wrap(
                                      key: ValueKey(
                                        'app-map-biz-caps-${svc.id}',
                                      ),
                                      spacing: 6,
                                      runSpacing: 6,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Text(
                                          'Business Capabilities :',
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                                color: colors.onSurfaceVariant,
                                              ),
                                        ),
                                        for (final cap in realizedCaps)
                                          ActionChip(
                                            key: ValueKey(
                                              'app-map-cap-${svc.id}-${cap.id}',
                                            ),
                                            visualDensity:
                                                VisualDensity.compact,
                                            avatar: Icon(
                                              cap.linkedSystemCapabilityIds.any(
                                                    svcCapIds.contains,
                                                  )
                                                  ? Icons.verified_outlined
                                                  : Icons.grid_view_rounded,
                                              size: 14,
                                              color: strategicTypeColor(
                                                cap.strategicType,
                                                colors,
                                              ),
                                            ),
                                            label: Text(cap.name),
                                            tooltip:
                                                cap.linkedSystemCapabilityIds
                                                    .any(svcCapIds.contains)
                                                ? '${cap.name} (${cap.strategicType.label}) · Realization directe + BC'
                                                : '${cap.name} (${cap.strategicType.label}) · Via Bounded Context',
                                            onPressed:
                                                widget.onSelectCapability ==
                                                    null
                                                ? null
                                                : () => widget
                                                      .onSelectCapability!(
                                                        cap.id,
                                                      ),
                                          ),
                                      ],
                                    );
                                  },
                                ),
                              ],
                            ),
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildCapabilitiesMatrix(
    BuildContext context,
    List<Microservice> services,
    ContextMapFilterState f,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final allCaps = catalog.enterpriseCapabilities.where((c) {
      if (!c.isActive) return false;
      if (f.strategicTypes.isNotEmpty &&
          !f.strategicTypes.contains(c.strategicType)) {
        return false;
      }
      if (f.maturities.isNotEmpty && !f.maturities.contains(c.maturity)) {
        return false;
      }
      if (f.domainIds.isNotEmpty) {
        final matchesDomain =
            c.linkedDomainIds.any(f.domainIds.contains) ||
            c.linkedBoundedContextIds.any(
              (bcId) => f.domainIds.contains(
                catalog.boundedContextById(bcId)?.domainId,
              ),
            );
        if (!matchesDomain) return false;
      }
      return true;
    }).toList();

    final infraCount = services.where((s) => s.kind.isInfrastructure).length;
    final externalCount = services.where((s) => s.kind.isExternal).length;
    final matrixServices = services.where((s) {
      if (_matrixHideInfra && s.kind.isInfrastructure) return false;
      if (_matrixHideExternal && s.kind.isExternal) return false;
      return true;
    }).toList();

    if (allCaps.isEmpty || services.isEmpty) {
      return Center(
        key: const ValueKey('apps-capabilities-matrix-empty'),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 8,
            children: [
              Icon(Icons.grid_on_rounded, size: 40, color: colors.outline),
              Text(
                allCaps.isEmpty
                    ? 'Aucune Business Capability déclarée pour construire la matrice.'
                    : 'Aucun applicatif recensé pour construire la matrice.',
                style: theme.textTheme.titleSmall,
                textAlign: TextAlign.center,
              ),
              Text(
                'Déclarez vos Business Capabilities à l’étape 1 et vos applicatifs pour visualiser la couverture, les trous et les doublons.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    // Ordonner L1 puis leurs enfants L2
    final roots = allCaps.where((c) => c.isRoot).toList();
    final childrenByParent = <String, List<EnterpriseCapability>>{};
    for (final c in allCaps) {
      if (!c.isRoot && c.parentCapabilityId != null) {
        childrenByParent
            .putIfAbsent(c.parentCapabilityId!, () => <EnterpriseCapability>[])
            .add(c);
      }
    }
    final orderedCaps = <({EnterpriseCapability cap, bool isChild})>[];
    final placed = <String>{};
    for (final root in roots) {
      if (placed.add(root.id)) {
        orderedCaps.add((cap: root, isChild: false));
      }
      for (final sub in childrenByParent[root.id] ?? const []) {
        if (placed.add(sub.id)) {
          orderedCaps.add((cap: sub, isChild: true));
        }
      }
    }
    for (final cap in allCaps) {
      if (placed.add(cap.id)) {
        orderedCaps.add((cap: cap, isChild: !cap.isRoot));
      }
    }

    // Précalcul des relations par (capId, svcId)
    final serviceBcs = <String, Set<String>>{
      for (final svc in matrixServices)
        svc.id: {for (final bc in catalog.boundedContextsForService(svc.id)) bc.id},
    };
    final serviceSysCapIds = <String, Map<String, SystemCapability>>{
      for (final svc in matrixServices)
        svc.id: {for (final sc in svc.capabilities) sc.id: sc},
    };
    final capBcIds = <String, Set<String>>{
      for (final cap in allCaps)
        cap.id: {
          ...cap.linkedBoundedContextIds,
          for (final bc in catalog.boundedContexts)
            if (bc.capabilityIds.contains(cap.id)) bc.id,
        },
    };

    ({bool viaBc, List<SystemCapability> directCaps}) cellFor(
      EnterpriseCapability cap,
      Microservice svc,
    ) {
      final viaBc = (capBcIds[cap.id] ?? const <String>{}).any(
        (serviceBcs[svc.id] ?? const <String>{}).contains,
      );
      final svcCaps = serviceSysCapIds[svc.id] ?? const <String, SystemCapability>{};
      final direct = <SystemCapability>[
        for (final id in cap.linkedSystemCapabilityIds)
          if (svcCaps[id] != null) svcCaps[id]!,
      ];
      return (viaBc: viaBc, directCaps: direct);
    }

    final coveredCountByService = <String, int>{
      for (final svc in matrixServices)
        svc.id: orderedCaps
            .where((row) {
              final c = cellFor(row.cap, svc);
              return c.viaBc || c.directCaps.isNotEmpty;
            })
            .length,
    };

    return Column(
      key: const ValueKey('apps-capabilities-matrix'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
          child: Wrap(
            spacing: 12,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _matrixLegendItem(
                    context,
                    badge: 'BC+R',
                    color: SpecForgeGlass.tone(Colors.green.shade700, colors),
                    label: 'Bounded Context + Realization directe',
                  ),
                  _matrixLegendItem(
                    context,
                    badge: 'R',
                    color: colors.primary,
                    label: 'Realization directe (Fonction applicative)',
                  ),
                  _matrixLegendItem(
                    context,
                    badge: 'BC',
                    color: colors.secondary,
                    label: 'Couverture via Bounded Context',
                  ),
                  _matrixLegendItem(
                    context,
                    badge: 'Doublon',
                    color: SpecForgeGlass.tone(Colors.deepOrange.shade700, colors),
                    label: '2+ applicatifs internes de même type sur la capability',
                  ),
                ],
              ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilterChip(
                    key: const ValueKey('matrix-toggle-hide-infra'),
                    visualDensity: VisualDensity.compact,
                    avatar: const Icon(Icons.storage_rounded, size: 15),
                    label: Text(
                      infraCount > 0
                          ? 'Masquer Données & Infra ($infraCount)'
                          : 'Masquer Données & Infra',
                    ),
                    tooltip:
                        'Masque les bases de données, brokers/bus et outils open-source des colonnes de la matrice',
                    selected: _matrixHideInfra,
                    onSelected: (v) => setState(() => _matrixHideInfra = v),
                  ),
                  FilterChip(
                    key: const ValueKey('matrix-toggle-hide-external'),
                    visualDensity: VisualDensity.compact,
                    avatar: const Icon(Icons.public_off_rounded, size: 15),
                    label: Text(
                      externalCount > 0
                          ? 'Masquer Externes ($externalCount)'
                          : 'Masquer Externes',
                    ),
                    tooltip:
                        'Masque les applications et APIs externes des colonnes de la matrice',
                    selected: _matrixHideExternal,
                    onSelected: (v) => setState(() => _matrixHideExternal = v),
                  ),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: matrixServices.isEmpty
              ? Center(
                  key: const ValueKey('apps-capabilities-matrix-filtered-empty'),
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 10,
                      children: [
                        Icon(
                          Icons.filter_alt_off_outlined,
                          size: 36,
                          color: colors.outline,
                        ),
                        Text(
                          'Toutes les colonnes sont masquées par les filtres rapides de la matrice.',
                          style: theme.textTheme.titleSmall,
                          textAlign: TextAlign.center,
                        ),
                        FilledButton.tonalIcon(
                          key: const ValueKey('matrix-reset-toggles-btn'),
                          onPressed: () => setState(() {
                            _matrixHideInfra = false;
                            _matrixHideExternal = false;
                          }),
                          icon: const Icon(Icons.visibility_outlined, size: 16),
                          label: const Text('Réafficher toutes les colonnes'),
                        ),
                      ],
                    ),
                  ),
                )
              : Padding(
                  padding: const EdgeInsets.all(16),
                  child: _FrozenCapabilitiesMatrix(
                    orderedCaps: orderedCaps,
                    services: matrixServices,
                    childrenByParent: childrenByParent,
                    coveredCountByService: coveredCountByService,
                    cellFor: cellFor,
                    onSelectCapability: widget.onSelectCapability,
                    onOpenServiceCapabilities: widget.onOpenServiceCapabilities,
                  ),
                ),
        ),
      ],
    );
  }

  Widget _matrixLegendItem(
    BuildContext context, {
    required String badge,
    required Color color,
    required String label,
  }) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 5,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: color.withValues(alpha: 0.45)),
          ),
          child: Text(
            badge,
            style: theme.textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Text(label, style: theme.textTheme.labelSmall),
      ],
    );
  }
}

typedef _MatrixCellData = ({bool viaBc, List<SystemCapability> directCaps});

typedef _MatrixRowSummary = ({
  List<({Microservice service, String linkLabel})> realizing,
  Map<DomainSystemKind, List<Microservice>> overlappingByKind,
  bool hasOverlap,
});

/// Matrice croisée Capabilities × Applicatifs avec première ligne (en-têtes)
/// et première colonne (« Business Capability ») figées, ainsi que barres de
/// défilement horizontale et verticale toujours visibles.
class _FrozenCapabilitiesMatrix extends StatefulWidget {
  const _FrozenCapabilitiesMatrix({
    required this.orderedCaps,
    required this.services,
    required this.childrenByParent,
    required this.coveredCountByService,
    required this.cellFor,
    this.onSelectCapability,
    this.onOpenServiceCapabilities,
  });

  final List<({EnterpriseCapability cap, bool isChild})> orderedCaps;
  final List<Microservice> services;
  final Map<String, List<EnterpriseCapability>> childrenByParent;
  final Map<String, int> coveredCountByService;
  final _MatrixCellData Function(EnterpriseCapability cap, Microservice svc)
  cellFor;
  final ValueChanged<String>? onSelectCapability;
  final void Function(String domainId, String serviceId)?
  onOpenServiceCapabilities;

  @override
  State<_FrozenCapabilitiesMatrix> createState() =>
      _FrozenCapabilitiesMatrixState();
}

class _FrozenCapabilitiesMatrixState extends State<_FrozenCapabilitiesMatrix> {
  static const double _headingHeight = 64.0;
  static const double _rowHeight = 50.0;
  static const double _scrollbarGutter = 14.0;

  final ScrollController _headerHController = ScrollController();
  final ScrollController _bodyHController = ScrollController();
  final ScrollController _frozenColVController = ScrollController();
  final ScrollController _bodyVController = ScrollController();

  bool _syncingHorizontal = false;
  bool _syncingVertical = false;

  @override
  void initState() {
    super.initState();
    _headerHController.addListener(_onHeaderHScroll);
    _bodyHController.addListener(_onBodyHScroll);
    _frozenColVController.addListener(_onFrozenColVScroll);
    _bodyVController.addListener(_onBodyVScroll);
  }

  @override
  void dispose() {
    _headerHController.removeListener(_onHeaderHScroll);
    _bodyHController.removeListener(_onBodyHScroll);
    _frozenColVController.removeListener(_onFrozenColVScroll);
    _bodyVController.removeListener(_onBodyVScroll);
    _headerHController.dispose();
    _bodyHController.dispose();
    _frozenColVController.dispose();
    _bodyVController.dispose();
    super.dispose();
  }

  void _onHeaderHScroll() =>
      _syncScroll(_headerHController, _bodyHController, isHorizontal: true);

  void _onBodyHScroll() =>
      _syncScroll(_bodyHController, _headerHController, isHorizontal: true);

  void _onFrozenColVScroll() =>
      _syncScroll(_frozenColVController, _bodyVController, isHorizontal: false);

  void _onBodyVScroll() =>
      _syncScroll(_bodyVController, _frozenColVController, isHorizontal: false);

  void _syncScroll(
    ScrollController source,
    ScrollController target, {
    required bool isHorizontal,
  }) {
    if (isHorizontal ? _syncingHorizontal : _syncingVertical) return;
    if (!source.hasClients || !target.hasClients) return;
    final targetPos = target.position;
    final desired = source.offset.clamp(
      targetPos.minScrollExtent,
      targetPos.maxScrollExtent,
    );
    if (targetPos.pixels == desired) return;
    if (isHorizontal) {
      _syncingHorizontal = true;
    } else {
      _syncingVertical = true;
    }
    try {
      target.jumpTo(desired);
    } finally {
      if (isHorizontal) {
        _syncingHorizontal = false;
      } else {
        _syncingVertical = false;
      }
    }
  }

  double _measureTextWidth(
    String text,
    TextStyle? style,
    TextStyle baseStyle,
    TextScaler textScaler,
  ) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: baseStyle.merge(style)),
      maxLines: 1,
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textScaler = MediaQuery.textScalerOf(context);
    final baseTextStyle = DefaultTextStyle.of(context).style;
    final noScrollbarsBehavior = ScrollConfiguration.of(
      context,
    ).copyWith(scrollbars: false);

    final gridBorderColor = colors.outlineVariant.withValues(alpha: 0.6);
    final freezeSeamColor = colors.outlineVariant;
    final headerBg = colors.surfaceContainer;
    final frozenColBg = colors.surfaceContainerLowest;

    final headerTextStyle = theme.textTheme.labelMedium?.copyWith(
      fontWeight: FontWeight.w700,
    );
    final rootCapStyle = theme.textTheme.bodySmall?.copyWith(
      fontWeight: FontWeight.w700,
    );
    final childCapStyle = theme.textTheme.bodySmall?.copyWith(
      fontWeight: FontWeight.w500,
    );
    final labelSmallStyle = theme.textTheme.labelSmall;

    // Précalcul des métriques de ligne (couverture + doublons).
    final rowSummaries = <_MatrixRowSummary>[];
    var anyOverlap = false;
    var maxRealizingCount = 0;
    for (final row in widget.orderedCaps) {
      final cap = row.cap;
      final realizing = <({Microservice service, String linkLabel})>[];
      for (final svc in widget.services) {
        final c = widget.cellFor(cap, svc);
        final hasDirect = c.directCaps.isNotEmpty;
        if (!c.viaBc && !hasDirect) continue;
        final linkLabel = c.viaBc && hasDirect
            ? 'BC+R'
            : (hasDirect ? 'R' : 'BC');
        realizing.add((service: svc, linkLabel: linkLabel));
      }
      final isLeaf = (widget.childrenByParent[cap.id] ?? const []).isEmpty;
      final internalByKind = <DomainSystemKind, List<Microservice>>{};
      for (final entry in realizing) {
        if (!entry.service.kind.isOffTheShelf) {
          internalByKind
              .putIfAbsent(entry.service.kind, () => <Microservice>[])
              .add(entry.service);
        }
      }
      final overlappingByKind = <DomainSystemKind, List<Microservice>>{
        if (isLeaf)
          for (final entry in internalByKind.entries)
            if (entry.value.length >= 2) entry.key: entry.value,
      };
      final hasOverlap = overlappingByKind.isNotEmpty;
      if (hasOverlap) anyOverlap = true;
      if (realizing.length > maxRealizingCount) {
        maxRealizingCount = realizing.length;
      }
      rowSummaries.add((
        realizing: realizing,
        overlappingByKind: overlappingByKind,
        hasOverlap: hasOverlap,
      ));
    }

    // Mesure des largeurs de colonnes pour un alignement parfait en-tête ↔ corps.
    var measuredFirstCol =
        _measureTextWidth(
          'Business Capability',
          headerTextStyle,
          baseTextStyle,
          textScaler,
        ) +
        30.0;
    for (final row in widget.orderedCaps) {
      final cap = row.cap;
      final w =
          (row.isChild ? 16.0 : 0.0) +
          8.0 +
          6.0 +
          _measureTextWidth(
            cap.name,
            row.isChild ? childCapStyle : rootCapStyle,
            baseTextStyle,
            textScaler,
          ) +
          6.0 +
          _measureTextWidth(
            cap.strategicType.label,
            labelSmallStyle,
            baseTextStyle,
            textScaler,
          ) +
          32.0;
      if (w > measuredFirstCol) measuredFirstCol = w;
    }

    final couvertureHeaderW =
        _measureTextWidth(
          'Couverture',
          headerTextStyle,
          baseTextStyle,
          textScaler,
        ) +
        28.0;
    final couvertureSampleW =
        _measureTextWidth(
          '$maxRealizingCount app.',
          labelSmallStyle,
          baseTextStyle,
          textScaler,
        ) +
        (anyOverlap
            ? 4.0 +
                  _measureTextWidth(
                    'Doublon',
                    labelSmallStyle?.copyWith(fontWeight: FontWeight.w700),
                    baseTextStyle,
                    textScaler,
                  ) +
                  12.0
            : 12.0) +
        28.0;
    final couvertureWidth = math
        .max(couvertureHeaderW, couvertureSampleW)
        .clamp(96.0, 260.0)
        .ceilToDouble();

    final serviceWidths = <double>[
      for (final svc in widget.services)
        () {
          final nameW = _measureTextWidth(
            svc.name,
            headerTextStyle,
            baseTextStyle,
            textScaler,
          );
          final hasWarn = (widget.coveredCountByService[svc.id] ?? 0) >= 5;
          final kindW =
              _measureTextWidth(
                svc.kind.shortLabel,
                labelSmallStyle,
                baseTextStyle,
                textScaler,
              ) +
              (hasWarn ? 18.0 : 0.0);
          return (math.max(nameW, kindW) + 28.0)
              .clamp(86.0, 240.0)
              .ceilToDouble();
        }(),
    ];

    final scrollableColsWidth =
        couvertureWidth + serviceWidths.fold<double>(0.0, (a, b) => a + b);
    final bodyContentHeight = widget.orderedCaps.length * _rowHeight;

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 1200.0;
        final maxH = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : 600.0;
        final maxFirstColWidth = maxW >= 600
            ? (maxW * 0.42).clamp(200.0, 440.0)
            : math.max(100.0, maxW * 0.45);
        final firstColWidth = measuredFirstCol
            .clamp(math.min(180.0, maxFirstColWidth), maxFirstColWidth)
            .ceilToDouble();

        final innerMaxW = math.max(0.0, maxW - 2.0);
        final innerMaxH = math.max(0.0, maxH - 2.0);
        var needsH = firstColWidth + scrollableColsWidth > innerMaxW;
        var needsV = _headingHeight + bodyContentHeight > innerMaxH;
        if (needsV &&
            !needsH &&
            firstColWidth + scrollableColsWidth + _scrollbarGutter >
                innerMaxW) {
          needsH = true;
        }
        if (needsH &&
            !needsV &&
            _headingHeight + bodyContentHeight + _scrollbarGutter > innerMaxH) {
          needsV = true;
        }

        final vGutter = needsV ? _scrollbarGutter : 0.0;
        final hGutter = needsH ? _scrollbarGutter : 0.0;
        final frameWidth = math.min(
          maxW,
          firstColWidth + scrollableColsWidth + vGutter + 2.0,
        );
        final frameHeight = math.min(
          maxH,
          _headingHeight + bodyContentHeight + hGutter + 2.0,
        );

        return Align(
          alignment: Alignment.topLeft,
          child: Container(
            width: frameWidth,
            height: frameHeight,
            decoration: BoxDecoration(
              color: SpecForgeGlass.fill(colors),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: gridBorderColor),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(9),
              child: Column(
                children: [
                  // Ligne d'en-tête figée (colonne 0 figée + en-têtes scrollables)
                  SizedBox(
                    height: _headingHeight,
                    child: Row(
                      children: [
                        // Coin supérieur gauche figé
                        Container(
                          key: const ValueKey('matrix-frozen-corner'),
                          width: firstColWidth,
                          height: _headingHeight,
                          alignment: Alignment.centerLeft,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          decoration: BoxDecoration(
                            color: headerBg,
                            border: Border(
                              right: BorderSide(
                                color: freezeSeamColor,
                                width: 1.5,
                              ),
                              bottom: BorderSide(
                                color: freezeSeamColor,
                                width: 1.5,
                              ),
                            ),
                          ),
                          child: Text(
                            'Business Capability',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: headerTextStyle,
                          ),
                        ),
                        // En-têtes des colonnes (figés verticalement, synchronisés horizontalement)
                        Expanded(
                          child: Container(
                            key: const ValueKey('matrix-frozen-header-row'),
                            height: _headingHeight,
                            decoration: BoxDecoration(
                              color: headerBg,
                              border: Border(
                                bottom: BorderSide(
                                  color: freezeSeamColor,
                                  width: 1.5,
                                ),
                              ),
                            ),
                            padding: EdgeInsets.only(right: vGutter),
                            child: ScrollConfiguration(
                              behavior: noScrollbarsBehavior,
                              child: SingleChildScrollView(
                                key: const ValueKey('matrix-header-h-scroll'),
                                controller: _headerHController,
                                scrollDirection: Axis.horizontal,
                                physics: const ClampingScrollPhysics(),
                                child: Row(
                                  children: [
                                    _buildHeaderCell(
                                      width: couvertureWidth,
                                      borderColor: gridBorderColor,
                                      isLast: widget.services.isEmpty,
                                      child: Text(
                                        'Couverture',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: headerTextStyle,
                                      ),
                                    ),
                                    for (
                                      var sIdx = 0;
                                      sIdx < widget.services.length;
                                      sIdx++
                                    )
                                      _buildServiceHeaderCell(
                                        context,
                                        svc: widget.services[sIdx],
                                        width: serviceWidths[sIdx],
                                        borderColor: gridBorderColor,
                                        isLast:
                                            sIdx == widget.services.length - 1,
                                        headerTextStyle: headerTextStyle,
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Zone inférieure : colonne 0 figée + corps scrollable (H + V)
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Première colonne figée (synchronisée verticalement)
                        Container(
                          key: const ValueKey('matrix-frozen-first-column'),
                          width: firstColWidth,
                          decoration: BoxDecoration(
                            color: frozenColBg,
                            border: Border(
                              right: BorderSide(
                                color: freezeSeamColor,
                                width: 1.5,
                              ),
                            ),
                          ),
                          padding: EdgeInsets.only(bottom: hGutter),
                          child: Material(
                            color: Colors.transparent,
                            child: ScrollConfiguration(
                              behavior: noScrollbarsBehavior,
                              child: SingleChildScrollView(
                                key: const ValueKey(
                                  'matrix-frozen-col-v-scroll',
                                ),
                                controller: _frozenColVController,
                                scrollDirection: Axis.vertical,
                                physics: const ClampingScrollPhysics(),
                                child: Column(
                                  children: [
                                    for (
                                      var rIdx = 0;
                                      rIdx < widget.orderedCaps.length;
                                      rIdx++
                                    )
                                      _buildFrozenCapabilityCell(
                                        context,
                                        row: widget.orderedCaps[rIdx],
                                        borderColor: gridBorderColor,
                                        isLastRow:
                                            rIdx ==
                                            widget.orderedCaps.length - 1,
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        // Corps de la matrice avec scrollbars H et V toujours visibles
                        Expanded(
                          child: Scrollbar(
                            key: const ValueKey('matrix-horizontal-scrollbar'),
                            controller: _bodyHController,
                            thumbVisibility: true,
                            trackVisibility: true,
                            interactive: true,
                            scrollbarOrientation: ScrollbarOrientation.bottom,
                            notificationPredicate: (n) =>
                                n.metrics.axis == Axis.horizontal,
                            child: Padding(
                              padding: EdgeInsets.only(bottom: hGutter),
                              child: Scrollbar(
                                key: const ValueKey(
                                  'matrix-vertical-scrollbar',
                                ),
                                controller: _bodyVController,
                                thumbVisibility: true,
                                trackVisibility: true,
                                interactive: true,
                                scrollbarOrientation:
                                    ScrollbarOrientation.right,
                                notificationPredicate: (n) =>
                                    n.metrics.axis == Axis.vertical,
                                child: Padding(
                                  padding: EdgeInsets.only(right: vGutter),
                                  child: Material(
                                    color: Colors.transparent,
                                    child: ScrollConfiguration(
                                      behavior: noScrollbarsBehavior,
                                      child: SingleChildScrollView(
                                        key: const ValueKey(
                                          'matrix-body-v-scroll',
                                        ),
                                        controller: _bodyVController,
                                        scrollDirection: Axis.vertical,
                                        physics: const ClampingScrollPhysics(),
                                        child: SingleChildScrollView(
                                          key: const ValueKey(
                                            'matrix-body-h-scroll',
                                          ),
                                          controller: _bodyHController,
                                          scrollDirection: Axis.horizontal,
                                          physics:
                                              const ClampingScrollPhysics(),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              for (
                                                var rIdx = 0;
                                                rIdx <
                                                    widget.orderedCaps.length;
                                                rIdx++
                                              )
                                                _buildBodyRow(
                                                  context,
                                                  cap: widget
                                                      .orderedCaps[rIdx]
                                                      .cap,
                                                  summary: rowSummaries[rIdx],
                                                  couvertureWidth:
                                                      couvertureWidth,
                                                  serviceWidths: serviceWidths,
                                                  borderColor: gridBorderColor,
                                                  isLastRow:
                                                      rIdx ==
                                                      widget
                                                              .orderedCaps
                                                              .length -
                                                          1,
                                                ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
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
      },
    );
  }

  Widget _buildHeaderCell({
    required double width,
    required Color borderColor,
    required bool isLast,
    required Widget child,
  }) {
    return Container(
      width: width,
      height: _headingHeight,
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        border: Border(
          right: isLast ? BorderSide.none : BorderSide(color: borderColor),
        ),
      ),
      child: child,
    );
  }

  Widget _buildServiceHeaderCell(
    BuildContext context, {
    required Microservice svc,
    required double width,
    required Color borderColor,
    required bool isLast,
    required TextStyle? headerTextStyle,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final coveredCount = widget.coveredCountByService[svc.id] ?? 0;

    return _buildHeaderCell(
      width: width,
      borderColor: borderColor,
      isLast: isLast,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Tooltip(
            message: svc.name,
            waitDuration: const Duration(milliseconds: 500),
            child: Text(
              svc.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: headerTextStyle,
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            children: [
              Flexible(
                child: Text(
                  svc.kind.shortLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
              if (coveredCount >= 5)
                Tooltip(
                  message:
                      'Cet applicatif couvre $coveredCount capabilities (risque de monolithe / couplage fort)',
                  child: Icon(
                    Icons.warning_amber_rounded,
                    size: 13,
                    color: SpecForgeGlass.tone(Colors.deepOrange.shade700, colors),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFrozenCapabilityCell(
    BuildContext context, {
    required ({EnterpriseCapability cap, bool isChild}) row,
    required Color borderColor,
    required bool isLastRow,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final cap = row.cap;
    final accent = strategicTypeColor(cap.strategicType, colors);

    return Container(
      height: _rowHeight,
      decoration: BoxDecoration(
        border: Border(
          bottom: isLastRow ? BorderSide.none : BorderSide(color: borderColor),
        ),
      ),
      child: InkWell(
        onTap: widget.onSelectCapability == null
            ? null
            : () => widget.onSelectCapability!(cap.id),
        child: Padding(
          padding: EdgeInsets.fromLTRB(row.isChild ? 30 : 14, 0, 12, 0),
          child: Row(
            spacing: 6,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: accent,
                  shape: BoxShape.circle,
                ),
              ),
              Flexible(
                child: Tooltip(
                  message: cap.name,
                  waitDuration: const Duration(milliseconds: 500),
                  child: Text(
                    cap.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: row.isChild
                          ? FontWeight.w500
                          : FontWeight.w700,
                    ),
                  ),
                ),
              ),
              Text(
                cap.strategicType.label,
                style: theme.textTheme.labelSmall?.copyWith(color: accent),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _buildCoverageTooltip(
    EnterpriseCapability cap,
    _MatrixRowSummary summary,
  ) {
    final count = summary.realizing.length;
    if (count == 0) {
      return '« ${cap.name} » — 0 applicatif\n'
          'Aucun applicatif ne couvre cette Business Capability (trou de couverture).';
    }

    final plural = count > 1 ? 'applicatifs' : 'applicatif';
    final buffer = StringBuffer('« ${cap.name} » — $count $plural');

    if (summary.hasOverlap) {
      buffer.writeln(
        '\n\nDoublons détectés (2+ applicatifs internes de même type) :',
      );
      for (final entry in summary.overlappingByKind.entries) {
        final names = entry.value.map((s) => s.name).join(', ');
        buffer.writeln(
          '• ${entry.key.shortLabel} (×${entry.value.length}) : $names',
        );
      }
      buffer.write('\nApplicatifs couvrant cette capability :');
    }

    for (final item in summary.realizing) {
      buffer.write(
        '\n• ${item.service.name} (${item.service.kind.shortLabel}) — ${item.linkLabel}',
      );
    }

    return buffer.toString();
  }

  Widget _buildBodyRow(
    BuildContext context, {
    required EnterpriseCapability cap,
    required _MatrixRowSummary summary,
    required double couvertureWidth,
    required List<double> serviceWidths,
    required Color borderColor,
    required bool isLastRow,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final coverageTooltip = _buildCoverageTooltip(cap, summary);

    return SizedBox(
      height: _rowHeight,
      child: Row(
        children: [
          // Colonne Couverture
          Tooltip(
            key: ValueKey('matrix-coverage-tooltip-${cap.id}'),
            message: coverageTooltip,
            textAlign: TextAlign.start,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Container(
              width: couvertureWidth,
              height: _rowHeight,
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                border: Border(
                  right: widget.services.isEmpty
                      ? BorderSide.none
                      : BorderSide(color: borderColor),
                  bottom: isLastRow
                      ? BorderSide.none
                      : BorderSide(color: borderColor),
                ),
              ),
              child: summary.realizing.isEmpty
                  ? Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: colors.errorContainer.withValues(alpha: 0.7),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '0 app.',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.onErrorContainer,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    )
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 4,
                      children: [
                        Text(
                          '${summary.realizing.length} app.',
                          style: theme.textTheme.labelSmall,
                        ),
                        if (summary.hasOverlap)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.deepOrange.shade700.withValues(
                                alpha: 0.14,
                              ),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'Doublon',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: SpecForgeGlass.tone(Colors.deepOrange.shade700, colors),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),
            ),
          ),
          // Colonnes Applicatifs
          for (var sIdx = 0; sIdx < widget.services.length; sIdx++)
            _buildServiceCell(
              context,
              cap: cap,
              svc: widget.services[sIdx],
              width: serviceWidths[sIdx],
              borderColor: borderColor,
              isLastCol: sIdx == widget.services.length - 1,
              isLastRow: isLastRow,
            ),
        ],
      ),
    );
  }

  Widget _buildServiceCell(
    BuildContext context, {
    required EnterpriseCapability cap,
    required Microservice svc,
    required double width,
    required Color borderColor,
    required bool isLastCol,
    required bool isLastRow,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final cell = widget.cellFor(cap, svc);
    final hasDirect = cell.directCaps.isNotEmpty;

    Widget content;
    if (!cell.viaBc && !hasDirect) {
      content = const Center(child: Text('·'));
    } else {
      final label = cell.viaBc && hasDirect
          ? 'BC+R'
          : (hasDirect ? 'R' : 'BC');
      final cellColor = cell.viaBc && hasDirect
          ? SpecForgeGlass.tone(Colors.green.shade700, colors)
          : (hasDirect ? colors.primary : colors.secondary);
      final tooltip = [
        '${cap.name} ↔ ${svc.name}',
        if (cell.viaBc) '• Via Bounded Context',
        if (hasDirect)
          '• Fonctions réalisantes : ${cell.directCaps.map((c) => c.name).join(', ')}',
      ].join('\n');
      content = Center(
        child: Tooltip(
          message: tooltip,
          child: InkWell(
            key: ValueKey('matrix-cell-${cap.id}-${svc.id}'),
            borderRadius: BorderRadius.circular(8),
            onTap: widget.onOpenServiceCapabilities == null
                ? null
                : () => widget.onOpenServiceCapabilities!(svc.domainId, svc.id),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: cellColor.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: cellColor.withValues(alpha: 0.45)),
              ),
              child: Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: cellColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      width: width,
      height: _rowHeight,
      decoration: BoxDecoration(
        border: Border(
          right: isLastCol ? BorderSide.none : BorderSide(color: borderColor),
          bottom: isLastRow ? BorderSide.none : BorderSide(color: borderColor),
        ),
      ),
      child: content,
    );
  }
}
