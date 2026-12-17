/// Onglet / Étape 4 « Applicatifs ↔ Bounded Contexts » de l'atelier
/// d'urbanisme : relie visuellement les Applications / Microservices existants
/// aux Bounded Contexts avant la projection C4 ([ApplicationsMappingTab]).
library;

import 'package:material_ui/material_ui.dart';

import '../../../models/context_map_spec.dart';
import '../../../models/domain_catalog.dart';
import '../../../models/reverse_spec_moderation.dart';
import '../../../models/spec_forge_page_visibility.dart';
import '../../../models/system_capability.dart';
import '../../../services/context_map_moderation_tracker.dart';
import '../../reverse_spec_moderation_badge.dart';
import '../../spec_forge_prism_scope.dart';
import '../applicatif_card.dart' show ApplicatifCapabilitiesChip;
import 'capability_map_tab.dart' show strategicTypeColor;
import 'context_map_filter_bar.dart';

/// Vue dédiée à l'étape 4 (Applicatifs / Microservices) du stepper Context Map :
/// affiche l'inventaire des applicatifs, permet leur rattachement 1-clic aux
/// Bounded Contexts et propose l'ouverture directe de l'atelier Applicatifs.
class ApplicationsMappingTab extends StatelessWidget {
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

  Future<void> _toggleServiceInBc(
    BoundedContext bc,
    String serviceId,
    bool assigned,
  ) async {
    final nextSystemIds = assigned
        ? <String>[...bc.systemIds, serviceId]
        : bc.systemIds.where((id) => id != serviceId).toList();
    await onCatalogChanged(
      catalog.copyWith(
        boundedContexts: [
          for (final item in catalog.boundedContexts)
            if (item.id == bc.id)
              item.copyWith(systemIds: nextSystemIds)
            else
              item,
        ],
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final f =
        filters ??
        ContextMapFilterState(
          searchQuery: searchQuery,
          domainId: filterDomainId,
          strategicType: filterStrategicType,
        );
    final q = f.searchQuery.trim().toLowerCase();
    final teamFilter = f.ownerTeam?.trim().toLowerCase();

    final services = catalog.microservices.where((s) {
      if (f.domainId != null &&
          f.domainId!.isNotEmpty &&
          s.domainId != f.domainId) {
        return false;
      }
      if (f.systemKind != null && s.kind != f.systemKind) {
        return false;
      }
      final linkedBcs = catalog.boundedContextsForService(s.id);
      if (f.boundedContextId != null &&
          f.boundedContextId!.isNotEmpty &&
          !linkedBcs.any((bc) => bc.id == f.boundedContextId)) {
        return false;
      }
      if (f.strategicType != null) {
        final matchesBcType = linkedBcs.any(
          (bc) => bc.strategicType == f.strategicType,
        );
        final matchesCapType = s.capabilities.any(
          (c) => c.strategicType == f.strategicType,
        );
        if (!matchesBcType && !matchesCapType) return false;
      }
      if (teamFilter != null && teamFilter.isNotEmpty) {
        final matchesTeam = linkedBcs.any(
          (bc) => bc.ownerTeam.trim().toLowerCase() == teamFilter,
        );
        if (!matchesTeam) return false;
      }
      if (f.maturity != null &&
          !s.capabilities.any((c) => c.maturity == f.maturity)) {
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
              if (onOpenSystemsServices != null && catalog.domains.isNotEmpty)
                FilledButton.tonalIcon(
                  key: const ValueKey('context-map-open-systems-btn'),
                  onPressed: () => onOpenSystemsServices!(
                    f.domainId ?? catalog.domains.first.id,
                  ),
                  icon: const Icon(Icons.open_in_new, size: 16),
                  label: const Text('Ouvrir l’atelier Applicatifs'),
                ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: services.isEmpty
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
                              f.strategicType == null ||
                              bc.strategicType == f.strategicType,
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

                        return Card(
                          key: ValueKey('app-mapping-card-${svc.id}'),
                          elevation: 0,
                          margin: EdgeInsets.zero,
                          color: svcModStyle.cardBg,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(
                              color:
                                  svcModStyle.cardBorder ??
                                  colors.outlineVariant,
                              width: svcModStyle.borderWidth,
                            ),
                          ),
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
                                    expertToggle,
                                    if (onOpenServiceCapabilities != null)
                                      ApplicatifCapabilitiesChip(
                                        key: ValueKey(
                                          'app-mapping-capabilities-btn-${svc.id}',
                                        ),
                                        service: svc,
                                        onPressed: () =>
                                            onOpenServiceCapabilities!(
                                              svc.domainId,
                                              svc.id,
                                            ),
                                      ),
                                    if (onOpenSystemsServices != null)
                                      IconButton(
                                        tooltip: 'Ouvrir dans Applicatifs',
                                        icon: const Icon(
                                          Icons.open_in_new,
                                          size: 16,
                                        ),
                                        onPressed: () => onOpenSystemsServices!(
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
                                  Text(
                                    'Aucun Bounded Context dans le domaine « ${domain?.name ?? svc.domainId} ».',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  )
                                else if (!cardCanEdit)
                                  assignedBcs.isEmpty
                                      ? Text(
                                          'Aucun Bounded Context rattaché.',
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                                color: colors.onSurfaceVariant,
                                              ),
                                        )
                                      : Wrap(
                                          spacing: 6,
                                          runSpacing: 6,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: [
                                            Text(
                                              'Bounded Contexts :',
                                              style: theme.textTheme.labelSmall
                                                  ?.copyWith(
                                                    color:
                                                        colors.onSurfaceVariant,
                                                  ),
                                            ),
                                            for (final bc in assignedBcs)
                                              ActionChip(
                                                visualDensity:
                                                    VisualDensity.compact,
                                                avatar: CircleAvatar(
                                                  radius: 6,
                                                  backgroundColor:
                                                      strategicTypeColor(
                                                        bc.strategicType,
                                                        colors,
                                                      ),
                                                ),
                                                label: Text(bc.name),
                                                onPressed:
                                                    onSelectBoundedContext ==
                                                        null
                                                    ? null
                                                    : () =>
                                                          onSelectBoundedContext!(
                                                            bc.id,
                                                          ),
                                              ),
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
                                      for (final bc in domainBcs)
                                        FilterChip(
                                          key: ValueKey(
                                            'app-map-toggle-${svc.id}-${bc.id}',
                                          ),
                                          visualDensity: VisualDensity.compact,
                                          selected: bc.systemIds.contains(
                                            svc.id,
                                          ),
                                          avatar: CircleAvatar(
                                            radius: 6,
                                            backgroundColor: strategicTypeColor(
                                              bc.strategicType,
                                              colors,
                                            ),
                                          ),
                                          label: Text(bc.name),
                                          onSelected: (selected) =>
                                              _toggleServiceInBc(
                                                bc,
                                                svc.id,
                                                selected,
                                              ),
                                        ),
                                    ],
                                  ),
                              ],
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
}
