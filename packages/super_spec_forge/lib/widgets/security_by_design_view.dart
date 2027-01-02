/// Page « Sécurité by design » ([SecurityByDesignView]) : contrôles de sécurité
/// à trancher, données sensibles et points d'entrée à vérifier du projet actif.
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../models/project_audit_spec.dart';
import '../models/security_design_finding.dart';
import '../models/spec_coherence_issue.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_forge_stage.dart';
import '../models/spec_initiative.dart';
import '../services/identity_memo.dart';
import '../services/security_by_design_analyzer.dart';
import '../services/spec_forge_controller.dart';
import 'security_design_chat_pane.dart';
import 'spec_chat_focus.dart';
import 'spec_forge_glass.dart';
import 'spec_forge_prism_scope.dart';

String _controlId(SecurityControl control) => 'control-${control.name}';

String _findingId(SecurityDesignFinding finding) => 'flaw-${finding.id}';

String _dataFocusId(SensitiveAttribute item) =>
    'data-${SpecChatFocus.nestedItemId(item.feature.id, item.object.id)}'
    '/${Uri.encodeComponent(item.path)}';

String _outboundFocusId(UncertainOutboundCall item) =>
    'outbound-${SpecChatFocus.nestedItemId(item.domain.id, item.callId)}';

String _endpointFocusId(String domainId, String method, String path) =>
    'endpoint-${SpecChatFocus.nestedItemId(domainId, '$method $path')}';

/// Ouvre une étape du wizard de spécification pour une feature.
typedef OpenSecurityFeatureStage = Future<void> Function(
  String featureId,
  SpecForgeStage stage,
);

/// Relevé de sécurité du projet actif, avec ajout des exigences manquantes.
class SecurityByDesignView extends StatefulWidget {
  /// Crée la page connectée au [controller].
  const SecurityByDesignView({
    required this.controller,
    this.onOpenFeatureStage,
    this.onOpenEndpoints,
    this.onOpenOutboundCalls,
    this.pickAttachments,
    this.pasteAttachments,
    this.hasClipboardMedia,
    this.pasteClipboardMedia,
    super.key,
  });

  /// Contrôleur portant le projet actif et le catalogue de domaines.
  final SpecForgeController controller;

  /// Ouvre la source d'une mention ou d'une donnée sensible.
  final OpenSecurityFeatureStage? onOpenFeatureStage;

  /// Ouvre les points d'entrée d'un domaine.
  final ValueChanged<String>? onOpenEndpoints;

  /// Ouvre les appels sortants d'un domaine.
  final ValueChanged<String>? onOpenOutboundCalls;

  /// Sélecteur de fichiers du chat.
  final Future<List<VibeChatAttachment>> Function()? pickAttachments;

  /// Lecture du presse-papiers pour le chat.
  final Future<List<VibeChatAttachment>> Function()? pasteAttachments;

  /// Vrai si le presse-papiers contient un média.
  final bool Function()? hasClipboardMedia;

  /// Lecture des médias du presse-papiers pour le chat.
  final Future<List<VibeChatAttachment>> Function()? pasteClipboardMedia;

  @override
  State<SecurityByDesignView> createState() => _SecurityByDesignViewState();
}

class _SecurityByDesignViewState extends State<SecurityByDesignView> {
  final _reportMemo = IdentityMemo<SecurityByDesignReport>();
  String? _targetFeatureId;
  String? _projectId;
  SecurityControlStatus? _statusFilter;

  /// Panneaux dépliés. L'état initial est figé au premier affichage : un thème
  /// ne se replie pas seul quand son dernier contrôle est traité.
  final Map<String, bool> _expanded = <String, bool>{};

  static String _themeId(SecurityTheme theme) => 'theme-${theme.name}';

  bool _isExpanded(String id, {required bool initially}) =>
      _expanded.putIfAbsent(id, () => initially);

  void _toggle(String id) =>
      setState(() => _expanded[id] = !(_expanded[id] ?? false));

  void _selectFilter(SecurityControlStatus? status) => setState(() {
    _statusFilter = status;
    // Un résultat filtré ne doit pas rester caché dans un thème replié.
    if (status != null) {
      for (final theme in SecurityTheme.values) {
        _expanded[_themeId(theme)] = true;
      }
    }
  });

  void _setAllExpanded(bool expanded) => setState(() {
    for (final theme in SecurityTheme.values) {
      _expanded[_themeId(theme)] = expanded;
    }
    for (final control in SecurityControl.values) {
      _expanded[_controlId(control)] = expanded;
    }
  });

  void _showMessage(String text) {
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(text),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 3),
        ),
      );
  }

  Future<void> _copyMarkdown(SecurityByDesignReport report) async {
    await Clipboard.setData(
      ClipboardData(text: SecurityByDesignAnalyzer.toMarkdown(report)),
    );
    if (mounted) _showMessage('Relevé de sécurité copié en Markdown.');
  }

  Future<void> _addRequirement(
    SecurityControl control,
    SpecFeatureSpec feature,
  ) async {
    final project = widget.controller.project;
    if (project == null) return;
    final result = SecurityByDesignAnalyzer.addRequirement(
      project,
      featureId: feature.id,
      control: control,
    );
    if (result == null) return;
    await widget.controller.updateProject(result.project);
    if (mounted) {
      _showMessage('${result.code} ajoutée à ${feature.displayLabel}.');
    }
  }

  Future<void> _waive(SecurityControl control, SecurityWaiver? current) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (_) =>
          _ReasonDialog(
            title: 'Écarter « ${control.label} »',
            message: 'Risque accepté pour tout le projet : ${control.threat}.',
            hint: 'Ex. : assuré par le portail SSO du groupe',
            confirmLabel: 'Écarter le contrôle',
            initialReason: current?.reason ?? '',
          ),
    );
    final project = widget.controller.project;
    if (!mounted ||
        reason == null ||
        reason == current?.reason ||
        project == null) {
      return;
    }
    await widget.controller.updateProject(
      SecurityByDesignAnalyzer.waive(project, control: control, reason: reason),
    );
  }

  Future<void> _removeWaiver(SecurityControl control) async {
    final project = widget.controller.project;
    if (project == null) return;
    await widget.controller.updateProject(
      SecurityByDesignAnalyzer.removeWaiver(project, control),
    );
  }

  @override
  Widget build(BuildContext context) {
    final project = widget.controller.project;
    if (project == null) {
      return const Center(child: Text('Aucun projet / évolution actif.'));
    }
    if (_projectId != project.id) {
      _projectId = project.id;
      _targetFeatureId = null;
      _statusFilter = null;
      _expanded.clear();
    }
    final catalog = widget.controller.domainCatalog;
    final report = _reportMemo.resolve([
      project,
      catalog,
    ], () => SecurityByDesignAnalyzer.build(project, catalog: catalog));
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final missing = report.countOf(SecurityControlStatus.missing);

    final workspace = DefaultTabController(
      length: 5,
      child: Column(
        key: const ValueKey('security-by-design-view'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            color: colors.surfaceContainerLow,
            child: Row(
              children: [
                Icon(Icons.security_rounded, color: colors.primary, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        missing == 0
                            ? 'Aucun contrôle à préciser'
                            : '$missing contrôle(s) à préciser sur ${report.applicableCount}',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'Relevé automatique des mentions dans les '
                        'spécifications. Il ne remplace pas une revue de '
                        'sécurité.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                OutlinedButton.icon(
                  key: const ValueKey('security-copy-markdown-btn'),
                  onPressed: () => _copyMarkdown(report),
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  label: const Text('Copier Markdown'),
                ),
              ],
            ),
          ),
          _StatusBar(report: report),
          Expanded(
            child: SecurityDesignChatLayout(
              chatBuilder: (onCollapse) => SecurityDesignChatPane(
                controller: widget.controller,
                onCollapse: onCollapse,
                pickAttachments: widget.pickAttachments,
                pasteAttachments: widget.pasteAttachments,
                hasClipboardMedia: widget.hasClipboardMedia,
                pasteClipboardMedia: widget.pasteClipboardMedia,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TabBar(
                    isScrollable: true,
                    tabAlignment: TabAlignment.start,
                    tabs: [
                      Tab(
                        key: const ValueKey('security-tab-controls'),
                        text: 'Contrôles (${report.applicableCount})',
                      ),
                      Tab(
                        key: const ValueKey('security-tab-flaws'),
                        text:
                            'Failles de conception (${report.openDesignFindingsCount})',
                      ),
                      Tab(
                        key: const ValueKey('security-tab-data'),
                        text:
                            'Données sensibles (${report.sensitiveAttributes.length})',
                      ),
                      Tab(
                        key: const ValueKey('security-tab-endpoints'),
                        text: 'Points d’entrée (${report.endpointsToCheckCount})',
                      ),
                      Tab(
                        key: const ValueKey('security-tab-partners'),
                        text:
                            'Appels partenaires (${report.uncertainCalls.length})',
                      ),
                    ],
                  ),
                  Expanded(
                    child: TabBarView(
                      children: [
                        _buildControls(context, project, report),
                        _buildDesignFindings(context, project, report),
                        _buildSensitiveData(context, report),
                        _buildEndpoints(context, report),
                        _buildPartnerCalls(context, report),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
    return SpecChatFocusScope(
      scopeId: (widget.controller.workspaceDirectory.path, project.id),
      items: {
        for (final item in report.controls)
          _controlId(item.control): 'Contrôle · ${item.control.label}',
        for (final item in report.designFindings)
          _findingId(item.finding):
              'Faille · ${item.finding.title} '
              '(${item.feature?.displayLabel ?? 'Tout le projet'})',
        for (final item in report.sensitiveAttributes)
          _dataFocusId(item):
              '${item.object.name} › ${item.path} (${item.feature.displayLabel})',
        for (final item in report.exposures)
          _endpointFocusId(item.domain.id, item.method, item.path):
              '${item.method} ${item.path} (${item.domain.name})',
        for (final item in report.replayableEndpoints)
          _endpointFocusId(item.domain.id, item.method, item.path):
              '${item.method} ${item.path} (${item.domain.name})',
        for (final item in report.uncertainCalls)
          _outboundFocusId(item):
              'Appel sortant · ${item.method} ${item.path} '
              '(${item.domain.name} → ${_partnerLabel(item)})',
      },
      child: workspace,
    );
  }

  /// Feature qui reçoit les exigences : celle choisie, sinon la feature active.
  SpecFeatureSpec? _targetFeature(List<SpecFeatureSpec> features) =>
      features.where((f) => f.id == _targetFeatureId).firstOrNull ??
      features
          .where((f) => f.id == widget.controller.project?.activeFeatureId)
          .firstOrNull ??
      features.firstOrNull;

  Widget _buildDesignFindings(
    BuildContext context,
    SpecForgeProject project,
    SecurityByDesignReport report,
  ) {
    final canEdit =
        SpecForgePrismScope.of(context).canEdit && !widget.controller.isSending;
    if (report.designFindings.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const _EmptyMessage(
                'Aucune faille enregistrée. L’IA peut chercher des problèmes de '
                'conception : appel critique exécutable plusieurs fois, '
                'détournement d’une fonction, accès aux données d’autrui…',
              ),
              if (SpecForgePrismScope.of(context).showAiChat)
                FilledButton.icon(
                  key: const ValueKey('security-flaws-start'),
                  onPressed: canEdit
                      ? () => unawaited(
                          widget.controller.sendSecurityDesignMessage(
                            securityDesignFullReviewPrompt,
                          ),
                        )
                      : null,
                  icon: const Icon(Icons.search_rounded, size: 18),
                  label: const Text('Lancer l’analyse complète'),
                ),
            ],
          ),
        ),
      );
    }
    final editable = SecurityByDesignAnalyzer.editableFeatures(project);
    return ListView(
      key: const ValueKey('security-flaws-list'),
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Hypothèses de l’IA à vérifier : elles peuvent être fausses ou '
          'incomplètes.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        for (final kind in SecurityFlawKind.values)
          if ([
                for (final item in report.designFindings)
                  if (item.finding.kind == kind) item,
              ]
              case final items when items.isNotEmpty)
            _Accordion(
              key: ValueKey('security-flaws-${kind.name}'),
              icon: switch (kind) {
                SecurityFlawKind.overconsumption => Icons.replay_rounded,
                SecurityFlawKind.uncertainOutcome => Icons.timer_off_outlined,
                SecurityFlawKind.businessAbuse => Icons.sync_problem_rounded,
                SecurityFlawKind.accessControl => Icons.key_rounded,
                SecurityFlawKind.dataExposure => Icons.visibility_outlined,
                SecurityFlawKind.integrity => Icons.compare_arrows_rounded,
                SecurityFlawKind.availability => Icons.power_off_outlined,
                SecurityFlawKind.dependency => Icons.hub_outlined,
                SecurityFlawKind.observability =>
                  Icons.notifications_off_outlined,
              },
              title: kind.label,
              subtitle: kind.question,
              trailing: _PendingSummary(
                count: items.where((item) => item.isOpen).length,
                label: 'à examiner',
                doneLabel: 'Tout est traité',
              ),
              expanded: _isExpanded(
                'flaws-${kind.name}',
                initially: items.any((item) => item.isOpen),
              ),
              onToggle: () => _toggle('flaws-${kind.name}'),
              children: [
                for (final item in items)
                  _FindingTile(
                    key: ValueKey('security-flaw-${item.finding.id}'),
                    item: item,
                    expanded: _isExpanded(
                      _findingId(item.finding),
                      initially: false,
                    ),
                    onToggle: () => _toggle(_findingId(item.finding)),
                    target:
                        editable
                            .where((f) => f.id == item.finding.featureId)
                            .firstOrNull ??
                        // Une faille d'une feature close ne se corrige pas
                        // ailleurs à l'insu de l'utilisateur.
                        (item.feature == null ? _targetFeature(editable) : null),
                    onAdd: canEdit ? _addFindingRequirement : null,
                    onDismiss: canEdit ? _dismissFinding : null,
                    onReopen: canEdit
                        ? (finding) => _saveFindingDecision(finding, '')
                        : null,
                    onOpenFeature:
                        item.feature == null || widget.onOpenFeatureStage == null
                        ? null
                        : () => unawaited(
                            widget.onOpenFeatureStage!(
                              item.feature!.id,
                              SpecForgeStage.specifications,
                            ),
                          ),
                  ),
              ],
            ),
      ],
    );
  }

  Future<void> _addFindingRequirement(
    SecurityDesignFinding finding,
    SpecFeatureSpec feature,
  ) async {
    final project = widget.controller.project;
    if (project == null) return;
    final result = SecurityByDesignAnalyzer.addFindingRequirement(
      project,
      featureId: feature.id,
      finding: finding,
    );
    if (result == null) return;
    await widget.controller.updateProject(result.project);
    if (mounted) {
      _showMessage('${result.code} ajoutée à ${feature.displayLabel}.');
    }
  }

  Future<void> _dismissFinding(SecurityDesignFinding finding) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => _ReasonDialog(
        title: 'Écarter cette faille ?',
        message: finding.title,
        hint: 'Ex. : volume plafonné par le contrat',
        confirmLabel: 'Écarter la faille',
      ),
    );
    if (mounted && reason != null) await _saveFindingDecision(finding, reason);
  }

  Future<void> _saveFindingDecision(
    SecurityDesignFinding finding,
    String reason,
  ) async {
    final project = widget.controller.project;
    if (project == null) return;
    await widget.controller.updateProject(
      SecurityByDesignAnalyzer.dismissFinding(
        project,
        findingId: finding.id,
        reason: reason,
      ),
    );
  }

  Widget _buildControls(
    BuildContext context,
    SpecForgeProject project,
    SecurityByDesignReport report,
  ) {
    final features = SecurityByDesignAnalyzer.editableFeatures(project);
    final target = _targetFeature(features);
    final canEdit =
        SpecForgePrismScope.of(context).canEdit && !widget.controller.isSending;
    final hasMissing = report.countOf(SecurityControlStatus.missing) > 0;
    // Le filtre tombe de lui-même quand son dernier contrôle est traité.
    final filter = _statusFilter != null && report.countOf(_statusFilter!) > 0
        ? _statusFilter
        : null;
    final sections = <(SecurityTheme, List<SecurityControlFinding>)>[
      for (final theme in SecurityTheme.values)
        (
          theme,
          [
            for (final item in report.controls)
              if (item.control.theme == theme) item,
          ],
        ),
    ];
    for (final (theme, items) in sections) {
      _isExpanded(
        _themeId(theme),
        initially: items.any((i) => i.status == SecurityControlStatus.missing),
      );
    }
    final allExpanded =
        SecurityTheme.values.every((t) => _expanded[_themeId(t)] ?? false) &&
        SecurityControl.values.every((c) => _expanded[_controlId(c)] ?? false);

    return ListView(
      key: const ValueKey('security-controls-list'),
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Expanded(
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilterChip(
                    key: const ValueKey('security-filter-all'),
                    showCheckmark: false,
                    selected: filter == null,
                    label: Text('Tous (${report.controls.length})'),
                    onSelected: (_) => _selectFilter(null),
                  ),
                  for (final status in SecurityControlStatus.values)
                    if (report.countOf(status) > 0)
                      FilterChip(
                        key: ValueKey('security-filter-${status.name}'),
                        showCheckmark: false,
                        selected: filter == status,
                        avatar: Icon(
                          _statusIcon(status),
                          size: 16,
                          color: _statusColor(context, status),
                        ),
                        label: Text(
                          '${status.label} (${report.countOf(status)})',
                        ),
                        onSelected: (on) => _selectFilter(on ? status : null),
                      ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            TextButton.icon(
              key: const ValueKey('security-toggle-all'),
              onPressed: () => _setAllExpanded(!allExpanded),
              icon: Icon(
                allExpanded
                    ? Icons.unfold_less_rounded
                    : Icons.unfold_more_rounded,
                size: 18,
              ),
              label: Text(allExpanded ? 'Tout replier' : 'Tout déplier'),
            ),
          ],
        ),
        if (canEdit && hasMissing && target == null)
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: Text('Aucune feature ouverte ne peut recevoir d’exigence.'),
          ),
        if (canEdit && hasMissing && target != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text('Ajouter les exigences dans'),
                DropdownButton<String>(
                  key: const ValueKey('security-target-feature'),
                  value: target.id,
                  underline: const SizedBox.shrink(),
                  items: [
                    for (final feature in features)
                      DropdownMenuItem<String>(
                        value: feature.id,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 320),
                          child: Text(
                            feature.displayLabel,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                  ],
                  onChanged: (id) => setState(() => _targetFeatureId = id),
                ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        for (final (theme, items) in sections)
          if (filter == null || items.any((i) => i.status == filter))
            _Accordion(
              key: ValueKey('security-theme-${theme.name}'),
              icon: switch (theme) {
                SecurityTheme.access => Icons.key_rounded,
                SecurityTheme.data => Icons.storage_rounded,
                SecurityTheme.exposure => Icons.public_rounded,
                SecurityTheme.partners => Icons.handshake_outlined,
                SecurityTheme.operations => Icons.monitor_heart_outlined,
              },
              title: theme.label,
              subtitle: theme.question,
              trailing: _PendingSummary(
                count: items
                    .where((i) => i.status == SecurityControlStatus.missing)
                    .length,
                label: 'à préciser',
                doneLabel: 'Rien à préciser',
              ),
              expanded: _expanded[_themeId(theme)]!,
              onToggle: () => _toggle(_themeId(theme)),
              children: [
                for (final item in items)
                  if (filter == null || item.status == filter)
                    _ControlTile(
                      key: ValueKey('security-control-${item.control.name}'),
                      finding: item,
                      expanded: _isExpanded(
                        _controlId(item.control),
                        initially: false,
                      ),
                      onToggle: () => _toggle(_controlId(item.control)),
                      onAdd: canEdit && target != null
                          ? () => _addRequirement(item.control, target)
                          : null,
                      onWaive: canEdit
                          ? () => _waive(item.control, item.waiver)
                          : null,
                      onRemoveWaiver: canEdit
                          ? () => _removeWaiver(item.control)
                          : null,
                      onOpenFeature: widget.onOpenFeatureStage == null
                          ? null
                          : (feature) => unawaited(
                              widget.onOpenFeatureStage!(
                                feature.id,
                                SpecForgeStage.specifications,
                              ),
                            ),
                      onOpenMention: widget.onOpenFeatureStage == null
                          ? null
                          : (mention) => widget.onOpenFeatureStage!(
                              mention.feature.id,
                              mention.isBusinessRule
                                  ? SpecForgeStage.businessRules
                                  : SpecForgeStage.specifications,
                            ),
                    ),
              ],
            ),
      ],
    );
  }

  Widget _buildSensitiveData(
    BuildContext context,
    SecurityByDesignReport report,
  ) {
    if (report.sensitiveAttributes.isEmpty) {
      return const _EmptyMessage(
        'Aucune donnée sensible reconnue dans les objets métier. '
        'La recherche porte sur le nom et le type des attributs.',
      );
    }
    return ListView(
      key: const ValueKey('security-data-list'),
      padding: const EdgeInsets.all(16),
      children: [
        for (final kind in SensitiveDataKind.values)
          if ([
                for (final item in report.sensitiveAttributes)
                  if (item.kind == kind) item,
              ]
              case final items when items.isNotEmpty)
            _Accordion(
              key: ValueKey('security-data-${kind.name}'),
              icon: switch (kind) {
                SensitiveDataKind.credentials => Icons.password_rounded,
                SensitiveDataKind.payment => Icons.credit_card_rounded,
                SensitiveDataKind.special => Icons.health_and_safety_outlined,
                SensitiveDataKind.officialId => Icons.badge_outlined,
                SensitiveDataKind.personal => Icons.person_outline_rounded,
              },
              title: kind.label,
              subtitle: kind.advice,
              trailing: Text('${items.length} attribut(s)'),
              expanded: _isExpanded('data-${kind.name}', initially: true),
              onToggle: () => _toggle('data-${kind.name}'),
              children: [
                for (final item in items)
                  _LinkRow(
                    focusId: _dataFocusId(item),
                    title: '${item.object.name} › ${item.path}',
                    subtitle: item.feature.displayLabel,
                    tooltip: 'Ouvrir les objets métier',
                    onOpen: widget.onOpenFeatureStage == null
                        ? null
                        : () => widget.onOpenFeatureStage!(
                            item.feature.id,
                            SpecForgeStage.businessObjects,
                          ),
                  ),
              ],
            ),
      ],
    );
  }

  Widget _buildEndpoints(BuildContext context, SecurityByDesignReport report) {
    final replayable = report.replayableEndpoints;
    if (report.endpointsToCheckCount == 0) {
      return _EmptyMessage(
        report.endpointCount == 0
            ? 'Aucun point d’entrée REST ou GraphQL dans les domaines impactés '
                  'par ce projet.'
            : 'Rien à vérifier sur les ${report.endpointCount} point(s) '
                  'd’entrée examiné(s).',
      );
    }
    return ListView(
      key: const ValueKey('security-endpoints-list'),
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          '${report.endpointsToCheckCount} point(s) d’entrée à vérifier sur '
          '${report.endpointCount}, dans les domaines impactés par ce projet.',
        ),
        const SizedBox(height: 12),
        for (final issue in EndpointExposureIssue.values)
          if ([
                for (final item in report.exposures)
                  if (item.issue == issue) item,
              ]
              case final items when items.isNotEmpty)
            _Accordion(
              key: ValueKey('security-issue-${issue.name}'),
              icon: switch (issue) {
                EndpointExposureIssue.publicWrite => Icons.lock_open_rounded,
                EndpointExposureIssue.undeclared => Icons.help_outline_rounded,
                EndpointExposureIssue.basicAuth => Icons.password_rounded,
              },
              title: issue.label,
              trailing: Text('${items.length} point(s) d’entrée'),
              expanded: _isExpanded('issue-${issue.name}', initially: true),
              onToggle: () => _toggle('issue-${issue.name}'),
              children: [
                for (final item in items)
                  _LinkRow(
                    focusId: _endpointFocusId(
                      item.domain.id,
                      item.method,
                      item.path,
                    ),
                    title: '${item.method} ${item.path}',
                    subtitle: item.domain.name,
                    tooltip: 'Ouvrir les points d’entrée',
                    onOpen: widget.onOpenEndpoints == null
                        ? null
                        : () => widget.onOpenEndpoints!(item.domain.id),
                  ),
              ],
            ),
        if (replayable.isNotEmpty)
          _Accordion(
            key: const ValueKey('security-issue-replayable'),
            icon: Icons.repeat_rounded,
            title: 'Écritures à l’idempotence non décrite',
            subtitle:
                'Que se passe-t-il si le même appel arrive deux fois ? '
                'Commencez par les opérations critiques : paiement, '
                'remboursement, envoi… PUT et DELETE, idempotents selon HTTP, '
                'n’apparaissent que si la spécification dit le contraire.',
            trailing: Text('${replayable.length} point(s) d’entrée'),
            expanded: _isExpanded('issue-replayable', initially: true),
            onToggle: () => _toggle('issue-replayable'),
            children: [
              for (final item in replayable)
                _LinkRow(
                  focusId: _endpointFocusId(
                    item.domain.id,
                    item.method,
                    item.path,
                  ),
                  title: '${item.method} ${item.path}',
                  subtitle: item.idempotency == EndpointIdempotency.denied
                      ? '${item.domain.name} · ${item.idempotency.label}'
                      : item.domain.name,
                  tooltip: 'Ouvrir les points d’entrée',
                  onOpen: widget.onOpenEndpoints == null
                      ? null
                      : () => widget.onOpenEndpoints!(item.domain.id),
                ),
            ],
          ),
      ],
    );
  }

  Widget _buildPartnerCalls(
    BuildContext context,
    SecurityByDesignReport report,
  ) => ListView(
    key: const ValueKey('security-partners-list'),
    padding: const EdgeInsets.all(16),
    children: [
      Text(
        report.partnerCallCount == 0
            ? 'Aucune écriture vers un partenaire dans les domaines impactés '
                  'par ce projet.'
            : report.uncertainCalls.isEmpty
            ? 'Rien à vérifier sur les ${report.partnerCallCount} écriture(s) '
                  'vers un partenaire.'
            : '${report.uncertainCalls.length} écriture(s) à vérifier sur '
                  '${report.partnerCallCount}, vers une application externe ou '
                  'une cible non précisée. Commencez par celles qui consomment '
                  'un stock ou engagent de l’argent.',
      ),
      const SizedBox(height: 12),
      for (final issue in OutboundTimeoutIssue.values)
        if ([
              for (final item in report.uncertainCalls)
                if (item.issue == issue) item,
            ]
            case final items when items.isNotEmpty)
          _Accordion(
            key: ValueKey('security-timeout-${issue.name}'),
            icon: switch (issue) {
              OutboundTimeoutIssue.blindRetry => Icons.replay_rounded,
              OutboundTimeoutIssue.noTimeout => Icons.hourglass_empty_rounded,
              OutboundTimeoutIssue.undecided => Icons.help_outline_rounded,
            },
            title: issue.label,
            subtitle: issue.risk,
            trailing: Text('${items.length} appel(s)'),
            expanded: _isExpanded('timeout-${issue.name}', initially: true),
            onToggle: () => _toggle('timeout-${issue.name}'),
            children: [
              for (final item in items)
                _LinkRow(
                  focusId: _outboundFocusId(item),
                  title: '${item.method} ${item.path}',
                  subtitle: [
                    '${item.domain.name} → ${_partnerLabel(item)}',
                    if (item.timeoutMs > 0) 'délai ${item.timeoutMs} ms',
                    item.maxRetries == 0
                        ? 'aucune relance'
                        : '${item.maxRetries} relance(s)',
                  ].join(' · '),
                  tooltip: 'Ouvrir les appels sortants',
                  onOpen: widget.onOpenOutboundCalls == null
                      ? null
                      : () => widget.onOpenOutboundCalls!(item.domain.id),
                ),
            ],
          ),
      _Accordion(
        key: const ValueKey('security-timeout-guide'),
        icon: Icons.alt_route_rounded,
        title: 'Faut-il relancer après un timeout ?',
        subtitle:
            'Retenez la première ligne qui s’applique. Dans tous les cas, '
            'enregistrez l’opération et sa référence avant l’appel.',
        trailing: const SizedBox.shrink(),
        expanded: _isExpanded('timeout-guide', initially: true),
        onToggle: () => _toggle('timeout-guide'),
        children: [
          for (final (condition, decision) in _timeoutGuide)
            ListTile(
              dense: true,
              contentPadding: const EdgeInsets.only(left: 46, right: 16),
              title: Text(condition),
              subtitle: Text(decision),
            ),
        ],
      ),
    ],
  );
}

String _partnerLabel(UncertainOutboundCall item) =>
    item.partnerName.isEmpty ? 'cible non précisée' : item.partnerName;

/// Conduite à tenir après un timeout, de la plus simple à la plus prudente.
const List<(String, String)> _timeoutGuide = [
  (
    'L’appel ne fait que lire',
    'Relancer, avec un nombre d’essais limité et espacé.',
  ),
  (
    'Le partenaire garantit l’idempotence',
    'Relancer avec la même clé à chaque essai, tant qu’elle est valable.',
  ),
  (
    'Le partenaire permet de consulter le statut',
    'Consulter d’abord, avec notre référence. « Introuvable » peut vouloir '
        'dire « encore en cours » : attendre avant de relancer.',
  ),
  (
    'L’effet peut être réservé, puis confirmé ou annulé',
    'Réserver avec une expiration, puis confirmer. Une réservation perdue se '
        'libère seule.',
  ),
  (
    'Rien de tout cela',
    'Ne pas relancer automatiquement. Passer l’opération « à confirmer », '
        'rapprocher avec le partenaire, puis traiter à la main.',
  ),
];

IconData _statusIcon(SecurityControlStatus status) => switch (status) {
  SecurityControlStatus.missing => Icons.help_outline_rounded,
  SecurityControlStatus.mentioned => Icons.description_outlined,
  SecurityControlStatus.waived => Icons.block_rounded,
  SecurityControlStatus.notApplicable => Icons.remove_circle_outline_rounded,
};

/// L'ambre signale une décision attendue, comme ailleurs dans l'application.
/// « Mentionné » n'est pas vert : une mention ne prouve pas la conformité.
Color _statusColor(BuildContext context, SecurityControlStatus status) {
  final colors = Theme.of(context).colorScheme;
  return switch (status) {
    SecurityControlStatus.missing =>
      colors.brightness == Brightness.dark
          ? Colors.amber.shade300
          : const Color(0xFF9A5B00),
    SecurityControlStatus.mentioned => colors.primary,
    SecurityControlStatus.waived => colors.onSurfaceVariant,
    SecurityControlStatus.notApplicable => colors.outlineVariant,
  };
}

/// Répartition des contrôles par état ; les filtres en donnent les chiffres.
class _StatusBar extends StatelessWidget {
  const _StatusBar({required this.report});

  final SecurityByDesignReport report;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      height: 6,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final status in SecurityControlStatus.values.where(
            (s) => report.countOf(s) > 0,
          ))
            Expanded(
              flex: report.countOf(status),
              child: Tooltip(
                message: '${status.label} : ${report.countOf(status)}',
                child: ColoredBox(color: _statusColor(context, status)),
              ),
            ),
        ],
      ),
    ),
  );
}

/// État d'un thème, lisible sans le déplier.
class _PendingSummary extends StatelessWidget {
  const _PendingSummary({
    required this.count,
    required this.label,
    required this.doneLabel,
  });

  final int count;
  final String label;
  final String doneLabel;

  @override
  Widget build(BuildContext context) {
    return Text(
      count == 0 ? doneLabel : '$count $label',
      style: Theme.of(context).textTheme.labelMedium?.copyWith(
        color: count == 0
            ? Theme.of(context).colorScheme.onSurfaceVariant
            : _statusColor(context, SecurityControlStatus.missing),
        fontWeight: count == 0 ? null : FontWeight.w700,
      ),
    );
  }
}

/// Ligne cliquable qui déplie son contenu.
class _ExpandHeader extends StatelessWidget {
  const _ExpandHeader({
    required this.expanded,
    required this.onToggle,
    required this.leading,
    required this.title,
    required this.trailing,
    this.focusId,
    this.titleStyle,
    this.subtitle,
  });

  final bool expanded;
  final VoidCallback onToggle;
  final Widget leading;
  final String title;
  final TextStyle? titleStyle;
  final String? subtitle;
  final Widget trailing;
  final String? focusId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      expanded: expanded,
      child: InkWell(
        onTap: onToggle,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              leading,
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: titleStyle),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              trailing,
              if (focusId case final id?) ...[
                const SizedBox(width: 8),
                SpecChatFocusToggle(itemId: id),
              ],
              const SizedBox(width: 8),
              AnimatedRotation(
                turns: expanded ? 0.5 : 0,
                duration: const Duration(milliseconds: 160),
                child: Icon(
                  Icons.expand_more_rounded,
                  size: 20,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Groupe repliable dont les lignes sont séparées par un filet.
class _Accordion extends StatelessWidget {
  const _Accordion({
    required this.icon,
    required this.title,
    required this.trailing,
    required this.expanded,
    required this.onToggle,
    required this.children,
    this.subtitle,
    super.key,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget trailing;
  final bool expanded;
  final VoidCallback onToggle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: SpecForgeGlass.fill(colors),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: SpecForgeGlass.borderRadius,
          side: BorderSide(color: SpecForgeGlass.border(colors)),
        ),
        child: AnimatedSize(
          duration: const Duration(milliseconds: 160),
          alignment: Alignment.topCenter,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ColoredBox(
                color: SpecForgeGlass.fill(colors),
                child: Material(
                  type: MaterialType.transparency,
                  child: _ExpandHeader(
                    expanded: expanded,
                    onToggle: onToggle,
                    leading: Icon(icon, size: 20, color: colors.primary),
                    title: title,
                    titleStyle: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                    subtitle: subtitle,
                    trailing: trailing,
                  ),
                ),
              ),
              if (expanded)
                for (final child in children) ...[
                  Divider(height: 1, color: colors.outlineVariant),
                  child,
                ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Élément relevé, avec un accès à sa source.
class _LinkRow extends StatelessWidget {
  const _LinkRow({
    required this.focusId,
    required this.title,
    required this.subtitle,
    required this.tooltip,
    required this.onOpen,
  });

  final String focusId;
  final String title;
  final String subtitle;
  final String tooltip;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) => ListTile(
    dense: true,
    contentPadding: const EdgeInsets.only(left: 46, right: 8),
    title: Text(title),
    subtitle: Text(subtitle),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SpecChatFocusToggle(itemId: focusId),
        if (onOpen != null)
          IconButton(
            tooltip: tooltip,
            icon: const Icon(Icons.open_in_new_rounded, size: 17),
            onPressed: onOpen,
          ),
      ],
    ),
  );
}

class _ControlTile extends StatelessWidget {
  const _ControlTile({
    required this.finding,
    required this.expanded,
    required this.onToggle,
    required this.onAdd,
    required this.onWaive,
    required this.onRemoveWaiver,
    required this.onOpenMention,
    required this.onOpenFeature,
    super.key,
  });

  final SecurityControlFinding finding;
  final bool expanded;
  final VoidCallback onToggle;
  final VoidCallback? onAdd;
  final VoidCallback? onWaive;
  final VoidCallback? onRemoveWaiver;
  final ValueChanged<SecurityMention>? onOpenMention;
  final ValueChanged<SpecFeatureSpec>? onOpenFeature;

  Widget _mentionChips(List<SecurityMention> mentions) => Wrap(
    spacing: 6,
    runSpacing: 6,
    children: [
      for (final mention in mentions)
        ActionChip(
          tooltip: mention.feature.displayLabel,
          label: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 340),
            child: Text(
              '${mention.code} · ${mention.title}',
              overflow: TextOverflow.ellipsis,
            ),
          ),
          onPressed: onOpenMention == null
              ? null
              : () => onOpenMention!(mention),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final control = finding.control;
    final isMissing = finding.status == SecurityControlStatus.missing;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: colors.onSurfaceVariant,
    );
    final statusColor = _statusColor(context, finding.status);
    final header = _ExpandHeader(
      expanded: expanded,
      onToggle: onToggle,
      focusId: _controlId(control),
      leading: Icon(
        // Même largeur que l'icône du thème, pour aligner les titres.
        _statusIcon(finding.status),
        size: 20,
        color: finding.status == SecurityControlStatus.notApplicable
            ? colors.onSurfaceVariant
            : statusColor,
      ),
      title: control.label,
      titleStyle: theme.textTheme.bodyMedium?.copyWith(
        fontWeight: FontWeight.w600,
      ),
      subtitle: control.question,
      trailing: Text(
        // Une seule feature qui en parle ne couvre pas les autres.
        finding.status == SecurityControlStatus.mentioned &&
                finding.uncoveredFeatures.isNotEmpty
            ? '${finding.status.label} · ${finding.coveredCount} feature(s) '
                  'sur ${finding.concernedFeatures.length}'
            : finding.status.label,
        style: theme.textTheme.labelMedium?.copyWith(
          color: isMissing ? statusColor : colors.onSurfaceVariant,
        ),
      ),
    );
    if (!expanded) return header;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        Padding(
          padding: const EdgeInsets.fromLTRB(44, 0, 14, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Menace : ${control.threat}', style: muted),
              if (finding.status == SecurityControlStatus.notApplicable) ...[
                const SizedBox(height: 6),
                Text(
                  'Aucune donnée de ce type reconnue dans les objets métier.',
                  style: muted,
                ),
              ],
              if (finding.mentions.isNotEmpty) ...[
                const SizedBox(height: 8),
                _mentionChips(finding.mentions),
              ],
              if (finding.negatedMentions.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  'Cité seulement pour l’exclure, non compté',
                  style: theme.textTheme.labelMedium,
                ),
                const SizedBox(height: 4),
                _mentionChips(finding.negatedMentions),
              ],
              if (finding.status == SecurityControlStatus.mentioned &&
                  finding.uncoveredFeatures.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  'Sans mention dans ${finding.uncoveredFeatures.length} '
                  'feature(s)',
                  style: theme.textTheme.labelMedium,
                ),
                Text(
                  'À vérifier si la règle ne vaut pas pour tout le projet.',
                  style: muted,
                ),
                const SizedBox(height: 4),
                _UncoveredFeatures(
                  key: ValueKey('security-uncovered-${control.name}'),
                  features: finding.uncoveredFeatures,
                  onOpen: onOpenFeature,
                ),
              ],
              if (isMissing) ...[
                const SizedBox(height: 10),
                Text('Exigence proposée', style: theme.textTheme.labelMedium),
                const SizedBox(height: 2),
                Text(control.requirement),
                Text('Cible : ${control.metric}', style: muted),
                if (onAdd != null || onWaive != null) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      if (onAdd != null)
                        FilledButton.tonalIcon(
                          key: ValueKey('security-add-${control.name}'),
                          onPressed: onAdd,
                          icon: const Icon(Icons.add_rounded, size: 16),
                          label: const Text('Ajouter au cahier des charges'),
                        ),
                      if (onWaive != null)
                        TextButton(
                          key: ValueKey('security-waive-${control.name}'),
                          onPressed: onWaive,
                          child: const Text('Écarter…'),
                        ),
                    ],
                  ),
                ],
              ],
              if (finding.waiver case final waiver?) ...[
                const SizedBox(height: 10),
                Text(
                  'Justification du ${MaterialLocalizations.of(context).formatCompactDate(waiver.decidedAt.toLocal())}',
                  style: theme.textTheme.labelMedium,
                ),
                const SizedBox(height: 2),
                Text(waiver.reason),
                if (onWaive != null && onRemoveWaiver != null)
                  Wrap(
                    spacing: 8,
                    children: [
                      TextButton(
                        key: ValueKey('security-edit-waiver-${control.name}'),
                        onPressed: onWaive,
                        child: const Text('Modifier'),
                      ),
                      TextButton(
                        key: ValueKey('security-remove-waiver-${control.name}'),
                        onPressed: onRemoveWaiver,
                        child: const Text('Annuler la dérogation'),
                      ),
                    ],
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Features sans mention ; les premières seulement si elles sont nombreuses.
class _UncoveredFeatures extends StatefulWidget {
  const _UncoveredFeatures({
    required this.features,
    required this.onOpen,
    super.key,
  });

  final List<SpecFeatureSpec> features;
  final ValueChanged<SpecFeatureSpec>? onOpen;

  @override
  State<_UncoveredFeatures> createState() => _UncoveredFeaturesState();
}

class _UncoveredFeaturesState extends State<_UncoveredFeatures> {
  static const int _previewCount = 6;
  bool _showAll = false;

  @override
  Widget build(BuildContext context) {
    final features = widget.features;
    final isLong = features.length > _previewCount + 1;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final feature
            in isLong && !_showAll ? features.take(_previewCount) : features)
          ActionChip(
            label: Text(feature.displayLabel),
            onPressed: widget.onOpen == null
                ? null
                : () => widget.onOpen!(feature),
          ),
        if (isLong)
          TextButton(
            onPressed: () => setState(() => _showAll = !_showAll),
            child: Text(
              _showAll
                  ? 'Réduire'
                  : 'Afficher les ${features.length - _previewCount} autres',
            ),
          ),
      ],
    );
  }
}

/// Faille relevée par l'IA : scénario, indice, correction et décision.
class _FindingTile extends StatelessWidget {
  const _FindingTile({
    required this.item,
    required this.expanded,
    required this.onToggle,
    required this.target,
    required this.onAdd,
    required this.onDismiss,
    required this.onReopen,
    required this.onOpenFeature,
    super.key,
  });

  final SecurityDesignFindingState item;
  final bool expanded;
  final VoidCallback onToggle;

  /// Feature qui recevrait l'exigence.
  final SpecFeatureSpec? target;
  final void Function(SecurityDesignFinding finding, SpecFeatureSpec feature)?
  onAdd;
  final ValueChanged<SecurityDesignFinding>? onDismiss;
  final ValueChanged<SecurityDesignFinding>? onReopen;
  final VoidCallback? onOpenFeature;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final finding = item.finding;
    final pending = _statusColor(context, SecurityControlStatus.missing);
    final header = _ExpandHeader(
      expanded: expanded,
      onToggle: onToggle,
      focusId: _findingId(finding),
      leading: Tooltip(
        message: 'Gravité : ${finding.severity.label}',
        child: Icon(
          !item.isOpen
              ? finding.isDismissed
                    ? Icons.block_rounded
                    : Icons.task_alt_rounded
              : switch (finding.severity) {
                  CoherenceSeverity.error => Icons.error_outline_rounded,
                  CoherenceSeverity.warning => Icons.warning_amber_rounded,
                  CoherenceSeverity.info => Icons.lightbulb_outline_rounded,
                },
          size: 20,
          color: !item.isOpen
              ? colors.onSurfaceVariant
              : switch (finding.severity) {
                  CoherenceSeverity.error => colors.error,
                  CoherenceSeverity.warning => pending,
                  CoherenceSeverity.info => colors.primary,
                },
        ),
      ),
      title: finding.title,
      titleStyle: theme.textTheme.bodyMedium?.copyWith(
        fontWeight: FontWeight.w600,
      ),
      subtitle: item.feature?.displayLabel ?? 'Tout le projet',
      trailing: Text(
        finding.isDismissed
            ? 'Écartée'
            : item.requirementCode.isNotEmpty
            ? item.requirementCode
            : 'À examiner',
        style: theme.textTheme.labelMedium?.copyWith(
          color: item.isOpen ? pending : colors.onSurfaceVariant,
        ),
      ),
    );
    if (!expanded) return header;
    Widget section(String label, String text) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: theme.textTheme.labelMedium),
          const SizedBox(height: 2),
          SelectableText(text),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        Padding(
          padding: const EdgeInsets.fromLTRB(44, 0, 14, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              section('Scénario', finding.scenario),
              section(
                'Indice',
                finding.evidence.isEmpty
                    ? 'Aucun indice cité : à vérifier.'
                    : finding.evidence,
              ),
              if (finding.recommendation.isNotEmpty)
                section(
                  'Exigence proposée',
                  finding.metric.isEmpty
                      ? finding.recommendation
                      : '${finding.recommendation}\nCible : ${finding.metric}',
                ),
              if (finding.isDismissed)
                section('Écartée par l’équipe', finding.dismissReason),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (item.isOpen &&
                      onAdd != null &&
                      finding.recommendation.isNotEmpty)
                    if (target case final target?)
                      FilledButton.tonalIcon(
                        key: ValueKey('security-flaw-add-${finding.id}'),
                        onPressed: () => onAdd!(finding, target),
                        icon: const Icon(Icons.add_rounded, size: 16),
                        label: Text(
                          'Ajouter à ${target.code.isEmpty ? target.name : target.code}',
                        ),
                      ),
                  if (item.isOpen && onDismiss != null)
                    TextButton(
                      key: ValueKey('security-flaw-dismiss-${finding.id}'),
                      onPressed: () => onDismiss!(finding),
                      child: const Text('Écarter…'),
                    ),
                  if (finding.isDismissed && onReopen != null)
                    TextButton(
                      key: ValueKey('security-flaw-reopen-${finding.id}'),
                      onPressed: () => onReopen!(finding),
                      child: const Text('Réexaminer'),
                    ),
                  if (onOpenFeature != null)
                    TextButton(
                      onPressed: onOpenFeature,
                      child: const Text('Voir la feature'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Saisie de la justification ; retourne le texte, ou `null` si annulé.
class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog({
    required this.title,
    required this.message,
    required this.hint,
    required this.confirmLabel,
    this.initialReason = '',
  });

  final String title;
  final String message;
  final String hint;
  final String confirmLabel;
  final String initialReason;

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  late final TextEditingController _reason = TextEditingController(
    text: widget.initialReason,
  );

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: SizedBox(
      width: 460,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.message),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('security-waiver-reason'),
            controller: _reason,
            autofocus: true,
            minLines: 2,
            maxLines: 5,
            decoration: InputDecoration(
              labelText: 'Justification (obligatoire)',
              hintText: widget.hint,
              border: const OutlineInputBorder(),
            ),
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Annuler'),
      ),
      FilledButton(
        key: const ValueKey('security-waiver-save'),
        onPressed: _reason.text.trim().isEmpty
            ? null
            : () => Navigator.pop(context, _reason.text.trim()),
        child: Text(widget.confirmLabel),
      ),
    ],
  );
}

class _EmptyMessage extends StatelessWidget {
  const _EmptyMessage(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text(text, textAlign: TextAlign.center),
    ),
  );
}
