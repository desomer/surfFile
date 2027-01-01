/// Boîtes de dialogue d'import et de synchronisation 3-voies d'objets métiers
/// depuis une autre Feature du projet ou un domaine Design
/// ([ImportSyncBusinessObjectsDialog], [CrossFeatureImpactDetailsDialog]).
library;

import 'package:material_ui/material_ui.dart';

import '../../models/domain_catalog.dart';
import '../../models/feature_object_sync_baseline.dart';
import '../../models/spec_coherence_issue.dart';
import '../../models/spec_forge_project.dart';
import '../../models/spec_initiative.dart';
import '../../services/cross_feature_object_analyzer.dart';
import '../../services/feature_object_sync_engine.dart';
import '../../services/spec_design_merge_engine.dart';
import '../../services/spec_forge_controller.dart';
import '../spec_anomaly_dialog.dart';
import '../wizard_dialog_widgets.dart';

/// Cible de synchronisation inter-features sélectionnée depuis [CrossFeatureImpactDetailsDialog].
typedef CrossFeatureSyncRequest = ({
  String featureId,
  String objectIdOrTechName,
});

/// Construit un résumé français concis d'un [FeatureObjectSyncResult] pour notification (`SnackBar`).
String formatFeatureObjectSyncSummary(FeatureObjectSyncResult result) {
  final parts = <String>[];
  final imported = result.importedObjectIds.length;
  final merged = result.mergedObjectIds.length;
  final overwritten = result.overwrittenObjectIds.length;
  final skipped = result.skippedObjectNames.length;

  if (imported > 0) {
    parts.add('$imported objet(s) importé(s)');
  }
  if (merged > 0) {
    parts.add(
      merged == 1 ? '1 fusionné en 3-voies' : '$merged fusionnés en 3-voies',
    );
  }
  if (overwritten > 0) {
    parts.add(
      overwritten == 1
          ? '1 remplacé depuis la source'
          : '$overwritten remplacés depuis la source',
    );
  }
  if (skipped > 0) {
    parts.add('$skipped ignoré(s)');
  }
  if (parts.isEmpty) {
    return 'Aucune modification appliquée (objet(s) déjà aligné(s)).';
  }
  return '${parts.join(', ')}.';
}

/// Modale d'import et de re-synchronisation 3-voies d'objets métiers vers la
/// Feature active depuis une autre Feature du portefeuille ou un domaine Design.
class ImportSyncBusinessObjectsDialog extends StatefulWidget {
  /// Crée la modale d'import et de synchronisation d'objets métiers.
  const ImportSyncBusinessObjectsDialog({
    required this.controller,
    this.initialSourceKind,
    this.initialSourceFeatureId,
    this.initialSourceDomainId,
    this.preselectedObjectIdOrTechName,
    super.key,
  });

  /// Contrôleur portant le projet courant et le catalogue de domaines Design.
  final SpecForgeController controller;

  /// Mode de source présélectionné à l'ouverture, le cas échéant.
  final ObjectSyncSourceKind? initialSourceKind;

  /// Identifiant de la Feature sœur source présélectionnée, le cas échéant.
  final String? initialSourceFeatureId;

  /// Identifiant du domaine fonctionnel Design présélectionné, le cas échéant.
  final String? initialSourceDomainId;

  /// Identifiant ou `technicalName` d'un objet candidat à pré-cocher à l'ouverture.
  final String? preselectedObjectIdOrTechName;

  /// Affiche la modale et retourne le [FeatureObjectSyncResult] exécuté, ou `null` en cas d'annulation.
  static Future<FeatureObjectSyncResult?> show(
    BuildContext context, {
    required SpecForgeController controller,
    ObjectSyncSourceKind? initialSourceKind,
    String? initialSourceFeatureId,
    String? initialSourceDomainId,
    String? preselectedObjectIdOrTechName,
  }) => showDialog<FeatureObjectSyncResult>(
    context: context,
    // Un clic à côté ne doit pas perdre la sélection.
    barrierDismissible: false,
    builder: (_) => ImportSyncBusinessObjectsDialog(
      controller: controller,
      initialSourceKind: initialSourceKind,
      initialSourceFeatureId: initialSourceFeatureId,
      initialSourceDomainId: initialSourceDomainId,
      preselectedObjectIdOrTechName: preselectedObjectIdOrTechName,
    ),
  );

  @override
  State<ImportSyncBusinessObjectsDialog> createState() =>
      _ImportSyncBusinessObjectsDialogState();
}

/// Étapes de la synchronisation.
enum _SyncStep {
  source('Source', 'D’où viennent-ils ?'),
  objects('Objets', 'Lesquels reprenez-vous ?'),
  review('Vérifier', 'Prêt à synchroniser ?');

  const _SyncStep(this.label, this.question);

  final String label;
  final String question;
}

class _SyncCandidateDraft {
  bool checked = false;
  FeatureObjectSyncResolution resolution =
      FeatureObjectSyncResolution.smartMerge;
}

class _ImportSyncBusinessObjectsDialogState
    extends State<ImportSyncBusinessObjectsDialog> {
  final TextEditingController _filterCtrl = TextEditingController();
  final Map<String, _SyncCandidateDraft> _draftsByScopeKey =
      <String, _SyncCandidateDraft>{};

  late ObjectSyncSourceKind _sourceKind;
  String? _selectedFeatureId;
  String? _selectedDomainId;
  bool _includeDtos = false;
  String _filterQuery = '';
  _SyncStep _step = _SyncStep.source;
  bool _submitting = false;
  String? _errorMessage;

  Object? _candidatesInputs;
  List<FeatureObjectSyncCandidate> _candidates = const [];
  final Map<String, FeatureObjectSyncPreview?> _probes = {};

  SpecForgeProject? get _project => widget.controller.project;
  List<FunctionalDomain> get _domains =>
      widget.controller.domainCatalog.domains;

  static List<SpecFeatureSpec> _siblingFeaturesOf(SpecForgeProject project) => [
    for (final f in project.allFeatures)
      if (f.id != project.activeFeatureId && !f.effectiveStatus.isExcluded) f,
  ];

  static bool _domainHasContracts(FunctionalDomain domain) =>
      domain.contracts?.groups.any((g) => g.children.isNotEmpty) ?? false;

  static int _domainEntryCount(FunctionalDomain domain) {
    final contracts = domain.contracts;
    if (contracts == null) return 0;
    return contracts.groups.fold<int>(0, (sum, g) => sum + g.children.length);
  }

  @override
  void initState() {
    super.initState();
    final project = _project;
    final siblings = project == null
        ? const <SpecFeatureSpec>[]
        : _siblingFeaturesOf(project);
    final domains = _domains;

    final requestedFeatId = widget.initialSourceFeatureId?.trim();
    if (requestedFeatId != null &&
        siblings.any((f) => f.id == requestedFeatId)) {
      _selectedFeatureId = requestedFeatId;
    } else {
      _selectedFeatureId =
          siblings.where((f) => f.businessObjects.isNotEmpty).firstOrNull?.id ??
          siblings.firstOrNull?.id;
    }

    final requestedDomId = widget.initialSourceDomainId?.trim();
    if (requestedDomId != null && domains.any((d) => d.id == requestedDomId)) {
      _selectedDomainId = requestedDomId;
    } else {
      _selectedDomainId =
          domains.where(_domainHasContracts).firstOrNull?.id ??
          domains.firstOrNull?.id;
    }

    if (widget.initialSourceKind != null) {
      _sourceKind = widget.initialSourceKind!;
    } else if (requestedDomId != null && requestedDomId.isNotEmpty) {
      _sourceKind = ObjectSyncSourceKind.designDomain;
    } else if (requestedFeatId != null && requestedFeatId.isNotEmpty) {
      _sourceKind = ObjectSyncSourceKind.feature;
    } else if (siblings.any((f) => f.businessObjects.isNotEmpty)) {
      _sourceKind = ObjectSyncSourceKind.feature;
    } else if (domains.any(_domainHasContracts)) {
      _sourceKind = ObjectSyncSourceKind.designDomain;
    } else if (siblings.isNotEmpty) {
      _sourceKind = ObjectSyncSourceKind.feature;
    } else {
      _sourceKind = ObjectSyncSourceKind.designDomain;
    }

    _applyPreselectionIfNeeded(project);

    // Une source demandée, ou seule possible, n'a pas à être choisie ; un objet
    // demandé mène droit au bilan.
    final sourceCount =
        siblings.where((f) => f.businessObjects.isNotEmpty).length +
        domains.where(_domainHasContracts).length;
    final isSourceRequested = _sourceKind == ObjectSyncSourceKind.feature
        ? requestedFeatId != null && requestedFeatId == _selectedFeatureId
        : requestedDomId != null && requestedDomId == _selectedDomainId;
    if (_draftsByScopeKey.values.any((draft) => draft.checked)) {
      _step = _SyncStep.review;
    } else if (isSourceRequested || sourceCount == 1) {
      _step = _SyncStep.objects;
    }
  }

  void _applyPreselectionIfNeeded(SpecForgeProject? project) {
    final needle = widget.preselectedObjectIdOrTechName?.trim() ?? '';
    if (project == null || needle.isEmpty) return;

    var candidates = _currentCandidates(project);
    var matched = _findCandidateMatching(candidates, needle);
    if (matched == null &&
        _sourceKind == ObjectSyncSourceKind.designDomain &&
        !_includeDtos &&
        _selectedDomainId != null) {
      final domain = _domains
          .where((d) => d.id == _selectedDomainId)
          .firstOrNull;
      if (domain != null) {
        final expanded = FeatureObjectSyncEngine.listCandidatesFromDesignDomain(
          domain: domain,
          catalog: widget.controller.domainCatalog,
          project: project,
          modelPreferences: widget.controller.modelPreferences,
          includeDtosAndMessages: true,
        );
        final dtoMatch = _findCandidateMatching(expanded, needle);
        if (dtoMatch != null) {
          _includeDtos = true;
          candidates = expanded;
          matched = dtoMatch;
        }
      }
    }

    if (matched != null) {
      _draftFor(matched).checked = true;
    }
  }

  static FeatureObjectSyncCandidate? _findCandidateMatching(
    List<FeatureObjectSyncCandidate> pool,
    String needle,
  ) {
    final lower = needle.toLowerCase();
    for (final c in pool) {
      if (c.id == needle ||
          c.sourceEntryId == needle ||
          c.rawObject.id == needle) {
        return c;
      }
    }
    for (final c in pool) {
      if (c.id.toLowerCase() == lower ||
          c.sourceEntryId.toLowerCase() == lower ||
          c.rawObject.id.toLowerCase() == lower ||
          c.rawObject.technicalName.toLowerCase() == lower) {
        return c;
      }
    }
    return null;
  }

  @override
  void dispose() {
    _filterCtrl.dispose();
    super.dispose();
  }

  String _scopeKeyFor(FeatureObjectSyncCandidate candidate) =>
      '${candidate.sourceKind.name}:${candidate.sourceFeatureId}:'
      '${candidate.sourceDomainId}:${candidate.id}';

  _SyncCandidateDraft _draftFor(FeatureObjectSyncCandidate candidate) =>
      _draftsByScopeKey.putIfAbsent(
        _scopeKeyFor(candidate),
        _SyncCandidateDraft.new,
      );

  List<FeatureObjectSyncCandidate> _currentCandidates(
    SpecForgeProject project,
  ) {
    switch (_sourceKind) {
      case ObjectSyncSourceKind.feature:
        final featId = _selectedFeatureId;
        if (featId == null || featId.isEmpty) {
          return const <FeatureObjectSyncCandidate>[];
        }
        return FeatureObjectSyncEngine.listCandidatesFromFeature(
          project: project,
          sourceFeatureId: featId,
        );
      case ObjectSyncSourceKind.designDomain:
        final domId = _selectedDomainId;
        if (domId == null || domId.isEmpty) {
          return const <FeatureObjectSyncCandidate>[];
        }
        final domain = _domains.where((d) => d.id == domId).firstOrNull;
        if (domain == null) {
          return const <FeatureObjectSyncCandidate>[];
        }
        return FeatureObjectSyncEngine.listCandidatesFromDesignDomain(
          domain: domain,
          catalog: widget.controller.domainCatalog,
          project: project,
          modelPreferences: widget.controller.modelPreferences,
          includeDtosAndMessages: _includeDtos,
        );
    }
  }

  List<FeatureObjectSyncCandidate> _filterCandidates(
    List<FeatureObjectSyncCandidate> all,
  ) {
    final q = _filterQuery.trim().toLowerCase();
    if (q.isEmpty) return all;
    return all
        .where(
          (c) =>
              c.rawObject.name.toLowerCase().contains(q) ||
              c.rawObject.technicalName.toLowerCase().contains(q) ||
              c.rawObject.description.toLowerCase().contains(q) ||
              c.contractType.toLowerCase().contains(q),
        )
        .toList();
  }

  List<FeatureObjectSyncChoice> _selectedChoicesFor(
    List<FeatureObjectSyncCandidate> candidates,
  ) => <FeatureObjectSyncChoice>[
    for (final c in candidates)
      if (_draftFor(c).checked) c.toChoice(resolution: _draftFor(c).resolution),
  ];

  Future<void> _submit(List<FeatureObjectSyncChoice> choices) async {
    if (_submitting || choices.isEmpty) return;
    setState(() {
      _submitting = true;
      _errorMessage = null;
    });
    try {
      final result = await widget.controller
          .syncBusinessObjectsIntoActiveFeature(choices);
      if (!mounted) return;
      Navigator.of(context).pop(result);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _errorMessage = _messageOf(error);
      });
    }
  }

  // ---------------------------------------------------------------------------
  // Données affichées
  // ---------------------------------------------------------------------------

  /// Candidats de la source choisie. Les relire à chaque frappe coûterait cher
  /// sur un grand domaine : ils ne le sont que si l'une de leurs entrées change.
  List<FeatureObjectSyncCandidate> _candidatesOf(SpecForgeProject project) {
    final inputs = (
      project,
      widget.controller.domainCatalog,
      widget.controller.modelPreferences,
      _sourceKind,
      _selectedFeatureId,
      _selectedDomainId,
      _includeDtos,
    );
    if (_candidatesInputs != inputs) {
      _candidatesInputs = inputs;
      _candidates = _currentCandidates(project);
      _probes.clear();
    }
    return _candidates;
  }

  /// Effet de [candidate] pris seul : il suffit à dire s'il est nouveau. Le bilan
  /// évalue, lui, toute la sélection ensemble.
  FeatureObjectSyncPreview? _probeOf(FeatureObjectSyncCandidate candidate) =>
      _probes.putIfAbsent(candidate.id, () {
        try {
          return widget.controller
              .previewBusinessObjectSyncIntoActiveFeature([
                candidate.toChoice(),
              ])
              .where((p) => p.choice.sourceObjectKey == candidate.id)
              .firstOrNull;
        } on Object {
          return null;
        }
      });

  /// Effets de toute la sélection, ou l'erreur qui empêche de les évaluer.
  (Map<String, FeatureObjectSyncPreview>, String?) _reviewOf(
    List<FeatureObjectSyncChoice> choices,
  ) {
    if (choices.isEmpty) return (const {}, null);
    try {
      return (
        {
          for (final preview
              in widget.controller.previewBusinessObjectSyncIntoActiveFeature(
                choices,
              ))
            preview.choice.sourceObjectKey: preview,
        },
        null,
      );
    } on Object catch (error) {
      return (const {}, _messageOf(error));
    }
  }

  static String _messageOf(Object error) => switch (error) {
    FormatException(:final message) => message,
    StateError(:final message) => message,
    _ => '$error',
  };

  static String _count(int count, String one, String many) =>
      '$count ${count <= 1 ? one : many}';

  void _goTo(_SyncStep step) => setState(() {
    _step = step;
    _errorMessage = null;
  });

  void _chooseSource(ObjectSyncSourceKind kind, String id) => setState(() {
    _sourceKind = kind;
    if (kind == ObjectSyncSourceKind.feature) {
      _selectedFeatureId = id;
    } else {
      _selectedDomainId = id;
    }
    _filterCtrl.clear();
    _filterQuery = '';
    _errorMessage = null;
    _step = _SyncStep.objects;
  });

  void _setChecked(
    Iterable<FeatureObjectSyncCandidate> candidates, {
    required bool checked,
  }) => setState(() {
    for (final candidate in candidates) {
      _draftFor(candidate).checked = checked;
    }
    _errorMessage = null;
  });

  void _setResolution(
    Iterable<FeatureObjectSyncCandidate> candidates,
    FeatureObjectSyncResolution resolution,
  ) => setState(() {
    for (final candidate in candidates) {
      _draftFor(candidate).resolution = resolution;
    }
    _errorMessage = null;
  });

  // ---------------------------------------------------------------------------
  // Cadre
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final project = _project;
      if (project == null) return const SizedBox.shrink();
      final candidates = _candidatesOf(project);
      final chosen = [
        for (final candidate in candidates)
          if (_draftFor(candidate).checked) candidate,
      ];
      // La source peut changer sous la fenêtre : on ne reste pas sur un bilan vide.
      final step = _step == _SyncStep.review && chosen.isEmpty
          ? _SyncStep.objects
          : _step;
      final choices = _selectedChoicesFor(candidates);
      final (previews, reviewError) = step == _SyncStep.review
          ? _reviewOf(choices)
          : (const <String, FeatureObjectSyncPreview>{}, null);

      return WizardDialog(
        key: const ValueKey('import-sync-business-objects-dialog'),
        icon: Icons.sync_alt_rounded,
        title: step.question,
        subtitle:
            'Importer ou synchroniser des objets métier vers '
            '${project.activeFeature.displayLabel}',
        closeKey: const ValueKey('import-sync-cancel-btn'),
        closeTooltip: 'Fermer sans synchroniser',
        onClose: _submitting ? null : () => Navigator.of(context).pop(),
        steps: [
          for (final value in _SyncStep.values)
            WizardStepTab(
              key: ValueKey('import-sync-step-${value.name}'),
              number: value.index + 1,
              label: value.label,
              isCurrent: value == step,
              isDone: value.index < step.index,
              onTap:
                  _submitting ||
                      (value == _SyncStep.objects && candidates.isEmpty) ||
                      (value == _SyncStep.review && chosen.isEmpty)
                  ? null
                  : () => _goTo(value),
            ),
        ],
        bodyBuilder: (context, wide) => switch (step) {
          _SyncStep.source => _buildSources(context, project),
          _SyncStep.objects => _buildObjects(
            context,
            project,
            candidates,
            chosen,
            wide: wide,
          ),
          _SyncStep.review => _buildReview(context, project, chosen, previews),
        },
        footer: WizardFooter(
          error: _errorMessage ?? reviewError,
          message: switch (step) {
            _SyncStep.source => 'Choisissez une feature ou un domaine.',
            _SyncStep.objects =>
              chosen.isEmpty
                  ? 'Choisissez au moins un objet métier.'
                  : _count(
                      chosen.length,
                      'objet sélectionné',
                      'objets sélectionnés',
                    ),
            _SyncStep.review =>
              'Rien n’est enregistré avant la synchronisation.',
          },
          actions: [
            if (step != _SyncStep.source)
              TextButton(
                key: const ValueKey('import-sync-back-btn'),
                onPressed: _submitting
                    ? null
                    : () => _goTo(_SyncStep.values[step.index - 1]),
                child: const Text('Précédent'),
              ),
            if (step == _SyncStep.review)
              FilledButton.icon(
                key: const ValueKey('import-sync-submit-btn'),
                onPressed: _submitting || reviewError != null
                    ? null
                    : () => _submit(choices),
                icon: _submitting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.download_done_rounded, size: 18),
                label: Text('Synchroniser (${chosen.length})'),
              )
            else
              FilledButton.icon(
                key: const ValueKey('import-sync-next-btn'),
                onPressed:
                    (step == _SyncStep.source ? candidates : chosen).isEmpty
                    ? null
                    : () => _goTo(_SyncStep.values[step.index + 1]),
                iconAlignment: IconAlignment.end,
                icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                label: const Text('Continuer'),
              ),
          ],
        ),
      );
    },
  );

  // ---------------------------------------------------------------------------
  // 1. Source
  // ---------------------------------------------------------------------------

  Widget _buildSources(BuildContext context, SpecForgeProject project) {
    final siblings = _siblingFeaturesOf(project);
    final domains = _domains;
    if (siblings.isEmpty && domains.isEmpty) {
      return const WizardEmptyState(
        icon: Icons.inbox_outlined,
        title: 'Aucune source disponible',
        message:
            'Ajoutez une autre feature au projet ou un domaine au SI pour en '
            'reprendre les objets métier.',
      );
    }
    final theme = Theme.of(context);
    Widget title(String text) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        text,
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
    );
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (siblings.isNotEmpty) ...[
            title('Les autres features du projet'),
            WizardCardGrid(
              minCardWidth: 320,
              children: [
                for (final feature in siblings)
                  _SourceCard(
                    key: ValueKey('import-sync-source-${feature.id}'),
                    icon: Icons.auto_awesome_motion_rounded,
                    title: feature.displayLabel,
                    detail: feature.businessObjects.isEmpty
                        ? 'Aucun objet métier'
                        : _count(
                            feature.businessObjects.length,
                            'objet métier',
                            'objets métier',
                          ),
                    badge: _FeatureStatusBadge(status: feature.effectiveStatus),
                    isSelected:
                        _sourceKind == ObjectSyncSourceKind.feature &&
                        feature.id == _selectedFeatureId,
                    onTap: feature.businessObjects.isEmpty
                        ? null
                        : () => _chooseSource(
                            ObjectSyncSourceKind.feature,
                            feature.id,
                          ),
                  ),
              ],
            ),
          ],
          if (siblings.isNotEmpty && domains.isNotEmpty)
            const SizedBox(height: 22),
          if (domains.isNotEmpty) ...[
            title('Les domaines du SI'),
            WizardCardGrid(
              minCardWidth: 320,
              children: [
                for (final domain in domains)
                  _SourceCard(
                    key: ValueKey('import-sync-source-${domain.id}'),
                    icon: Icons.domain_rounded,
                    title: domain.isActive
                        ? domain.name
                        : '${domain.name} (inactif)',
                    detail: _domainHasContracts(domain)
                        ? _count(
                            _domainEntryCount(domain),
                            'contrat',
                            'contrats',
                          )
                        : 'Aucun contrat',
                    isSelected:
                        _sourceKind == ObjectSyncSourceKind.designDomain &&
                        domain.id == _selectedDomainId,
                    onTap: _domainHasContracts(domain)
                        ? () => _chooseSource(
                            ObjectSyncSourceKind.designDomain,
                            domain.id,
                          )
                        : null,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 2. Objets
  // ---------------------------------------------------------------------------

  Widget _buildObjects(
    BuildContext context,
    SpecForgeProject project,
    List<FeatureObjectSyncCandidate> candidates,
    List<FeatureObjectSyncCandidate> chosen, {
    required bool wide,
  }) {
    final visible = _filterCandidates(candidates);
    final browser = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 18, 24, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              _buildSourceReminder(context, project),
              TextField(
                key: const ValueKey('import-sync-filter-field'),
                controller: _filterCtrl,
                onChanged: (value) => setState(() => _filterQuery = value),
                decoration: InputDecoration(
                  isDense: true,
                  filled: true,
                  hintText: 'Rechercher un objet métier',
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  suffixIcon: _filterQuery.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Effacer la recherche',
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () {
                            _filterCtrl.clear();
                            setState(() => _filterQuery = '');
                          },
                        ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (_sourceKind == ObjectSyncSourceKind.designDomain)
                    FilterChip(
                      key: const ValueKey('import-sync-include-dtos-checkbox'),
                      selected: _includeDtos,
                      label: const Text('Avec les DTO et messages'),
                      onSelected: (value) =>
                          setState(() => _includeDtos = value),
                    ),
                  TextButton(
                    key: const ValueKey('import-sync-select-all-btn'),
                    onPressed: visible.isEmpty
                        ? null
                        : () => _setChecked(visible, checked: true),
                    child: Text('Tout choisir (${visible.length})'),
                  ),
                  TextButton(
                    key: const ValueKey('import-sync-clear-all-btn'),
                    onPressed: chosen.isEmpty
                        ? null
                        : () => _setChecked(candidates, checked: false),
                    child: const Text('Tout retirer'),
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: visible.isEmpty
              ? WizardEmptyState(
                  icon: Icons.search_off_rounded,
                  title: 'Aucun objet à proposer',
                  message: candidates.isNotEmpty
                      ? 'Essayez un autre mot.'
                      : _sourceKind == ObjectSyncSourceKind.designDomain &&
                            !_includeDtos
                      ? 'Ce domaine ne contient peut-être que des DTO et des '
                            'messages : affichez-les ci-dessus.'
                      : 'Choisissez une autre source.',
                )
              : LayoutBuilder(
                  builder: (context, constraints) {
                    const minCardWidth = 300.0;
                    final columns =
                        constraints.maxWidth - 48 >= minCardWidth * 2 + 12
                        ? 2
                        : 1;
                    // Un domaine peut compter des centaines d'objets : seules
                    // les lignes visibles sont construites.
                    return ListView.builder(
                      padding: const EdgeInsets.fromLTRB(24, 4, 24, 8),
                      itemCount: (visible.length / columns).ceil(),
                      itemBuilder: (context, row) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: WizardCardGrid(
                          minCardWidth: minCardWidth,
                          children: [
                            for (final candidate
                                in visible.skip(row * columns).take(columns))
                              _buildObjectCard(context, project, candidate),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
    if (!wide) return browser;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: browser),
        _buildSelection(context, chosen),
      ],
    );
  }

  /// Rappelle la source et permet d'en changer.
  Widget _buildSourceReminder(BuildContext context, SpecForgeProject project) {
    final theme = Theme.of(context);
    final feature = _sourceKind == ObjectSyncSourceKind.feature
        ? project.featureById(_selectedFeatureId ?? '')
        : null;
    final domain = _domains
        .where((domain) => domain.id == _selectedDomainId)
        .firstOrNull;
    return Row(
      spacing: 10,
      children: [
        Icon(
          feature == null
              ? Icons.domain_rounded
              : Icons.auto_awesome_motion_rounded,
          size: 18,
          color: theme.colorScheme.primary,
        ),
        Flexible(
          child: Text(
            feature?.displayLabel ?? domain?.name ?? '',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        if (feature != null)
          _FeatureStatusBadge(status: feature.effectiveStatus),
        TextButton(
          key: const ValueKey('import-sync-change-source-btn'),
          onPressed: () => _goTo(_SyncStep.source),
          child: const Text('Changer'),
        ),
      ],
    );
  }

  Widget _buildObjectCard(
    BuildContext context,
    SpecForgeProject project,
    FeatureObjectSyncCandidate candidate,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final object = candidate.rawObject;
    final checked = _draftFor(candidate).checked;
    final probe = _probeOf(candidate);
    return Semantics(
      button: true,
      selected: checked,
      child: WizardCard(
        key: ValueKey('import-sync-row-${candidate.id}'),
        isSelected: checked,
        onTap: () => _setChecked([candidate], checked: !checked),
        child: Row(
          spacing: 12,
          children: [
            WizardIconBadge(
              icon: checked ? Icons.check_rounded : Icons.category_outlined,
              background: checked ? colors.primary : colors.secondaryContainer,
              foreground: checked
                  ? colors.onPrimary
                  : colors.onSecondaryContainer,
            ),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ObjectTitle(candidate: candidate),
                  if (object.description.trim().isNotEmpty)
                    Text(
                      object.description.trim(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      if (probe != null)
                        _statusPill(context, project, candidate, probe),
                      if (candidate.contractType.trim().isNotEmpty)
                        _ContractTypeBadge(
                          contractType: candidate.contractType,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSelection(
    BuildContext context,
    List<FeatureObjectSyncCandidate> chosen,
  ) {
    final colors = Theme.of(context).colorScheme;
    final newCount = chosen
        .where((candidate) => _probeOf(candidate)?.isNewInTarget ?? false)
        .length;
    return WizardSelectionPanel(
      emptyMessage: 'Touchez les objets à reprendre dans votre feature.',
      metrics: [
        WizardMetric(
          value: newCount,
          label: newCount <= 1 ? 'nouveau' : 'nouveaux',
          color: colors.primary,
        ),
        WizardMetric(
          value: chosen.length - newCount,
          label: chosen.length - newCount <= 1
              ? 'déjà présent'
              : 'déjà présents',
          color: colors.tertiary,
        ),
      ],
      children: [
        for (final candidate in chosen)
          Row(
            children: [
              Expanded(
                child: Text(
                  candidate.rawObject.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              IconButton(
                key: ValueKey('import-sync-remove-${candidate.id}'),
                tooltip: 'Retirer de la sélection',
                visualDensity: VisualDensity.compact,
                iconSize: 18,
                onPressed: () => _setChecked([candidate], checked: false),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // 3. Vérifier
  // ---------------------------------------------------------------------------

  Widget _buildReview(
    BuildContext context,
    SpecForgeProject project,
    List<FeatureObjectSyncCandidate> chosen,
    Map<String, FeatureObjectSyncPreview> previews,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final entries = [
      for (final candidate in chosen)
        if (previews[candidate.id] case final preview?) (candidate, preview),
    ];
    final added = [
      for (final entry in entries)
        if (entry.$2.isNewInTarget) entry,
    ];
    // Ce qui casse un contrat ou un artefact se lit en premier.
    int urgency(FeatureObjectSyncPreview preview) =>
        preview.remainingBreakingDivergences.isNotEmpty
        ? 0
        : preview.localImpactedArtifactWarnings.isNotEmpty
        ? 1
        : 2;
    final existing = [
      for (final level in const [0, 1, 2])
        for (final entry in entries)
          if (!entry.$2.isNewInTarget && urgency(entry.$2) == level) entry,
    ];
    final unchanged = existing
        .where((entry) => entry.$2.willSkip || entry.$2.isIdentical)
        .length;
    final replaced = existing
        .where(
          (entry) =>
              !entry.$2.isIdentical &&
              entry.$2.choice.resolution ==
                  FeatureObjectSyncResolution.overwriteFromSource,
        )
        .length;
    final breaking = entries.fold(
      0,
      (total, entry) => entry.$2.willSkip
          ? total
          : total + entry.$2.remainingBreakingDivergences.length,
    );
    final metrics = [
      (added.length, 'à ajouter', colors.primary),
      (existing.length - unchanged - replaced, 'à fusionner', colors.tertiary),
      (replaced, 'à remplacer', colors.secondary),
      (unchanged, unchanged == 1 ? 'inchangé' : 'inchangés', colors.outline),
      (
        breaking,
        breaking == 1 ? 'divergence cassante' : 'divergences cassantes',
        colors.error,
      ),
    ].where((metric) => metric.$1 > 0);
    final resolutions = {
      for (final entry in existing) entry.$2.choice.resolution,
    };

    Widget title(String text) => Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 10),
      child: Text(
        text,
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
    );

    return WizardReadingColumn(
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final (value, label, color) in metrics)
              SizedBox(
                width: 166,
                child: WizardMetric(value: value, label: label, color: color),
              ),
          ],
        ),
        if (existing.isNotEmpty) ...[
          title('Déjà dans votre feature (${existing.length})'),
          if (existing.length > 1)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text('Pour tous :'),
                  _ResolutionChoice(
                    key: const ValueKey('import-sync-batch-resolution'),
                    value: resolutions.length == 1 ? resolutions.single : null,
                    onChanged: _submitting
                        ? null
                        : (value) => _setResolution([
                            for (final entry in existing) entry.$1,
                          ], value),
                  ),
                ],
              ),
            ),
          for (final (candidate, preview) in existing)
            _buildExistingCard(context, project, candidate, preview),
        ],
        if (added.isNotEmpty) ...[
          title('Nouveaux (${added.length})'),
          for (final (candidate, preview) in added)
            _buildReviewCard(
              context,
              project,
              candidate,
              preview,
              icon: Icons.add_rounded,
            ),
        ],
        const SizedBox(height: 8),
        const WizardAssurance(
          icon: Icons.shield_outlined,
          text: 'Les objets de la source ne sont pas modifiés.',
        ),
      ],
    );
  }

  Widget _buildExistingCard(
    BuildContext context,
    SpecForgeProject project,
    FeatureObjectSyncCandidate candidate,
    FeatureObjectSyncPreview preview,
  ) {
    final theme = Theme.of(context);
    final resolution = preview.choice.resolution;
    return _buildReviewCard(
      context,
      project,
      candidate,
      preview,
      icon: Icons.merge_type_rounded,
      footer: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _ResolutionChoice(
                key: ValueKey('import-sync-resolution-${candidate.id}'),
                value: resolution,
                onChanged: _submitting
                    ? null
                    : (value) => _setResolution([candidate], value),
              ),
              TextButton.icon(
                key: ValueKey('import-sync-preview-${candidate.id}'),
                onPressed: () => _showSyncMergePreviewDialog(
                  context,
                  candidate: candidate,
                  preview: preview,
                ),
                icon: const Icon(Icons.compare_arrows_rounded, size: 18),
                label: const Text('Voir le détail'),
              ),
            ],
          ),
          Text(
            switch (resolution) {
              FeatureObjectSyncResolution.smartMerge =>
                'Reprend les évolutions de la source et garde vos ajouts.',
              FeatureObjectSyncResolution.overwriteFromSource =>
                'Reprend la source telle quelle : vos ajouts sont perdus.',
              FeatureObjectSyncResolution.skipExisting =>
                'Votre objet reste tel qu’il est.',
            },
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReviewCard(
    BuildContext context,
    SpecForgeProject project,
    FeatureObjectSyncCandidate candidate,
    FeatureObjectSyncPreview preview, {
    required IconData icon,
    Widget? footer,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      key: ValueKey('import-sync-review-${candidate.id}'),
      padding: const EdgeInsets.only(bottom: 12),
      child: WizardCard(
        onTap: null,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            WizardIconBadge(
              icon: icon,
              background: colors.secondaryContainer,
              foreground: colors.onSecondaryContainer,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  _ObjectTitle(candidate: candidate),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _statusPill(context, project, candidate, preview),
                      ..._alertPills(context, candidate, preview),
                    ],
                  ),
                  ?footer,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Pastilles
  // ---------------------------------------------------------------------------

  /// Pastille teintée, lisible en clair comme en sombre.
  static Widget _tintedPill(
    BuildContext context,
    MaterialColor color, {
    required String label,
    required IconData icon,
    Key? key,
    VoidCallback? onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return _SyncStatusPill(
      key: key,
      label: label,
      icon: icon,
      backgroundColor: color.withValues(alpha: isDark ? 0.22 : 0.12),
      foregroundColor: isDark ? color.shade200 : color.shade900,
      borderColor: color.withValues(alpha: isDark ? 0.5 : 0.36),
      onTap: onTap,
    );
  }

  /// Effet principal de la synchronisation sur un objet.
  Widget _statusPill(
    BuildContext context,
    SpecForgeProject project,
    FeatureObjectSyncCandidate candidate,
    FeatureObjectSyncPreview preview,
  ) {
    final colors = Theme.of(context).colorScheme;
    final key = ValueKey('import-sync-status-${candidate.id}');
    if (preview.isNewInTarget) {
      final code = project.activeFeature.code.trim();
      return _tintedPill(
        context,
        Colors.teal,
        key: key,
        label:
            'Nouveau dans ${code.isNotEmpty ? code : project.activeFeature.name.trim()}',
        icon: Icons.fiber_new_rounded,
      );
    }
    if (preview.willSkip) {
      return _SyncStatusPill(
        key: key,
        label: 'Ignoré',
        icon: Icons.block_rounded,
        backgroundColor: colors.surfaceContainerHighest,
        foregroundColor: colors.onSurfaceVariant,
        borderColor: colors.outlineVariant,
      );
    }
    if (preview.isIdentical) {
      // Sans changement à appliquer, mais pas identique pour autant.
      if (preview.remainingBreakingDivergences.isNotEmpty) {
        return _tintedPill(
          context,
          Colors.orange,
          key: key,
          label: 'Rien à reprendre',
          icon: Icons.merge_type_rounded,
        );
      }
      return _tintedPill(
        context,
        Colors.green,
        key: key,
        label: preview.projectedSourceObject == preview.existingTargetObject
            ? 'Identique'
            : 'Déjà à jour',
        icon: Icons.check_circle_outline_rounded,
      );
    }
    if (preview.choice.resolution == FeatureObjectSyncResolution.smartMerge) {
      if (preview.mergeResult case final merge?) {
        return _tintedPill(
          context,
          Colors.orange,
          key: key,
          label: [
            if (merge.addedCount > 0)
              _count(merge.addedCount, 'ajout', 'ajouts'),
            if (merge.updatedCount > 0)
              _count(merge.updatedCount, 'modification', 'modifications'),
            if (merge.removedCount > 0)
              _count(merge.removedCount, 'retrait', 'retraits'),
            if (merge.addedCount + merge.updatedCount + merge.removedCount == 0)
              'À fusionner',
          ].join(', '),
          icon: Icons.merge_type_rounded,
        );
      }
    }
    return _tintedPill(
      context,
      Colors.blue,
      key: key,
      label: 'Remplacement complet',
      icon: Icons.published_with_changes_rounded,
    );
  }

  /// Ce que l'utilisateur doit vérifier avant de synchroniser.
  List<Widget> _alertPills(
    BuildContext context,
    FeatureObjectSyncCandidate candidate,
    FeatureObjectSyncPreview preview,
  ) {
    final object = candidate.rawObject;
    final breaking = preview.remainingBreakingDivergences;
    final impacts = preview.localImpactedArtifactWarnings;
    final references = preview.unresolvedExternalRefCount;
    return [
      if (breaking.isNotEmpty && !preview.willSkip)
        _tintedPill(
          context,
          Colors.red,
          key: ValueKey('import-sync-remaining-breaking-${candidate.id}'),
          label: _count(
            breaking.length,
            'divergence cassante',
            'divergences cassantes',
          ),
          icon: Icons.warning_amber_rounded,
          onTap: () => showSpecAnomalyDialog(
            context,
            title: 'Divergences cassantes restantes — ${object.name}',
            subtitle: object.technicalName,
            items: [
              for (final message in breaking)
                SpecAnomalyCauseItem(
                  code: object.technicalName,
                  title: 'Divergence cassante avec la source',
                  description: message,
                  suggestion:
                      'Choisissez « Remplacer » ou rendez ces attributs locaux '
                      'optionnels.',
                ),
            ],
          ),
        ),
      if (impacts.isNotEmpty)
        _tintedPill(
          context,
          Colors.amber,
          key: ValueKey('import-sync-impact-pill-${candidate.id}'),
          label: _count(
            impacts.length,
            'impact sur vos règles, écrans ou tests',
            'impacts sur vos règles, écrans ou tests',
          ),
          icon: Icons.warning_amber_rounded,
          onTap: () => showSpecAnomalyDialog(
            context,
            title:
                'Impacts locaux RG / UX / QA — ${object.name} (${impacts.length})',
            subtitle: object.technicalName,
            items: [
              for (final warning in impacts)
                SpecAnomalyCauseItem(
                  code: object.technicalName,
                  title: 'Artefact aval impacté',
                  description: warning,
                  suggestion:
                      'Vérifiez et adaptez les règles RG, écrans UX ou scénarios '
                      'QA référençant les attributs modifiés ou supprimés.',
                  severity: CoherenceSeverity.warning,
                ),
            ],
          ),
        ),
      if (references > 0)
        _tintedPill(
          context,
          Colors.indigo,
          key: ValueKey('import-sync-extref-pill-${candidate.id}'),
          label: _count(
            references,
            'référence convertie en identifiant',
            'références converties en identifiants',
          ),
          icon: Icons.swap_horiz_rounded,
        ),
    ];
  }
}

/// Feature ou domaine dont on peut reprendre les objets.
class _SourceCard extends StatelessWidget {
  const _SourceCard({
    required this.icon,
    required this.title,
    required this.detail,
    required this.isSelected,
    required this.onTap,
    this.badge,
    super.key,
  });

  final IconData icon;
  final String title;
  final String detail;
  final bool isSelected;

  /// `null` si la source est vide.
  final VoidCallback? onTap;
  final Widget? badge;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isEmpty = onTap == null;
    return WizardCard(
      isSelected: isSelected && !isEmpty,
      onTap: onTap,
      child: Row(
        spacing: 12,
        children: [
          WizardIconBadge(
            icon: icon,
            background: isEmpty
                ? colors.surfaceContainerHighest
                : colors.secondaryContainer,
            foreground: isEmpty ? colors.outline : colors.onSecondaryContainer,
          ),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: isEmpty ? colors.onSurfaceVariant : null,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      detail,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    ?badge,
                  ],
                ),
              ],
            ),
          ),
          if (!isEmpty)
            Icon(Icons.chevron_right_rounded, color: colors.onSurfaceVariant),
        ],
      ),
    );
  }
}

/// Nom d'un objet, son nom technique et sa taille.
class _ObjectTitle extends StatelessWidget {
  const _ObjectTitle({required this.candidate});

  final FeatureObjectSyncCandidate candidate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final object = candidate.rawObject;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          object.name,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        Wrap(
          spacing: 8,
          children: [
            Text(object.technicalName, style: muted),
            Text(
              '${object.aggregateRoot ? 'Agrégat' : 'Sous-objet'} · '
              '${object.totalAttributeCount} '
              '${object.totalAttributeCount <= 1 ? 'attribut' : 'attributs'}',
              style: muted,
            ),
          ],
        ),
      ],
    );
  }
}

/// Que faire d'un objet déjà présent ; rien n'est choisi si les avis diffèrent.
class _ResolutionChoice extends StatelessWidget {
  const _ResolutionChoice({
    required this.value,
    required this.onChanged,
    super.key,
  });

  final FeatureObjectSyncResolution? value;
  final ValueChanged<FeatureObjectSyncResolution>? onChanged;

  @override
  Widget build(BuildContext context) =>
      SegmentedButton<FeatureObjectSyncResolution>(
        showSelectedIcon: false,
        emptySelectionAllowed: true,
        style: const ButtonStyle(visualDensity: VisualDensity.compact),
        segments: [
          for (final option in FeatureObjectSyncResolution.values)
            ButtonSegment(
              value: option,
              label: Text(switch (option) {
                FeatureObjectSyncResolution.smartMerge => 'Fusionner',
                FeatureObjectSyncResolution.overwriteFromSource => 'Remplacer',
                FeatureObjectSyncResolution.skipExisting => 'Ignorer',
              }),
            ),
        ],
        selected: {?value},
        onSelectionChanged: onChanged == null
            ? null
            : (selection) {
                if (selection.isNotEmpty) onChanged!(selection.single);
              },
      );
}

/// Modale de détails de gouvernance inter-features (`additive_warn_on_validated`)
/// listant les features sœurs, les écarts structurels et les impacts aval (`RG`, `UX`, `QA`).
class CrossFeatureImpactDetailsDialog extends StatelessWidget {
  /// Crée la modale d'analyse d'impact et de partage inter-features.
  const CrossFeatureImpactDetailsDialog({
    required this.project,
    required this.reports,
    this.focusedObjectName,
    super.key,
  });

  /// Projet actif portant les features comparées.
  final SpecForgeProject project;

  /// Rapports inter-features d'objets métiers à inspecter.
  final List<ObjectCrossFeatureReport> reports;

  /// Nom optionnel d'un objet unique lorsque la modale est ouverte depuis le badge d'un objet.
  final String? focusedObjectName;

  /// Affiche la modale et retourne une [CrossFeatureSyncRequest] si l'utilisateur
  /// clique sur « `Synchroniser depuis <FEAT-xx>…` », ou `null` sinon.
  static Future<CrossFeatureSyncRequest?> show(
    BuildContext context, {
    required SpecForgeProject project,
    required List<ObjectCrossFeatureReport> reports,
    String? focusedObjectName,
  }) => showDialog<CrossFeatureSyncRequest>(
    context: context,
    builder: (_) => CrossFeatureImpactDetailsDialog(
      project: project,
      reports: reports,
      focusedObjectName: focusedObjectName,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = colors.brightness == Brightness.dark;
    final hasAnyWarning = reports.any((r) => r.hasBreakingValidatedWarning);

    return AlertDialog(
      key: const ValueKey('cross-feature-impact-details-dialog'),
      insetPadding: const EdgeInsets.all(20),
      title: Row(
        children: [
          Icon(
            hasAnyWarning ? Icons.warning_amber_rounded : Icons.hub_outlined,
            color: hasAnyWarning ? Colors.orange : colors.primary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  focusedObjectName != null
                      ? 'Partage & impacts inter-features — $focusedObjectName'
                      : 'Impacts inter-features (${reports.length} objet(s))',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  'Feature analysée : ${project.activeFeature.displayLabel} · '
                  'Politique : extensions additives libres, alerte sur rupture Validée',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: double.maxFinite,
        height: (screen.height * 0.68).clamp(320.0, 560.0),
        child: reports.isEmpty
            ? Center(
                child: Text(
                  'Aucun partage ni impact inter-features détecté.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              )
            : ListView.separated(
                itemCount: reports.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, index) => _buildObjectReportCard(
                  context: context,
                  theme: theme,
                  colors: colors,
                  isDark: isDark,
                  report: reports[index],
                ),
              ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('cross-feature-impact-close-btn'),
          onPressed: () => Navigator.pop(context),
          child: const Text('Fermer'),
        ),
      ],
    );
  }

  Widget _buildObjectReportCard({
    required BuildContext context,
    required ThemeData theme,
    required ColorScheme colors,
    required bool isDark,
    required ObjectCrossFeatureReport report,
  }) {
    return Container(
      key: ValueKey('cross-impact-card-${report.objectId}'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: report.hasBreakingValidatedWarning
              ? Colors.orange.withValues(alpha: isDark ? 0.55 : 0.45)
              : colors.outlineVariant,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Icon(Icons.hub_rounded, size: 17, color: colors.primary),
              Text(
                report.objectName,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                report.technicalName,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontFamily: 'monospace',
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
          for (final link in report.siblingLinks)
            _buildSiblingLinkTile(
              context: context,
              theme: theme,
              colors: colors,
              isDark: isDark,
              report: report,
              link: link,
            ),
        ],
      ),
    );
  }

  Widget _buildSiblingLinkTile({
    required BuildContext context,
    required ThemeData theme,
    required ColorScheme colors,
    required bool isDark,
    required ObjectCrossFeatureReport report,
    required SiblingFeatureObjectLink link,
  }) {
    final divPalette = _divergencePalette(link.divergence, colors, isDark);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: link.hasValidatedWarning
              ? Colors.orange.withValues(alpha: isDark ? 0.50 : 0.40)
              : colors.outlineVariant.withValues(alpha: 0.7),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    link.featureDisplayLabel,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  _FeatureStatusBadge(status: link.effectiveStatus),
                  _SyncStatusPill(
                    label: link.divergence.label,
                    icon: divPalette.icon,
                    backgroundColor: divPalette.bg,
                    foregroundColor: divPalette.fg,
                    borderColor: divPalette.border,
                  ),
                ],
              ),
              OutlinedButton.icon(
                key: ValueKey(
                  'cross-impact-sync-${report.objectId}-${link.featureId}',
                ),
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () => Navigator.pop(context, (
                  featureId: link.featureId,
                  objectIdOrTechName: link.siblingObjectId,
                )),
                icon: const Icon(Icons.sync_rounded, size: 15),
                label: Text('Synchroniser depuis ${link.effectiveFeatureRef}…'),
              ),
            ],
          ),
          if (link.differenceSummaries.isEmpty)
            Text(
              'Aucune divergence structurelle détectée avec ${link.effectiveFeatureRef}.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 3,
              children: [
                for (final diff in link.differenceSummaries)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '• ',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Expanded(
                        child: Text(diff, style: theme.textTheme.bodySmall),
                      ),
                    ],
                  ),
              ],
            ),
          if (link.downstreamImpacts.isNotEmpty)
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.amber.withValues(alpha: isDark ? 0.16 : 0.10),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: Colors.amber.withValues(alpha: isDark ? 0.45 : 0.35),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 6,
                children: [
                  Text(
                    'Livrables ${link.effectiveFeatureRef} impactés (${link.downstreamImpacts.length})',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: isDark
                          ? Colors.amber.shade200
                          : Colors.amber.shade900,
                    ),
                  ),
                  for (final impact in link.downstreamImpacts)
                    Wrap(
                      spacing: 6,
                      runSpacing: 3,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _SyncStatusPill(
                          label: '${impact.area.label} · ${impact.artifactRef}',
                          backgroundColor: colors.surfaceContainerHighest,
                          foregroundColor: colors.onSurface,
                          borderColor: colors.outlineVariant,
                        ),
                        if (impact.artifactTitle.trim().isNotEmpty)
                          Text(
                            impact.artifactTitle,
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        Text(
                          '— ${impact.summary}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  static ({Color bg, Color fg, Color border, IconData icon}) _divergencePalette(
    CrossFeatureDivergenceKind kind,
    ColorScheme colors,
    bool isDark,
  ) => switch (kind) {
    CrossFeatureDivergenceKind.identical => (
      bg: Colors.green.withValues(alpha: isDark ? 0.20 : 0.11),
      fg: isDark ? Colors.green.shade200 : Colors.green.shade800,
      border: Colors.green.withValues(alpha: isDark ? 0.46 : 0.32),
      icon: Icons.check_circle_outline_rounded,
    ),
    CrossFeatureDivergenceKind.additive => (
      bg: Colors.teal.withValues(alpha: isDark ? 0.20 : 0.11),
      fg: isDark ? Colors.teal.shade200 : Colors.teal.shade800,
      border: Colors.teal.withValues(alpha: isDark ? 0.46 : 0.32),
      icon: Icons.add_circle_outline_rounded,
    ),
    CrossFeatureDivergenceKind.behindSibling => (
      bg: Colors.blue.withValues(alpha: isDark ? 0.20 : 0.11),
      fg: isDark ? Colors.lightBlue.shade200 : Colors.blue.shade800,
      border: Colors.blue.withValues(alpha: isDark ? 0.46 : 0.32),
      icon: Icons.download_for_offline_outlined,
    ),
    CrossFeatureDivergenceKind.breaking => (
      bg: Colors.red.withValues(alpha: isDark ? 0.22 : 0.12),
      fg: isDark ? Colors.red.shade200 : Colors.red.shade800,
      border: Colors.red.withValues(alpha: isDark ? 0.52 : 0.38),
      icon: Icons.warning_amber_rounded,
    ),
  };
}

Future<void> _showSyncMergePreviewDialog(
  BuildContext context, {
  required FeatureObjectSyncCandidate candidate,
  required FeatureObjectSyncPreview preview,
}) => showDialog<void>(
  context: context,
  builder: (_) =>
      _ImportSyncMergePreviewDialog(candidate: candidate, preview: preview),
);

class _ImportSyncMergePreviewDialog extends StatelessWidget {
  const _ImportSyncMergePreviewDialog({
    required this.candidate,
    required this.preview,
  });

  final FeatureObjectSyncCandidate candidate;
  final FeatureObjectSyncPreview preview;

  static ({Color bg, Color fg, Color border, IconData icon, String label})
  _paletteForKind(AttributeMergeKind kind, ColorScheme colors) {
    final isDark = colors.brightness == Brightness.dark;
    return switch (kind) {
      AttributeMergeKind.addedFromSpec => (
        bg: Colors.green.withValues(alpha: isDark ? 0.22 : 0.12),
        fg: isDark ? Colors.green.shade200 : Colors.green.shade800,
        border: Colors.green.withValues(alpha: isDark ? 0.50 : 0.35),
        icon: Icons.add_circle_outline_rounded,
        label: 'Ajouté depuis la source',
      ),
      AttributeMergeKind.updatedFromSpec => (
        bg: Colors.orange.withValues(alpha: isDark ? 0.22 : 0.13),
        fg: isDark ? Colors.amber.shade200 : Colors.orange.shade900,
        border: Colors.orange.withValues(alpha: isDark ? 0.50 : 0.36),
        icon: Icons.sync_rounded,
        label: 'Mis à jour depuis la source',
      ),
      AttributeMergeKind.preservedDesignValueObject => (
        bg: Colors.teal.withValues(alpha: isDark ? 0.22 : 0.12),
        fg: isDark ? Colors.teal.shade200 : Colors.teal.shade800,
        border: Colors.teal.withValues(alpha: isDark ? 0.50 : 0.35),
        icon: Icons.diamond_outlined,
        label: 'Typage local conservé',
      ),
      AttributeMergeKind.preservedDesignOnly => (
        bg: Colors.indigo.withValues(alpha: isDark ? 0.22 : 0.11),
        fg: isDark ? Colors.indigo.shade200 : Colors.indigo.shade800,
        border: Colors.indigo.withValues(alpha: isDark ? 0.48 : 0.34),
        icon: Icons.shield_outlined,
        label: 'Ajout local conservé',
      ),
      AttributeMergeKind.removedFromSpec => (
        bg: Colors.red.withValues(alpha: isDark ? 0.22 : 0.11),
        fg: isDark ? Colors.red.shade200 : Colors.red.shade800,
        border: Colors.red.withValues(alpha: isDark ? 0.52 : 0.36),
        icon: Icons.remove_circle_outline_rounded,
        label: 'Retiré (supprimé en amont)',
      ),
      AttributeMergeKind.conflictKeptDesign => (
        bg: Colors.amber.withValues(alpha: isDark ? 0.24 : 0.16),
        fg: isDark ? Colors.amber.shade200 : Colors.amber.shade900,
        border: Colors.amber.withValues(alpha: isDark ? 0.55 : 0.42),
        icon: Icons.warning_amber_rounded,
        label: 'Conflit — cible conservée',
      ),
    };
  }

  ObjectMergeResult? _effectiveMergeOrDiff() {
    if (preview.mergeResult != null) return preview.mergeResult;
    final existing = preview.existingTargetObject;
    if (existing == null) return null;
    return SpecDesignMergeEngine.merge(
      baseSpec: existing,
      nextSpecResolved: preview.projectedSourceObject,
      currentDesign: existing,
    );
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = colors.brightness == Brightness.dark;
    final mergeView = _effectiveMergeOrDiff();
    final decisions = mergeView?.decisions ?? const <AttributeMergeDecision>[];

    return AlertDialog(
      key: const ValueKey('import-sync-merge-preview-dialog'),
      insetPadding: const EdgeInsets.all(20),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Icon(Icons.compare_arrows_rounded, color: colors.primary),
              Text(
                'Aperçu du merge — ${candidate.rawObject.name}',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          Text(
            'Source : ${candidate.sourceDisplayLabel} · '
            'Stratégie : ${preview.choice.resolution.label}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: double.maxFinite,
        height: (screen.height * 0.65).clamp(320.0, 560.0),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              if (mergeView != null)
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _SyncStatusPill(
                      label: '+${mergeView.addedCount} ajouté(s)',
                      backgroundColor: Colors.green.withValues(
                        alpha: isDark ? 0.22 : 0.12,
                      ),
                      foregroundColor: isDark
                          ? Colors.green.shade200
                          : Colors.green.shade800,
                      borderColor: Colors.green.withValues(
                        alpha: isDark ? 0.50 : 0.35,
                      ),
                    ),
                    _SyncStatusPill(
                      label: '~${mergeView.updatedCount} mis à jour',
                      backgroundColor: Colors.orange.withValues(
                        alpha: isDark ? 0.22 : 0.13,
                      ),
                      foregroundColor: isDark
                          ? Colors.amber.shade200
                          : Colors.orange.shade900,
                      borderColor: Colors.orange.withValues(
                        alpha: isDark ? 0.50 : 0.36,
                      ),
                    ),
                    _SyncStatusPill(
                      label: '-${mergeView.removedCount} retiré(s)',
                      backgroundColor: Colors.red.withValues(
                        alpha: isDark ? 0.22 : 0.11,
                      ),
                      foregroundColor: isDark
                          ? Colors.red.shade200
                          : Colors.red.shade800,
                      borderColor: Colors.red.withValues(
                        alpha: isDark ? 0.52 : 0.36,
                      ),
                    ),
                    if (mergeView.preservedDesignOnlyCount > 0 &&
                        preview.choice.resolution ==
                            FeatureObjectSyncResolution.smartMerge)
                      _SyncStatusPill(
                        label:
                            '${mergeView.preservedDesignOnlyCount} ajout(s) local(aux) conservé(s)',
                        icon: Icons.shield_outlined,
                        backgroundColor: Colors.indigo.withValues(
                          alpha: isDark ? 0.22 : 0.11,
                        ),
                        foregroundColor: isDark
                            ? Colors.indigo.shade200
                            : Colors.indigo.shade800,
                        borderColor: Colors.indigo.withValues(
                          alpha: isDark ? 0.48 : 0.34,
                        ),
                      ),
                    if (mergeView.conflictCount > 0)
                      _SyncStatusPill(
                        label: '${mergeView.conflictCount} conflit(s)',
                        icon: Icons.warning_amber_rounded,
                        backgroundColor: Colors.amber.withValues(
                          alpha: isDark ? 0.24 : 0.16,
                        ),
                        foregroundColor: isDark
                            ? Colors.amber.shade200
                            : Colors.amber.shade900,
                        borderColor: Colors.amber.withValues(
                          alpha: isDark ? 0.55 : 0.42,
                        ),
                      ),
                  ],
                ),
              if (preview.remainingBreakingDivergences.isNotEmpty)
                Container(
                  key: const ValueKey('import-sync-preview-remaining-breaking'),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: isDark ? 0.18 : 0.10),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: Colors.red.withValues(alpha: isDark ? 0.50 : 0.38),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 6,
                    children: [
                      Row(
                        spacing: 6,
                        children: [
                          Icon(
                            Icons.warning_amber_rounded,
                            size: 16,
                            color: isDark
                                ? Colors.red.shade200
                                : Colors.red.shade800,
                          ),
                          Expanded(
                            child: Text(
                              'Divergences cassantes restantes après fusion (${preview.remainingBreakingDivergences.length})',
                              style: theme.textTheme.labelLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: isDark
                                    ? Colors.red.shade200
                                    : Colors.red.shade800,
                              ),
                            ),
                          ),
                        ],
                      ),
                      for (final reason in preview.remainingBreakingDivergences)
                        Text('• $reason', style: theme.textTheme.bodySmall),
                      Text(
                        'Utilisez « Remplacer par la source » ou rendez les ajouts locaux optionnels / avec valeur par défaut pour lever l’alerte.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              if (preview.localImpactedArtifactWarnings.isNotEmpty)
                Container(
                  key: const ValueKey('import-sync-preview-local-warnings'),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.amber.withValues(alpha: isDark ? 0.18 : 0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: Colors.amber.withValues(
                        alpha: isDark ? 0.48 : 0.38,
                      ),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 6,
                    children: [
                      Row(
                        spacing: 6,
                        children: [
                          Icon(
                            Icons.warning_amber_rounded,
                            size: 16,
                            color: isDark
                                ? Colors.amber.shade200
                                : Colors.amber.shade900,
                          ),
                          Expanded(
                            child: Text(
                              'Impacts locaux RG / UX / QA (${preview.localImpactedArtifactWarnings.length})',
                              style: theme.textTheme.labelLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      for (final warning
                          in preview.localImpactedArtifactWarnings)
                        Text('• $warning', style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
              if (mergeView != null && mergeView.warnings.isNotEmpty)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: colors.secondaryContainer.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: colors.outlineVariant),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 4,
                    children: [
                      Text(
                        'Notes de fusion (${mergeView.warnings.length})',
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      for (final w in mergeView.warnings)
                        Text('• $w', style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
              if (decisions.isEmpty)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: colors.outlineVariant),
                  ),
                  child: Text(
                    'Aucune différence d’attribut détectée entre la source et la Feature active.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                )
              else
                Container(
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: colors.outlineVariant),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < decisions.length; i++) ...[
                        if (i > 0)
                          Divider(
                            height: 1,
                            color: colors.outlineVariant.withValues(
                              alpha: 0.55,
                            ),
                          ),
                        Builder(
                          builder: (_) {
                            final d = decisions[i];
                            final palette = _paletteForKind(d.kind, colors);
                            return Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 9,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                spacing: 4,
                                children: [
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 4,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      _SyncStatusPill(
                                        label: palette.label,
                                        icon: palette.icon,
                                        backgroundColor: palette.bg,
                                        foregroundColor: palette.fg,
                                        borderColor: palette.border,
                                      ),
                                      Text(
                                        d.attributePath,
                                        style: theme.textTheme.labelLarge
                                            ?.copyWith(
                                              fontFamily: 'monospace',
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                    ],
                                  ),
                                  Text(
                                    d.summary,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('import-sync-preview-close-btn'),
          onPressed: () => Navigator.pop(context),
          child: const Text('Fermer'),
        ),
      ],
    );
  }
}

class _FeatureStatusBadge extends StatelessWidget {
  const _FeatureStatusBadge({required this.status});

  final SpecPortfolioStatus status;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDark = colors.brightness == Brightness.dark;
    final (bg, fg, border, icon) = switch (status) {
      SpecPortfolioStatus.validated => (
        Colors.green.withValues(alpha: isDark ? 0.22 : 0.12),
        isDark ? Colors.green.shade200 : Colors.green.shade800,
        Colors.green.withValues(alpha: isDark ? 0.48 : 0.34),
        Icons.verified_rounded,
      ),
      SpecPortfolioStatus.inProgress => (
        Colors.blue.withValues(alpha: isDark ? 0.22 : 0.12),
        isDark ? Colors.lightBlue.shade200 : Colors.blue.shade800,
        Colors.blue.withValues(alpha: isDark ? 0.48 : 0.34),
        Icons.timelapse_rounded,
      ),
      SpecPortfolioStatus.draft => (
        colors.surfaceContainerHighest,
        colors.onSurfaceVariant,
        colors.outlineVariant,
        Icons.edit_note_rounded,
      ),
      SpecPortfolioStatus.delivered => (
        colors.secondaryContainer,
        colors.onSecondaryContainer,
        colors.secondary,
        Icons.flag_rounded,
      ),
      SpecPortfolioStatus.archived || SpecPortfolioStatus.abandoned => (
        colors.surfaceContainerHighest,
        colors.onSurfaceVariant,
        colors.outlineVariant,
        Icons.inventory_2_outlined,
      ),
    };

    return _SyncStatusPill(
      label: status.label,
      icon: icon,
      backgroundColor: bg,
      foregroundColor: fg,
      borderColor: border,
    );
  }
}

class _ContractTypeBadge extends StatelessWidget {
  const _ContractTypeBadge({required this.contractType});

  final String contractType;

  static Color _colorFor(String rawType) {
    return switch (rawType.trim().toLowerCase()) {
      'model' => const Color(0xFF2563EB),
      'component' => const Color(0xFF0D9488),
      'part' => const Color(0xFF7C3AED),
      'eventxpayloaddto' || 'eventxenvelopedto' => const Color(0xFFD97706),
      _ => const Color(0xFF4F46E5),
    };
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final base = _colorFor(contractType);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: base.withValues(alpha: isDark ? 0.22 : 0.11),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: base.withValues(alpha: isDark ? 0.48 : 0.32)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(color: base, shape: BoxShape.circle),
            child: const SizedBox(width: 6, height: 6),
          ),
          Text(
            contractType,
            style: TextStyle(
              fontSize: 11,
              fontFamily: 'monospace',
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white.withValues(alpha: 0.9) : base,
            ),
          ),
        ],
      ),
    );
  }
}

class _SyncStatusPill extends StatelessWidget {
  const _SyncStatusPill({
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.borderColor,
    this.icon,
    this.onTap,
    super.key,
  });

  final String label;
  final Color backgroundColor;
  final Color foregroundColor;
  final Color borderColor;
  final IconData? icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          if (icon != null) Icon(icon, size: 13, color: foregroundColor),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: foregroundColor,
                fontSize: 11,
                fontWeight: FontWeight.w600,
                height: 1.15,
              ),
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return pill;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: pill,
      ),
    );
  }
}
