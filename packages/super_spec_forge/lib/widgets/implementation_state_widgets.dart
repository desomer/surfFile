/// Pastille et menu de choix de l'état de réalisation d'artefacts de spécification ([ImplementationStateChip]).
library;

import 'package:material_ui/material_ui.dart';

import '../models/implementation_state.dart';
import '../services/spec_forge_controller.dart';

/// Pastille affichant un [ImplementationState] et ouvrant le menu qui le modifie.
///
/// Avec plusieurs [artifactIds], elle sert d'action groupée et affiche [groupLabel].
class ImplementationStateChip extends StatelessWidget {
  /// Construit une pastille pour les artefacts [artifactIds] de la feature active.
  const ImplementationStateChip({
    required this.controller,
    required this.artifactIds,
    required this.state,
    this.groupLabel,
    this.enabled = true,
    this.compact = false,
    super.key,
  });

  /// Contrôleur du projet actif.
  final SpecForgeController controller;

  /// Identifiants des exigences, objets métiers ou impacts SI concernés.
  final List<String> artifactIds;

  /// État courant affiché.
  final ImplementationState state;

  /// Libellé remplaçant l'état pour une action groupée.
  final String? groupLabel;

  /// Faux pour un affichage en lecture seule.
  final bool enabled;

  /// Vrai pour n'afficher que l'icône (en-têtes étroits), l'état restant en infobulle.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final (icon, background, foreground) = groupLabel != null
        ? (
            Icons.checklist_rounded,
            colors.surfaceContainerHighest,
            colors.onSurfaceVariant,
          )
        : switch (state) {
            ImplementationState.toCreate => (
              Icons.add_circle_outline_rounded,
              colors.primaryContainer,
              colors.onPrimaryContainer,
            ),
            ImplementationState.toModify => (
              Icons.build_circle_outlined,
              colors.tertiaryContainer,
              colors.onTertiaryContainer,
            ),
            ImplementationState.existing => (
              Icons.check_circle_outline_rounded,
              colors.surfaceContainerHighest,
              colors.onSurfaceVariant,
            ),
          };
    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: foreground),
          if (!compact) ...[
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                groupLabel ?? state.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: foreground,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ],
      ),
    );
    if (!enabled || artifactIds.isEmpty) {
      return compact ? Tooltip(message: state.label, child: pill) : pill;
    }
    return PopupMenuButton<ImplementationState>(
      tooltip: groupLabel != null
          ? 'Définir l’état dans le SI (seul l’écart est chiffré)'
          : 'État dans le SI : ${state.label} (seul l’écart est chiffré)',
      padding: EdgeInsets.zero,
      initialValue: groupLabel == null ? state : null,
      onSelected: (next) =>
          controller.setImplementationState(artifactIds, next),
      itemBuilder: (_) => [
        for (final value in ImplementationState.values)
          PopupMenuItem<ImplementationState>(
            value: value,
            child: Text(value.label),
          ),
      ],
      child: pill,
    );
  }
}
