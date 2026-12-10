/// Wizard guidé en 5 étapes permettant de transformer une Feature validée
/// (Spec + UX + Gherkin BDD) en un lot traçable de User Stories (`RunRequest`)
/// avec pré-découpage déterministe, affinage IA INVEST et contrôle de
/// couverture 100 % ([UserStoryWizardView]).
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shortid/shortid.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show VibeAskUserCard, VibeAskUserRequest;

import '../../models/run/run_request.dart';
import '../../models/run/run_requests_ui_state.dart';
import '../../models/run/user_story_wizard_models.dart';
import '../../models/spec_cahier_des_charges.dart';
import '../../models/spec_forge_project.dart';
import '../../models/spec_initiative.dart';
import '../../services/spec_forge_controller.dart';
import '../../services/user_story_slicing_engine.dart';
import '../build/markdown_rules_preview.dart';

/// Étapes ordonnées du Wizard de création de User Stories.
enum _UserStoryWizardStep {
  selectFeature(1, 'Feature & Maturité', Icons.verified_outlined),
  strategy(2, 'Stratégie de slicing', Icons.tune_rounded),
  workshop(3, 'Atelier User Stories', Icons.view_list_rounded),
  coverageInvest(4, 'Couverture & INVEST', Icons.fact_check_outlined),
  confirmCreate(5, 'Création Backlog', Icons.playlist_add_check_rounded);

  const _UserStoryWizardStep(this.number, this.label, this.icon);

  final int number;
  final String label;
  final IconData icon;
}

/// Page dédiée de création de User Stories à partir d'une Feature Spec + UX +
/// Gherkin BDD.
class UserStoryWizardView extends StatefulWidget {
  /// Crée le wizard User Stories connecté à [controller].
  const UserStoryWizardView({
    required this.controller,
    required this.backlogScope,
    required this.onCancel,
    required this.onCreated,
    this.initialProjectId,
    this.initialInitiativeId,
    this.initialFeatureId,
    super.key,
  });

  /// Contrôleur principal de `super_spec_forge`.
  final SpecForgeController controller;

  /// Périmètre de backlog cible (`build` ou `run`).
  final RequestsBacklogScope backlogScope;

  /// Pré-sélection optionnelle du projet source.
  final String? initialProjectId;

  /// Pré-sélection optionnelle de l'initiative source.
  final String? initialInitiativeId;

  /// Pré-sélection optionnelle de la feature source.
  final String? initialFeatureId;

  /// Callback de retour au backlog sans créer.
  final VoidCallback onCancel;

  /// Callback déclenchée après la création atomique du lot de User Stories.
  final Future<void> Function(
    List<RunRequest> created, {
    String? openEditorRequestId,
  })
  onCreated;

  @override
  State<UserStoryWizardView> createState() => _UserStoryWizardViewState();
}

class _UserStoryWizardViewState extends State<UserStoryWizardView> {
  _UserStoryWizardStep _step = _UserStoryWizardStep.selectFeature;

  bool _loadingProject = false;
  bool _onlyValidatedFeatures = true;
  SpecForgeProject? _selectedProject;
  String? _selectedInitiativeId;
  String? _selectedFeatureId;

  UserStorySlicingConfig _config = UserStorySlicingConfig();
  late final TextEditingController _guidanceCtrl;
  late final TextEditingController _aiRefineCtrl;
  late final TextEditingController _newBacklogNameCtrl;
  late final TextEditingController _newSubtaskCtrl;

  List<UserStoryDraft> _drafts = const <UserStoryDraft>[];
  String? _selectedDraftId;
  bool _showDraftPreview = false;

  // État IA dans l'atelier
  bool _runningAi = false;
  String _aiLiveMessage = '';
  String? _aiError;
  VibeAskUserRequest? _pendingAskUser;

  // Étape 5 : destination
  bool _createDedicatedBacklog = false;
  bool _openFirstInEditor = false;
  bool _creating = false;

  // Contrôleurs du draft sélectionné (étape 3)
  String? _boundDraftId;
  final TextEditingController _draftTitleCtrl = TextEditingController();
  final TextEditingController _draftAsACtrl = TextEditingController();
  final TextEditingController _draftIWantCtrl = TextEditingController();
  final TextEditingController _draftSoThatCtrl = TextEditingController();
  final TextEditingController _draftContextCtrl = TextEditingController();
  final TextEditingController _draftOutOfScopeCtrl = TextEditingController();
  final TextEditingController _draftOwnerCtrl = TextEditingController();
  final TextEditingController _draftEffortCtrl = TextEditingController();
  final TextEditingController _draftCriteriaOverrideCtrl =
      TextEditingController();

  @override
  void initState() {
    super.initState();
    _guidanceCtrl = TextEditingController(text: _config.customGuidance);
    _aiRefineCtrl = TextEditingController();
    _newBacklogNameCtrl = TextEditingController();
    _newSubtaskCtrl = TextEditingController();
    unawaited(_initializeSourceProject());
  }

  @override
  void dispose() {
    _guidanceCtrl.dispose();
    _aiRefineCtrl.dispose();
    _newBacklogNameCtrl.dispose();
    _newSubtaskCtrl.dispose();
    _draftTitleCtrl.dispose();
    _draftAsACtrl.dispose();
    _draftIWantCtrl.dispose();
    _draftSoThatCtrl.dispose();
    _draftContextCtrl.dispose();
    _draftOutOfScopeCtrl.dispose();
    _draftOwnerCtrl.dispose();
    _draftEffortCtrl.dispose();
    _draftCriteriaOverrideCtrl.dispose();
    super.dispose();
  }

  Future<void> _initializeSourceProject() async {
    setState(() => _loadingProject = true);
    try {
      SpecForgeProject? target;
      if (widget.initialProjectId != null &&
          widget.initialProjectId!.trim().isNotEmpty) {
        target = await widget.controller.loadWorkspaceProjectById(
          widget.initialProjectId!,
        );
      }
      target ??= widget.controller.project;
      if (target == null && widget.controller.recentProjects.isNotEmpty) {
        target = await widget.controller.loadWorkspaceProjectById(
          widget.controller.recentProjects.first.id,
        );
      }
      if (!mounted) return;
      _applySelectedProject(
        target,
        preferredInitiativeId: widget.initialInitiativeId,
        preferredFeatureId: widget.initialFeatureId,
      );
    } finally {
      if (mounted) setState(() => _loadingProject = false);
    }
  }

  void _applySelectedProject(
    SpecForgeProject? project, {
    String? preferredInitiativeId,
    String? preferredFeatureId,
  }) {
    _selectedProject = project;
    if (project == null || project.initiatives.isEmpty) {
      _selectedInitiativeId = null;
      _selectedFeatureId = null;
      return;
    }

    // Recherche la feature préférée ou active
    SpecInitiative? chosenInit;
    SpecFeatureSpec? chosenFeat;

    if (preferredFeatureId != null && preferredFeatureId.trim().isNotEmpty) {
      for (final init in project.initiatives) {
        for (final feat in init.features) {
          if (feat.id == preferredFeatureId) {
            chosenInit = init;
            chosenFeat = feat;
            break;
          }
        }
        if (chosenFeat != null) break;
      }
    }

    if (chosenFeat == null &&
        preferredInitiativeId != null &&
        preferredInitiativeId.trim().isNotEmpty) {
      for (final init in project.initiatives) {
        if (init.id == preferredInitiativeId && init.features.isNotEmpty) {
          chosenInit = init;
          chosenFeat = init.features.first;
          break;
        }
      }
    }

    // Sinon préfère une feature validée, puis la feature active du projet
    if (chosenFeat == null) {
      for (final init in project.initiatives) {
        for (final feat in init.features) {
          if (feat.effectiveStatus == SpecPortfolioStatus.validated) {
            chosenInit = init;
            chosenFeat = feat;
            break;
          }
        }
        if (chosenFeat != null) break;
      }
    }
    if (chosenFeat == null) {
      for (final init in project.initiatives) {
        for (final feat in init.features) {
          if (feat.id == project.activeFeatureId) {
            chosenInit = init;
            chosenFeat = feat;
            break;
          }
        }
        if (chosenFeat != null) break;
      }
    }
    chosenInit ??= project.initiatives.first;
    chosenFeat ??= chosenInit.features.isNotEmpty
        ? chosenInit.features.first
        : null;

    // Si aucune feature validée n'existe (ou si la feature pré-sélectionnée est partielle),
    // désactive le filtre strict par défaut afin de ne jamais masquer la cible.
    final hasAnyValidated = project.initiatives.any(
      (i) => i.features.any(
        (f) => f.effectiveStatus == SpecPortfolioStatus.validated,
      ),
    );
    if (!hasAnyValidated ||
        (chosenFeat != null &&
            chosenFeat.effectiveStatus != SpecPortfolioStatus.validated)) {
      _onlyValidatedFeatures = false;
    }

    _selectedInitiativeId = chosenInit.id;
    _selectedFeatureId = chosenFeat?.id;
    _drafts = const <UserStoryDraft>[];
    _selectedDraftId = null;
    _boundDraftId = null;
    if (chosenFeat != null) {
      _newBacklogNameCtrl.text = chosenFeat.displayLabel;
    }
  }

  SpecInitiative? get _selectedInitiative {
    final p = _selectedProject;
    if (p == null) return null;
    for (final i in p.initiatives) {
      if (i.id == _selectedInitiativeId) return i;
    }
    return p.initiatives.isNotEmpty ? p.initiatives.first : null;
  }

  SpecFeatureSpec? get _selectedFeature {
    final init = _selectedInitiative;
    if (init == null) return null;
    for (final f in init.features) {
      if (f.id == _selectedFeatureId) return f;
    }
    return init.features.isNotEmpty ? init.features.first : null;
  }

  UserStoryDraft? get _selectedDraft {
    if (_drafts.isEmpty) return null;
    for (final d in _drafts) {
      if (d.id == _selectedDraftId) return d;
    }
    return _drafts.first;
  }

  void _syncDraftControllers(UserStoryDraft? draft) {
    if (draft == null) {
      _boundDraftId = null;
      return;
    }
    if (_boundDraftId == draft.id) return;
    _boundDraftId = draft.id;
    _draftTitleCtrl.text = draft.title;
    _draftAsACtrl.text = draft.asA;
    _draftIWantCtrl.text = draft.iWant;
    _draftSoThatCtrl.text = draft.soThat;
    _draftContextCtrl.text = draft.contextNotes;
    _draftOutOfScopeCtrl.text = draft.outOfScope;
    _draftOwnerCtrl.text = draft.ownerRole;
    _draftEffortCtrl.text = draft.estimatedEffortDays?.toString() ?? '';
    _draftCriteriaOverrideCtrl.text = draft.acceptanceCriteriaOverride;
  }

  void _updateDraft(
    String draftId,
    UserStoryDraft Function(UserStoryDraft current) transform,
  ) {
    setState(() {
      _drafts = [
        for (final d in _drafts) d.id == draftId ? transform(d) : d,
      ];
    });
  }

  void _generateDeterministic({bool moveToWorkshop = true}) {
    final project = _selectedProject;
    final feature = _selectedFeature;
    if (project == null || feature == null) return;

    final nextConfig = _config.copyWith(customGuidance: _guidanceCtrl.text);
    final existing = widget.controller
        .requestsCatalogFor(widget.backlogScope)
        .requests;
    final generated = UserStorySlicingEngine.generateDeterministicDrafts(
      project: project,
      feature: feature,
      config: nextConfig,
      existingBacklogRequests: existing,
    );

    setState(() {
      _config = nextConfig;
      _drafts = generated;
      _selectedDraftId = generated.isNotEmpty ? generated.first.id : null;
      _boundDraftId = null;
      _aiError = null;
      _pendingAskUser = null;
      if (moveToWorkshop) {
        _step = _UserStoryWizardStep.workshop;
      }
    });
    _syncDraftControllers(_selectedDraft);
  }

  Future<void> _runAiRefinement({
    String? instructionOverride,
    bool generateBaseIfEmpty = false,
  }) async {
    final project = _selectedProject;
    final initiative = _selectedInitiative;
    final feature = _selectedFeature;
    if (project == null || initiative == null || feature == null || _runningAi) {
      return;
    }

    if (generateBaseIfEmpty && _drafts.isEmpty) {
      _generateDeterministic(moveToWorkshop: true);
    }

    final instruction = (instructionOverride ?? _aiRefineCtrl.text).trim();
    final effectiveInstruction = instruction.isNotEmpty
        ? instruction
        : 'Optimise ce découpage en User Stories verticales SPIDR / INVEST couvrant 100 % des exigences, règles métier, écrans UX et scénarios Gherkin de la Feature.';

    setState(() {
      _runningAi = true;
      _aiError = null;
      _aiLiveMessage = 'Analyse de la Feature ${feature.displayLabel}…';
      _pendingAskUser = null;
      _step = _UserStoryWizardStep.workshop;
    });

    try {
      final result = await widget.controller.runUserStorySlicingAi(
        project: project,
        initiative: initiative,
        feature: feature,
        config: _config.copyWith(customGuidance: _guidanceCtrl.text),
        currentDrafts: _drafts,
        userInstruction: effectiveInstruction,
        onStreamMessage: (msg) {
          if (!mounted) return;
          setState(() => _aiLiveMessage = msg);
        },
      );
      if (!mounted) return;
      setState(() {
        _aiLiveMessage = result.message;
        _pendingAskUser = result.askUser;
        if (result.hasChanges) {
          _drafts = result.drafts;
          if (_drafts.every((d) => d.id != _selectedDraftId)) {
            _selectedDraftId = _drafts.isNotEmpty ? _drafts.first.id : null;
          }
          _boundDraftId = null;
        }
        _aiRefineCtrl.clear();
      });
      _syncDraftControllers(_selectedDraft);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _aiError = error.toString();
      });
    } finally {
      if (mounted) {
        setState(() => _runningAi = false);
      }
    }
  }

  void _addEmptyDraft() {
    final feature = _selectedFeature;
    final id = 'us_${shortid.generate()}';
    final nextOrder = _drafts.length + 1;
    final created = UserStoryDraft(
      id: id,
      order: nextOrder,
      title: 'Nouvelle User Story $nextOrder',
      asA: feature != null && feature.vision.personas.isNotEmpty
          ? feature.vision.personas.first.name
          : 'Utilisateur métier',
      iWant: '',
      soThat: '',
      estimatedEffortDays: _config.granularity.defaultEffortDays,
      tags: <String>[
        'user-story',
        if (feature != null && feature.code.trim().isNotEmpty)
          feature.code.trim().toLowerCase(),
      ],
    );
    setState(() {
      _drafts = [..._drafts, created];
      _selectedDraftId = id;
      _boundDraftId = null;
    });
    _syncDraftControllers(created);
  }

  void _splitSelectedDraft() {
    final current = _selectedDraft;
    if (current == null) return;
    final idx = _drafts.indexWhere((d) => d.id == current.id);
    if (idx < 0) return;
    final (part1, part2) = UserStorySlicingEngine.splitDraft(current);
    final next = List<UserStoryDraft>.from(_drafts)
      ..[idx] = part1
      ..insert(idx + 1, part2);
    setState(() {
      _drafts = [
        for (var i = 0; i < next.length; i++) next[i].copyWith(order: i + 1),
      ];
      _selectedDraftId = part1.id;
      _boundDraftId = null;
    });
    _syncDraftControllers(part1);
  }

  void _mergeSelectedWithNext() {
    final current = _selectedDraft;
    if (current == null) return;
    final idx = _drafts.indexWhere((d) => d.id == current.id);
    if (idx < 0 || idx >= _drafts.length - 1) return;
    final nextDraft = _drafts[idx + 1];
    final merged = UserStorySlicingEngine.mergeDrafts(current, nextDraft);
    final list = <UserStoryDraft>[];
    for (var i = 0; i < _drafts.length; i++) {
      if (i == idx) {
        list.add(merged);
      } else if (i == idx + 1) {
        continue;
      } else {
        // Redirige les dépendances pointant sur nextDraft vers merged
        final d = _drafts[i];
        final remappedDeps = <String>{
          for (final dep in d.dependsOnDraftIds)
            dep == nextDraft.id ? merged.id : dep,
        }..remove(d.id);
        list.add(d.copyWith(dependsOnDraftIds: remappedDeps.toList()));
      }
    }
    setState(() {
      _drafts = [
        for (var i = 0; i < list.length; i++) list[i].copyWith(order: i + 1),
      ];
      _selectedDraftId = merged.id;
      _boundDraftId = null;
    });
    _syncDraftControllers(merged);
  }

  void _moveDraft(int index, int delta) {
    final target = index + delta;
    if (index < 0 ||
        index >= _drafts.length ||
        target < 0 ||
        target >= _drafts.length) {
      return;
    }
    final next = List<UserStoryDraft>.from(_drafts);
    final item = next.removeAt(index);
    next.insert(target, item);
    setState(() {
      _drafts = [
        for (var i = 0; i < next.length; i++) next[i].copyWith(order: i + 1),
      ];
    });
  }

  void _deleteDraft(String draftId) {
    final next = _drafts
        .where((d) => d.id != draftId)
        .map(
          (d) => d.copyWith(
            dependsOnDraftIds: d.dependsOnDraftIds
                .where((dep) => dep != draftId)
                .toList(),
          ),
        )
        .toList();
    setState(() {
      _drafts = [
        for (var i = 0; i < next.length; i++) next[i].copyWith(order: i + 1),
      ];
      if (_selectedDraftId == draftId) {
        _selectedDraftId = _drafts.isNotEmpty ? _drafts.first.id : null;
      }
      _boundDraftId = null;
    });
    _syncDraftControllers(_selectedDraft);
  }

  void _attachOrphanToDraft({
    required String draftId,
    String? requirementId,
    String? ruleId,
    String? screenId,
    String? scenarioId,
  }) {
    _updateDraft(draftId, (d) {
      List<String> addUnique(List<String> list, String? value) {
        if (value == null || list.contains(value)) return list;
        return [...list, value];
      }

      return d.copyWith(
        selected: true,
        requirementIds: addUnique(d.requirementIds, requirementId),
        businessRuleIds: addUnique(d.businessRuleIds, ruleId),
        screenIds: addUnique(d.screenIds, screenId),
        gherkinScenarioIds: addUnique(d.gherkinScenarioIds, scenarioId),
      );
    });
  }

  void _createDraftForOrphan({
    required String title,
    String? requirementId,
    String? ruleId,
    String? screenId,
    String? scenarioId,
  }) {
    final feature = _selectedFeature;
    final id = 'us_${shortid.generate()}';
    final created = UserStoryDraft(
      id: id,
      order: _drafts.length + 1,
      title: title,
      asA: feature != null && feature.vision.personas.isNotEmpty
          ? feature.vision.personas.first.name
          : 'Utilisateur métier',
      iWant: title,
      soThat: feature != null
          ? 'garantir la couverture complète de ${feature.displayLabel}'
          : 'compléter la couverture fonctionnelle',
      estimatedEffortDays: _config.granularity.defaultEffortDays,
      requirementIds: [?requirementId],
      businessRuleIds: [?ruleId],
      screenIds: [?screenId],
      gherkinScenarioIds: [?scenarioId],
      tags: <String>[
        'user-story',
        if (feature != null && feature.code.trim().isNotEmpty)
          feature.code.trim().toLowerCase(),
      ],
    );
    setState(() {
      _drafts = [..._drafts, created];
      _selectedDraftId = id;
      _boundDraftId = null;
    });
  }

  Future<void> _confirmAndCreateStories() async {
    final project = _selectedProject;
    final initiative = _selectedInitiative;
    final feature = _selectedFeature;
    if (project == null ||
        initiative == null ||
        feature == null ||
        _creating) {
      return;
    }

    final selectedDrafts = _drafts.where((d) => d.selected).toList();
    if (selectedDrafts.isEmpty) return;

    setState(() => _creating = true);
    try {
      if (_createDedicatedBacklog) {
        final desiredName = _newBacklogNameCtrl.text.trim().isNotEmpty
            ? _newBacklogNameCtrl.text.trim()
            : feature.displayLabel;
        await widget.controller.createBacklog(
          name: desiredName,
          scope: widget.backlogScope,
        );
      }

      final catalog = widget.controller.requestsCatalogFor(widget.backlogScope);
      final toCreate = UserStorySlicingEngine.buildRunRequestsFromDrafts(
        drafts: selectedDrafts,
        project: project,
        initiative: initiative,
        feature: feature,
        targetCatalog: catalog,
      );

      final created = await widget.controller.createUserStoriesBatch(
        toCreate,
        scope: widget.backlogScope,
      );
      if (!mounted) return;
      await widget.onCreated(
        created,
        openEditorRequestId: _openFirstInEditor && created.isNotEmpty
            ? created.first.id
            : null,
      );
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  void _goNext() {
    switch (_step) {
      case _UserStoryWizardStep.selectFeature:
        if (_selectedFeature == null) return;
        setState(() => _step = _UserStoryWizardStep.strategy);
      case _UserStoryWizardStep.strategy:
        if (_drafts.isEmpty) {
          _generateDeterministic(moveToWorkshop: true);
        } else {
          setState(() => _step = _UserStoryWizardStep.workshop);
        }
      case _UserStoryWizardStep.workshop:
        setState(() => _step = _UserStoryWizardStep.coverageInvest);
      case _UserStoryWizardStep.coverageInvest:
        setState(() => _step = _UserStoryWizardStep.confirmCreate);
      case _UserStoryWizardStep.confirmCreate:
        unawaited(_confirmAndCreateStories());
    }
  }

  void _goBack() {
    if (_step == _UserStoryWizardStep.selectFeature) {
      widget.onCancel();
      return;
    }
    final prevIndex = _step.index - 1;
    setState(() => _step = _UserStoryWizardStep.values[prevIndex]);
  }

  @override
  Widget build(BuildContext context) {
    final feature = _selectedFeature;
    final coverage = feature != null && _drafts.isNotEmpty
        ? UserStorySlicingEngine.analyzeCoverageAndInvest(
            feature: feature,
            drafts: _drafts,
            granularity: _config.granularity,
          )
        : null;

    return Column(
      key: const ValueKey('user-story-wizard-page'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildHeaderAndStepper(context),
        const Divider(height: 1, thickness: 1),
        Expanded(
          child: _loadingProject
              ? const Center(child: CircularProgressIndicator())
              : switch (_step) {
                  _UserStoryWizardStep.selectFeature =>
                    _buildStep1SelectFeature(context),
                  _UserStoryWizardStep.strategy => _buildStep2Strategy(context),
                  _UserStoryWizardStep.workshop => _buildStep3Workshop(
                    context,
                    coverage,
                  ),
                  _UserStoryWizardStep.coverageInvest =>
                    _buildStep4CoverageInvest(context, coverage),
                  _UserStoryWizardStep.confirmCreate =>
                    _buildStep5ConfirmCreate(context, coverage),
                },
        ),
        const Divider(height: 1, thickness: 1),
        _buildFooterBar(context, coverage),
      ],
    );
  }

  Widget _buildHeaderAndStepper(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final selectedCount = _drafts.where((d) => d.selected).length;

    return Container(
      color: colors.surfaceContainerLow,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Row(
            spacing: 10,
            children: [
              OutlinedButton.icon(
                key: const ValueKey('us-wizard-close-button'),
                onPressed: _creating ? null : widget.onCancel,
                icon: const Icon(Icons.arrow_back_rounded, size: 16),
                label: const Text('Backlog'),
              ),
              Icon(Icons.auto_stories_rounded, color: colors.primary, size: 22),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Wizard de création de User Stories (Spec · UX · Gherkin BDD)',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      _selectedFeature != null
                          ? 'Source : ${_selectedProject?.name ?? ''} › ${_selectedFeature!.displayLabel}'
                          : 'Sélectionnez une Feature spécifiée pour générer des User Stories traçables.',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (_drafts.isNotEmpty)
                Chip(
                  avatar: const Icon(Icons.checklist_rounded, size: 15),
                  label: Text('$selectedCount/${_drafts.length} US'),
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
          Row(
            children: [
              for (var i = 0; i < _UserStoryWizardStep.values.length; i++) ...[
                if (i > 0)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Icon(
                      Icons.chevron_right_rounded,
                      size: 16,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                Expanded(
                  child: _buildStepTile(
                    context,
                    _UserStoryWizardStep.values[i],
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStepTile(BuildContext context, _UserStoryWizardStep step) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final active = _step == step;
    final completed = step.index < _step.index;
    final enabled =
        !_creating &&
        (step == _UserStoryWizardStep.selectFeature ||
            (_selectedFeature != null &&
                (step == _UserStoryWizardStep.strategy || _drafts.isNotEmpty)));

    return InkWell(
      key: ValueKey('us-wizard-step-${step.name}'),
      borderRadius: BorderRadius.circular(10),
      onTap: enabled ? () => setState(() => _step = step) : null,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: active
              ? colors.primaryContainer.withValues(alpha: 0.7)
              : (completed
                    ? colors.secondaryContainer.withValues(alpha: 0.35)
                    : colors.surface),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: active
                ? colors.primary
                : (completed
                      ? colors.primary.withValues(alpha: 0.45)
                      : colors.outlineVariant),
            width: active ? 1.5 : 1,
          ),
        ),
        child: Row(
          spacing: 6,
          children: [
            CircleAvatar(
              radius: 11,
              backgroundColor: active || completed
                  ? colors.primary
                  : colors.surfaceContainerHighest,
              child: completed
                  ? Icon(Icons.check_rounded, size: 13, color: colors.onPrimary)
                  : Text(
                      '${step.number}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: active
                            ? colors.onPrimary
                            : colors.onSurfaceVariant,
                      ),
                    ),
            ),
            Expanded(
              child: Text(
                step.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                  color: enabled
                      ? colors.onSurface
                      : colors.onSurfaceVariant.withValues(alpha: 0.55),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // ÉTAPE 1 : Sélection Feature & Maturité (Readiness Gate)
  // ---------------------------------------------------------------------------
  Widget _buildStep1SelectFeature(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final project = _selectedProject;
    final initiative = _selectedInitiative;
    final feature = _selectedFeature;

    // Liste des projets sélectionnables (projet actif + recentProjects sans doublon)
    final projectChoices = <({String id, String name})>[];
    final seenProj = <String>{};
    if (widget.controller.project != null &&
        seenProj.add(widget.controller.project!.id)) {
      projectChoices.add((
        id: widget.controller.project!.id,
        name: '${widget.controller.project!.name} (actif)',
      ));
    }
    if (project != null && seenProj.add(project.id)) {
      projectChoices.add((id: project.id, name: project.name));
    }
    for (final summary in widget.controller.recentProjects) {
      if (seenProj.add(summary.id)) {
        projectChoices.add((id: summary.id, name: summary.name));
      }
    }

    if (projectChoices.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 12,
            children: [
              Icon(
                Icons.folder_off_outlined,
                size: 48,
                color: colors.onSurfaceVariant,
              ),
              Text(
                'Aucun projet Spec trouvé dans ce workspace',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                'Créez et validez d’abord une Feature dans Spec / UX / Gherkin BDD pour pouvoir la découper en User Stories.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final features = initiative == null
        ? const <SpecFeatureSpec>[]
        : initiative.features
              .where(
                (f) =>
                    !_onlyValidatedFeatures ||
                    f.effectiveStatus == SpecPortfolioStatus.validated,
              )
              .toList();

    final readiness = project != null && feature != null
        ? UserStorySlicingEngine.evaluateReadiness(project, feature)
        : null;
    final existingStories = feature == null
        ? const <RunRequest>[]
        : widget.controller
              .requestsCatalogFor(widget.backlogScope)
              .requests
              .where((r) => r.links.featureId == feature.id)
              .toList();

    return SingleChildScrollView(
      key: const ValueKey('us-wizard-step1-body'),
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1020),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: colors.outlineVariant),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 12,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '1. Choisissez la Feature source',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          FilterChip(
                            key: const ValueKey('us-wizard-only-validated-chip'),
                            label: const Text('Validées uniquement'),
                            selected: _onlyValidatedFeatures,
                            visualDensity: VisualDensity.compact,
                            onSelected: (sel) => setState(() {
                              _onlyValidatedFeatures = sel;
                            }),
                          ),
                        ],
                      ),
                      Row(
                        spacing: 12,
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              key: const ValueKey('us-wizard-project-dropdown'),
                              initialValue: project?.id,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Projet Spec',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                              items: [
                                for (final p in projectChoices)
                                  DropdownMenuItem(
                                    value: p.id,
                                    child: Text(
                                      p.name,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                              onChanged: (nextId) async {
                                if (nextId == null ||
                                    nextId == _selectedProject?.id) {
                                  return;
                                }
                                setState(() => _loadingProject = true);
                                final loaded = await widget.controller
                                    .loadWorkspaceProjectById(nextId);
                                if (!mounted) return;
                                setState(() {
                                  _applySelectedProject(loaded);
                                  _loadingProject = false;
                                });
                              },
                            ),
                          ),
                          if (project != null)
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                key: const ValueKey(
                                  'us-wizard-initiative-dropdown',
                                ),
                                initialValue: initiative?.id,
                                isExpanded: true,
                                decoration: const InputDecoration(
                                  labelText: 'Initiative',
                                  isDense: true,
                                  border: OutlineInputBorder(),
                                ),
                                items: [
                                  for (final init in project.initiatives)
                                    DropdownMenuItem(
                                      value: init.id,
                                      child: Text(
                                        init.displayLabel,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                ],
                                onChanged: (nextInitId) {
                                  if (nextInitId == null) return;
                                  final nextInit = project.initiatives
                                      .where((i) => i.id == nextInitId)
                                      .firstOrNull;
                                  setState(() {
                                    _selectedInitiativeId = nextInitId;
                                    _selectedFeatureId =
                                        nextInit?.features.firstOrNull?.id;
                                    _drafts = const <UserStoryDraft>[];
                                  });
                                },
                              ),
                            ),
                        ],
                      ),
                      if (features.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: colors.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            spacing: 10,
                            children: [
                              Icon(
                                Icons.info_outline_rounded,
                                color: colors.primary,
                              ),
                              Expanded(
                                child: Text(
                                  _onlyValidatedFeatures
                                      ? 'Aucune Feature n’est marquée « Validée » dans cette initiative. Désactivez le filtre « Validées uniquement » pour découper une Feature en cours.'
                                      : 'Cette initiative ne contient aucune Feature.',
                                  style: theme.textTheme.bodySmall,
                                ),
                              ),
                              if (_onlyValidatedFeatures)
                                TextButton(
                                  onPressed: () => setState(
                                    () => _onlyValidatedFeatures = false,
                                  ),
                                  child: const Text('Tout afficher'),
                                ),
                            ],
                          ),
                        )
                      else
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final f in features)
                              ChoiceChip(
                                key: ValueKey('us-wizard-feature-chip-${f.id}'),
                                avatar: Icon(
                                  f.effectiveStatus ==
                                          SpecPortfolioStatus.validated
                                      ? Icons.verified_rounded
                                      : Icons.pending_outlined,
                                  size: 16,
                                  color: f.effectiveStatus ==
                                          SpecPortfolioStatus.validated
                                      ? Colors.green.shade700
                                      : colors.onSurfaceVariant,
                                ),
                                label: Text(
                                  '${f.displayLabel} · ${f.effectiveStatus.label}',
                                ),
                                selected: feature?.id == f.id,
                                onSelected: (_) {
                                  setState(() {
                                    _selectedFeatureId = f.id;
                                    _drafts = const <UserStoryDraft>[];
                                    _selectedDraftId = null;
                                    _newBacklogNameCtrl.text = f.displayLabel;
                                  });
                                },
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),

              if (feature != null && readiness != null) ...[
                // Bilan de maturité 3 piliers (Readiness Gate)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 12,
                  children: [
                    Expanded(
                      child: _ReadinessPillarCard(
                        title: 'Spécification métier',
                        icon: Icons.description_outlined,
                        status: readiness.specStatus,
                        subtitle:
                            '${readiness.specValidatedStages}/${readiness.specTotalStages} étapes validées',
                        metrics: [
                          '${readiness.requirementsCount} exigence(s) EXF',
                          '${readiness.useCasesCount} Use Case(s)',
                          '${readiness.businessRulesCount} règle(s) RG',
                          '${readiness.businessObjectsCount} objet(s) métier',
                        ],
                      ),
                    ),
                    Expanded(
                      child: _ReadinessPillarCard(
                        title: 'UX & Parcours',
                        icon: Icons.design_services_outlined,
                        status: readiness.uxStatus,
                        subtitle:
                            '${readiness.uxValidatedStages}/${readiness.uxTotalStages} étapes validées',
                        metrics: [
                          '${readiness.journeysCount} parcours JRN',
                          '${readiness.screensCount} écran(s) SCR',
                          '${readiness.documentsCount} document(s) DOC',
                        ],
                      ),
                    ),
                    Expanded(
                      child: _ReadinessPillarCard(
                        title: 'Gherkin BDD & QA',
                        icon: Icons.science_outlined,
                        status: readiness.qaStatus,
                        subtitle:
                            '${readiness.qaValidatedStages}/${readiness.qaTotalStages} étapes validées',
                        metrics: [
                          '${readiness.gherkinFeaturesCount} feature(s) BDD',
                          '${readiness.gherkinScenariosCount} scénario(s) SCN',
                          '${readiness.fixturesCount} fixture(s) FIX',
                          '${readiness.tddSuitesCount} suite(s) TDD',
                        ],
                      ),
                    ),
                  ],
                ),

                if (readiness.warnings.isNotEmpty)
                  Container(
                    key: const ValueKey('us-wizard-readiness-warning-banner'),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.amber.shade800.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Colors.amber.shade800.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 6,
                      children: [
                        Row(
                          spacing: 8,
                          children: [
                            Icon(
                              Icons.warning_amber_rounded,
                              size: 18,
                              color: Colors.amber.shade900,
                            ),
                            Expanded(
                              child: Text(
                                'Feature partiellement validée (préparation ${readiness.readinessPercent}%) — vous pouvez continuer',
                                style: theme.textTheme.labelLarge?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: Colors.amber.shade900,
                                ),
                              ),
                            ),
                          ],
                        ),
                        for (final w in readiness.warnings)
                          Text('• $w', style: theme.textTheme.bodySmall),
                      ],
                    ),
                  ),

                if (existingStories.isNotEmpty)
                  Container(
                    key: const ValueKey('us-wizard-existing-stories-banner'),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: colors.primaryContainer.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: colors.primary.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      spacing: 10,
                      children: [
                        Icon(Icons.history_rounded, color: colors.primary),
                        Expanded(
                          child: Text(
                            '${existingStories.length} User Story(ies) déjà liée(s) à ${feature.displayLabel} dans ce backlog (${existingStories.map((e) => e.code).take(5).join(', ')}). Les correspondances éventuelles seront signalées à l’étape 3.',
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // ÉTAPE 2 : Stratégie de découpage & Granularité
  // ---------------------------------------------------------------------------
  Widget _buildStep2Strategy(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return SingleChildScrollView(
      key: const ValueKey('us-wizard-step2-body'),
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 980),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              Text(
                'Choisissez l’axe de découpage vertical de « ${_selectedFeature?.displayLabel ?? ''} »',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final strategy in UserStorySlicingStrategy.values)
                    SizedBox(
                      width: 470,
                      child: InkWell(
                        key: ValueKey('us-wizard-strategy-${strategy.name}'),
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => setState(
                          () => _config = _config.copyWith(strategy: strategy),
                        ),
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: _config.strategy == strategy
                                ? colors.primaryContainer.withValues(alpha: 0.45)
                                : colors.surface,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: _config.strategy == strategy
                                  ? colors.primary
                                  : colors.outlineVariant,
                              width: _config.strategy == strategy ? 1.6 : 1,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 4,
                            children: [
                              Row(
                                spacing: 8,
                                children: [
                                  Icon(
                                    _config.strategy == strategy
                                        ? Icons.radio_button_checked_rounded
                                        : Icons.radio_button_off_rounded,
                                    size: 18,
                                    color: _config.strategy == strategy
                                        ? colors.primary
                                        : colors.onSurfaceVariant,
                                  ),
                                  Expanded(
                                    child: Text(
                                      strategy.label,
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                  ),
                                ],
                              ),
                              Text(
                                strategy.description,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),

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
                    spacing: 14,
                    children: [
                      Text(
                        'Granularité cible & périmètre MoSCoW',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SegmentedButton<UserStoryGranularity>(
                        key: const ValueKey('us-wizard-granularity-selector'),
                        showSelectedIcon: false,
                        segments: [
                          for (final g in UserStoryGranularity.values)
                            ButtonSegment<UserStoryGranularity>(
                              value: g,
                              label: Text(g.label),
                            ),
                        ],
                        selected: <UserStoryGranularity>{_config.granularity},
                        onSelectionChanged: (sel) => setState(
                          () => _config = _config.copyWith(
                            granularity: sel.first,
                          ),
                        ),
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'Priorités EXF incluses :',
                            style: theme.textTheme.labelMedium,
                          ),
                          for (final prio in RequirementPriority.values)
                            FilterChip(
                              key: ValueKey('us-wizard-moscow-${prio.name}'),
                              label: Text('${prio.code} (${prio.label})'),
                              selected: _config.includedPriorities.contains(
                                prio,
                              ),
                              visualDensity: VisualDensity.compact,
                              onSelected: (sel) {
                                final next = Set<RequirementPriority>.from(
                                  _config.includedPriorities,
                                );
                                if (sel) {
                                  next.add(prio);
                                } else if (next.length > 1) {
                                  next.remove(prio);
                                }
                                setState(
                                  () => _config = _config.copyWith(
                                    includedPriorities: next,
                                  ),
                                );
                              },
                            ),
                        ],
                      ),
                      SwitchListTile(
                        key: const ValueKey('us-wizard-enabler-switch'),
                        contentPadding: EdgeInsets.zero,
                        value: _config.includeTechnicalEnabler,
                        onChanged: (v) => setState(
                          () => _config = _config.copyWith(
                            includeTechnicalEnabler: v,
                          ),
                        ),
                        title: const Text(
                          'Inclure un ticket Enabler technique / socle en tête',
                        ),
                        subtitle: const Text(
                          'Crée une story technique initiale pour les modèles de données, routes/guards UX et fixtures QA.',
                        ),
                      ),
                      TextField(
                        key: const ValueKey('us-wizard-guidance-input'),
                        controller: _guidanceCtrl,
                        minLines: 2,
                        maxLines: 4,
                        decoration: const InputDecoration(
                          labelText: 'Consignes libres de découpage (optionnel)',
                          hintText:
                              'Ex. : isoler le MVP en 3 stories de 2 jours, séparer l’export PDF dans une story dédiée…',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              Wrap(
                spacing: 12,
                runSpacing: 8,
                alignment: WrapAlignment.end,
                children: [
                  FilledButton.tonalIcon(
                    key: const ValueKey('us-wizard-generate-deterministic-btn'),
                    onPressed: () =>
                        _generateDeterministic(moveToWorkshop: true),
                    icon: const Icon(Icons.bolt_rounded, size: 18),
                    label: const Text('Générer le découpage (instantané)'),
                  ),
                  FilledButton.icon(
                    key: const ValueKey('us-wizard-generate-ai-btn'),
                    onPressed: _runningAi
                        ? null
                        : () => _runAiRefinement(generateBaseIfEmpty: true),
                    icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                    label: const Text('Générer & optimiser avec l’IA'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // ÉTAPE 3 : Atelier User Stories (Maître / Détail + Affinage IA)
  // ---------------------------------------------------------------------------
  Widget _buildStep3Workshop(
    BuildContext context,
    FeatureCoverageReport? coverage,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final selected = _selectedDraft;
    _syncDraftControllers(selected);

    return LayoutBuilder(
      builder: (context, constraints) {
        final leftWidth = (constraints.maxWidth * 0.36).clamp(300.0, 440.0);
        return Row(
          key: const ValueKey('us-wizard-step3-body'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: leftWidth,
              child: Container(
                color: colors.surfaceContainerLow.withValues(alpha: 0.4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Barre d'outils de gestion de la liste des US
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          FilledButton.tonalIcon(
                            key: const ValueKey('us-wizard-add-draft-btn'),
                            onPressed: _addEmptyDraft,
                            icon: const Icon(Icons.add_rounded, size: 16),
                            label: const Text('Ajouter'),
                          ),
                          OutlinedButton.icon(
                            key: const ValueKey('us-wizard-split-draft-btn'),
                            onPressed: selected == null
                                ? null
                                : _splitSelectedDraft,
                            icon: const Icon(Icons.call_split_rounded, size: 15),
                            label: const Text('Scinder'),
                          ),
                          OutlinedButton.icon(
                            key: const ValueKey('us-wizard-merge-draft-btn'),
                            onPressed:
                                selected == null ||
                                    _drafts.indexOf(selected) >=
                                        _drafts.length - 1
                                ? null
                                : _mergeSelectedWithNext,
                            icon: const Icon(Icons.call_merge_rounded, size: 15),
                            label: const Text('Fusionner'),
                          ),
                        ],
                      ),
                    ),

                    // Encart d'affinage IA rapide
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: colors.surface,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: colors.outlineVariant),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: 6,
                          children: [
                            Row(
                              spacing: 6,
                              children: [
                                Expanded(
                                  child: TextField(
                                    key: const ValueKey(
                                      'us-wizard-ai-refine-input',
                                    ),
                                    controller: _aiRefineCtrl,
                                    enabled: !_runningAi,
                                    decoration: const InputDecoration(
                                      hintText:
                                          'Affiner via IA (ex. « scinder les cas d’erreur »)…',
                                      isDense: true,
                                      border: OutlineInputBorder(),
                                    ),
                                    onSubmitted: (_) => _runAiRefinement(),
                                  ),
                                ),
                                FilledButton.icon(
                                  key: const ValueKey('us-wizard-ai-refine-btn'),
                                  onPressed: _runningAi
                                      ? null
                                      : () => _runAiRefinement(),
                                  icon: _runningAi
                                      ? const SizedBox(
                                          width: 14,
                                          height: 14,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(
                                          Icons.auto_awesome_rounded,
                                          size: 15,
                                        ),
                                  label: const Text('IA'),
                                ),
                              ],
                            ),
                            if (_aiLiveMessage.isNotEmpty)
                              Text(
                                _aiLiveMessage,
                                maxLines: 4,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            if (_aiError != null)
                              Text(
                                _aiError!,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.error,
                                ),
                              ),
                            if (_pendingAskUser != null)
                              VibeAskUserCard(
                                request: _pendingAskUser!,
                                sending: _runningAi,
                                onSkip: () =>
                                    setState(() => _pendingAskUser = null),
                                onSubmit: (answers) {
                                  final summary = answers.entries
                                      .map((e) => '${e.key}: ${e.value}')
                                      .join(' ; ');
                                  unawaited(
                                    _runAiRefinement(
                                      instructionOverride:
                                          'Réponses aux questions : $summary',
                                    ),
                                  );
                                },
                              ),
                          ],
                        ),
                      ),
                    ),

                    const Divider(height: 1, thickness: 1),
                    Expanded(
                      child: ListView.separated(
                        padding: const EdgeInsets.all(10),
                        itemCount: _drafts.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final draft = _drafts[index];
                          final isSelected = draft.id == selected?.id;
                          final score =
                              coverage?.investScoresByDraftId[draft.id];
                          return _buildDraftListTile(
                            context,
                            draft: draft,
                            index: index,
                            isSelected: isSelected,
                            investScore: score,
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const VerticalDivider(width: 1, thickness: 1),
            Expanded(
              child: selected == null
                  ? const Center(
                      child: Text(
                        'Sélectionnez ou ajoutez une User Story à gauche.',
                      ),
                    )
                  : _buildDraftDetailEditor(context, selected),
            ),
          ],
        );
      },
    );
  }

  Widget _buildDraftListTile(
    BuildContext context, {
    required UserStoryDraft draft,
    required int index,
    required bool isSelected,
    int? investScore,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final scoreColor = investScore == null
        ? colors.onSurfaceVariant
        : (investScore >= 85
              ? Colors.green.shade700
              : (investScore >= 65 ? Colors.amber.shade800 : colors.error));

    return Card(
      key: ValueKey('us-wizard-draft-tile-${draft.id}'),
      elevation: 0,
      margin: EdgeInsets.zero,
      color: isSelected
          ? colors.primaryContainer.withValues(alpha: 0.45)
          : colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: isSelected ? colors.primary : colors.outlineVariant,
          width: isSelected ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () {
          setState(() {
            _selectedDraftId = draft.id;
            _boundDraftId = null;
          });
          _syncDraftControllers(draft);
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 8, 8, 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Checkbox(
                key: ValueKey('us-wizard-draft-check-${draft.id}'),
                value: draft.selected,
                visualDensity: VisualDensity.compact,
                onChanged: (v) => _updateDraft(
                  draft.id,
                  (d) => d.copyWith(selected: v ?? true),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    Row(
                      spacing: 6,
                      children: [
                        Text(
                          '#${draft.order}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: colors.primary,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            draft.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      children: [
                        if (investScore != null)
                          _MiniChip(
                            label: 'INVEST $investScore%',
                            color: scoreColor,
                          ),
                        if (draft.requirementIds.isNotEmpty)
                          _MiniChip(
                            label: '${draft.requirementIds.length} EXF',
                            color: colors.primary,
                          ),
                        if (draft.businessRuleIds.isNotEmpty)
                          _MiniChip(
                            label: '${draft.businessRuleIds.length} RG',
                            color: Colors.indigo.shade700,
                          ),
                        if (draft.screenIds.isNotEmpty)
                          _MiniChip(
                            label: '${draft.screenIds.length} SCR',
                            color: Colors.teal.shade700,
                          ),
                        if (draft.gherkinScenarioIds.isNotEmpty)
                          _MiniChip(
                            label: '${draft.gherkinScenarioIds.length} SCN',
                            color: Colors.purple.shade700,
                          ),
                        if (draft.existingRequestId != null)
                          _MiniChip(
                            label: 'Déjà dans backlog',
                            color: Colors.amber.shade900,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_upward_rounded, size: 15),
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Monter',
                    onPressed: index > 0 ? () => _moveDraft(index, -1) : null,
                  ),
                  IconButton(
                    icon: const Icon(Icons.arrow_downward_rounded, size: 15),
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Descendre',
                    onPressed: index < _drafts.length - 1
                        ? () => _moveDraft(index, 1)
                        : null,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDraftDetailEditor(BuildContext context, UserStoryDraft draft) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final project = _selectedProject!;
    final feature = _selectedFeature!;

    final allScenarios = [
      for (final bdd in feature.qaSpec.features) ...bdd.scenarios,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          color: colors.surfaceContainerLowest,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            spacing: 10,
            children: [
              SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: false,
                    icon: Icon(Icons.edit_outlined, size: 15),
                    label: Text('Édition structurée'),
                  ),
                  ButtonSegment(
                    value: true,
                    icon: Icon(Icons.visibility_outlined, size: 15),
                    label: Text('Aperçu Markdown'),
                  ),
                ],
                selected: <bool>{_showDraftPreview},
                onSelectionChanged: (sel) =>
                    setState(() => _showDraftPreview = sel.first),
              ),
              const Spacer(),
              IconButton(
                tooltip: 'Supprimer cette User Story',
                onPressed: _drafts.length > 1
                    ? () => _deleteDraft(draft.id)
                    : null,
                icon: Icon(Icons.delete_outline_rounded, color: colors.error),
              ),
            ],
          ),
        ),
        const Divider(height: 1, thickness: 1),
        Expanded(
          child: _showDraftPreview
              ? SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 16,
                    children: [
                      Text(
                        draft.title,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      MarkdownInlineContent(
                        markdown:
                            UserStorySlicingEngine.renderStoryDescriptionMarkdown(
                              draft: draft,
                              project: project,
                              feature: feature,
                            ),
                      ),
                      const Divider(),
                      Text(
                        'Critères d’acceptation',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      MarkdownInlineContent(
                        markdown:
                            UserStorySlicingEngine.renderAcceptanceCriteriaMarkdown(
                              draft: draft,
                              feature: feature,
                            ),
                      ),
                    ],
                  ),
                )
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 12,
                    children: [
                      TextField(
                        key: const ValueKey('us-wizard-draft-title-field'),
                        controller: _draftTitleCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Titre de la User Story *',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (v) => _updateDraft(
                          draft.id,
                          (d) => d.copyWith(title: v),
                        ),
                      ),
                      Row(
                        spacing: 10,
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _draftAsACtrl,
                              decoration: const InputDecoration(
                                labelText: 'En tant que (Persona)',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                              onChanged: (v) => _updateDraft(
                                draft.id,
                                (d) => d.copyWith(asA: v),
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 120,
                            child: TextField(
                              controller: _draftEffortCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              decoration: const InputDecoration(
                                labelText: 'Effort (j/h)',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                              onChanged: (v) {
                                final parsed = double.tryParse(
                                  v.trim().replaceAll(',', '.'),
                                );
                                _updateDraft(
                                  draft.id,
                                  (d) => parsed != null && parsed > 0
                                      ? d.copyWith(estimatedEffortDays: parsed)
                                      : d.copyWith(
                                          clearEstimatedEffortDays: true,
                                        ),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                      TextField(
                        controller: _draftIWantCtrl,
                        minLines: 1,
                        maxLines: 3,
                        decoration: const InputDecoration(
                          labelText: 'Je veux (Capacité)',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (v) => _updateDraft(
                          draft.id,
                          (d) => d.copyWith(iWant: v),
                        ),
                      ),
                      TextField(
                        controller: _draftSoThatCtrl,
                        minLines: 1,
                        maxLines: 3,
                        decoration: const InputDecoration(
                          labelText: 'Afin de (Valeur métier)',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (v) => _updateDraft(
                          draft.id,
                          (d) => d.copyWith(soThat: v),
                        ),
                      ),

                      // Qualification
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        children: [
                          SizedBox(
                            width: 190,
                            child: DropdownButtonFormField<RunRequestType>(
                              initialValue: draft.type,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Type',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                              items: [
                                for (final t in [
                                  RunRequestType.productEnhancement,
                                  RunRequestType.technicalEnhancement,
                                  RunRequestType.architecture,
                                  RunRequestType.aiInitiative,
                                  RunRequestType.technicalDebt,
                                ])
                                  DropdownMenuItem(
                                    value: t,
                                    child: Text(t.label),
                                  ),
                              ],
                              onChanged: (v) {
                                if (v != null) {
                                  _updateDraft(
                                    draft.id,
                                    (d) => d.copyWith(type: v),
                                  );
                                }
                              },
                            ),
                          ),
                          SizedBox(
                            width: 145,
                            child: DropdownButtonFormField<RunImpactLevel>(
                              initialValue: draft.businessImpact,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Impact Business',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                              items: [
                                for (final l in RunImpactLevel.values)
                                  DropdownMenuItem(
                                    value: l,
                                    child: Text(l.labelFr),
                                  ),
                              ],
                              onChanged: (v) {
                                if (v != null) {
                                  _updateDraft(
                                    draft.id,
                                    (d) => d.copyWith(businessImpact: v),
                                  );
                                }
                              },
                            ),
                          ),
                          SizedBox(
                            width: 130,
                            child: DropdownButtonFormField<RunRequestLevel>(
                              initialValue: draft.complexity,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Complexité',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                              items: [
                                for (final l in RunRequestLevel.values)
                                  DropdownMenuItem(
                                    value: l,
                                    child: Text(l.labelFr),
                                  ),
                              ],
                              onChanged: (v) {
                                if (v != null) {
                                  _updateDraft(
                                    draft.id,
                                    (d) => d.copyWith(complexity: v),
                                  );
                                }
                              },
                            ),
                          ),
                          SizedBox(
                            width: 130,
                            child: DropdownButtonFormField<RunRequestLevel>(
                              initialValue: draft.risk,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Risque',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                              items: [
                                for (final l in RunRequestLevel.values)
                                  DropdownMenuItem(
                                    value: l,
                                    child: Text(l.labelFr),
                                  ),
                              ],
                              onChanged: (v) {
                                if (v != null) {
                                  _updateDraft(
                                    draft.id,
                                    (d) => d.copyWith(risk: v),
                                  );
                                }
                              },
                            ),
                          ),
                        ],
                      ),

                      // Dépendances entre User Stories
                      if (_drafts.length > 1) ...[
                        Text(
                          'Dépend des User Stories suivantes (prérequis)',
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final other in _drafts)
                              if (other.id != draft.id)
                                FilterChip(
                                  label: Text('#${other.order} ${other.title}'),
                                  selected: draft.dependsOnDraftIds.contains(
                                    other.id,
                                  ),
                                  visualDensity: VisualDensity.compact,
                                  onSelected: (sel) {
                                    final next = List<String>.from(
                                      draft.dependsOnDraftIds,
                                    );
                                    if (sel) {
                                      next.add(other.id);
                                    } else {
                                      next.remove(other.id);
                                    }
                                    _updateDraft(
                                      draft.id,
                                      (d) =>
                                          d.copyWith(dependsOnDraftIds: next),
                                    );
                                  },
                                ),
                          ],
                        ),
                      ],

                      // Artefacts Spec / UX / Gherkin rattachés
                      _ArtifactChipPicker(
                        title:
                            'Exigences Spec (${draft.requirementIds.length}/${feature.cahierDesCharges.functionalRequirements.length})',
                        items: [
                          for (final r
                              in feature
                                  .cahierDesCharges
                                  .functionalRequirements)
                            (id: r.id, label: '${r.code} · ${r.title}'),
                        ],
                        selectedIds: draft.requirementIds,
                        onToggle: (id, sel) {
                          final next = List<String>.from(draft.requirementIds);
                          sel ? next.add(id) : next.remove(id);
                          _updateDraft(
                            draft.id,
                            (d) => d.copyWith(requirementIds: next),
                          );
                        },
                      ),
                      _ArtifactChipPicker(
                        title:
                            'Règles métier (${draft.businessRuleIds.length}/${feature.businessRules.length})',
                        items: [
                          for (final r in feature.businessRules)
                            (id: r.id, label: '${r.code} · ${r.title}'),
                        ],
                        selectedIds: draft.businessRuleIds,
                        onToggle: (id, sel) {
                          final next = List<String>.from(draft.businessRuleIds);
                          sel ? next.add(id) : next.remove(id);
                          _updateDraft(
                            draft.id,
                            (d) => d.copyWith(businessRuleIds: next),
                          );
                        },
                      ),
                      _ArtifactChipPicker(
                        title:
                            'Écrans UX (${draft.screenIds.length}/${feature.uxSpec.screens.length})',
                        items: [
                          for (final s in feature.uxSpec.screens)
                            (id: s.id, label: '${s.code} · ${s.name}'),
                        ],
                        selectedIds: draft.screenIds,
                        onToggle: (id, sel) {
                          final next = List<String>.from(draft.screenIds);
                          sel ? next.add(id) : next.remove(id);
                          _updateDraft(
                            draft.id,
                            (d) => d.copyWith(screenIds: next),
                          );
                        },
                      ),
                      _ArtifactChipPicker(
                        title:
                            'Scénarios Gherkin BDD (${draft.gherkinScenarioIds.length}/${allScenarios.length})',
                        items: [
                          for (final s in allScenarios)
                            (id: s.id, label: '${s.code} · ${s.title}'),
                        ],
                        selectedIds: draft.gherkinScenarioIds,
                        onToggle: (id, sel) {
                          final next = List<String>.from(
                            draft.gherkinScenarioIds,
                          );
                          sel ? next.add(id) : next.remove(id);
                          _updateDraft(
                            draft.id,
                            (d) => d.copyWith(gherkinScenarioIds: next),
                          );
                        },
                      ),

                      // Sous-tâches
                      Text(
                        'Sous-tâches (${draft.subtasks.length})',
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      for (final st in draft.subtasks)
                        Row(
                          spacing: 6,
                          children: [
                            const Icon(Icons.subdirectory_arrow_right, size: 15),
                            Expanded(
                              child: Text(
                                st.owner.isNotEmpty
                                    ? '${st.title} (${st.owner})'
                                    : st.title,
                                style: theme.textTheme.bodySmall,
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.close_rounded, size: 15),
                              visualDensity: VisualDensity.compact,
                              onPressed: () => _updateDraft(
                                draft.id,
                                (d) => d.copyWith(
                                  subtasks: d.subtasks
                                      .where((x) => x.id != st.id)
                                      .toList(),
                                ),
                              ),
                            ),
                          ],
                        ),
                      Row(
                        spacing: 6,
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _newSubtaskCtrl,
                              decoration: const InputDecoration(
                                hintText: 'Ajouter une sous-tâche…',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                              onSubmitted: (_) => _addSubtaskToSelected(draft),
                            ),
                          ),
                          IconButton.filledTonal(
                            onPressed: () => _addSubtaskToSelected(draft),
                            icon: const Icon(Icons.add_rounded, size: 18),
                          ),
                        ],
                      ),

                      TextField(
                        controller: _draftContextCtrl,
                        minLines: 2,
                        maxLines: 4,
                        decoration: const InputDecoration(
                          labelText: 'Contexte & notes complémentaires',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (v) => _updateDraft(
                          draft.id,
                          (d) => d.copyWith(contextNotes: v),
                        ),
                      ),
                      TextField(
                        controller: _draftCriteriaOverrideCtrl,
                        minLines: 2,
                        maxLines: 4,
                        decoration: const InputDecoration(
                          labelText:
                              'Critères d’acceptation additionnels (Markdown)',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (v) => _updateDraft(
                          draft.id,
                          (d) => d.copyWith(acceptanceCriteriaOverride: v),
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }

  void _addSubtaskToSelected(UserStoryDraft draft) {
    final title = _newSubtaskCtrl.text.trim();
    if (title.isEmpty) return;
    _newSubtaskCtrl.clear();
    _updateDraft(
      draft.id,
      (d) => d.copyWith(
        subtasks: [
          ...d.subtasks,
          RunRequestSubtask(
            id: 'sub_${shortid.generate()}',
            title: title,
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // ÉTAPE 4 : Matrice de couverture 100 % & Audit INVEST
  // ---------------------------------------------------------------------------
  Widget _buildStep4CoverageInvest(
    BuildContext context,
    FeatureCoverageReport? coverage,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final feature = _selectedFeature;
    if (feature == null || coverage == null) {
      return const Center(child: Text('Aucune User Story générée.'));
    }

    final selectedDrafts = _drafts.where((d) => d.selected).toList();
    final reqById = {
      for (final r in feature.cahierDesCharges.functionalRequirements) r.id: r,
    };
    final ruleById = {for (final r in feature.businessRules) r.id: r};
    final screenById = {for (final s in feature.uxSpec.screens) s.id: s};
    final scenarioById = {
      for (final bdd in feature.qaSpec.features)
        for (final s in bdd.scenarios) s.id: s,
    };

    return SingleChildScrollView(
      key: const ValueKey('us-wizard-step4-body'),
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1020),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              // KPI de couverture
              Row(
                spacing: 12,
                children: [
                  Expanded(
                    child: _CoverageKpiCard(
                      label: 'Couverture globale',
                      value: '${coverage.overallCoveragePercent}%',
                      detail: '${coverage.totalUncoveredCount} orphelin(s)',
                      highlightColor: coverage.totalUncoveredCount == 0
                          ? Colors.green.shade700
                          : Colors.amber.shade800,
                    ),
                  ),
                  Expanded(
                    child: _CoverageKpiCard(
                      label: 'Exigences EXF',
                      value:
                          '${coverage.coveredRequirementIds.length}/${coverage.totalRequirements}',
                      detail:
                          '${coverage.uncoveredRequirementIds.length} non couverte(s)',
                      highlightColor: coverage.uncoveredRequirementIds.isEmpty
                          ? Colors.green.shade700
                          : Colors.amber.shade800,
                    ),
                  ),
                  Expanded(
                    child: _CoverageKpiCard(
                      label: 'Règles RG',
                      value:
                          '${coverage.coveredRuleIds.length}/${coverage.totalRules}',
                      detail:
                          '${coverage.uncoveredRuleIds.length} non couverte(s)',
                      highlightColor: coverage.uncoveredRuleIds.isEmpty
                          ? Colors.green.shade700
                          : Colors.amber.shade800,
                    ),
                  ),
                  Expanded(
                    child: _CoverageKpiCard(
                      label: 'Écrans SCR',
                      value:
                          '${coverage.coveredScreenIds.length}/${coverage.totalScreens}',
                      detail:
                          '${coverage.uncoveredScreenIds.length} non couvert(s)',
                      highlightColor: coverage.uncoveredScreenIds.isEmpty
                          ? Colors.green.shade700
                          : Colors.amber.shade800,
                    ),
                  ),
                  Expanded(
                    child: _CoverageKpiCard(
                      label: 'Scénarios Gherkin',
                      value:
                          '${coverage.coveredScenarioIds.length}/${coverage.totalScenarios}',
                      detail:
                          '${coverage.uncoveredScenarioIds.length} non couvert(s)',
                      highlightColor: coverage.uncoveredScenarioIds.isEmpty
                          ? Colors.green.shade700
                          : Colors.amber.shade800,
                    ),
                  ),
                ],
              ),

              // Artefacts orphelins avec rattachement ou création rapide
              if (coverage.totalUncoveredCount > 0)
                Card(
                  key: const ValueKey('us-wizard-orphans-card'),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(
                      color: Colors.amber.shade800.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 10,
                      children: [
                        Row(
                          spacing: 8,
                          children: [
                            Icon(
                              Icons.link_off_rounded,
                              color: Colors.amber.shade900,
                            ),
                            Expanded(
                              child: Text(
                                'Artefacts orphelins (${coverage.totalUncoveredCount}) — rattachez-les ou créez une US',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        for (final reqId in coverage.uncoveredRequirementIds)
                          _OrphanArtifactRow(
                            key: ValueKey('orphan-req-$reqId'),
                            badge: 'EXF',
                            label:
                                '${reqById[reqId]?.code ?? reqId} · ${reqById[reqId]?.title ?? ''}',
                            drafts: selectedDrafts,
                            onAttach: (draftId) => _attachOrphanToDraft(
                              draftId: draftId,
                              requirementId: reqId,
                            ),
                            onCreateStory: () => _createDraftForOrphan(
                              title: reqById[reqId]?.title ?? reqId,
                              requirementId: reqId,
                            ),
                          ),
                        for (final ruleId in coverage.uncoveredRuleIds)
                          _OrphanArtifactRow(
                            key: ValueKey('orphan-rule-$ruleId'),
                            badge: 'RG',
                            label:
                                '${ruleById[ruleId]?.code ?? ruleId} · ${ruleById[ruleId]?.title ?? ''}',
                            drafts: selectedDrafts,
                            onAttach: (draftId) => _attachOrphanToDraft(
                              draftId: draftId,
                              ruleId: ruleId,
                            ),
                            onCreateStory: () => _createDraftForOrphan(
                              title:
                                  'Appliquer ${ruleById[ruleId]?.code ?? ''} · ${ruleById[ruleId]?.title ?? ruleId}',
                              ruleId: ruleId,
                            ),
                          ),
                        for (final scrId in coverage.uncoveredScreenIds)
                          _OrphanArtifactRow(
                            key: ValueKey('orphan-screen-$scrId'),
                            badge: 'SCR',
                            label:
                                '${screenById[scrId]?.code ?? scrId} · ${screenById[scrId]?.name ?? ''}',
                            drafts: selectedDrafts,
                            onAttach: (draftId) => _attachOrphanToDraft(
                              draftId: draftId,
                              screenId: scrId,
                            ),
                            onCreateStory: () => _createDraftForOrphan(
                              title:
                                  'Écran ${screenById[scrId]?.name ?? scrId}',
                              screenId: scrId,
                            ),
                          ),
                        for (final scnId in coverage.uncoveredScenarioIds)
                          _OrphanArtifactRow(
                            key: ValueKey('orphan-scenario-$scnId'),
                            badge: 'SCN',
                            label:
                                '${scenarioById[scnId]?.code ?? scnId} · ${scenarioById[scnId]?.title ?? ''}',
                            drafts: selectedDrafts,
                            onAttach: (draftId) => _attachOrphanToDraft(
                              draftId: draftId,
                              scenarioId: scnId,
                            ),
                            onCreateStory: () => _createDraftForOrphan(
                              title: scenarioById[scnId]?.title ?? scnId,
                              scenarioId: scnId,
                            ),
                          ),
                      ],
                    ),
                  ),
                )
              else
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.green.shade700.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Colors.green.shade700.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Row(
                    spacing: 10,
                    children: [
                      Icon(
                        Icons.verified_rounded,
                        color: Colors.green.shade700,
                      ),
                      const Expanded(
                        child: Text(
                          'Couverture à 100 % : toutes les exigences, règles métier, écrans UX et scénarios Gherkin de la Feature sont couverts.',
                        ),
                      ),
                    ],
                  ),
                ),

              // Audit INVEST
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
                    spacing: 10,
                    children: [
                      Text(
                        'Contrôle qualité INVEST & Dépendances (${coverage.investIssues.length} constat(s))',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (coverage.investIssues.isEmpty)
                        Text(
                          'Aucun défaut INVEST détecté sur les ${selectedDrafts.length} User Stories sélectionnées.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: Colors.green.shade700,
                          ),
                        )
                      else
                        for (final issue in coverage.investIssues)
                          Row(
                            spacing: 8,
                            children: [
                              _MiniChip(
                                label: issue.criterion,
                                color: switch (issue.severity) {
                                  UserStoryIssueSeverity.error => colors.error,
                                  UserStoryIssueSeverity.warning =>
                                    Colors.amber.shade900,
                                  UserStoryIssueSeverity.info => colors.primary,
                                },
                              ),
                              Expanded(
                                child: Text(
                                  issue.draftId.isEmpty
                                      ? issue.message
                                      : '${_drafts.where((d) => d.id == issue.draftId).firstOrNull?.title ?? issue.draftId} : ${issue.message}',
                                  style: theme.textTheme.bodySmall,
                                ),
                              ),
                              if (issue.draftId.isNotEmpty)
                                TextButton(
                                  onPressed: () {
                                    setState(() {
                                      _selectedDraftId = issue.draftId;
                                      _boundDraftId = null;
                                      _step = _UserStoryWizardStep.workshop;
                                    });
                                  },
                                  child: const Text('Corriger'),
                                ),
                            ],
                          ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // ÉTAPE 5 : Destination & Création dans le Backlog
  // ---------------------------------------------------------------------------
  Widget _buildStep5ConfirmCreate(
    BuildContext context,
    FeatureCoverageReport? coverage,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final selectedDrafts = _drafts.where((d) => d.selected).toList();
    final activeBacklog = widget.controller.activeBacklogFor(
      widget.backlogScope,
    );
    final totalEffort = selectedDrafts.fold<double>(
      0,
      (sum, d) => sum + (d.estimatedEffortDays ?? 0),
    );

    return SingleChildScrollView(
      key: const ValueKey('us-wizard-step5-body'),
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 980),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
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
                    spacing: 10,
                    children: [
                      Text(
                        'Destination dans ${widget.backlogScope.label}',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      RadioGroup<bool>(
                        groupValue: _createDedicatedBacklog,
                        onChanged: (v) {
                          if (v != null) {
                            setState(() => _createDedicatedBacklog = v);
                          }
                        },
                        child: Column(
                          children: [
                            RadioListTile<bool>(
                              key: const ValueKey('us-wizard-dest-current'),
                              contentPadding: EdgeInsets.zero,
                              value: false,
                              title: Text(
                                'Ajouter dans le backlog actif : « ${activeBacklog.name} »',
                              ),
                            ),
                            RadioListTile<bool>(
                              key: const ValueKey('us-wizard-dest-new'),
                              contentPadding: EdgeInsets.zero,
                              value: true,
                              title: const Text(
                                'Créer un nouveau backlog dédié à cette Feature',
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_createDedicatedBacklog)
                        TextField(
                          key: const ValueKey('us-wizard-new-backlog-name'),
                          controller: _newBacklogNameCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Nom du nouveau backlog',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                      CheckboxListTile(
                        key: const ValueKey('us-wizard-open-first-checkbox'),
                        contentPadding: EdgeInsets.zero,
                        value: _openFirstInEditor,
                        onChanged: (v) =>
                            setState(() => _openFirstInEditor = v ?? false),
                        title: const Text(
                          'Ouvrir la 1re User Story créée dans l’éditeur Markdown',
                        ),
                      ),
                    ],
                  ),
                ),
              ),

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
                    spacing: 10,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Lot prêt à être créé (${selectedDrafts.length} User Story(ies) · ${totalEffort.toStringAsFixed(1)} j/h estimés)',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (coverage != null)
                            _MiniChip(
                              label:
                                  'Couverture ${coverage.overallCoveragePercent}%',
                              color: coverage.totalUncoveredCount == 0
                                  ? Colors.green.shade700
                                  : Colors.amber.shade900,
                            ),
                        ],
                      ),
                      for (final d in selectedDrafts)
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: colors.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            spacing: 10,
                            children: [
                              CircleAvatar(
                                radius: 13,
                                backgroundColor: colors.primaryContainer,
                                child: Text(
                                  '${d.order}',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  spacing: 2,
                                  children: [
                                    Text(
                                      d.title,
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                    Text(
                                      'En tant que ${d.asA} · ${d.requirementIds.length} EXF · ${d.businessRuleIds.length} RG · ${d.screenIds.length} SCR · ${d.gherkinScenarioIds.length} SCN · ${d.subtasks.length} sous-tâche(s)',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: colors.onSurfaceVariant,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                              if (d.estimatedEffortDays != null)
                                _MiniChip(
                                  label: '${d.estimatedEffortDays} j',
                                  color: colors.primary,
                                ),
                            ],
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
    );
  }

  Widget _buildFooterBar(
    BuildContext context,
    FeatureCoverageReport? coverage,
  ) {
    final colors = Theme.of(context).colorScheme;
    final selectedCount = _drafts.where((d) => d.selected).length;
    final canProceed = switch (_step) {
      _UserStoryWizardStep.selectFeature => _selectedFeature != null,
      _UserStoryWizardStep.strategy => _selectedFeature != null,
      _UserStoryWizardStep.workshop => selectedCount > 0,
      _UserStoryWizardStep.coverageInvest => selectedCount > 0,
      _UserStoryWizardStep.confirmCreate =>
        selectedCount > 0 &&
            !(coverage?.hasBlockingErrors ?? false) &&
            !_creating,
    };

    final nextLabel = switch (_step) {
      _UserStoryWizardStep.selectFeature => 'Suivant · Stratégie',
      _UserStoryWizardStep.strategy =>
        _drafts.isEmpty ? 'Générer & éditer' : 'Suivant · Atelier',
      _UserStoryWizardStep.workshop => 'Suivant · Couverture & INVEST',
      _UserStoryWizardStep.coverageInvest => 'Suivant · Création Backlog',
      _UserStoryWizardStep.confirmCreate =>
        'Créer $selectedCount User Story(ies)',
    };

    return Container(
      color: colors.surfaceContainerLowest,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        spacing: 12,
        children: [
          OutlinedButton.icon(
            key: const ValueKey('us-wizard-prev-button'),
            onPressed: _creating ? null : _goBack,
            icon: const Icon(Icons.chevron_left_rounded, size: 18),
            label: Text(
              _step == _UserStoryWizardStep.selectFeature
                  ? 'Annuler'
                  : 'Précédent',
            ),
          ),
          const Spacer(),
          FilledButton.icon(
            key: const ValueKey('us-wizard-next-button'),
            onPressed: canProceed ? _goNext : null,
            icon: _creating
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(
                    _step == _UserStoryWizardStep.confirmCreate
                        ? Icons.check_rounded
                        : Icons.chevron_right_rounded,
                    size: 18,
                  ),
            label: Text(nextLabel),
          ),
        ],
      ),
    );
  }
}

class _ReadinessPillarCard extends StatelessWidget {
  const _ReadinessPillarCard({
    required this.title,
    required this.icon,
    required this.status,
    required this.subtitle,
    required this.metrics,
  });

  final String title;
  final IconData icon;
  final FeaturePillarStatus status;
  final String subtitle;
  final List<String> metrics;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final statusColor = switch (status) {
      FeaturePillarStatus.validated => Colors.green.shade700,
      FeaturePillarStatus.partial => Colors.amber.shade800,
      FeaturePillarStatus.missing => colors.outline,
    };

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: statusColor.withValues(alpha: 0.4)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            Row(
              spacing: 8,
              children: [
                Icon(icon, size: 18, color: statusColor),
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                _MiniChip(label: status.label, color: statusColor),
              ],
            ),
            Text(
              subtitle,
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            for (final m in metrics)
              Text('• $m', style: theme.textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}

class _ArtifactChipPicker extends StatelessWidget {
  const _ArtifactChipPicker({
    required this.title,
    required this.items,
    required this.selectedIds,
    required this.onToggle,
  });

  final String title;
  final List<({String id, String label})> items;
  final List<String> selectedIds;
  final void Function(String id, bool selected) onToggle;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        Text(
          title,
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final item in items)
              FilterChip(
                label: Text(item.label),
                selected: selectedIds.contains(item.id),
                visualDensity: VisualDensity.compact,
                onSelected: (sel) => onToggle(item.id, sel),
              ),
          ],
        ),
      ],
    );
  }
}

class _CoverageKpiCard extends StatelessWidget {
  const _CoverageKpiCard({
    required this.label,
    required this.value,
    required this.detail,
    required this.highlightColor,
  });

  final String label;
  final String value;
  final String detail;
  final Color highlightColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            Text(
              value,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
                color: highlightColor,
              ),
            ),
            Text(
              detail,
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OrphanArtifactRow extends StatelessWidget {
  const _OrphanArtifactRow({
    required this.badge,
    required this.label,
    required this.drafts,
    required this.onAttach,
    required this.onCreateStory,
    super.key,
  });

  final String badge;
  final String label;
  final List<UserStoryDraft> drafts;
  final ValueChanged<String> onAttach;
  final VoidCallback onCreateStory;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      spacing: 8,
      children: [
        _MiniChip(label: badge, color: colors.primary),
        Expanded(child: Text(label, style: Theme.of(context).textTheme.bodySmall)),
        if (drafts.isNotEmpty)
          PopupMenuButton<String>(
            tooltip: 'Rattacher à une User Story',
            onSelected: onAttach,
            itemBuilder: (_) => [
              for (final d in drafts)
                PopupMenuItem(
                  value: d.id,
                  child: Text('#${d.order} · ${d.title}'),
                ),
            ],
            child: IgnorePointer(
              child: OutlinedButton.icon(
                onPressed: () {},
                icon: const Icon(Icons.link_rounded, size: 15),
                label: const Text('Rattacher à…'),
              ),
            ),
          ),
        FilledButton.tonalIcon(
          onPressed: onCreateStory,
          icon: const Icon(Icons.add_rounded, size: 15),
          label: const Text('Créer US'),
        ),
      ],
    );
  }
}

class _MiniChip extends StatelessWidget {
  const _MiniChip({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
