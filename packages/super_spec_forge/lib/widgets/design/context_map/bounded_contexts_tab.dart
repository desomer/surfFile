/// Onglet « Bounded Contexts » de l'atelier d'urbanisme : vue maître-détail
/// de tous les Bounded Contexts (sous-entités de [FunctionalDomain]), avec
/// édition complète de l'Owner Team, Core/Supporting/Generic, Applicatifs,
/// Capabilities, API exposées, Events publiés, Relations DDD et Dépendances
/// ([BoundedContextsTab]).
library;

import 'package:material_ui/material_ui.dart';
import 'package:shortid/shortid.dart';

import '../../../models/context_map_spec.dart';
import '../../../models/domain_catalog.dart';
import '../../../models/reverse_spec_moderation.dart';
import '../../../models/system_capability.dart';
import '../../reverse_spec_moderation_badge.dart';
import 'capability_map_tab.dart' show strategicTypeColor;

final RegExp _bcCodeRegex = RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$');

/// Vue maître-détail des [BoundedContext] du workspace.
class BoundedContextsTab extends StatelessWidget {
  /// Crée l'onglet Bounded Contexts.
  const BoundedContextsTab({
    required this.catalog,
    required this.selectedBoundedContextId,
    required this.onSelectBoundedContext,
    required this.onCatalogChanged,
    this.filterDomainId,
    this.filterStrategicType,
    this.searchQuery = '',
    this.onOpenSystemsServices,
    this.onOpenContextMapTab,
    this.onManageDomains,
    super.key,
  });

  /// Catalogue courant.
  final DomainCatalog catalog;

  /// Identifiant du Bounded Context actuellement sélectionné.
  final String? selectedBoundedContextId;

  /// Callback lors de la sélection d'un Bounded Context.
  final ValueChanged<String?> onSelectBoundedContext;

  /// Callback de persistance du catalogue mis à jour.
  final Future<void> Function(DomainCatalog next) onCatalogChanged;

  /// Filtre domaine optionnel.
  final String? filterDomainId;

  /// Filtre stratégique optionnel.
  final CapabilityStrategicType? filterStrategicType;

  /// Filtre de recherche.
  final String searchQuery;

  /// Raccourci vers la page Design « Applicatifs » pour un domaine donné.
  final ValueChanged<String>? onOpenSystemsServices;

  /// Raccourci vers l'onglet Context Map (relations DDD & dépendances).
  final VoidCallback? onOpenContextMapTab;

  /// Raccourci vers « Gestion des domaines applicatifs ».
  final VoidCallback? onManageDomains;

  bool _matches(BoundedContext bc) {
    if (filterDomainId != null &&
        filterDomainId!.isNotEmpty &&
        bc.domainId != filterDomainId) {
      return false;
    }
    if (filterStrategicType != null &&
        bc.strategicType != filterStrategicType) {
      return false;
    }
    final q = searchQuery.trim().toLowerCase();
    if (q.isEmpty) return true;
    return bc.name.toLowerCase().contains(q) ||
        bc.code.toLowerCase().contains(q) ||
        bc.ownerTeam.toLowerCase().contains(q) ||
        bc.description.toLowerCase().contains(q);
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
        initialDomainId: filterDomainId,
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
              if (onManageDomains != null)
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

    return Row(
      key: const ValueKey('context-map-bounded-contexts-tab'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: 320,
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
                              'Aucun Bounded Context.\nAjoutez-en un ou cliquez sur « Synchroniser ».',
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
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Material(
                                color: isSelected
                                    ? colors.secondaryContainer
                                    : colors.surface,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  side: BorderSide(
                                    color: isSelected
                                        ? accent
                                        : colors.outlineVariant,
                                    width: isSelected ? 1.5 : 1,
                                  ),
                                ),
                                child: InkWell(
                                  key: ValueKey('bc-list-item-${bc.id}'),
                                  borderRadius: BorderRadius.circular(10),
                                  onTap: () => onSelectBoundedContext(bc.id),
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
                                        Text(
                                          '${bc.exposedApis.length} API · '
                                          '${bc.publishedEvents.length} Event(s) · '
                                          '${bc.systemIds.length} App.',
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                                color: colors.onSurfaceVariant,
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
        const VerticalDivider(width: 1),
        Expanded(
          child: selected == null
              ? Center(
                  child: Text(
                    'Sélectionnez ou créez un Bounded Context.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                )
              : _buildDetail(context, selected),
        ),
      ],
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
                        Chip(
                          visualDensity: VisualDensity.compact,
                          avatar: const Icon(Icons.groups_outlined, size: 16),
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
                          onModerate: (status, {reviewerNote}) async {
                            final nextReg = catalog.reverseSpecModeration
                                .withStatus(
                                  kind: ReverseSpecArtifactKind.boundedContext,
                                  artifactId: bc.id,
                                  status: status,
                                  reviewerNote: reviewerNote,
                                );
                            await onCatalogChanged(
                              catalog.copyWith(reverseSpecModeration: nextReg),
                            );
                          },
                        ),
                      ],
                    ),
                    Text(
                      'Code : ${bc.code} · Domaine applicatif : ${domain?.name ?? bc.domainId}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    if (bc.description.trim().isNotEmpty)
                      Text(bc.description, style: theme.textTheme.bodyMedium),
                    if (bc.ubiquitousLanguageSummary.trim().isNotEmpty)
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
                  OutlinedButton.icon(
                    key: const ValueKey('bc-detail-edit-btn'),
                    onPressed: () => _editBoundedContext(context, existing: bc),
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
                    'Aucun applicatif rattaché. Modifiez ce Bounded Context pour associer ses services.',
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
                              return s == null
                                  ? sysId
                                  : '${s.name} (${s.kind.shortLabel})';
                            }(),
                          ),
                        ),
                    ],
                  ),
          ),

          // API exposées
          _sectionCard(
            context,
            title: 'API exposées (${bc.exposedApis.length})',
            icon: Icons.api_rounded,
            action: FilledButton.tonalIcon(
              key: const ValueKey('bc-add-api-btn'),
              onPressed: () => _editApi(context, bc),
              icon: const Icon(Icons.add_rounded, size: 16),
              label: const Text('Ajouter une API'),
            ),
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
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Chip(
                            visualDensity: VisualDensity.compact,
                            label: Text(api.protocol),
                          ),
                          title: Text(
                            api.name,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            [
                              if (api.endpoint.isNotEmpty) api.endpoint,
                              if (api.sla.isNotEmpty) 'SLA: ${api.sla}',
                              if (api.description.isNotEmpty) api.description,
                            ].join(' · '),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.edit_outlined, size: 17),
                                onPressed: () =>
                                    _editApi(context, bc, existing: api),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline, size: 17),
                                onPressed: () => _deleteApi(bc, api),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
          ),

          // Events publiés
          _sectionCard(
            context,
            title: 'Events publiés (${bc.publishedEvents.length})',
            icon: Icons.bolt_rounded,
            action: FilledButton.tonalIcon(
              key: const ValueKey('bc-add-event-btn'),
              onPressed: () => _editEvent(context, bc),
              icon: const Icon(Icons.add_rounded, size: 16),
              label: const Text('Ajouter un Event'),
            ),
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
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            Icons.campaign_outlined,
                            color: Colors.deepOrange.shade700,
                          ),
                          title: Text(
                            ev.name,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            [
                              if (ev.channel.isNotEmpty) 'Canal: ${ev.channel}',
                              if (ev.payloadSummary.isNotEmpty)
                                'Payload: ${ev.payloadSummary.join(', ')}',
                              if (ev.description.isNotEmpty) ev.description,
                            ].join(' · '),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.edit_outlined, size: 17),
                                onPressed: () =>
                                    _editEvent(context, bc, existing: ev),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline, size: 17),
                                onPressed: () => _deleteEvent(bc, ev),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
          ),

          // Relations DDD & Dépendances résumées
          _sectionCard(
            context,
            title:
                'Relations DDD (${relations.length}) & Dépendances (${dependencies.length})',
            icon: Icons.hub_outlined,
            action: onOpenContextMapTab == null
                ? null
                : TextButton.icon(
                    onPressed: onOpenContextMapTab,
                    icon: const Icon(Icons.account_tree_outlined, size: 16),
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
        ],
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
