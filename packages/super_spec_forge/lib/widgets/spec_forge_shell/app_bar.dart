part of '../spec_forge_shell.dart';

/// Annuler et rétablir depuis la barre d’application.
extension _ShellAppBar on _SpecForgeShellState {
  ({
    bool canUndo,
    bool canRedo,
    VoidCallback onUndo,
    VoidCallback onRedo,
    String undoTooltip,
    String redoTooltip,
  })?
  _resolveAppBarUndoRedo(SpecForgeProject? project, SpecForgePrism prism) {
    if (_showLandingPage) return null;
    // Le Plan n'annule que son affichage : utile même en lecture seule, et sans
    // risque de défaire à l'aveugle une modification d'une autre page Design
    if (_selectedRailIndex == _railDesign &&
        _activeDesignLinkId == 'architecture_plan') {
      return (
        canUndo: _planHistoryController.canUndo,
        canRedo: _planHistoryController.canRedo,
        onUndo: _planHistoryController.undo,
        onRedo: _planHistoryController.redo,
        undoTooltip: 'Annuler — Affichage du plan (Ctrl+Z)',
        redoTooltip: 'Rétablir — Affichage du plan (Ctrl+Y)',
      );
    }
    if (!prism.canEdit) return null;
    final ctrl = widget.controller;
    switch (_selectedRailIndex) {
      case _railDesign:
        if (_activeDesignLinkId == 'modeling_dictionary' ||
            _activeDesignLinkId == 'architecture_decisions') {
          return null;
        }
        if (_activeDesignLinkId == 'glossary_governance') {
          return (
            canUndo: ctrl.canUndoGlossaryGovernance,
            canRedo: ctrl.canRedoGlossaryGovernance,
            onUndo: ctrl.undoGlossaryGovernance,
            onRedo: ctrl.redoGlossaryGovernance,
            undoTooltip: 'Annuler — Gouvernance glossaire (Undo)',
            redoTooltip: 'Rétablir — Gouvernance glossaire (Redo)',
          );
        }
        return (
          canUndo: ctrl.canUndoDomainCatalog,
          canRedo: ctrl.canRedoDomainCatalog,
          onUndo: ctrl.undoDomainCatalog,
          onRedo: ctrl.redoDomainCatalog,
          undoTooltip: 'Annuler — Urbanisme & Design (Undo)',
          redoTooltip: 'Rétablir — Urbanisme & Design (Redo)',
        );
      case _railBuild:
        if (_activeBuildLinkId == 'tech_stacks' ||
            _activeBuildLinkId == 'agentic_prompts' ||
            _activeBuildLinkId == 'front_nocode') {
          return (
            canUndo: ctrl.canUndoDomainCatalog,
            canRedo: ctrl.canRedoDomainCatalog,
            onUndo: ctrl.undoDomainCatalog,
            onRedo: ctrl.redoDomainCatalog,
            undoTooltip: 'Annuler — Urbanisme & Design (Undo)',
            redoTooltip: 'Rétablir — Urbanisme & Design (Redo)',
          );
        }
        return null;
      case _railSpec:
        if (_activeSpecLinkId == 'company_glossary') {
          return (
            canUndo: ctrl.canUndoGlossary,
            canRedo: ctrl.canRedoGlossary,
            onUndo: ctrl.undoCompanyGlossary,
            onRedo: ctrl.redoCompanyGlossary,
            undoTooltip: 'Annuler — Glossaire (Undo)',
            redoTooltip: 'Rétablir — Glossaire (Redo)',
          );
        }
        if (_activeSpecLinkId == 'enterprise_rates') {
          return (
            canUndo: ctrl.canUndoEnterpriseRateCard,
            canRedo: ctrl.canRedoEnterpriseRateCard,
            onUndo: ctrl.undoEnterpriseRateCard,
            onRedo: ctrl.redoEnterpriseRateCard,
            undoTooltip: 'Annuler — Grille tarifaire (Undo)',
            redoTooltip: 'Rétablir — Grille tarifaire (Redo)',
          );
        }
        if (project == null) return null;
        return (
          canUndo: ctrl.canUndo,
          canRedo: ctrl.canRedo,
          onUndo: ctrl.undo,
          onRedo: ctrl.redo,
          undoTooltip: 'Annuler (Undo)',
          redoTooltip: 'Rétablir (Redo)',
        );
      default:
        return null;
    }
  }
}
