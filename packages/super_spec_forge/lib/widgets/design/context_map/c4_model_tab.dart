/// Onglet « Modèle C4 » de l'atelier d'urbanisme : visualisation interactive
/// C4 Niveau 1 (System Context) et C4 Niveau 2 (Container Diagram), gestion
/// CRUD des acteurs, conteneurs et flux, et aperçu Mermaid C4 ([C4ModelTab]).
library;

import 'package:material_ui/material_ui.dart';
import 'package:shortid/shortid.dart';

import '../../../models/c4_architecture_spec.dart';
import '../../../models/domain_catalog.dart';
import 'capability_map_tab.dart' show strategicTypeColor;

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
    this.onPreviewMermaid,
    super.key,
  });

  /// Catalogue courant.
  final DomainCatalog catalog;

  /// Callback de persistance du catalogue mis à jour.
  final Future<void> Function(DomainCatalog next) onCatalogChanged;

  /// Callback ouvrant l'aperçu Mermaid / Markdown C4.
  final VoidCallback? onPreviewMermaid;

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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final nodesById = _allNodeOptions();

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
                segments: const [
                  ButtonSegment(
                    value: _C4Level.systemContext,
                    icon: Icon(Icons.public_outlined, size: 16),
                    label: Text('L1 · System Context'),
                  ),
                  ButtonSegment(
                    value: _C4Level.containerDiagram,
                    icon: Icon(Icons.view_in_ar_outlined, size: 16),
                    label: Text('L2 · Container Diagram'),
                  ),
                  ButtonSegment(
                    value: _C4Level.componentDiagram,
                    icon: Icon(Icons.extension_outlined, size: 16),
                    label: Text('L3 · Component Diagram'),
                  ),
                ],
                selected: {_level},
                onSelectionChanged: (s) => setState(() => _level = s.first),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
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
                if (_level == _C4Level.systemContext)
                  _buildSystemContextBoard(context, colors)
                else if (_level == _C4Level.containerDiagram)
                  _buildContainerDiagramBoard(context, colors)
                else
                  _buildComponentDiagramBoard(context, colors),

                // Systèmes externes
                _buildExternalSystemsBand(context, colors),

                // Liste des flux C4
                Card(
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
                          'Flux & Interactions C4 (${_c4.relations.length})',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (_c4.relations.isEmpty)
                          Text(
                            'Aucun flux C4 déclaré. Cliquez sur « + Flux C4 » ou « Synchroniser ».',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          )
                        else
                          for (final rel in _c4.relations)
                            ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(
                                rel.isAsync
                                    ? Icons.bolt_rounded
                                    : Icons.sync_alt_rounded,
                                size: 18,
                                color: colors.primary,
                              ),
                              title: Text(
                                '${nodesById[rel.sourceId] ?? rel.sourceId} → '
                                '${nodesById[rel.targetId] ?? rel.targetId}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                '${rel.label}'
                                '${rel.technology.isEmpty ? '' : ' [${rel.technology}]'}'
                                '${rel.isAsync ? ' · Async' : ''}',
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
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
                                    onPressed: () => _deleteRelation(rel),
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
      ],
    );
  }

  Widget _buildActorsBand(BuildContext context, ColorScheme colors) {
    final theme = Theme.of(context);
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
            'Acteurs / Personas (${_c4.actors.length})',
            style: theme.textTheme.labelLarge?.copyWith(
              color: colors.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (_c4.actors.isEmpty)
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
              children: [
                for (final actor in _c4.actors)
                  InputChip(
                    key: ValueKey('c4-actor-${actor.id}'),
                    avatar: Icon(
                      actor.isExternal
                          ? Icons.person_outline
                          : Icons.badge_outlined,
                      size: 16,
                    ),
                    label: Text(
                      '${actor.name}${actor.isExternal ? ' (Externe)' : ''}',
                    ),
                    onPressed: () => _editActor(existing: actor),
                    onDeleted: () => _deleteActor(actor),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildSystemContextBoard(BuildContext context, ColorScheme colors) {
    final theme = Theme.of(context);
    final bcs = widget.catalog.boundedContexts;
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
                    child: Card(
                      elevation: 0,
                      margin: EdgeInsets.zero,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(
                          color: strategicTypeColor(bc.strategicType, colors),
                          width: 1.5,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 4,
                          children: [
                            Text(
                              '[System · ${bc.strategicType.label}]',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: strategicTypeColor(
                                  bc.strategicType,
                                  colors,
                                ),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              bc.name,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (bc.ownerTeam.isNotEmpty)
                              Text(
                                'Owner Team : ${bc.ownerTeam}',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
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
    final internalContainers = _c4.containers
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
                  child: Card(
                    key: ValueKey('c4-container-${c.id}'),
                    elevation: 0,
                    margin: EdgeInsets.zero,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                      side: BorderSide(color: colors.outlineVariant),
                    ),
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
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(Icons.edit_outlined, size: 15),
                                onPressed: () => _editContainer(existing: c),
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
                          ),
                          Text(
                            '[${c.kind.label}${c.technology.isEmpty ? '' : ' · ${c.technology}'}]',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.primary,
                            ),
                          ),
                          if (c.description.isNotEmpty)
                            Text(
                              c.description,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall,
                            ),
                        ],
                      ),
                    ),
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
    final containers = _c4.containers;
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
            final comps = _c4.components
                .where((c) => c.containerId == container.id)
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
                            child: Card(
                              key: ValueKey('c4-component-${comp.id}'),
                              elevation: 0,
                              margin: EdgeInsets.zero,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                                side: BorderSide(color: colors.outlineVariant),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(10),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  spacing: 4,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(
                                          _iconForC4ComponentKind(comp.kind),
                                          size: 15,
                                          color: colors.tertiary,
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: Text(
                                            comp.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.titleSmall
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w700,
                                                ),
                                          ),
                                        ),
                                        IconButton(
                                          visualDensity: VisualDensity.compact,
                                          icon: const Icon(
                                            Icons.edit_outlined,
                                            size: 15,
                                          ),
                                          onPressed: () =>
                                              _editComponent(existing: comp),
                                        ),
                                        IconButton(
                                          visualDensity: VisualDensity.compact,
                                          icon: const Icon(
                                            Icons.delete_outline,
                                            size: 15,
                                          ),
                                          onPressed: () =>
                                              _deleteComponent(comp),
                                        ),
                                      ],
                                    ),
                                    Text(
                                      '[${comp.kind.label}${comp.technology.isEmpty ? '' : ' · ${comp.technology}'}]',
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(color: colors.tertiary),
                                    ),
                                    if (comp.description.isNotEmpty)
                                      Text(
                                        comp.description,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodySmall,
                                      ),
                                  ],
                                ),
                              ),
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
    final externals = _c4.containers.where((c) => c.kind.isExternal).toList();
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
            children: [
              for (final ext in externals)
                InputChip(
                  avatar: const Icon(Icons.public_rounded, size: 16),
                  label: Text(
                    '${ext.name}${ext.technology.isEmpty ? '' : ' (${ext.technology})'}',
                  ),
                  onPressed: () => _editContainer(existing: ext),
                  onDeleted: () => _deleteContainer(ext),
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
                initialValue: _kind,
                decoration: const InputDecoration(labelText: 'Type C4'),
                items: [
                  for (final k in C4ContainerKind.values)
                    DropdownMenuItem(value: k, child: Text(k.label)),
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
                  initialValue: bcs.any((b) => b.id == _bcId) ? _bcId : null,
                  decoration: const InputDecoration(
                    labelText: 'Bounded Context parent (System Boundary)',
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('Aucun (Transverse / Externe)'),
                    ),
                    for (final bc in bcs)
                      DropdownMenuItem<String?>(
                        value: bc.id,
                        child: Text(bc.name),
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
              initialValue: _sourceId,
              decoration: const InputDecoration(labelText: 'Source *'),
              items: [
                for (final e in widget.nodes.entries)
                  DropdownMenuItem(value: e.key, child: Text(e.value)),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _sourceId = v);
              },
            ),
            DropdownButtonFormField<String>(
              initialValue: _targetId,
              decoration: const InputDecoration(labelText: 'Cible *'),
              items: [
                for (final e in widget.nodes.entries)
                  DropdownMenuItem(value: e.key, child: Text(e.value)),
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
                    DropdownMenuItem(value: c.id, child: Text(c.name)),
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
                initialValue: _kind,
                decoration: const InputDecoration(labelText: 'Catégorie L3'),
                items: [
                  for (final k in C4ComponentKind.values)
                    DropdownMenuItem(value: k, child: Text(k.label)),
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
