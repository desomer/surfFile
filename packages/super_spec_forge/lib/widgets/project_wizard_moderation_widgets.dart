/// Widgets réutilisables connectant [ReverseSpecModerationBanner],
/// [ReverseSpecModerationBadge] et [moderationCardDecoration] au
/// [SpecForgeController] pour les 4 wizards projet (Spec, UX, QA, FinOps/Coût)
/// ([ProjectModerationBanner], [ProjectModerationBadge]).
library;

import 'package:material_ui/material_ui.dart';

import '../models/reverse_spec_moderation.dart';
import '../models/spec_forge_project.dart';
import '../services/project_wizard_moderation_tracker.dart';
import '../services/spec_forge_controller.dart';
import 'reverse_spec_moderation_badge.dart';
import 'spec_forge_prism_scope.dart';

/// Retourne le registre combiné (niveau projet + feature active) purgé des
/// éléments supprimés pour [project].
ReverseSpecModerationRegistry projectPrunedModeration(
  SpecForgeProject project,
) => ProjectWizardModerationTracker.prunedCombined(project);

/// Bandeau de modération prêt à l'emploi pour une étape d'un wizard projet
/// (Spec, UX, QA ou FinOps/Coût), incluant le filtre « À modérer uniquement »,
/// la validation en lot et le nettoyage des éléments déjà validés.
class ProjectModerationBanner extends StatelessWidget {
  /// Crée le bandeau de modération connecté à [controller] pour [kinds].
  const ProjectModerationBanner({
    required this.controller,
    required this.kinds,
    this.onlyPendingFilter = false,
    this.onToggleOnlyPending,
    this.padding = const EdgeInsets.fromLTRB(20, 0, 20, 10),
    this.bannerKey,
    super.key,
  });

  /// Contrôleur principal SpecForge.
  final SpecForgeController controller;

  /// Catégories d'artefacts modérés sur cette vue.
  final Set<ReverseSpecArtifactKind> kinds;

  /// État actif du filtre « À modérer uniquement ».
  final bool onlyPendingFilter;

  /// Callback de bascule du filtre « À modérer uniquement ».
  final ValueChanged<bool>? onToggleOnlyPending;

  /// Marges extérieures autour du bandeau.
  final EdgeInsetsGeometry padding;

  /// Clé optionnelle appliquée au bandeau.
  final Key? bannerKey;

  @override
  Widget build(BuildContext context) {
    final project = controller.project;
    if (project == null) return const SizedBox.shrink();
    final registry = projectPrunedModeration(project);
    if (registry.entriesForKinds(kinds).isEmpty) {
      return const SizedBox.shrink();
    }
    final canEdit = SpecForgePrismScope.of(context).canEdit;
    return Padding(
      padding: padding,
      child: ReverseSpecModerationBanner(
        key: bannerKey,
        registry: registry,
        kinds: kinds,
        onlyPendingFilter: onlyPendingFilter,
        onToggleOnlyPending: onToggleOnlyPending,
        onApproveAll: canEdit
            ? () => controller.approveAllReverseSpecArtifacts(kinds)
            : null,
        onClearApproved: canEdit
            ? () => controller.clearApprovedReverseSpecArtifacts(kinds)
            : null,
        onOpenAuditReport: project.reverseSpecAuditReport == null
            ? null
            : () => showReverseSpecAuditReportDialog(
                context,
                project.reverseSpecAuditReport!,
              ),
        onRestoreDeleted: canEdit
            ? (entry) => restoreDeletedArtifact(context, controller, entry)
            : null,
        onConfirmDeleted: canEdit
            ? (entry) => confirmDeletedArtifact(controller, entry)
            : null,
      ),
    );
  }
}

/// Restaure l'artefact supprimé décrit par [entry] via [controller] et
/// signale un éventuel échec (parent introuvable, instantané invalide).
Future<void> restoreDeletedArtifact(
  BuildContext context,
  SpecForgeController controller,
  ReverseSpecModerationEntry entry,
) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final ok = await controller.restoreDeletedReverseSpecArtifact(
    kind: entry.artifactKind,
    artifactId: entry.artifactId,
  );
  if (!ok) {
    messenger?.showSnackBar(
      SnackBar(
        content: Text(
          controller.lastError ?? 'Restauration impossible.',
        ),
      ),
    );
  }
}

/// Confirme définitivement la suppression décrite par [entry] (retrait de
/// l'instantané du registre de modération).
Future<void> confirmDeletedArtifact(
  SpecForgeController controller,
  ReverseSpecModerationEntry entry,
) => controller.dismissReverseSpecArtifact(
  kind: entry.artifactKind,
  artifactId: entry.artifactId,
);

/// Badge compact de modération prêt à l'emploi (validation rapide 1 clic `✓`,
/// dialogue de modération et retrait une fois validé) connecté à [controller].
class ProjectModerationBadge extends StatelessWidget {
  /// Crée le badge pour l'artefact ([kind], [artifactId]).
  const ProjectModerationBadge({
    required this.controller,
    required this.kind,
    required this.artifactId,
    this.registry,
    this.compact = true,
    this.showOrigin = true,
    super.key,
  });

  /// Contrôleur principal SpecForge.
  final SpecForgeController controller;

  /// Catégorie de l'artefact.
  final ReverseSpecArtifactKind kind;

  /// Identifiant unique de l'artefact.
  final String artifactId;

  /// Registre pré-calculé optionnel pour éviter les recalculs dans une boucle.
  final ReverseSpecModerationRegistry? registry;

  /// Mode compact adapté aux en-têtes de cartes.
  final bool compact;

  /// Affiche le préfixe d'origine (`IA`, `Reverse`).
  final bool showOrigin;

  @override
  Widget build(BuildContext context) {
    final project = controller.project;
    if (project == null) return const SizedBox.shrink();
    final reg = registry ?? projectPrunedModeration(project);
    final entry = reg.entryFor(kind, artifactId);
    if (entry == null) return const SizedBox.shrink();
    final canEdit = SpecForgePrismScope.of(context).canEdit;
    return ReverseSpecModerationBadge(
      entry: entry,
      compact: compact,
      showOrigin: showOrigin,
      showQuickApprove: canEdit,
      onModerate: canEdit
          ? (status, {reviewerNote}) => controller.moderateReverseSpecArtifact(
              kind: kind,
              artifactId: artifactId,
              status: status,
              reviewerNote: reviewerNote,
            )
          : null,
      onDismiss: canEdit
          ? () => controller.dismissReverseSpecArtifact(
              kind: kind,
              artifactId: artifactId,
            )
          : null,
    );
  }
}
