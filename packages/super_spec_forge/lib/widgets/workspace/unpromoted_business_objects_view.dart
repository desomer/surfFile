/// Liste transverse des objets métier à promouvoir vers Design.
library;

import 'package:material_ui/material_ui.dart';

import '../../models/domain_catalog.dart';
import '../../models/spec_forge_project.dart';
import '../../services/spec_design_promoter.dart';

/// Affiche les objets non dispatchés et ouvre leur atelier FEAT à la demande.
class UnpromotedBusinessObjectsView extends StatelessWidget {
  /// Crée la liste pour le [project] courant.
  const UnpromotedBusinessObjectsView({
    required this.project,
    required this.catalog,
    required this.onOpenObject,
    super.key,
  });

  /// Libellé du mode dans le sélecteur de FEAT et dans l'atelier.
  static const label = 'Objets métier non dispatchés';

  /// Projet dont toutes les FEAT sont parcourues.
  final SpecForgeProject project;

  /// Catalogue Design qui contient les traces de promotion.
  final DomainCatalog catalog;

  /// Ouvre un objet dans sa FEAT ; `null` lorsque la navigation est suspendue.
  final void Function(String featureId, String objectId)? onOpenObject;

  @override
  Widget build(BuildContext context) {
    final groups = SpecDesignPromoter.unpromotedObjectsByFeature(
      project: project,
      catalog: catalog,
    );
    final count = groups.fold(0, (sum, group) => sum + group.objects.length);
    final textTheme = Theme.of(context).textTheme;
    final onOpen = onOpenObject;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(label, style: textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(
          groups.isEmpty
              ? 'Aucun objet métier à dispatcher dans les FEAT du projet.'
              : '$count objet(s) dans ${groups.length} FEAT · '
                    'Sélectionnez un objet pour ouvrir sa FEAT.',
          style: textTheme.bodySmall,
        ),
        for (final group in groups) ...[
          const SizedBox(height: 16),
          Text(group.feature.displayLabel, style: textTheme.titleSmall),
          const SizedBox(height: 4),
          for (final object in group.objects)
            ListTile(
              key: ValueKey('unpromoted-${group.feature.id}-${object.id}'),
              leading: const Icon(Icons.data_object_rounded),
              title: Text(object.name),
              subtitle: Text(object.technicalName),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: onOpen == null
                  ? null
                  : () => onOpen(group.feature.id, object.id),
            ),
        ],
      ],
    );
  }
}
