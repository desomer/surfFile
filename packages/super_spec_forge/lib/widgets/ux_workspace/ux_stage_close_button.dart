/// Action de clôture des étapes Documents et Revue & Export du wizard UX.
library;

import 'package:material_ui/material_ui.dart';

import '../../models/spec_forge_stage.dart';
import '../../models/ux/ux_forge_stage.dart';
import '../../services/spec_forge_controller.dart';
import '../spec_forge_prism_scope.dart';

/// Clôture ou rouvre [stage] sur la feature active sans changer d'écran.
class UxStageCloseButton extends StatelessWidget {
  /// Crée l'action dans une vue déjà à l'écoute du [controller].
  const UxStageCloseButton({
    required this.controller,
    required this.stage,
    super.key,
  });

  /// Contrôleur qui enregistre le statut de l'étape.
  final SpecForgeController controller;

  /// Étape dont le statut doit changer.
  final UxForgeStage stage;

  @override
  Widget build(BuildContext context) {
    final isClosed = controller.project?.uxSpec.isStageValidated(stage) == true;
    final onPressed = controller.isSending || !SpecForgePrismScope.of(context).canEdit
        ? null
        : () => controller.setUxStageStatus(
            stage,
            isClosed ? SpecStageStatus.inProgress : SpecStageStatus.validated,
          );
    return Tooltip(
      message: isClosed
          ? 'Rouvrir l’étape « ${stage.shortLabel} »'
          : 'Clôturer l’étape « ${stage.shortLabel} » pour la feature active',
      child: isClosed
          ? OutlinedButton.icon(
              onPressed: onPressed,
              icon: Icon(
                Icons.check_circle_rounded,
                size: 16,
                color: Theme.of(context).colorScheme.primary,
              ),
              label: const Text('Étape clôturée'),
            )
          : FilledButton.tonalIcon(
              onPressed: onPressed,
              icon: const Icon(Icons.check_rounded, size: 16),
              label: const Text('Clôturer l’étape'),
            ),
    );
  }
}
