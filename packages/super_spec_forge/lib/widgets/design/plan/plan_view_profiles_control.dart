/// Bouton « Vues » du visualiseur « Design > Plan » et sa fenêtre
/// ([PlanViewProfilesControl]) : décrire une vue à l'IA, appliquer une vue prête à
/// l'emploi, ou enregistrer, reprendre et gérer ses propres vues.
library;

import 'package:material_ui/material_ui.dart';

import '../../../models/architecture_plan_graph.dart';
import '../../wizard_dialog_widgets.dart';
import '../saved_views_control.dart';
import 'plan_lenses.dart';

/// Données saisies dans le dialogue de création ou d'édition d'un profil de vue.
@immutable
class PlanViewProfileFormResult {
  /// Crée le résultat validé du formulaire de profil.
  const PlanViewProfileFormResult({
    required this.name,
    required this.description,
    required this.isDefault,
  });

  /// Nom du profil (non vide, déjà nettoyé).
  final String name;

  /// Description optionnelle du profil.
  final String description;

  /// Indique si le profil doit être chargé par défaut à l'ouverture du Plan.
  final bool isDefault;
}

/// Bouton compact intégré à la barre d'outils d'`ArchitecturePlanView` ouvrant
/// la fenêtre des vues.
class PlanViewProfilesControl extends StatelessWidget {
  /// Crée le contrôle de gestion des profils de vue.
  const PlanViewProfilesControl({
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
    required this.onApplyLens,
    required this.onComposeWithAi,
    this.compact = false,
    super.key,
  });

  /// Liste ordonnée des profils enregistrés dans le workspace.
  final List<PlanViewProfile> profiles;

  /// Profil actuellement appliqué, ou `null` si aucun profil n'est actif.
  final PlanViewProfile? activeProfile;

  /// Vrai si un profil est actif mais que la vue courante a été modifiée.
  final bool isDirty;

  /// Vrai si la vue courante diffère de l'état vierge par défaut.
  final bool canResetView;

  /// Résumé textuel court des paramètres actuels de la vue.
  final String currentSummary;

  /// Nom par défaut suggéré lors de l'enregistrement d'un nouveau profil.
  final String suggestedProfileName;

  /// Applique [profile] à la vue Plan.
  final ValueChanged<PlanViewProfile> onApplyProfile;

  /// Crée et sauvegarde un nouveau profil à partir de l'état courant.
  final Future<void> Function(PlanViewProfileFormResult form) onSaveNewProfile;

  /// Met à jour un profil existant avec l'état courant de la vue.
  final Future<void> Function(PlanViewProfile profile) onOverwriteProfile;

  /// Met à jour les métadonnées (nom, description, défaut) d'un profil existant.
  final Future<void> Function(
    PlanViewProfile profile,
    PlanViewProfileFormResult form,
  )
  onUpdateProfileMetadata;

  /// Active ou désactive le statut « par défaut à l'ouverture » d'un profil.
  final Future<void> Function(PlanViewProfile profile) onToggleDefaultProfile;

  /// Supprime un profil sauvegardé.
  final Future<void> Function(PlanViewProfile profile) onDeleteProfile;

  /// Réinitialise la vue Plan sur son état standard L1 sans filtres.
  final VoidCallback onResetView;

  /// Applique une vue rapide (« Lens »).
  final ValueChanged<PlanLensPreset> onApplyLens;

  /// Ouvre la composition d'une vue en langage naturel.
  final VoidCallback onComposeWithAi;

  /// Réduit le bouton à son icône lorsqu'aucun profil n'est actif.
  final bool compact;

  SavedView _toView(PlanViewProfile profile) => SavedView(
    id: profile.id,
    name: profile.name,
    description: profile.description,
    summary: profile.summaryLine,
    isDefault: profile.isDefault,
  );

  PlanViewProfile _profileOf(SavedView view) =>
      profiles.firstWhere((profile) => profile.id == view.id);

  PlanViewProfileFormResult _toForm(SavedViewForm form) =>
      PlanViewProfileFormResult(
        name: form.name,
        description: form.description,
        isDefault: form.isDefault,
      );

  @override
  Widget build(BuildContext context) => SavedViewsControl(
    texts: const SavedViewsTexts(
      keyPrefix: 'plan',
      subtitle: 'Vues du plan interactif',
      tooltip: 'Choisir, décrire ou enregistrer une vue du plan',
      defaultLabel: 'Afficher à l’ouverture du plan',
      saveHint:
          'Enregistrez vos réglages pour les retrouver en un clic, ou à '
          'chaque ouverture du plan.',
      nameHint: 'Ex. Vue Core L1, Cartographie FinOps…',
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
    compact: compact,
    headerBuilder: (context, closeWith) =>
        _AiViewCard(onTap: () => closeWith(onComposeWithAi)),
    catalogBuilder: (context, closeWith) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ViewSectionTitle('Vues prêtes à l’emploi'),
        WizardCardGrid(
          minCardWidth: 300,
          children: [
            for (final preset in PlanLensPreset.builtIn)
              ViewCard(
                key: ValueKey('plan-lens-${preset.id}'),
                icon: preset.icon,
                title: preset.label,
                description: preset.description,
                onTap: () => closeWith(() => onApplyLens(preset)),
              ),
          ],
        ),
      ],
    ),
  );
}

/// Invite à décrire une vue avec ses mots.
class _AiViewCard extends StatelessWidget {
  const _AiViewCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return WizardCard(
      key: const ValueKey('plan-nl-lens-btn'),
      isSelected: true,
      onTap: onTap,
      child: Row(
        children: [
          WizardIconBadge(
            icon: Icons.auto_awesome_rounded,
            background: colors.primary,
            foreground: colors.onPrimary,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Décrire la vue à l’IA',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  'Ex. « Quel est l’impact si Budget API tombe ? »',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Icon(Icons.arrow_forward_rounded, size: 20, color: colors.primary),
        ],
      ),
    );
  }
}
