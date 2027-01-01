/// Bouton « Vues » de l'atelier « Design > Urbanisation & Context Map »
/// ([ContextMapViewProfilesControl]) : enregistrer, reprendre et gérer ses jeux de
/// filtres, dans la même fenêtre que les vues du plan interactif.
library;

import 'package:material_ui/material_ui.dart';

import '../../../models/context_map_view_profile.dart';
import '../../../models/domain_catalog.dart';
import '../saved_views_control.dart';

/// Données saisies dans le dialogue de création ou d'édition d'un profil de vue.
@immutable
class ContextMapViewProfileFormResult {
  /// Crée le résultat validé du formulaire de profil.
  const ContextMapViewProfileFormResult({
    required this.name,
    required this.description,
    required this.isDefault,
  });

  /// Nom du profil (non vide, déjà nettoyé).
  final String name;

  /// Description optionnelle du profil.
  final String description;

  /// Indique si le profil doit être chargé par défaut à l'ouverture de l'atelier.
  final bool isDefault;
}

/// Bouton compact intégré à la barre de filtres de `ArchitectureContextMapView`
/// ouvrant la fenêtre des vues.
class ContextMapViewProfilesControl extends StatelessWidget {
  /// Crée le contrôle de gestion des profils de vue.
  const ContextMapViewProfilesControl({
    required this.catalog,
    required this.profiles,
    required this.activeProfile,
    required this.isDirty,
    required this.canResetView,
    required this.currentSummary,
    required this.suggestedProfileName,
    required this.onApplyProfile,
    required this.onSaveNewProfile,
    required this.onOverwriteProfile,
    required this.onUpdateProfileMetadata,
    required this.onToggleDefaultProfile,
    required this.onDeleteProfile,
    required this.onResetView,
    super.key,
  });

  /// Catalogue courant (permet d'afficher les libellés résolus dans les résumés).
  final DomainCatalog catalog;

  /// Liste ordonnée des profils enregistrés dans le workspace.
  final List<ContextMapViewProfile> profiles;

  /// Profil actuellement appliqué, ou `null` si aucun profil n'est actif.
  final ContextMapViewProfile? activeProfile;

  /// Vrai si un profil est actif mais que les filtres courants ont été modifiés.
  final bool isDirty;

  /// Vrai si au moins un filtre est actuellement actif.
  final bool canResetView;

  /// Résumé textuel court des filtres actuels de la vue.
  final String currentSummary;

  /// Nom par défaut suggéré lors de l'enregistrement d'un nouveau profil.
  final String suggestedProfileName;

  /// Applique [profile] à la barre de filtres transverse.
  final ValueChanged<ContextMapViewProfile> onApplyProfile;

  /// Crée et sauvegarde un nouveau profil à partir des filtres courants.
  final Future<void> Function(ContextMapViewProfileFormResult form)
  onSaveNewProfile;

  /// Met à jour un profil existant avec les filtres courants.
  final Future<void> Function(ContextMapViewProfile profile) onOverwriteProfile;

  /// Met à jour les métadonnées (nom, description, défaut) d'un profil existant.
  final Future<void> Function(
    ContextMapViewProfile profile,
    ContextMapViewProfileFormResult form,
  )
  onUpdateProfileMetadata;

  /// Active ou désactive le statut « par défaut à l'ouverture » d'un profil.
  final Future<void> Function(ContextMapViewProfile profile)
  onToggleDefaultProfile;

  /// Supprime un profil sauvegardé.
  final Future<void> Function(ContextMapViewProfile profile) onDeleteProfile;

  /// Réinitialise les filtres et désactive le profil actif.
  final VoidCallback onResetView;

  SavedView _toView(ContextMapViewProfile profile) => SavedView(
    id: profile.id,
    name: profile.name,
    description: profile.description,
    summary: profile.describeSummary(catalog: catalog),
    isDefault: profile.isDefault,
  );

  ContextMapViewProfile _profileOf(SavedView view) =>
      profiles.firstWhere((profile) => profile.id == view.id);

  ContextMapViewProfileFormResult _toForm(SavedViewForm form) =>
      ContextMapViewProfileFormResult(
        name: form.name,
        description: form.description,
        isDefault: form.isDefault,
      );

  @override
  Widget build(BuildContext context) => SavedViewsControl(
    texts: const SavedViewsTexts(
      keyPrefix: 'context-map',
      subtitle: 'Vues Urbanisation & Context Map',
      tooltip: 'Choisir ou enregistrer une vue de la Context Map',
      defaultLabel: 'Afficher à l’ouverture de la Context Map',
      saveHint:
          'Réglez les filtres, puis enregistrez-les pour les retrouver en un '
          'clic sur toutes les étapes.',
      nameHint: 'Ex. Core · Backend, Squad Finance…',
    ),
    views: [for (final profile in profiles) _toView(profile)],
    activeView: switch (activeProfile) {
      null => null,
      final profile => _toView(profile),
    },
    isDirty: isDirty,
    canResetView: canResetView,
    currentSummary: currentSummary,
    suggestedName: suggestedProfileName,
    onApply: (view) => onApplyProfile(_profileOf(view)),
    onSaveNew: (form) => onSaveNewProfile(_toForm(form)),
    onOverwrite: (view) => onOverwriteProfile(_profileOf(view)),
    onUpdate: (view, form) =>
        onUpdateProfileMetadata(_profileOf(view), _toForm(form)),
    onToggleDefault: (view) => onToggleDefaultProfile(_profileOf(view)),
    onDelete: (view) => onDeleteProfile(_profileOf(view)),
    onReset: onResetView,
  );
}
