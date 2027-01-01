/// Fabrique centrale des cibles collaboratives (**Party Mode** & **Advanced
/// Elicitation**) pour l'ensemble des ateliers SpecForge
/// ([WorkshopCollabTargetFactory]).
library;

import '../../models/collab/workshop_collab_target.dart';
import '../../models/spec_ai_context_snapshot.dart';
import '../../models/spec_forge_stage.dart';
import '../../services/spec_forge_controller.dart';
import 'workshop_collab_launcher_bar.dart';

/// Construit les [WorkshopCollabLauncherConfig] et [WorkshopCollabTarget]
/// normalisés pour chaque atelier IA de `super_spec_forge`.
abstract final class WorkshopCollabTargetFactory {
  /// Convertit une étape [SpecForgeStage] en [SpecWorkshopKind] dédié.
  static SpecWorkshopKind kindForSpecStage(SpecForgeStage stage) =>
      switch (stage) {
        SpecForgeStage.vision => SpecWorkshopKind.specVision,
        SpecForgeStage.lexicon => SpecWorkshopKind.specLexicon,
        SpecForgeStage.specifications => SpecWorkshopKind.specSpecifications,
        SpecForgeStage.eventStorming => SpecWorkshopKind.specEventStorming,
        SpecForgeStage.impactAnalysis => SpecWorkshopKind.specImpactAnalysis,
        SpecForgeStage.businessObjects => SpecWorkshopKind.specBusinessObjects,
        SpecForgeStage.exampleMapping => SpecWorkshopKind.specExampleMapping,
        SpecForgeStage.businessRules => SpecWorkshopKind.specBusinessRules,
        SpecForgeStage.reviewExport => SpecWorkshopKind.specReviewExport,
      };

  /// Construit une configuration de lancement générique pour n'importe quel atelier.
  static WorkshopCollabLauncherConfig build({
    required SpecForgeController controller,
    required String scopeKey,
    required SpecWorkshopKind workshopKind,
    required String title,
    String subtitle = '',
    bool supportsNativeApply = true,
    required SpecAiContextInspection? Function() contextInspectionBuilder,
    Future<void> Function(String consolidatedPrompt)? onApplyToNativeAgent,
    bool useViewFocus = true,
    bool? readOnlyOverride,
  }) => WorkshopCollabLauncherConfig(
    controller: controller,
    readOnlyOverride: readOnlyOverride,
    useViewFocus: useViewFocus,
    target: WorkshopCollabTarget(
      scopeKey: scopeKey,
      workshopKind: workshopKind,
      title: title,
      subtitle: subtitle,
      supportsNativeApply: supportsNativeApply,
      contextInspectionBuilder: contextInspectionBuilder,
      onApplyToNativeAgent: onApplyToNativeAgent,
    ),
  );
}
