/// Signes d'avancement partagés par l'accueil, le menu et la carte
/// d'avancement : pastille d'état ([SpecForgeProgressMark]) et couleurs des
/// décisions attendues.
library;

import 'package:material_ui/material_ui.dart';

import '../models/spec_forge_journey.dart';

/// Fond ambre, réservé aux décisions attendues.
const Color specForgeDecisionFill = Color(0xFFEF9F27);

/// Texte et signe posés sur [specForgeDecisionFill].
const Color specForgeDecisionInk = Color(0xFF412402);

/// Libellé de l'étape où se trouve la feature active.
const String specForgeCurrentStageLabel = 'Étape actuelle';

/// Pastille d'état ; sa forme change avec l'état, pas seulement sa couleur.
class SpecForgeProgressMark extends StatelessWidget {
  /// Crée la pastille de [progress].
  const SpecForgeProgressMark({
    required this.progress,
    this.size = 20,
    super.key,
  });

  /// État affiché.
  final SpecForgeSectionProgress progress;

  /// Taille de l'icône.
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final (icon, tint) = switch (progress) {
      SpecForgeSectionProgress.done => (
        Icons.check_circle_rounded,
        colors.primary,
      ),
      SpecForgeSectionProgress.inProgress => (
        Icons.timelapse_rounded,
        colors.primary,
      ),
      SpecForgeSectionProgress.todo => (
        Icons.circle_outlined,
        colors.onSurfaceVariant,
      ),
    };
    return Icon(icon, size: size, color: tint);
  }
}
