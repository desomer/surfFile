/// Contrôleur et modèles de progression de la séquence « Amélioration auto »
/// du chat Vibe IA ([VibeChatAutomationController]).
///
/// Orchestre l'ouverture du panneau [VibeChatDialog] (via [StyleEditBanner])
/// et l'exécution séquentielle autonome des actions rapides du chat IA
/// (`Préparer depuis la spec`, `Compléter`, `Améliorer`, `Audit & correction`,
/// `Rendre interactif`, `Données réalistes`).
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

/// Étape unitaire de la séquence d'amélioration automatique Vibe IA.
enum VibeAutoImproveStep {
  /// Construit et finalise la page depuis la spécification `SpecBridge` active.
  prepareFromSpec('Préparer depuis la spec'),

  /// Ajoute les éléments fonctionnels manquants (KPI, filtres, actions métier).
  complete('Compléter'),

  /// Améliore l'ergonomie, la hiérarchie visuelle, les espacements et les états.
  improve('Améliorer'),

  /// Exécute le pré-audit déterministe, le plan d'audit et ses lots de correction.
  auditAndFix('Audit & correction'),

  /// Câble les comportements (`behaviors`), filtres, Maître/Détail et `@calculs`.
  makeInteractive('Rendre interactif'),

  /// Enrichit les repositories JSON liés avec des données métier réalistes.
  realisticData('Données réalistes');

  const VibeAutoImproveStep(this.label);

  /// Libellé court affiché dans les indicateurs de progression et le journal.
  final String label;

  /// Ordre canonique identique à la barre d'actions rapides de [VibeChatDialog].
  static const List<VibeAutoImproveStep> defaultSequence =
      <VibeAutoImproveStep>[
        VibeAutoImproveStep.prepareFromSpec,
        VibeAutoImproveStep.complete,
        VibeAutoImproveStep.improve,
        VibeAutoImproveStep.auditAndFix,
        VibeAutoImproveStep.makeInteractive,
        VibeAutoImproveStep.realisticData,
      ];
}

/// État immuable de progression d'une exécution « Amélioration auto ».
@immutable
class VibeAutoImproveProgress {
  /// Crée un instantané de progression en cours.
  const VibeAutoImproveProgress({
    required this.isRunning,
    this.currentStepIndex = -1,
    this.totalSteps = 0,
    this.currentStep,
    this.statusMessage,
  });

  /// État inactif (aucune séquence en cours).
  const VibeAutoImproveProgress.idle({this.statusMessage})
    : isRunning = false,
      currentStepIndex = -1,
      totalSteps = 0,
      currentStep = null;

  /// Indique si une séquence d'amélioration automatique est actuellement active.
  final bool isRunning;

  /// Indice 0-based de l'étape en cours (`-1` hors exécution).
  final int currentStepIndex;

  /// Nombre total d'étapes retenues pour cette exécution.
  final int totalSteps;

  /// Étape actuellement en cours d'exécution, ou `null` hors exécution.
  final VibeAutoImproveStep? currentStep;

  /// Résumé court de statut éventuel.
  final String? statusMessage;

  /// Numéro d'étape 1-based pour l'affichage utilisateur.
  int get displayStepNumber => currentStepIndex >= 0 ? currentStepIndex + 1 : 0;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is VibeAutoImproveProgress &&
          other.isRunning == isRunning &&
          other.currentStepIndex == currentStepIndex &&
          other.totalSteps == totalSteps &&
          other.currentStep == currentStep &&
          other.statusMessage == statusMessage;

  @override
  int get hashCode => Object.hash(
    isRunning,
    currentStepIndex,
    totalSteps,
    currentStep,
    statusMessage,
  );
}

/// Signature d'exécution de la séquence dans un [VibeChatDialog] monté.
typedef VibeAutoImproveRunner =
    Future<bool> Function({List<VibeAutoImproveStep>? steps});

/// Contrôleur partageable permettant à un hôte parent (ex. [SuperDesignerApp]
/// ou `UxSuperDesignerPreviewDialog`) de déclencher, suivre et interrompre une
/// séquence « Amélioration auto » dans le [VibeChatDialog] actif.
class VibeChatAutomationController extends ChangeNotifier {
  VibeAutoImproveProgress _progress = const VibeAutoImproveProgress.idle();
  VoidCallback? _bannerOpenChatDelegate;
  VibeAutoImproveRunner? _dialogRunner;
  VoidCallback? _dialogStopDelegate;
  Completer<void>? _dialogAttachedCompleter;
  bool _starting = false;

  /// Progression courante de la séquence « Amélioration auto ».
  VibeAutoImproveProgress get progress => _progress;

  /// Indique si une séquence est en cours d'initialisation ou d'exécution.
  bool get isRunning => _starting || _progress.isRunning;

  /// Indique si un hôte ([StyleEditBanner] ou [VibeChatDialog]) est connecté.
  bool get isAttached =>
      _dialogRunner != null || _bannerOpenChatDelegate != null;

  /// Enregistre le rappel d'ouverture du panneau de chat porté par [StyleEditBanner].
  void attachBanner(VoidCallback openChatForAutomation) {
    _bannerOpenChatDelegate = openChatForAutomation;
  }

  /// Détache le rappel de [StyleEditBanner] s'il correspond au délégué actif.
  void detachBanner(VoidCallback openChatForAutomation) {
    if (identical(_bannerOpenChatDelegate, openChatForAutomation)) {
      _bannerOpenChatDelegate = null;
    }
  }

  /// Enregistre les rappels d'exécution et d'arrêt du [VibeChatDialog] monté.
  void attachDialog({
    required VibeAutoImproveRunner runSequence,
    required VoidCallback stopSequence,
  }) {
    _dialogRunner = runSequence;
    _dialogStopDelegate = stopSequence;
    final completer = _dialogAttachedCompleter;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
  }

  /// Détache le [VibeChatDialog] s'il correspond au délégué actif.
  void detachDialog(VibeAutoImproveRunner runSequence) {
    if (identical(_dialogRunner, runSequence)) {
      _dialogRunner = null;
      _dialogStopDelegate = null;
      if (_progress.isRunning) {
        updateProgress(const VibeAutoImproveProgress.idle());
      }
    }
  }

  /// Met à jour la progression observée et notifie les écouteurs.
  void updateProgress(VibeAutoImproveProgress next) {
    if (_progress == next) return;
    _progress = next;
    notifyListeners();
  }

  /// Ouvre le chat Vibe IA si besoin et lance la séquence d'amélioration automatique.
  ///
  /// Retourne `true` lorsque toutes les étapes se sont terminées avec succès,
  /// ou `false` si aucun hôte n'est monté, qu'une séquence tourne déjà, ou en
  /// cas d'annulation / d'erreur.
  Future<bool> startAutoImprove({List<VibeAutoImproveStep>? steps}) async {
    if (isRunning) return false;
    if (!isAttached) return false;

    _starting = true;
    notifyListeners();
    try {
      var runner = _dialogRunner;
      if (runner == null) {
        final openBanner = _bannerOpenChatDelegate;
        if (openBanner == null) return false;
        final completer = Completer<void>();
        _dialogAttachedCompleter = completer;
        openBanner();
        try {
          await completer.future.timeout(const Duration(seconds: 3));
        } on TimeoutException {
          return false;
        } finally {
          if (identical(_dialogAttachedCompleter, completer)) {
            _dialogAttachedCompleter = null;
          }
        }
        runner = _dialogRunner;
      }
      if (runner == null) return false;
      return await runner(steps: steps);
    } finally {
      _starting = false;
      notifyListeners();
    }
  }

  /// Demande l'arrêt immédiat de la séquence en cours (et du tour IA actif).
  void stopAutoImprove() {
    _dialogStopDelegate?.call();
  }

  @override
  void dispose() {
    _bannerOpenChatDelegate = null;
    _dialogRunner = null;
    _dialogStopDelegate = null;
    final completer = _dialogAttachedCompleter;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
    _dialogAttachedCompleter = null;
    super.dispose();
  }
}
