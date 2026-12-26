/// Onglet « Modèle C4 » de l'atelier d'urbanisme : visualisation interactive
/// C4 Niveau 1 (System Context) et C4 Niveau 2 (Container Diagram), gestion
/// CRUD des acteurs, conteneurs et flux, et aperçu Mermaid C4 ([C4ModelTab]).
library;

import 'package:material_ui/material_ui.dart';
import 'package:shortid/shortid.dart';

import '../../../ai/context_map_ai.dart';
import '../../../models/c4_architecture_spec.dart';
import '../../../models/context_map_spec.dart';
import '../../../models/domain_catalog.dart';
import '../../../models/reverse_spec_moderation.dart';
import '../../../models/spec_forge_page_visibility.dart';
import '../../reverse_spec_moderation_badge.dart';
import '../../spec_forge_prism_scope.dart';
import 'capability_map_tab.dart' show strategicTypeColor;
import 'context_map_filter_bar.dart';
import 'context_map_wizard_stepper.dart' show ContextMapFocusToggleButton;

enum _C4Level { systemContext, containerDiagram, componentDiagram }

IconData _iconForC4Kind(C4ContainerKind kind) => switch (kind) {
  C4ContainerKind.webApp => Icons.web_rounded,
  C4ContainerKind.mobileApp => Icons.smartphone_rounded,
  C4ContainerKind.bff => Icons.mediation_rounded,
  C4ContainerKind.apiService => Icons.dns_outlined,
  C4ContainerKind.worker => Icons.engineering_outlined,
  C4ContainerKind.database => Icons.storage_rounded,
  C4ContainerKind.messageBroker => Icons.stream_rounded,
  C4ContainerKind.cache => Icons.memory_rounded,
  C4ContainerKind.externalSystem => Icons.public_rounded,
};

IconData _iconForC4ComponentKind(C4ComponentKind kind) => switch (kind) {
  C4ComponentKind.controller => Icons.api_rounded,
  C4ComponentKind.useCaseHandler => Icons.check_circle_outline_rounded,
  C4ComponentKind.domainAggregate => Icons.hexagon_outlined,
  C4ComponentKind.repositoryPort => Icons.storage_outlined,
  C4ComponentKind.aclAdapter => Icons.swap_horiz_rounded,
  C4ComponentKind.uiComponent => Icons.dashboard_customize_outlined,
  C4ComponentKind.module => Icons.extension_outlined,
};

/// Onglet de visualisation et d'édition du Modèle C4 (Context & Container).
class C4ModelTab extends StatefulWidget {
  /// Crée l'onglet Modèle C4.
  const C4ModelTab({
    required this.catalog,
    required this.onCatalogChanged,
    this.filters = ContextMapFilterState.empty,
    this.onPreviewMermaid,
    this.focusedKeys = const <String>{},
    this.onToggleFocusItem,
    super.key,
  });

  /// Catalogue courant.
  final DomainCatalog catalog;

  /// Callback de persistance du catalogue mis à jour.
  final Future<void> Function(DomainCatalog next) onCatalogChanged;

  /// Filtres transverses globaux.
  final ContextMapFilterState filters;

  /// Callback ouvrant l'aperçu Mermaid / Markdown C4.
  final VoidCallback? onPreviewMermaid;

  /// Clés (`focusKey`) des éléments ciblés dans le focus prioritaire IA.
  final Set<String> focusedKeys;

  /// Callback basculant l'inclusion d'un élément dans le focus prioritaire IA.
  final ValueChanged<ContextMapFocusItem>? onToggleFocusItem;

  @override
  State<C4ModelTab> createState() => _C4ModelTabState();
}

class _C4ModelTabState extends State<C4ModelTab> {
  _C4Level _level = _C4Level.containerDiagram;

  C4ArchitectureSpec get _c4 => widget.catalog.c4Architecture;

  Future<void> _saveC4(C4ArchitectureSpec next) async {
    await widget.onCatalogChanged(
      widget.catalog.copyWith(
        c4Architecture: next,
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> _editActor({C4Actor? existing}) async {
    final result = await showDialog<C4Actor>(
      context: context,
      builder: (_) => _C4ActorDialog(existing: existing),
    );
    if (result == null) return;
    final list = List<C4Actor>.from(_c4.actors);
    final idx = list.indexWhere((a) => a.id == result.id);
    if (idx >= 0) {
      list[idx] = result;
    } else {
      list.add(result);
    }
    await _saveC4(_c4.copyWith(actors: list));
  }

  Future<void> _deleteActor(C4Actor actor) async {
    await _saveC4(
      _c4.copyWith(
        actors: _c4.actors.where((a) => a.id != actor.id).toList(),
        relations: _c4.relations
            .where((r) => r.sourceId != actor.id && r.targetId != actor.id)
            .toList(),
      ),
    );
  }

  Future<void> _editContainer({C4ContainerNode? existing}) async {
    final result = await showDialog<C4ContainerNode>(
      context: context,
      builder: (_) => _C4ContainerDialog(
        catalog: widget.catalog,
        existing: existing,
      ),
    );
    if (result == null) return;
    final list = List<C4ContainerNode>.from(_c4.containers);
    final idx = list.indexWhere((c) => c.id == result.id);
    if (idx >= 0) {
      list[idx] = result;
    } else {
      list.add(result);
    }
    await _saveC4(_c4.copyWith(containers: list));
  }

  Future<void> _deleteContainer(C4ContainerNode container) async {
    await _saveC4(_c4.withoutContainerReference(container.id));
  }

  Future<void> _editComponent({C4ComponentNode? existing}) async {
    if (_c4.containers.isEmpty) {
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Créez au moins un conteneur C4 (L2) avant d’ajouter un composant L3.',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      return;
    }
    final result = await showDialog<C4ComponentNode>(
      context: context,
      builder: (_) => _C4ComponentDialog(
        containers: _c4.containers,
        existing: existing,
      ),
    );
    if (result == null) return;
    final list = List<C4ComponentNode>.from(_c4.components);
    final idx = list.indexWhere((c) => c.id == result.id);
    if (idx >= 0) {
      list[idx] = result;
    } else {
      list.add(result);
    }
    await _saveC4(_c4.copyWith(components: list));
  }

  Future<void> _deleteComponent(C4ComponentNode comp) async {
    await _saveC4(
      _c4.copyWith(
        components: _c4.components.where((c) => c.id != comp.id).toList(),
        relations: _c4.relations
            .where((r) => r.sourceId != comp.id && r.targetId != comp.id)
            .toList(),
      ),
    );
  }

  Future<void> _editRelation({C4Relation? existing}) async {
    final nodes = _allNodeOptions();
    if (nodes.length < 2) {
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Ajoutez au moins 2 nœuds C4 (acteurs, conteneurs ou Bounded Contexts) pour créer un flux.',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      return;
    }
    final result = await showDialog<C4Relation>(
      context: context,
      builder: (_) => _C4RelationDialog(nodes: nodes, existing: existing),
    );
    if (result == null) return;
    final list = List<C4Relation>.from(_c4.relations);
    final idx = list.indexWhere((r) => r.id == result.id);
    if (idx >= 0) {
      list[idx] = result;
    } else {
      list.add(result);
    }
    await _saveC4(_c4.copyWith(relations: list));
  }

  Future<void> _deleteRelation(C4Relation rel) async {
    await _saveC4(
      _c4.copyWith(
        relations: _c4.relations.where((r) => r.id != rel.id).toList(),
      ),
    );
  }

  Map<String, String> _allNodeOptions() => <String, String>{
    for (final a in _c4.actors) a.id: 'Acteur : ${a.name}',
    for (final c in _c4.containers)
      c.id: '${c.kind.shortLabel} : ${c.name}',
    for (final comp in _c4.components)
      comp.id: 'L3 ${comp.kind.shortLabel} : ${comp.name}',
    for (final bc in widget.catalog.boundedContexts) bc.id: 'BC : ${bc.name}',
  };

  Future<void> _moderateArtifact(
    ReverseSpecArtifactKind kind,
    String artifactId,
    ReverseSpecModerationStatus status, {
    String? reviewerNote,
  }) async {
    final nextReg = widget.catalog.reverseSpecModeration.withStatus(
      kind: kind,
      artifactId: artifactId,
      status: status,
      reviewerNote: reviewerNote,
    );
    if (nextReg == widget.catalog.reverseSpecModeration) return;
    await widget.onCatalogChanged(
      widget.catalog.copyWith(
        reverseSpecModeration: nextReg,
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  bool _matchesBc(BoundedContext bc) {
    final f = widget.filters;
    if (f.domainIds.isNotEmpty && !f.domainIds.contains(bc.domainId)) {
      return false;
    }
    if (f.boundedContextIds.isNotEmpty &&
        !f.boundedContextIds.contains(bc.id)) {
      return false;
    }
    if (f.strategicTypes.isNotEmpty &&
        !f.strategicTypes.contains(bc.strategicType)) {
      return false;
    }
    if (!f.matchesOwnerTeam(bc.ownerTeam)) {
      return false;
    }
    if (f.onlyPendingModeration) {
      final bcPending = widget.catalog.reverseSpecModeration.hasPendingFor(
        ReverseSpecArtifactKind.boundedContext,
        bc.id,
      );
      final containerPending = _c4.containers.any(
        (c) =>
            c.boundedContextId == bc.id &&
            widget.catalog.reverseSpecModeration.hasPendingFor(
              ReverseSpecArtifactKind.c4Container,
              c.id,
            ),
      );
      if (!bcPending && !containerPending) return false;
    }
    final q = f.searchQuery.trim().toLowerCase();
    if (q.isEmpty) return true;
    return bc.name.toLowerCase().contains(q) ||
        bc.code.toLowerCase().contains(q) ||
        bc.ownerTeam.toLowerCase().contains(q) ||
        bc.description.toLowerCase().contains(q);
  }

  bool _matchesContainerStructure(C4ContainerNode c) {
    final f = widget.filters;
    if (f.c4ContainerKinds.isNotEmpty && !f.c4ContainerKinds.contains(c.kind)) {
      return false;
    }
    final bc = widget.catalog.boundedContextById(c.boundedContextId);
    final svc = c.linkedMicroserviceId != null
        ? widget.catalog.serviceById(c.linkedMicroserviceId)
        : null;
    if (f.systemKinds.isNotEmpty &&
        (svc == null || !f.systemKinds.contains(svc.kind))) {
      return false;
    }
    if (f.domainIds.isNotEmpty) {
      final matchesDomain =
          (bc != null && f.domainIds.contains(bc.domainId)) ||
          (svc != null && f.domainIds.contains(svc.domainId));
      if (!matchesDomain) return false;
    }
    if (f.boundedContextIds.isNotEmpty &&
        !f.boundedContextIds.contains(c.boundedContextId)) {
      return false;
    }
    if (f.strategicTypes.isNotEmpty &&
        (bc == null || !f.strategicTypes.contains(bc.strategicType))) {
      return false;
    }
    if (f.ownerTeams.isNotEmpty &&
        (bc == null || !f.matchesOwnerTeam(bc.ownerTeam))) {
      return false;
    }
    if (f.unlinkedOnly && (c.kind.isExternal || c.boundedContextId != null)) {
      return false;
    }
    if (f.onlyPendingModeration) {
      final selfPending = widget.catalog.reverseSpecModeration.hasPendingFor(
        ReverseSpecArtifactKind.c4Container,
        c.id,
      );
      final compPending = _c4.components.any(
        (comp) =>
            comp.containerId == c.id &&
            widget.catalog.reverseSpecModeration.hasPendingFor(
              ReverseSpecArtifactKind.c4Component,
              comp.id,
            ),
      );
      if (!selfPending && !compPending) return false;
    }
    return true;
  }

  bool _matchesContainerSearch(C4ContainerNode c, String q) {
    if (q.isEmpty) return true;
    final bc = widget.catalog.boundedContextById(c.boundedContextId);
    return c.name.toLowerCase().contains(q) ||
        c.technology.toLowerCase().contains(q) ||
        c.description.toLowerCase().contains(q) ||
        c.kind.label.toLowerCase().contains(q) ||
        (bc != null &&
            (bc.name.toLowerCase().contains(q) ||
                bc.ownerTeam.toLowerCase().contains(q)));
  }

  bool _matchesComponentSearch(C4ComponentNode comp, String q) {
    if (q.isEmpty) return true;
    return comp.name.toLowerCase().contains(q) ||
        comp.technology.toLowerCase().contains(q) ||
        comp.description.toLowerCase().contains(q) ||
        comp.kind.label.toLowerCase().contains(q);
  }

  bool _matchesContainer(C4ContainerNode c) {
    if (!_matchesContainerStructure(c)) return false;
    final q = widget.filters.searchQuery.trim().toLowerCase();
    if (q.isEmpty) return true;
    if (_matchesContainerSearch(c, q)) return true;
    return _c4.components.any(
      (comp) => comp.containerId == c.id && _matchesComponentSearch(comp, q),
    );
  }

  List<C4Actor> get _filteredActors {
    final f = widget.filters;
    final q = f.searchQuery.trim().toLowerCase();
    return _c4.actors.where((a) {
      if (f.onlyPendingModeration &&
          !widget.catalog.reverseSpecModeration.hasPendingFor(
            ReverseSpecArtifactKind.c4Actor,
            a.id,
          )) {
        return false;
      }
      if (q.isEmpty) return true;
      return a.name.toLowerCase().contains(q) ||
          a.description.toLowerCase().contains(q) ||
          a.linkedPersonaName.toLowerCase().contains(q);
    }).toList();
  }

  List<BoundedContext> get _filteredBcs =>
      widget.catalog.boundedContexts.where(_matchesBc).toList();

  List<C4ContainerNode> get _filteredContainers =>
      _c4.containers.where(_matchesContainer).toList();

  List<C4Relation> _filteredRelations(Map<String, String> nodesById) {
    final f = widget.filters;
    final q = f.searchQuery.trim().toLowerCase();
    final hasStructuralFilter =
        f.hasBoundedContextScopeFilter ||
        f.systemKinds.isNotEmpty ||
        f.c4ContainerKinds.isNotEmpty ||
        f.unlinkedOnly;
    final visibleIds = <String>{
      if (!hasStructuralFilter) ..._filteredActors.map((a) => a.id),
      for (final bc in _filteredBcs) bc.id,
      for (final c in _filteredContainers) c.id,
      for (final c in _filteredContainers)
        for (final comp in _c4.components)
          if (comp.containerId == c.id) comp.id,
    };
    return _c4.relations.where((rel) {
      if (f.dependencyModes.isNotEmpty) {
        final wantsAsync = f.dependencyModes.contains(
          ContextDependencyMode.asyncEvent,
        );
        final wantsSync = f.dependencyModes.contains(
          ContextDependencyMode.syncApi,
        );
        if (wantsAsync != wantsSync) {
          if (wantsAsync && !rel.isAsync) return false;
          if (wantsSync && rel.isAsync) return false;
        }
      }
      if (f.onlyPendingModeration &&
          !widget.catalog.reverseSpecModeration.hasPendingFor(
            ReverseSpecArtifactKind.c4Relation,
            rel.id,
          )) {
        return false;
      }
      if (hasStructuralFilter &&
          !visibleIds.contains(rel.sourceId) &&
          !visibleIds.contains(rel.targetId)) {
        return false;
      }
      if (q.isEmpty) return true;
      final srcLabel = (nodesById[rel.sourceId] ?? rel.sourceId).toLowerCase();
      final tgtLabel = (nodesById[rel.targetId] ?? rel.targetId).toLowerCase();
      return srcLabel.contains(q) ||
          tgtLabel.contains(q) ||
          rel.label.toLowerCase().contains(q) ||
          rel.technology.toLowerCase().contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final prism = SpecForgePrismScope.of(context);
    final isLight = prism.infoLevel.isLight;
    final isExpert = prism.infoLevel.isExpert;
    final canEdit = prism.canEdit;
    final showComponentLevel =
        isExpert ||
        SpecForgePageVisibilityScope.isNotionVisible(
          context,
          descriptor: SpecForgePageVisibilityCatalog.contextMapWizard,
          notionId: ContextMapWizardNotions.c4ComponentLevel,
        );
    final showRelationsList =
        !isLight &&
        (isExpert ||
            SpecForgePageVisibilityScope.isNotionVisible(
              context,
              descriptor: SpecForgePageVisibilityCatalog.contextMapWizard,
              notionId: ContextMapWizardNotions.c4RelationsList,
            ));
    final activeLevel =
        (!showComponentLevel && _level == _C4Level.componentDiagram)
        ? _C4Level.containerDiagram
        : _level;
    final nodesById = _allNodeOptions();
    final filteredRelations = _filteredRelations(nodesById);

    return Column(
      key: const ValueKey('context-map-c4-tab'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
          child: Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SegmentedButton<_C4Level>(
                key: const ValueKey('c4-level-toggle'),
                segments: [
                  const ButtonSegment(
                    value: _C4Level.systemContext,
                    icon: Icon(Icons.public_outlined, size: 16),
                    label: Text('L1 · System Context'),
                  ),
                  const ButtonSegment(
                    value: _C4Level.containerDiagram,
                    icon: Icon(Icons.view_in_ar_outlined, size: 16),
                    label: Text('L2 · Container Diagram'),
                  ),
                  if (showComponentLevel)
                    const ButtonSegment(
                      value: _C4Level.componentDiagram,
                      icon: Icon(Icons.extension_outlined, size: 16),
                      label: Text('L3 · Component Diagram'),
                    ),
                ],
                selected: {activeLevel},
                onSelectionChanged: (s) => setState(() => _level = s.first),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (canEdit) ...[
                    OutlinedButton.icon(
                      key: const ValueKey('c4-add-actor-btn'),
                      onPressed: () => _editActor(),
                      icon: const Icon(Icons.person_add_outlined, size: 16),
                      label: const Text('Acteur'),
                    ),
                    OutlinedButton.icon(
                      key: const ValueKey('c4-add-container-btn'),
                      onPressed: () => _editContainer(),
                      icon: const Icon(Icons.add_box_outlined, size: 16),
                      label: const Text('Conteneur'),
                    ),
                    if (showComponentLevel)
                      OutlinedButton.icon(
                        key: const ValueKey('c4-add-component-btn'),
                        onPressed: () => _editComponent(),
                        icon: const Icon(Icons.extension_outlined, size: 16),
                        label: const Text('Composant L3'),
                      ),
                    FilledButton.icon(
                      key: const ValueKey('c4-add-relation-btn'),
                      onPressed: () => _editRelation(),
                      icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                      label: const Text('Flux C4'),
                    ),
                  ],
                  if (widget.onPreviewMermaid != null)
                    OutlinedButton.icon(
                      key: const ValueKey('c4-preview-mermaid-btn'),
                      onPressed: widget.onPreviewMermaid,
                      icon: const Icon(Icons.schema_outlined, size: 16),
                      label: const Text('Mermaid C4'),
                    ),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: [
                // Bandeau Acteurs (Person / Person_Ext)
                _buildActorsBand(context, colors),

                // Niveau 1 : Systèmes / Bounded Contexts, Niveau 2 : Conteneurs, Niveau 3 : Composants
                if (activeLevel == _C4Level.systemContext)
                  _buildSystemContextBoard(context, colors)
                else if (activeLevel == _C4Level.containerDiagram)
                  _buildContainerDiagramBoard(context, colors)
                else
                  _buildComponentDiagramBoard(context, colors),

                // Systèmes externes
                _buildExternalSystemsBand(context, colors),

                // Liste des flux C4
                if (showRelationsList)
                  Card(
                    key: const ValueKey('c4-relations-card'),
                    elevation: 0,
                    margin: EdgeInsets.zero,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: colors.outlineVariant),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 8,
                        children: [
                          Text(
                            'Flux & Interactions C4 (${filteredRelations.length})',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (filteredRelations.isEmpty)
                            Text(
                              canEdit
                                  ? 'Aucun flux C4 déclaré. Cliquez sur « + Flux C4 » ou « Synchroniser ».'
                                  : 'Aucun flux C4 déclaré.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            )
                          else
                            for (final rel in filteredRelations)
                              Builder(
                                builder: (context) {
                                  final relMod = widget
                                      .catalog
                                      .reverseSpecModeration
                                      .entryFor(
                                        ReverseSpecArtifactKind.c4Relation,
                                        rel.id,
                                      );
                                  final relStyle = moderationCardDecoration(
                                    relMod,
                                    colors,
                                  );
                                  final relFocusItem = ContextMapFocusItem(
                                    kind: ContextMapFocusKind.c4Relation,
                                    id: rel.id,
                                    label: rel.label.trim().isNotEmpty
                                        ? rel.label
                                        : '${rel.sourceId} → ${rel.targetId}',
                                    subtitle: rel.technology,
                                  );
                                  final isRelFocused = widget.focusedKeys
                                      .contains(relFocusItem.focusKey);
                                  final tile = ListTile(
                                    dense: true,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    onTap: widget.onToggleFocusItem == null
                                        ? null
                                        : () => widget.onToggleFocusItem!(
                                            relFocusItem,
                                          ),
                                    contentPadding:
                                        (relStyle.cardBg != null ||
                                            isRelFocused)
                                        ? const EdgeInsets.symmetric(
                                            horizontal: 8,
                                          )
                                        : EdgeInsets.zero,
                                    leading: Icon(
                                      rel.isAsync
                                          ? Icons.bolt_rounded
                                          : Icons.sync_alt_rounded,
                                      size: 18,
                                      color: colors.primary,
                                    ),
                                    title: Wrap(
                                      spacing: 8,
                                      runSpacing: 4,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Text(
                                          '${nodesById[rel.sourceId] ?? rel.sourceId} → '
                                          '${nodesById[rel.targetId] ?? rel.targetId}',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        if (relMod != null)
                                          ReverseSpecModerationBadge(
                                            entry: relMod,
                                            showQuickApprove: canEdit,
                                            onModerate: canEdit
                                                ? (
                                                    status, {
                                                    reviewerNote,
                                                  }) => _moderateArtifact(
                                                    ReverseSpecArtifactKind
                                                        .c4Relation,
                                                    rel.id,
                                                    status,
                                                    reviewerNote: reviewerNote,
                                                  )
                                                : null,
                                          ),
                                      ],
                                    ),
                                    subtitle: Text(
                                      '${isExpert ? 'id:${rel.id} · ' : ''}'
                                      '${rel.label}'
                                      '${rel.technology.isEmpty ? '' : ' [${rel.technology}]'}'
                                      '${rel.isAsync ? ' · Async' : ''}',
                                    ),
                                    trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (widget.onToggleFocusItem != null)
                                          ContextMapFocusToggleButton(
                                            item: relFocusItem,
                                            isFocused: isRelFocused,
                                            onToggle: () => widget
                                                .onToggleFocusItem!(
                                              relFocusItem,
                                            ),
                                          ),
                                        if (canEdit) ...[
                                          IconButton(
                                            icon: const Icon(
                                              Icons.edit_outlined,
                                              size: 16,
                                            ),
                                            onPressed: () =>
                                                _editRelation(existing: rel),
                                          ),
                                          IconButton(
                                            icon: const Icon(
                                              Icons.delete_outline,
                                              size: 16,
                                            ),
                                            onPressed: () =>
                                                _deleteRelation(rel),
                                          ),
                                        ],
                                      ],
                                    ),
                                  );
                                  if (!isRelFocused &&
                                      relStyle.cardBg == null &&
                                      relStyle.cardBorder == null) {
                                    return tile;
                                  }
                                  return Container(
                                    decoration: BoxDecoration(
                                      color: isRelFocused
                                          ? colors.primaryContainer.withValues(
                                              alpha: 0.22,
                                            )
                                          : relStyle.cardBg,
                                      borderRadius: BorderRadius.circular(10),
                                      border: isRelFocused
                                          ? Border.all(
                                              color: colors.primary,
                                              width: 1.6,
                                            )
                                          : (relStyle.cardBorder != null
                                                ? Border.all(
                                                    color: relStyle.cardBorder!,
                                                    width: relStyle.borderWidth,
                                                  )
                                                : null),
                                    ),
                                    child: tile,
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
      ],
    );
  }

  Widget _buildActorsBand(BuildContext context, ColorScheme colors) {
    final theme = Theme.of(context);
    final canEdit = SpecForgePrismScope.of(context).canEdit;
    final actors = _filteredActors;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.primaryContainer.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.primary.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Text(
            'Acteurs / Personas (${actors.length})',
            style: theme.textTheme.labelLarge?.copyWith(
              color: colors.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (actors.isEmpty)
            Text(
              'Aucun acteur C4 déclaré.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            )
          else
            Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final actor in actors)
                  Builder(
                    builder: (context) {
                      final actorMod = widget.catalog.reverseSpecModeration
                          .entryFor(ReverseSpecArtifactKind.c4Actor, actor.id);
                      final actorStyle = moderationCardDecoration(
                        actorMod,
                        colors,
                      );
                      final actorFocusItem = ContextMapFocusItem(
                        kind: ContextMapFocusKind.c4Actor,
                        id: actor.id,
                        label: actor.name,
                      );
                      final isActorFocused = widget.focusedKeys.contains(
                        actorFocusItem.focusKey,
                      );
                      final chip = InputChip(
                        key: ValueKey('c4-actor-${actor.id}'),
                        backgroundColor: isActorFocused
                            ? colors.primaryContainer.withValues(alpha: 0.45)
                            : actorStyle.cardBg,
                        side: isActorFocused
                            ? BorderSide(color: colors.primary, width: 1.6)
                            : (actorStyle.cardBorder != null
                                  ? BorderSide(
                                      color: actorStyle.cardBorder!,
                                      width: actorStyle.borderWidth,
                                    )
                                  : null),
                        avatar: Icon(
                          actor.isExternal
                              ? Icons.person_outline
                              : Icons.badge_outlined,
                          size: 16,
                        ),
                        label: Text(
                          '${actor.name}${actor.isExternal ? ' (Externe)' : ''}',
                        ),
                        onPressed: canEdit
                            ? () => _editActor(existing: actor)
                            : null,
                        onDeleted: canEdit ? () => _deleteActor(actor) : null,
                      );
                      if (actorMod == null &&
                          widget.onToggleFocusItem == null) {
                        return chip;
                      }
                      return Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 2,
                        children: [
                          chip,
                          if (widget.onToggleFocusItem != null)
                            ContextMapFocusToggleButton(
                              item: actorFocusItem,
                              isFocused: isActorFocused,
                              onToggle: () =>
                                  widget.onToggleFocusItem!(actorFocusItem),
                            ),
                          if (actorMod != null)
                            ReverseSpecModerationBadge(
                              entry: actorMod,
                              showQuickApprove: canEdit,
                              onModerate: canEdit
                                  ? (status, {reviewerNote}) =>
                                        _moderateArtifact(
                                          ReverseSpecArtifactKind.c4Actor,
                                          actor.id,
                                          status,
                                          reviewerNote: reviewerNote,
                                        )
                                  : null,
                            ),
                        ],
                      );
                    },
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildSystemContextBoard(BuildContext context, ColorScheme colors) {
    final theme = Theme.of(context);
    final bcs = _filteredBcs;
    return Container(
      key: const ValueKey('c4-system-context-board'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          Text(
            'Systèmes / Bounded Contexts (${bcs.length})',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          if (bcs.isEmpty)
            Text(
              'Créez ou synchronisez vos Bounded Contexts pour visualiser la vue System Context.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            )
          else
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final bc in bcs)
                  SizedBox(
                    width: 260,
                    child: PrismCardExpertScope(
                      toggleKey: ValueKey(
                        'prism-card-expert-c4-sys-${bc.id}',
                      ),
                      builder: (cardCtx, expertToggle, isLocalExpert) {
                        final cardPrism = SpecForgePrismScope.of(cardCtx);
                        final cardIsLight = cardPrism.infoLevel.isLight;
                        final cardIsExpert = cardPrism.infoLevel.isExpert;
                        final cardCanEdit = cardPrism.canEdit;
                        final bcMod = widget.catalog.reverseSpecModeration
                            .entryFor(
                              ReverseSpecArtifactKind.boundedContext,
                              bc.id,
                            );
                        final bcStyle = moderationCardDecoration(bcMod, colors);
                        return Card(
                          elevation: 0,
                          margin: EdgeInsets.zero,
                          color: bcStyle.cardBg,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(
                              color:
                                  bcStyle.cardBorder ??
                                  strategicTypeColor(bc.strategicType, colors),
                              width: bcStyle.cardBorder != null ? 1.8 : 1.5,
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 4,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '[System · ${bc.strategicType.label}]',
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              color: strategicTypeColor(
                                                bc.strategicType,
                                                colors,
                                              ),
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                    ),
                                    expertToggle,
                                  ],
                                ),
                                Text(
                                  bc.name,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                if (bcMod != null)
                                  ReverseSpecModerationBadge(
                                    entry: bcMod,
                                    showQuickApprove: cardCanEdit,
                                    onModerate: cardCanEdit
                                        ? (status, {reviewerNote}) =>
                                              _moderateArtifact(
                                                ReverseSpecArtifactKind
                                                    .boundedContext,
                                                bc.id,
                                                status,
                                                reviewerNote: reviewerNote,
                                              )
                                        : null,
                                  ),
                                if (cardIsExpert)
                                  Text(
                                    'id: ${bc.id} · code: ${bc.code}',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      fontFamily: 'monospace',
                                      fontSize: 10,
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                if (bc.ownerTeam.isNotEmpty)
                                  Text(
                                    'Owner Team : ${bc.ownerTeam}',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                if (!cardIsLight)
                                  Text(
                                    '${_c4.containers.where((c) => c.boundedContextId == bc.id).length} conteneur(s) · '
                                    '${bc.exposedApis.length} API · ${bc.publishedEvents.length} Event(s)',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: colors.primary,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildContainerDiagramBoard(BuildContext context, ColorScheme colors) {
    final theme = Theme.of(context);
    final internalContainers = _filteredContainers
        .where((c) => !c.kind.isExternal)
        .toList();
    final byBc = <String?, List<C4ContainerNode>>{};
    for (final c in internalContainers) {
      byBc.putIfAbsent(c.boundedContextId, () => <C4ContainerNode>[]).add(c);
    }

    if (internalContainers.isEmpty) {
      return Container(
        key: const ValueKey('c4-container-board'),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: colors.outlineVariant),
        ),
        child: Text(
          'Aucun conteneur C4 interne défini. Cliquez sur « + Conteneur » ou « Synchroniser » '
          'pour projeter automatiquement vos applicatifs (Fronts, BFF, Microservices, Tools OSS).',
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      );
    }

    return Column(
      key: const ValueKey('c4-container-board'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        for (final entry in byBc.entries)
          _buildBoundaryBox(context, entry.key, entry.value, colors),
      ],
    );
  }

  Widget _buildBoundaryBox(
    BuildContext context,
    String? bcId,
    List<C4ContainerNode> containers,
    ColorScheme colors,
  ) {
    final theme = Theme.of(context);
    final bc = widget.catalog.boundedContextById(bcId);
    final accent = bc != null
        ? strategicTypeColor(bc.strategicType, colors)
        : colors.outline;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.45), width: 1.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          Row(
            spacing: 8,
            children: [
              Icon(Icons.crop_square_rounded, size: 16, color: accent),
              Text(
                bc != null
                    ? 'System Boundary · ${bc.name} (${bc.strategicType.label})'
                    : 'Infrastructure / Conteneurs transverses',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: accent,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (bc != null && bc.ownerTeam.isNotEmpty)
                Text(
                  '— ${bc.ownerTeam}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
            ],
          ),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final c in containers)
                SizedBox(
                  width: 245,
                  child: PrismCardExpertScope(
                    toggleKey: ValueKey('prism-card-expert-c4-cont-${c.id}'),
                    builder: (cardCtx, expertToggle, isLocalExpert) {
                      final cardPrism = SpecForgePrismScope.of(cardCtx);
                      final cardIsLight = cardPrism.infoLevel.isLight;
                      final cardIsExpert = cardPrism.infoLevel.isExpert;
                      final cardCanEdit = cardPrism.canEdit;
                      final cMod = widget.catalog.reverseSpecModeration
                          .entryFor(ReverseSpecArtifactKind.c4Container, c.id);
                      final cStyle = moderationCardDecoration(cMod, colors);
                      final cFocusItem = ContextMapFocusItem(
                        kind: ContextMapFocusKind.c4Container,
                        id: c.id,
                        label: c.name,
                        subtitle: c.kind.label,
                      );
                      final isCFocused = widget.focusedKeys.contains(
                        cFocusItem.focusKey,
                      );
                      return Card(
                        key: ValueKey('c4-container-${c.id}'),
                        elevation: 0,
                        clipBehavior: Clip.antiAlias,
                        margin: EdgeInsets.zero,
                        color: isCFocused
                            ? colors.primaryContainer.withValues(alpha: 0.22)
                            : cStyle.cardBg,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                          side: BorderSide(
                            color: isCFocused
                                ? colors.primary
                                : (cStyle.cardBorder ?? colors.outlineVariant),
                            width: isCFocused ? 1.8 : cStyle.borderWidth,
                          ),
                        ),
                        child: InkWell(
                          onTap: widget.onToggleFocusItem == null
                              ? null
                              : () => widget.onToggleFocusItem!(cFocusItem),
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 4,
                              children: [
                              Row(
                                children: [
                                  Icon(
                                    _iconForC4Kind(c.kind),
                                    size: 16,
                                    color: colors.primary,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      c.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                  ),
                                  if (widget.onToggleFocusItem != null)
                                    () {
                                      final item = ContextMapFocusItem(
                                        kind: ContextMapFocusKind.c4Container,
                                        id: c.id,
                                        label: c.name,
                                        subtitle: c.kind.label,
                                      );
                                      return ContextMapFocusToggleButton(
                                        item: item,
                                        isFocused: widget.focusedKeys.contains(
                                          item.focusKey,
                                        ),
                                        onToggle: () =>
                                            widget.onToggleFocusItem!(item),
                                      );
                                    }(),
                                  expertToggle,
                                  if (cardCanEdit) ...[
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      icon: const Icon(
                                        Icons.edit_outlined,
                                        size: 15,
                                      ),
                                      onPressed: () =>
                                          _editContainer(existing: c),
                                    ),
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      icon: const Icon(
                                        Icons.delete_outline,
                                        size: 15,
                                      ),
                                      onPressed: () => _deleteContainer(c),
                                    ),
                                  ],
                                ],
                              ),
                              if (cMod != null)
                                ReverseSpecModerationBadge(
                                  entry: cMod,
                                  showQuickApprove: cardCanEdit,
                                  onModerate: cardCanEdit
                                      ? (status, {reviewerNote}) =>
                                            _moderateArtifact(
                                              ReverseSpecArtifactKind
                                                  .c4Container,
                                              c.id,
                                              status,
                                              reviewerNote: reviewerNote,
                                            )
                                      : null,
                                ),
                              Text(
                                cardIsLight
                                    ? '[${c.kind.shortLabel}]'
                                    : '[${c.kind.label}${c.technology.isEmpty ? '' : ' · ${c.technology}'}]',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: colors.primary,
                                ),
                              ),
                              if (cardIsExpert)
                                Text(
                                  'id: ${c.id}'
                                  '${c.linkedMicroserviceId != null ? ' · svc: ${c.linkedMicroserviceId}' : ''}',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontFamily: 'monospace',
                                    fontSize: 10,
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              if (!cardIsLight && c.description.isNotEmpty)
                                Text(
                                  c.description,
                                  maxLines: cardIsExpert ? null : 2,
                                  overflow: cardIsExpert
                                      ? TextOverflow.visible
                                      : TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall,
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
        ],
      ),
    );
  }

  Widget _buildComponentDiagramBoard(BuildContext context, ColorScheme colors) {
    final theme = Theme.of(context);
    final q = widget.filters.searchQuery.trim().toLowerCase();
    final containers = _filteredContainers;
    if (containers.isEmpty) {
      return Container(
        key: const ValueKey('c4-component-board'),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: colors.outlineVariant),
        ),
        child: Text(
          'Ajoutez d’abord des conteneurs C4 (L2) pour modéliser leurs composants internes (L3).',
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      );
    }

    return Column(
      key: const ValueKey('c4-component-board'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        for (final container in containers)
          () {
            final containerMatchesQuery = _matchesContainerSearch(container, q);
            final comps = _c4.components
                .where(
                  (c) =>
                      c.containerId == container.id &&
                      (q.isEmpty ||
                          containerMatchesQuery ||
                          _matchesComponentSearch(c, q)),
                )
                .toList();
            return Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: colors.primary.withValues(alpha: 0.4),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 10,
                children: [
                  Row(
                    children: [
                      Icon(
                        _iconForC4Kind(container.kind),
                        size: 16,
                        color: colors.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Container Boundary · ${container.name}'
                          '${container.technology.isEmpty ? '' : ' [${container.technology}]'}'
                          ' (${comps.length} composant(s) L3)',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: colors.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (comps.isEmpty)
                    Text(
                      'Aucun composant L3 défini dans ce conteneur.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    )
                  else
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        for (final comp in comps)
                          SizedBox(
                            width: 245,
                            child: PrismCardExpertScope(
                              toggleKey: ValueKey(
                                'prism-card-expert-c4-comp-${comp.id}',
                              ),
                              builder: (cardCtx, expertToggle, isLocalExpert) {
                                final cardPrism =
                                    SpecForgePrismScope.of(cardCtx);
                                final cardIsLight = cardPrism.infoLevel.isLight;
                                final cardIsExpert =
                                    cardPrism.infoLevel.isExpert;
                                final cardCanEdit = cardPrism.canEdit;
                                final compMod = widget
                                    .catalog
                                    .reverseSpecModeration
                                    .entryFor(
                                      ReverseSpecArtifactKind.c4Component,
                                      comp.id,
                                    );
                                final compStyle = moderationCardDecoration(
                                  compMod,
                                  colors,
                                );
                                return Card(
                                  key: ValueKey('c4-component-${comp.id}'),
                                  elevation: 0,
                                  margin: EdgeInsets.zero,
                                  color: compStyle.cardBg,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    side: BorderSide(
                                      color:
                                          compStyle.cardBorder ??
                                          colors.outlineVariant,
                                      width: compStyle.borderWidth,
                                    ),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.all(10),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      spacing: 4,
                                      children: [
                                        Row(
                                          children: [
                                            Icon(
                                              _iconForC4ComponentKind(
                                                comp.kind,
                                              ),
                                              size: 15,
                                              color: colors.tertiary,
                                            ),
                                            const SizedBox(width: 6),
                                            Expanded(
                                              child: Text(
                                                comp.name,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: theme
                                                    .textTheme
                                                    .titleSmall
                                                    ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                              ),
                                            ),
                                            expertToggle,
                                            if (cardCanEdit) ...[
                                              IconButton(
                                                visualDensity:
                                                    VisualDensity.compact,
                                                icon: const Icon(
                                                  Icons.edit_outlined,
                                                  size: 15,
                                                ),
                                                onPressed: () => _editComponent(
                                                  existing: comp,
                                                ),
                                              ),
                                              IconButton(
                                                visualDensity:
                                                    VisualDensity.compact,
                                                icon: const Icon(
                                                  Icons.delete_outline,
                                                  size: 15,
                                                ),
                                                onPressed: () =>
                                                    _deleteComponent(comp),
                                              ),
                                            ],
                                          ],
                                        ),
                                        if (compMod != null)
                                          ReverseSpecModerationBadge(
                                            entry: compMod,
                                            showQuickApprove: cardCanEdit,
                                            onModerate: cardCanEdit
                                                ? (
                                                    status, {
                                                    reviewerNote,
                                                  }) => _moderateArtifact(
                                                    ReverseSpecArtifactKind
                                                        .c4Component,
                                                    comp.id,
                                                    status,
                                                    reviewerNote: reviewerNote,
                                                  )
                                                : null,
                                          ),
                                        Text(
                                          cardIsLight
                                              ? '[${comp.kind.shortLabel}]'
                                              : '[${comp.kind.label}${comp.technology.isEmpty ? '' : ' · ${comp.technology}'}]',
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                                color: colors.tertiary,
                                              ),
                                        ),
                                        if (cardIsExpert)
                                          Text(
                                            'id: ${comp.id}',
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                                  fontFamily: 'monospace',
                                                  fontSize: 10,
                                                  color:
                                                      colors.onSurfaceVariant,
                                                ),
                                          ),
                                        if (!cardIsLight &&
                                            comp.description.isNotEmpty)
                                          Text(
                                            comp.description,
                                            maxLines: cardIsExpert ? null : 2,
                                            overflow: cardIsExpert
                                                ? TextOverflow.visible
                                                : TextOverflow.ellipsis,
                                            style: theme.textTheme.bodySmall,
                                          ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            );
          }(),
      ],
    );
  }

  Widget _buildExternalSystemsBand(BuildContext context, ColorScheme colors) {
    final theme = Theme.of(context);
    final canEdit = SpecForgePrismScope.of(context).canEdit;
    final externals = _filteredContainers
        .where((c) => c.kind.isExternal)
        .toList();
    if (externals.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.errorContainer.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.error.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Text(
            'Systèmes Externes (${externals.length})',
            style: theme.textTheme.labelLarge?.copyWith(
              color: colors.error,
              fontWeight: FontWeight.w700,
            ),
          ),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final ext in externals)
                Builder(
                  builder: (context) {
                    final extMod = widget.catalog.reverseSpecModeration
                        .entryFor(ReverseSpecArtifactKind.c4Container, ext.id);
                    final extStyle = moderationCardDecoration(extMod, colors);
                    final chip = InputChip(
                      key: ValueKey('c4-ext-container-${ext.id}'),
                      backgroundColor: extStyle.cardBg,
                      side: extStyle.cardBorder != null
                          ? BorderSide(
                              color: extStyle.cardBorder!,
                              width: extStyle.borderWidth,
                            )
                          : null,
                      avatar: const Icon(Icons.public_rounded, size: 16),
                      label: Text(
                        '${ext.name}${ext.technology.isEmpty ? '' : ' (${ext.technology})'}',
                      ),
                      onPressed: canEdit
                          ? () => _editContainer(existing: ext)
                          : null,
                      onDeleted: canEdit ? () => _deleteContainer(ext) : null,
                    );
                    if (extMod == null) return chip;
                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 4,
                      children: [
                        chip,
                        ReverseSpecModerationBadge(
                          entry: extMod,
                          showQuickApprove: canEdit,
                          onModerate: canEdit
                              ? (status, {reviewerNote}) => _moderateArtifact(
                                  ReverseSpecArtifactKind.c4Container,
                                  ext.id,
                                  status,
                                  reviewerNote: reviewerNote,
                                )
                              : null,
                        ),
                      ],
                    );
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _C4ActorDialog extends StatefulWidget {
  const _C4ActorDialog({this.existing});
  final C4Actor? existing;

  @override
  State<_C4ActorDialog> createState() => _C4ActorDialogState();
}

class _C4ActorDialogState extends State<_C4ActorDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _descCtrl;
  late bool _isExternal;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.existing?.name ?? '');
    _descCtrl = TextEditingController(text: widget.existing?.description ?? '');
    _isExternal = widget.existing?.isExternal ?? false;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.existing == null ? 'Nouvel acteur C4' : 'Modifier l’acteur C4',
    ),
    content: SizedBox(
      width: 440,
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 12,
          children: [
            TextFormField(
              key: const ValueKey('c4-actor-name-field'),
              controller: _nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Nom de l’acteur *',
                hintText: 'Ex. Client Final, Opérateur',
              ),
              validator: (v) => (v == null || v.trim().length < 2)
                  ? 'Au moins 2 caractères requis.'
                  : null,
            ),
            TextFormField(
              controller: _descCtrl,
              minLines: 2,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Description / Rôle'),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Acteur externe (Person_Ext)'),
              value: _isExternal,
              onChanged: (v) => setState(() => _isExternal = v),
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
      FilledButton(
        key: const ValueKey('c4-actor-save-btn'),
        onPressed: () {
          if (!_formKey.currentState!.validate()) return;
          Navigator.of(context).pop(
            C4Actor(
              id: widget.existing?.id ?? 'actor_${shortid.generate()}',
              name: _nameCtrl.text.trim(),
              description: _descCtrl.text.trim(),
              isExternal: _isExternal,
              linkedPersonaName: widget.existing?.linkedPersonaName ?? '',
            ),
          );
        },
        child: const Text('Enregistrer'),
      ),
    ],
  );
}

class _C4ContainerDialog extends StatefulWidget {
  const _C4ContainerDialog({required this.catalog, this.existing});

  final DomainCatalog catalog;
  final C4ContainerNode? existing;

  @override
  State<_C4ContainerDialog> createState() => _C4ContainerDialogState();
}

class _C4ContainerDialogState extends State<_C4ContainerDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _techCtrl;
  late final TextEditingController _descCtrl;
  late C4ContainerKind _kind;
  String? _bcId;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    _nameCtrl = TextEditingController(text: ex?.name ?? '');
    _techCtrl = TextEditingController(text: ex?.technology ?? '');
    _descCtrl = TextEditingController(text: ex?.description ?? '');
    _kind = ex?.kind ?? C4ContainerKind.apiService;
    _bcId = ex?.boundedContextId;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _techCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bcs = widget.catalog.boundedContexts;
    return AlertDialog(
      title: Text(
        widget.existing == null
            ? 'Nouveau conteneur C4'
            : 'Modifier le conteneur C4',
      ),
      content: SizedBox(
        width: 480,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 12,
            children: [
              TextFormField(
                key: const ValueKey('c4-container-name-field'),
                controller: _nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nom du conteneur *',
                  hintText: 'Ex. Orders DB, Kafka Broker, Orders API',
                ),
                validator: (v) => (v == null || v.trim().length < 2)
                    ? 'Au moins 2 caractères requis.'
                    : null,
              ),
              DropdownButtonFormField<C4ContainerKind>(
                isExpanded: true,
                initialValue: _kind,
                decoration: const InputDecoration(labelText: 'Type C4'),
                items: [
                  for (final k in C4ContainerKind.values)
                    DropdownMenuItem(
                      value: k,
                      child: Text(k.label, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _kind = v);
                },
              ),
              TextFormField(
                controller: _techCtrl,
                decoration: const InputDecoration(
                  labelText: 'Technologie',
                  hintText: 'Ex. PostgreSQL 16, Spring Boot, Flutter Web',
                ),
              ),
              if (bcs.isNotEmpty)
                DropdownButtonFormField<String?>(
                  isExpanded: true,
                  initialValue: bcs.any((b) => b.id == _bcId) ? _bcId : null,
                  decoration: const InputDecoration(
                    labelText: 'Bounded Context parent (System Boundary)',
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text(
                        'Aucun (Transverse / Externe)',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    for (final bc in bcs)
                      DropdownMenuItem<String?>(
                        value: bc.id,
                        child: Text(bc.name, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) => setState(() => _bcId = v),
                ),
              TextFormField(
                controller: _descCtrl,
                minLines: 2,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Description'),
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
        FilledButton(
          key: const ValueKey('c4-container-save-btn'),
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.of(context).pop(
              C4ContainerNode(
                id: widget.existing?.id ?? 'c4_${shortid.generate()}',
                name: _nameCtrl.text.trim(),
                technology: _techCtrl.text.trim(),
                kind: _kind,
                description: _descCtrl.text.trim(),
                boundedContextId: _bcId,
                linkedMicroserviceId: widget.existing?.linkedMicroserviceId,
              ),
            );
          },
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}

class _C4RelationDialog extends StatefulWidget {
  const _C4RelationDialog({required this.nodes, this.existing});

  final Map<String, String> nodes;
  final C4Relation? existing;

  @override
  State<_C4RelationDialog> createState() => _C4RelationDialogState();
}

class _C4RelationDialogState extends State<_C4RelationDialog> {
  final _formKey = GlobalKey<FormState>();
  late String _sourceId;
  late String _targetId;
  late final TextEditingController _labelCtrl;
  late final TextEditingController _techCtrl;
  late bool _isAsync;

  @override
  void initState() {
    super.initState();
    final keys = widget.nodes.keys.toList();
    _sourceId = widget.existing?.sourceId ?? keys.first;
    _targetId =
        widget.existing?.targetId ?? (keys.length > 1 ? keys[1] : keys.first);
    _labelCtrl = TextEditingController(text: widget.existing?.label ?? '');
    _techCtrl = TextEditingController(text: widget.existing?.technology ?? '');
    _isAsync = widget.existing?.isAsync ?? false;
  }

  @override
  void dispose() {
    _labelCtrl.dispose();
    _techCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.existing == null ? 'Nouveau flux C4' : 'Modifier le flux C4',
    ),
    content: SizedBox(
      width: 480,
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 12,
          children: [
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _sourceId,
              decoration: const InputDecoration(labelText: 'Source *'),
              items: [
                for (final e in widget.nodes.entries)
                  DropdownMenuItem(
                    value: e.key,
                    child: Text(e.value, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _sourceId = v);
              },
            ),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _targetId,
              decoration: const InputDecoration(labelText: 'Cible *'),
              items: [
                for (final e in widget.nodes.entries)
                  DropdownMenuItem(
                    value: e.key,
                    child: Text(e.value, overflow: TextOverflow.ellipsis),
                  ),
              ],
              validator: (v) =>
                  v == _sourceId ? 'Choisissez une cible distincte.' : null,
              onChanged: (v) {
                if (v != null) setState(() => _targetId = v);
              },
            ),
            TextFormField(
              controller: _labelCtrl,
              decoration: const InputDecoration(
                labelText: 'Interaction / Action *',
                hintText: 'Ex. Soumet une commande, Lit/Écrit',
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Libellé requis.' : null,
            ),
            TextFormField(
              controller: _techCtrl,
              decoration: const InputDecoration(
                labelText: 'Protocole / Technologie',
                hintText: 'Ex. HTTPS / JSON, Kafka, SQL / TCP',
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Flux asynchrone'),
              value: _isAsync,
              onChanged: (v) => setState(() => _isAsync = v),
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
      FilledButton(
        onPressed: () {
          if (!_formKey.currentState!.validate()) return;
          Navigator.of(context).pop(
            C4Relation(
              id: widget.existing?.id ?? 'c4rel_${shortid.generate()}',
              sourceId: _sourceId,
              targetId: _targetId,
              label: _labelCtrl.text.trim(),
              technology: _techCtrl.text.trim(),
              isAsync: _isAsync,
            ),
          );
        },
        child: const Text('Enregistrer'),
      ),
    ],
  );
}

class _C4ComponentDialog extends StatefulWidget {
  const _C4ComponentDialog({required this.containers, this.existing});

  final List<C4ContainerNode> containers;
  final C4ComponentNode? existing;

  @override
  State<_C4ComponentDialog> createState() => _C4ComponentDialogState();
}

class _C4ComponentDialogState extends State<_C4ComponentDialog> {
  final _formKey = GlobalKey<FormState>();
  late String _containerId;
  late C4ComponentKind _kind;
  late final TextEditingController _nameCtrl;
  late final TextEditingController _techCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _respCtrl;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    _containerId = ex?.containerId ?? widget.containers.first.id;
    _kind = ex?.kind ?? C4ComponentKind.module;
    _nameCtrl = TextEditingController(text: ex?.name ?? '');
    _techCtrl = TextEditingController(text: ex?.technology ?? '');
    _descCtrl = TextEditingController(text: ex?.description ?? '');
    _respCtrl = TextEditingController(
      text: ex?.responsibilities.join(', ') ?? '',
    );
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _techCtrl.dispose();
    _descCtrl.dispose();
    _respCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.existing == null
          ? 'Nouveau composant C4 (L3)'
          : 'Modifier le composant C4 (L3)',
    ),
    content: SizedBox(
      width: 480,
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 12,
            children: [
              DropdownButtonFormField<String>(
                key: const ValueKey('c4-component-container-field'),
                isExpanded: true,
                initialValue: widget.containers.any((c) => c.id == _containerId)
                    ? _containerId
                    : widget.containers.first.id,
                decoration: const InputDecoration(
                  labelText: 'Conteneur C4 parent (L2) *',
                ),
                items: [
                  for (final c in widget.containers)
                    DropdownMenuItem(
                      value: c.id,
                      child: Text(c.name, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _containerId = v);
                },
              ),
              TextFormField(
                key: const ValueKey('c4-component-name-field'),
                controller: _nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nom du composant *',
                  hintText: 'Ex. OrderController, OrderAggregate',
                ),
                validator: (v) => (v == null || v.trim().length < 2)
                    ? 'Au moins 2 caractères requis.'
                    : null,
              ),
              DropdownButtonFormField<C4ComponentKind>(
                isExpanded: true,
                initialValue: _kind,
                decoration: const InputDecoration(labelText: 'Catégorie L3'),
                items: [
                  for (final k in C4ComponentKind.values)
                    DropdownMenuItem(
                      value: k,
                      child: Text(k.label, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _kind = v);
                },
              ),
              TextFormField(
                controller: _techCtrl,
                decoration: const InputDecoration(
                  labelText: 'Technologie / Pattern',
                  hintText: 'Ex. NestJS Controller, Hexagonal Aggregate',
                ),
              ),
              TextFormField(
                controller: _descCtrl,
                minLines: 2,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Description'),
              ),
              TextFormField(
                controller: _respCtrl,
                decoration: const InputDecoration(
                  labelText: 'Responsabilités (séparées par des virgules)',
                  hintText: 'Ex. validateOrder, publishOrderSubmitted',
                ),
              ),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Annuler'),
      ),
      FilledButton(
        key: const ValueKey('c4-component-save-btn'),
        onPressed: () {
          if (!_formKey.currentState!.validate()) return;
          Navigator.of(context).pop(
            C4ComponentNode(
              id: widget.existing?.id ?? 'c4comp_${shortid.generate()}',
              containerId: _containerId,
              name: _nameCtrl.text.trim(),
              technology: _techCtrl.text.trim(),
              kind: _kind,
              description: _descCtrl.text.trim(),
              linkedContractId: widget.existing?.linkedContractId,
              linkedUseCaseId: widget.existing?.linkedUseCaseId,
              responsibilities: _respCtrl.text
                  .split(',')
                  .map((s) => s.trim())
                  .where((s) => s.isNotEmpty)
                  .toList(),
            ),
          );
        },
        child: const Text('Enregistrer'),
      ),
    ],
  );
}
