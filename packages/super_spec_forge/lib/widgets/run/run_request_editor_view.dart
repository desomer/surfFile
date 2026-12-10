/// Page dédiée pleine largeur d'édition d'un ticket (Build ou Run) avec studio
/// Markdown temps réel (Split Saisie / Aperçu, barre d'outils de formatage,
/// gabarits rapides, raccourci `Ctrl+S`) et inspecteur latéral des propriétés
/// ([RunRequestEditorView]).
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shortid/shortid.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show DirectoryPickerCallback, VibeChatAttachment;

import '../../models/architecture_decision_record.dart';
import '../../models/domain_catalog.dart';
import '../../models/run/run_recurring_task.dart';
import '../../models/run/run_request.dart';
import '../../models/run/user_story_wizard_models.dart';
import '../../models/spec_forge_project.dart';
import '../../models/spec_initiative.dart';
import '../../services/run_catalog_store.dart';
import '../../services/spec_forge_controller.dart';
import '../../services/user_story_slicing_engine.dart';
import '../build/markdown_rules_preview.dart';
import '../spec_split_handle.dart';
import 'codebase_folders_picker.dart';
import 'run_requests_view.dart';

/// Mode d'affichage du studio Markdown dans [RunRequestEditorView].
enum _MarkdownPaneMode {
  /// Saisie à gauche et rendu Markdown en direct à droite.
  split('Split'),

  /// Zone de saisie plein écran.
  edit('Édition'),

  /// Rendu Markdown seul plein écran.
  preview('Aperçu');

  const _MarkdownPaneMode(this.label);

  final String label;
}

/// Onglet Markdown actif dans le studio principal.
enum _MarkdownFieldTab {
  description('Description & contexte', Icons.article_outlined),
  acceptanceCriteria('Critères d’acceptation', Icons.fact_check_outlined),
  triageNotes('Notes de triage & risques', Icons.sticky_note_2_outlined);

  const _MarkdownFieldTab(this.label, this.icon);

  final String label;
  final IconData icon;
}

/// Page dédiée d'édition avancée d'une [RunRequest] avec édition/prévisualisation
/// Markdown en direct et panneau latéral structuré de métadonnées.
class RunRequestEditorView extends StatefulWidget {
  /// Crée la page d'édition pour [request].
  const RunRequestEditorView({
    required this.request,
    required this.runCatalog,
    required this.domainCatalog,
    required this.adrCatalog,
    required this.backlogScope,
    required this.onSave,
    required this.onCancel,
    this.controller,
    this.pickDirectory,
    this.onStoreAttachment,
    this.imageFileResolver,
    this.onTapLink,
    this.pickAttachments,
    this.pasteClipboardMedia,
    this.onOpenWizardTarget,
    super.key,
  });

  /// Demande à modifier.
  final RunRequest request;

  /// Catalogue du backlog courant (et tâches récurrentes Run liées).
  final RunCatalog runCatalog;

  /// Catalogue SI (domaines, environnements, applicatifs).
  final DomainCatalog domainCatalog;

  /// Catalogue des ADR du workspace.
  final AdrCatalog adrCatalog;

  /// Espace courant (`run` ou `build`).
  final RequestsBacklogScope backlogScope;

  /// Callback de sauvegarde du ticket modifié.
  final Future<void> Function(RunRequest updated) onSave;

  /// Callback de retour vers la fiche ticket sans enregistrer.
  final VoidCallback onCancel;

  /// Contrôleur optionnel utilisé pour gérer les dossiers de code source locaux
  /// (`.local/codebase_links.json`, hors Git).
  final SpecForgeController? controller;

  /// Sélecteur natif de dossier local optionnel (injectable en tests).
  final DirectoryPickerCallback? pickDirectory;

  /// Persiste une pièce jointe (image/document) dans `<backlog>/attachments/`.
  final Future<BacklogStoredAttachment> Function(VibeChatAttachment attachment)?
  onStoreAttachment;

  /// Résout un chemin relatif d'image Markdown en [File] local pour la preview.
  final MarkdownImageFileResolver? imageFileResolver;

  /// Ouvre un lien Markdown cliqué dans la preview (document local ou URL web).
  final ValueChanged<String>? onTapLink;

  /// Sélecteur injectable de fichiers (par défaut [VibeChatAttachment.pickFiles]).
  final Future<List<VibeChatAttachment>> Function()? pickAttachments;

  /// Lecteur injectable du presse-papiers image/fichier.
  final Future<List<VibeChatAttachment>> Function()? pasteClipboardMedia;

  /// Callback optionnelle déclenchée pour ouvrir directement un wizard ou une
  /// page `super_spec_forge` permettant de réaliser la tâche.
  final ValueChanged<SpecForgeTaskTarget>? onOpenWizardTarget;

  @override
  State<RunRequestEditorView> createState() => _RunRequestEditorViewState();
}

class _RunRequestEditorViewState extends State<RunRequestEditorView> {
  static const double _defaultOuterLeftFraction = 0.67;
  static const double _defaultMarkdownSplitFraction = 0.50;
  static const double _minMainWidth = 460.0;
  static const double _minSidebarWidth = 320.0;

  final _formKey = GlobalKey<FormState>();
  final GlobalKey _outerSplitKey = GlobalKey();
  final GlobalKey _mdSplitKey = GlobalKey();

  double _outerLeftFraction = _defaultOuterLeftFraction;
  double _outerDragOffset = SpecSplitHandle.width / 2;
  double _mdSplitFraction = _defaultMarkdownSplitFraction;
  double _mdDragOffset = SpecSplitHandle.width / 2;

  _MarkdownFieldTab _activeMdTab = _MarkdownFieldTab.description;
  _MarkdownPaneMode _mdMode = _MarkdownPaneMode.split;
  bool _saving = false;
  bool _dirty = false;

  late final TextEditingController _codeCtrl;
  late final TextEditingController _titleCtrl;
  late final TextEditingController _descriptionCtrl;
  late final TextEditingController _criteriaCtrl;
  late final TextEditingController _triageNotesCtrl;
  late final TextEditingController _requesterCtrl;
  late final TextEditingController _ownerCtrl;
  late final TextEditingController _tagInputCtrl;
  late final TextEditingController _scopeNotesCtrl;
  late final TextEditingController _externalRefCtrl;
  late final TextEditingController _slaHoursCtrl;

  // Champs contextuels selon le type de demande
  late final TextEditingController _incidentSeverityCtrl;
  late final TextEditingController _affectedUsersCtrl;
  late final TextEditingController _workaroundCtrl;
  late final TextEditingController _rootCauseCtrl;
  late final TextEditingController _reproStepsCtrl;
  late final TextEditingController _expectedBehaviorCtrl;
  late final TextEditingController _actualBehaviorCtrl;
  late final TextEditingController _affectedVersionCtrl;
  late final TextEditingController _businessValueCtrl;
  late final TextEditingController _targetUsersCtrl;
  late final TextEditingController _successMetricsCtrl;
  late final TextEditingController _currentPainCtrl;
  late final TextEditingController _targetApproachCtrl;
  late final TextEditingController _effortDaysCtrl;
  late final TextEditingController _archDriversCtrl;
  late final TextEditingController _impactedContractsCtrl;
  late final TextEditingController _migrationStrategyCtrl;
  late final TextEditingController _aiUseCaseCtrl;
  late final TextEditingController _aiPiiCtrl;
  late final TextEditingController _aiEvalMetricsCtrl;
  late bool _aiHumanInTheLoop;

  late RunRequestType _type;
  late RunRequestStatus _status;
  late RunImpactLevel _businessImpact;
  late RunImpactLevel _technicalImpact;
  late RunRequestLevel _complexity;
  late RunRequestLevel _risk;
  late RunTaskScopeLevel _scopeLevel;
  late List<String> _tags;
  late Set<String> _domainIds;
  late Set<String> _environmentIds;
  late Set<String> _serviceIds;
  late Set<ItScopeLayer> _itLayers;
  late Set<String> _runTaskIds;
  late Set<String> _adrIds;
  late List<SpecForgeTaskTarget> _wizardTargets;
  late List<RunRequestSubtask> _subtasks;

  // Traçabilité Feature (Spec + UX + Gherkin BDD)
  String? _linkedProjectId;
  String? _linkedInitiativeId;
  String? _linkedFeatureId;
  late List<String> _requirementIds;
  late List<String> _businessRuleIds;
  late List<String> _screenIds;
  late List<String> _gherkinScenarioIds;
  SpecForgeProject? _resolvedFeatureProject;
  bool _loadingLinkedFeature = false;

  List<TextEditingController> get _trackedControllers => [
    _codeCtrl,
    _titleCtrl,
    _descriptionCtrl,
    _criteriaCtrl,
    _triageNotesCtrl,
    _requesterCtrl,
    _ownerCtrl,
    _scopeNotesCtrl,
    _externalRefCtrl,
    _slaHoursCtrl,
    _incidentSeverityCtrl,
    _affectedUsersCtrl,
    _workaroundCtrl,
    _rootCauseCtrl,
    _reproStepsCtrl,
    _expectedBehaviorCtrl,
    _actualBehaviorCtrl,
    _affectedVersionCtrl,
    _businessValueCtrl,
    _targetUsersCtrl,
    _successMetricsCtrl,
    _currentPainCtrl,
    _targetApproachCtrl,
    _effortDaysCtrl,
    _archDriversCtrl,
    _impactedContractsCtrl,
    _migrationStrategyCtrl,
    _aiUseCaseCtrl,
    _aiPiiCtrl,
    _aiEvalMetricsCtrl,
  ];

  @override
  void initState() {
    super.initState();
    final e = widget.request;
    final d = e.typeDetails;

    _codeCtrl = TextEditingController(text: e.code);
    _titleCtrl = TextEditingController(text: e.title);
    _descriptionCtrl = TextEditingController(text: e.description);
    _criteriaCtrl = TextEditingController(text: e.acceptanceCriteria);
    _triageNotesCtrl = TextEditingController(text: e.triageNotes);
    _requesterCtrl = TextEditingController(text: e.requester);
    _ownerCtrl = TextEditingController(text: e.ownerRole);
    _tagInputCtrl = TextEditingController();
    _scopeNotesCtrl = TextEditingController(text: e.scope.scopeNotes);
    _externalRefCtrl = TextEditingController(text: e.links.externalRef);
    _slaHoursCtrl = TextEditingController(
      text: e.slaTargetHours?.toString() ?? '',
    );

    _incidentSeverityCtrl = TextEditingController(text: d.incidentSeverity);
    _affectedUsersCtrl = TextEditingController(text: d.affectedUsers);
    _workaroundCtrl = TextEditingController(text: d.workaround);
    _rootCauseCtrl = TextEditingController(text: d.rootCause);
    _reproStepsCtrl = TextEditingController(text: d.reproductionSteps);
    _expectedBehaviorCtrl = TextEditingController(text: d.expectedBehavior);
    _actualBehaviorCtrl = TextEditingController(text: d.actualBehavior);
    _affectedVersionCtrl = TextEditingController(text: d.affectedVersion);
    _businessValueCtrl = TextEditingController(text: d.businessValue);
    _targetUsersCtrl = TextEditingController(text: d.targetUsers);
    _successMetricsCtrl = TextEditingController(text: d.successMetrics);
    _currentPainCtrl = TextEditingController(text: d.currentPainPoint);
    _targetApproachCtrl = TextEditingController(text: d.targetApproach);
    _effortDaysCtrl = TextEditingController(
      text: d.estimatedEffortDays?.toString() ?? '',
    );
    _archDriversCtrl = TextEditingController(text: d.architecturalDrivers);
    _impactedContractsCtrl = TextEditingController(text: d.impactedContracts);
    _migrationStrategyCtrl = TextEditingController(text: d.migrationStrategy);
    _aiUseCaseCtrl = TextEditingController(text: d.aiUseCase);
    _aiPiiCtrl = TextEditingController(text: d.dataPrivacyPii);
    _aiEvalMetricsCtrl = TextEditingController(text: d.evaluationMetrics);
    _aiHumanInTheLoop = d.humanInTheLoop;

    _type = e.type;
    _status = e.status;
    _businessImpact = e.impact.business;
    _technicalImpact = e.impact.technical;
    _complexity = e.complexity;
    _risk = e.risk;
    _scopeLevel = e.scope.level;
    _tags = List<String>.from(e.tags);
    _domainIds = Set<String>.from(e.scope.domainIds);
    _environmentIds = Set<String>.from(e.scope.environmentIds);
    _serviceIds = Set<String>.from(e.scope.serviceIds);
    _itLayers = Set<ItScopeLayer>.from(e.scope.itLayers);
    _runTaskIds = Set<String>.from(e.links.runTaskIds);
    _adrIds = Set<String>.from(e.links.adrIds);
    _wizardTargets = List<SpecForgeTaskTarget>.from(e.links.wizardTargets);
    _subtasks = List<RunRequestSubtask>.from(e.subtasks);

    _linkedProjectId = e.links.projectId;
    _linkedInitiativeId = e.links.initiativeId;
    _linkedFeatureId = e.links.featureId;
    _requirementIds = List<String>.from(e.links.requirementIds);
    _businessRuleIds = List<String>.from(e.links.businessRuleIds);
    _screenIds = List<String>.from(e.links.screenIds);
    _gherkinScenarioIds = List<String>.from(e.links.gherkinScenarioIds);

    for (final ctrl in _trackedControllers) {
      ctrl.addListener(_handleFieldEdited);
    }
    unawaited(_loadLinkedFeatureProject());
  }

  Future<void> _loadLinkedFeatureProject() async {
    final ctrl = widget.controller;
    if (ctrl == null) return;
    final targetProjectId = _linkedProjectId ?? ctrl.project?.id;
    if (targetProjectId == null || targetProjectId.trim().isEmpty) return;
    if (mounted) setState(() => _loadingLinkedFeature = true);
    try {
      final loaded = await ctrl.loadWorkspaceProjectById(targetProjectId);
      if (!mounted) return;
      setState(() => _resolvedFeatureProject = loaded);
    } finally {
      if (mounted) setState(() => _loadingLinkedFeature = false);
    }
  }

  SpecFeatureSpec? get _resolvedFeature {
    final project = _resolvedFeatureProject;
    final featId = _linkedFeatureId;
    if (project == null || featId == null || featId.trim().isEmpty) return null;
    for (final init in project.initiatives) {
      for (final f in init.features) {
        if (f.id == featId) return f;
      }
    }
    return null;
  }

  @override
  void dispose() {
    for (final ctrl in _trackedControllers) {
      ctrl.removeListener(_handleFieldEdited);
      ctrl.dispose();
    }
    _tagInputCtrl.dispose();
    super.dispose();
  }

  void _handleFieldEdited() {
    if (!_dirty) {
      setState(() => _dirty = true);
    } else {
      // Rafraîchit la prévisualisation Markdown et les compteurs en temps réel.
      setState(() {});
    }
  }

  void _markDirty(VoidCallback mutate) {
    setState(() {
      mutate();
      _dirty = true;
    });
  }

  TextEditingController get _activeMdController => switch (_activeMdTab) {
    _MarkdownFieldTab.description => _descriptionCtrl,
    _MarkdownFieldTab.acceptanceCriteria => _criteriaCtrl,
    _MarkdownFieldTab.triageNotes => _triageNotesCtrl,
  };

  String get _activeMdHint => switch (_activeMdTab) {
    _MarkdownFieldTab.description =>
      'Rédigez le contexte, l’objectif, le périmètre MVP et les impacts techniques en Markdown…',
    _MarkdownFieldTab.acceptanceCriteria =>
      'Décrivez les critères vérifiables et scénarios Given / When / Then en Markdown…',
    _MarkdownFieldTab.triageNotes =>
      'Notez les arbitrages, risques, hypothèses et justifications de qualification en Markdown…',
  };

  int get _livePriorityScore => RunRequest(
    id: widget.request.id,
    code: _codeCtrl.text.trim(),
    title: _titleCtrl.text.trim().isEmpty ? 'preview' : _titleCtrl.text.trim(),
    type: _type,
    impact: RunRequestImpact(
      business: _businessImpact,
      technical: _technicalImpact,
    ),
    complexity: _complexity,
    risk: _risk,
  ).priorityScore;

  void _wrapSelection(String prefix, String suffix, {String placeholder = 'texte'}) {
    final ctrl = _activeMdController;
    final text = ctrl.text;
    final sel = ctrl.selection;
    final start = sel.isValid ? sel.start : text.length;
    final end = sel.isValid ? sel.end : text.length;
    final selectedText = start < end ? text.substring(start, end) : placeholder;
    final inserted = '$prefix$selectedText$suffix';
    final nextText = text.replaceRange(start, end, inserted);
    ctrl.value = TextEditingValue(
      text: nextText,
      selection: TextSelection(
        baseOffset: start + prefix.length,
        extentOffset: start + prefix.length + selectedText.length,
      ),
    );
  }

  void _insertLinePrefix(String prefix) {
    final ctrl = _activeMdController;
    final text = ctrl.text;
    final sel = ctrl.selection;
    final pos = sel.isValid ? sel.start : text.length;
    final lineStart = pos == 0 ? 0 : text.lastIndexOf('\n', pos - 1) + 1;
    final nextText = text.replaceRange(lineStart, lineStart, prefix);
    ctrl.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: pos + prefix.length),
    );
  }

  void _insertBlockSnippet(String snippet) {
    final ctrl = _activeMdController;
    final text = ctrl.text;
    final sel = ctrl.selection;
    final pos = sel.isValid ? sel.end : text.length;
    final needsLeadingNewline = pos > 0 && !text.substring(0, pos).endsWith('\n');
    final prefix = needsLeadingNewline ? '\n\n' : (pos > 0 ? '\n' : '');
    final inserted = '$prefix$snippet';
    final nextText = text.replaceRange(pos, pos, inserted);
    ctrl.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: pos + inserted.length),
    );
  }

  void _insertContextTemplate() {
    switch (_activeMdTab) {
      case _MarkdownFieldTab.description:
        _insertBlockSnippet(
          '### Contexte & Objectif\n'
          'Décrire le besoin métier ou technique et le résultat attendu.\n\n'
          '### Périmètre inclus (MVP)\n'
          '- **Composant / Écran** : \n'
          '- **Règles métier** : \n\n'
          '### Hors périmètre\n'
          '- ',
        );
      case _MarkdownFieldTab.acceptanceCriteria:
        _insertBlockSnippet(
          '1. **Scénario nominal**\n'
          '   - **Given** un utilisateur habilité sur le contexte initial\n'
          '   - **When** il déclenche l’action attendue\n'
          '   - **Then** le résultat attendu est persisté et affiché sans erreur\n\n'
          '2. **Cas d’erreur / limite**\n'
          '   - **Given** une précondition invalide\n'
          '   - **When** l’action est tentée\n'
          '   - **Then** un message explicite est retourné sans effet de bord',
        );
      case _MarkdownFieldTab.triageNotes:
        _insertBlockSnippet(
          '### Arbitrages & Décisions\n'
          '- **Décision** : \n'
          '- **Risque / Garde-fou** : \n'
          '- **Justification qualification** : ',
        );
    }
  }

  void _showEditorSnack(String message, {bool isError = false}) {
    if (!mounted) return;
    final colors = Theme.of(context).colorScheme;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? colors.error : null,
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: isError ? 4 : 3),
        ),
      );
  }

  Future<void> _insertAttachmentsFromPicker({required bool expectImage}) async {
    final storeFn = widget.onStoreAttachment;
    if (storeFn == null) return;
    final picker = widget.pickAttachments ?? VibeChatAttachment.pickFiles;
    try {
      final picked = await picker();
      if (picked.isEmpty || !mounted) return;
      await _storeAndInsertAttachments(picked, expectImage: expectImage);
    } catch (error) {
      _showEditorSnack('Erreur lors de la sélection : $error', isError: true);
    }
  }

  Future<void> _pasteImageFromClipboard() async {
    final storeFn = widget.onStoreAttachment;
    if (storeFn == null) return;
    final reader =
        widget.pasteClipboardMedia ??
        VibeChatAttachment.fromClipboardImagesOrFiles;
    try {
      final pasted = await reader();
      if (!mounted) return;
      if (pasted.isEmpty) {
        _showEditorSnack(
          'Aucune image ou fichier détecté dans le presse-papiers.',
        );
        return;
      }
      await _storeAndInsertAttachments(pasted, expectImage: true);
    } catch (error) {
      _showEditorSnack('Erreur presse-papiers : $error', isError: true);
    }
  }

  Future<void> _storeAndInsertAttachments(
    List<VibeChatAttachment> items, {
    required bool expectImage,
  }) async {
    final storeFn = widget.onStoreAttachment;
    if (storeFn == null) return;

    final snippets = <String>[];
    var largeFilesCount = 0;
    var deduplicatedCount = 0;
    final errors = <String>[];

    for (final item in items) {
      try {
        final stored = await storeFn(item);
        snippets.add(stored.toMarkdownSnippet());
        if (stored.isLargeForGit) largeFilesCount++;
        if (stored.deduplicated) deduplicatedCount++;
      } catch (error) {
        final msg = error is FormatException ? error.message : error.toString();
        errors.add('${item.name} : $msg');
      }
    }

    if (!mounted) return;
    if (snippets.isNotEmpty) {
      _insertBlockSnippet(snippets.join('\n\n'));
      final notes = <String>[
        '${snippets.length} ${expectImage ? 'image(s)' : 'pièce(s) jointe(s)'} enregistrée(s) dans attachments/ (versionné Git).',
        if (deduplicatedCount > 0)
          '$deduplicatedCount doublon(s) réutilisé(s).',
        if (largeFilesCount > 0)
          'Attention : $largeFilesCount fichier(s) > 3 Mo (impact taille dépôt Git).',
      ];
      _showEditorSnack(notes.join(' '));
    }
    if (errors.isNotEmpty) {
      _showEditorSnack(errors.join('\n'), isError: true);
    }
  }

  void _addTagsFromInput() {
    final raw = _tagInputCtrl.text;
    if (raw.trim().isEmpty) return;
    final additions = raw
        .split(',')
        .map((s) => s.trim().replaceFirst(RegExp(r'^#'), ''))
        .where((s) => s.isNotEmpty);
    _markDirty(() {
      final seen = {for (final t in _tags) t.toLowerCase()};
      for (final tag in additions) {
        if (seen.add(tag.toLowerCase())) {
          _tags.add(tag);
        }
      }
      _tagInputCtrl.clear();
    });
  }

  RunRequest _buildUpdatedRequest() {
    final now = DateTime.now().toUtc();
    final e = widget.request;
    final parsedSla = int.tryParse(_slaHoursCtrl.text.trim());
    final parsedEffort = double.tryParse(
      _effortDaysCtrl.text.trim().replaceAll(',', '.'),
    );

    final typeDetails = RunRequestTypeDetails(
      incidentSeverity: _incidentSeverityCtrl.text.trim(),
      incidentStartedAt:
          e.typeDetails.incidentStartedAt ??
          (_type == RunRequestType.incident ? now : null),
      affectedUsers: _affectedUsersCtrl.text.trim(),
      workaround: _workaroundCtrl.text.trim(),
      rootCause: _rootCauseCtrl.text.trim(),
      reproductionSteps: _reproStepsCtrl.text.trim(),
      expectedBehavior: _expectedBehaviorCtrl.text.trim(),
      actualBehavior: _actualBehaviorCtrl.text.trim(),
      affectedVersion: _affectedVersionCtrl.text.trim(),
      businessValue: _businessValueCtrl.text.trim(),
      targetUsers: _targetUsersCtrl.text.trim(),
      successMetrics: _successMetricsCtrl.text.trim(),
      currentPainPoint: _currentPainCtrl.text.trim(),
      targetApproach: _targetApproachCtrl.text.trim(),
      estimatedEffortDays:
          parsedEffort != null && parsedEffort >= 0 ? parsedEffort : null,
      architecturalDrivers: _archDriversCtrl.text.trim(),
      impactedContracts: _impactedContractsCtrl.text.trim(),
      migrationStrategy: _migrationStrategyCtrl.text.trim(),
      aiUseCase: _aiUseCaseCtrl.text.trim(),
      dataPrivacyPii: _aiPiiCtrl.text.trim(),
      humanInTheLoop: _aiHumanInTheLoop,
      evaluationMetrics: _aiEvalMetricsCtrl.text.trim(),
    );

    return RunRequest(
      id: e.id.isNotEmpty ? e.id : 'runreq_${shortid.generate()}',
      code: _codeCtrl.text.trim().isNotEmpty
          ? _codeCtrl.text.trim()
          : widget.runCatalog.nextRequestCode(),
      title: _titleCtrl.text.trim(),
      description: _descriptionCtrl.text.trim(),
      type: _type,
      status: _status,
      impact: RunRequestImpact(
        business: _businessImpact,
        technical: _technicalImpact,
      ),
      complexity: _complexity,
      risk: _risk,
      requester: _requesterCtrl.text.trim(),
      ownerRole: _ownerCtrl.text.trim(),
      acceptanceCriteria: _criteriaCtrl.text.trim(),
      triageNotes: _triageNotesCtrl.text.trim(),
      tags: _tags,
      scope: RunTaskScope(
        level: _scopeLevel,
        domainIds: _domainIds.toList(),
        environmentIds: _environmentIds.toList(),
        serviceIds: _serviceIds.toList(),
        itLayers: _itLayers.toList(),
        scopeNotes: _scopeNotesCtrl.text.trim(),
      ),
      links: e.links.copyWith(
        runTaskIds: _runTaskIds.toList(),
        projectId: _linkedProjectId,
        clearProjectId: _linkedProjectId == null,
        initiativeId: _linkedInitiativeId,
        clearInitiativeId: _linkedInitiativeId == null,
        featureId: _linkedFeatureId,
        clearFeatureId: _linkedFeatureId == null,
        requirementIds: _requirementIds,
        businessRuleIds: _businessRuleIds,
        screenIds: _screenIds,
        gherkinScenarioIds: _gherkinScenarioIds,
        adrIds: _adrIds.toList(),
        wizardTargets: _wizardTargets,
        externalRef: _externalRefCtrl.text.trim(),
      ),
      subtasks: _subtasks,
      activities: e.activities,
      threeAmigosSessions: e.threeAmigosSessions,
      typeDetails: typeDetails,
      slaTargetHours: parsedSla != null && parsedSla > 0 ? parsedSla : null,
      statusChangedAt: e.statusChangedAt,
      resolvedAt: e.resolvedAt,
      createdAt: e.createdAt,
      updatedAt: now,
    );
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_tagInputCtrl.text.trim().isNotEmpty) {
      _addTagsFromInput();
    }
    setState(() => _saving = true);
    try {
      final updated = _buildUpdatedRequest();
      await widget.onSave(updated);
      if (!mounted) return;
      setState(() => _dirty = false);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _requestCancel() async {
    if (!_dirty) {
      widget.onCancel();
      return;
    }
    final decision = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Modifications non enregistrées'),
        content: const Text(
          'Vous avez des modifications non sauvegardées sur ce ticket. Que souhaitez-vous faire ?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop('stay'),
            child: const Text('Continuer l’édition'),
          ),
          TextButton(
            key: const ValueKey('request-editor-discard-button'),
            onPressed: () => Navigator.of(dialogContext).pop('discard'),
            child: const Text('Ignorer'),
          ),
          FilledButton(
            key: const ValueKey('request-editor-save-and-exit-button'),
            onPressed: () => Navigator.of(dialogContext).pop('save'),
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (decision == 'discard') {
      widget.onCancel();
    } else if (decision == 'save') {
      await _save();
    }
  }

  void _toggleWizardTarget(SpecForgeTaskTarget target) {
    _markDirty(() {
      if (_wizardTargets.contains(target)) {
        _wizardTargets.remove(target);
      } else {
        _wizardTargets.add(target);
      }
    });
  }

  Future<void> _openWizardTarget(SpecForgeTaskTarget target) async {
    final opener = widget.onOpenWizardTarget;
    if (opener == null || _saving) return;
    if (_dirty) {
      final decision = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text('Ouvrir « ${target.label} » ?'),
          content: const Text(
            'Vous avez des modifications non enregistrées sur ce ticket. '
            'Souhaitez-vous enregistrer avant d’ouvrir cette page SpecForge ?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop('cancel'),
              child: const Text('Annuler'),
            ),
            TextButton(
              key: const ValueKey('request-editor-open-wizard-discard'),
              onPressed: () => Navigator.of(dialogContext).pop('discard'),
              child: const Text('Ouvrir sans enregistrer'),
            ),
            FilledButton(
              key: const ValueKey('request-editor-open-wizard-save'),
              onPressed: () => Navigator.of(dialogContext).pop('save'),
              child: const Text('Enregistrer et ouvrir'),
            ),
          ],
        ),
      );
      if (!mounted || decision == null || decision == 'cancel') return;
      if (decision == 'save') {
        if (!(_formKey.currentState?.validate() ?? false)) return;
        await _save();
        if (!mounted) return;
      }
    }
    opener(target);
  }

  Future<void> _openWizardPickerDialog() async {
    final selected = await showDialog<List<SpecForgeTaskTarget>>(
      context: context,
      builder: (dialogContext) => _SpecForgeWizardPickerDialog(
        initialSelection: _wizardTargets,
        recommendedTargets: SpecForgeTaskTarget.recommendedFor(
          type: _type,
          itLayers: _itLayers,
        ),
        onOpenTarget: widget.onOpenWizardTarget == null
            ? null
            : (target) {
                Navigator.of(dialogContext).pop();
                _openWizardTarget(target);
              },
      ),
    );
    if (selected == null || !mounted) return;
    _markDirty(() {
      _wizardTargets = selected;
    });
  }

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.keyS, control: true): _save,
        const SingleActivator(LogicalKeyboardKey.keyS, meta: true): _save,
      },
      child: Focus(
        autofocus: false,
        child: Form(
          key: _formKey,
          child: Column(
            key: const ValueKey('run-request-editor-page'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeaderBar(context),
              const Divider(height: 1, thickness: 1),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final available = (constraints.maxWidth -
                            SpecSplitHandle.width)
                        .clamp(0.0, double.infinity);
                    final roomy = available > _minMainWidth + _minSidebarWidth;
                    final minFrac = roomy ? (_minMainWidth / available) : 0.45;
                    final maxFrac = roomy
                        ? ((available - _minSidebarWidth) / available)
                        : 0.78;
                    final leftWidth =
                        available * _outerLeftFraction.clamp(minFrac, maxFrac);

                    return Row(
                      key: _outerSplitKey,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          width: leftWidth,
                          child: _buildMarkdownStudioPane(context),
                        ),
                        SpecSplitHandle(
                          key: const ValueKey('request-editor-outer-split'),
                          onDoubleTap: () => setState(
                            () =>
                                _outerLeftFraction = _defaultOuterLeftFraction,
                          ),
                          onHorizontalDragDown: (details) {
                            final box =
                                _outerSplitKey.currentContext
                                        ?.findRenderObject()
                                    as RenderBox?;
                            if (box == null) return;
                            final localX = box
                                .globalToLocal(details.globalPosition)
                                .dx;
                            _outerDragOffset = (localX - leftWidth).clamp(
                              0.0,
                              SpecSplitHandle.width,
                            );
                          },
                          onHorizontalDragUpdate: (details) {
                            final box =
                                _outerSplitKey.currentContext
                                        ?.findRenderObject()
                                    as RenderBox?;
                            if (box == null || available <= 0) return;
                            final localX = box
                                .globalToLocal(details.globalPosition)
                                .dx;
                            setState(() {
                              _outerLeftFraction =
                                  ((localX - _outerDragOffset) / available)
                                      .clamp(minFrac, maxFrac);
                            });
                          },
                        ),
                        Expanded(child: _buildPropertiesSidebar(context)),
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

  Widget _buildHeaderBar(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final typeColor = runRequestTypeColor(_type, colors);

    return Container(
      color: colors.surfaceContainerLowest,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        spacing: 12,
        children: [
          OutlinedButton.icon(
            key: const ValueKey('request-editor-back-button'),
            onPressed: _saving ? null : _requestCancel,
            icon: const Icon(Icons.arrow_back_rounded, size: 16),
            label: const Text('Retour'),
          ),
          SizedBox(
            width: 108,
            child: TextFormField(
              key: const ValueKey('request-editor-field-code'),
              controller: _codeCtrl,
              decoration: const InputDecoration(
                labelText: 'Code',
                isDense: true,
                border: OutlineInputBorder(),
              ),
            ),
          ),
          Expanded(
            child: TextFormField(
              key: const ValueKey('request-editor-field-title'),
              controller: _titleCtrl,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
              decoration: const InputDecoration(
                labelText: 'Titre du ticket *',
                isDense: true,
                border: OutlineInputBorder(),
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Titre requis.' : null,
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: typeColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: typeColor.withValues(alpha: 0.35)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 6,
              children: [
                Icon(runRequestTypeIcon(_type), size: 15, color: typeColor),
                Text(
                  'Score $_livePriorityScore',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: typeColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          if (_dirty)
            Container(
              key: const ValueKey('request-editor-dirty-badge'),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.amber.shade800.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                'Modifié',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: Colors.amber.shade800,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          TextButton(
            key: const ValueKey('request-editor-cancel-button'),
            onPressed: _saving ? null : _requestCancel,
            child: const Text('Annuler'),
          ),
          FilledButton.icon(
            key: const ValueKey('request-editor-save-button'),
            onPressed: _saving ? null : _save,
            icon: _saving
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.save_outlined, size: 17),
            label: const Text('Enregistrer'),
          ),
        ],
      ),
    );
  }

  Widget _buildMarkdownStudioPane(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final activeCtrl = _activeMdController;
    final lineCount = activeCtrl.text.trim().isEmpty
        ? 0
        : activeCtrl.text.split('\n').length;

    return Column(
      key: const ValueKey('request-editor-markdown-studio'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Onglets des 3 champs Markdown + sélecteur Split / Édition / Aperçu
        Container(
          color: colors.surfaceContainerLow,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final tab in _MarkdownFieldTab.values)
                    _buildMarkdownTabChip(context, tab),
                ],
              ),
              SegmentedButton<_MarkdownPaneMode>(
                key: const ValueKey('request-editor-md-mode-selector'),
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment<_MarkdownPaneMode>(
                    value: _MarkdownPaneMode.split,
                    icon: Icon(Icons.vertical_split_rounded, size: 15),
                    label: Text('Split'),
                  ),
                  ButtonSegment<_MarkdownPaneMode>(
                    value: _MarkdownPaneMode.edit,
                    icon: Icon(Icons.edit_note_rounded, size: 15),
                    label: Text('Édition'),
                  ),
                  ButtonSegment<_MarkdownPaneMode>(
                    value: _MarkdownPaneMode.preview,
                    icon: Icon(Icons.visibility_outlined, size: 15),
                    label: Text('Aperçu'),
                  ),
                ],
                selected: <_MarkdownPaneMode>{_mdMode},
                onSelectionChanged: (sel) =>
                    setState(() => _mdMode = sel.first),
              ),
            ],
          ),
        ),

        // Barre d'outils de formatage Markdown (masquée en Aperçu seul)
        if (_mdMode != _MarkdownPaneMode.preview)
          Container(
            key: const ValueKey('request-editor-md-toolbar'),
            color: colors.surfaceContainerLowest,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Wrap(
              spacing: 4,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _MdToolButton(
                  key: const ValueKey('md-tool-h2'),
                  tooltip: 'Titre niveau 2 (## )',
                  label: 'H2',
                  onPressed: () => _insertLinePrefix('## '),
                ),
                _MdToolButton(
                  key: const ValueKey('md-tool-h3'),
                  tooltip: 'Titre niveau 3 (### )',
                  label: 'H3',
                  onPressed: () => _insertLinePrefix('### '),
                ),
                _MdToolButton(
                  key: const ValueKey('md-tool-bold'),
                  tooltip: 'Gras (**texte**)',
                  icon: Icons.format_bold_rounded,
                  onPressed: () =>
                      _wrapSelection('**', '**', placeholder: 'texte en gras'),
                ),
                _MdToolButton(
                  key: const ValueKey('md-tool-italic'),
                  tooltip: 'Italique (*texte*)',
                  icon: Icons.format_italic_rounded,
                  onPressed: () =>
                      _wrapSelection('*', '*', placeholder: 'italique'),
                ),
                _MdToolButton(
                  key: const ValueKey('md-tool-inline-code'),
                  tooltip: 'Code inline (`code`)',
                  icon: Icons.code_rounded,
                  onPressed: () =>
                      _wrapSelection('`', '`', placeholder: 'identifiant'),
                ),
                _MdToolButton(
                  key: const ValueKey('md-tool-code-block'),
                  tooltip: 'Bloc de code',
                  icon: Icons.data_object_rounded,
                  onPressed: () => _insertBlockSnippet('```\n// code\n```'),
                ),
                const SizedBox(
                  height: 18,
                  child: VerticalDivider(width: 10, thickness: 1),
                ),
                _MdToolButton(
                  key: const ValueKey('md-tool-bullet'),
                  tooltip: 'Liste à puces (- )',
                  icon: Icons.format_list_bulleted_rounded,
                  onPressed: () => _insertLinePrefix('- '),
                ),
                _MdToolButton(
                  key: const ValueKey('md-tool-numbered'),
                  tooltip: 'Liste numérotée (1. )',
                  icon: Icons.format_list_numbered_rounded,
                  onPressed: () => _insertLinePrefix('1. '),
                ),
                _MdToolButton(
                  key: const ValueKey('md-tool-checklist'),
                  tooltip: 'Case à cocher (- [ ] )',
                  icon: Icons.check_box_outlined,
                  onPressed: () => _insertLinePrefix('- [ ] '),
                ),
                _MdToolButton(
                  key: const ValueKey('md-tool-quote'),
                  tooltip: 'Citation (> )',
                  icon: Icons.format_quote_rounded,
                  onPressed: () => _insertLinePrefix('> '),
                ),
                _MdToolButton(
                  key: const ValueKey('md-tool-table'),
                  tooltip: 'Insérer un tableau Markdown',
                  icon: Icons.table_chart_outlined,
                  onPressed: () => _insertBlockSnippet(
                    '| Critère | Détail |\n'
                    '| --- | --- |\n'
                    '| Exemple | Valeur |',
                  ),
                ),
                if (widget.onStoreAttachment != null) ...[
                  const SizedBox(
                    height: 18,
                    child: VerticalDivider(width: 10, thickness: 1),
                  ),
                  _MdToolButton(
                    key: const ValueKey('md-tool-insert-image'),
                    tooltip:
                        'Insérer une image (copiée dans attachments/ pour Git, max 15 Mo)',
                    icon: Icons.image_outlined,
                    onPressed: () =>
                        _insertAttachmentsFromPicker(expectImage: true),
                  ),
                  _MdToolButton(
                    key: const ValueKey('md-tool-paste-image'),
                    tooltip:
                        'Coller une image ou capture depuis le presse-papiers',
                    icon: Icons.content_paste_go_rounded,
                    onPressed: _pasteImageFromClipboard,
                  ),
                  _MdToolButton(
                    key: const ValueKey('md-tool-insert-doc'),
                    tooltip:
                        'Joindre un document cliquable (PDF, DOCX, XLSX… dans attachments/ pour Git)',
                    icon: Icons.attach_file_rounded,
                    onPressed: () =>
                        _insertAttachmentsFromPicker(expectImage: false),
                  ),
                ],
                const SizedBox(
                  height: 18,
                  child: VerticalDivider(width: 10, thickness: 1),
                ),
                ActionChip(
                  key: const ValueKey('md-tool-template'),
                  avatar: const Icon(Icons.auto_awesome_outlined, size: 14),
                  label: Text(switch (_activeMdTab) {
                    _MarkdownFieldTab.description => '+ Gabarit Brief',
                    _MarkdownFieldTab.acceptanceCriteria => '+ Scénario GWT',
                    _MarkdownFieldTab.triageNotes => '+ Bloc Arbitrage',
                  }),
                  visualDensity: VisualDensity.compact,
                  onPressed: _insertContextTemplate,
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Text(
                    '$lineCount ligne(s) · ${activeCtrl.text.length} car.',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        const Divider(height: 1, thickness: 1),

        // Corps éditeur / preview Markdown
        Expanded(
          child: switch (_mdMode) {
            _MarkdownPaneMode.edit => _buildMarkdownTextArea(
              context,
              activeCtrl,
            ),
            _MarkdownPaneMode.preview => _buildMarkdownPreviewArea(
              context,
              activeCtrl.text,
            ),
            _MarkdownPaneMode.split => LayoutBuilder(
              builder: (context, constraints) {
                final available = (constraints.maxWidth - SpecSplitHandle.width)
                    .clamp(0.0, double.infinity);
                final leftWidth = available * _mdSplitFraction.clamp(0.28, 0.72);
                return Row(
                  key: _mdSplitKey,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: leftWidth,
                      child: _buildMarkdownTextArea(context, activeCtrl),
                    ),
                    SpecSplitHandle(
                      key: const ValueKey('request-editor-md-split'),
                      onDoubleTap: () => setState(
                        () => _mdSplitFraction = _defaultMarkdownSplitFraction,
                      ),
                      onHorizontalDragDown: (details) {
                        final box =
                            _mdSplitKey.currentContext?.findRenderObject()
                                as RenderBox?;
                        if (box == null) return;
                        final localX = box
                            .globalToLocal(details.globalPosition)
                            .dx;
                        _mdDragOffset = (localX - leftWidth).clamp(
                          0.0,
                          SpecSplitHandle.width,
                        );
                      },
                      onHorizontalDragUpdate: (details) {
                        final box =
                            _mdSplitKey.currentContext?.findRenderObject()
                                as RenderBox?;
                        if (box == null || available <= 0) return;
                        final localX = box
                            .globalToLocal(details.globalPosition)
                            .dx;
                        setState(() {
                          _mdSplitFraction = ((localX - _mdDragOffset) /
                                  available)
                              .clamp(0.28, 0.72);
                        });
                      },
                    ),
                    Expanded(
                      child: _buildMarkdownPreviewArea(
                        context,
                        activeCtrl.text,
                      ),
                    ),
                  ],
                );
              },
            ),
          },
        ),
      ],
    );
  }

  Widget _buildMarkdownTabChip(BuildContext context, _MarkdownFieldTab tab) {
    final ctrl = switch (tab) {
      _MarkdownFieldTab.description => _descriptionCtrl,
      _MarkdownFieldTab.acceptanceCriteria => _criteriaCtrl,
      _MarkdownFieldTab.triageNotes => _triageNotesCtrl,
    };
    final hasContent = ctrl.text.trim().isNotEmpty;
    final selected = _activeMdTab == tab;
    return ChoiceChip(
      key: ValueKey('request-editor-md-tab-${tab.name}'),
      avatar: Icon(tab.icon, size: 15),
      label: Text(hasContent ? '${tab.label} •' : tab.label),
      selected: selected,
      visualDensity: VisualDensity.compact,
      onSelected: (_) => setState(() => _activeMdTab = tab),
    );
  }

  Widget _buildMarkdownTextArea(
    BuildContext context,
    TextEditingController controller,
  ) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      color: colors.surface,
      padding: const EdgeInsets.all(14),
      child: TextField(
        key: ValueKey('request-editor-md-input-${_activeMdTab.name}'),
        controller: controller,
        expands: true,
        minLines: null,
        maxLines: null,
        textAlignVertical: TextAlignVertical.top,
        style: const TextStyle(
          fontFamily: 'monospace',
          fontSize: 13,
          height: 1.5,
        ),
        decoration: InputDecoration(
          hintText: _activeMdHint,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          filled: true,
          fillColor: colors.surfaceContainerLowest,
          contentPadding: const EdgeInsets.all(14),
        ),
      ),
    );
  }

  Widget _buildMarkdownPreviewArea(BuildContext context, String markdown) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final trimmed = markdown.trim();
    return Container(
      key: ValueKey('request-editor-md-preview-${_activeMdTab.name}'),
      color: colors.surfaceContainerLowest,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            color: colors.surfaceContainerLow.withValues(alpha: 0.6),
            child: Row(
              spacing: 6,
              children: [
                Icon(
                  Icons.visibility_outlined,
                  size: 14,
                  color: colors.primary,
                ),
                Expanded(
                  child: Text(
                    'Aperçu en direct · ${_activeMdTab.label}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, thickness: 1),
          Expanded(
            child: trimmed.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'Commencez à saisir en Markdown à gauche pour voir le rendu formaté ici en temps réel.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ),
                  )
                : SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: MarkdownInlineContent(
                      markdown: markdown,
                      imageFileResolver: widget.imageFileResolver,
                      onTapLink: widget.onTapLink,
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildPropertiesSidebar(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final domains = widget.domainCatalog.domains;
    final envs = widget.domainCatalog.environments;
    final services = widget.domainCatalog.microservices;
    final tasks = widget.runCatalog.tasks;
    final adrs = widget.adrCatalog.records;

    return Container(
      color: colors.surfaceContainerLow.withValues(alpha: 0.45),
      child: SingleChildScrollView(
        key: const ValueKey('request-editor-properties-sidebar'),
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            // Carte 1 : Classification & Acteurs
            _SidebarSectionCard(
              title: 'Classification & Suivi',
              icon: Icons.category_outlined,
              children: [
                DropdownButtonFormField<RunRequestType>(
                  key: const ValueKey('request-editor-field-type'),
                  initialValue: _type,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Type de demande',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final type in RunRequestType.values)
                      DropdownMenuItem<RunRequestType>(
                        value: type,
                        child: Row(
                          spacing: 8,
                          children: [
                            Icon(
                              runRequestTypeIcon(type),
                              size: 16,
                              color: runRequestTypeColor(type, colors),
                            ),
                            Expanded(
                              child: Text(
                                type.label,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) _markDirty(() => _type = v);
                  },
                ),
                DropdownButtonFormField<RunRequestStatus>(
                  key: const ValueKey('request-editor-field-status'),
                  initialValue: _status,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Statut',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final status in RunRequestStatus.values)
                      DropdownMenuItem<RunRequestStatus>(
                        value: status,
                        child: Row(
                          spacing: 8,
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: runRequestStatusColor(status, colors),
                                shape: BoxShape.circle,
                              ),
                            ),
                            Text(status.label),
                          ],
                        ),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) _markDirty(() => _status = v);
                  },
                ),
                Row(
                  spacing: 8,
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _requesterCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Demandeur',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    Expanded(
                      child: TextFormField(
                        controller: _ownerCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Responsable',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                Row(
                  spacing: 8,
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextFormField(
                        controller: _externalRefCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Réf. externe',
                          hintText: 'JIRA-142, INC-89…',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    Expanded(
                      child: TextFormField(
                        controller: _slaHoursCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'SLA (h)',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),

            // Carte 2 : Qualification croisée
            _SidebarSectionCard(
              title: 'Qualification croisée',
              icon: Icons.tune_rounded,
              children: [
                _ImpactLevelSelector(
                  label: 'Impact Business',
                  value: _businessImpact,
                  onChanged: (v) => _markDirty(() => _businessImpact = v),
                ),
                _ImpactLevelSelector(
                  label: 'Impact Technique',
                  value: _technicalImpact,
                  onChanged: (v) => _markDirty(() => _technicalImpact = v),
                ),
                _RequestLevelSelector(
                  label: 'Complexité',
                  value: _complexity,
                  onChanged: (v) => _markDirty(() => _complexity = v),
                ),
                _RequestLevelSelector(
                  label: 'Risque',
                  value: _risk,
                  onChanged: (v) => _markDirty(() => _risk = v),
                ),
              ],
            ),

            // Carte 3 : Étiquettes interactives
            _SidebarSectionCard(
              title: 'Étiquettes (${_tags.length})',
              icon: Icons.sell_outlined,
              children: [
                if (_tags.isNotEmpty)
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final tag in _tags)
                        InputChip(
                          label: Text('#$tag'),
                          visualDensity: VisualDensity.compact,
                          onDeleted: () => _markDirty(() => _tags.remove(tag)),
                        ),
                    ],
                  ),
                Row(
                  spacing: 6,
                  children: [
                    Expanded(
                      child: TextField(
                        key: const ValueKey('request-editor-tag-input'),
                        controller: _tagInputCtrl,
                        decoration: const InputDecoration(
                          hintText: 'Ajouter des tags (virgule ou Entrée)…',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                        onSubmitted: (_) => _addTagsFromInput(),
                      ),
                    ),
                    IconButton.filledTonal(
                      key: const ValueKey('request-editor-tag-add-button'),
                      tooltip: 'Ajouter',
                      onPressed: _addTagsFromInput,
                      icon: const Icon(Icons.add_rounded, size: 18),
                    ),
                  ],
                ),
              ],
            ),

            // Carte 4 : Détails contextuels selon le type
            _SidebarSectionCard(
              title: 'Détails · ${_type.label}',
              icon: runRequestTypeIcon(_type),
              children: _buildTypeContextualFields(context),
            ),

            // Carte 5 : Périmètre SI (repliable)
            Card(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: colors.outlineVariant),
              ),
              child: ExpansionTile(
                initiallyExpanded: _domainIds.isNotEmpty ||
                    _environmentIds.isNotEmpty ||
                    _serviceIds.isNotEmpty ||
                    _itLayers.isNotEmpty,
                leading: Icon(Icons.hub_outlined, size: 18, color: colors.primary),
                title: Text(
                  'Périmètre SI',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 10,
                    children: [
                      DropdownButtonFormField<RunTaskScopeLevel>(
                        initialValue: _scopeLevel,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Niveau de portée',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                        items: [
                          for (final l in RunTaskScopeLevel.values)
                            DropdownMenuItem(value: l, child: Text(l.label)),
                        ],
                        onChanged: (v) {
                          if (v != null) _markDirty(() => _scopeLevel = v);
                        },
                      ),
                      if (domains.isNotEmpty) ...[
                        Text('Domaines', style: theme.textTheme.labelMedium),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final d in domains)
                              FilterChip(
                                label: Text(d.name),
                                visualDensity: VisualDensity.compact,
                                selected: _domainIds.contains(d.id),
                                onSelected: (sel) => _markDirty(
                                  () => sel
                                      ? _domainIds.add(d.id)
                                      : _domainIds.remove(d.id),
                                ),
                              ),
                          ],
                        ),
                      ],
                      if (envs.isNotEmpty) ...[
                        Text(
                          'Environnements',
                          style: theme.textTheme.labelMedium,
                        ),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final e in envs)
                              FilterChip(
                                label: Text(e.name),
                                visualDensity: VisualDensity.compact,
                                selected: _environmentIds.contains(e.id),
                                onSelected: (sel) => _markDirty(
                                  () => sel
                                      ? _environmentIds.add(e.id)
                                      : _environmentIds.remove(e.id),
                                ),
                              ),
                          ],
                        ),
                      ],
                      if (services.isNotEmpty) ...[
                        Text(
                          'Applicatifs / Services',
                          style: theme.textTheme.labelMedium,
                        ),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final s in services)
                              FilterChip(
                                label: Text(s.name),
                                visualDensity: VisualDensity.compact,
                                selected: _serviceIds.contains(s.id),
                                onSelected: (sel) => _markDirty(
                                  () => sel
                                      ? _serviceIds.add(s.id)
                                      : _serviceIds.remove(s.id),
                                ),
                              ),
                          ],
                        ),
                      ],
                      Text('Couches IT', style: theme.textTheme.labelMedium),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final layer in ItScopeLayer.values)
                            FilterChip(
                              label: Text(layer.label),
                              visualDensity: VisualDensity.compact,
                              selected: _itLayers.contains(layer),
                              onSelected: (sel) => _markDirty(
                                () => sel
                                    ? _itLayers.add(layer)
                                    : _itLayers.remove(layer),
                              ),
                            ),
                        ],
                      ),
                      TextFormField(
                        controller: _scopeNotesCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Précisions de périmètre',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // Carte 5b : Dossiers de code source locaux (lecture seule IA)
            if (widget.controller != null)
              ListenableBuilder(
                listenable: widget.controller!,
                builder: (context, _) {
                  final ctrl = widget.controller!;
                  final resolvedRoots = ctrl.resolveCodebaseRootsForRequest(
                    widget.request,
                    serviceIdsOverride: _serviceIds.toList(),
                  );
                  return Card(
                    key: const ValueKey('request-editor-codebase-card'),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: colors.outlineVariant),
                    ),
                    child: ExpansionTile(
                      initiallyExpanded:
                          resolvedRoots.isNotEmpty || _serviceIds.isNotEmpty,
                      leading: Icon(
                        Icons.code_rounded,
                        size: 18,
                        color: colors.primary,
                      ),
                      title: Text(
                        resolvedRoots.isEmpty
                            ? 'Code source local (IA)'
                            : 'Code source local (${resolvedRoots.length})',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      childrenPadding: const EdgeInsets.fromLTRB(
                        12,
                        0,
                        12,
                        12,
                      ),
                      children: [
                        CodebaseFoldersPicker(
                          request: widget.request,
                          domainCatalog: widget.domainCatalog,
                          localLinks: ctrl.localCodebaseLinks,
                          serviceIdsOverride: _serviceIds.toList(),
                          pickDirectory: widget.pickDirectory,
                          compact: true,
                          onUpdateRequestDirectories: (paths) =>
                              ctrl.setRequestCodeDirectories(
                                widget.request.id,
                                paths,
                              ),
                          onUpdateServiceDirectory: (serviceId, path) =>
                              ctrl.setServiceCodeDirectory(serviceId, path),
                        ),
                      ],
                    ),
                  );
                },
              ),

            // Carte 5b : Traçabilité Feature (Spec · UX · Gherkin BDD)
            if (_linkedFeatureId != null ||
                _requirementIds.isNotEmpty ||
                _businessRuleIds.isNotEmpty ||
                _screenIds.isNotEmpty ||
                _gherkinScenarioIds.isNotEmpty ||
                _resolvedFeatureProject != null)
              _buildFeatureTraceabilityCard(context),

            // Carte 6 : Wizards & pages SpecForge pour réaliser la tâche
            _buildSpecForgeWizardsCard(context),

            // Carte 6b : Sous-tâches & liens rapides vers les ateliers
            if (_subtasks.isNotEmpty) _buildSubtasksSidebarCard(context),

            // Carte 7 : Liens Run Tasks & ADR
            if (tasks.isNotEmpty || adrs.isNotEmpty)
              Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: colors.outlineVariant),
                ),
                child: ExpansionTile(
                  initiallyExpanded:
                      _runTaskIds.isNotEmpty || _adrIds.isNotEmpty,
                  leading: Icon(
                    Icons.link_rounded,
                    size: 18,
                    color: colors.primary,
                  ),
                  title: Text(
                    'Liens Run Tasks & ADR',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 8,
                      children: [
                        if (tasks.isNotEmpty) ...[
                          Text(
                            'Tâches récurrentes Run',
                            style: theme.textTheme.labelMedium,
                          ),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final task in tasks)
                                FilterChip(
                                  label: Text(task.displayLabel),
                                  visualDensity: VisualDensity.compact,
                                  selected: _runTaskIds.contains(task.id),
                                  onSelected: (sel) => _markDirty(
                                    () => sel
                                        ? _runTaskIds.add(task.id)
                                        : _runTaskIds.remove(task.id),
                                  ),
                                ),
                            ],
                          ),
                        ],
                        if (adrs.isNotEmpty) ...[
                          Text('ADR Design', style: theme.textTheme.labelMedium),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final adr in adrs)
                                FilterChip(
                                  label: Text('${adr.code} · ${adr.title}'),
                                  visualDensity: VisualDensity.compact,
                                  selected: _adrIds.contains(adr.id),
                                  onSelected: (sel) => _markDirty(
                                    () => sel
                                        ? _adrIds.add(adr.id)
                                        : _adrIds.remove(adr.id),
                                  ),
                                ),
                            ],
                          ),
                        ],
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

  Widget _buildFeatureTraceabilityCard(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final project = _resolvedFeatureProject;
    final feature = _resolvedFeature;
    final totalArtifacts =
        _requirementIds.length +
        _businessRuleIds.length +
        _screenIds.length +
        _gherkinScenarioIds.length;

    final allFeatures = <({SpecInitiative initiative, SpecFeatureSpec feature})>[
      if (project != null)
        for (final init in project.initiatives)
          for (final feat in init.features) (initiative: init, feature: feat),
    ];

    final allScenarios = [
      if (feature != null)
        for (final bdd in feature.qaSpec.features) ...bdd.scenarios,
    ];

    return Card(
      key: const ValueKey('request-editor-feature-traceability-card'),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: ExpansionTile(
        initiallyExpanded: _linkedFeatureId != null || totalArtifacts > 0,
        leading: Icon(
          Icons.auto_stories_rounded,
          size: 18,
          color: colors.primary,
        ),
        title: Text(
          'Traçabilité Feature ($totalArtifacts)',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              if (_loadingLinkedFeature)
                const LinearProgressIndicator(minHeight: 2),
              if (project != null && allFeatures.isNotEmpty)
                DropdownButtonFormField<String?>(
                  key: const ValueKey('request-editor-feature-dropdown'),
                  initialValue:
                      allFeatures.any((e) => e.feature.id == _linkedFeatureId)
                      ? _linkedFeatureId
                      : null,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'Feature source (${project.name})',
                    isDense: true,
                    border: const OutlineInputBorder(),
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('Aucune Feature liée'),
                    ),
                    for (final entry in allFeatures)
                      DropdownMenuItem<String?>(
                        value: entry.feature.id,
                        child: Text(
                          '${entry.feature.displayLabel} · ${entry.feature.effectiveStatus.label}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (nextFeatId) {
                    _markDirty(() {
                      if (nextFeatId == null) {
                        _linkedFeatureId = null;
                      } else {
                        final match = allFeatures
                            .where((e) => e.feature.id == nextFeatId)
                            .firstOrNull;
                        _linkedProjectId = project.id;
                        _linkedInitiativeId = match?.initiative.id;
                        _linkedFeatureId = nextFeatId;
                      }
                    });
                  },
                )
              else if (_linkedFeatureId != null)
                Text(
                  'Feature : $_linkedFeatureId',
                  style: theme.textTheme.bodySmall,
                ),

              if (feature != null) ...[
                if (feature.cahierDesCharges.functionalRequirements.isNotEmpty)
                  _buildTraceChipGroup(
                    context,
                    label: 'Exigences EXF (${_requirementIds.length})',
                    items: [
                      for (final r
                          in feature.cahierDesCharges.functionalRequirements)
                        (id: r.id, label: '${r.code} · ${r.title}'),
                    ],
                    selected: _requirementIds,
                  ),
                if (feature.businessRules.isNotEmpty)
                  _buildTraceChipGroup(
                    context,
                    label: 'Règles RG (${_businessRuleIds.length})',
                    items: [
                      for (final r in feature.businessRules)
                        (id: r.id, label: '${r.code} · ${r.title}'),
                    ],
                    selected: _businessRuleIds,
                  ),
                if (feature.uxSpec.screens.isNotEmpty)
                  _buildTraceChipGroup(
                    context,
                    label: 'Écrans SCR (${_screenIds.length})',
                    items: [
                      for (final s in feature.uxSpec.screens)
                        (id: s.id, label: '${s.code} · ${s.name}'),
                    ],
                    selected: _screenIds,
                  ),
                if (allScenarios.isNotEmpty)
                  _buildTraceChipGroup(
                    context,
                    label: 'Scénarios Gherkin (${_gherkinScenarioIds.length})',
                    items: [
                      for (final s in allScenarios)
                        (id: s.id, label: '${s.code} · ${s.title}'),
                    ],
                    selected: _gherkinScenarioIds,
                  ),
                FilledButton.tonalIcon(
                  key: const ValueKey('request-editor-resync-feature-btn'),
                  onPressed: () =>
                      _openResyncFromFeatureDialog(project!, feature),
                  icon: const Icon(Icons.sync_rounded, size: 16),
                  label: const Text('Resynchroniser depuis la Feature'),
                ),
              ] else if (totalArtifacts > 0) ...[
                if (_requirementIds.isNotEmpty)
                  Text(
                    'EXF : ${_requirementIds.join(', ')}',
                    style: theme.textTheme.bodySmall,
                  ),
                if (_businessRuleIds.isNotEmpty)
                  Text(
                    'RG : ${_businessRuleIds.join(', ')}',
                    style: theme.textTheme.bodySmall,
                  ),
                if (_screenIds.isNotEmpty)
                  Text(
                    'SCR : ${_screenIds.join(', ')}',
                    style: theme.textTheme.bodySmall,
                  ),
                if (_gherkinScenarioIds.isNotEmpty)
                  Text(
                    'SCN : ${_gherkinScenarioIds.join(', ')}',
                    style: theme.textTheme.bodySmall,
                  ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTraceChipGroup(
    BuildContext context, {
    required String label,
    required List<({String id, String label})> items,
    required List<String> selected,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelMedium),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final item in items)
              FilterChip(
                label: Text(item.label),
                selected: selected.contains(item.id),
                visualDensity: VisualDensity.compact,
                onSelected: (sel) => _markDirty(() {
                  if (sel) {
                    if (!selected.contains(item.id)) selected.add(item.id);
                  } else {
                    selected.remove(item.id);
                  }
                }),
              ),
          ],
        ),
      ],
    );
  }

  Future<void> _openResyncFromFeatureDialog(
    SpecForgeProject project,
    SpecFeatureSpec feature,
  ) async {
    final currentDraftRequest = _buildUpdatedRequest();
    final preview = UserStorySlicingEngine.buildResyncPreview(
      request: currentDraftRequest,
      project: project,
      feature: feature,
    );

    final selection = await showDialog<Set<String>>(
      context: context,
      builder: (_) => _UserStoryResyncDialog(preview: preview),
    );
    if (selection == null || selection.isEmpty || !mounted) return;

    _markDirty(() {
      if (selection.contains('description')) {
        _descriptionCtrl.text = preview.proposedDescription;
      }
      if (selection.contains('criteria')) {
        _criteriaCtrl.text = preview.proposedAcceptanceCriteria;
      }
      if (selection.contains('triage')) {
        _triageNotesCtrl.text = preview.proposedTriageNotes;
      }
      if (selection.contains('subtasks')) {
        _subtasks = List<RunRequestSubtask>.from(preview.proposedSubtasks);
      }
    });
    _showEditorSnack(
      'Sections resynchronisées depuis ${feature.displayLabel} (pensez à enregistrer).',
    );
  }

  Widget _buildSubtasksSidebarCard(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final doneCount = _subtasks.where((s) => s.done).length;
    final draftParent = RunRequest(
      id: widget.request.id,
      code: _codeCtrl.text.trim(),
      title: _titleCtrl.text.trim().isEmpty ? 'ticket' : _titleCtrl.text.trim(),
      type: _type,
      scope: RunTaskScope(
        level: _scopeLevel,
        itLayers: _itLayers.toList(),
      ),
      links: widget.request.links.copyWith(wizardTargets: _wizardTargets),
    );

    return Card(
      key: const ValueKey('request-editor-subtasks-card'),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: ExpansionTile(
        initiallyExpanded: true,
        leading: Icon(
          Icons.checklist_rounded,
          size: 18,
          color: colors.primary,
        ),
        title: Text(
          'Sous-tâches ($doneCount/${_subtasks.length})',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              for (var i = 0; i < _subtasks.length; i++)
                Builder(
                  builder: (context) {
                    final sub = _subtasks[i];
                    final targets = sub.effectiveWizardTargets(draftParent);
                    return Container(
                      key: ValueKey('request-editor-subtask-${sub.id}'),
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: colors.outlineVariant.withValues(alpha: 0.7),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 6,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 6,
                            children: [
                              Checkbox(
                                value: sub.done,
                                visualDensity: VisualDensity.compact,
                                onChanged: (_) => _markDirty(() {
                                  _subtasks[i] = sub.copyWith(done: !sub.done);
                                }),
                              ),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(
                                    sub.title,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      decoration: sub.done
                                          ? TextDecoration.lineThrough
                                          : null,
                                      color: sub.done
                                          ? colors.onSurfaceVariant
                                          : null,
                                    ),
                                  ),
                                ),
                              ),
                              if (sub.owner.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: colors.surfaceContainerHighest,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      sub.owner,
                                      style: theme.textTheme.labelSmall,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          if (targets.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(left: 36),
                              child: Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: [
                                  for (final target in targets)
                                    ActionChip(
                                      key: ValueKey(
                                        'request-editor-subtask-${sub.id}-open-${target.name}',
                                      ),
                                      avatar: Icon(
                                        specForgeTaskTargetIcon(target),
                                        size: 13,
                                        color: specForgeTaskSpaceColor(
                                          target.space,
                                          colors,
                                        ),
                                      ),
                                      label: Text(
                                        target.shortLabel,
                                        style: const TextStyle(fontSize: 11),
                                      ),
                                      visualDensity: VisualDensity.compact,
                                      onPressed:
                                          widget.onOpenWizardTarget == null
                                          ? null
                                          : () => _openWizardTarget(target),
                                    ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSpecForgeWizardsCard(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final recommended = SpecForgeTaskTarget.recommendedFor(
      type: _type,
      itLayers: _itLayers,
    );
    final hasActiveSpecProject =
        widget.controller?.project != null ||
        (widget.request.links.projectId?.trim().isNotEmpty ?? false);

    return Card(
      key: const ValueKey('request-editor-wizards-card'),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            Row(
              spacing: 6,
              children: [
                Icon(
                  Icons.auto_awesome_rounded,
                  size: 16,
                  color: colors.primary,
                ),
                Expanded(
                  child: Text(
                    _wizardTargets.isEmpty
                        ? 'Wizards & pages SpecForge'
                        : 'Wizards & pages SpecForge (${_wizardTargets.length})',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TextButton.icon(
                  key: const ValueKey('request-editor-wizards-pick-button'),
                  onPressed: _openWizardPickerDialog,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  icon: const Icon(Icons.tune_rounded, size: 15),
                  label: const Text('Choisir'),
                ),
              ],
            ),
            if (_wizardTargets.isNotEmpty) ...[
              Text(
                'Liés au ticket',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 6,
                children: [
                  for (final target in _wizardTargets)
                    _WizardTargetRow(
                      key: ValueKey('request-editor-linked-wizard-${target.name}'),
                      target: target,
                      selected: true,
                      requiresProjectHint:
                          target.requiresProject && !hasActiveSpecProject,
                      onToggle: () => _toggleWizardTarget(target),
                      onOpen: widget.onOpenWizardTarget == null
                          ? null
                          : () => _openWizardTarget(target),
                    ),
                ],
              ),
            ],
            Text(
              'Recommandés pour « ${_type.label} »',
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 6,
              children: [
                for (final target in recommended)
                  if (!_wizardTargets.contains(target))
                    _WizardTargetRow(
                      key: ValueKey(
                        'request-editor-recommended-wizard-${target.name}',
                      ),
                      target: target,
                      selected: false,
                      requiresProjectHint:
                          target.requiresProject && !hasActiveSpecProject,
                      onToggle: () => _toggleWizardTarget(target),
                      onOpen: widget.onOpenWizardTarget == null
                          ? null
                          : () => _openWizardTarget(target),
                    ),
                if (recommended.every(_wizardTargets.contains))
                  Text(
                    'Tous les wizards recommandés pour ce type sont déjà liés.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildTypeContextualFields(BuildContext context) =>
      switch (_type) {
        RunRequestType.incident => <Widget>[
          TextFormField(
            controller: _incidentSeverityCtrl,
            decoration: const InputDecoration(
              labelText: 'Sévérité (SEV1..4)',
              isDense: true,
              border: OutlineInputBorder(),
            ),
          ),
          TextFormField(
            controller: _affectedUsersCtrl,
            decoration: const InputDecoration(
              labelText: 'Utilisateurs / volume impactés',
              isDense: true,
              border: OutlineInputBorder(),
            ),
          ),
          TextFormField(
            controller: _workaroundCtrl,
            decoration: const InputDecoration(
              labelText: 'Contournement immédiat',
              isDense: true,
              border: OutlineInputBorder(),
            ),
          ),
          TextFormField(
            controller: _rootCauseCtrl,
            decoration: const InputDecoration(
              labelText: 'Cause racine',
              isDense: true,
              border: OutlineInputBorder(),
            ),
          ),
        ],
        RunRequestType.defect => <Widget>[
          TextFormField(
            controller: _affectedVersionCtrl,
            decoration: const InputDecoration(
              labelText: 'Version affectée',
              isDense: true,
              border: OutlineInputBorder(),
            ),
          ),
          TextFormField(
            controller: _reproStepsCtrl,
            minLines: 2,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Étapes de reproduction',
              isDense: true,
              border: OutlineInputBorder(),
            ),
          ),
          TextFormField(
            controller: _expectedBehaviorCtrl,
            decoration: const InputDecoration(
              labelText: 'Comportement attendu',
              isDense: true,
              border: OutlineInputBorder(),
            ),
          ),
          TextFormField(
            controller: _actualBehaviorCtrl,
            decoration: const InputDecoration(
              labelText: 'Comportement observé',
              isDense: true,
              border: OutlineInputBorder(),
            ),
          ),
        ],
        RunRequestType.productEnhancement => <Widget>[
          TextFormField(
            controller: _businessValueCtrl,
            decoration: const InputDecoration(
              labelText: 'Valeur métier attendue',
              isDense: true,
              border: OutlineInputBorder(),
            ),
          ),
          TextFormField(
            controller: _targetUsersCtrl,
            decoration: const InputDecoration(
              labelText: 'Utilisateurs cibles',
              isDense: true,
              border: OutlineInputBorder(),
            ),
          ),
          TextFormField(
            controller: _successMetricsCtrl,
            decoration: const InputDecoration(
              labelText: 'Métriques de succès (KPI)',
              isDense: true,
              border: OutlineInputBorder(),
            ),
          ),
        ],
        RunRequestType.technicalEnhancement || RunRequestType.technicalDebt =>
          <Widget>[
            TextFormField(
              controller: _currentPainCtrl,
              decoration: const InputDecoration(
                labelText: 'Irritant / dette actuelle',
                isDense: true,
                border: OutlineInputBorder(),
              ),
            ),
            TextFormField(
              controller: _targetApproachCtrl,
              decoration: const InputDecoration(
                labelText: 'Approche technique cible',
                isDense: true,
                border: OutlineInputBorder(),
              ),
            ),
            TextFormField(
              controller: _effortDaysCtrl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Effort estimé (j/h)',
                isDense: true,
                border: OutlineInputBorder(),
              ),
            ),
          ],
        RunRequestType.architecture => <Widget>[
          TextFormField(
            controller: _archDriversCtrl,
            decoration: const InputDecoration(
              labelText: 'Drivers architecturaux',
              isDense: true,
              border: OutlineInputBorder(),
            ),
          ),
          TextFormField(
            controller: _impactedContractsCtrl,
            decoration: const InputDecoration(
              labelText: 'Contrats API / événements impactés',
              isDense: true,
              border: OutlineInputBorder(),
            ),
          ),
          TextFormField(
            controller: _migrationStrategyCtrl,
            decoration: const InputDecoration(
              labelText: 'Stratégie de migration',
              isDense: true,
              border: OutlineInputBorder(),
            ),
          ),
        ],
        RunRequestType.aiInitiative => <Widget>[
          TextFormField(
            controller: _aiUseCaseCtrl,
            decoration: const InputDecoration(
              labelText: 'Cas d’usage IA',
              isDense: true,
              border: OutlineInputBorder(),
            ),
          ),
          TextFormField(
            controller: _aiPiiCtrl,
            decoration: const InputDecoration(
              labelText: 'Données & confidentialité (PII/RGPD)',
              isDense: true,
              border: OutlineInputBorder(),
            ),
          ),
          TextFormField(
            controller: _aiEvalMetricsCtrl,
            decoration: const InputDecoration(
              labelText: 'Métriques d’évaluation',
              isDense: true,
              border: OutlineInputBorder(),
            ),
          ),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('Validation humaine (Human-in-the-loop)'),
            value: _aiHumanInTheLoop,
            onChanged: (v) => _markDirty(() => _aiHumanInTheLoop = v),
          ),
        ],
      };
}

class _SidebarSectionCard extends StatelessWidget {
  const _SidebarSectionCard({
    required this.title,
    required this.icon,
    required this.children,
  });

  final String title;
  final IconData icon;
  final List<Widget> children;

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
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            Row(
              spacing: 6,
              children: [
                Icon(icon, size: 16, color: colors.primary),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _ImpactLevelSelector extends StatelessWidget {
  const _ImpactLevelSelector({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final RunImpactLevel value;
  final ValueChanged<RunImpactLevel> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelSmall),
        Wrap(
          spacing: 4,
          runSpacing: 4,
          children: [
            for (final level in RunImpactLevel.values)
              ChoiceChip(
                label: Text(level.yamlLabel),
                selected: value == level,
                selectedColor: runImpactLevelColor(
                  level,
                  colors,
                ).withValues(alpha: 0.22),
                visualDensity: VisualDensity.compact,
                onSelected: (_) => onChanged(level),
              ),
          ],
        ),
      ],
    );
  }
}

class _RequestLevelSelector extends StatelessWidget {
  const _RequestLevelSelector({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final RunRequestLevel value;
  final ValueChanged<RunRequestLevel> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelSmall),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            for (final level in RunRequestLevel.values)
              ChoiceChip(
                label: Text(level.label),
                selected: value == level,
                selectedColor: runRequestLevelColor(
                  level,
                  colors,
                ).withValues(alpha: 0.22),
                visualDensity: VisualDensity.compact,
                onSelected: (_) => onChanged(level),
              ),
          ],
        ),
      ],
    );
  }
}

class _MdToolButton extends StatelessWidget {
  const _MdToolButton({
    required this.tooltip,
    required this.onPressed,
    this.icon,
    this.label,
    super.key,
  });

  final String tooltip;
  final VoidCallback onPressed;
  final IconData? icon;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: colors.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(6),
          side: BorderSide(
            color: colors.outlineVariant.withValues(alpha: 0.65),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 30, minHeight: 28),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
              child: Center(
                widthFactor: 1.0,
                heightFactor: 1.0,
                child: icon != null
                    ? Icon(icon, size: 15, color: colors.onSurface)
                    : Text(
                        label ?? '',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WizardTargetRow extends StatelessWidget {
  const _WizardTargetRow({
    required this.target,
    required this.selected,
    required this.requiresProjectHint,
    required this.onToggle,
    this.onOpen,
    super.key,
  });

  final SpecForgeTaskTarget target;
  final bool selected;
  final bool requiresProjectHint;
  final VoidCallback onToggle;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final spaceColor = specForgeTaskSpaceColor(target.space, colors);
    final tooltipMsg = requiresProjectHint
        ? '${target.description}\n(Nécessite un projet Spec ouvert ou lié)'
        : target.description;

    return Tooltip(
      message: tooltipMsg,
      child: Container(
        decoration: BoxDecoration(
          color: selected
              ? spaceColor.withValues(alpha: 0.10)
              : colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected
                ? spaceColor.withValues(alpha: 0.45)
                : colors.outlineVariant.withValues(alpha: 0.75),
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        child: Row(
          spacing: 6,
          children: [
            InkWell(
              key: ValueKey('request-editor-toggle-wizard-${target.name}'),
              borderRadius: BorderRadius.circular(6),
              onTap: onToggle,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Icon(
                  selected
                      ? Icons.check_box_rounded
                      : Icons.add_box_outlined,
                  size: 17,
                  color: selected ? spaceColor : colors.onSurfaceVariant,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: spaceColor.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                target.space.label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: spaceColor,
                  fontWeight: FontWeight.w700,
                  fontSize: 10,
                ),
              ),
            ),
            Icon(
              specForgeTaskTargetIcon(target),
              size: 15,
              color: spaceColor,
            ),
            Expanded(
              child: InkWell(
                onTap: onToggle,
                child: Text(
                  target.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ),
            if (onOpen != null)
              IconButton(
                key: ValueKey('request-editor-open-wizard-${target.name}'),
                tooltip: 'Ouvrir ${target.label}',
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                padding: EdgeInsets.zero,
                icon: Icon(
                  Icons.open_in_new_rounded,
                  size: 16,
                  color: colors.primary,
                ),
                onPressed: onOpen,
              ),
          ],
        ),
      ),
    );
  }
}

class _SpecForgeWizardPickerDialog extends StatefulWidget {
  const _SpecForgeWizardPickerDialog({
    required this.initialSelection,
    required this.recommendedTargets,
    this.onOpenTarget,
  });

  final List<SpecForgeTaskTarget> initialSelection;
  final List<SpecForgeTaskTarget> recommendedTargets;
  final ValueChanged<SpecForgeTaskTarget>? onOpenTarget;

  @override
  State<_SpecForgeWizardPickerDialog> createState() =>
      _SpecForgeWizardPickerDialogState();
}

class _SpecForgeWizardPickerDialogState
    extends State<_SpecForgeWizardPickerDialog> {
  final TextEditingController _searchCtrl = TextEditingController();
  late List<SpecForgeTaskTarget> _selected;
  SpecForgeTaskSpace? _spaceFilter;

  @override
  void initState() {
    super.initState();
    _selected = List<SpecForgeTaskTarget>.from(widget.initialSelection);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _toggle(SpecForgeTaskTarget target) {
    setState(() {
      if (_selected.contains(target)) {
        _selected.remove(target);
      } else {
        _selected.add(target);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final query = _searchCtrl.text.trim().toLowerCase();
    final recommendedSet = widget.recommendedTargets.toSet();

    final filtered = [
      for (final t in SpecForgeTaskTarget.values)
        if ((_spaceFilter == null || t.space == _spaceFilter) &&
            (query.isEmpty ||
                t.label.toLowerCase().contains(query) ||
                t.description.toLowerCase().contains(query) ||
                t.space.label.toLowerCase().contains(query)))
          t,
    ];

    return AlertDialog(
      key: const ValueKey('request-editor-wizards-picker-dialog'),
      title: const Text('Lier des wizards & pages SpecForge'),
      content: SizedBox(
        width: 640,
        height: 500,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            TextField(
              key: const ValueKey('request-editor-wizards-picker-search'),
              controller: _searchCtrl,
              decoration: const InputDecoration(
                isDense: true,
                prefixIcon: Icon(Icons.search_rounded, size: 18),
                hintText: 'Filtrer un wizard ou une page (ex. ADR, UX, TDD, Context Map…)',
                border: OutlineInputBorder(),
              ),
              onChanged: (_) => setState(() {}),
            ),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                ChoiceChip(
                  label: const Text('Tous'),
                  selected: _spaceFilter == null,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => setState(() => _spaceFilter = null),
                ),
                for (final space in SpecForgeTaskSpace.values)
                  ChoiceChip(
                    label: Text(space.label),
                    selected: _spaceFilter == space,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => setState(
                      () => _spaceFilter = _spaceFilter == space ? null : space,
                    ),
                  ),
              ],
            ),
            Expanded(
              child: ListView.separated(
                itemCount: filtered.length,
                separatorBuilder: (_, _) => const SizedBox(height: 6),
                itemBuilder: (context, index) {
                  final target = filtered[index];
                  final isSelected = _selected.contains(target);
                  final isRecommended = recommendedSet.contains(target);
                  final spaceColor = specForgeTaskSpaceColor(
                    target.space,
                    colors,
                  );

                  return Material(
                    color: isSelected
                        ? spaceColor.withValues(alpha: 0.08)
                        : colors.surfaceContainerLow,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                      side: BorderSide(
                        color: isSelected
                            ? spaceColor.withValues(alpha: 0.45)
                            : colors.outlineVariant,
                      ),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => _toggle(target),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        child: Row(
                          spacing: 10,
                          children: [
                            Checkbox(
                              value: isSelected,
                              visualDensity: VisualDensity.compact,
                              onChanged: (_) => _toggle(target),
                            ),
                            Icon(
                              specForgeTaskTargetIcon(target),
                              size: 18,
                              color: spaceColor,
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                spacing: 2,
                                children: [
                                  Row(
                                    spacing: 6,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 1,
                                        ),
                                        decoration: BoxDecoration(
                                          color: spaceColor.withValues(
                                            alpha: 0.14,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            4,
                                          ),
                                        ),
                                        child: Text(
                                          target.space.label,
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                                color: spaceColor,
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                      ),
                                      Expanded(
                                        child: Text(
                                          target.label,
                                          style: theme.textTheme.bodyMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                      ),
                                      if (isRecommended)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 1,
                                          ),
                                          decoration: BoxDecoration(
                                            color: colors.primaryContainer,
                                            borderRadius: BorderRadius.circular(
                                              999,
                                            ),
                                          ),
                                          child: Text(
                                            'Recommandé',
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                                  color:
                                                      colors.onPrimaryContainer,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  Text(
                                    target.description,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (widget.onOpenTarget != null)
                              IconButton(
                                tooltip: 'Ouvrir ${target.label}',
                                icon: Icon(
                                  Icons.open_in_new_rounded,
                                  size: 18,
                                  color: colors.primary,
                                ),
                                onPressed: () => widget.onOpenTarget!(target),
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          key: const ValueKey('request-editor-wizards-picker-confirm'),
          onPressed: () => Navigator.of(context).pop(_selected),
          child: Text('Valider (${_selected.length})'),
        ),
      ],
    );
  }
}

class _UserStoryResyncDialog extends StatefulWidget {
  const _UserStoryResyncDialog({required this.preview});

  final UserStoryResyncPreview preview;

  @override
  State<_UserStoryResyncDialog> createState() => _UserStoryResyncDialogState();
}

class _UserStoryResyncDialogState extends State<_UserStoryResyncDialog> {
  late final Set<String> _selected;

  @override
  void initState() {
    super.initState();
    final p = widget.preview;
    _selected = <String>{
      if (p.descriptionChanged) 'description',
      if (p.acceptanceCriteriaChanged) 'criteria',
      if (p.triageNotesChanged) 'triage',
      if (p.newSubtasksCount > 0) 'subtasks',
    };
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.preview;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return AlertDialog(
      key: const ValueKey('request-editor-resync-dialog'),
      title: Text('Resynchroniser depuis ${p.featureLabel}'),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              if (!p.hasAnyChange)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.green.shade700.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Text(
                    'Ce ticket est déjà aligné avec les artefacts liés de la Feature.',
                  ),
                )
              else
                Text(
                  'Sélectionnez les sections à mettre à jour depuis les artefacts Spec / UX / Gherkin BDD actuellement liés à cette User Story :',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              CheckboxListTile(
                key: const ValueKey('resync-check-description'),
                value: _selected.contains('description'),
                onChanged: (v) => setState(
                  () => v == true
                      ? _selected.add('description')
                      : _selected.remove('description'),
                ),
                title: const Text('Description & périmètre Spec/UX/RG'),
                subtitle: Text(
                  p.descriptionChanged
                      ? 'Contenu mis à jour détecté'
                      : 'Déjà identique',
                ),
              ),
              CheckboxListTile(
                key: const ValueKey('resync-check-criteria'),
                value: _selected.contains('criteria'),
                onChanged: (v) => setState(
                  () => v == true
                      ? _selected.add('criteria')
                      : _selected.remove('criteria'),
                ),
                title: const Text('Critères d’acceptation (Scénarios Gherkin)'),
                subtitle: Text(
                  p.acceptanceCriteriaChanged
                      ? 'Scénarios Gherkin / EXF mis à jour'
                      : 'Déjà identique',
                ),
              ),
              CheckboxListTile(
                key: const ValueKey('resync-check-triage'),
                value: _selected.contains('triage'),
                onChanged: (v) => setState(
                  () => v == true
                      ? _selected.add('triage')
                      : _selected.remove('triage'),
                ),
                title: const Text('Notes de traçabilité Feature'),
                subtitle: Text(
                  p.triageNotesChanged ? 'Notes mises à jour' : 'Déjà identique',
                ),
              ),
              CheckboxListTile(
                key: const ValueKey('resync-check-subtasks'),
                value: _selected.contains('subtasks'),
                onChanged: (v) => setState(
                  () => v == true
                      ? _selected.add('subtasks')
                      : _selected.remove('subtasks'),
                ),
                title: Text(
                  'Ajouter les sous-tâches manquantes (+${p.newSubtasksCount})',
                ),
                subtitle: const Text(
                  'Les sous-tâches existantes sont conservées intactes.',
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton.icon(
          key: const ValueKey('request-editor-resync-confirm-btn'),
          onPressed: _selected.isEmpty
              ? null
              : () => Navigator.of(context).pop(_selected),
          icon: const Icon(Icons.sync_rounded, size: 16),
          label: Text('Appliquer (${_selected.length})'),
        ),
      ],
    );
  }
}
