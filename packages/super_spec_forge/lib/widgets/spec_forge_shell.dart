/// Shell Desktop principal de `super_spec_forge` ([SpecForgeShell]).
library;

import 'dart:async' show Timer, unawaited;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../models/architecture_decision_record.dart';
import '../models/business_object_model_preferences.dart';
import '../models/cost/cost_forge_stage.dart';
import '../models/domain_catalog.dart';
import '../models/domain_iteration_snapshot.dart';
import '../models/feature_closure.dart';
import '../models/glossary_governance.dart';
import '../models/hybrid_search_models.dart';
import '../models/qa/qa_forge_stage.dart';
import '../models/run/run_request.dart';
import '../models/run/user_story_wizard_models.dart';
import '../models/spec_feature_handoff.dart';
import '../models/spec_forge_journey.dart';
import '../models/spec_forge_navigation_catalog.dart';
import '../models/spec_forge_page_visibility.dart';
import '../models/spec_forge_prism.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_forge_stage.dart';
import '../models/spec_initiative.dart';
import '../models/spec_progress_map.dart';
import '../models/spec_remaining_work.dart';
import '../models/usecase_orchestration_spec.dart';
import '../models/ux/ux_forge_stage.dart';
import '../models/ux/ux_forge_spec.dart';
import '../models/ux/ux_screen_spec.dart';
import '../models/architecture_plan_graph.dart';
import '../models/value_object_spec.dart';
import '../services/project_change_analyzer.dart';
import '../services/ai_provider_settings_controller.dart';
import '../services/cost_project_aggregator.dart';
import '../services/gemini_fallback_api_key_controller.dart';
import '../services/glossary_governance_analyzer.dart';
import '../services/spec_design_promoter.dart';
import '../services/spec_forge_controller.dart';
import '../services/spec_forge_recent_pages_controller.dart';
import '../services/spec_forge_page_visibility_controller.dart';
import '../services/spec_forge_prism_controller.dart';
import '../services/spec_git_service.dart';
import '../services/spec_mcp_server.dart';
import '../services/spec_project_store.dart';
import '../services/ui_scale_controller.dart';
import '../services/ux_web_preview_server.dart';
import '../services/ux_project_aggregator.dart';
import 'audit/project_audit_view.dart';
import 'build/build_design_items_view.dart';
import 'build/build_front_nocode_view.dart';
import 'build/build_links_view.dart';
import 'build/build_tech_stacks_dialog.dart';
import 'cost_stage_ai_chat_pane.dart';
import 'cost_wizard_stepper.dart';
import 'design/adr_management_view.dart';
import 'design/bff/bff_aggregation_view.dart';
import 'design/capability_links_dialog.dart';
import 'design/company_glossary_view.dart';
import 'design/context_map/architecture_context_map_view.dart';
import 'design/context_map/context_map_wizard_stepper.dart';
import 'design/design_archimate_help_dialog.dart';
import 'design/domain_management_view.dart';
import 'design/enterprise_rate_card_view.dart';
import 'design/frontend/design_system_components_view.dart';
import 'design/frontend/frontend_navigation_guards_view.dart';
import 'design/frontend/frontend_screens_views_view.dart';
import 'design/glossary_governance_view.dart';
import 'design/inbound_entry_points_view.dart';
import 'design/model_dictionary_view.dart';
import 'design/models_contracts_view.dart';
import 'design/openspec_sdd_view.dart';
import 'design/outbound_mapping_view.dart';
import 'design/plan/architecture_plan_view.dart';
import 'design/plan/plan_history_controller.dart';
import 'design/reverse_design_backend_view.dart';
import 'design/reverse_design_front_view.dart';
import 'design/reverse_engineering_dialog.dart';
import 'design/systems_services_view.dart';
import 'design/usecase_orchestration_view.dart';
import 'design/value_objects_catalog_view.dart';
import 'design_links_view.dart';
import 'git/git_workspace_view.dart';
import 'global_question_chat_pane.dart';
import 'idea_launcher_view.dart';
import 'mcp/mcp_server_view.dart';
import 'landing/spec_forge_solution_nodes.dart';
import 'landing/super_spec_forge_landing_view.dart';
import 'portfolio/project_initiatives_view.dart';
import 'project_documentation_view.dart';
import 'project_search_view.dart';
import 'project_changes_view.dart';
import 'project_si_impact_view.dart';
import 'security_by_design_view.dart';
import 'qa_stage_ai_chat_pane.dart';
import 'qa_wizard_stepper.dart';
import 'qa_workspace/qa_fixtures_editor_view.dart';
import 'qa_workspace/qa_gherkin_editor_view.dart';
import 'qa_workspace/qa_review_export_view.dart';
import 'qa_workspace/qa_tdd_editor_view.dart';
import 'run/run_links_view.dart';
import 'run/run_recurring_tasks_view.dart';
import 'run/run_requests_view.dart';
import 'run/user_story_wizard_view.dart';
import 'workspace/spec_forge_notions_help_dialog.dart';
import 'design/context_map/context_map_notions_help_dialog.dart';
import 'qa_workspace/qa_bdd_tdd_help_dialog.dart';
import 'workspace/cost_calculation_help_dialog.dart';
import 'spec_forge_command_palette.dart';
import 'spec_forge_feature_selector.dart';
import 'spec_forge_glass.dart';
import 'spec_forge_home_view.dart';
import 'spec_forge_lifecycle_menu.dart';
import 'spec_forge_page_visibility_tab.dart';
import 'spec_forge_prism_scope.dart';
import 'spec_chat_focus.dart';
import 'spec_forge_prism_selector.dart';
import 'spec_forge_settings_dialog.dart';
import 'spec_forge_tooltip.dart';
import 'spec_links_view.dart';
import 'spec_split_handle.dart';
import 'spec_wizard_stepper.dart';
import 'spec_progress_map_view.dart';
import 'feature_closure_view.dart';
import 'spec_remaining_work_view.dart';
import 'spec_workspace_selector_dialog.dart';
import 'stage_ai_chat_pane.dart';
import 'test/test_links_view.dart';
import 'ux_stage_ai_chat_pane.dart';
import 'ux_wizard_stepper.dart';
import 'ux_workspace/ux_documents_editor_view.dart';
import 'ux_workspace/ux_journeys_editor_view.dart';
import 'ux_workspace/ux_navigation_editor_view.dart';
import 'ux_workspace/ux_review_export_view.dart';
import 'ux_workspace/ux_screens_editor_view.dart';
import 'ux_workspace/ux_shell_editor_view.dart';
import 'workspace/business_objects_editor_view.dart';
import 'workspace/business_rules_editor_view.dart';
import 'workspace/cost_assumptions_editor_view.dart';
import 'workspace/cost_run_editor_view.dart';
import 'workspace/cost_tco_review_export_view.dart';
import 'workspace/cost_wbs_editor_view.dart';
import 'workspace/event_storming_editor_view.dart';
import 'workspace/example_mapping_editor_view.dart';
import 'workspace/impact_analysis_editor_view.dart';
import 'workspace/lexicon_editor_view.dart';
import 'workspace/markdown_viewer_dialog.dart';
import 'workspace/promote_business_objects_dialog.dart';
import 'workspace/review_export_view.dart';
import 'workspace/specifications_editor_view.dart';
import 'workspace/unpromoted_business_objects_view.dart';
import 'workspace/vision_editor_view.dart';
import 'storage_load_failure_banner.dart';

part 'spec_forge_shell/app_bar.dart';
part 'spec_forge_shell/app_bar_widgets.dart';
part 'spec_forge_shell/build_run_content.dart';
part 'spec_forge_shell/commands.dart';
part 'spec_forge_shell/cost_wizard.dart';
part 'spec_forge_shell/design_content.dart';
part 'spec_forge_shell/design_sections.dart';
part 'spec_forge_shell/lifecycle_home.dart';
part 'spec_forge_shell/lifecycle_menu.dart';
part 'spec_forge_shell/navigation.dart';
part 'spec_forge_shell/qa_wizard.dart';
part 'spec_forge_shell/spec_content.dart';
part 'spec_forge_shell/spec_wizard.dart';
part 'spec_forge_shell/ux_wizard.dart';

// Espaces de contenu ; `_rail*` indique celui qui est ouvert.
const int _railSpec = 0;
const int _railDesign = 1;
const int _railBuild = 2;
const int _railRun = 3;
const int _railMcp = 4;
const int _railGit = 5;
const int _railQuestion = 6;

/// Position courante dans le menu ; `showSection` indique qu'aucune page
/// n'est ouverte et que la rubrique elle-même est affichée.
typedef _LifecycleLocation = ({
  SpecForgeNavSection section,
  SpecForgeNavPage? page,
  bool showSection,
});

/// Interface Desktop principale combinant écran d'accueil, stepper 5 étapes,
/// chat IA spécialisé et atelier structuré.
class SpecForgeShell extends StatefulWidget {
  /// Crée le shell connecté au [controller].
  const SpecForgeShell({
    required this.controller,
    this.gitService,
    this.mcpServerController,
    this.pickAttachments,
    this.pasteAttachments,
    this.hasClipboardMedia,
    this.pasteClipboardMedia,
    this.pickDirectory,
    this.openInFileExplorer,
    this.markdownViewerSurfaceBuilder,
    this.markdownBrowserLauncher,
    this.themeSettings,
    this.defaultSeedColor = const Color(0xFF3F51B5),
    this.onThemeSettingsChanged,
    this.uiScaleController,
    this.prismController,
    this.recentPagesController,
    this.pageVisibilityController,
    this.geminiApiKeyController,
    this.aiProviderController,
    this.claudeApiKeyController,
    this.claudeCliClient,
    this.openAiApiKeyController,
    this.openAiClient,
    this.webPreviewServer,
    this.webPreviewBrowserLauncher,
    super.key,
  });

  /// Contrôleur principal.
  final SpecForgeController controller;

  /// Service Git injectable pour le badge et la page Versions.
  final SpecGitService? gitService;

  /// Contrôleur injectable du serveur MCP local pour l'onglet MCP du rail.
  final SpecMcpServerController? mcpServerController;

  /// Sélecteur optionnel de pièces jointes transmis à [StageAiChatPane].
  final Future<List<VibeChatAttachment>> Function()? pickAttachments;

  /// Lecteur optionnel du presse-papiers transmis à [StageAiChatPane].
  final Future<List<VibeChatAttachment>> Function()? pasteAttachments;

  /// Prédicat optionnel indiquant la présence d'un média dans le presse-papiers.
  final bool Function()? hasClipboardMedia;

  /// Lecteur optionnel d'images/fichiers du presse-papiers sur `Ctrl+V`.
  final Future<List<VibeChatAttachment>> Function()? pasteClipboardMedia;

  /// Sélecteur de dossier personnalisable pour le choix du workspace Git.
  final DirectoryPickerCallback? pickDirectory;

  /// Lanceur personnalisable pour ouvrir un workspace dans l'explorateur OS.
  final DirectoryExplorerLauncher? openInFileExplorer;

  /// Substitut optionnel de la WebView dans le visualiseur Markdown/Mermaid (tests).
  final SpecMarkdownViewerSurfaceBuilder? markdownViewerSurfaceBuilder;

  /// Lanceur navigateur optionnel pour le visualiseur Markdown/Mermaid (tests).
  final SpecMarkdownBrowserLauncher? markdownBrowserLauncher;

  /// Paramètres de thème réactifs (mode clair/sombre/système et couleur seed).
  final ValueListenable<AppThemeSettings>? themeSettings;

  /// Couleur seed par défaut utilisée pour la réinitialisation.
  final Color defaultSeedColor;

  /// Callback appelé lors de la modification des paramètres de thème.
  final ValueChanged<AppThemeSettings>? onThemeSettingsChanged;

  /// Contrôleur optionnel du facteur d'échelle IHM (`Ctrl +` / `Ctrl -` / `Ctrl 0`).
  final SpecForgeUiScaleController? uiScaleController;

  /// Contrôleur optionnel du prisme de visualisation/utilisation (Rôle × Niveau).
  final SpecForgePrismController? prismController;

  /// Contrôleur optionnel des pages récentes.
  final SpecForgeRecentPagesController? recentPagesController;

  /// Contrôleur optionnel de configuration de visibilité par page et par profil.
  final SpecForgePageVisibilityController? pageVisibilityController;

  /// Contrôleur optionnel de la clé API Gemini de repli.
  final GeminiFallbackApiKeyController? geminiApiKeyController;

  /// Contrôleur optionnel du fournisseur IA actif et du chemin CLI Claude.
  final SpecAiProviderSettingsController? aiProviderController;

  /// Contrôleur optionnel de la clé API Anthropic (Claude).
  final ClaudeFallbackApiKeyController? claudeApiKeyController;

  /// Client CLI Claude optionnel pour le diagnostic de disponibilité (tests).
  final ClaudeCliClient? claudeCliClient;

  /// Contrôleur optionnel de la clé API OpenAI / compatible.
  final OpenAiFallbackApiKeyController? openAiApiKeyController;

  /// Client REST OpenAI / compatible optionnel pour le test de connexion (tests).
  final OpenAiRestClient? openAiClient;

  /// Mini-serveur HTTP local optionnel pour l'aperçu Web WASM dans le navigateur.
  final UxWebPreviewServer? webPreviewServer;

  /// Lanceur navigateur optionnel pour l'aperçu Web WASM (tests).
  final Future<void> Function(Uri url)? webPreviewBrowserLauncher;

  @override
  State<SpecForgeShell> createState() => _SpecForgeShellState();
}

class _SpecForgeShellState extends State<SpecForgeShell> {
  GeminiFallbackApiKeyController? _ownedGeminiApiKeyController;
  SpecAiProviderSettingsController? _ownedAiProviderController;
  ClaudeFallbackApiKeyController? _ownedClaudeApiKeyController;
  OpenAiFallbackApiKeyController? _ownedOpenAiApiKeyController;
  SpecForgePrismController? _ownedPrismController;
  SpecForgeRecentPagesController? _ownedRecentPagesController;
  SpecForgePageVisibilityController? _ownedPageVisibilityController;
  SpecMcpServerController? _ownedMcpServerController;
  UxWebPreviewServer? _ownedWebPreviewServer;

  UxWebPreviewServer get _effectiveWebPreviewServer =>
      widget.webPreviewServer ??
      (_ownedWebPreviewServer ??= UxWebPreviewServer());

  Future<void> _openProjectInBrowser(SpecForgeProject project) async {
    final server = _effectiveWebPreviewServer;
    try {
      final url = await server.startForProject(
        workspaceRoot: widget.controller.store.rootDirectory,
        project: project,
        modelPreferences: widget.controller.modelPreferences,
      );
      final launcher =
          widget.webPreviewBrowserLauncher ?? UxWebPreviewServer.openInBrowser;
      await launcher(url);
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'Aperçu Web WASM ouvert sur $url (lecture seule en mémoire)',
            ),
            action: SnackBarAction(
              label: 'Arrêter',
              onPressed: () {
                unawaited(server.stop());
              },
            ),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 6),
          ),
        );
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Impossible d’ouvrir l’aperçu Web : $error'),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 6),
          ),
        );
    }
  }

  SpecForgePrismController get _effectivePrismController =>
      widget.prismController ??
      (_ownedPrismController ??= SpecForgePrismController(persist: false));

  SpecForgePageVisibilityController get _effectivePageVisibilityController =>
      widget.pageVisibilityController ??
      (_ownedPageVisibilityController ??= SpecForgePageVisibilityController(
        persist: false,
      ));

  SpecMcpServerController get _effectiveMcpServerController =>
      widget.mcpServerController ??
      (_ownedMcpServerController ??= SpecMcpServerController(
        specController: widget.controller,
        persist: false,
      ));

  SpecForgeRecentPagesController get _effectiveRecentPagesController =>
      widget.recentPagesController ??
      (_ownedRecentPagesController ??= SpecForgeRecentPagesController(
        persist: false,
      ));

  SpecForgePageVisibilityDescriptor? _resolveCurrentPageVisibilityDescriptor() {
    if (_showLandingPage) return null;
    if (_selectedRailIndex == _railSpec && widget.controller.project != null) {
      if (_activeSpecLinkId == 'wizard') {
        return SpecForgePageVisibilityCatalog.specWizard;
      }
      if (_activeSpecLinkId == 'initiatives') {
        return SpecForgePageVisibilityCatalog.initiatives;
      }
      if (_activeSpecLinkId == 'qa_wizard') {
        return SpecForgePageVisibilityCatalog.qaWizard;
      }
    }
    if (_selectedRailIndex == _railDesign &&
        _activeDesignLinkId == 'context_map') {
      return SpecForgePageVisibilityCatalog.contextMapWizard;
    }
    return null;
  }

  bool _isSpecWizardNotionVisible(String notionId, SpecForgePrism prism) =>
      _effectivePageVisibilityController.isVisible(
        SpecForgePageVisibilityCatalog.specWizard,
        notionId,
        prism,
      );

  bool _isQaWizardNotionVisible(String notionId, SpecForgePrism prism) =>
      _effectivePageVisibilityController.isVisible(
        SpecForgePageVisibilityCatalog.qaWizard,
        notionId,
        prism,
      );

  GeminiFallbackApiKeyController get _effectiveGeminiApiKeyController =>
      widget.geminiApiKeyController ??
      (_ownedGeminiApiKeyController ??= GeminiFallbackApiKeyController(
        persist: false,
      ));

  SpecAiProviderSettingsController get _effectiveAiProviderController =>
      widget.aiProviderController ??
      (_ownedAiProviderController ??= SpecAiProviderSettingsController(
        initialProvider: widget.controller.aiProvider,
        persist: false,
      ));

  ClaudeFallbackApiKeyController get _effectiveClaudeApiKeyController =>
      widget.claudeApiKeyController ??
      (_ownedClaudeApiKeyController ??= ClaudeFallbackApiKeyController(
        persist: false,
      ));

  OpenAiFallbackApiKeyController get _effectiveOpenAiApiKeyController =>
      widget.openAiApiKeyController ??
      (_ownedOpenAiApiKeyController ??= OpenAiFallbackApiKeyController(
        persist: false,
      ));
  final GlobalKey _splitRowKey = GlobalKey();
  final GlobalKey _lexiconSplitRowKey = GlobalKey();
  final GlobalKey _uxSplitRowKey = GlobalKey();
  final GlobalKey _qaSplitRowKey = GlobalKey();
  final GlobalKey _costSplitRowKey = GlobalKey();
  final ModelsContractsNavigationController _modelsNavController =
      ModelsContractsNavigationController();
  final InboundEntryPointsNavigationController _inboundNavController =
      InboundEntryPointsNavigationController();
  final BffAggregationNavigationController _bffNavController =
      BffAggregationNavigationController();
  final OutboundMappingNavigationController _outboundNavController =
      OutboundMappingNavigationController();
  final SystemsServicesNavigationController _systemsServicesNavController =
      SystemsServicesNavigationController();
  final PlanHistoryController _planHistoryController = PlanHistoryController();
  final BuildNavigationController _buildNavController =
      BuildNavigationController();
  final RunRequestsNavigationController _requestsNavController =
      RunRequestsNavigationController();

  double _chatPaneFraction = 0.50;
  double _chatDragOffset = SpecSplitHandle.width / 2;
  int _selectedRailIndex = _railSpec;
  bool _showLandingPage = false;

  /// Rubrique du menu affichée lorsqu'aucune page n'est ouverte.
  SpecForgeNavSection? _lifecycleSection;
  bool _showLifecycleRoadmap = false;

  /// Panneau Assistant ouvert sur les pages sans chat propre.
  bool _isAssistantOpen = false;

  static const _gitPollInterval = Duration(seconds: 10);
  static const _gitSaveDebounce = Duration(milliseconds: 500);
  late final _defaultGitService = SpecGitService();
  SpecGitService get _gitService => widget.gitService ?? _defaultGitService;
  late final AppLifecycleListener _gitLifecycleListener;
  AppLifecycleState? _gitLifecycleState;
  late String _gitWorkspacePath;
  Timer? _gitCheckTimer;
  bool _gitCheckInProgress = false;
  bool _gitCheckQueued = false;
  int _gitCheckGeneration = 0;
  int _gitChangesCount = 0;
  int _gitAheadCount = 0;
  int _gitBehindCount = 0;
  String? _gitStatusError;

  String? _activeSpecLinkId;
  int _pendingBusinessObjectPromotions = 0;
  String? _unpromotedObjectsProjectId;
  ({String projectId, String featureId, String objectId})?
  _promotionObjectFocus;
  bool _wizardOpenedFromInitiatives = false;
  String? _lexiconReturnSpecLinkId;
  final List<_SpecBackNavigationEntry> _specBackStack =
      <_SpecBackNavigationEntry>[];
  final List<_DesignBackNavigationEntry> _designBackStack =
      <_DesignBackNavigationEntry>[];
  String? _activeDesignLinkId;
  String? _activeBuildLinkId;
  String? _activeRunLinkId;
  String? _initialRunTaskId;
  String? _initialModelsDomainId;
  String? _initialModelsEntryId;
  bool _initialModelsShowUsages = false;
  ResolvedValueObject? _initialValueObject;
  String? _initialAdrId;
  String? _initialPlanBoundedContextId;
  String? _initialServiceId;
  String? _initialFrontScreenId;
  String? _initialReverseDesignIncludedPaths;
  String? _initialReverseDesignReverseSpecDir;
  String? _initialDesignSearchQuery;
  String? _initialDesignProtocolFilter;
  ContextMapWizardStage? _initialContextMapStage;
  ({SpecProjectStore workspace, String domainId, String? entryId})?
  _designDetail;

  // Cache du rapport Gouvernance Glossaire et des sections Design pour rendre
  // l'ouverture de Concevoir instantanée (Isolate sur gros projets).
  GlossaryGovernanceCatalog? _cachedDesignGovCatalog;
  SpecForgeProject? _cachedDesignGovProject;
  DomainCatalog? _cachedDesignGovDomains;
  BusinessObjectModelPreferences? _cachedDesignGovPrefs;
  GlossaryGovernanceReport? _designGovReport;
  bool _scanningDesignGov = false;
  int _designGovGeneration = 0;

  DomainCatalog? _cachedDesignSecDomains;
  AdrCatalog? _cachedDesignSecAdrs;
  GlossaryGovernanceCatalog? _cachedDesignSecGov;
  BusinessObjectModelPreferences? _cachedDesignSecPrefs;
  GlossaryGovernanceReport? _cachedDesignSecGovReport;
  bool _cachedDesignSecGovScanning = false;
  SpecForgeProject? _cachedDesignSecProject;
  String? _cachedDesignSecDomainId;
  UxForgeSpec? _cachedDesignSecUx;
  List<DesignLinkSection>? _cachedDesignSections;

  /// Clôtures en cours de saisie, par projet et feature : on peut corriger une
  /// alerte ou passer à une autre feature sans rien perdre.
  final Map<(String, String), FeatureClosureDraft> _closureDrafts =
      <(String, String), FeatureClosureDraft>{};

  /// Vrai au retour d'une feature livrée : le domaine rouvre leur liste.
  bool _showDeliveredFeatures = false;

  /// État de « Reste à faire », gardé le temps d'aller corriger un constat.
  SpecRemainingWorkDraft _remainingWorkDraft = SpecRemainingWorkDraft();

  SpecForgeProject? _decisionsProject;
  SpecPendingDecisions _decisions = SpecPendingDecisions.none;

  (SpecForgeProject, Object, Object, Object)? _remainingWorkInputs;
  SpecRemainingWork? _remainingWork;

  SpecForgeProject? _progressProject;
  SpecProgressMap? _progressMap;

  /// Accès des extensions à [setState], réservé aux membres de la classe.
  void _update(VoidCallback change) => setState(change);

  @override
  void initState() {
    super.initState();
    widget.controller.isActivePageReadOnlyForRole =
        _isActivePageReadOnlyForRole;
    HardwareKeyboard.instance.addHandler(_handleGlobalKey);
    _gitWorkspacePath = widget.controller.workspaceDirectory.path;
    _listenForGitChanges(widget.controller);
    _gitLifecycleState = WidgetsBinding.instance.lifecycleState;
    _gitLifecycleListener = AppLifecycleListener(
      onStateChange: _onGitLifecycleChanged,
    );
    _scheduleGitCheck(Duration.zero);
  }

  @override
  void didUpdateWidget(covariant SpecForgeShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    final controllerChanged = oldWidget.controller != widget.controller;
    if (controllerChanged) {
      oldWidget.controller.isActivePageReadOnlyForRole = null;
      widget.controller.isActivePageReadOnlyForRole =
          _isActivePageReadOnlyForRole;
      _unlistenForGitChanges(oldWidget.controller);
      _listenForGitChanges(widget.controller);
    }
    if (controllerChanged || oldWidget.gitService != widget.gitService) {
      _resetGitCheck();
    }
  }

  @override
  void dispose() {
    widget.controller.isActivePageReadOnlyForRole = null;
    HardwareKeyboard.instance.removeHandler(_handleGlobalKey);
    _gitLifecycleListener.dispose();
    _gitCheckTimer?.cancel();
    _unlistenForGitChanges(widget.controller);
    _ownedGeminiApiKeyController?.dispose();
    _ownedAiProviderController?.dispose();
    _ownedClaudeApiKeyController?.dispose();
    _ownedOpenAiApiKeyController?.dispose();
    _ownedPrismController?.dispose();
    _ownedRecentPagesController?.dispose();
    _ownedPageVisibilityController?.dispose();
    _ownedMcpServerController?.dispose();
    _ownedWebPreviewServer?.dispose();
    _modelsNavController.dispose();
    _inboundNavController.dispose();
    _outboundNavController.dispose();
    _bffNavController.dispose();
    _systemsServicesNavController.dispose();
    _planHistoryController.dispose();
    _buildNavController.dispose();
    _requestsNavController.dispose();
    super.dispose();
  }

  bool get _gitWindowVisible =>
      _gitLifecycleState == AppLifecycleState.resumed ||
      _gitLifecycleState == AppLifecycleState.inactive;

  void _onGitLifecycleChanged(AppLifecycleState state) {
    final wasVisible = _gitWindowVisible;
    _gitLifecycleState = state;
    if (!_gitWindowVisible) {
      _gitCheckGeneration++;
      _gitCheckQueued = false;
      _gitCheckTimer?.cancel();
      _gitCheckTimer = null;
    } else if (!wasVisible ||
        (state == AppLifecycleState.resumed && !_gitCheckInProgress)) {
      _scheduleGitCheck(Duration.zero);
    }
  }

  void _listenForGitChanges(SpecForgeController controller) {
    controller.closedFeatureRefusals.addListener(_onClosedFeatureRefusal);
    controller.readOnlyPageRefusals.addListener(_onReadOnlyPageRefusal);
    controller.addListener(_onGitWorkspaceChanged);
    controller.isSavingListenable.addListener(_onGitSavingChanged);
  }

  void _unlistenForGitChanges(SpecForgeController controller) {
    controller.closedFeatureRefusals.removeListener(_onClosedFeatureRefusal);
    controller.readOnlyPageRefusals.removeListener(_onReadOnlyPageRefusal);
    controller.removeListener(_onGitWorkspaceChanged);
    controller.isSavingListenable.removeListener(_onGitSavingChanged);
  }

  void _onGitWorkspaceChanged() {
    if (_gitWorkspacePath != widget.controller.workspaceDirectory.path) {
      setState(_resetGitCheck);
    }
  }

  void _resetGitCheck() {
    _gitWorkspacePath = widget.controller.workspaceDirectory.path;
    _gitCheckGeneration++;
    _gitChangesCount = 0;
    _gitAheadCount = 0;
    _gitBehindCount = 0;
    _gitStatusError = null;
    _scheduleGitCheck(Duration.zero);
  }

  void _onGitSavingChanged() => _scheduleGitCheck(_gitSaveDebounce);

  void _scheduleGitCheck(Duration delay) {
    _gitCheckTimer?.cancel();
    _gitCheckTimer = null;
    if (!_gitWindowVisible || widget.controller.isSaving) return;
    if (delay == Duration.zero) {
      _startGitCheck();
    } else {
      _gitCheckTimer = Timer(delay, _startGitCheck);
    }
  }

  void _startGitCheck() {
    _gitCheckTimer = null;
    if (_gitCheckInProgress) {
      _gitCheckQueued = true;
      return;
    }
    unawaited(_refreshGitCount());
  }

  Future<void> _refreshGitCount() async {
    _gitCheckInProgress = true;
    _gitCheckQueued = false;
    final workspace = widget.controller.workspaceDirectory;
    final generation = _gitCheckGeneration;
    bool isCurrent() =>
        mounted &&
        generation == _gitCheckGeneration &&
        workspace.path == widget.controller.workspaceDirectory.path;

    try {
      final counts = await _gitService.countWorkspaceState(workspace);
      if (isCurrent()) {
        _setGitBadge(
          count: counts?.changes ?? 0,
          ahead: counts?.ahead ?? 0,
          behind: counts?.behind ?? 0,
        );
      }
    } on SpecGitException catch (error) {
      if (isCurrent()) _setGitBadge(error: error.message);
    } finally {
      _gitCheckInProgress = false;
      if (mounted && _gitCheckTimer == null) {
        _scheduleGitCheck(_gitCheckQueued ? Duration.zero : _gitPollInterval);
      }
    }
  }

  void _onGitStatusChanged(GitWorkspaceStatus? status) {
    if (_gitWorkspacePath != widget.controller.workspaceDirectory.path) return;
    // L'inspection de Versions remplace un éventuel résultat encore en vol.
    _gitCheckGeneration++;
    _gitCheckQueued = false;
    _scheduleGitCheck(_gitPollInterval);
    switch (status) {
      case GitWorkspaceStatus(
        stateKind: GitRepoStateKind.ready,
        :final changes,
        :final aheadCount,
        :final behindCount,
      ):
        _setGitBadge(
          count: changes.length,
          ahead: aheadCount,
          behind: behindCount,
        );
      case GitWorkspaceStatus(stateKind: GitRepoStateKind.gitNotInstalled):
        _setGitBadge(error: 'Git est indisponible.');
      case null:
        _setGitBadge(error: 'Impossible de vérifier l’état Git.');
      case GitWorkspaceStatus():
        _setGitBadge();
    }
  }

  void _setGitBadge({
    int count = 0,
    int ahead = 0,
    int behind = 0,
    String? error,
  }) {
    if (count == _gitChangesCount &&
        ahead == _gitAheadCount &&
        behind == _gitBehindCount &&
        error == _gitStatusError) {
      return;
    }
    setState(() {
      _gitChangesCount = count;
      _gitAheadCount = ahead;
      _gitBehindCount = behind;
      _gitStatusError = error;
    });
  }

  /// Signale une modification refusée sur une feature close.
  void _onClosedFeatureRefusal() {
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text(
            'Modification non enregistrée : cette feature est close. '
            'Rouvrez-la pour la modifier.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  void _onReadOnlyPageRefusal() {
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text(specForgeRoleReadOnlyLabel),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  /// `Ctrl+K` / `Cmd+K` ouvre la recherche globale du menu, sauf quand
  /// une boîte de dialogue est ouverte (l'éditeur de règle y insère un lien).
  bool _handleGlobalKey(KeyEvent event) {
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.keyK ||
        !mounted) {
      return false;
    }
    final keyboard = HardwareKeyboard.instance;
    final hasPrimaryModifier =
        keyboard.isControlPressed || keyboard.isMetaPressed;
    if (!hasPrimaryModifier ||
        keyboard.isAltPressed ||
        keyboard.isShiftPressed ||
        !(ModalRoute.of(context)?.isCurrent ?? true)) {
      return false;
    }
    _openCommandPalette();
    return true;
  }

  bool _isActivePageReadOnlyForRole() => _isLifecyclePageReadOnlyForRole(
    _resolveLifecycleLocation(widget.controller.project).page?.id,
  );

  void _cycleChatPaneSize() {
    setState(() {
      if (_chatPaneFraction <= 0.0) {
        _chatPaneFraction = 0.50;
      } else if (_chatPaneFraction > 0.32) {
        _chatPaneFraction = 0.30;
      } else {
        _chatPaneFraction = 0.0;
      }
    });
  }

  void _handleWorkspaceChanged() {
    if (!mounted) return;
    setState(() {
      _unpromotedObjectsProjectId = null;
      _promotionObjectFocus = null;
      _designBackStack.clear();
      _initialContextMapStage = null;
      if ((_isWizardSpecLink(_activeSpecLinkId) ||
              _activeSpecLinkId == 'initiatives' ||
              _activeSpecLinkId == 'project_lexicon' ||
              _activeSpecLinkId == 'project_audit' ||
              _activeSpecLinkId == 'si_impact' ||
              _activeSpecLinkId == 'project_changes' ||
              _activeSpecLinkId == 'security_by_design' ||
              _activeSpecLinkId == 'project_documentation' ||
              _activeSpecLinkId == 'feature_closure' ||
              _activeSpecLinkId == 'promote_to_design') &&
          widget.controller.project == null) {
        _activeSpecLinkId = 'projects';
        _wizardOpenedFromInitiatives = false;
        _lexiconReturnSpecLinkId = null;
      }
    });
  }

  Future<void> _openWorkspaceSelector(BuildContext context) async {
    final changed = await SpecWorkspaceSelectorDialog.show(
      context,
      controller: widget.controller,
      pickDirectory: widget.pickDirectory,
      openInFileExplorer: widget.openInFileExplorer,
    );
    if (!changed || !mounted) return;
    _handleWorkspaceChanged();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        widget.controller,
        _effectivePrismController,
        _effectiveRecentPagesController,
        _effectivePageVisibilityController,
        _effectiveMcpServerController,
        _planHistoryController,
        _modelsNavController,
        _inboundNavController,
        _outboundNavController,
        _bffNavController,
        _systemsServicesNavController,
        _buildNavController,
        _requestsNavController,
      ]),
      builder: (context, _) {
        final project = widget.controller.project;
        final prism = _effectivePrismController.value;
        final theme = Theme.of(context);
        final colors = theme.colorScheme;
        final backAction = _resolveBackAction();
        final themeWithSnackBar = theme.snackBarTheme.showCloseIcon == null
            ? theme.copyWith(
                snackBarTheme: theme.snackBarTheme.copyWith(
                  showCloseIcon: true,
                ),
              )
            : theme;
        final effectiveTheme = SpecForgeTooltipTheme.applyToTheme(
          themeWithSnackBar,
        );

        final lifecycle = _resolveLifecycleLocation(project);
        _lifecycleSection = lifecycle.section;
        if (lifecycle.page != null) _showLifecycleRoadmap = false;
        final pageReadOnly = _isActivePageReadOnlyForRole();
        final pagePrism = pageReadOnly
            ? prism.copyWith(interactionMode: SpecForgeInteractionMode.reader)
            : prism;
        final pageContext = lifecycle.page;
        final undoRedoBinding = _resolveAppBarUndoRedo(project, pagePrism);
        final stageAccent = lifecycle.section.accentFor(
          effectiveTheme.brightness,
        );
        final showsFeatureSwitcher =
            project != null && _showsAppBarFeatureSwitcher(prism);

        return SpecAiServiceScope(
          aiService: widget.controller.aiService,
          child: SpecForgePrismScope(
            controller: _effectivePrismController,
            child: SpecForgePageVisibilityScope(
              controller: _effectivePageVisibilityController,
              child: Theme(
                data: effectiveTheme,
                child: SpecForgeGlassBackdrop(
                  accent: stageAccent,
                  child: Scaffold(
                    backgroundColor: Colors.transparent,
                    appBar: AppBar(
                      // Filet de l'étape, visible même menu réduit.
                      shape: stageAccent == null
                          ? null
                          : Border(
                              bottom: BorderSide(color: stageAccent, width: 3),
                            ),
                      toolbarHeight:
                          Theme.of(context).appBarTheme.toolbarHeight ?? 40,
                      automaticallyImplyLeading: false,
                      leadingWidth: backAction == null ? null : 44,
                      leading: backAction != null
                          ? Padding(
                              padding: const EdgeInsets.only(left: 4),
                              child: IconButton(
                                key: const ValueKey('spec-forge-appbar-back-btn'),
                                tooltip: backAction.tooltip,
                                style: IconButton.styleFrom(
                                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                ),
                                visualDensity: VisualDensity.compact,
                                iconSize: 20,
                                icon: const Icon(Icons.arrow_back_rounded),
                                onPressed: backAction.onBack,
                              ),
                            )
                          : null,
                      title: Row(
                        children: [
                          const Icon(Icons.auto_awesome_rounded, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: SpecForgeBreadcrumb(
                              crumbs: _buildLifecycleCrumbs(
                                lifecycle,
                                project,
                                withFeature: !showsFeatureSwitcher,
                              ),
                              selector: showsFeatureSwitcher
                                  ? (context, maxLabelWidth) =>
                                        _buildAppBarFeatureSwitcher(
                                          project,
                                          maxLabelWidth: maxLabelWidth,
                                        )
                                  : null,
                            ),
                          ),
                          ValueListenableBuilder<bool>(
                            valueListenable: widget.controller.isSavingListenable,
                            builder: (_, isSaving, _) => isSaving
                                ? const Padding(
                                    padding: EdgeInsets.only(left: 12),
                                    child: SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    ),
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ),
                      actions: [
                        SpecForgeSearchButton(onPressed: _openCommandPalette),
                        const SizedBox(width: 6),
                        if (_selectedRailIndex == _railSpec &&
                            project != null &&
                            _isWizardSpecLink(_activeSpecLinkId)) ...[
                          if ((_activeSpecLinkId != 'wizard' ||
                                  _isSpecWizardNotionVisible(
                                    SpecWizardNotions.appbarLexicon,
                                    prism,
                                  )) &&
                              (_activeSpecLinkId != 'qa_wizard' ||
                                  _isQaWizardNotionVisible(
                                    QaWizardNotions.appbarLexicon,
                                    prism,
                                  ))) ...[
                            Tooltip(
                              message: 'Ouvrir le référentiel transverse « Lexique du projet / évolution » (sans changer l’étape active)',
                              child: TextButton.icon(
                                key: const ValueKey(
                                  'spec-appbar-project-lexicon-btn',
                                ),
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                ),
                                onPressed: widget.controller.isSending
                                    ? null
                                    : () => _openProjectLexicon(
                                        returnToLinkId: _activeSpecLinkId,
                                      ),
                                icon: const Icon(
                                  Icons.menu_book_outlined,
                                  size: 16,
                                ),
                                label: Text(
                                  'Lexique (${project.lexicon.terms.length})',
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                          ],
                        ],
                        if (_selectedRailIndex == _railDesign) ...[
                          IconButton(
                            key: const ValueKey('design-archimate-help-btn'),
                            tooltip: 'Aide — Correspondance Urbanisme, DDD & ArchiMate 3.2',
                            visualDensity: VisualDensity.compact,
                            iconSize: 20,
                            icon: const Icon(Icons.help_outline_rounded),
                            onPressed: () =>
                                showDesignArchiMateHelpDialog(context),
                          ),
                          const SizedBox(width: 2),
                        ],
                        _buildAssistantButton(lifecycle, prism),
                        if (pageReadOnly && pageContext != null)
                          const Tooltip(
                            message: specForgeRoleReadOnlyLabel,
                            child: Padding(
                              padding: EdgeInsets.symmetric(horizontal: 8),
                              child: Icon(
                                Icons.visibility_outlined,
                                key: ValueKey('spec-forge-page-read-only'),
                                size: 18,
                              ),
                            ),
                          ),
                        _AiSettingsAppBarButton(controller: widget.controller),
                        if (undoRedoBinding != null) ...[
                          const VerticalDivider(
                            width: 12,
                            indent: 10,
                            endIndent: 10,
                          ),
                          IconButton(
                            key: const ValueKey('spec-appbar-undo-btn'),
                            tooltip: undoRedoBinding.undoTooltip,
                            visualDensity: VisualDensity.compact,
                            iconSize: 20,
                            icon: const Icon(Icons.undo_rounded),
                            onPressed:
                                undoRedoBinding.canUndo &&
                                    !widget.controller.isSending
                                ? undoRedoBinding.onUndo
                                : null,
                          ),
                          IconButton(
                            key: const ValueKey('spec-appbar-redo-btn'),
                            tooltip: undoRedoBinding.redoTooltip,
                            visualDensity: VisualDensity.compact,
                            iconSize: 20,
                            icon: const Icon(Icons.redo_rounded),
                            onPressed:
                                undoRedoBinding.canRedo &&
                                    !widget.controller.isSending
                                ? undoRedoBinding.onRedo
                                : null,
                          ),
                        ],
                        const SizedBox(width: 4),
                        SpecForgePrismAppBarButton(
                          // Garde le panneau ouvert quand les actions voisines changent.
                          key: const ValueKey('spec-forge-prism-appbar'),
                          controller: _effectivePrismController,
                          displayOptions: SpecForgeDisplayOptions(
                            uiScaleController: widget.uiScaleController,
                            onConfigurePage:
                                switch (_resolveCurrentPageVisibilityDescriptor()) {
                                  final descriptor? => () => _openPageVisibility(
                                    descriptor,
                                  ),
                                  null => null,
                                },
                          ),
                        ),
                        const SizedBox(width: 2),
                        IconButton(
                          key: const ValueKey('spec-forge-settings-btn'),
                          tooltip: 'Paramètres',
                          visualDensity: VisualDensity.compact,
                          iconSize: 20,
                          icon: const Icon(Icons.settings_outlined),
                          onPressed: () => SpecForgeSettingsDialog.show(
                            context,
                            settingsListenable: widget.themeSettings,
                            defaultSeedColor: widget.defaultSeedColor,
                            onThemeSettingsChanged: widget.onThemeSettingsChanged,
                            geminiApiKeyController:
                                _effectiveGeminiApiKeyController,
                            workspaceController: widget.controller,
                            pickDirectory: widget.pickDirectory,
                            openInFileExplorer: widget.openInFileExplorer,
                            onWorkspaceChanged: _handleWorkspaceChanged,
                            aiProviderController: _effectiveAiProviderController,
                            claudeApiKeyController:
                                _effectiveClaudeApiKeyController,
                            openAiApiKeyController:
                                _effectiveOpenAiApiKeyController,
                            onAiProviderChanged: widget.controller.setAiProvider,
                            pageVisibilityDescriptor:
                                _resolveCurrentPageVisibilityDescriptor(),
                            pageVisibilityController:
                                _effectivePageVisibilityController,
                            prismController: _effectivePrismController,
                            claudeCliClient: widget.claudeCliClient,
                            openAiClient: widget.openAiClient,
                          ),
                        ),
                        const SizedBox(width: 4),
                      ],
                    ),
                    body: Row(
                      children: [
                        _buildLifecycleMenu(lifecycle, project, prism.role),
                        const VerticalDivider(width: 1, thickness: 1),
                        Expanded(
                          child: _withStorageFailureBanner(
                            SpecForgePrismScope.override(
                              prism: pagePrism,
                              child:
                                  lifecycle.showSection &&
                                      lifecycle.section ==
                                          SpecForgeNavSection.home
                                  ? _buildLifecycleHome(project)
                                  : lifecycle.showSection
                                  ? _buildLifecycleSection(
                                      context,
                                      lifecycle.section,
                                      project,
                                    )
                                  : _showLandingPage
                                  ? SuperSpecForgeLandingView(
                                      key: const ValueKey(
                                        'spec-forge-landing-view',
                                      ),
                                      hasActiveProject: project != null,
                                      onStartProject: () => setState(() {
                                        _showLandingPage = false;
                                        _selectedRailIndex = _railSpec;
                                        _activeSpecLinkId = project != null
                                            ? 'wizard'
                                            : 'projects';
                                        _wizardOpenedFromInitiatives = false;
                                        _lexiconReturnSpecLinkId = null;
                                      }),
                                      onOpenReverseEngineering: () =>
                                          setState(() {
                                            _showLandingPage = false;
                                            _selectedRailIndex = _railSpec;
                                            _activeSpecLinkId = 'reverse_spec';
                                            _wizardOpenedFromInitiatives = false;
                                            _lexiconReturnSpecLinkId = null;
                                          }),
                                      onOpenExecutiveOnePager:
                                          _openExecutiveOnePagerCallback(context),
                                      onOpenMarketingPlaybook:
                                          _openMarketingPlaybookCallback(context),
                                      onOpenSolutionDestination:
                                          _openSolutionDestination,
                                      onBack: () => setState(
                                        () => _showLandingPage = false,
                                      ),
                                    )
                                  : switch (_selectedRailIndex) {
                                      _railSpec => _withClosedFeatureBanner(
                                        context,
                                        project,
                                        pagePrism,
                                        _buildSpecContent(
                                          context,
                                          project,
                                          colors,
                                        ),
                                      ),
                                      _railDesign => _buildDesignContent(context),
                                      _railBuild => _buildBuildContent(context),
                                      _railRun => _buildRunContent(context),
                                      _railMcp => McpServerView(
                                        controller: widget.controller,
                                        mcpController:
                                            _effectiveMcpServerController,
                                      ),
                                      _railGit => GitWorkspaceView(
                                        key: ObjectKey(widget.controller.store),
                                        controller: widget.controller,
                                        gitService: _gitService,
                                        onStatusChanged: _onGitStatusChanged,
                                      ),
                                      _ => _buildGlobalQuestionPane(),
                                    },
                            ),
                          ),
                        ),
                        if (_isAssistantOpen &&
                            lifecycle.page?.area != SpecForgeNavArea.question &&
                            !_hasPageChat(lifecycle, prism)) ...[
                          const VerticalDivider(width: 1, thickness: 1),
                          SizedBox(
                            key: const ValueKey('spec-forge-assistant-panel'),
                            width: (MediaQuery.sizeOf(context).width * 0.4).clamp(
                              280,
                              420,
                            ),
                            child: _buildGlobalQuestionPane(),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
