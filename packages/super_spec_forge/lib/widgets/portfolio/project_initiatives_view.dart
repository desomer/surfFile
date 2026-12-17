/// Page intermédiaire de gestion du portefeuille d'Initiatives et de Features
/// d'un projet ([ProjectInitiativesView]), point d'entrée vers les 4 Wizards.
library;

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../../models/cost/cost_forge_stage.dart';
import '../../models/enterprise_rate_card.dart';
import '../../models/qa/qa_forge_stage.dart';
import '../../models/spec_cahier_des_charges.dart';
import '../../models/spec_coherence_issue.dart';
import '../../models/spec_forge_page_visibility.dart';
import '../../models/spec_forge_project.dart';
import '../../models/spec_forge_stage.dart';
import '../../models/spec_initiative.dart';
import '../../models/ux/ux_forge_stage.dart';
import '../../services/cost_calculator.dart';
import '../../services/cost_project_aggregator.dart';
import '../../services/cross_feature_object_analyzer.dart';
import '../../services/exporters/spec_markdown_exporter.dart';
import '../../services/spec_forge_controller.dart';
import '../spec_anomaly_dialog.dart';
import '../spec_forge_prism_scope.dart';
import '../spec_split_handle.dart';
import '../rename_project_dialog.dart';
import '../reverse_spec_moderation_badge.dart';
import '../workspace/markdown_viewer_dialog.dart';
import 'portfolio_ai_chat_pane.dart';
import 'portfolio_brief_view.dart';

/// Cible d'ouverture de Wizard depuis une [SpecFeatureSpec].
enum SpecPortfolioWizardTarget {
  /// Wizard de spécification métier (8 étapes).
  spec,

  /// Wizard UX & Parcours (4 étapes).
  ux,

  /// Wizard BDD / Gherkin & TDD (4 étapes).
  qa,

  /// Wizard d'estimation de coût IT (4 étapes).
  cost,
}

/// Vue Desktop Maître / Détail listant les Initiatives et Features du projet actif,
/// avec assistant IA de découpage produit et lancement direct des 4 Wizards sur la feature choisie.
class ProjectInitiativesView extends StatefulWidget {
  /// Crée la vue intermédiaire connectée au [controller].
  const ProjectInitiativesView({
    required this.controller,
    required this.onOpenWizard,
    this.initialStep,
    this.onOpenSharedLexicon,
    this.onOpenProjectAudit,
    this.onGenerateUserStories,
    this.pickAttachments,
    this.pasteAttachments,
    this.pickDirectory,
    this.hasClipboardMedia,
    this.pasteClipboardMedia,
    this.markdownViewerSurfaceBuilder,
    this.markdownBrowserLauncher,
    super.key,
  });

  /// Contrôleur principal.
  final SpecForgeController controller;

  /// Callback appelé lorsqu'on ouvre l'un des 4 Wizards sur la feature sélectionnée.
  final ValueChanged<SpecPortfolioWizardTarget> onOpenWizard;

  /// Étape initiale affichée dans le wizard (par défaut : Brief pour un nouveau
  /// projet, Initiatives & Features lorsqu'un découpage existe déjà).
  final SpecPortfolioWizardStep? initialStep;

  /// Callback optionnel ouvrant directement le référentiel transverse « Lexique du projet » (hors stepper feature).
  final VoidCallback? onOpenSharedLexicon;

  /// Callback optionnel ouvrant directement l'étape transversale « Revue & Audit projet ».
  final VoidCallback? onOpenProjectAudit;

  /// Callback optionnel lançant le Wizard de génération de User Stories depuis
  /// une Feature (Spec + UX + Gherkin BDD) vers le Backlog de Build.
  final void Function(SpecInitiative initiative, SpecFeatureSpec feature)?
  onGenerateUserStories;

  /// Sélecteur optionnel de pièces jointes transmis au chat IA.
  final Future<List<VibeChatAttachment>> Function()? pickAttachments;

  /// Lecteur optionnel du presse-papiers transmis au chat IA.
  final Future<List<VibeChatAttachment>> Function()? pasteAttachments;

  /// Sélecteur optionnel de dossier transmis à l'étape Brief.
  final DirectoryPickerCallback? pickDirectory;

  /// Prédicat optionnel indiquant la présence d'un média dans le presse-papiers.
  final bool Function()? hasClipboardMedia;

  /// Lecteur optionnel d'images/fichiers du presse-papiers sur `Ctrl+V`.
  final Future<List<VibeChatAttachment>> Function()? pasteClipboardMedia;

  /// Constructeur optionnel pour remplacer la WebView dans le visualisateur Markdown (tests).
  final SpecMarkdownViewerSurfaceBuilder? markdownViewerSurfaceBuilder;

  /// Lanceur navigateur optionnel pour l'ouverture du `.html` généré (tests).
  final SpecMarkdownBrowserLauncher? markdownBrowserLauncher;

  @override
  State<ProjectInitiativesView> createState() => _ProjectInitiativesViewState();
}

class _ProjectInitiativesViewState extends State<ProjectInitiativesView> {
  static const double _defaultTreeWidth = 370.0;
  static const double _minTreeWidth = 240.0;
  static const double _minDetailWidth = 340.0;

  final GlobalKey _splitRowKey = GlobalKey();
  final GlobalKey _treeSplitRowKey = GlobalKey();
  double _chatPaneFraction = 0.30;
  double _chatDragOffset = SpecSplitHandle.width / 2;
  double _treeDragOffset = SpecSplitHandle.width / 2;

  String _searchQuery = '';
  SpecPortfolioStatus? _statusFilter;
  RequirementPriority? _priorityFilter;
  final Set<String> _collapsedInitiativeIds = <String>{};

  /// Lorsqu'il est non nul, le panneau droit affiche la fiche de cette initiative
  /// plutôt que la fiche de la feature active.
  String? _inspectedInitiativeId;

  late SpecPortfolioWizardStep _currentStep;
  late int _lastHandledPortfolioAiRevision;

  PortfolioCrossObjectSummary? _portfolioObjects;
  List<SpecInitiative>? _portfolioInitiativesSnapshot;
  String? _portfolioProjectId;
  bool _analyzingPortfolioObjects = false;
  int _portfolioAnalysisGeneration = 0;

  static bool _sameInitiativeRefs(
    List<SpecInitiative>? a,
    List<SpecInitiative> b,
  ) {
    if (a == null) return false;
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!identical(a[i], b[i])) return false;
    }
    return true;
  }

  @override
  void initState() {
    super.initState();
    final project = widget.controller.project;
    _currentStep =
        widget.initialStep ??
        (project != null && !project.hasSingleDefaultFeature
            ? SpecPortfolioWizardStep.initiatives
            : SpecPortfolioWizardStep.brief);
    _lastHandledPortfolioAiRevision =
        widget.controller.portfolioAiUpdateRevision;
    _syncPortfolioObjectsAnalysis(project, triggerSetState: false);
    widget.controller.addListener(_handleControllerChanged);
  }

  @override
  void didUpdateWidget(covariant ProjectInitiativesView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_handleControllerChanged);
      widget.controller.addListener(_handleControllerChanged);
      _lastHandledPortfolioAiRevision =
          widget.controller.portfolioAiUpdateRevision;
      _syncPortfolioObjectsAnalysis(
        widget.controller.project,
        triggerSetState: false,
      );
    } else {
      _syncStepFromAiUpdate(triggerSetState: false);
      _syncPortfolioObjectsAnalysis(
        widget.controller.project,
        triggerSetState: false,
      );
    }
  }

  @override
  void dispose() {
    _portfolioAnalysisGeneration++;
    widget.controller.removeListener(_handleControllerChanged);
    super.dispose();
  }

  void _handleControllerChanged() {
    _syncStepFromAiUpdate(triggerSetState: true);
    _syncPortfolioObjectsAnalysis(
      widget.controller.project,
      triggerSetState: true,
    );
  }

  void _syncPortfolioObjectsAnalysis(
    SpecForgeProject? project, {
    required bool triggerSetState,
  }) {
    if (project == null || project.totalFeatureCount <= 1) {
      final hadState =
          _portfolioObjects != null ||
          _analyzingPortfolioObjects ||
          _portfolioInitiativesSnapshot != null;
      _portfolioAnalysisGeneration++;
      _portfolioObjects = null;
      _portfolioInitiativesSnapshot = null;
      _portfolioProjectId = project?.id;
      _analyzingPortfolioObjects = false;
      if (triggerSetState && hadState && mounted) {
        setState(() {});
      }
      return;
    }

    final cached = CrossFeatureObjectAnalyzer.cachedPortfolioFor(project);
    if (cached != null) {
      final changed =
          !identical(_portfolioObjects, cached) || _analyzingPortfolioObjects;
      _portfolioObjects = cached;
      _portfolioInitiativesSnapshot = project.initiatives;
      _portfolioProjectId = project.id;
      _analyzingPortfolioObjects = false;
      if (triggerSetState && changed && mounted) {
        setState(() {});
      }
      return;
    }

    if (_analyzingPortfolioObjects &&
        _portfolioProjectId == project.id &&
        _sameInitiativeRefs(_portfolioInitiativesSnapshot, project.initiatives)) {
      return;
    }

    final initiativesSnapshot = project.initiatives;
    final projectChanged = _portfolioProjectId != project.id;
    _portfolioInitiativesSnapshot = initiativesSnapshot;
    _portfolioProjectId = project.id;

    if (project.totalFeatureCount <
        CrossFeatureObjectAnalyzer.isolateFeatureThreshold) {
      _portfolioAnalysisGeneration++;
      final summary = CrossFeatureObjectAnalyzer.analyzePortfolio(project);
      _portfolioObjects = summary;
      _analyzingPortfolioObjects = false;
      if (triggerSetState && mounted) {
        setState(() {});
      }
      return;
    }

    final gen = ++_portfolioAnalysisGeneration;
    if (projectChanged) {
      _portfolioObjects = null;
    }
    _analyzingPortfolioObjects = true;
    if (triggerSetState && mounted) {
      setState(() {});
    }

    unawaited(
      CrossFeatureObjectAnalyzer.analyzePortfolioAsync(project).then(
        (summary) {
          if (!mounted || gen != _portfolioAnalysisGeneration) return;
          setState(() {
            _portfolioObjects = summary;
            _portfolioInitiativesSnapshot = initiativesSnapshot;
            _analyzingPortfolioObjects = false;
          });
        },
        onError: (Object _, StackTrace _) {
          if (!mounted || gen != _portfolioAnalysisGeneration) return;
          setState(() => _analyzingPortfolioObjects = false);
        },
      ),
    );
  }

  void _syncStepFromAiUpdate({required bool triggerSetState}) {
    final rev = widget.controller.portfolioAiUpdateRevision;
    if (rev == _lastHandledPortfolioAiRevision) return;
    final isAdvance = rev > _lastHandledPortfolioAiRevision;
    _lastHandledPortfolioAiRevision = rev;
    if (!isAdvance) return;
    if (_currentStep == SpecPortfolioWizardStep.initiatives) return;
    if (triggerSetState) {
      if (!mounted) return;
      setState(() => _currentStep = SpecPortfolioWizardStep.initiatives);
    } else {
      _currentStep = SpecPortfolioWizardStep.initiatives;
    }
  }

  void _ensureChatVisible() {
    if (_chatPaneFraction <= 0.0) {
      setState(() => _chatPaneFraction = 0.30);
    }
  }

  void _toggleChatPane() {
    setState(() {
      _chatPaneFraction = _chatPaneFraction <= 0.0 ? 0.30 : 0.0;
    });
  }

  bool _matchesFeature(SpecFeatureSpec feat, SpecInitiative parentInit) {
    if (_statusFilter != null && feat.effectiveStatus != _statusFilter) {
      return false;
    }
    if (_priorityFilter != null && feat.priority != _priorityFilter) {
      return false;
    }
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return true;
    return feat.code.toLowerCase().contains(q) ||
        feat.name.toLowerCase().contains(q) ||
        feat.description.toLowerCase().contains(q) ||
        feat.targetRelease.toLowerCase().contains(q) ||
        parentInit.code.toLowerCase().contains(q) ||
        parentInit.name.toLowerCase().contains(q);
  }

  static ({
    double totalDays,
    double totalBuildCost,
    double monthlyRun,
    String currencyCode,
    int pricedFeatures,
  })
  _computeMacroCost(Iterable<SpecFeatureSpec> features) {
    var totalDays = 0.0;
    var totalBuild = 0.0;
    var monthlyRun = 0.0;
    var pricedCount = 0;
    var currency = CostCurrency.eur;
    for (final feat in features) {
      final cs = feat.costSpec;
      if (cs.wbsItems.isEmpty && cs.runItems.isEmpty) continue;
      final summary = CostCalculator.compute(cs);
      if (pricedCount == 0) currency = summary.currency;
      totalDays += summary.fullLot.effectiveTotalDays;
      totalBuild += summary.fullLot.effectiveTotalCost;
      monthlyRun += summary.monthlyRunYear1;
      pricedCount++;
    }
    return (
      totalDays: totalDays,
      totalBuildCost: totalBuild,
      monthlyRun: monthlyRun,
      currencyCode: currency.symbol,
      pricedFeatures: pricedCount,
    );
  }

  static String _safeExportName(String raw) {
    final cleaned = raw
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_-]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return cleaned.isEmpty ? 'projet' : cleaned;
  }

  Future<void> _openFeatureCahierDesChargesPreview(
    BuildContext context,
    SpecForgeProject project,
    SpecFeatureSpec feature,
  ) {
    final scopedProject = project.activeFeatureId == feature.id
        ? project
        : project.selectFeature(feature.id);
    final markdown = SpecMarkdownExporter.export(
      scopedProject,
      companyGlossary: widget.controller.companyGlossary,
    );
    final isSingleDefault = project.hasSingleDefaultFeature;
    final title = isSingleDefault
        ? 'Dossier de spécification — ${project.name}'
        : 'Dossier de spécification — ${project.name} › ${feature.displayLabel}';
    final featureStem = _safeExportName(
      feature.code.isNotEmpty ? feature.code : feature.name,
    );
    final filenameStem = isSingleDefault
        ? '${_safeExportName(project.name)}_cdc'
        : '${_safeExportName(project.name)}_${featureStem}_cdc';
    return showSpecMarkdownViewerDialog(
      context,
      markdown: markdown,
      title: title,
      filenameStem: filenameStem,
      exportDirectory: Directory(
        '${widget.controller.store.rootDirectory.path}${Platform.pathSeparator}exports${Platform.pathSeparator}${_safeExportName(project.id)}',
      ),
      openInBrowser: widget.markdownBrowserLauncher,
      surfaceBuilder: widget.markdownViewerSurfaceBuilder,
    );
  }

  Future<void> _showInitiativeDialog(
    BuildContext context, {
    SpecInitiative? existing,
  }) async {
    final project = widget.controller.project;
    if (project == null) return;

    final result = await showDialog<_InitiativeDialogResult>(
      context: context,
      builder: (_) => _PortfolioInitiativeDialog(
        existing: existing,
        defaultCode: existing?.code ?? project.nextInitiativeCode(),
      ),
    );
    if (result == null || !mounted) return;

    if (existing == null) {
      final created = await widget.controller.addInitiative(
        code: result.code,
        name: result.name,
        description: result.description,
        owner: result.owner,
        targetTimeframe: result.targetTimeframe,
        priority: result.priority,
        status: result.status,
        createInitialFeature: result.createFirstFeature,
      );
      if (created != null && mounted) {
        setState(() {
          _inspectedInitiativeId = result.createFirstFeature
              ? null
              : created.id;
        });
      }
    } else {
      await widget.controller.updateInitiativeMetadata(
        initiativeId: existing.id,
        code: result.code,
        name: result.name,
        description: result.description,
        owner: result.owner,
        targetTimeframe: result.targetTimeframe,
        priority: result.priority,
        status: result.status,
      );
    }
  }

  Future<void> _showRenameProjectDialog(
    BuildContext context,
    SpecForgeProject project,
  ) async {
    final nextName = await showRenameProjectDialog(
      context,
      currentName: project.name,
      keyPrefix: 'portfolio-rename-project',
    );
    if (nextName == null || !mounted) return;
    await widget.controller.renameProject(
      projectId: project.id,
      name: nextName,
    );
  }

  Future<void> _showFeatureDialog(
    BuildContext context, {
    SpecFeatureSpec? existing,
    String? initialInitiativeId,
  }) async {
    final project = widget.controller.project;
    if (project == null) return;

    final defaultInitId =
        initialInitiativeId ??
        (existing != null
            ? project.initiativeOfFeature(existing.id)?.id
            : null) ??
        project.activeInitiative.id;

    final result = await showDialog<_FeatureDialogResult>(
      context: context,
      builder: (_) => _PortfolioFeatureDialog(
        initiatives: project.initiatives,
        existing: existing,
        initialInitiativeId: defaultInitId,
        defaultCode: existing?.code ?? project.nextFeatureCode(),
      ),
    );
    if (result == null || !mounted) return;

    if (existing == null) {
      final created = await widget.controller.addFeature(
        initiativeId: result.initiativeId,
        code: result.code,
        name: result.name,
        description: result.description,
        targetRelease: result.targetRelease,
        priority: result.priority,
        status: result.status,
        disabledSpecStages: result.disabledSpecStages,
      );
      if (created != null && mounted) {
        setState(() {
          _inspectedInitiativeId = null;
          _collapsedInitiativeIds.remove(result.initiativeId);
        });
      }
    } else {
      await widget.controller.updateFeatureMetadata(
        featureId: existing.id,
        targetInitiativeId: result.initiativeId,
        code: result.code,
        name: result.name,
        description: result.description,
        targetRelease: result.targetRelease,
        priority: result.priority,
        status: result.status,
        disabledSpecStages: result.disabledSpecStages,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final project = widget.controller.project;
    if (project == null) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final inspectedInitiative = _inspectedInitiativeId == null
        ? null
        : project.initiativeById(_inspectedInitiativeId);
    final portfolioObjects = project.totalFeatureCount > 1
        ? (CrossFeatureObjectAnalyzer.cachedPortfolioFor(project) ??
              _portfolioObjects)
        : null;
    bool isVisible(String notionId) =>
        SpecForgePageVisibilityScope.isNotionVisible(
          context,
          descriptor: SpecForgePageVisibilityCatalog.initiatives,
          notionId: notionId,
        );
    final showStepBrief = isVisible(InitiativesPageNotions.stepBrief);
    final showStepInitiatives = isVisible(
      InitiativesPageNotions.stepInitiatives,
    );
    final showAiChatPane = isVisible(InitiativesPageNotions.aiChatPane);
    final effectiveStep =
        (_currentStep == SpecPortfolioWizardStep.brief &&
            !showStepBrief &&
            showStepInitiatives)
        ? SpecPortfolioWizardStep.initiatives
        : (_currentStep == SpecPortfolioWizardStep.initiatives &&
              !showStepInitiatives &&
              showStepBrief)
        ? SpecPortfolioWizardStep.brief
        : _currentStep;

    return KeyedSubtree(
      key: const ValueKey('spec-project-initiatives-view'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildProjectHeader(context, theme, colors, project),
          const Divider(height: 1),
          if (showStepBrief || showStepInitiatives)
            PortfolioWizardStepper(
              project: project,
              currentStep: effectiveStep,
              showBriefStep: showStepBrief,
              showInitiativesStep: showStepInitiatives,
              onSelectStep: (step) => setState(() => _currentStep = step),
            ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                const dividerWidth = SpecSplitHandle.width;
                const collapsedRailWidth = 38.0;
                const minChatWidth = 260.0;
                const minWorkspaceWidth = 640.0;
                final totalWidth = constraints.maxWidth;
                final availableWidth =
                    (totalWidth - (showAiChatPane ? dividerWidth : 0.0)).clamp(
                      0.0,
                      double.infinity,
                    );
                final isCollapsed = !showAiChatPane || _chatPaneFraction <= 0.0;
                final chatWidth = isCollapsed
                    ? 0.0
                    : (availableWidth <= minChatWidth + minWorkspaceWidth
                          ? availableWidth * _chatPaneFraction
                          : (availableWidth * _chatPaneFraction).clamp(
                              minChatWidth,
                              availableWidth - minWorkspaceWidth,
                            ));

                return SpecChatSplitRow(
                  key: _splitRowKey,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (showAiChatPane) ...[
                      if (isCollapsed)
                        Container(
                          key: const ValueKey('portfolio-chat-collapsed-bar'),
                          width: collapsedRailWidth,
                          color: colors.surfaceContainerLow,
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Column(
                            children: [
                              IconButton(
                                key: const ValueKey(
                                  'portfolio-chat-expand-btn',
                                ),
                                visualDensity: VisualDensity.compact,
                                tooltip:
                                    'Ouvrir le chat IA de découpage produit',
                                onPressed: _toggleChatPane,
                                icon: const Icon(Icons.chevron_right_rounded),
                              ),
                              const SizedBox(height: 8),
                              Icon(
                                Icons.account_tree_rounded,
                                size: 16,
                                color: colors.onSurfaceVariant,
                              ),
                            ],
                          ),
                        )
                      else
                        SizedBox(
                          key: const ValueKey('portfolio-chat-pane'),
                          width: chatWidth,
                          child: PortfolioAiChatPane(
                            controller: widget.controller,
                            onCollapse: _toggleChatPane,
                            pickAttachments: widget.pickAttachments,
                            pasteAttachments: widget.pasteAttachments,
                            hasClipboardMedia: widget.hasClipboardMedia,
                            pasteClipboardMedia: widget.pasteClipboardMedia,
                          ),
                        ),
                      SpecSplitHandle(
                        key: const ValueKey('portfolio-chat-split-handle'),
                        onDoubleTap: () =>
                            setState(() => _chatPaneFraction = 0.30),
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
                              availableWidth > minChatWidth + minWorkspaceWidth
                              ? (minChatWidth / availableWidth)
                              : 0.20;
                          final maxFrac =
                              availableWidth > minChatWidth + minWorkspaceWidth
                              ? ((availableWidth - minWorkspaceWidth) /
                                    availableWidth)
                              : 0.55;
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
                    ],
                    Expanded(
                      child: effectiveStep == SpecPortfolioWizardStep.brief
                          ? PortfolioBriefWorkspace(
                              controller: widget.controller,
                              onGoToInitiatives: () => setState(
                                () => _currentStep =
                                    SpecPortfolioWizardStep.initiatives,
                              ),
                              onEnsureChatVisible: _ensureChatVisible,
                              pickAttachments: widget.pickAttachments,
                              pasteAttachments: widget.pasteAttachments,
                              pickDirectory: widget.pickDirectory,
                            )
                          : LayoutBuilder(
                              builder: (context, workspaceConstraints) {
                          const treeDividerWidth = SpecSplitHandle.width;
                          final workspaceAvailableWidth =
                              (workspaceConstraints.maxWidth - treeDividerWidth)
                                  .clamp(0.0, double.infinity);
                          final minTree =
                              workspaceAvailableWidth >
                                  _minTreeWidth + _minDetailWidth
                              ? _minTreeWidth
                              : workspaceAvailableWidth * 0.25;
                          final maxTree =
                              workspaceAvailableWidth >
                                  _minTreeWidth + _minDetailWidth
                              ? (workspaceAvailableWidth - _minDetailWidth)
                              : workspaceAvailableWidth * 0.65;
                          final storedTreeWidth =
                              widget.controller.panelWidth(
                                SpecForgeController.portfolioTreePanelKey,
                              ) ??
                              _defaultTreeWidth;
                          final double treeWidth = workspaceAvailableWidth <= 0
                              ? 0.0
                              : storedTreeWidth
                                    .clamp(
                                      minTree,
                                      math.max<double>(minTree, maxTree),
                                    )
                                    .toDouble();

                          return Row(
                            key: _treeSplitRowKey,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              SizedBox(
                                key: const ValueKey('portfolio-tree-pane'),
                                width: treeWidth,
                                child: _buildPortfolioTreePane(
                                  context,
                                  theme,
                                  colors,
                                  project,
                                  inspectedInitiative,
                                  portfolioObjects,
                                ),
                              ),
                              SpecSplitHandle(
                                key: const ValueKey(
                                  'portfolio-tree-split-handle',
                                ),
                                onDoubleTap: () => setState(() {
                                  unawaited(
                                    widget.controller.clearPanelWidth(
                                      SpecForgeController.portfolioTreePanelKey,
                                    ),
                                  );
                                }),
                                onHorizontalDragDown: (details) {
                                  final box =
                                      _treeSplitRowKey.currentContext
                                              ?.findRenderObject()
                                          as RenderBox?;
                                  if (box != null) {
                                    final localX = box
                                        .globalToLocal(details.globalPosition)
                                        .dx;
                                    _treeDragOffset = (localX - treeWidth)
                                        .clamp(0.0, SpecSplitHandle.width);
                                  } else {
                                    _treeDragOffset = SpecSplitHandle.width / 2;
                                  }
                                },
                                onHorizontalDragUpdate: (details) {
                                  final box =
                                      _treeSplitRowKey.currentContext
                                              ?.findRenderObject()
                                          as RenderBox?;
                                  if (box == null ||
                                      workspaceAvailableWidth <= 0) {
                                    return;
                                  }
                                  final localX = box
                                      .globalToLocal(details.globalPosition)
                                      .dx;
                                  final nextWidth = localX - _treeDragOffset;
                                  final clamped = nextWidth
                                      .clamp(
                                        minTree,
                                        math.max<double>(minTree, maxTree),
                                      )
                                      .toDouble();
                                  setState(() {
                                    widget.controller.setPanelWidth(
                                      SpecForgeController.portfolioTreePanelKey,
                                      clamped,
                                    );
                                  });
                                },
                                onHorizontalDragEnd: (_) => unawaited(
                                  widget.controller.persistPanelWidths(),
                                ),
                              ),
                              Expanded(
                                child: inspectedInitiative != null
                                    ? _buildInitiativeDetailPane(
                                        context,
                                        theme,
                                        colors,
                                        project,
                                        inspectedInitiative,
                                      )
                                    : _buildFeatureDetailPane(
                                        context,
                                        theme,
                                        colors,
                                        project,
                                        project.activeFeature,
                                        project.activeInitiative,
                                        portfolioObjects?.reportForFeature(
                                          project.activeFeature.id,
                                        ),
                                      ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProjectHeader(
    BuildContext context,
    ThemeData theme,
    ColorScheme colors,
    SpecForgeProject project,
  ) {
    final allFeats = project.allFeatures;
    final validatedCount = allFeats
        .where((f) => f.effectiveStatus == SpecPortfolioStatus.validated)
        .length;
    final inProgressCount = allFeats
        .where((f) => f.effectiveStatus == SpecPortfolioStatus.inProgress)
        .length;
    final macroCost = _computeMacroCost(allFeats);
    final projectCostSummary = project.hasProjectCostContent
        ? CostCalculator.compute(project.projectCostSpec)
        : null;
    final prism = SpecForgePrismScope.of(context);
    final isLight = prism.infoLevel.isLight;
    final canEdit = prism.canEdit;

    return Container(
      color: colors.surfaceContainerLow,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Wrap(
        spacing: 16,
        runSpacing: 10,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: colors.primaryContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.account_tree_rounded,
                    size: 20,
                    color: colors.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              '${project.name} — Initiatives & Features',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (canEdit) ...[
                            const SizedBox(width: 4),
                            IconButton(
                              key: const ValueKey('portfolio-rename-project-btn'),
                              tooltip: 'Renommer le projet / évolution',
                              style: IconButton.styleFrom(
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints.tightFor(
                                width: 22,
                                height: 22,
                              ),
                              iconSize: 17,
                              onPressed: widget.controller.isSending
                                  ? null
                                  : () => _showRenameProjectDialog(
                                      context,
                                      project,
                                    ),
                              icon: const Icon(
                                Icons.drive_file_rename_outline_rounded,
                              ),
                            ),
                          ],
                        ],
                      ),
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              '${project.initiatives.length} initiative(s) · '
                              '${allFeats.length} feature(s) '
                              '($validatedCount validée(s), $inProgressCount en cours)'
                              '${!isLight && projectCostSummary != null ? ' · Coût Projet mutualisé : ${CostCalculator.formatDays(projectCostSummary.fullLot.effectiveTotalDays)} (${CostCalculator.formatAmount(projectCostSummary.fullLot.effectiveTotalCost, projectCostSummary.currency)})' : (!isLight && macroCost.pricedFeatures > 0 ? ' · Somme brute FEAT : ${CostCalculator.formatDays(macroCost.totalDays)} (${macroCost.totalBuildCost.toStringAsFixed(0)} ${macroCost.currencyCode} — hors mutualisation)' : '')}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                          if (!isLight && project.totalFeatureCount > 1) ...[
                            const SizedBox(width: 8),
                            Tooltip(
                              message:
                                  'Ouvrir le chiffrage consolidé « Tout le projet » avec déduplication des objets métiers mutualisés',
                              child: InkWell(
                                key: const ValueKey(
                                  'portfolio-project-cost-chip',
                                ),
                                borderRadius: BorderRadius.circular(6),
                                onTap: widget.controller.isSending
                                    ? null
                                    : () {
                                        widget.controller.setCostScopeMode(
                                          CostWorkspaceScopeMode.wholeProject,
                                        );
                                        widget.onOpenWizard(
                                          SpecPortfolioWizardTarget.cost,
                                        );
                                      },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colors.primaryContainer.withValues(
                                      alpha: 0.65,
                                    ),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.euro_rounded,
                                        size: 13,
                                        color: colors.onPrimaryContainer,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        projectCostSummary != null
                                            ? 'Coût Projet (${CostCalculator.formatAmount(projectCostSummary.fullLot.effectiveTotalCost, projectCostSummary.currency, compact: true)})'
                                            : 'Coûts Projet',
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                              color: colors.onPrimaryContainer,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (widget.onOpenSharedLexicon != null &&
                  SpecForgePageVisibilityScope.isNotionVisible(
                    context,
                    descriptor: SpecForgePageVisibilityCatalog.initiatives,
                    notionId: InitiativesPageNotions.sharedLexiconButton,
                  ))
                ActionChip(
                  key: const ValueKey('portfolio-shared-lexicon-chip'),
                  avatar: const Icon(Icons.menu_book_outlined, size: 16),
                  tooltip:
                      'Ouvrir le Lexique métier partagé entre toutes les features du projet / évolution',
                  label: Text(
                    'Lexique partagé (${project.lexicon.terms.length})',
                  ),
                  onPressed: widget.controller.isSending
                      ? null
                      : widget.onOpenSharedLexicon,
                ),
              if (widget.onOpenProjectAudit != null &&
                  !isLight &&
                  SpecForgePageVisibilityScope.isNotionVisible(
                    context,
                    descriptor: SpecForgePageVisibilityCatalog.initiatives,
                    notionId: InitiativesPageNotions.projectAuditButton,
                  ))
                ActionChip(
                  key: const ValueKey('portfolio-project-audit-chip'),
                  avatar: const Icon(Icons.fact_check_outlined, size: 16),
                  tooltip:
                      'Ouvrir la Revue & Audit projet / évolution 360° avant chiffrage IT',
                  label: Text(
                    'Revue & Audit (${project.projectAudit.decision.shortLabel})',
                  ),
                  onPressed: widget.controller.isSending
                      ? null
                      : widget.onOpenProjectAudit,
                ),
              if (project.reverseSpecAuditReport case final auditReport?)
                ActionChip(
                  key: const ValueKey('portfolio-reverse-audit-report-chip'),
                  avatar: const Icon(Icons.manage_search_rounded, size: 16),
                  tooltip:
                      'Consulter la couverture d’inspection et les suites recommandées du Reverse Spec',
                  label: Text(
                    'Rapport d’audit (${auditReport.coverage.length})',
                  ),
                  onPressed: () =>
                      showReverseSpecAuditReportDialog(context, auditReport),
                ),
              if (canEdit) ...[
                OutlinedButton.icon(
                  key: const ValueKey('portfolio-add-initiative-btn'),
                  onPressed: widget.controller.isSending
                      ? null
                      : () => _showInitiativeDialog(context),
                  icon: const Icon(Icons.create_new_folder_outlined, size: 17),
                  label: const Text('+ Initiative'),
                ),
                FilledButton.icon(
                  key: const ValueKey('portfolio-add-feature-btn'),
                  onPressed: widget.controller.isSending
                      ? null
                      : () => _showFeatureDialog(
                          context,
                          initialInitiativeId:
                              _inspectedInitiativeId ??
                              project.activeInitiative.id,
                        ),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('+ Feature'),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPortfolioTreePane(
    BuildContext context,
    ThemeData theme,
    ColorScheme colors,
    SpecForgeProject project,
    SpecInitiative? inspectedInitiative,
    PortfolioCrossObjectSummary? portfolioObjects,
  ) {
    return Container(
      color: colors.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  key: const ValueKey('portfolio-search-field'),
                  onChanged: (val) => setState(() => _searchQuery = val),
                  decoration: InputDecoration(
                    isDense: true,
                    prefixIcon: const Icon(Icons.search_rounded, size: 18),
                    hintText: 'Filtrer initiatives ou features…',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    suffixIcon: _searchQuery.isEmpty
                        ? null
                        : IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.clear_rounded, size: 16),
                            onPressed: () => setState(() => _searchQuery = ''),
                          ),
                  ),
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      FilterChip(
                        visualDensity: VisualDensity.compact,
                        selected: _priorityFilter == RequirementPriority.must,
                        label: const Text('Must'),
                        onSelected: (sel) => setState(
                          () => _priorityFilter = sel
                              ? RequirementPriority.must
                              : null,
                        ),
                      ),
                      const SizedBox(width: 6),
                      for (final status in [
                        SpecPortfolioStatus.draft,
                        SpecPortfolioStatus.inProgress,
                        SpecPortfolioStatus.validated,
                      ]) ...[
                        FilterChip(
                          visualDensity: VisualDensity.compact,
                          selected: _statusFilter == status,
                          label: Text(status.label),
                          onSelected: (sel) => setState(
                            () => _statusFilter = sel ? status : null,
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(10),
              itemCount: project.initiatives.length,
              itemBuilder: (context, index) {
                final init = project.initiatives[index];
                final visibleFeatures = [
                  for (final f in init.features)
                    if (_matchesFeature(f, init)) f,
                ];
                final hasFilter =
                    _searchQuery.trim().isNotEmpty ||
                    _statusFilter != null ||
                    _priorityFilter != null;
                if (hasFilter && visibleFeatures.isEmpty) {
                  return const SizedBox.shrink();
                }

                final isCollapsed =
                    !hasFilter && _collapsedInitiativeIds.contains(init.id);
                final isInitiativeInspected =
                    inspectedInitiative?.id == init.id;
                final containsActiveFeature =
                    inspectedInitiative == null &&
                    init.features.any((f) => f.id == project.activeFeatureId);
                final isInitiativeHighlighted =
                    isInitiativeInspected || containsActiveFeature;
                final isInitValidated =
                    init.effectiveStatus == SpecPortfolioStatus.validated;
                final isDark = theme.brightness == Brightness.dark;
                final validatedGreen = isDark
                    ? Colors.green.shade400
                    : Colors.green.shade600;

                return Card(
                  key: ValueKey('portfolio-initiative-card-${init.id}'),
                  elevation: 0,
                  clipBehavior: Clip.antiAlias,
                  color: isDark ? colors.surfaceContainerLowest : colors.surface,
                  margin: const EdgeInsets.only(bottom: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                      color: isInitValidated
                          ? validatedGreen
                          : (isInitiativeHighlighted
                                ? colors.primary
                                : colors.outlineVariant),
                      width: isInitValidated
                          ? (isInitiativeHighlighted ? 1.8 : 1.5)
                          : (isInitiativeHighlighted ? 1.5 : 1),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      InkWell(
                        key: ValueKey('portfolio-initiative-header-${init.id}'),
                        borderRadius: BorderRadius.vertical(
                          top: const Radius.circular(12),
                          bottom: isCollapsed
                              ? const Radius.circular(12)
                              : Radius.zero,
                        ),
                        onTap: () => setState(() {
                          _inspectedInitiativeId = init.id;
                        }),
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(8, 9, 6, 10),
                          decoration: BoxDecoration(
                            color: isInitiativeInspected
                                ? colors.primaryContainer.withValues(
                                    alpha: isDark ? 0.65 : 0.72,
                                  )
                                : Color.alphaBlend(
                                    colors.primary.withValues(
                                      alpha: isDark ? 0.14 : 0.08,
                                    ),
                                    colors.surfaceContainerHigh,
                                  ),
                            border: isCollapsed
                                ? null
                                : Border(
                                    bottom: BorderSide(
                                      color: isInitiativeInspected
                                          ? colors.primary.withValues(
                                              alpha: 0.45,
                                            )
                                          : colors.outlineVariant,
                                    ),
                                  ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  InkWell(
                                    borderRadius: BorderRadius.circular(6),
                                    onTap: () => setState(() {
                                      if (_collapsedInitiativeIds.contains(
                                        init.id,
                                      )) {
                                        _collapsedInitiativeIds.remove(init.id);
                                      } else {
                                        _collapsedInitiativeIds.add(init.id);
                                      }
                                    }),
                                    child: Padding(
                                      padding: const EdgeInsets.all(2),
                                      child: Icon(
                                        isCollapsed
                                            ? Icons.chevron_right_rounded
                                            : Icons.expand_more_rounded,
                                        size: 18,
                                        color: isInitiativeInspected
                                            ? colors.onPrimaryContainer
                                            : colors.onSurface,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  if (init.code.trim().isNotEmpty) ...[
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isInitValidated
                                            ? validatedGreen
                                            : colors.primary,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        init.code.trim(),
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: 0.4,
                                              color: isInitValidated
                                                  ? (isDark
                                                        ? Colors.black
                                                        : Colors.white)
                                                  : colors.onPrimary,
                                            ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                  ] else ...[
                                    Icon(
                                      Icons.layers_rounded,
                                      size: 15,
                                      color: isInitValidated
                                          ? validatedGreen
                                          : colors.primary,
                                    ),
                                    const SizedBox(width: 6),
                                  ],
                                  Expanded(
                                    child: Text(
                                      '${init.features.length} feature(s) · ${init.priority.code}'
                                      '${init.targetTimeframe.isNotEmpty ? ' · ${init.targetTimeframe}' : ''}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: isInitiativeInspected
                                                ? colors.onPrimaryContainer
                                                      .withValues(alpha: 0.82)
                                                : colors.onSurfaceVariant,
                                          ),
                                    ),
                                  ),
                                  if (SpecForgePrismScope.of(context).canEdit)
                                    IconButton(
                                      key: ValueKey(
                                        'portfolio-add-feature-in-${init.id}',
                                      ),
                                      tooltip:
                                          'Ajouter une feature dans ${init.name}',
                                      visualDensity: VisualDensity.compact,
                                      constraints: const BoxConstraints(
                                        minWidth: 28,
                                        minHeight: 28,
                                      ),
                                      padding: EdgeInsets.zero,
                                      iconSize: 18,
                                      onPressed: widget.controller.isSending
                                          ? null
                                          : () => _showFeatureDialog(
                                              context,
                                              initialInitiativeId: init.id,
                                            ),
                                      icon: const Icon(Icons.add_rounded),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Padding(
                                padding: const EdgeInsets.only(
                                  left: 26,
                                  right: 8,
                                ),
                                child: Text(
                                  init.name.trim().isNotEmpty
                                      ? init.name
                                      : init.displayLabel,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w700,
                                    height: 1.25,
                                    color: isInitiativeInspected
                                        ? colors.onPrimaryContainer
                                        : colors.onSurface,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (!isCollapsed) ...[
                        if (visibleFeatures.isEmpty)
                          Padding(
                            padding: const EdgeInsets.all(12),
                            child: Text(
                              'Aucune feature dans cette initiative.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          )
                        else
                          for (var i = 0; i < visibleFeatures.length; i++)
                            _FeatureTreeTile(
                              feature: visibleFeatures[i],
                              featCrossReport: portfolioObjects
                                  ?.reportForFeature(visibleFeatures[i].id),
                              isSelected:
                                  inspectedInitiative == null &&
                                  project.activeFeatureId ==
                                      visibleFeatures[i].id,
                              isActiveInProject:
                                  project.activeFeatureId ==
                                  visibleFeatures[i].id,
                              showTopDivider: i > 0,
                              onTap: () {
                                setState(() => _inspectedInitiativeId = null);
                                widget.controller.selectActiveFeature(
                                  visibleFeatures[i].id,
                                );
                              },
                            ),
                      ],
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInitiativeDetailPane(
    BuildContext context,
    ThemeData theme,
    ColorScheme colors,
    SpecForgeProject project,
    SpecInitiative initiative,
  ) {
    final initIndex = project.initiatives.indexWhere(
      (i) => i.id == initiative.id,
    );
    final initCost = _computeMacroCost(initiative.features);
    final isDark = theme.brightness == Brightness.dark;
    final validatedGreen = isDark
        ? Colors.green.shade400
        : Colors.green.shade600;
    final isInitValidated =
        initiative.effectiveStatus == SpecPortfolioStatus.validated;
    final prism = SpecForgePrismScope.of(context);
    final isLight = prism.infoLevel.isLight;
    final canEdit = prism.canEdit;
    bool isVisible(String notionId) =>
        SpecForgePageVisibilityScope.isNotionVisible(
          context,
          descriptor: SpecForgePageVisibilityCatalog.initiatives,
          notionId: notionId,
        );
    final showStatObj =
        !isLight && isVisible(InitiativesPageNotions.featureStatsObjects);
    final showStatRg =
        !isLight && isVisible(InitiativesPageNotions.featureStatsRules);
    final showStatScreens =
        !isLight && isVisible(InitiativesPageNotions.featureStatsScreens);
    final showStatBdd =
        !isLight && isVisible(InitiativesPageNotions.featureStatsBdd);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PrismCardExpertScope(
            key: ValueKey('portfolio-init-expert-scope-${initiative.id}'),
            toggleKey: ValueKey('prism-card-expert-initiative-${initiative.id}'),
            builder: (cardCtx, expertToggle, isLocalExpert) {
              final cardPrism = SpecForgePrismScope.of(cardCtx);
              final cardIsExpert = cardPrism.infoLevel.isExpert;
              return Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(
                    color: isLocalExpert
                        ? colors.primary.withValues(alpha: 0.7)
                        : (isInitValidated
                              ? validatedGreen
                              : colors.outlineVariant),
                    width: isInitValidated || isLocalExpert ? 1.5 : 1,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _StatusBadge(status: initiative.effectiveStatus),
                              const SizedBox(width: 8),
                              _PriorityBadge(priority: initiative.priority),
                              if (initiative.targetTimeframe.isNotEmpty) ...[
                                const SizedBox(width: 8),
                                Chip(
                                  visualDensity: VisualDensity.compact,
                                  label: Text(initiative.targetTimeframe),
                                ),
                              ],
                            ],
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              expertToggle,
                              if (canEdit) ...[
                                IconButton(
                                  tooltip: 'Monter l’initiative',
                                  visualDensity: VisualDensity.compact,
                                  onPressed:
                                      initIndex > 0 &&
                                          !widget.controller.isSending
                                      ? () => widget.controller.moveInitiative(
                                          initiative.id,
                                          -1,
                                        )
                                      : null,
                                  icon: const Icon(Icons.arrow_upward_rounded),
                                ),
                                IconButton(
                                  tooltip: 'Descendre l’initiative',
                                  visualDensity: VisualDensity.compact,
                                  onPressed:
                                      initIndex >= 0 &&
                                          initIndex <
                                              project.initiatives.length - 1 &&
                                          !widget.controller.isSending
                                      ? () => widget.controller.moveInitiative(
                                          initiative.id,
                                          1,
                                        )
                                      : null,
                                  icon: const Icon(
                                    Icons.arrow_downward_rounded,
                                  ),
                                ),
                                OutlinedButton.icon(
                                  key: const ValueKey(
                                    'portfolio-edit-initiative-btn',
                                  ),
                                  onPressed: widget.controller.isSending
                                      ? null
                                      : () => _showInitiativeDialog(
                                          context,
                                          existing: initiative,
                                        ),
                                  icon: const Icon(
                                    Icons.edit_outlined,
                                    size: 16,
                                  ),
                                  label: const Text('Modifier'),
                                ),
                                if (project.initiatives.length > 1) ...[
                                  const SizedBox(width: 8),
                                  IconButton(
                                    key: const ValueKey(
                                      'portfolio-delete-initiative-btn',
                                    ),
                                    tooltip: 'Supprimer cette initiative',
                                    color: colors.error,
                                    onPressed: widget.controller.isSending
                                        ? null
                                        : () async {
                                            await widget.controller
                                                .deleteInitiative(
                                                  initiative.id,
                                                );
                                            if (mounted) {
                                              setState(
                                                () =>
                                                    _inspectedInitiativeId =
                                                        null,
                                              );
                                            }
                                          },
                                    icon: const Icon(
                                      Icons.delete_outline_rounded,
                                    ),
                                  ),
                                ],
                              ],
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        initiative.displayLabel,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (cardIsExpert)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            'id=${initiative.id} · code=${initiative.code} · features=${initiative.features.length}',
                            key: ValueKey(
                              'portfolio-initiative-expert-meta-${initiative.id}',
                            ),
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontFamily: 'monospace',
                              fontSize: 10.5,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                      if (initiative.owner.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Sponsor / Owner : ${initiative.owner}',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Text(
                        initiative.description.isNotEmpty
                            ? initiative.description
                            : 'Aucun objectif stratégique renseigné pour cette initiative.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: initiative.description.isNotEmpty
                              ? colors.onSurface
                              : colors.onSurfaceVariant,
                        ),
                      ),
                      if (!isLight && initCost.pricedFeatures > 0) ...[
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: colors.secondaryContainer.withValues(
                              alpha: 0.5,
                            ),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            'Consolidation financière de l’initiative (${initCost.pricedFeatures}/${initiative.features.length} feature(s) chiffrée(s)) : '
                            '${CostCalculator.formatDays(initCost.totalDays)} · '
                            'Build ${initCost.totalBuildCost.toStringAsFixed(0)} ${initCost.currencyCode}'
                            '${initCost.monthlyRun > 0 ? ' · Run ${initCost.monthlyRun.toStringAsFixed(0)} ${initCost.currencyCode}/mois' : ''}',
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: colors.onSecondaryContainer,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Features de l’initiative (${initiative.features.length})',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (canEdit)
                FilledButton.tonalIcon(
                  onPressed: widget.controller.isSending
                      ? null
                      : () => _showFeatureDialog(
                          context,
                          initialInitiativeId: initiative.id,
                        ),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Ajouter une feature'),
                ),
            ],
          ),
          const SizedBox(height: 12),
          for (final feat in initiative.features)
            Builder(
              builder: (context) {
                final summaryParts = <String>[
                  feat.effectiveStatus.label,
                  feat.priority.code,
                  if (showStatObj) '${feat.businessObjects.length} objet(s)',
                  if (showStatRg) '${feat.businessRules.length} règle(s)',
                  if (showStatScreens && feat.uxSpec.screens.isNotEmpty)
                    '${feat.uxSpec.screens.length} écran(s)',
                  if (showStatBdd && feat.qaSpec.features.isNotEmpty)
                    '${feat.qaSpec.features.length} BDD',
                ];
                return Card(
                  elevation: 0,
                  margin: const EdgeInsets.only(bottom: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                      color:
                          feat.effectiveStatus == SpecPortfolioStatus.validated
                          ? validatedGreen
                          : colors.outlineVariant,
                      width:
                          feat.effectiveStatus == SpecPortfolioStatus.validated
                          ? 1.5
                          : 1,
                    ),
                  ),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    title: Text(
                      feat.displayLabel,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      '${summaryParts.join(' · ')}'
                      '${feat.description.isNotEmpty ? '\n${feat.description}' : ''}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Tooltip(
                          message:
                              'Ouvrir l’aperçu Markdown (.md) du dossier de spécification de ${feat.displayLabel}',
                          child: TextButton.icon(
                            key: ValueKey(
                              'portfolio-initiative-feature-preview-cdc-md-${feat.id}',
                            ),
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                            ),
                            onPressed: () =>
                                _openFeatureCahierDesChargesPreview(
                                  context,
                                  project,
                                  feat,
                                ),
                            icon: const Icon(Icons.preview_rounded, size: 16),
                            label: const Text('.md'),
                          ),
                        ),
                        const SizedBox(width: 6),
                        FilledButton.tonalIcon(
                          onPressed: () async {
                            setState(() => _inspectedInitiativeId = null);
                            await widget.controller.selectActiveFeature(
                              feat.id,
                            );
                          },
                          icon: const Icon(
                            Icons.open_in_new_rounded,
                            size: 16,
                          ),
                          label: const Text('Ouvrir la feature'),
                        ),
                      ],
                    ),
                    onTap: () {
                      setState(() => _inspectedInitiativeId = null);
                      widget.controller.selectActiveFeature(feat.id);
                    },
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildFeatureDetailPane(
    BuildContext context,
    ThemeData theme,
    ColorScheme colors,
    SpecForgeProject project,
    SpecFeatureSpec feature,
    SpecInitiative parentInitiative,
    FeatureCrossObjectReport? featCrossReport,
  ) {
    final featIndex = parentInitiative.features.indexWhere(
      (f) => f.id == feature.id,
    );
    final costSubtitle = _featureCostSummary(feature);
    final isDark = theme.brightness == Brightness.dark;
    final validatedGreen = isDark
        ? Colors.green.shade400
        : Colors.green.shade600;
    final isFeatureValidated =
        feature.effectiveStatus == SpecPortfolioStatus.validated;
    final prism = SpecForgePrismScope.of(context);
    final isLight = prism.infoLevel.isLight;
    final canEdit = prism.canEdit;
    bool isVisible(String notionId) =>
        SpecForgePageVisibilityScope.isNotionVisible(
          context,
          descriptor: SpecForgePageVisibilityCatalog.initiatives,
          notionId: notionId,
        );
    final showStatObj =
        !isLight && isVisible(InitiativesPageNotions.featureStatsObjects);
    final showStatRg =
        !isLight && isVisible(InitiativesPageNotions.featureStatsRules);
    final showStatScreens =
        !isLight && isVisible(InitiativesPageNotions.featureStatsScreens);
    final showStatBdd =
        !isLight && isVisible(InitiativesPageNotions.featureStatsBdd);
    final showWizardQa = isVisible(InitiativesPageNotions.wizardQaCard);
    final showWizardCost = isVisible(InitiativesPageNotions.wizardCostCard);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PrismCardExpertScope(
            key: ValueKey('portfolio-feat-expert-scope-${feature.id}'),
            toggleKey: ValueKey('prism-card-expert-feature-${feature.id}'),
            builder: (cardCtx, expertToggle, isLocalExpert) {
              final cardPrism = SpecForgePrismScope.of(cardCtx);
              final cardIsExpert = cardPrism.infoLevel.isExpert;
              return Card(
                key: const ValueKey('portfolio-feature-header-card'),
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(
                    color: isLocalExpert
                        ? colors.primary.withValues(alpha: 0.7)
                        : (isFeatureValidated
                              ? validatedGreen
                              : colors.outlineVariant),
                    width: isFeatureValidated || isLocalExpert ? 1.5 : 1,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              InkWell(
                                borderRadius: BorderRadius.circular(8),
                                onTap: () => setState(
                                  () => _inspectedInitiativeId =
                                      parentInitiative.id,
                                ),
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 280,
                                  ),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: colors.surfaceContainerHighest,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.folder_outlined,
                                          size: 14,
                                          color: colors.onSurfaceVariant,
                                        ),
                                        const SizedBox(width: 5),
                                        Flexible(
                                          child: Text(
                                            parentInitiative.displayLabel,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.labelMedium
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              _StatusBadge(status: feature.effectiveStatus),
                              _PriorityBadge(priority: feature.priority),
                              if (feature.targetRelease.isNotEmpty)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colors.tertiaryContainer,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    feature.targetRelease,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                      color: colors.onTertiaryContainer,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (widget.onGenerateUserStories != null)
                                Tooltip(
                                  message:
                                      feature.effectiveStatus ==
                                          SpecPortfolioStatus.validated
                                      ? 'Découper ${feature.displayLabel} (Spec · UX · Gherkin BDD) en User Stories dans le Backlog de Build'
                                      : 'Lancer le Wizard User Stories pour ${feature.displayLabel} (Feature encore partielle)',
                                  child:
                                      feature.effectiveStatus ==
                                          SpecPortfolioStatus.validated
                                      ? FilledButton.icon(
                                          key: const ValueKey(
                                            'portfolio-feature-generate-user-stories-btn',
                                          ),
                                          onPressed: () =>
                                              widget.onGenerateUserStories!(
                                                parentInitiative,
                                                feature,
                                              ),
                                          icon: const Icon(
                                            Icons.auto_stories_rounded,
                                            size: 16,
                                          ),
                                          label: const Text(
                                            'Générer User Stories',
                                          ),
                                        )
                                      : OutlinedButton.icon(
                                          key: const ValueKey(
                                            'portfolio-feature-generate-user-stories-btn',
                                          ),
                                          onPressed: () =>
                                              widget.onGenerateUserStories!(
                                                parentInitiative,
                                                feature,
                                              ),
                                          icon: const Icon(
                                            Icons.auto_stories_rounded,
                                            size: 16,
                                          ),
                                          label: const Text(
                                            'Générer User Stories',
                                          ),
                                        ),
                                ),
                              Tooltip(
                                message:
                                    'Ouvrir l’aperçu Markdown (.md) du dossier de spécification de ${feature.displayLabel}',
                                child: FilledButton.tonalIcon(
                                  key: const ValueKey(
                                    'portfolio-feature-preview-cdc-md-btn',
                                  ),
                                  onPressed: () =>
                                      _openFeatureCahierDesChargesPreview(
                                        context,
                                        project,
                                        feature,
                                      ),
                                  icon: const Icon(
                                    Icons.preview_rounded,
                                    size: 16,
                                  ),
                                  label: const Text(
                                    'Dossier de spécification (.md)',
                                  ),
                                ),
                              ),
                              expertToggle,
                              if (canEdit) ...[
                                IconButton(
                                  tooltip: 'Monter la feature',
                                  visualDensity: VisualDensity.compact,
                                  onPressed:
                                      featIndex > 0 &&
                                          !widget.controller.isSending
                                      ? () => widget.controller.moveFeature(
                                          parentInitiative.id,
                                          feature.id,
                                          -1,
                                        )
                                      : null,
                                  icon: const Icon(Icons.arrow_upward_rounded),
                                ),
                                IconButton(
                                  tooltip: 'Descendre la feature',
                                  visualDensity: VisualDensity.compact,
                                  onPressed:
                                      featIndex >= 0 &&
                                          featIndex <
                                              parentInitiative.features.length -
                                                  1 &&
                                          !widget.controller.isSending
                                      ? () => widget.controller.moveFeature(
                                          parentInitiative.id,
                                          feature.id,
                                          1,
                                        )
                                      : null,
                                  icon: const Icon(
                                    Icons.arrow_downward_rounded,
                                  ),
                                ),
                                OutlinedButton.icon(
                                  key: const ValueKey(
                                    'portfolio-edit-feature-btn',
                                  ),
                                  onPressed: widget.controller.isSending
                                      ? null
                                      : () => _showFeatureDialog(
                                          context,
                                          existing: feature,
                                        ),
                                  icon: const Icon(
                                    Icons.edit_outlined,
                                    size: 16,
                                  ),
                                  label: const Text('Modifier le cadrage'),
                                ),
                                if (project.totalFeatureCount > 1)
                                  IconButton(
                                    key: const ValueKey(
                                      'portfolio-delete-feature-btn',
                                    ),
                                    tooltip: 'Supprimer cette feature',
                                    color: colors.error,
                                    onPressed: widget.controller.isSending
                                        ? null
                                        : () => widget.controller.deleteFeature(
                                            feature.id,
                                          ),
                                    icon: const Icon(
                                      Icons.delete_outline_rounded,
                                    ),
                                  ),
                              ],
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        feature.displayLabel,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (cardIsExpert)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            'id=${feature.id} · code=${feature.code} · init=${parentInitiative.id} · stage=${feature.currentStage.name}',
                            key: ValueKey(
                              'portfolio-feature-expert-meta-${feature.id}',
                            ),
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontFamily: 'monospace',
                              fontSize: 10.5,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                      const SizedBox(height: 8),
                      Text(
                        feature.description.isNotEmpty
                            ? feature.description
                            : (feature.vision.ideaSummary.isNotEmpty
                                  ? feature.vision.ideaSummary
                                  : 'Décrivez l’hypothèse de valeur ou ouvrez directement le Wizard de spécification pour cadrer cette feature avec l’IA.'),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color:
                              (feature.description.isNotEmpty ||
                                  feature.vision.ideaSummary.isNotEmpty)
                              ? colors.onSurface
                              : colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          if (!isLight &&
              project.totalFeatureCount > 1 &&
              feature.businessObjects.isNotEmpty) ...[
            const SizedBox(height: 16),
            _FeatureSharedObjectsCard(
              feature: feature,
              featCrossReport:
                  featCrossReport ??
                  (_analyzingPortfolioObjects
                      ? null
                      : CrossFeatureObjectAnalyzer.analyzeFeature(
                          project,
                          featureId: feature.id,
                        )),
              isAnalyzing: _analyzingPortfolioObjects && featCrossReport == null,
            ),
          ],
          if (!isLight) ...[
            const SizedBox(height: 16),
            _FeatureSpecStagesCard(
              project: project,
              feature: feature,
              disabled: widget.controller.isSending || !canEdit,
              onToggleOptionalStage: (stage, enabled) =>
                  widget.controller.setFeatureStageEnabled(
                    featureId: feature.id,
                    stage: stage,
                    enabled: enabled,
                  ),
            ),
          ],
          const SizedBox(height: 22),
          Row(
            children: [
              Icon(Icons.rocket_launch_outlined, size: 20, color: colors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Ateliers Wizards de la feature « ${feature.name} »',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          if (!isLight) ...[
            const SizedBox(height: 4),
            Text(
              'Chaque feature dispose de ses propres livrables de spécification (${feature.enabledSpecStages.length}/${SpecForgeStage.values.length} étapes actives), UX, BDD/TDD et Coûts IT, tout en partageant le Lexique métier du projet / évolution.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, gridConstraints) {
              final twoColumns = gridConstraints.maxWidth >= 500;
              final enabledStagesSummary = feature.enabledSpecStages
                  .map((s) => s.shortLabel)
                  .join(', ');
              final isSpecWizardValidated =
                  feature
                      .stageStateFor(SpecForgeStage.reviewExport)
                      .status ==
                  SpecStageStatus.validated;
              final isUxWizardValidated =
                  feature.uxSpec
                      .stageStateFor(UxForgeStage.uxReviewExport)
                      .status ==
                  SpecStageStatus.validated;
              final isQaWizardValidated =
                  feature.qaSpec
                      .stageStateFor(QaForgeStage.qaReviewExport)
                      .status ==
                  SpecStageStatus.validated;
              final isCostWizardValidated =
                  feature.costSpec
                      .stageStateFor(CostForgeStage.tcoReviewExport)
                      .status ==
                  SpecStageStatus.validated;

              final specMetricParts = <String>[
                '${feature.validatedFeatureStagesCountFor(projectInitialIdea: project.initialIdea)}/${feature.enabledFeatureScopedStages.length} étapes validées',
                if (showStatObj) '${feature.businessObjects.length} objet(s)',
                if (showStatRg) '${feature.businessRules.length} règle(s)',
                if (!isLight &&
                    feature.isStageEnabled(SpecForgeStage.exampleMapping))
                  '${feature.exampleMappings.length} Example Map(s)',
              ];
              final uxMetricParts = <String>[
                '${feature.uxSpec.journeys.length} parcours',
                '${feature.uxSpec.navigation.routes.length} route(s)',
                if (showStatScreens)
                  '${feature.uxSpec.screens.length} écran(s)',
              ];
              final qaMetricParts = <String>[
                '${feature.qaSpec.fixtures.length} fixture(s)',
                if (showStatBdd) '${feature.qaSpec.features.length} .feature',
                '${feature.qaSpec.totalTddCaseCount} cas TDD',
              ];

              final cards = <Widget>[
                _WizardLaunchCard(
                  cardKey: const ValueKey('portfolio-open-wizard-spec'),
                  icon: Icons.auto_awesome_rounded,
                  title: 'Wizard de spécification',
                  badge:
                      'Étape ${feature.stepNumberFor(feature.currentStage)}/${feature.enabledSpecStages.length} · ${feature.currentStage.shortLabel}',
                  metrics: isLight ? '' : specMetricParts.join(' · '),
                  description: '$enabledStagesSummary.',
                  buttonLabel: 'Ouvrir le Wizard Spec',
                  isPrimary: true,
                  isValidated: isSpecWizardValidated,
                  onOpen: widget.controller.isSending
                      ? null
                      : () =>
                            widget.onOpenWizard(SpecPortfolioWizardTarget.spec),
                ),
                _WizardLaunchCard(
                  cardKey: const ValueKey('portfolio-open-wizard-ux'),
                  icon: Icons.design_services_rounded,
                  title: 'Wizard UX & Parcours',
                  badge: feature.uxSpec.currentStage.shortLabel,
                  metrics: isLight ? '' : uxMetricParts.join(' · '),
                  description:
                      'Parcours utilisateurs bout-en-bout, architecture de navigation et blueprints d’écrans.',
                  buttonLabel: 'Ouvrir le Wizard UX',
                  isValidated: isUxWizardValidated,
                  onOpen: widget.controller.isSending
                      ? null
                      : () => widget.onOpenWizard(SpecPortfolioWizardTarget.ux),
                ),
                if (showWizardQa)
                  _WizardLaunchCard(
                    cardKey: const ValueKey('portfolio-open-wizard-qa'),
                    icon: Icons.science_rounded,
                    title: 'Wizard BDD / Gherkin & TDD',
                    badge: feature.qaSpec.currentStage.shortLabel,
                    metrics: isLight ? '' : qaMetricParts.join(' · '),
                    description:
                        'Jeux d’essais déterministes, scénarios Gherkin exécutables et suites de tests TDD.',
                    buttonLabel: 'Ouvrir le Wizard BDD / TDD',
                    isValidated: isQaWizardValidated,
                    onOpen: widget.controller.isSending
                        ? null
                        : () =>
                              widget.onOpenWizard(SpecPortfolioWizardTarget.qa),
                  ),
                if (showWizardCost)
                  _WizardLaunchCard(
                    cardKey: const ValueKey('portfolio-open-wizard-cost'),
                    icon: Icons.calculate_rounded,
                    title: 'Estimation de coût IT',
                    badge: feature.costSpec.currentStage.shortLabel,
                    metrics: isLight ? '' : costSubtitle,
                    description:
                        'Chiffrage PERT (j/h), lots Build WBS, coûts récurrents Run/OPEX, gains IA et risques.',
                    buttonLabel: 'Ouvrir le Chiffrage',
                    isValidated: isCostWizardValidated,
                    onOpen: widget.controller.isSending
                        ? null
                        : () => widget.onOpenWizard(
                            SpecPortfolioWizardTarget.cost,
                          ),
                  ),
              ];

              if (!twoColumns) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final card in cards)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: card,
                      ),
                  ],
                );
              }

              return Column(
                children: [
                  for (var i = 0; i < cards.length; i += 2) ...[
                    if (i > 0) const SizedBox(height: 14),
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: cards[i]),
                          const SizedBox(width: 14),
                          Expanded(
                            child: i + 1 < cards.length
                                ? cards[i + 1]
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  static String _featureCostSummary(SpecFeatureSpec feature) {
    final cs = feature.costSpec;
    if (cs.wbsItems.isEmpty && cs.runItems.isEmpty) {
      return 'À chiffrer · ${cs.currency.code}';
    }
    final summary = CostCalculator.compute(cs);
    final buildDays = CostCalculator.formatDays(
      summary.fullLot.effectiveTotalDays,
    );
    final buildCost = CostCalculator.formatAmount(
      summary.fullLot.effectiveTotalCost,
      summary.currency,
      compact: true,
    );
    if (summary.monthlyRunYear1 > 0) {
      final runMonthly = CostCalculator.formatAmount(
        summary.monthlyRunYear1,
        summary.currency,
        compact: true,
      );
      return '$buildDays · Build $buildCost · Run $runMonthly/mois';
    }
    return '$buildDays · Build $buildCost';
  }
}

class _FeatureTreeTile extends StatelessWidget {
  const _FeatureTreeTile({
    required this.feature,
    required this.isSelected,
    required this.isActiveInProject,
    required this.onTap,
    this.featCrossReport,
    this.showTopDivider = true,
  });

  final SpecFeatureSpec feature;
  final FeatureCrossObjectReport? featCrossReport;
  final bool isSelected;
  final bool isActiveInProject;
  final bool showTopDivider;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final prism = SpecForgePrismScope.of(context);
    final isLight = prism.infoLevel.isLight;
    bool isVisible(String notionId) =>
        SpecForgePageVisibilityScope.isNotionVisible(
          context,
          descriptor: SpecForgePageVisibilityCatalog.initiatives,
          notionId: notionId,
        );
    final showStatObj =
        !isLight && isVisible(InitiativesPageNotions.featureStatsObjects);
    final showStatRg =
        !isLight && isVisible(InitiativesPageNotions.featureStatsRules);
    final showStatScreens =
        !isLight && isVisible(InitiativesPageNotions.featureStatsScreens);
    final showStatBdd =
        !isLight && isVisible(InitiativesPageNotions.featureStatsBdd);
    final showSharedObjects =
        !isLight && isVisible(InitiativesPageNotions.sharedObjectsCard);
    final warningCount = showSharedObjects
        ? (featCrossReport?.warningObjectCount ?? 0)
        : 0;
    final statParts = <String>[
      if (showStatObj) '${feature.businessObjects.length} obj',
      if (showStatRg) '${feature.businessRules.length} RG',
      if (showStatScreens && feature.uxSpec.screens.isNotEmpty)
        '${feature.uxSpec.screens.length} écr.',
      if (showStatBdd && feature.qaSpec.features.isNotEmpty)
        '${feature.qaSpec.features.length} BDD',
    ];
    final featureCode = feature.code.trim();
    final featureTitle = feature.name.trim().isNotEmpty
        ? feature.name
        : feature.displayLabel;

    return InkWell(
      key: ValueKey('portfolio-feature-tile-${feature.id}'),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
        decoration: BoxDecoration(
          color: isSelected
              ? colors.primaryContainer.withValues(alpha: isDark ? 0.45 : 0.5)
              : Colors.transparent,
          border: Border(
            top: showTopDivider
                ? BorderSide(
                    color: colors.outlineVariant.withValues(alpha: 0.4),
                  )
                : BorderSide.none,
            left: BorderSide(
              color: isActiveInProject ? colors.primary : Colors.transparent,
              width: 3,
            ),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (featureCode.isNotEmpty) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1.5,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? colors.primary.withValues(
                              alpha: isDark ? 0.22 : 0.14,
                            )
                          : colors.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(
                        color: isSelected
                            ? colors.primary.withValues(alpha: 0.4)
                            : colors.outlineVariant.withValues(alpha: 0.65),
                      ),
                    ),
                    child: Text(
                      featureCode,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: isSelected
                            ? colors.onPrimaryContainer
                            : colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: Text(
                    featureTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 12.5,
                      fontWeight: isActiveInProject
                          ? FontWeight.w600
                          : FontWeight.w500,
                      color: isSelected
                          ? colors.onPrimaryContainer
                          : colors.onSurface.withValues(alpha: 0.88),
                    ),
                  ),
                ),
                if (warningCount > 0) ...[
                  const SizedBox(width: 6),
                  Tooltip(
                    message:
                        '$warningCount divergence(s) cassante(s) d’objet métier avec une feature Validée — cliquer pour détails',
                    child: Material(
                      type: MaterialType.transparency,
                      child: InkWell(
                        key: ValueKey(
                          'portfolio-feature-obj-warning-${feature.id}',
                        ),
                        borderRadius: BorderRadius.circular(6),
                        onTap: () => _showCrossFeatureAnomalyDialog(
                          context,
                          title:
                              'Alertes objets métiers — ${feature.displayLabel}',
                          reports:
                              featCrossReport?.warnings ??
                              const <ObjectCrossFeatureReport>[],
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.amber.withValues(
                              alpha: isDark ? 0.24 : 0.18,
                            ),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: Colors.amber.withValues(
                                alpha: isDark ? 0.55 : 0.45,
                              ),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.warning_amber_rounded,
                                size: 13,
                                color: isDark
                                    ? Colors.amber.shade300
                                    : Colors.amber.shade900,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                '$warningCount',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: isDark
                                      ? Colors.amber.shade200
                                      : Colors.amber.shade900,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(width: 6),
                _PriorityBadge(priority: feature.priority, compact: true),
              ],
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _StatusBadge(status: feature.effectiveStatus, compact: true),
                if (feature.targetRelease.isNotEmpty)
                  Text(
                    feature.targetRelease,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: colors.tertiary,
                    ),
                  ),
                if (statParts.isNotEmpty)
                  Text(
                    statParts.join(' · '),
                    key: ValueKey('portfolio-feature-stats-${feature.id}'),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _FeatureSharedObjectsCard extends StatelessWidget {
  const _FeatureSharedObjectsCard({
    required this.feature,
    required this.featCrossReport,
    this.isAnalyzing = false,
  });

  final SpecFeatureSpec feature;
  final FeatureCrossObjectReport? featCrossReport;
  final bool isAnalyzing;

  @override
  Widget build(BuildContext context) {
    if (!SpecForgePageVisibilityScope.isNotionVisible(
      context,
      descriptor: SpecForgePageVisibilityCatalog.initiatives,
      notionId: InitiativesPageNotions.sharedObjectsCard,
    )) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final report = featCrossReport;
    if (report == null) {
      return Card(
        key: const ValueKey('portfolio-feature-shared-objects-card'),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: colors.outlineVariant),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(Icons.hub_outlined, size: 18, color: colors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Objets métiers & Partage inter-features',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (isAnalyzing) ...[
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 8),
                Text(
                  'Analyse inter-features…',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    final warningCount = report.warningObjectCount;
    final ownerLabel = feature.code.isNotEmpty ? feature.code : feature.name;

    final sharedReports = <ObjectCrossFeatureReport>[
      for (final obj in feature.businessObjects)
        if (report.reportFor(obj.id) case final r?
            when r.isSharedAcrossFeatures)
          r,
    ];

    return Card(
      key: const ValueKey('portfolio-feature-shared-objects-card'),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: warningCount > 0
              ? Colors.amber.withValues(alpha: isDark ? 0.65 : 0.55)
              : colors.outlineVariant,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  warningCount > 0
                      ? Icons.warning_amber_rounded
                      : Icons.hub_outlined,
                  size: 18,
                  color: warningCount > 0
                      ? (isDark ? Colors.amber.shade300 : Colors.amber.shade800)
                      : colors.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Objets métiers & Partage inter-features',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _MetricPill(
                  label: '${feature.businessObjects.length} objet(s)',
                  bg: colors.surfaceContainerLow,
                  fg: colors.onSurfaceVariant,
                  border: colors.outlineVariant.withValues(alpha: 0.7),
                ),
                _MetricPill(
                  label:
                      '${report.sharedObjectCount} partagé(s) inter-features',
                  bg: report.sharedObjectCount > 0
                      ? colors.secondaryContainer.withValues(alpha: 0.6)
                      : colors.surfaceContainerLow,
                  fg: report.sharedObjectCount > 0
                      ? colors.onSecondaryContainer
                      : colors.onSurfaceVariant,
                  border: report.sharedObjectCount > 0
                      ? colors.secondary.withValues(alpha: 0.35)
                      : colors.outlineVariant.withValues(alpha: 0.7),
                ),
                _MetricPill(
                  label: '${report.localOnlyObjectCount} propre(s) à $ownerLabel',
                  bg: colors.surfaceContainerLow,
                  fg: colors.onSurfaceVariant,
                  border: colors.outlineVariant.withValues(alpha: 0.7),
                ),
                if (warningCount > 0)
                  _MetricPill(
                    key: const ValueKey(
                      'portfolio-shared-validated-warning-badge',
                    ),
                    icon: Icons.warning_amber_rounded,
                    label: '$warningCount alerte(s) Validée',
                    bg: Colors.amber.withValues(alpha: isDark ? 0.24 : 0.18),
                    fg: isDark ? Colors.amber.shade200 : Colors.amber.shade900,
                    border: Colors.amber.withValues(
                      alpha: isDark ? 0.55 : 0.45,
                    ),
                    onTap: () => _showCrossFeatureAnomalyDialog(
                      context,
                      title:
                          'Alertes vis-à-vis de features Validées — ${feature.displayLabel}',
                      reports: report.warnings,
                    ),
                  ),
              ],
            ),
            if (sharedReports.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final objReport in sharedReports)
                    _SharedObjectSummaryChip(report: objReport),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

Future<void> _showCrossFeatureAnomalyDialog(
  BuildContext context, {
  required String title,
  required List<ObjectCrossFeatureReport> reports,
}) {
  final items = <SpecAnomalyCauseItem>[];
  for (final report in reports) {
    for (final link in report.siblingLinks) {
      if (link.divergence == CrossFeatureDivergenceKind.identical &&
          link.downstreamImpacts.isEmpty) {
        continue;
      }
      final details = <String>[
        for (final diff in link.differenceSummaries) '• $diff',
        for (final impact in link.downstreamImpacts)
          '• [${impact.area.label}] ${impact.featureCode} / ${impact.artifactRef} : ${impact.summary}',
      ];
      items.add(
        SpecAnomalyCauseItem(
          code: report.technicalName.isNotEmpty
              ? report.technicalName
              : report.objectName,
          title: '${link.featureDisplayLabel} — ${link.divergence.label}',
          description: details.isNotEmpty
              ? details.join('\n')
              : 'Écart détecté avec « ${link.featureDisplayLabel} » (${link.effectiveStatus.label}).',
          suggestion:
              'Ouvrez « Objets métiers › Importer / Synchroniser… » pour réconcilier l’objet en 3-voies.',
          severity: link.divergence == CrossFeatureDivergenceKind.breaking ||
                  link.downstreamImpacts.isNotEmpty
              ? CoherenceSeverity.error
              : CoherenceSeverity.warning,
        ),
      );
    }
    for (final selfImpact in report.selfValidatedImpacts) {
      items.add(
        SpecAnomalyCauseItem(
          code: selfImpact.artifactRef,
          title: 'Impact aval local [${selfImpact.area.label}]',
          description: selfImpact.summary,
          suggestion:
              'Mettez à jour l’artefact aval référençant cet objet ou cet attribut.',
        ),
      );
    }
  }
  return showSpecAnomalyDialog(context, title: title, items: items);
}

class _MetricPill extends StatelessWidget {
  const _MetricPill({
    required this.label,
    required this.bg,
    required this.fg,
    required this.border,
    this.icon,
    this.onTap,
    super.key,
  });

  final String label;
  final Color bg;
  final Color fg;
  final Color border;
  final IconData? icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: fg),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: fg,
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return pill;
    return Tooltip(
      message: 'Cliquer pour voir la cause de l’alerte',
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: pill,
        ),
      ),
    );
  }
}

class _SharedObjectSummaryChip extends StatelessWidget {
  const _SharedObjectSummaryChip({required this.report});

  final ObjectCrossFeatureReport report;

  static CrossFeatureDivergenceKind _effectiveDivergence(
    ObjectCrossFeatureReport report,
  ) {
    if (report.hasBreakingValidatedWarning ||
        report.siblingLinks.any(
          (l) => l.divergence == CrossFeatureDivergenceKind.breaking,
        )) {
      return CrossFeatureDivergenceKind.breaking;
    }
    if (report.siblingLinks.any(
      (l) => l.divergence == CrossFeatureDivergenceKind.behindSibling,
    )) {
      return CrossFeatureDivergenceKind.behindSibling;
    }
    if (report.siblingLinks.any(
      (l) => l.divergence == CrossFeatureDivergenceKind.additive,
    )) {
      return CrossFeatureDivergenceKind.additive;
    }
    return CrossFeatureDivergenceKind.identical;
  }

  static String _divergenceLabel(CrossFeatureDivergenceKind kind) =>
      switch (kind) {
        CrossFeatureDivergenceKind.identical => 'Identique',
        CrossFeatureDivergenceKind.additive => 'Extension additive',
        CrossFeatureDivergenceKind.behindSibling => 'En retrait',
        CrossFeatureDivergenceKind.breaking => '⚠ Divergence cassante',
      };

  static const int _maxTooltipLines = 24;

  static String _buildTooltip(ObjectCrossFeatureReport report) {
    final lines = <String>[];
    var omitted = 0;

    void addLine(String line) {
      if (lines.length < _maxTooltipLines) {
        lines.add(line);
      } else {
        omitted++;
      }
    }

    for (final link in report.siblingLinks) {
      addLine(
        '${link.featureDisplayLabel} (${link.effectiveStatus.label}) : ${link.divergence.label}',
      );
      for (final diff in link.differenceSummaries) {
        addLine('  • $diff');
      }
      for (final impact in link.downstreamImpacts) {
        addLine(
          '  • [${impact.area.label}] ${impact.artifactRef} : ${impact.summary}',
        );
      }
    }
    for (final selfImpact in report.selfValidatedImpacts) {
      addLine(
        '• [${selfImpact.area.label}] ${selfImpact.artifactRef} : ${selfImpact.summary}',
      );
    }
    if (omitted > 0) {
      lines.add('… (+$omitted autre(s) détail(s) — cliquer pour tout voir)');
    }
    return lines.join('\n');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final divergence = _effectiveDivergence(report);
    final divergenceText = _divergenceLabel(divergence);
    final displayName = report.technicalName.trim().isNotEmpty
        ? report.technicalName.trim()
        : report.objectName;

    final allImpacts = <CrossFeatureDownstreamImpact>[
      for (final link in report.siblingLinks) ...link.downstreamImpacts,
      ...report.selfValidatedImpacts,
    ];
    final rgCount = allImpacts
        .where((i) => i.area == CrossFeatureDownstreamArea.businessRule)
        .length;
    final uxCount = allImpacts
        .where((i) => i.area == CrossFeatureDownstreamArea.ux)
        .length;
    final qaCount = allImpacts
        .where((i) => i.area == CrossFeatureDownstreamArea.qa)
        .length;
    final impactBreakdown = <String>[
      if (rgCount > 0) '$rgCount RG',
      if (uxCount > 0) '$uxCount UX',
      if (qaCount > 0) '$qaCount QA',
    ].join(', ');

    final (Color statusBg, Color statusFg) = switch (divergence) {
      CrossFeatureDivergenceKind.breaking => (
        Colors.amber.withValues(alpha: isDark ? 0.26 : 0.18),
        isDark ? Colors.amber.shade200 : Colors.amber.shade900,
      ),
      CrossFeatureDivergenceKind.additive => (
        colors.primaryContainer.withValues(alpha: 0.7),
        colors.onPrimaryContainer,
      ),
      CrossFeatureDivergenceKind.behindSibling => (
        colors.tertiaryContainer.withValues(alpha: 0.7),
        colors.onTertiaryContainer,
      ),
      CrossFeatureDivergenceKind.identical => (
        colors.surfaceContainerHighest,
        colors.onSurfaceVariant,
      ),
    };

    final hasAnomaly =
        divergence == CrossFeatureDivergenceKind.breaking ||
        divergence == CrossFeatureDivergenceKind.behindSibling ||
        allImpacts.isNotEmpty;

    final card = Container(
      key: hasAnomaly
          ? null
          : ValueKey('portfolio-shared-object-${report.objectId}'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: report.hasBreakingValidatedWarning
              ? Colors.amber.withValues(alpha: isDark ? 0.60 : 0.45)
              : colors.outlineVariant,
        ),
      ),
      child: Wrap(
        spacing: 6,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            displayName,
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            'Partagé avec ${report.sharedFeaturesSummary}',
            style: theme.textTheme.labelSmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: statusBg,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              divergenceText,
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: statusFg,
              ),
            ),
          ),
          if (allImpacts.isNotEmpty)
            Container(
              key: ValueKey(
                'portfolio-shared-object-impacts-${report.objectId}',
              ),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: colors.errorContainer,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                '${allImpacts.length} impact(s) ($impactBreakdown)',
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: colors.onErrorContainer,
                ),
              ),
            ),
        ],
      ),
    );

    return Tooltip(
      message: _buildTooltip(report),
      child: hasAnomaly
          ? Material(
              type: MaterialType.transparency,
              child: InkWell(
                key: ValueKey('portfolio-shared-object-${report.objectId}'),
                borderRadius: BorderRadius.circular(10),
                onTap: () => _showCrossFeatureAnomalyDialog(
                  context,
                  title: 'Divergences & impacts — $displayName',
                  reports: <ObjectCrossFeatureReport>[report],
                ),
                child: card,
              ),
            )
          : card,
    );
  }
}

class _FeatureSpecStagesCard extends StatelessWidget {
  const _FeatureSpecStagesCard({
    required this.project,
    required this.feature,
    required this.disabled,
    required this.onToggleOptionalStage,
  });

  final SpecForgeProject project;
  final SpecFeatureSpec feature;
  final bool disabled;
  final void Function(SpecForgeStage stage, bool enabled) onToggleOptionalStage;

  bool _isStageValidated(SpecForgeStage stage) {
    if (stage == SpecForgeStage.lexicon) {
      return project.isStageValidated(SpecForgeStage.lexicon);
    }
    return feature.isStageValidated(
      stage,
      projectInitialIdea: project.initialIdea,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final validatedGreen = isDark
        ? Colors.green.shade400
        : Colors.green.shade600;
    final validatedText = isDark
        ? Colors.green.shade200
        : Colors.green.shade800;
    final enabledCount = feature.enabledSpecStages.length;
    final hasPreservedDisabledData =
        (!feature.isStageEnabled(SpecForgeStage.eventStorming) &&
            feature.eventStorming.hasContent) ||
        (!feature.isStageEnabled(SpecForgeStage.impactAnalysis) &&
            feature.impactAnalysis.hasContent) ||
        (!feature.isStageEnabled(SpecForgeStage.exampleMapping) &&
            feature.exampleMappings.isNotEmpty);

    if (!SpecForgePageVisibilityScope.isNotionVisible(
      context,
      descriptor: SpecForgePageVisibilityCatalog.initiatives,
      notionId: InitiativesPageNotions.specStagesCard,
    )) {
      return const SizedBox.shrink();
    }

    return Card(
      key: const ValueKey('portfolio-feature-spec-stages-card'),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.tune_rounded, size: 18, color: colors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Étapes de spécification ($enabledCount/${SpecForgeStage.values.length} actives)',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Activez ou désactivez les étapes optionnelles (Event Storming, Example Mapping) pour cette feature.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final stage in SpecForgeStage.values)
                  if (stage.isOptional)
                    () {
                      final enabled = feature.isStageEnabled(stage);
                      final validated = enabled && _isStageValidated(stage);
                      return Tooltip(
                        message: enabled
                            ? 'Étape optionnelle active — cliquer pour la désactiver sur cette feature'
                            : 'Étape optionnelle désactivée — cliquer pour l’activer sur cette feature',
                        child: FilterChip(
                          key: ValueKey(
                            'portfolio-feature-stage-toggle-${stage.name}',
                          ),
                          visualDensity: VisualDensity.compact,
                          selected: enabled,
                          showCheckmark: !validated,
                          side: validated
                              ? BorderSide(color: validatedGreen, width: 1.5)
                              : null,
                          avatar: validated
                              ? Icon(
                                  Icons.check_rounded,
                                  size: 15,
                                  color: validatedGreen,
                                )
                              : (enabled
                                    ? null
                                    : Icon(
                                        stage.icon,
                                        size: 15,
                                        color: colors.onSurfaceVariant,
                                      )),
                          label: Text(
                            enabled
                                ? '${feature.stepNumberFor(stage)}. ${stage.shortLabel} (optionnel)'
                                : '${stage.shortLabel} (désactivée)',
                          ),
                          onSelected: disabled
                              ? null
                              : (selected) =>
                                    onToggleOptionalStage(stage, selected),
                        ),
                      );
                    }()
                  else
                    () {
                      final validated = _isStageValidated(stage);
                      return Container(
                        key: ValueKey(
                          'portfolio-feature-stage-required-${stage.name}',
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: validated
                              ? Colors.green.withValues(
                                  alpha: isDark ? 0.14 : 0.08,
                                )
                              : colors.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: validated
                                ? validatedGreen
                                : colors.outlineVariant.withValues(alpha: 0.7),
                            width: validated ? 1.5 : 1,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              validated ? Icons.check_rounded : stage.icon,
                              size: 14,
                              color: validated
                                  ? validatedGreen
                                  : colors.onSurfaceVariant,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              '${feature.stepNumberFor(stage)}. ${stage.shortLabel}',
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: validated
                                    ? validatedText
                                    : colors.onSurfaceVariant,
                                fontWeight: validated
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      );
                    }(),
              ],
            ),
            if (hasPreservedDisabledData) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 14,
                    color: colors.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Les données déjà saisies sur une étape désactivée sont conservées et réapparaîtront si vous la réactivez.',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _WizardLaunchCard extends StatelessWidget {
  const _WizardLaunchCard({
    required this.cardKey,
    required this.icon,
    required this.title,
    required this.badge,
    required this.metrics,
    required this.description,
    required this.buttonLabel,
    required this.onOpen,
    this.isPrimary = false,
    this.isValidated = false,
  });

  final Key cardKey;
  final IconData icon;
  final String title;
  final String badge;
  final String metrics;
  final String description;
  final String buttonLabel;
  final VoidCallback? onOpen;
  final bool isPrimary;
  final bool isValidated;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final validatedGreen = isDark
        ? Colors.green.shade400
        : Colors.green.shade600;

    return Card(
      key: cardKey,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: isValidated
              ? validatedGreen
              : (isPrimary
                    ? colors.primary.withValues(alpha: 0.6)
                    : colors.outlineVariant),
          width: isValidated ? 1.6 : (isPrimary ? 1.4 : 1),
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: isPrimary
                          ? colors.primaryContainer
                          : colors.secondaryContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      icon,
                      size: 20,
                      color: isPrimary
                          ? colors.onPrimaryContainer
                          : colors.onSecondaryContainer,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          badge,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: isValidated
                                ? validatedGreen
                                : colors.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (isValidated) ...[
                    const SizedBox(width: 8),
                    Tooltip(
                      message: 'Étape Revue & Export clôturée',
                      child: Icon(
                        Icons.check_circle_rounded,
                        size: 20,
                        color: validatedGreen,
                      ),
                    ),
                  ],
                ],
              ),
              if (metrics.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    metrics,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Text(
                description,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 14),
              Align(
                alignment: Alignment.centerRight,
                child: isPrimary
                    ? FilledButton.icon(
                        onPressed: onOpen,
                        icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                        label: Text(buttonLabel),
                      )
                    : FilledButton.tonalIcon(
                        onPressed: onOpen,
                        icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                        label: Text(buttonLabel),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status, this.compact = false});

  final SpecPortfolioStatus status;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final (Color bg, Color fg, Color? borderColor) = switch (status) {
      SpecPortfolioStatus.validated => (
        Colors.green.withValues(alpha: isDark ? 0.22 : 0.12),
        isDark ? Colors.green.shade200 : Colors.green.shade800,
        Colors.green.withValues(alpha: isDark ? 0.48 : 0.34),
      ),
      SpecPortfolioStatus.inProgress => (
        colors.primaryContainer,
        colors.onPrimaryContainer,
        null,
      ),
      SpecPortfolioStatus.archived => (
        colors.surfaceContainerHighest,
        colors.onSurfaceVariant,
        null,
      ),
      SpecPortfolioStatus.draft => (
        colors.surfaceContainerHigh,
        colors.onSurfaceVariant,
        null,
      ),
    };
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6 : 8,
        vertical: compact ? 2 : 4,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
        border: borderColor == null ? null : Border.all(color: borderColor),
      ),
      child: Text(
        status.label,
        style: theme.textTheme.labelSmall?.copyWith(
          fontSize: compact ? 10.5 : null,
          fontWeight: FontWeight.w600,
          color: fg,
        ),
      ),
    );
  }
}

class _PriorityBadge extends StatelessWidget {
  const _PriorityBadge({required this.priority, this.compact = false});

  final RequirementPriority priority;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isMust = priority == RequirementPriority.must;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 5 : 7,
        vertical: compact ? 1.5 : 3,
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: isMust
              ? colors.primary.withValues(alpha: 0.5)
              : colors.outlineVariant,
        ),
      ),
      child: Text(
        priority.code,
        style: theme.textTheme.labelSmall?.copyWith(
          fontSize: compact ? 10 : null,
          fontWeight: FontWeight.w700,
          color: isMust ? colors.primary : colors.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _InitiativeDialogResult {
  const _InitiativeDialogResult({
    required this.code,
    required this.name,
    required this.description,
    required this.owner,
    required this.targetTimeframe,
    required this.priority,
    required this.status,
    required this.createFirstFeature,
  });

  final String code;
  final String name;
  final String description;
  final String owner;
  final String targetTimeframe;
  final RequirementPriority priority;
  final SpecPortfolioStatus status;
  final bool createFirstFeature;
}

class _PortfolioInitiativeDialog extends StatefulWidget {
  const _PortfolioInitiativeDialog({
    required this.existing,
    required this.defaultCode,
  });

  final SpecInitiative? existing;
  final String defaultCode;

  @override
  State<_PortfolioInitiativeDialog> createState() =>
      _PortfolioInitiativeDialogState();
}

class _PortfolioInitiativeDialogState
    extends State<_PortfolioInitiativeDialog> {
  late final TextEditingController _codeCtrl;
  late final TextEditingController _nameCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _ownerCtrl;
  late final TextEditingController _timeframeCtrl;
  late RequirementPriority _priority;
  late SpecPortfolioStatus _status;
  late bool _createFirstFeature;

  @override
  void initState() {
    super.initState();
    _codeCtrl = TextEditingController(text: widget.defaultCode);
    _nameCtrl = TextEditingController(text: widget.existing?.name ?? '');
    _descCtrl = TextEditingController(text: widget.existing?.description ?? '');
    _ownerCtrl = TextEditingController(text: widget.existing?.owner ?? '');
    _timeframeCtrl = TextEditingController(
      text: widget.existing?.targetTimeframe ?? '',
    );
    _priority = widget.existing?.priority ?? RequirementPriority.must;
    _status = widget.existing?.status ?? SpecPortfolioStatus.draft;
    _createFirstFeature = widget.existing == null;
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _ownerCtrl.dispose();
    _timeframeCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.existing == null
            ? 'Nouvelle initiative'
            : 'Modifier l’initiative',
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  SizedBox(
                    width: 130,
                    child: TextField(
                      key: const ValueKey('portfolio-initiative-code-field'),
                      controller: _codeCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Code',
                        hintText: 'INIT-01',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      key: const ValueKey('portfolio-initiative-name-field'),
                      controller: _nameCtrl,
                      autofocus: true,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Nom de l’initiative *',
                        hintText: 'Ex. Socle Parc & Réservations',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('portfolio-initiative-desc-field'),
                controller: _descCtrl,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Objectif stratégique & périmètre',
                  hintText:
                      'Résultat métier attendu, KPIs visés ou périmètre couvert…',
                  border: OutlineInputBorder(),
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _ownerCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Sponsor / Owner',
                        hintText: 'Ex. Direction Produit',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _timeframeCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Horizon cible',
                        hintText: 'Ex. MVP · T1 2027',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<RequirementPriority>(
                      isExpanded: true,
                      initialValue: _priority,
                      decoration: const InputDecoration(
                        labelText: 'Priorité MoSCoW',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        for (final p in RequirementPriority.values)
                          DropdownMenuItem(
                            value: p,
                            child: Text(
                              '${p.code} — ${p.label}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (val) {
                        if (val != null) setState(() => _priority = val);
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<SpecPortfolioStatus>(
                      isExpanded: true,
                      initialValue: _status,
                      decoration: const InputDecoration(
                        labelText: 'Statut',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        for (final s in SpecPortfolioStatus.values)
                          DropdownMenuItem(value: s, child: Text(s.label)),
                      ],
                      onChanged: (val) {
                        if (val != null) setState(() => _status = val);
                      },
                    ),
                  ),
                ],
              ),
              if (widget.existing == null) ...[
                const SizedBox(height: 8),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _createFirstFeature,
                  onChanged: (val) =>
                      setState(() => _createFirstFeature = val ?? true),
                  title: const Text(
                    'Créer automatiquement une première feature dans cette initiative',
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          key: const ValueKey('portfolio-initiative-save-btn'),
          onPressed: _nameCtrl.text.trim().isEmpty
              ? null
              : () => Navigator.of(context).pop(
                  _InitiativeDialogResult(
                    code: _codeCtrl.text,
                    name: _nameCtrl.text,
                    description: _descCtrl.text,
                    owner: _ownerCtrl.text,
                    targetTimeframe: _timeframeCtrl.text,
                    priority: _priority,
                    status: _status,
                    createFirstFeature: _createFirstFeature,
                  ),
                ),
          child: Text(widget.existing == null ? 'Créer' : 'Enregistrer'),
        ),
      ],
    );
  }
}

class _FeatureDialogResult {
  const _FeatureDialogResult({
    required this.initiativeId,
    required this.code,
    required this.name,
    required this.description,
    required this.targetRelease,
    required this.priority,
    required this.status,
    required this.disabledSpecStages,
  });

  final String initiativeId;
  final String code;
  final String name;
  final String description;
  final String targetRelease;
  final RequirementPriority priority;
  final SpecPortfolioStatus status;
  final Set<SpecForgeStage> disabledSpecStages;
}

class _PortfolioFeatureDialog extends StatefulWidget {
  const _PortfolioFeatureDialog({
    required this.initiatives,
    required this.existing,
    required this.initialInitiativeId,
    required this.defaultCode,
  });

  final List<SpecInitiative> initiatives;
  final SpecFeatureSpec? existing;
  final String initialInitiativeId;
  final String defaultCode;

  @override
  State<_PortfolioFeatureDialog> createState() =>
      _PortfolioFeatureDialogState();
}

class _PortfolioFeatureDialogState extends State<_PortfolioFeatureDialog> {
  late String _selectedInitId;
  late final TextEditingController _codeCtrl;
  late final TextEditingController _nameCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _releaseCtrl;
  late RequirementPriority _priority;
  late SpecPortfolioStatus _status;
  late Set<SpecForgeStage> _disabledSpecStages;

  @override
  void initState() {
    super.initState();
    _selectedInitId = widget.initialInitiativeId;
    _codeCtrl = TextEditingController(text: widget.defaultCode);
    _nameCtrl = TextEditingController(text: widget.existing?.name ?? '');
    _descCtrl = TextEditingController(text: widget.existing?.description ?? '');
    _releaseCtrl = TextEditingController(
      text: widget.existing?.targetRelease ?? '',
    );
    _priority = widget.existing?.priority ?? RequirementPriority.must;
    _status = widget.existing?.status ?? SpecPortfolioStatus.draft;
    _disabledSpecStages = Set<SpecForgeStage>.from(
      widget.existing?.disabledSpecStages ?? const <SpecForgeStage>{},
    );
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _releaseCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.existing == null
            ? 'Nouvelle feature'
            : 'Modifier le cadrage de la feature',
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButtonFormField<String>(
                key: const ValueKey('portfolio-feature-initiative-dropdown'),
                isExpanded: true,
                initialValue: _selectedInitId,
                decoration: const InputDecoration(
                  labelText: 'Initiative parente',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final init in widget.initiatives)
                    DropdownMenuItem(
                      value: init.id,
                      child: Text(
                        init.displayLabel,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (val) {
                  if (val != null) setState(() => _selectedInitId = val);
                },
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  SizedBox(
                    width: 130,
                    child: TextField(
                      key: const ValueKey('portfolio-feature-code-field'),
                      controller: _codeCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Code',
                        hintText: 'FEAT-01',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      key: const ValueKey('portfolio-feature-name-field'),
                      controller: _nameCtrl,
                      autofocus: true,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Nom de la feature *',
                        hintText: 'Ex. Réservation de véhicule',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('portfolio-feature-desc-field'),
                controller: _descCtrl,
                minLines: 3,
                maxLines: 5,
                decoration: const InputDecoration(
                  labelText:
                      'Description & hypothèse de valeur (transmise aux Wizards)',
                  hintText:
                      'Utilisateurs concernés, parcours principal, règles clés…',
                  border: OutlineInputBorder(),
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('portfolio-feature-release-field'),
                      controller: _releaseCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Lot / Jalon cible',
                        hintText: 'Ex. MVP, Lot 1, V2',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<RequirementPriority>(
                      isExpanded: true,
                      initialValue: _priority,
                      decoration: const InputDecoration(
                        labelText: 'Priorité MoSCoW',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        for (final p in RequirementPriority.values)
                          DropdownMenuItem(
                            value: p,
                            child: Text(
                              '${p.code} — ${p.label}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (val) {
                        if (val != null) setState(() => _priority = val);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<SpecPortfolioStatus>(
                isExpanded: true,
                initialValue: _status,
                decoration: const InputDecoration(
                  labelText: 'Statut',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final s in SpecPortfolioStatus.values)
                    DropdownMenuItem(value: s, child: Text(s.label)),
                ],
                onChanged: (val) {
                  if (val != null) setState(() => _status = val);
                },
              ),
              const SizedBox(height: 14),
              Material(
                color: Theme.of(context).colorScheme.surfaceContainerLow,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: BorderSide(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Étapes de spécification optionnelles',
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Choisissez les ateliers facultatifs à inclure dans le Wizard de spécification pour cette feature.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      for (final stage in SpecForgeStage.optionalStages)
                        CheckboxListTile(
                          key: ValueKey(
                            'portfolio-feature-dialog-stage-${stage.name}',
                          ),
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          value: !_disabledSpecStages.contains(stage),
                          onChanged: (enabled) => setState(() {
                            if (enabled ?? true) {
                              _disabledSpecStages.remove(stage);
                            } else {
                              _disabledSpecStages.add(stage);
                            }
                          }),
                          title: Text(stage.title),
                          subtitle: Text(
                            stage.agentSubtitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          key: const ValueKey('portfolio-feature-save-btn'),
          onPressed: _nameCtrl.text.trim().isEmpty
              ? null
              : () => Navigator.of(context).pop(
                  _FeatureDialogResult(
                    initiativeId: _selectedInitId,
                    code: _codeCtrl.text,
                    name: _nameCtrl.text,
                    description: _descCtrl.text,
                    targetRelease: _releaseCtrl.text,
                    priority: _priority,
                    status: _status,
                    disabledSpecStages: Set<SpecForgeStage>.unmodifiable(
                      _disabledSpecStages,
                    ),
                  ),
                ),
          child: Text(widget.existing == null ? 'Créer' : 'Enregistrer'),
        ),
      ],
    );
  }
}

