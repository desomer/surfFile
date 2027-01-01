/// Atelier structuré de l'étape 3 : Cahier d'exigence fonctionnel et non fonctionnel ([SpecificationsEditorView]).
library;

import 'package:material_ui/material_ui.dart';
import 'package:shortid/shortid.dart';

import '../../models/implementation_state.dart';
import '../../models/reverse_spec_moderation.dart';
import '../../models/spec_cahier_des_charges.dart';
import '../../models/spec_forge_page_visibility.dart';
import '../../models/spec_forge_project.dart';
import '../../models/spec_forge_stage.dart';
import '../../models/spec_vision.dart';
import '../../services/project_wizard_moderation_tracker.dart';
import '../../services/spec_forge_controller.dart';
import '../spec_chat_focus.dart';
import '../implementation_state_widgets.dart';
import '../project_wizard_moderation_widgets.dart';
import '../reverse_spec_moderation_badge.dart';
import '../spec_forge_prism_scope.dart';
import 'spec_forge_notions_help_dialog.dart';
import 'specifications_use_cases_tab.dart';

const String _noneFilterSentinel = '__none__';

SpecPersona? _resolvePersona(List<SpecPersona> personas, String ref) {
  final norm = ref.trim().toLowerCase();
  if (norm.isEmpty) return null;
  for (final persona in personas) {
    if (persona.id.trim().toLowerCase() == norm ||
        persona.name.trim().toLowerCase() == norm) {
      return persona;
    }
  }
  return null;
}

bool _matchesActorRef(
  SpecPersona persona,
  String ref,
) {
  final norm = ref.trim().toLowerCase();
  if (norm.isEmpty) return false;
  return persona.id.trim().toLowerCase() == norm ||
      persona.name.trim().toLowerCase() == norm;
}

bool _requirementMatchesActor(
  FunctionalRequirement req,
  String actorRef,
  List<SpecPersona> personas,
) {
  final targetNorm = actorRef.trim().toLowerCase();
  if (targetNorm.isEmpty) return false;
  final targetPersona = _resolvePersona(personas, actorRef);
  for (final ref in req.actorIds) {
    final norm = ref.trim().toLowerCase();
    if (norm == targetNorm) return true;
    if (targetPersona != null && _matchesActorRef(targetPersona, ref)) {
      return true;
    }
  }
  return false;
}

/// Vue structurée à onglets pour éditer exigences MoSCoW, modules, acteurs, capacités fonctionnelles et ENF.
class SpecificationsEditorView extends StatefulWidget {
  /// Crée la vue connectée au [controller].
  const SpecificationsEditorView({required this.controller, super.key});

  /// Contrôleur principal.
  final SpecForgeController controller;

  @override
  State<SpecificationsEditorView> createState() =>
      _SpecificationsEditorViewState();
}

class _SpecificationsEditorViewState extends State<SpecificationsEditorView>
    with TickerProviderStateMixin {
  TabController? _tabController;

  // Filtres de l'onglet Exigences
  RequirementPriority? _reqPriorityFilter;
  String? _reqModuleFilter;
  String? _reqActorFilter;
  bool _onlyPendingModeration = false;

  // Filtres et focus de l'onglet Modules
  String _moduleCoverageFilter = 'all'; // 'all' | 'with_req' | 'without_req'
  String? _moduleActorFilter;
  String? _highlightedModuleId;

  // Filtres et focus de l'onglet Acteurs
  String _actorLinkFilter = 'all'; // 'all' | 'with_req' | 'with_uc' | 'unlinked'
  String? _actorModuleFilter;
  String? _highlightedActorId;

  // Navigation vers Capacités fonctionnelles
  String? _ucActorFilterRequest;
  String? _ucSelectionRequest;
  int _ucNavRevision = 0;

  // Filtres de l'onglet ENF
  NonFunctionalCategory? _nfrCategoryFilter;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final showNfrTab = SpecForgePageVisibilityScope.isNotionVisible(
      context,
      descriptor: SpecForgePageVisibilityCatalog.specWizard,
      notionId: SpecWizardNotions.cdcNfrTab,
    );
    final tabCount = showNfrTab ? 5 : 4;
    if (_tabController == null || _tabController!.length != tabCount) {
      final previous = _tabController;
      final prevIndex = previous?.index ?? 0;
      _tabController = TabController(
        length: tabCount,
        vsync: this,
        initialIndex: prevIndex.clamp(0, tabCount - 1),
      );
      previous?.dispose();
    }
  }

  @override
  void dispose() {
    _tabController?.dispose();
    super.dispose();
  }

  void _jumpToRequirements({String? moduleId, String? actorRef}) {
    setState(() {
      _reqPriorityFilter = null;
      _reqModuleFilter = moduleId;
      _reqActorFilter = actorRef;
    });
    _tabController?.animateTo(0);
  }

  void _jumpToModules({String? actorRef, String? highlightModuleId}) {
    setState(() {
      _moduleCoverageFilter = 'all';
      _moduleActorFilter = actorRef;
      _highlightedModuleId = highlightModuleId;
    });
    _tabController?.animateTo(1);
  }

  void _jumpToActors({String? moduleId, String? highlightActorId}) {
    setState(() {
      _actorLinkFilter = 'all';
      _actorModuleFilter = moduleId;
      _highlightedActorId = highlightActorId;
    });
    _tabController?.animateTo(2);
  }

  void _jumpToUseCases({String? actorRef, String? useCaseId}) {
    setState(() {
      _ucActorFilterRequest = actorRef;
      _ucSelectionRequest = useCaseId;
      _ucNavRevision++;
    });
    _tabController?.animateTo(3);
  }

  @override
  Widget build(BuildContext context) {
    final project = widget.controller.project;
    if (project == null) return const SizedBox.shrink();
    final cdc = project.cahierDesCharges;
    final personas = project.vision.personas;
    final canEdit = SpecForgePrismScope.of(context).canEdit;
    final showNfrTab = SpecForgePageVisibilityScope.isNotionVisible(
      context,
      descriptor: SpecForgePageVisibilityCatalog.specWizard,
      notionId: SpecWizardNotions.cdcNfrTab,
    );
    final tabController = _tabController!;

    return Column(
      key: ValueKey('spec-cdc-tabs-${tabController.length}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
          child: Wrap(
            spacing: 12,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Cahier d’exigence',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const SpecForgeNotionsHelpButton(
                    buttonKey: ValueKey('spec-cdc-help-btn'),
                    stage: SpecForgeStage.specifications,
                  ),
                  if (canEdit) ...[
                    FilledButton.tonalIcon(
                      key: const ValueKey('spec-cdc-add-module-btn'),
                      onPressed: () => _addModuleDialog(context, project),
                      icon: const Icon(Icons.add_rounded, size: 16),
                      label: const Text('Ajouter module'),
                    ),
                    FilledButton.tonalIcon(
                      key: const ValueKey('spec-cdc-add-actor-btn'),
                      onPressed: () => _addActorDialog(context, project),
                      icon: const Icon(Icons.person_add_alt_1_rounded, size: 16),
                      label: const Text('Ajouter acteur'),
                    ),
                    if (showNfrTab)
                      FilledButton.tonalIcon(
                        key: const ValueKey('spec-cdc-add-nfr-btn'),
                        onPressed: () => _addNfrDialog(context, project),
                        icon: const Icon(Icons.add_rounded, size: 16),
                        label: const Text('Ajouter ENF'),
                      ),
                    FilledButton.tonalIcon(
                      key: const ValueKey('spec-cdc-add-req-btn'),
                      onPressed: () => _addRequirementDialog(context, project),
                      icon: const Icon(Icons.add_rounded, size: 16),
                      label: const Text('Ajouter EXF'),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        ProjectModerationBanner(
          bannerKey: const ValueKey('spec-cdc-moderation-banner'),
          controller: widget.controller,
          kinds: ProjectWizardModerationTracker.specificationsKinds,
          onlyPendingFilter: _onlyPendingModeration,
          onToggleOnlyPending: (v) =>
              setState(() => _onlyPendingModeration = v),
        ),
        TabBar(
          controller: tabController,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: [
            Tab(
              key: const ValueKey('spec-cdc-reqs-tab'),
              text: 'Exigences (${cdc.functionalRequirements.length})',
            ),
            Tab(
              key: const ValueKey('spec-cdc-modules-tab'),
              text: 'Modules (${cdc.modules.length})',
            ),
            Tab(
              key: const ValueKey('spec-cdc-actors-tab'),
              text: 'Acteurs (${personas.length})',
            ),
            Tab(
              key: const ValueKey('spec-cdc-uc-tab'),
              text: 'Capacités fonctionnelles (${cdc.useCases.length})',
            ),
            if (showNfrTab)
              Tab(
                key: const ValueKey('spec-cdc-nfr-tab'),
                text:
                    'Non fonctionnel (${cdc.nonFunctionalRequirements.length})',
              ),
          ],
        ),
        Expanded(
          child: TabBarView(
            controller: tabController,
            children: [
              _RequirementsTab(
                project: project,
                controller: widget.controller,
                onlyPendingModeration: _onlyPendingModeration,
                priorityFilter: _reqPriorityFilter,
                moduleFilter: _reqModuleFilter,
                actorFilter: _reqActorFilter,
                onPriorityChanged: (val) =>
                    setState(() => _reqPriorityFilter = val),
                onModuleFilterChanged: (val) =>
                    setState(() => _reqModuleFilter = val),
                onActorFilterChanged: (val) =>
                    setState(() => _reqActorFilter = val),
                onResetFilters: () => setState(() {
                  _reqPriorityFilter = null;
                  _reqModuleFilter = null;
                  _reqActorFilter = null;
                  _onlyPendingModeration = false;
                }),
                onEdit: (req) =>
                    _addRequirementDialog(context, project, existing: req),
                onOpenModule: (modId) =>
                    _jumpToModules(highlightModuleId: modId),
                onOpenActor: (actorId) =>
                    _jumpToActors(highlightActorId: actorId),
              ),
              _ModulesTab(
                project: project,
                controller: widget.controller,
                coverageFilter: _moduleCoverageFilter,
                actorFilter: _moduleActorFilter,
                highlightedModuleId: _highlightedModuleId,
                onCoverageFilterChanged: (val) => setState(() {
                  _moduleCoverageFilter = val;
                  _highlightedModuleId = null;
                }),
                onActorFilterChanged: (val) => setState(() {
                  _moduleActorFilter = val;
                  _highlightedModuleId = null;
                }),
                onResetFilters: () => setState(() {
                  _moduleCoverageFilter = 'all';
                  _moduleActorFilter = null;
                  _highlightedModuleId = null;
                }),
                onEdit: (module) =>
                    _addModuleDialog(context, project, existing: module),
                onOpenModuleRequirements: (modId) =>
                    _jumpToRequirements(moduleId: modId),
                onOpenActor: (actorId) =>
                    _jumpToActors(highlightActorId: actorId),
              ),
              _ActorsTab(
                project: project,
                controller: widget.controller,
                linkFilter: _actorLinkFilter,
                moduleFilter: _actorModuleFilter,
                highlightedActorId: _highlightedActorId,
                onLinkFilterChanged: (val) => setState(() {
                  _actorLinkFilter = val;
                  _highlightedActorId = null;
                }),
                onModuleFilterChanged: (val) => setState(() {
                  _actorModuleFilter = val;
                  _highlightedActorId = null;
                }),
                onResetFilters: () => setState(() {
                  _actorLinkFilter = 'all';
                  _actorModuleFilter = null;
                  _highlightedActorId = null;
                }),
                onEdit: (persona) =>
                    _addActorDialog(context, project, existing: persona),
                onQuickCreateActor: (name) => _addActorDialog(
                  context,
                  project,
                  initialName: name,
                ),
                onOpenActorRequirements: (actorId) =>
                    _jumpToRequirements(actorRef: actorId),
                onOpenActorUseCases: (actorId, useCaseId) => _jumpToUseCases(
                  actorRef: actorId,
                  useCaseId: useCaseId,
                ),
                onOpenModule: (modId) =>
                    _jumpToModules(highlightModuleId: modId),
              ),
              SpecificationsUseCasesTab(
                project: project,
                controller: widget.controller,
                onlyPendingModeration: _onlyPendingModeration,
                actorFilterRequest: _ucActorFilterRequest,
                useCaseSelectionRequest: _ucSelectionRequest,
                navigationRevision: _ucNavRevision,
                onOpenActor: (actorId) =>
                    _jumpToActors(highlightActorId: actorId),
                onOpenRequirement: (actorRef) =>
                    _jumpToRequirements(actorRef: actorRef),
                onOpenModule: (modId) =>
                    _jumpToModules(highlightModuleId: modId),
              ),
              if (showNfrTab)
                _NfrTab(
                  project: project,
                  controller: widget.controller,
                  onlyPendingModeration: _onlyPendingModeration,
                  categoryFilter: _nfrCategoryFilter,
                  onCategoryChanged: (val) =>
                      setState(() => _nfrCategoryFilter = val),
                  onResetFilters: () =>
                      setState(() => _nfrCategoryFilter = null),
                  onEdit: (enf) =>
                      _addNfrDialog(context, project, existing: enf),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _addActorDialog(
    BuildContext context,
    SpecForgeProject project, {
    SpecPersona? existing,
    String initialName = '',
  }) async {
    final saved = await showDialog<SpecPersona>(
      context: context,
      builder: (_) => _ActorFormDialog(
        existing: existing,
        initialName: initialName,
      ),
    );
    if (saved == null) return;

    final list = List<SpecPersona>.from(project.vision.personas);
    final idx = list.indexWhere((p) => p.id == saved.id);
    if (idx >= 0) {
      list[idx] = saved;
    } else {
      list.add(saved);
    }
    await widget.controller.updateProject(
      project.copyWith(
        vision: project.vision.copyWith(personas: list),
      ),
    );
  }

  Future<void> _addModuleDialog(
    BuildContext context,
    SpecForgeProject project, {
    SpecModule? existing,
  }) async {
    final cdc = project.cahierDesCharges;
    final saved = await showDialog<SpecModule>(
      context: context,
      builder: (_) => _ModuleFormDialog(existing: existing),
    );
    if (saved == null) return;

    final list = List<SpecModule>.from(cdc.modules);
    final idx = list.indexWhere((m) => m.id == saved.id);
    if (idx >= 0) {
      list[idx] = saved;
    } else {
      list.add(saved);
    }
    await widget.controller.updateProject(
      project.copyWith(
        cahierDesCharges: cdc.copyWith(modules: list),
      ),
    );
  }

  Future<void> _addNfrDialog(
    BuildContext context,
    SpecForgeProject project, {
    NonFunctionalRequirement? existing,
  }) async {
    final cdc = project.cahierDesCharges;
    final nextCode =
        'ENF-${(cdc.nonFunctionalRequirements.length + 1).toString().padLeft(3, '0')}';
    final saved = await showDialog<NonFunctionalRequirement>(
      context: context,
      builder: (_) => _NfrFormDialog(
        defaultCode: nextCode,
        existing: existing,
      ),
    );
    if (saved == null) return;

    final list = List<NonFunctionalRequirement>.from(
      cdc.nonFunctionalRequirements,
    );
    final idx = list.indexWhere((n) => n.id == saved.id);
    if (idx >= 0) {
      list[idx] = saved;
    } else {
      list.add(saved);
    }
    await widget.controller.updateProject(
      project.copyWith(
        cahierDesCharges: cdc.copyWith(nonFunctionalRequirements: list),
      ),
    );
  }

  Future<void> _addRequirementDialog(
    BuildContext context,
    SpecForgeProject project, {
    FunctionalRequirement? existing,
  }) async {
    final cdc = project.cahierDesCharges;
    final personas = project.vision.personas;
    final nextCode =
        'EXF-${(cdc.functionalRequirements.length + 1).toString().padLeft(3, '0')}';
    final codeCtrl = TextEditingController(text: existing?.code ?? nextCode);
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    final criteriaCtrl = TextEditingController(
      text: existing?.acceptanceCriteria.join('\n') ?? '',
    );
    var priority = existing?.priority ?? RequirementPriority.must;
    var moduleId = existing?.moduleId ?? '';
    final selectedActorIds = <String>{
      for (final ref in existing?.actorIds ?? const <String>[])
        _resolvePersona(personas, ref)?.id ?? ref,
    };

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(
            existing == null
                ? 'Nouvelle exigence fonctionnelle'
                : 'Modifier ${existing.code}',
          ),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      SizedBox(
                        width: 130,
                        child: TextField(
                          controller: codeCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Code',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<RequirementPriority>(
                          initialValue: priority,
                          decoration: const InputDecoration(
                            labelText: 'Priorité MoSCoW',
                            border: OutlineInputBorder(),
                          ),
                          items: [
                            for (final p in RequirementPriority.values)
                              DropdownMenuItem(
                                value: p,
                                child: Text('${p.code} — ${p.label}'),
                              ),
                          ],
                          onChanged: (val) {
                            if (val != null) {
                              setDialogState(() => priority = val);
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (cdc.modules.isNotEmpty) ...[
                    DropdownButtonFormField<String>(
                      initialValue: cdc.modules.any((m) => m.id == moduleId)
                          ? moduleId
                          : '',
                      decoration: const InputDecoration(
                        labelText: 'Module',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem(value: '', child: Text('Aucun')),
                        for (final m in cdc.modules)
                          DropdownMenuItem(value: m.id, child: Text(m.name)),
                      ],
                      onChanged: (val) =>
                          setDialogState(() => moduleId = val ?? ''),
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (personas.isNotEmpty) ...[
                    Text(
                      'Acteurs concernés',
                      style: Theme.of(ctx).textTheme.labelMedium?.copyWith(
                        color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final p in personas)
                          FilterChip(
                            avatar: const Icon(
                              Icons.person_outline_rounded,
                              size: 15,
                            ),
                            label: Text(p.name),
                            selected: selectedActorIds.contains(p.id),
                            visualDensity: VisualDensity.compact,
                            onSelected: (selected) => setDialogState(() {
                              if (selected) {
                                selectedActorIds.add(p.id);
                              } else {
                                selectedActorIds.remove(p.id);
                              }
                            }),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                  ],
                  TextField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Intitulé *',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: descCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Description',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: criteriaCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Critères d’acceptation (un par ligne)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Enregistrer'),
            ),
          ],
        ),
      ),
    );

    if (saved == true && titleCtrl.text.trim().isNotEmpty) {
      final item = FunctionalRequirement(
        id: existing?.id ?? 'req_${shortid.generate()}',
        code: codeCtrl.text.trim().isEmpty ? nextCode : codeCtrl.text.trim(),
        title: titleCtrl.text.trim(),
        description: descCtrl.text.trim(),
        moduleId: moduleId,
        priority: priority,
        actorIds: selectedActorIds.toList(),
        acceptanceCriteria: criteriaCtrl.text
            .split(RegExp(r'[\r\n]+'))
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toList(),
      );
      final list = List<FunctionalRequirement>.from(cdc.functionalRequirements);
      final idx = list.indexWhere((r) => r.id == item.id);
      if (idx >= 0) {
        list[idx] = item;
      } else {
        list.add(item);
      }
      await widget.controller.updateProject(
        project.copyWith(
          cahierDesCharges: cdc.copyWith(functionalRequirements: list),
        ),
      );
    }

    codeCtrl.dispose();
    titleCtrl.dispose();
    descCtrl.dispose();
    criteriaCtrl.dispose();
  }
}

class _FilterBarContainer extends StatelessWidget {
  const _FilterBarContainer({
    required this.children,
    this.trailingCount,
    this.onReset,
    super.key,
  });

  final List<Widget> children;
  final String? trailingCount;
  final VoidCallback? onReset;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow.withValues(alpha: 0.6),
        border: Border(
          bottom: BorderSide(color: colors.outlineVariant),
        ),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          ...children,
          if (onReset != null)
            TextButton.icon(
              onPressed: onReset,
              icon: const Icon(Icons.filter_alt_off_outlined, size: 15),
              label: const Text('Réinitialiser'),
            ),
          if (trailingCount != null)
            Text(
              trailingCount!,
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
        ],
      ),
    );
  }
}

class _DependencyChip extends StatelessWidget {
  const _DependencyChip({
    required this.icon,
    required this.label,
    required this.background,
    required this.foreground,
    this.tooltip,
    this.onTap,
    super.key,
  });

  final IconData icon;
  final String label;
  final Color background;
  final Color foreground;
  final String? tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: foreground),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: foreground,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
    if (onTap != null) {
      chip = Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: chip,
        ),
      );
    }
    if (tooltip != null && tooltip!.isNotEmpty) {
      chip = Tooltip(message: tooltip!, child: chip);
    }
    return chip;
  }
}

class _DependenciesRow extends StatelessWidget {
  const _DependenciesRow({
    required this.chips,
    this.emptyText,
    super.key,
  });

  final List<Widget> chips;
  final String? emptyText;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    if (chips.isEmpty && (emptyText == null || emptyText!.isEmpty)) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            'Dépendances :',
            style: theme.textTheme.labelSmall?.copyWith(
              color: colors.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (chips.isEmpty)
            Text(
              emptyText!,
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
                fontStyle: FontStyle.italic,
              ),
            )
          else
            ...chips,
        ],
      ),
    );
  }
}

class _RequirementsTab extends StatelessWidget {
  const _RequirementsTab({
    required this.project,
    required this.controller,
    required this.priorityFilter,
    required this.moduleFilter,
    required this.actorFilter,
    this.onlyPendingModeration = false,
    required this.onPriorityChanged,
    required this.onModuleFilterChanged,
    required this.onActorFilterChanged,
    required this.onResetFilters,
    required this.onEdit,
    required this.onOpenModule,
    required this.onOpenActor,
  });

  final SpecForgeProject project;
  final SpecForgeController controller;
  final bool onlyPendingModeration;
  final RequirementPriority? priorityFilter;
  final String? moduleFilter;
  final String? actorFilter;
  final ValueChanged<RequirementPriority?> onPriorityChanged;
  final ValueChanged<String?> onModuleFilterChanged;
  final ValueChanged<String?> onActorFilterChanged;
  final VoidCallback onResetFilters;
  final ValueChanged<FunctionalRequirement> onEdit;
  final ValueChanged<String> onOpenModule;
  final ValueChanged<String> onOpenActor;

  @override
  Widget build(BuildContext context) {
    final cdc = project.cahierDesCharges;
    final reqs = cdc.functionalRequirements;
    if (reqs.isEmpty) {
      return const Center(
        child: Text(
          'Aucune exigence fonctionnelle pour le moment.\nDiscutez avec le Business Analyst ou cliquez sur « Ajouter EXF ».',
          textAlign: TextAlign.center,
        ),
      );
    }

    final prism = SpecForgePrismScope.of(context);
    final isLight = prism.infoLevel.isLight;
    final modulesById = <String, SpecModule>{
      for (final m in cdc.modules) m.id: m,
    };
    final personas = project.vision.personas;

    // Collecte les acteurs disponibles pour le filtre (personas + références libres éventuelles).
    final actorOptions = <String, String>{
      for (final p in personas) p.id: p.name,
    };
    for (final req in reqs) {
      for (final ref in req.actorIds) {
        final trimmed = ref.trim();
        if (trimmed.isEmpty) continue;
        if (_resolvePersona(personas, trimmed) == null) {
          actorOptions.putIfAbsent(trimmed, () => trimmed);
        }
      }
    }

    final validModuleFilter =
        moduleFilter == _noneFilterSentinel ||
            (moduleFilter != null && modulesById.containsKey(moduleFilter))
        ? moduleFilter
        : null;
    final validActorFilter =
        actorFilter == _noneFilterSentinel ||
            (actorFilter != null && actorOptions.containsKey(actorFilter))
        ? actorFilter
        : null;

    final moderation = projectPrunedModeration(project);
    final effectiveOnlyPending =
        onlyPendingModeration &&
        moderation.pendingCountForKinds(const {
              ReverseSpecArtifactKind.requirement,
            }) >
            0;
    final filtered = reqs.where((req) {
      if (effectiveOnlyPending &&
          !moderation.hasPendingFor(
            ReverseSpecArtifactKind.requirement,
            req.id,
          )) {
        return false;
      }
      if (!isLight) {
        if (priorityFilter != null && req.priority != priorityFilter) {
          return false;
        }
        if (validModuleFilter != null) {
          if (validModuleFilter == _noneFilterSentinel) {
            if (req.moduleId.trim().isNotEmpty) return false;
          } else if (req.moduleId != validModuleFilter) {
            return false;
          }
        }
        if (validActorFilter != null) {
          if (validActorFilter == _noneFilterSentinel) {
            if (req.actorIds.isNotEmpty) return false;
          } else if (!_requirementMatchesActor(
            req,
            validActorFilter,
            personas,
          )) {
            return false;
          }
        }
      }
      return true;
    }).toList();

    final hasActiveFilters =
        priorityFilter != null ||
        validModuleFilter != null ||
        validActorFilter != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!isLight)
          _FilterBarContainer(
            key: const ValueKey('spec-req-filters-bar'),
            trailingCount: '${filtered.length}/${reqs.length}',
            onReset: hasActiveFilters ? onResetFilters : null,
            children: [
              FilterChip(
                label: const Text('Toutes'),
                selected: priorityFilter == null,
                visualDensity: VisualDensity.compact,
                onSelected: (_) => onPriorityChanged(null),
              ),
              for (final p in RequirementPriority.values)
                FilterChip(
                  label: Text(p.code),
                  selected: priorityFilter == p,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) =>
                      onPriorityChanged(priorityFilter == p ? null : p),
                ),
              if (prism.canEdit && filtered.isNotEmpty)
                ImplementationStateChip(
                  key: const ValueKey('spec-req-bulk-state'),
                  controller: controller,
                  artifactIds: [for (final r in filtered) r.id],
                  state: ImplementationState.toCreate,
                  groupLabel: 'État des ${filtered.length} affichée(s)',
                ),
              if (cdc.modules.isNotEmpty ||
                  reqs.any((r) => r.moduleId.isEmpty))
                DropdownButton<String?>(
                  key: const ValueKey('spec-req-module-filter'),
                  value: validModuleFilter,
                  hint: const Text('Tous les modules'),
                  underline: const SizedBox.shrink(),
                  isDense: true,
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('Tous les modules'),
                    ),
                    const DropdownMenuItem<String?>(
                      value: _noneFilterSentinel,
                      child: Text('Sans module'),
                    ),
                    for (final m in cdc.modules)
                      DropdownMenuItem<String?>(
                        value: m.id,
                        child: Text(m.name),
                      ),
                  ],
                  onChanged: onModuleFilterChanged,
                ),
              if (actorOptions.isNotEmpty)
                DropdownButton<String?>(
                  key: const ValueKey('spec-req-actor-filter'),
                  value: validActorFilter,
                  hint: const Text('Tous les acteurs'),
                  underline: const SizedBox.shrink(),
                  isDense: true,
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('Tous les acteurs'),
                    ),
                    const DropdownMenuItem<String?>(
                      value: _noneFilterSentinel,
                      child: Text('Sans acteur'),
                    ),
                    for (final entry in actorOptions.entries)
                      DropdownMenuItem<String?>(
                        value: entry.key,
                        child: Text(entry.value),
                      ),
                  ],
                  onChanged: onActorFilterChanged,
                ),
            ],
          ),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'Aucune exigence ne correspond aux filtres sélectionnés.',
                      ),
                      const SizedBox(height: 8),
                      TextButton.icon(
                        onPressed: onResetFilters,
                        icon: const Icon(Icons.filter_alt_off_outlined),
                        label: const Text('Réinitialiser les filtres'),
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final req = filtered[index];
                    return PrismCardExpertScope(
                      toggleKey: ValueKey('prism-card-expert-req-${req.id}'),
                      builder: (cardCtx, expertToggle, isLocalExpert) {
                        final cardPrism = SpecForgePrismScope.of(cardCtx);
                        final cardIsLight = cardPrism.infoLevel.isLight;
                        final cardIsExpert = cardPrism.infoLevel.isExpert;
                        final cardShowCriteria =
                            !cardIsLight &&
                            SpecForgePageVisibilityScope.isNotionVisible(
                              cardCtx,
                              descriptor:
                                  SpecForgePageVisibilityCatalog.specWizard,
                              notionId: SpecWizardNotions.cdcAcceptanceCriteria,
                            );
                        final colors = Theme.of(cardCtx).colorScheme;
                        final module = req.moduleId.isNotEmpty
                            ? modulesById[req.moduleId]
                            : null;
                        final depChips = <Widget>[];
                        if (!cardIsLight) {
                          if (module != null) {
                            depChips.add(
                              _DependencyChip(
                                key: ValueKey(
                                  'spec-req-dep-module-${req.id}-${module.id}',
                                ),
                                icon: Icons.widgets_outlined,
                                label: module.name,
                                background: colors.primaryContainer.withValues(
                                  alpha: 0.7,
                                ),
                                foreground: colors.onPrimaryContainer,
                                tooltip:
                                    'Ouvrir le module « ${module.name} » dans l’onglet Modules',
                                onTap: () => onOpenModule(module.id),
                              ),
                            );
                          } else if (req.moduleId.isNotEmpty) {
                            depChips.add(
                              _DependencyChip(
                                icon: Icons.warning_amber_rounded,
                                label: 'Module introuvable (${req.moduleId})',
                                background: colors.errorContainer,
                                foreground: colors.onErrorContainer,
                              ),
                            );
                          }
                          for (final ref in req.actorIds) {
                            final persona = _resolvePersona(personas, ref);
                            if (persona != null) {
                              depChips.add(
                                _DependencyChip(
                                  key: ValueKey(
                                    'spec-req-dep-actor-${req.id}-${persona.id}',
                                  ),
                                  icon: Icons.person_outline_rounded,
                                  label: persona.name,
                                  background: colors.secondaryContainer,
                                  foreground: colors.onSecondaryContainer,
                                  tooltip:
                                      'Ouvrir « ${persona.name} » dans l’onglet Acteurs',
                                  onTap: () => onOpenActor(persona.id),
                                ),
                              );
                            } else if (ref.trim().isNotEmpty) {
                              depChips.add(
                                _DependencyChip(
                                  icon: Icons.person_off_outlined,
                                  label: '$ref (hors référentiel)',
                                  background: colors.errorContainer,
                                  foreground: colors.onErrorContainer,
                                ),
                              );
                            }
                          }
                        }

                        final modEntry = moderation.entryFor(
                          ReverseSpecArtifactKind.requirement,
                          req.id,
                        );
                        final modStyle = moderationCardDecoration(
                          modEntry,
                          colors,
                        );
                        return Card(
                          elevation: 0,
                          margin: const EdgeInsets.only(bottom: 10),
                          color: modStyle.cardBg,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(
                              color:
                                  modStyle.cardBorder ??
                                  (isLocalExpert
                                      ? colors.primary.withValues(alpha: 0.65)
                                      : colors.outlineVariant),
                              width: modStyle.cardBorder != null
                                  ? modStyle.borderWidth
                                  : 1.0,
                            ),
                          ),
                          child: ListTile(
                            title: Row(
                              children: [
                                Chip(
                                  label: Text(
                                    '${req.code} · ${req.priority.code}',
                                  ),
                                  visualDensity: VisualDensity.compact,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Wrap(
                                    spacing: 8,
                                    runSpacing: 4,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      SpecChatFocusToggle(itemId: req.id),
                                      Text(
                                        req.title,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      ProjectModerationBadge(
                                        controller: controller,
                                        kind:
                                            ReverseSpecArtifactKind.requirement,
                                        artifactId: req.id,
                                        registry: moderation,
                                      ),
                                      ImplementationStateChip(
                                        key: ValueKey('spec-state-${req.id}'),
                                        controller: controller,
                                        artifactIds: [req.id],
                                        state: project.implementationStateOf(req.id),
                                        enabled: cardPrism.canEdit,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (req.description.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    req.description,
                                    maxLines: cardIsLight ? 2 : null,
                                    overflow: cardIsLight
                                        ? TextOverflow.ellipsis
                                        : null,
                                  ),
                                ],
                                if (req.acceptanceCriteria.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  if (!cardShowCriteria)
                                    Text(
                                      '${req.acceptanceCriteria.length} critère(s) d’acceptation',
                                      style: Theme.of(cardCtx)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            color: colors.onSurfaceVariant,
                                          ),
                                    )
                                  else
                                    for (final c in req.acceptanceCriteria)
                                      Text('✓ $c'),
                                ],
                                if (!cardIsLight)
                                  _DependenciesRow(
                                    key: ValueKey('spec-req-deps-${req.id}'),
                                    chips: depChips,
                                    emptyText:
                                        'Aucun module ni acteur rattaché',
                                  ),
                                if (cardIsExpert) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    'id=${req.id}'
                                    '${req.moduleId.isNotEmpty ? ' · module=${req.moduleId}' : ''}'
                                    ' · acteurs=${req.actorIds.length}',
                                    key: ValueKey(
                                      'spec-req-expert-meta-${req.id}',
                                    ),
                                    style: Theme.of(cardCtx)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(
                                          fontFamily: 'monospace',
                                          fontSize: 10.5,
                                          color: colors.onSurfaceVariant,
                                        ),
                                  ),
                                ],
                              ],
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                expertToggle,
                                if (cardPrism.canEdit) ...[
                                  IconButton(
                                    icon: const Icon(
                                      Icons.edit_outlined,
                                      size: 18,
                                    ),
                                    onPressed: () => onEdit(req),
                                  ),
                                  IconButton(
                                    icon: const Icon(
                                      Icons.delete_outline_rounded,
                                      size: 18,
                                    ),
                                    onPressed: () {
                                      final next = reqs
                                          .where((r) => r.id != req.id)
                                          .toList();
                                      controller.updateProject(
                                        project.copyWith(
                                          cahierDesCharges: project
                                              .cahierDesCharges
                                              .copyWith(
                                                functionalRequirements: next,
                                              ),
                                        ),
                                      );
                                    },
                                  ),
                                ],
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _ModulesTab extends StatelessWidget {
  const _ModulesTab({
    required this.project,
    required this.controller,
    required this.coverageFilter,
    required this.actorFilter,
    required this.highlightedModuleId,
    required this.onCoverageFilterChanged,
    required this.onActorFilterChanged,
    required this.onResetFilters,
    required this.onEdit,
    required this.onOpenModuleRequirements,
    required this.onOpenActor,
  });

  final SpecForgeProject project;
  final SpecForgeController controller;
  final String coverageFilter;
  final String? actorFilter;
  final String? highlightedModuleId;
  final ValueChanged<String> onCoverageFilterChanged;
  final ValueChanged<String?> onActorFilterChanged;
  final VoidCallback onResetFilters;
  final ValueChanged<SpecModule> onEdit;
  final ValueChanged<String> onOpenModuleRequirements;
  final ValueChanged<String> onOpenActor;

  @override
  Widget build(BuildContext context) {
    final cdc = project.cahierDesCharges;
    final modules = cdc.modules;
    if (modules.isEmpty) {
      return const Center(
        child: Text(
          'Aucun module défini pour le moment.\nDiscutez avec le Business Analyst ou cliquez sur « Ajouter module ».',
          textAlign: TextAlign.center,
        ),
      );
    }

    final prism = SpecForgePrismScope.of(context);
    final isLight = prism.infoLevel.isLight;
    final personas = project.vision.personas;

    // Collecte les acteurs présents sur les exigences rattachées aux modules.
    final actorOptions = <String, String>{};
    for (final req in cdc.functionalRequirements) {
      if (req.moduleId.trim().isEmpty) continue;
      for (final ref in req.actorIds) {
        final persona = _resolvePersona(personas, ref);
        if (persona != null) {
          actorOptions[persona.id] = persona.name;
        } else if (ref.trim().isNotEmpty) {
          actorOptions.putIfAbsent(ref.trim(), () => ref.trim());
        }
      }
    }
    final validActorFilter =
        actorFilter != null && actorOptions.containsKey(actorFilter)
        ? actorFilter
        : null;

    final filtered = isLight
        ? modules
        : modules.where((m) {
            final modReqs = cdc.functionalRequirements
                .where((r) => r.moduleId == m.id)
                .toList();
            if (coverageFilter == 'with_req' && modReqs.isEmpty) {
              return false;
            }
            if (coverageFilter == 'without_req' && modReqs.isNotEmpty) {
              return false;
            }
            if (validActorFilter != null &&
                !modReqs.any(
                  (r) => _requirementMatchesActor(r, validActorFilter, personas),
                )) {
              return false;
            }
            return true;
          }).toList();

    final hasActiveFilters =
        coverageFilter != 'all' || validActorFilter != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!isLight)
          _FilterBarContainer(
            key: const ValueKey('spec-module-filters-bar'),
            trailingCount: '${filtered.length}/${modules.length}',
            onReset: hasActiveFilters ? onResetFilters : null,
            children: [
              FilterChip(
                label: const Text('Tous'),
                selected: coverageFilter == 'all',
                visualDensity: VisualDensity.compact,
                onSelected: (_) => onCoverageFilterChanged('all'),
              ),
              FilterChip(
                label: const Text('Avec EXF'),
                selected: coverageFilter == 'with_req',
                visualDensity: VisualDensity.compact,
                onSelected: (_) => onCoverageFilterChanged(
                  coverageFilter == 'with_req' ? 'all' : 'with_req',
                ),
              ),
              FilterChip(
                label: const Text('Sans EXF'),
                selected: coverageFilter == 'without_req',
                visualDensity: VisualDensity.compact,
                onSelected: (_) => onCoverageFilterChanged(
                  coverageFilter == 'without_req' ? 'all' : 'without_req',
                ),
              ),
              if (actorOptions.isNotEmpty)
                DropdownButton<String?>(
                  key: const ValueKey('spec-module-actor-filter'),
                  value: validActorFilter,
                  hint: const Text('Tous les acteurs'),
                  underline: const SizedBox.shrink(),
                  isDense: true,
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('Tous les acteurs'),
                    ),
                    for (final entry in actorOptions.entries)
                      DropdownMenuItem<String?>(
                        value: entry.key,
                        child: Text(entry.value),
                      ),
                  ],
                  onChanged: onActorFilterChanged,
                ),
            ],
          ),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'Aucun module ne correspond aux filtres sélectionnés.',
                      ),
                      const SizedBox(height: 8),
                      TextButton.icon(
                        onPressed: onResetFilters,
                        icon: const Icon(Icons.filter_alt_off_outlined),
                        label: const Text('Réinitialiser les filtres'),
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final m = filtered[index];
                    return PrismCardExpertScope(
                      toggleKey: ValueKey('prism-card-expert-module-${m.id}'),
                      builder: (cardCtx, expertToggle, isLocalExpert) {
                        final cardPrism = SpecForgePrismScope.of(cardCtx);
                        final cardIsLight = cardPrism.infoLevel.isLight;
                        final colors = Theme.of(cardCtx).colorScheme;
                        final linkedReqs = cdc.functionalRequirements
                            .where((r) => r.moduleId == m.id)
                            .toList();

                        // Acteurs impliqués via les EXF de ce module
                        final linkedPersonas = <String, SpecPersona>{};
                        final unknownActors = <String>{};
                        for (final req in linkedReqs) {
                          for (final ref in req.actorIds) {
                            final persona = _resolvePersona(personas, ref);
                            if (persona != null) {
                              linkedPersonas[persona.id] = persona;
                            } else if (ref.trim().isNotEmpty) {
                              unknownActors.add(ref.trim());
                            }
                          }
                        }

                        final depChips = <Widget>[];
                        if (!cardIsLight) {
                          for (final req in linkedReqs.take(5)) {
                            depChips.add(
                              _DependencyChip(
                                key: ValueKey(
                                  'spec-module-dep-req-${m.id}-${req.id}',
                                ),
                                icon: Icons.checklist_rtl_rounded,
                                label: req.code,
                                background: colors.tertiaryContainer.withValues(
                                  alpha: 0.7,
                                ),
                                foreground: colors.onTertiaryContainer,
                                tooltip:
                                    'Filtrer les exigences du module « ${m.name} »',
                                onTap: () => onOpenModuleRequirements(m.id),
                              ),
                            );
                          }
                          if (linkedReqs.length > 5) {
                            depChips.add(
                              _DependencyChip(
                                icon: Icons.more_horiz_rounded,
                                label: '+${linkedReqs.length - 5} EXF',
                                background: colors.surfaceContainerHighest,
                                foreground: colors.onSurfaceVariant,
                                tooltip:
                                    'Voir toutes les exigences de « ${m.name} »',
                                onTap: () => onOpenModuleRequirements(m.id),
                              ),
                            );
                          }
                          for (final persona in linkedPersonas.values) {
                            depChips.add(
                              _DependencyChip(
                                key: ValueKey(
                                  'spec-module-dep-actor-${m.id}-${persona.id}',
                                ),
                                icon: Icons.person_outline_rounded,
                                label: persona.name,
                                background: colors.secondaryContainer,
                                foreground: colors.onSecondaryContainer,
                                tooltip:
                                    'Ouvrir « ${persona.name} » dans l’onglet Acteurs',
                                onTap: () => onOpenActor(persona.id),
                              ),
                            );
                          }
                          for (final rawActor in unknownActors) {
                            depChips.add(
                              _DependencyChip(
                                icon: Icons.person_off_outlined,
                                label: '$rawActor (hors référentiel)',
                                background: colors.errorContainer,
                                foreground: colors.onErrorContainer,
                              ),
                            );
                          }
                        }

                        final isHighlighted = highlightedModuleId == m.id;
                        return Card(
                          key: ValueKey('spec-module-card-${m.id}'),
                          elevation: 0,
                          margin: const EdgeInsets.only(bottom: 10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(
                              color: isLocalExpert || isHighlighted
                                  ? colors.primary.withValues(alpha: 0.75)
                                  : colors.outlineVariant,
                              width: isHighlighted ? 1.6 : 1,
                            ),
                          ),
                          child: ListTile(
                            leading: const Icon(Icons.widgets_outlined),
                            title: Text(
                              m.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (m.description.isNotEmpty)
                                  Text(m.description),
                                if (!cardIsLight)
                                  _DependenciesRow(
                                    key: ValueKey('spec-module-deps-${m.id}'),
                                    chips: depChips,
                                    emptyText: 'Aucune exigence rattachée',
                                  ),
                                if (cardPrism.infoLevel.isExpert)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(
                                      'id=${m.id} · ${linkedReqs.length} EXF rattachée(s)',
                                      key: ValueKey(
                                        'spec-module-expert-meta-${m.id}',
                                      ),
                                      style: Theme.of(cardCtx)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            fontFamily: 'monospace',
                                            fontSize: 10.5,
                                            color: colors.onSurfaceVariant,
                                          ),
                                    ),
                                  ),
                              ],
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                expertToggle,
                                if (cardPrism.canEdit) ...[
                                  IconButton(
                                    icon: const Icon(
                                      Icons.edit_outlined,
                                      size: 18,
                                    ),
                                    onPressed: () => onEdit(m),
                                  ),
                                  IconButton(
                                    icon: const Icon(
                                      Icons.delete_outline_rounded,
                                      size: 18,
                                    ),
                                    onPressed: () {
                                      final next = modules
                                          .where((x) => x.id != m.id)
                                          .toList();
                                      controller.updateProject(
                                        project.copyWith(
                                          cahierDesCharges: project
                                              .cahierDesCharges
                                              .copyWith(modules: next),
                                        ),
                                      );
                                    },
                                  ),
                                ],
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _ActorsTab extends StatelessWidget {
  const _ActorsTab({
    required this.project,
    required this.controller,
    required this.linkFilter,
    required this.moduleFilter,
    required this.highlightedActorId,
    required this.onLinkFilterChanged,
    required this.onModuleFilterChanged,
    required this.onResetFilters,
    required this.onEdit,
    required this.onQuickCreateActor,
    required this.onOpenActorRequirements,
    required this.onOpenActorUseCases,
    required this.onOpenModule,
  });

  final SpecForgeProject project;
  final SpecForgeController controller;
  final String linkFilter; // 'all' | 'with_req' | 'with_uc' | 'unlinked'
  final String? moduleFilter;
  final String? highlightedActorId;
  final ValueChanged<String> onLinkFilterChanged;
  final ValueChanged<String?> onModuleFilterChanged;
  final VoidCallback onResetFilters;
  final ValueChanged<SpecPersona> onEdit;
  final ValueChanged<String> onQuickCreateActor;
  final ValueChanged<String> onOpenActorRequirements;
  final void Function(String actorId, String useCaseId) onOpenActorUseCases;
  final ValueChanged<String> onOpenModule;

  @override
  Widget build(BuildContext context) {
    final personas = project.vision.personas;
    final cdc = project.cahierDesCharges;
    final prism = SpecForgePrismScope.of(context);
    final isLight = prism.infoLevel.isLight;
    final canEdit = prism.canEdit;
    final modulesById = <String, SpecModule>{
      for (final m in cdc.modules) m.id: m,
    };

    // Détecte les noms/identifiants d'acteurs cités dans EXF/UC mais absents du référentiel.
    final uncataloguedRefs = <String>{};
    for (final req in cdc.functionalRequirements) {
      for (final ref in req.actorIds) {
        final trimmed = ref.trim();
        if (trimmed.isNotEmpty && _resolvePersona(personas, trimmed) == null) {
          uncataloguedRefs.add(trimmed);
        }
      }
    }
    for (final uc in cdc.useCases) {
      final trimmed = uc.actorId.trim();
      if (trimmed.isNotEmpty && _resolvePersona(personas, trimmed) == null) {
        uncataloguedRefs.add(trimmed);
      }
    }

    if (personas.isEmpty && uncataloguedRefs.isEmpty) {
      return const Center(
        child: Text(
          'Aucun acteur défini pour le moment.\nComplétez le Cadrage ou cliquez sur « Ajouter acteur ».',
          textAlign: TextAlign.center,
        ),
      );
    }

    final validModuleFilter =
        moduleFilter != null && modulesById.containsKey(moduleFilter)
        ? moduleFilter
        : null;

    List<FunctionalRequirement> reqsFor(SpecPersona p) => [
      for (final req in cdc.functionalRequirements)
        if (_requirementMatchesActor(req, p.id, personas)) req,
    ];

    List<UseCaseSpec> useCasesFor(SpecPersona p) => [
      for (final uc in cdc.useCases)
        if (_matchesActorRef(p, uc.actorId)) uc,
    ];

    final filtered = isLight
        ? personas
        : personas.where((p) {
            final pReqs = reqsFor(p);
            final pUcs = useCasesFor(p);
            if (linkFilter == 'with_req' && pReqs.isEmpty) return false;
            if (linkFilter == 'with_uc' && pUcs.isEmpty) return false;
            if (linkFilter == 'unlinked' &&
                (pReqs.isNotEmpty || pUcs.isNotEmpty)) {
              return false;
            }
            if (validModuleFilter != null &&
                !pReqs.any((r) => r.moduleId == validModuleFilter)) {
              return false;
            }
            return true;
          }).toList();

    final hasActiveFilters = linkFilter != 'all' || validModuleFilter != null;

    return Column(
      key: const ValueKey('spec-actors-tab'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!isLight && personas.isNotEmpty)
          _FilterBarContainer(
            key: const ValueKey('spec-actor-filters-bar'),
            trailingCount: '${filtered.length}/${personas.length}',
            onReset: hasActiveFilters ? onResetFilters : null,
            children: [
              FilterChip(
                label: const Text('Tous'),
                selected: linkFilter == 'all',
                visualDensity: VisualDensity.compact,
                onSelected: (_) => onLinkFilterChanged('all'),
              ),
              FilterChip(
                label: const Text('Avec EXF'),
                selected: linkFilter == 'with_req',
                visualDensity: VisualDensity.compact,
                onSelected: (_) => onLinkFilterChanged(
                  linkFilter == 'with_req' ? 'all' : 'with_req',
                ),
              ),
              FilterChip(
                label: const Text('Avec capacités'),
                selected: linkFilter == 'with_uc',
                visualDensity: VisualDensity.compact,
                onSelected: (_) => onLinkFilterChanged(
                  linkFilter == 'with_uc' ? 'all' : 'with_uc',
                ),
              ),
              FilterChip(
                label: const Text('Non rattachés'),
                selected: linkFilter == 'unlinked',
                visualDensity: VisualDensity.compact,
                onSelected: (_) => onLinkFilterChanged(
                  linkFilter == 'unlinked' ? 'all' : 'unlinked',
                ),
              ),
              if (cdc.modules.isNotEmpty)
                DropdownButton<String?>(
                  key: const ValueKey('spec-actor-module-filter'),
                  value: validModuleFilter,
                  hint: const Text('Tous les modules'),
                  underline: const SizedBox.shrink(),
                  isDense: true,
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('Tous les modules'),
                    ),
                    for (final m in cdc.modules)
                      DropdownMenuItem<String?>(
                        value: m.id,
                        child: Text(m.name),
                      ),
                  ],
                  onChanged: onModuleFilterChanged,
                ),
            ],
          ),
        Expanded(
          child: filtered.isEmpty && personas.isNotEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'Aucun acteur ne correspond aux filtres sélectionnés.',
                      ),
                      const SizedBox(height: 8),
                      TextButton.icon(
                        onPressed: onResetFilters,
                        icon: const Icon(Icons.filter_alt_off_outlined),
                        label: const Text('Réinitialiser les filtres'),
                      ),
                    ],
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    for (final persona in filtered)
                      PrismCardExpertScope(
                        toggleKey: ValueKey(
                          'prism-card-expert-actor-${persona.id}',
                        ),
                        builder: (cardCtx, expertToggle, isLocalExpert) {
                          final cardPrism = SpecForgePrismScope.of(cardCtx);
                          final cardIsLight = cardPrism.infoLevel.isLight;
                          final cardIsExpert = cardPrism.infoLevel.isExpert;
                          final colors = Theme.of(cardCtx).colorScheme;
                          final theme = Theme.of(cardCtx);

                          final linkedReqs = reqsFor(persona);
                          final linkedUcs = useCasesFor(persona);
                          final linkedMods = <SpecModule>[
                            for (final modId in {
                              for (final r in linkedReqs)
                                if (r.moduleId.isNotEmpty) r.moduleId,
                            })
                              if (modulesById[modId] != null)
                                modulesById[modId]!,
                          ];

                          final depChips = <Widget>[];
                          if (!cardIsLight) {
                            for (final mod in linkedMods) {
                              depChips.add(
                                _DependencyChip(
                                  key: ValueKey(
                                    'spec-actor-dep-module-${persona.id}-${mod.id}',
                                  ),
                                  icon: Icons.widgets_outlined,
                                  label: mod.name,
                                  background: colors.primaryContainer
                                      .withValues(alpha: 0.7),
                                  foreground: colors.onPrimaryContainer,
                                  tooltip:
                                      'Ouvrir le module « ${mod.name} » dans l’onglet Modules',
                                  onTap: () => onOpenModule(mod.id),
                                ),
                              );
                            }
                            for (final req in linkedReqs.take(5)) {
                              depChips.add(
                                _DependencyChip(
                                  key: ValueKey(
                                    'spec-actor-dep-req-${persona.id}-${req.id}',
                                  ),
                                  icon: Icons.checklist_rtl_rounded,
                                  label: req.code,
                                  background: colors.tertiaryContainer
                                      .withValues(alpha: 0.7),
                                  foreground: colors.onTertiaryContainer,
                                  tooltip:
                                      'Filtrer les exigences de « ${persona.name} »',
                                  onTap: () =>
                                      onOpenActorRequirements(persona.id),
                                ),
                              );
                            }
                            if (linkedReqs.length > 5) {
                              depChips.add(
                                _DependencyChip(
                                  icon: Icons.more_horiz_rounded,
                                  label: '+${linkedReqs.length - 5} EXF',
                                  background: colors.surfaceContainerHighest,
                                  foreground: colors.onSurfaceVariant,
                                  tooltip:
                                      'Voir toutes les exigences de « ${persona.name} »',
                                  onTap: () =>
                                      onOpenActorRequirements(persona.id),
                                ),
                              );
                            }
                            for (final uc in linkedUcs.take(5)) {
                              final ucNum = cdc.useCases.indexOf(uc) + 1;
                              final ucCode =
                                  'UC-${ucNum.toString().padLeft(2, '0')}';
                              depChips.add(
                                _DependencyChip(
                                  key: ValueKey(
                                    'spec-actor-dep-uc-${persona.id}-${uc.id}',
                                  ),
                                  icon: Icons.auto_stories_rounded,
                                  label: '$ucCode · ${uc.title}',
                                  background: colors.secondaryContainer,
                                  foreground: colors.onSecondaryContainer,
                                  tooltip:
                                      'Ouvrir la capacité « ${uc.title} »',
                                  onTap: () =>
                                      onOpenActorUseCases(persona.id, uc.id),
                                ),
                              );
                            }
                            if (linkedUcs.length > 5) {
                              depChips.add(
                                _DependencyChip(
                                  icon: Icons.more_horiz_rounded,
                                  label: '+${linkedUcs.length - 5} capacité(s)',
                                  background: colors.surfaceContainerHighest,
                                  foreground: colors.onSurfaceVariant,
                                  onTap: () => onOpenActorUseCases(
                                    persona.id,
                                    linkedUcs.first.id,
                                  ),
                                ),
                              );
                            }
                          }

                          final isHighlighted = highlightedActorId == persona.id;
                          return Card(
                            key: ValueKey('spec-actor-card-${persona.id}'),
                            elevation: 0,
                            margin: const EdgeInsets.only(bottom: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(
                                color: isLocalExpert || isHighlighted
                                    ? colors.primary.withValues(alpha: 0.75)
                                    : colors.outlineVariant,
                                width: isHighlighted ? 1.6 : 1,
                              ),
                            ),
                            child: ListTile(
                              leading: const Icon(Icons.person_outline_rounded),
                              title: Text(
                                persona.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (persona.role.isNotEmpty)
                                    Text(persona.role),
                                  if (!cardIsLight &&
                                      persona.goals.isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      'Objectifs : ${persona.goals.join(' · ')}',
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ],
                                  if (!cardIsLight &&
                                      persona.painPoints.isNotEmpty)
                                    Text(
                                      'Irritants : ${persona.painPoints.join(' · ')}',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: colors.onSurfaceVariant,
                                          ),
                                    ),
                                  if (!cardIsLight)
                                    _DependenciesRow(
                                      key: ValueKey(
                                        'spec-actor-deps-${persona.id}',
                                      ),
                                      chips: depChips,
                                      emptyText:
                                          'Aucune exigence ni capacité rattachée',
                                    ),
                                  if (cardIsExpert)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: Text(
                                        'id=${persona.id} · ${linkedReqs.length} EXF · ${linkedUcs.length} capacité(s) · ${linkedMods.length} module(s)',
                                        key: ValueKey(
                                          'spec-actor-expert-meta-${persona.id}',
                                        ),
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              fontFamily: 'monospace',
                                              fontSize: 10.5,
                                              color: colors.onSurfaceVariant,
                                            ),
                                      ),
                                    ),
                                ],
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  expertToggle,
                                  if (cardPrism.canEdit) ...[
                                    IconButton(
                                      icon: const Icon(
                                        Icons.edit_outlined,
                                        size: 18,
                                      ),
                                      onPressed: () => onEdit(persona),
                                    ),
                                    IconButton(
                                      icon: const Icon(
                                        Icons.delete_outline_rounded,
                                        size: 18,
                                      ),
                                      onPressed: () {
                                        final next = personas
                                            .where((x) => x.id != persona.id)
                                            .toList();
                                        controller.updateProject(
                                          project.copyWith(
                                            vision: project.vision.copyWith(
                                              personas: next,
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    if (!isLight && uncataloguedRefs.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Card(
                        key: const ValueKey('spec-actors-uncatalogued-banner'),
                        elevation: 0,
                        color: Theme.of(context).colorScheme.surfaceContainerLow,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(
                            color: Theme.of(context).colorScheme.outlineVariant,
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              const Icon(Icons.info_outline_rounded, size: 18),
                              const Text(
                                'Acteur(s) cité(s) hors référentiel :',
                                style: TextStyle(fontWeight: FontWeight.w600),
                              ),
                              for (final raw in uncataloguedRefs)
                                InputChip(
                                  avatar: const Icon(
                                    Icons.person_add_alt_1_rounded,
                                    size: 15,
                                  ),
                                  label: Text(raw),
                                  onPressed: canEdit
                                      ? () => onQuickCreateActor(raw)
                                      : null,
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}

class _NfrTab extends StatelessWidget {
  const _NfrTab({
    required this.project,
    required this.controller,
    required this.categoryFilter,
    this.onlyPendingModeration = false,
    required this.onCategoryChanged,
    required this.onResetFilters,
    required this.onEdit,
  });

  final SpecForgeProject project;
  final SpecForgeController controller;
  final bool onlyPendingModeration;
  final NonFunctionalCategory? categoryFilter;
  final ValueChanged<NonFunctionalCategory?> onCategoryChanged;
  final VoidCallback onResetFilters;
  final ValueChanged<NonFunctionalRequirement> onEdit;

  @override
  Widget build(BuildContext context) {
    final nfrs = project.cahierDesCharges.nonFunctionalRequirements;
    if (nfrs.isEmpty) {
      return const Center(
        child: Text(
          'Aucune exigence non fonctionnelle définie pour le moment.\nDiscutez avec le Business Analyst ou cliquez sur « Ajouter ENF ».',
          textAlign: TextAlign.center,
        ),
      );
    }

    final prism = SpecForgePrismScope.of(context);
    final isLight = prism.infoLevel.isLight;
    final moderation = projectPrunedModeration(project);
    final effectiveOnlyPending =
        onlyPendingModeration &&
        moderation.pendingCountForKinds(const {ReverseSpecArtifactKind.nfr}) >
            0;
    final filtered = nfrs.where((e) {
      if (effectiveOnlyPending &&
          !moderation.hasPendingFor(ReverseSpecArtifactKind.nfr, e.id)) {
        return false;
      }
      if (!isLight && categoryFilter != null && e.category != categoryFilter) {
        return false;
      }
      return true;
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!isLight)
          _FilterBarContainer(
            key: const ValueKey('spec-nfr-filters-bar'),
            trailingCount: '${filtered.length}/${nfrs.length}',
            onReset: categoryFilter != null ? onResetFilters : null,
            children: [
              FilterChip(
                label: const Text('Toutes'),
                selected: categoryFilter == null,
                visualDensity: VisualDensity.compact,
                onSelected: (_) => onCategoryChanged(null),
              ),
              for (final cat in NonFunctionalCategory.values)
                FilterChip(
                  label: Text(cat.label),
                  selected: categoryFilter == cat,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) =>
                      onCategoryChanged(categoryFilter == cat ? null : cat),
                ),
            ],
          ),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'Aucune exigence non fonctionnelle pour cette catégorie.',
                      ),
                      const SizedBox(height: 8),
                      TextButton.icon(
                        onPressed: onResetFilters,
                        icon: const Icon(Icons.filter_alt_off_outlined),
                        label: const Text('Réinitialiser les filtres'),
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final enf = filtered[index];
                    return PrismCardExpertScope(
                      toggleKey: ValueKey('prism-card-expert-nfr-${enf.id}'),
                      builder: (cardCtx, expertToggle, isLocalExpert) {
                        final cardPrism = SpecForgePrismScope.of(cardCtx);
                        final colors = Theme.of(cardCtx).colorScheme;
                        final modEntry = moderation.entryFor(
                          ReverseSpecArtifactKind.nfr,
                          enf.id,
                        );
                        final modStyle = moderationCardDecoration(
                          modEntry,
                          colors,
                        );
                        return Card(
                          elevation: 0,
                          margin: const EdgeInsets.only(bottom: 10),
                          color: modStyle.cardBg,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(
                              color:
                                  modStyle.cardBorder ??
                                  (isLocalExpert
                                      ? colors.primary.withValues(alpha: 0.65)
                                      : colors.outlineVariant),
                              width: modStyle.cardBorder != null
                                  ? modStyle.borderWidth
                                  : 1.0,
                            ),
                          ),
                          child: ListTile(
                            title: Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                SpecChatFocusToggle(itemId: enf.id),
                                Text(
                                  '${enf.code} · ${enf.title} (${enf.category.label})',
                                ),
                                ProjectModerationBadge(
                                  controller: controller,
                                  kind: ReverseSpecArtifactKind.nfr,
                                  artifactId: enf.id,
                                  registry: moderation,
                                ),
                                ImplementationStateChip(
                                  key: ValueKey('spec-state-${enf.id}'),
                                  controller: controller,
                                  artifactIds: [enf.id],
                                  state: project.implementationStateOf(enf.id),
                                  enabled: cardPrism.canEdit,
                                ),
                              ],
                            ),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  [
                                    if (enf.description.isNotEmpty)
                                      enf.description,
                                    if (enf.targetMetric.isNotEmpty)
                                      'Cible : ${enf.targetMetric}',
                                  ].join('\n'),
                                ),
                                if (cardPrism.infoLevel.isExpert)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(
                                      'id=${enf.id} · category=${enf.category.name}',
                                      key: ValueKey(
                                        'spec-nfr-expert-meta-${enf.id}',
                                      ),
                                      style: Theme.of(cardCtx)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            fontFamily: 'monospace',
                                            fontSize: 10.5,
                                            color: colors.onSurfaceVariant,
                                          ),
                                    ),
                                  ),
                              ],
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                expertToggle,
                                if (cardPrism.canEdit) ...[
                                  IconButton(
                                    icon: const Icon(
                                      Icons.edit_outlined,
                                      size: 18,
                                    ),
                                    onPressed: () => onEdit(enf),
                                  ),
                                  IconButton(
                                    icon: const Icon(
                                      Icons.delete_outline_rounded,
                                      size: 18,
                                    ),
                                    onPressed: () {
                                      final next = nfrs
                                          .where((x) => x.id != enf.id)
                                          .toList();
                                      controller.updateProject(
                                        project.copyWith(
                                          cahierDesCharges: project
                                              .cahierDesCharges
                                              .copyWith(
                                                nonFunctionalRequirements: next,
                                              ),
                                        ),
                                      );
                                    },
                                  ),
                                ],
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _ActorFormDialog extends StatefulWidget {
  const _ActorFormDialog({this.existing, this.initialName = ''});

  final SpecPersona? existing;
  final String initialName;

  @override
  State<_ActorFormDialog> createState() => _ActorFormDialogState();
}

class _ActorFormDialogState extends State<_ActorFormDialog> {
  late final TextEditingController _nameCtrl = TextEditingController(
    text: widget.existing?.name ?? widget.initialName,
  );
  late final TextEditingController _roleCtrl = TextEditingController(
    text: widget.existing?.role ?? '',
  );
  late final TextEditingController _goalsCtrl = TextEditingController(
    text: widget.existing?.goals.join('\n') ?? '',
  );
  late final TextEditingController _painsCtrl = TextEditingController(
    text: widget.existing?.painPoints.join('\n') ?? '',
  );

  @override
  void dispose() {
    _nameCtrl.dispose();
    _roleCtrl.dispose();
    _goalsCtrl.dispose();
    _painsCtrl.dispose();
    super.dispose();
  }

  List<String> _parseLines(String raw) => raw
      .split(RegExp(r'[\r\n]+'))
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();

  void _submit() {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) return;
    Navigator.pop(
      context,
      SpecPersona(
        id: widget.existing?.id ?? 'persona_${shortid.generate()}',
        name: name,
        role: _roleCtrl.text.trim(),
        goals: _parseLines(_goalsCtrl.text),
        painPoints: _parseLines(_painsCtrl.text),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final existing = widget.existing;
    return AlertDialog(
      title: Text(existing == null ? 'Nouvel acteur' : 'Modifier l’acteur'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500),
        child: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  key: const ValueKey('spec-actor-name-field'),
                  controller: _nameCtrl,
                  autofocus: existing == null,
                  decoration: const InputDecoration(
                    labelText: 'Nom du rôle / acteur *',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  key: const ValueKey('spec-actor-role-field'),
                  controller: _roleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Responsabilités',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  key: const ValueKey('spec-actor-goals-field'),
                  controller: _goalsCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Objectifs (un par ligne)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  key: const ValueKey('spec-actor-pains-field'),
                  controller: _painsCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Points de friction (un par ligne)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        FilledButton(
          key: const ValueKey('spec-actor-save-btn'),
          onPressed: _submit,
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}

class _ModuleFormDialog extends StatefulWidget {
  const _ModuleFormDialog({this.existing});

  final SpecModule? existing;

  @override
  State<_ModuleFormDialog> createState() => _ModuleFormDialogState();
}

class _ModuleFormDialogState extends State<_ModuleFormDialog> {
  late final TextEditingController _nameCtrl = TextEditingController(
    text: widget.existing?.name ?? '',
  );
  late final TextEditingController _descCtrl = TextEditingController(
    text: widget.existing?.description ?? '',
  );

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) return;
    Navigator.pop(
      context,
      SpecModule(
        id: widget.existing?.id ?? 'mod_${shortid.generate()}',
        name: name,
        description: _descCtrl.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final existing = widget.existing;
    return AlertDialog(
      title: Text(
        existing == null ? 'Nouveau module' : 'Modifier ${existing.name}',
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500),
        child: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  key: const ValueKey('spec-module-name-field'),
                  controller: _nameCtrl,
                  autofocus: existing == null,
                  decoration: const InputDecoration(
                    labelText: 'Nom du module *',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  key: const ValueKey('spec-module-desc-field'),
                  controller: _descCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Description',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        FilledButton(
          key: const ValueKey('spec-module-save-btn'),
          onPressed: _submit,
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}

class _NfrFormDialog extends StatefulWidget {
  const _NfrFormDialog({required this.defaultCode, this.existing});

  final String defaultCode;
  final NonFunctionalRequirement? existing;

  @override
  State<_NfrFormDialog> createState() => _NfrFormDialogState();
}

class _NfrFormDialogState extends State<_NfrFormDialog> {
  late final TextEditingController _codeCtrl = TextEditingController(
    text: widget.existing?.code ?? widget.defaultCode,
  );
  late final TextEditingController _titleCtrl = TextEditingController(
    text: widget.existing?.title ?? '',
  );
  late final TextEditingController _descCtrl = TextEditingController(
    text: widget.existing?.description ?? '',
  );
  late final TextEditingController _metricCtrl = TextEditingController(
    text: widget.existing?.targetMetric ?? '',
  );
  late NonFunctionalCategory _category =
      widget.existing?.category ?? NonFunctionalCategory.performance;

  @override
  void dispose() {
    _codeCtrl.dispose();
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _metricCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) return;
    final code = _codeCtrl.text.trim();
    Navigator.pop(
      context,
      NonFunctionalRequirement(
        id: widget.existing?.id ?? 'enf_${shortid.generate()}',
        code: code.isEmpty ? widget.defaultCode : code,
        category: _category,
        title: title,
        description: _descCtrl.text.trim(),
        targetMetric: _metricCtrl.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final existing = widget.existing;
    return AlertDialog(
      title: Text(
        existing == null
            ? 'Nouvelle exigence non fonctionnelle'
            : 'Modifier ${existing.code}',
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    SizedBox(
                      width: 130,
                      child: TextField(
                        key: const ValueKey('spec-nfr-code-field'),
                        controller: _codeCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Code',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<NonFunctionalCategory>(
                        key: const ValueKey('spec-nfr-category-field'),
                        initialValue: _category,
                        decoration: const InputDecoration(
                          labelText: 'Catégorie',
                          border: OutlineInputBorder(),
                        ),
                        items: [
                          for (final c in NonFunctionalCategory.values)
                            DropdownMenuItem(
                              value: c,
                              child: Text(c.label),
                            ),
                        ],
                        onChanged: (val) {
                          if (val != null) {
                            setState(() => _category = val);
                          }
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  key: const ValueKey('spec-nfr-title-field'),
                  controller: _titleCtrl,
                  autofocus: existing == null,
                  decoration: const InputDecoration(
                    labelText: 'Intitulé *',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  key: const ValueKey('spec-nfr-desc-field'),
                  controller: _descCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Description',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  key: const ValueKey('spec-nfr-metric-field'),
                  controller: _metricCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Indicateur cible (ex. < 200 ms p95)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        FilledButton(
          key: const ValueKey('spec-nfr-save-btn'),
          onPressed: _submit,
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}
