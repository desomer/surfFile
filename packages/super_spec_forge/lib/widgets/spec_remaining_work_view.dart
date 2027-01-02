/// Vue « Reste à faire » des spécifications : décider, compléter, nettoyer
/// ([SpecRemainingWorkView]).
library;

import 'package:material_ui/material_ui.dart';

import '../models/project_audit_spec.dart';
import '../models/spec_coherence_issue.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_initiative.dart';
import '../models/spec_remaining_work.dart';
import '../models/spec_screens_scope.dart';
import 'spec_forge_glass.dart';
import 'workflow_page_widgets.dart';

enum _WorkTab { decide, complete, clean }

/// Avancement d'une feature, du plus urgent au plus abouti.
enum _FeatureState {
  toDecide('À décider', Icons.help_outline_rounded),
  toComplete('À compléter', Icons.edit_note_rounded),
  ready('Prête', Icons.check_circle_rounded);

  const _FeatureState(this.label, this.icon);

  final String label;
  final IconData icon;

  Color color(BuildContext context) => switch (this) {
    toDecide => workflowPendingColor(context),
    toComplete => Theme.of(context).colorScheme.tertiary,
    ready => Theme.of(context).colorScheme.primary,
  };

  String count(int value) => switch (this) {
    toDecide => '$value à décider',
    toComplete => '$value à compléter',
    ready => _plural(value, 'prête', 'prêtes'),
  };
}

/// Reste à faire d'une feature.
typedef _FeatureWork = ({
  SpecFeatureSpec feature,
  int questions,
  int impacts,
  int toComplete,
  _FeatureState state,
});

String _plural(int count, String one, String many) =>
    count <= 1 ? '$count $one' : '$count $many';

bool _isError(ProjectAuditFinding finding) =>
    finding.severity == CoherenceSeverity.error;

/// État de la page. Il vit hors d'elle : on peut aller corriger un constat et
/// retrouver sa place.
class SpecRemainingWorkDraft {
  /// Crée l'état initial, limité à [featureId] ou à tout le projet.
  SpecRemainingWorkDraft({this.featureId});

  /// Feature affichée, ou `null` pour tout le projet.
  String? featureId;

  /// Vrai entre l'ouverture d'un constat et le retour sur la page.
  bool isFixing = false;

  _WorkTab? _tab;
  bool _onlyErrors = false;
  final Map<String, bool> _expandedGroups = {};
}

/// Page présentant [work] pour tout le projet ou une feature.
class SpecRemainingWorkView extends StatefulWidget {
  /// Crée la vue ; les rappels d'édition sont `null` en lecture seule ou
  /// pendant une réponse de l'IA.
  const SpecRemainingWorkView({
    required this.project,
    required this.work,
    required this.onOpenFinding,
    this.draft,
    this.onAnswer,
    this.onDecideImpact,
    this.onSetScreensScope,
    this.onIgnore,
    super.key,
  });

  /// Projet affiché.
  final SpecForgeProject project;

  /// Reste à faire du projet.
  final SpecRemainingWork work;

  /// État conservé par l'appelant ; à défaut, il disparaît avec la page.
  final SpecRemainingWorkDraft? draft;

  /// Ouvre l'étape où traiter un constat.
  final ValueChanged<ProjectAuditFinding> onOpenFinding;

  /// Enregistre la réponse à une question.
  final void Function(SpecPendingQuestion question, String answer)? onAnswer;

  /// Accepte ou écarte un impact.
  final void Function(SpecPendingImpact impact, {required bool accepted})?
  onDecideImpact;

  /// Déclare si le projet a des écrans à concevoir.
  final ValueChanged<SpecScreensScope>? onSetScreensScope;

  /// Ignore des constats, un par un ou, pour les remarques, par groupe.
  final ValueChanged<List<ProjectAuditFinding>>? onIgnore;

  @override
  State<SpecRemainingWorkView> createState() => _SpecRemainingWorkViewState();
}

class _SpecRemainingWorkViewState extends State<SpecRemainingWorkView> {
  final _answerController = TextEditingController();
  final _scrollController = ScrollController();
  late final _draft = widget.draft ?? SpecRemainingWorkDraft();
  String? _openQuestionKey;

  @override
  void initState() {
    super.initState();
    _dropMissingFeature();
  }

  @override
  void didUpdateWidget(SpecRemainingWorkView oldWidget) {
    super.didUpdateWidget(oldWidget);
    _dropMissingFeature();
  }

  void _dropMissingFeature() {
    final id = _draft.featureId;
    if (id == null) return;
    // Une feature close entre-temps n'est plus proposée dans la portée.
    final isOpen = SpecPendingDecisions.activeFeaturesOf(widget.project)
        .any((feature) => feature.id == id);
    if (!isOpen) _draft.featureId = null;
  }

  @override
  void dispose() {
    _answerController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  List<SpecWorkGroup> _scoped(List<SpecWorkGroup> groups) {
    final id = _draft.featureId;
    if (id == null) return groups;
    return groups
        .map((group) => group.forFeature(id))
        .nonNulls
        .toList(growable: false);
  }

  void _openQuestion(String? key) => setState(() {
    _openQuestionKey = key;
    _answerController.clear();
  });

  void _goTo(_WorkTab tab) => setState(() => _draft._tab = tab);

  void _showFeature(String? featureId) {
    setState(() => _draft.featureId = featureId);
    if (_scrollController.hasClients) _scrollController.jumpTo(0);
  }

  List<_FeatureWork> _featureWorks() {
    final complete = <String, int>{};
    for (final group in widget.work.toComplete) {
      for (final finding in group.findings) {
        complete[finding.featureId] = (complete[finding.featureId] ?? 0) + 1;
      }
    }
    return [
      for (final feature in SpecPendingDecisions.activeFeaturesOf(
        widget.project,
      ))
        () {
          final decisions = widget.work.decisions.forFeature(feature.id);
          final questions = decisions.whereType<SpecPendingQuestion>().length;
          final toComplete = complete[feature.id] ?? 0;
          return (
            feature: feature,
            questions: questions,
            impacts: decisions.length - questions,
            toComplete: toComplete,
            state: decisions.isNotEmpty
                ? _FeatureState.toDecide
                : toComplete > 0
                ? _FeatureState.toComplete
                : _FeatureState.ready,
          );
        }(),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final work = widget.work;
    final id = _draft.featureId;
    final decisions = id == null
        ? work.decisions.all
        : work.decisions.forFeature(id);
    final questions = decisions.whereType<SpecPendingQuestion>().toList();
    final impacts = decisions.whereType<SpecPendingImpact>().toList();
    final toComplete = _scoped(work.toComplete);
    final remarks = _scoped(work.remarks);
    final completeCount = SpecRemainingWork.countOf(toComplete);
    final remarksCount = SpecRemainingWork.countOf(remarks);
    final errorCount = toComplete.fold(
      0,
      (total, group) => total + group.findings.where(_isError).length,
    );
    final features = _featureWorks();

    // La page s'ouvre sur la première étape où il reste à faire, puis n'en
    // change plus d'elle-même.
    final tab = _draft._tab ??= decisions.isNotEmpty
        ? _WorkTab.decide
        : completeCount > 0
        ? _WorkTab.complete
        : remarksCount > 0
        ? _WorkTab.clean
        : _WorkTab.decide;

    Widget stepTab(
      _WorkTab value,
      String label,
      int count,
      String detail, {
      bool needsAttention = false,
    }) => Expanded(
      child: WorkflowStepTab(
        key: ValueKey('remaining-work-tab-${value.name}'),
        number: value.index + 1,
        label: label,
        detail: count == 0 ? 'Réglé' : detail,
        isCurrent: value == tab,
        isDone: count == 0,
        needsAttention: count > 0 && needsAttention,
        onTap: () => _goTo(value),
      ),
    );

    return CustomScrollView(
      key: const ValueKey('remaining-work-view'),
      controller: _scrollController,
      slivers: [
        workflowPage(
          SliverToBoxAdapter(
            child: _buildHeader(
              context,
              features,
              decisionCount: decisions.length,
              completeCount: completeCount,
              remarksCount: remarksCount,
            ),
          ),
          top: 24,
        ),
        workflowPage(
          SliverToBoxAdapter(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                stepTab(
                  _WorkTab.decide,
                  'Décider',
                  decisions.length,
                  [
                    if (questions.isNotEmpty)
                      _plural(questions.length, 'question', 'questions'),
                    if (impacts.isNotEmpty)
                      _plural(impacts.length, 'impact fort', 'impacts forts'),
                  ].join(', '),
                  needsAttention: true,
                ),
                stepTab(
                  _WorkTab.complete,
                  'Compléter',
                  completeCount,
                  [
                    _plural(completeCount, 'constat', 'constats'),
                    if (errorCount > 0)
                      'dont ${_plural(errorCount, 'erreur', 'erreurs')}',
                  ].join(', '),
                  needsAttention: errorCount > 0,
                ),
                stepTab(
                  _WorkTab.clean,
                  'Nettoyer',
                  remarksCount,
                  _plural(remarksCount, 'remarque', 'remarques'),
                ),
              ],
            ),
          ),
          top: 20,
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 20)),
        for (final sliver in switch (tab) {
          _WorkTab.decide => _buildDecisions(
            context,
            questions,
            impacts,
            hasMore: completeCount > 0,
          ),
          _WorkTab.complete => _buildFindings(
            context,
            toComplete,
            errorCount: errorCount,
            hasMore: remarksCount > 0,
          ),
          _WorkTab.clean => _buildFindings(context, remarks, isRemarks: true),
        })
          workflowPage(sliver),
        if (features.isNotEmpty)
          workflowPage(_buildFeatures(context, features), top: 12),
        const SliverToBoxAdapter(child: SizedBox(height: 16)),
      ],
    );
  }

  // --- En-tête ---------------------------------------------------------------

  Widget _buildHeader(
    BuildContext context,
    List<_FeatureWork> features, {
    required int decisionCount,
    required int completeCount,
    required int remarksCount,
  }) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 24,
          runSpacing: 12,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Reste à faire',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  decisionCount > 0
                      ? _plural(
                          decisionCount,
                          'décision à prendre en premier',
                          'décisions à prendre en premier',
                        )
                      : completeCount > 0
                      ? _plural(
                          completeCount,
                          'constat à traiter',
                          'constats à traiter',
                        )
                      : remarksCount > 0
                      ? 'Il ne reste que des remarques sans urgence'
                      : 'Tout est réglé',
                  key: const ValueKey('remaining-work-title'),
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            _buildScopeMenu(),
          ],
        ),
        const SizedBox(height: 16),
        if (features.isNotEmpty) _buildProgress(context, features),
        ..._buildScreensScope(context),
      ],
    );
  }

  Widget _buildScopeMenu() => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 380),
    child: DropdownButtonFormField<String?>(
      key: ValueKey('remaining-work-scope-${_draft.featureId ?? 'all'}'),
      initialValue: _draft.featureId,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'Portée',
        border: OutlineInputBorder(),
        isDense: true,
      ),
      items: [
        const DropdownMenuItem<String?>(child: Text('Tout le projet')),
        for (final feature in SpecPendingDecisions.activeFeaturesOf(
          widget.project,
        ))
          DropdownMenuItem<String?>(
            value: feature.id,
            child: Text(feature.displayLabel, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: _showFeature,
    ),
  );

  Widget _buildProgress(BuildContext context, List<_FeatureWork> features) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    int countOf(_FeatureState state) =>
        features.where((entry) => entry.state == state).length;
    // De l'acquis vers ce qui reste, comme une jauge.
    final present = [
      for (final state in _FeatureState.values.reversed)
        if (countOf(state) case final count when count > 0) (state, count),
    ];
    return DecoratedBox(
      key: const ValueKey('remaining-work-progress'),
      decoration: BoxDecoration(
        color: SpecForgeGlass.fill(colors),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Projet : ${_plural(countOf(_FeatureState.ready), 'feature prête', 'features prêtes')} '
              'sur ${features.length}',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            WorkflowShareBar([
              for (final (state, count) in present)
                (state.color(context), count),
            ]),
            const SizedBox(height: 8),
            Wrap(
              spacing: 16,
              runSpacing: 4,
              children: [
                for (final (state, count) in present)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 6,
                    children: [
                      Icon(state.icon, size: 16, color: state.color(context)),
                      Text(state.count(count)),
                    ],
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildScreensScope(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final undecided = widget.work.undecidedScreenFindings;
    final excluded = widget.work.excludedScreenFindings.length;
    final declared = widget.project.projectAudit.screensScope;
    final setScope = widget.onSetScreensScope;
    if (undecided.isNotEmpty) {
      final features = undecided.map((f) => f.featureId).toSet().length;
      return [
        const SizedBox(height: 12),
        Container(
          key: const ValueKey('remaining-work-screens-question'),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            border: Border.all(color: workflowPendingColor(context)),
            borderRadius: BorderRadius.circular(10),
          ),
          child: _ActionRow(
            icon: Icons.web_asset_rounded,
            iconColor: workflowPendingColor(context),
            content: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Ce projet a-t-il des écrans à concevoir ?',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '${_plural(features, 'feature ne le précise pas', 'features ne le précisent pas')} : '
                  '${_plural(undecided.length, 'constat en dépend', 'constats en dépendent')}.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            actions: [
              FilledButton.tonal(
                key: const ValueKey('remaining-work-screens-in'),
                onPressed: setScope == null
                    ? null
                    : () => setScope(SpecScreensScope.inScope),
                child: const Text('Oui, à concevoir'),
              ),
              OutlinedButton(
                key: const ValueKey('remaining-work-screens-out'),
                onPressed: setScope == null
                    ? null
                    : () => setScope(SpecScreensScope.outOfScope),
                child: const Text('Non, hors périmètre'),
              ),
            ],
          ),
        ),
      ];
    }
    if (declared == SpecScreensScope.undecided && excluded == 0) {
      return const [];
    }
    return [
      const SizedBox(height: 8),
      Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          Icon(
            Icons.web_asset_rounded,
            size: 18,
            color: colors.onSurfaceVariant,
          ),
          Text(
            excluded > 0
                ? 'Features sans écran : '
                      '${_plural(excluded, 'constat écarté', 'constats écartés')}.'
                : 'Écrans à concevoir : leurs constats sont dans « Compléter ».',
            style: TextStyle(color: colors.onSurfaceVariant),
          ),
          if (declared != SpecScreensScope.undecided)
            TextButton(
              key: const ValueKey('remaining-work-screens-reset'),
              onPressed: setScope == null
                  ? null
                  : () => setScope(SpecScreensScope.undecided),
              child: const Text('Revoir ce choix'),
            ),
        ],
      ),
    ];
  }

  // --- Groupes ---------------------------------------------------------------

  bool _isExpanded(String id, {required bool initially}) =>
      _draft._expandedGroups[id] ?? initially;

  Widget _group({
    required String id,
    required Key headerKey,
    required IconData icon,
    required String title,
    required int itemCount,
    required IndexedWidgetBuilder itemBuilder,
    String summary = '',
    Color? summaryColor,
    Widget? trailing,
    bool initially = true,
  }) {
    final expanded = _isExpanded(id, initially: initially);
    return WorkflowGroup(
      key: ValueKey('remaining-work-sliver-$id'),
      headerKey: headerKey,
      icon: icon,
      title: title,
      summary: summary,
      summaryColor: summaryColor,
      trailing: trailing,
      expanded: expanded,
      onToggle: () => setState(() => _draft._expandedGroups[id] = !expanded),
      itemCount: itemCount,
      itemBuilder: itemBuilder,
    );
  }

  /// Étape réglée, avec la suite s'il en reste une.
  Widget _emptyStep(String text, {_WorkTab? next, String nextLabel = ''}) =>
      SliverToBoxAdapter(
        child: WorkflowNotice(
          icon: Icons.check_circle_outline_rounded,
          text: text,
          action: next == null
              ? null
              : FilledButton.tonal(
                  key: const ValueKey('remaining-work-next'),
                  onPressed: () => _goTo(next),
                  child: Text(nextLabel),
                ),
        ),
      );

  // --- Étape 1 : décider -----------------------------------------------------

  List<Widget> _buildDecisions(
    BuildContext context,
    List<SpecPendingQuestion> questions,
    List<SpecPendingImpact> impacts, {
    required bool hasMore,
  }) {
    if (questions.isEmpty && impacts.isEmpty) {
      return [
        _emptyStep(
          'Aucune décision en attente.',
          next: hasMore ? _WorkTab.complete : null,
          nextLabel: 'Passer à « Compléter »',
        ),
      ];
    }
    return [
      if (questions.isNotEmpty)
        _group(
          id: 'questions',
          headerKey: const ValueKey('remaining-work-group-questions'),
          icon: Icons.help_outline_rounded,
          title: 'Questions ouvertes (${questions.length})',
          summary: '${questions.length} à trancher',
          summaryColor: workflowPendingColor(context),
          itemCount: questions.length,
          itemBuilder: (context, index) =>
              _buildDecision(context, questions[index]),
        ),
      if (impacts.isNotEmpty)
        _group(
          id: 'impacts',
          headerKey: const ValueKey('remaining-work-group-impacts'),
          icon: Icons.hub_outlined,
          title: 'Impacts forts sur le SI (${impacts.length})',
          summary: '${impacts.length} à arbitrer',
          summaryColor: workflowPendingColor(context),
          itemCount: impacts.length,
          itemBuilder: (context, index) =>
              _buildDecision(context, impacts[index]),
        ),
    ];
  }

  String _featuresLabel(SpecPendingDecision decision) {
    final features = decision.featureIds
        .map(widget.project.featureById)
        .nonNulls
        .toList(growable: false);
    if (features.length == 1) return features.single.displayLabel;
    final codes = features
        .take(3)
        .map((f) => f.code.trim().isEmpty ? f.name : f.code.trim())
        .join(', ');
    return features.length > 3
        ? '${features.length} features : $codes…'
        : codes;
  }

  Widget _buildDecision(BuildContext context, SpecPendingDecision decision) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isOpen = _openQuestionKey == decision.key;
    final decide = widget.onDecideImpact;
    return Column(
      key: ValueKey('decision-${decision.key}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ActionRow(
          icon: Icons.help_outline_rounded,
          iconColor: workflowPendingColor(context),
          content: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(decision.title, style: theme.textTheme.bodyLarge),
              if (decision.detail.isNotEmpty)
                Text(
                  decision.detail,
                  maxLines: isOpen ? null : 2,
                  overflow: isOpen ? null : TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              Text(
                _featuresLabel(decision),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
          actions: switch (decision) {
            SpecPendingQuestion() => [
              FilledButton.tonal(
                key: ValueKey('answer-${decision.key}'),
                onPressed: widget.onAnswer == null
                    ? null
                    : () => _openQuestion(isOpen ? null : decision.key),
                child: Text(isOpen ? 'Fermer' : 'Répondre'),
              ),
            ],
            SpecPendingImpact() => [
              FilledButton.tonal(
                key: ValueKey('accept-${decision.key}'),
                onPressed: decide == null
                    ? null
                    : () => decide(decision, accepted: true),
                child: const Text('Accepter'),
              ),
              OutlinedButton(
                key: ValueKey('reject-${decision.key}'),
                onPressed: decide == null
                    ? null
                    : () => decide(decision, accepted: false),
                child: const Text('Écarter'),
              ),
            ],
          },
        ),
        if (isOpen && decision is SpecPendingQuestion)
          _buildAnswerField(decision),
      ],
    );
  }

  Widget _buildAnswerField(SpecPendingQuestion question) {
    final count = question.featureIds.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 12, 0, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const ValueKey('remaining-work-answer'),
            controller: _answerController,
            autofocus: true,
            minLines: 2,
            maxLines: 6,
            decoration: InputDecoration(
              border: const OutlineInputBorder(),
              labelText: 'Votre réponse',
              helperText: count == 1
                  ? null
                  : 'Elle sera enregistrée dans les $count features concernées.',
            ),
          ),
          const SizedBox(height: 8),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: _answerController,
            builder: (context, value, _) {
              final answer = value.text.trim();
              return FilledButton(
                key: const ValueKey('remaining-work-save-answer'),
                onPressed: answer.isEmpty || widget.onAnswer == null
                    ? null
                    : () {
                        widget.onAnswer!(question, answer);
                        _openQuestion(null);
                      },
                child: const Text('Enregistrer la réponse'),
              );
            },
          ),
        ],
      ),
    );
  }

  // --- Étapes 2 et 3 : compléter, nettoyer -----------------------------------

  List<Widget> _buildFindings(
    BuildContext context,
    List<SpecWorkGroup> allGroups, {
    int errorCount = 0,
    bool isRemarks = false,
    bool hasMore = false,
  }) {
    if (allGroups.isEmpty) {
      return [
        _emptyStep(
          isRemarks ? 'Aucune remarque.' : 'Rien à compléter.',
          next: hasMore ? _WorkTab.clean : null,
          nextLabel: 'Passer à « Nettoyer »',
        ),
      ];
    }
    final total = SpecRemainingWork.countOf(allGroups);
    // Le filtre n'a de sens que s'il écarte quelque chose.
    final canFilter = errorCount > 0 && errorCount < total;
    final onlyErrors = canFilter && _draft._onlyErrors;
    final groups = [
      for (final group in allGroups)
        if (!onlyErrors)
          group
        else if (group.findings.where(_isError).toList() case final errors
            when errors.isNotEmpty)
          SpecWorkGroup(label: group.label, findings: errors),
    ];
    String idOf(SpecWorkGroup group) =>
        '${isRemarks ? 'remark' : 'work'}:${group.label}';
    final allExpanded = groups.every(
      (group) => _isExpanded(idOf(group), initially: false),
    );
    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                isRemarks
                    ? '${_plural(total, 'remarque', 'remarques')} sans urgence'
                    : '${_plural(total, 'constat', 'constats')} à traiter',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (canFilter)
                FilterChip(
                  key: const ValueKey('remaining-work-only-errors'),
                  label: Text('Erreurs seulement ($errorCount)'),
                  selected: onlyErrors,
                  onSelected: (value) =>
                      setState(() => _draft._onlyErrors = value),
                ),
              if (groups.length > 1)
                TextButton.icon(
                  key: const ValueKey('remaining-work-toggle-all'),
                  onPressed: () => setState(() {
                    for (final group in groups) {
                      _draft._expandedGroups[idOf(group)] = !allExpanded;
                    }
                  }),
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
        ),
      ),
      for (final group in groups)
        _findingGroup(context, group, id: idOf(group), isRemarks: isRemarks),
    ];
  }

  Widget _findingGroup(
    BuildContext context,
    SpecWorkGroup group, {
    required String id,
    required bool isRemarks,
  }) {
    final errors = group.findings.where(_isError).length;
    return _group(
      id: id,
      headerKey: ValueKey('work-group-${group.label}'),
      icon: switch (group.findings.first.category) {
        ProjectAuditCategory.ux => Icons.web_asset_rounded,
        ProjectAuditCategory.qa => Icons.science_outlined,
        _ => Icons.rule_rounded,
      },
      title: '${group.label} (${group.findings.length})',
      summary: errors > 0 ? _plural(errors, 'erreur', 'erreurs') : '',
      summaryColor: errors > 0 ? Theme.of(context).colorScheme.error : null,
      initially: false,
      trailing: isRemarks
          ? TextButton(
              key: ValueKey('ignore-${group.label}'),
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
              onPressed: widget.onIgnore == null
                  ? null
                  : () => widget.onIgnore!(group.findings),
              child: Text(
                group.findings.length == 1 ? 'Ignorer' : 'Tout ignorer',
              ),
            )
          : null,
      itemCount: group.findings.length,
      itemBuilder: (context, index) =>
          _buildFinding(context, group.findings[index]),
    );
  }

  Widget _buildFinding(BuildContext context, ProjectAuditFinding finding) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: colors.onSurfaceVariant,
    );
    final description = finding.description.trim();
    final suggestion = finding.suggestion.trim();
    return _ActionRow(
      key: ValueKey('finding-${finding.id}'),
      icon: switch (finding.severity) {
        CoherenceSeverity.error => Icons.error_outline_rounded,
        CoherenceSeverity.warning => Icons.warning_amber_rounded,
        CoherenceSeverity.info => Icons.info_outline_rounded,
      },
      iconColor: switch (finding.severity) {
        CoherenceSeverity.error => colors.error,
        CoherenceSeverity.warning => workflowPendingColor(context),
        CoherenceSeverity.info => colors.onSurfaceVariant,
      },
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(finding.title, style: theme.textTheme.bodyLarge),
          if (description.isNotEmpty && description != finding.title.trim())
            Text(
              description,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          if (suggestion.isNotEmpty)
            Text('Piste : $suggestion', style: theme.textTheme.bodyMedium),
          if (finding.featureDisplayLabel.isNotEmpty)
            Text(finding.featureDisplayLabel, style: muted),
        ],
      ),
      actions: [
        if (finding.canJumpToTarget)
          FilledButton.tonal(
            key: ValueKey('open-finding-${finding.id}'),
            onPressed: () => widget.onOpenFinding(finding),
            child: const Text('Ouvrir'),
          ),
        TextButton(
          key: ValueKey('ignore-finding-${finding.id}'),
          onPressed: widget.onIgnore == null
              ? null
              : () => widget.onIgnore!([finding]),
          child: const Text('Ignorer'),
        ),
      ],
    );
  }

  // --- Par feature -----------------------------------------------------------

  Widget _buildFeatures(BuildContext context, List<_FeatureWork> features) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return _group(
      id: 'features',
      headerKey: const ValueKey('remaining-work-group-features'),
      icon: Icons.view_list_rounded,
      title: 'Par feature (${features.length})',
      summary: 'Cliquez pour filtrer la page',
      itemCount: features.length,
      itemBuilder: (context, index) {
        final entry = features[index];
        final id = entry.feature.id;
        final isSelected = id == _draft.featureId;
        final stateColor = entry.state.color(context);
        return Semantics(
          button: true,
          selected: isSelected,
          child: Material(
            color: isSelected ? colors.secondaryContainer : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
            child: InkWell(
              key: ValueKey('remaining-feature-$id'),
              borderRadius: BorderRadius.circular(6),
              onTap: () => _showFeature(isSelected ? null : id),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  spacing: 12,
                  children: [
                    Icon(entry.state.icon, size: 20, color: stateColor),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            entry.feature.displayLabel,
                            style: theme.textTheme.bodyLarge,
                          ),
                          if (entry.state != _FeatureState.ready)
                            Text(
                              [
                                if (entry.questions > 0)
                                  _plural(
                                    entry.questions,
                                    'question',
                                    'questions',
                                  ),
                                if (entry.impacts > 0)
                                  _plural(
                                    entry.impacts,
                                    'impact fort',
                                    'impacts forts',
                                  ),
                                if (entry.toComplete > 0)
                                  '${entry.toComplete} à compléter',
                              ].join(' · '),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    ),
                    Text(
                      entry.state.label,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: stateColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Icon(
                      isSelected
                          ? Icons.filter_alt_off_outlined
                          : Icons.filter_alt_outlined,
                      size: 18,
                      color: colors.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Ligne avec ses actions à droite, ou dessous lorsque la place manque.
class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.icon,
    required this.iconColor,
    required this.content,
    required this.actions,
    super.key,
  });

  final IconData icon;
  final Color iconColor;
  final Widget content;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final marked = Row(
      spacing: 12,
      children: [
        Icon(icon, size: 20, color: iconColor),
        Expanded(child: content),
      ],
    );
    final buttons = Wrap(spacing: 8, runSpacing: 8, children: actions);
    return LayoutBuilder(
      builder: (context, constraints) => constraints.maxWidth < 720
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                marked,
                Padding(
                  padding: const EdgeInsets.only(left: 32),
                  child: buttons,
                ),
              ],
            )
          : Row(
              spacing: 16,
              children: [
                Expanded(child: marked),
                buttons,
              ],
            ),
    );
  }
}
