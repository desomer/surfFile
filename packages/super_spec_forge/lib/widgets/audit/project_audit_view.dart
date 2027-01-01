/// Vue Desktop de l'étape transversale « Revue & Audit projet » ([ProjectAuditView]),
/// située dans Évaluer, entre le Wizard BDD/Gherkin & TDD et l'Estimation de coût IT.
library;

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../../models/project_audit_spec.dart';
import '../../models/qa/qa_forge_stage.dart';
import '../../models/spec_coherence_issue.dart';
import '../../models/spec_forge_prism.dart';
import '../../models/spec_forge_project.dart';
import '../../models/spec_forge_stage.dart';
import '../../models/ux/ux_forge_stage.dart';
import '../../services/cross_feature_object_analyzer.dart';
import '../../services/exporters/project_audit_markdown_exporter.dart';
import '../../services/identity_memo.dart';
import '../../services/project_audit_analyzer.dart';
import '../../services/spec_forge_controller.dart';
import '../spec_anomaly_dialog.dart';
import '../spec_forge_prism_scope.dart';
import '../spec_split_handle.dart';
import '../workspace/markdown_viewer_dialog.dart';
import 'project_audit_ai_chat_pane.dart';

/// Callback de saut direct depuis un constat d'audit ou la matrice de maturité
/// vers un wizard (`spec`, `ux`, `qa`, `cost`) et éventuellement une étape précise.
typedef ProjectAuditJumpCallback =
    void Function({
      String? featureId,
      required String targetWizard,
      String? targetStageName,
      String? targetDomainId,
      String? focusObjectId,
    });

/// Vue consolidée 360° de revue & audit à l'échelle du projet complet combinant :
/// - Volet Chat IA Auditeur Projet redimensionnable à gauche,
/// - Atelier multi-onglets à droite : Synthèse & Décision Go/No-Go, Anomalies & Constats
///   filtrables avec saut direct, Gouvernance inter-features, Dérive Spec ↔ Design et
///   Export du rapport d'audit Markdown.
class ProjectAuditView extends StatefulWidget {
  /// Crée la vue connectée au [controller].
  const ProjectAuditView({
    required this.controller,
    this.onContinueToCostWizard,
    this.onJumpToTarget,
    this.pickAttachments,
    this.pasteAttachments,
    this.hasClipboardMedia,
    this.pasteClipboardMedia,
    this.markdownViewerSurfaceBuilder,
    this.markdownBrowserLauncher,
    super.key,
  });

  /// Contrôleur principal.
  final SpecForgeController controller;

  /// Callback d'enchaînement vers l'Estimation de coût IT.
  final VoidCallback? onContinueToCostWizard;

  /// Callback de navigation directe vers la cible d'un constat (feature/wizard/étape/lexique/design).
  final ProjectAuditJumpCallback? onJumpToTarget;

  /// Sélecteur optionnel de fichiers pour le chat IA.
  final Future<List<VibeChatAttachment>> Function()? pickAttachments;

  /// Lecteur optionnel du presse-papiers pour le chat IA.
  final Future<List<VibeChatAttachment>> Function()? pasteAttachments;

  /// Prédicat optionnel indiquant la présence d'un média dans le presse-papiers.
  final bool Function()? hasClipboardMedia;

  /// Lecteur optionnel d'images/fichiers du presse-papiers sur `Ctrl+V`.
  final Future<List<VibeChatAttachment>> Function()? pasteClipboardMedia;

  /// Constructeur optionnel pour remplacer la WebView dans le visualisateur Markdown (tests).
  final SpecMarkdownViewerSurfaceBuilder? markdownViewerSurfaceBuilder;

  /// Lanceur navigateur optionnel pour le visualisateur Markdown (tests).
  final SpecMarkdownBrowserLauncher? markdownBrowserLauncher;

  @override
  State<ProjectAuditView> createState() => _ProjectAuditViewState();
}

class _ProjectAuditViewState extends State<ProjectAuditView> {
  final _reportMemo =
      IdentityMemo<({ProjectAuditReport report, String markdown})>();
  final GlobalKey _splitRowKey = GlobalKey();
  double _chatPaneFraction = 0.30;
  double _chatDragOffset = SpecSplitHandle.width / 2;

  String _searchQuery = '';
  CoherenceSeverity? _severityFilter;
  ProjectAuditCategory? _categoryFilter;
  String? _featureFilterId;
  bool _showAcknowledged = false;

  late ProjectAuditDecision _draftDecision;
  final TextEditingController _reviewerController = TextEditingController();
  final TextEditingController _summaryController = TextEditingController();
  String? _syncedProjectId;
  ProjectAuditSpec? _syncedAudit;

  @override
  void initState() {
    super.initState();
    _syncDecisionDraftFromController(force: true);
  }

  @override
  void dispose() {
    _reviewerController.dispose();
    _summaryController.dispose();
    super.dispose();
  }

  void _syncDecisionDraftFromController({bool force = false}) {
    final project = widget.controller.project;
    if (project == null) return;
    final audit = project.projectAudit;
    if (!force &&
        _syncedProjectId == project.id &&
        _syncedAudit?.decision == audit.decision &&
        _syncedAudit?.reviewerName == audit.reviewerName &&
        _syncedAudit?.decisionSummary == audit.decisionSummary) {
      return;
    }
    _syncedProjectId = project.id;
    _syncedAudit = audit;
    _draftDecision = audit.decision;
    if (_reviewerController.text != audit.reviewerName) {
      _reviewerController.text = audit.reviewerName;
    }
    if (_summaryController.text != audit.decisionSummary) {
      _summaryController.text = audit.decisionSummary;
    }
  }

  void _toggleChatPane() {
    setState(() {
      _chatPaneFraction = _chatPaneFraction <= 0.0 ? 0.30 : 0.0;
    });
  }

  Future<void> _saveDecision() async {
    await widget.controller.updateProjectAuditDecision(
      decision: _draftDecision,
      reviewerName: _reviewerController.text,
      summary: _summaryController.text,
    );
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            'Décision d’audit enregistrée : ${_draftDecision.label}',
          ),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
  }

  Future<void> _exportReportToDisk(
    BuildContext context, {
    required SpecForgeProject project,
    required String markdown,
  }) async {
    final sep = Platform.pathSeparator;
    final safeId = _safeName(project.id);
    final safeProject = _safeName(project.name);
    final dirPath =
        '${widget.controller.store.rootDirectory.path}${sep}exports$sep$safeId${sep}audit';
    try {
      final dir = Directory(dirPath);
      await dir.create(recursive: true);
      final file = File('$dirPath$sep${safeProject}_audit_projet.md');
      await file.writeAsString(markdown, flush: true);
      if (!context.mounted) return;
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Rapport d’audit exporté : ${file.path}'),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 3),
          ),
        );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Échec de l’export : $e'),
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
  }

  static String _safeName(String raw) {
    final cleaned = raw
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_-]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return cleaned.isEmpty ? 'projet' : cleaned;
  }

  @override
  Widget build(BuildContext context) {
    final project = widget.controller.project;
    if (project == null) return const SizedBox.shrink();
    _syncDecisionDraftFromController();

    final companyGlossary = widget.controller.companyGlossary;
    final modelPreferences = widget.controller.modelPreferences;
    final domainCatalog = widget.controller.domainCatalog;
    final (:report, markdown: markdownReport) = _reportMemo.resolve(
      [project, companyGlossary, modelPreferences, domainCatalog],
      () {
        final report = ProjectAuditAnalyzer.analyze(
          project,
          companyGlossary: companyGlossary,
          modelPreferences: modelPreferences,
          domainCatalog: domainCatalog,
        );
        return (
          report: report,
          markdown: ProjectAuditMarkdownExporter.export(project, report),
        );
      },
    );

    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Column(
      key: const ValueKey('spec-project-audit-view'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildHeaderBanner(
          context,
          theme,
          colors,
          project,
          report,
          markdownReport,
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              const dividerWidth = SpecSplitHandle.width;
              const collapsedRailWidth = 38.0;
              const minChatWidth = 260.0;
              const minWorkspaceWidth = 420.0;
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

              return SpecChatSplitRow(
                key: _splitRowKey,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (isCollapsed)
                    Container(
                      key: const ValueKey('project-audit-chat-collapsed'),
                      width: collapsedRailWidth,
                      color: colors.surfaceContainerLow,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Column(
                        children: [
                          IconButton(
                            key: const ValueKey('project-audit-chat-expand-btn'),
                            visualDensity: VisualDensity.compact,
                            tooltip: 'Afficher l’Auditeur Projet / Évolution IA',
                            onPressed: _toggleChatPane,
                            icon: const Icon(Icons.chevron_right_rounded),
                          ),
                          const SizedBox(height: 8),
                          Icon(
                            Icons.fact_check_outlined,
                            size: 16,
                            color: colors.onSurfaceVariant,
                          ),
                        ],
                      ),
                    )
                  else
                    SizedBox(
                      key: const ValueKey('project-audit-chat-pane'),
                      width: chatWidth,
                      child: ProjectAuditAiChatPane(
                        controller: widget.controller,
                        onCollapse: _toggleChatPane,
                        pickAttachments: widget.pickAttachments,
                        pasteAttachments: widget.pasteAttachments,
                        hasClipboardMedia: widget.hasClipboardMedia,
                        pasteClipboardMedia: widget.pasteClipboardMedia,
                      ),
                    ),
                  SpecSplitHandle(
                    key: const ValueKey('project-audit-split-handle'),
                    onDoubleTap: () => setState(() => _chatPaneFraction = 0.30),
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
                          : 0.60;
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
                    child: _buildTabbedWorkspace(
                      context,
                      theme,
                      colors,
                      project,
                      report,
                      markdownReport,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildHeaderBanner(
    BuildContext context,
    ThemeData theme,
    ColorScheme colors,
    SpecForgeProject project,
    ProjectAuditReport report,
    String markdownReport,
  ) {
    final decision = project.projectAudit.decision;
    final decisionStyle = _decisionColors(decision, colors);

    return Container(
      key: const ValueKey('spec-project-audit-banner'),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 17,
                backgroundColor: colors.primaryContainer,
                child: Icon(
                  Icons.fact_check_rounded,
                  size: 18,
                  color: colors.onPrimaryContainer,
                ),
              ),
              const SizedBox(width: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Revue & Audit projet / évolution — ${project.name}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '${report.activeFeatureSummaries.length} feature(s) auditée(s) · '
                      '${report.errorsCount} erreur(s) · '
                      '${report.warningsCount} attention(s) · '
                      'Score ${report.readinessScore}/100',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Builder(
                builder: (context) {
                  final isDecisionAlert =
                      decision == ProjectAuditDecision.noGo ||
                      decision == ProjectAuditDecision.goWithReserves;
                  final pill = Container(
                    key: isDecisionAlert
                        ? null
                        : const ValueKey('project-audit-decision-badge'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: decisionStyle.bg,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: decisionStyle.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          decisionStyle.icon,
                          size: 15,
                          color: decisionStyle.fg,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          decision.shortLabel,
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: decisionStyle.fg,
                          ),
                        ),
                      ],
                    ),
                  );
                  if (!isDecisionAlert) return pill;
                  return Tooltip(
                    message: 'Cliquer pour voir le détail de la décision et des réserves',
                    child: Material(
                      type: MaterialType.transparency,
                      child: InkWell(
                        key: const ValueKey('project-audit-decision-badge'),
                        borderRadius: BorderRadius.circular(20),
                        onTap: () => showSpecAnomalyDialog(
                          context,
                          title: 'Décision d’audit : ${decision.label}',
                          subtitle:
                              '${project.name} · Score de maturité ${report.readinessScore}/100',
                          summary: project.projectAudit.decisionSummary
                                  .trim()
                                  .isNotEmpty
                              ? 'Synthèse du comité${project.projectAudit.reviewerName.trim().isNotEmpty ? ' (${project.projectAudit.reviewerName.trim()})' : ''} : '
                                    '${project.projectAudit.decisionSummary.trim()}'
                              : null,
                          items: report.activeFindings.isNotEmpty
                              ? <SpecAnomalyCauseItem>[
                                  for (final f in report.activeFindings)
                                    SpecAnomalyCauseItem(
                                      code: f.code,
                                      title: f.title,
                                      description: f.description,
                                      suggestion: f.suggestion,
                                      severity: f.severity,
                                    ),
                                ]
                              : <SpecAnomalyCauseItem>[
                                  SpecAnomalyCauseItem(
                                    code: decision.name.toUpperCase(),
                                    title: decision.label,
                                    description: project
                                            .projectAudit
                                            .decisionSummary
                                            .trim()
                                            .isNotEmpty
                                        ? project.projectAudit.decisionSummary
                                        : 'Le jalon d’audit est positionné à « ${decision.label} ».',
                                    severity:
                                        decision == ProjectAuditDecision.noGo
                                        ? CoherenceSeverity.error
                                        : CoherenceSeverity.warning,
                                  ),
                                ],
                        ),
                        child: pill,
                      ),
                    ),
                  );
                },
              ),
              OutlinedButton.icon(
                key: const ValueKey('project-audit-export-btn'),
                onPressed: () => _exportReportToDisk(
                  context,
                  project: project,
                  markdown: markdownReport,
                ),
                icon: const Icon(Icons.save_alt_rounded, size: 16),
                label: const Text('Exporter (.md)'),
              ),
              if (widget.onContinueToCostWizard != null &&
                  !(SpecForgePrismScope.of(context).role ==
                          SpecForgeRole.product &&
                      SpecForgePrismScope.of(context).roleLevel.isIntermediate))
                FilledButton.icon(
                  key: const ValueKey('project-audit-continue-to-cost-btn'),
                  onPressed: widget.controller.isSending
                      ? null
                      : widget.onContinueToCostWizard,
                  icon: const Icon(Icons.calculate_rounded, size: 16),
                  label: const Text('Estimation de coût IT'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTabbedWorkspace(
    BuildContext context,
    ThemeData theme,
    ColorScheme colors,
    SpecForgeProject project,
    ProjectAuditReport report,
    String markdownReport,
  ) {
    final crossSummary = report.portfolioCrossObjectSummary;
    return DefaultTabController(
      key: const ValueKey('project-audit-tabs'),
      length: 5,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              const Tab(
                key: ValueKey('project-audit-tab-overview'),
                text: 'Synthèse & Décision',
              ),
              Tab(
                key: const ValueKey('project-audit-tab-findings'),
                text: 'Anomalies & Constats (${report.activeFindings.length})',
              ),
              Tab(
                key: const ValueKey('project-audit-tab-cross-feature'),
                text:
                    'Inter-features (${crossSummary.sharedCanonicalObjectCount})',
              ),
              Tab(
                key: const ValueKey('project-audit-tab-design-drift'),
                text: 'Dérive Design (${report.driftedDomainsCount})',
              ),
              const Tab(
                key: ValueKey('project-audit-tab-report'),
                text: 'Rapport (.md)',
              ),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                _buildOverviewTab(context, theme, colors, project, report),
                _buildFindingsTab(context, theme, colors, project, report),
                _buildCrossFeatureTab(context, theme, colors, report),
                _buildDesignDriftTab(context, theme, colors, report),
                _buildReportTab(
                  context,
                  theme,
                  colors,
                  project,
                  markdownReport,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOverviewTab(
    BuildContext context,
    ThemeData theme,
    ColorScheme colors,
    SpecForgeProject project,
    ProjectAuditReport report,
  ) {
    final recStyle = _decisionColors(report.recommendedDecision, colors);
    return ListView(
      key: const ValueKey('project-audit-overview-list'),
      padding: const EdgeInsets.all(20),
      children: [
        // 1. Cartes KPI
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _AuditKpiCard(
              key: const ValueKey('project-audit-kpi-score'),
              icon: Icons.speed_rounded,
              label: 'Maturité avant chiffrage',
              value: '${report.readinessScore} / 100',
              subtitle: 'Avis auto : ${report.recommendedDecision.shortLabel}',
              accentColor: recStyle.fg,
            ),
            _AuditKpiCard(
              icon: Icons.account_tree_outlined,
              label: 'Features auditées',
              value: '${report.activeFeatureSummaries.length}',
              subtitle:
                  '${project.initiatives.length} initiative(s) · ${report.lexiconTermsCount} terme(s) lexique',
              accentColor: colors.primary,
            ),
            _AuditKpiCard(
              icon: Icons.error_outline_rounded,
              label: 'Anomalies actives',
              value: '${report.errorsCount} E · ${report.warningsCount} A',
              subtitle:
                  '${report.infosCount} suggestion(s) · ${report.acknowledgedFindings.length} acquittée(s)',
              accentColor: report.errorsCount > 0
                  ? colors.error
                  : (report.warningsCount > 0
                        ? colors.tertiary
                        : colors.primary),
            ),
            _AuditKpiCard(
              icon: Icons.hub_outlined,
              label: 'Transverse & Design',
              value:
                  '${report.portfolioCrossObjectSummary.sharedCanonicalObjectCount} partagé(s)',
              subtitle:
                  '${report.driftedDomainsCount} domaine(s) applicatif(s) Design en dérive',
              accentColor: report.driftedDomainsCount > 0
                  ? colors.tertiary
                  : colors.secondary,
            ),
          ],
        ),
        const SizedBox(height: 20),

        // 2. Carte Décision Go / Go sous réserve / No-Go
        Card(
          key: const ValueKey('project-audit-gate-card'),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: colors.outlineVariant),
          ),
          child: Padding(
            padding: const EdgeInsets.all(18),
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
                        Icon(
                          Icons.gavel_rounded,
                          size: 20,
                          color: colors.primary,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Jalon de validation avant Estimation de coût IT',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    Chip(
                      avatar: Icon(recStyle.icon, size: 15, color: recStyle.fg),
                      label: Text(
                        'Recommandé : ${report.recommendedDecision.label}',
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final option in ProjectAuditDecision.values)
                      ChoiceChip(
                        key: ValueKey('project-audit-decision-${option.name}'),
                        selected: _draftDecision == option,
                        label: Text(option.label),
                        onSelected: widget.controller.isSending
                            ? null
                            : (_) => setState(() => _draftDecision = option),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextField(
                        key: const ValueKey('project-audit-reviewer-field'),
                        controller: _reviewerController,
                        decoration: const InputDecoration(
                          labelText: 'Valideur / Comité de revue',
                          hintText: 'Ex. Comité Produit & Architecture',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 4,
                      child: TextField(
                        key: const ValueKey('project-audit-summary-field'),
                        controller: _summaryController,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText:
                              'Synthèse, réserves ou prérequis avant chiffrage',
                          hintText:
                              'Consignez les arbitrages, réserves à lever ou points de vigilance pour le chiffrage…',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (project.projectAudit.reviewedAt != null)
                      Text(
                        'Dernière mise à jour : ${project.projectAudit.reviewedAt!.toLocal().toString().substring(0, 16)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      )
                    else
                      Text(
                        'Statuez sur le jalon puis poursuivez vers le chiffrage IT.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    FilledButton.icon(
                      key: const ValueKey('project-audit-save-decision-btn'),
                      onPressed: widget.controller.isSending
                          ? null
                          : _saveDecision,
                      icon: const Icon(Icons.check_circle_outline_rounded, size: 17),
                      label: const Text('Enregistrer la décision'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),

        // 3. Matrice de maturité par Initiative & Feature
        Text(
          'Matrice de maturité du portefeuille (${report.featureSummaries.length} feature(s))',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 10),
        for (final feat in report.featureSummaries)
          _FeatureReadinessCard(
            summary: feat,
            findings: [
              for (final finding in report.activeFindings)
                if (finding.featureId == feat.featureId) finding,
            ],
            onJump: widget.onJumpToTarget,
          ),
      ],
    );
  }

  Widget _buildFindingsTab(
    BuildContext context,
    ThemeData theme,
    ColorScheme colors,
    SpecForgeProject project,
    ProjectAuditReport report,
  ) {
    final query = _searchQuery.trim().toLowerCase();
    final filtered = report.findings.where((f) {
      if (!_showAcknowledged && f.acknowledged) return false;
      if (_severityFilter != null && f.severity != _severityFilter) {
        return false;
      }
      if (_categoryFilter != null && f.category != _categoryFilter) {
        return false;
      }
      if (_featureFilterId != null && _featureFilterId!.isNotEmpty) {
        if (_featureFilterId == '__project__') {
          if (f.featureId.isNotEmpty) return false;
        } else if (f.featureId != _featureFilterId) {
          return false;
        }
      }
      if (query.isEmpty) return true;
      return f.title.toLowerCase().contains(query) ||
          f.description.toLowerCase().contains(query) ||
          f.code.toLowerCase().contains(query) ||
          f.featureCode.toLowerCase().contains(query) ||
          f.featureName.toLowerCase().contains(query) ||
          f.targetRef.toLowerCase().contains(query);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            border: Border(bottom: BorderSide(color: colors.outlineVariant)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('project-audit-findings-search'),
                      decoration: InputDecoration(
                        hintText:
                            'Filtrer par code, titre, feature ou référence…',
                        prefixIcon: const Icon(Icons.search_rounded, size: 18),
                        isDense: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onChanged: (v) => setState(() => _searchQuery = v),
                    ),
                  ),
                  const SizedBox(width: 10),
                  DropdownButtonHideUnderline(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        border: Border.all(color: colors.outlineVariant),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: DropdownButton<String?>(
                        key: const ValueKey(
                          'project-audit-feature-filter-dropdown',
                        ),
                        value: _featureFilterId,
                        hint: const Text('Toutes features'),
                        isDense: true,
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('Tout le projet / évolution'),
                          ),
                          const DropdownMenuItem<String?>(
                            value: '__project__',
                            child: Text('Transverse projet / évolution'),
                          ),
                          for (final f in project.allFeatures)
                            DropdownMenuItem<String?>(
                              value: f.id,
                              child: Text(f.displayLabel),
                            ),
                        ],
                        onChanged: (v) =>
                            setState(() => _featureFilterId = v),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilterChip(
                    key: const ValueKey('project-audit-show-ack-chip'),
                    selected: _showAcknowledged,
                    label: Text(
                      'Acquittées (${report.acknowledgedFindings.length})',
                    ),
                    visualDensity: VisualDensity.compact,
                    onSelected: (v) => setState(() => _showAcknowledged = v),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final sev in CoherenceSeverity.values)
                    FilterChip(
                      key: ValueKey('project-audit-sev-${sev.name}'),
                      selected: _severityFilter == sev,
                      label: Text(sev.label),
                      visualDensity: VisualDensity.compact,
                      onSelected: (sel) => setState(
                        () => _severityFilter = sel ? sev : null,
                      ),
                    ),
                  const SizedBox(width: 6),
                  for (final cat in ProjectAuditCategory.values)
                    FilterChip(
                      key: ValueKey('project-audit-cat-${cat.name}'),
                      selected: _categoryFilter == cat,
                      label: Text(cat.label),
                      visualDensity: VisualDensity.compact,
                      onSelected: (sel) => setState(
                        () => _categoryFilter = sel ? cat : null,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.verified_rounded,
                          size: 42,
                          color: colors.primary,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Aucun constat ne correspond aux filtres actifs.',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  key: const ValueKey('project-audit-findings-list'),
                  padding: const EdgeInsets.all(16),
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final finding = filtered[index];
                    return _AuditFindingCard(
                      finding: finding,
                      onJump: finding.canJumpToTarget &&
                              widget.onJumpToTarget != null
                          ? () => widget.onJumpToTarget!(
                              featureId: finding.featureId.isNotEmpty
                                  ? finding.featureId
                                  : null,
                              targetWizard: finding.targetWizard,
                              targetStageName:
                                  finding.targetStageName.isNotEmpty
                                  ? finding.targetStageName
                                  : null,
                              targetDomainId: finding.targetDomainId.isNotEmpty
                                  ? finding.targetDomainId
                                  : null,
                            )
                          : null,
                      onToggleAck: () => widget.controller
                          .toggleProjectAuditFindingAcknowledged(finding.id),
                      onDeleteAi: finding.isAi
                          ? () => widget.controller.removeProjectAuditAiFinding(
                              finding.id,
                            )
                          : null,
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildCrossFeatureTab(
    BuildContext context,
    ThemeData theme,
    ColorScheme colors,
    ProjectAuditReport report,
  ) {
    final cross = report.portfolioCrossObjectSummary;
    final sharedFeatures = <({
      FeatureAuditSummary summary,
      FeatureCrossObjectReport report,
    })>[];
    for (final fSummary in report.activeFeatureSummaries) {
      final fReport = cross.reportForFeature(fSummary.featureId);
      if (fReport != null && fReport.sharedObjectCount > 0) {
        sharedFeatures.add((summary: fSummary, report: fReport));
      }
    }

    return ListView(
      key: const ValueKey('project-audit-cross-feature-list'),
      padding: const EdgeInsets.all(20),
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _AuditKpiCard(
              icon: Icons.data_object_rounded,
              label: 'Objets canoniques uniques',
              value: '${cross.uniqueCanonicalObjectCount}',
              subtitle: 'Sur l’ensemble des features actives',
              accentColor: colors.primary,
            ),
            _AuditKpiCard(
              icon: Icons.hub_rounded,
              label: 'Objets partagés inter-features',
              value: '${cross.sharedCanonicalObjectCount}',
              subtitle: 'Présents dans au moins 2 features',
              accentColor: colors.secondary,
            ),
            _AuditKpiCard(
              icon: Icons.warning_amber_rounded,
              label: 'Features en alerte',
              value: '${cross.featuresWithWarningsCount}',
              subtitle: 'Divergence cassante ou impact aval RG/UX/QA',
              accentColor: cross.featuresWithWarningsCount > 0
                  ? colors.error
                  : colors.primary,
            ),
          ],
        ),
        const SizedBox(height: 18),
        if (sharedFeatures.isEmpty)
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: colors.outlineVariant),
            ),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  Icon(
                    Icons.check_circle_outline_rounded,
                    color: colors.primary,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Aucun objet métier n’est partagé entre plusieurs features actives (ou le projet ne comporte qu’une seule feature active).',
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          for (final entry in sharedFeatures)
            Card(
              elevation: 0,
              margin: const EdgeInsets.only(bottom: 12),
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
                        Expanded(
                          child: Text(
                            entry.summary.displayLabel,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Text(
                          '${entry.report.sharedObjectCount} objet(s) partagé(s)',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 18),
                    for (final obj in entry.report.byObjectId.values)
                      if (obj.isSharedAcrossFeatures)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: obj.hasBreakingValidatedWarning
                                  ? colors.errorContainer.withValues(alpha: 0.35)
                                  : colors.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: obj.hasBreakingValidatedWarning
                                    ? colors.error.withValues(alpha: 0.4)
                                    : colors.outlineVariant,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '${obj.objectName} (${obj.technicalName})',
                                        style: theme.textTheme.labelLarge
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                    ),
                                    if (widget.onJumpToTarget != null)
                                      TextButton.icon(
                                        onPressed: () =>
                                            widget.onJumpToTarget!(
                                              featureId:
                                                  entry.summary.featureId,
                                              targetWizard: 'spec',
                                              targetStageName: SpecForgeStage
                                                  .businessObjects
                                                  .name,
                                              focusObjectId: obj.objectId,
                                            ),
                                        style: TextButton.styleFrom(
                                          visualDensity: VisualDensity.compact,
                                        ),
                                        icon: const Icon(
                                          Icons.open_in_new_rounded,
                                          size: 15,
                                        ),
                                        label: const Text('Inspecter'),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                for (final link in obj.siblingLinks) ...[
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 4,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Chip(
                                        visualDensity: VisualDensity.compact,
                                        label: Text(link.featureDisplayLabel),
                                      ),
                                      _DivergenceBadge(
                                        divergence: link.divergence,
                                        onTap:
                                            link.divergence ==
                                                    CrossFeatureDivergenceKind
                                                        .breaking ||
                                                link.divergence ==
                                                    CrossFeatureDivergenceKind
                                                        .behindSibling ||
                                                link
                                                    .downstreamImpacts
                                                    .isNotEmpty
                                            ? () => showSpecAnomalyDialog(
                                                context,
                                                title:
                                                    '${obj.objectName} (${obj.technicalName}) — ${link.divergence.label}',
                                                subtitle:
                                                    'Comparaison avec ${link.featureDisplayLabel}',
                                                items: <SpecAnomalyCauseItem>[
                                                  for (final diff
                                                      in link
                                                          .differenceSummaries)
                                                    SpecAnomalyCauseItem(
                                                      code: obj.technicalName,
                                                      title:
                                                          'Écart structurel inter-features',
                                                      description: diff,
                                                      suggestion:
                                                          'Synchronisez l’objet via « Importer / Synchroniser… » dans l’atelier Objets métiers.',
                                                      severity:
                                                          link.divergence ==
                                                              CrossFeatureDivergenceKind
                                                                  .breaking
                                                          ? CoherenceSeverity
                                                                .error
                                                          : CoherenceSeverity
                                                                .warning,
                                                    ),
                                                  for (final impact
                                                      in link.downstreamImpacts)
                                                    SpecAnomalyCauseItem(
                                                      code:
                                                          '${impact.featureCode} · ${impact.artifactRef}',
                                                      title:
                                                          'Impact aval [${impact.area.label}]',
                                                      description:
                                                          impact.summary,
                                                      suggestion:
                                                          'Vérifiez la compatibilité de ${impact.artifactRef} dans ${impact.featureCode}.',
                                                    ),
                                                ],
                                              )
                                            : null,
                                      ),
                                    ],
                                  ),
                                  for (final diff in link.differenceSummaries)
                                    Padding(
                                      padding: const EdgeInsets.only(
                                        left: 8,
                                        top: 3,
                                      ),
                                      child: Text(
                                        '• $diff',
                                        style: theme.textTheme.bodySmall,
                                      ),
                                    ),
                                  for (final impact in link.downstreamImpacts)
                                    Padding(
                                      padding: const EdgeInsets.only(
                                        left: 8,
                                        top: 3,
                                      ),
                                      child: Text(
                                        '⚠ [${impact.area.label}] ${impact.featureCode} / ${impact.artifactRef} : ${impact.summary}',
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(color: colors.error),
                                      ),
                                    ),
                                  const SizedBox(height: 4),
                                ],
                              ],
                            ),
                          ),
                        ),
                  ],
                ),
              ),
            ),
      ],
    );
  }

  Widget _buildDesignDriftTab(
    BuildContext context,
    ThemeData theme,
    ColorScheme colors,
    ProjectAuditReport report,
  ) {
    final reports = report.domainDriftReports.values.toList();
    if (reports.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.architecture_rounded,
                size: 42,
                color: colors.onSurfaceVariant,
              ),
              const SizedBox(height: 10),
              Text(
                'Aucun domaine applicatif Design n’est encore déclaré dans ce workspace.',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Dès que vous promouvrez des objets métiers vers l’espace Design, les écarts éventuels Spec ↔ Design s’afficheront ici.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      key: const ValueKey('project-audit-design-drift-list'),
      padding: const EdgeInsets.all(20),
      itemCount: reports.length,
      itemBuilder: (context, index) {
        final dReport = reports[index];
        return Card(
          elevation: 0,
          margin: const EdgeInsets.only(bottom: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(
              color: dReport.hasAnyDrift
                  ? colors.error.withValues(alpha: 0.45)
                  : colors.outlineVariant,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          dReport.hasAnyDrift
                              ? Icons.sync_problem_rounded
                              : Icons.verified_rounded,
                          size: 20,
                          color: dReport.hasAnyDrift
                              ? colors.error
                              : colors.primary,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          dReport.domainName,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Chip(
                          visualDensity: VisualDensity.compact,
                          label: Text(
                            dReport.hasAnyDrift
                                ? '${dReport.driftedContractsCount} contrat(s) · ${dReport.linkedSpecRefDrifts.length} réf.'
                                : 'Synchronisé',
                          ),
                        ),
                        if (widget.onJumpToTarget != null) ...[
                          const SizedBox(width: 8),
                          OutlinedButton.icon(
                            key: ValueKey(
                              'project-audit-open-design-${dReport.domainId}',
                            ),
                            onPressed: () => widget.onJumpToTarget!(
                              targetWizard: 'design',
                              targetDomainId: dReport.domainId,
                            ),
                            icon: const Icon(
                              Icons.design_services_outlined,
                              size: 15,
                            ),
                            label: const Text('Ouvrir Design'),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
                if (dReport.driftedContracts.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  for (final contract in dReport.driftedContracts)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            contract.isMissingInSpec
                                ? Icons.error_outline_rounded
                                : Icons.warning_amber_rounded,
                            size: 16,
                            color: contract.isMissingInSpec
                                ? colors.error
                                : colors.tertiary,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '${contract.entryName} (${contract.status.label}) — ${contract.summary}',
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
                if (dReport.linkedSpecRefDrifts.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  for (final ref in dReport.linkedSpecRefDrifts)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        '• [${ref.refCode}] ${ref.ownerName} : ${ref.summary}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                ],
                if (!dReport.hasAnyDrift)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      'Aucune dérive détectée entre la spécification et ce domaine applicatif Design.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildReportTab(
    BuildContext context,
    ThemeData theme,
    ColorScheme colors,
    SpecForgeProject project,
    String markdownReport,
  ) {
    final sep = Platform.pathSeparator;
    final exportDir = Directory(
      '${widget.controller.store.rootDirectory.path}${sep}exports$sep${_safeName(project.id)}${sep}audit',
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            border: Border(bottom: BorderSide(color: colors.outlineVariant)),
          ),
          child: Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '${_safeName(project.name)}_audit_projet.md',
                style: theme.textTheme.labelLarge?.copyWith(
                  fontFamily: 'monospace',
                ),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonalIcon(
                    key: const ValueKey('project-audit-open-md-viewer-btn'),
                    onPressed: () => showSpecMarkdownViewerDialog(
                      context,
                      markdown: markdownReport,
                      title: 'Revue & Audit projet / évolution — ${project.name}',
                      filenameStem: '${_safeName(project.name)}_audit_projet',
                      exportDirectory: exportDir,
                      openInBrowser: widget.markdownBrowserLauncher,
                      surfaceBuilder: widget.markdownViewerSurfaceBuilder,
                    ),
                    icon: const Icon(Icons.preview_rounded, size: 16),
                    label: const Text('Ouvrir le visualisateur'),
                  ),
                  OutlinedButton.icon(
                    key: const ValueKey('project-audit-copy-md-btn'),
                    onPressed: () async {
                      await Clipboard.setData(
                        ClipboardData(text: markdownReport),
                      );
                      if (!context.mounted) return;
                      ScaffoldMessenger.maybeOf(context)
                        ?..hideCurrentSnackBar()
                        ..showSnackBar(
                          const SnackBar(
                            content: Text('Rapport d’audit copié.'),
                            behavior: SnackBarBehavior.floating,
                            duration: Duration(seconds: 2),
                          ),
                        );
                    },
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    label: const Text('Copier'),
                  ),
                  FilledButton.icon(
                    onPressed: () => _exportReportToDisk(
                      context,
                      project: project,
                      markdown: markdownReport,
                    ),
                    icon: const Icon(Icons.save_alt_rounded, size: 16),
                    label: const Text('Exporter sur disque'),
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: SelectableText(
              markdownReport,
              key: const ValueKey('project-audit-markdown-preview'),
              style: theme.textTheme.bodySmall?.copyWith(
                fontFamily: 'monospace',
                height: 1.45,
              ),
            ),
          ),
        ),
      ],
    );
  }

  static ({Color bg, Color border, Color fg, IconData icon}) _decisionColors(
    ProjectAuditDecision decision,
    ColorScheme colors,
  ) => switch (decision) {
    ProjectAuditDecision.go => (
      bg: colors.primaryContainer,
      border: colors.primary.withValues(alpha: 0.5),
      fg: colors.onPrimaryContainer,
      icon: Icons.verified_rounded,
    ),
    ProjectAuditDecision.goWithReserves => (
      bg: colors.tertiaryContainer,
      border: colors.tertiary.withValues(alpha: 0.5),
      fg: colors.onTertiaryContainer,
      icon: Icons.warning_amber_rounded,
    ),
    ProjectAuditDecision.noGo => (
      bg: colors.errorContainer,
      border: colors.error.withValues(alpha: 0.5),
      fg: colors.onErrorContainer,
      icon: Icons.block_rounded,
    ),
    ProjectAuditDecision.pending => (
      bg: colors.surfaceContainerHighest,
      border: colors.outlineVariant,
      fg: colors.onSurfaceVariant,
      icon: Icons.hourglass_empty_rounded,
    ),
  };
}

class _AuditKpiCard extends StatelessWidget {
  const _AuditKpiCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.subtitle,
    required this.accentColor,
    super.key,
  });

  final IconData icon;
  final String label;
  final String value;
  final String subtitle;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 205, maxWidth: 260),
      child: Card(
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: colors.outlineVariant),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 17, color: accentColor),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                value,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: accentColor,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FeatureReadinessCard extends StatelessWidget {
  const _FeatureReadinessCard({
    required this.summary,
    required this.findings,
    required this.onJump,
  });

  final FeatureAuditSummary summary;
  final List<ProjectAuditFinding> findings;
  final ProjectAuditJumpCallback? onJump;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final scoreColor = summary.readinessScore >= 80
        ? colors.primary
        : (summary.readinessScore >= 50 ? colors.tertiary : colors.error);

    return Card(
      key: ValueKey('project-audit-feature-card-${summary.featureId}'),
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      summary.displayLabel,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '${summary.initiativeDisplayLabel} · ${summary.priority.code} · ${summary.effectiveStatus.label}'
                      '${summary.targetRelease.isNotEmpty ? ' · ${summary.targetRelease}' : ''}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (summary.errorsCount > 0)
                      ActionChip(
                        key: ValueKey(
                          'project-audit-feature-errors-badge-${summary.featureId}',
                        ),
                        visualDensity: VisualDensity.compact,
                        backgroundColor: colors.errorContainer,
                        tooltip:
                            'Cliquer pour voir les ${summary.errorsCount} erreur(s) de cette feature',
                        onPressed: () {
                          final errFindings = findings
                              .where(
                                (f) => f.severity == CoherenceSeverity.error,
                              )
                              .toList();
                          showSpecAnomalyDialog(
                            context,
                            title:
                                'Erreurs sur ${summary.displayLabel} (${summary.errorsCount})',
                            subtitle: summary.initiativeDisplayLabel,
                            items: [
                              for (final f in errFindings)
                                SpecAnomalyCauseItem(
                                  code: f.code,
                                  title: f.title,
                                  description: f.description,
                                  suggestion: f.suggestion,
                                  severity: f.severity,
                                ),
                            ],
                          );
                        },
                        label: Text(
                          '${summary.errorsCount} erreur(s)',
                          style: TextStyle(color: colors.onErrorContainer),
                        ),
                      ),
                    if (summary.warningsCount > 0)
                      ActionChip(
                        key: ValueKey(
                          'project-audit-feature-warnings-badge-${summary.featureId}',
                        ),
                        visualDensity: VisualDensity.compact,
                        backgroundColor: colors.tertiaryContainer,
                        tooltip:
                            'Cliquer pour voir les ${summary.warningsCount} point(s) d’attention',
                        onPressed: () {
                          final warnFindings = findings
                              .where(
                                (f) => f.severity == CoherenceSeverity.warning,
                              )
                              .toList();
                          showSpecAnomalyDialog(
                            context,
                            title:
                                'Points d’attention sur ${summary.displayLabel} (${summary.warningsCount})',
                            subtitle: summary.initiativeDisplayLabel,
                            items: [
                              for (final f in warnFindings)
                                SpecAnomalyCauseItem(
                                  code: f.code,
                                  title: f.title,
                                  description: f.description,
                                  suggestion: f.suggestion,
                                  severity: f.severity,
                                ),
                            ],
                          );
                        },
                        label: Text(
                          '${summary.warningsCount} attention(s)',
                          style: TextStyle(color: colors.onTertiaryContainer),
                        ),
                      ),
                    Chip(
                      visualDensity: VisualDensity.compact,
                      label: Text(
                        '${summary.readinessScore} %',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: scoreColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: summary.readinessScore / 100.0,
                minHeight: 6,
                color: scoreColor,
                backgroundColor: colors.surfaceContainerHighest,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 14,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Spec : ${summary.functionalRequirementsCount} EXF · ${summary.businessObjectsCount} obj. · ${summary.businessRulesCount} RG',
                  style: theme.textTheme.bodySmall,
                ),
                Text(
                  'UX : ${summary.uxJourneysCount} parcours · ${summary.uxScreensCount} écran(s)',
                  style: theme.textTheme.bodySmall,
                ),
                Text(
                  'BDD/TDD : ${summary.qaFixturesCount} fix. · ${summary.qaScenariosCount} scén. · ${summary.qaTddCasesCount} TDD',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
            if (onJump != null && !summary.isArchived) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  TextButton.icon(
                    onPressed: () => onJump!(
                      featureId: summary.featureId,
                      targetWizard: 'spec',
                      targetStageName: SpecForgeStage.reviewExport.name,
                    ),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: const Icon(Icons.description_outlined, size: 15),
                    label: const Text('Spec'),
                  ),
                  TextButton.icon(
                    onPressed: () => onJump!(
                      featureId: summary.featureId,
                      targetWizard: 'ux',
                      targetStageName: UxForgeStage.uxReviewExport.name,
                    ),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: const Icon(Icons.design_services_outlined, size: 15),
                    label: const Text('UX'),
                  ),
                  TextButton.icon(
                    onPressed: () => onJump!(
                      featureId: summary.featureId,
                      targetWizard: 'qa',
                      targetStageName: QaForgeStage.qaReviewExport.name,
                    ),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: const Icon(Icons.science_outlined, size: 15),
                    label: const Text('BDD / TDD'),
                  ),
                  TextButton.icon(
                    onPressed: () => onJump!(
                      featureId: summary.featureId,
                      targetWizard: 'cost',
                    ),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: const Icon(Icons.calculate_outlined, size: 15),
                    label: const Text('Chiffrer'),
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

class _AuditFindingCard extends StatelessWidget {
  const _AuditFindingCard({
    required this.finding,
    required this.onToggleAck,
    this.onJump,
    this.onDeleteAi,
  });

  final ProjectAuditFinding finding;
  final VoidCallback onToggleAck;
  final VoidCallback? onJump;
  final VoidCallback? onDeleteAi;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final (IconData icon, Color accent) = switch (finding.severity) {
      CoherenceSeverity.error => (Icons.error_outline_rounded, colors.error),
      CoherenceSeverity.warning => (
        Icons.warning_amber_rounded,
        colors.tertiary,
      ),
      CoherenceSeverity.info => (Icons.info_outline_rounded, colors.primary),
    };

    return Opacity(
      opacity: finding.acknowledged ? 0.65 : 1.0,
      child: Card(
        key: ValueKey('project-audit-finding-${finding.id}'),
        elevation: 0,
        margin: const EdgeInsets.only(bottom: 10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: finding.acknowledged
                ? colors.outlineVariant
                : accent.withValues(alpha: 0.4),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, size: 19, color: accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              finding.code,
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontFamily: 'monospace',
                                fontWeight: FontWeight.w700,
                                color: accent,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: colors.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                finding.category.label,
                                style: theme.textTheme.labelSmall,
                              ),
                            ),
                            if (finding.featureDisplayLabel.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.secondaryContainer,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  finding.featureDisplayLabel,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: colors.onSecondaryContainer,
                                  ),
                                ),
                              ),
                            if (finding.isAi)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.primaryContainer,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  'IA',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: colors.onPrimaryContainer,
                                  ),
                                ),
                              ),
                            if (finding.acknowledged)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  'Acquitté',
                                  style: theme.textTheme.labelSmall,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          finding.title,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Wrap(
                    spacing: 4,
                    children: [
                      if (onJump != null)
                        TextButton.icon(
                          key: ValueKey('project-audit-jump-${finding.id}'),
                          onPressed: onJump,
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                          ),
                          icon: const Icon(Icons.open_in_new_rounded, size: 15),
                          label: const Text('Corriger'),
                        ),
                      IconButton(
                        key: ValueKey('project-audit-ack-${finding.id}'),
                        tooltip: finding.acknowledged
                            ? 'Rouvrir ce constat'
                            : 'Acquitter ce constat',
                        visualDensity: VisualDensity.compact,
                        iconSize: 18,
                        onPressed: onToggleAck,
                        icon: Icon(
                          finding.acknowledged
                              ? Icons.undo_rounded
                              : Icons.check_circle_outline_rounded,
                        ),
                      ),
                      if (onDeleteAi != null)
                        IconButton(
                          key: ValueKey('project-audit-delete-${finding.id}'),
                          tooltip: 'Supprimer ce constat IA',
                          visualDensity: VisualDensity.compact,
                          iconSize: 18,
                          color: colors.error,
                          onPressed: onDeleteAi,
                          icon: const Icon(Icons.delete_outline_rounded),
                        ),
                    ],
                  ),
                ],
              ),
              if (finding.description.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(finding.description, style: theme.textTheme.bodySmall),
              ],
              if (finding.suggestion.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  'Piste corrective : ${finding.suggestion}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _DivergenceBadge extends StatelessWidget {
  const _DivergenceBadge({required this.divergence, this.onTap});

  final CrossFeatureDivergenceKind divergence;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final (Color bg, Color fg) = switch (divergence) {
      CrossFeatureDivergenceKind.identical => (
        colors.primaryContainer,
        colors.onPrimaryContainer,
      ),
      CrossFeatureDivergenceKind.additive => (
        colors.secondaryContainer,
        colors.onSecondaryContainer,
      ),
      CrossFeatureDivergenceKind.behindSibling => (
        colors.tertiaryContainer,
        colors.onTertiaryContainer,
      ),
      CrossFeatureDivergenceKind.breaking => (
        colors.errorContainer,
        colors.onErrorContainer,
      ),
    };
    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        divergence.label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: fg,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
    if (onTap == null) return pill;
    return Tooltip(
      message: 'Cliquer pour voir la cause de la divergence',
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: pill,
        ),
      ),
    );
  }
}
