/// Lecture seule des features closes ([ClosedFeatureGuard]) : leur contenu ne
/// change plus tant qu'elles ne sont pas rouvertes.
library;

import '../models/spec_forge_project.dart';
import '../models/spec_initiative.dart';

/// Modification refusée car elle touche une feature close.
class ClosedFeatureLockedException implements Exception {
  /// Crée un refus nommant les features [labels].
  const ClosedFeatureLockedException(this.labels);

  /// Features closes concernées.
  final List<String> labels;

  @override
  String toString() =>
      'Modification refusée : ${labels.join(', ')} '
      '${labels.length > 1 ? 'sont closes' : 'est close'}. '
      'Rouvrez-la depuis Livrables › Clôturer pour la modifier.';
}

/// Protège les features closes d'un projet.
///
/// Restent libres : l'étape affichée, qui n'est qu'une navigation, et les
/// résultats de tests, qui ne modifient pas la spécification.
abstract final class ClosedFeatureGuard {
  /// Retourne [after] où chaque feature close de [before] a retrouvé son contenu,
  /// et les libellés de celles dont le contenu avait changé.
  ///
  /// Les écarts limités à l'état des étapes ou aux diagnostics sont annulés sans
  /// être signalés : changer d'étape en produit.
  static ({SpecForgeProject project, List<String> blocked}) restore(
    SpecForgeProject? before,
    SpecForgeProject after,
  ) {
    if (before == null || before.id != after.id || identical(before, after)) {
      return (project: after, blocked: const <String>[]);
    }
    final blocked = <String>[];
    final replacements = <String, SpecFeatureSpec>{};
    final missing = <(SpecInitiative, SpecFeatureSpec)>[];
    for (final initiative in before.initiatives) {
      for (final closed in initiative.features) {
        if (!closed.status.isClosed) continue;
        final next = after.featureById(closed.id);
        if (next == null) {
          blocked.add(closed.displayLabel);
          missing.add((initiative, closed));
          continue;
        }
        if (identical(next, closed)) continue;
        final kept = _keepContent(closed, next);
        if (kept == next) continue;
        replacements[closed.id] = kept;
        if (_hasContentChange(kept, next)) blocked.add(closed.displayLabel);
      }
    }
    if (replacements.isEmpty && missing.isEmpty) {
      return (project: after, blocked: const <String>[]);
    }

    final initiatives = <SpecInitiative>[
      for (final initiative in after.initiatives)
        initiative.copyWith(
          features: [
            for (final feature in initiative.features)
              replacements[feature.id] ?? feature,
            for (final (source, feature) in missing)
              if (source.id == initiative.id) feature,
          ],
        ),
    ];
    // Initiative supprimée avec ses features closes : elle revient avec elles.
    final presentIds = {for (final initiative in initiatives) initiative.id};
    for (final initiative in before.initiatives) {
      if (presentIds.contains(initiative.id)) continue;
      final features = [
        for (final (source, feature) in missing)
          if (source.id == initiative.id) feature,
      ];
      if (features.isNotEmpty) {
        initiatives.add(initiative.copyWith(features: features));
      }
    }
    return (
      project: after.copyWith(
        initiatives: initiatives,
        activeFeatureId: after.activeFeatureId,
        updatedAt: after.updatedAt,
      ),
      blocked: blocked,
    );
  }

  static SpecFeatureSpec _keepContent(
    SpecFeatureSpec closed,
    SpecFeatureSpec next,
  ) => closed.copyWith(
    currentStage: next.currentStage,
    uxSpec: closed.uxSpec.copyWith(currentStage: next.uxSpec.currentStage),
    qaSpec: closed.qaSpec.copyWith(
      currentStage: next.qaSpec.currentStage,
      testRuns: next.qaSpec.testRuns,
    ),
    costSpec: closed.costSpec.copyWith(
      currentStage: next.costSpec.currentStage,
    ),
  );

  static bool _hasContentChange(SpecFeatureSpec kept, SpecFeatureSpec next) =>
      kept.copyWith(
        stageStates: next.stageStates,
        coherenceIssues: next.coherenceIssues,
        uxSpec: kept.uxSpec.copyWith(
          stageStates: next.uxSpec.stageStates,
          coherenceIssues: next.uxSpec.coherenceIssues,
        ),
        qaSpec: kept.qaSpec.copyWith(
          stageStates: next.qaSpec.stageStates,
          coherenceIssues: next.qaSpec.coherenceIssues,
        ),
        costSpec: kept.costSpec.copyWith(
          stageStates: next.costSpec.stageStates,
          coherenceIssues: next.costSpec.coherenceIssues,
        ),
      ) !=
      next;
}
