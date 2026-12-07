/// Onglet / Étape 4 « Applicatifs ↔ Bounded Contexts » de l'atelier
/// d'urbanisme : relie visuellement les Applications / Microservices existants
/// aux Bounded Contexts avant la projection C4 ([ApplicationsMappingTab]).
library;

import 'package:material_ui/material_ui.dart';

import '../../../models/context_map_spec.dart';
import '../../../models/domain_catalog.dart';
import '../../../models/system_capability.dart';
import 'capability_map_tab.dart' show strategicTypeColor;

/// Vue dédiée à l'étape 4 (Applicatifs / Microservices) du stepper Context Map :
/// affiche l'inventaire des applicatifs, permet leur rattachement 1-clic aux
/// Bounded Contexts et propose l'ouverture directe de l'atelier Applicatifs.
class ApplicationsMappingTab extends StatelessWidget {
  /// Crée la vue de rattachement Applicatifs ↔ Bounded Contexts.
  const ApplicationsMappingTab({
    required this.catalog,
    required this.onCatalogChanged,
    this.filterDomainId,
    this.filterStrategicType,
    this.searchQuery = '',
    this.onOpenSystemsServices,
    this.onSelectBoundedContext,
    super.key,
  });

  /// Catalogue courant.
  final DomainCatalog catalog;

  /// Callback de persistance du catalogue mis à jour.
  final Future<void> Function(DomainCatalog next) onCatalogChanged;

  /// Filtre domaine optionnel.
  final String? filterDomainId;

  /// Filtre stratégique optionnel (filtre les BC affichés en rattachement).
  final CapabilityStrategicType? filterStrategicType;

  /// Filtre texte.
  final String searchQuery;

  /// Ouvre l'atelier complet « Applicatifs » pour un domaine donné.
  final ValueChanged<String>? onOpenSystemsServices;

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
    final q = searchQuery.trim().toLowerCase();

    final services = catalog.microservices.where((s) {
      if (filterDomainId != null &&
          filterDomainId!.isNotEmpty &&
          s.domainId != filterDomainId) {
        return false;
      }
      if (q.isEmpty) return true;
      return s.name.toLowerCase().contains(q) ||
          s.serviceCode.toLowerCase().contains(q) ||
          s.kind.label.toLowerCase().contains(q) ||
          s.vendor.toLowerCase().contains(q);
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
                    'Applications / Microservices ↔ Bounded Contexts',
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
                    filterDomainId ?? catalog.domains.first.id,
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
                              filterStrategicType == null ||
                              bc.strategicType == filterStrategicType,
                        )
                        .toList();
                    final techStack = catalog.techStackForService(svc);

                    return Card(
                      key: ValueKey('app-mapping-card-${svc.id}'),
                      elevation: 0,
                      margin: EdgeInsets.zero,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(color: colors.outlineVariant),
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
                                      Text(
                                        svc.name,
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                      Text(
                                        [
                                          svc.serviceCode,
                                          if (domain != null) domain.name,
                                          if (techStack != null) techStack.name,
                                          if (svc.vendor.isNotEmpty)
                                            svc.vendor,
                                        ].join(' · '),
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              color: colors.onSurfaceVariant,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (onOpenSystemsServices != null)
                                  IconButton(
                                    tooltip: 'Ouvrir dans Applicatifs',
                                    icon: const Icon(
                                      Icons.open_in_new,
                                      size: 16,
                                    ),
                                    onPressed: () =>
                                        onOpenSystemsServices!(svc.domainId),
                                  ),
                              ],
                            ),
                            if (svc.description.trim().isNotEmpty)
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
                            else
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    'Bounded Contexts :',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                  for (final bc in domainBcs)
                                    FilterChip(
                                      key: ValueKey(
                                        'app-map-toggle-${svc.id}-${bc.id}',
                                      ),
                                      visualDensity: VisualDensity.compact,
                                      selected: bc.systemIds.contains(svc.id),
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
                ),
        ),
      ],
    );
  }
}
