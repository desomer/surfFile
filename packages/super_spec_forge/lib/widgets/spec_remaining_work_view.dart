/// Vue « Reste à faire » des spécifications : décider, compléter, nettoyer
/// ([SpecRemainingWorkView]).
library;

import 'package:material_ui/material_ui.dart';

import '../models/project_audit_spec.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_initiative.dart';
import '../models/spec_remaining_work.dart';
import '../models/spec_screens_scope.dart';

enum _WorkTab { decide, complete, clean }

String _plural(int count, String one, String many) =>
    count == 1 ? '1 $one' : '$count $many';

/// Page présentant [work] pour tout le projet ou une feature.
class SpecRemainingWorkView extends StatefulWidget {
  /// Crée la vue ; les rappels d'édition sont `null` en lecture seule ou
  /// pendant une réponse de l'IA.
  const SpecRemainingWorkView({
    required this.project,
    required this.work,
    required this.onOpenFinding,
    this.initialFeatureId,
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

  /// Feature filtrée à l'ouverture, ou `null` pour tout le projet.
  final String? initialFeatureId;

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
  final _expandedGroups = <String>{};
  _WorkTab _tab = _WorkTab.decide;
  late String? _featureId = widget.initialFeatureId;
  String? _openQuestionKey;

  /// Nombre de constats détaillés d'un groupe avant « Tout afficher ».
  static const int _previewCount = 20;
  final _fullGroups = <String>{};

  @override
  void didUpdateWidget(SpecRemainingWorkView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final id = _featureId;
    if (id != null && widget.project.featureById(id) == null) {
      _featureId = null;
    }
  }

  @override
  void dispose() {
    _answerController.dispose();
    super.dispose();
  }

  List<SpecWorkGroup> _scoped(List<SpecWorkGroup> groups) {
    final id = _featureId;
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final work = widget.work;
    final id = _featureId;
    final decisions = id == null
        ? work.decisions.all
        : work.decisions.forFeature(id);
    final toComplete = _scoped(work.toComplete);
    final remarks = _scoped(work.remarks);
    final completeCount = SpecRemainingWork.countOf(toComplete);
    final questions = decisions.whereType<SpecPendingQuestion>().length;
    final impacts = decisions.length - questions;

    return SizedBox.expand(
      child: SingleChildScrollView(
        key: const ValueKey('remaining-work-view'),
        padding: const EdgeInsets.all(28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 24,
              runSpacing: 16,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      decisions.isNotEmpty
                          ? _plural(
                              decisions.length,
                              'décision à prendre',
                              'décisions à prendre',
                            )
                          : completeCount > 0
                          ? _plural(
                              completeCount,
                              'élément à compléter',
                              'éléments à compléter',
                            )
                          : 'Rien ne reste à faire',
                      key: const ValueKey('remaining-work-title'),
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      decisions.isNotEmpty
                          ? 'À prendre en premier : elles peuvent changer la suite.'
                          : 'Aucune décision en attente.',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                _buildScopeMenu(),
              ],
            ),
            const SizedBox(height: 20),
            ..._buildScreensScope(theme),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _tabTile(
                  _WorkTab.decide,
                  'Décider',
                  decisions.length,
                  '${_plural(questions, 'question', 'questions')}, '
                      '${_plural(impacts, 'impact fort', 'impacts forts')}',
                ),
                _tabTile(
                  _WorkTab.complete,
                  'Compléter',
                  completeCount,
                  'Règles, tests et écarts',
                ),
                _tabTile(
                  _WorkTab.clean,
                  'Nettoyer',
                  SpecRemainingWork.countOf(remarks),
                  'Remarques sans urgence',
                ),
              ],
            ),
            const SizedBox(height: 16),
            ...switch (_tab) {
              _WorkTab.decide => _buildDecisions(theme, decisions),
              _WorkTab.complete => _buildGroups(theme, toComplete),
              _WorkTab.clean => _buildGroups(theme, remarks, canIgnore: true),
            },
            const SizedBox(height: 28),
            _FeatureTable(
              project: widget.project,
              work: work,
              selectedId: id,
              onSelected: (featureId) => setState(
                () => _featureId = featureId == id ? null : featureId,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildScopeMenu() => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 380),
    child: DropdownButtonFormField<String?>(
      key: ValueKey('remaining-work-scope-${_featureId ?? 'all'}'),
      initialValue: _featureId,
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
      onChanged: (value) => setState(() => _featureId = value),
    ),
  );

  List<Widget> _buildScreensScope(ThemeData theme) {
    final colors = theme.colorScheme;
    final undecided = widget.work.undecidedScreenFindings;
    final excluded = widget.work.excludedScreenFindings.length;
    final declared = widget.project.projectAudit.screensScope;
    final setScope = widget.onSetScreensScope;
    if (undecided.isNotEmpty) {
      final count = undecided.length;
      final features = undecided.map((f) => f.featureId).toSet().length;
      return <Widget>[
        Material(
          key: const ValueKey('remaining-work-screens-question'),
          color: colors.secondaryContainer,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 20,
              runSpacing: 12,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Ce projet a-t-il des écrans à concevoir ?',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: colors.onSecondaryContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '${_plural(features, 'feature ne le précise pas', 'features ne le précisent pas')} : '
                      '${_plural(count, 'constat en dépend', 'constats en dépendent')}.',
                      style: TextStyle(color: colors.onSecondaryContainer),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton(
                      key: const ValueKey('remaining-work-screens-out'),
                      onPressed: setScope == null
                          ? null
                          : () => setScope(SpecScreensScope.outOfScope),
                      child: const Text('Non, hors périmètre'),
                    ),
                    OutlinedButton(
                      key: const ValueKey('remaining-work-screens-in'),
                      onPressed: setScope == null
                          ? null
                          : () => setScope(SpecScreensScope.inScope),
                      child: const Text('Oui, à concevoir'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
      ];
    }
    if (declared == SpecScreensScope.undecided && excluded == 0) {
      return const <Widget>[];
    }
    return <Widget>[
      Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            excluded > 0
                ? 'Features sans écran : '
                      '${_plural(excluded, 'constat écarté', 'constats écartés')}.'
                : 'Écrans à concevoir : leurs constats sont dans « Compléter ».',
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
      const SizedBox(height: 12),
    ];
  }

  Widget _tabTile(_WorkTab tab, String label, int count, String note) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final selected = tab == _tab;
    final foreground = selected ? colors.onPrimary : colors.onSurface;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? colors.primary : colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          key: ValueKey('remaining-work-tab-${tab.name}'),
          borderRadius: BorderRadius.circular(12),
          onTap: () => setState(() => _tab = tab),
          child: SizedBox(
            width: 250,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: DefaultTextStyle.merge(
                style: TextStyle(color: foreground),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            label,
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: foreground,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Text(
                          '$count',
                          style: theme.textTheme.headlineSmall?.copyWith(
                            color: foreground,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    Text(note),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _featuresLabel(SpecPendingDecision decision) {
    final features = decision.featureIds
        .map(widget.project.featureById)
        .nonNulls
        .toList(growable: false);
    if (features.length > 3) return '${features.length} features';
    return features
        .map((f) => f.code.trim().isEmpty ? f.name : f.code.trim())
        .join(', ');
  }

  List<Widget> _buildDecisions(
    ThemeData theme,
    List<SpecPendingDecision> decisions,
  ) {
    if (decisions.isEmpty) {
      return const <Widget>[
        Text('Aucune décision en attente. Passez à « Compléter ».'),
      ];
    }
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return <Widget>[
      for (final decision in decisions)
        Container(
          key: ValueKey('decision-${decision.key}'),
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(color: theme.colorScheme.outlineVariant),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          decision.title,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          '${switch (decision) {
                            SpecPendingQuestion() => 'Question',
                            SpecPendingImpact() => 'Impact fort',
                          }} · ${_featuresLabel(decision)}',
                          style: muted,
                        ),
                        if (decision.detail.isNotEmpty)
                          Text(
                            decision.detail,
                            maxLines: _openQuestionKey == decision.key
                                ? null
                                : 2,
                            overflow: _openQuestionKey == decision.key
                                ? null
                                : TextOverflow.ellipsis,
                            style: muted,
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  ..._decisionActions(decision),
                ],
              ),
              if (decision is SpecPendingQuestion &&
                  _openQuestionKey == decision.key)
                _buildAnswerField(decision),
            ],
          ),
        ),
    ];
  }

  List<Widget> _decisionActions(SpecPendingDecision decision) {
    switch (decision) {
      case SpecPendingQuestion():
        final isOpen = _openQuestionKey == decision.key;
        return <Widget>[
          FilledButton.tonal(
            key: ValueKey('answer-${decision.key}'),
            onPressed: widget.onAnswer == null
                ? null
                : () => _openQuestion(isOpen ? null : decision.key),
            child: Text(isOpen ? 'Fermer' : 'Répondre'),
          ),
        ];
      case SpecPendingImpact():
        final decide = widget.onDecideImpact;
        return <Widget>[
          FilledButton.tonal(
            key: ValueKey('accept-${decision.key}'),
            onPressed: decide == null
                ? null
                : () => decide(decision, accepted: true),
            child: const Text('Accepter'),
          ),
          const SizedBox(width: 8),
          OutlinedButton(
            key: ValueKey('reject-${decision.key}'),
            onPressed: decide == null
                ? null
                : () => decide(decision, accepted: false),
            child: const Text('Écarter'),
          ),
        ];
    }
  }

  Widget _buildAnswerField(SpecPendingQuestion question) {
    final count = question.featureIds.length;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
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

  List<Widget> _buildGroups(
    ThemeData theme,
    List<SpecWorkGroup> groups, {
    bool canIgnore = false,
  }) {
    if (groups.isEmpty) {
      return <Widget>[
        Text(canIgnore ? 'Aucune remarque.' : 'Rien à compléter.'),
      ];
    }
    return <Widget>[
      for (final group in groups) ...[
        ListTile(
          key: ValueKey('work-group-${group.label}'),
          contentPadding: const EdgeInsets.symmetric(horizontal: 8),
          leading: Icon(
            _expandedGroups.contains(group.label)
                ? Icons.expand_less_rounded
                : Icons.expand_more_rounded,
          ),
          title: Text(
            group.label,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${group.findings.length}',
                style: theme.textTheme.titleMedium,
              ),
              if (canIgnore) ...[
                const SizedBox(width: 12),
                OutlinedButton(
                  key: ValueKey('ignore-${group.label}'),
                  onPressed: widget.onIgnore == null
                      ? null
                      : () => widget.onIgnore!(group.findings),
                  child: const Text('Ignorer'),
                ),
              ],
            ],
          ),
          onTap: () => setState(() {
            if (!_expandedGroups.remove(group.label)) {
              _expandedGroups.add(group.label);
            }
          }),
        ),
        if (_expandedGroups.contains(group.label)) ..._buildFindings(group),
        const Divider(height: 1),
      ],
    ];
  }

  List<Widget> _buildFindings(SpecWorkGroup group) {
    final showAll = _fullGroups.contains(group.label);
    final findings = showAll
        ? group.findings
        : group.findings.take(_previewCount);
    return <Widget>[
      for (final finding in findings)
        ListTile(
          key: ValueKey('finding-${finding.id}'),
          dense: true,
          contentPadding: const EdgeInsets.only(left: 56, right: 8),
          title: Text(finding.title),
          subtitle: finding.featureDisplayLabel.isEmpty
              ? null
              : Text(finding.featureDisplayLabel),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextButton(
                key: ValueKey('ignore-finding-${finding.id}'),
                onPressed: widget.onIgnore == null
                    ? null
                    : () => widget.onIgnore!([finding]),
                child: const Text('Ignorer'),
              ),
              const SizedBox(width: 8),
              // Largeur réservée : les boutons restent alignés.
              SizedBox(
                width: 18,
                child: finding.canJumpToTarget
                    ? const Icon(Icons.chevron_right_rounded, size: 18)
                    : null,
              ),
            ],
          ),
          onTap: finding.canJumpToTarget
              ? () => widget.onOpenFinding(finding)
              : null,
        ),
      if (!showAll && group.findings.length > _previewCount)
        Padding(
          padding: const EdgeInsets.only(left: 44, bottom: 8),
          child: Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => setState(() => _fullGroups.add(group.label)),
              child: Text('Afficher les ${group.findings.length}'),
            ),
          ),
        ),
    ];
  }
}

class _FeatureTable extends StatelessWidget {
  const _FeatureTable({
    required this.project,
    required this.work,
    required this.selectedId,
    required this.onSelected,
  });

  final SpecForgeProject project;
  final SpecRemainingWork work;
  final String? selectedId;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final completeByFeature = <String, int>{};
    for (final group in work.toComplete) {
      for (final finding in group.findings) {
        completeByFeature.update(
          finding.featureId,
          (count) => count + 1,
          ifAbsent: () => 1,
        );
      }
    }
    DataRow rowFor(SpecFeatureSpec feature) {
      final decisions = work.decisions.forFeature(feature.id);
      final questions = decisions.whereType<SpecPendingQuestion>().length;
      final complete = completeByFeature[feature.id] ?? 0;
      return DataRow(
        key: ValueKey('remaining-feature-${feature.id}'),
        selected: feature.id == selectedId,
        cells: [
          DataCell(
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Text(
                feature.displayLabel,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            onTap: () => onSelected(feature.id),
          ),
          DataCell(Text('$questions')),
          DataCell(Text('${decisions.length - questions}')),
          DataCell(Text('$complete')),
          DataCell(
            Text(
              decisions.isNotEmpty
                  ? 'À décider'
                  : complete > 0
                  ? 'À compléter'
                  : 'Prête',
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Par feature',
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            showCheckboxColumn: false,
            columns: const [
              DataColumn(label: Text('Feature')),
              DataColumn(label: Text('Questions'), numeric: true),
              DataColumn(label: Text('Impacts'), numeric: true),
              DataColumn(label: Text('À compléter'), numeric: true),
              DataColumn(label: Text('État')),
            ],
            rows: [
              for (final feature in SpecPendingDecisions.activeFeaturesOf(
                project,
              ))
                rowFor(feature),
            ],
          ),
        ),
      ],
    );
  }
}
