/// Page « Gouvernance Glossaire » de l'espace Design ([GlossaryGovernanceView]).
///
/// Gouverne le vocabulaire technique et de contrat de service afin d'empêcher
/// les synonymes toxiques dans la modélisation des objets métiers, attributs,
/// contrats DSL et Value Objects (détection morphologique : tokens, préfixes,
/// suffixes, pluriels, conjugaisons & radicaux, remédiation en 1 clic,
/// exceptions par Domaine/Bounded Context et assistant IA sémantique).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shortid/shortid.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../../models/business_object_model_preferences.dart';
import '../../models/business_object_spec.dart';
import '../../models/domain_catalog.dart';
import '../../models/glossary_governance.dart';
import '../../models/spec_forge_project.dart';
import '../../models/spec_stage_chat.dart';
import '../../services/glossary_governance_analyzer.dart';
import '../../services/spec_forge_controller.dart';
import '../spec_ai_context_dialog.dart';
import '../spec_ask_user_explain_dialog.dart';
import '../spec_chat_widgets.dart';
import '../spec_split_handle.dart';
import 'glossary_governance_guard_banner.dart';

/// Vue complète de Gouvernance Glossaire anti-synonymes toxiques (Design).
class GlossaryGovernanceView extends StatefulWidget {
  /// Crée la vue connectée au [controller].
  const GlossaryGovernanceView({
    required this.controller,
    this.onBack,
    this.pickAttachments,
    this.pasteAttachments,
    this.hasClipboardMedia,
    this.pasteClipboardMedia,
    super.key,
  });

  /// Contrôleur principal.
  final SpecForgeController controller;

  /// Callback optionnel de retour au menu Design.
  final VoidCallback? onBack;

  /// Sélecteurs optionnels de pièces jointes et presse-papiers pour le chat IA.
  final Future<List<VibeChatAttachment>> Function()? pickAttachments;
  final Future<List<VibeChatAttachment>> Function()? pasteAttachments;
  final bool Function()? hasClipboardMedia;
  final Future<List<VibeChatAttachment>> Function()? pasteClipboardMedia;

  @override
  State<GlossaryGovernanceView> createState() => _GlossaryGovernanceViewState();
}

class _GlossaryGovernanceViewState extends State<GlossaryGovernanceView>
    with SingleTickerProviderStateMixin {
  final GlobalKey _splitRowKey = GlobalKey();
  late final TabController _tabController;

  double _chatPaneFraction = 0.34;
  double _chatDragOffset = SpecSplitHandle.width / 2;

  // Projets du workspace chargés pour le scan multi-projets.
  List<SpecForgeProject> _workspaceProjects = const <SpecForgeProject>[];
  bool _loadingProjects = false;
  int _projectsLoadGen = 0;

  // Filtres onglet Scanner & Violations.
  String _violationSearch = '';
  GlossaryModelingScope? _violationScopeFilter;
  bool _onlyBlockingFilter = false;
  bool _showExempted = false;
  bool _showDismissed = false;

  // Filtres onglet Règles.
  String _ruleSearch = '';
  String? _ruleTagFilter;

  // Banc de test morphologique en direct (onglet Politique).
  final TextEditingController _sandboxCtrl = TextEditingController(
    text: 'totalPrices',
  );
  String? _sandboxDomainId;
  BusinessAttributeType? _sandboxAttributeType;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    widget.controller.addListener(_onControllerChanged);
    _initWorkspaceProjects();
  }

  @override
  void didUpdateWidget(GlossaryGovernanceView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
      _refreshWorkspaceProjects();
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    _tabController.dispose();
    _sandboxCtrl.dispose();
    super.dispose();
  }

  void _initWorkspaceProjects() {
    final cached = widget.controller.cachedWorkspaceProjects;
    _workspaceProjects = cached;
    _loadingProjects = widget.controller.recentProjects.length > cached.length;
    unawaited(_fetchWorkspaceProjects());
  }

  void _onControllerChanged() {
    if (!mounted) return;
    setState(() {});
    _refreshWorkspaceProjects();
  }

  Future<void> _refreshWorkspaceProjects() async {
    final cached = widget.controller.cachedWorkspaceProjects;
    final shouldLoad = widget.controller.recentProjects.length > cached.length;
    if (mounted &&
        (!listEquals(_workspaceProjects, cached) ||
            _loadingProjects != shouldLoad)) {
      setState(() {
        _workspaceProjects = cached;
        _loadingProjects = shouldLoad;
      });
    }
    await _fetchWorkspaceProjects();
  }

  Future<void> _fetchWorkspaceProjects() async {
    final gen = ++_projectsLoadGen;
    final loaded = await widget.controller.loadAllWorkspaceProjects();
    if (!mounted || gen != _projectsLoadGen) return;
    if (!listEquals(_workspaceProjects, loaded) || _loadingProjects) {
      setState(() {
        _workspaceProjects = loaded;
        _loadingProjects = false;
      });
    }
  }

  void _toggleChatPane() {
    setState(() {
      _chatPaneFraction = _chatPaneFraction <= 0.0 ? 0.34 : 0.0;
    });
  }

  List<SpecForgeProject> _allScanProjects() => <SpecForgeProject>[
    if (widget.controller.project != null) widget.controller.project!,
    ..._workspaceProjects,
    ...widget.controller.cachedWorkspaceProjects,
  ];

  @override
  Widget build(BuildContext context) {
    final catalog = widget.controller.glossaryGovernance;
    final domainCatalog = widget.controller.domainCatalog;
    final report = widget.controller.scanGlossaryGovernanceWorkspace(
      projects: _allScanProjects(),
    );
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Column(
      key: const ValueKey('glossary-governance-view'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildHeader(context, theme, colors, catalog, report),
        const Divider(height: 1, thickness: 1),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              const dividerWidth = SpecSplitHandle.width;
              const collapsedRailWidth = 38.0;
              const minChatWidth = 240.0;
              const minWorkspaceWidth = 380.0;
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
                      key: const ValueKey(
                        'glossary-governance-chat-collapsed',
                      ),
                      width: collapsedRailWidth,
                      color: colors.surfaceContainerLow,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Column(
                        children: [
                          IconButton(
                            key: const ValueKey(
                              'glossary-governance-chat-expand',
                            ),
                            visualDensity: VisualDensity.compact,
                            tooltip:
                                'Afficher l’assistant IA de Gouvernance Glossaire',
                            onPressed: _toggleChatPane,
                            icon: const Icon(Icons.chevron_right_rounded),
                          ),
                          const SizedBox(height: 8),
                          Icon(
                            Icons.auto_awesome_outlined,
                            size: 16,
                            color: colors.onSurfaceVariant,
                          ),
                        ],
                      ),
                    )
                  else
                    SizedBox(
                      key: const ValueKey('glossary-governance-chat-pane'),
                      width: chatWidth,
                      child: _GlossaryGovernanceAiChatPane(
                        controller: widget.controller,
                        onCollapse: _toggleChatPane,
                        pickAttachments: widget.pickAttachments,
                        pasteAttachments: widget.pasteAttachments,
                        hasClipboardMedia: widget.hasClipboardMedia,
                        pasteClipboardMedia: widget.pasteClipboardMedia,
                      ),
                    ),
                  SpecSplitHandle(
                    key: const ValueKey('glossary-governance-split-handle'),
                    onDoubleTap: () => setState(() => _chatPaneFraction = 0.34),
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
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Material(
                          color: colors.surfaceContainerLow,
                          child: TabBar(
                            controller: _tabController,
                            isScrollable: true,
                            tabAlignment: TabAlignment.start,
                            tabs: [
                              Tab(
                                key: const ValueKey(
                                  'glossary-governance-tab-scanner',
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.radar_rounded,
                                      size: 16,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      'Scanner & Violations (${report.violations.length})',
                                    ),
                                  ],
                                ),
                              ),
                              Tab(
                                key: const ValueKey(
                                  'glossary-governance-tab-rules',
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.gpp_bad_outlined,
                                      size: 16,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      'Règles anti-synonymes (${catalog.rules.length})',
                                    ),
                                  ],
                                ),
                              ),
                              Tab(
                                key: const ValueKey(
                                  'glossary-governance-tab-exceptions',
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.verified_user_outlined,
                                      size: 16,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      'Exceptions Domaine / BC (${catalog.exceptions.length})',
                                    ),
                                  ],
                                ),
                              ),
                              const Tab(
                                key: ValueKey(
                                  'glossary-governance-tab-policy',
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.tune_rounded, size: 16),
                                    SizedBox(width: 6),
                                    Text('Politique & Morphologie'),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Divider(height: 1, thickness: 1),
                        Expanded(
                          child: TabBarView(
                            controller: _tabController,
                            children: [
                              _buildScannerTab(
                                context,
                                theme,
                                colors,
                                catalog,
                                domainCatalog,
                                report,
                              ),
                              _buildRulesTab(
                                context,
                                theme,
                                colors,
                                catalog,
                                report,
                              ),
                              _buildExceptionsTab(
                                context,
                                theme,
                                colors,
                                catalog,
                                domainCatalog,
                              ),
                              _buildPolicyTab(
                                context,
                                theme,
                                colors,
                                catalog,
                                domainCatalog,
                              ),
                            ],
                          ),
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
  }

  Widget _buildHeader(
    BuildContext context,
    ThemeData theme,
    ColorScheme colors,
    GlossaryGovernanceCatalog catalog,
    GlossaryGovernanceReport report,
  ) {
    final isStrict =
        catalog.policy.enforcementMode == GlossaryEnforcementMode.block;
    final scoreColor = report.complianceScore >= 90
        ? Colors.green.shade700
        : (report.complianceScore >= 70 ? colors.tertiary : colors.error);

    return Container(
      color: colors.surfaceContainerLow,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.gpp_good_outlined, size: 22, color: colors.primary),
              const SizedBox(width: 10),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Gouvernance Glossaire — Contrats & Objets métiers',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 10),
                        _MetricPill(
                          label: 'Conformité ${report.complianceScore}%',
                          color: scoreColor,
                          icon: Icons.verified_outlined,
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${catalog.activeRulesCount} règle(s) active(s) · '
                      '${catalog.totalToxicPatternsCount} motif(s) toxique(s) · '
                      '${report.totalScannedIdentifiers} identifiant(s) analysé(s) · '
                      '${report.blockingCount} bloquant(s), ${report.warningCount} avertissement(s)',
                      maxLines: 2,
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
              FilterChip(
                key: const ValueKey('glossary-governance-mode-toggle'),
                selected: isStrict,
                avatar: Icon(
                  isStrict
                      ? Icons.block_rounded
                      : Icons.warning_amber_rounded,
                  size: 16,
                  color: isStrict ? colors.error : colors.tertiary,
                ),
                label: Text(
                  isStrict ? 'Mode : Blocage strict' : 'Mode : Avertissement',
                ),
                tooltip:
                    'Basculer entre Avertissement et Blocage strict lors de la modélisation',
                onSelected: (strict) => unawaited(
                  widget.controller.updateGlossaryGovernancePolicy(
                    catalog.policy.copyWith(
                      enforcementMode: strict
                          ? GlossaryEnforcementMode.block
                          : GlossaryEnforcementMode.warn,
                    ),
                  ),
                ),
              ),
              IconButton(
                key: const ValueKey('glossary-governance-undo'),
                tooltip: 'Annuler',
                onPressed: widget.controller.canUndoGlossaryGovernance
                    ? widget.controller.undoGlossaryGovernance
                    : null,
                icon: const Icon(Icons.undo_rounded, size: 18),
              ),
              IconButton(
                key: const ValueKey('glossary-governance-redo'),
                tooltip: 'Rétablir',
                onPressed: widget.controller.canRedoGlossaryGovernance
                    ? widget.controller.redoGlossaryGovernance
                    : null,
                icon: const Icon(Icons.redo_rounded, size: 18),
              ),
              OutlinedButton.icon(
                key: const ValueKey('glossary-governance-export-btn'),
                onPressed: () => _exportJsonToClipboard(context, catalog),
                icon: const Icon(Icons.copy_all_rounded, size: 16),
                label: const Text('Exporter JSON'),
              ),
              FilledButton.icon(
                key: const ValueKey('glossary-governance-add-rule-btn'),
                onPressed: () => _openRuleDialog(context),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Nouvelle règle'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // ONGLET 1 : Scanner & Violations + Remédiation 1 clic / lot
  // ---------------------------------------------------------------------------

  Widget _buildScannerTab(
    BuildContext context,
    ThemeData theme,
    ColorScheme colors,
    GlossaryGovernanceCatalog catalog,
    DomainCatalog domainCatalog,
    GlossaryGovernanceReport report,
  ) {
    final needle = _violationSearch.trim().toLowerCase();
    final sourceList = <GlossaryViolation>[
      ...report.violations,
      if (_showExempted) ...report.exemptedViolations,
      if (_showDismissed) ...report.dismissedViolations,
    ];

    final filtered = sourceList.where((v) {
      if (_violationScopeFilter != null && v.scope != _violationScopeFilter) {
        return false;
      }
      if (_onlyBlockingFilter && !v.isBlocking) return false;
      if (needle.isNotEmpty) {
        final matches =
            v.identifier.toLowerCase().contains(needle) ||
            v.canonicalTerm.toLowerCase().contains(needle) ||
            v.matchedSynonym.toLowerCase().contains(needle) ||
            v.locationLabel.toLowerCase().contains(needle) ||
            v.explanation.toLowerCase().contains(needle);
        if (!matches) return false;
      }
      return true;
    }).toList();

    final autoFixable = filtered.where((v) => v.canAutoRemediate).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
          child: Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 260,
                child: TextField(
                  key: const ValueKey('glossary-governance-violation-search'),
                  decoration: const InputDecoration(
                    isDense: true,
                    prefixIcon: Icon(Icons.search_rounded, size: 18),
                    hintText: 'Filtrer identifiant, règle, localisation…',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (v) => setState(() => _violationSearch = v),
                ),
              ),
              DropdownButton<GlossaryModelingScope?>(
                value: _violationScopeFilter,
                hint: const Text('Tous périmètres'),
                underline: const SizedBox.shrink(),
                items: [
                  const DropdownMenuItem<GlossaryModelingScope?>(
                    value: null,
                    child: Text('Tous périmètres'),
                  ),
                  for (final scope in GlossaryModelingScope.values)
                    DropdownMenuItem<GlossaryModelingScope?>(
                      value: scope,
                      child: Text(
                        '${scope.shortLabel} (${report.violationsByScope[scope] ?? 0})',
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => _violationScopeFilter = v),
              ),
              FilterChip(
                selected: _onlyBlockingFilter,
                label: Text('Bloquantes (${report.blockingCount})'),
                onSelected: (v) => setState(() => _onlyBlockingFilter = v),
              ),
              FilterChip(
                selected: _showExempted,
                label: Text(
                  'Exceptions (${report.exemptedViolations.length})',
                ),
                onSelected: (v) => setState(() => _showExempted = v),
              ),
              FilterChip(
                key: const ValueKey('glossary-governance-show-dismissed-chip'),
                selected: _showDismissed,
                label: Text(
                  'Retirées (${report.dismissedViolations.length})',
                ),
                onSelected: (v) => setState(() => _showDismissed = v),
              ),
              if (autoFixable.isNotEmpty)
                FilledButton.tonalIcon(
                  key: const ValueKey('glossary-governance-batch-fix-btn'),
                  onPressed: () => _remediateBatch(context, autoFixable),
                  icon: const Icon(Icons.auto_fix_high_rounded, size: 16),
                  label: Text('Tout corriger (${autoFixable.length})'),
                ),
              if (_loadingProjects)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Chargement des projets…',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
            ],
          ),
        ),
        // Bandeau récapitulatif par périmètre
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
          child: Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final scope in GlossaryModelingScope.values)
                _ScopeStatChip(
                  scope: scope,
                  scanned: report.scannedByScope[scope] ?? 0,
                  violations: report.violationsByScope[scope] ?? 0,
                  enabled: catalog.policy.coversScope(scope),
                  selected: _violationScopeFilter == scope,
                  onTap: () => setState(() {
                    _violationScopeFilter = _violationScopeFilter == scope
                        ? null
                        : scope;
                  }),
                ),
            ],
          ),
        ),
        const Divider(height: 1, thickness: 1),
        Expanded(
          child: catalog.rules.isEmpty &&
                  report.violations.isEmpty &&
                  report.exemptedViolations.isEmpty &&
                  report.dismissedViolations.isEmpty
              ? _buildEmptyState(
                  context,
                  icon: Icons.gpp_good_outlined,
                  title: 'Aucune règle anti-synonyme configurée',
                  subtitle:
                      'Définissez vos termes canoniques de contrats de service (ex. `amount` contre `price`/`cost`/`tarif`, `customer` contre `client`/`buyer`) ou demandez à l’assistant IA à gauche d’auditer votre workspace.',
                  primaryActionLabel: 'Créer une première règle',
                  onPrimaryAction: () => _openRuleDialog(context),
                  secondaryActionLabel:
                      widget.controller.companyGlossary.terms.any(
                        (t) => t.forbiddenTerms.isNotEmpty,
                      )
                      ? 'Importer depuis le Glossaire métier'
                      : null,
                  onSecondaryAction: () =>
                      _importFromCompanyGlossary(context),
                )
              : filtered.isEmpty
              ? _buildEmptyState(
                  context,
                  icon: Icons.verified_rounded,
                  title: report.violations.isEmpty
                      ? 'Aucun synonyme toxique détecté !'
                      : 'Aucune violation ne correspond à ce filtre',
                  subtitle: report.violations.isEmpty
                      ? '${report.totalScannedIdentifiers} identifiant(s) scanné(s) sur vos objets métiers, attributs, contrats DSL et Value Objects sont conformes.'
                      : 'Ajustez vos filtres pour consulter les autres résultats.',
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(20),
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final violation = filtered[index];
                    return _ViolationCard(
                      violation: violation,
                      onRemediate: violation.canAutoRemediate
                          ? () => _remediateOne(context, violation)
                          : null,
                      onAddException:
                          !violation.isExempted && !violation.isDismissed
                          ? () => _openExceptionDialogFromViolation(
                              context,
                              violation,
                              domainCatalog,
                            )
                          : null,
                      onDismiss:
                          !violation.isExempted && !violation.isDismissed
                          ? () => _dismissOne(context, violation)
                          : null,
                      onRestore: violation.isDismissed
                          ? () => _restoreOne(context, violation)
                          : null,
                    );
                  },
                ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // ONGLET 2 : Règles anti-synonymes toxiques
  // ---------------------------------------------------------------------------

  Widget _buildRulesTab(
    BuildContext context,
    ThemeData theme,
    ColorScheme colors,
    GlossaryGovernanceCatalog catalog,
    GlossaryGovernanceReport report,
  ) {
    final tags = catalog.domainTags;
    final effectiveTag = _ruleTagFilter != null && tags.contains(_ruleTagFilter)
        ? _ruleTagFilter
        : null;
    final filteredRules = catalog.rules.where((r) {
      if (effectiveTag != null && r.domainTag.trim() != effectiveTag) {
        return false;
      }
      return r.matchesQuery(_ruleSearch);
    }).toList();

    final hasBusinessGlossaryForbidden = widget.controller.companyGlossary.terms
        .any((t) => t.forbiddenTerms.isNotEmpty);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
          child: Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 260,
                child: TextField(
                  key: const ValueKey('glossary-governance-rule-search'),
                  decoration: const InputDecoration(
                    isDense: true,
                    prefixIcon: Icon(Icons.search_rounded, size: 18),
                    hintText: 'Rechercher règle, canonique, synonyme…',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (v) => setState(() => _ruleSearch = v),
                ),
              ),
              if (tags.isNotEmpty)
                DropdownButton<String?>(
                  value: effectiveTag,
                  hint: const Text('Tous domaines'),
                  underline: const SizedBox.shrink(),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('Tous domaines'),
                    ),
                    for (final tag in tags)
                      DropdownMenuItem<String?>(value: tag, child: Text(tag)),
                  ],
                  onChanged: (v) => setState(() => _ruleTagFilter = v),
                ),
              if (hasBusinessGlossaryForbidden)
                OutlinedButton.icon(
                  key: const ValueKey(
                    'glossary-governance-import-business-btn',
                  ),
                  onPressed: () => _importFromCompanyGlossary(context),
                  icon: const Icon(Icons.download_rounded, size: 16),
                  label: const Text('Importer du Glossaire métier'),
                ),
              FilledButton.icon(
                onPressed: () => _openRuleDialog(context),
                icon: const Icon(Icons.add_rounded, size: 16),
                label: const Text('Ajouter une règle'),
              ),
            ],
          ),
        ),
        const Divider(height: 1, thickness: 1),
        Expanded(
          child: filteredRules.isEmpty
              ? _buildEmptyState(
                  context,
                  icon: Icons.gpp_bad_outlined,
                  title: catalog.rules.isEmpty
                      ? 'Aucune règle anti-synonyme définie'
                      : 'Aucune règle ne correspond à votre recherche',
                  subtitle:
                      'Déclarez un terme canonique (ex. `amount`, `customer`, `createdAt`) et ses synonymes toxiques ou radicaux à interdire dans les contrats.',
                  primaryActionLabel: 'Nouvelle règle',
                  onPrimaryAction: () => _openRuleDialog(context),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(20),
                  itemCount: filteredRules.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final rule = filteredRules[index];
                    final hits = report.violationsByRuleId[rule.id] ?? 0;
                    return _RuleCard(
                      rule: rule,
                      violationsCount: hits,
                      policyMode: catalog.policy.enforcementMode,
                      onToggleEnabled: (enabled) => unawaited(
                        widget.controller.upsertGlossaryGovernanceRule(
                          rule.copyWith(enabled: enabled),
                        ),
                      ),
                      onEdit: () => _openRuleDialog(context, existing: rule),
                      onDelete: () => _confirmDeleteRule(context, rule),
                    );
                  },
                ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // ONGLET 3 : Exceptions par Domaine applicatif / Bounded Context
  // ---------------------------------------------------------------------------

  Widget _buildExceptionsTab(
    BuildContext context,
    ThemeData theme,
    ColorScheme colors,
    GlossaryGovernanceCatalog catalog,
    DomainCatalog domainCatalog,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Autorisez ponctuellement un homonyme ou synonyme légitime dans un Domaine applicatif ou un Bounded Context borné (ex. contrat ERP / ACL).',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              FilledButton.icon(
                key: const ValueKey('glossary-governance-add-exception-btn'),
                onPressed: () =>
                    _openExceptionDialog(context, catalog, domainCatalog),
                icon: const Icon(Icons.add_rounded, size: 16),
                label: const Text('Nouvelle exception'),
              ),
            ],
          ),
        ),
        const Divider(height: 1, thickness: 1),
        Expanded(
          child: catalog.exceptions.isEmpty
              ? _buildEmptyState(
                  context,
                  icon: Icons.verified_user_outlined,
                  title: 'Aucune exception de Bounded Context déclarée',
                  subtitle:
                      'Toutes les règles s’appliquent uniformément sur l’ensemble des domaines. Créez une exception lorsqu’un Bounded Context justifie un terme spécifique.',
                  primaryActionLabel: 'Créer une exception',
                  onPrimaryAction: () =>
                      _openExceptionDialog(context, catalog, domainCatalog),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(20),
                  itemCount: catalog.exceptions.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final ex = catalog.exceptions[index];
                    final rule = ex.ruleId == '*'
                        ? null
                        : catalog.findRuleById(ex.ruleId);
                    return Card(
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(color: colors.outlineVariant),
                      ),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: colors.primaryContainer,
                          child: Icon(
                            Icons.verified_user_outlined,
                            size: 18,
                            color: colors.onPrimaryContainer,
                          ),
                        ),
                        title: Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              ex.termPattern,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Chip(
                              visualDensity: VisualDensity.compact,
                              label: Text(
                                ex.contextLabel.isNotEmpty
                                    ? ex.contextLabel
                                    : (ex.boundedContextId.isNotEmpty
                                          ? ex.boundedContextId
                                          : ex.domainId),
                              ),
                            ),
                            if (rule != null)
                              Text(
                                'Règle : ${rule.canonicalTerm}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              )
                            else
                              Text(
                                'Toutes règles (*)',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (ex.justification.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(ex.justification),
                              ),
                            if (ex.approvedBy.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(
                                  'Validé par : ${ex.approvedBy}',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Modifier',
                              icon: const Icon(Icons.edit_outlined, size: 18),
                              onPressed: () => _openExceptionDialog(
                                context,
                                catalog,
                                domainCatalog,
                                existing: ex,
                              ),
                            ),
                            IconButton(
                              tooltip: 'Supprimer',
                              icon: Icon(
                                Icons.delete_outline_rounded,
                                size: 18,
                                color: colors.error,
                              ),
                              onPressed: () => unawaited(
                                widget.controller
                                    .deleteGlossaryGovernanceException(ex.id),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // ONGLET 4 : Politique, Options Morphologiques & Testeur en direct
  // ---------------------------------------------------------------------------

  Widget _buildPolicyTab(
    BuildContext context,
    ThemeData theme,
    ColorScheme colors,
    GlossaryGovernanceCatalog catalog,
    DomainCatalog domainCatalog,
  ) {
    final policy = catalog.policy;
    final morph = policy.morphology;
    final modelPrefs = widget.controller.modelPreferences;
    final dictAffixes = GlossaryGovernanceAnalyzer.extractDictionaryAffixes(
      modelPrefs,
    );
    final activeTechRulesCount = modelPrefs.technicalRules
        .where((r) => r.enabled)
        .length;

    final sandboxResult = widget.controller.checkGlossaryIdentifier(
      identifier: _sandboxCtrl.text,
      scope: GlossaryModelingScope.designContractsModels,
      targetKind: GlossaryTargetKind.designContractAttributeName,
      attributeType: _sandboxAttributeType,
      domainId: _sandboxDomainId,
      ignoreScopePolicy: true,
    );
    final sandboxTokens = GlossaryGovernanceAnalyzer.tokenizeIdentifier(
      _sandboxCtrl.text,
      splitIdentifiers: morph.splitIdentifiers,
      ignoreAccentsAndCase: morph.ignoreAccentsAndCase,
    );

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        // 1. Banc de test morphologique en direct
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: colors.primary.withValues(alpha: 0.4)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.science_outlined,
                      size: 20,
                      color: colors.primary,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Simulateur morphologique en direct',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Testez un identifiant de contrat, d’attribut ou d’objet métier (ex. `totalPrices`, `unit_price_ht`, `nbClients`, `tarification`, `reprice`) pour vérifier instantanément la détection et la suggestion.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: 300,
                      child: TextField(
                        key: const ValueKey('glossary-governance-sandbox-input'),
                        controller: _sandboxCtrl,
                        decoration: const InputDecoration(
                          isDense: true,
                          labelText: 'Identifiant à tester',
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    DropdownButton<BusinessAttributeType?>(
                      key: const ValueKey('glossary-governance-sandbox-type'),
                      value: _sandboxAttributeType,
                      hint: const Text('Type : Tous'),
                      underline: const SizedBox.shrink(),
                      items: [
                        const DropdownMenuItem<BusinessAttributeType?>(
                          value: null,
                          child: Text('Type : Tous'),
                        ),
                        for (final t in const <BusinessAttributeType>[
                          BusinessAttributeType.string,
                          BusinessAttributeType.boolean,
                          BusinessAttributeType.datetime,
                          BusinessAttributeType.date,
                          BusinessAttributeType.uuid,
                          BusinessAttributeType.reference,
                          BusinessAttributeType.number,
                          BusinessAttributeType.integer,
                        ])
                          DropdownMenuItem<BusinessAttributeType?>(
                            value: t,
                            child: Text('Type : ${t.label}'),
                          ),
                      ],
                      onChanged: (v) =>
                          setState(() => _sandboxAttributeType = v),
                    ),
                    if (domainCatalog.domains.isNotEmpty)
                      DropdownButton<String?>(
                        value:
                            domainCatalog.domains.any(
                              (d) => d.id == _sandboxDomainId,
                            )
                            ? _sandboxDomainId
                            : null,
                        hint: const Text('Contexte : Global'),
                        underline: const SizedBox.shrink(),
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('Contexte : Global'),
                          ),
                          for (final d in domainCatalog.domains)
                            DropdownMenuItem<String?>(
                              value: d.id,
                              child: Text('Domaine : ${d.name}'),
                            ),
                        ],
                        onChanged: (v) => setState(() => _sandboxDomainId = v),
                      ),
                  ],
                ),
                if (sandboxTokens.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'Tokens découpés :',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      for (final tok in sandboxTokens)
                        Chip(
                          visualDensity: VisualDensity.compact,
                          label: Text(
                            tok.raw == tok.normalized
                                ? tok.raw
                                : '${tok.raw} (${tok.normalized})',
                            style: theme.textTheme.labelSmall,
                          ),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 6),
                if (!sandboxResult.hasViolations &&
                    sandboxResult.exemptedViolations.isEmpty &&
                    _sandboxCtrl.text.trim().isNotEmpty)
                  Row(
                    children: [
                      Icon(
                        Icons.check_circle_outline_rounded,
                        size: 16,
                        color: Colors.green.shade700,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Aucune violation détectée pour « ${_sandboxCtrl.text.trim()} ».',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: Colors.green.shade700,
                        ),
                      ),
                    ],
                  )
                else
                  GlossaryGovernanceGuardBanner(
                    checkResult: sandboxResult,
                    onApplySuggestion: (suggestion) {
                      _sandboxCtrl.text = suggestion;
                      setState(() {});
                    },
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // 2. Politique d'application & périmètres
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
              children: [
                Text(
                  'Politique d’application',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                SegmentedButton<GlossaryEnforcementMode>(
                  segments: [
                    for (final mode in GlossaryEnforcementMode.values)
                      ButtonSegment<GlossaryEnforcementMode>(
                        value: mode,
                        icon: Icon(
                          mode == GlossaryEnforcementMode.block
                              ? Icons.block_rounded
                              : Icons.warning_amber_rounded,
                          size: 16,
                        ),
                        label: Text(mode.label),
                      ),
                  ],
                  selected: <GlossaryEnforcementMode>{policy.enforcementMode},
                  onSelectionChanged: (selection) => unawaited(
                    widget.controller.updateGlossaryGovernancePolicy(
                      policy.copyWith(enforcementMode: selection.first),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Garde-fou en direct à la création et au renommage',
                  ),
                  subtitle: const Text(
                    'Contrôle en temps réel dans les dialogues Objets métiers, Attributs, Contrats DSL et Value Objects.',
                  ),
                  value: policy.enforceOnCreateAndRename,
                  onChanged: (v) => unawaited(
                    widget.controller.updateGlossaryGovernancePolicy(
                      policy.copyWith(enforceOnCreateAndRename: v),
                    ),
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Garde-fou lors de la promotion Spec → Design',
                  ),
                  subtitle: const Text(
                    'Vérifie les objets et attributs promus avant d’écrire dans les contrats de domaine.',
                  ),
                  value: policy.enforceOnPromotion,
                  onChanged: (v) => unawaited(
                    widget.controller.updateGlossaryGovernancePolicy(
                      policy.copyWith(enforceOnPromotion: v),
                    ),
                  ),
                ),
                SwitchListTile(
                  key: const ValueKey('glossary-governance-sync-dict-toggle'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Synchroniser avec « Dictionnaire technique & Modèle »',
                  ),
                  subtitle: Text(
                    'Hérite des affixes de $activeTechRulesCount règle(s) technique(s), applique la casse ${modelPrefs.attributeCase.label} (${modelPrefs.attributeLanguage.toUpperCase()}) aux suggestions, contrôle *At/*Date, is*/has*/can*, *Id/*Number et injecte le dictionnaire dans l’Auditeur IA.',
                  ),
                  value: policy.syncWithModelDictionary,
                  onChanged: (v) => unawaited(
                    widget.controller.updateGlossaryGovernancePolicy(
                      policy.copyWith(syncWithModelDictionary: v),
                    ),
                  ),
                ),
                if (policy.syncWithModelDictionary)
                  Container(
                    margin: const EdgeInsets.only(top: 6, bottom: 8),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: colors.outlineVariant),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.rule_folder_outlined,
                              size: 16,
                              color: colors.primary,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Règles actives héritées du Dictionnaire technique & Modèle',
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            _SmallTag(
                              label:
                                  'Casse : ${modelPrefs.attributeCase.label}',
                              color: colors.primary,
                            ),
                            _SmallTag(
                              label:
                                  'Langue : ${modelPrefs.attributeLanguage.toUpperCase()}',
                              color: colors.secondary,
                            ),
                            _SmallTag(
                              label: 'FK : ${modelPrefs.foreignKeyStyle.name}',
                              color: colors.secondary,
                            ),
                            if (modelPrefs.booleanPrefixPolicy ==
                                BooleanPrefixPolicy.strictIsHasCan)
                              _SmallTag(
                                label: 'Booléens : is*/has*/can*',
                                color: colors.tertiary,
                              ),
                            if (modelPrefs.dateTimeSuffixPolicy ==
                                DateTimeSuffixPolicy.strictAtAndDate)
                              _SmallTag(
                                label: 'Dates : *At vs *Date',
                                color: colors.tertiary,
                              ),
                            if (modelPrefs.enforceIdRefCodeNumberDistinction)
                              _SmallTag(
                                label: '*Id / *Ref / *Code / *Number',
                                color: colors.tertiary,
                              ),
                          ],
                        ),
                        if (dictAffixes.prefixes.isNotEmpty ||
                            dictAffixes.suffixes.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(
                            'Préfixes hérités : ${dictAffixes.prefixes.isEmpty ? '—' : dictAffixes.prefixes.join(', ')}  ·  '
                            'Suffixes hérités : ${dictAffixes.suffixes.isEmpty ? '—' : dictAffixes.suffixes.join(', ')}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                const Divider(height: 20),
                Text(
                  'Périmètres de modélisation contrôlés',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                for (final scope in GlossaryModelingScope.values)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(scope.label),
                    value: policy.coversScope(scope),
                    onChanged: (checked) {
                      final next = Set<GlossaryModelingScope>.from(
                        policy.enabledScopes,
                      );
                      if (checked == true) {
                        next.add(scope);
                      } else {
                        next.remove(scope);
                      }
                      unawaited(
                        widget.controller.updateGlossaryGovernancePolicy(
                          policy.copyWith(enabledScopes: next),
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // 3. Moteur d'analyse morphologique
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
              children: [
                Text(
                  'Moteur morphologique (préfixes, suffixes, pluriels & conjugaisons)',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Décomposer camelCase, PascalCase, snake_case et kebab-case',
                  ),
                  value: morph.splitIdentifiers,
                  onChanged: (v) => unawaited(
                    widget.controller.updateGlossaryGovernancePolicy(
                      policy.copyWith(
                        morphology: morph.copyWith(splitIdentifiers: v),
                      ),
                    ),
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Ignorer la casse et les accents'),
                  value: morph.ignoreAccentsAndCase,
                  onChanged: (v) => unawaited(
                    widget.controller.updateGlossaryGovernancePolicy(
                      policy.copyWith(
                        morphology: morph.copyWith(ignoreAccentsAndCase: v),
                      ),
                    ),
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Détecter les préfixes techniques & linguistiques',
                  ),
                  subtitle: const Text(
                    'Ex. is, has, nb, fk, get, re, un, pre, post, sous, sur…',
                  ),
                  value: morph.detectPrefixes,
                  onChanged: (v) => unawaited(
                    widget.controller.updateGlossaryGovernancePolicy(
                      policy.copyWith(
                        morphology: morph.copyWith(detectPrefixes: v),
                      ),
                    ),
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Détecter les suffixes techniques'),
                  subtitle: const Text(
                    'Ex. Id, Code, Date, At, Dto, Vo, List, Count, Ht, Ttc…',
                  ),
                  value: morph.detectSuffixes,
                  onChanged: (v) => unawaited(
                    widget.controller.updateGlossaryGovernancePolicy(
                      policy.copyWith(
                        morphology: morph.copyWith(detectSuffixes: v),
                      ),
                    ),
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Détecter les pluriels, conjugaisons & dérivations FR/EN',
                  ),
                  subtitle: const Text(
                    'Ex. prices, priced, pricing, clients, tarifé, tarification, acheteur, journaux…',
                  ),
                  value: morph.detectPluralsAndConjugations,
                  onChanged: (v) => unawaited(
                    widget.controller.updateGlossaryGovernancePolicy(
                      policy.copyWith(
                        morphology: morph.copyWith(
                          detectPluralsAndConjugations: v,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                _AffixListEditorRow(
                  label: 'Préfixes personnalisés',
                  values: morph.customPrefixes,
                  hint: 'ex. erp, sap, legacy',
                  onChanged: (values) => unawaited(
                    widget.controller.updateGlossaryGovernancePolicy(
                      policy.copyWith(
                        morphology: morph.copyWith(customPrefixes: values),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                _AffixListEditorRow(
                  label: 'Suffixes personnalisés',
                  values: morph.customSuffixes,
                  hint: 'ex. legacy, v2, raw',
                  onChanged: (values) => unawaited(
                    widget.controller.updateGlossaryGovernancePolicy(
                      policy.copyWith(
                        morphology: morph.copyWith(customSuffixes: values),
                      ),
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

  // ---------------------------------------------------------------------------
  // Actions & Dialogues
  // ---------------------------------------------------------------------------

  Future<void> _remediateOne(
    BuildContext context,
    GlossaryViolation violation,
  ) async {
    final ok = await widget.controller.remediateGlossaryViolation(violation);
    if (!context.mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            ok
                ? 'Corrigé : « ${violation.identifier} » → « ${violation.suggestedReplacement} »'
                : 'Aucune modification appliquée.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _dismissOne(
    BuildContext context,
    GlossaryViolation violation,
  ) async {
    await widget.controller.dismissGlossaryViolation(violation.id);
    if (!context.mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            'Violation retirée : « ${violation.identifier} » (${violation.locationLabel})',
          ),
          behavior: SnackBarBehavior.floating,
          action: SnackBarAction(
            label: 'Annuler',
            onPressed: () => unawaited(
              widget.controller.restoreGlossaryViolation(violation.id),
            ),
          ),
        ),
      );
  }

  Future<void> _restoreOne(
    BuildContext context,
    GlossaryViolation violation,
  ) async {
    await widget.controller.restoreGlossaryViolation(violation.id);
    if (!context.mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Violation restaurée : « ${violation.identifier} »'),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _remediateBatch(
    BuildContext context,
    List<GlossaryViolation> violations,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Corriger les synonymes toxiques en lot'),
        content: Text(
          'Renommer automatiquement ${violations.length} identifiant(s) vers leurs termes canoniques ?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Corriger (${violations.length})'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final fixed = await widget.controller.remediateGlossaryViolationsBatch(
      violations,
    );
    if (!context.mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('$fixed identifiant(s) corrigé(s) avec succès.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _importFromCompanyGlossary(BuildContext context) async {
    final glossary = widget.controller.companyGlossary;
    final candidates = glossary.terms
        .where((t) => t.forbiddenTerms.isNotEmpty)
        .toList();
    if (candidates.isEmpty) return;

    var nextCatalog = widget.controller.glossaryGovernance;
    var imported = 0;
    for (final term in candidates) {
      final canonical = term.technicalNameHint.trim().isNotEmpty
          ? term.technicalNameHint.trim()
          : term.term.trim();
      final ruleId = 'gg_cg_${term.id}';
      final rule = GlossaryToxicSynonymRule(
        id: ruleId,
        canonicalTerm: canonical,
        toxicSynonyms: term.forbiddenTerms,
        domainTag: term.domain,
        owner: term.owner,
        rationale:
            'Importé depuis le Glossaire métier d’entreprise (« ${term.term} »).',
        linkedCompanyGlossaryTermId: term.id,
      );
      nextCatalog = nextCatalog.upsertRule(rule);
      imported++;
    }
    await widget.controller.updateGlossaryGovernance(nextCatalog);
    if (!context.mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            '$imported règle(s) importée(s) depuis le Glossaire métier d’entreprise.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _exportJsonToClipboard(
    BuildContext context,
    GlossaryGovernanceCatalog catalog,
  ) async {
    final jsonText = const JsonEncoder.withIndent('  ').convert(catalog.toJson());
    await Clipboard.setData(ClipboardData(text: jsonText));
    if (!context.mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('JSON de Gouvernance Glossaire copié dans le presse-papiers.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _openRuleDialog(
    BuildContext context, {
    GlossaryToxicSynonymRule? existing,
  }) async {
    final result = await showDialog<GlossaryToxicSynonymRule>(
      context: context,
      builder: (_) => _ToxicSynonymRuleDialog(
        existing: existing,
        policy: widget.controller.glossaryGovernance.policy,
      ),
    );
    if (result != null) {
      await widget.controller.upsertGlossaryGovernanceRule(result);
    }
  }

  Future<void> _confirmDeleteRule(
    BuildContext context,
    GlossaryToxicSynonymRule rule,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer cette règle ?'),
        content: Text(
          'Supprimer la règle canonique « ${rule.canonicalTerm} » et ses exceptions associées ?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await widget.controller.deleteGlossaryGovernanceRule(rule.id);
    }
  }

  Future<void> _openExceptionDialogFromViolation(
    BuildContext context,
    GlossaryViolation violation,
    DomainCatalog domainCatalog,
  ) async {
    final prefilled = GlossaryContextException(
      id: 'gex_${shortid.generate()}',
      ruleId: violation.ruleId,
      termPattern: violation.matchedSynonym,
      domainId: violation.domainId ?? '',
      boundedContextId: violation.boundedContextId ?? '',
      contextLabel: violation.boundedContextName ??
          violation.domainName ??
          violation.projectName ??
          'Contexte local',
    );
    await _openExceptionDialog(
      context,
      widget.controller.glossaryGovernance,
      domainCatalog,
      existing: prefilled,
      isNewFromViolation: true,
    );
  }

  Future<void> _openExceptionDialog(
    BuildContext context,
    GlossaryGovernanceCatalog catalog,
    DomainCatalog domainCatalog, {
    GlossaryContextException? existing,
    bool isNewFromViolation = false,
  }) async {
    final result = await showDialog<GlossaryContextException>(
      context: context,
      builder: (_) => _ContextExceptionDialog(
        catalog: catalog,
        domainCatalog: domainCatalog,
        existing: existing,
        isNewFromViolation: isNewFromViolation,
      ),
    );
    if (result != null) {
      await widget.controller.upsertGlossaryGovernanceException(result);
    }
  }

  Widget _buildEmptyState(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    String? primaryActionLabel,
    VoidCallback? onPrimaryAction,
    String? secondaryActionLabel,
    VoidCallback? onSecondaryAction,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 42, color: colors.primary.withValues(alpha: 0.7)),
              const SizedBox(height: 12),
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              if (primaryActionLabel != null || secondaryActionLabel != null) ...[
                const SizedBox(height: 16),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    if (primaryActionLabel != null && onPrimaryAction != null)
                      FilledButton.icon(
                        onPressed: onPrimaryAction,
                        icon: const Icon(Icons.add_rounded, size: 16),
                        label: Text(primaryActionLabel),
                      ),
                    if (secondaryActionLabel != null &&
                        onSecondaryAction != null)
                      OutlinedButton.icon(
                        onPressed: onSecondaryAction,
                        icon: const Icon(Icons.download_rounded, size: 16),
                        label: Text(secondaryActionLabel),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Cartes & Sous-widgets
// -----------------------------------------------------------------------------

class _MetricPill extends StatelessWidget {
  const _MetricPill({
    required this.label,
    required this.color,
    required this.icon,
  });

  final String label;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _ScopeStatChip extends StatelessWidget {
  const _ScopeStatChip({
    required this.scope,
    required this.scanned,
    required this.violations,
    required this.enabled,
    required this.selected,
    required this.onTap,
  });

  final GlossaryModelingScope scope;
  final int scanned;
  final int violations;
  final bool enabled;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final hasViolations = violations > 0;
    return FilterChip(
      selected: selected,
      visualDensity: VisualDensity.compact,
      avatar: Icon(
        !enabled
            ? Icons.visibility_off_outlined
            : (hasViolations
                  ? Icons.warning_amber_rounded
                  : Icons.check_circle_outline_rounded),
        size: 15,
        color: !enabled
            ? colors.outline
            : (hasViolations ? colors.error : Colors.green.shade700),
      ),
      label: Text('${scope.shortLabel} : $violations / $scanned'),
      onSelected: (_) => onTap(),
    );
  }
}

class _ViolationCard extends StatelessWidget {
  const _ViolationCard({
    required this.violation,
    this.onRemediate,
    this.onAddException,
    this.onDismiss,
    this.onRestore,
  });

  final GlossaryViolation violation;
  final VoidCallback? onRemediate;
  final VoidCallback? onAddException;
  final VoidCallback? onDismiss;
  final VoidCallback? onRestore;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final accent = violation.isDismissed
        ? colors.outline
        : (violation.isExempted
              ? colors.primary
              : (violation.isBlocking ? colors.error : colors.tertiary));

    return Card(
      key: ValueKey('glossary-violation-${violation.id}'),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: accent.withValues(alpha: 0.45)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Icon(
                        violation.isDismissed
                            ? Icons.visibility_off_outlined
                            : (violation.isExempted
                                  ? Icons.verified_user_outlined
                                  : (violation.isBlocking
                                        ? Icons.block_rounded
                                        : Icons.warning_amber_rounded)),
                        size: 18,
                        color: accent,
                      ),
                      Text(
                        violation.identifier,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: accent,
                        ),
                      ),
                      if (violation.canAutoRemediate) ...[
                        const Icon(Icons.arrow_forward_rounded, size: 15),
                        Text(
                          violation.suggestedReplacement,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: Colors.green.shade700,
                          ),
                        ),
                      ],
                      _SmallTag(
                        label: violation.matchKind.label,
                        color: accent,
                      ),
                      _SmallTag(
                        label: violation.targetKind.label,
                        color: colors.secondary,
                      ),
                      if (violation.isExempted)
                        _SmallTag(
                          label: 'Exception BC',
                          color: colors.primary,
                        ),
                      if (violation.isDismissed)
                        _SmallTag(
                          label: 'Retirée',
                          color: colors.outline,
                        ),
                    ],
                  ),
                ),
                if (onDismiss != null)
                  IconButton(
                    key: ValueKey('glossary-dismiss-${violation.id}'),
                    tooltip: 'Retirer cette violation (ignorer)',
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(
                      minWidth: 28,
                      minHeight: 28,
                    ),
                    padding: EdgeInsets.zero,
                    icon: Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: colors.onSurfaceVariant,
                    ),
                    onPressed: onDismiss,
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              violation.locationLabel,
              style: theme.textTheme.labelMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            Text(violation.explanation, style: theme.textTheme.bodySmall),
            if (violation.isExempted &&
                (violation.exemptionJustification ?? '').isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'Justification exception : ${violation.exemptionJustification}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.primary,
                ),
              ),
            ],
            if (onRemediate != null ||
                onAddException != null ||
                onRestore != null) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (onRemediate != null)
                    FilledButton.tonalIcon(
                      key: ValueKey('glossary-remediate-${violation.id}'),
                      onPressed: onRemediate,
                      icon: const Icon(Icons.auto_fix_high_rounded, size: 15),
                      label: Text(
                        'Remplacer par « ${violation.suggestedReplacement} »',
                      ),
                    ),
                  if (onAddException != null)
                    OutlinedButton.icon(
                      key: ValueKey('glossary-exempt-${violation.id}'),
                      onPressed: onAddException,
                      icon: const Icon(Icons.verified_user_outlined, size: 15),
                      label: const Text('Autoriser dans ce contexte (BC)'),
                    ),
                  if (onRestore != null)
                    OutlinedButton.icon(
                      key: ValueKey('glossary-restore-${violation.id}'),
                      onPressed: onRestore,
                      icon: const Icon(Icons.restore_rounded, size: 15),
                      label: const Text('Restaurer cette violation'),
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

class _RuleCard extends StatelessWidget {
  const _RuleCard({
    required this.rule,
    required this.violationsCount,
    required this.policyMode,
    required this.onToggleEnabled,
    required this.onEdit,
    required this.onDelete,
  });

  final GlossaryToxicSynonymRule rule;
  final int violationsCount;
  final GlossaryEnforcementMode policyMode;
  final ValueChanged<bool> onToggleEnabled;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isBlocking = rule.severity.isBlockingFor(policyMode);

    return Card(
      key: ValueKey('glossary-rule-card-${rule.id}'),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: rule.enabled
              ? colors.outlineVariant
              : colors.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        rule.canonicalTerm,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: rule.enabled
                              ? colors.primary
                              : colors.onSurfaceVariant,
                        ),
                      ),
                      if (rule.canonicalTypeHint.isNotEmpty)
                        _SmallTag(
                          label: rule.canonicalTypeHint,
                          color: colors.primary,
                        ),
                      _SmallTag(
                        label: rule.matchStrategy.shortLabel,
                        color: colors.secondary,
                      ),
                      _SmallTag(
                        label: isBlocking ? 'Bloquant' : 'Avertissement',
                        color: isBlocking ? colors.error : colors.tertiary,
                      ),
                      if (rule.domainTag.isNotEmpty)
                        _SmallTag(
                          label: rule.domainTag,
                          color: colors.outline,
                        ),
                      if (violationsCount > 0)
                        _SmallTag(
                          label: '$violationsCount violation(s)',
                          color: colors.error,
                        ),
                    ],
                  ),
                ),
                Switch(value: rule.enabled, onChanged: onToggleEnabled),
                IconButton(
                  tooltip: 'Modifier la règle',
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  onPressed: onEdit,
                ),
                IconButton(
                  tooltip: 'Supprimer la règle',
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 18,
                    color: colors.error,
                  ),
                  onPressed: onDelete,
                ),
              ],
            ),
            if (rule.toxicSynonyms.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Synonymes toxiques :',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  for (final syn in rule.toxicSynonyms)
                    _SmallTag(label: syn, color: colors.error),
                ],
              ),
            ],
            if (rule.toxicStems.isNotEmpty) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Radicaux / conjugaisons :',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.tertiary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  for (final stem in rule.toxicStems)
                    _SmallTag(label: '$stem*', color: colors.tertiary),
                ],
              ),
            ],
            if (rule.allowedCompounds.isNotEmpty) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Composés autorisés :',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: Colors.green.shade700,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  for (final comp in rule.allowedCompounds)
                    _SmallTag(label: comp, color: Colors.green.shade700),
                ],
              ),
            ],
            if (rule.rationale.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                rule.rationale,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SmallTag extends StatelessWidget {
  const _SmallTag({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.32)),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _AffixListEditorRow extends StatefulWidget {
  const _AffixListEditorRow({
    required this.label,
    required this.values,
    required this.hint,
    required this.onChanged,
  });

  final String label;
  final List<String> values;
  final String hint;
  final ValueChanged<List<String>> onChanged;

  @override
  State<_AffixListEditorRow> createState() => _AffixListEditorRowState();
}

class _AffixListEditorRowState extends State<_AffixListEditorRow> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.values.join(', '));
  }

  @override
  void didUpdateWidget(_AffixListEditorRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!listEquals(oldWidget.values, widget.values)) {
      final joined = widget.values.join(', ');
      if (_ctrl.text != joined) _ctrl.text = joined;
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: _ctrl,
            decoration: InputDecoration(
              isDense: true,
              labelText: widget.label,
              hintText: widget.hint,
              border: const OutlineInputBorder(),
            ),
            onSubmitted: (raw) => widget.onChanged(_parseCsv(raw)),
          ),
        ),
        const SizedBox(width: 8),
        OutlinedButton(
          onPressed: () => widget.onChanged(_parseCsv(_ctrl.text)),
          child: const Text('Appliquer'),
        ),
      ],
    );
  }

  static List<String> _parseCsv(String raw) => <String>[
    for (final part in raw.split(RegExp(r'[,;\n]+')))
      if (part.trim().isNotEmpty) part.trim().toLowerCase(),
  ];
}

// -----------------------------------------------------------------------------
// Dialogues CRUD (Règle & Exception Domaine/BC)
// -----------------------------------------------------------------------------

class _ToxicSynonymRuleDialog extends StatefulWidget {
  const _ToxicSynonymRuleDialog({this.existing, required this.policy});

  final GlossaryToxicSynonymRule? existing;
  final GlossaryGovernancePolicy policy;

  @override
  State<_ToxicSynonymRuleDialog> createState() =>
      _ToxicSynonymRuleDialogState();
}

class _ToxicSynonymRuleDialogState extends State<_ToxicSynonymRuleDialog> {
  late final TextEditingController _canonicalCtrl;
  late final TextEditingController _typeHintCtrl;
  late final TextEditingController _synonymsCtrl;
  late final TextEditingController _stemsCtrl;
  late final TextEditingController _allowedCtrl;
  late final TextEditingController _rationaleCtrl;
  late final TextEditingController _domainTagCtrl;
  late final TextEditingController _ownerCtrl;
  final TextEditingController _previewCtrl = TextEditingController();

  late GlossaryMatchStrategy _strategy;
  late GlossaryRuleSeverity _severity;
  late bool _enabled;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _canonicalCtrl = TextEditingController(text: e?.canonicalTerm ?? '');
    _typeHintCtrl = TextEditingController(text: e?.canonicalTypeHint ?? '');
    _synonymsCtrl = TextEditingController(
      text: e?.toxicSynonyms.join(', ') ?? '',
    );
    _stemsCtrl = TextEditingController(text: e?.toxicStems.join(', ') ?? '');
    _allowedCtrl = TextEditingController(
      text: e?.allowedCompounds.join(', ') ?? '',
    );
    _rationaleCtrl = TextEditingController(text: e?.rationale ?? '');
    _domainTagCtrl = TextEditingController(text: e?.domainTag ?? '');
    _ownerCtrl = TextEditingController(text: e?.owner ?? '');
    _strategy = e?.matchStrategy ?? GlossaryMatchStrategy.morphological;
    _severity = e?.severity ?? GlossaryRuleSeverity.inherit;
    _enabled = e?.enabled ?? true;
  }

  @override
  void dispose() {
    _canonicalCtrl.dispose();
    _typeHintCtrl.dispose();
    _synonymsCtrl.dispose();
    _stemsCtrl.dispose();
    _allowedCtrl.dispose();
    _rationaleCtrl.dispose();
    _domainTagCtrl.dispose();
    _ownerCtrl.dispose();
    _previewCtrl.dispose();
    super.dispose();
  }

  GlossaryToxicSynonymRule _buildDraftRule() => GlossaryToxicSynonymRule(
    id: widget.existing?.id ?? 'gg_${shortid.generate()}',
    canonicalTerm: _canonicalCtrl.text.trim().isEmpty
        ? 'canonicalTerm'
        : _canonicalCtrl.text.trim(),
    canonicalTypeHint: _typeHintCtrl.text.trim(),
    toxicSynonyms: _splitTokens(_synonymsCtrl.text),
    toxicStems: _splitTokens(_stemsCtrl.text),
    allowedCompounds: _splitTokens(_allowedCtrl.text),
    matchStrategy: _strategy,
    severity: _severity,
    rationale: _rationaleCtrl.text.trim(),
    domainTag: _domainTagCtrl.text.trim(),
    owner: _ownerCtrl.text.trim(),
    linkedCompanyGlossaryTermId:
        widget.existing?.linkedCompanyGlossaryTermId ?? '',
    enabled: _enabled,
    createdAt: widget.existing?.createdAt,
  );

  @override
  Widget build(BuildContext context) {
    final draft = _buildDraftRule();
    final previewResult = _previewCtrl.text.trim().isEmpty
        ? null
        : GlossaryGovernanceAnalyzer.checkIdentifier(
            catalog: GlossaryGovernanceCatalog(
              policy: widget.policy,
              rules: <GlossaryToxicSynonymRule>[draft],
            ),
            identifier: _previewCtrl.text.trim(),
            scope: GlossaryModelingScope.designContractsModels,
            targetKind: GlossaryTargetKind.designContractAttributeName,
            ignoreScopePolicy: true,
          );

    return AlertDialog(
      title: Text(
        widget.existing == null
            ? 'Nouvelle règle anti-synonyme toxique'
            : 'Modifier la règle « ${widget.existing!.canonicalTerm} »',
      ),
      content: SizedBox(
        width: 580,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextField(
                      key: const ValueKey('glossary-rule-canonical-field'),
                      controller: _canonicalCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Terme canonique officiel *',
                        hintText: 'ex. amount, customer, createdAt',
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _typeHintCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Type / VO recommandé',
                        hintText: 'ex. Money VO',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                key: const ValueKey('glossary-rule-synonyms-field'),
                controller: _synonymsCtrl,
                decoration: const InputDecoration(
                  labelText: 'Synonymes toxiques interdits (séparés par virgule)',
                  hintText: 'ex. price, cost, prix, cout, tarif, montant',
                  border: OutlineInputBorder(),
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _stemsCtrl,
                decoration: const InputDecoration(
                  labelText:
                      'Radicaux explicites pour conjugaisons/dérivations (optionnel)',
                  hintText: 'ex. tarif, factur, achet, paie',
                  border: OutlineInputBorder(),
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _allowedCtrl,
                decoration: const InputDecoration(
                  labelText:
                      'Composés techniques autorisés (exemptés globalement)',
                  hintText: 'ex. clientIp, userAgent',
                  border: OutlineInputBorder(),
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<GlossaryMatchStrategy>(
                      initialValue: _strategy,
                      decoration: const InputDecoration(
                        labelText: 'Stratégie de détection',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        for (final s in GlossaryMatchStrategy.values)
                          DropdownMenuItem(value: s, child: Text(s.shortLabel)),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _strategy = v);
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<GlossaryRuleSeverity>(
                      initialValue: _severity,
                      decoration: const InputDecoration(
                        labelText: 'Sévérité',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        for (final s in GlossaryRuleSeverity.values)
                          DropdownMenuItem(value: s, child: Text(s.label)),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _severity = v);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _domainTagCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Domaine / Catégorie',
                        hintText: 'ex. Finance, Identité, Transverse',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _ownerCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Propriétaire',
                        hintText: 'ex. Architecture',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _rationaleCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Justification architecturale',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _previewCtrl,
                decoration: const InputDecoration(
                  isDense: true,
                  prefixIcon: Icon(Icons.science_outlined, size: 18),
                  labelText: 'Tester un identifiant sur cette règle',
                  hintText: 'ex. totalPrices, unit_price, tarification',
                  border: OutlineInputBorder(),
                ),
                onChanged: (_) => setState(() {}),
              ),
              if (previewResult != null)
                previewResult.hasViolations
                    ? GlossaryGovernanceGuardBanner(
                        checkResult: previewResult,
                        compact: true,
                      )
                    : Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          'Aucune détection pour « ${_previewCtrl.text.trim()} ».',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        FilledButton(
          key: const ValueKey('glossary-rule-save-btn'),
          onPressed: _canonicalCtrl.text.trim().isEmpty
              ? null
              : () => Navigator.pop(context, _buildDraftRule()),
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }

  static List<String> _splitTokens(String raw) => <String>[
    for (final part in raw.split(RegExp(r'[,;\n]+')))
      if (part.trim().isNotEmpty) part.trim(),
  ];
}

class _ContextExceptionDialog extends StatefulWidget {
  const _ContextExceptionDialog({
    required this.catalog,
    required this.domainCatalog,
    this.existing,
    this.isNewFromViolation = false,
  });

  final GlossaryGovernanceCatalog catalog;
  final DomainCatalog domainCatalog;
  final GlossaryContextException? existing;
  final bool isNewFromViolation;

  @override
  State<_ContextExceptionDialog> createState() =>
      _ContextExceptionDialogState();
}

class _ContextExceptionDialogState extends State<_ContextExceptionDialog> {
  late final TextEditingController _termCtrl;
  late final TextEditingController _contextLabelCtrl;
  late final TextEditingController _justificationCtrl;
  late final TextEditingController _approvedByCtrl;
  late String _ruleId;
  late String _domainId;
  late String _bcId;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _termCtrl = TextEditingController(text: e?.termPattern ?? '');
    _contextLabelCtrl = TextEditingController(text: e?.contextLabel ?? '');
    _justificationCtrl = TextEditingController(text: e?.justification ?? '');
    _approvedByCtrl = TextEditingController(text: e?.approvedBy ?? '');
    _ruleId = e?.ruleId ?? '*';
    _domainId = e?.domainId ?? '';
    _bcId = e?.boundedContextId ?? '';
  }

  @override
  void dispose() {
    _termCtrl.dispose();
    _contextLabelCtrl.dispose();
    _justificationCtrl.dispose();
    _approvedByCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final domains = widget.domainCatalog.domains;
    final bcs = widget.domainCatalog.boundedContexts;
    final canSave =
        _termCtrl.text.trim().isNotEmpty &&
        (_domainId.isNotEmpty ||
            _bcId.isNotEmpty ||
            _contextLabelCtrl.text.trim().isNotEmpty);

    return AlertDialog(
      title: Text(
        widget.existing == null || widget.isNewFromViolation
            ? 'Nouvelle exception Domaine / Bounded Context'
            : 'Modifier l’exception',
      ),
      content: SizedBox(
        width: 500,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButtonFormField<String>(
                initialValue:
                    _ruleId == '*' ||
                        widget.catalog.rules.any((r) => r.id == _ruleId)
                    ? _ruleId
                    : '*',
                decoration: const InputDecoration(
                  labelText: 'Règle concernée',
                  border: OutlineInputBorder(),
                ),
                items: [
                  const DropdownMenuItem(
                    value: '*',
                    child: Text('Toutes les règles (*)'),
                  ),
                  for (final rule in widget.catalog.rules)
                    DropdownMenuItem(
                      value: rule.id,
                      child: Text(rule.canonicalTerm),
                    ),
                ],
                onChanged: (v) => setState(() => _ruleId = v ?? '*'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _termCtrl,
                decoration: const InputDecoration(
                  labelText: 'Terme ou identifiant autorisé *',
                  hintText: 'ex. client, unitPrice, ou *',
                  border: OutlineInputBorder(),
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 10),
              if (domains.isNotEmpty) ...[
                DropdownButtonFormField<String>(
                  initialValue: domains.any((d) => d.id == _domainId)
                      ? _domainId
                      : '',
                  decoration: const InputDecoration(
                    labelText: 'Domaine applicatif (optionnel)',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    const DropdownMenuItem(value: '', child: Text('Aucun')),
                    for (final d in domains)
                      DropdownMenuItem(value: d.id, child: Text(d.name)),
                  ],
                  onChanged: (v) {
                    setState(() {
                      _domainId = v ?? '';
                      if (_domainId.isNotEmpty &&
                          _contextLabelCtrl.text.trim().isEmpty) {
                        final dom = domains
                            .where((d) => d.id == _domainId)
                            .firstOrNull;
                        if (dom != null) _contextLabelCtrl.text = dom.name;
                      }
                    });
                  },
                ),
                const SizedBox(height: 10),
              ],
              if (bcs.isNotEmpty) ...[
                DropdownButtonFormField<String>(
                  initialValue: bcs.any((b) => b.id == _bcId) ? _bcId : '',
                  decoration: const InputDecoration(
                    labelText: 'Bounded Context (optionnel)',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    const DropdownMenuItem(value: '', child: Text('Aucun')),
                    for (final bc in bcs)
                      DropdownMenuItem(value: bc.id, child: Text(bc.name)),
                  ],
                  onChanged: (v) {
                    setState(() {
                      _bcId = v ?? '';
                      if (_bcId.isNotEmpty &&
                          _contextLabelCtrl.text.trim().isEmpty) {
                        final bc = bcs.where((b) => b.id == _bcId).firstOrNull;
                        if (bc != null) _contextLabelCtrl.text = bc.name;
                      }
                    });
                  },
                ),
                const SizedBox(height: 10),
              ],
              TextField(
                controller: _contextLabelCtrl,
                decoration: const InputDecoration(
                  labelText: 'Libellé du contexte (Domaine / BC)',
                  hintText: 'ex. BC Facturation ERP',
                  border: OutlineInputBorder(),
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _justificationCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Justification architecturale',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _approvedByCtrl,
                decoration: const InputDecoration(
                  labelText: 'Validé par (optionnel)',
                  hintText: 'ex. Comité Architecture',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: !canSave
              ? null
              : () => Navigator.pop(
                  context,
                  GlossaryContextException(
                    id: widget.existing?.id ?? 'gex_${shortid.generate()}',
                    ruleId: _ruleId,
                    termPattern: _termCtrl.text.trim(),
                    domainId: _domainId,
                    boundedContextId: _bcId,
                    contextLabel: _contextLabelCtrl.text.trim(),
                    justification: _justificationCtrl.text.trim(),
                    approvedBy: _approvedByCtrl.text.trim(),
                    createdAt: widget.existing?.createdAt,
                  ),
                ),
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// Panneau Chat IA Gouvernance Glossaire
// -----------------------------------------------------------------------------

class _GlossaryGovernanceAiChatPane extends StatefulWidget {
  const _GlossaryGovernanceAiChatPane({
    required this.controller,
    required this.onCollapse,
    this.pickAttachments,
    this.pasteAttachments,
    this.hasClipboardMedia,
    this.pasteClipboardMedia,
  });

  final SpecForgeController controller;
  final VoidCallback onCollapse;
  final Future<List<VibeChatAttachment>> Function()? pickAttachments;
  final Future<List<VibeChatAttachment>> Function()? pasteAttachments;
  final bool Function()? hasClipboardMedia;
  final Future<List<VibeChatAttachment>> Function()? pasteClipboardMedia;

  @override
  State<_GlossaryGovernanceAiChatPane> createState() =>
      _GlossaryGovernanceAiChatPaneState();
}

class _GlossaryGovernanceAiChatPaneState
    extends State<_GlossaryGovernanceAiChatPane> {
  final _inputCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final List<VibeChatAttachment> _pendingAttachments = [];
  String? _attachmentError;
  int _lastCount = 0;

  static const List<String> _quickPrompts = [
    'Audite tous les objets métiers, attributs, contrats et Value Objects du workspace et détecte les synonymes toxiques non encore déclarés.',
    'Propose un socle standard de règles anti-synonymes pour nos contrats de service (montants, identités, dates, statuts).',
    'Repère les mélanges français/anglais dans nos noms d’attributs et propose les règles de consolidation.',
  ];

  @override
  void dispose() {
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _send([String? overrideText]) async {
    final text = (overrideText ?? _inputCtrl.text).trim();
    if (text.isEmpty && _pendingAttachments.isEmpty) return;
    final attachments = List<VibeChatAttachment>.from(_pendingAttachments);
    _inputCtrl.clear();
    setState(() {
      _pendingAttachments.clear();
      _attachmentError = null;
    });
    await widget.controller.sendGlossaryGovernanceMessage(
      text,
      attachments: attachments,
    );
  }

  Future<void> _attachFromPicker() async {
    final picker = widget.pickAttachments;
    if (picker == null) return;
    try {
      final picked = await picker();
      if (!mounted || picked.isEmpty) return;
      setState(() {
        _pendingAttachments.addAll(picked);
        _attachmentError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _attachmentError = 'Erreur pièce jointe : $e');
    }
  }

  Future<void> _attachFromClipboard() async {
    final paster = widget.pasteAttachments;
    if (paster == null) return;
    try {
      final pasted = await paster();
      if (!mounted || pasted.isEmpty) return;
      setState(() {
        _pendingAttachments.addAll(pasted);
        _attachmentError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _attachmentError = 'Erreur presse-papiers : $e');
    }
  }

  KeyEventResult _handleKeyEvent(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final isPrimary = Platform.isMacOS
        ? HardwareKeyboard.instance.isMetaPressed
        : HardwareKeyboard.instance.isControlPressed;
    if (isPrimary && event.logicalKey == LogicalKeyboardKey.keyV) {
      if (widget.hasClipboardMedia?.call() == true &&
          widget.pasteClipboardMedia != null) {
        unawaited(
          widget.pasteClipboardMedia!().then((items) {
            if (mounted && items.isNotEmpty) {
              setState(() => _pendingAttachments.addAll(items));
            }
          }),
        );
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final messages = widget.controller.glossaryGovernanceChatMessages;
    final isSendingThis = widget.controller.isSendingGlossaryGovernance;

    if (messages.length != _lastCount) {
      _lastCount = messages.length;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollCtrl.hasClients) {
          _scrollCtrl.animateTo(
            _scrollCtrl.position.maxScrollExtent,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
          );
        }
      });
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          color: colors.surfaceContainerLow,
          child: Row(
            children: [
              Icon(
                Icons.auto_awesome_rounded,
                size: 17,
                color: colors.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Auditeur Sémantique IA',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Inspecter le contexte envoyé à l’IA',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.visibility_outlined, size: 17),
                onPressed: () {
                  final inspection = widget.controller
                      .inspectGlossaryGovernanceAiContext();
                  unawaited(
                    showSpecAiContextDialog(context, inspection: inspection),
                  );
                },
              ),
              IconButton(
                tooltip: 'Effacer la conversation',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.delete_sweep_outlined, size: 17),
                onPressed: messages.isEmpty || widget.controller.isSending
                    ? null
                    : widget.controller.clearGlossaryGovernanceChat,
              ),
              IconButton(
                tooltip: 'Replier le panneau IA',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.chevron_left_rounded, size: 18),
                onPressed: widget.onCollapse,
              ),
            ],
          ),
        ),
        const Divider(height: 1, thickness: 1),
        Expanded(
          child: messages.isEmpty && !isSendingThis
              ? ListView(
                  padding: const EdgeInsets.all(14),
                  children: [
                    Text(
                      'Détection sémantique des synonymes toxiques',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'L’assistant inspecte vos objets métiers, attributs, contrats DSL et Value Objects pour repérer les synonymes toxiques non encore déclarés et bâtir vos règles morphologiques.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final prompt in _quickPrompts)
                          ActionChip(
                            label: Text(
                              prompt,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            onPressed: widget.controller.isSending
                                ? null
                                : () => _send(prompt),
                          ),
                      ],
                    ),
                  ],
                )
              : ListView.builder(
                  controller: _scrollCtrl,
                  padding: const EdgeInsets.all(12),
                  itemCount: messages.length + (isSendingThis ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (index == messages.length) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Card(
                            elevation: 0,
                            color: colors.surfaceContainerLow,
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      const SizedBox(
                                        width: 14,
                                        height: 14,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          widget
                                                  .controller
                                                  .streamingStatus
                                                  .isNotEmpty
                                              ? widget
                                                    .controller
                                                    .streamingStatus
                                              : 'Audit sémantique en cours…',
                                          style: theme.textTheme.labelMedium,
                                        ),
                                      ),
                                      TextButton.icon(
                                        style: TextButton.styleFrom(
                                          foregroundColor: colors.error,
                                          visualDensity: VisualDensity.compact,
                                        ),
                                        onPressed:
                                            widget.controller.stopAiGeneration,
                                        icon: const Icon(
                                          Icons.stop_circle_outlined,
                                          size: 16,
                                        ),
                                        label: const Text('Arrêter'),
                                      ),
                                    ],
                                  ),
                                  if ((widget.controller.streamingMessage ?? '')
                                      .isNotEmpty) ...[
                                    const SizedBox(height: 8),
                                    Text(widget.controller.streamingMessage!),
                                  ],
                                ],
                              ),
                            ),
                          ),
                          AiLiveUsageBadge(
                            startedAt: widget.controller.streamingStartedAt,
                            usage: widget.controller.streamingLiveUsage,
                            streamedCharCount:
                                widget.controller.streamingCharCount,
                          ),
                        ],
                      );
                    }
                    final msg = messages[index];
                    return _GovernanceMessageBubble(
                      message: msg,
                      sending: widget.controller.isSending,
                      onSubmitAskUser: (answers) => widget.controller
                          .submitGlossaryGovernanceAskUserAnswers(
                            msg.id,
                            answers,
                          ),
                      onSkipAskUser: () => widget.controller
                          .skipGlossaryGovernanceAskUser(msg.id),
                      onRetry:
                          widget.controller.retryLastGlossaryGovernanceTurn,
                    );
                  },
                ),
        ),
        if (_attachmentError != null)
          Container(
            color: colors.errorContainer,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Text(
              _attachmentError!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onErrorContainer,
              ),
            ),
          ),
        if (_pendingAttachments.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (var i = 0; i < _pendingAttachments.length; i++)
                  InputChip(
                    label: Text(_pendingAttachments[i].name),
                    onDeleted: widget.controller.isSending
                        ? null
                        : () => setState(() => _pendingAttachments.removeAt(i)),
                  ),
              ],
            ),
          ),
        SpecChatInputBar(
          controller: _inputCtrl,
          sending: widget.controller.isSending,
          hintText: 'Auditer les synonymes toxiques ou créer des règles…',
          onSend: () => _send(),
          onStop: widget.controller.stopAiGeneration,
          onAttachFromPicker: _attachFromPicker,
          onAttachFromClipboard: _attachFromClipboard,
          onInputKeyEvent: _handleKeyEvent,
          attachTooltip: 'Joindre un fichier',
          pasteTooltip: 'Coller depuis le presse-papiers',
          attachButtonKey: const ValueKey('glossary-governance-chat-attach'),
          pasteButtonKey: const ValueKey('glossary-governance-chat-paste'),
          inputKey: const ValueKey('glossary-governance-chat-input'),
          sendButtonKey: const ValueKey('glossary-governance-chat-send'),
          stopButtonKey: const ValueKey('glossary-governance-chat-stop'),
          stopIndicatorKey: const ValueKey(
            'glossary-governance-chat-stop-indicator',
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: AiConversationCostBadge(
            usages: messages.map((m) => m.usage),
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 5),
          ),
        ),
      ],
    );
  }
}

class _GovernanceMessageBubble extends StatelessWidget {
  const _GovernanceMessageBubble({
    required this.message,
    required this.sending,
    required this.onSubmitAskUser,
    required this.onSkipAskUser,
    required this.onRetry,
  });

  final SpecChatMessage message;
  final bool sending;
  final ValueChanged<Map<String, Object?>> onSubmitAskUser;
  final VoidCallback onSkipAskUser;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isUser = message.isUser;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: isUser
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: isUser
                  ? colors.primaryContainer
                  : colors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isUser
                    ? colors.primary.withValues(alpha: 0.25)
                    : colors.outlineVariant,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SelectableText(
                  message.text,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: isUser
                        ? colors.onPrimaryContainer
                        : colors.onSurface,
                  ),
                ),
                if (message.appliedPatchSummary.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.check_circle_outline_rounded,
                        size: 14,
                        color: Colors.green.shade700,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          message.appliedPatchSummary,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: Colors.green.shade700,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                if (message.failedResponse != null) ...[
                  const SizedBox(height: 6),
                  TextButton.icon(
                    onPressed: sending ? null : onRetry,
                    icon: const Icon(Icons.refresh_rounded, size: 15),
                    label: const Text('Réessayer'),
                  ),
                ],
              ],
            ),
          ),
          if (!message.isUser &&
              message.askUser != null &&
              message.askUserAnswers == null &&
              !message.askUserDismissed) ...[
            const SizedBox(height: 8),
            VibeAskUserCard(
              request: message.askUser!,
              sending: sending,
              allowRejectQuestion: true,
              onSubmit: onSubmitAskUser,
              onSkip: onSkipAskUser,
              onExplainQuestion: (question) => showSpecAskUserExplainDialog(
                context,
                question: question,
                assistantMessage: message.text,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
