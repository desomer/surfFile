/// Wizard guidé en 5 étapes permettant de transformer une Feature validée
/// (Spec + UX + Gherkin BDD) en un lot traçable de User Stories (`RunRequest`)
/// avec pré-découpage déterministe, affinage IA INVEST et contrôle de
/// couverture 100 % ([UserStoryWizardView]).
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shortid/shortid.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show
        AiUsageMetrics,
        DirectoryPickerCallback,
        VibeChatAttachment,
        VibeToolTrace;

import '../../models/collab/workshop_collab_target.dart';
import '../../models/run/run_request.dart';
import '../../models/run/run_requests_ui_state.dart';
import '../../models/run/user_story_wizard_models.dart';
import '../../models/spec_cahier_des_charges.dart';
import '../../models/spec_forge_project.dart';
import '../../models/spec_initiative.dart';
import '../../models/spec_stage_chat.dart';
import '../../services/spec_forge_controller.dart';
import '../../services/user_story_slicing_engine.dart';
import '../build/markdown_rules_preview.dart';
import '../collab/workshop_collab_target_factory.dart';
import '../spec_ai_context_dialog.dart';
import '../spec_chat_widgets.dart';
import '../spec_split_handle.dart';
import 'three_amigos_view.dart';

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
    this.onOpenArtifact,
    this.pickDirectory,
    this.initialProjectId,
    this.initialInitiativeId,
    this.initialFeatureId,
    super.key,
  });

  /// Contrôleur principal de `super_spec_forge`.
  final SpecForgeController controller;

  /// Périmètre de backlog cible (`build` ou `run`).
  final RequestsBacklogScope backlogScope;

  /// Callback optionnelle ouvrant directement un artefact cliqué (`EXF`, `RG`,
  /// `SCR`, `JRN`, `SCN`, `FIX`, `FEAT`) dans le wizard Spec, UX ou Gherkin.
  final ValueChanged<SpecForgeArtifactNavigationTarget>? onOpenArtifact;

  /// Sélecteur natif de dossier local transmis à l'atelier Three Amigos.
  final DirectoryPickerCallback? pickDirectory;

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
  static const double _defaultChatFraction = 0.26;
  static const double _defaultWorkshopListFraction = 0.35;

  _UserStoryWizardStep _step = _UserStoryWizardStep.selectFeature;

  final GlobalKey _chatSplitRowKey = GlobalKey();
  final GlobalKey _workshopSplitRowKey = GlobalKey();
  final ScrollController _chatScrollCtrl = ScrollController();

  double _chatPaneFraction = _defaultChatFraction;
  double _chatDragOffset = SpecSplitHandle.width / 2;
  double _workshopListFraction = _defaultWorkshopListFraction;
  double _workshopDragOffset = SpecSplitHandle.width / 2;

  bool _loadingProject = false;
  bool _onlyValidatedFeatures = true;
  SpecForgeProject? _selectedProject;
  String? _selectedInitiativeId;
  String? _selectedFeatureId;

  UserStorySlicingConfig _config = UserStorySlicingConfig();
  late final TextEditingController _guidanceCtrl;
  late final TextEditingController _newBacklogNameCtrl;
  late final TextEditingController _newSubtaskCtrl;

  List<UserStoryDraft> _drafts = const <UserStoryDraft>[];
  String? _selectedDraftId;
  bool _showDraftPreview = true;
  final Set<String> _pinnedRequestIds = <String>{};
  final Set<String> _unlinkedDraftIds = <String>{};

  // État Chat IA (colonne dédiée gauche des étapes 3 et 4, avec métriques & Context)
  static const String _chatKeyPrefix = 'us-wizard-chat';
  final List<SpecChatMessage> _chatMessages = <SpecChatMessage>[];
  bool _runningAi = false;
  String _aiLiveMessage = '';
  String _aiLiveStatus = '';
  List<VibeToolTrace> _aiToolTraces = const <VibeToolTrace>[];
  DateTime? _aiTurnStartedAt;
  AiUsageMetrics? _aiLiveUsage;
  int _aiStreamedChars = 0;
  String _lastUserInstruction = '';

  // Étape 5 : destination
  bool _createDedicatedBacklog = false;
  bool _openFirstInEditor = false;
  bool _creating = false;

  // Atelier Three Amigos ouvert depuis un brouillon de l'étape 3
  String? _threeAmigosRequestId;
  String? _threeAmigosDraftId;
  bool _openingThreeAmigos = false;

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
    _newBacklogNameCtrl = TextEditingController();
    _newSubtaskCtrl = TextEditingController();
    unawaited(_initializeSourceProject());
  }

  @override
  void dispose() {
    _chatScrollCtrl.dispose();
    _guidanceCtrl.dispose();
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
    _pinnedRequestIds.clear();
    _unlinkedDraftIds.clear();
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

  RunRequest? _linkedExistingRequest(UserStoryDraft draft) {
    final id = draft.existingRequestId;
    if (id == null) return null;
    return widget.controller
        .requestsCatalogFor(widget.backlogScope)
        .requestById(id);
  }

  List<UserStoryDraft> _reconcileDraftsWithBacklog(
    List<UserStoryDraft> drafts,
  ) {
    final feature = _selectedFeature;
    if (feature == null || drafts.isEmpty) return drafts;
    final existing = widget.controller
        .requestsCatalogFor(widget.backlogScope)
        .requests;
    return UserStorySlicingEngine.reconcileExistingRequests(
      drafts: drafts,
      featureId: feature.id,
      existingBacklogRequests: existing,
      pinnedRequestIds: _pinnedRequestIds,
      unlinkedDraftIds: _unlinkedDraftIds,
    );
  }

  void _unlinkDraftFromExisting(String draftId) {
    final current = _drafts.where((d) => d.id == draftId).firstOrNull;
    setState(() {
      _unlinkedDraftIds.add(draftId);
      if (current?.existingRequestId != null) {
        _pinnedRequestIds.remove(current!.existingRequestId);
      }
      _drafts = [
        for (final d in _drafts)
          d.id == draftId ? d.copyWith(clearExistingRequestId: true) : d,
      ];
    });
  }

  Map<String, RunRequest> _resolvedUpdateMap(
    List<UserStoryDraft> selectedDrafts,
  ) {
    if (_createDedicatedBacklog) return const <String, RunRequest>{};
    final catalog = widget.controller.requestsCatalogFor(widget.backlogScope);
    final updates = <String, RunRequest>{};
    final claimedIds = <String>{};
    for (final d in selectedDrafts) {
      final existingId = d.existingRequestId;
      if (existingId == null) continue;
      final existing = catalog.requestById(existingId);
      if (existing != null && claimedIds.add(existing.id)) {
        updates[d.id] = existing;
      }
    }
    return updates;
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
      _unlinkedDraftIds.clear();
      _drafts = generated;
      _selectedDraftId = generated.isNotEmpty ? generated.first.id : null;
      _boundDraftId = null;
      if (moveToWorkshop) {
        _step = _UserStoryWizardStep.workshop;
      }
    });
    _syncDraftControllers(_selectedDraft);
  }

  void _scrollChatToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_chatScrollCtrl.hasClients) return;
      _chatScrollCtrl.animateTo(
        _chatScrollCtrl.position.maxScrollExtent,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _runAiRefinement({
    String? instructionOverride,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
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

    final instruction = (instructionOverride ?? '').trim();
    final effectiveInstruction = instruction.isNotEmpty
        ? instruction
        : 'Optimise ce découpage en User Stories verticales SPIDR / INVEST couvrant 100 % des exigences, règles métier, écrans UX et scénarios Gherkin de la Feature.';

    setState(() {
      _lastUserInstruction = effectiveInstruction;
      // Clôt tout éventuel askUser précédent
      for (var i = 0; i < _chatMessages.length; i++) {
        if (_chatMessages[i].askUser != null &&
            !_chatMessages[i].askUserDismissed &&
            _chatMessages[i].askUserAnswers == null) {
          _chatMessages[i] = _chatMessages[i].copyWith(askUserDismissed: true);
        }
      }
      _chatMessages.add(
        SpecChatMessage(
          id: 'us_msg_${shortid.generate()}',
          isUser: true,
          text: effectiveInstruction,
          attachments: attachments,
        ),
      );
      _runningAi = true;
      _aiLiveMessage = 'Analyse de la Feature ${feature.displayLabel}…';
      _aiLiveStatus = '';
      _aiToolTraces = const <VibeToolTrace>[];
      _aiTurnStartedAt = DateTime.now();
      _aiLiveUsage = null;
      _aiStreamedChars = 0;
      if (_chatPaneFraction <= 0.0) {
        _chatPaneFraction = _defaultChatFraction;
      }
      if (_step != _UserStoryWizardStep.workshop &&
          _step != _UserStoryWizardStep.coverageInvest) {
        _step = _UserStoryWizardStep.workshop;
      }
    });
    _scrollChatToBottom();

    try {
      final result = await widget.controller.runUserStorySlicingAi(
        project: project,
        initiative: initiative,
        feature: feature,
        config: _config.copyWith(customGuidance: _guidanceCtrl.text),
        currentDrafts: _drafts,
        userInstruction: effectiveInstruction,
        attachments: attachments,
        onStreamMessage: (msg) {
          if (!mounted) return;
          setState(() => _aiLiveMessage = msg);
        },
        onStreamStatus: (status) {
          if (!mounted) return;
          setState(() => _aiLiveStatus = status);
        },
        onToolTraces: (traces) {
          if (!mounted) return;
          setState(() => _aiToolTraces = traces);
        },
        onLiveUsage: (usage) {
          if (!mounted) return;
          setState(() => _aiLiveUsage = usage);
        },
        onStreamCharCount: (chars) {
          if (!mounted) return;
          setState(() => _aiStreamedChars = chars);
        },
      );
      if (!mounted) return;
      setState(() {
        _aiLiveMessage = '';
        _aiLiveStatus = '';
        _aiToolTraces = const <VibeToolTrace>[];
        _chatMessages.add(
          SpecChatMessage(
            id: 'us_msg_${shortid.generate()}',
            isUser: false,
            text: result.message,
            appliedPatchSummary: result.hasChanges ? result.summary : '',
            askUser: result.askUser,
            usage: result.usage,
            toolTraces: result.toolTraces,
          ),
        );
        if (result.hasChanges) {
          _drafts = _reconcileDraftsWithBacklog(result.drafts);
          if (_drafts.every((d) => d.id != _selectedDraftId)) {
            _selectedDraftId = _drafts.isNotEmpty ? _drafts.first.id : null;
          }
          _boundDraftId = null;
        }
      });
      _syncDraftControllers(_selectedDraft);
      _scrollChatToBottom();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _aiLiveMessage = '';
        _chatMessages.add(
          SpecChatMessage(
            id: 'us_msg_${shortid.generate()}',
            isUser: false,
            text: 'Erreur lors du raffinement IA : $error',
            failedResponse: error.toString(),
          ),
        );
      });
      _scrollChatToBottom();
    } finally {
      if (mounted) {
        setState(() {
          _runningAi = false;
          _aiTurnStartedAt = null;
          _aiLiveUsage = null;
          _aiStreamedChars = 0;
        });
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

  void _cycleChatPaneSize() {
    setState(() {
      if (_chatPaneFraction <= 0.0) {
        _chatPaneFraction = _defaultChatFraction;
      } else if (_chatPaneFraction < 0.36) {
        _chatPaneFraction = 0.42;
      } else {
        _chatPaneFraction = 0.0;
      }
    });
  }

  List<({String label, String prompt, IconData icon})>
  _buildCoverageInvestQuickActions(FeatureCoverageReport? coverage) {
    final actions = <({String label, String prompt, IconData icon})>[];
    if (coverage == null) return actions;

    final maxScn = _config.granularity.maxScenariosPerStory;
    final orphanCount = coverage.totalUncoveredCount;
    final investCount = coverage.investIssues.length;

    final orphanBreakdownParts = <String>[
      if (coverage.uncoveredRequirementIds.isNotEmpty)
        '${coverage.uncoveredRequirementIds.length} EXF',
      if (coverage.uncoveredRuleIds.isNotEmpty)
        '${coverage.uncoveredRuleIds.length} RG',
      if (coverage.uncoveredScreenIds.isNotEmpty)
        '${coverage.uncoveredScreenIds.length} SCR',
      if (coverage.uncoveredScenarioIds.isNotEmpty)
        '${coverage.uncoveredScenarioIds.length} SCN',
    ];
    final orphanBreakdown = orphanBreakdownParts.isEmpty
        ? 'EXF, RG, SCR, SCN'
        : orphanBreakdownParts.join(', ');

    final sizeIssues = coverage.investIssues
        .where((i) => i.criterion == 'S')
        .toList();
    final depIssues = coverage.investIssues
        .where((i) => i.criterion == 'DEP' || i.criterion == 'I')
        .toList();

    // 1. Action complète si orphelins ET alertes INVEST coexistent
    if (orphanCount > 0 && investCount > 0) {
      actions.add((
        label: 'Tout corriger ($orphanCount orph. + $investCount INVEST)',
        prompt:
            'Résous l’ensemble des points de l’étape Couverture & INVEST : '
            '1) couvre les $orphanCount artefact(s) orphelin(s) ($orphanBreakdown) en les rattachant aux User Stories existantes les plus cohérentes ou en créant des US dédiées si nécessaire pour atteindre 100 % de couverture ; '
            '2) corrige les $investCount constat(s) INVEST & Dépendances (scinder les US > 5 j/h ou > $maxScn scénarios, compléter les récits, renforcer la testabilité Gherkin et supprimer tout cycle de dépendances).',
        icon: Icons.auto_fix_high_rounded,
      ));
    }

    // 2. Actions de résorption des artefacts orphelins
    if (orphanCount > 0) {
      actions.add((
        label: 'Rattacher $orphanCount orphelin(s)',
        prompt:
            'Rattache les $orphanCount artefact(s) orphelin(s) ($orphanBreakdown) aux User Stories existantes les plus cohérentes afin d’atteindre 100 % de couverture, sans dépasser $maxScn scénarios ni 5 j/h par US (crée une nouvelle US uniquement si aucun regroupement existant n’est pertinent).',
        icon: Icons.link_rounded,
      ));
      actions.add((
        label: 'Créer US pour orphelins',
        prompt:
            'Regroupe les $orphanCount artefact(s) orphelin(s) ($orphanBreakdown) en une ou plusieurs nouvelles User Stories verticales INVEST (récit complet, effort réaliste, sous-tâches et dépendances propres) sans casser la couverture des User Stories existantes.',
        icon: Icons.add_task_rounded,
      ));
      actions.add((
        label: 'Arbitrer orphelins (askUser)',
        prompt:
            'Analyse les $orphanCount artefact(s) orphelin(s) ($orphanBreakdown) — en particulier ceux pouvant relever d’une autre feature ou d’un lot ultérieur — et pose-moi des questions d’arbitrage via askUser (rattacher à une US existante, créer une US dédiée ou laisser hors périmètre) avant d’appliquer les modifications.',
        icon: Icons.quiz_outlined,
      ));
    }

    // 3. Actions ciblées sur le contrôle qualité INVEST & Dépendances
    if (sizeIssues.isNotEmpty) {
      actions.add((
        label: 'Scinder ${sizeIssues.length} US volumineuse(s)',
        prompt:
            'Scinde les ${sizeIssues.length} User Story(ies) signalées en alerte de taille (critère S : complexité élevée et effort > 5 j/h ou > $maxScn scénarios) en tranches verticales SPIDR plus fines livrables en un sprint (≤ 5 j/h, ≤ $maxScn scénarios), en conservant 100 % des EXF, RG, SCR et SCN couverts et un chaînage de dépendances propre.',
        icon: Icons.call_split_rounded,
      ));
    }
    if (investCount > 0) {
      actions.add((
        label: 'Corriger $investCount alerte(s) INVEST',
        prompt:
            'Corrige les $investCount constat(s) INVEST & Dépendances listés dans coverageAndInvest.investIssues (récits complets En tant que / Je veux / Afin de, testabilité Gherkin, découpage des US trop grosses, effort indicatif et indépendance sans cycle).',
        icon: Icons.fact_check_outlined,
      ));
    }
    if (depIssues.isNotEmpty) {
      actions.add((
        label: 'Assainir dépendances',
        prompt:
            'Supprime tout cycle de dépendances (DEP) et réduis le couplage entre User Stories (critère I) afin de rendre chaque US livrable de manière indépendante dans un ordre d’exécution clair.',
        icon: Icons.account_tree_outlined,
      ));
    }

    // 4. Lorsque la couverture est déjà à 100 % sans alerte INVEST
    if (orphanCount == 0 && investCount == 0) {
      actions.add((
        label: 'Audit final Couverture & INVEST',
        prompt:
            'Réalise une revue finale Product Owner de la matrice de couverture 100 % et de la qualité INVEST des ${_drafts.length} User Stories (équilibre des efforts, qualité des récits et critères d’acceptation, cohérence des sous-tâches) avant la création dans le Backlog.',
        icon: Icons.verified_outlined,
      ));
      actions.add((
        label: 'Optimiser ordre & dépendances',
        prompt:
            'Vérifie et optimise l’ordre de livraison (order 1..N) et les dépendances entre les ${_drafts.length} User Stories pour prioriser la valeur métier MVP et éviter toute dépendance superflue.',
        icon: Icons.low_priority_rounded,
      ));
    }

    return actions;
  }

  List<({String label, String prompt, IconData icon})>
  _buildContextualQuickActions(FeatureCoverageReport? coverage) {
    if (_step == _UserStoryWizardStep.coverageInvest) {
      return _buildCoverageInvestQuickActions(coverage);
    }
    final actions = <({String label, String prompt, IconData icon})>[];
    final prios = _config.includedPriorities.map((p) => p.code).join(', ');
    final maxScn = _config.granularity.maxScenariosPerStory;
    final guidance = _guidanceCtrl.text.trim();

    // 1. Action principale liée à la stratégie de slicing choisie à l'étape 2
    switch (_config.strategy) {
      case UserStorySlicingStrategy.verticalSpidr:
        actions.add((
          label: 'Optimiser SPIDR (≤ $maxScn SCN/US)',
          prompt:
              'Optimise ce découpage en tranches verticales SPIDR (priorités $prios, max $maxScn scénarios Gherkin par US, granularité ${_config.granularity.label}).',
          icon: Icons.auto_awesome_rounded,
        ));
      case UserStorySlicingStrategy.byGherkinFeature:
        actions.add((
          label: 'Affiner par Feature BDD',
          prompt:
              'Aligne les User Stories sur chaque Feature Gherkin (BDD), enrichis les récits En tant que / Je veux / Afin de et répartis tous les scénarios (max $maxScn par US).',
          icon: Icons.science_outlined,
        ));
      case UserStorySlicingStrategy.byRequirementOrUseCase:
        actions.add((
          label: 'Affiner par EXF ($prios)',
          prompt:
              'Structure les User Stories autour des exigences fonctionnelles ($prios) et Use Cases en rattachant systématiquement règles RG, écrans UX et scénarios Gherkin.',
          icon: Icons.description_outlined,
        ));
      case UserStorySlicingStrategy.byUxScreen:
        actions.add((
          label: 'Structurer par Écran UX',
          prompt:
              'Découpe les User Stories par écran UX (SCR) et actions utilisateur, en vérifiant que chaque écran couvre bien ses règles RG et scénarios Gherkin.',
          icon: Icons.design_services_outlined,
        ));
    }

    // 2. Granularité cible
    actions.add((
      label: 'Calibrer ${_config.granularity.label}',
      prompt:
          'Scinde ou regroupe les User Stories pour respecter la granularité « ${_config.granularity.label} » (≤ $maxScn scénarios par US) avec des dépendances propres et sans cycle.',
      icon: Icons.tune_rounded,
    ));

    // 3. Option Enabler technique
    if (_config.includeTechnicalEnabler) {
      actions.add((
        label: 'Affiner l’Enabler socle',
        prompt:
            'Détaille le ticket Enabler technique en tête (modèles de données, routes/guards UX, fixtures QA) et vérifie que seules les stories réellement dépendantes pointent dessus.',
        icon: Icons.construction_rounded,
      ));
    } else {
      actions.add((
        label: '+ Extraire un Enabler technique',
        prompt:
            'Extrais un ticket Enabler technique initial (modèles, contrats API, navigation/fixtures) si nécessaire et ordonne les User Stories fonctionnelles derrière.',
        icon: Icons.layers_outlined,
      ));
    }

    // 4. Consigne libre saisie à l'étape 2
    if (guidance.isNotEmpty) {
      final shortGuidance = guidance.length > 36
          ? '${guidance.substring(0, 36)}…'
          : guidance;
      actions.add((
        label: 'Appliquer : « $shortGuidance »',
        prompt:
            'Applique strictement ma consigne de cadrage de l’étape 2 sur le découpage courant : $guidance',
        icon: Icons.rule_rounded,
      ));
    }

    // 5. Couverture orphelins / alertes INVEST
    if (coverage != null && coverage.totalUncoveredCount > 0) {
      actions.add((
        label: 'Couvrir ${coverage.totalUncoveredCount} orphelin(s)',
        prompt:
            'Rattache ou crée des User Stories pour couvrir les ${coverage.totalUncoveredCount} artefact(s) encore orphelins (EXF, RG, SCR, SCN) afin d’atteindre 100 % de couverture.',
        icon: Icons.link_rounded,
      ));
    } else if (coverage != null && coverage.investIssues.isNotEmpty) {
      actions.add((
        label: 'Corriger ${coverage.investIssues.length} alerte(s) INVEST',
        prompt:
            'Corrige les ${coverage.investIssues.length} constats INVEST détectés (récits incomplets, testabilité Gherkin, taille ou dépendances).',
        icon: Icons.fact_check_outlined,
      ));
    }

    return actions;
  }

  Widget _buildAiChatPane(
    BuildContext context,
    FeatureCoverageReport? coverage,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final project = _selectedProject;
    final initiative = _selectedInitiative;
    final feature = _selectedFeature;
    final canSend = feature != null && !_runningAi;
    final isCoverageStep = _step == _UserStoryWizardStep.coverageInvest;
    final quickActions = _buildContextualQuickActions(coverage);
    final headerSubtitle = isCoverageStep && coverage != null
        ? 'Couverture ${coverage.overallCoveragePercent}% · ${coverage.totalUncoveredCount} orph. · ${coverage.investIssues.length} INVEST'
        : '${_config.strategy.shortLabel} · ${_config.granularity.label}';
    final quickActionsHeading = isCoverageStep
        ? 'Actions rapides (Couverture & INVEST)'
        : 'Actions rapides (${_config.strategy.shortLabel})';
    final askMorePrompt = isCoverageStep
        ? 'Pose-moi 2 à 4 questions d’arbitrage (via askUser avec valeurs par défaut) sur les artefacts orphelins à rattacher/exclure ou sur le découpage des User Stories signalées en alerte INVEST avant de modifier le backlog.'
        : 'Pose-moi 2 à 4 questions de cadrage (via askUser avec valeurs par défaut) pour lever les ambiguïtés sur le découpage SPIDR/INVEST, les priorités ou les dépendances avant de modifier les User Stories.';
    final emptyChatHint = isCoverageStep
        ? 'Utilisez une action rapide ci-dessus ou saisissez une consigne pour résorber les orphelins et corriger les alertes INVEST de ${feature?.displayLabel ?? 'la Feature'}.'
        : 'Utilisez une action rapide ci-dessus ou saisissez une consigne pour affiner les ${_drafts.length} User Stories de ${feature?.displayLabel ?? 'la Feature'}.';
    final composerHint = isCoverageStep
        ? 'Résorber des orphelins, scinder une US ou corriger INVEST…'
        : 'Demander un découpage ou affiner les User Stories…';

    void openContextDialog() {
      if (project == null || initiative == null || feature == null) return;
      final inspection = widget.controller.inspectUserStorySlicingAiContext(
        project: project,
        initiative: initiative,
        feature: feature,
        config: _config.copyWith(customGuidance: _guidanceCtrl.text),
        currentDrafts: _drafts,
        userInstruction: _lastUserInstruction,
      );
      showSpecAiContextDialog(context, inspection: inspection);
    }

    return Container(
      key: const ValueKey('us-wizard-ai-chat-pane'),
      color: colors.surfaceContainerLow.withValues(alpha: 0.45),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // En-tête du chat IA avec bouton « Context » identique aux autres wizards
          Container(
            color: colors.surfaceContainerLowest,
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 6,
              children: [
                Row(
                  spacing: 8,
                  children: [
                    Icon(
                      Icons.auto_awesome_rounded,
                      size: 18,
                      color: colors.primary,
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Assistant User Stories',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            headerSubtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_chatMessages.isNotEmpty)
                      IconButton(
                        tooltip: 'Effacer la conversation',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                        onPressed: _runningAi
                            ? null
                            : () => setState(_chatMessages.clear),
                      ),
                    IconButton(
                      key: const ValueKey('us-wizard-chat-collapse-btn'),
                      tooltip: 'Replier / Redimensionner le chat IA',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.chevron_left_rounded, size: 20),
                      onPressed: _cycleChatPaneSize,
                    ),
                  ],
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  alignment: WrapAlignment.end,
                  children: [
                    SpecChatContextButton(
                      keyPrefix: _chatKeyPrefix,
                      onPressed: feature == null ? null : openContextDialog,
                    ),
                    OutlinedButton.icon(
                      key: const ValueKey('$_chatKeyPrefix-ask-more-btn'),
                      onPressed: canSend
                          ? () => _runAiRefinement(
                              instructionOverride: askMorePrompt,
                            )
                          : null,
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      icon: const Icon(Icons.quiz_outlined, size: 15),
                      label: const Text('+ Questions'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1, thickness: 1),

          // Actions rapides contextuelles (adaptées à l'étape Atelier ou Couverture & INVEST)
          Container(
            key: const ValueKey('us-wizard-chat-quick-actions'),
            color: colors.surfaceContainerLowest.withValues(alpha: 0.65),
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [
                Text(
                  quickActionsHeading,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colors.onSurfaceVariant,
                  ),
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (var i = 0; i < quickActions.length; i++)
                      Tooltip(
                        message: quickActions[i].prompt,
                        child: ActionChip(
                          key: ValueKey('us-wizard-quick-action-$i'),
                          avatar: Icon(quickActions[i].icon, size: 14),
                          label: Text(
                            quickActions[i].label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          visualDensity: VisualDensity.compact,
                          onPressed: canSend
                              ? () => _runAiRefinement(
                                  instructionOverride: quickActions[i].prompt,
                                )
                              : null,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1, thickness: 1),

          // Fil des messages (SpecChatMessageTile + métriques durée/tokens/coût)
          Expanded(
            child: ListView(
              controller: _chatScrollCtrl,
              padding: const EdgeInsets.all(12),
              children: [
                if (_chatMessages.isEmpty && !_runningAi)
                  Text(
                    emptyChatHint,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                for (final msg in _chatMessages)
                  SpecChatMessageTile(
                    message: msg,
                    sending: _runningAi,
                    aiService: widget.controller.aiService,
                    keyPrefix: _chatKeyPrefix,
                    onSubmitAskUser: (answers) {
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
                    onAskMore: (answers) {
                      final summary = answers.entries
                          .map((e) => '${e.key}: ${e.value}')
                          .join(' ; ');
                      unawaited(
                        _runAiRefinement(
                          instructionOverride:
                              'Réponses : $summary — pose d’autres questions de cadrage si nécessaire.',
                        ),
                      );
                    },
                    onSkipAskUser: () {
                      setState(() {
                        final idx = _chatMessages.indexOf(msg);
                        if (idx >= 0) {
                          _chatMessages[idx] = msg.copyWith(
                            askUserDismissed: true,
                          );
                        }
                      });
                    },
                    onRetry: () {
                      unawaited(
                        _runAiRefinement(
                          instructionOverride: _lastUserInstruction,
                        ),
                      );
                    },
                  ),
                if (_runningAi)
                  SpecStreamingBubble(
                    agentTitle: 'Assistant User Stories',
                    status: _aiLiveStatus.isNotEmpty
                        ? _aiLiveStatus
                        : (isCoverageStep
                              ? 'Correction Couverture & INVEST…'
                              : 'Raffinement SPIDR / INVEST…'),
                    partialText: _aiLiveMessage,
                    toolTraces: _aiToolTraces,
                    startedAt: _aiTurnStartedAt,
                    liveUsage: _aiLiveUsage,
                    streamedCharCount: _aiStreamedChars,
                    keyPrefix: _chatKeyPrefix,
                    onStop: widget.controller.stopAiGeneration,
                  ),
              ],
            ),
          ),

          // Zone de saisie standard avec barre cumulée de métriques IA (temps, tokens, coût)
          SpecChatComposer(
            keyPrefix: _chatKeyPrefix,
            sending: _runningAi,
            conversationUsages: _chatMessages.map((m) => m.usage),
            workshopCollab: (project != null && initiative != null && feature != null)
                ? WorkshopCollabTargetFactory.build(
                    controller: widget.controller,
                    scopeKey:
                        'user_story_slicing:${project.id}:${feature.id}',
                    workshopKind: SpecWorkshopKind.userStorySlicing,
                    title: 'Découpage User Stories — ${feature.name}',
                    subtitle: project.name,
                    contextInspectionBuilder: () =>
                        widget.controller.inspectUserStorySlicingAiContext(
                          project: project,
                          initiative: initiative,
                          feature: feature,
                          config: _config.copyWith(
                            customGuidance: _guidanceCtrl.text,
                          ),
                          currentDrafts: _drafts,
                          userInstruction: _lastUserInstruction,
                        ),
                    onApplyToNativeAgent: (prompt) => _runAiRefinement(
                      instructionOverride: prompt,
                      generateBaseIfEmpty: true,
                    ),
                  )
                : null,
            hintText: composerHint,
            onSend: (text, attachments) {
              if (feature != null) {
                unawaited(
                  _runAiRefinement(
                    instructionOverride: text,
                    attachments: attachments,
                    generateBaseIfEmpty: true,
                  ),
                );
              }
            },
            onStop: widget.controller.stopAiGeneration,
          ),
        ],
      ),
    );
  }

  Future<void> _openThreeAmigosForDraft(UserStoryDraft draft) async {
    final project = _selectedProject;
    final initiative = _selectedInitiative;
    final feature = _selectedFeature;
    if (project == null ||
        initiative == null ||
        feature == null ||
        _openingThreeAmigos) {
      return;
    }

    setState(() => _openingThreeAmigos = true);
    try {
      final catalog = widget.controller.requestsCatalogFor(widget.backlogScope);
      var targetId = draft.existingRequestId;
      if (targetId == null || catalog.requestById(targetId) == null) {
        final built = UserStorySlicingEngine.buildRunRequestsFromDrafts(
          drafts: <UserStoryDraft>[draft.copyWith(selected: true)],
          project: project,
          initiative: initiative,
          feature: feature,
          targetCatalog: catalog,
        );
        if (built.isEmpty) return;
        final saved = await widget.controller.upsertRunRequest(
          built.first,
          author: 'Wizard User Stories',
          scope: widget.backlogScope,
        );
        targetId = saved.id;
        if (!mounted) return;
        _pinnedRequestIds.add(saved.id);
        _unlinkedDraftIds.remove(draft.id);
        _updateDraft(
          draft.id,
          (d) => d.copyWith(existingRequestId: saved.id),
        );
      } else {
        _pinnedRequestIds.add(targetId);
        _unlinkedDraftIds.remove(draft.id);
      }

      if (!mounted) return;
      setState(() {
        _threeAmigosDraftId = draft.id;
        _threeAmigosRequestId = targetId;
      });
    } finally {
      if (mounted) setState(() => _openingThreeAmigos = false);
    }
  }

  void _closeThreeAmigos() {
    final reqId = _threeAmigosRequestId;
    final draftId = _threeAmigosDraftId;
    if (reqId != null && draftId != null) {
      final updatedReq = widget.controller
          .requestsCatalogFor(widget.backlogScope)
          .requestById(reqId);
      if (updatedReq != null) {
        _updateDraft(draftId, (d) {
          final parsed = UserStorySlicingEngine.parseNarrative(
            updatedReq.description,
            fallbackPersona: d.asA,
            fallbackTitle: updatedReq.title,
          );
          final feature = _selectedFeature;
          final baseCriteria = feature != null
              ? UserStorySlicingEngine.renderAcceptanceCriteriaMarkdown(
                  draft: d.copyWith(acceptanceCriteriaOverride: ''),
                  feature: feature,
                )
              : '';
          final updatedCriteria = updatedReq.acceptanceCriteria.trim();
          final nextOverride =
              updatedCriteria.isNotEmpty && updatedCriteria != baseCriteria
              ? updatedCriteria
              : d.acceptanceCriteriaOverride;
          return d.copyWith(
            title: updatedReq.title.trim().isNotEmpty
                ? updatedReq.title.trim()
                : d.title,
            asA: parsed.asA.isNotEmpty ? parsed.asA : d.asA,
            iWant: parsed.iWant.isNotEmpty ? parsed.iWant : d.iWant,
            soThat: updatedReq.typeDetails.businessValue.isNotEmpty
                ? updatedReq.typeDetails.businessValue
                : (parsed.soThat.isNotEmpty ? parsed.soThat : d.soThat),
            type: updatedReq.type,
            businessImpact: updatedReq.impact.business,
            technicalImpact: updatedReq.impact.technical,
            complexity: updatedReq.complexity,
            risk: updatedReq.risk,
            ownerRole: updatedReq.ownerRole.isNotEmpty
                ? updatedReq.ownerRole
                : d.ownerRole,
            tags: updatedReq.tags.isNotEmpty ? updatedReq.tags : d.tags,
            subtasks: updatedReq.subtasks,
            acceptanceCriteriaOverride: nextOverride,
            existingRequestId: updatedReq.id,
          );
        });
      }
    }
    setState(() {
      _threeAmigosRequestId = null;
      _threeAmigosDraftId = null;
      _boundDraftId = null;
    });
    _syncDraftControllers(_selectedDraft);
  }

  @override
  Widget build(BuildContext context) {
    if (_threeAmigosRequestId != null) {
      return ThreeAmigosView(
        key: ValueKey('us-wizard-three-amigos-$_threeAmigosRequestId'),
        controller: widget.controller,
        requestId: _threeAmigosRequestId!,
        backlogScope: widget.backlogScope,
        pickDirectory: widget.pickDirectory,
        onBack: _closeThreeAmigos,
      );
    }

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
                                    _pinnedRequestIds.clear();
                                    _unlinkedDraftIds.clear();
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
                                    _pinnedRequestIds.clear();
                                    _unlinkedDraftIds.clear();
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
              LayoutBuilder(
                builder: (context, strategyConstraints) {
                  final twoCols = strategyConstraints.maxWidth >= 680;
                  final cardWidth = twoCols
                      ? (strategyConstraints.maxWidth - 12) / 2
                      : strategyConstraints.maxWidth;
                  return Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      for (final strategy in UserStorySlicingStrategy.values)
                        SizedBox(
                          width: cardWidth,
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
                  );
                },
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
  // ÉTAPE 3 : Atelier User Stories (3 colonnes split : Chat IA | Liste | Détail)
  // ---------------------------------------------------------------------------
  Widget _buildStep3Workshop(
    BuildContext context,
    FeatureCoverageReport? coverage,
  ) {
    final colors = Theme.of(context).colorScheme;
    final selected = _selectedDraft;
    _syncDraftControllers(selected);

    final workshopListAndDetail = LayoutBuilder(
      builder: (context, constraints) {
        const dividerWidth = SpecSplitHandle.width;
        const minListWidth = 240.0;
        const minDetailWidth = 320.0;
        final available = (constraints.maxWidth - dividerWidth).clamp(
          0.0,
          double.infinity,
        );
        final listWidth = available <= minListWidth + minDetailWidth
            ? available * _workshopListFraction
            : (available * _workshopListFraction).clamp(
                minListWidth,
                available - minDetailWidth,
              );

        return Row(
          key: _workshopSplitRowKey,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              key: const ValueKey('us-wizard-step3-body'),
              width: listWidth,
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
            SpecSplitHandle(
              key: const ValueKey('us-wizard-workshop-split-handle'),
              onDoubleTap: () => setState(
                () => _workshopListFraction = _defaultWorkshopListFraction,
              ),
              onHorizontalDragDown: (details) {
                final box =
                    _workshopSplitRowKey.currentContext?.findRenderObject()
                        as RenderBox?;
                if (box == null) return;
                final localX = box.globalToLocal(details.globalPosition).dx;
                _workshopDragOffset = (localX - listWidth).clamp(
                  0.0,
                  dividerWidth,
                );
              },
              onHorizontalDragUpdate: (details) {
                final box =
                    _workshopSplitRowKey.currentContext?.findRenderObject()
                        as RenderBox?;
                if (box == null || available <= 0) return;
                final localX = box.globalToLocal(details.globalPosition).dx;
                setState(() {
                  _workshopListFraction = ((localX - _workshopDragOffset) /
                          available)
                      .clamp(0.22, 0.58);
                });
              },
            ),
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

    return _buildStepWithAiChatSplit(
      context,
      coverage: coverage,
      workspace: workshopListAndDetail,
    );
  }

  /// Encapsule le contenu principal d'une étape (Atelier ou Couverture & INVEST)
  /// avec la colonne gauche redimensionnable/repliable du Chat IA User Stories.
  Widget _buildStepWithAiChatSplit(
    BuildContext context, {
    required FeatureCoverageReport? coverage,
    required Widget workspace,
    double minWorkspaceWidth = 560.0,
  }) {
    final colors = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        const dividerWidth = SpecSplitHandle.width;
        const collapsedRailWidth = 38.0;
        const minChatWidth = 240.0;
        final availableWidth = (constraints.maxWidth - dividerWidth).clamp(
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
          key: _chatSplitRowKey,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (isCollapsed)
              Container(
                key: const ValueKey('us-wizard-chat-collapsed-bar'),
                width: collapsedRailWidth,
                color: colors.surfaceContainerLow,
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(
                  children: [
                    IconButton(
                      key: const ValueKey('us-wizard-chat-expand-btn'),
                      tooltip: 'Afficher le chat IA User Stories',
                      icon: const Icon(Icons.chevron_right_rounded),
                      onPressed: () => setState(
                        () => _chatPaneFraction = _defaultChatFraction,
                      ),
                    ),
                    const SizedBox(height: 8),
                    RotatedBox(
                      quarterTurns: 3,
                      child: Text(
                        'Assistant User Stories',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else
              SizedBox(
                width: chatWidth,
                child: _buildAiChatPane(context, coverage),
              ),
            SpecSplitHandle(
              key: const ValueKey('us-wizard-chat-split-handle'),
              onDoubleTap: () =>
                  setState(() => _chatPaneFraction = _defaultChatFraction),
              onHorizontalDragDown: (details) {
                final box =
                    _chatSplitRowKey.currentContext?.findRenderObject()
                        as RenderBox?;
                if (box == null) return;
                final localX = box.globalToLocal(details.globalPosition).dx;
                final currentLeft = isCollapsed
                    ? collapsedRailWidth
                    : chatWidth;
                _chatDragOffset = (localX - currentLeft).clamp(
                  0.0,
                  dividerWidth,
                );
              },
              onHorizontalDragUpdate: (details) {
                final box =
                    _chatSplitRowKey.currentContext?.findRenderObject()
                        as RenderBox?;
                if (box == null || availableWidth <= 0) return;
                final localX = box.globalToLocal(details.globalPosition).dx;
                final desired = localX - _chatDragOffset;
                setState(() {
                  if (desired < 120) {
                    _chatPaneFraction = 0.0;
                  } else {
                    _chatPaneFraction = (desired / availableWidth).clamp(
                      0.16,
                      0.50,
                    );
                  }
                });
              },
            ),
            Expanded(child: workspace),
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
                        if (_linkedExistingRequest(draft) case final linkedReq?)
                          Tooltip(
                            message:
                                'La validation mettra à jour le ticket ${linkedReq.code} (« ${linkedReq.title} »).',
                            child: _MiniChip(
                              label: 'Déjà dans backlog · ${linkedReq.code}',
                              color: Colors.amber.shade900,
                            ),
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

  void _handleArtifactLinkTap(String href) {
    final opener = widget.onOpenArtifact;
    if (opener == null) return;
    final target = SpecForgeArtifactNavigationTarget.tryParseHref(
      href,
      fallbackProjectId: _selectedProject?.id,
      fallbackFeatureId: _selectedFeature?.id,
    );
    if (target != null) {
      opener(target);
    }
  }

  void _openDirectArtifact(
    SpecForgeArtifactLinkKind kind,
    String reference,
  ) {
    final opener = widget.onOpenArtifact;
    if (opener == null) return;
    opener(
      SpecForgeArtifactNavigationTarget(
        kind: kind,
        reference: reference,
        projectId: _selectedProject?.id,
        featureId: _selectedFeature?.id,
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
    final linkedReq = _linkedExistingRequest(draft);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          color: colors.surfaceContainerLowest,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Wrap(
            spacing: 10,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SegmentedButton<bool>(
                key: const ValueKey('us-wizard-detail-mode-selector'),
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: true,
                    icon: Icon(Icons.visibility_outlined, size: 15),
                    label: Text('Aperçu Markdown'),
                  ),
                  ButtonSegment(
                    value: false,
                    icon: Icon(Icons.edit_outlined, size: 15),
                    label: Text('Édition structurée'),
                  ),
                ],
                selected: <bool>{_showDraftPreview},
                onSelectionChanged: (sel) =>
                    setState(() => _showDraftPreview = sel.first),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: [
                  Builder(
                    builder: (context) {
                      final sessionsCount =
                          linkedReq?.threeAmigosSessions.length ?? 0;
                      return FilledButton.icon(
                        key: const ValueKey('us-wizard-three-amigos-button'),
                        onPressed: _openingThreeAmigos
                            ? null
                            : () => _openThreeAmigosForDraft(draft),
                        icon: _openingThreeAmigos
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.groups_rounded, size: 16),
                        label: Text(
                          sessionsCount == 0
                              ? 'Three Amigos'
                              : 'Three Amigos ($sessionsCount)',
                        ),
                      );
                    },
                  ),
                  IconButton(
                    tooltip: 'Supprimer cette User Story',
                    onPressed: _drafts.length > 1
                        ? () => _deleteDraft(draft.id)
                        : null,
                    icon: Icon(
                      Icons.delete_outline_rounded,
                      color: colors.error,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (linkedReq != null)
          Container(
            key: ValueKey('us-wizard-existing-link-banner-${draft.id}'),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.amber.shade900.withValues(alpha: 0.10),
              border: Border(
                top: BorderSide(
                  color: Colors.amber.shade900.withValues(alpha: 0.25),
                ),
              ),
            ),
            child: Row(
              spacing: 8,
              children: [
                Icon(
                  Icons.sync_rounded,
                  size: 16,
                  color: Colors.amber.shade900,
                ),
                Expanded(
                  child: Text(
                    'Liée au ticket existant ${linkedReq.code} · « ${linkedReq.title} » (mise à jour sur place à la validation)',
                    style: theme.textTheme.bodySmall,
                    overflow: TextOverflow.ellipsis,
                    maxLines: 2,
                  ),
                ),
                TextButton.icon(
                  key: ValueKey('us-wizard-unlink-existing-${draft.id}'),
                  onPressed: () => _unlinkDraftFromExisting(draft.id),
                  icon: const Icon(Icons.link_off_rounded, size: 15),
                  label: const Text('Créer un nouveau ticket'),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                  ),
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
                        onTapLink: widget.onOpenArtifact == null
                            ? null
                            : _handleArtifactLinkTap,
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
                        onTapLink: widget.onOpenArtifact == null
                            ? null
                            : _handleArtifactLinkTap,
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

    final coverageWorkspace = SingleChildScrollView(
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
                            onOpenArtifact: widget.onOpenArtifact == null
                                ? null
                                : () => _openDirectArtifact(
                                    SpecForgeArtifactLinkKind.requirement,
                                    reqById[reqId]?.code ?? reqId,
                                  ),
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
                            onOpenArtifact: widget.onOpenArtifact == null
                                ? null
                                : () => _openDirectArtifact(
                                    SpecForgeArtifactLinkKind.businessRule,
                                    ruleById[ruleId]?.code ?? ruleId,
                                  ),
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
                            onOpenArtifact: widget.onOpenArtifact == null
                                ? null
                                : () => _openDirectArtifact(
                                    SpecForgeArtifactLinkKind.screen,
                                    screenById[scrId]?.code ?? scrId,
                                  ),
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
                            onOpenArtifact: widget.onOpenArtifact == null
                                ? null
                                : () => _openDirectArtifact(
                                    SpecForgeArtifactLinkKind.gherkin,
                                    scenarioById[scnId]?.code ?? scnId,
                                  ),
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
                              if (issue.draftId.isNotEmpty) ...[
                                IconButton(
                                  key: ValueKey(
                                    'us-wizard-invest-ai-fix-${issue.criterion}-${issue.draftId}',
                                  ),
                                  tooltip: 'Corriger ce constat avec l’IA',
                                  visualDensity: VisualDensity.compact,
                                  icon: Icon(
                                    Icons.auto_awesome_rounded,
                                    size: 16,
                                    color: colors.primary,
                                  ),
                                  onPressed: _runningAi
                                      ? null
                                      : () {
                                          final draftTitle =
                                              _drafts
                                                  .where(
                                                    (d) =>
                                                        d.id == issue.draftId,
                                                  )
                                                  .firstOrNull
                                                  ?.title ??
                                              issue.draftId;
                                          unawaited(
                                            _runAiRefinement(
                                              instructionOverride:
                                                  'Corrige le constat INVEST [${issue.criterion}] sur la User Story « $draftTitle » (id: ${issue.draftId}) : ${issue.message}. Conserve 100 % des artefacts déjà couverts et un chaînage de dépendances propre.',
                                            ),
                                          );
                                        },
                                ),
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

    return _buildStepWithAiChatSplit(
      context,
      coverage: coverage,
      minWorkspaceWidth: 480.0,
      workspace: coverageWorkspace,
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
    final updateMap = _resolvedUpdateMap(selectedDrafts);
    final updateCount = updateMap.length;
    final createCount = selectedDrafts.length - updateCount;
    final totalEffort = selectedDrafts.fold<double>(
      0,
      (sum, d) => sum + (d.estimatedEffortDays ?? 0),
    );
    final batchSummaryTitle = updateCount == 0
        ? 'Lot prêt à être créé ($createCount User Story(ies) · ${totalEffort.toStringAsFixed(1)} j/h estimés)'
        : createCount == 0
        ? 'Lot prêt à être mis à jour ($updateCount mise(s) à jour · ${totalEffort.toStringAsFixed(1)} j/h estimés)'
        : 'Lot prêt ($createCount création(s) · $updateCount mise(s) à jour · ${totalEffort.toStringAsFixed(1)} j/h estimés)';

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
                              batchSummaryTitle,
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
                        Builder(
                          builder: (context) {
                            final existingTarget = updateMap[d.id];
                            return Container(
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
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                  ),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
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
                                  if (existingTarget != null) ...[
                                    Tooltip(
                                      message:
                                          'Mettra à jour le ticket existant ${existingTarget.code} (« ${existingTarget.title} »)',
                                      child: _MiniChip(
                                        label: 'MàJ ${existingTarget.code}',
                                        color: Colors.amber.shade900,
                                      ),
                                    ),
                                    IconButton(
                                      key: ValueKey(
                                        'us-wizard-step5-unlink-${d.id}',
                                      ),
                                      tooltip:
                                          'Détacher pour créer un nouveau ticket',
                                      visualDensity: VisualDensity.compact,
                                      icon: const Icon(
                                        Icons.link_off_rounded,
                                        size: 16,
                                      ),
                                      onPressed: () =>
                                          _unlinkDraftFromExisting(d.id),
                                    ),
                                  ] else
                                    _MiniChip(
                                      label: 'Nouveau',
                                      color: Colors.green.shade700,
                                    ),
                                  if (d.estimatedEffortDays != null)
                                    _MiniChip(
                                      label: '${d.estimatedEffortDays} j',
                                      color: colors.primary,
                                    ),
                                ],
                              ),
                            );
                          },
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
    final selectedDrafts = _drafts.where((d) => d.selected).toList();
    final selectedCount = selectedDrafts.length;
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

    String confirmLabel() {
      final updateCount = _resolvedUpdateMap(selectedDrafts).length;
      final createCount = selectedCount - updateCount;
      if (updateCount == 0) return 'Créer $createCount User Story(ies)';
      if (createCount == 0) return 'Mettre à jour $updateCount User Story(ies)';
      return 'Créer $createCount · Mettre à jour $updateCount';
    }

    final nextLabel = switch (_step) {
      _UserStoryWizardStep.selectFeature => 'Suivant · Stratégie',
      _UserStoryWizardStep.strategy =>
        _drafts.isEmpty ? 'Générer & éditer' : 'Suivant · Atelier',
      _UserStoryWizardStep.workshop => 'Suivant · Couverture & INVEST',
      _UserStoryWizardStep.coverageInvest => 'Suivant · Création Backlog',
      _UserStoryWizardStep.confirmCreate => confirmLabel(),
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
    this.onOpenArtifact,
    super.key,
  });

  final String badge;
  final String label;
  final List<UserStoryDraft> drafts;
  final ValueChanged<String> onAttach;
  final VoidCallback onCreateStory;
  final VoidCallback? onOpenArtifact;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final infoRow = Row(
      spacing: 8,
      children: [
        _MiniChip(label: badge, color: colors.primary),
        Expanded(
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: onOpenArtifact != null ? colors.primary : null,
              decoration: onOpenArtifact != null
                  ? TextDecoration.underline
                  : null,
              decorationColor: colors.primary.withValues(alpha: 0.5),
            ),
          ),
        ),
      ],
    );
    return Row(
      spacing: 8,
      children: [
        Expanded(
          child: onOpenArtifact == null
              ? infoRow
              : Tooltip(
                  message: 'Ouvrir dans le wizard source',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: onOpenArtifact,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: infoRow,
                    ),
                  ),
                ),
        ),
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
