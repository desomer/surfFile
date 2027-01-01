/// Page « Clôturer » d'une feature ([FeatureClosureView]) : constater le livré,
/// vérifier les domaines, traiter les restes, confirmer ; ou abandonner. Une
/// fois la feature close, la page affiche son constat.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/feature_closure.dart';
import '../models/run/run_requests_ui_state.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_initiative.dart';
import '../models/spec_remaining_work.dart';
import '../services/feature_closure_engine.dart';
import '../services/spec_forge_controller.dart';

String _plural(int count, String one, String many) =>
    count <= 1 ? '$count $one' : '$count $many';

/// Largeur de lecture : au-delà, un verdict s'éloigne trop de son libellé.
const double _maxContentWidth = 1100;

/// Ce qui attend une décision, en ambre comme ailleurs dans l'application.
Color _pendingColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? Colors.amber.shade300
    : const Color(0xFF9A5B00);

/// Couleur d'un verdict ; `null` désigne un élément à confirmer.
Color _verdictColor(BuildContext context, ClosureVerdict? verdict) {
  final colors = Theme.of(context).colorScheme;
  return switch (verdict) {
    ClosureVerdict.delivered => colors.primary,
    ClosureVerdict.deferred => colors.tertiary,
    ClosureVerdict.abandoned => colors.outline,
    null => _pendingColor(context),
  };
}

IconData _verdictIcon(ClosureVerdict? verdict) => switch (verdict) {
  ClosureVerdict.delivered => Icons.check_circle_rounded,
  ClosureVerdict.deferred => Icons.schedule_rounded,
  ClosureVerdict.abandoned => Icons.block_rounded,
  null => Icons.help_outline_rounded,
};

String _verdictCount(ClosureVerdict verdict, int count) => switch (verdict) {
  ClosureVerdict.delivered => _plural(count, 'livré', 'livrés'),
  ClosureVerdict.deferred => _plural(count, 'reporté', 'reportés'),
  ClosureVerdict.abandoned => _plural(count, 'abandonné', 'abandonnés'),
};

/// Date locale au format `jj/mm/aaaa`.
String formatClosureDate(DateTime date) {
  final local = date.toLocal();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(local.day)}/${two(local.month)}/${local.year}';
}

/// Décisions en cours de saisie. Elles vivent hors de la page : on peut aller
/// corriger une alerte et revenir sans rien ressaisir.
class FeatureClosureDraft {
  String? _closureId;

  /// Étape affichée, de 0 à 3.
  int step = 0;

  /// Vrai si l'utilisateur a choisi d'abandonner la feature.
  bool isAbandoning = false;

  /// Vrai pour n'afficher que les éléments à confirmer.
  bool onlyUnconfirmed = false;

  /// Verdicts choisis, qui priment sur ceux proposés.
  final Map<ClosureItemKey, ClosureVerdict> verdicts = {};

  /// Alertes acceptées en l'état.
  final Set<ClosureAcceptedAlert> acceptedAlerts = {};

  /// Demandes à fermer.
  final Set<String> closedRequestIds = {};

  /// Vrai pour réunir les reports dans une seule demande.
  bool groupDeferred = false;

  /// Choix explicites de référence active par domaine.
  final Map<String, bool> baselines = {};

  /// Note de livraison ou motif d'abandon.
  String note = '';

  /// Groupes dépliés. L'état initial est figé au premier affichage : un groupe
  /// ne se replie pas seul quand son dernier élément est traité.
  final Map<String, bool> expandedGroups = {};

  /// Repart de zéro si [closureId] désigne une autre clôture.
  void bind(String closureId) {
    if (_closureId == closureId) return;
    reset();
    _closureId = closureId;
  }

  /// Oublie toute la saisie.
  void reset() {
    _closureId = null;
    step = 0;
    isAbandoning = false;
    onlyUnconfirmed = false;
    verdicts.clear();
    acceptedAlerts.clear();
    closedRequestIds.clear();
    groupDeferred = false;
    baselines.clear();
    expandedGroups.clear();
    note = '';
  }
}

/// Page de clôture de la feature active de [controller].
class FeatureClosureView extends StatefulWidget {
  /// Crée la page.
  const FeatureClosureView({
    required this.controller,
    required this.draft,
    this.canEdit = true,
    this.onFixAlert,
    super.key,
  });

  /// Contrôleur du projet ouvert.
  final SpecForgeController controller;

  /// Saisie en cours, conservée par l'appelant.
  final FeatureClosureDraft draft;

  /// Faux en lecture seule.
  final bool canEdit;

  /// Ouvre la page où corriger une alerte.
  final ValueChanged<ClosureAcceptedAlert>? onFixAlert;

  @override
  State<FeatureClosureView> createState() => _FeatureClosureViewState();
}

class _FeatureClosureViewState extends State<FeatureClosureView> {
  static const _steps = ['Constater', 'Domaines', 'Restes', 'Confirmer'];

  late final _noteController = TextEditingController(text: widget.draft.note);
  final _scrollController = ScrollController();
  List<Object?> _inputs = const [];
  FeatureClosurePreparation? _preparation;
  String? _error;

  FeatureClosureDraft get _draft => widget.draft;
  SpecForgeController get _controller => widget.controller;

  bool get _canAct =>
      widget.canEdit && !_controller.isSending && !_controller.isClosingFeature;

  @override
  void dispose() {
    _noteController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  /// Constat préparé, recalculé seulement si l'une de ses sources change.
  FeatureClosurePreparation _prepare(SpecForgeProject project) {
    final inputs = <Object?>[
      project,
      _controller.domainCatalog,
      for (final scope in RequestsBacklogScope.values)
        for (final backlog in _controller.backlogsFor(scope))
          _controller.catalogForBacklog(scope, backlog.id),
    ];
    final cached = _preparation;
    var isSame = cached != null && inputs.length == _inputs.length;
    for (var i = 0; isSame && i < inputs.length; i++) {
      isSame = identical(inputs[i], _inputs[i]);
    }
    if (isSame) return cached!;
    _inputs = inputs;
    final next = _controller.prepareFeatureClosure(project.activeFeatureId);
    if (cached?.closureId != next.closureId) _error = null;
    _draft.bind(next.closureId);
    if (_noteController.text != _draft.note) _noteController.text = _draft.note;
    // Ce qui n'existe plus ne doit pas bloquer la clôture.
    final known = {for (final item in next.items) item.key};
    _draft.verdicts.removeWhere((key, _) => !known.contains(key));
    final open = {for (final entry in next.openRequests) entry.request.id};
    _draft.closedRequestIds.removeWhere((id) => !open.contains(id));
    return _preparation = next;
  }

  Map<ClosureItemKey, ClosureVerdict> _verdictsOf(
    FeatureClosurePreparation preparation,
  ) => _draft.isAbandoning
      ? {
          for (final item in preparation.items)
            item.key: ClosureVerdict.abandoned,
        }
      : {...preparation.proposedVerdicts, ..._draft.verdicts};

  FeatureClosureDecision _decisionOf(FeatureClosurePreparation preparation) {
    final verdicts = _verdictsOf(preparation);
    final alerts = preparation.alertsFor(verdicts);
    return FeatureClosureDecision(
      outcome: _draft.isAbandoning
          ? FeatureClosureOutcome.abandoned
          : FeatureClosureOutcome.delivered,
      verdicts: verdicts,
      acceptedAlerts: [
        for (final alert in alerts)
          if (_draft.acceptedAlerts.contains(alert)) alert,
      ],
      resolvedRequestIds: _draft.closedRequestIds,
      groupDeferred: _draft.groupDeferred,
      activateBaselineByDomain: _draft.baselines,
      note: _draft.note,
    );
  }

  void _update(VoidCallback change) => setState(() {
    _error = null;
    change();
  });

  void _goTo(int step) {
    _update(() => _draft.step = step);
    if (_scrollController.hasClients) _scrollController.jumpTo(0);
  }

  Future<void> _close(FeatureClosurePreparation preparation) async {
    setState(() => _error = null);
    try {
      await _controller.closeFeature(
        preparation.feature.id,
        _decisionOf(preparation),
      );
      _draft.reset();
      if (mounted) _noteController.clear();
    } catch (error) {
      if (!mounted) return;
      setState(
        () => _error = error is FeatureClosureException
            ? error.message
            : 'La clôture n’a pas abouti, la feature reste ouverte. '
                  'Vous pouvez relancer : rien ne sera créé en double. ($error)',
      );
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _controller,
    builder: (context, _) {
      final project = _controller.project;
      if (project == null) return const SizedBox.shrink();
      final feature = project.activeFeature;
      return feature.status.isClosed
          ? _buildRecord(context, feature)
          : _buildClosure(context, _prepare(project));
    },
  );

  // ---------------------------------------------------------------------------
  // Clôture en cours
  // ---------------------------------------------------------------------------

  Widget _buildClosure(
    BuildContext context,
    FeatureClosurePreparation preparation,
  ) {
    final verdicts = _verdictsOf(preparation);
    final alerts = preparation.alertsFor(verdicts);
    final undecided = preparation.items.length - verdicts.length;
    final pendingAlerts = alerts
        .where((alert) => !_draft.acceptedAlerts.contains(alert))
        .length;
    final nothingDelivered = !verdicts.values.contains(
      ClosureVerdict.delivered,
    );

    // Une étape n'est accessible que si les précédentes sont réglées.
    final (reachable, blocker) = _draft.isAbandoning
        ? (0, '')
        : undecided > 0
        ? (0, _plural(undecided, 'élément à confirmer', 'éléments à confirmer'))
        : preparation.items.isEmpty
        ? (0, 'Une feature vide ne peut pas être livrée')
        : nothingDelivered
        ? (0, 'Rien n’est livré : abandonnez la feature ou laissez-la ouverte.')
        : pendingAlerts > 0
        ? (1, _plural(pendingAlerts, 'alerte à traiter', 'alertes à traiter'))
        : (3, '');
    final step = _draft.step.clamp(0, reachable);

    final deferredCount = verdicts.values
        .where((verdict) => verdict == ClosureVerdict.deferred)
        .length;
    // Seule une étape accessible dit où elle en est.
    final stepDetails = [
      undecided > 0 ? '$undecided à confirmer' : 'Réglé',
      reachable < 1
          ? ''
          : pendingAlerts > 0
          ? _plural(pendingAlerts, 'alerte', 'alertes')
          : 'Réglé',
      reachable < 2
          ? ''
          : deferredCount == 0
          ? 'Rien à reporter'
          : '$deferredCount à reporter',
      reachable < 3 ? '' : 'Récapitulatif',
    ];

    final slivers = _draft.isAbandoning
        ? _buildAbandon(context, preparation, alerts)
        : switch (step) {
            0 => _buildVerdicts(context, preparation, verdicts),
            1 => _buildDomains(context, preparation, alerts),
            2 => _buildLeftovers(context, preparation, verdicts),
            _ => _buildConfirm(context, preparation, verdicts, alerts),
          };

    final isLast = _draft.isAbandoning || step == 3;
    final canClose =
        _canAct &&
        (!_draft.isAbandoning ||
            (_draft.note.trim().isNotEmpty && pendingAlerts == 0));
    final status = _draft.isAbandoning
        ? _draft.note.trim().isEmpty
              ? 'Le motif est obligatoire'
              : pendingAlerts > 0
              ? _plural(pendingAlerts, 'alerte à traiter', 'alertes à traiter')
              : ''
        : step == reachable
        ? blocker
        : '';

    return Column(
      key: const ValueKey('feature-closure-view'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: CustomScrollView(
            controller: _scrollController,
            slivers: [
              _page(
                SliverToBoxAdapter(
                  child: _buildHeader(
                    context,
                    title: _draft.isAbandoning
                        ? 'Abandonner la feature'
                        : 'Clôturer la feature',
                    subtitle: preparation.feature.displayLabel,
                    trailing: TextButton(
                      key: const ValueKey('closure-toggle-abandon'),
                      onPressed: _canAct
                          ? () => _update(() {
                              _draft
                                ..isAbandoning = !_draft.isAbandoning
                                ..step = 0;
                            })
                          : null,
                      child: Text(
                        _draft.isAbandoning
                            ? 'Revenir à la clôture'
                            : 'Abandonner la feature…',
                      ),
                    ),
                  ),
                ),
                top: 24,
              ),
              if (!_draft.isAbandoning)
                _page(
                  SliverToBoxAdapter(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 8,
                      children: [
                        for (final (index, label) in _steps.indexed)
                          Expanded(
                            child: _StepTab(
                              key: ValueKey('closure-step-$index'),
                              number: index + 1,
                              label: label,
                              detail: stepDetails[index],
                              isCurrent: index == step,
                              isDone: index < step,
                              needsAttention:
                                  index == reachable && blocker.isNotEmpty,
                              onTap: index <= reachable
                                  ? () => _goTo(index)
                                  : null,
                            ),
                          ),
                      ],
                    ),
                  ),
                  top: 20,
                ),
              const SliverToBoxAdapter(child: SizedBox(height: 20)),
              for (final sliver in slivers) _page(sliver),
              const SliverToBoxAdapter(child: SizedBox(height: 16)),
            ],
          ),
        ),
        if (_error case final error?) _ErrorNotice(error),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 12),
          child: Align(
            alignment: Alignment.centerLeft,
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _maxContentWidth),
              child: Row(
                spacing: 12,
                children: [
                  if (!_draft.isAbandoning && step > 0)
                    OutlinedButton(
                      key: const ValueKey('closure-previous'),
                      onPressed: () => _goTo(step - 1),
                      child: const Text('Précédent'),
                    ),
                  Expanded(
                    child: Text(
                      status,
                      key: const ValueKey('closure-status'),
                      textAlign: TextAlign.end,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: _pendingColor(context),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (isLast)
                    FilledButton(
                      key: const ValueKey('closure-confirm'),
                      onPressed: canClose
                          ? () => unawaited(_close(preparation))
                          : null,
                      child: Text(
                        _controller.isClosingFeature
                            ? 'Enregistrement…'
                            : _draft.isAbandoning
                            ? 'Abandonner la feature'
                            : 'Clôturer la feature',
                      ),
                    )
                  else
                    FilledButton(
                      key: const ValueKey('closure-next'),
                      onPressed: step < reachable
                          ? () => _goTo(step + 1)
                          : null,
                      child: const Text('Suivant'),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Aligne [sliver] sur la colonne de lecture de la page.
  Widget _page(Widget sliver, {double top = 0}) => SliverPadding(
    padding: EdgeInsets.fromLTRB(28, top, 28, 0),
    sliver: SliverConstrainedCrossAxis(
      maxExtent: _maxContentWidth,
      sliver: sliver,
    ),
  );

  bool _isExpanded(String id, {required bool initially}) =>
      _draft.expandedGroups.putIfAbsent(id, () => initially);

  /// Groupe repliable. Ses lignes ne sont construites qu'à l'affichage : une
  /// feature peut en compter des centaines.
  Widget _group({
    required String id,
    required IconData icon,
    required String title,
    required int itemCount,
    required IndexedWidgetBuilder itemBuilder,
    String summary = '',
    Color? summaryColor,
    bool initially = true,
  }) {
    final colors = Theme.of(context).colorScheme;
    final expanded = _isExpanded(id, initially: initially);
    return SliverPadding(
      key: ValueKey('closure-group-sliver-$id'),
      padding: const EdgeInsets.only(bottom: 12),
      sliver: DecoratedSliver(
        decoration: BoxDecoration(
          border: Border.all(color: colors.outlineVariant),
          borderRadius: BorderRadius.circular(10),
        ),
        sliver: SliverMainAxisGroup(
          slivers: [
            SliverToBoxAdapter(
              child: _GroupHeader(
                key: ValueKey('closure-group-$id'),
                icon: icon,
                title: title,
                summary: summary,
                summaryColor: summaryColor,
                expanded: expanded,
                onToggle: () =>
                    setState(() => _draft.expandedGroups[id] = !expanded),
              ),
            ),
            if (expanded)
              SliverList.builder(
                itemCount: itemCount,
                itemBuilder: (context, index) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // En retrait d'un pixel pour ne pas couvrir la bordure.
                    Divider(
                      height: 1,
                      indent: 1,
                      endIndent: 1,
                      color: colors.outlineVariant,
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      child: itemBuilder(context, index),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(
    BuildContext context, {
    required String title,
    required String subtitle,
    IconData? icon,
    Widget? trailing,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _buildTitleRow(
        context,
        title: title,
        subtitle: subtitle,
        icon: icon,
        trailing: trailing,
      ),
      const SizedBox(height: 16),
      _ProjectClosureProgress(
        project: _controller.project!,
        onSelect: _controller.isSending || _controller.isClosingFeature
            ? null
            : (feature) =>
                  unawaited(_controller.selectActiveFeature(feature.id)),
      ),
    ],
  );

  Widget _buildTitleRow(
    BuildContext context, {
    required String title,
    required String subtitle,
    IconData? icon,
    Widget? trailing,
  }) {
    final theme = Theme.of(context);
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 24,
      runSpacing: 12,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 10,
              children: [
                if (icon != null)
                  Icon(icon, size: 26, color: theme.colorScheme.primary),
                Flexible(
                  child: Text(
                    title,
                    key: const ValueKey('closure-title'),
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: theme.textTheme.titleMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        ?trailing,
      ],
    );
  }

  // --- Étape 1 : constater ---------------------------------------------------

  List<Widget> _buildVerdicts(
    BuildContext context,
    FeatureClosurePreparation preparation,
    Map<ClosureItemKey, ClosureVerdict> verdicts,
  ) {
    final undecided = [
      for (final item in preparation.items)
        if (!verdicts.containsKey(item.key)) item,
    ];
    // Un test en échec demande une décision, pas une confirmation en bloc.
    final confirmable = [
      for (final item in undecided)
        if (item.failedTestsCount == 0) item,
    ];
    final groups = <(ClosureArtifactKind, List<ClosureItem>, int)>[];
    for (final kind in ClosureArtifactKind.values) {
      final items = [
        for (final item in preparation.items)
          if (item.kind == kind) item,
      ];
      if (items.isEmpty) continue;
      final pending = undecided.where((item) => item.kind == kind).length;
      _isExpanded(kind.name, initially: pending > 0);
      if (_draft.onlyUnconfirmed && pending == 0) continue;
      groups.add((kind, items, pending));
    }
    final allExpanded = groups.every(
      (group) => _draft.expandedGroups[group.$1.name] ?? false,
    );
    void expandAll(bool value) {
      for (final (kind, _, _) in groups) {
        _draft.expandedGroups[kind.name] = value;
      }
    }

    return [
      if (preparation.items.isNotEmpty)
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${_plural(preparation.items.length, 'élément', 'éléments')}, '
                '${undecided.length} à confirmer',
                key: const ValueKey('closure-items-count'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 10),
              _VerdictBar(
                counts: _countsOf(verdicts.values),
                undecided: undecided.length,
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (confirmable.isNotEmpty)
                    FilledButton.tonalIcon(
                      key: const ValueKey('closure-confirm-all'),
                      onPressed: _canAct
                          ? () => _update(() {
                              for (final item in confirmable) {
                                _draft.verdicts[item.key] =
                                    ClosureVerdict.delivered;
                              }
                            })
                          : null,
                      icon: const Icon(Icons.done_all_rounded, size: 18),
                      label: Text(
                        '${confirmable.length == 1 ? 'Marquer livré l’élément' : 'Marquer livrés les ${confirmable.length} éléments'} '
                        '${confirmable.length < undecided.length
                            ? 'sans test en échec'
                            : confirmable.length == 1
                            ? 'restant'
                            : 'restants'}',
                      ),
                    ),
                  FilterChip(
                    key: const ValueKey('closure-only-unconfirmed'),
                    label: const Text('À confirmer seulement'),
                    selected: _draft.onlyUnconfirmed,
                    onSelected: (value) => _update(() {
                      _draft.onlyUnconfirmed = value;
                      // Le filtre montre ce qu'il retient.
                      if (!value) return;
                      for (final item in undecided) {
                        _draft.expandedGroups[item.kind.name] = true;
                      }
                    }),
                  ),
                  if (groups.length > 1)
                    TextButton.icon(
                      key: const ValueKey('closure-toggle-all'),
                      onPressed: () => setState(() => expandAll(!allExpanded)),
                      icon: Icon(
                        allExpanded
                            ? Icons.unfold_less_rounded
                            : Icons.unfold_more_rounded,
                        size: 18,
                      ),
                      label: Text(
                        allExpanded ? 'Tout replier' : 'Tout déplier',
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      if (groups.isEmpty)
        SliverToBoxAdapter(
          child: preparation.items.isEmpty
              ? const _Notice(
                  icon: Icons.info_outline_rounded,
                  text:
                      'Cette feature n’a encore ni exigence, ni règle, ni objet '
                      'métier, ni écran. Spécifiez-la avant de la livrer, '
                      'abandonnez-la ou laissez-la ouverte.',
                )
              : const _Notice(
                  icon: Icons.check_circle_outline_rounded,
                  text: 'Tout est confirmé.',
                ),
        ),
      for (final (kind, items, pending) in groups)
        _verdictGroup(
          kind,
          _draft.onlyUnconfirmed
              ? [
                  for (final item in items)
                    if (!verdicts.containsKey(item.key)) item,
                ]
              : items,
          pending,
          verdicts,
        ),
    ];
  }

  Widget _verdictGroup(
    ClosureArtifactKind kind,
    List<ClosureItem> items,
    int pending,
    Map<ClosureItemKey, ClosureVerdict> verdicts,
  ) => _group(
    id: kind.name,
    icon: switch (kind) {
      ClosureArtifactKind.requirement => Icons.checklist_rounded,
      ClosureArtifactKind.businessRule => Icons.rule_rounded,
      ClosureArtifactKind.businessObject => Icons.category_outlined,
      ClosureArtifactKind.screen => Icons.web_asset_rounded,
    },
    title: '${_kindTitle(kind)} (${items.length})',
    summary: pending == 0 ? 'Rien à confirmer' : '$pending à confirmer',
    summaryColor: pending == 0 ? null : _pendingColor(context),
    itemCount: items.length,
    itemBuilder: (context, index) {
      final item = items[index];
      return _VerdictRow(
        key: ValueKey('closure-item-${item.kind.name}-${item.id}'),
        item: item,
        verdict: verdicts[item.key],
        onChanged: _canAct
            ? (verdict) => _update(() => _draft.verdicts[item.key] = verdict)
            : null,
      );
    },
  );

  static Map<ClosureVerdict, int> _countsOf(Iterable<ClosureVerdict> verdicts) {
    final counts = <ClosureVerdict, int>{};
    for (final verdict in verdicts) {
      counts[verdict] = (counts[verdict] ?? 0) + 1;
    }
    return counts;
  }

  static String _kindTitle(ClosureArtifactKind kind) => switch (kind) {
    ClosureArtifactKind.requirement => 'Exigences',
    ClosureArtifactKind.businessRule => 'Règles de gestion',
    ClosureArtifactKind.businessObject => 'Objets métier',
    ClosureArtifactKind.screen => 'Écrans',
  };

  // --- Étape 2 : vérifier les domaines ---------------------------------------

  List<Widget> _buildDomains(
    BuildContext context,
    FeatureClosurePreparation preparation,
    List<ClosureAcceptedAlert> alerts,
  ) {
    final domains = {for (final c in preparation.contracts) c.domainName};
    return [
      SliverToBoxAdapter(
        child: Text(
          domains.isEmpty
              ? 'Aucun domaine ne contient les objets de cette feature.'
              : 'Domaines concernés : ${domains.join(', ')}.',
          style: Theme.of(context).textTheme.titleMedium,
        ),
      ),
      const SliverToBoxAdapter(child: SizedBox(height: 12)),
      if (alerts.isEmpty)
        const SliverToBoxAdapter(
          child: _Notice(
            icon: Icons.check_circle_outline_rounded,
            text: 'Aucun écart : la feature et les domaines concordent.',
          ),
        ),
      ..._alertGroups(alerts),
    ];
  }

  List<Widget> _alertGroups(List<ClosureAcceptedAlert> alerts) => [
    for (final kind in ClosureAlertKind.values)
      if ([
            for (final (index, alert) in alerts.indexed)
              if (alert.kind == kind) (index, alert),
          ]
          case final entries when entries.isNotEmpty)
        _alertGroup(kind, entries),
  ];

  Widget _alertGroup(
    ClosureAlertKind kind,
    List<(int, ClosureAcceptedAlert)> entries,
  ) {
    final pending = entries
        .where((entry) => !_draft.acceptedAlerts.contains(entry.$2))
        .length;
    return _group(
      id: 'alert-${kind.name}',
      icon: switch (kind) {
        ClosureAlertKind.notPromoted => Icons.move_to_inbox_rounded,
        ClosureAlertKind.specDrift => Icons.compare_arrows_rounded,
        ClosureAlertKind.undeliveredInDomain => Icons.pending_actions_rounded,
        ClosureAlertKind.sharedContract => Icons.group_work_outlined,
      },
      title: '${kind.label} (${entries.length})',
      summary: pending == 0 ? 'Rien à traiter' : '$pending à traiter',
      summaryColor: pending == 0 ? null : _pendingColor(context),
      initially: pending > 0,
      itemCount: entries.length,
      itemBuilder: (context, index) => _alertRow(context, entries[index]),
    );
  }

  Widget _alertRow(BuildContext context, (int, ClosureAcceptedAlert) entry) {
    final (index, alert) = entry;
    final fix = widget.onFixAlert;
    final accepted = _draft.acceptedAlerts.contains(alert);
    final message = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12,
      children: [
        Icon(
          accepted ? Icons.check_rounded : Icons.warning_amber_rounded,
          size: 20,
          color: accepted
              ? Theme.of(context).colorScheme.onSurfaceVariant
              : _pendingColor(context),
        ),
        Expanded(child: Text(alert.message)),
      ],
    );
    final actions = Wrap(
      spacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (fix != null)
          TextButton(
            onPressed: _canAct ? () => fix(alert) : null,
            child: Text(switch (alert.kind) {
              ClosureAlertKind.notPromoted ||
              ClosureAlertKind.specDrift => 'Dispatcher l’objet',
              ClosureAlertKind.undeliveredInDomain ||
              ClosureAlertKind.sharedContract => 'Voir le domaine',
            }),
          ),
        _CheckLabel(
          key: ValueKey('closure-accept-$index'),
          label: 'Laisser en l’état',
          value: accepted,
          onChanged: _canAct
              ? (value) => _update(
                  () => value
                      ? _draft.acceptedAlerts.add(alert)
                      : _draft.acceptedAlerts.remove(alert),
                )
              : null,
        ),
      ],
    );
    return LayoutBuilder(
      key: ValueKey(
        'closure-alert-${alert.kind.name}-${alert.artifactId}-${alert.domainId}',
      ),
      builder: (context, constraints) => constraints.maxWidth < 720
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 4,
              children: [
                message,
                Padding(
                  padding: const EdgeInsets.only(left: 20),
                  child: actions,
                ),
              ],
            )
          : Row(
              spacing: 16,
              children: [Expanded(child: message), actions],
            ),
    );
  }

  // --- Étape 3 : traiter les restes ------------------------------------------

  List<Widget> _buildLeftovers(
    BuildContext context,
    FeatureClosurePreparation preparation,
    Map<ClosureItemKey, ClosureVerdict> verdicts,
  ) {
    final deferred = [
      for (final item in preparation.items)
        if (verdicts[item.key] == ClosureVerdict.deferred) item,
    ];
    final canGroup = deferred.length > 1;
    return [
      _group(
        id: 'deferred',
        icon: _verdictIcon(ClosureVerdict.deferred),
        title: 'À reporter au backlog (${deferred.length})',
        itemCount: deferred.isEmpty ? 1 : deferred.length + (canGroup ? 1 : 0),
        itemBuilder: (context, index) {
          if (deferred.isEmpty) return const _EmptyText('Rien n’est reporté.');
          if (canGroup && index == 0) {
            return _CheckLabel(
              key: const ValueKey('closure-group-deferred'),
              label: 'Réunir dans une seule demande',
              value: _draft.groupDeferred,
              onChanged: _canAct
                  ? (value) => _update(() => _draft.groupDeferred = value)
                  : null,
            );
          }
          final item = deferred[canGroup ? index - 1 : index];
          return _PlainRow(title: item.displayLabel, detail: item.kind.label);
        },
      ),
      _buildRequests(preparation, 'Demandes à passer à « Résolue »'),
    ];
  }

  Widget _buildRequests(FeatureClosurePreparation preparation, String title) {
    final requests = preparation.openRequests;
    return _group(
      id: 'requests',
      icon: Icons.assignment_turned_in_outlined,
      title: '$title (${requests.length})',
      summary: requests.isEmpty
          ? ''
          : _plural(_draft.closedRequestIds.length, 'cochée', 'cochées'),
      itemCount: requests.isEmpty ? 1 : requests.length,
      itemBuilder: (context, index) {
        if (requests.isEmpty) {
          return const _EmptyText(
            'Aucune demande ouverte n’est liée à la feature.',
          );
        }
        final (:request, :isProjectWide, scope: _, backlogId: _) =
            requests[index];
        return CheckboxListTile(
          key: ValueKey('closure-request-${request.id}'),
          contentPadding: EdgeInsets.zero,
          visualDensity: VisualDensity.compact,
          controlAffinity: ListTileControlAffinity.leading,
          title: Text('${request.code} · ${request.title}'),
          subtitle: Text(
            isProjectWide
                ? '${request.status.label}, liée à tout le projet'
                : request.status.label,
          ),
          value: _draft.closedRequestIds.contains(request.id),
          onChanged: _canAct
              ? (value) => _update(
                  () => value ?? false
                      ? _draft.closedRequestIds.add(request.id)
                      : _draft.closedRequestIds.remove(request.id),
                )
              : null,
        );
      },
    );
  }

  // --- Étape 4 : confirmer ---------------------------------------------------

  List<Widget> _buildConfirm(
    BuildContext context,
    FeatureClosurePreparation preparation,
    Map<ClosureItemKey, ClosureVerdict> verdicts,
    List<ClosureAcceptedAlert> alerts,
  ) {
    final decision = _decisionOf(preparation);
    final requests = FeatureClosureEngine.deferredRequests(
      preparation,
      decision,
    ).length;
    // Simulation : rien n'est écrit avant la confirmation.
    final preview = FeatureClosureEngine.applyToCatalog(
      _controller.domainCatalog,
      preparation,
      decision,
    );
    final snapshots = [
      for (final domain in preview.catalog.domains)
        if (preview.snapshotIdsByDomain[domain.id] case final id?)
          (
            domain: domain,
            isActive: domain.activeBaselineSnapshotId == id,
            undelivered: domain.iterationSnapshots
                .singleWhere((snapshot) => snapshot.id == id)
                .undeliveredArtifacts!
                .length,
          ),
    ];
    return [
      SliverList.list(
        children: [
          _Panel(
            icon: Icons.fact_check_outlined,
            title: 'Ce qui sera enregistré',
            children: [
              _VerdictBar(counts: _countsOf(verdicts.values)),
              const SizedBox(height: 10),
              if (requests > 0)
                _RecapLine(
                  _plural(
                    requests,
                    'demande créée dans le backlog de build',
                    'demandes créées dans le backlog de build',
                  ),
                  icon: Icons.add_task_rounded,
                ),
              if (_draft.closedRequestIds.isNotEmpty)
                _RecapLine(
                  _plural(
                    _draft.closedRequestIds.length,
                    'demande passée à « Résolue »',
                    'demandes passées à « Résolue »',
                  ),
                  icon: Icons.assignment_turned_in_outlined,
                ),
              if (alerts.isNotEmpty)
                _RecapLine(
                  _plural(
                    alerts.length,
                    'alerte laissée en l’état et inscrite au constat',
                    'alertes laissées en l’état et inscrites au constat',
                  ),
                  icon: Icons.warning_amber_rounded,
                ),
              const _EmptyText('Rien n’est écrit avant la clôture.'),
            ],
          ),
          if (snapshots.isNotEmpty)
            _Panel(
              icon: Icons.flag_outlined,
              title: 'Jalons figés',
              children: [
                for (final entry in snapshots) ...[
                  _PlainRow(
                    title: entry.domain.name,
                    detail: entry.undelivered == 0
                        ? 'Tout le domaine est livré'
                        : 'Contient ${_plural(entry.undelivered, 'élément non livré', 'éléments non livrés')}',
                  ),
                  _CheckLabel(
                    key: ValueKey('closure-baseline-${entry.domain.id}'),
                    label: 'Comparer les prochaines évolutions à ce jalon',
                    value: entry.isActive,
                    onChanged: _canAct
                        ? (value) => _update(
                            () => _draft.baselines[entry.domain.id] = value,
                          )
                        : null,
                  ),
                  if (entry.undelivered > 0)
                    Padding(
                      padding: const EdgeInsets.only(left: 40, bottom: 8),
                      child: Text(
                        entry.undelivered == 1
                            ? 'Déconseillé : 1 élément non livré ne serait plus '
                                  'signalé comme nouveau.'
                            : 'Déconseillé : ${entry.undelivered} éléments non '
                                  'livrés ne seraient plus signalés comme '
                                  'nouveaux.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                ],
              ],
            ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: _buildNoteField('Note de livraison (facultatif)'),
          ),
        ],
      ),
    ];
  }

  Widget _buildNoteField(String label) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 720),
    child: TextField(
      key: const ValueKey('closure-note'),
      controller: _noteController,
      enabled: _canAct,
      minLines: 2,
      maxLines: 5,
      maxLength: 2000,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      onChanged: (value) => _update(() => _draft.note = value),
    ),
  );

  // --- Abandon ---------------------------------------------------------------

  List<Widget> _buildAbandon(
    BuildContext context,
    FeatureClosurePreparation preparation,
    List<ClosureAcceptedAlert> alerts,
  ) => [
    SliverToBoxAdapter(
      child: Align(
        alignment: Alignment.centerLeft,
        child: _buildNoteField('Motif de l’abandon'),
      ),
    ),
    const SliverToBoxAdapter(
      child: _SectionTitle('Objets déjà présents dans les domaines'),
    ),
    if (alerts.isEmpty)
      const SliverToBoxAdapter(
        child: _Notice(
          icon: Icons.check_circle_outline_rounded,
          text: 'Aucun objet non livré ne reste dans un domaine.',
        ),
      ),
    ..._alertGroups(alerts),
    _buildRequests(preparation, 'Demandes à passer à « Rejetée »'),
  ];

  // ---------------------------------------------------------------------------
  // Feature close : constat
  // ---------------------------------------------------------------------------

  Widget _buildRecord(BuildContext context, SpecFeatureSpec feature) {
    final record = feature.currentClosure;
    final history = [
      for (final closure in feature.closures.reversed)
        if (!closure.isInForce) closure,
    ];
    final snapshotNames = [
      if (record != null)
        for (final domain in _controller.domainCatalog.domains)
          if (record.snapshotIdsByDomain[domain.id] case final id?)
            domain.iterationSnapshots.any((snapshot) => snapshot.id == id)
                ? domain.name
                : '${domain.name} (jalon supprimé)',
    ];
    return CustomScrollView(
      key: const ValueKey('feature-closure-record'),
      slivers: [
        _page(
          SliverToBoxAdapter(
            child: _buildHeader(
              context,
              title: closedFeatureLabel(feature),
              icon: feature.status == SpecPortfolioStatus.delivered
                  ? Icons.flag_rounded
                  : Icons.block_rounded,
              subtitle: feature.displayLabel,
              trailing: FilledButton.tonal(
                key: const ValueKey('closure-reopen'),
                onPressed: _canAct
                    ? () => unawaited(
                        confirmReopenFeature(context, _controller, feature),
                      )
                    : null,
                child: const Text('Rouvrir'),
              ),
            ),
          ),
          top: 24,
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 20)),
        if (record == null)
          _page(
            const SliverToBoxAdapter(
              child: _Notice(
                icon: Icons.info_outline_rounded,
                text: 'Aucun constat n’est enregistré.',
              ),
            ),
          )
        else ...[
          _page(
            SliverToBoxAdapter(
              child: _Panel(
                icon: Icons.fact_check_outlined,
                title: 'Constat',
                children: [
                  if (record.note.isNotEmpty) ...[
                    Text(
                      record.note,
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (record.entries.isNotEmpty) ...[
                    _VerdictBar(
                      counts: _countsOf([
                        for (final entry in record.entries) entry.verdict,
                      ]),
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (record.createdRequestIds.isNotEmpty)
                    _RecapLine(
                      _plural(
                        record.createdRequestIds.length,
                        'demande créée pour les reports',
                        'demandes créées pour les reports',
                      ),
                      icon: Icons.add_task_rounded,
                    ),
                  if (record.resolvedRequestIds.isNotEmpty)
                    _RecapLine(
                      _plural(
                        record.resolvedRequestIds.length,
                        'demande fermée',
                        'demandes fermées',
                      ),
                      icon: Icons.assignment_turned_in_outlined,
                    ),
                  if (snapshotNames.isNotEmpty)
                    _RecapLine(
                      'Jalon figé : ${snapshotNames.join(', ')}',
                      icon: Icons.flag_outlined,
                    ),
                ],
              ),
            ),
          ),
          if (record.acceptedAlerts.isNotEmpty)
            _page(
              _group(
                id: 'record-alerts',
                icon: Icons.warning_amber_rounded,
                title:
                    'Alertes laissées en l’état (${record.acceptedAlerts.length})',
                itemCount: record.acceptedAlerts.length,
                itemBuilder: (context, index) => _PlainRow(
                  title: record.acceptedAlerts[index].message,
                  detail: record.acceptedAlerts[index].kind.label,
                ),
              ),
            ),
          for (final verdict in ClosureVerdict.values)
            if (record.entriesOf(verdict) case final entries
                when entries.isNotEmpty)
              _page(
                _group(
                  id: 'record-${verdict.name}',
                  icon: _verdictIcon(verdict),
                  title: '${verdict.label} (${entries.length})',
                  // Une longue liste de livrés ne cache pas les exceptions.
                  initially:
                      verdict != ClosureVerdict.delivered ||
                      entries.length <= 10,
                  itemCount: entries.length,
                  itemBuilder: (context, index) => _recordRow(entries[index]),
                ),
              ),
        ],
        if (history.isNotEmpty)
          _page(
            _group(
              id: 'record-history',
              icon: Icons.history_rounded,
              title: 'Clôtures précédentes (${history.length})',
              initially: false,
              itemCount: history.length,
              itemBuilder: (context, index) => _PlainRow(
                title:
                    '${history[index].outcome.label} le ${formatClosureDate(history[index].closedAt)}, '
                    'rouverte le ${formatClosureDate(history[index].reopenedAt!)}',
                detail: history[index].note,
              ),
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 16)),
      ],
    );
  }

  static Widget _recordRow(ClosureVerdictEntry entry) => _PlainRow(
    title: entry.code.isEmpty ? entry.label : '${entry.code} · ${entry.label}',
    detail: [
      entry.kind.label,
      if (entry.verdict == ClosureVerdict.delivered) entry.evidence.label,
      if (entry.evidenceDetail.isNotEmpty) entry.evidenceDetail,
    ].join(' · '),
  );
}

/// « Livrée le 31/12/2026 », ou le seul statut si la date est inconnue.
String closedFeatureLabel(SpecFeatureSpec feature) {
  final closure = feature.currentClosure;
  return closure == null
      ? feature.status.label
      : '${feature.status.label} le ${formatClosureDate(closure.closedAt)}';
}

/// Demande confirmation, puis rouvre [feature].
Future<void> confirmReopenFeature(
  BuildContext context,
  SpecForgeController controller,
  SpecFeatureSpec feature,
) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Rouvrir la feature ?'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Text(
          '« ${feature.displayLabel} » repassera en cours. Son constat est '
          'conservé. Les jalons et les demandes ne sont pas défaits.',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Annuler'),
        ),
        FilledButton(
          key: const ValueKey('closure-reopen-confirm'),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Rouvrir'),
        ),
      ],
    ),
  );
  if (confirmed != true) return;
  try {
    await controller.reopenFeature(feature.id);
  } catch (error) {
    messenger?.showSnackBar(
      SnackBar(content: Text('La feature reste close : $error')),
    );
  }
}

/// Bandeau affiché en tête des pages d'une feature close.
class ClosedFeatureBanner extends StatelessWidget {
  /// Crée le bandeau de [feature].
  const ClosedFeatureBanner({
    required this.feature,
    required this.onOpenRecord,
    this.onReopen,
    this.isReadOnly = false,
    super.key,
  });

  /// Feature close.
  final SpecFeatureSpec feature;

  /// Ouvre le constat.
  final VoidCallback onOpenRecord;

  /// Vrai si la page affichée est verrouillée.
  final bool isReadOnly;

  /// Rouvre la feature ; `null` en mode Lecteur.
  final VoidCallback? onReopen;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDelivered = feature.status == SpecPortfolioStatus.delivered;
    final foreground = isDelivered
        ? colors.onSecondaryContainer
        : colors.onSurface;
    final style = TextButton.styleFrom(foregroundColor: foreground);
    return Material(
      key: const ValueKey('closed-feature-banner'),
      color: isDelivered
          ? colors.secondaryContainer
          : colors.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Row(
          spacing: 8,
          children: [
            Icon(
              isDelivered ? Icons.flag_rounded : Icons.block_rounded,
              size: 18,
              color: foreground,
            ),
            Expanded(
              child: Text(
                isReadOnly
                    ? '${closedFeatureLabel(feature)}. Lecture seule : '
                          'rouvrez-la pour la modifier.'
                    : '${closedFeatureLabel(feature)}.',
                style: TextStyle(color: foreground),
              ),
            ),
            TextButton(
              key: const ValueKey('closed-feature-open-record'),
              style: style,
              onPressed: onOpenRecord,
              child: const Text('Voir le constat'),
            ),
            TextButton(
              key: const ValueKey('closed-feature-reopen'),
              style: style,
              onPressed: onReopen,
              child: const Text('Rouvrir'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Remplace la saisie d'un chat lorsque sa feature est close.
class ClosedFeatureChatNotice extends StatelessWidget {
  /// Crée la mention.
  const ClosedFeatureChatNotice({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      key: const ValueKey('closed-feature-chat-notice'),
      color: colors.surfaceContainerLow,
      padding: const EdgeInsets.all(16),
      child: Text(
        'Feature close : la conversation reste consultable. '
        'Rouvrez la feature pour la poursuivre.',
        style: TextStyle(color: colors.onSurfaceVariant),
      ),
    );
  }
}

/// Avancement de la clôture du projet : il se clôt avec sa dernière feature.
class _ProjectClosureProgress extends StatefulWidget {
  const _ProjectClosureProgress({required this.project, required this.onSelect});

  final SpecForgeProject project;
  final ValueChanged<SpecFeatureSpec>? onSelect;

  @override
  State<_ProjectClosureProgress> createState() =>
      _ProjectClosureProgressState();
}

class _ProjectClosureProgressState extends State<_ProjectClosureProgress> {
  static const int _previewCount = 3;
  bool _showAll = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final project = widget.project;
    // Les features archivées ne sont ni à clore, ni closes.
    final remaining = SpecPendingDecisions.activeFeaturesOf(project);
    final closedCount = project.allFeatures
        .where((feature) => feature.status.isClosed)
        .length;
    final total = closedCount + remaining.length;
    final others = [
      for (final feature in remaining)
        if (feature.id != project.activeFeatureId) feature,
    ];
    // Replier une seule feature ne ferait rien gagner.
    final isLong = others.length > _previewCount + 1;
    final shown = _showAll || !isLong ? others : others.take(_previewCount).toList();
    final detail = project.isClosed
        ? 'Toutes ses features sont closes.'
        : remaining.length == 1 && others.isEmpty
        ? 'Il sera clos avec cette feature.'
        : 'Il sera clos avec sa dernière feature.';
    return DecoratedBox(
      key: const ValueKey('closure-project-progress'),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  project.isClosed
                      ? 'Projet clos'
                      : 'Projet : ${_plural(closedCount, 'feature close', 'features closes')} sur $total',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  detail,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            if (total > 0) ...[
              const SizedBox(height: 8),
              ExcludeSemantics(
                child: LinearProgressIndicator(
                  value: closedCount / total,
                  minHeight: 4,
                  borderRadius: BorderRadius.circular(2),
                  backgroundColor: colors.surfaceContainerHighest,
                ),
              ),
            ],
            if (others.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    others.length == remaining.length
                        ? 'Reste à clore :'
                        : 'Reste aussi à clore :',
                  ),
                  for (final feature in shown)
                    ActionChip(
                      visualDensity: VisualDensity.compact,
                      key: ValueKey('closure-remaining-${feature.id}'),
                      label: Text(feature.displayLabel),
                      onPressed: widget.onSelect == null
                          ? null
                          : () => widget.onSelect!(feature),
                    ),
                  if (isLong)
                    TextButton(
                      key: const ValueKey('closure-remaining-toggle'),
                      onPressed: () => setState(() => _showAll = !_showAll),
                      child: Text(
                        _showAll
                            ? 'Réduire'
                            : 'Afficher les ${others.length - _previewCount} autres',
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

class _VerdictRow extends StatelessWidget {
  const _VerdictRow({
    required this.item,
    required this.verdict,
    required this.onChanged,
    super.key,
  });

  final ClosureItem item;
  final ClosureVerdict? verdict;
  final ValueChanged<ClosureVerdict>? onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final failed = item.failedTestsCount > 0;
    final detail = [
      if (item.evidence != ClosureEvidence.none) item.evidence.label,
      if (item.evidenceDetail.isNotEmpty) item.evidenceDetail,
      if (item.evidence == ClosureEvidence.none && item.evidenceDetail.isEmpty)
        'Aucune preuve',
    ].join(' · ');
    final label = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(item.displayLabel, style: theme.textTheme.bodyLarge),
        Text(
          detail,
          style: theme.textTheme.bodySmall?.copyWith(
            color: failed ? colors.error : colors.onSurfaceVariant,
          ),
        ),
      ],
    );
    final choice = SegmentedButton<ClosureVerdict>(
      showSelectedIcon: false,
      emptySelectionAllowed: true,
      style: const ButtonStyle(visualDensity: VisualDensity.compact),
      segments: [
        for (final value in ClosureVerdict.values)
          ButtonSegment(value: value, label: Text(value.label)),
      ],
      selected: {?verdict},
      // Recliquer sur le choix en cours le garde : un verdict ne se retire pas.
      onSelectionChanged: onChanged == null
          ? null
          : (selection) {
              if (selection.isNotEmpty) onChanged!(selection.single);
            },
    );
    final marked = Row(
      spacing: 12,
      children: [
        Icon(
          failed && verdict == null
              ? Icons.error_outline_rounded
              : _verdictIcon(verdict),
          size: 20,
          color: failed && verdict == null
              ? colors.error
              : _verdictColor(context, verdict),
        ),
        Expanded(child: label),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) => constraints.maxWidth < 720
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                marked,
                Padding(padding: const EdgeInsets.only(left: 32), child: choice),
              ],
            )
          : Row(
              spacing: 16,
              children: [Expanded(child: marked), choice],
            ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 8),
    child: Text(
      text,
      style: Theme.of(
        context,
      ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
    ),
  );
}

class _EmptyText extends StatelessWidget {
  const _EmptyText(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Text(
      text,
      style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
    ),
  );
}

class _PlainRow extends StatelessWidget {
  const _PlainRow({required this.title, this.detail = ''});

  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.bodyLarge),
        if (detail.isNotEmpty)
          Text(
            detail,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    ),
  );
}

class _RecapLine extends StatelessWidget {
  const _RecapLine(this.text, {required this.icon});

  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      spacing: 10,
      children: [
        Icon(
          icon,
          size: 18,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        Expanded(child: Text(text)),
      ],
    ),
  );
}

/// Répartition des verdicts : une barre et sa légende.
class _VerdictBar extends StatelessWidget {
  const _VerdictBar({required this.counts, this.undecided = 0});

  final Map<ClosureVerdict, int> counts;

  /// Éléments à confirmer, en ambre dans la barre.
  final int undecided;

  @override
  Widget build(BuildContext context) {
    final present = [
      for (final verdict in ClosureVerdict.values)
        if (counts[verdict] case final count? when count > 0) (verdict, count),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              height: 8,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 2,
                children: [
                  for (final (verdict, count) in present)
                    Expanded(
                      flex: count,
                      child: ColoredBox(color: _verdictColor(context, verdict)),
                    ),
                  if (undecided > 0)
                    Expanded(
                      flex: undecided,
                      child: ColoredBox(color: _verdictColor(context, null)),
                    ),
                ],
              ),
            ),
          ),
        ),
        if (present.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 16,
            runSpacing: 4,
            children: [
              for (final (verdict, count) in present)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 6,
                  children: [
                    Icon(
                      _verdictIcon(verdict),
                      size: 16,
                      color: _verdictColor(context, verdict),
                    ),
                    Text(_verdictCount(verdict, count)),
                  ],
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Étape du parcours, avec ce qu'il y reste à faire.
class _StepTab extends StatelessWidget {
  const _StepTab({
    required this.number,
    required this.label,
    required this.detail,
    required this.isCurrent,
    required this.isDone,
    required this.needsAttention,
    required this.onTap,
    super.key,
  });

  final int number;
  final String label;
  final String detail;
  final bool isCurrent;
  final bool isDone;
  final bool needsAttention;

  /// `null` tant que les étapes précédentes ne sont pas réglées.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final foreground = onTap == null
        ? colors.onSurface.withValues(alpha: 0.5)
        : isCurrent
        ? colors.primary
        : colors.onSurface;
    return Semantics(
      button: true,
      enabled: onTap != null,
      selected: isCurrent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 4,
              decoration: BoxDecoration(
                color: isCurrent || isDone
                    ? colors.primary
                    : colors.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    spacing: 4,
                    children: [
                      if (isDone)
                        Icon(Icons.check_rounded, size: 16, color: foreground),
                      Expanded(
                        child: Text(
                          '$number. $label',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: foreground,
                            fontWeight: isCurrent ? FontWeight.w700 : null,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: needsAttention
                          ? _pendingColor(context)
                          : colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// En-tête d'un groupe repliable ; son état se lit sans le déplier.
class _GroupHeader extends StatelessWidget {
  const _GroupHeader({
    required this.icon,
    required this.title,
    required this.summary,
    required this.summaryColor,
    required this.expanded,
    required this.onToggle,
    super.key,
  });

  final IconData icon;
  final String title;
  final String summary;

  /// Couleur d'un résumé qui appelle une action.
  final Color? summaryColor;
  final bool expanded;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    const radius = Radius.circular(9);
    return Padding(
      // Laisse voir la bordure du groupe.
      padding: const EdgeInsets.all(1),
      child: Material(
        color: colors.surfaceContainerLow,
        clipBehavior: Clip.antiAlias,
        borderRadius: BorderRadius.vertical(
          top: radius,
          bottom: expanded ? Radius.zero : radius,
        ),
        child: Semantics(
          button: true,
          expanded: expanded,
          child: InkWell(
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
              child: Row(
                children: [
                  Icon(icon, size: 20, color: colors.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (summary.isNotEmpty) ...[
                    const SizedBox(width: 12),
                    Text(
                      summary,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: summaryColor ?? colors.onSurfaceVariant,
                        fontWeight: summaryColor == null
                            ? null
                            : FontWeight.w700,
                      ),
                    ),
                  ],
                  const SizedBox(width: 8),
                  AnimatedRotation(
                    turns: expanded ? 0.5 : 0,
                    duration: const Duration(milliseconds: 160),
                    child: Icon(
                      Icons.expand_more_rounded,
                      size: 20,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Encadré titré, toujours ouvert.
class _Panel extends StatelessWidget {
  const _Panel({
    required this.icon,
    required this.title,
    required this.children,
  });

  final IconData icon;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        border: Border.all(color: theme.colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            spacing: 12,
            children: [
              Icon(icon, size: 20, color: theme.colorScheme.primary),
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }
}

/// Message qui tient lieu de contenu.
class _Notice extends StatelessWidget {
  const _Notice({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        spacing: 12,
        children: [
          Icon(icon, size: 20, color: colors.onSurfaceVariant),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}

class _CheckLabel extends StatelessWidget {
  const _CheckLabel({
    required this.label,
    required this.value,
    required this.onChanged,
    super.key,
  });

  final String label;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(8),
    onTap: onChanged == null ? null : () => onChanged!(!value),
    child: Padding(
      padding: const EdgeInsets.only(right: 12),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Checkbox(
            value: value,
            onChanged: onChanged == null
                ? null
                : (next) => onChanged!(next ?? false),
          ),
          Flexible(child: Text(label)),
        ],
      ),
    ),
  );
}

class _ErrorNotice extends StatelessWidget {
  const _ErrorNotice(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      key: const ValueKey('closure-error'),
      width: double.infinity,
      color: colors.errorContainer,
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 12),
      child: Text(
        text,
        style: TextStyle(color: colors.onErrorContainer),
      ),
    );
  }
}
