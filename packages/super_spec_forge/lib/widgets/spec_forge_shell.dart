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
import '../services/ai_provider_settings_controller.dart';
import '../services/cost_project_aggregator.dart';
import '../services/gemini_fallback_api_key_controller.dart';
import '../services/glossary_governance_analyzer.dart';
import '../services/spec_design_promoter.dart';
import '../services/spec_forge_controller.dart';
import '../services/spec_forge_menu_mode_controller.dart';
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
import 'ui_scale_viewport.dart';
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

/// Position courante dans le nouveau menu ; `showSection` indique qu'aucune page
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
    this.menuModeController,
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

  /// Contrôleur optionnel du menu affiché (menu historique par défaut).
  final SpecForgeMenuModeController? menuModeController;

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
  SpecForgeMenuModeController? _ownedMenuModeController;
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

  SpecForgeMenuModeController get _effectiveMenuModeController =>
      widget.menuModeController ??
      (_ownedMenuModeController ??= SpecForgeMenuModeController(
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
  static const int _railSpec = 0;
  static const int _railDesign = 1;
  static const int _railBuild = 2;
  static const int _railTest = 3;
  static const int _railRun = 4;
  static const int _railMcp = 5;
  static const int _railGit = 6;
  static const int _railQuestion = 7;

  double _chatPaneFraction = 0.50;
  double _chatDragOffset = SpecSplitHandle.width / 2;
  int _selectedRailIndex = _railSpec;
  bool _showLandingPage = false;

  /// Rubrique du nouveau menu affichée lorsqu'aucune page n'est ouverte.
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
  // l'ouverture de l'onglet Design du NavigationRail instantanée (Isolate sur gros projets).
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

  ({GlossaryGovernanceReport? report, bool isScanning})
  _resolveDesignGovernanceReport({
    required GlossaryGovernanceCatalog glossaryGovernance,
    required SpecForgeProject? activeProject,
    required DomainCatalog domainCatalog,
    required BusinessObjectModelPreferences modelPreferences,
  }) {
    final needsScan =
        glossaryGovernance.rules.isNotEmpty ||
        glossaryGovernance.policy.syncWithModelDictionary;
    if (!needsScan) {
      return (report: null, isScanning: false);
    }

    if (identical(_cachedDesignGovCatalog, glossaryGovernance) &&
        identical(_cachedDesignGovProject, activeProject) &&
        identical(_cachedDesignGovDomains, domainCatalog) &&
        identical(_cachedDesignGovPrefs, modelPreferences)) {
      return (report: _designGovReport, isScanning: _scanningDesignGov);
    }

    _cachedDesignGovCatalog = glossaryGovernance;
    _cachedDesignGovProject = activeProject;
    _cachedDesignGovDomains = domainCatalog;
    _cachedDesignGovPrefs = modelPreferences;

    final featureCount = activeProject?.totalFeatureCount ?? 0;
    final contractsCount = domainCatalog.domains.fold<int>(
      0,
      (sum, d) =>
          sum +
          (d.contracts?.groups.fold<int>(0, (s, g) => s + g.children.length) ??
              0),
    );
    final isLarge =
        featureCount >= GlossaryGovernanceAnalyzer.isolateFeatureThreshold ||
        contractsCount >= 30;

    if (!isLarge) {
      _designGovGeneration++;
      _scanningDesignGov = false;
      _designGovReport = GlossaryGovernanceAnalyzer.scanWorkspace(
        catalog: glossaryGovernance,
        projects: <SpecForgeProject>[?activeProject],
        domainCatalog: domainCatalog,
        modelPreferences: modelPreferences,
      );
      return (report: _designGovReport, isScanning: false);
    }

    final gen = ++_designGovGeneration;
    _designGovReport = null;
    _scanningDesignGov = true;
    unawaited(
      GlossaryGovernanceAnalyzer.scanWorkspaceAsync(
        catalog: glossaryGovernance,
        projects: <SpecForgeProject>[?activeProject],
        domainCatalog: domainCatalog,
        modelPreferences: modelPreferences,
      ).then((report) {
        if (!mounted || gen != _designGovGeneration) return;
        setState(() {
          _designGovReport = report;
          _scanningDesignGov = false;
        });
      }),
    );
    return (report: null, isScanning: true);
  }

  List<DesignLinkSection> _resolveDesignLinkSections(
    SpecForgeProject? activeProject,
  ) {
    final domainCatalog = widget.controller.domainCatalog;
    final adrCatalog = widget.controller.adrCatalog;
    final glossaryGovernance = widget.controller.glossaryGovernance;
    final modelPreferences = widget.controller.modelPreferences;
    final activeDesignDomainId = widget.controller.activeDesignDomainId;
    final uxSpec = activeProject?.uxSpec;

    final govState = _resolveDesignGovernanceReport(
      glossaryGovernance: glossaryGovernance,
      activeProject: activeProject,
      domainCatalog: domainCatalog,
      modelPreferences: modelPreferences,
    );

    if (_cachedDesignSections != null &&
        identical(_cachedDesignSecDomains, domainCatalog) &&
        identical(_cachedDesignSecAdrs, adrCatalog) &&
        identical(_cachedDesignSecGov, glossaryGovernance) &&
        identical(_cachedDesignSecPrefs, modelPreferences) &&
        identical(_cachedDesignSecGovReport, govState.report) &&
        _cachedDesignSecGovScanning == govState.isScanning &&
        identical(_cachedDesignSecProject, activeProject) &&
        _cachedDesignSecDomainId == activeDesignDomainId &&
        identical(_cachedDesignSecUx, uxSpec)) {
      return _cachedDesignSections!;
    }

    _cachedDesignSecDomains = domainCatalog;
    _cachedDesignSecAdrs = adrCatalog;
    _cachedDesignSecGov = glossaryGovernance;
    _cachedDesignSecPrefs = modelPreferences;
    _cachedDesignSecGovReport = govState.report;
    _cachedDesignSecGovScanning = govState.isScanning;
    _cachedDesignSecProject = activeProject;
    _cachedDesignSecDomainId = activeDesignDomainId;
    _cachedDesignSecUx = uxSpec;
    _cachedDesignSections = DesignLinksView.buildDefaultSections(
      domainCatalog: domainCatalog,
      adrCatalog: adrCatalog,
      glossaryGovernance: glossaryGovernance,
      modelPreferences: modelPreferences,
      glossaryGovernanceReport: govState.report,
      isGlossaryGovernanceScanning: govState.isScanning,
      activeProject: activeProject,
      activeDesignDomainId: activeDesignDomainId,
      uxSpec: uxSpec,
      onDomainSelected: (domain) =>
          widget.controller.setActiveDesignDomainId(domain.id),
    );
    return _cachedDesignSections!;
  }

  @override
  void initState() {
    super.initState();
    widget.controller.isActivePageReadOnlyForRole = _isActivePageReadOnlyForRole;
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
      widget.controller.isActivePageReadOnlyForRole = _isActivePageReadOnlyForRole;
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
    _ownedMenuModeController?.dispose();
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

  void _selectRail(int index) {
    if (index == _railBuild &&
        _selectedRailIndex == _railBuild &&
        _activeBuildLinkId == 'agentic_prompts' &&
        _buildNavController.level > 0) {
      _buildNavController.goBack();
      return;
    }
    if (((index == _railBuild &&
                _selectedRailIndex == _railBuild &&
                _activeBuildLinkId == 'build_backlog') ||
            (index == _railRun &&
                _selectedRailIndex == _railRun &&
                _activeRunLinkId == 'run_requests')) &&
        _requestsNavController.level > 0) {
      _requestsNavController.goBack();
      return;
    }
    setState(() {
      _showLandingPage = false;
      if (index == _railSpec && _selectedRailIndex == _railSpec) {
        _activeSpecLinkId = null;
        _wizardOpenedFromInitiatives = false;
        _lexiconReturnSpecLinkId = null;
        _specBackStack.clear();
      }
      if (index == _railDesign && _selectedRailIndex == _railDesign) {
        _activeDesignLinkId = null;
        _designBackStack.clear();
        _initialContextMapStage = null;
      }
      if (index == _railBuild && _selectedRailIndex == _railBuild) {
        _activeBuildLinkId = null;
        _buildNavController.reset();
        _requestsNavController.reset();
      }
      if (index == _railRun && _selectedRailIndex == _railRun) {
        _activeRunLinkId = null;
        _requestsNavController.reset();
      }
      if (index != _selectedRailIndex || index == _railDesign) {
        _designDetail = null;
        _initialServiceId = null;
        _initialDesignSearchQuery = null;
        _initialDesignProtocolFilter = null;
        _modelsNavController.reset();
        _inboundNavController.reset();
        _outboundNavController.reset();
        _bffNavController.reset();
        _systemsServicesNavController.reset();
      }
      if (index != _railBuild) {
        _buildNavController.reset();
      }
      if (index != _railBuild && index != _railRun) {
        _requestsNavController.reset();
      }
      _selectedRailIndex = index;
    });
  }

  String _designBackTooltipFor(
    String designLinkId, {
    ContextMapWizardStage? contextMapStage,
  }) {
    if (designLinkId == 'context_map' && contextMapStage != null) {
      return 'Retour à Urbanisation & Context Map (${contextMapStage.shortLabel})';
    }
    final label = DesignLinksView.defaultSections
        .expand((section) => section.items)
        .where((item) => item.id == designLinkId)
        .map((item) => item.label)
        .firstOrNull;
    return label == null ? 'Retour' : 'Retour à $label';
  }

  void _pushCurrentDesignBackTarget({bool showEntryUsages = false}) {
    final currentLinkId = _activeDesignLinkId;
    if (currentLinkId == null) return;
    if (_designBackStack.length >= 20) {
      _designBackStack.removeAt(0);
    }
    ContextMapWizardStage? contextMapStage;
    String? domainId = _designDetail?.domainId ?? _initialModelsDomainId;
    String? serviceId;
    if (currentLinkId == 'context_map') {
      final snap = widget.controller.contextMapFocusSnapshot;
      contextMapStage = ContextMapWizardStage.values
          .where((s) => s.name == snap.stageName)
          .firstOrNull;
      domainId = snap.focusedDomainId;
    } else if (currentLinkId == 'systems_services') {
      domainId =
          _designDetail?.domainId ??
          widget.controller.activeDesignDomainId ??
          _initialModelsDomainId;
      if (_systemsServicesNavController.level >= 1) {
        serviceId = _systemsServicesNavController.openServiceId;
      }
    }
    _designBackStack.add(
      _DesignBackNavigationEntry(
        designLinkId: currentLinkId,
        tooltip: _designBackTooltipFor(
          currentLinkId,
          contextMapStage: contextMapStage,
        ),
        domainId: domainId,
        adrId: currentLinkId == 'architecture_decisions' ? _initialAdrId : null,
        serviceId: serviceId,
        contextMapStage: contextMapStage,
        entryId: currentLinkId == 'models_contracts'
            ? _designDetail?.entryId
            : null,
        showEntryUsages: showEntryUsages,
      ),
    );
  }

  void _popDesignBackTarget() {
    if (_designBackStack.isEmpty) {
      _selectDesignPage(null);
      return;
    }
    final entry = _designBackStack.removeLast();
    setState(() {
      _activeDesignLinkId = entry.designLinkId;
      _initialModelsDomainId = entry.domainId;
      _initialAdrId = entry.adrId;
      _initialPlanBoundedContextId = null;
      _initialServiceId = entry.serviceId;
      _initialFrontScreenId = null;
      _initialDesignSearchQuery = null;
      _initialDesignProtocolFilter = null;
      _initialContextMapStage = entry.contextMapStage;
      _initialModelsEntryId = entry.entryId;
      _initialModelsShowUsages = entry.showEntryUsages;
      _initialValueObject = null;
      final domainId = entry.domainId;
      _designDetail = entry.entryId == null || domainId == null
          ? null
          : (
              workspace: widget.controller.store,
              domainId: domainId,
              entryId: entry.entryId,
            );
      _modelsNavController.reset();
      _inboundNavController.reset();
      _outboundNavController.reset();
      _systemsServicesNavController.reset();
    });
  }

  void _selectDesignPage(
    String? id, {
    String? initialDomainId,
    String? initialAdrId,
    String? initialServiceId,
    String? initialFrontScreenId,
    String? initialBoundedContextId,
    String? initialSearchQuery,
    String? initialProtocolFilter,
    ContextMapWizardStage? initialContextMapStage,
    bool pushCurrentToBackStack = false,
    bool returnToEntryUsages = false,
    ResolvedValueObject? initialValueObject,
  }) => setState(() {
    if (pushCurrentToBackStack && id != null && _activeDesignLinkId != null) {
      _pushCurrentDesignBackTarget(showEntryUsages: returnToEntryUsages);
    } else {
      _designBackStack.clear();
      _bffNavController.reset();
    }
    _activeDesignLinkId = id;
    _showDeliveredFeatures = false;
    _initialModelsDomainId = initialDomainId;
    _initialModelsEntryId = null;
    _initialModelsShowUsages = false;
    _initialValueObject = initialValueObject;
    _initialAdrId = initialAdrId;
    _initialPlanBoundedContextId = initialBoundedContextId;
    _initialServiceId = initialServiceId;
    _initialFrontScreenId = initialFrontScreenId;
    _initialDesignSearchQuery = initialSearchQuery;
    _initialDesignProtocolFilter = initialProtocolFilter;
    _initialContextMapStage = initialContextMapStage;
    _designDetail = null;
    _modelsNavController.reset();
    _inboundNavController.reset();
    _outboundNavController.reset();
    _systemsServicesNavController.reset();
  });

  Future<void> _jumpToCapabilityBusinessRule(
    CapabilityBusinessRuleJumpTarget target,
  ) async {
    final projectId = target.projectId?.trim();
    if (projectId != null && projectId.isNotEmpty) {
      if (widget.controller.project?.id != projectId) {
        await widget.controller.openProject(projectId);
        if (!mounted) return;
      }
      final featureId = target.featureId?.trim();
      if (featureId != null &&
          featureId.isNotEmpty &&
          widget.controller.project?.activeFeatureId != featureId) {
        await widget.controller.selectActiveFeature(featureId);
        if (!mounted) return;
      }
      widget.controller.focusBusinessRule(target.ruleId);
      widget.controller.triggerFocusHighlight('rule:${target.ruleId}');
      setState(() {
        _selectedRailIndex = 0;
        _activeSpecLinkId = 'wizard';
        _activeDesignLinkId = null;
        _designDetail = null;
        _designBackStack.clear();
        _initialContextMapStage = null;
      });
      await widget.controller.goToStage(SpecForgeStage.businessRules);
      return;
    }

    final designDomainId = target.designDomainId?.trim();
    if (designDomainId != null && designDomainId.isNotEmpty) {
      _selectDesignPage(
        'models_contracts',
        initialDomainId: designDomainId,
        pushCurrentToBackStack: true,
      );
    }
  }

  void _selectDesignDetail(String? domainId, String? entryId) => setState(() {
    _designDetail = domainId == null
        ? null
        : (
            workspace: widget.controller.store,
            domainId: domainId,
            entryId: entryId,
          );
  });

  static bool _isWizardSpecLink(String? id) =>
      id == 'wizard' ||
      id == 'ux_wizard' ||
      id == 'qa_wizard' ||
      id == 'cost_wizard';

  void _openProjectLexicon({String? returnToLinkId}) => setState(() {
    _lexiconReturnSpecLinkId = returnToLinkId;
    _activeSpecLinkId = 'project_lexicon';
  });

  void _pushCurrentSpecBackTarget({required String tooltip}) {
    final currentLinkId = _activeSpecLinkId;
    final project = widget.controller.project;
    if (currentLinkId == null || project == null) return;
    if (_specBackStack.length >= 20) {
      _specBackStack.removeAt(0);
    }
    _specBackStack.add(
      _SpecBackNavigationEntry(
        specLinkId: currentLinkId,
        tooltip: tooltip,
        uxStage: currentLinkId == 'ux_wizard'
            ? project.uxSpec.currentStage
            : null,
        qaStage: currentLinkId == 'qa_wizard'
            ? project.qaSpec.currentStage
            : null,
        focusedJourneyId: widget.controller.focusedJourneyId,
        focusedRouteId: widget.controller.focusedRouteId,
        focusedScreenId: widget.controller.focusedScreenId,
        focusedDocumentId: widget.controller.focusedDocumentId,
        focusedScreenZone: widget.controller.focusedScreenZone,
        focusedScreenTabIndex: widget.controller.focusedScreenTabIndex,
      ),
    );
  }

  void _popSpecBackTarget() {
    if (_specBackStack.isEmpty) return;
    final entry = _specBackStack.removeLast();
    if (entry.designDomainId case final domainId?) {
      _selectDesignPage('domain_management', initialDomainId: domainId);
      setState(() {
        _selectedRailIndex = _railDesign;
        _showDeliveredFeatures = true;
      });
      return;
    }
    if (entry.specLinkId == 'ux_wizard') {
      widget.controller.focusUxItem(
        journeyId: entry.focusedJourneyId,
        routeId: entry.focusedRouteId,
        screenId: entry.focusedScreenId,
        documentId: entry.focusedDocumentId,
        zone: entry.focusedScreenZone,
      );
      if (entry.focusedScreenTabIndex != null) {
        widget.controller.setFocusedScreenTabIndex(
          entry.focusedScreenTabIndex!,
          notify: true,
        );
      }
      if (entry.uxStage != null) {
        widget.controller.goToUxStage(
          entry.uxStage!,
          navigationOnly: _isLifecyclePageReadOnlyForRole('ux_wizard'),
        );
      }
    } else if (entry.specLinkId == 'qa_wizard' && entry.qaStage != null) {
      widget.controller.goToQaStage(entry.qaStage!);
    }
    setState(() {
      _activeSpecLinkId = entry.specLinkId;
      _lexiconReturnSpecLinkId = null;
    });
  }

  void _jumpToSpecStageWithReturn(
    SpecForgeStage targetStage, {
    String? objectId,
    required String returnTooltip,
  }) {
    _pushCurrentSpecBackTarget(tooltip: returnTooltip);
    if (objectId != null && objectId.isNotEmpty) {
      widget.controller.focusBusinessObject(objectId);
    }
    widget.controller.goToStage(targetStage);
    setState(() => _activeSpecLinkId = 'wizard');
  }

  /// Pages Spec qui n'ont pas de contenu tant qu'aucun projet n'est ouvert.
  static const Set<String> _projectOnlySpecLinks = <String>{
    'remaining_work',
    'initiatives',
    'project_lexicon',
    'project_documentation',
    'feature_closure',
    'wizard',
    'ux_wizard',
    'qa_wizard',
    'project_audit',
    'si_impact',
    'security_by_design',
    'cost_wizard',
    'promote_to_design',
  };

  String? get _activeLinkId => switch (_selectedRailIndex) {
    _railSpec => _activeSpecLinkId,
    _railDesign => _activeDesignLinkId,
    _railBuild => _activeBuildLinkId,
    _railRun => _activeRunLinkId,
    _railMcp => 'mcp_server',
    _railGit => 'git_workspace',
    _railQuestion => 'global_question',
    _ => null,
  };

  void _setActiveLinkId(int rail, String? id) {
    switch (rail) {
      case _railSpec:
        _activeSpecLinkId = id;
      case _railDesign:
        _activeDesignLinkId = id;
      case _railBuild:
        _activeBuildLinkId = id;
      case _railRun:
        _activeRunLinkId = id;
    }
  }

  /// Situe la page affichée dans le nouveau menu. L'état de navigation reste
  /// celui du menu historique : basculer de l'un à l'autre conserve la page.
  _LifecycleLocation _resolveLifecycleLocation(SpecForgeProject? project) {
    final linkId = _showLandingPage ? 'landing' : _activeLinkId;
    final hasNoContent =
        linkId == null ||
        (project == null &&
            _selectedRailIndex == _railSpec &&
            _projectOnlySpecLinks.contains(linkId));
    final located = hasNoContent ? null : SpecForgeNavSection.locate(linkId);
    return (
      section:
          located?.section ??
          _lifecycleSection ??
          switch (_selectedRailIndex) {
            _railDesign => SpecForgeNavSection.design,
            _railBuild => SpecForgeNavSection.build,
            _railTest => SpecForgeNavSection.specify,
            _railRun => SpecForgeNavSection.operations,
            _ => SpecForgeNavSection.home,
          },
      page: located?.page,
      showSection: hasNoContent,
    );
  }

  void _resetLifecycleSubNavigation() {
    _showLandingPage = false;
    _wizardOpenedFromInitiatives = false;
    _lexiconReturnSpecLinkId = null;
    _specBackStack.clear();
    _designBackStack.clear();
    _initialContextMapStage = null;
    _designDetail = null;
    _modelsNavController.reset();
    _inboundNavController.reset();
    _outboundNavController.reset();
    _bffNavController.reset();
    _systemsServicesNavController.reset();
    _buildNavController.reset();
    _requestsNavController.reset();
  }

  void _openLifecycleSection(
    SpecForgeNavSection section, {
    bool roadmap = false,
  }) => setState(() {
    _resetLifecycleSubNavigation();
    _lifecycleSection = section;
    _showLifecycleRoadmap = roadmap;
    _selectedRailIndex = switch (section) {
      SpecForgeNavSection.design ||
      SpecForgeNavSection.architecture => _railDesign,
      SpecForgeNavSection.build => _railBuild,
      SpecForgeNavSection.operations => _railRun,
      _ => _railSpec,
    };
    _setActiveLinkId(_selectedRailIndex, null);
  });

  void _openLifecyclePage(SpecForgeNavPage page) {
    void openRail(int rail) {
      setState(() {
        _resetLifecycleSubNavigation();
        _selectedRailIndex = rail;
      });
      _effectiveMenuModeController.recordPage(page.id);
    }

    switch (page.area) {
      case SpecForgeNavArea.mcp:
        openRail(_railMcp);
      case SpecForgeNavArea.git:
        openRail(_railGit);
      case SpecForgeNavArea.question:
        openRail(_railQuestion);
      case SpecForgeNavArea.landing:
        setState(() => _showLandingPage = true);
      case SpecForgeNavArea.help:
        _openHelp(page.id);
      case SpecForgeNavArea.remainingWork:
        _openRemainingWork();
      case SpecForgeNavArea.roadmap:
        _openLifecycleSection(SpecForgeNavSection.tools, roadmap: true);
      case SpecForgeNavArea.spec:
        final view = _buildSpecLinksView(context, widget.controller.project);
        _openLifecycleCard(
          _railSpec,
          page.id,
          view.buildSections(),
          view.onLinkTap,
        );
      case SpecForgeNavArea.design:
        final view = _buildDesignLinksView(context);
        _openLifecycleCard(_railDesign, page.id, view.sections, view.onLinkTap);
      case SpecForgeNavArea.build:
        final view = _buildBuildLinksView(context);
        _openLifecycleCard(
          _railBuild,
          page.id,
          view.buildSections(),
          view.onLinkTap,
        );
      case SpecForgeNavArea.run:
        final view = _buildRunLinksView(context);
        _openLifecycleCard(
          _railRun,
          page.id,
          view.buildSections(),
          view.onLinkTap,
        );
    }
  }

  /// Ouvre une carte par le même callback que le menu historique, afin d'en
  /// conserver les contrôles (projet ouvert, objets métiers présents, etc.).
  void _openLifecycleCard(
    int rail,
    String id,
    List<DesignLinkSection> sections,
    ValueChanged<DesignLinkItem>? onLinkTap,
  ) {
    String? readLink() => switch (rail) {
      _railSpec => _activeSpecLinkId,
      _railDesign => _activeDesignLinkId,
      _railBuild => _activeBuildLinkId,
      _ => _activeRunLinkId,
    };
    final previous = readLink();
    if (!_showLandingPage && _selectedRailIndex == rail && previous == id) {
      return;
    }
    final item = sections
        .expand((section) => section.items)
        .where((item) => item.id == id)
        .firstOrNull;
    if (item == null || onLinkTap == null) return;
    _setActiveLinkId(rail, null);
    onLinkTap(item);
    final opened = readLink() == id;
    setState(() {
      if (opened) {
        _resetLifecycleSubNavigation();
        _selectedRailIndex = rail;
      } else {
        // Refusée ou action sans page : l'écran courant ne change pas.
        _setActiveLinkId(rail, previous);
      }
    });
    if (opened) _effectiveMenuModeController.recordPage(id);
  }

  /// Clôtures en cours de saisie, par projet et feature : on peut corriger une
  /// alerte ou passer à une autre feature sans rien perdre.
  final Map<(String, String), FeatureClosureDraft> _closureDrafts =
      <(String, String), FeatureClosureDraft>{};

  /// Pages dont le contenu appartient à la feature active.
  static const Set<String> _featureSpecLinks = <String>{
    'wizard',
    'ux_wizard',
    'qa_wizard',
    'cost_wizard',
    'user_story_wizard',
    'promote_to_design',
  };

  /// Signale au-dessus de [content] les fichiers illisibles du workspace.
  Widget _withStorageFailureBanner(Widget content) {
    final controller = widget.controller;
    final failures = controller.storageLoadFailures;
    return Column(
      children: [
        if (failures.isNotEmpty)
          StorageLoadFailureBanner(
            failures: failures,
            onReload: controller.isSending || controller.isSaving
                ? null
                : () => unawaited(controller.reloadWorkspace()),
          ),
        Expanded(key: const ValueKey('spec-forge-page'), child: content),
      ],
    );
  }

  /// Signale au-dessus de [content] que la feature active est close.
  Widget _withClosedFeatureBanner(
    BuildContext context,
    SpecForgeProject? project,
    SpecForgePrism prism,
    Widget content,
  ) {
    final feature = project?.activeFeature;
    if (feature == null ||
        !feature.status.isClosed ||
        !_featureSpecLinks.contains(_activeSpecLinkId)) {
      return content;
    }
    // Dispatcher un objet ou écrire des user stories ne modifie pas la feature.
    // Le lexique et les coûts de tout le projet ne lui appartiennent pas.
    final isLocked = switch (_activeSpecLinkId) {
      'wizard' => project!.currentStage != SpecForgeStage.lexicon,
      'ux_wizard' || 'qa_wizard' => true,
      'cost_wizard' =>
        widget.controller.effectiveCostScopeMode ==
            CostWorkspaceScopeMode.activeFeature,
      _ => false,
    };
    return Column(
      children: [
        ClosedFeatureBanner(
          feature: feature,
          isReadOnly: isLocked,
          onOpenRecord: () {
            _pushCurrentSpecBackTarget(tooltip: 'Retour à la page précédente');
            setState(() => _activeSpecLinkId = 'feature_closure');
          },
          onReopen: prism.canEdit && !widget.controller.isSending
              ? () => unawaited(
                  confirmReopenFeature(context, widget.controller, feature),
                )
              : null,
        ),
        Expanded(
          child: isLocked ? ReadOnlyPrismScope(child: content) : content,
        ),
      ],
    );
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

  /// Vrai au retour d'une feature livrée : le domaine rouvre leur liste.
  bool _showDeliveredFeatures = false;

  /// Ouvre la page [pageId] de la feature désignée par [origin], en changeant
  /// de projet si besoin. Le bouton Retour ramène au domaine [domainId].
  Future<void> _openDeliveredFeature(
    String domainId,
    SnapshotOrigin origin,
    String pageId,
  ) async {
    final controller = widget.controller;
    if (controller.isSending) return;
    if (controller.project?.id != origin.projectId) {
      await controller.openProject(origin.projectId);
    }
    if (!mounted) return;
    final project = controller.project;
    if (project?.id != origin.projectId ||
        project?.featureById(origin.featureId) == null) {
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Cette feature n’existe plus dans son projet.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      return;
    }
    if (project!.activeFeatureId != origin.featureId) {
      await controller.selectActiveFeature(origin.featureId);
    }
    if (!mounted) return;
    if (pageId == 'ux_wizard') {
      controller.setUxScopeMode(UxWorkspaceScopeMode.activeFeature);
    }
    setState(() {
      _resetLifecycleSubNavigation();
      _selectedRailIndex = _railSpec;
      _activeSpecLinkId = pageId;
      _specBackStack.add(
        _SpecBackNavigationEntry(
          specLinkId: pageId,
          tooltip: 'Retour au domaine',
          designDomainId: domainId,
        ),
      );
    });
  }

  /// Ouvre la page où corriger [alert] : l'objet à dispatcher, ou le domaine.
  void _fixClosureAlert(ClosureAcceptedAlert alert) {
    final project = widget.controller.project;
    if (project == null) return;
    switch (alert.kind) {
      case ClosureAlertKind.notPromoted || ClosureAlertKind.specDrift:
        _pushCurrentSpecBackTarget(tooltip: 'Retour à la clôture');
        setState(() {
          _unpromotedObjectsProjectId = null;
          _promotionObjectFocus = (
            projectId: project.id,
            featureId: project.activeFeatureId,
            objectId: alert.artifactId,
          );
          _activeSpecLinkId = 'promote_to_design';
        });
      case ClosureAlertKind.undeliveredInDomain ||
          ClosureAlertKind.sharedContract:
        unawaited(
          _handleProjectAuditJump(
            targetWizard: 'design',
            targetDomainId: alert.domainId,
          ),
        );
    }
  }

  /// Feature filtrée à l'ouverture de « Reste à faire ».
  String? _remainingWorkFeatureId;

  void _openRemainingWork({String? featureId}) {
    if (widget.controller.project == null) {
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Ouvrez ou créez d’abord un projet'),
            behavior: SnackBarBehavior.floating,
            duration: Duration(seconds: 2),
          ),
        );
      return;
    }
    setState(() {
      _resetLifecycleSubNavigation();
      _selectedRailIndex = _railSpec;
      _activeSpecLinkId = 'remaining_work';
      _remainingWorkFeatureId = featureId;
    });
    _effectiveMenuModeController.recordPage('remaining_work');
  }

  void _openHelp(String id) {
    switch (id) {
      case 'help_notions':
        unawaited(
          showSpecForgeNotionsHelpDialog(
            context,
            onOpenDestination: _openSolutionDestination,
          ),
        );
      case 'archimate_help':
        unawaited(showDesignArchiMateHelpDialog(context));
      case 'help_context_map':
        unawaited(showContextMapNotionsHelpDialog(context));
      case 'help_bdd_tdd':
        unawaited(showQaBddTddPhilosophyHelpDialog(context));
      case 'help_costs':
        unawaited(showCostCalculationHelpDialog(context));
      case 'one_pager':
        _openExecutiveOnePagerCallback(context)();
      case 'marketing_playbook':
        _openMarketingPlaybookCallback(context)();
    }
  }

  SpecForgeProject? _decisionsProject;
  SpecPendingDecisions _decisions = SpecPendingDecisions.none;

  /// Décisions en attente de [project], relues seulement s'il change.
  SpecPendingDecisions _pendingDecisionsOf(SpecForgeProject project) {
    if (!identical(_decisionsProject, project)) {
      _decisionsProject = project;
      _decisions = SpecPendingDecisions.of(project);
    }
    return _decisions;
  }

  (SpecForgeProject, Object, Object, Object)? _remainingWorkInputs;
  SpecRemainingWork? _remainingWork;

  /// Reste à faire de [project]. L'audit complet étant coûteux, il n'est
  /// relancé que si l'une de ses entrées change.
  SpecRemainingWork _remainingWorkOf(SpecForgeProject project) {
    final controller = widget.controller;
    final inputs = (
      project,
      controller.companyGlossary as Object,
      controller.modelPreferences as Object,
      controller.domainCatalog as Object,
    );
    final previous = _remainingWorkInputs;
    final cached = _remainingWork;
    if (cached != null &&
        previous != null &&
        identical(previous.$1, inputs.$1) &&
        identical(previous.$2, inputs.$2) &&
        identical(previous.$3, inputs.$3) &&
        identical(previous.$4, inputs.$4)) {
      return cached;
    }
    _remainingWorkInputs = inputs;
    return _remainingWork = SpecRemainingWork.from(
      project,
      controller.computeProjectAuditReport()?.findings ?? const [],
      decisions: _pendingDecisionsOf(project),
    );
  }

  Widget _buildRemainingWork(SpecForgeProject project) {
    final controller = widget.controller;
    final canEdit =
        _effectivePrismController.value.canEdit && !controller.isSending;
    return SpecRemainingWorkView(
      key: ValueKey('remaining-work-${project.id}'),
      project: project,
      work: _remainingWorkOf(project),
      initialFeatureId: _remainingWorkFeatureId,
      onOpenFinding: (finding) => unawaited(
        _handleProjectAuditJump(
          featureId: finding.featureId,
          targetWizard: finding.targetWizard,
          targetStageName: finding.targetStageName,
          targetDomainId: finding.targetDomainId,
        ),
      ),
      onAnswer: canEdit
          ? (question, answer) =>
                unawaited(controller.answerPendingQuestion(question, answer))
          : null,
      onDecideImpact: canEdit
          ? (impact, {required accepted}) => unawaited(
              controller.decidePendingImpact(impact, accepted: accepted),
            )
          : null,
      onSetScreensScope: canEdit
          ? (scope) => unawaited(controller.setProjectScreensScope(scope))
          : null,
      onIgnore: canEdit
          ? (findings) => unawaited(
              controller.acknowledgeProjectAuditFindings([
                for (final finding in findings) finding.id,
              ]),
            )
          : null,
    );
  }

  SpecForgeProject? _progressProject;
  SpecProgressMap? _progressMap;

  /// Avancement de [project], relu seulement quand le projet change.
  SpecProgressMap _progressMapOf(SpecForgeProject project) {
    final cached = _progressMap;
    if (cached != null && identical(_progressProject, project)) return cached;
    _progressProject = project;
    return _progressMap = SpecProgressMap.of(project);
  }

  SpecForgeJourney _readJourney(SpecForgeProject project) {
    final controller = widget.controller;
    return SpecForgeJourney(
      project,
      pendingDecisions: _pendingDecisionsOf(project),
      promotedFeatureIds: <String>{
        for (final domain in controller.domainCatalog.domains)
          if (domain.contracts case final contracts?)
            for (final MapEntry(:key, :value) in contracts.details.entries)
              if (value.specOrigin case final origin?
                  when origin.projectId == project.id &&
                      // Les métadonnées d'un contrat supprimé sont conservées.
                      contracts.entryById(key) != null)
                origin.featureId,
      },
      hasBuildRequests: controller
          .backlogRegistryFor(RequestsBacklogScope.build)
          .activeBacklogs
          .any(
            (backlog) => controller
                .catalogForBacklog(RequestsBacklogScope.build, backlog.id)
                .requests
                .any((request) => request.links.projectId == project.id),
          ),
      builtFeatureIds: SpecForgeJourney.builtFeaturesOf(project.id, [
        // Un backlog terminé peut avoir été archivé : il compte aussi.
        for (final backlog in controller.backlogsFor(
          RequestsBacklogScope.build,
        ))
          ...controller
              .catalogForBacklog(RequestsBacklogScope.build, backlog.id)
              .requests,
      ]),
    );
  }

  /// Ouvre l'étape d'une feature depuis la carte d'avancement, ou ses décisions
  /// lorsqu'elle en attend.
  Future<void> _openProgressCell(
    SpecFeatureSpec feature,
    SpecProgressCell cell,
  ) async {
    if (cell.state == SpecProgressState.decision) {
      _openRemainingWork(featureId: feature.id);
      return;
    }
    final controller = widget.controller;
    await controller.selectActiveFeature(feature.id);
    if (!mounted || controller.project?.activeFeatureId != feature.id) return;
    // L'étape change aussitôt : la page n'attend pas son enregistrement.
    if (cell.step.stage case final stage?) {
      unawaited(controller.goToStage(stage));
    }
    _openLifecyclePage(SpecForgeNavSection.locate(cell.step.pageId)!.page);
  }

  Widget _buildProgressMap(SpecForgeProject project) {
    final controller = widget.controller;
    final isBusy = controller.isSending;
    return SpecProgressMapView(
      key: ValueKey('spec-progress-${project.id}'),
      map: _progressMapOf(project),
      activeFeatureId: project.activeFeatureId,
      pendingDecisionsCount: _pendingDecisionsOf(project).all.length,
      onSelectFeature: isBusy
          ? null
          : (feature) => unawaited(controller.selectActiveFeature(feature.id)),
      onOpenCell: isBusy
          ? null
          : (feature, cell) => unawaited(_openProgressCell(feature, cell)),
    );
  }

  Future<void> _openNextAction(SpecForgeNextAction action) async {
    if (action.featureId case final featureId?) {
      // L'accueil propose alors la prochaine action de cette feature.
      await widget.controller.selectActiveFeature(featureId);
      return;
    }
    final stage = action.stage;
    if (stage != null) {
      await widget.controller.goToStage(stage);
      if (!mounted) return;
    }
    _openLifecyclePage(SpecForgeNavSection.locate(action.pageId)!.page);
  }

  Widget _buildLifecycleHome(SpecForgeProject? project) => SpecForgeHomeView(
    journey: project == null ? null : _readJourney(project),
    featureSelector: project == null ? null : _buildFeatureSelector(project),
    recentProjects: widget.controller.recentProjects,
    recentPages: <SpecForgeNavPage>[
      for (final id in _effectiveMenuModeController.recentPageIds)
        ?SpecForgeNavSection.locate(id)?.page,
    ],
    onOpenPage: _openLifecyclePage,
    onOpenSection: _openLifecycleSection,
    onOpenNextAction: (action) => unawaited(_openNextAction(action)),
    onOpenProject: (summary) =>
        unawaited(widget.controller.openProject(summary.id)),
    onHandoff: project == null || widget.controller.isSending
        ? null
        : (step) => unawaited(
            widget.controller.updateFeatureMetadata(
              featureId: project.activeFeatureId,
              handoff: SpecFeatureHandoff(
                step: step,
                updatedAt: DateTime.now().toUtc(),
              ),
            ),
          ),
    onSelectRole: _effectivePrismController.setRole,
  );

  /// `Ctrl+K` / `Cmd+K` ouvre la recherche globale du nouveau menu, sauf quand
  /// une boîte de dialogue est ouverte (l'éditeur de règle y insère un lien).
  bool _handleGlobalKey(KeyEvent event) {
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.keyK ||
        !mounted ||
        !_effectiveMenuModeController.value.isLifecycle) {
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

  void _openCommandPalette() => unawaited(
    showSpecForgeCommandPalette(
      context,
      commands: _buildCommands(),
      searchContent: (query) => widget.controller.hybridSearchWorkspace(
        HybridSearchQuery(query: query, limit: 12, minScore: 18),
      ),
      commandForHit: _commandForHit,
    ),
  );

  List<DesignLinkSection> _buildLegacySections(
    BuildContext context,
  ) => <DesignLinkSection>[
    ..._buildSpecLinksView(context, widget.controller.project).buildSections(),
    ..._buildDesignLinksView(context).sections,
    ..._buildBuildLinksView(context).buildSections(),
    ..._buildTestContent(context).buildSections(),
    ..._buildRunLinksView(context).buildSections(),
  ];

  static final _legacyPageRoles = <String, Set<SpecForgeRole>>{
    for (final section in <DesignLinkSection>[
      ...const SpecLinksView().buildSections(),
      ...DesignLinksView.buildDefaultSections(),
      ...const BuildLinksView().buildSections(),
      ...const TestLinksView().buildSections(),
      ...const RunLinksView().buildSections(),
    ])
      for (final item in section.items) item.id: section.rolesFor(item),
  };

  bool _isPageReadOnlyForRole(String? pageId, SpecForgeRole role) {
    final roles = _legacyPageRoles[pageId];
    return roles != null && roles.isNotEmpty && !roles.contains(role);
  }

  Set<String> _readOnlyPages(SpecForgeNavSection section, SpecForgeRole role) => {
    for (final page in section.pages)
      if (_isPageReadOnlyForRole(page.id, role)) page.id,
  };

  bool _isLifecyclePageReadOnlyForRole(String? pageId) =>
      _effectiveMenuModeController.value.isLifecycle &&
      _isPageReadOnlyForRole(pageId, _effectivePrismController.value.role);

  bool _isActivePageReadOnlyForRole() =>
      _isLifecyclePageReadOnlyForRole(
        _resolveLifecycleLocation(widget.controller.project).page?.id,
      );

  List<SpecForgeCommand> _buildCommands() {
    final project = widget.controller.project;
    final legacyLabels = <String, String>{
      for (final section in _buildLegacySections(context))
        for (final item in section.items) item.id: item.label,
    };
    SpecForgeCommand stage(
      String pageId,
      String name,
      String title,
      IconData icon,
      Future<void> Function() goToStage,
    ) {
      final located = SpecForgeNavSection.locate(pageId)!;
      return SpecForgeCommand(
        id: 'stage-$pageId-$name',
        label: title,
        detail: '${located.section.label} › ${located.page.label}',
        kind: 'Étape',
        icon: icon,
        onSelected: () async {
          await goToStage();
          if (mounted) _openLifecyclePage(located.page);
        },
      );
    }

    return <SpecForgeCommand>[
      for (final section in SpecForgeNavSection.values) ...[
        SpecForgeCommand(
          id: 'section-${section.name}',
          label: section.label,
          detail: section.question,
          kind: 'Rubrique',
          icon: section.icon,
          onSelected: () => _openLifecycleSection(section),
        ),
        for (final page in section.pages)
          SpecForgeCommand(
            id: 'page-${page.id}',
            label: page.label,
            detail: <String>[
              section.label,
              if (legacyLabels[page.id] case final legacy?
                  when legacy != page.label)
                'anciennement « $legacy »',
            ].join(' · '),
            keywords: '${page.expertTerm ?? ''} ${page.description ?? ''}',
            kind: 'Page',
            icon: section.icon,
            onSelected: () => _openLifecyclePage(page),
          ),
      ],
      if (project != null) ...[
        for (final item in SpecForgeStage.values)
          if (project.isStageEnabled(item))
            stage(
              'wizard',
              item.name,
              item.title,
              item.icon,
              () => widget.controller.goToStage(item),
            ),
        for (final item in UxForgeStage.values)
          stage(
            'ux_wizard',
            item.name,
            item.title,
            item.icon,
            () => widget.controller.goToUxStage(
              item,
              navigationOnly: _isLifecyclePageReadOnlyForRole('ux_wizard'),
            ),
          ),
        for (final item in QaForgeStage.values)
          stage(
            'qa_wizard',
            item.name,
            item.title,
            item.icon,
            () async => widget.controller.goToQaStage(item),
          ),
        for (final item in CostForgeStage.values)
          stage(
            'cost_wizard',
            item.name,
            item.title,
            item.icon,
            () => widget.controller.goToCostStage(
              item,
              navigationOnly: _isLifecyclePageReadOnlyForRole('cost_wizard'),
            ),
          ),
      ],
    ];
  }

  SpecForgeCommand? _commandForHit(HybridSearchHit hit) {
    final code = hit.code.trim();
    final title = hit.title.trim();
    if (title.isEmpty && code.isEmpty) return null;
    return SpecForgeCommand(
      id: 'hit-${hit.docId}',
      label: code.isEmpty || title.startsWith(code) ? title : '$code · $title',
      detail: <String>[
        hit.projectName,
        hit.featureName,
        hit.domainName,
      ].where((part) => part.trim().isNotEmpty).join(' › '),
      kind: hit.entityKind.label,
      icon: Icons.find_in_page_outlined,
      onSelected: () => unawaited(_openSearchHit(hit)),
    );
  }

  /// Ouvre un contenu trouvé, dans son projet et sa feature d'origine.
  Future<void> _openSearchHit(HybridSearchHit hit) async {
    final controller = widget.controller;
    if (hit.projectId.isNotEmpty && controller.project?.id != hit.projectId) {
      await controller.openProject(hit.projectId);
      if (!mounted || controller.project?.id != hit.projectId) return;
    }
    if (hit.projectId.isNotEmpty &&
        hit.featureId.isNotEmpty &&
        controller.project?.featureById(hit.featureId) != null) {
      await controller.selectActiveFeature(hit.featureId);
      if (!mounted) return;
      if (controller.project?.activeFeatureId != hit.featureId) {
        // Le changement de feature est suspendu pendant une réponse de l'IA.
        ScaffoldMessenger.maybeOf(context)
          ?..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text(
                'Une réponse de l’IA est en cours : réessayez une fois qu’elle est terminée.',
              ),
              behavior: SnackBarBehavior.floating,
            ),
          );
        return;
      }
    }

    void open(String pageId) =>
        _openLifecyclePage(SpecForgeNavSection.locate(pageId)!.page);
    Future<void> openStage(SpecForgeStage stage) async {
      await controller.goToStage(stage);
      if (mounted) open('wizard');
    }

    void openDesign(String pageId, {String? adrId, String? serviceId}) {
      setState(() {
        _resetLifecycleSubNavigation();
        _selectedRailIndex = _railDesign;
      });
      _selectDesignPage(
        pageId,
        initialDomainId: hit.domainId.isEmpty ? null : hit.domainId,
        initialAdrId: adrId,
        initialServiceId: serviceId,
      );
    }

    switch (hit.entityKind) {
      case HybridEntityKind.projectMeta ||
          HybridEntityKind.initiative ||
          HybridEntityKind.briefChunk:
        open('initiatives');
      case HybridEntityKind.vision:
        await openStage(SpecForgeStage.vision);
      case HybridEntityKind.lexiconTerm:
        open('project_lexicon');
      case HybridEntityKind.requirement:
        await openStage(SpecForgeStage.specifications);
      case HybridEntityKind.eventStorming:
        await openStage(SpecForgeStage.eventStorming);
      case HybridEntityKind.impactFinding:
        await openStage(SpecForgeStage.impactAnalysis);
      case HybridEntityKind.businessObject:
        controller.focusBusinessObject(hit.entityId);
        await openStage(SpecForgeStage.businessObjects);
      case HybridEntityKind.exampleMapping:
        controller.focusExampleStory(hit.entityId);
        await openStage(SpecForgeStage.exampleMapping);
      case HybridEntityKind.businessRule:
        controller.focusBusinessRule(hit.entityId);
        controller.triggerFocusHighlight('rule:${hit.entityId}');
        await openStage(SpecForgeStage.businessRules);
      case HybridEntityKind.uxJourney:
        await controller.goToUxStage(
          UxForgeStage.userJourneys,
          navigationOnly: _isLifecyclePageReadOnlyForRole('ux_wizard'),
        );
        controller.focusUxItem(journeyId: hit.entityId);
        if (mounted) open('ux_wizard');
      case HybridEntityKind.uxScreen:
        await controller.goToUxStage(
          UxForgeStage.screenBlueprints,
          navigationOnly: _isLifecyclePageReadOnlyForRole('ux_wizard'),
        );
        controller.focusUxItem(screenId: hit.entityId);
        if (mounted) open('ux_wizard');
      case HybridEntityKind.qaFixture:
        await controller.goToQaStage(QaForgeStage.testFixtures);
        controller.focusQaItem(fixtureId: hit.entityId);
        if (mounted) open('qa_wizard');
      case HybridEntityKind.qaFeature:
        await controller.goToQaStage(QaForgeStage.gherkinFeatures);
        controller.focusQaItem(featureId: hit.entityId);
        if (mounted) open('qa_wizard');
      case HybridEntityKind.qaTddSuite:
        await controller.goToQaStage(QaForgeStage.tddSuites);
        controller.focusQaItem(tddSuiteId: hit.entityId);
        if (mounted) open('qa_wizard');
      case HybridEntityKind.costItem:
        open('cost_wizard');
      case HybridEntityKind.domain:
        openDesign('domain_management');
      case HybridEntityKind.service:
        openDesign('systems_services', serviceId: hit.entityId);
      case HybridEntityKind.capability:
        openDesign('systems_services');
      case HybridEntityKind.designContract:
        openDesign('models_contracts');
      case HybridEntityKind.valueObject:
        openDesign('value_objects');
      case HybridEntityKind.adr:
        openDesign('architecture_decisions', adrId: hit.entityId);
      case HybridEntityKind.glossaryTerm:
        open('company_glossary');
      case HybridEntityKind.runRequest:
        open('run_requests');
      case HybridEntityKind.runRecurringTask:
        open('run_recurring_tasks');
    }
  }

  GlobalQuestionChatPane _buildGlobalQuestionPane() => GlobalQuestionChatPane(
    controller: widget.controller,
    onNavigateToSpec: () => setState(() {
      _selectedRailIndex = _railSpec;
      _activeSpecLinkId = widget.controller.project != null ? 'wizard' : null;
    }),
    pickAttachments: widget.pickAttachments,
    pasteAttachments: widget.pasteAttachments,
    hasClipboardMedia: widget.hasClipboardMedia,
    pasteClipboardMedia: widget.pasteClipboardMedia,
    markdownViewerSurfaceBuilder: widget.markdownViewerSurfaceBuilder,
    markdownBrowserLauncher: widget.markdownBrowserLauncher,
  );

  /// Vrai si la page affichée a un chat propre, non masqué par sa visibilité.
  bool _hasPageChat(_LifecycleLocation location, SpecForgePrism prism) {
    final id = location.page?.id;
    if (!SpecForgeNavSection.pagesWithChat.contains(id)) return false;
    final descriptor = _resolveCurrentPageVisibilityDescriptor();
    final notionId = switch (id) {
      'wizard' => SpecWizardNotions.aiChatPane,
      'qa_wizard' => QaWizardNotions.aiChatPane,
      'initiatives' => InitiativesPageNotions.aiChatPane,
      'context_map' => ContextMapWizardNotions.aiChatPane,
      _ => null,
    };
    return descriptor == null ||
        notionId == null ||
        _effectivePageVisibilityController.isVisible(
          descriptor,
          notionId,
          prism,
        );
  }

  /// Bouton Assistant : chat de la page s'il existe, sinon questions
  /// transverses à droite. Les historiques restent distincts.
  Widget _buildAssistantButton(
    _LifecycleLocation location,
    SpecForgePrism prism,
  ) {
    final hasPageChat = _hasPageChat(location, prism);
    final isQuestionPage = location.page?.area == SpecForgeNavArea.question;
    final isOpen =
        isQuestionPage || (hasPageChat ? prism.showAiChat : _isAssistantOpen);
    final label = isQuestionPage
        ? 'Assistant'
        : isOpen
        ? 'Masquer l’assistant'
        : 'Afficher l’assistant';
    final onPressed = isQuestionPage
        ? null
        : () {
            if (hasPageChat) {
              _effectivePrismController.setShowAiChat(!prism.showAiChat);
            } else {
              setState(() => _isAssistantOpen = !_isAssistantOpen);
            }
          };
    return IconButton.filledTonal(
      key: const ValueKey('spec-forge-assistant-btn'),
      tooltip: label,
      isSelected: isOpen,
      visualDensity: VisualDensity.compact,
      iconSize: 20,
      icon: const Icon(Icons.forum_outlined),
      selectedIcon: const Icon(Icons.forum_rounded),
      onPressed: onPressed,
    );
  }

  void _openPageVisibility(SpecForgePageVisibilityDescriptor descriptor) =>
      unawaited(
        showDialog<void>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Visibilité de la page'),
            content: SizedBox(
              width: 640,
              height: 560,
              child: SingleChildScrollView(
                child: SpecForgePageVisibilityTab(
                  descriptor: descriptor,
                  visibilityController: _effectivePageVisibilityController,
                  prismController: _effectivePrismController,
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Fermer'),
              ),
            ],
          ),
        ),
      );

  Widget _buildLifecycleMenu(
    _LifecycleLocation location,
    SpecForgeProject? project,
    SpecForgeRole role,
  ) => SpecForgeLifecycleMenu(
    activeSection: location.section,
    activePageId:
        location.page?.id ?? (_showLifecycleRoadmap ? 'roadmap' : null),
    onOpenSection: _openLifecycleSection,
    onOpenPage: _openLifecyclePage,
    readOnlyPageIds: _readOnlyPages(location.section, role),
    project: project,
    gitChangesCount: _gitChangesCount,
    gitAheadCount: _gitAheadCount,
    gitBehindCount: _gitBehindCount,
    gitStatusError: _gitStatusError,
    pendingDecisionsCount: project == null
        ? 0
        : _pendingDecisionsOf(project).all.length,
    journey: project == null ? null : _readJourney(project),
    progressMap: project == null ? null : _progressMapOf(project),
    isMcpRunning: _effectiveMcpServerController.isRunning,
  );

  /// Sélecteur de la feature active, partagé par l'accueil et « Spécifier ».
  Widget _buildFeatureSelector(SpecForgeProject project) => SizedBox(
    width: 380,
    child: SpecForgeFeatureSelector(
      project: project,
      onSelected: widget.controller.isSending
          ? null
          : (feature) =>
                unawaited(widget.controller.selectActiveFeature(feature.id)),
      onManage: () =>
          _openLifecyclePage(SpecForgeNavSection.locate('initiatives')!.page),
    ),
  );

  /// Feature active de « Spécifier », seule rubrique dont toutes les pages en
  /// dépendent, et métier qui a la main dessus.
  Widget _buildFeatureHeader(SpecForgeProject project) => Wrap(
    spacing: 8,
    runSpacing: 4,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      _buildFeatureSelector(project),
      TextButton(
        key: const ValueKey('nav-handoff'),
        onPressed: () => _openLifecycleSection(SpecForgeNavSection.home),
        child: Text(switch (project.activeFeature.handoff.step) {
          SpecFeatureHandoffStep.taken => 'Prise en charge par le Dev',
          final step => 'La main est ${step.recipient}',
        }),
      ),
    ],
  );

  Widget _buildLifecycleSection(
    BuildContext context,
    SpecForgeNavSection section,
    SpecForgeProject? project,
  ) => ListenableBuilder(
    listenable: _effectiveWebPreviewServer,
    builder: (context, _) => SpecForgeLifecycleSectionView(
      section: section,
      showRoadmap: _showLifecycleRoadmap,
      sources: _buildLegacySections(context),
      onOpenPage: _openLifecyclePage,
      readOnlyPageIds: _readOnlyPages(
        section, _effectivePrismController.value.role,
      ),
      headerTrailing: project != null && section == SpecForgeNavSection.specify
          ? _buildFeatureHeader(project)
          : null,
      progress: project != null && section == SpecForgeNavSection.specify
          ? _buildProgressMap(project)
          : null,
      remainingWorkSummary: project == null
          ? null
          : switch (_pendingDecisionsOf(project).all.length) {
              0 => 'Aucune décision en attente',
              1 => '1 décision à prendre',
              final count => '$count décisions à prendre',
            },
      quote: switch (section) {
        SpecForgeNavSection.frame => const DesignQuoteBanner(
          quoteText: SpecLinksView.quoteText,
          quoteAuthor: SpecLinksView.quoteAuthor,
          illustrationSvg: SpecLinksView.quoteIllustrationSvg,
        ),
        SpecForgeNavSection.design => const DesignQuoteBanner(
          quoteText: DesignLinksView.quoteText,
          quoteAuthor: DesignLinksView.quoteAuthor,
          illustrationSvg: DesignLinksView.quoteIllustrationSvg,
        ),
        SpecForgeNavSection.build => const DesignQuoteBanner(
          quoteText: BuildLinksView.quoteText,
          quoteAuthor: BuildLinksView.quoteAuthor,
          illustrationSvg: BuildLinksView.quoteIllustrationSvg,
        ),
        SpecForgeNavSection.evaluate => const DesignQuoteBanner(
          quoteText: TestLinksView.quoteText,
          quoteAuthor: TestLinksView.quoteAuthor,
          illustrationSvg: TestLinksView.quoteIllustrationSvg,
        ),
        SpecForgeNavSection.operations => const DesignQuoteBanner(
          quoteText: RunLinksView.quoteText,
          quoteAuthor: RunLinksView.quoteAuthor,
          illustrationSvg: RunLinksView.quoteIllustrationSvg,
        ),
        _ => null,
      },
    ),
  );

  bool _showsAppBarFeatureSwitcher(SpecForgePrism prism) =>
      !_showLandingPage &&
      _selectedRailIndex == _railSpec &&
      (_isWizardSpecLink(_activeSpecLinkId) ||
          _activeSpecLinkId == 'promote_to_design' ||
          _activeSpecLinkId == 'feature_closure') &&
      (_activeSpecLinkId != 'wizard' ||
          _isSpecWizardNotionVisible(
            SpecWizardNotions.appbarFeatureSwitcher,
            prism,
          )) &&
      (_activeSpecLinkId != 'qa_wizard' ||
          _isQaWizardNotionVisible(QaWizardNotions.appbarFeatureSwitcher, prism));

  /// Sélecteur de feature active des ateliers ; [maxLabelWidth] (fil d'Ariane)
  /// affiche le libellé complet de la feature si la place le permet.
  Widget _buildAppBarFeatureSwitcher(
    SpecForgeProject project, {
    double? maxLabelWidth,
  }) {
    final isCost = _activeSpecLinkId == 'cost_wizard';
    final isPromotion = _activeSpecLinkId == 'promote_to_design';
    final scopedCount = isCost
        ? CostProjectAggregator.scopedFeatures(project).length
        : 0;
    return _ActiveFeatureAppBarMenu(
      project: project,
      disabled:
          widget.controller.isSending ||
          (isPromotion && _pendingBusinessObjectPromotions > 0),
      maxLabelWidth: maxLabelWidth,
      isWholeProjectSelected: isPromotion
          ? _unpromotedObjectsProjectId == project.id
          : isCost &&
                widget.controller.effectiveCostScopeMode ==
                    CostWorkspaceScopeMode.wholeProject,
      wholeProjectOptionLabel: isPromotion
          ? UnpromotedBusinessObjectsView.label
          : isCost &&
                (project.totalFeatureCount > 1 || project.hasProjectCostContent)
          ? 'Tout le projet ($scopedCount FEAT — objets mutualisés)'
          : null,
      wholeProjectPillLabel: isPromotion
          ? 'Non dispatchés'
          : 'Projet ($scopedCount)',
      wholeProjectTooltipLabel: isPromotion
          ? UnpromotedBusinessObjectsView.label
          : null,
      onSelectWholeProject: switch (_activeSpecLinkId) {
        'promote_to_design' => () => setState(() {
          _unpromotedObjectsProjectId = project.id;
          _promotionObjectFocus = null;
        }),
        'cost_wizard' => () => widget.controller.setCostScopeMode(
          CostWorkspaceScopeMode.wholeProject,
        ),
        _ => null,
      },
      onManagePortfolio: () => setState(() {
        _activeSpecLinkId = 'initiatives';
        _wizardOpenedFromInitiatives = false;
        _lexiconReturnSpecLinkId = null;
      }),
      onSelectFeature: (featureId) async {
        if (isPromotion) {
          setState(() {
            _unpromotedObjectsProjectId = null;
            _promotionObjectFocus = null;
          });
        }
        if (_activeSpecLinkId == 'cost_wizard') {
          widget.controller.setCostScopeMode(
            CostWorkspaceScopeMode.activeFeature,
          );
        }
        await widget.controller.selectActiveFeature(featureId);
      },
    );
  }

  List<SpecForgeCrumb> _buildLifecycleCrumbs(
    _LifecycleLocation location,
    SpecForgeProject? project, {
    bool withFeature = true,
  }) {
    final section = location.section;
    final page = location.page;
    final isProjectScope = section.scope == SpecForgeNavScope.project;
    // Le détail ouvert (modèle, ticket…) reprend celui du titre historique.
    final detail = switch (page?.area) {
      SpecForgeNavArea.design ||
      SpecForgeNavArea.build ||
      SpecForgeNavArea.run => _appBarTitle(project).split(' › ').skip(2),
      _ => switch (page?.id) {
        'wizard' => <String>[?project?.currentStage.title],
        'ux_wizard' => <String>[?project?.uxSpec.currentStage.title],
        'qa_wizard' => <String>[?project?.qaSpec.currentStage.title],
        'cost_wizard' => <String>[?project?.costSpec.currentStage.title],
        _ => const <String>[],
      },
    };
    return <SpecForgeCrumb>[
      if (!isProjectScope)
        (label: section.scope.label, onTap: null, section: null)
      else
        (
          label: project?.name ?? section.scope.label,
          onTap: () => _openLifecycleSection(SpecForgeNavSection.home),
          section: null,
        ),
      // « Reste à faire » couvre tout le projet, pas la feature active.
      if (withFeature &&
          section == SpecForgeNavSection.specify &&
          page?.area != SpecForgeNavArea.remainingWork &&
          project != null)
        (
          label: project.activeFeature.displayLabel,
          onTap: null,
          section: null,
        ),
      (
        label: section.label,
        onTap: page == null && !_showLifecycleRoadmap
            ? null
            : () => _openLifecycleSection(section),
        section: section,
      ),
      if (_showLifecycleRoadmap && page == null)
        (label: 'Feuille de route', onTap: null, section: null),
      if (page != null) (label: page.label, onTap: null, section: null),
      for (final label in detail)
        (label: label, onTap: null, section: null),
    ];
  }

  void _openSolutionDestination(SpecForgeSolutionDestination destination) {
    final hasProject = widget.controller.project != null;
    setState(() {
      _showLandingPage = false;
      _wizardOpenedFromInitiatives = false;
      _lexiconReturnSpecLinkId = null;
      _specBackStack.clear();
      _designBackStack.clear();
      _initialContextMapStage = null;
      _designDetail = null;
      _modelsNavController.reset();
      _inboundNavController.reset();
      _outboundNavController.reset();
      _bffNavController.reset();
      _systemsServicesNavController.reset();
      _buildNavController.reset();
      _requestsNavController.reset();

      void goSpec(String? linkId, {bool requiresProject = false}) {
        _selectedRailIndex = _railSpec;
        _activeSpecLinkId = (requiresProject && !hasProject)
            ? 'projects'
            : linkId;
      }

      void goDesign(String? linkId) {
        _selectedRailIndex = _railDesign;
        _activeDesignLinkId = linkId;
      }

      void goBuild(String? linkId) {
        _selectedRailIndex = _railBuild;
        _activeBuildLinkId = linkId;
      }

      void goRun(String? linkId) {
        _selectedRailIndex = _railRun;
        _activeRunLinkId = linkId;
      }

      switch (destination) {
        case SpecForgeSolutionDestination.specProjects:
          goSpec('projects');
        case SpecForgeSolutionDestination.specInitiatives:
          goSpec('initiatives', requiresProject: true);
        case SpecForgeSolutionDestination.specWizard:
          goSpec('wizard', requiresProject: true);
        case SpecForgeSolutionDestination.specReverseSpec:
          goSpec('reverse_spec');
        case SpecForgeSolutionDestination.specCompanyGlossary:
          goSpec('company_glossary');
        case SpecForgeSolutionDestination.specModelingDictionary:
          goDesign('modeling_dictionary');
        case SpecForgeSolutionDestination.specEnterpriseRates:
          goSpec('enterprise_rates');
        case SpecForgeSolutionDestination.specUxWizard:
          goSpec('ux_wizard', requiresProject: true);
        case SpecForgeSolutionDestination.specQaWizard:
          goSpec('qa_wizard', requiresProject: true);
        case SpecForgeSolutionDestination.specProjectAudit:
          goSpec('project_audit', requiresProject: true);
        case SpecForgeSolutionDestination.specCostWizard:
          goSpec('cost_wizard', requiresProject: true);
        case SpecForgeSolutionDestination.specUserStoryWizard:
          goSpec('user_story_wizard', requiresProject: true);
        case SpecForgeSolutionDestination.specPromoteToDesign:
          goSpec('promote_to_design', requiresProject: true);
        case SpecForgeSolutionDestination.designModelsContracts:
          goDesign('models_contracts');
        case SpecForgeSolutionDestination.designGlossaryGovernance:
          goDesign('glossary_governance');
        case SpecForgeSolutionDestination.designUsecaseOrchestration:
          goDesign('usecase_orchestration');
        case SpecForgeSolutionDestination.designInboundEntryPoints:
          goDesign('inbound_entry_points');
        case SpecForgeSolutionDestination.designContextMap:
          goDesign('context_map');
        case SpecForgeSolutionDestination.designArchitecturePlan:
          goDesign('architecture_plan');
        case SpecForgeSolutionDestination.designFrontDesignSystem:
          goDesign('front_design_system');
        case SpecForgeSolutionDestination.designFrontPresentation:
          goDesign('front_presentation');
        case SpecForgeSolutionDestination.designAdr:
          goDesign('architecture_decisions');
        case SpecForgeSolutionDestination.designOpenSpec:
          goDesign('openspec');
        case SpecForgeSolutionDestination.buildBacklog:
          goBuild('build_backlog');
        case SpecForgeSolutionDestination.buildTechStacks:
          goBuild('tech_stacks');
        case SpecForgeSolutionDestination.buildAgenticPrompts:
          goBuild('agentic_prompts');
        case SpecForgeSolutionDestination.buildFrontNoCode:
          goBuild('front_nocode');
        case SpecForgeSolutionDestination.runRequests:
          goRun('run_requests');
        case SpecForgeSolutionDestination.runRecurringTasks:
          goRun('run_recurring_tasks');
        case SpecForgeSolutionDestination.specProjectSearch:
          goSpec('project_search');
        case SpecForgeSolutionDestination.specRemainingWork:
          _remainingWorkFeatureId = null;
          goSpec('remaining_work', requiresProject: true);
        case SpecForgeSolutionDestination.specSiImpact:
          goSpec('si_impact', requiresProject: true);
        case SpecForgeSolutionDestination.designReverseBackend:
          goDesign('reverse_design_backend_api');
        case SpecForgeSolutionDestination.mcpServer:
          _selectedRailIndex = _railMcp;
        case SpecForgeSolutionDestination.gitWorkspace:
          _selectedRailIndex = _railGit;
        case SpecForgeSolutionDestination.globalQuestion:
          _selectedRailIndex = _railQuestion;
      }
    });
  }

  Future<void> _openMarketingDocument(
    BuildContext context, {
    required String fileName,
    required String title,
    required String filenameStem,
  }) async {
    try {
      final markdown = await loadMarketingMarkdownDocument(fileName);
      if (!context.mounted) return;
      await showSpecMarkdownViewerDialog(
        context,
        markdown: markdown,
        title: title,
        filenameStem: filenameStem,
        openInBrowser: widget.markdownBrowserLauncher,
        surfaceBuilder: widget.markdownViewerSurfaceBuilder,
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Impossible d’ouvrir $fileName : $error'),
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
  }

  VoidCallback _openExecutiveOnePagerCallback(BuildContext context) =>
      () => _openMarketingDocument(
        context,
        fileName: 'EXECUTIVE_ONE_PAGER.md',
        title: 'SpecForge · Plaquette Exécutive (One-Pager)',
        filenameStem: 'spec_forge_executive_one_pager',
      );

  VoidCallback _openMarketingPlaybookCallback(BuildContext context) =>
      () => _openMarketingDocument(
        context,
        fileName: 'MARKETING_PLAYBOOK.md',
        title: 'SpecForge · Dossier Marketing & Sales Playbook',
        filenameStem: 'spec_forge_marketing_playbook',
      );

  ({
    String tooltip,
    VoidCallback onBack,
    String menuTooltip,
    VoidCallback onMainMenu,
  })?
  _resolveBackAction() {
    if (_showLandingPage) {
      return (
        tooltip: 'Retour',
        onBack: () => setState(() => _showLandingPage = false),
        menuTooltip: 'Menu principal',
        onMainMenu: () => setState(() => _showLandingPage = false),
      );
    }
    switch (_selectedRailIndex) {
      case 0:
        if (_activeSpecLinkId == null) return null;
        void goToSpecMenu() => setState(() {
          _activeSpecLinkId = null;
          _wizardOpenedFromInitiatives = false;
          _lexiconReturnSpecLinkId = null;
          _specBackStack.clear();
        });
        if (_activeSpecLinkId == 'project_lexicon' &&
            _lexiconReturnSpecLinkId != null &&
            widget.controller.project != null) {
          final target = _lexiconReturnSpecLinkId!;
          final backTooltip = switch (target) {
            'initiatives' => 'Retour aux Initiatives & Features',
            'wizard' => 'Retour au Wizard de spécification',
            'ux_wizard' => 'Retour au Wizard UX & Parcours',
            'qa_wizard' => 'Retour au Wizard BDD / Gherkin & TDD',
            'project_audit' => 'Retour à la Revue & Audit projet / évolution',
            'si_impact' => 'Retour à l’Impact sur le SI',
            'cost_wizard' => 'Retour à l’Estimation de coût IT',
            _ => 'Retour',
          };
          return (
            tooltip: backTooltip,
            onBack: () => setState(() {
              _activeSpecLinkId = target;
              _lexiconReturnSpecLinkId = null;
            }),
            menuTooltip: 'Menu Spec',
            onMainMenu: goToSpecMenu,
          );
        }
        if (_specBackStack.isNotEmpty && widget.controller.project != null) {
          final top = _specBackStack.last;
          return (
            tooltip: top.tooltip,
            onBack: _popSpecBackTarget,
            menuTooltip: 'Menu Spec',
            onMainMenu: goToSpecMenu,
          );
        }
        if ((_isWizardSpecLink(_activeSpecLinkId) ||
                _activeSpecLinkId == 'project_audit') &&
            _wizardOpenedFromInitiatives &&
            widget.controller.project != null) {
          return (
            tooltip: 'Retour aux Initiatives & Features',
            onBack: () => setState(() {
              _activeSpecLinkId = 'initiatives';
              _wizardOpenedFromInitiatives = false;
              _lexiconReturnSpecLinkId = null;
            }),
            menuTooltip: 'Menu Spec',
            onMainMenu: goToSpecMenu,
          );
        }
        return (
          tooltip: 'Retour au menu Spec',
          onBack: goToSpecMenu,
          menuTooltip: 'Menu Spec',
          onMainMenu: goToSpecMenu,
        );
      case 1:
        if (_activeDesignLinkId == null) return null;
        void goToDesignMenu() => _selectDesignPage(null);
        final parentEntry = _designBackStack.isNotEmpty
            ? _designBackStack.last
            : null;
        final levelZeroTooltip =
            parentEntry?.tooltip ?? 'Retour au menu Design';
        if (_activeDesignLinkId == 'models_contracts') {
          final tooltip = switch (_modelsNavController.level) {
            0 => levelZeroTooltip,
            1 => 'Retour à la liste des modèles et contrats',
            _ => 'Retour à la fiche du modèle',
          };
          return (
            tooltip: tooltip,
            onBack: _modelsNavController.goBack,
            menuTooltip: 'Menu Design',
            onMainMenu: goToDesignMenu,
          );
        }
        if (_activeDesignLinkId == 'inbound_entry_points') {
          final tooltip = _inboundNavController.level == 0
              ? levelZeroTooltip
              : 'Retour à la liste des points d’entrée entrants';
          return (
            tooltip: tooltip,
            onBack: _inboundNavController.goBack,
            menuTooltip: 'Menu Design',
            onMainMenu: goToDesignMenu,
          );
        }
        if (_activeDesignLinkId == 'outbound_mapping') {
          final tooltip = _outboundNavController.level == 0
              ? levelZeroTooltip
              : 'Retour à la liste des mappings sortants';
          return (
            tooltip: tooltip,
            onBack: _outboundNavController.goBack,
            menuTooltip: 'Menu Design',
            onMainMenu: goToDesignMenu,
          );
        }
        if (_activeDesignLinkId == 'bff_screens' &&
            _bffNavController.level > 0) {
          return (
            tooltip: 'Retour à la matrice des écrans',
            onBack: _bffNavController.closeScreen,
            menuTooltip: 'Menu Design',
            onMainMenu: goToDesignMenu,
          );
        }
        if (_activeDesignLinkId == 'systems_services') {
          if (_systemsServicesNavController.level == 0 ||
              (_systemsServicesNavController.enteredDirectlyAtCapabilities &&
                  parentEntry != null)) {
            return (
              tooltip: levelZeroTooltip,
              onBack: parentEntry != null
                  ? _popDesignBackTarget
                  : _systemsServicesNavController.goBack,
              menuTooltip: 'Menu Design',
              onMainMenu: goToDesignMenu,
            );
          }
          return (
            tooltip: 'Retour à la liste Applicatifs',
            onBack: _systemsServicesNavController.goBack,
            menuTooltip: 'Menu Design',
            onMainMenu: goToDesignMenu,
          );
        }
        return (
          tooltip: levelZeroTooltip,
          onBack: parentEntry != null ? _popDesignBackTarget : goToDesignMenu,
          menuTooltip: 'Menu Design',
          onMainMenu: goToDesignMenu,
        );
      case 2:
        if (_activeBuildLinkId == null) return null;
        void goToBuildMenu() => setState(() {
          _activeBuildLinkId = null;
          _buildNavController.reset();
          _requestsNavController.reset();
        });
        if (_activeBuildLinkId == 'build_backlog' &&
            _requestsNavController.level > 0) {
          return (
            tooltip: 'Retour au Backlog de build',
            onBack: _requestsNavController.goBack,
            menuTooltip: 'Menu Build',
            onMainMenu: goToBuildMenu,
          );
        }
        if (_activeBuildLinkId == 'agentic_prompts' &&
            _buildNavController.level > 0) {
          return (
            tooltip: 'Retour aux items de design',
            onBack: _buildNavController.goBack,
            menuTooltip: 'Menu Build',
            onMainMenu: goToBuildMenu,
          );
        }
        return (
          tooltip: 'Retour au menu Build',
          onBack: goToBuildMenu,
          menuTooltip: 'Menu Build',
          onMainMenu: goToBuildMenu,
        );
      case _railRun:
        if (_activeRunLinkId == null) return null;
        void goToRunMenu() => setState(() {
          _activeRunLinkId = null;
          _requestsNavController.reset();
        });
        if (_activeRunLinkId == 'run_requests' &&
            _requestsNavController.level > 0) {
          return (
            tooltip: 'Retour aux Demandes & Triage Run',
            onBack: _requestsNavController.goBack,
            menuTooltip: 'Menu Run',
            onMainMenu: goToRunMenu,
          );
        }
        return (
          tooltip: 'Retour au menu Run',
          onBack: goToRunMenu,
          menuTooltip: 'Menu Run',
          onMainMenu: goToRunMenu,
        );
      default:
        return null;
    }
  }

  String _appBarTitle(SpecForgeProject? project) {
    if (_showLandingPage) {
      return 'SpecForge · Présentation produit';
    }
    switch (_selectedRailIndex) {
      case 0:
        final projectName = project?.name.trim() ?? '';
        final wizardSuffix = project == null
            ? ''
            : (project.hasSingleDefaultFeature
                  ? project.name
                  : '${project.activeFeature.displayLabel} (${project.name})');
        return switch (_activeSpecLinkId) {
          'company_glossary' => 'Spec › ${SpecLinksView.glossaryLabel}',
          'enterprise_rates' => 'Spec › ${SpecLinksView.enterpriseRatesLabel}',
          'remaining_work' => 'Spec › Reste à faire',
          'projects' => 'Spec › ${SpecLinksView.projectsLabel}',
          'project_search' => 'Spec › ${SpecLinksView.projectSearchLabel}',
          'project_documentation' when project != null =>
            'Spec › ${project.name} › ${SpecLinksView.documentationLabel}',
          'project_documentation' =>
            'Spec › ${SpecLinksView.documentationLabel}',
          'feature_closure' when project != null =>
            'Spec › ${project.name} › ${SpecLinksView.featureClosureLabel}',
          'feature_closure' => 'Spec › ${SpecLinksView.featureClosureLabel}',
          'initiatives' when project != null =>
            'Spec › ${project.name} › ${SpecLinksView.initiativesLabel}',
          'initiatives' => 'Spec › ${SpecLinksView.initiativesLabel}',
          'project_lexicon' when project != null =>
            'Spec › ${project.name} › ${SpecLinksView.projectLexiconLabel}',
          'project_lexicon' => 'Spec › ${SpecLinksView.projectLexiconLabel}',
          'wizard' when project != null =>
            '${project.currentStage.title} — $wizardSuffix',
          'ux_wizard' when project != null =>
            'UX · ${project.uxSpec.currentStage.title} — $wizardSuffix',
          'qa_wizard' when project != null =>
            'BDD/TDD · ${project.qaSpec.currentStage.title} — $wizardSuffix',
          'project_audit' when project != null =>
            'Spec › ${project.name} › ${SpecLinksView.projectAuditLabel}',
          'project_audit' => 'Spec › ${SpecLinksView.projectAuditLabel}',
          'si_impact' when project != null =>
            'Spec › ${project.name} › ${SpecLinksView.siImpactLabel}',
          'si_impact' => 'Spec › ${SpecLinksView.siImpactLabel}',
          'security_by_design' when project != null =>
            'Spec › ${project.name} › ${SpecLinksView.securityByDesignLabel}',
          'security_by_design' =>
            'Spec › ${SpecLinksView.securityByDesignLabel}',
          'cost_wizard' when project != null =>
            widget.controller.effectiveCostScopeMode ==
                    CostWorkspaceScopeMode.wholeProject
                ? 'Coûts IT · ${(widget.controller.effectiveCostSpec ?? project.costSpec).currentStage.title} — Tout le projet (${project.name})'
                : 'Coûts IT · ${project.costSpec.currentStage.title} — $wizardSuffix',
          'user_story_wizard' when project != null =>
            'Spec › ${project.name} › ${SpecLinksView.userStoryWizardLabel}',
          'user_story_wizard' => 'Spec › ${SpecLinksView.userStoryWizardLabel}',
          'promote_to_design' when project != null =>
            'Spec › ${project.name} › ${SpecLinksView.promoteToDesignLabel}',
          'promote_to_design' => 'Spec › ${SpecLinksView.promoteToDesignLabel}',
          'reverse_spec' => 'Spec › ${SpecLinksView.reverseSpecLabel}',
          _ => projectName.isEmpty ? 'Spec' : 'Spec — $projectName',
        };
      case 1:
        final id = _activeDesignLinkId;
        if (id == null) {
          final projectName = project?.name.trim() ?? '';
          return projectName.isEmpty ? 'Design' : 'Design — $projectName';
        }
        final page = DesignLinksView.defaultSections
            .expand((section) => section.items)
            .firstWhere((item) => item.id == id)
            .label;
        final detail = _designDetail;
        if (detail != null && detail.workspace == widget.controller.store) {
          final domain = widget.controller.domainCatalog.domains
              .where((domain) => domain.id == detail.domainId)
              .firstOrNull;
          final name =
              (id == 'domain_management' ||
                  id == 'systems_services' ||
                  id == 'value_objects' ||
                  id == 'openspec' ||
                  id == 'front_design_system' ||
                  id == 'front_presentation' ||
                  id == 'front_navigation' ||
                  id == 'bff_screens')
              ? domain?.name
              : (id == 'inbound_entry_points'
                    ? domain?.inboundEndpoints
                          ?.endpointById(detail.entryId)
                          ?.name
                    : (id == 'outbound_mapping'
                          ? domain?.outboundMappings
                                ?.callById(detail.entryId)
                                ?.name
                          : domain?.contracts
                                ?.entryById(detail.entryId)
                                ?.name));
          if (name != null) {
            if (id == 'models_contracts' && _modelsNavController.level >= 2) {
              return '$page › $name › Couche Domain';
            }
            return '$page › $name';
          }
        }
        return 'Design › $page';
      case _railBuild:
        return switch (_activeBuildLinkId) {
          'build_backlog' =>
            _requestsNavController.level > 0
                ? 'Build › ${BuildLinksView.buildBacklogLabel} › ${_requestsNavController.activeRequestCode ?? 'Ticket'} · ${_requestsNavController.activeSubPageLabel ?? 'Three Amigos'}'
                : 'Build › ${BuildLinksView.buildBacklogLabel}',
          'tech_stacks' => 'Build › ${BuildLinksView.techStacksLabel}',
          'agentic_prompts' =>
            _buildNavController.level > 0
                ? 'Build › ${BuildLinksView.agenticPromptsLabel} › Sélection des Prompts IA'
                : 'Build › ${BuildLinksView.agenticPromptsLabel}',
          'front_nocode' => 'Build › ${BuildLinksView.frontNoCodeLabel}',
          _ => 'Build',
        };
      case _railTest:
        return 'Test';
      case _railRun:
        return switch (_activeRunLinkId) {
          'run_requests' =>
            _requestsNavController.level > 0
                ? 'Run › ${RunLinksView.requestsLabel} › ${_requestsNavController.activeRequestCode ?? 'Ticket'} · ${_requestsNavController.activeSubPageLabel ?? 'Three Amigos'}'
                : 'Run › ${RunLinksView.requestsLabel}',
          'run_recurring_tasks' => 'Run › ${RunLinksView.recurringTasksLabel}',
          _ => 'Run',
        };
      case _railMcp:
        return _effectiveMcpServerController.isRunning
            ? 'MCP — ${_effectiveMcpServerController.mcpEndpointUrl}'
            : 'MCP';
      case _railGit:
        final wsName = widget.controller.workspaceMetadata?.name;
        return wsName == null ? 'Git' : 'Git — $wsName';
      default:
        return project == null ? 'Question' : 'Question — ${project.name}';
    }
  }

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
        _effectiveMenuModeController,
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

        bool isPrimaryRailTab(int railIndex) => switch (prism.role) {
          SpecForgeRole.product => railIndex == _railSpec,
          SpecForgeRole.architect => true,
          SpecForgeRole.dev =>
            railIndex == _railDesign ||
                railIndex == _railBuild ||
                railIndex == _railTest ||
                railIndex == _railRun,
        };

        NavigationRailDestination buildRailDestination({
          required int railIndex,
          required IconData icon,
          required IconData selectedIcon,
          required String label,
        }) {
          final isPrimary = isPrimaryRailTab(railIndex);
          final isSelected = _selectedRailIndex == railIndex;
          final opacity = isPrimary || isSelected ? 1.0 : 0.52;
          return NavigationRailDestination(
            icon: Opacity(opacity: opacity, child: Icon(icon)),
            selectedIcon: Icon(selectedIcon),
            label: Opacity(opacity: opacity, child: Text(label)),
          );
        }

        final lifecycle = _effectiveMenuModeController.value.isLifecycle
            ? _resolveLifecycleLocation(project)
            : null;
        if (lifecycle == null) {
          _lifecycleSection = null;
          _showLifecycleRoadmap = false;
        } else {
          _lifecycleSection = lifecycle.section;
          if (lifecycle.page != null) _showLifecycleRoadmap = false;
        }
        final pageReadOnly = _isActivePageReadOnlyForRole();
        final pagePrism = pageReadOnly
            ? prism.copyWith(interactionMode: SpecForgeInteractionMode.reader)
            : prism;
        final pageContext = lifecycle?.page;
        final undoRedoBinding = _resolveAppBarUndoRedo(project, pagePrism);
        final stageAccent = lifecycle?.section.accentFor(
          effectiveTheme.brightness,
        );
        final showsFeatureSwitcher =
            project != null && _showsAppBarFeatureSwitcher(prism);
        final showsFeatureCrumbSelector =
            lifecycle != null && showsFeatureSwitcher;

        return SpecAiServiceScope(
          aiService: widget.controller.aiService,
          child: SpecForgePrismScope(
            controller: _effectivePrismController,
            child: SpecForgePageVisibilityScope(
              controller: _effectivePageVisibilityController,
              child: Theme(
                data: effectiveTheme,
                child: Scaffold(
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
                    leadingWidth: backAction == null
                        ? null
                        : lifecycle != null
                        ? 44
                        : 80,
                    leading: backAction != null
                        ? Padding(
                            padding: const EdgeInsets.only(left: 4),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  key: const ValueKey(
                                    'spec-forge-appbar-back-btn',
                                  ),
                                  tooltip:
                                      lifecycle != null &&
                                          backAction.tooltip.startsWith(
                                            'Retour au menu ',
                                          )
                                      ? 'Retour à ${lifecycle.section.label}'
                                      : backAction.tooltip,
                                  style: IconButton.styleFrom(
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  visualDensity: VisualDensity.compact,
                                  iconSize: 20,
                                  icon: const Icon(Icons.arrow_back_rounded),
                                  onPressed: backAction.onBack,
                                ),
                                if (lifecycle == null)
                                  IconButton(
                                    key: const ValueKey(
                                      'spec-forge-appbar-menu-btn',
                                    ),
                                    tooltip: backAction.menuTooltip,
                                    style: IconButton.styleFrom(
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                    ),
                                    visualDensity: VisualDensity.compact,
                                    iconSize: 20,
                                    icon: const Icon(Icons.apps_rounded),
                                    onPressed: backAction.onMainMenu,
                                  ),
                              ],
                            ),
                          )
                        : null,
                    title: Row(
                      children: [
                        const Icon(Icons.auto_awesome_rounded, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: lifecycle != null
                              ? SpecForgeBreadcrumb(
                                  crumbs: _buildLifecycleCrumbs(
                                    lifecycle,
                                    project,
                                    withFeature: !showsFeatureCrumbSelector,
                                  ),
                                  selector: showsFeatureCrumbSelector
                                      ? (context, maxLabelWidth) =>
                                            _buildAppBarFeatureSwitcher(
                                              project,
                                              maxLabelWidth: maxLabelWidth,
                                            )
                                      : null,
                                )
                              : Text(
                                  _appBarTitle(project),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.titleMedium
                                      ?.copyWith(fontWeight: FontWeight.w600),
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
                      if (lifecycle != null) ...[
                        SpecForgeSearchButton(onPressed: _openCommandPalette),
                        const SizedBox(width: 6),
                      ],
                      if (lifecycle == null && showsFeatureSwitcher) ...[
                        _buildAppBarFeatureSwitcher(project),
                        const SizedBox(width: 4),
                      ],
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
                      if (lifecycle != null)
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
                        menuModeController: _effectiveMenuModeController,
                        displayOptions: lifecycle == null
                            ? null
                            : SpecForgeDisplayOptions(
                                uiScaleController: widget.uiScaleController,
                                onConfigurePage:
                                    switch (_resolveCurrentPageVisibilityDescriptor()) {
                                      final descriptor? =>
                                        () => _openPageVisibility(descriptor),
                                      null => null,
                                    },
                              ),
                      ),
                      if (widget.uiScaleController != null && lifecycle == null)
                        SpecForgeUiScaleBadge(
                          controller: widget.uiScaleController!,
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
                      if (lifecycle != null)
                        _buildLifecycleMenu(lifecycle, project, prism.role)
                      else
                        NavigationRail(
                          key: const ValueKey('spec-forge-nav-rail'),
                          selectedIndex: _selectedRailIndex < _railMcp
                              ? _selectedRailIndex
                              : null,
                          onDestinationSelected: _selectRail,
                          labelType: NavigationRailLabelType.all,
                          minWidth: 64,
                          backgroundColor: colors.surfaceContainerLow,
                          destinations: [
                            buildRailDestination(
                              railIndex: _railSpec,
                              icon: Icons.description_outlined,
                              selectedIcon: Icons.description_rounded,
                              label: 'Spec',
                            ),
                            buildRailDestination(
                              railIndex: _railDesign,
                              icon: Icons.design_services_outlined,
                              selectedIcon: Icons.design_services_rounded,
                              label: 'Design',
                            ),
                            buildRailDestination(
                              railIndex: _railBuild,
                              icon: Icons.construction_outlined,
                              selectedIcon: Icons.construction_rounded,
                              label: 'Build',
                            ),
                            buildRailDestination(
                              railIndex: _railTest,
                              icon: Icons.science_outlined,
                              selectedIcon: Icons.science_rounded,
                              label: 'Test',
                            ),
                            buildRailDestination(
                              railIndex: _railRun,
                              icon: Icons.play_circle_outline_rounded,
                              selectedIcon: Icons.play_circle_rounded,
                              label: 'Run',
                            ),
                          ],
                          trailing: Expanded(
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              child: Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Divider(
                                      height: 16,
                                      thickness: 1,
                                      indent: 14,
                                      endIndent: 14,
                                      color: colors.outlineVariant.withValues(
                                        alpha: 0.7,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    _RailDestinationButton(
                                      buttonKey: const ValueKey(
                                        'spec-forge-rail-mcp-btn',
                                      ),
                                      selected: _selectedRailIndex == _railMcp,
                                      icon: Icons.hub_outlined,
                                      selectedIcon: Icons.hub_rounded,
                                      label: 'MCP',
                                      statusDotColor:
                                          _effectiveMcpServerController
                                              .isRunning
                                          ? const Color(0xFF22C55E)
                                          : null,
                                      onTap: () => _selectRail(_railMcp),
                                    ),
                                    const SizedBox(height: 2),
                                    _RailDestinationButton(
                                      buttonKey: const ValueKey(
                                        'spec-forge-rail-git-btn',
                                      ),
                                      selected: _selectedRailIndex == _railGit,
                                      icon: Icons.commit_outlined,
                                      selectedIcon: Icons.commit_rounded,
                                      label: 'Git',
                                      badgeCount: _gitChangesCount,
                                      tooltip: _gitStatusError,
                                      statusDotColor: _gitStatusError == null
                                          ? null
                                          : colors.error,
                                      onTap: () => _selectRail(_railGit),
                                    ),
                                    const SizedBox(height: 2),
                                    _RailDestinationButton(
                                      buttonKey: const ValueKey(
                                        'spec-forge-rail-question-btn',
                                      ),
                                      selected:
                                          _selectedRailIndex == _railQuestion,
                                      icon: Icons.question_answer_outlined,
                                      selectedIcon:
                                          Icons.question_answer_rounded,
                                      label: 'Question',
                                      onTap: () => _selectRail(_railQuestion),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      const VerticalDivider(width: 1, thickness: 1),
                      Expanded(
                        child: _withStorageFailureBanner(
                          SpecForgePrismScope.override(
                          prism: pagePrism,
                          child:
                            lifecycle != null &&
                                lifecycle.showSection &&
                                lifecycle.section == SpecForgeNavSection.home
                            ? _buildLifecycleHome(project)
                            : lifecycle != null && lifecycle.showSection
                            ? _buildLifecycleSection(
                                context,
                                lifecycle.section,
                                project,
                              )
                            : _showLandingPage
                            ? SuperSpecForgeLandingView(
                                key: const ValueKey('spec-forge-landing-view'),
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
                                onOpenReverseEngineering: () => setState(() {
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
                                onBack: () =>
                                    setState(() => _showLandingPage = false),
                              )
                            : switch (_selectedRailIndex) {
                                _railSpec => _withClosedFeatureBanner(
                                  context,
                                  project,
                                  pagePrism,
                                  _buildSpecContent(context, project, colors),
                                ),
                                _railDesign => _buildDesignContent(context),
                                _railBuild => _buildBuildContent(context),
                                _railTest => _buildTestContent(context),
                                _railRun => _buildRunContent(context),
                                _railMcp => McpServerView(
                                  controller: widget.controller,
                                  mcpController: _effectiveMcpServerController,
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
                      if (lifecycle != null &&
                          _isAssistantOpen &&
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
        );
      },
    );
  }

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
      case _railTest:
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

  TestLinksView _buildTestContent(BuildContext context) {
    final catalog = widget.controller.domainCatalog;
    final qaSpec = widget.controller.project?.qaSpec;
    return TestLinksView(
      key: const ValueKey('spec-forge-test-menu-view'),
      gherkinFeaturesCount: qaSpec?.features.length ?? 0,
      tddCasesCount: qaSpec?.totalTddCaseCount ?? 0,
      fixturesCount: qaSpec?.fixtures.length ?? 0,
      domainsCount: catalog.domains.length,
      environmentsCount: catalog.environments.length,
      onOpenLandingPage: () => setState(() => _showLandingPage = true),
      onLinkTap: (item) {
        ScaffoldMessenger.maybeOf(context)
          ?..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text('${item.label} — bientôt disponible'),
              behavior: SnackBarBehavior.floating,
              duration: const Duration(seconds: 2),
            ),
          );
      },
    );
  }

  Widget _buildRunRequestsView({
    RequestsBacklogScope scope = RequestsBacklogScope.run,
    String? title,
  }) => RunRequestsView(
    key: ValueKey(
      'requests-${scope.id}-${identityHashCode(widget.controller.store)}',
    ),
    controller: widget.controller,
    backlogScope: scope,
    title: title ?? scope.label,
    navigationController: _requestsNavController,
    pickDirectory: widget.pickDirectory,
    onOpenRunTask: (taskId) => setState(() {
      _selectedRailIndex = _railRun;
      _initialRunTaskId = taskId;
      _activeRunLinkId = 'run_recurring_tasks';
      _buildNavController.reset();
      _requestsNavController.reset();
    }),
    onOpenAdr: (adrId) => setState(() {
      _selectedRailIndex = _railDesign;
      _activeDesignLinkId = 'architecture_decisions';
      _initialAdrId = adrId;
      _designDetail = null;
      _modelsNavController.reset();
      _buildNavController.reset();
    }),
    onOpenSpecProject: (projectId, {String? initiativeId}) async {
      if (widget.controller.project?.id != projectId) {
        await widget.controller.openProject(projectId);
      }
      if (!mounted) return;
      setState(() {
        _selectedRailIndex = _railSpec;
        _activeSpecLinkId = 'initiatives';
        _wizardOpenedFromInitiatives = false;
        _buildNavController.reset();
        _requestsNavController.reset();
      });
    },
    onOpenWizardTarget: _openWizardTargetFromRequest,
    onOpenArtifact: _openArtifactNavigationTarget,
    pickAttachments: widget.pickAttachments,
    pasteAttachments: widget.pasteAttachments,
    hasClipboardMedia: widget.hasClipboardMedia,
    pasteClipboardMedia: widget.pasteClipboardMedia,
  );

  Future<void> _openArtifactNavigationTarget(
    SpecForgeArtifactNavigationTarget target,
  ) async {
    final targetProjectId = target.projectId?.trim();
    if (targetProjectId != null &&
        targetProjectId.isNotEmpty &&
        widget.controller.project?.id != targetProjectId) {
      await widget.controller.openProject(targetProjectId);
      if (!mounted) return;
    }

    final project = widget.controller.project;
    if (project == null) {
      setState(() {
        _showLandingPage = false;
        _selectedRailIndex = _railSpec;
        _activeSpecLinkId = 'projects';
      });
      return;
    }

    // Sélectionne la Feature source si renseignée (par id ou par code FEAT-xx)
    final desiredFeat = target.featureId?.trim();
    if (desiredFeat != null && desiredFeat.isNotEmpty) {
      final norm = desiredFeat.toLowerCase();
      final match = project.allFeatures
          .where(
            (f) =>
                f.id.toLowerCase() == norm ||
                f.code.trim().toLowerCase() == norm,
          )
          .firstOrNull;
      if (match != null && match.id != project.activeFeatureId) {
        await widget.controller.selectActiveFeature(match.id);
        if (!mounted) return;
      }
    }

    final nextSpecLinkId = switch (target.kind) {
      SpecForgeArtifactLinkKind.requirement ||
      SpecForgeArtifactLinkKind.businessRule ||
      SpecForgeArtifactLinkKind.feature => 'wizard',
      SpecForgeArtifactLinkKind.screen ||
      SpecForgeArtifactLinkKind.journey => 'ux_wizard',
      SpecForgeArtifactLinkKind.gherkin ||
      SpecForgeArtifactLinkKind.fixture => 'qa_wizard',
    };

    switch (target.kind) {
      case SpecForgeArtifactLinkKind.requirement:
        await widget.controller.goToStage(SpecForgeStage.specifications);
      case SpecForgeArtifactLinkKind.businessRule:
        await widget.controller.goToStage(SpecForgeStage.businessRules);
      case SpecForgeArtifactLinkKind.screen:
        await widget.controller.goToUxStage(
          UxForgeStage.screenBlueprints,
          navigationOnly: _isLifecyclePageReadOnlyForRole(nextSpecLinkId),
        );
      case SpecForgeArtifactLinkKind.journey:
        await widget.controller.goToUxStage(
          UxForgeStage.userJourneys,
          navigationOnly: _isLifecyclePageReadOnlyForRole(nextSpecLinkId),
        );
      case SpecForgeArtifactLinkKind.gherkin:
        await widget.controller.goToQaStage(QaForgeStage.gherkinFeatures);
      case SpecForgeArtifactLinkKind.fixture:
        await widget.controller.goToQaStage(QaForgeStage.testFixtures);
      case SpecForgeArtifactLinkKind.feature:
        break;
    }
    if (!mounted) return;

    setState(() {
      _showLandingPage = false;
      _wizardOpenedFromInitiatives = false;
      _lexiconReturnSpecLinkId = null;
      _designBackStack.clear();
      _initialContextMapStage = null;
      _designDetail = null;
      _modelsNavController.reset();
      _inboundNavController.reset();
      _outboundNavController.reset();
      _bffNavController.reset();
      _systemsServicesNavController.reset();
      _buildNavController.reset();
      _requestsNavController.reset();
      _selectedRailIndex = _railSpec;
      _activeSpecLinkId = nextSpecLinkId;
    });
  }

  Future<void> _openWizardTargetFromRequest(
    SpecForgeTaskTarget target,
    RunRequest request,
  ) async {
    final linkedProjectId = request.links.projectId?.trim();
    if (target.requiresProject &&
        widget.controller.project == null &&
        linkedProjectId != null &&
        linkedProjectId.isNotEmpty) {
      await widget.controller.openProject(linkedProjectId);
      if (!mounted) return;
    }

    final hasProject = widget.controller.project != null;
    final targetDomainId = request.scope.domainIds.firstOrNull;
    final targetAdrId = request.links.adrIds.firstOrNull;
    final targetRunTaskId = request.links.runTaskIds.firstOrNull;

    setState(() {
      _showLandingPage = false;
      _wizardOpenedFromInitiatives = false;
      _lexiconReturnSpecLinkId = null;
      _designBackStack.clear();
      _initialContextMapStage = null;
      _designDetail = null;
      _modelsNavController.reset();
      _inboundNavController.reset();
      _outboundNavController.reset();
      _bffNavController.reset();
      _systemsServicesNavController.reset();
      _buildNavController.reset();
      _requestsNavController.reset();

      void goSpec(String linkId, {bool requiresProject = false}) {
        _selectedRailIndex = _railSpec;
        _activeSpecLinkId = (requiresProject && !hasProject)
            ? 'projects'
            : linkId;
      }

      void goDesign(
        String linkId, {
        String? domainId,
        String? adrId,
        String? serviceId,
      }) {
        _selectedRailIndex = _railDesign;
        _activeDesignLinkId = linkId;
        _initialModelsDomainId = domainId;
        _initialAdrId = adrId;
        _initialServiceId = serviceId;
        _initialDesignSearchQuery = null;
        _initialDesignProtocolFilter = null;
      }

      void goBuild(String linkId) {
        _selectedRailIndex = _railBuild;
        _activeBuildLinkId = linkId;
      }

      switch (target) {
        case SpecForgeTaskTarget.specWizard:
          goSpec('wizard', requiresProject: true);
        case SpecForgeTaskTarget.specUxWizard:
          goSpec('ux_wizard', requiresProject: true);
        case SpecForgeTaskTarget.specQaWizard:
          goSpec('qa_wizard', requiresProject: true);
        case SpecForgeTaskTarget.specProjectAudit:
          goSpec('project_audit', requiresProject: true);
        case SpecForgeTaskTarget.specCostWizard:
          goSpec('cost_wizard', requiresProject: true);
        case SpecForgeTaskTarget.specInitiatives:
          goSpec('initiatives', requiresProject: true);
        case SpecForgeTaskTarget.specReverseSpec:
          goSpec('reverse_spec');
        case SpecForgeTaskTarget.specCompanyGlossary:
          goSpec('company_glossary');
        case SpecForgeTaskTarget.specModelingDictionary:
          goDesign('modeling_dictionary');
        case SpecForgeTaskTarget.designDomainManagement:
          goDesign('domain_management');
        case SpecForgeTaskTarget.designSystemsServices:
          goDesign('systems_services', domainId: targetDomainId);
        case SpecForgeTaskTarget.designContextMap:
          goDesign('context_map', domainId: targetDomainId);
        case SpecForgeTaskTarget.designArchitecturePlan:
          goDesign('architecture_plan', domainId: targetDomainId);
        case SpecForgeTaskTarget.designAdr:
          goDesign(
            'architecture_decisions',
            domainId: targetAdrId != null ? null : targetDomainId,
            adrId: targetAdrId,
          );
        case SpecForgeTaskTarget.designModelsContracts:
          goDesign('models_contracts', domainId: targetDomainId);
        case SpecForgeTaskTarget.designValueObjects:
          goDesign('value_objects', domainId: targetDomainId);
        case SpecForgeTaskTarget.designGlossaryGovernance:
          goDesign('glossary_governance');
        case SpecForgeTaskTarget.designUsecaseOrchestration:
          goDesign('usecase_orchestration', domainId: targetDomainId);
        case SpecForgeTaskTarget.designInboundEntryPoints:
          goDesign('inbound_entry_points', domainId: targetDomainId);
        case SpecForgeTaskTarget.designOutboundMapping:
          goDesign('outbound_mapping', domainId: targetDomainId);
        case SpecForgeTaskTarget.designFrontDesignSystem:
          goDesign('front_design_system', domainId: targetDomainId);
        case SpecForgeTaskTarget.designFrontPresentation:
          goDesign('front_presentation', domainId: targetDomainId);
        case SpecForgeTaskTarget.designFrontNavigation:
          goDesign('front_navigation', domainId: targetDomainId);
        case SpecForgeTaskTarget.designOpenSpec:
          goDesign('openspec', domainId: targetDomainId);
        case SpecForgeTaskTarget.buildTechStacks:
          goBuild('tech_stacks');
        case SpecForgeTaskTarget.buildAgenticPrompts:
          goBuild('agentic_prompts');
        case SpecForgeTaskTarget.buildFrontNoCode:
          goBuild('front_nocode');
        case SpecForgeTaskTarget.runRecurringTasks:
          _selectedRailIndex = _railRun;
          _activeRunLinkId = 'run_recurring_tasks';
          _initialRunTaskId = targetRunTaskId;
        case SpecForgeTaskTarget.globalQuestion:
          _selectedRailIndex = _railQuestion;
      }
    });

    if (target.requiresProject && !hasProject && mounted) {
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'Ouvrez ou créez d’abord un projet Spec pour accéder à « ${target.label} ».',
            ),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 3),
          ),
        );
    }
  }

  Widget _buildRunContent(BuildContext context) {
    if (_activeRunLinkId == 'run_requests') {
      return _buildRunRequestsView(scope: RequestsBacklogScope.run);
    }
    if (_activeRunLinkId == 'run_recurring_tasks') {
      return RunRecurringTasksView(
        key: ObjectKey(widget.controller.store),
        controller: widget.controller,
        initialTaskId: _initialRunTaskId,
        pickAttachments: widget.pickAttachments,
        pasteAttachments: widget.pasteAttachments,
        hasClipboardMedia: widget.hasClipboardMedia,
        pasteClipboardMedia: widget.pasteClipboardMedia,
      );
    }
    return _buildRunLinksView(context);
  }

  RunLinksView _buildRunLinksView(BuildContext context) {
    final catalog = widget.controller.domainCatalog;
    final runCatalog = widget.controller.runCatalog;
    final runSummary = widget.controller.backlogsSummaryFor(
      RequestsBacklogScope.run,
    );
    return RunLinksView(
      key: const ValueKey('spec-forge-run-menu-view'),
      environmentsCount: catalog.environments.length,
      servicesCount: catalog.microservices.length,
      recurringTasksCount: runCatalog.tasks.length,
      requestsCount: runSummary.totalRequests,
      openRequestsCount: runSummary.openRequests,
      backlogsCount: runSummary.activeBacklogsCount,
      onOpenLandingPage: () => setState(() => _showLandingPage = true),
      onLinkTap: (item) {
        if (item.id == 'run_requests' || item.id == 'run_recurring_tasks') {
          setState(() {
            _initialRunTaskId = null;
            _activeRunLinkId = item.id;
          });
          return;
        }
        ScaffoldMessenger.maybeOf(context)
          ?..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text('${item.label} — bientôt disponible'),
              behavior: SnackBarBehavior.floating,
              duration: const Duration(seconds: 2),
            ),
          );
      },
    );
  }

  Widget _buildBuildContent(BuildContext context) {
    final catalog = widget.controller.domainCatalog;
    if (_activeBuildLinkId == 'build_backlog') {
      return KeyedSubtree(
        key: const ValueKey('spec-forge-build-backlog-view'),
        child: _buildRunRequestsView(
          scope: RequestsBacklogScope.build,
          title: BuildLinksView.buildBacklogLabel,
        ),
      );
    }
    if (_activeBuildLinkId == 'tech_stacks') {
      final activeDomainId = widget.controller.activeDesignDomainId;
      final activeDomain = catalog.domains
          .where((d) => d.id == activeDomainId)
          .firstOrNull;
      return BuildTechStacksView(
        key: ObjectKey(widget.controller.store),
        controller: widget.controller,
        initialStackId: activeDomain?.techStackId,
        pickDirectory: widget.pickDirectory,
      );
    }
    if (_activeBuildLinkId == 'agentic_prompts') {
      return KeyedSubtree(
        key: const ValueKey('spec-forge-build-view'),
        child: BuildDesignItemsView(
          key: ObjectKey(widget.controller.store),
          controller: widget.controller,
          navigationController: _buildNavController,
          pickDirectory: widget.pickDirectory,
          onManageDomains: () {
            setState(() {
              _selectedRailIndex = 1;
              _activeDesignLinkId = 'domain_management';
              _designDetail = null;
              _modelsNavController.reset();
              _buildNavController.reset();
            });
          },
        ),
      );
    }
    if (_activeBuildLinkId == 'front_nocode') {
      return KeyedSubtree(
        key: const ValueKey('spec-forge-build-front-nocode-view'),
        child: BuildFrontNoCodeView(
          key: ObjectKey(widget.controller.store),
          controller: widget.controller,
          pickDirectory: widget.pickDirectory,
          onManageDomains: () {
            setState(() {
              _selectedRailIndex = 1;
              _activeDesignLinkId = 'domain_management';
              _designDetail = null;
              _modelsNavController.reset();
              _buildNavController.reset();
            });
          },
          onOpenFrontendScreens: () {
            setState(() {
              _selectedRailIndex = 1;
              _activeDesignLinkId = 'front_presentation';
              _designDetail = null;
              _modelsNavController.reset();
              _buildNavController.reset();
            });
          },
        ),
      );
    }
    return _buildBuildLinksView(context);
  }

  BuildLinksView _buildBuildLinksView(BuildContext context) {
    final catalog = widget.controller.domainCatalog;
    final buildSummary = widget.controller.backlogsSummaryFor(
      RequestsBacklogScope.build,
    );
    return BuildLinksView(
      key: const ValueKey('spec-forge-build-menu-view'),
      techStacksCount: catalog.techStacks.length,
      domainsCount: catalog.domains.length,
      requestsCount: buildSummary.totalRequests,
      openRequestsCount: buildSummary.openRequests,
      backlogsCount: buildSummary.activeBacklogsCount,
      onOpenLandingPage: () => setState(() => _showLandingPage = true),
      onLinkTap: (item) {
        if (item.id == 'build_backlog' ||
            item.id == 'tech_stacks' ||
            item.id == 'agentic_prompts' ||
            item.id == 'front_nocode') {
          setState(() {
            _activeBuildLinkId = item.id;
            _buildNavController.reset();
          });
          return;
        }
        ScaffoldMessenger.maybeOf(context)
          ?..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text('${item.label} — bientôt disponible'),
              behavior: SnackBarBehavior.floating,
              duration: const Duration(seconds: 2),
            ),
          );
      },
    );
  }

  Widget _buildDesignContent(BuildContext context) {
    if (_activeDesignLinkId == 'models_contracts') {
      return ModelsContractsView(
        key: ObjectKey(widget.controller.store),
        controller: widget.controller,
        initialDomainId: _initialModelsDomainId,
        initialEntryId: _initialModelsEntryId,
        initiallyShowUsages: _initialModelsShowUsages,
        onOpenValueObject: (domainId, valueObject) => _selectDesignPage(
          'value_objects',
          initialDomainId: domainId,
          initialValueObject: valueObject,
          pushCurrentToBackStack: true,
        ),
        onOpenUseCase: (domainId, useCaseId) {
          widget.controller.setUseCaseOrchestrationActiveTab(
            domainId,
            UseCaseOrchestrationTab.useCases,
          );
          widget.controller.triggerFocusHighlight('usecase:$useCaseId');
          _selectDesignPage(
            'usecase_orchestration',
            initialDomainId: domainId,
            pushCurrentToBackStack: true,
            returnToEntryUsages: true,
          );
        },
        onBack: _popDesignBackTarget,
        onManageDomains: () => _selectDesignPage(
          'domain_management',
          pushCurrentToBackStack: true,
        ),
        onOpenValueObjectsCatalog: (domainId) => _selectDesignPage(
          'value_objects',
          initialDomainId: domainId,
          pushCurrentToBackStack: true,
        ),
        onOpenEntryChanged: _selectDesignDetail,
        navigationController: _modelsNavController,
        pickAttachments: widget.pickAttachments,
        pasteAttachments: widget.pasteAttachments,
        hasClipboardMedia: widget.hasClipboardMedia,
        pasteClipboardMedia: widget.pasteClipboardMedia,
      );
    }
    if (_activeDesignLinkId == 'value_objects') {
      return ValueObjectsCatalogView(
        key: ObjectKey(widget.controller.store),
        controller: widget.controller,
        initialDomainId: _initialModelsDomainId,
        initialScope: _initialValueObject?.scope,
        initialValueObjectId: _initialValueObject?.spec.id,
        onBack: _popDesignBackTarget,
        onManageDomains: () => _selectDesignPage(
          'domain_management',
          pushCurrentToBackStack: true,
        ),
        onDomainChanged: (id) => _selectDesignDetail(id, null),
        pickAttachments: widget.pickAttachments,
        pasteAttachments: widget.pasteAttachments,
        hasClipboardMedia: widget.hasClipboardMedia,
        pasteClipboardMedia: widget.pasteClipboardMedia,
      );
    }
    if (_activeDesignLinkId == 'usecase_orchestration') {
      return UseCaseOrchestrationView(
        key: ObjectKey(widget.controller.store),
        controller: widget.controller,
        initialDomainId: _initialModelsDomainId,
        onBack: _popDesignBackTarget,
        onManageDomains: () => _selectDesignPage(
          'domain_management',
          pushCurrentToBackStack: true,
        ),
        pickAttachments: widget.pickAttachments,
        pasteAttachments: widget.pasteAttachments,
        hasClipboardMedia: widget.hasClipboardMedia,
        pasteClipboardMedia: widget.pasteClipboardMedia,
      );
    }
    if (_activeDesignLinkId == 'inbound_entry_points') {
      return InboundEntryPointsView(
        key: ObjectKey(widget.controller.store),
        controller: widget.controller,
        initialDomainId: _initialModelsDomainId,
        initialSearchQuery: _initialDesignSearchQuery,
        initialProtocolFilter: _initialDesignProtocolFilter,
        onBack: _popDesignBackTarget,
        onManageDomains: () => _selectDesignPage(
          'domain_management',
          pushCurrentToBackStack: true,
        ),
        onOpenEndpointChanged: _selectDesignDetail,
        onJumpToBusinessRule: (target) =>
            unawaited(_jumpToCapabilityBusinessRule(target)),
        onJumpToUseCase: (target) {
          widget.controller.setUseCaseOrchestrationActiveTab(
            target.domainId,
            UseCaseOrchestrationTab.useCases,
          );
          widget.controller.triggerFocusHighlight(
            'usecase:${target.useCaseId}',
          );
          _selectDesignPage(
            'usecase_orchestration',
            initialDomainId: target.domainId,
            pushCurrentToBackStack: true,
          );
        },
        navigationController: _inboundNavController,
        pickAttachments: widget.pickAttachments,
        pasteAttachments: widget.pasteAttachments,
        hasClipboardMedia: widget.hasClipboardMedia,
        pasteClipboardMedia: widget.pasteClipboardMedia,
      );
    }
    if (_activeDesignLinkId == 'outbound_mapping') {
      return OutboundMappingView(
        key: ObjectKey(widget.controller.store),
        controller: widget.controller,
        initialDomainId: _initialModelsDomainId,
        initialSearchQuery: _initialDesignSearchQuery,
        initialProtocolFilter: _initialDesignProtocolFilter,
        onBack: _popDesignBackTarget,
        onManageDomains: () => _selectDesignPage(
          'domain_management',
          pushCurrentToBackStack: true,
        ),
        onOpenCallChanged: _selectDesignDetail,
        onJumpToBusinessRule: (target) =>
            unawaited(_jumpToCapabilityBusinessRule(target)),
        onJumpToUseCase: (target) {
          widget.controller.setUseCaseOrchestrationActiveTab(
            target.domainId,
            UseCaseOrchestrationTab.useCases,
          );
          widget.controller.triggerFocusHighlight(
            'usecase:${target.useCaseId}',
          );
          _selectDesignPage(
            'usecase_orchestration',
            initialDomainId: target.domainId,
            pushCurrentToBackStack: true,
          );
        },
        navigationController: _outboundNavController,
        pickAttachments: widget.pickAttachments,
        pasteAttachments: widget.pasteAttachments,
        hasClipboardMedia: widget.hasClipboardMedia,
        pasteClipboardMedia: widget.pasteClipboardMedia,
      );
    }
    if (_activeDesignLinkId == 'openspec') {
      return OpenSpecSddView(
        key: ObjectKey(widget.controller.store),
        controller: widget.controller,
        initialDomainId: _initialModelsDomainId,
        onBack: _popDesignBackTarget,
        onManageDomains: () => _selectDesignPage(
          'domain_management',
          pushCurrentToBackStack: true,
        ),
        onDomainChanged: (id) => _selectDesignDetail(id, null),
        pickDirectory: widget.pickDirectory,
      );
    }
    if (_activeDesignLinkId == 'systems_services') {
      return SystemsServicesView(
        key: ObjectKey(widget.controller.store),
        controller: widget.controller,
        initialDomainId: _initialModelsDomainId,
        initialServiceId: _initialServiceId,
        onBack: _popDesignBackTarget,
        onManageDomains: () => _selectDesignPage(
          'domain_management',
          pushCurrentToBackStack: true,
        ),
        onDomainChanged: (id) => _selectDesignDetail(id, null),
        onOpenEventStorming:
            (widget.controller.project == null ||
                !widget.controller.project!.isStageEnabled(
                  SpecForgeStage.eventStorming,
                ))
            ? null
            : () {
                setState(() {
                  _selectedRailIndex = 0;
                  _activeSpecLinkId = 'wizard';
                  _activeDesignLinkId = null;
                  _designDetail = null;
                  _designBackStack.clear();
                  _initialContextMapStage = null;
                });
                widget.controller.goToStage(SpecForgeStage.eventStorming);
              },
        onOpenAdr: (domainId, adrId) => _selectDesignPage(
          'architecture_decisions',
          initialDomainId: adrId != null ? null : domainId,
          initialAdrId: adrId,
          pushCurrentToBackStack: true,
        ),
        onJumpToBusinessRule: (target) =>
            unawaited(_jumpToCapabilityBusinessRule(target)),
        onJumpToUseCase: (target) {
          widget.controller.setUseCaseOrchestrationActiveTab(
            target.domainId,
            UseCaseOrchestrationTab.useCases,
          );
          widget.controller.triggerFocusHighlight(
            'usecase:${target.useCaseId}',
          );
          _selectDesignPage(
            'usecase_orchestration',
            initialDomainId: target.domainId,
            pushCurrentToBackStack: true,
          );
        },
        navigationController: _systemsServicesNavController,
        pickAttachments: widget.pickAttachments,
        pasteAttachments: widget.pasteAttachments,
        hasClipboardMedia: widget.hasClipboardMedia,
        pasteClipboardMedia: widget.pasteClipboardMedia,
      );
    }
    if (_activeDesignLinkId == 'architecture_decisions') {
      return AdrManagementView(
        key: ObjectKey(widget.controller.store),
        controller: widget.controller,
        initialDomainId: _initialModelsDomainId,
        initialSelectedAdrId: _initialAdrId,
        onBack: _popDesignBackTarget,
        pickAttachments: widget.pickAttachments,
        pasteAttachments: widget.pasteAttachments,
        hasClipboardMedia: widget.hasClipboardMedia,
        pasteClipboardMedia: widget.pasteClipboardMedia,
      );
    }
    if (_activeDesignLinkId == 'context_map') {
      return ArchitectureContextMapView(
        key: ObjectKey(widget.controller.store),
        controller: widget.controller,
        initialDomainId: _initialModelsDomainId,
        initialStage: _initialContextMapStage,
        onBack: _popDesignBackTarget,
        onManageDomains: () => _selectDesignPage(
          'domain_management',
          pushCurrentToBackStack: true,
        ),
        onOpenSystemsServices: (domainId) => _selectDesignPage(
          'systems_services',
          initialDomainId: domainId,
          pushCurrentToBackStack: true,
        ),
        onOpenServiceCapabilities: (domainId, serviceId) => _selectDesignPage(
          'systems_services',
          initialDomainId: domainId,
          initialServiceId: serviceId,
          pushCurrentToBackStack: true,
        ),
        onOpenInboundEntryPoints:
            (domainId, serviceId, {searchQuery, protocolFilter}) {
              widget.controller.setActiveDesignDomainId(domainId);
              widget.controller.setActiveDesignBackendServiceId(
                domainId,
                serviceId,
              );
              _selectDesignPage(
                'inbound_entry_points',
                initialDomainId: domainId,
                initialServiceId: serviceId,
                initialSearchQuery: searchQuery,
                initialProtocolFilter: protocolFilter,
                pushCurrentToBackStack: true,
              );
            },
        onOpenOutboundMapping:
            (domainId, serviceId, {searchQuery, protocolFilter}) {
              widget.controller.setActiveDesignDomainId(domainId);
              widget.controller.setActiveDesignBackendServiceId(
                domainId,
                serviceId,
              );
              _selectDesignPage(
                'outbound_mapping',
                initialDomainId: domainId,
                initialServiceId: serviceId,
                initialSearchQuery: searchQuery,
                initialProtocolFilter: protocolFilter,
                pushCurrentToBackStack: true,
              );
            },
        onOpenAdr: (adrId) => _selectDesignPage(
          'architecture_decisions',
          initialAdrId: adrId,
          pushCurrentToBackStack: true,
        ),
        onOpenInPlan: ({domainId, boundedContextId, searchQuery}) =>
            _selectDesignPage(
              'architecture_plan',
              initialDomainId: domainId,
              initialBoundedContextId: boundedContextId,
              initialSearchQuery: searchQuery,
              pushCurrentToBackStack: true,
            ),
        pickAttachments: widget.pickAttachments,
        pasteAttachments: widget.pasteAttachments,
        hasClipboardMedia: widget.hasClipboardMedia,
        pasteClipboardMedia: widget.pasteClipboardMedia,
      );
    }
    if (_activeDesignLinkId == 'architecture_plan') {
      return ArchitecturePlanView(
        key: ObjectKey(widget.controller.store),
        controller: widget.controller,
        initialDomainId: _initialModelsDomainId,
        initialBoundedContextId: _initialPlanBoundedContextId,
        initialSearchQuery: _initialDesignSearchQuery,
        onBack: _popDesignBackTarget,
        historyController: _planHistoryController,
        onOpenDesignTarget: (target, domainId) {
          final pageId = switch (target) {
            PlanDesignTarget.domainManagement => 'domain_management',
            PlanDesignTarget.contextMap => 'context_map',
            PlanDesignTarget.systemsServices => 'systems_services',
            PlanDesignTarget.modelsContracts => 'models_contracts',
            PlanDesignTarget.valueObjects => 'value_objects',
            PlanDesignTarget.useCaseOrchestration => 'usecase_orchestration',
            PlanDesignTarget.inboundEntryPoints => 'inbound_entry_points',
            PlanDesignTarget.outboundMapping => 'outbound_mapping',
            PlanDesignTarget.frontDesignSystem => 'front_design_system',
          };
          _selectDesignPage(
            pageId,
            initialDomainId: domainId,
            pushCurrentToBackStack: true,
          );
        },
      );
    }
    if (_activeDesignLinkId == 'front_design_system') {
      return DesignSystemComponentsView(
        key: ObjectKey(widget.controller.store),
        controller: widget.controller,
        initialDomainId: _initialModelsDomainId,
        onBack: _popDesignBackTarget,
        onManageDomains: () => _selectDesignPage(
          'domain_management',
          pushCurrentToBackStack: true,
        ),
        onDomainChanged: (id) => _selectDesignDetail(id, null),
        pickAttachments: widget.pickAttachments,
        pasteAttachments: widget.pasteAttachments,
        hasClipboardMedia: widget.hasClipboardMedia,
        pasteClipboardMedia: widget.pasteClipboardMedia,
      );
    }
    if (_activeDesignLinkId == 'bff_screens') {
      void openWorkshop(
        String pageId,
        String domainId, {
        String? serviceId,
        String? searchQuery,
      }) {
        widget.controller.setActiveDesignDomainId(domainId);
        widget.controller.setActiveDesignBackendServiceId(domainId, serviceId);
        _selectDesignPage(
          pageId,
          initialDomainId: domainId,
          initialSearchQuery: searchQuery,
          pushCurrentToBackStack: true,
        );
      }

      return BffAggregationView(
        key: ObjectKey(widget.controller.store),
        controller: widget.controller,
        initialDomainId: _initialModelsDomainId,
        navigationController: _bffNavController,
        onManageDomains: () => _selectDesignPage(
          'domain_management',
          pushCurrentToBackStack: true,
        ),
        onDomainChanged: (id) => _selectDesignDetail(id, null),
        onOpenScreen: (domainId, screenId) => _selectDesignPage(
          'front_presentation',
          initialDomainId: domainId,
          initialFrontScreenId: screenId,
          pushCurrentToBackStack: true,
        ),
        onOpenInbound: (domainId, {serviceId, searchQuery}) => openWorkshop(
          'inbound_entry_points',
          domainId,
          serviceId: serviceId,
          searchQuery: searchQuery,
        ),
        onOpenOutbound: (domainId, {serviceId, searchQuery}) => openWorkshop(
          'outbound_mapping',
          domainId,
          serviceId: serviceId,
          searchQuery: searchQuery,
        ),
        onOpenUseCase: (domainId, useCaseId) {
          widget.controller.setUseCaseOrchestrationActiveTab(
            domainId,
            UseCaseOrchestrationTab.useCases,
          );
          if (useCaseId != null) {
            widget.controller.triggerFocusHighlight('usecase:$useCaseId');
          }
          _selectDesignPage(
            'usecase_orchestration',
            initialDomainId: domainId,
            pushCurrentToBackStack: true,
          );
        },
        onOpenContracts: (domainId) => _selectDesignPage(
          'models_contracts',
          initialDomainId: domainId,
          pushCurrentToBackStack: true,
        ),
        onOpenReverseFront: () => _selectDesignPage(
          'reverse_design_front',
          pushCurrentToBackStack: true,
        ),
      );
    }
    if (_activeDesignLinkId == 'front_presentation') {
      return FrontendScreensViewsView(
        key: ObjectKey(widget.controller.store),
        controller: widget.controller,
        initialDomainId: _initialModelsDomainId,
        initialScreenId: _initialFrontScreenId,
        onBack: _popDesignBackTarget,
        onManageDomains: () => _selectDesignPage(
          'domain_management',
          pushCurrentToBackStack: true,
        ),
        onDomainChanged: (id) => _selectDesignDetail(id, null),
        pickAttachments: widget.pickAttachments,
        pasteAttachments: widget.pasteAttachments,
        hasClipboardMedia: widget.hasClipboardMedia,
        pasteClipboardMedia: widget.pasteClipboardMedia,
      );
    }
    if (_activeDesignLinkId == 'front_navigation') {
      return FrontendNavigationGuardsView(
        key: ObjectKey(widget.controller.store),
        controller: widget.controller,
        initialDomainId: _initialModelsDomainId,
        onBack: _popDesignBackTarget,
        onManageDomains: () => _selectDesignPage(
          'domain_management',
          pushCurrentToBackStack: true,
        ),
        onDomainChanged: (id) => _selectDesignDetail(id, null),
        pickAttachments: widget.pickAttachments,
        pasteAttachments: widget.pasteAttachments,
        hasClipboardMedia: widget.hasClipboardMedia,
        pasteClipboardMedia: widget.pasteClipboardMedia,
      );
    }
    if (_activeDesignLinkId == 'domain_management') {
      return DomainManagementView(
        key: ObjectKey(widget.controller.store),
        controller: widget.controller,
        initialDomainId: _initialModelsDomainId,
        onDomainSelected: (id) => _selectDesignDetail(id, null),
        onOpenAdrWorkspace: (domainId) => _selectDesignPage(
          'architecture_decisions',
          initialDomainId: domainId,
          pushCurrentToBackStack: true,
        ),
        onOpenSystemsServices: (domainId) => _selectDesignPage(
          'systems_services',
          initialDomainId: domainId,
          pushCurrentToBackStack: true,
        ),
        onOpenServiceCapabilities: (domainId, serviceId) => _selectDesignPage(
          'systems_services',
          initialDomainId: domainId,
          initialServiceId: serviceId,
          pushCurrentToBackStack: true,
        ),
        onOpenContextMap: (domainId) => _selectDesignPage(
          'context_map',
          initialDomainId: domainId,
          pushCurrentToBackStack: true,
        ),
        showDeliveredFeatures: _showDeliveredFeatures,
        onOpenDeliveredFeature: (domainId, origin, pageId) =>
            unawaited(_openDeliveredFeature(domainId, origin, pageId)),
        pickAttachments: widget.pickAttachments,
        pasteAttachments: widget.pasteAttachments,
        hasClipboardMedia: widget.hasClipboardMedia,
        pasteClipboardMedia: widget.pasteClipboardMedia,
      );
    }
    if (_activeDesignLinkId == 'modeling_dictionary') {
      return ModelDictionaryView(
        controller: widget.controller,
        pickAttachments: widget.pickAttachments,
      );
    }
    if (_activeDesignLinkId == 'glossary_governance') {
      return GlossaryGovernanceView(
        key: ObjectKey(widget.controller.store),
        controller: widget.controller,
        onBack: _popDesignBackTarget,
        pickAttachments: widget.pickAttachments,
        pasteAttachments: widget.pasteAttachments,
        hasClipboardMedia: widget.hasClipboardMedia,
        pasteClipboardMedia: widget.pasteClipboardMedia,
      );
    }
    if (_activeDesignLinkId == 'reverse_design_backend_api') {
      return ReverseDesignBackendView(
        key: ValueKey(
          'design-reverse-backend-api-view-${_initialModelsDomainId ?? ''}-${_initialReverseDesignReverseSpecDir ?? ''}',
        ),
        controller: widget.controller,
        mcpController: _effectiveMcpServerController,
        onOpenMcpSettings: () => _selectRail(_railMcp),
        pickDirectory: widget.pickDirectory,
        pickAttachments: widget.pickAttachments,
        initialDomainId: _initialModelsDomainId,
        initialServiceId: _initialServiceId,
        initialIncludedPaths: _initialReverseDesignIncludedPaths,
        initialReverseSpecDirectory: _initialReverseDesignReverseSpecDir,
        onOpenWizard: (wizardId, domainId) => _selectDesignPage(
          wizardId,
          initialDomainId: domainId,
          pushCurrentToBackStack: true,
        ),
        onImported: (result, {required openWizardId}) {
          if (!mounted) return;
          if (openWizardId != null) {
            _selectDesignPage(
              openWizardId,
              initialDomainId: result.domainId,
              pushCurrentToBackStack: true,
            );
          }
          ScaffoldMessenger.maybeOf(context)
            ?..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text(
                  'Domaine « ${result.domainName} » pré-rempli : '
                  '${result.stats.formatCompactSummary()}.',
                ),
                behavior: SnackBarBehavior.floating,
              ),
            );
        },
      );
    }
    if (_activeDesignLinkId == 'reverse_design_front') {
      return ReverseDesignFrontView(
        key: ValueKey('design-reverse-front-view-${_initialModelsDomainId ?? ''}'),
        controller: widget.controller,
        mcpController: _effectiveMcpServerController,
        onOpenMcpSettings: () => _selectRail(_railMcp),
        pickDirectory: widget.pickDirectory,
        pickAttachments: widget.pickAttachments,
        initialDomainId: _initialModelsDomainId,
        onOpenWizard: (wizardId, domainId) => _selectDesignPage(
          wizardId,
          initialDomainId: domainId,
          pushCurrentToBackStack: true,
        ),
      );
    }
    return _buildDesignLinksView(context);
  }

  DesignLinksView _buildDesignLinksView(BuildContext context) {
    final activeProject = widget.controller.project;
    return DesignLinksView(
      key: const ValueKey('spec-forge-design-view'),
      sections: _resolveDesignLinkSections(activeProject),
      onOpenLandingPage: () => setState(() => _showLandingPage = true),
      onLinkTap: (item) {
        if (item.id == 'domain_management' ||
            item.id == 'systems_services' ||
            item.id == 'architecture_decisions' ||
            item.id == 'context_map' ||
            item.id == 'architecture_plan' ||
            item.id == 'modeling_dictionary' ||
            item.id == 'glossary_governance' ||
            item.id == 'models_contracts' ||
            item.id == 'value_objects' ||
            item.id == 'outbound_mapping' ||
            item.id == 'usecase_orchestration' ||
            item.id == 'inbound_entry_points' ||
            item.id == 'openspec' ||
            item.id == 'front_design_system' ||
            item.id == 'front_presentation' ||
            item.id == 'front_navigation' ||
            item.id == 'bff_screens' ||
            item.id == 'reverse_design_backend_api' ||
            item.id == 'reverse_design_front') {
          _selectDesignPage(item.id);
          return;
        }
        ScaffoldMessenger.maybeOf(context)
          ?..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text('${item.label} — bientôt disponible'),
              behavior: SnackBarBehavior.floating,
              duration: const Duration(seconds: 2),
            ),
          );
      },
    );
  }

  Widget _buildSpecContent(
    BuildContext context,
    SpecForgeProject? project,
    ColorScheme colors,
  ) {
    if (_activeSpecLinkId == 'remaining_work' && project != null) {
      return _buildRemainingWork(project);
    }
    if (_activeSpecLinkId == 'feature_closure' && project != null) {
      return FeatureClosureView(
        // La saisie est propre à une feature et survit dans `_closureDrafts`.
        key: ValueKey(
          'feature-closure-${project.id}-${project.activeFeatureId}',
        ),
        controller: widget.controller,
        draft: _closureDrafts.putIfAbsent((
          project.id,
          project.activeFeatureId,
        ), FeatureClosureDraft.new),
        canEdit: _effectivePrismController.value.canEdit,
        onFixAlert: _fixClosureAlert,
      );
    }
    if (_activeSpecLinkId == 'enterprise_rates') {
      return EnterpriseRateCardView(
        controller: widget.controller,
        pickAttachments: widget.pickAttachments,
      );
    }
    if (_activeSpecLinkId == 'company_glossary') {
      return CompanyGlossaryView(
        controller: widget.controller,
        pickAttachments: widget.pickAttachments,
        pasteAttachments: widget.pasteAttachments,
        hasClipboardMedia: widget.hasClipboardMedia,
        pasteClipboardMedia: widget.pasteClipboardMedia,
      );
    }
    if (_activeSpecLinkId == 'projects') {
      return IdeaLauncherView(
        controller: widget.controller,
        onProjectActivated: () => setState(() {
          _activeSpecLinkId = 'wizard';
          _wizardOpenedFromInitiatives = false;
        }),
        onOpenInitiatives: () => setState(() {
          _activeSpecLinkId = 'initiatives';
          _wizardOpenedFromInitiatives = false;
        }),
        onSelectWorkspace: () => _openWorkspaceSelector(context),
      );
    }
    if (_activeSpecLinkId == 'project_search') {
      return ProjectSearchView(
        controller: widget.controller,
        onProjectSelected: () => setState(() {
          _activeSpecLinkId = null;
          _wizardOpenedFromInitiatives = false;
          _lexiconReturnSpecLinkId = null;
        }),
        onOpenWizard: () => setState(() {
          _activeSpecLinkId = 'wizard';
          _wizardOpenedFromInitiatives = false;
          _lexiconReturnSpecLinkId = null;
        }),
        onOpenInitiatives: () => setState(() {
          _activeSpecLinkId = 'initiatives';
          _wizardOpenedFromInitiatives = false;
          _lexiconReturnSpecLinkId = null;
        }),
        onCreateNewProject: () => setState(() {
          _activeSpecLinkId = 'projects';
          _wizardOpenedFromInitiatives = false;
          _lexiconReturnSpecLinkId = null;
        }),
        pickAttachments: widget.pickAttachments,
        pasteAttachments: widget.pasteAttachments,
        hasClipboardMedia: widget.hasClipboardMedia,
        pasteClipboardMedia: widget.pasteClipboardMedia,
      );
    }
    if (_activeSpecLinkId == 'project_documentation' && project != null) {
      return ProjectDocumentationView(
        key: ObjectKey(widget.controller.store),
        controller: widget.controller,
        onOpenProjects: () => setState(() {
          _activeSpecLinkId = 'projects';
          _wizardOpenedFromInitiatives = false;
          _lexiconReturnSpecLinkId = null;
        }),
        pickDirectory: widget.pickDirectory,
        markdownViewerSurfaceBuilder: widget.markdownViewerSurfaceBuilder,
        markdownBrowserLauncher: widget.markdownBrowserLauncher,
      );
    }
    if (_activeSpecLinkId == 'initiatives' && project != null) {
      return ProjectInitiativesView(
        controller: widget.controller,
        onOpenSharedLexicon: () =>
            _openProjectLexicon(returnToLinkId: 'initiatives'),
        onOpenProjectAudit: () => setState(() {
          _wizardOpenedFromInitiatives = true;
          _lexiconReturnSpecLinkId = null;
          _activeSpecLinkId = 'project_audit';
        }),
        onGenerateUserStories: (initiative, feature) {
          _requestsNavController.requestOpenUserStoryWizard(
            projectId: project.id,
            initiativeId: initiative.id,
            featureId: feature.id,
          );
          _openSolutionDestination(SpecForgeSolutionDestination.buildBacklog);
        },
        onOpenWizard: (target) {
          setState(() {
            _wizardOpenedFromInitiatives = true;
            _lexiconReturnSpecLinkId = null;
            _activeSpecLinkId = switch (target) {
              SpecPortfolioWizardTarget.spec => 'wizard',
              SpecPortfolioWizardTarget.ux => 'ux_wizard',
              SpecPortfolioWizardTarget.qa => 'qa_wizard',
              SpecPortfolioWizardTarget.cost => 'cost_wizard',
            };
          });
        },
        pickAttachments: widget.pickAttachments,
        pasteAttachments: widget.pasteAttachments,
        pickDirectory: widget.pickDirectory,
        hasClipboardMedia: widget.hasClipboardMedia,
        pasteClipboardMedia: widget.pasteClipboardMedia,
        markdownViewerSurfaceBuilder: widget.markdownViewerSurfaceBuilder,
        markdownBrowserLauncher: widget.markdownBrowserLauncher,
      );
    }
    if (_activeSpecLinkId == 'project_lexicon' && project != null) {
      return _buildProjectLexiconWorkspace(project, colors);
    }
    if (_activeSpecLinkId == 'wizard' && project != null) {
      return _buildSpecWizard(project, colors);
    }
    if (_activeSpecLinkId == 'ux_wizard' && project != null) {
      return _buildUxWizard(project, colors);
    }
    if (_activeSpecLinkId == 'qa_wizard' && project != null) {
      return _buildQaWizard(project, colors);
    }
    if (_activeSpecLinkId == 'project_audit' && project != null) {
      return ProjectAuditView(
        controller: widget.controller,
        onContinueToCostWizard: widget.controller.isSending
            ? null
            : () => setState(() {
                _wizardOpenedFromInitiatives = false;
                _lexiconReturnSpecLinkId = null;
                _activeSpecLinkId = 'cost_wizard';
              }),
        onJumpToTarget: _handleProjectAuditJump,
        pickAttachments: widget.pickAttachments,
        pasteAttachments: widget.pasteAttachments,
        hasClipboardMedia: widget.hasClipboardMedia,
        pasteClipboardMedia: widget.pasteClipboardMedia,
      );
    }
    if (_activeSpecLinkId == 'si_impact' && project != null) {
      return ProjectSiImpactView(
        controller: widget.controller,
        onOpenFeatureImpactStage: (featureId) async {
          if (widget.controller.isSending) return;
          final current = widget.controller.project;
          if (current == null) return;
          _pushCurrentSpecBackTarget(
            tooltip: 'Retour à ${SpecLinksView.siImpactLabel}',
          );
          if (current.activeFeatureId != featureId &&
              current.featureById(featureId) != null) {
            await widget.controller.selectActiveFeature(featureId);
          }
          if (!mounted) return;
          final updated = widget.controller.project;
          if (updated != null &&
              !updated.isStageEnabled(SpecForgeStage.impactAnalysis)) {
            await widget.controller.setFeatureStageEnabled(
              featureId: updated.activeFeatureId,
              stage: SpecForgeStage.impactAnalysis,
              enabled: true,
            );
          }
          if (!mounted) return;
          await widget.controller.goToStage(SpecForgeStage.impactAnalysis);
          if (!mounted) return;
          setState(() => _activeSpecLinkId = 'wizard');
        },
        onContinueToCostWizard: widget.controller.isSending
            ? null
            : () => setState(() {
                _wizardOpenedFromInitiatives = false;
                _lexiconReturnSpecLinkId = null;
                _activeSpecLinkId = 'cost_wizard';
              }),
      );
    }
    if (_activeSpecLinkId == 'security_by_design' && project != null) {
      return SecurityByDesignView(
        controller: widget.controller,
        onOpenFeatureStage: (featureId, stage) async {
          if (widget.controller.isSending) return;
          _pushCurrentSpecBackTarget(
            tooltip: 'Retour à ${SpecLinksView.securityByDesignLabel}',
          );
          await _handleProjectAuditJump(
            featureId: featureId,
            targetWizard: 'spec',
            targetStageName: stage.name,
          );
        },
        onOpenEndpoints: (domainId) {
          widget.controller.setActiveDesignDomainId(domainId);
          _openSolutionDestination(SpecForgeSolutionDestination.designInboundEntryPoints);
        },
        pickAttachments: widget.pickAttachments,
        pasteAttachments: widget.pasteAttachments,
        hasClipboardMedia: widget.hasClipboardMedia,
        pasteClipboardMedia: widget.pasteClipboardMedia,
      );
    }
    if (_activeSpecLinkId == 'cost_wizard' && project != null) {
      return _buildCostWizard(project, colors);
    }
    if (_activeSpecLinkId == 'user_story_wizard') {
      return UserStoryWizardView(
        key: ValueKey(
          'spec-user-story-wizard-${project?.id ?? ''}-${project?.activeFeatureId ?? ''}',
        ),
        controller: widget.controller,
        backlogScope: RequestsBacklogScope.build,
        initialProjectId: project?.id,
        initialInitiativeId: project?.activeInitiative.id,
        initialFeatureId: project?.activeFeatureId,
        onOpenArtifact: _openArtifactNavigationTarget,
        pickDirectory: widget.pickDirectory,
        onCancel: () => setState(() => _activeSpecLinkId = null),
        onCreated: (created, {openEditorRequestId}) async {
          if (!mounted) return;
          setState(() => _activeSpecLinkId = null);
          if (created.isNotEmpty) {
            final currentUi = widget.controller.requestsUiStateFor(
              RequestsBacklogScope.build,
            );
            widget.controller.updateRunRequestsUiState(
              currentUi.copyWith(selectedRequestId: created.first.id),
              scope: RequestsBacklogScope.build,
            );
            _openSolutionDestination(SpecForgeSolutionDestination.buildBacklog);
            ScaffoldMessenger.maybeOf(context)
              ?..hideCurrentSnackBar()
              ..showSnackBar(
                SnackBar(
                  content: Text(
                    '${created.length} User Story(ies) créée(s) dans le Backlog de build.',
                  ),
                  behavior: SnackBarBehavior.floating,
                  duration: const Duration(seconds: 3),
                ),
              );
          }
        },
      );
    }
    if (_activeSpecLinkId == 'promote_to_design' && project != null) {
      if (_unpromotedObjectsProjectId == project.id) {
        return UnpromotedBusinessObjectsView(
          project: project,
          catalog: widget.controller.domainCatalog,
          onOpenObject: widget.controller.isSending
              ? null
              : (featureId, objectId) {
                  setState(() {
                    _unpromotedObjectsProjectId = null;
                    _promotionObjectFocus = (
                      projectId: project.id,
                      featureId: featureId,
                      objectId: objectId,
                    );
                  });
                  unawaited(widget.controller.selectActiveFeature(featureId));
                },
        );
      }
      final focus = _promotionObjectFocus;
      return PromoteBusinessObjectsView(
        key: ValueKey(
          'spec-promote-business-objects-${project.id}-${project.activeFeatureId}',
        ),
        controller: widget.controller,
        initialFocusedObjectId:
            focus != null &&
                focus.projectId == project.id &&
                focus.featureId == project.activeFeatureId
            ? focus.objectId
            : null,
        onCancel: () => setState(() => _activeSpecLinkId = null),
        onSubmittingChanged: (isSubmitting) {
          if (!mounted) return;
          setState(() {
            _pendingBusinessObjectPromotions += isSubmitting ? 1 : -1;
          });
        },
        onPromoted: (result) {
          if (!mounted) return;
          _handlePromotionCompleted(context, result);
        },
      );
    }
    if (_activeSpecLinkId == 'reverse_spec') {
      return ReverseEngineeringView(
        key: const ValueKey('spec-reverse-spec-view'),
        controller: widget.controller,
        mcpController: _effectiveMcpServerController,
        onOpenMcpSettings: () => _selectRail(_railMcp),
        pickDirectory: widget.pickDirectory,
        pickAttachments: widget.pickAttachments,
        onLaunchReverseDesignBackend:
            ({domainId, includedPaths, reverseSpecDirectory}) {
              if (!mounted) return;
              setState(() {
                _selectedRailIndex = _railDesign;
                _activeDesignLinkId = 'reverse_design_backend_api';
                _initialModelsDomainId = domainId;
                _initialServiceId = null;
                _initialReverseDesignIncludedPaths = includedPaths;
                _initialReverseDesignReverseSpecDir = reverseSpecDirectory;
              });
            },
        onProjectImported: (result, {required openInitiatives}) {
          if (!mounted) return;
          setState(() {
            _activeSpecLinkId = openInitiatives ? 'initiatives' : 'wizard';
            _wizardOpenedFromInitiatives = false;
          });
          final targetDomainId =
              widget.controller.activeDesignDomainId ??
              widget.controller.domainCatalog.domains.firstOrNull?.id;
          ScaffoldMessenger.maybeOf(context)
            ?..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text(
                  'Projet « ${result.project.name} » initialisé : '
                  '${result.stats.initiativesCount} initiative(s), '
                  '${result.stats.featuresCount} feature(s), '
                  '${result.stats.businessObjectsCount} objet(s), '
                  '${result.stats.businessRulesCount} RG, '
                  '${result.stats.openQuestionsCount} question(s), '
                  '${result.stats.gherkinScenariosCount} scénario(s) BDD.',
                ),
                action: SnackBarAction(
                  label: 'Reverse Design →',
                  onPressed: () {
                    if (!mounted) return;
                    setState(() {
                      _selectedRailIndex = _railDesign;
                      _activeDesignLinkId = 'reverse_design_backend_api';
                      _initialModelsDomainId = targetDomainId;
                      _initialServiceId = null;
                      _initialReverseDesignIncludedPaths = null;
                      _initialReverseDesignReverseSpecDir = 'reverse-spec';
                    });
                  },
                ),
                behavior: SnackBarBehavior.floating,
                duration: const Duration(seconds: 7),
              ),
            );
        },
      );
    }
    return ListenableBuilder(
      listenable: _effectiveWebPreviewServer,
      builder: (context, _) => _buildSpecLinksView(context, project),
    );
  }

  SpecLinksView _buildSpecLinksView(
    BuildContext context,
    SpecForgeProject? project,
  ) {
    return SpecLinksView(
      key: const ValueKey('spec-forge-spec-menu-view'),
      activeProject: project,
      companyGlossary: widget.controller.companyGlossary,
      modelPreferences: widget.controller.modelPreferences,
      domainCatalog: widget.controller.domainCatalog,
      recentProjectsCount: widget.controller.recentProjects.length,
      companyGlossaryTermsCount: widget.controller.companyGlossary.terms.length,
      enterpriseRateCardProfilesCount:
          widget.controller.enterpriseRateCard.profiles.length,
      webPreviewUri: _effectiveWebPreviewServer.previewUri,
      isWebPreviewLoading: _effectiveWebPreviewServer.isStarting,
      isWebPreviewLiveSyncEnabled: _effectiveWebPreviewServer.isLiveSyncEnabled,
      onToggleWebPreviewLiveSync: project == null
          ? null
          : () {
              unawaited(_effectiveWebPreviewServer.toggleLiveSync());
            },
      onFeatureSelected: widget.controller.isSending
          ? null
          : (feature) {
              unawaited(widget.controller.selectActiveFeature(feature.id));
            },
      onOpenLandingPage: () => setState(() => _showLandingPage = true),
      onLinkTap: (item) {
        if (item.id == 'browser_preview') {
          if (project == null) return;
          unawaited(_openProjectInBrowser(project));
          return;
        }
        if (item.id == 'projects' ||
            item.id == 'project_search' ||
            item.id == 'company_glossary' ||
            item.id == 'enterprise_rates' ||
            item.id == 'reverse_spec') {
          setState(() {
            _activeSpecLinkId = item.id;
            _wizardOpenedFromInitiatives = false;
            _lexiconReturnSpecLinkId = null;
          });
          return;
        }
        if (item.id == 'project_documentation' ||
            item.id == 'feature_closure') {
          if (project == null) return;
          setState(() {
            _activeSpecLinkId = item.id;
            _wizardOpenedFromInitiatives = false;
            _lexiconReturnSpecLinkId = null;
          });
          return;
        }
        if (item.id == 'user_story_wizard') {
          if (project == null && widget.controller.recentProjects.isEmpty) {
            ScaffoldMessenger.maybeOf(context)
              ?..hideCurrentSnackBar()
              ..showSnackBar(
                const SnackBar(
                  content: Text(
                    'Aucun projet / évolution actif — ouvrez ou créez un projet / évolution dans Projets / Évolutions',
                  ),
                  behavior: SnackBarBehavior.floating,
                  duration: Duration(seconds: 2),
                ),
              );
            return;
          }
          setState(() {
            _activeSpecLinkId = 'user_story_wizard';
            _wizardOpenedFromInitiatives = false;
            _lexiconReturnSpecLinkId = null;
          });
          return;
        }
        if (item.id == 'promote_to_design') {
          if (project == null) {
            ScaffoldMessenger.maybeOf(context)
              ?..hideCurrentSnackBar()
              ..showSnackBar(
                const SnackBar(
                  content: Text(
                    'Aucun projet / évolution actif — ouvrez ou créez un projet / évolution dans Projets / Évolutions',
                  ),
                  behavior: SnackBarBehavior.floating,
                  duration: Duration(seconds: 2),
                ),
              );
            return;
          }
          if (!widget.controller.isSending) {
            setState(() {
              _activeSpecLinkId = 'promote_to_design';
              _wizardOpenedFromInitiatives = false;
              _lexiconReturnSpecLinkId = null;
            });
          }
          return;
        }
        if (item.id == 'initiatives' ||
            item.id == 'project_lexicon' ||
            item.id == 'wizard' ||
            item.id == 'ux_wizard' ||
            item.id == 'qa_wizard' ||
            item.id == 'project_audit' ||
            item.id == 'si_impact' ||
            item.id == 'security_by_design' ||
            item.id == 'cost_wizard') {
          if (project != null) {
            setState(() {
              _wizardOpenedFromInitiatives = false;
              _lexiconReturnSpecLinkId = null;
              _specBackStack.clear();
              _activeSpecLinkId = item.id;
            });
            return;
          }
          ScaffoldMessenger.maybeOf(context)
            ?..hideCurrentSnackBar()
            ..showSnackBar(
              const SnackBar(
                content: Text(
                  'Aucun projet / évolution actif — ouvrez ou créez un projet / évolution dans Projets / Évolutions',
                ),
                behavior: SnackBarBehavior.floating,
                duration: Duration(seconds: 2),
              ),
            );
        }
      },
    );
  }

  Future<void> _handleProjectAuditJump({
    String? featureId,
    required String targetWizard,
    String? targetStageName,
    String? targetDomainId,
    String? focusObjectId,
  }) async {
    final project = widget.controller.project;
    if (project == null || widget.controller.isSending) return;

    if (targetWizard == 'design') {
      if (targetDomainId != null && targetDomainId.isNotEmpty) {
        widget.controller.setActiveDesignDomainId(targetDomainId);
      }
      setState(() {
        _selectedRailIndex = _railDesign;
        _activeDesignLinkId = 'models_contracts';
        _initialModelsDomainId = targetDomainId;
        _designDetail = null;
        _modelsNavController.reset();
      });
      return;
    }

    if (targetWizard == 'lexicon') {
      _openProjectLexicon(returnToLinkId: 'project_audit');
      return;
    }

    if (targetWizard == 'initiatives') {
      setState(() {
        _activeSpecLinkId = 'initiatives';
        _wizardOpenedFromInitiatives = false;
        _lexiconReturnSpecLinkId = null;
      });
      return;
    }

    if (featureId != null &&
        featureId.isNotEmpty &&
        project.activeFeatureId != featureId &&
        project.featureById(featureId) != null) {
      await widget.controller.selectActiveFeature(featureId);
    }
    if (!mounted) return;

    switch (targetWizard) {
      case 'spec':
        if (targetStageName != null && targetStageName.isNotEmpty) {
          final stage = SpecForgeStage.fromJson(targetStageName);
          if (widget.controller.project?.isStageEnabled(stage) ?? false) {
            await widget.controller.goToStage(stage);
          }
        }
        if (focusObjectId != null && focusObjectId.isNotEmpty) {
          widget.controller.focusBusinessObject(focusObjectId);
        }
        if (mounted) {
          setState(() => _activeSpecLinkId = 'wizard');
        }
      case 'ux':
        if (targetStageName != null && targetStageName.isNotEmpty) {
          final stage = UxForgeStage.fromJson(targetStageName);
          await widget.controller.goToUxStage(
            stage,
            navigationOnly: _isLifecyclePageReadOnlyForRole('ux_wizard'),
          );
        }
        if (mounted) {
          setState(() => _activeSpecLinkId = 'ux_wizard');
        }
      case 'qa':
        if (targetStageName != null && targetStageName.isNotEmpty) {
          final stage = QaForgeStage.fromJson(targetStageName);
          await widget.controller.goToQaStage(stage);
        }
        if (mounted) {
          setState(() => _activeSpecLinkId = 'qa_wizard');
        }
      case 'cost':
        setState(() => _activeSpecLinkId = 'cost_wizard');
    }
  }

  Widget _buildProjectLexiconWorkspace(
    SpecForgeProject project,
    ColorScheme colors,
  ) {
    final theme = Theme.of(context);
    return Column(
      key: const ValueKey('spec-project-lexicon-view'),
      children: [
        Container(
          key: const ValueKey('spec-project-lexicon-banner'),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            border: Border(bottom: BorderSide(color: colors.outlineVariant)),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: colors.primaryContainer,
                child: Icon(
                  Icons.menu_book_rounded,
                  size: 18,
                  color: colors.onPrimaryContainer,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Référentiel transverse — Lexique du projet / évolution « ${project.name} »',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Partagé entre toutes les initiatives & features (synchronisé avec l’étape 2 du Wizard sans modifier l’étape active).',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Chip(
                avatar: const Icon(Icons.layers_outlined, size: 15),
                label: Text('${project.lexicon.terms.length} terme(s)'),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              const dividerWidth = SpecSplitHandle.width;
              const collapsedRailWidth = 38.0;
              const minChatWidth = 240.0;
              const minWorkspaceWidth = 360.0;
              final totalWidth = constraints.maxWidth;
              final availableWidth = (totalWidth - dividerWidth).clamp(
                0.0,
                double.infinity,
              );
              final isCollapsed = _chatPaneFraction <= 0.0;
              final chatWidth = isCollapsed
                  ? 0.0
                  : (availableWidth <= minChatWidth + minWorkspaceWidth
                        ? availableWidth * _chatPaneFraction
                        : (availableWidth * _chatPaneFraction).clamp(
                            minChatWidth,
                            availableWidth - minWorkspaceWidth,
                          ));

              final split = SpecChatSplitRow(
                key: _lexiconSplitRowKey,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (isCollapsed)
                    Container(
                      key: const ValueKey(
                        'spec-project-lexicon-chat-collapsed',
                      ),
                      width: collapsedRailWidth,
                      color: colors.surfaceContainerLow,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Column(
                        children: [
                          IconButton(
                            key: const ValueKey('spec-chat-cycle-size-btn'),
                            visualDensity: VisualDensity.compact,
                            tooltip: 'Afficher le chat IA (50 %)',
                            onPressed: _cycleChatPaneSize,
                            icon: const Icon(Icons.chevron_right_rounded),
                          ),
                          const SizedBox(height: 8),
                          Icon(
                            Icons.chat_bubble_outline_rounded,
                            size: 16,
                            color: colors.onSurfaceVariant,
                          ),
                        ],
                      ),
                    )
                  else
                    SizedBox(
                      key: const ValueKey('spec-project-lexicon-chat-pane'),
                      width: chatWidth,
                      child: StageAiChatPane(
                        controller: widget.controller,
                        stageOverride: SpecForgeStage.lexicon,
                        isStandaloneProjectView: true,
                        chatWidthFraction: _chatPaneFraction,
                        onCycleChatSize: _cycleChatPaneSize,
                        pickAttachments: widget.pickAttachments,
                        pasteAttachments: widget.pasteAttachments,
                        hasClipboardMedia: widget.hasClipboardMedia,
                        pasteClipboardMedia: widget.pasteClipboardMedia,
                      ),
                    ),
                  SpecSplitHandle(
                    key: const ValueKey('spec-project-lexicon-split-handle'),
                    onDoubleTap: () => setState(() => _chatPaneFraction = 0.50),
                    onHorizontalDragDown: (details) {
                      final box =
                          _lexiconSplitRowKey.currentContext?.findRenderObject()
                              as RenderBox?;
                      if (box != null && !isCollapsed) {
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
                          _lexiconSplitRowKey.currentContext?.findRenderObject()
                              as RenderBox?;
                      if (box == null || availableWidth <= 0) return;
                      final localX = box
                          .globalToLocal(details.globalPosition)
                          .dx;
                      final nextWidth = localX - _chatDragOffset;
                      final minFrac =
                          availableWidth > minChatWidth + minWorkspaceWidth
                          ? (minChatWidth / availableWidth)
                          : 0.20;
                      final maxFrac =
                          availableWidth > minChatWidth + minWorkspaceWidth
                          ? ((availableWidth - minWorkspaceWidth) /
                                availableWidth)
                          : 0.72;
                      setState(() {
                        if (isCollapsed) {
                          if (nextWidth > 60) {
                            _chatPaneFraction = (nextWidth / availableWidth)
                                .clamp(minFrac, maxFrac);
                          }
                          return;
                        }
                        if (nextWidth < 140) {
                          _chatPaneFraction = 0.0;
                        } else {
                          _chatPaneFraction = (nextWidth / availableWidth)
                              .clamp(minFrac, maxFrac);
                        }
                      });
                    },
                  ),
                  Expanded(
                    child: LexiconEditorView(controller: widget.controller),
                  ),
                ],
              );
              return SpecChatFocusScope(
                scopeId: project.id,
                items: {
                  for (final term in project.lexicon.terms) term.id: term.term,
                },
                child: split,
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildSpecWizard(SpecForgeProject project, ColorScheme colors) {
    final stage = project.currentStage;
    final focusItems = switch (stage) {
      SpecForgeStage.vision => {
        for (final item in project.vision.personas) item.id: item.name,
      },
      SpecForgeStage.lexicon => {
        for (final item in project.lexicon.terms) item.id: item.term,
      },
      SpecForgeStage.specifications => {
        for (final item in project.cahierDesCharges.functionalRequirements)
          item.id: '${item.code} · ${item.title}',
        for (final item in project.cahierDesCharges.nonFunctionalRequirements)
          item.id: '${item.code} · ${item.title}',
        for (final item in project.cahierDesCharges.useCases)
          item.id: item.title,
      },
      SpecForgeStage.eventStorming => {
        for (final item in project.eventStorming.documents)
          item.id: item.meta.boundedContext,
      },
      SpecForgeStage.impactAnalysis => {
        for (final item in project.impactAnalysis.findings)
          item.id: '${item.code} · ${item.targetName}',
        for (final item in project.impactAnalysis.similarities)
          item.id: '${item.code} · ${item.title}',
      },
      SpecForgeStage.businessObjects => {
        for (final item in project.businessObjects) item.id: item.name,
      },
      SpecForgeStage.exampleMapping => {
        for (final item in project.exampleMappings)
          item.id: '${item.code} · ${item.title}',
      },
      SpecForgeStage.businessRules => {
        for (final item in project.businessRules)
          item.id: '${item.code} · ${item.title}',
      },
      _ => const <String, String>{},
    };
    final prism = _effectivePrismController.value;
    final showAiChat = _isSpecWizardNotionVisible(
      SpecWizardNotions.aiChatPane,
      prism,
    );
    final currentStageNotion = SpecWizardNotions.forStage(project.currentStage);
    final isCurrentStageHidden =
        currentStageNotion != null &&
        !_isSpecWizardNotionVisible(currentStageNotion, prism);
    final visibleStages = project.enabledSpecStages.where((stage) {
      final notionId = SpecWizardNotions.forStage(stage);
      return notionId == null || _isSpecWizardNotionVisible(notionId, prism);
    }).toList();

    return Column(
      children: [
        SpecWizardStepper(
          project: project,
          onSwitchToUxWizard: () =>
              setState(() => _activeSpecLinkId = 'ux_wizard'),
          onSwitchToQaWizard: () =>
              setState(() => _activeSpecLinkId = 'qa_wizard'),
          disabled: widget.controller.isSending,
          onSelectStage: (stage) => widget.controller.goToStage(
            stage,
            validateCurrent: stage.index > project.currentStage.index,
          ),
        ),
        if (isCurrentStageHidden)
          Container(
            key: const ValueKey('spec-wizard-hidden-stage-banner'),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: colors.secondaryContainer.withValues(alpha: 0.75),
              border: Border(bottom: BorderSide(color: colors.outlineVariant)),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.visibility_off_outlined,
                  size: 16,
                  color: colors.onSecondaryContainer,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'L’étape « ${project.currentStage.title} » est masquée dans la configuration du profil ${SpecForgeProfileKey.fromPrism(prism).label}.',
                    style: TextStyle(
                      fontSize: 12,
                      color: colors.onSecondaryContainer,
                    ),
                  ),
                ),
                if (visibleStages.isNotEmpty)
                  TextButton(
                    key: const ValueKey('spec-wizard-jump-visible-stage-btn'),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: widget.controller.isSending
                        ? null
                        : () => widget.controller.goToStage(
                            visibleStages.first,
                            validateCurrent: false,
                          ),
                    child: Text('Aller à ${visibleStages.first.shortLabel}'),
                  ),
              ],
            ),
          ),
        Expanded(
          child: !showAiChat
              ? _buildWorkspaceForStage(project.currentStage)
              : LayoutBuilder(
                  builder: (context, constraints) {
                    const dividerWidth = SpecSplitHandle.width;
                    const collapsedRailWidth = 38.0;
                    const minChatWidth = 240.0;
                    const minWorkspaceWidth = 360.0;
                    final totalWidth = constraints.maxWidth;
                    final availableWidth = (totalWidth - dividerWidth).clamp(
                      0.0,
                      double.infinity,
                    );
                    final isCollapsed = _chatPaneFraction <= 0.0;
                    final chatWidth = isCollapsed
                        ? 0.0
                        : (availableWidth <= minChatWidth + minWorkspaceWidth
                              ? availableWidth * _chatPaneFraction
                              : (availableWidth * _chatPaneFraction).clamp(
                                  minChatWidth,
                                  availableWidth - minWorkspaceWidth,
                                ));

                    Widget buildSplit(Widget workspace) => SpecChatSplitRow(
                      key: _splitRowKey,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (isCollapsed)
                          Container(
                            key: const ValueKey('spec-chat-collapsed-bar'),
                            width: collapsedRailWidth,
                            color: colors.surfaceContainerLow,
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Column(
                              children: [
                                IconButton(
                                  key: const ValueKey(
                                    'spec-chat-cycle-size-btn',
                                  ),
                                  visualDensity: VisualDensity.compact,
                                  tooltip: 'Afficher le chat IA (50 %)',
                                  onPressed: _cycleChatPaneSize,
                                  icon: const Icon(Icons.chevron_right_rounded),
                                ),
                                const SizedBox(height: 8),
                                Icon(
                                  Icons.chat_bubble_outline_rounded,
                                  size: 16,
                                  color: colors.onSurfaceVariant,
                                ),
                              ],
                            ),
                          )
                        else
                          SizedBox(
                            key: const ValueKey('spec-chat-pane'),
                            width: chatWidth,
                            child: StageAiChatPane(
                              controller: widget.controller,
                              chatWidthFraction: _chatPaneFraction,
                              onCycleChatSize: _cycleChatPaneSize,
                              pickAttachments: widget.pickAttachments,
                              pasteAttachments: widget.pasteAttachments,
                              hasClipboardMedia: widget.hasClipboardMedia,
                              pasteClipboardMedia: widget.pasteClipboardMedia,
                            ),
                          ),
                        SpecSplitHandle(
                          key: const ValueKey('spec-chat-split-handle'),
                          onDoubleTap: () =>
                              setState(() => _chatPaneFraction = 0.50),
                          onHorizontalDragDown: (details) {
                            final box =
                                _splitRowKey.currentContext?.findRenderObject()
                                    as RenderBox?;
                            if (box != null && !isCollapsed) {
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
                                _splitRowKey.currentContext?.findRenderObject()
                                    as RenderBox?;
                            if (box == null || availableWidth <= 0) return;
                            final localX = box
                                .globalToLocal(details.globalPosition)
                                .dx;
                            final nextWidth = localX - _chatDragOffset;
                            final minFrac =
                                availableWidth >
                                    minChatWidth + minWorkspaceWidth
                                ? (minChatWidth / availableWidth)
                                : 0.20;
                            final maxFrac =
                                availableWidth >
                                    minChatWidth + minWorkspaceWidth
                                ? ((availableWidth - minWorkspaceWidth) /
                                      availableWidth)
                                : 0.72;
                            setState(() {
                              if (isCollapsed) {
                                if (nextWidth > 60) {
                                  _chatPaneFraction =
                                      (nextWidth / availableWidth).clamp(
                                        minFrac,
                                        maxFrac,
                                      );
                                }
                                return;
                              }
                              if (nextWidth < 140) {
                                _chatPaneFraction = 0.0;
                              } else {
                                _chatPaneFraction = (nextWidth / availableWidth)
                                    .clamp(minFrac, maxFrac);
                              }
                            });
                          },
                        ),
                        Expanded(child: workspace),
                      ],
                    );
                    Widget buildFocused(
                      Widget workspace,
                      Map<String, String> items,
                    ) => SpecChatFocusScope(
                      scopeId: (project.id, project.activeFeatureId, stage),
                      items: items,
                      child: buildSplit(workspace),
                    );
                    return stage == SpecForgeStage.reviewExport
                        ? _buildWorkspaceForStage(
                            stage,
                            buildFocusedWorkspace: buildFocused,
                          )
                        : buildFocused(
                            _buildWorkspaceForStage(stage),
                            focusItems,
                          );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildWorkspaceForStage(
    SpecForgeStage stage, {
    SpecChatFocusWorkspaceBuilder? buildFocusedWorkspace,
  }) => switch (stage) {
    SpecForgeStage.lexicon => LexiconEditorView(
      controller: widget.controller,
      initialOnlyActiveFeature: true,
    ),
    SpecForgeStage.vision => VisionEditorView(controller: widget.controller),
    SpecForgeStage.specifications => SpecificationsEditorView(
      controller: widget.controller,
    ),
    SpecForgeStage.eventStorming => EventStormingEditorView(
      controller: widget.controller,
    ),
    SpecForgeStage.impactAnalysis => ImpactAnalysisEditorView(
      controller: widget.controller,
    ),
    SpecForgeStage.businessObjects => BusinessObjectsEditorView(
      controller: widget.controller,
    ),
    SpecForgeStage.exampleMapping => ExampleMappingEditorView(
      controller: widget.controller,
    ),
    SpecForgeStage.businessRules => BusinessRulesEditorView(
      controller: widget.controller,
    ),
    SpecForgeStage.reviewExport => ReviewExportView(
      controller: widget.controller,
      buildFocusedWorkspace: buildFocusedWorkspace,
    ),
  };

  void _handlePromotionCompleted(
    BuildContext context,
    PromotionExecutionResult result,
  ) {
    final details = <String>[
      if (result.createdCount > 0) '${result.createdCount} créé(s)',
      if (result.updatedCount > 0) '${result.updatedCount} mis à jour',
      if (result.skippedCount > 0) '${result.skippedCount} ignoré(s)',
    ];
    final summaryText = details.isEmpty
        ? 'Aucune modification appliquée.'
        : 'Promotion vers Design terminée (${details.join(', ')}).';
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(summaryText),
          behavior: SnackBarBehavior.floating,
          showCloseIcon: true,
          action: result.firstPromotedDomainId != null
              ? SnackBarAction(
                  label: 'Ouvrir dans Design',
                  onPressed: () {
                    final domainId = result.firstPromotedDomainId!;
                    widget.controller.setActiveDesignDomainId(domainId);
                    setState(() {
                      _selectedRailIndex = _railDesign;
                      _activeDesignLinkId = 'models_contracts';
                      _initialModelsDomainId = domainId;
                      _designDetail = null;
                      _modelsNavController.reset();
                    });
                  },
                )
              : null,
        ),
      );
  }

  Widget _buildUxWizard(SpecForgeProject project, ColorScheme colors) {
    final effectiveUxProject = widget.controller.effectiveUxProject ?? project;
    final ux = effectiveUxProject.uxSpec;
    final stage = project.uxSpec.currentStage;
    final focusItems = switch (stage) {
      UxForgeStage.userJourneys => {
        for (final item in ux.journeys) item.id: '${item.code} · ${item.name}',
      },
      UxForgeStage.iaNavigation => {
        for (final item in ux.navigation.routes)
          item.id: '${item.path} · ${item.title}',
      },
      UxForgeStage.appShell => {
        for (final item in ux.navigation.shells) item.id: item.name,
      },
      UxForgeStage.screenBlueprints => {
        for (final item in ux.screens) item.id: '${item.code} · ${item.name}',
      },
      UxForgeStage.documentBlueprints => {
        for (final item in ux.documents) item.id: '${item.code} · ${item.name}',
      },
      UxForgeStage.uxReviewExport => const <String, String>{},
    };
    return Column(
      key: const ValueKey('spec-forge-ux-wizard-view'),
      children: [
        UxWizardStepper(
          project: effectiveUxProject,
          rawProject: project,
          scopeMode: widget.controller.uxScopeMode,
          onScopeModeChanged: widget.controller.setUxScopeMode,
          onSwitchToSpecWizard: () =>
              setState(() => _activeSpecLinkId = 'wizard'),
          onSwitchToQaWizard: () =>
              setState(() => _activeSpecLinkId = 'qa_wizard'),
          disabled: widget.controller.isSending,
          onSelectStage: (stage) => widget.controller.goToUxStage(
            stage,
            validateCurrent: stage.index > project.uxSpec.currentStage.index,
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              const dividerWidth = SpecSplitHandle.width;
              const collapsedRailWidth = 38.0;
              const minChatWidth = 240.0;
              const minWorkspaceWidth = 360.0;
              final totalWidth = constraints.maxWidth;
              final availableWidth = (totalWidth - dividerWidth).clamp(
                0.0,
                double.infinity,
              );
              final isCollapsed = _chatPaneFraction <= 0.0;
              final chatWidth = isCollapsed
                  ? 0.0
                  : (availableWidth <= minChatWidth + minWorkspaceWidth
                        ? availableWidth * _chatPaneFraction
                        : (availableWidth * _chatPaneFraction).clamp(
                            minChatWidth,
                            availableWidth - minWorkspaceWidth,
                          ));

              Widget buildSplit(Widget workspace) => SpecChatSplitRow(
                key: _uxSplitRowKey,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (isCollapsed)
                    Container(
                      key: const ValueKey('ux-chat-collapsed-bar'),
                      width: collapsedRailWidth,
                      color: colors.surfaceContainerLow,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Column(
                        children: [
                          IconButton(
                            key: const ValueKey('ux-chat-expand-btn'),
                            visualDensity: VisualDensity.compact,
                            tooltip: 'Afficher le chat IA UX (50 %)',
                            onPressed: _cycleChatPaneSize,
                            icon: const Icon(Icons.chevron_right_rounded),
                          ),
                          const SizedBox(height: 8),
                          Icon(
                            Icons.chat_bubble_outline_rounded,
                            size: 16,
                            color: colors.onSurfaceVariant,
                          ),
                        ],
                      ),
                    )
                  else
                    SizedBox(
                      key: const ValueKey('ux-chat-pane'),
                      width: chatWidth,
                      child: UxStageAiChatPane(
                        controller: widget.controller,
                        chatWidthFraction: _chatPaneFraction,
                        onCycleChatSize: _cycleChatPaneSize,
                        pickAttachments: widget.pickAttachments,
                        pasteAttachments: widget.pasteAttachments,
                        hasClipboardMedia: widget.hasClipboardMedia,
                        pasteClipboardMedia: widget.pasteClipboardMedia,
                      ),
                    ),
                  SpecSplitHandle(
                    key: const ValueKey('ux-chat-split-handle'),
                    onDoubleTap: () => setState(() => _chatPaneFraction = 0.50),
                    onHorizontalDragDown: (details) {
                      final box =
                          _uxSplitRowKey.currentContext?.findRenderObject()
                              as RenderBox?;
                      if (box != null && !isCollapsed) {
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
                          _uxSplitRowKey.currentContext?.findRenderObject()
                              as RenderBox?;
                      if (box == null || availableWidth <= 0) return;
                      final localX = box
                          .globalToLocal(details.globalPosition)
                          .dx;
                      final nextWidth = localX - _chatDragOffset;
                      final minFrac =
                          availableWidth > minChatWidth + minWorkspaceWidth
                          ? (minChatWidth / availableWidth)
                          : 0.20;
                      final maxFrac =
                          availableWidth > minChatWidth + minWorkspaceWidth
                          ? ((availableWidth - minWorkspaceWidth) /
                                availableWidth)
                          : 0.72;
                      setState(() {
                        if (isCollapsed) {
                          if (nextWidth > 60) {
                            _chatPaneFraction = (nextWidth / availableWidth)
                                .clamp(minFrac, maxFrac);
                          }
                          return;
                        }
                        if (nextWidth < 140) {
                          _chatPaneFraction = 0.0;
                        } else {
                          _chatPaneFraction = (nextWidth / availableWidth)
                              .clamp(minFrac, maxFrac);
                        }
                      });
                    },
                  ),
                  Expanded(child: workspace),
                ],
              );
              Widget buildFocused(
                Widget workspace,
                Map<String, String> items,
              ) => SpecChatFocusScope(
                scopeId: (
                  project.id,
                  project.activeFeatureId,
                  widget.controller.uxScopeMode,
                  stage,
                ),
                items: items,
                child: buildSplit(workspace),
              );
              return stage == UxForgeStage.uxReviewExport
                  ? _buildWorkspaceForUxStage(
                      stage,
                      buildFocusedWorkspace: buildFocused,
                    )
                  : buildFocused(_buildWorkspaceForUxStage(stage), focusItems);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildWorkspaceForUxStage(
    UxForgeStage stage, {
    SpecChatFocusWorkspaceBuilder? buildFocusedWorkspace,
  }) {
    final activeFeatKey =
        '${widget.controller.project?.activeFeatureId ?? 'default'}:${widget.controller.uxScopeMode.name}';
    return switch (stage) {
      UxForgeStage.userJourneys => UxJourneysEditorView(
        key: ValueKey('ux-ws-journeys-$activeFeatKey'),
        controller: widget.controller,
      ),
      UxForgeStage.iaNavigation => UxNavigationEditorView(
        key: ValueKey('ux-ws-nav-$activeFeatKey'),
        controller: widget.controller,
      ),
      UxForgeStage.appShell => UxShellEditorView(
        key: ValueKey('ux-ws-shell-$activeFeatKey'),
        controller: widget.controller,
      ),
      UxForgeStage.screenBlueprints => UxScreensEditorView(
        key: ValueKey('ux-ws-screens-$activeFeatKey'),
        controller: widget.controller,
        onJumpToSpecStage: (targetStage, {objectId}) =>
            _jumpToSpecStageWithReturn(
              targetStage,
              objectId: objectId,
              returnTooltip: 'Retour à UX · Écrans, Zones & Interactions',
            ),
        onBeforeIntraUxNavigation: () => _pushCurrentSpecBackTarget(
          tooltip: 'Retour à UX · Écrans, Zones & Interactions',
        ),
      ),
      UxForgeStage.documentBlueprints => UxDocumentsEditorView(
        key: ValueKey('ux-ws-docs-$activeFeatKey'),
        controller: widget.controller,
        onJumpToSpecStage: (targetStage, {objectId}) =>
            _jumpToSpecStageWithReturn(
              targetStage,
              objectId: objectId,
              returnTooltip: 'Retour à UX · Documents & Éditions A4',
            ),
      ),
      UxForgeStage.uxReviewExport => UxReviewExportView(
        key: ValueKey('ux-ws-review-$activeFeatKey'),
        controller: widget.controller,
        buildFocusedWorkspace: buildFocusedWorkspace,
      ),
    };
  }

  Widget _buildQaWizard(SpecForgeProject project, ColorScheme colors) {
    final qa = project.qaSpec;
    final stage = qa.currentStage;
    final focusItems = switch (stage) {
      QaForgeStage.testFixtures => {
        for (final item in qa.fixtures) item.id: '${item.code} · ${item.name}',
      },
      QaForgeStage.gherkinFeatures => {
        for (final item in qa.features) item.id: '${item.code} · ${item.title}',
        for (final feature in qa.features)
          for (final scenario in feature.scenarios)
            SpecChatFocus.nestedItemId(feature.id, scenario.id):
                '${scenario.code} · ${scenario.title} (${feature.code})',
      },
      QaForgeStage.tddSuites => {
        for (final item in qa.tddSuites) item.id: '${item.code} · ${item.name}',
        for (final suite in qa.tddSuites)
          for (final testCase in suite.cases)
            SpecChatFocus.nestedItemId(suite.id, testCase.id):
                '${testCase.code} · ${testCase.title} (${suite.code})',
      },
      QaForgeStage.qaReviewExport => const <String, String>{},
    };
    final prism = _effectivePrismController.value;
    final showAiChat = _isQaWizardNotionVisible(
      QaWizardNotions.aiChatPane,
      prism,
    );
    final currentStageNotion = QaWizardNotions.forStage(
      project.qaSpec.currentStage,
    );
    final isCurrentStageHidden = !_isQaWizardNotionVisible(
      currentStageNotion,
      prism,
    );
    final visibleStages = QaForgeStage.values
        .where(
          (stage) =>
              _isQaWizardNotionVisible(QaWizardNotions.forStage(stage), prism),
        )
        .toList();

    return Column(
      key: const ValueKey('spec-forge-qa-wizard-view'),
      children: [
        QaWizardStepper(
          project: project,
          onSwitchToSpecWizard: () =>
              setState(() => _activeSpecLinkId = 'wizard'),
          onSwitchToUxWizard: () =>
              setState(() => _activeSpecLinkId = 'ux_wizard'),
          disabled: widget.controller.isSending,
          onSelectStage: (stage) => widget.controller.goToQaStage(
            stage,
            validateCurrent: stage.index > project.qaSpec.currentStage.index,
          ),
        ),
        if (isCurrentStageHidden)
          Container(
            key: const ValueKey('qa-wizard-hidden-stage-banner'),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: colors.secondaryContainer.withValues(alpha: 0.75),
              border: Border(bottom: BorderSide(color: colors.outlineVariant)),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.visibility_off_outlined,
                  size: 16,
                  color: colors.onSecondaryContainer,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'L’étape « ${project.qaSpec.currentStage.title} » est masquée dans la configuration du profil ${SpecForgeProfileKey.fromPrism(prism).label}.',
                    style: TextStyle(
                      fontSize: 12,
                      color: colors.onSecondaryContainer,
                    ),
                  ),
                ),
                if (visibleStages.isNotEmpty)
                  TextButton(
                    key: const ValueKey('qa-wizard-jump-visible-stage-btn'),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: widget.controller.isSending
                        ? null
                        : () => widget.controller.goToQaStage(
                            visibleStages.first,
                            validateCurrent: false,
                          ),
                    child: Text('Aller à ${visibleStages.first.shortLabel}'),
                  ),
              ],
            ),
          ),
        Expanded(
          child: !showAiChat
              ? _buildWorkspaceForQaStage(project.qaSpec.currentStage)
              : LayoutBuilder(
                  builder: (context, constraints) {
                    const dividerWidth = SpecSplitHandle.width;
                    const collapsedRailWidth = 38.0;
                    const minChatWidth = 240.0;
                    const minWorkspaceWidth = 360.0;
                    final totalWidth = constraints.maxWidth;
                    final availableWidth = (totalWidth - dividerWidth).clamp(
                      0.0,
                      double.infinity,
                    );
                    final isCollapsed = _chatPaneFraction <= 0.0;
                    final chatWidth = isCollapsed
                        ? 0.0
                        : (availableWidth <= minChatWidth + minWorkspaceWidth
                              ? availableWidth * _chatPaneFraction
                              : (availableWidth * _chatPaneFraction).clamp(
                                  minChatWidth,
                                  availableWidth - minWorkspaceWidth,
                                ));

                    Widget buildSplit(Widget workspace) => SpecChatSplitRow(
                      key: _qaSplitRowKey,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (isCollapsed)
                          Container(
                            key: const ValueKey('qa-chat-collapsed-bar'),
                            width: collapsedRailWidth,
                            color: colors.surfaceContainerLow,
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Column(
                              children: [
                                IconButton(
                                  key: const ValueKey('qa-chat-expand-btn'),
                                  visualDensity: VisualDensity.compact,
                                  tooltip:
                                      'Afficher le chat IA BDD / TDD (50 %)',
                                  onPressed: _cycleChatPaneSize,
                                  icon: const Icon(Icons.chevron_right_rounded),
                                ),
                                const SizedBox(height: 8),
                                Icon(
                                  Icons.chat_bubble_outline_rounded,
                                  size: 16,
                                  color: colors.onSurfaceVariant,
                                ),
                              ],
                            ),
                          )
                        else
                          SizedBox(
                            key: const ValueKey('qa-chat-pane'),
                            width: chatWidth,
                            child: QaStageAiChatPane(
                              controller: widget.controller,
                              chatWidthFraction: _chatPaneFraction,
                              onCycleChatSize: _cycleChatPaneSize,
                              pickAttachments: widget.pickAttachments,
                              pasteAttachments: widget.pasteAttachments,
                              hasClipboardMedia: widget.hasClipboardMedia,
                              pasteClipboardMedia: widget.pasteClipboardMedia,
                            ),
                          ),
                        SpecSplitHandle(
                          key: const ValueKey('qa-chat-split-handle'),
                          onDoubleTap: () =>
                              setState(() => _chatPaneFraction = 0.50),
                          onHorizontalDragDown: (details) {
                            final box =
                                _qaSplitRowKey.currentContext
                                        ?.findRenderObject()
                                    as RenderBox?;
                            if (box != null && !isCollapsed) {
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
                                _qaSplitRowKey.currentContext
                                        ?.findRenderObject()
                                    as RenderBox?;
                            if (box == null || availableWidth <= 0) return;
                            final localX = box
                                .globalToLocal(details.globalPosition)
                                .dx;
                            final nextWidth = localX - _chatDragOffset;
                            final minFrac =
                                availableWidth >
                                    minChatWidth + minWorkspaceWidth
                                ? (minChatWidth / availableWidth)
                                : 0.20;
                            final maxFrac =
                                availableWidth >
                                    minChatWidth + minWorkspaceWidth
                                ? ((availableWidth - minWorkspaceWidth) /
                                      availableWidth)
                                : 0.72;
                            setState(() {
                              if (isCollapsed) {
                                if (nextWidth > 60) {
                                  _chatPaneFraction =
                                      (nextWidth / availableWidth).clamp(
                                        minFrac,
                                        maxFrac,
                                      );
                                }
                                return;
                              }
                              if (nextWidth < 140) {
                                _chatPaneFraction = 0.0;
                              } else {
                                _chatPaneFraction = (nextWidth / availableWidth)
                                    .clamp(minFrac, maxFrac);
                              }
                            });
                          },
                        ),
                        Expanded(child: workspace),
                      ],
                    );
                    Widget buildFocused(
                      Widget workspace,
                      Map<String, String> items,
                    ) => SpecChatFocusScope(
                      scopeId: (project.id, project.activeFeatureId, stage),
                      items: items,
                      child: buildSplit(workspace),
                    );
                    return stage == QaForgeStage.qaReviewExport
                        ? _buildWorkspaceForQaStage(
                            stage,
                            buildFocusedWorkspace: buildFocused,
                          )
                        : buildFocused(
                            _buildWorkspaceForQaStage(stage),
                            focusItems,
                          );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildWorkspaceForQaStage(
    QaForgeStage stage, {
    SpecChatFocusWorkspaceBuilder? buildFocusedWorkspace,
  }) => switch (stage) {
    QaForgeStage.testFixtures => QaFixturesEditorView(
      controller: widget.controller,
    ),
    QaForgeStage.gherkinFeatures => QaGherkinEditorView(
      controller: widget.controller,
    ),
    QaForgeStage.tddSuites => QaTddEditorView(
      controller: widget.controller,
      onJumpToSpecStage: (targetStage, {objectId}) =>
          _jumpToSpecStageWithReturn(
            targetStage,
            objectId: objectId,
            returnTooltip: 'Retour à QA · Suites TDD',
          ),
    ),
    QaForgeStage.qaReviewExport => QaReviewExportView(
      controller: widget.controller,
      buildFocusedWorkspace: buildFocusedWorkspace,
      onContinueToProjectAudit: widget.controller.isSending
          ? null
          : () {
              final current = widget.controller.project;
              if (current != null) {
                final state = current.qaSpec.stageStateFor(
                  QaForgeStage.qaReviewExport,
                );
                if (state.status != SpecStageStatus.validated) {
                  widget.controller.updateQaSpec(
                    current.qaSpec.withStageState(
                      state.copyWith(status: SpecStageStatus.validated),
                    ),
                    recordUndo: false,
                  );
                }
              }
              setState(() => _activeSpecLinkId = 'project_audit');
            },
    ),
  };

  Widget _buildCostWizard(SpecForgeProject project, ColorScheme colors) {
    final effectiveCostProject =
        widget.controller.effectiveCostProject ?? project;
    final effectiveCostScope = widget.controller.effectiveCostScopeMode;
    final costSpec = effectiveCostProject.costSpec;
    final stage = costSpec.currentStage;
    final focusItems = switch (stage) {
      CostForgeStage.rateCardAssumptions => {
        for (final item in costSpec.profiles)
          item.id: '${item.code} · ${item.name}',
      },
      CostForgeStage.buildWbs => {
        for (final item in costSpec.wbsItems)
          item.id: '${item.code} · ${item.title}',
      },
      CostForgeStage.runOpex => {
        for (final item in costSpec.runItems)
          item.id: '${item.code} · ${item.name}',
      },
      CostForgeStage.tcoReviewExport => const <String, String>{},
    };
    return Column(
      key: const ValueKey('spec-forge-cost-wizard-view'),
      children: [
        CostWizardStepper(
          project: effectiveCostProject,
          rawProject: project,
          scopeMode: effectiveCostScope,
          onScopeModeChanged: widget.controller.setCostScopeMode,
          onSwitchToSpecWizard: () =>
              setState(() => _activeSpecLinkId = 'wizard'),
          onSwitchToUxWizard: () =>
              setState(() => _activeSpecLinkId = 'ux_wizard'),
          onSwitchToQaWizard: () =>
              setState(() => _activeSpecLinkId = 'qa_wizard'),
          disabled: widget.controller.isSending,
          onSelectStage: (stage) => widget.controller.goToCostStage(
            stage,
            validateCurrent:
                stage.index > effectiveCostProject.costSpec.currentStage.index,
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              const dividerWidth = SpecSplitHandle.width;
              const collapsedRailWidth = 38.0;
              const minChatWidth = 240.0;
              const minWorkspaceWidth = 360.0;
              final totalWidth = constraints.maxWidth;
              final availableWidth = (totalWidth - dividerWidth).clamp(
                0.0,
                double.infinity,
              );
              final isCollapsed = _chatPaneFraction <= 0.0;
              final chatWidth = isCollapsed
                  ? 0.0
                  : (availableWidth <= minChatWidth + minWorkspaceWidth
                        ? availableWidth * _chatPaneFraction
                        : (availableWidth * _chatPaneFraction).clamp(
                            minChatWidth,
                            availableWidth - minWorkspaceWidth,
                          ));

              Widget buildSplit(Widget workspace) => SpecChatSplitRow(
                key: _costSplitRowKey,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (isCollapsed)
                    Container(
                      key: const ValueKey('cost-chat-collapsed-bar'),
                      width: collapsedRailWidth,
                      color: colors.surfaceContainerLow,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Column(
                        children: [
                          IconButton(
                            key: const ValueKey('cost-chat-expand-btn'),
                            visualDensity: VisualDensity.compact,
                            tooltip:
                                'Afficher le chat IA FinOps / Coûts (50 %)',
                            onPressed: _cycleChatPaneSize,
                            icon: const Icon(Icons.chevron_right_rounded),
                          ),
                          const SizedBox(height: 8),
                          Icon(
                            Icons.chat_bubble_outline_rounded,
                            size: 16,
                            color: colors.onSurfaceVariant,
                          ),
                        ],
                      ),
                    )
                  else
                    SizedBox(
                      key: const ValueKey('cost-chat-pane'),
                      width: chatWidth,
                      child: CostStageAiChatPane(
                        controller: widget.controller,
                        chatWidthFraction: _chatPaneFraction,
                        onCycleChatSize: _cycleChatPaneSize,
                        pickAttachments: widget.pickAttachments,
                        pasteAttachments: widget.pasteAttachments,
                        hasClipboardMedia: widget.hasClipboardMedia,
                        pasteClipboardMedia: widget.pasteClipboardMedia,
                      ),
                    ),
                  SpecSplitHandle(
                    key: const ValueKey('cost-chat-split-handle'),
                    onDoubleTap: () => setState(() => _chatPaneFraction = 0.50),
                    onHorizontalDragDown: (details) {
                      final box =
                          _costSplitRowKey.currentContext?.findRenderObject()
                              as RenderBox?;
                      if (box != null && !isCollapsed) {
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
                          _costSplitRowKey.currentContext?.findRenderObject()
                              as RenderBox?;
                      if (box == null || availableWidth <= 0) return;
                      final localX = box
                          .globalToLocal(details.globalPosition)
                          .dx;
                      final nextWidth = localX - _chatDragOffset;
                      final minFrac =
                          availableWidth > minChatWidth + minWorkspaceWidth
                          ? (minChatWidth / availableWidth)
                          : 0.20;
                      final maxFrac =
                          availableWidth > minChatWidth + minWorkspaceWidth
                          ? ((availableWidth - minWorkspaceWidth) /
                                availableWidth)
                          : 0.72;
                      setState(() {
                        if (isCollapsed) {
                          if (nextWidth > 60) {
                            _chatPaneFraction = (nextWidth / availableWidth)
                                .clamp(minFrac, maxFrac);
                          }
                          return;
                        }
                        if (nextWidth < 140) {
                          _chatPaneFraction = 0.0;
                        } else {
                          _chatPaneFraction = (nextWidth / availableWidth)
                              .clamp(minFrac, maxFrac);
                        }
                      });
                    },
                  ),
                  Expanded(child: workspace),
                ],
              );
              Widget buildFocused(
                Widget workspace,
                Map<String, String> items,
              ) => SpecChatFocusScope(
                scopeId: (
                  project.id,
                  project.activeFeatureId,
                  effectiveCostScope,
                  stage,
                ),
                items: items,
                child: buildSplit(workspace),
              );
              return stage == CostForgeStage.tcoReviewExport
                  ? _buildWorkspaceForCostStage(
                      stage,
                      buildFocusedWorkspace: buildFocused,
                    )
                  : buildFocused(_buildWorkspaceForCostStage(stage), focusItems);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildWorkspaceForCostStage(
    CostForgeStage stage, {
    SpecChatFocusWorkspaceBuilder? buildFocusedWorkspace,
  }) => switch (stage) {
    CostForgeStage.rateCardAssumptions => CostAssumptionsEditorView(
      controller: widget.controller,
    ),
    CostForgeStage.buildWbs => CostWbsEditorView(controller: widget.controller),
    CostForgeStage.runOpex => CostRunEditorView(controller: widget.controller),
    CostForgeStage.tcoReviewExport => CostTcoReviewExportView(
      controller: widget.controller,
      buildFocusedWorkspace: buildFocusedWorkspace,
    ),
  };
}

class _AiSettingsAppBarButton extends StatefulWidget {
  const _AiSettingsAppBarButton({required this.controller});

  final SpecForgeController controller;

  @override
  State<_AiSettingsAppBarButton> createState() =>
      _AiSettingsAppBarButtonState();
}

class _AiSettingsAppBarButtonState extends State<_AiSettingsAppBarButton> {
  final MenuController _menuController = MenuController();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final provider = widget.controller.aiProvider;
    final mode = widget.controller.speedMode;
    final level = widget.controller.questioningLevel;

    return MenuAnchor(
      controller: _menuController,
      alignmentOffset: const Offset(0, 6),
      style: MenuStyle(
        padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
          EdgeInsets.zero,
        ),
        shape: WidgetStatePropertyAll<OutlinedBorder>(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: colors.outlineVariant),
          ),
        ),
      ),
      menuChildren: <Widget>[
        _AiSettingsPopoverPanel(controller: widget.controller),
      ],
      builder: (context, menuController, _) {
        return IconButton(
          key: const ValueKey('spec-appbar-ai-settings-btn'),
          tooltip:
              'Réglages IA — ${provider.shortLabel} : ${mode.label} · Questionnement : ${level.label}',
          visualDensity: VisualDensity.compact,
          iconSize: 20,
          icon: const Icon(Icons.auto_awesome_rounded),
          onPressed: () {
            if (menuController.isOpen) {
              menuController.close();
            } else {
              menuController.open();
            }
          },
        );
      },
    );
  }
}

class _AiSettingsPopoverPanel extends StatelessWidget {
  const _AiSettingsPopoverPanel({required this.controller});

  final SpecForgeController controller;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final theme = Theme.of(context);
        final colors = theme.colorScheme;
        final provider = controller.aiProvider;
        final mode = controller.speedMode;
        final level = controller.questioningLevel;

        return SizedBox(
          width: 320,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.auto_awesome_rounded,
                      size: 16,
                      color: colors.primary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Réglages IA',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      provider.shortLabel,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  'Niveau IA',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final m in VibeAiSpeedMode.values)
                      Tooltip(
                        message: m.tooltip,
                        child: ChoiceChip(
                          key: ValueKey('spec-ai-speed-mode-${m.name}'),
                          label: Text(m.label),
                          selected: m == mode,
                          visualDensity: VisualDensity.compact,
                          onSelected: (_) => controller.setSpeedMode(m),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  mode.tooltip,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const Divider(height: 20),
                Row(
                  children: [
                    const Icon(Icons.help_outline_rounded, size: 15),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Niveau de questionnement',
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      level.label,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                Slider(
                  key: const ValueKey('spec-ai-questioning-slider'),
                  value: level.index.toDouble(),
                  min: 0,
                  max: (VibeQuestioningLevel.values.length - 1).toDouble(),
                  divisions: VibeQuestioningLevel.values.length - 1,
                  label: level.label,
                  onChanged: (v) => controller.setQuestioningLevel(
                    VibeQuestioningLevel.fromSliderValue(v),
                  ),
                ),
                Text(
                  level.tooltip,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _RailDestinationButton extends StatelessWidget {
  const _RailDestinationButton({
    required this.selected,
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.onTap,
    this.buttonKey,
    this.badgeCount = 0,
    this.statusDotColor,
    this.tooltip,
  });

  final bool selected;
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final VoidCallback onTap;
  final Key? buttonKey;
  final int badgeCount;
  final Color? statusDotColor;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final iconWidget = Icon(
      selected ? selectedIcon : icon,
      size: 22,
      color: selected ? colors.onSecondaryContainer : colors.onSurfaceVariant,
    );
    return Tooltip(
      message: tooltip ?? label,
      child: InkWell(
        key: buttonKey,
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 52,
                height: 30,
                decoration: BoxDecoration(
                  color: selected
                      ? colors.secondaryContainer
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Center(
                  child: badgeCount > 0
                      ? Badge.count(count: badgeCount, child: iconWidget)
                      : statusDotColor != null
                      ? Badge(
                          backgroundColor: statusDotColor,
                          smallSize: 8,
                          child: iconWidget,
                        )
                      : iconWidget,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: selected ? colors.onSurface : colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SpecBackNavigationEntry {
  const _SpecBackNavigationEntry({
    required this.specLinkId,
    required this.tooltip,
    this.uxStage,
    this.qaStage,
    this.focusedJourneyId,
    this.focusedRouteId,
    this.focusedScreenId,
    this.focusedDocumentId,
    this.focusedScreenZone,
    this.focusedScreenTabIndex,
    this.designDomainId,
  });

  final String specLinkId;

  /// Domaine d'où la page a été ouverte : le retour y ramène.
  final String? designDomainId;
  final String tooltip;
  final UxForgeStage? uxStage;
  final QaForgeStage? qaStage;
  final String? focusedJourneyId;
  final String? focusedRouteId;
  final String? focusedScreenId;
  final String? focusedDocumentId;
  final UxLayoutZoneName? focusedScreenZone;
  final int? focusedScreenTabIndex;
}

class _DesignBackNavigationEntry {
  const _DesignBackNavigationEntry({
    required this.designLinkId,
    required this.tooltip,
    this.domainId,
    this.adrId,
    this.serviceId,
    this.contextMapStage,
    this.entryId,
    this.showEntryUsages = false,
  });

  final String designLinkId;
  final String tooltip;
  final String? domainId;
  final String? adrId;
  final String? serviceId;
  final ContextMapWizardStage? contextMapStage;
  final String? entryId;
  final bool showEntryUsages;
}

class _ActiveFeatureAppBarMenu extends StatelessWidget {
  const _ActiveFeatureAppBarMenu({
    required this.project,
    required this.disabled,
    required this.onManagePortfolio,
    required this.onSelectFeature,
    this.isWholeProjectSelected = false,
    this.wholeProjectOptionLabel,
    this.wholeProjectPillLabel,
    this.wholeProjectTooltipLabel,
    this.onSelectWholeProject,
    this.maxLabelWidth,
  });

  final SpecForgeProject project;
  final bool disabled;
  final VoidCallback onManagePortfolio;
  final ValueChanged<String> onSelectFeature;
  final bool isWholeProjectSelected;
  final String? wholeProjectOptionLabel;
  final String? wholeProjectPillLabel;
  final String? wholeProjectTooltipLabel;
  final VoidCallback? onSelectWholeProject;

  /// Largeur disponible pour le libellé complet de la feature ; `null` garde
  /// le code seul.
  final double? maxLabelWidth;

  static const String _manageActionValue = '__manage_portfolio__';
  static const String _wholeProjectActionValue = '__whole_project_scope__';

  /// Largeur en deçà de laquelle un libellé complet tronqué cède la place au code.
  static const double _minFullLabelWidth = 180;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final activeFeat = project.activeFeature;
    final labelStyle = theme.textTheme.labelMedium?.copyWith(
      fontWeight: FontWeight.w700,
      color: isWholeProjectSelected
          ? colors.onPrimaryContainer
          : colors.onSecondaryContainer,
    );
    final compactLabel = isWholeProjectSelected
        ? (wholeProjectPillLabel ?? 'Tout le projet')
        : (activeFeat.code.trim().isNotEmpty
              ? activeFeat.code.trim()
              : activeFeat.name);
    final available = maxLabelWidth;
    final showFullLabel =
        available != null &&
        !isWholeProjectSelected &&
        activeFeat.displayLabel != compactLabel &&
        (available >= _minFullLabelWidth ||
            SpecForgeBreadcrumb.textWidth(
                  context,
                  activeFeat.displayLabel,
                  labelStyle,
                ) <=
                available);
    final showWholeProject =
        wholeProjectOptionLabel != null && onSelectWholeProject != null;
    final maxMenuWidth = (MediaQuery.sizeOf(context).width - 32).clamp(
      280.0,
      640.0,
    );
    final minMenuWidth = maxMenuWidth < 420.0 ? maxMenuWidth : 420.0;

    return PopupMenuButton<String>(
      key: const ValueKey('spec-appbar-feature-switcher'),
      enabled: !disabled,
      constraints: BoxConstraints(
        minWidth: minMenuWidth,
        maxWidth: maxMenuWidth,
      ),
      tooltip: isWholeProjectSelected
          ? 'Portée active : ${wholeProjectTooltipLabel ?? 'Tout le projet (${project.name})'} — basculer vers une feature ou gérer les initiatives'
          : 'Feature active : ${activeFeat.displayLabel} — changer de feature ou gérer les initiatives',
      onSelected: (value) {
        if (value == _manageActionValue) {
          onManagePortfolio();
        } else if (value == _wholeProjectActionValue) {
          onSelectWholeProject?.call();
        } else {
          onSelectFeature(value);
        }
      },
      itemBuilder: (context) => <PopupMenuEntry<String>>[
        if (showWholeProject) ...[
          CheckedPopupMenuItem<String>(
            key: const ValueKey('spec-appbar-whole-project-scope-item'),
            value: _wholeProjectActionValue,
            checked: isWholeProjectSelected,
            child: Row(
              children: [
                Icon(Icons.layers_outlined, size: 17, color: colors.primary),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    wholeProjectOptionLabel!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: colors.primary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const PopupMenuDivider(),
        ],
        PopupMenuItem<String>(
          value: _manageActionValue,
          child: Row(
            children: [
              Icon(Icons.account_tree_rounded, size: 18, color: colors.primary),
              const SizedBox(width: 8),
              const Flexible(
                child: Text(
                  'Gérer les Initiatives & Features…',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        const PopupMenuDivider(),
        for (final init in project.initiatives) ...[
          PopupMenuItem<String>(
            enabled: false,
            height: 28,
            child: Text(
              init.displayLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: colors.primary,
              ),
            ),
          ),
          for (final feat in init.features)
            CheckedPopupMenuItem<String>(
              key: ValueKey('spec-appbar-feature-item-${feat.id}'),
              value: feat.id,
              checked:
                  !isWholeProjectSelected && feat.id == project.activeFeatureId,
              child: Text(
                feat.displayLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: isWholeProjectSelected
              ? colors.primaryContainer.withValues(alpha: 0.85)
              : colors.secondaryContainer.withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isWholeProjectSelected
                ? colors.primary.withValues(alpha: 0.55)
                : colors.secondary.withValues(alpha: 0.4),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isWholeProjectSelected
                  ? Icons.layers_outlined
                  : Icons.account_tree_rounded,
              size: 15,
              color: isWholeProjectSelected
                  ? colors.onPrimaryContainer
                  : colors.onSecondaryContainer,
            ),
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: showFullLabel ? available : 160,
              ),
              child: Text(
                showFullLabel ? activeFeat.displayLabel : compactLabel,
                key: const ValueKey('spec-appbar-feature-switcher-label'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: labelStyle,
              ),
            ),
            const SizedBox(width: 2),
            Icon(
              Icons.arrow_drop_down_rounded,
              size: 18,
              color: isWholeProjectSelected
                  ? colors.onPrimaryContainer
                  : colors.onSecondaryContainer,
            ),
          ],
        ),
      ),
    );
  }
}
