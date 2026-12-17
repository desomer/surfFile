/// Vues de consultation détaillée d'un objet métier en lecture seule
/// ([BusinessObjectReadOnlyDetailView] et [BusinessObjectReadOnlyExamplesView]),
/// reproduisant l'arborescence, l'inspecteur hiérarchique et les exemples JSON
/// de l'étape « Objets métier » du wizard de spécification.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../../../models/business_object_spec.dart';
import '../../../models/domain_catalog.dart';
import '../../../models/spec_forge_page_visibility.dart';
import '../../../models/spec_forge_project.dart';
import '../../../models/value_object_spec.dart';
import '../../../services/business_object_diff_analyzer.dart';
import '../../../services/business_object_examples_builder.dart';
import '../../../services/business_object_operations.dart';
import '../../../services/spec_forge_controller.dart';
import '../../../services/spec_schema_dsl_bridge.dart';
import '../../spec_forge_prism_scope.dart';
import '../../spec_split_handle.dart';
import 'business_object_inspector_panes.dart';
import 'business_object_tree_models.dart';

/// Vue maître-détail en lecture seule d'un [BusinessObjectSpec] combinant
/// l'arborescence hiérarchique des attributs/relations (`SuperTreeView`) à
/// gauche et l'inspecteur complet ([BusinessObjectInspectorPane] ou
/// [AttributeInspectorPane]) à droite.
class BusinessObjectReadOnlyDetailView extends StatefulWidget {
  /// Construit la vue détaillée en lecture seule pour [object].
  const BusinessObjectReadOnlyDetailView({
    required this.project,
    required this.object,
    required this.controller,
    this.diffBundle,
    this.onOpenDiffDialog,
    super.key,
  });

  /// Projet parent contenant les références croisées et préférences.
  final SpecForgeProject project;

  /// Objet métier inspecté.
  final BusinessObjectSpec object;

  /// Contrôleur principal (catalogue de domaines, Value Objects, préférences).
  final SpecForgeController controller;

  /// Comparatif multi-sources optionnel de [object].
  final ObjectMultiSourceDiffBundle? diffBundle;

  /// Callback ouvrant le comparatif multi-sources détaillé.
  final VoidCallback? onOpenDiffDialog;

  @override
  State<BusinessObjectReadOnlyDetailView> createState() =>
      _BusinessObjectReadOnlyDetailViewState();
}

class _BusinessObjectReadOnlyDetailViewState
    extends State<BusinessObjectReadOnlyDetailView> {
  static const String _repoId = 'promote_obj_tree';

  final GlobalKey _splitRowKey = GlobalKey();
  late final JsonRepositoryStore _treeRepoStore;
  bool _repoRegistered = false;

  double _treePaneFraction = 0.36;
  double _dragOffset = SpecSplitHandle.width / 2;

  List<Map<String, Object?>> _childNodes = const <Map<String, Object?>>[];
  Map<String, BusinessObjectTreeSelectionTarget> _targetsByNodePath =
      const <String, BusinessObjectTreeSelectionTarget>{};
  String? _selectedNodePath;
  List<String> _selectedAttributePath = const <String>[];
  String? _treeBuildError;

  SpecForgeProject? _lastSyncedProject;
  BusinessObjectSpec? _lastSyncedObject;
  DomainCatalog? _lastSyncedCatalog;

  @override
  void initState() {
    super.initState();
    _treeRepoStore = JsonRepositoryStore(
      Directory(
        '${Directory.systemTemp.path}${Platform.pathSeparator}ssf_promote_tree',
      ),
    );
    _syncTreeData(resetSelection: true);
  }

  void _clearTreeSelection() {
    if (!_repoRegistered) return;
    _treeRepoStore.bindingOf(_repoId).array('nodes').clear();
  }

  void _selectTreeNodeInStore(String? nodePath) {
    if (!_repoRegistered) return;
    final binding = _treeRepoStore.bindingOf(_repoId).array('nodes');
    if (nodePath == null || nodePath.isEmpty) {
      binding.clear();
      return;
    }
    final match = RegExp(r'^nodes\[(\d+)\]').firstMatch(nodePath);
    final rootIndex = match != null ? int.parse(match.group(1)!) : 0;
    binding.select(const [], rootIndex, nodePath: nodePath);
  }

  @override
  void didUpdateWidget(covariant BusinessObjectReadOnlyDetailView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final objectChanged = oldWidget.object.id != widget.object.id;
    if (objectChanged ||
        !identical(oldWidget.object, widget.object) ||
        !identical(oldWidget.project, widget.project) ||
        !identical(_lastSyncedCatalog, widget.controller.domainCatalog)) {
      _syncTreeData(resetSelection: objectChanged);
    }
  }

  @override
  void dispose() {
    _treeRepoStore.dispose();
    super.dispose();
  }

  List<ResolvedValueObject> _resolveValueObjects() {
    final catalog = widget.controller.domainCatalog;
    final resolved = <ResolvedValueObject>[];
    final seenIds = <String>{};
    final seenTech = <String>{};
    for (final vo in catalog.sharedValueObjects) {
      if (seenIds.add(vo.id) && seenTech.add(vo.technicalName.toLowerCase())) {
        resolved.add(
          ResolvedValueObject(spec: vo, scope: ValueObjectScope.shared),
        );
      }
    }
    for (final domain in catalog.domains) {
      for (final vo in domain.valueObjects) {
        if (seenIds.add(vo.id) && seenTech.add(vo.technicalName.toLowerCase())) {
          resolved.add(
            ResolvedValueObject(
              spec: vo,
              scope: ValueObjectScope.domain,
              domainId: domain.id,
            ),
          );
        }
      }
    }
    return resolved;
  }

  void _syncTreeData({required bool resetSelection}) {
    _lastSyncedProject = widget.project;
    _lastSyncedObject = widget.object;
    _lastSyncedCatalog = widget.controller.domainCatalog;

    final resolvedVos = _resolveValueObjects();
    final voSpecs = [for (final r in resolvedVos) r.spec];

    List<Map<String, Object?>> children = const <Map<String, Object?>>[];
    try {
      final roots = SpecSchemaDslBridge.buildTreeNodes(
        widget.project,
        valueObjects: voSpecs,
      );
      final match = roots
          .where((r) => (r['objectId'] as String?) == widget.object.id)
          .firstOrNull;
      final rawChildren = match?['children'];
      if (rawChildren is List) {
        children = [
          for (final c in rawChildren)
            if (c is Map<String, Object?>) c,
        ];
      }
      _treeBuildError = null;
    } on FormatException catch (e) {
      _treeBuildError = e.message;
      children = const <Map<String, Object?>>[];
    }

    final targets = <String, BusinessObjectTreeSelectionTarget>{};
    void indexNode(Map<String, Object?> node, String nodePath) {
      final rawAttrPath = node['attributePath'];
      final attrPath = rawAttrPath is List
          ? [for (final s in rawAttrPath) '$s']
          : const <String>[];
      targets[nodePath] = BusinessObjectTreeSelectionTarget(
        nodePath: nodePath,
        objectId: widget.object.id,
        relationId: (node['relationId'] as String?) ?? '',
        attributePath: attrPath,
        isRootObject: false,
        isRelation: ((node['relationId'] as String?) ?? '').isNotEmpty,
        isArray: node['isArray'] == true,
        isRequired: node['isRequired'] == true,
        attrType: (node['attrType'] as String?) ?? '',
        totalAttributes: (node['totalAttributes'] as int?) ?? 0,
        estimatedMaxRows: node['estimatedMaxRows'] as int?,
        typeIcon: (node['typeIcon'] as String?) ?? 'value',
        displayType: (node['displayType'] as String?) ?? '',
        displayName: (node['displayName'] as String?) ?? '',
        businessName: (node['businessName'] as String?) ?? '',
        businessType: (node['businessType'] as String?) ?? '',
      );
      final subChildren = node['children'];
      if (subChildren is List) {
        for (var j = 0; j < subChildren.length; j++) {
          final sub = subChildren[j];
          if (sub is Map<String, Object?>) {
            indexNode(sub, '$nodePath.children[$j]');
          }
        }
      }
    }

    for (var i = 0; i < children.length; i++) {
      indexNode(children[i], 'nodes[$i]');
    }

    _childNodes = children;
    _targetsByNodePath = targets;

    if (!_repoRegistered) {
      _treeRepoStore.registerRepository(
        RepositoryImpl(id: _repoId, json: <String, Object?>{'nodes': children}),
      );
      _repoRegistered = true;
    } else {
      unawaited(_treeRepoStore.replaceArray(_repoId, 'nodes', children));
    }

    if (resetSelection) {
      _selectedNodePath = null;
      _selectedAttributePath = const <String>[];
      _clearTreeSelection();
    } else if (_selectedAttributePath.isNotEmpty) {
      final found = BusinessObjectOperations.findAttributeByPath(
        widget.object.attributes,
        _selectedAttributePath,
      );
      if (found == null) {
        _selectedNodePath = null;
        _selectedAttributePath = const <String>[];
        _clearTreeSelection();
      }
    }
  }

  void _selectRootObject() {
    _clearTreeSelection();
    setState(() {
      _selectedNodePath = null;
      _selectedAttributePath = const <String>[];
    });
  }

  void _selectAttributePath(List<String> attrPath) {
    final matchedEntry = _targetsByNodePath.entries
        .where((e) => listEquals(e.value.attributePath, attrPath))
        .firstOrNull;
    _selectTreeNodeInStore(matchedEntry?.key);
    setState(() {
      _selectedAttributePath = List<String>.unmodifiable(attrPath);
      _selectedNodePath = matchedEntry?.key;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!identical(_lastSyncedProject, widget.project) ||
        !identical(_lastSyncedObject, widget.object) ||
        !identical(_lastSyncedCatalog, widget.controller.domainCatalog)) {
      _syncTreeData(resetSelection: _lastSyncedObject?.id != widget.object.id);
    }

    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final object = widget.object;
    final resolvedVos = _resolveValueObjects();
    final primaryReport = widget.diffBundle?.primaryReport;
    final selectedAttr = _selectedAttributePath.isEmpty
        ? null
        : BusinessObjectOperations.findAttributeByPath(
            object.attributes,
            _selectedAttributePath,
          );
    final selectedAttrDiff = _selectedAttributePath.isEmpty
        ? null
        : primaryReport?.entryForAttributePath(_selectedAttributePath);

    return JsonRepositoryScope(
      store: _treeRepoStore,
      child: LayoutBuilder(
        builder: (context, constraints) {
          const dividerWidth = SpecSplitHandle.width;
          const minTreeWidth = 210.0;
          const minInspectorWidth = 280.0;
          final availableWidth = (constraints.maxWidth - dividerWidth).clamp(
            0.0,
            double.infinity,
          );
          final treeWidth = availableWidth <= minTreeWidth + minInspectorWidth
              ? availableWidth * _treePaneFraction
              : (availableWidth * _treePaneFraction).clamp(
                  minTreeWidth,
                  availableWidth - minInspectorWidth,
                );

          return Row(
            key: _splitRowKey,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                key: const ValueKey('promote-object-tree-pane'),
                width: treeWidth,
                child: _buildTreePane(
                  context: context,
                  theme: theme,
                  colors: colors,
                  object: object,
                  treeWidth: treeWidth,
                ),
              ),
              SpecSplitHandle(
                key: const ValueKey('promote-object-detail-split-handle'),
                onDoubleTap: () => setState(() => _treePaneFraction = 0.36),
                onHorizontalDragDown: (details) {
                  final box =
                      _splitRowKey.currentContext?.findRenderObject()
                          as RenderBox?;
                  if (box != null) {
                    final localX = box.globalToLocal(details.globalPosition).dx;
                    _dragOffset = (localX - treeWidth).clamp(
                      0.0,
                      SpecSplitHandle.width,
                    );
                  } else {
                    _dragOffset = SpecSplitHandle.width / 2;
                  }
                },
                onHorizontalDragUpdate: (details) {
                  final box =
                      _splitRowKey.currentContext?.findRenderObject()
                          as RenderBox?;
                  if (box == null || availableWidth <= 0) return;
                  final localX = box.globalToLocal(details.globalPosition).dx;
                  final nextWidth = localX - _dragOffset;
                  final minFrac = availableWidth > minTreeWidth + minInspectorWidth
                      ? (minTreeWidth / availableWidth)
                      : 0.22;
                  final maxFrac = availableWidth > minTreeWidth + minInspectorWidth
                      ? ((availableWidth - minInspectorWidth) / availableWidth)
                      : 0.65;
                  setState(() {
                    _treePaneFraction = (nextWidth / availableWidth).clamp(
                      minFrac,
                      maxFrac,
                    );
                  });
                },
              ),
              Expanded(
                key: const ValueKey('promote-object-inspector-pane'),
                child: selectedAttr != null
                    ? AttributeInspectorPane(
                        key: ValueKey(
                          'promote-attr-inspector-${object.id}-${_selectedAttributePath.join('.')}',
                        ),
                        project: widget.project,
                        object: object,
                        attribute: selectedAttr,
                        attributePath: _selectedAttributePath,
                        readOnly: true,
                        availableValueObjects: resolvedVos,
                        attributeDiffEntry: selectedAttrDiff,
                        diffReferenceLabel: primaryReport?.target.label,
                        onOpenDiffDialog: widget.onOpenDiffDialog,
                        onBackToObject: _selectRootObject,
                        onSelectChildAttribute: (child) =>
                            _selectAttributePath(<String>[
                              ..._selectedAttributePath,
                              child.id,
                            ]),
                      )
                    : BusinessObjectInspectorPane(
                        key: ValueKey('promote-obj-inspector-${object.id}'),
                        project: widget.project,
                        object: object,
                        controller: widget.controller,
                        readOnly: true,
                        diffBundle: widget.diffBundle,
                        onOpenDiffDialog: widget.onOpenDiffDialog,
                        onSelectAttribute: (attr) =>
                            _selectAttributePath(<String>[attr.id]),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildTreePane({
    required BuildContext context,
    required ThemeData theme,
    required ColorScheme colors,
    required BusinessObjectSpec object,
    required double treeWidth,
  }) {
    final isRootSelected = _selectedAttributePath.isEmpty;
    final headerColumnWidth = ((treeWidth - 36) * 0.58).clamp(110.0, 210.0);

    return Container(
      color: colors.surfaceContainerLowest,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
            child: Text(
              'Structure de l’objet',
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
            child: Material(
              color: isRootSelected
                  ? colors.primaryContainer.withValues(alpha: 0.45)
                  : colors.surfaceContainerLow,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: BorderSide(
                  color: isRootSelected
                      ? colors.primary
                      : colors.outlineVariant,
                  width: isRootSelected ? 1.4 : 1.0,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: ValueKey('promote-object-tree-root-${object.id}'),
                onTap: _selectRootObject,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 9,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        object.aggregateRoot
                            ? Icons.hub_rounded
                            : Icons.data_object_rounded,
                        size: 17,
                        color: isRootSelected
                            ? colors.primary
                            : colors.onSurfaceVariant,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              object.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              '${object.technicalName} · ${object.totalAttributeCount} attr.'
                              '${object.relations.isEmpty ? '' : ' · ${object.relations.length} rel.'}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colors.onSurfaceVariant,
                                fontFamily: 'monospace',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: _treeBuildError != null
                ? _buildFallbackAttributesList(theme, colors, object)
                : (_childNodes.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(
                              'Aucun attribut ni relation défini sur cet objet.',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                        )
                      : SingleChildScrollView(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 6,
                          ),
                          child: SuperTreeView(
                            key: ValueKey('promote-object-tree-${object.id}'),
                            id: 'promote-object-tree-${object.id}',
                            renderToken:
                                '${object.id}:${object.totalAttributeCount}:${_selectedNodePath ?? ''}',
                            scrollPhysics: const NeverScrollableScrollPhysics(),
                            showScrollbar: false,
                            config: SuperTreeViewConfig(
                              binding: const JsonTextBinding(
                                repositoryId: _repoId,
                                path: 'nodes',
                              ),
                              rowHeight: 34,
                              headerSize: headerColumnWidth,
                              indent: 16,
                              initiallyExpanded: true,
                              showConnectors: true,
                              emptyText: 'Aucun attribut défini',
                              placements: const {
                                SuperTreeViewConfig.headerZone: ['header'],
                                SuperTreeViewConfig.dataZone: ['data'],
                              },
                            ),
                            onNodeSelected: (nodePath) {
                              final meta = _targetsByNodePath[nodePath];
                              if (meta == null || meta.attributePath.isEmpty) {
                                _selectRootObject();
                                return;
                              }
                              setState(() {
                                _selectedNodePath = nodePath;
                                _selectedAttributePath =
                                    List<String>.unmodifiable(
                                      meta.attributePath,
                                    );
                              });
                            },
                            header: Builder(
                              builder: (cellCtx) {
                                final cellTheme = Theme.of(cellCtx);
                                final cellColors = cellTheme.colorScheme;
                                final cellPrism =
                                    SpecForgePrismScope.of(cellCtx);
                                final showTech =
                                    !cellPrism.infoLevel.isLight &&
                                    SpecForgePageVisibilityScope.isNotionVisible(
                                      cellCtx,
                                      descriptor: SpecForgePageVisibilityCatalog
                                          .specWizard,
                                      notionId: SpecWizardNotions
                                          .objectsTechnicalNamesSchema,
                                    );
                                final listScope =
                                    JsonListScope.maybeOf(cellCtx);
                                final meta = listScope?.nodePath != null
                                    ? _targetsByNodePath[listScope!.nodePath!]
                                    : null;
                                final visual = visualForBusinessObjectNode(
                                  meta,
                                  cellColors,
                                  cellTheme.brightness,
                                  showTechnicalInfo: showTech,
                                );
                                final labelText = showTech
                                    ? (meta?.displayName.isNotEmpty == true
                                          ? meta!.displayName
                                          : (meta?.businessName ?? ''))
                                    : (meta?.businessName.isNotEmpty == true
                                          ? meta!.businessName
                                          : (meta?.displayName ?? ''));
                                return Row(
                                  children: [
                                    Icon(
                                      visual.icon,
                                      size: 15,
                                      color: visual.fgColor,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        labelText,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: cellTheme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: cellColors.onSurface,
                                              fontWeight:
                                                  (meta?.isRelation == true ||
                                                      meta?.attrType ==
                                                          'object' ||
                                                      meta?.isArray == true)
                                                  ? FontWeight.w600
                                                  : FontWeight.w400,
                                            ),
                                      ),
                                    ),
                                    if (meta?.isRequired == true)
                                      Padding(
                                        padding: const EdgeInsets.only(left: 3),
                                        child: Text(
                                          '*',
                                          style: TextStyle(
                                            color: cellColors.error,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ),
                                  ],
                                );
                              },
                            ),
                            data: Builder(
                              builder: (cellCtx) {
                                final cellTheme = Theme.of(cellCtx);
                                final cellColors = cellTheme.colorScheme;
                                final cellPrism =
                                    SpecForgePrismScope.of(cellCtx);
                                final showTech =
                                    !cellPrism.infoLevel.isLight &&
                                    SpecForgePageVisibilityScope.isNotionVisible(
                                      cellCtx,
                                      descriptor: SpecForgePageVisibilityCatalog
                                          .specWizard,
                                      notionId: SpecWizardNotions
                                          .objectsTechnicalNamesSchema,
                                    );
                                final listScope =
                                    JsonListScope.maybeOf(cellCtx);
                                final meta = listScope?.nodePath != null
                                    ? _targetsByNodePath[listScope!.nodePath!]
                                    : null;
                                final visual = visualForBusinessObjectNode(
                                  meta,
                                  cellColors,
                                  cellTheme.brightness,
                                  showTechnicalInfo: showTech,
                                );
                                final typeText = showTech
                                    ? (meta?.displayType ?? '')
                                    : (meta?.businessType.isNotEmpty == true
                                          ? meta!.businessType
                                          : (meta?.displayType ?? ''));
                                if (typeText.isEmpty) {
                                  return const SizedBox.shrink();
                                }
                                return Align(
                                  alignment: Alignment.centerRight,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: visual.bgColor,
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: visual.borderColor,
                                      ),
                                    ),
                                    child: Text(
                                      typeText,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: visual.fgColor,
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w600,
                                        fontFamily: showTech
                                            ? 'monospace'
                                            : null,
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        )),
          ),
        ],
      ),
    );
  }

  Widget _buildFallbackAttributesList(
    ThemeData theme,
    ColorScheme colors,
    BusinessObjectSpec object,
  ) {
    final rows = <Widget>[];
    void walk(List<BusinessAttribute> attrs, List<String> prefix, int depth) {
      for (final attr in attrs) {
        final path = <String>[...prefix, attr.id];
        final isSelected = listEquals(path, _selectedAttributePath);
        rows.add(
          ListTile(
            dense: true,
            selected: isSelected,
            contentPadding: EdgeInsets.only(
              left: 12.0 + depth * 14.0,
              right: 10,
            ),
            onTap: () => _selectAttributePath(path),
            title: Text(
              attr.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
            trailing: Text(
              attr.isArray
                  ? '${attr.type.dslKeyword}[]'
                  : attr.type.dslKeyword,
              style: theme.textTheme.labelSmall?.copyWith(
                fontFamily: 'monospace',
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
        );
        if (attr.children.isNotEmpty) {
          walk(attr.children, path, depth + 1);
        }
      }
    }

    walk(object.attributes, const <String>[], 0);
    return ListView(children: rows);
  }
}

/// Vue en lecture seule des exemples JSON générés et validés par JSON Schema
/// pour un [BusinessObjectSpec] donné.
class BusinessObjectReadOnlyExamplesView extends StatelessWidget {
  /// Construit la vue d'exemples JSON pour [object].
  const BusinessObjectReadOnlyExamplesView({
    required this.project,
    required this.object,
    required this.controller,
    super.key,
  });

  /// Projet parent.
  final SpecForgeProject project;

  /// Objet métier ciblé.
  final BusinessObjectSpec object;

  /// Contrôleur principal.
  final SpecForgeController controller;

  BusinessObjectExampleBundle? _buildBundle() {
    final catalog = controller.domainCatalog;
    final voSpecs = <ValueObjectSpec>[];
    final voScopes = <String, ValueObjectScope>{};
    final seenIds = <String>{};
    final seenTech = <String>{};
    for (final vo in catalog.sharedValueObjects) {
      if (seenIds.add(vo.id) && seenTech.add(vo.technicalName.toLowerCase())) {
        voSpecs.add(vo);
        voScopes[vo.id] = ValueObjectScope.shared;
      }
    }
    for (final domain in catalog.domains) {
      for (final vo in domain.valueObjects) {
        if (seenIds.add(vo.id) && seenTech.add(vo.technicalName.toLowerCase())) {
          voSpecs.add(vo);
          voScopes[vo.id] = ValueObjectScope.domain;
        }
      }
    }
    final all = BusinessObjectExamplesBuilder.buildAll(
      project,
      exampleCount: 4,
      modelPreferencesOverride: controller.modelPreferences,
      valueObjects: voSpecs,
      valueObjectScopes: voScopes,
    );
    return all.where((b) => b.object.id == object.id).firstOrNull;
  }

  static String _formatCell(Object? value) {
    if (value == null) return '—';
    if (value is String) return value;
    if (value is num || value is bool) return '$value';
    return jsonEncode(value);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final bundle = _buildBundle();
    if (bundle == null) {
      return Center(
        child: Text(
          'Aucun exemple JSON disponible pour cet objet.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      );
    }

    final prettyJson = const JsonEncoder.withIndent(
      '  ',
    ).convert(bundle.document);
    final rawRows = bundle.document[bundle.collectionKey];
    final rows = rawRows is List
        ? [
            for (final item in rawRows)
              if (item is Map<String, Object?>) item,
          ]
        : const <Map<String, Object?>>[];
    final columns = rows.isEmpty
        ? const <String>[]
        : rows.first.keys.take(6).toList();
    final isValid = bundle.validation.isValid;

    return ListView(
      key: ValueKey('promote-object-examples-${object.id}'),
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Collection « ${bundle.collectionKey} » (${rows.length} exemples)',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: (isValid ? Colors.green : colors.error).withValues(
                      alpha: isDark ? 0.22 : 0.12,
                    ),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: (isValid ? Colors.green : colors.error).withValues(
                        alpha: 0.45,
                      ),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 4,
                    children: [
                      Icon(
                        isValid
                            ? Icons.check_circle_outline_rounded
                            : Icons.error_outline_rounded,
                        size: 14,
                        color: isValid
                            ? (isDark
                                  ? Colors.green.shade200
                                  : Colors.green.shade800)
                            : colors.error,
                      ),
                      Text(
                        isValid
                            ? 'JSON Schema valide'
                            : '${bundle.validation.issues.length} anomalie(s)',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: isValid
                              ? (isDark
                                    ? Colors.green.shade200
                                    : Colors.green.shade800)
                              : colors.error,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            OutlinedButton.icon(
              key: ValueKey('promote-examples-copy-${object.id}'),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: prettyJson));
                ScaffoldMessenger.maybeOf(context)
                  ?..hideCurrentSnackBar()
                  ..showSnackBar(
                    const SnackBar(
                      content: Text('Exemples JSON copiés dans le presse-papiers.'),
                      behavior: SnackBarBehavior.floating,
                      duration: Duration(seconds: 2),
                    ),
                  );
              },
              icon: const Icon(Icons.copy_rounded, size: 15),
              label: const Text('Copier le JSON'),
            ),
          ],
        ),
        if (rows.isNotEmpty && columns.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              color: colors.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: colors.outlineVariant),
            ),
            clipBehavior: Clip.antiAlias,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingRowHeight: 36,
                dataRowMinHeight: 34,
                dataRowMaxHeight: 42,
                horizontalMargin: 12,
                columnSpacing: 18,
                columns: [
                  for (final col in columns)
                    DataColumn(
                      label: Text(
                        col,
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
                rows: [
                  for (final row in rows)
                    DataRow(
                      cells: [
                        for (final col in columns)
                          DataCell(
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 220),
                              child: Text(
                                _formatCell(row[col]),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall,
                              ),
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: SelectableText(
            prettyJson,
            style: theme.textTheme.bodySmall?.copyWith(
              fontFamily: 'monospace',
              height: 1.45,
            ),
          ),
        ),
      ],
    );
  }
}
