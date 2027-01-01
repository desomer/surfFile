/// Atelier complet de gestion, triage et priorisation des demandes Run
/// ([RunRequestsView], [showRunRequestDialog]).
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shortid/shortid.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show DirectoryPickerCallback, VibeChatAttachment;

import '../../models/architecture_decision_record.dart';
import '../../models/domain_catalog.dart';
import '../../models/run/run_recurring_task.dart';
import '../../models/run/run_request.dart';
import '../../models/run/run_requests_ui_state.dart';
import '../../models/run/user_story_wizard_models.dart';
import '../../services/exporters/run_request_exporter.dart';
import '../../services/search/workspace_similarity_analyzer.dart';
import '../../services/spec_forge_controller.dart';
import '../build/markdown_rules_preview.dart';
import '../spec_chat_focus.dart';
import '../spec_split_handle.dart';
import '../workspace/hybrid_similarity_widgets.dart';
import 'backlog_breadcrumb_bar.dart';
import 'run_request_detail_sections.dart';
import 'run_request_editor_view.dart';
import 'run_requests_chat_pane.dart';
import 'run_requests_kanban_view.dart';
import 'run_requests_matrix_view.dart';
import 'three_amigos_view.dart';
import 'user_story_wizard_view.dart';

export '../../models/run/run_requests_ui_state.dart'
    show
        RequestsBacklogScope,
        RunRequestSortMode,
        RunRequestsUiState,
        RunRequestsViewMode;

/// Contrôleur de sous-navigation de [RunRequestsView] (niveau `0` = backlog,
/// niveau `1` = sous-page dédiée « Three Amigos » ou « Édition ») synchronisé
/// avec l'AppBar du shell.
class RunRequestsNavigationController extends ChangeNotifier {
  int _level = 0;
  String? _activeRequestCode;
  String? _activeSubPageLabel;
  VoidCallback? _backCallback;
  void Function({String? projectId, String? initiativeId, String? featureId})?
  _openWizardCallback;
  ({String? projectId, String? initiativeId, String? featureId})?
  _pendingWizardRequest;
  Object? _owner;

  /// Niveau courant (`0` = vue backlog, `1` = sous-page dédiée).
  int get level => _level;

  /// Code du ticket actuellement ouvert en sous-page (ex. `REQ-001`), ou `null`.
  String? get activeRequestCode => _activeRequestCode;

  /// Libellé de la sous-page active (`Three Amigos`, `Édition`, `Wizard User Stories`), ou `null`.
  String? get activeSubPageLabel => _activeSubPageLabel;

  /// Demande l'ouverture directe du Wizard User Stories (immédiate si la vue
  /// backlog est montée, ou différée au prochain attachement).
  void requestOpenUserStoryWizard({
    String? projectId,
    String? initiativeId,
    String? featureId,
  }) {
    final opener = _openWizardCallback;
    if (opener != null) {
      opener(
        projectId: projectId,
        initiativeId: initiativeId,
        featureId: featureId,
      );
      return;
    }
    _pendingWizardRequest = (
      projectId: projectId,
      initiativeId: initiativeId,
      featureId: featureId,
    );
  }

  ({String? projectId, String? initiativeId, String? featureId})?
  _takePendingWizardRequest() {
    final pending = _pendingWizardRequest;
    _pendingWizardRequest = null;
    return pending;
  }

  void _attach(
    Object owner,
    int level,
    String? requestCode,
    String? subPageLabel,
    VoidCallback backCallback, {
    void Function({
      String? projectId,
      String? initiativeId,
      String? featureId,
    })?
    openWizardCallback,
  }) {
    _owner = owner;
    _level = level;
    _activeRequestCode = requestCode;
    _activeSubPageLabel = subPageLabel;
    _backCallback = backCallback;
    _openWizardCallback = openWizardCallback;
  }

  void _detach(Object owner) {
    if (_owner != owner) return;
    _owner = null;
    _level = 0;
    _activeRequestCode = null;
    _activeSubPageLabel = null;
    _backCallback = null;
    _openWizardCallback = null;
  }

  void _update(int level, {String? requestCode, String? subPageLabel}) {
    if (_level == level &&
        _activeRequestCode == requestCode &&
        _activeSubPageLabel == subPageLabel) {
      return;
    }
    _level = level;
    _activeRequestCode = requestCode;
    _activeSubPageLabel = subPageLabel;
    notifyListeners();
  }

  /// Réinitialise la sous-navigation sans notifier (appelé lors d'un changement d'onglet).
  void reset() {
    _level = 0;
    _activeRequestCode = null;
    _activeSubPageLabel = null;
  }

  /// Remonte d'un niveau (ferme la sous-page active et revient à la fiche ticket).
  void goBack() {
    _backCallback?.call();
  }
}

/// Icône associée à un [RunRequestsViewMode].
IconData runRequestsViewModeIcon(RunRequestsViewMode mode) => switch (mode) {
  RunRequestsViewMode.masterDetail => Icons.view_sidebar_outlined,
  RunRequestsViewMode.kanban => Icons.view_kanban_outlined,
  RunRequestsViewMode.matrix => Icons.grid_view_rounded,
};

/// Couleur sémantique associée à un [RunRequestType].
Color runRequestTypeColor(RunRequestType type, ColorScheme colors) =>
    switch (type) {
      RunRequestType.incident => colors.error,
      RunRequestType.defect => Colors.deepOrange.shade700,
      RunRequestType.productEnhancement => colors.primary,
      RunRequestType.technicalEnhancement => Colors.teal.shade700,
      RunRequestType.technicalDebt => Colors.amber.shade800,
      RunRequestType.architecture => Colors.indigo.shade700,
      RunRequestType.aiInitiative => Colors.purple.shade700,
    };

/// Icône associée à un [RunRequestType].
IconData runRequestTypeIcon(RunRequestType type) => switch (type) {
  RunRequestType.incident => Icons.local_fire_department_rounded,
  RunRequestType.defect => Icons.bug_report_outlined,
  RunRequestType.productEnhancement => Icons.auto_awesome_outlined,
  RunRequestType.technicalEnhancement => Icons.tune_rounded,
  RunRequestType.technicalDebt => Icons.cleaning_services_outlined,
  RunRequestType.architecture => Icons.account_tree_outlined,
  RunRequestType.aiInitiative => Icons.psychology_outlined,
};

/// Couleur sémantique associée à un [RunImpactLevel].
Color runImpactLevelColor(RunImpactLevel level, ColorScheme colors) =>
    switch (level) {
      RunImpactLevel.critical => colors.error,
      RunImpactLevel.high => Colors.deepOrange.shade700,
      RunImpactLevel.medium => colors.primary,
      RunImpactLevel.low => colors.outline,
    };

/// Couleur sémantique associée à un [RunRequestLevel] (`complexity` ou `risk`).
Color runRequestLevelColor(RunRequestLevel level, ColorScheme colors) =>
    switch (level) {
      RunRequestLevel.high => colors.error,
      RunRequestLevel.medium => Colors.amber.shade800,
      RunRequestLevel.low => Colors.teal.shade700,
    };

/// Couleur sémantique associée à un [RunRequestStatus].
Color runRequestStatusColor(RunRequestStatus status, ColorScheme colors) =>
    switch (status) {
      RunRequestStatus.newRequest => colors.secondary,
      RunRequestStatus.triage => Colors.amber.shade800,
      RunRequestStatus.qualified => colors.primary,
      RunRequestStatus.planned => Colors.indigo.shade600,
      RunRequestStatus.inProgress => Colors.teal.shade700,
      RunRequestStatus.resolved => Colors.green.shade700,
      RunRequestStatus.rejected => colors.outline,
    };

/// Couleur d'accent associée à un [SpecForgeTaskSpace].
Color specForgeTaskSpaceColor(SpecForgeTaskSpace space, ColorScheme colors) =>
    switch (space) {
      SpecForgeTaskSpace.spec => colors.primary,
      SpecForgeTaskSpace.design => Colors.indigo.shade600,
      SpecForgeTaskSpace.build => Colors.teal.shade700,
      SpecForgeTaskSpace.run => Colors.deepOrange.shade700,
      SpecForgeTaskSpace.ai => Colors.purple.shade700,
    };

/// Icône associée à un [SpecForgeTaskTarget].
IconData specForgeTaskTargetIcon(SpecForgeTaskTarget target) => switch (target) {
  SpecForgeTaskTarget.specWizard => Icons.auto_awesome_rounded,
  SpecForgeTaskTarget.specUxWizard => Icons.design_services_rounded,
  SpecForgeTaskTarget.specQaWizard => Icons.science_rounded,
  SpecForgeTaskTarget.specProjectAudit => Icons.fact_check_rounded,
  SpecForgeTaskTarget.specCostWizard => Icons.calculate_rounded,
  SpecForgeTaskTarget.specInitiatives => Icons.flag_outlined,
  SpecForgeTaskTarget.specReverseSpec => Icons.manage_search_rounded,
  SpecForgeTaskTarget.specCompanyGlossary => Icons.language_rounded,
  SpecForgeTaskTarget.specModelingDictionary => Icons.rule_folder_outlined,
  SpecForgeTaskTarget.designDomainManagement => Icons.domain_rounded,
  SpecForgeTaskTarget.designSystemsServices => Icons.apps_rounded,
  SpecForgeTaskTarget.designContextMap => Icons.account_tree_rounded,
  SpecForgeTaskTarget.designArchitecturePlan => Icons.layers_rounded,
  SpecForgeTaskTarget.designAdr => Icons.gavel_rounded,
  SpecForgeTaskTarget.designModelsContracts => Icons.data_object_rounded,
  SpecForgeTaskTarget.designValueObjects => Icons.diamond_outlined,
  SpecForgeTaskTarget.designGlossaryGovernance => Icons.gpp_good_outlined,
  SpecForgeTaskTarget.designUsecaseOrchestration =>
    Icons.check_circle_outline_rounded,
  SpecForgeTaskTarget.designInboundEntryPoints => Icons.hub_outlined,
  SpecForgeTaskTarget.designOutboundMapping => Icons.map_outlined,
  SpecForgeTaskTarget.designFrontDesignSystem => Icons.palette_outlined,
  SpecForgeTaskTarget.designFrontPresentation =>
    Icons.dashboard_customize_outlined,
  SpecForgeTaskTarget.designFrontNavigation => Icons.route_outlined,
  SpecForgeTaskTarget.designOpenSpec => Icons.integration_instructions_outlined,
  SpecForgeTaskTarget.buildTechStacks => Icons.layers_outlined,
  SpecForgeTaskTarget.buildAgenticPrompts => Icons.terminal_rounded,
  SpecForgeTaskTarget.buildFrontNoCode => Icons.dashboard_customize_rounded,
  SpecForgeTaskTarget.runRecurringTasks => Icons.autorenew_rounded,
  SpecForgeTaskTarget.globalQuestion => Icons.question_answer_outlined,
};

/// Ouvre le formulaire complet de création ou d'édition d'une [RunRequest].
Future<RunRequest?> showRunRequestDialog(
  BuildContext context, {
  required RunCatalog runCatalog,
  required DomainCatalog domainCatalog,
  required AdrCatalog adrCatalog,
  RunRequest? existing,
}) => showDialog<RunRequest>(
  context: context,
  builder: (_) => _RunRequestEditDialog(
    runCatalog: runCatalog,
    domainCatalog: domainCatalog,
    adrCatalog: adrCatalog,
    existing: existing,
  ),
);

/// Atelier complet de gestion des demandes Run (Liste & Fiche, Kanban, Matrice
/// et Chat IA de triage).
class RunRequestsView extends StatefulWidget {
  /// Crée l'atelier Demandes / Backlog connecté à [controller] pour [backlogScope].
  const RunRequestsView({
    required this.controller,
    this.backlogScope = RequestsBacklogScope.run,
    this.title,
    this.navigationController,
    this.onOpenRunTask,
    this.onOpenAdr,
    this.onOpenSpecProject,
    this.onOpenWizardTarget,
    this.onOpenArtifact,
    this.pickAttachments,
    this.pasteAttachments,
    this.hasClipboardMedia,
    this.pasteClipboardMedia,
    this.pickDirectory,
    super.key,
  });

  /// Contrôleur principal.
  final SpecForgeController controller;

  /// Périmètre de persistance du backlog (`run` ou `build`).
  final RequestsBacklogScope backlogScope;

  /// Titre optionnel affiché dans la barre d'en-tête (par défaut [backlogScope.label]).
  final String? title;

  /// Contrôleur optionnel de sous-navigation (retour AppBar & fil d'Ariane Three Amigos).
  final RunRequestsNavigationController? navigationController;

  /// Callback optionnelle pour ouvrir une tâche récurrente Run liée.
  final ValueChanged<String>? onOpenRunTask;

  /// Callback optionnelle pour ouvrir un ADR Design lié.
  final ValueChanged<String>? onOpenAdr;

  /// Sélecteur natif de dossier local optionnel (injectable en tests).
  final DirectoryPickerCallback? pickDirectory;

  /// Callback optionnelle pour ouvrir le projet / portefeuille Spec lié.
  final void Function(String projectId, {String? initiativeId})?
  onOpenSpecProject;

  /// Callback optionnelle pour ouvrir directement un wizard ou une page
  /// `super_spec_forge` permettant de réaliser le ticket.
  final void Function(SpecForgeTaskTarget target, RunRequest request)?
  onOpenWizardTarget;

  /// Callback optionnelle ouvrant directement un artefact cliqué (`EXF`, `RG`,
  /// `SCR`, `JRN`, `SCN`, `FIX`, `FEAT`) dans le wizard Spec, UX ou Gherkin.
  final void Function(SpecForgeArtifactNavigationTarget target)? onOpenArtifact;

  /// Sélecteurs optionnels de pièces jointes et presse-papiers pour le chat IA.
  final Future<List<VibeChatAttachment>> Function()? pickAttachments;
  final Future<List<VibeChatAttachment>> Function()? pasteAttachments;
  final bool Function()? hasClipboardMedia;
  final Future<List<VibeChatAttachment>> Function()? pasteClipboardMedia;

  @override
  State<RunRequestsView> createState() => _RunRequestsViewState();
}

class _RunRequestsViewState extends State<RunRequestsView> {
  static const double _defaultChatFraction = 0.27;
  static const double _defaultMasterWidth = 330.0;
  static const double _minMasterWidth = 250.0;
  static const double _minDetailWidth = 380.0;

  final GlobalKey _outerSplitRowKey = GlobalKey();
  final GlobalKey _splitRowKey = GlobalKey();
  final TextEditingController _searchCtrl = TextEditingController();
  double _chatFraction = _defaultChatFraction;
  double _masterWidth = _defaultMasterWidth;
  double _chatDragOffset = SpecSplitHandle.width / 2;
  double _masterDragOffset = SpecSplitHandle.width / 2;

  late RunRequestsUiState _uiState;
  late int _lastHandledUiRevision;
  String? _lastKnownAiAffectedRequestId;
  String? _activeBacklogId;
  String? _threeAmigosRequestId;
  String? _editingRequestId;
  bool _userStoryWizardOpen = false;
  String? _wizardProjectId;
  String? _wizardInitiativeId;
  String? _wizardFeatureId;

  RequestsBacklogScope get _scope => widget.backlogScope;

  RunCatalog get _backlogCatalog => widget.controller.requestsCatalogFor(_scope);

  void _openThreeAmigos(RunRequest request) {
    setState(() {
      _editingRequestId = null;
      _userStoryWizardOpen = false;
      _threeAmigosRequestId = request.id;
    });
    widget.navigationController?._update(
      1,
      requestCode: request.code,
      subPageLabel: 'Three Amigos',
    );
  }

  void _openRequestEditor(RunRequest request) {
    setState(() {
      _threeAmigosRequestId = null;
      _userStoryWizardOpen = false;
      _editingRequestId = request.id;
    });
    widget.navigationController?._update(
      1,
      requestCode: request.code,
      subPageLabel: 'Édition',
    );
  }

  void _openUserStoryWizard({
    String? projectId,
    String? initiativeId,
    String? featureId,
  }) {
    setState(() {
      _threeAmigosRequestId = null;
      _editingRequestId = null;
      _userStoryWizardOpen = true;
      _wizardProjectId = projectId;
      _wizardInitiativeId = initiativeId;
      _wizardFeatureId = featureId;
    });
    widget.navigationController?._update(
      1,
      requestCode: 'Feature',
      subPageLabel: 'Wizard User Stories',
    );
  }

  void _closeSubPage() {
    if (_threeAmigosRequestId == null &&
        _editingRequestId == null &&
        !_userStoryWizardOpen) {
      return;
    }
    setState(() {
      _threeAmigosRequestId = null;
      _editingRequestId = null;
      _userStoryWizardOpen = false;
      _wizardProjectId = null;
      _wizardInitiativeId = null;
      _wizardFeatureId = null;
    });
    widget.navigationController?._update(0);
  }

  @override
  void initState() {
    super.initState();
    _syncFromController();
    final pendingWizard = widget.navigationController
        ?._takePendingWizardRequest();
    if (pendingWizard != null) {
      _userStoryWizardOpen = true;
      _wizardProjectId = pendingWizard.projectId;
      _wizardInitiativeId = pendingWizard.initiativeId;
      _wizardFeatureId = pendingWizard.featureId;
    }
    widget.navigationController?._attach(
      this,
      _userStoryWizardOpen ? 1 : 0,
      _userStoryWizardOpen ? 'Feature' : null,
      _userStoryWizardOpen ? 'Wizard User Stories' : null,
      _closeSubPage,
      openWizardCallback: _openUserStoryWizard,
    );
  }

  @override
  void didUpdateWidget(covariant RunRequestsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.navigationController != widget.navigationController) {
      oldWidget.navigationController?._detach(this);
      final openId = _threeAmigosRequestId ?? _editingRequestId;
      final openReq = _backlogCatalog.requestById(openId);
      final subLabel = _userStoryWizardOpen
          ? 'Wizard User Stories'
          : (_threeAmigosRequestId != null
                ? 'Three Amigos'
                : (_editingRequestId != null ? 'Édition' : null));
      widget.navigationController?._attach(
        this,
        (_userStoryWizardOpen || openReq != null) ? 1 : 0,
        _userStoryWizardOpen ? 'Feature' : openReq?.code,
        (_userStoryWizardOpen || openReq != null) ? subLabel : null,
        _closeSubPage,
        openWizardCallback: _openUserStoryWizard,
      );
    }
    if (oldWidget.backlogScope != widget.backlogScope ||
        oldWidget.controller != widget.controller) {
      _threeAmigosRequestId = null;
      _editingRequestId = null;
      _userStoryWizardOpen = false;
      _wizardProjectId = null;
      _wizardInitiativeId = null;
      _wizardFeatureId = null;
      widget.navigationController?._update(0);
      _syncFromController();
    }
  }

  void _syncFromController() {
    _activeBacklogId = widget.controller.activeBacklogFor(_scope).id;
    _uiState = widget.controller.requestsUiStateFor(_scope);
    _searchCtrl.text = _uiState.searchQuery;
    _lastHandledUiRevision = widget.controller.requestsUiRevisionFor(_scope);
    _lastKnownAiAffectedRequestId = widget.controller
        .lastAiAffectedRequestIdFor(_scope);
  }

  @override
  void dispose() {
    widget.navigationController?._detach(this);
    _searchCtrl.dispose();
    super.dispose();
  }

  void _setUiState(RunRequestsUiState next) {
    setState(() => _uiState = next);
    if (_searchCtrl.text != next.searchQuery) {
      _searchCtrl.value = TextEditingValue(
        text: next.searchQuery,
        selection: TextSelection.collapsed(offset: next.searchQuery.length),
      );
    }
    widget.controller.updateRunRequestsUiState(
      next,
      notify: false,
      scope: _scope,
    );
  }

  void _syncUiStateFromAiToolsIfNeeded() {
    final rev = widget.controller.requestsUiRevisionFor(_scope);
    if (rev != _lastHandledUiRevision) {
      _lastHandledUiRevision = rev;
      _uiState = widget.controller.requestsUiStateFor(_scope);
      if (_searchCtrl.text != _uiState.searchQuery) {
        _searchCtrl.value = TextEditingValue(
          text: _uiState.searchQuery,
          selection: TextSelection.collapsed(
            offset: _uiState.searchQuery.length,
          ),
        );
      }
    }
  }

  void _resetFilters() => _setUiState(_uiState.resetFilters());

  void _toggleBuiltInQuickView(String id) {
    if (_uiState.activeQuickViewId == id) {
      _resetFilters();
      return;
    }
    _setUiState(_uiState.applyBuiltInPreset(id));
  }

  void _applySavedView(RunRequestSavedView view) {
    if (_uiState.activeQuickViewId == view.id) {
      _resetFilters();
      return;
    }
    _setUiState(_uiState.applySavedView(view));
  }

  Future<void> _saveCurrentFilterView() async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => const _SaveFilterViewDialog(),
    );
    if (name == null || name.isEmpty || !mounted) return;
    final view = _uiState.toSavedView(
      id: 'view_${shortid.generate()}',
      name: name,
    );
    await widget.controller.upsertRunRequestSavedView(view, scope: _scope);
    if (!mounted) return;
    _setUiState(_uiState.copyWith(activeQuickViewId: view.id));
    _showSnack('Vue rapide « ${view.name} » enregistrée.');
  }

  void _showSnack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(text),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
  }

  Future<void> _createRequest() async {
    final created = await showRunRequestDialog(
      context,
      runCatalog: _backlogCatalog,
      domainCatalog: widget.controller.domainCatalog,
      adrCatalog: widget.controller.adrCatalog,
    );
    if (created == null || !mounted) return;
    final saved = await widget.controller.upsertRunRequest(
      created,
      scope: _scope,
    );
    if (!mounted) return;
    _setUiState(_uiState.copyWith(selectedRequestId: saved.id));
    _showSnack('Demande ${saved.code} créée.');
  }

  void _editRequest(RunRequest req) => _openRequestEditor(req);

  Future<void> _deleteRequest(RunRequest req) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Supprimer la demande ${_scope.shortLabel} ?'),
        content: Text('Voulez-vous supprimer « ${req.displayLabel} » ?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await widget.controller.deleteRunRequest(req.id, scope: _scope);
    if (!mounted) return;
    if (_uiState.selectedRequestId == req.id) {
      _setUiState(_uiState.copyWith(clearSelectedRequestId: true));
    }
    _showSnack('Demande ${req.code} supprimée.');
  }

  Future<void> _seedDefaults() async {
    final added = await widget.controller.seedDefaultRunRequests(scope: _scope);
    if (!mounted) return;
    final requests = _backlogCatalog.requests;
    if (_uiState.selectedRequestId == null && requests.isNotEmpty) {
      _setUiState(_uiState.copyWith(selectedRequestId: requests.first.id));
    }
    _showSnack(
      added > 0
          ? '$added demande(s) d’exemple ajoutée(s).'
          : 'Les demandes d’exemple sont déjà présentes.',
    );
  }

  Future<void> _copyYaml(RunRequest req) async {
    final yaml = RunRequestExporter.toYaml(
      req,
      domainCatalog: widget.controller.domainCatalog,
      runCatalog: _backlogCatalog,
      adrCatalog: widget.controller.adrCatalog,
    );
    await Clipboard.setData(ClipboardData(text: yaml));
    _showSnack('YAML de ${req.code} copié dans le presse-papiers.');
  }

  Future<void> _copyMarkdown(RunRequest req) async {
    final md = RunRequestExporter.toMarkdown(
      req,
      domainCatalog: widget.controller.domainCatalog,
      runCatalog: _backlogCatalog,
      adrCatalog: widget.controller.adrCatalog,
    );
    await Clipboard.setData(ClipboardData(text: md));
    _showSnack('Fiche Markdown de ${req.code} copiée.');
  }

  Future<void> _copyCatalogMarkdown(List<RunRequest> requests) async {
    final md = RunRequestExporter.catalogToMarkdown(
      requests,
      domainCatalog: widget.controller.domainCatalog,
      runCatalog: _backlogCatalog,
      adrCatalog: widget.controller.adrCatalog,
    );
    await Clipboard.setData(ClipboardData(text: md));
    _showSnack('Synthèse Markdown (${requests.length} demande(s)) copiée.');
  }

  Future<void> _promoteToInitiative(RunRequest req) async {
    if (widget.controller.project == null) {
      _showSnack(
        'Ouvrez un projet Spec (ou utilisez « Créer Projet Spec ») pour créer une Initiative.',
      );
      return;
    }
    final created = await widget.controller.promoteRunRequestToInitiative(
      req.id,
      scope: _scope,
    );
    if (!mounted) return;
    if (created == null) {
      _showSnack('Impossible de créer l’initiative Spec.');
      return;
    }
    _showSnack(
      'Initiative ${created.code} créée et liée à ${req.code}.',
    );
  }

  Future<void> _promoteToProject(RunRequest req) async {
    final created = await widget.controller.promoteRunRequestToProject(
      req.id,
      scope: _scope,
    );
    if (!mounted) return;
    if (created == null) {
      _showSnack('Impossible de créer le projet Spec.');
      return;
    }
    _showSnack('Projet Spec « ${created.name} » créé et lié à ${req.code}.');
  }

  Future<void> _promoteToAdr(RunRequest req) async {
    final created = await widget.controller.promoteRunRequestToAdr(
      req.id,
      scope: _scope,
    );
    if (!mounted) return;
    if (created == null) {
      _showSnack('Impossible de créer l’ADR.');
      return;
    }
    _showSnack('${created.code} créé en brouillon et lié à ${req.code}.');
  }

  Future<void> _moveRequestToAnotherBacklog(RunRequest req) async {
    final registry = widget.controller.backlogRegistryFor(_scope);
    final activeId = registry.effectiveActiveBacklog.id;
    final targets = registry.activeBacklogs
        .where((b) => b.id != activeId)
        .toList(growable: false);
    if (targets.isEmpty) return;

    final targetId = await showMoveRequestBacklogDialog(
      context,
      request: req,
      targetBacklogs: targets,
    );
    if (targetId == null || !mounted) return;
    final targetName = registry.byId(targetId)?.name ?? targetId;
    final moved = await widget.controller.moveRunRequestToBacklog(
      requestId: req.id,
      targetBacklogId: targetId,
      scope: _scope,
    );
    if (!mounted || moved == null) return;
    if (_uiState.selectedRequestId == req.id) {
      _setUiState(_uiState.copyWith(clearSelectedRequestId: true));
    }
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('${moved.code} déplacé vers « $targetName ».'),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 4),
          action: SnackBarAction(
            label: 'Ouvrir',
            onPressed: () {
              unawaited(
                widget.controller.selectBacklog(targetId, scope: _scope),
              );
            },
          ),
        ),
      );
  }

  File? _resolveMarkdownImage(String href) => widget.controller
      .resolveBacklogAttachmentFile(scope: _scope, href: href);

  void _openMarkdownLink(String href, {RunRequest? request}) {
    final artifact = SpecForgeArtifactNavigationTarget.tryParseHref(
      href,
      fallbackProjectId: request?.links.projectId ?? widget.controller.project?.id,
      fallbackFeatureId: request?.links.featureId,
    );
    if (artifact != null) {
      final opener = widget.onOpenArtifact;
      if (opener != null) {
        opener(artifact);
      } else if (request != null && widget.onOpenWizardTarget != null) {
        final fallbackTarget = switch (artifact.kind) {
          SpecForgeArtifactLinkKind.requirement ||
          SpecForgeArtifactLinkKind.businessRule ||
          SpecForgeArtifactLinkKind.feature => SpecForgeTaskTarget.specWizard,
          SpecForgeArtifactLinkKind.screen ||
          SpecForgeArtifactLinkKind.journey => SpecForgeTaskTarget.specUxWizard,
          SpecForgeArtifactLinkKind.gherkin ||
          SpecForgeArtifactLinkKind.fixture => SpecForgeTaskTarget.specQaWizard,
        };
        widget.onOpenWizardTarget!(fallbackTarget, request);
      }
      return;
    }
    unawaited(
      widget.controller
          .openBacklogMarkdownLink(scope: _scope, href: href)
          .then((opened) {
            if (!opened && mounted) {
              _showSnack('Impossible d’ouvrir « $href » (fichier introuvable).');
            }
          }),
    );
  }

  Widget _buildCollapsedChatRail(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      color: colors.surfaceContainerLow,
      child: Column(
        children: [
          const SizedBox(height: 8),
          IconButton(
            key: const ValueKey('run-requests-chat-expand'),
            tooltip: 'Afficher ${_scope.assistantTitle}',
            icon: const Icon(Icons.chevron_right_rounded),
            onPressed: () =>
                setState(() => _chatFraction = _defaultChatFraction),
          ),
          const SizedBox(height: 8),
          RotatedBox(
            quarterTurns: 3,
            child: Text(
              'Assistant Demandes',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final activeBacklog = widget.controller.activeBacklogFor(_scope);
        if (_activeBacklogId != activeBacklog.id) {
          _syncFromController();
          final subId = _threeAmigosRequestId ?? _editingRequestId;
          if (subId != null && _backlogCatalog.requestById(subId) == null) {
            _threeAmigosRequestId = null;
            _editingRequestId = null;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              widget.navigationController?._update(0);
            });
          }
        }
        if (_userStoryWizardOpen) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              BacklogBreadcrumbBar(
                controller: widget.controller,
                backlogScope: _scope,
                subPageLabel: 'Wizard User Stories',
                onBacklogRootTap: _closeSubPage,
              ),
              Expanded(
                child: UserStoryWizardView(
                  key: ValueKey(
                    'user-story-wizard-${_scope.id}-${_wizardProjectId ?? ''}-${_wizardFeatureId ?? ''}',
                  ),
                  controller: widget.controller,
                  backlogScope: _scope,
                  initialProjectId: _wizardProjectId,
                  initialInitiativeId: _wizardInitiativeId,
                  initialFeatureId: _wizardFeatureId,
                  onOpenArtifact: widget.onOpenArtifact,
                  pickDirectory: widget.pickDirectory,
                  onCancel: _closeSubPage,
                  onCreated: (created, {openEditorRequestId}) async {
                    if (!mounted) return;
                    _closeSubPage();
                    if (created.isNotEmpty) {
                      _setUiState(
                        _uiState.copyWith(selectedRequestId: created.first.id),
                      );
                      if (openEditorRequestId != null) {
                        final target = _backlogCatalog.requestById(
                          openEditorRequestId,
                        );
                        if (target != null) {
                          _openRequestEditor(target);
                        }
                      }
                      _showSnack(
                        '${created.length} User Story(ies) créée(s) depuis la Feature.',
                      );
                    }
                  },
                ),
              ),
            ],
          );
        }
        if (_editingRequestId != null) {
          final editingReq = _backlogCatalog.requestById(_editingRequestId);
          if (editingReq != null) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                BacklogBreadcrumbBar(
                  controller: widget.controller,
                  backlogScope: _scope,
                  selectedRequestCode: editingReq.code,
                  subPageLabel: 'Édition',
                  onBacklogRootTap: _closeSubPage,
                ),
                Expanded(
                  child: RunRequestEditorView(
                    key: ValueKey(
                      'request-editor-${_scope.id}-${activeBacklog.id}-${editingReq.id}',
                    ),
                    request: editingReq,
                    runCatalog: _scope == RequestsBacklogScope.run
                        ? widget.controller.runCatalog
                        : _backlogCatalog,
                    domainCatalog: widget.controller.domainCatalog,
                    adrCatalog: widget.controller.adrCatalog,
                    backlogScope: _scope,
                    controller: widget.controller,
                    pickDirectory: widget.pickDirectory,
                    onStoreAttachment: (attachment) => widget.controller
                        .saveBacklogVibeAttachment(
                          scope: _scope,
                          attachment: attachment,
                        ),
                    imageFileResolver: _resolveMarkdownImage,
                    onTapLink: (href) =>
                        _openMarkdownLink(href, request: editingReq),
                    pickAttachments: widget.pickAttachments,
                    pasteClipboardMedia: widget.pasteClipboardMedia,
                    onOpenWizardTarget: widget.onOpenWizardTarget == null
                        ? null
                        : (target) =>
                              widget.onOpenWizardTarget!(target, editingReq),
                    onCancel: _closeSubPage,
                    onSave: (updated) async {
                      final saved = await widget.controller.upsertRunRequest(
                        updated,
                        scope: _scope,
                      );
                      if (!mounted) return;
                      _closeSubPage();
                      _setUiState(_uiState.copyWith(selectedRequestId: saved.id));
                      _showSnack('Demande ${saved.code} mise à jour.');
                    },
                  ),
                ),
              ],
            );
          }
        }
        if (_threeAmigosRequestId != null) {
          final openReq = _backlogCatalog.requestById(_threeAmigosRequestId);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              BacklogBreadcrumbBar(
                controller: widget.controller,
                backlogScope: _scope,
                selectedRequestCode: openReq?.code,
                subPageLabel: 'Three Amigos',
                onBacklogRootTap: _closeSubPage,
              ),
              Expanded(
                child: ThreeAmigosView(
                  key: ValueKey(
                    'three-amigos-${_scope.id}-${activeBacklog.id}-$_threeAmigosRequestId',
                  ),
                  controller: widget.controller,
                  requestId: _threeAmigosRequestId!,
                  backlogScope: _scope,
                  pickDirectory: widget.pickDirectory,
                  onBack: _closeSubPage,
                  onOpenRequest: (id) {
                    _closeSubPage();
                    _setUiState(_uiState.copyWith(selectedRequestId: id));
                  },
                ),
              ),
            ],
          );
        }
        _syncUiStateFromAiToolsIfNeeded();
        final runCatalog = _backlogCatalog;
        final domainCatalog = widget.controller.domainCatalog;
        final adrCatalog = widget.controller.adrCatalog;
        final aiAffectedId = widget.controller.lastAiAffectedRequestIdFor(
          _scope,
        );
        if (aiAffectedId != null &&
            aiAffectedId != _lastKnownAiAffectedRequestId) {
          _lastKnownAiAffectedRequestId = aiAffectedId;
          if (runCatalog.requestById(aiAffectedId) != null) {
            _uiState = _uiState.copyWith(selectedRequestId: aiAffectedId);
          }
        }
        final filtered = _uiState.filterAndSort(runCatalog);
        final selectedRequest =
            runCatalog.requestById(_uiState.selectedRequestId) ??
            (filtered.isNotEmpty
                ? filtered.first
                : (runCatalog.requests.isNotEmpty
                      ? runCatalog.requests.first
                      : null));

        final workspace = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            BacklogBreadcrumbBar(
              controller: widget.controller,
              backlogScope: _scope,
              viewModeLabel: _uiState.viewMode.label,
              selectedRequestCode:
                  _uiState.viewMode == RunRequestsViewMode.masterDetail
                  ? selectedRequest?.code
                  : null,
            ),
            if (activeBacklog.isArchived)
              Container(
                key: const ValueKey('backlog-archived-banner'),
                color: Theme.of(
                  context,
                ).colorScheme.tertiaryContainer.withValues(alpha: 0.45),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                child: Row(
                  spacing: 10,
                  children: [
                    Icon(
                      Icons.archive_outlined,
                      size: 16,
                      color: Theme.of(context).colorScheme.onTertiaryContainer,
                    ),
                    Expanded(
                      child: Text(
                        'Le backlog « ${activeBacklog.name} » est archivé.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(
                            context,
                          ).colorScheme.onTertiaryContainer,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      key: const ValueKey('backlog-archived-restore-button'),
                      onPressed: () => unawaited(
                        widget.controller.restoreBacklog(
                          activeBacklog.id,
                          scope: _scope,
                        ),
                      ),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      icon: const Icon(Icons.unarchive_outlined, size: 16),
                      label: const Text('Restaurer'),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: LayoutBuilder(
          builder: (context, outerConstraints) {
            const dividerWidth = SpecSplitHandle.width;
            const collapsedRailWidth = 44.0;
            const minChatWidth = 260.0;
            const minWorkspaceWidth = 420.0;
            final totalWidth = outerConstraints.maxWidth;
            final availableWidth = (totalWidth - dividerWidth).clamp(
              0.0,
              double.infinity,
            );
            final chatCollapsed = _chatFraction <= 0.0;
            final roomy = availableWidth > minChatWidth + minWorkspaceWidth;
            final chatWidth = chatCollapsed
                ? collapsedRailWidth
                : (roomy
                      ? (availableWidth * _chatFraction).clamp(
                          minChatWidth,
                          availableWidth - minWorkspaceWidth,
                        )
                      : availableWidth * _chatFraction);

            return SpecChatSplitRow(
              key: _outerSplitRowKey,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  key: const ValueKey('run-requests-chat-container'),
                  width: chatWidth,
                  child: chatCollapsed
                      ? _buildCollapsedChatRail(context)
                      : RunRequestsChatPane(
                          controller: widget.controller,
                          backlogScope: _scope,
                          selectedRequest: selectedRequest,
                          onCollapse: () => setState(() => _chatFraction = 0),
                          pickAttachments: widget.pickAttachments,
                          pasteAttachments: widget.pasteAttachments,
                          hasClipboardMedia: widget.hasClipboardMedia,
                          pasteClipboardMedia: widget.pasteClipboardMedia,
                        ),
                ),
                SpecSplitHandle(
                  key: const ValueKey('run-requests-chat-split-handle'),
                  onDoubleTap: () =>
                      setState(() => _chatFraction = _defaultChatFraction),
                  onHorizontalDragDown: (details) {
                    final box =
                        _outerSplitRowKey.currentContext?.findRenderObject()
                            as RenderBox?;
                    if (box != null && !chatCollapsed) {
                      final localX = box
                          .globalToLocal(details.globalPosition)
                          .dx;
                      _chatDragOffset = (localX - chatWidth).clamp(
                        0.0,
                        SpecSplitHandle.width,
                      );
                    } else {
                      _chatDragOffset = SpecSplitHandle.width / 2;
                    }
                  },
                  onHorizontalDragUpdate: (details) {
                    final box =
                        _outerSplitRowKey.currentContext?.findRenderObject()
                            as RenderBox?;
                    if (box == null || availableWidth <= 0) return;
                    final localX = box
                        .globalToLocal(details.globalPosition)
                        .dx;
                    final nextWidth = localX - _chatDragOffset;
                    final minFrac = roomy
                        ? (minChatWidth / availableWidth)
                        : 0.20;
                    final maxFrac = roomy
                        ? ((availableWidth - minWorkspaceWidth) /
                              availableWidth)
                        : 0.60;
                    setState(() {
                      if (chatCollapsed) {
                        if (nextWidth > 60) {
                          _chatFraction = (nextWidth / availableWidth).clamp(
                            minFrac,
                            maxFrac,
                          );
                        }
                        return;
                      }
                      if (nextWidth < 140) {
                        _chatFraction = 0.0;
                      } else {
                        _chatFraction = (nextWidth / availableWidth).clamp(
                          minFrac,
                          maxFrac,
                        );
                      }
                    });
                  },
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildHeaderToolbar(context, runCatalog, filtered),
                      _buildQuickViewsBar(context, runCatalog),
                      _buildFiltersBar(context),
                      const Divider(height: 1, thickness: 1),
                      Expanded(
                        child: runCatalog.requests.isEmpty
                            ? _buildEmptyState(context)
                            : switch (_uiState.viewMode) {
                                RunRequestsViewMode.masterDetail =>
                                  _buildMasterDetailBody(
                                    context,
                                    filtered: filtered,
                                    selected: selectedRequest,
                                    domainCatalog: domainCatalog,
                                    runCatalog: runCatalog,
                                    adrCatalog: adrCatalog,
                                  ),
                                RunRequestsViewMode.kanban =>
                                  RunRequestsKanbanView(
                                    requests: filtered,
                                    runCatalog: runCatalog,
                                    hideClosed: _uiState.hideClosedKanban,
                                    onHideClosedChanged: (v) => _setUiState(
                                      _uiState.copyWith(hideClosedKanban: v),
                                    ),
                                    typeColorFor: runRequestTypeColor,
                                    impactColorFor: runImpactLevelColor,
                                    levelColorFor: runRequestLevelColor,
                                    statusColorFor: runRequestStatusColor,
                                    onSelectRequest: (req) => _setUiState(
                                      _uiState.copyWith(
                                        selectedRequestId: req.id,
                                        viewMode:
                                            RunRequestsViewMode.masterDetail,
                                      ),
                                    ),
                                    onChangeStatus: (req, nextStatus) {
                                      unawaited(
                                        widget.controller
                                            .updateRunRequestStatus(
                                              req.id,
                                              nextStatus,
                                              scope: _scope,
                                            ),
                                      );
                                    },
                                    onUpdateWipLimits: (limits) {
                                      unawaited(
                                        widget.controller
                                            .updateRunKanbanWipLimits(
                                              limits,
                                              scope: _scope,
                                            ),
                                      );
                                    },
                                  ),
                                RunRequestsViewMode.matrix =>
                                  RunRequestsMatrixView(
                                    requests: filtered,
                                    impactAxis: _uiState.matrixImpactAxis,
                                    horizontalAxis:
                                        _uiState.matrixHorizontalAxis,
                                    onImpactAxisChanged: (axis) => _setUiState(
                                      _uiState.copyWith(matrixImpactAxis: axis),
                                    ),
                                    onHorizontalAxisChanged: (axis) =>
                                        _setUiState(
                                          _uiState.copyWith(
                                            matrixHorizontalAxis: axis,
                                          ),
                                        ),
                                    typeColorFor: runRequestTypeColor,
                                    impactColorFor: runImpactLevelColor,
                                    onSelectRequest: (req) => _setUiState(
                                      _uiState.copyWith(
                                        selectedRequestId: req.id,
                                        viewMode:
                                            RunRequestsViewMode.masterDetail,
                                      ),
                                    ),
                                    onFilterByType: (type) => _setUiState(
                                      _uiState.typeFilter == type
                                          ? _uiState.copyWith(
                                              clearTypeFilter: true,
                                            )
                                          : _uiState.copyWith(typeFilter: type),
                                    ),
                                  ),
                              },
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
            ),
          ],
        );
        if (_scope != RequestsBacklogScope.run) return workspace;
        return SpecChatFocusScope(
          scopeId: (
            widget.controller.workspaceDirectory.path,
            widget.controller.project?.id,
            activeBacklog.id,
          ),
          items: {
            for (final request in runCatalog.requests)
              request.id: '${request.code} · ${request.title}',
          },
          child: workspace,
        );
      },
    );
  }

  Widget _buildHeaderToolbar(
    BuildContext context,
    RunCatalog runCatalog,
    List<RunRequest> filtered,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: colors.surfaceContainerLowest,
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 10,
            children: [
              Icon(Icons.inbox_rounded, color: colors.primary, size: 22),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.title ?? _scope.label,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '${filtered.length} affichée(s) · ${runCatalog.openRequestsCount} ouverte(s) sur ${runCatalog.requests.length}',
                    key: const ValueKey('run-requests-count-subtitle'),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ],
          ),
          SegmentedButton<RunRequestsViewMode>(
            key: const ValueKey('run-requests-view-mode-selector'),
            showSelectedIcon: false,
            segments: [
              for (final mode in RunRequestsViewMode.values)
                ButtonSegment<RunRequestsViewMode>(
                  value: mode,
                  icon: Icon(runRequestsViewModeIcon(mode), size: 16),
                  label: Text(mode.label),
                ),
            ],
            selected: <RunRequestsViewMode>{_uiState.viewMode},
            onSelectionChanged: (sel) =>
                _setUiState(_uiState.copyWith(viewMode: sel.first)),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton.icon(
                key: const ValueKey('run-requests-seed-button'),
                onPressed: _seedDefaults,
                icon: const Icon(Icons.auto_fix_high_outlined, size: 16),
                label: const Text('Exemples'),
              ),
              if (filtered.isNotEmpty)
                OutlinedButton.icon(
                  key: const ValueKey('run-requests-export-md-button'),
                  onPressed: () => _copyCatalogMarkdown(filtered),
                  icon: const Icon(Icons.copy_all_outlined, size: 16),
                  label: const Text('Copier MD'),
                ),
              FilledButton.icon(
                key: const ValueKey('run-requests-add-button'),
                onPressed: _createRequest,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Nouvelle demande'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQuickViewsBar(BuildContext context, RunCatalog catalog) {
    final colors = Theme.of(context).colorScheme;
    final reqs = catalog.requests;
    final criticalCount = reqs
        .where(
          (r) =>
              r.status.isOpen &&
              (r.type == RunRequestType.incident ||
                  r.impact.maxLevel == RunImpactLevel.critical),
        )
        .length;
    final quickWinsCount = reqs
        .where(
          (r) =>
              r.status.isOpen &&
              r.impact.maxLevel.weight >= RunImpactLevel.high.weight &&
              r.complexity == RunRequestLevel.low,
        )
        .length;
    final needsAdrCount = reqs.where((r) => r.needsAdrArbitration).length;
    final blockedCount = reqs
        .where((r) => r.status.isOpen && catalog.isRequestBlocked(r))
        .length;
    final stagnantCount = reqs.where((r) => r.isStagnant()).length;
    final slaBreachedCount = reqs.where((r) => r.isSlaBreached()).length;

    final presets = <({String id, String label, int count, IconData icon})>[
      (
        id: 'preset_critical_incidents',
        label: 'Incidents critiques',
        count: criticalCount,
        icon: Icons.local_fire_department_rounded,
      ),
      (
        id: 'preset_quick_wins',
        label: 'Quick Wins',
        count: quickWinsCount,
        icon: Icons.bolt_rounded,
      ),
      (
        id: 'preset_needs_adr',
        label: 'À arbitrer (ADR)',
        count: needsAdrCount,
        icon: Icons.gavel_outlined,
      ),
      (
        id: 'preset_blocked',
        label: 'Bloquées',
        count: blockedCount,
        icon: Icons.block_rounded,
      ),
      (
        id: 'preset_stagnant',
        label: 'Stagnantes ≥ 7j',
        count: stagnantCount,
        icon: Icons.schedule_rounded,
      ),
      if (slaBreachedCount > 0)
        (
          id: 'preset_sla_breached',
          label: 'SLA dépassé',
          count: slaBreachedCount,
          icon: Icons.error_outline_rounded,
        ),
    ];

    return Container(
      key: const ValueKey('run-requests-quick-views-bar'),
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
      color: colors.surfaceContainerLow.withValues(alpha: 0.35),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final preset in presets)
            ChoiceChip(
              key: ValueKey('quick-view-${preset.id}'),
              avatar: Icon(preset.icon, size: 14),
              label: Text('${preset.label} (${preset.count})'),
              selected: _uiState.activeQuickViewId == preset.id,
              visualDensity: VisualDensity.compact,
              onSelected: (_) => _toggleBuiltInQuickView(preset.id),
            ),
          for (final saved in catalog.savedViews)
            InputChip(
              key: ValueKey('saved-view-${saved.id}'),
              avatar: const Icon(Icons.bookmark_outline_rounded, size: 14),
              label: Text(saved.name),
              selected: _uiState.activeQuickViewId == saved.id,
              visualDensity: VisualDensity.compact,
              onPressed: () => _applySavedView(saved),
              onDeleted: () {
                if (_uiState.activeQuickViewId == saved.id) {
                  _setUiState(_uiState.copyWith(clearActiveQuickViewId: true));
                }
                unawaited(
                  widget.controller.deleteRunRequestSavedView(
                    saved.id,
                    scope: _scope,
                  ),
                );
              },
            ),
          if (_uiState.hasActiveFilters)
            ActionChip(
              key: const ValueKey('run-requests-save-view-button'),
              avatar: const Icon(Icons.bookmark_add_outlined, size: 14),
              label: const Text('Enregistrer la vue'),
              visualDensity: VisualDensity.compact,
              onPressed: _saveCurrentFilterView,
            ),
        ],
      ),
    );
  }

  Widget _buildFiltersBar(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: colors.surfaceContainerLow.withValues(alpha: 0.45),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 220,
            child: TextField(
              key: const ValueKey('run-requests-search-field'),
              controller: _searchCtrl,
              decoration: InputDecoration(
                isDense: true,
                hintText: 'Rechercher (code, titre, tag…)',
                prefixIcon: const Icon(Icons.search_rounded, size: 18),
                suffixIcon: _uiState.searchQuery.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close_rounded, size: 16),
                        onPressed: () => _setUiState(
                          _uiState.copyWith(searchQuery: ''),
                        ),
                      ),
                border: const OutlineInputBorder(),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
              ),
              onChanged: (v) => _setUiState(_uiState.copyWith(searchQuery: v)),
            ),
          ),
          _CompactDropdown<RunRequestType?>(
            key: const ValueKey('run-requests-filter-type'),
            label: 'Type',
            value: _uiState.typeFilter,
            items: [
              const DropdownMenuItem<RunRequestType?>(
                value: null,
                child: Text('Tous les types'),
              ),
              for (final type in RunRequestType.values)
                DropdownMenuItem<RunRequestType?>(
                  value: type,
                  child: Text(type.label),
                ),
            ],
            onChanged: (v) => _setUiState(
              v == null
                  ? _uiState.copyWith(clearTypeFilter: true)
                  : _uiState.copyWith(typeFilter: v),
            ),
          ),
          _CompactDropdown<RunRequestStatus?>(
            key: const ValueKey('run-requests-filter-status'),
            label: 'Statut',
            value: _uiState.statusFilter,
            items: [
              const DropdownMenuItem<RunRequestStatus?>(
                value: null,
                child: Text('Tous statuts'),
              ),
              for (final status in RunRequestStatus.values)
                DropdownMenuItem<RunRequestStatus?>(
                  value: status,
                  child: Text(status.label),
                ),
            ],
            onChanged: (v) => _setUiState(
              v == null
                  ? _uiState.copyWith(clearStatusFilter: true)
                  : _uiState.copyWith(statusFilter: v),
            ),
          ),
          _CompactDropdown<RunImpactLevel?>(
            key: const ValueKey('run-requests-filter-business-impact'),
            label: 'Impact B.',
            value: _uiState.businessImpactFilter,
            items: [
              const DropdownMenuItem<RunImpactLevel?>(
                value: null,
                child: Text('Impact B. : Tous'),
              ),
              for (final level in RunImpactLevel.values)
                DropdownMenuItem<RunImpactLevel?>(
                  value: level,
                  child: Text('Business : ${level.yamlLabel}'),
                ),
            ],
            onChanged: (v) => _setUiState(
              v == null
                  ? _uiState.copyWith(clearBusinessImpactFilter: true)
                  : _uiState.copyWith(businessImpactFilter: v),
            ),
          ),
          _CompactDropdown<RunImpactLevel?>(
            key: const ValueKey('run-requests-filter-technical-impact'),
            label: 'Impact T.',
            value: _uiState.technicalImpactFilter,
            items: [
              const DropdownMenuItem<RunImpactLevel?>(
                value: null,
                child: Text('Impact T. : Tous'),
              ),
              for (final level in RunImpactLevel.values)
                DropdownMenuItem<RunImpactLevel?>(
                  value: level,
                  child: Text('Tech : ${level.yamlLabel}'),
                ),
            ],
            onChanged: (v) => _setUiState(
              v == null
                  ? _uiState.copyWith(clearTechnicalImpactFilter: true)
                  : _uiState.copyWith(technicalImpactFilter: v),
            ),
          ),
          _CompactDropdown<RunRequestLevel?>(
            key: const ValueKey('run-requests-filter-complexity'),
            label: 'Complexité',
            value: _uiState.complexityFilter,
            items: [
              const DropdownMenuItem<RunRequestLevel?>(
                value: null,
                child: Text('Complexité : Toutes'),
              ),
              for (final level in RunRequestLevel.values)
                DropdownMenuItem<RunRequestLevel?>(
                  value: level,
                  child: Text('Complexité : ${level.label}'),
                ),
            ],
            onChanged: (v) => _setUiState(
              v == null
                  ? _uiState.copyWith(clearComplexityFilter: true)
                  : _uiState.copyWith(complexityFilter: v),
            ),
          ),
          _CompactDropdown<RunRequestLevel?>(
            key: const ValueKey('run-requests-filter-risk'),
            label: 'Risque',
            value: _uiState.riskFilter,
            items: [
              const DropdownMenuItem<RunRequestLevel?>(
                value: null,
                child: Text('Risque : Tous'),
              ),
              for (final level in RunRequestLevel.values)
                DropdownMenuItem<RunRequestLevel?>(
                  value: level,
                  child: Text('Risque : ${level.label}'),
                ),
            ],
            onChanged: (v) => _setUiState(
              v == null
                  ? _uiState.copyWith(clearRiskFilter: true)
                  : _uiState.copyWith(riskFilter: v),
            ),
          ),
          FilterChip(
            key: const ValueKey('run-requests-filter-only-open'),
            label: const Text('Ouvertes'),
            selected: _uiState.onlyOpen,
            onSelected: (v) => _setUiState(_uiState.copyWith(onlyOpen: v)),
            visualDensity: VisualDensity.compact,
          ),
          _CompactDropdown<RunRequestSortMode>(
            key: const ValueKey('run-requests-sort'),
            label: 'Tri',
            value: _uiState.sortMode,
            items: const [
              DropdownMenuItem(
                value: RunRequestSortMode.priority,
                child: Text('Tri : Priorité'),
              ),
              DropdownMenuItem(
                value: RunRequestSortMode.code,
                child: Text('Tri : Code'),
              ),
              DropdownMenuItem(
                value: RunRequestSortMode.updated,
                child: Text('Tri : Récentes'),
              ),
            ],
            onChanged: (v) {
              if (v != null) _setUiState(_uiState.copyWith(sortMode: v));
            },
          ),
          if (_uiState.hasActiveFilters)
            TextButton.icon(
              key: const ValueKey('run-requests-reset-filters'),
              onPressed: _resetFilters,
              icon: const Icon(Icons.filter_alt_off_outlined, size: 16),
              label: const Text('Réinitialiser'),
            ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 12,
            children: [
              Icon(
                Icons.inbox_outlined,
                size: 48,
                color: colors.primary.withValues(alpha: 0.7),
              ),
              Text(
                'Aucune demande ${_scope.shortLabel} enregistrée',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                'Centralisez et qualifiez vos demandes ${_scope.shortLabel} (Incident, Defect, Product Enhancement, '
                'Technical Enhancement, Technical Debt, Architecture, AI Initiative) avec leur impact '
                'business/technique, complexité et risque.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  FilledButton.icon(
                    onPressed: _createRequest,
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Créer une demande'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _seedDefaults,
                    icon: const Icon(Icons.auto_fix_high_outlined, size: 16),
                    label: const Text('Charger 6 exemples typiques'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMasterDetailBody(
    BuildContext context, {
    required List<RunRequest> filtered,
    required RunRequest? selected,
    required DomainCatalog domainCatalog,
    required RunCatalog runCatalog,
    required AdrCatalog adrCatalog,
  }) {
    final colors = Theme.of(context).colorScheme;
    if (filtered.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [
            Text(
              'Aucune demande ne correspond aux filtres actifs.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            TextButton(
              onPressed: _resetFilters,
              child: const Text('Réinitialiser les filtres'),
            ),
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final available = (constraints.maxWidth - SpecSplitHandle.width).clamp(
          0.0,
          double.infinity,
        );
        final roomy = available > _minMasterWidth + _minDetailWidth;
        final minMaster = roomy ? _minMasterWidth : available * 0.25;
        final maxMaster = roomy
            ? (available - _minDetailWidth)
            : available * 0.65;
        final effectiveMaster = _masterWidth.clamp(minMaster, maxMaster);
        return Row(
          key: _splitRowKey,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              key: const ValueKey('run-requests-master-container'),
              width: effectiveMaster,
              child: ListView.separated(
                key: const ValueKey('run-requests-master-list'),
                padding: const EdgeInsets.all(10),
                itemCount: filtered.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final req = filtered[index];
                  final isSelected = selected?.id == req.id;
                  return _RequestMasterTile(
                    request: req,
                    isBlocked: runCatalog.isRequestBlocked(req),
                    selected: isSelected,
                    onTap: () => _setUiState(
                      _uiState.copyWith(selectedRequestId: req.id),
                    ),
                  );
                },
              ),
            ),
            SpecSplitHandle(
              key: const ValueKey('run-requests-master-split-handle'),
              onDoubleTap: () =>
                  setState(() => _masterWidth = _defaultMasterWidth),
              onHorizontalDragDown: (details) {
                final box =
                    _splitRowKey.currentContext?.findRenderObject()
                        as RenderBox?;
                if (box == null) return;
                final localX = box.globalToLocal(details.globalPosition).dx;
                _masterDragOffset = (localX - effectiveMaster).clamp(
                  0.0,
                  SpecSplitHandle.width,
                );
              },
              onHorizontalDragUpdate: (details) {
                final box =
                    _splitRowKey.currentContext?.findRenderObject()
                        as RenderBox?;
                if (box == null || available <= 0) return;
                final localX = box.globalToLocal(details.globalPosition).dx;
                setState(() {
                  _masterWidth = (localX - _masterDragOffset).clamp(
                    minMaster,
                    maxMaster,
                  );
                });
              },
            ),
            Expanded(
              child: selected == null
                  ? const Center(child: Text('Sélectionnez une demande.'))
                  : _buildDetailPane(
                      context,
                      request: selected,
                      domainCatalog: domainCatalog,
                      runCatalog: runCatalog,
                      adrCatalog: adrCatalog,
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildDetailPane(
    BuildContext context, {
    required RunRequest request,
    required DomainCatalog domainCatalog,
    required RunCatalog runCatalog,
    required AdrCatalog adrCatalog,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final typeColor = runRequestTypeColor(request.type, colors);
    final yamlPreview = RunRequestExporter.toYaml(
      request,
      domainCatalog: domainCatalog,
      runCatalog: runCatalog,
      adrCatalog: adrCatalog,
    );

    return SingleChildScrollView(
      key: ValueKey('run-request-detail-${request.id}'),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          SimilarWorkspaceItemsBanner(
            itemKey: 'run:${request.id}:${request.updatedAt.millisecondsSinceEpoch}',
            title: 'Demandes Run similaires potentielles',
            keyPrefix: 'run-similar',
            loader: () => WorkspaceSimilarityAnalyzer.findSimilarRunRequests(
              index: widget.controller.searchIndexService,
              request: request,
            ),
            onSelectCandidate: (candidate) {
              _setUiState(
                _uiState.copyWith(selectedRequestId: candidate.entityId),
              );
            },
          ),
          // En-tête fiche + actions
          Wrap(
            spacing: 12,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.start,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 6,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _BadgePill(
                          label: request.code,
                          color: colors.primary,
                          strong: true,
                        ),
                        _BadgePill(
                          label: request.type.label,
                          icon: runRequestTypeIcon(request.type),
                          color: typeColor,
                        ),
                        _BadgePill(
                          label: 'Score ${request.priorityScore}',
                          color: colors.secondary,
                        ),
                        if (request.links.externalRef.isNotEmpty)
                          _BadgePill(
                            label: request.links.externalRef,
                            icon: Icons.link_rounded,
                            color: colors.outline,
                          ),
                      ],
                    ),
                    Text(
                      request.title,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (request.requester.isNotEmpty ||
                        request.ownerRole.isNotEmpty)
                      Text(
                        [
                          if (request.requester.isNotEmpty)
                            'Demandeur : ${request.requester}',
                          if (request.ownerRole.isNotEmpty)
                            'Responsable : ${request.ownerRole}',
                        ].join('  ·  '),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  DropdownButton<RunRequestStatus>(
                    key: ValueKey('run-request-status-dropdown-${request.id}'),
                    value: request.status,
                    underline: const SizedBox.shrink(),
                    items: [
                      for (final status in RunRequestStatus.values)
                        DropdownMenuItem<RunRequestStatus>(
                          value: status,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            spacing: 6,
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: runRequestStatusColor(status, colors),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              Text(status.label),
                            ],
                          ),
                        ),
                    ],
                    onChanged: (nextStatus) {
                      if (nextStatus == null) return;
                      unawaited(
                        widget.controller.updateRunRequestStatus(
                          request.id,
                          nextStatus,
                          scope: _scope,
                        ),
                      );
                    },
                  ),
                  FilledButton.icon(
                    key: const ValueKey('run-request-three-amigos-button'),
                    onPressed: () => _openThreeAmigos(request),
                    icon: const Icon(Icons.groups_rounded, size: 16),
                    label: Text(
                      request.threeAmigosSessions.isEmpty
                          ? 'Three Amigos'
                          : 'Three Amigos (${request.threeAmigosSessions.length})',
                    ),
                  ),
                  if (widget.controller
                          .backlogRegistryFor(_scope)
                          .activeBacklogs
                          .where(
                            (b) =>
                                b.id !=
                                widget.controller.activeBacklogFor(_scope).id,
                          )
                          .isNotEmpty)
                    OutlinedButton.icon(
                      key: const ValueKey('run-request-move-backlog-button'),
                      onPressed: () => _moveRequestToAnotherBacklog(request),
                      icon: const Icon(Icons.drive_file_move_outlined, size: 16),
                      label: const Text('Déplacer'),
                    ),
                  OutlinedButton.icon(
                    key: const ValueKey('run-request-copy-yaml'),
                    onPressed: () => _copyYaml(request),
                    icon: const Icon(Icons.data_object_rounded, size: 16),
                    label: const Text('YAML'),
                  ),
                  OutlinedButton.icon(
                    key: const ValueKey('run-request-copy-md'),
                    onPressed: () => _copyMarkdown(request),
                    icon: const Icon(Icons.description_outlined, size: 16),
                    label: const Text('MD'),
                  ),
                  FilledButton.tonalIcon(
                    key: const ValueKey('run-request-edit-button'),
                    onPressed: () => _editRequest(request),
                    icon: const Icon(Icons.edit_outlined, size: 16),
                    label: const Text('Modifier'),
                  ),
                  IconButton(
                    key: const ValueKey('run-request-delete-button'),
                    tooltip: 'Supprimer la demande',
                    icon: Icon(Icons.delete_outline, color: colors.error),
                    onPressed: () => _deleteRequest(request),
                  ),
                ],
              ),
            ],
          ),

          // Bandeau de qualification : impact.business, impact.technical, complexity, risk
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _MetricCard(
                title: 'Impact Business',
                value: request.impact.business.yamlLabel,
                subtitle: request.impact.business.labelFr,
                color: runImpactLevelColor(request.impact.business, colors),
                icon: Icons.business_center_outlined,
              ),
              _MetricCard(
                title: 'Impact Technique',
                value: request.impact.technical.yamlLabel,
                subtitle: request.impact.technical.labelFr,
                color: runImpactLevelColor(request.impact.technical, colors),
                icon: Icons.memory_rounded,
              ),
              _MetricCard(
                title: 'Complexité',
                value: request.complexity.label,
                subtitle: request.complexity.labelFr,
                color: runRequestLevelColor(request.complexity, colors),
                icon: Icons.layers_outlined,
              ),
              _MetricCard(
                title: 'Risque',
                value: request.risk.label,
                subtitle: request.risk.labelFr,
                color: runRequestLevelColor(request.risk, colors),
                icon: Icons.shield_outlined,
              ),
            ],
          ),

          // Description / Critères / Notes de triage
          if (request.description.isNotEmpty ||
              request.acceptanceCriteria.isNotEmpty ||
              request.triageNotes.isNotEmpty ||
              request.tags.isNotEmpty)
            Card(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(color: colors.outlineVariant),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 12,
                  children: [
                    if (request.description.isNotEmpty) ...[
                      Text(
                        'Description & contexte',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      MarkdownInlineContent(
                        key: const ValueKey('run-request-description-markdown'),
                        markdown: request.description,
                        imageFileResolver: _resolveMarkdownImage,
                        onTapLink: (href) =>
                            _openMarkdownLink(href, request: request),
                      ),
                    ],
                    if (request.acceptanceCriteria.isNotEmpty) ...[
                      Text(
                        'Critères de résolution / Résultat attendu',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      MarkdownInlineContent(
                        key: const ValueKey('run-request-acceptance-markdown'),
                        markdown: request.acceptanceCriteria,
                        imageFileResolver: _resolveMarkdownImage,
                        onTapLink: (href) =>
                            _openMarkdownLink(href, request: request),
                      ),
                    ],
                    if (request.triageNotes.isNotEmpty) ...[
                      Text(
                        'Notes de triage & qualification',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      MarkdownInlineContent(
                        key: const ValueKey('run-request-triage-markdown'),
                        markdown: request.triageNotes,
                        imageFileResolver: _resolveMarkdownImage,
                        onTapLink: (href) =>
                            _openMarkdownLink(href, request: request),
                      ),
                    ],
                    if (request.tags.isNotEmpty)
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final tag in request.tags)
                            Chip(
                              label: Text('#$tag'),
                              visualDensity: VisualDensity.compact,
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            ),

          // Périmètre SI
          _buildScopeCard(context, request.scope, domainCatalog),

          // SLA, Cycle Time & champs contextuels par type
          RunRequestSlaAndContextCard(request: request),

          // Sous-tâches / checklist de résolution
          RunRequestSubtasksCard(
            request: request,
            onAddSubtask: (title, owner) {
              unawaited(
                widget.controller.addRunRequestSubtask(
                  request.id,
                  title,
                  owner: owner,
                  scope: _scope,
                ),
              );
            },
            onToggleSubtask: (subtaskId) {
              unawaited(
                widget.controller.toggleRunRequestSubtask(
                  request.id,
                  subtaskId,
                  scope: _scope,
                ),
              );
            },
            onDeleteSubtask: (subtaskId) {
              unawaited(
                widget.controller.deleteRunRequestSubtask(
                  request.id,
                  subtaskId,
                  scope: _scope,
                ),
              );
            },
            onOpenWizardTarget: widget.onOpenWizardTarget == null
                ? null
                : (target) => widget.onOpenWizardTarget!(target, request),
            onUpdateSubtaskWizardTarget: (subtaskId, target) {
              unawaited(
                widget.controller.updateRunRequestSubtaskTarget(
                  request.id,
                  subtaskId,
                  target,
                  scope: _scope,
                ),
              );
            },
          ),

          // Liens typés entre demandes
          RunRequestRelationsCard(
            request: request,
            runCatalog: runCatalog,
            onSelectTargetRequest: (target) => _setUiState(
              _uiState.copyWith(selectedRequestId: target.id),
            ),
            onAddRelation: (targetId, kind) {
              unawaited(
                widget.controller.addRunRequestRelation(
                  request.id,
                  targetId,
                  kind,
                  scope: _scope,
                ),
              );
            },
            onRemoveRelation: (targetId, kind) {
              unawaited(
                widget.controller.removeRunRequestRelation(
                  request.id,
                  targetId,
                  kind,
                  scope: _scope,
                ),
              );
            },
          ),

          // Liens & Passerelles (Run Tasks, Spec, ADR)
          _buildLinksAndBridgesCard(
            context,
            request: request,
            runCatalog: runCatalog,
            adrCatalog: adrCatalog,
          ),

          // Activité & commentaires de triage
          RunRequestActivityCard(
            request: request,
            onAddComment: (comment, author) {
              unawaited(
                widget.controller.addRunRequestComment(
                  request.id,
                  comment,
                  author: author.isEmpty ? _scope.defaultAuthor : author,
                  scope: _scope,
                ),
              );
            },
          ),

          // Aperçu YAML dépliable
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: colors.outlineVariant),
            ),
            child: ExpansionTile(
              key: const ValueKey('run-request-yaml-preview-tile'),
              title: const Text('Aperçu YAML de la demande'),
              leading: const Icon(Icons.code_rounded, size: 18),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: SelectableText(
                    yamlPreview,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildScopeCard(
    BuildContext context,
    RunTaskScope scope,
    DomainCatalog domainCatalog,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final domainLabels = [
      for (final id in scope.domainIds)
        domainCatalog.domains
                .where((d) => d.id == id)
                .map((d) => '${d.domainCode} · ${d.name}')
                .firstOrNull ??
            id,
    ];
    final envLabels = [
      for (final id in scope.environmentIds)
        domainCatalog.environments
                .where((e) => e.id == id)
                .map((e) => '${e.environmentCode} · ${e.name}')
                .firstOrNull ??
            id,
    ];
    final svcLabels = [
      for (final id in scope.serviceIds)
        domainCatalog.microservices
                .where((s) => s.id == id)
                .map((s) => '${s.serviceCode} · ${s.name}')
                .firstOrNull ??
            id,
    ];

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 10,
          children: [
            Row(
              spacing: 8,
              children: [
                Icon(Icons.hub_outlined, size: 18, color: colors.primary),
                Expanded(
                  child: Text(
                    'Périmètre SI · ${scope.level.label}',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            if (domainLabels.isNotEmpty)
              _ChipGroup(label: 'Domaines', items: domainLabels),
            if (envLabels.isNotEmpty)
              _ChipGroup(label: 'Environnements', items: envLabels),
            if (svcLabels.isNotEmpty)
              _ChipGroup(label: 'Services / Applicatifs', items: svcLabels),
            if (scope.itLayers.isNotEmpty)
              _ChipGroup(
                label: 'Couches IT',
                items: [for (final l in scope.itLayers) l.label],
              ),
            if (scope.scopeNotes.isNotEmpty)
              Text(
                scope.scopeNotes,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildLinksAndBridgesCard(
    BuildContext context, {
    required RunRequest request,
    required RunCatalog runCatalog,
    required AdrCatalog adrCatalog,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final links = request.links;
    final activeProject = widget.controller.project;

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            Row(
              spacing: 8,
              children: [
                Icon(Icons.alt_route_rounded, size: 18, color: colors.primary),
                Expanded(
                  child: Text(
                    'Liens & Passerelles (Run · Spec · Design ADR)',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            // Actions de promotion rapide
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  key: const ValueKey('run-request-promote-adr'),
                  onPressed: () => _promoteToAdr(request),
                  icon: const Icon(Icons.gavel_outlined, size: 16),
                  label: const Text('Créer un ADR Design'),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('run-request-promote-initiative'),
                  onPressed: activeProject == null
                      ? null
                      : () => _promoteToInitiative(request),
                  icon: const Icon(Icons.flag_outlined, size: 16),
                  label: Text(
                    activeProject == null
                        ? 'Initiative Spec (ouvrir un projet)'
                        : 'Créer Initiative dans « ${activeProject.name} »',
                  ),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('run-request-promote-project'),
                  onPressed: () => _promoteToProject(request),
                  icon: const Icon(Icons.rocket_launch_outlined, size: 16),
                  label: const Text('Créer un Projet Spec'),
                ),
              ],
            ),

            if (links.hasFeatureTraceability) ...[
              Text(
                'Traçabilité Feature validée (Spec · UX · Gherkin BDD)',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colors.onSurfaceVariant,
                ),
              ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (links.featureId != null &&
                      links.featureId!.trim().isNotEmpty)
                    ActionChip(
                      key: const ValueKey('run-request-trace-feature-chip'),
                      avatar: const Icon(Icons.auto_stories_rounded, size: 14),
                      label: Text('Feature ${links.featureId}'),
                      visualDensity: VisualDensity.compact,
                      onPressed: widget.onOpenArtifact == null
                          ? null
                          : () => widget.onOpenArtifact!(
                              SpecForgeArtifactNavigationTarget(
                                kind: SpecForgeArtifactLinkKind.feature,
                                reference: links.featureId!,
                                projectId: links.projectId,
                                featureId: links.featureId,
                              ),
                            ),
                    ),
                  if (links.requirementIds.isNotEmpty)
                    ActionChip(
                      key: const ValueKey('run-request-trace-exf-chip'),
                      avatar: const Icon(Icons.description_outlined, size: 14),
                      label: Text('${links.requirementIds.length} EXF'),
                      visualDensity: VisualDensity.compact,
                      onPressed: widget.onOpenArtifact == null
                          ? null
                          : () => widget.onOpenArtifact!(
                              SpecForgeArtifactNavigationTarget(
                                kind: SpecForgeArtifactLinkKind.requirement,
                                reference: links.requirementIds.first,
                                projectId: links.projectId,
                                featureId: links.featureId,
                              ),
                            ),
                    ),
                  if (links.businessRuleIds.isNotEmpty)
                    ActionChip(
                      key: const ValueKey('run-request-trace-rg-chip'),
                      avatar: const Icon(Icons.gavel_outlined, size: 14),
                      label: Text('${links.businessRuleIds.length} RG'),
                      visualDensity: VisualDensity.compact,
                      onPressed: widget.onOpenArtifact == null
                          ? null
                          : () => widget.onOpenArtifact!(
                              SpecForgeArtifactNavigationTarget(
                                kind: SpecForgeArtifactLinkKind.businessRule,
                                reference: links.businessRuleIds.first,
                                projectId: links.projectId,
                                featureId: links.featureId,
                              ),
                            ),
                    ),
                  if (links.screenIds.isNotEmpty)
                    ActionChip(
                      key: const ValueKey('run-request-trace-scr-chip'),
                      avatar: const Icon(
                        Icons.design_services_outlined,
                        size: 14,
                      ),
                      label: Text('${links.screenIds.length} SCR'),
                      visualDensity: VisualDensity.compact,
                      onPressed: widget.onOpenArtifact == null
                          ? null
                          : () => widget.onOpenArtifact!(
                              SpecForgeArtifactNavigationTarget(
                                kind: SpecForgeArtifactLinkKind.screen,
                                reference: links.screenIds.first,
                                projectId: links.projectId,
                                featureId: links.featureId,
                              ),
                            ),
                    ),
                  if (links.gherkinScenarioIds.isNotEmpty)
                    ActionChip(
                      key: const ValueKey('run-request-trace-scn-chip'),
                      avatar: const Icon(Icons.science_outlined, size: 14),
                      label: Text('${links.gherkinScenarioIds.length} SCN'),
                      visualDensity: VisualDensity.compact,
                      onPressed: widget.onOpenArtifact == null
                          ? null
                          : () => widget.onOpenArtifact!(
                              SpecForgeArtifactNavigationTarget(
                                kind: SpecForgeArtifactLinkKind.gherkin,
                                reference: links.gherkinScenarioIds.first,
                                projectId: links.projectId,
                                featureId: links.featureId,
                              ),
                            ),
                    ),
                ],
              ),
            ],

            if (links.runTaskIds.isNotEmpty) ...[
              Text(
                'Tâches récurrentes Run & Ishikawa IT liées',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colors.onSurfaceVariant,
                ),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final taskId in links.runTaskIds)
                    Builder(
                      builder: (context) {
                        final task = runCatalog.taskById(taskId);
                        return ActionChip(
                          avatar: const Icon(Icons.autorenew_rounded, size: 15),
                          label: Text(task?.displayLabel ?? taskId),
                          onPressed: widget.onOpenRunTask == null
                              ? null
                              : () => widget.onOpenRunTask!(taskId),
                        );
                      },
                    ),
                ],
              ),
            ],

            if (links.adrIds.isNotEmpty) ...[
              Text(
                'ADR Design liés',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colors.onSurfaceVariant,
                ),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final adrId in links.adrIds)
                    Builder(
                      builder: (context) {
                        final adr = adrCatalog.recordById(adrId);
                        return ActionChip(
                          avatar: const Icon(Icons.gavel_outlined, size: 15),
                          label: Text(
                            adr == null ? adrId : '${adr.code} · ${adr.title}',
                          ),
                          onPressed: widget.onOpenAdr == null
                              ? null
                              : () => widget.onOpenAdr!(adrId),
                        );
                      },
                    ),
                ],
              ),
            ],

            if (links.projectId != null && links.projectId!.isNotEmpty) ...[
              Text(
                'Projet / Initiative Spec lié',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colors.onSurfaceVariant,
                ),
              ),
              ActionChip(
                avatar: const Icon(Icons.auto_stories_outlined, size: 15),
                label: Text(
                  links.initiativeId != null
                      ? 'Projet ${links.projectId} · Initiative ${links.initiativeId}'
                      : 'Projet ${links.projectId}',
                ),
                onPressed: widget.onOpenSpecProject == null
                    ? null
                    : () => widget.onOpenSpecProject!(
                        links.projectId!,
                        initiativeId: links.initiativeId,
                      ),
              ),
            ],

            Builder(
              builder: (context) {
                final explicitTargets = links.wizardTargets;
                final suggestedTargets = explicitTargets.isNotEmpty
                    ? explicitTargets
                    : SpecForgeTaskTarget.recommendedFor(
                        type: request.type,
                        itLayers: request.scope.itLayers,
                      ).take(3).toList();
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 6,
                  children: [
                    Text(
                      explicitTargets.isNotEmpty
                          ? 'Wizards & pages SpecForge liés'
                          : 'Wizards & pages suggérés pour réaliser ce ticket',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final target in suggestedTargets)
                          Tooltip(
                            message: target.description,
                            child: ActionChip(
                              key: ValueKey(
                                'run-request-open-wizard-${target.name}',
                              ),
                              avatar: Icon(
                                specForgeTaskTargetIcon(target),
                                size: 15,
                                color: specForgeTaskSpaceColor(
                                  target.space,
                                  colors,
                                ),
                              ),
                              label: Text(
                                '${target.space.label} › ${target.label}',
                              ),
                              onPressed: widget.onOpenWizardTarget == null
                                  ? null
                                  : () => widget.onOpenWizardTarget!(
                                      target,
                                      request,
                                    ),
                            ),
                          ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _RequestMasterTile extends StatelessWidget {
  const _RequestMasterTile({
    required this.request,
    required this.isBlocked,
    required this.selected,
    required this.onTap,
  });

  final RunRequest request;
  final bool isBlocked;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final typeColor = runRequestTypeColor(request.type, colors);
    final statusColor = runRequestStatusColor(request.status, colors);

    return Card(
      key: ValueKey('run-request-tile-${request.id}'),
      elevation: 0,
      margin: EdgeInsets.zero,
      color: selected
          ? colors.primaryContainer.withValues(alpha: 0.45)
          : colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: selected ? colors.primary : colors.outlineVariant,
          width: selected ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(11),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 6,
            children: [
              Row(
                spacing: 6,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SpecChatFocusToggle(itemId: request.id),
                      Icon(
                        runRequestTypeIcon(request.type),
                        size: 15,
                        color: typeColor,
                      ),
                    ],
                  ),
                  Text(
                    request.code,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: typeColor,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      request.type.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                  _BadgePill(
                    label: request.status.shortLabel,
                    color: statusColor,
                  ),
                ],
              ),
              Text(
                request.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              Wrap(
                spacing: 5,
                runSpacing: 4,
                children: [
                  _MiniTag(
                    label: 'B:${request.impact.business.yamlLabel}',
                    color: runImpactLevelColor(request.impact.business, colors),
                  ),
                  _MiniTag(
                    label: 'T:${request.impact.technical.yamlLabel}',
                    color: runImpactLevelColor(
                      request.impact.technical,
                      colors,
                    ),
                  ),
                  _MiniTag(
                    label: 'C:${request.complexity.label}',
                    color: runRequestLevelColor(request.complexity, colors),
                  ),
                  _MiniTag(
                    label: 'R:${request.risk.label}',
                    color: runRequestLevelColor(request.risk, colors),
                  ),
                  _MiniTag(
                    label: RunRequest.formatShortDuration(
                      request.ageInCurrentStatus(),
                    ),
                    color: request.isStagnant()
                        ? Colors.deepOrange.shade700
                        : colors.onSurfaceVariant,
                  ),
                  if (request.isSlaBreached())
                    _MiniTag(label: 'SLA!', color: colors.error),
                  if (isBlocked)
                    _MiniTag(
                      label: 'Bloquée',
                      color: Colors.deepOrange.shade700,
                    ),
                  if (request.subtasks.isNotEmpty)
                    _MiniTag(
                      label:
                          '✓ ${request.completedSubtasksCount}/${request.subtasks.length}',
                      color: request.completedSubtasksCount ==
                              request.subtasks.length
                          ? Colors.green.shade700
                          : colors.primary,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BadgePill extends StatelessWidget {
  const _BadgePill({
    required this.label,
    required this.color,
    this.icon,
    this.strong = false,
  });

  final String label;
  final Color color;
  final IconData? icon;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: strong ? 0.18 : 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.32)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          if (icon != null) Icon(icon, size: 13, color: color),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniTag extends StatelessWidget {
  const _MiniTag({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.11),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.color,
    required this.icon,
  });

  final String title;
  final String value;
  final String subtitle;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      width: 178,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 4,
        children: [
          Row(
            spacing: 6,
            children: [
              Icon(icon, size: 16, color: color),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          Text(
            value,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          Text(
            subtitle,
            style: theme.textTheme.labelSmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _ChipGroup extends StatelessWidget {
  const _ChipGroup({required this.label, required this.items});

  final String label;
  final List<String> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            fontWeight: FontWeight.w700,
            color: colors.onSurfaceVariant,
          ),
        ),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final item in items)
              Chip(
                label: Text(item),
                visualDensity: VisualDensity.compact,
              ),
          ],
        ),
      ],
    );
  }
}

class _SaveFilterViewDialog extends StatefulWidget {
  const _SaveFilterViewDialog();

  @override
  State<_SaveFilterViewDialog> createState() => _SaveFilterViewDialogState();
}

class _SaveFilterViewDialogState extends State<_SaveFilterViewDialog> {
  final TextEditingController _nameCtrl = TextEditingController();

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      key: const ValueKey('run-requests-save-view-dialog'),
      title: const Text('Enregistrer la vue rapide'),
      content: TextField(
        key: const ValueKey('run-requests-save-view-name'),
        controller: _nameCtrl,
        autofocus: true,
        decoration: const InputDecoration(
          labelText: 'Nom de la vue *',
          hintText: 'Ex. Dettes critiques backend',
          border: OutlineInputBorder(),
        ),
        onSubmitted: (v) => Navigator.of(context).pop(v.trim()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          key: const ValueKey('run-requests-save-view-confirm'),
          onPressed: () => Navigator.of(context).pop(_nameCtrl.text.trim()),
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}

class _CompactDropdown<T> extends StatelessWidget {
  const _CompactDropdown({
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
    super.key,
  });

  final String label;
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.outlineVariant),
        color: colors.surface,
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isDense: true,
          items: items,
          onChanged: onChanged,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
    );
  }
}

class _RunRequestEditDialog extends StatefulWidget {
  const _RunRequestEditDialog({
    required this.runCatalog,
    required this.domainCatalog,
    required this.adrCatalog,
    this.existing,
  });

  final RunCatalog runCatalog;
  final DomainCatalog domainCatalog;
  final AdrCatalog adrCatalog;
  final RunRequest? existing;

  @override
  State<_RunRequestEditDialog> createState() => _RunRequestEditDialogState();
}

class _RunRequestEditDialogState extends State<_RunRequestEditDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _codeCtrl;
  late final TextEditingController _titleCtrl;
  late final TextEditingController _descriptionCtrl;
  late final TextEditingController _requesterCtrl;
  late final TextEditingController _ownerCtrl;
  late final TextEditingController _criteriaCtrl;
  late final TextEditingController _triageNotesCtrl;
  late final TextEditingController _tagsCtrl;
  late final TextEditingController _scopeNotesCtrl;
  late final TextEditingController _externalRefCtrl;
  late final TextEditingController _slaHoursCtrl;

  // Contrôleurs des champs contextuels selon le type de demande
  late final TextEditingController _incidentSeverityCtrl;
  late final TextEditingController _affectedUsersCtrl;
  late final TextEditingController _workaroundCtrl;
  late final TextEditingController _rootCauseCtrl;
  late final TextEditingController _reproStepsCtrl;
  late final TextEditingController _expectedBehaviorCtrl;
  late final TextEditingController _actualBehaviorCtrl;
  late final TextEditingController _affectedVersionCtrl;
  late final TextEditingController _businessValueCtrl;
  late final TextEditingController _targetUsersCtrl;
  late final TextEditingController _successMetricsCtrl;
  late final TextEditingController _currentPainCtrl;
  late final TextEditingController _targetApproachCtrl;
  late final TextEditingController _effortDaysCtrl;
  late final TextEditingController _archDriversCtrl;
  late final TextEditingController _impactedContractsCtrl;
  late final TextEditingController _migrationStrategyCtrl;
  late final TextEditingController _aiUseCaseCtrl;
  late final TextEditingController _aiPiiCtrl;
  late final TextEditingController _aiEvalMetricsCtrl;
  late bool _aiHumanInTheLoop;

  late RunRequestType _type;
  late RunRequestStatus _status;
  late RunImpactLevel _businessImpact;
  late RunImpactLevel _technicalImpact;
  late RunRequestLevel _complexity;
  late RunRequestLevel _risk;
  late RunTaskScopeLevel _scopeLevel;
  late Set<String> _domainIds;
  late Set<String> _environmentIds;
  late Set<String> _serviceIds;
  late Set<ItScopeLayer> _itLayers;
  late Set<String> _runTaskIds;
  late Set<String> _adrIds;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    final d = e?.typeDetails ?? RunRequestTypeDetails.empty;
    _codeCtrl = TextEditingController(
      text: e?.code ?? widget.runCatalog.nextRequestCode(),
    );
    _titleCtrl = TextEditingController(text: e?.title ?? '');
    _descriptionCtrl = TextEditingController(text: e?.description ?? '');
    _requesterCtrl = TextEditingController(text: e?.requester ?? '');
    _ownerCtrl = TextEditingController(text: e?.ownerRole ?? 'Product / SRE');
    _criteriaCtrl = TextEditingController(text: e?.acceptanceCriteria ?? '');
    _triageNotesCtrl = TextEditingController(text: e?.triageNotes ?? '');
    _tagsCtrl = TextEditingController(text: e?.tags.join(', ') ?? '');
    _scopeNotesCtrl = TextEditingController(text: e?.scope.scopeNotes ?? '');
    _externalRefCtrl = TextEditingController(text: e?.links.externalRef ?? '');
    _slaHoursCtrl = TextEditingController(
      text: e?.slaTargetHours?.toString() ?? '',
    );

    _incidentSeverityCtrl = TextEditingController(text: d.incidentSeverity);
    _affectedUsersCtrl = TextEditingController(text: d.affectedUsers);
    _workaroundCtrl = TextEditingController(text: d.workaround);
    _rootCauseCtrl = TextEditingController(text: d.rootCause);
    _reproStepsCtrl = TextEditingController(text: d.reproductionSteps);
    _expectedBehaviorCtrl = TextEditingController(text: d.expectedBehavior);
    _actualBehaviorCtrl = TextEditingController(text: d.actualBehavior);
    _affectedVersionCtrl = TextEditingController(text: d.affectedVersion);
    _businessValueCtrl = TextEditingController(text: d.businessValue);
    _targetUsersCtrl = TextEditingController(text: d.targetUsers);
    _successMetricsCtrl = TextEditingController(text: d.successMetrics);
    _currentPainCtrl = TextEditingController(text: d.currentPainPoint);
    _targetApproachCtrl = TextEditingController(text: d.targetApproach);
    _effortDaysCtrl = TextEditingController(
      text: d.estimatedEffortDays?.toString() ?? '',
    );
    _archDriversCtrl = TextEditingController(text: d.architecturalDrivers);
    _impactedContractsCtrl = TextEditingController(text: d.impactedContracts);
    _migrationStrategyCtrl = TextEditingController(text: d.migrationStrategy);
    _aiUseCaseCtrl = TextEditingController(text: d.aiUseCase);
    _aiPiiCtrl = TextEditingController(text: d.dataPrivacyPii);
    _aiEvalMetricsCtrl = TextEditingController(text: d.evaluationMetrics);
    _aiHumanInTheLoop = d.humanInTheLoop;

    _type = e?.type ?? RunRequestType.productEnhancement;
    _status = e?.status ?? RunRequestStatus.newRequest;
    _businessImpact = e?.impact.business ?? RunImpactLevel.medium;
    _technicalImpact = e?.impact.technical ?? RunImpactLevel.medium;
    _complexity = e?.complexity ?? RunRequestLevel.medium;
    _risk = e?.risk ?? RunRequestLevel.medium;
    _scopeLevel = e?.scope.level ?? RunTaskScopeLevel.global;
    _domainIds = Set<String>.from(e?.scope.domainIds ?? const <String>[]);
    _environmentIds = Set<String>.from(
      e?.scope.environmentIds ?? const <String>[],
    );
    _serviceIds = Set<String>.from(e?.scope.serviceIds ?? const <String>[]);
    _itLayers = Set<ItScopeLayer>.from(
      e?.scope.itLayers ?? const <ItScopeLayer>[],
    );
    _runTaskIds = Set<String>.from(e?.links.runTaskIds ?? const <String>[]);
    _adrIds = Set<String>.from(e?.links.adrIds ?? const <String>[]);
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    _titleCtrl.dispose();
    _descriptionCtrl.dispose();
    _requesterCtrl.dispose();
    _ownerCtrl.dispose();
    _criteriaCtrl.dispose();
    _triageNotesCtrl.dispose();
    _tagsCtrl.dispose();
    _scopeNotesCtrl.dispose();
    _externalRefCtrl.dispose();
    _slaHoursCtrl.dispose();
    _incidentSeverityCtrl.dispose();
    _affectedUsersCtrl.dispose();
    _workaroundCtrl.dispose();
    _rootCauseCtrl.dispose();
    _reproStepsCtrl.dispose();
    _expectedBehaviorCtrl.dispose();
    _actualBehaviorCtrl.dispose();
    _affectedVersionCtrl.dispose();
    _businessValueCtrl.dispose();
    _targetUsersCtrl.dispose();
    _successMetricsCtrl.dispose();
    _currentPainCtrl.dispose();
    _targetApproachCtrl.dispose();
    _effortDaysCtrl.dispose();
    _archDriversCtrl.dispose();
    _impactedContractsCtrl.dispose();
    _migrationStrategyCtrl.dispose();
    _aiUseCaseCtrl.dispose();
    _aiPiiCtrl.dispose();
    _aiEvalMetricsCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    final now = DateTime.now().toUtc();
    final e = widget.existing;
    final tags = _tagsCtrl.text
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    final parsedSla = int.tryParse(_slaHoursCtrl.text.trim());
    final parsedEffort = double.tryParse(
      _effortDaysCtrl.text.trim().replaceAll(',', '.'),
    );

    final typeDetails = RunRequestTypeDetails(
      incidentSeverity: _incidentSeverityCtrl.text.trim(),
      incidentStartedAt:
          e?.typeDetails.incidentStartedAt ??
          (_type == RunRequestType.incident ? now : null),
      affectedUsers: _affectedUsersCtrl.text.trim(),
      workaround: _workaroundCtrl.text.trim(),
      rootCause: _rootCauseCtrl.text.trim(),
      reproductionSteps: _reproStepsCtrl.text.trim(),
      expectedBehavior: _expectedBehaviorCtrl.text.trim(),
      actualBehavior: _actualBehaviorCtrl.text.trim(),
      affectedVersion: _affectedVersionCtrl.text.trim(),
      businessValue: _businessValueCtrl.text.trim(),
      targetUsers: _targetUsersCtrl.text.trim(),
      successMetrics: _successMetricsCtrl.text.trim(),
      currentPainPoint: _currentPainCtrl.text.trim(),
      targetApproach: _targetApproachCtrl.text.trim(),
      estimatedEffortDays:
          parsedEffort != null && parsedEffort >= 0 ? parsedEffort : null,
      architecturalDrivers: _archDriversCtrl.text.trim(),
      impactedContracts: _impactedContractsCtrl.text.trim(),
      migrationStrategy: _migrationStrategyCtrl.text.trim(),
      aiUseCase: _aiUseCaseCtrl.text.trim(),
      dataPrivacyPii: _aiPiiCtrl.text.trim(),
      humanInTheLoop: _aiHumanInTheLoop,
      evaluationMetrics: _aiEvalMetricsCtrl.text.trim(),
    );

    final result = RunRequest(
      id: e?.id ?? 'runreq_${shortid.generate()}',
      code: _codeCtrl.text.trim().isNotEmpty
          ? _codeCtrl.text.trim()
          : widget.runCatalog.nextRequestCode(),
      title: _titleCtrl.text.trim(),
      description: _descriptionCtrl.text.trim(),
      type: _type,
      status: _status,
      impact: RunRequestImpact(
        business: _businessImpact,
        technical: _technicalImpact,
      ),
      complexity: _complexity,
      risk: _risk,
      requester: _requesterCtrl.text.trim(),
      ownerRole: _ownerCtrl.text.trim(),
      acceptanceCriteria: _criteriaCtrl.text.trim(),
      triageNotes: _triageNotesCtrl.text.trim(),
      tags: tags,
      scope: RunTaskScope(
        level: _scopeLevel,
        domainIds: _domainIds.toList(),
        environmentIds: _environmentIds.toList(),
        serviceIds: _serviceIds.toList(),
        itLayers: _itLayers.toList(),
        scopeNotes: _scopeNotesCtrl.text.trim(),
      ),
      links: (e?.links ?? RunRequestLinks.empty).copyWith(
        runTaskIds: _runTaskIds.toList(),
        adrIds: _adrIds.toList(),
        externalRef: _externalRefCtrl.text.trim(),
      ),
      subtasks: e?.subtasks ?? const <RunRequestSubtask>[],
      activities: e?.activities ?? const <RunRequestActivityEntry>[],
      threeAmigosSessions: e?.threeAmigosSessions ?? const [],
      typeDetails: typeDetails,
      slaTargetHours: parsedSla != null && parsedSla > 0 ? parsedSla : null,
      statusChangedAt: e?.statusChangedAt ?? now,
      resolvedAt: e?.resolvedAt,
      createdAt: e?.createdAt ?? now,
      updatedAt: now,
    );
    Navigator.of(context).pop(result);
  }

  Widget _buildTypeContextualFields(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final children = switch (_type) {
      RunRequestType.incident => <Widget>[
        Row(
          spacing: 12,
          children: [
            SizedBox(
              width: 140,
              child: TextFormField(
                key: const ValueKey('run-request-ctx-severity'),
                controller: _incidentSeverityCtrl,
                decoration: const InputDecoration(
                  labelText: 'Sévérité (SEV1..4)',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            Expanded(
              child: TextFormField(
                controller: _affectedUsersCtrl,
                decoration: const InputDecoration(
                  labelText: 'Utilisateurs / volume impactés',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
          ],
        ),
        TextFormField(
          controller: _workaroundCtrl,
          decoration: const InputDecoration(
            labelText: 'Contournement immédiat',
            border: OutlineInputBorder(),
          ),
        ),
        TextFormField(
          controller: _rootCauseCtrl,
          decoration: const InputDecoration(
            labelText: 'Cause racine identifiée / suspectée',
            border: OutlineInputBorder(),
          ),
        ),
      ],
      RunRequestType.defect => <Widget>[
        TextFormField(
          key: const ValueKey('run-request-ctx-version'),
          controller: _affectedVersionCtrl,
          decoration: const InputDecoration(
            labelText: 'Version / Release affectée',
            border: OutlineInputBorder(),
          ),
        ),
        TextFormField(
          controller: _reproStepsCtrl,
          minLines: 2,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Étapes de reproduction',
            border: OutlineInputBorder(),
          ),
        ),
        Row(
          spacing: 12,
          children: [
            Expanded(
              child: TextFormField(
                controller: _expectedBehaviorCtrl,
                decoration: const InputDecoration(
                  labelText: 'Comportement attendu',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            Expanded(
              child: TextFormField(
                controller: _actualBehaviorCtrl,
                decoration: const InputDecoration(
                  labelText: 'Comportement observé',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
          ],
        ),
      ],
      RunRequestType.productEnhancement => <Widget>[
        TextFormField(
          key: const ValueKey('run-request-ctx-business-value'),
          controller: _businessValueCtrl,
          decoration: const InputDecoration(
            labelText: 'Valeur métier attendue (ROI / rétention / NPS)',
            border: OutlineInputBorder(),
          ),
        ),
        Row(
          spacing: 12,
          children: [
            Expanded(
              child: TextFormField(
                controller: _targetUsersCtrl,
                decoration: const InputDecoration(
                  labelText: 'Utilisateurs / personas cibles',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            Expanded(
              child: TextFormField(
                controller: _successMetricsCtrl,
                decoration: const InputDecoration(
                  labelText: 'Métriques de succès (KPI)',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
          ],
        ),
      ],
      RunRequestType.technicalEnhancement ||
      RunRequestType.technicalDebt => <Widget>[
        TextFormField(
          key: const ValueKey('run-request-ctx-pain'),
          controller: _currentPainCtrl,
          decoration: const InputDecoration(
            labelText: 'Irritant / dette technique actuelle',
            border: OutlineInputBorder(),
          ),
        ),
        Row(
          spacing: 12,
          children: [
            Expanded(
              flex: 3,
              child: TextFormField(
                controller: _targetApproachCtrl,
                decoration: const InputDecoration(
                  labelText: 'Approche technique / refactoring cible',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            Expanded(
              flex: 1,
              child: TextFormField(
                controller: _effortDaysCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Effort (j/h)',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
          ],
        ),
      ],
      RunRequestType.architecture => <Widget>[
        TextFormField(
          key: const ValueKey('run-request-ctx-arch-drivers'),
          controller: _archDriversCtrl,
          decoration: const InputDecoration(
            labelText: 'Drivers architecturaux (résilience, découplage…)',
            border: OutlineInputBorder(),
          ),
        ),
        TextFormField(
          controller: _impactedContractsCtrl,
          decoration: const InputDecoration(
            labelText: 'Contrats API / événements / schémas impactés',
            border: OutlineInputBorder(),
          ),
        ),
        TextFormField(
          controller: _migrationStrategyCtrl,
          decoration: const InputDecoration(
            labelText: 'Stratégie de migration / coexistence',
            border: OutlineInputBorder(),
          ),
        ),
      ],
      RunRequestType.aiInitiative => <Widget>[
        TextFormField(
          key: const ValueKey('run-request-ctx-ai-usecase'),
          controller: _aiUseCaseCtrl,
          decoration: const InputDecoration(
            labelText: 'Cas d’usage IA / agent visé',
            border: OutlineInputBorder(),
          ),
        ),
        TextFormField(
          controller: _aiPiiCtrl,
          decoration: const InputDecoration(
            labelText: 'Gouvernance, sécurité & données PII',
            border: OutlineInputBorder(),
          ),
        ),
        TextFormField(
          controller: _aiEvalMetricsCtrl,
          decoration: const InputDecoration(
            labelText: 'Métriques d’évaluation (F1, précision, coût…)',
            border: OutlineInputBorder(),
          ),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Validation humaine dans la boucle (Human-in-the-loop)'),
          value: _aiHumanInTheLoop,
          onChanged: (v) => setState(() => _aiHumanInTheLoop = v),
        ),
      ],
    };

    return Container(
      key: ValueKey('run-request-ctx-section-${_type.name}'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          Text(
            'Champs spécifiques · ${_type.label}',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          ...children,
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final previewScore = RunRequest(
      id: 'preview',
      code: 'REQ',
      title: 'preview',
      type: _type,
      impact: RunRequestImpact(
        business: _businessImpact,
        technical: _technicalImpact,
      ),
      complexity: _complexity,
      risk: _risk,
    ).priorityScore;

    return AlertDialog(
      key: const ValueKey('run-request-edit-dialog'),
      title: Text(
        widget.existing == null
            ? 'Nouvelle demande Run'
            : 'Modifier ${widget.existing!.code}',
      ),
      content: SizedBox(
        width: 780,
        height: 640,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 14,
              children: [
                Row(
                  spacing: 12,
                  children: [
                    SizedBox(
                      width: 130,
                      child: TextFormField(
                        key: const ValueKey('run-request-field-code'),
                        controller: _codeCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Code',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    Expanded(
                      child: TextFormField(
                        key: const ValueKey('run-request-field-title'),
                        controller: _titleCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Titre de la demande *',
                          border: OutlineInputBorder(),
                        ),
                        validator: (v) =>
                            (v == null || v.trim().isEmpty)
                                ? 'Le titre est obligatoire.'
                                : null,
                      ),
                    ),
                  ],
                ),

                // Typologie (7 types)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 6,
                  children: [
                    Text(
                      'Type de demande',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final type in RunRequestType.values)
                          ChoiceChip(
                            key: ValueKey('run-request-type-${type.name}'),
                            avatar: Icon(
                              runRequestTypeIcon(type),
                              size: 16,
                              color: runRequestTypeColor(type, colors),
                            ),
                            label: Text(type.label),
                            selected: _type == type,
                            onSelected: (_) => setState(() => _type = type),
                          ),
                      ],
                    ),
                    Text(
                      _type.description,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),

                // Statut & Acteurs
                Row(
                  spacing: 12,
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<RunRequestStatus>(
                        key: const ValueKey('run-request-field-status'),
                        initialValue: _status,
                        decoration: const InputDecoration(
                          labelText: 'Statut',
                          border: OutlineInputBorder(),
                        ),
                        items: [
                          for (final status in RunRequestStatus.values)
                            DropdownMenuItem(
                              value: status,
                              child: Text(status.label),
                            ),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _status = v);
                        },
                      ),
                    ),
                    Expanded(
                      child: TextFormField(
                        controller: _requesterCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Demandeur / Source',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    Expanded(
                      child: TextFormField(
                        controller: _ownerCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Responsable / Équipe',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),

                // Qualification Impact (business/technical), Complexity, Risk
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: colors.outlineVariant),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 12,
                    children: [
                      Row(
                        spacing: 12,
                        children: [
                          Expanded(
                            child: Text(
                              'Qualification (Impact · Complexité · Risque)',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          _BadgePill(
                            label: 'Score : $previewScore',
                            color: colors.primary,
                            strong: true,
                          ),
                        ],
                      ),
                      Row(
                        spacing: 12,
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<RunImpactLevel>(
                              key: const ValueKey(
                                'run-request-field-impact-business',
                              ),
                              initialValue: _businessImpact,
                              decoration: const InputDecoration(
                                labelText: 'Impact Business',
                                border: OutlineInputBorder(),
                              ),
                              items: [
                                for (final l in RunImpactLevel.values)
                                  DropdownMenuItem(
                                    value: l,
                                    child: Text('${l.yamlLabel} (${l.labelFr})'),
                                  ),
                              ],
                              onChanged: (v) {
                                if (v != null) {
                                  setState(() => _businessImpact = v);
                                }
                              },
                            ),
                          ),
                          Expanded(
                            child: DropdownButtonFormField<RunImpactLevel>(
                              key: const ValueKey(
                                'run-request-field-impact-technical',
                              ),
                              initialValue: _technicalImpact,
                              decoration: const InputDecoration(
                                labelText: 'Impact Technique',
                                border: OutlineInputBorder(),
                              ),
                              items: [
                                for (final l in RunImpactLevel.values)
                                  DropdownMenuItem(
                                    value: l,
                                    child: Text('${l.yamlLabel} (${l.labelFr})'),
                                  ),
                              ],
                              onChanged: (v) {
                                if (v != null) {
                                  setState(() => _technicalImpact = v);
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                      Row(
                        spacing: 12,
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<RunRequestLevel>(
                              key: const ValueKey(
                                'run-request-field-complexity',
                              ),
                              initialValue: _complexity,
                              decoration: const InputDecoration(
                                labelText: 'Complexité',
                                border: OutlineInputBorder(),
                              ),
                              items: [
                                for (final l in RunRequestLevel.values)
                                  DropdownMenuItem(
                                    value: l,
                                    child: Text('${l.label} (${l.labelFr})'),
                                  ),
                              ],
                              onChanged: (v) {
                                if (v != null) setState(() => _complexity = v);
                              },
                            ),
                          ),
                          Expanded(
                            child: DropdownButtonFormField<RunRequestLevel>(
                              key: const ValueKey('run-request-field-risk'),
                              initialValue: _risk,
                              decoration: const InputDecoration(
                                labelText: 'Risque',
                                border: OutlineInputBorder(),
                              ),
                              items: [
                                for (final l in RunRequestLevel.values)
                                  DropdownMenuItem(
                                    value: l,
                                    child: Text('${l.label} (${l.labelFr})'),
                                  ),
                              ],
                              onChanged: (v) {
                                if (v != null) setState(() => _risk = v);
                              },
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                TextFormField(
                  key: const ValueKey('run-request-field-description'),
                  controller: _descriptionCtrl,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'Description / Symptôme / Besoin',
                    border: OutlineInputBorder(),
                  ),
                ),
                TextFormField(
                  controller: _criteriaCtrl,
                  minLines: 2,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Critères de résolution / Résultat attendu',
                    border: OutlineInputBorder(),
                  ),
                ),
                TextFormField(
                  controller: _triageNotesCtrl,
                  minLines: 1,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Notes de triage & qualification',
                    border: OutlineInputBorder(),
                  ),
                ),
                Row(
                  spacing: 12,
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextFormField(
                        controller: _tagsCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Tags (séparés par virgules)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: TextFormField(
                        controller: _externalRefCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Référence externe (ex. JIRA-123)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 1,
                      child: TextFormField(
                        key: const ValueKey('run-request-field-sla-hours'),
                        controller: _slaHoursCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'SLA (h)',
                          hintText: 'Auto',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),

                _buildTypeContextualFields(context),

                // Périmètre SI
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const Text('Périmètre SI (Domaines, Services, Couches IT)'),
                  children: [
                    DropdownButtonFormField<RunTaskScopeLevel>(
                      initialValue: _scopeLevel,
                      decoration: const InputDecoration(
                        labelText: 'Portée',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        for (final l in RunTaskScopeLevel.values)
                          DropdownMenuItem(value: l, child: Text(l.label)),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _scopeLevel = v);
                      },
                    ),
                    const SizedBox(height: 10),
                    if (widget.domainCatalog.domains.isNotEmpty) ...[
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Domaines',
                          style: theme.textTheme.labelMedium,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final d in widget.domainCatalog.domains)
                            FilterChip(
                              label: Text('${d.domainCode} · ${d.name}'),
                              selected: _domainIds.contains(d.id),
                              onSelected: (v) => setState(() {
                                if (v) {
                                  _domainIds.add(d.id);
                                } else {
                                  _domainIds.remove(d.id);
                                }
                              }),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                    ],
                    if (widget.domainCatalog.environments.isNotEmpty) ...[
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Environnements',
                          style: theme.textTheme.labelMedium,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final env in widget.domainCatalog.environments)
                            FilterChip(
                              label: Text('${env.environmentCode} · ${env.name}'),
                              selected: _environmentIds.contains(env.id),
                              onSelected: (v) => setState(() {
                                if (v) {
                                  _environmentIds.add(env.id);
                                } else {
                                  _environmentIds.remove(env.id);
                                }
                              }),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                    ],
                    if (widget.domainCatalog.microservices.isNotEmpty) ...[
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Services / Applicatifs',
                          style: theme.textTheme.labelMedium,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final svc in widget.domainCatalog.microservices)
                            FilterChip(
                              label: Text('${svc.serviceCode} · ${svc.name}'),
                              selected: _serviceIds.contains(svc.id),
                              onSelected: (v) => setState(() {
                                if (v) {
                                  _serviceIds.add(svc.id);
                                } else {
                                  _serviceIds.remove(svc.id);
                                }
                              }),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                    ],
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Couches IT',
                        style: theme.textTheme.labelMedium,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final layer in ItScopeLayer.values)
                          FilterChip(
                            label: Text(layer.label),
                            selected: _itLayers.contains(layer),
                            onSelected: (v) => setState(() {
                              if (v) {
                                _itLayers.add(layer);
                              } else {
                                _itLayers.remove(layer);
                              }
                            }),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: _scopeNotesCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Notes de périmètre',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ],
                ),

                // Liens Run Tasks & ADR
                if (widget.runCatalog.tasks.isNotEmpty ||
                    widget.adrCatalog.records.isNotEmpty)
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: const Text('Liens Tâches Run & ADR Design'),
                    children: [
                      if (widget.runCatalog.tasks.isNotEmpty) ...[
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'Tâches récurrentes Run',
                            style: theme.textTheme.labelMedium,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final task in widget.runCatalog.tasks)
                              FilterChip(
                                label: Text(task.displayLabel),
                                selected: _runTaskIds.contains(task.id),
                                onSelected: (v) => setState(() {
                                  if (v) {
                                    _runTaskIds.add(task.id);
                                  } else {
                                    _runTaskIds.remove(task.id);
                                  }
                                }),
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                      ],
                      if (widget.adrCatalog.records.isNotEmpty) ...[
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'ADR Design',
                            style: theme.textTheme.labelMedium,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final adr in widget.adrCatalog.records)
                              FilterChip(
                                label: Text('${adr.code} · ${adr.title}'),
                                selected: _adrIds.contains(adr.id),
                                onSelected: (v) => setState(() {
                                  if (v) {
                                    _adrIds.add(adr.id);
                                  } else {
                                    _adrIds.remove(adr.id);
                                  }
                                }),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          key: const ValueKey('run-request-dialog-save'),
          onPressed: _submit,
          child: Text(widget.existing == null ? 'Créer' : 'Enregistrer'),
        ),
      ],
    );
  }
}
