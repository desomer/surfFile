/// Parcours de création d'un projet à partir des domaines applicatifs
/// ([showProjectFromDomainsDialog]) : choisir le patrimoine à reprendre et ce que
/// les features livrées en savent, décrire l'évolution, vérifier.
library;

import 'package:material_ui/material_ui.dart';

import '../models/domain_catalog.dart';
import '../models/implementation_state.dart';
import '../models/spec_forge_project.dart';
import '../services/delivered_feature_importer.dart';
import '../services/domain_project_builder.dart';
import '../services/domain_selection_impact.dart';
import '../services/spec_forge_controller.dart';
import 'feature_closure_view.dart' show formatClosureDate;
import 'wizard_dialog_widgets.dart';
import 'workflow_page_widgets.dart' show workflowPendingColor;

/// Ouvre le parcours. Retourne `true` si le projet a été créé.
Future<bool> showProjectFromDomainsDialog(
  BuildContext context, {
  required SpecForgeController controller,
  String initialName = '',
  String initialIdea = '',
}) async =>
    await showDialog<bool>(
      context: context,
      // Un clic à côté ne doit pas perdre la sélection.
      barrierDismissible: false,
      builder: (_) => _ProjectFromDomainsDialog(
        controller: controller,
        initialName: initialName,
        initialIdea: initialIdea,
      ),
    ) ??
    false;

String _count(int count, String one, String many) =>
    '$count ${count <= 1 ? one : many}';

/// Étapes du parcours.
enum _Step {
  heritage('Patrimoine', 'Que reprenez-vous ?'),
  acquired('Acquis', 'Que savez-vous déjà ?'),
  evolution('Évolution', 'Que voulez-vous changer ?'),
  review('Vérifier', 'Prêt à démarrer ?');

  const _Step(this.label, this.question);

  final String label;
  final String question;
}

/// Amorces de description, pour ne pas partir d'une page blanche.
const List<({IconData icon, String label, String text})> _starters = [
  (
    icon: Icons.add_circle_outline_rounded,
    label: 'Nouvelle fonctionnalité',
    text: 'Permettre aux utilisateurs de ',
  ),
  (
    icon: Icons.auto_fix_high_rounded,
    label: 'Simplifier un parcours',
    text: 'Simplifier le parcours de ',
  ),
  (
    icon: Icons.gavel_rounded,
    label: 'Mise en conformité',
    text: 'Se mettre en conformité avec ',
  ),
  (
    icon: Icons.sync_alt_rounded,
    label: 'Connecter un système',
    text: 'Échanger des données avec ',
  ),
];

class _ProjectFromDomainsDialog extends StatefulWidget {
  const _ProjectFromDomainsDialog({
    required this.controller,
    required this.initialName,
    required this.initialIdea,
  });

  final SpecForgeController controller;
  final String initialName;
  final String initialIdea;

  @override
  State<_ProjectFromDomainsDialog> createState() =>
      _ProjectFromDomainsDialogState();
}

class _ProjectFromDomainsDialogState extends State<_ProjectFromDomainsDialog> {
  late final _name = TextEditingController(text: widget.initialName);
  late final _idea = TextEditingController(text: widget.initialIdea);
  final _ideaFocus = FocusNode();
  final _search = TextEditingController();

  /// Domaines proposés, figés à l'ouverture.
  late final DomainCatalog _catalog = widget.controller.domainCatalog;
  late final List<DomainProjectSource> _sources =
      DomainProjectBuilder.sourcesOf(_catalog);
  late final Map<String, List<DomainProjectSource>> _byDomain = () {
    final result = <String, List<DomainProjectSource>>{};
    for (final source in _sources) {
      result.putIfAbsent(source.key.domainId, () => []).add(source);
    }
    return result;
  }();

  /// Domaines dépliés ; tous le sont au départ si le catalogue est court.
  late final Set<String> _expanded = _sources.length <= 24
      ? _byDomain.keys.toSet()
      : {if (_byDomain.length == 1) _byDomain.keys.first};

  /// Objets choisis par l'utilisateur, sans ceux qu'ils entraînent.
  final _picked = <DomainEntryKey>{};
  Set<DomainEntryKey> _selected = const {};

  /// Pour chaque objet entraîné, le nom d'un objet qui l'exige.
  Map<DomainEntryKey, String> _requiredBy = const {};
  List<List<DomainProjectSource>> _homonyms = const [];

  /// Features qui ont livré les objets sélectionnés.
  List<DeliveredFeatureRef> _delivered = const [];

  /// Features dont l'utilisateur ne veut pas reprendre le contenu.
  final _declined = <DeliveredFeatureKey>{};

  /// Projets lus ; `null` si la feature n'est plus disponible.
  final _projects = <DeliveredFeatureKey, SpecForgeProject?>{};

  /// Ce que chaque feature disponible apporte à la sélection.
  Map<DeliveredFeatureKey, DeliveredContentCounts> _contents = const {};
  bool _loading = false;

  /// Ce qui dépend de la sélection, calculé à la vérification.
  DomainSelectionImpact? _impact;

  /// Features en cours sur les mêmes objets, ou `null` pendant leur recherche.
  List<ConcurrentFeature>? _concurrent;

  _Step _step = _Step.heritage;

  /// Étapes utiles : sans feature livrée, il n'y a pas d'acquis à montrer.
  List<_Step> get _steps => [
    for (final step in _Step.values)
      if (step != _Step.acquired || _delivered.isNotEmpty) step,
  ];

  _Step _stepAt(int offset) {
    final steps = _steps;
    return steps[steps.indexOf(_step) + offset];
  }

  /// Features retenues, de la plus récente à la plus ancienne.
  List<({SpecForgeProject project, String featureId})> get _acquired => [
    for (final ref in _delivered)
      if (!_declined.contains(ref.key))
        if (_projects[ref.key] case final project?)
          (project: project, featureId: ref.key.featureId),
  ];

  bool _onlyExisting = false;
  SpecForgeProject? _preview;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _idea.dispose();
    _ideaFocus.dispose();
    _search.dispose();
    super.dispose();
  }

  bool get _canLeaveHeritage => _selected.isNotEmpty && _homonyms.isEmpty;

  void _toggle(Iterable<DomainEntryKey> keys, bool selected) => setState(() {
    _error = null;
    selected ? _picked.addAll(keys) : _picked.removeAll(keys.toList());
    _selected = DomainProjectBuilder.withReferences(_catalog, _picked);
    _homonyms = DomainProjectBuilder.homonymsOf(_catalog, _selected);
    _requiredBy = {
      for (final source in _sources)
        if (_picked.contains(source.key))
          for (final key in DomainProjectBuilder.withReferences(_catalog, {
            source.key,
          }))
            if (!_picked.contains(key)) key: source.name,
    };
    final entryIds = <String, Set<String>>{};
    for (final key in _selected) {
      entryIds.putIfAbsent(key.domainId, () => {}).add(key.entryId);
    }
    _delivered = DeliveredFeatureImporter.refsOf(_catalog, entryIds);
  });

  /// Lit les features livrées et mesure leur apport à la sélection.
  Future<void> _loadDelivered() async {
    setState(() => _loading = true);
    for (final ref in _delivered) {
      if (_projects.containsKey(ref.key)) continue;
      _projects[ref.key] = await widget.controller.loadDeliveredFeature(
        ref.key,
      );
      if (!mounted) return;
    }
    final base = _build(const []);
    final contents = <DeliveredFeatureKey, DeliveredContentCounts>{};
    for (final ref in _delivered) {
      final project = _projects[ref.key];
      if (project == null) continue;
      try {
        contents[ref.key] = DeliveredContentCounts.of(
          DeliveredFeatureImporter.apply(
            target: base,
            sources: [(project: project, featureId: ref.key.featureId)],
          ),
        );
      } on Object {
        // Contenu incohérent : la création se fera sans lui.
        _projects[ref.key] = null;
      }
    }
    setState(() {
      _contents = contents;
      _loading = false;
    });
  }

  SpecForgeProject _build(
    List<({SpecForgeProject project, String featureId})> acquired,
  ) => DomainProjectBuilder.build(
    catalog: _catalog,
    selection: _picked,
    idea: _idea.text,
    name: _name.text,
    modelPreferences: widget.controller.modelPreferences,
    deliveredFeatures: acquired,
  );

  Future<void> _goTo(_Step step) async {
    if (_submitting || _loading) return;
    if (step != _Step.heritage && !_canLeaveHeritage) return;
    if (_step == _Step.heritage && step != _Step.heritage) {
      if (step == _Step.acquired) setState(() => _step = step);
      try {
        await _loadDelivered();
      } on Object catch (error) {
        if (!mounted) return;
        setState(() {
          _loading = false;
          _step = _Step.heritage;
          _error = error is FormatException
              ? error.message
              : 'Lecture des features impossible : $error';
        });
        return;
      }
      if (!mounted) return;
    }
    setState(() {
      _error = null;
      _step = step;
      if (step != _Step.review) return;
      try {
        _preview = _build(_acquired);
      } on FormatException catch (error) {
        _preview = null;
        _error = error.message;
      }
      _impact = DomainSelectionImpact.of(_catalog, _selected);
      _concurrent = null;
    });
    if (step == _Step.review) await _findConcurrent();
  }

  /// Cherche les autres projets sans bloquer la création : c'est un avis.
  Future<void> _findConcurrent() async {
    final selected = _selected;
    List<ConcurrentFeature> found;
    try {
      found = DomainSelectionImpact.concurrentFeatures(
        _catalog,
        selected,
        await widget.controller.loadAllWorkspaceProjects(),
      );
    } on Object {
      found = const [];
    }
    if (!mounted || !identical(selected, _selected)) return;
    setState(() => _concurrent = found);
  }

  void _applyStarter(String text) {
    final current = _idea.text.trimRight();
    final next = current.isEmpty ? text : '$current\n$text';
    _idea.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
    _ideaFocus.requestFocus();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await widget.controller.createProjectFromDomains(
        selection: _picked,
        idea: _idea.text,
        name: _name.text,
        deliveredFeatures: _acquired,
      );
      if (mounted) Navigator.of(context).pop(true);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = error is FormatException
            ? error.message
            : 'Création impossible : $error';
      });
    }
  }

  @override
  Widget build(BuildContext context) => WizardDialog(
    key: const ValueKey('project-from-domains-dialog'),
    icon: Icons.hub_rounded,
    title: _step.question,
    subtitle: 'Nouveau projet à partir des domaines',
    closeKey: const ValueKey('project-from-domains-close'),
    closeTooltip: 'Fermer sans créer',
    onClose: _submitting ? null : () => Navigator.of(context).pop(false),
    steps: [
      for (final (index, step) in _steps.indexed)
        WizardStepTab(
          key: ValueKey('project-from-domains-step-${step.name}'),
          number: index + 1,
          label: step.label,
          isCurrent: step == _step,
          isDone: step.index < _step.index,
          onTap: step == _Step.heritage || _canLeaveHeritage
              ? () => _goTo(step)
              : null,
        ),
    ],
    bodyBuilder: (context, wide) => AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      layoutBuilder: (current, previous) =>
          Stack(fit: StackFit.expand, children: [...previous, ?current]),
      child: KeyedSubtree(
        key: ValueKey(_step),
        child: switch (_step) {
          _Step.heritage => _heritageStep(context, wide),
          _Step.acquired => _acquiredStep(context),
          _Step.evolution => _evolutionStep(context),
          _Step.review => _reviewStep(context),
        },
      ),
    ),
    footer: _footer(context),
  );

  Widget _footer(BuildContext context) {
    final existing = _sources
        .where((s) => s.isExisting && _selected.contains(s.key))
        .length;
    return WizardFooter(
      messageKey: const ValueKey('project-from-domains-summary'),
      errorKey: const ValueKey('project-from-domains-error'),
      message: _selected.isEmpty
          ? 'Choisissez au moins un objet métier.'
          : '${_count(_selected.length, 'objet', 'objets')}, '
                'dont ${_count(existing, 'existant', 'existants')}',
      error:
          _error ??
          (_homonyms.isEmpty
              ? null
              : DomainProjectBuilder.homonymMessage(_homonyms.first)),
      actions: [
        if (_step != _Step.heritage)
          TextButton(
            key: const ValueKey('project-from-domains-back'),
            onPressed: _submitting ? null : () => _goTo(_stepAt(-1)),
            child: const Text('Précédent'),
          ),
        if (_step == _Step.review)
          FilledButton.icon(
            key: const ValueKey('project-from-domains-create'),
            onPressed: _submitting || _preview == null ? null : _submit,
            icon: _submitting
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.rocket_launch_rounded, size: 18),
            label: const Text('Créer le projet'),
          )
        else
          FilledButton.icon(
            key: const ValueKey('project-from-domains-next'),
            onPressed: _canLeaveHeritage && !_loading
                ? () => _goTo(_stepAt(1))
                : null,
            iconAlignment: IconAlignment.end,
            icon: const Icon(Icons.arrow_forward_rounded, size: 18),
            label: const Text('Continuer'),
          ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // 1. Patrimoine
  // ---------------------------------------------------------------------------

  Widget _heritageStep(BuildContext context, bool wide) {
    final query = _search.text.trim().toLowerCase();
    final visible = {
      for (final MapEntry(key: id, value: sources) in _byDomain.entries)
        id: [
          for (final s in sources)
            if ((!_onlyExisting || s.isExisting) &&
                (query.isEmpty ||
                    s.name.toLowerCase().contains(query) ||
                    s.technicalName.toLowerCase().contains(query) ||
                    s.domainName.toLowerCase().contains(query)))
              s,
        ],
    }..removeWhere((_, sources) => sources.isEmpty);

    final browser = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 18, 24, 10),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('project-from-domains-search'),
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    isDense: true,
                    filled: true,
                    hintText: 'Rechercher un objet ou un domaine',
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    suffixIcon: query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Effacer la recherche',
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () => setState(_search.clear),
                          ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              FilterChip(
                key: const ValueKey('project-from-domains-only-existing'),
                label: const Text('En place seulement'),
                selected: _onlyExisting,
                onSelected: (value) => setState(() => _onlyExisting = value),
              ),
            ],
          ),
        ),
        Expanded(
          child: visible.isEmpty
              ? const WizardEmptyState(
                  icon: Icons.search_off_rounded,
                  title: 'Aucun objet trouvé',
                  message: 'Essayez un autre mot ou retirez le filtre.',
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(24, 4, 24, 20),
                  children: [
                    for (final MapEntry(key: id, value: sources)
                        in visible.entries)
                      _domainCard(
                        context,
                        id,
                        sources,
                        isExpanded: query.isNotEmpty || _expanded.contains(id),
                      ),
                  ],
                ),
        ),
      ],
    );
    if (!wide) return browser;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: browser),
        _basket(context),
      ],
    );
  }

  Widget _domainCard(
    BuildContext context,
    String domainId,
    List<DomainProjectSource> visible, {
    required bool isExpanded,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final all = _byDomain[domainId]!;
    final existing = {
      for (final s in all)
        if (s.isExisting) s.key,
    };
    final selectedCount = all.where((s) => _selected.contains(s.key)).length;
    final allExisting = existing.isNotEmpty && _selected.containsAll(existing);
    final description = _catalog.domains
        .firstWhere((d) => d.id == domainId)
        .description
        .trim();
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: colors.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selectedCount > 0 ? colors.primary : colors.outlineVariant,
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InkWell(
                key: ValueKey('project-from-domains-domain-$domainId'),
                onTap: () => setState(
                  () => isExpanded
                      ? _expanded.remove(domainId)
                      : _expanded.add(domainId),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                  child: Row(
                    children: [
                      WizardIconBadge(
                        icon: Icons.domain_rounded,
                        background: colors.secondaryContainer,
                        foreground: colors.onSecondaryContainer,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              all.first.domainName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (description.isNotEmpty)
                              Text(
                                description,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            const SizedBox(height: 6),
                            _CoverageBar(
                              existing: existing.length,
                              total: all.length,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Tooltip(
                        message: existing.isEmpty
                            ? 'Rien n’est encore en place : choisissez les '
                                  'objets un par un'
                            : 'Tous les objets livrés ou présents dans le code',
                        child: FilledButton.tonalIcon(
                          key: ValueKey('project-from-domains-check-$domainId'),
                          style: FilledButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: existing.isEmpty
                              ? null
                              : () => allExisting
                                    ? _toggle([
                                        for (final s in all) s.key,
                                      ], false)
                                    : _toggle(existing, true),
                          icon: Icon(
                            allExisting
                                ? Icons.remove_done_rounded
                                : Icons.done_all_rounded,
                            size: 16,
                          ),
                          label: Text(
                            allExisting ? 'Tout retirer' : 'Tout l’existant',
                          ),
                        ),
                      ),
                      AnimatedRotation(
                        turns: isExpanded ? 0.5 : 0,
                        duration: const Duration(milliseconds: 180),
                        child: const Padding(
                          padding: EdgeInsets.only(left: 6),
                          child: Icon(Icons.expand_more_rounded),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (isExpanded)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      const gap = 10.0;
                      final columns = (constraints.maxWidth / 250)
                          .floor()
                          .clamp(1, 3);
                      final width =
                          (constraints.maxWidth - gap * (columns - 1)) /
                          columns;
                      return Wrap(
                        spacing: gap,
                        runSpacing: gap,
                        children: [
                          for (final source in visible)
                            SizedBox(
                              width: width,
                              child: _ObjectCard(
                                key: ValueKey(
                                  'project-from-domains-entry-$domainId-'
                                  '${source.key.entryId}',
                                ),
                                source: source,
                                isSelected: _selected.contains(source.key),
                                requiredBy: _requiredBy[source.key],
                                onTap: () => _toggle([
                                  source.key,
                                ], !_picked.contains(source.key)),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Sélection en cours, visible pendant tout le choix.
  Widget _basket(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final chosen = [
      for (final s in _sources)
        if (_selected.contains(s.key)) s,
    ];
    return WizardSelectionPanel(
      emptyMessage:
          'Touchez les objets à faire évoluer. Ceux dont ils dépendent '
          'suivent automatiquement.',
      metrics: [
        WizardMetric(
          value: chosen.where((s) => s.isExisting).length,
          label: 'en place',
          color: colors.primary,
        ),
        WizardMetric(
          value: chosen.where((s) => !s.isExisting).length,
          label: 'à créer',
          color: colors.tertiary,
        ),
      ],
      children: [
        for (final source in chosen)
          _BasketRow(
            source: source,
            requiredBy: _requiredBy[source.key],
            onRemove: _picked.contains(source.key)
                ? () => _toggle([source.key], false)
                : null,
          ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // 2. Acquis
  // ---------------------------------------------------------------------------

  Widget _acquiredStep(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    return WizardReadingColumn(
      children: [
        Text(
          'Ces features ont livré vos objets',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Leurs exigences, parcours, écrans et tests livrés rejoignent le '
          'projet, marqués « Existant ». Si deux features décrivent la même '
          'chose, la plus récente l’emporte.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 16),
        for (final ref in _delivered)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _FeatureCard(
              key: ValueKey(
                'project-from-domains-feature-${ref.key.projectId}-'
                '${ref.key.featureId}',
              ),
              feature: ref,
              content: _contents[ref.key],
              isSelected:
                  _projects[ref.key] != null && !_declined.contains(ref.key),
              onTap: _projects[ref.key] == null
                  ? null
                  : () => setState(
                      () => _declined.contains(ref.key)
                          ? _declined.remove(ref.key)
                          : _declined.add(ref.key),
                    ),
            ),
          ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // 3. Évolution
  // ---------------------------------------------------------------------------

  Widget _evolutionStep(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return WizardReadingColumn(
      children: [
        Text(
          'Décrivez le changement',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Quelques phrases suffisent. L’assistant s’en servira pour cadrer le '
          'projet avec vous.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final starter in _starters)
              ActionChip(
                avatar: Icon(starter.icon, size: 18, color: colors.primary),
                label: Text(starter.label),
                onPressed: () => _applyStarter(starter.text),
              ),
          ],
        ),
        const SizedBox(height: 14),
        TextField(
          key: const ValueKey('project-from-domains-idea'),
          controller: _idea,
          focusNode: _ideaFocus,
          autofocus: true,
          minLines: 6,
          maxLines: 10,
          decoration: InputDecoration(
            filled: true,
            hintText:
                'Ex. Permettre aux clients de retourner un article en ligne, '
                'avec remboursement automatique sous 48 h.',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
          ),
        ),
        const SizedBox(height: 20),
        TextField(
          key: const ValueKey('project-from-domains-name'),
          controller: _name,
          decoration: InputDecoration(
            filled: true,
            labelText: 'Nom du projet / évolution',
            helperText: 'Facultatif : un nom sera proposé à l’étape suivante.',
            prefixIcon: const Icon(Icons.label_outline_rounded),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // 4. Vérifier
  // ---------------------------------------------------------------------------

  /// Autres projets sur les mêmes objets, puis ce qui dépend d'eux.
  List<Widget> _impactPanels(BuildContext context) {
    final impact = _impact;
    final concurrent = _concurrent;
    return [
      if (concurrent == null)
        const Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: LinearProgressIndicator(
            semanticsLabel: 'Recherche des projets en cours',
          ),
        )
      else if (concurrent.isNotEmpty)
        _ImpactPanel(
          key: const ValueKey('project-from-domains-concurrent'),
          icon: Icons.warning_amber_rounded,
          color: workflowPendingColor(context),
          title: concurrent.length == 1
              ? 'Une autre feature en cours touche ces objets'
              : '${concurrent.length} autres features en cours touchent ces '
                    'objets',
          message: 'Coordonnez-vous : vos changements se rencontreront dans le domaine.',
          items: [
            for (final f in concurrent)
              (
                name: '${f.projectName} · ${f.featureLabel}',
                objectNames: f.objectNames,
              ),
          ],
        ),
      if (impact != null && !impact.isEmpty)
        _ImpactPanel(
          key: const ValueKey('project-from-domains-dependents'),
          icon: Icons.account_tree_outlined,
          color: Theme.of(context).colorScheme.primary,
          title: 'Ce qui dépend de ces objets',
          message: [
            if (impact.useCases.isNotEmpty)
              _count(impact.useCases.length, 'cas d’usage', 'cas d’usage'),
            if (impact.endpoints.isNotEmpty)
              _count(
                impact.endpoints.length,
                'point d’entrée',
                'points d’entrée',
              ),
            if (impact.objects.isNotEmpty)
              _count(
                impact.objects.length,
                'objet non repris',
                'objets non repris',
              ),
          ].join(', '),
          items: [...impact.useCases, ...impact.endpoints, ...impact.objects],
        ),
    ];
  }

  Widget _reviewStep(BuildContext context) {
    final preview = _preview;
    if (preview == null) {
      return const WizardEmptyState(
        icon: Icons.error_outline_rounded,
        title: 'Projet impossible à préparer',
        message: 'Revenez à la sélection pour la corriger.',
      );
    }
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final feature = preview.activeFeature;
    final acquired = DeliveredContentCounts.of(preview);
    final existing = preview.businessObjects
        .where(
          (o) =>
              feature.implementationStateOf(o.id) ==
              ImplementationState.existing,
        )
        .length;
    return WizardReadingColumn(
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      preview.name,
                      key: const ValueKey('project-from-domains-review-name'),
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Modifier le nom ou la description',
                    onPressed: () => _goTo(_Step.evolution),
                    icon: const Icon(Icons.edit_outlined, size: 20),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                preview.initialIdea,
                maxLines: 5,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: WizardMetric(
                value: existing,
                label: 'objets existants',
                color: colors.primary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: WizardMetric(
                value: preview.businessObjects.length - existing,
                label: 'objets à créer',
                color: colors.tertiary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: WizardMetric(
                value: preview.businessRules.length,
                label: 'règles de gestion',
                color: colors.secondary,
              ),
            ),
          ],
        ),
        if (!acquired.isEmpty) ...[
          const SizedBox(height: 16),
          Text(
            'Repris des features livrées',
            style: theme.textTheme.labelLarge?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          _ContentChips(content: acquired),
        ],
        const SizedBox(height: 20),
        for (final sources in _byDomain.values)
          if (sources.any((s) => _selected.contains(s.key))) ...[
            Text(
              sources.first.domainName,
              style: theme.textTheme.labelLarge?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final source in sources)
                  if (_selected.contains(source.key))
                    Chip(
                      avatar: Icon(
                        source.isExisting
                            ? Icons.check_circle_rounded
                            : Icons.add_circle_outline_rounded,
                        size: 18,
                        color: source.isExisting
                            ? colors.primary
                            : colors.tertiary,
                      ),
                      label: Text(source.name),
                    ),
              ],
            ),
            const SizedBox(height: 16),
          ],
        ..._impactPanels(context),
        const SizedBox(height: 4),
        const WizardAssurance(
          icon: Icons.shield_outlined,
          text: 'Vos domaines ne sont pas modifiés par cette création.',
        ),
        const WizardAssurance(
          icon: Icons.savings_outlined,
          text: 'L’existant ne compte pas dans le chiffrage du projet.',
        ),
        const WizardAssurance(
          icon: Icons.edit_note_rounded,
          text: 'Un élément existant que vous modifiez passe à « À modifier ».',
        ),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// Éléments d'interface
// -----------------------------------------------------------------------------

/// Part du domaine déjà en place.
class _CoverageBar extends StatelessWidget {
  const _CoverageBar({required this.existing, required this.total});

  final int existing;
  final int total;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Row(
      children: [
        SizedBox(
          width: 90,
          child: LinearProgressIndicator(
            value: total == 0 ? 0 : existing / total,
            minHeight: 6,
            borderRadius: BorderRadius.circular(3),
            backgroundColor: colors.surfaceContainerHighest,
          ),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            '$existing sur ${_count(total, 'objet', 'objets')} en place',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

/// Objet métier à choisir.
class _ObjectCard extends StatelessWidget {
  const _ObjectCard({
    required this.source,
    required this.isSelected,
    required this.requiredBy,
    required this.onTap,
    super.key,
  });

  final DomainProjectSource source;
  final bool isSelected;

  /// Objet qui l'entraîne : il ne peut alors pas être retiré seul.
  final String? requiredBy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final muted = theme.textTheme.labelSmall?.copyWith(
      color: colors.onSurfaceVariant,
    );
    final isRequired = requiredBy != null;
    return Semantics(
      button: true,
      checked: isSelected,
      child: Material(
        color: isSelected
            ? Color.alphaBlend(
                colors.primary.withValues(alpha: 0.1),
                colors.surface,
              )
            : colors.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: isSelected ? colors.primary : colors.outlineVariant,
            width: isSelected ? 1.5 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: isRequired ? null : onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        source.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Icon(
                      isRequired
                          ? Icons.link_rounded
                          : (isSelected
                                ? Icons.check_circle_rounded
                                : Icons.radio_button_unchecked_rounded),
                      size: 20,
                      color: isSelected ? colors.primary : colors.outline,
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    _count(source.attributesCount, 'attribut', 'attributs'),
                    if (source.rulesCount > 0)
                      _count(source.rulesCount, 'règle', 'règles'),
                  ].join(' · '),
                  style: muted,
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _StatePill(source: source),
                    if (isRequired) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Requis par $requiredBy',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: muted,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// État de l'objet, avec ce qui le justifie.
class _StatePill extends StatelessWidget {
  const _StatePill({required this.source});

  final DomainProjectSource source;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final (background, foreground) = source.isExisting
        ? (colors.primaryContainer, colors.onPrimaryContainer)
        : (colors.tertiaryContainer, colors.onTertiaryContainer);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        source.stateReason,
        style: theme.textTheme.labelSmall?.copyWith(
          color: foreground,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// Feature livrée dont le contenu peut être repris.
class _FeatureCard extends StatelessWidget {
  const _FeatureCard({
    required this.feature,
    required this.content,
    required this.isSelected,
    required this.onTap,
    super.key,
  });

  final DeliveredFeatureRef feature;

  /// Apport de la feature, ou `null` si elle n'est plus disponible.
  final DeliveredContentCounts? content;
  final bool isSelected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: colors.onSurfaceVariant,
    );
    final content = this.content;
    return Semantics(
      button: true,
      checked: isSelected,
      enabled: onTap != null,
      child: Material(
        color: isSelected
            ? Color.alphaBlend(
                colors.primary.withValues(alpha: 0.08),
                colors.surface,
              )
            : colors.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: isSelected ? colors.primary : colors.outlineVariant,
            width: isSelected ? 1.5 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                WizardIconBadge(
                  icon: Icons.flag_rounded,
                  background: colors.secondaryContainer,
                  foreground: colors.onSecondaryContainer,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        feature.featureLabel,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [
                          if (feature.projectName.isNotEmpty)
                            feature.projectName,
                          'livrée le ${formatClosureDate(feature.deliveredAt)}',
                          feature.objectNames.join(', '),
                        ].join(' · '),
                        style: muted,
                      ),
                      const SizedBox(height: 10),
                      if (content == null)
                        Text(
                          'Indisponible : son projet est introuvable ou elle a '
                          'été rouverte.',
                          style: muted,
                        )
                      else if (content.isEmpty)
                        Text('Rien de plus que ses objets.', style: muted)
                      else
                        _ContentChips(content: content),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Icon(
                  onTap == null
                      ? Icons.link_off_rounded
                      : (isSelected
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_unchecked_rounded),
                  color: isSelected ? colors.primary : colors.outline,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Avertissement ou information sur l'entourage des objets choisis.
class _ImpactPanel extends StatefulWidget {
  const _ImpactPanel({
    required this.icon,
    required this.color,
    required this.title,
    required this.message,
    required this.items,
    super.key,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String message;
  final List<DependentItem> items;

  @override
  State<_ImpactPanel> createState() => _ImpactPanelState();
}

class _ImpactPanelState extends State<_ImpactPanel> {
  static const _preview = 4;
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final items = _all ? widget.items : widget.items.take(_preview);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: colors.onSurfaceVariant,
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: widget.color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(widget.icon, color: widget.color),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(widget.message, style: muted),
                const SizedBox(height: 8),
                for (final item in items)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Text.rich(
                      TextSpan(
                        text: item.name,
                        style: theme.textTheme.bodyMedium,
                        children: [
                          TextSpan(
                            text: '  ${item.objectNames.join(', ')}',
                            style: muted,
                          ),
                        ],
                      ),
                    ),
                  ),
                if (widget.items.length > _preview)
                  TextButton(
                    onPressed: () => setState(() => _all = !_all),
                    child: Text(
                      _all
                          ? 'Réduire'
                          : 'Voir les ${widget.items.length - _preview} autres',
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Volume repris, par nature.
class _ContentChips extends StatelessWidget {
  const _ContentChips({required this.content});

  final DeliveredContentCounts content;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (icon, count, one, many) in [
          (
            Icons.checklist_rounded,
            content.requirements,
            'exigence',
            'exigences',
          ),
          (Icons.route_rounded, content.journeys, 'parcours', 'parcours'),
          (Icons.web_rounded, content.screens, 'écran', 'écrans'),
          (Icons.science_outlined, content.tests, 'test', 'tests'),
          (
            Icons.menu_book_rounded,
            content.vocabulary,
            'acteur ou terme',
            'acteurs et termes',
          ),
        ])
          if (count > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: colors.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 15, color: colors.primary),
                  const SizedBox(width: 6),
                  Text(
                    _count(count, one, many),
                    style: theme.textTheme.labelMedium,
                  ),
                ],
              ),
            ),
      ],
    );
  }
}

class _BasketRow extends StatelessWidget {
  const _BasketRow({
    required this.source,
    required this.requiredBy,
    required this.onRemove,
  });

  final DomainProjectSource source;
  final String? requiredBy;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return SizedBox(
      height: 46,
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: source.isExisting ? colors.primary : colors.tertiary,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  source.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium,
                ),
                Text(
                  requiredBy == null
                      ? source.domainName
                      : 'Requis par $requiredBy',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (onRemove != null)
            IconButton(
              tooltip: 'Retirer ${source.name}',
              visualDensity: VisualDensity.compact,
              onPressed: onRemove,
              icon: const Icon(Icons.close_rounded, size: 16),
            ),
        ],
      ),
    );
  }
}
