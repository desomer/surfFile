/// Atelier de l'étape 4 : Objets métiers structurés affichés par repository
/// (`ListView` dépliable avec `SuperTreeView` embarqué), inspecteur hiérarchique
/// et éditeur [CodeEditor] YAML ([BusinessObjectsEditorView]).
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/rendering.dart' show RenderSliver;
import 'package:highlight/languages/yaml.dart' as yaml_lang;
import 'package:material_ui/material_ui.dart';
import 'package:shortid/shortid.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_schema_dsl/super_schema_dsl.dart';

import '../../models/business_object_model_preferences.dart';
import '../../models/business_object_spec.dart';
import '../../models/domain_catalog.dart';
import '../../models/feature_object_sync_baseline.dart';
import '../../models/glossary_governance.dart';
import '../../models/implementation_state.dart';
import '../../models/reverse_spec_moderation.dart';
import '../../models/spec_forge_page_visibility.dart';
import '../../models/spec_forge_project.dart';
import '../../models/spec_forge_stage.dart';
import '../../models/value_object_spec.dart';
import '../../services/business_object_diff_analyzer.dart';
import '../../services/business_object_operations.dart';
import '../../services/business_objects_workspace_cache.dart';
import '../../services/cross_feature_object_analyzer.dart';
import '../../services/exporters/spec_markdown_exporter.dart';
import '../../services/exporters/spec_super_designer_exporter.dart';
import '../../services/glossary_governance_analyzer.dart';
import '../../services/project_wizard_moderation_tracker.dart';
import '../../services/spec_forge_controller.dart';
import '../spec_chat_focus.dart';
import '../implementation_state_widgets.dart';
import '../project_from_domains_dialog.dart';
import '../project_wizard_moderation_widgets.dart';
import '../reverse_spec_moderation_badge.dart';
import '../spec_focus_highlight.dart';
import '../../services/spec_schema_dsl_bridge.dart';
import '../design/glossary_governance_guard_banner.dart';
import '../spec_anomaly_dialog.dart';
import '../spec_forge_prism_scope.dart';
import '../spec_split_handle.dart';
import 'attribute_constraints_editor.dart';
import 'business_object_diff_dialog.dart';
import 'business_objects/business_object_inspector_panes.dart';
import 'business_objects/business_object_tree_models.dart';
import 'business_objects/business_object_tree_tooltip_card.dart';
import 'business_objects_json_examples_view.dart';
import 'import_sync_business_objects_dialog.dart';
import 'json_schema_viewer_dialog.dart';
import 'markdown_viewer_dialog.dart';
import 'spec_forge_notions_help_dialog.dart';

/// Vue structurée à 4 onglets (« Objets », « Exemples JSON », « Repositories »
/// avec [SpecJsonSchemaViewerView], et « DSL » via [CodeEditor]).
class BusinessObjectsEditorView extends StatefulWidget {
  /// Crée la vue connectée au [controller].
  const BusinessObjectsEditorView({
    required this.controller,
    this.schemaViewerSurfaceBuilder,
    this.schemaBrowserLauncher,
    super.key,
  });

  /// Contrôleur principal.
  final SpecForgeController controller;

  /// Constructeur optionnel pour remplacer la WebView dans l'onglet « JSON Schema & Seed » (tests).
  final SpecMarkdownViewerSurfaceBuilder? schemaViewerSurfaceBuilder;

  /// Lanceur navigateur optionnel pour l'ouverture du `.html` généré (tests).
  final SpecMarkdownBrowserLauncher? schemaBrowserLauncher;

  @override
  State<BusinessObjectsEditorView> createState() =>
      _BusinessObjectsEditorViewState();
}

class _BusinessObjectsEditorViewState extends State<BusinessObjectsEditorView>
    with TickerProviderStateMixin {
  final GlobalKey _splitRowKey = GlobalKey();
  late final JsonRepositoryStore _treeRepoStore;
  final Map<String, String> _repoIdByObjectId = <String, String>{};
  final Set<String> _registeredRepoIds = <String>{};
  final Map<String, List<Map<String, Object?>>> _syncedNodesByRepoId =
      <String, List<Map<String, Object?>>>{};
  int _nextRepoSeq = 0;
  bool _onlyPendingModeration = false;
  final ValueNotifier<String> _yamlErrorNotifier = ValueNotifier<String>('');
  late final CodeEditorConfig _codeEditorConfig;
  late final TextEditingController _filterCtrl;
  late final ScrollController _treeScrollController;
  final Map<String, GlobalKey> _sliverKeyByObjectId = <String, GlobalKey>{};
  final Map<String, double> _headerExtentByObjectId = <String, double>{};
  int _scrollRequestSeq = 0;
  int _lastHandledHighlightRevision = 0;

  TabController? _tabController;
  final List<TabController> _pendingDisposeTabControllers = <TabController>[];
  String _yamlText = '';
  String? _lastSyncedProjectId;
  String? _lastSyncedFeatureId;
  String? _lastFocusedObjectId;
  List<String> _lastFocusedAttrPath = const <String>[];
  String _lastSyncedFilter = '';
  List<BusinessObjectSpec>? _lastSyncedObjects;
  DomainCatalog? _lastSyncedVoCatalog;
  List<RepoTreeEntry> _repoEntries = const <RepoTreeEntry>[];
  Map<String, RepoTreeEntry> _repoEntriesByObjectId =
      const <String, RepoTreeEntry>{};
  Map<String, ObjectMultiSourceDiffBundle> _diffBundles =
      const <String, ObjectMultiSourceDiffBundle>{};
  final Set<String> _expandedObjectIds = <String>{};
  String? _selectedObjectId;
  String? _selectedNodePath;
  bool _showFilterBar = false;
  bool _yamlDirty = false;
  bool _yamlNeedsSync = false;
  String? _treeBuildError;
  double _treePaneFraction = 5 / 11;
  double _treeDragOffset = SpecSplitHandle.width / 2;

  List<BusinessObjectSpec>? _cachedReposObjects;
  BusinessObjectModelPreferences? _cachedReposPrefs;
  DomainCatalog? _cachedReposVoCatalog;
  SuperDesignerExportBundle? _cachedReposBundle;

  BusinessObjectsWorkspaceCache get _workspaceCache =>
      widget.controller.businessObjectsCache;

  ({List<ValueObjectSpec> specs, Map<String, ValueObjectScope> scopes})
  _resolveWorkspaceValueObjects() =>
      _workspaceCache.resolveValueObjects(widget.controller.domainCatalog);

  SuperDesignerExportBundle _resolveRepositoriesBundle(
    SpecForgeProject project,
  ) {
    final prefs = widget.controller.modelPreferences;
    final catalog = widget.controller.domainCatalog;
    if (_cachedReposBundle != null &&
        listEquals(_cachedReposObjects, project.businessObjects) &&
        _cachedReposPrefs == prefs &&
        identical(_cachedReposVoCatalog, catalog)) {
      return _cachedReposBundle!;
    }
    final vos = _resolveWorkspaceValueObjects();
    final bundle = SpecSuperDesignerExporter.toRepositoriesBundle(
      project,
      modelPreferencesOverride: prefs,
      valueObjects: vos.specs,
      valueObjectScopes: vos.scopes,
    );
    _cachedReposObjects = project.businessObjects;
    _cachedReposPrefs = prefs;
    _cachedReposVoCatalog = catalog;
    _cachedReposBundle = bundle;
    return bundle;
  }

  FeatureCrossObjectReport _resolveCrossReport(SpecForgeProject project) =>
      _workspaceCache.resolveCrossReport(project);

  BusinessObjectsDiffSnapshot _resolveDiffSnapshot(
    SpecForgeProject project,
    DomainCatalog domainCatalog,
  ) => _workspaceCache.resolveDiffSnapshot(
    project: project,
    domainCatalog: domainCatalog,
    modelPreferences: widget.controller.modelPreferences,
  );

  void _ensureRepoSynced(RepoTreeEntry entry) {
    final repoId = entry.repoId;
    if (!_registeredRepoIds.contains(repoId)) {
      _treeRepoStore.registerRepository(
        RepositoryImpl(
          id: repoId,
          json: <String, Object?>{'nodes': entry.childNodes},
        ),
      );
      _registeredRepoIds.add(repoId);
      _syncedNodesByRepoId[repoId] = entry.childNodes;
      return;
    }
    if (!identical(_syncedNodesByRepoId[repoId], entry.childNodes)) {
      _syncedNodesByRepoId[repoId] = entry.childNodes;
      unawaited(_treeRepoStore.replaceArray(repoId, 'nodes', entry.childNodes));
    }
  }

  void _ensureYamlSynced(SpecForgeProject project) {
    if (!_yamlNeedsSync || _yamlDirty) return;
    _yamlNeedsSync = false;
    final vos = _resolveWorkspaceValueObjects();
    _yamlText = SpecSchemaDslBridge.toYamlLight(
      project,
      valueObjects: vos.specs,
    );
    _yamlErrorNotifier.value = '';
    _codeEditorConfig.repaintCode();
  }

  String _repoIdForObject(String objectId) =>
      _repoIdByObjectId.putIfAbsent(objectId, () => 'repo_${_nextRepoSeq++}');

  TabController _ensureTabController(int length) {
    final current = _tabController;
    if (current != null && current.length == length) {
      return current;
    }
    final nextIndex = current == null
        ? 0
        : current.index.clamp(0, length - 1);
    final next = TabController(
      length: length,
      initialIndex: nextIndex,
      vsync: this,
    );
    _tabController = next;
    if (current != null) {
      _pendingDisposeTabControllers.add(current);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_pendingDisposeTabControllers.remove(current)) {
          current.dispose();
        }
      });
    }
    return next;
  }

  @override
  void initState() {
    super.initState();
    _treeScrollController = ScrollController();
    _filterCtrl = TextEditingController(
      text: widget.controller.businessObjectFilter,
    );
    _showFilterBar = widget.controller.businessObjectFilter.trim().isNotEmpty;
    _codeEditorConfig = CodeEditorConfig(
      mode: yaml_lang.yaml,
      type: 'yaml',
      getText: () => _yamlText,
      onChange: (String value, CodeEditorConfig _) {
        _yamlText = value;
        _yamlDirty = true;
        var err = '';
        try {
          Yaml2JsonSchemasParser().parse(value);
        } on FormatException catch (e) {
          err = e.message;
        }
        _yamlErrorNotifier.value = err;
      },
      notifError: _yamlErrorNotifier,
      useLargeTextViewer: false,
    );
    _treeRepoStore = JsonRepositoryStore(
      Directory(
        '${Directory.systemTemp.path}${Platform.pathSeparator}ssf_tree',
      ),
    );
    _syncFromProject(widget.controller.project, forceYaml: true);
  }

  @override
  void didUpdateWidget(BusinessObjectsEditorView oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncFromProject(widget.controller.project);
  }

  @override
  void reassemble() {
    super.reassemble();
    _workspaceCache.clear();
    _syncFromProject(widget.controller.project, forceTree: true);
  }

  @override
  void dispose() {
    for (final ctrl in _pendingDisposeTabControllers) {
      ctrl.dispose();
    }
    _pendingDisposeTabControllers.clear();
    _tabController?.dispose();
    _treeScrollController.dispose();
    _filterCtrl.dispose();
    _yamlErrorNotifier.dispose();
    _treeRepoStore.dispose();
    super.dispose();
  }

  void _clearTreeSelections({String? exceptObjectId}) {
    for (final entry in _repoEntries) {
      if (entry.object.id == exceptObjectId) continue;
      if (_registeredRepoIds.contains(entry.repoId)) {
        _treeRepoStore.bindingOf(entry.repoId).array('nodes').clear();
      }
    }
  }

  void _selectTreeNodeInStore(String repoId, String? nodePath) {
    if (!_registeredRepoIds.contains(repoId)) return;
    final binding = _treeRepoStore.bindingOf(repoId).array('nodes');
    if (nodePath == null || nodePath.isEmpty) {
      binding.clear();
      return;
    }
    final match = RegExp(r'^nodes\[(\d+)\]').firstMatch(nodePath);
    final rootIndex = match != null ? int.parse(match.group(1)!) : 0;
    binding.select(const [], rootIndex, nodePath: nodePath);
  }

  GlobalKey _sliverKeyForObject(String objectId) =>
      _sliverKeyByObjectId.putIfAbsent(objectId, GlobalKey.new);

  List<RepoTreeEntry> _visibleRepoEntries(SpecForgeProject project) {
    if (!_onlyPendingModeration) return _repoEntries;
    final mod = projectPrunedModeration(project);
    if (mod.pendingCountForKinds(
          ProjectWizardModerationTracker.businessObjectsKinds,
        ) ==
        0) {
      return _repoEntries;
    }
    return [
      for (final entry in _repoEntries)
        if (mod.hasPendingFor(
          ReverseSpecArtifactKind.businessObject,
          entry.object.id,
        ))
          entry,
    ];
  }

  int _countTreeNodes(List<Map<String, Object?>> nodes) {
    var count = 0;
    for (final node in nodes) {
      count++;
      final children = node['children'];
      if (children is List) {
        count += _countTreeNodes([
          for (final c in children)
            if (c is Map<String, Object?>) c,
        ]);
      }
    }
    return count;
  }

  BusinessObjectSpec? _resolveTreeNodeTargetObject({
    required SpecForgeProject project,
    required BusinessObjectSpec object,
    required BusinessObjectTreeSelectionTarget? meta,
  }) {
    if (meta == null) return null;
    if (meta.isRelation && meta.relationId.isNotEmpty) {
      final rel = object.relations
          .where((r) => r.id == meta.relationId)
          .firstOrNull;
      if (rel != null && rel.targetObjectId.trim().isNotEmpty) {
        return project.findBusinessObject(rel.targetObjectId);
      }
    }
    if (meta.attributePath.isNotEmpty) {
      final attr = BusinessObjectOperations.findAttributeByPath(
        object.attributes,
        meta.attributePath,
      );
      if (attr != null && attr.referenceObjectId.trim().isNotEmpty) {
        return project.findBusinessObject(attr.referenceObjectId);
      }
    }
    return null;
  }

  void _openAndScrollToObject(String objectId) {
    final project = widget.controller.project;
    if (project == null) return;
    final target = project.findBusinessObject(objectId);
    if (target == null) return;
    final targetId = target.id;

    if (!_repoEntriesByObjectId.containsKey(targetId) &&
        widget.controller.businessObjectFilter.trim().isNotEmpty) {
      _filterCtrl.clear();
      widget.controller.setBusinessObjectFilter('');
    }
    if (_onlyPendingModeration &&
        projectPrunedModeration(project).pendingCountForKinds(
              ProjectWizardModerationTracker.businessObjectsKinds,
            ) >
            0 &&
        !projectPrunedModeration(project).hasPendingFor(
          ReverseSpecArtifactKind.businessObject,
          targetId,
        )) {
      _onlyPendingModeration = false;
    }

    _clearTreeSelections();
    _lastFocusedObjectId = targetId;
    _lastFocusedAttrPath = const <String>[];
    widget.controller.focusBusinessSelection(objectId: targetId);
    widget.controller.triggerFocusHighlight('object:$targetId');
    _lastHandledHighlightRevision = widget.controller.focusHighlightRevision;
    setState(() {
      _selectedObjectId = targetId;
      _selectedNodePath = null;
      if (widget.controller.modelPreferences.singleExpandedBusinessObject) {
        _expandedObjectIds.clear();
      }
      _expandedObjectIds.add(targetId);
    });
    if (_tabController != null && _tabController!.index != 0) {
      _tabController!.animateTo(0);
    }
    _scheduleScrollToObject(targetId);
  }

  void _scheduleScrollToObject(String targetId) {
    final requestId = ++_scrollRequestSeq;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || requestId != _scrollRequestSeq) return;
      unawaited(_scrollToObjectInList(targetId, requestId: requestId));
    });
  }

  Future<void> _scrollToObjectInList(
    String targetId, {
    required int requestId,
  }) async {
    if (!mounted || requestId != _scrollRequestSeq) return;
    if (!_treeScrollController.hasClients) return;
    final project = widget.controller.project;
    if (project == null) return;
    final visibleEntries = _visibleRepoEntries(project);
    final targetIndex = visibleEntries.indexWhere(
      (e) => e.object.id == targetId,
    );
    if (targetIndex < 0) return;

    double computeTargetOffset() {
      if (targetIndex == 0) return 0.0;
      final targetRo = _sliverKeyByObjectId[targetId]
          ?.currentContext
          ?.findRenderObject();
      if (targetRo is RenderSliver &&
          targetRo.attached &&
          targetRo.geometry != null &&
          targetRo.geometry!.paintExtent > 0) {
        return targetRo.constraints.precedingScrollExtent;
      }
      var offset = 0.0;
      for (var i = 0; i < targetIndex; i++) {
        final entry = visibleEntries[i];
        final id = entry.object.id;
        final isExp = _expandedObjectIds.contains(id);
        final headerH =
            _headerExtentByObjectId[id] ??
            RepoStickyHeaderDelegate.headerHeight;
        if (!isExp) {
          offset += headerH + 8.0;
          continue;
        }
        final ro = _sliverKeyByObjectId[id]?.currentContext?.findRenderObject();
        if (ro is RenderSliver && ro.attached && ro.geometry != null) {
          offset += ro.geometry!.scrollExtent;
        } else {
          final rows = _countTreeNodes(entry.childNodes);
          offset += headerH + 8.0 + (rows == 0 ? 44.0 : 8.0 + rows * 34.0);
        }
      }
      return offset;
    }

    final position = _treeScrollController.position;
    final initialTarget = computeTargetOffset().clamp(
      0.0,
      position.maxScrollExtent,
    );
    if ((initialTarget - _treeScrollController.offset).abs() > 1.0) {
      await _treeScrollController.animateTo(
        initialTarget,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }

    if (!mounted || requestId != _scrollRequestSeq) return;
    if (!_treeScrollController.hasClients) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || requestId != _scrollRequestSeq) return;
      if (!_treeScrollController.hasClients) return;
      final targetRo = _sliverKeyByObjectId[targetId]
          ?.currentContext
          ?.findRenderObject();
      if (targetRo is RenderSliver &&
          targetRo.attached &&
          targetRo.geometry != null) {
        final pos = _treeScrollController.position;
        final exactOffset = targetRo.constraints.precedingScrollExtent.clamp(
          0.0,
          pos.maxScrollExtent,
        );
        if ((exactOffset - _treeScrollController.offset).abs() > 2.0) {
          unawaited(
            _treeScrollController.animateTo(
              exactOffset,
              duration: const Duration(milliseconds: 140),
              curve: Curves.easeOut,
            ),
          );
        }
      }
    });
  }

  static bool _sameObjectInstances(
    List<BusinessObjectSpec>? a,
    List<BusinessObjectSpec> b,
  ) {
    if (a == null) return false;
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!identical(a[i], b[i])) return false;
    }
    return true;
  }

  void _syncFromProject(
    SpecForgeProject? project, {
    bool forceYaml = false,
    bool forceTree = false,
  }) {
    if (project == null) return;
    final projectChanged =
        _lastSyncedProjectId != project.id ||
        _lastSyncedFeatureId != project.activeFeatureId;
    final focusedId = widget.controller.focusedObjectId;
    final focusedAttrPath = widget.controller.focusedAttributePath;
    final rawFilter = widget.controller.businessObjectFilter;
    final filterChanged = rawFilter != _lastSyncedFilter;
    final focusChanged =
        (focusedId != null &&
            focusedId.isNotEmpty &&
            focusedId != _lastFocusedObjectId) ||
        !listEquals(focusedAttrPath, _lastFocusedAttrPath);
    final voCatalogChanged = !identical(
      _lastSyncedVoCatalog,
      widget.controller.domainCatalog,
    );

    if (!forceYaml &&
        !forceTree &&
        !projectChanged &&
        !focusChanged &&
        !filterChanged &&
        !voCatalogChanged &&
        _sameObjectInstances(_lastSyncedObjects, project.businessObjects)) {
      return;
    }

    if (projectChanged) {
      _yamlDirty = false;
    }
    _lastSyncedProjectId = project.id;
    _lastSyncedFeatureId = project.activeFeatureId;
    _lastSyncedObjects = project.businessObjects;
    _lastSyncedVoCatalog = widget.controller.domainCatalog;
    _lastSyncedFilter = rawFilter;
    if (_filterCtrl.text != rawFilter) {
      _filterCtrl.text = rawFilter;
      _filterCtrl.selection = TextSelection.collapsed(
        offset: rawFilter.length,
      );
    }
    if (rawFilter.trim().isNotEmpty) {
      _showFilterBar = true;
    }
    if (focusedId != null && focusedId.isNotEmpty) {
      _lastFocusedObjectId = focusedId;
    }
    _lastFocusedAttrPath = List<String>.unmodifiable(focusedAttrPath);

    final vos = _resolveWorkspaceValueObjects();
    final resolvedAliases = SpecSuperDesignerExporter.resolveRepositoryAliases(
      project,
    );

    List<Map<String, Object?>> rootNodes = const <Map<String, Object?>>[];
    try {
      rootNodes = SpecSchemaDslBridge.buildTreeNodes(
        project,
        valueObjects: vos.specs,
      );
      _treeBuildError = null;
    } on FormatException catch (e) {
      _treeBuildError = e.message;
      rootNodes = const <Map<String, Object?>>[];
    }

    final rootByObjectId = <String, Map<String, Object?>>{};
    for (final root in rootNodes) {
      final objId = (root['objectId'] as String?) ?? '';
      if (objId.isNotEmpty) {
        rootByObjectId[objId] = root;
      }
    }

    final lowerFilter = rawFilter.trim().toLowerCase();
    final entries = <RepoTreeEntry>[];
    for (var i = 0; i < project.businessObjects.length; i++) {
      final obj = project.businessObjects[i];
      final repoAlias =
          resolvedAliases[obj.id] ?? SpecSuperDesignerExporter.repoAliasFor(obj);

      final rootNode =
          rootByObjectId[obj.id] ?? (i < rootNodes.length ? rootNodes[i] : null);
      final rawChildren = rootNode?['children'];
      final allChildren = rawChildren is List
          ? [
              for (final child in rawChildren)
                if (child is Map<String, Object?>) child,
            ]
          : const <Map<String, Object?>>[];

      final objMatchesFilter =
          lowerFilter.isEmpty ||
          obj.name.toLowerCase().contains(lowerFilter) ||
          obj.technicalName.toLowerCase().contains(lowerFilter) ||
          repoAlias.toLowerCase().contains(lowerFilter) ||
          obj.description.toLowerCase().contains(lowerFilter);

      final filteredChildren = lowerFilter.isEmpty
          ? allChildren
          : BusinessObjectOperations.filterTreeNodes(allChildren, lowerFilter);

      if (lowerFilter.isNotEmpty &&
          !objMatchesFilter &&
          filteredChildren.isEmpty) {
        continue;
      }

      final children = (lowerFilter.isNotEmpty && filteredChildren.isNotEmpty)
          ? filteredChildren
          : allChildren;

      final targets = <String, BusinessObjectTreeSelectionTarget>{};
      void indexNode(Map<String, Object?> node, String nodePath) {
        final rawAttrPath = node['attributePath'];
        final attrPath = rawAttrPath is List
            ? [for (final s in rawAttrPath) '$s']
            : const <String>[];
        targets[nodePath] = BusinessObjectTreeSelectionTarget(
          nodePath: nodePath,
          objectId: obj.id,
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

      for (var c = 0; c < children.length; c++) {
        indexNode(children[c], 'nodes[$c]');
      }

      final repoId = _repoIdForObject(obj.id);
      if (_registeredRepoIds.contains(repoId) &&
          _expandedObjectIds.contains(obj.id)) {
        _syncedNodesByRepoId[repoId] = children;
        unawaited(_treeRepoStore.replaceArray(repoId, 'nodes', children));
      }

      entries.add(
        RepoTreeEntry(
          object: obj,
          repoId: repoId,
          repoAlias: repoAlias,
          isSchemaValid: true,
          schemaIssueCount: 0,
          schemaAnomalies: const <SpecAnomalyCauseItem>[],
          childNodes: children,
          targetsByNodePath: targets,
        ),
      );
    }

    _repoEntries = entries;
    _repoEntriesByObjectId = <String, RepoTreeEntry>{
      for (final e in entries) e.object.id: e,
    };

    final validObjectIds = {for (final e in entries) e.object.id};
    if (projectChanged) {
      _expandedObjectIds.clear();
      _selectedObjectId = null;
      _selectedNodePath = null;
    } else {
      _expandedObjectIds.removeWhere((id) => !validObjectIds.contains(id));
    }

    if (_selectedObjectId == null ||
        !validObjectIds.contains(_selectedObjectId)) {
      _selectedObjectId =
          entries.isNotEmpty ? entries.first.object.id : null;
      _selectedNodePath = null;
    }

    final singleExpanded =
        widget.controller.modelPreferences.singleExpandedBusinessObject;
    if (focusedId != null &&
        focusedId.isNotEmpty &&
        validObjectIds.contains(focusedId)) {
      _selectedObjectId = focusedId;
      if (singleExpanded) {
        _expandedObjectIds.clear();
      }
      _expandedObjectIds.add(focusedId);

      final focusedEntry = entries
          .where((e) => e.object.id == focusedId)
          .firstOrNull;
      if (focusedAttrPath.isNotEmpty && focusedEntry != null) {
        _ensureRepoSynced(focusedEntry);
        final matched = focusedEntry.targetsByNodePath.entries
            .where((e) => listEquals(e.value.attributePath, focusedAttrPath))
            .firstOrNull;
        _selectedNodePath = matched?.key;
        _clearTreeSelections(exceptObjectId: focusedId);
        if (matched != null) {
          _selectTreeNodeInStore(focusedEntry.repoId, matched.key);
        }
      } else {
        _selectedNodePath = null;
        _clearTreeSelections();
      }
    } else if (_expandedObjectIds.isEmpty && entries.isNotEmpty) {
      _expandedObjectIds.add(
        _selectedObjectId ?? entries.first.object.id,
      );
    }
    if (lowerFilter.isNotEmpty && entries.isNotEmpty) {
      if (singleExpanded) {
        if (_expandedObjectIds.isEmpty) {
          _expandedObjectIds.add(entries.first.object.id);
        }
      } else {
        for (final entry in entries) {
          if (entry.childNodes.isNotEmpty) {
            _expandedObjectIds.add(entry.object.id);
          }
        }
      }
    }
    if (singleExpanded && _expandedObjectIds.length > 1) {
      final keepId = (_selectedObjectId != null &&
              _expandedObjectIds.contains(_selectedObjectId))
          ? _selectedObjectId!
          : _expandedObjectIds.first;
      _expandedObjectIds
        ..clear()
        ..add(keepId);
    }

    if (_selectedObjectId != null && _selectedNodePath != null) {
      final selectedEntry = entries
          .where((e) => e.object.id == _selectedObjectId)
          .firstOrNull;
      if (selectedEntry == null ||
          !selectedEntry.targetsByNodePath.containsKey(_selectedNodePath)) {
        _selectedNodePath = null;
      }
    }

    if (!_yamlDirty || forceYaml) {
      _yamlDirty = false;
      _yamlNeedsSync = true;
    }
  }

  Future<void> _applyYamlSource(SpecForgeProject project) async {
    final source = _yamlText;
    try {
      final parsedObjects = BusinessObjectOperations.applyYamlSource(
        source,
        existing: project.businessObjects,
      );
      _yamlErrorNotifier.value = '';
      setState(() {
        _yamlDirty = false;
      });
      await widget.controller.updateProject(
        project.copyWith(businessObjects: parsedObjects),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Schéma YAML appliqué aux objets métiers.'),
          ),
        );
      }
    } on FormatException catch (e) {
      _yamlErrorNotifier.value = e.message;
    } catch (e) {
      _yamlErrorNotifier.value = e.toString();
    }
  }

  Future<void> _openImportSyncDialog(
    BuildContext context, {
    ObjectSyncSourceKind? initialSourceKind,
    String? initialSourceFeatureId,
    String? initialSourceDomainId,
    String? preselectedObjectIdOrTechName,
  }) async {
    final result = await ImportSyncBusinessObjectsDialog.show(
      context,
      controller: widget.controller,
      initialSourceKind: initialSourceKind,
      initialSourceFeatureId: initialSourceFeatureId,
      initialSourceDomainId: initialSourceDomainId,
      preselectedObjectIdOrTechName: preselectedObjectIdOrTechName,
    );
    if (result == null || !context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(formatFeatureObjectSyncSummary(result))),
    );
  }

  Future<void> _openCrossFeatureImpactDialog(
    BuildContext context,
    SpecForgeProject project,
    List<ObjectCrossFeatureReport> reports, {
    String? focusedObjectName,
  }) async {
    final syncTarget = await CrossFeatureImpactDetailsDialog.show(
      context,
      project: project,
      reports: reports,
      focusedObjectName: focusedObjectName,
    );
    if (syncTarget == null || !context.mounted) return;
    await _openImportSyncDialog(
      context,
      initialSourceKind: ObjectSyncSourceKind.feature,
      initialSourceFeatureId: syncTarget.featureId,
      preselectedObjectIdOrTechName: syncTarget.objectIdOrTechName,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[
        widget.controller,
        _workspaceCache,
      ]),
      builder: (context, _) {
        final project = widget.controller.project;
        if (project == null) return const SizedBox.shrink();
        _syncFromProject(project);

        final singleExpanded =
            widget.controller.modelPreferences.singleExpandedBusinessObject;
        if (singleExpanded && _expandedObjectIds.length > 1) {
          final keepId = (_selectedObjectId != null &&
                  _expandedObjectIds.contains(_selectedObjectId))
              ? _selectedObjectId!
              : _expandedObjectIds.first;
          _expandedObjectIds
            ..clear()
            ..add(keepId);
        }

        final theme = Theme.of(context);
        final colors = theme.colorScheme;
        final isDark = theme.brightness == Brightness.dark;
        final objects = project.businessObjects;
        final crossReport = _resolveCrossReport(project);
        final hasSiblingObjects = project.allFeatures.any(
          (f) =>
              f.id != project.activeFeatureId &&
              !f.effectiveStatus.isExcluded &&
              f.businessObjects.isNotEmpty,
        );
        final hasDesignContracts = widget.controller.domainCatalog.domains.any(
          (d) => d.contracts?.groups.any((g) => g.children.isNotEmpty) ?? false,
        );
        final canImportOrSync = hasSiblingObjects || hasDesignContracts;
        final canAddExisting =
            hasDesignContracts &&
            !widget.controller.isSending &&
            !widget.controller.isActiveFeatureLocked;
        final prism = SpecForgePrismScope.of(context);
        final isLight = prism.infoLevel.isLight;
        final canEdit = prism.canEdit;
        final showRepositoriesTab =
            !isLight &&
            SpecForgePageVisibilityScope.isNotionVisible(
              context,
              descriptor: SpecForgePageVisibilityCatalog.specWizard,
              notionId: SpecWizardNotions.objectsRepositoriesTab,
            );
        final showDslTab =
            !isLight &&
            SpecForgePageVisibilityScope.isNotionVisible(
              context,
              descriptor: SpecForgePageVisibilityCatalog.specWizard,
              notionId: SpecWizardNotions.objectsDslTab,
            );
        final showTechnicalInfo =
            !isLight &&
            SpecForgePageVisibilityScope.isNotionVisible(
              context,
              descriptor: SpecForgePageVisibilityCatalog.specWizard,
              notionId: SpecWizardNotions.objectsTechnicalNamesSchema,
            );
        final tabCount =
            2 + (showRepositoriesTab ? 1 : 0) + (showDslTab ? 1 : 0);
        final tabController = _ensureTabController(tabCount);
        final highlightTarget = widget.controller.focusHighlightTargetKey;
        final highlightRev = widget.controller.focusHighlightRevision;
        if (highlightTarget != null &&
            highlightTarget.startsWith('object:') &&
            highlightRev != _lastHandledHighlightRevision) {
          _lastHandledHighlightRevision = highlightRev;
          final targetId = highlightTarget.substring('object:'.length).trim();
          if (targetId.isNotEmpty) {
            if (tabController.index != 0) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted && _tabController == tabController) {
                  tabController.animateTo(0);
                }
              });
            }
            _scheduleScrollToObject(targetId);
          }
        }

        return JsonRepositoryScope(
          store: _treeRepoStore,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Objets métiers (${objects.length})',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (showTechnicalInfo)
                          Text(
                            'Règles : max 200 attributs/objet · max 200 lignes/tableau imbriqué · objet dédié au-delà',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const SpecForgeNotionsHelpButton(
                          stage: SpecForgeStage.businessObjects,
                        ),
                        Tooltip(
                          message: objects.isEmpty
                              ? 'Modélisez au moins un objet métier pour générer le diagramme Mermaid'
                              : 'Visualiser le modèle ER et les cycles de vie en Mermaid',
                          child: OutlinedButton.icon(
                            key: const ValueKey(
                              'spec-objects-visualize-mermaid-btn',
                            ),
                            onPressed: objects.isEmpty
                                ? null
                                : () => _openMermaidVisualizer(
                                    context,
                                    project,
                                  ),
                            icon: const Icon(
                              Icons.schema_outlined,
                              size: 16,
                            ),
                            label: const Text('Visualiser'),
                          ),
                        ),
                        if (canEdit) ...[
                          Tooltip(
                            message: canImportOrSync
                                ? 'Importer ou synchroniser en 3-voies depuis une autre Feature ou un domaine applicatif Design'
                                : 'Aucun objet dans une autre Feature ni contrat Design disponible',
                            child: OutlinedButton.icon(
                              key: const ValueKey(
                                'spec-objects-import-sync-btn',
                              ),
                              onPressed: canImportOrSync
                                  ? () => _openImportSyncDialog(context)
                                  : null,
                              icon: const Icon(
                                Icons.sync_alt_rounded,
                                size: 16,
                              ),
                              label: const Text('Importer / Synchroniser…'),
                            ),
                          ),
                          if (canAddExisting)
                            Tooltip(
                              message:
                                  'Reprendre des objets des domaines avec leurs '
                                  'règles et ce que les features livrées en '
                                  'savent, marqués « Existant »',
                              child: OutlinedButton.icon(
                                key: const ValueKey('spec-objects-add-existing'),
                                onPressed: () => showAddFromDomainsDialog(
                                  context,
                                  controller: widget.controller,
                                ),
                                icon: const Icon(Icons.hub_outlined, size: 16),
                                label: const Text('Ajouter de l’existant…'),
                              ),
                            ),
                          FilledButton.tonalIcon(
                            key: const ValueKey('spec-objects-add-root'),
                            onPressed: () => _editObjectDialog(
                              context,
                              project,
                              showTechnicalInfo: showTechnicalInfo,
                            ),
                            icon: const Icon(Icons.add_rounded, size: 16),
                            label: const Text('Nouvel objet'),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              ProjectModerationBanner(
                bannerKey: const ValueKey('spec-objects-moderation-banner'),
                controller: widget.controller,
                kinds: ProjectWizardModerationTracker.businessObjectsKinds,
                onlyPendingFilter: _onlyPendingModeration,
                onToggleOnlyPending: (v) =>
                    setState(() => _onlyPendingModeration = v),
              ),
              TabBar(
                controller: tabController,
                tabs: [
                  const Tab(
                    key: ValueKey('spec-objects-tree-tab'),
                    text: 'Objets',
                  ),
                  const Tab(
                    key: ValueKey('spec-objects-examples-tab'),
                    text: 'Exemples JSON',
                  ),
                  if (showRepositoriesTab)
                    const Tab(
                      key: ValueKey('spec-objects-schema-tab'),
                      text: 'Repositories',
                    ),
                  if (showDslTab)
                    const Tab(
                      key: ValueKey('spec-objects-dsl-tab'),
                      text: 'DSL',
                    ),
                ],
              ),
              if (crossReport.warningObjectCount > 0)
                Container(
                  key: const ValueKey(
                    'spec-objects-cross-feature-warning-banner',
                  ),
                  margin: const EdgeInsets.fromLTRB(16, 8, 16, 2),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.amber.withValues(
                      alpha: isDark ? 0.18 : 0.13,
                    ),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: Colors.amber.withValues(
                        alpha: isDark ? 0.50 : 0.40,
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        size: 18,
                        color: isDark
                            ? Colors.amber.shade200
                            : Colors.amber.shade900,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '${crossReport.warningObjectCount} objet(s) présentent une divergence cassante '
                          'ou un impact RG/UX/QA vis-à-vis d’une feature Validée',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: isDark
                                ? Colors.amber.shade100
                                : Colors.amber.shade900,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      TextButton.icon(
                        key: const ValueKey(
                          'spec-objects-cross-feature-warning-details-btn',
                        ),
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: () => _openCrossFeatureImpactDialog(
                          context,
                          project,
                          crossReport.warnings,
                        ),
                        icon: const Icon(Icons.visibility_outlined, size: 15),
                        label: const Text('Voir les impacts'),
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: TabBarView(
                  controller: tabController,
                  children: [
                    KeyedSubtree(
                      key: const ValueKey('spec-objects-tree-tab-content'),
                      child: _buildTreeAndInspectorTab(
                        context,
                        project,
                        colors,
                        theme,
                        crossReport: crossReport,
                        canImportOrSync: canImportOrSync,
                        showTechnicalInfo: showTechnicalInfo,
                        canEdit: canEdit,
                      ),
                    ),
                    KeyedSubtree(
                      key: const ValueKey('spec-objects-examples-tab-content'),
                      child: Builder(
                        builder: (_) => _buildJsonExamplesTab(project),
                      ),
                    ),
                    if (showRepositoriesTab)
                      KeyedSubtree(
                        key: const ValueKey('spec-objects-schema-tab-content'),
                        child: Builder(
                          builder: (_) => _buildJsonSchemaAndSeedTab(project),
                        ),
                      ),
                    if (showDslTab)
                      KeyedSubtree(
                        key: const ValueKey('spec-objects-dsl-tab-content'),
                        child: Builder(
                          builder: (tabCtx) {
                            _ensureYamlSynced(project);
                            return _buildYamlSourceTab(
                              tabCtx,
                              project,
                              colors,
                              theme,
                              canEdit: canEdit,
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTreeAndInspectorTab(
    BuildContext context,
    SpecForgeProject project,
    ColorScheme colors,
    ThemeData theme, {
    required FeatureCrossObjectReport crossReport,
    required bool canImportOrSync,
    required bool showTechnicalInfo,
    required bool canEdit,
  }) {
    if (project.businessObjects.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Aucun objet métier pour l’instant.\nUtilisez le Domain Modeler à gauche ou cliquez sur « Nouvel objet ».',
                textAlign: TextAlign.center,
              ),
              if (canImportOrSync && canEdit) ...[
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  key: const ValueKey('spec-objects-empty-import-sync-btn'),
                  onPressed: () => _openImportSyncDialog(context),
                  icon: const Icon(Icons.download_rounded, size: 16),
                  label: const Text(
                    'Importer depuis une autre Feature / Design…',
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    if (_treeBuildError != null) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Card(
            key: const ValueKey('spec-objects-tree-error-card'),
            color: colors.errorContainer.withValues(alpha: 0.45),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.error_outline_rounded, color: colors.error),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Identifiant incompatible avec le DSL YAML',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: colors.onErrorContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _treeBuildError!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onErrorContainer,
                    ),
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    key: const ValueKey('spec-objects-normalize-ids-btn'),
                    onPressed: () => _normalizeAllIdentifiers(project),
                    icon: const Icon(Icons.auto_fix_high_rounded, size: 16),
                    label: const Text(
                      'Corriger automatiquement les identifiants',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final diffSnapshot = _resolveDiffSnapshot(
      project,
      widget.controller.domainCatalog,
    );
    final diffBundles = diffSnapshot.bundles;
    final syncStatuses = diffSnapshot.syncStatusByObjectId;
    final schemaValidations = _workspaceCache.resolveSchemaValidations(
      project: project,
      domainCatalog: widget.controller.domainCatalog,
      modelPreferences: widget.controller.modelPreferences,
    );
    _diffBundles = diffBundles;

    void openObjectDiffDialog(
      BuildContext dialogContext,
      BusinessObjectSpec obj, {
      ObjectMultiSourceDiffBundle? bundle,
      String? initialTargetKey,
    }) {
      unawaited(
        BusinessObjectDiffDialog.show(
          dialogContext,
          controller: widget.controller,
          project: project,
          object: obj,
          initialBundle: bundle ?? diffBundles[obj.id],
          initialTargetKey: initialTargetKey,
        ),
      );
    }

    final selectedEntry = _selectedObjectId != null
        ? _repoEntries
              .where((e) => e.object.id == _selectedObjectId)
              .firstOrNull
        : null;
    final selectedObject =
        selectedEntry?.object ?? project.businessObjects.first;
    final target =
        selectedEntry != null && _selectedNodePath != null
            ? selectedEntry.targetsByNodePath[_selectedNodePath]
            : null;
    final selectedAttr = target == null || target.attributePath.isEmpty
        ? null
        : BusinessObjectOperations.findAttributeByPath(
            selectedObject.attributes,
            target.attributePath,
          );
    final selectedBundle = diffBundles[selectedObject.id];
    final selectedPrimaryReport = selectedBundle?.primaryReport;
    final selectedAttrDiff = (target != null && target.attributePath.isNotEmpty)
        ? selectedPrimaryReport?.entryForAttributePath(target.attributePath)
        : null;

    return LayoutBuilder(
      builder: (context, constraints) {
        const dividerWidth = SpecSplitHandle.width;
        const minTreeWidth = 220.0;
        const minInspectorWidth = 260.0;
        final totalWidth = constraints.maxWidth;
        final availableWidth = (totalWidth - dividerWidth).clamp(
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
              key: const ValueKey('spec-objects-tree-pane'),
              width: treeWidth,
              child: Container(
                color: colors.surfaceContainerLowest,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 10, 8, 6),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              widget.controller.businessObjectFilter.trim().isEmpty
                                  ? 'Objets métiers (${_repoEntries.length})'
                                  : 'Objets métiers (${_repoEntries.length}/${project.businessObjects.length})',
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                          IconButton(
                            key: const ValueKey('spec-objects-filter-toggle'),
                            tooltip: 'Filtrer objets et attributs',
                            visualDensity: VisualDensity.compact,
                            iconSize: 18,
                            color: (_showFilterBar ||
                                    widget.controller.businessObjectFilter
                                        .trim()
                                        .isNotEmpty)
                                ? colors.primary
                                : colors.onSurfaceVariant,
                            onPressed: () {
                              setState(() {
                                if (_showFilterBar &&
                                    widget.controller.businessObjectFilter
                                        .trim()
                                        .isNotEmpty) {
                                  _filterCtrl.clear();
                                  widget.controller.setBusinessObjectFilter('');
                                  _showFilterBar = false;
                                } else {
                                  _showFilterBar = !_showFilterBar;
                                }
                              });
                            },
                            icon: Icon(
                              (_showFilterBar ||
                                      widget.controller.businessObjectFilter
                                          .trim()
                                          .isNotEmpty)
                                  ? Icons.filter_alt_rounded
                                  : Icons.search_rounded,
                            ),
                          ),
                          if (!widget
                              .controller
                              .modelPreferences
                              .singleExpandedBusinessObject)
                            IconButton(
                              key: const ValueKey('spec-objects-expand-all'),
                              tooltip: 'Tout déplier',
                              visualDensity: VisualDensity.compact,
                              iconSize: 18,
                              onPressed: () {
                                setState(() {
                                  _expandedObjectIds.addAll(
                                    _repoEntries.map((e) => e.object.id),
                                  );
                                });
                              },
                              icon: const Icon(Icons.unfold_more_rounded),
                            ),
                          IconButton(
                            key: const ValueKey('spec-objects-collapse-all'),
                            tooltip: 'Tout replier',
                            visualDensity: VisualDensity.compact,
                            iconSize: 18,
                            onPressed: () {
                              setState(() {
                                _expandedObjectIds.clear();
                              });
                            },
                            icon: const Icon(Icons.unfold_less_rounded),
                          ),
                        ],
                      ),
                    ),
                    if (_showFilterBar ||
                        widget.controller.businessObjectFilter
                            .trim()
                            .isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                        child: TextField(
                          key: const ValueKey('spec-objects-filter-field'),
                          controller: _filterCtrl,
                          onChanged: (value) {
                            widget.controller.setBusinessObjectFilter(value);
                          },
                          style: theme.textTheme.bodySmall,
                          decoration: InputDecoration(
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            prefixIcon: const Icon(
                              Icons.search_rounded,
                              size: 16,
                            ),
                            suffixIcon: widget.controller.businessObjectFilter
                                    .isNotEmpty
                                ? IconButton(
                                    key: const ValueKey(
                                      'spec-objects-filter-clear',
                                    ),
                                    tooltip: 'Effacer le filtre',
                                    iconSize: 16,
                                    onPressed: () {
                                      _filterCtrl.clear();
                                      widget.controller
                                          .setBusinessObjectFilter('');
                                    },
                                    icon: const Icon(Icons.close_rounded),
                                  )
                                : null,
                            hintText: showTechnicalInfo
                                ? 'Filtrer objet, alias ou attribut…'
                                : 'Filtrer un objet ou un champ…',
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ),
                    Expanded(
                      child: _repoEntries.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'Aucun objet ou attribut ne correspond à « ${widget.controller.businessObjectFilter.trim()} ».',
                                      textAlign: TextAlign.center,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: colors.onSurfaceVariant,
                                          ),
                                    ),
                                    const SizedBox(height: 8),
                                    TextButton.icon(
                                      onPressed: () {
                                        _filterCtrl.clear();
                                        widget.controller
                                            .setBusinessObjectFilter('');
                                      },
                                      icon: const Icon(
                                        Icons.clear_rounded,
                                        size: 15,
                                      ),
                                      label: const Text('Effacer le filtre'),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : CustomScrollView(
                              key: const ValueKey('spec-objects-repo-listview'),
                              controller: _treeScrollController,
                              slivers: [
                                for (final entry in _visibleRepoEntries(project))
                                  ..._buildRepositorySlivers(
                                    context,
                                    project,
                                    entry,
                                    crossReport: crossReport,
                                    bundle: diffBundles[entry.object.id],
                                    syncStatus:
                                        syncStatuses[entry.object.id] ??
                                        BusinessObjectSyncUpToDateStatus.none,
                                    schemaValidation:
                                        schemaValidations?[entry.object.id],
                                    onOpenDiffDialog: ({initialTargetKey}) =>
                                        openObjectDiffDialog(
                                          context,
                                          entry.object,
                                          bundle: diffBundles[entry.object.id],
                                          initialTargetKey: initialTargetKey,
                                        ),
                                    treeWidth: treeWidth,
                                    theme: theme,
                                    colors: colors,
                                    showTechnicalInfo: showTechnicalInfo,
                                    canEdit: canEdit,
                                  ),
                                const SliverToBoxAdapter(
                                  child: SizedBox(height: 6),
                                ),
                              ],
                            ),
                    ),
                  ],
                ),
              ),
            ),
            SpecSplitHandle(
              key: const ValueKey('spec-objects-tree-split-handle'),
              onDoubleTap: () => setState(() => _treePaneFraction = 5 / 11),
              onHorizontalDragDown: (details) {
                final box =
                    _splitRowKey.currentContext?.findRenderObject()
                        as RenderBox?;
                if (box != null) {
                  final localX = box.globalToLocal(details.globalPosition).dx;
                  _treeDragOffset = (localX - treeWidth).clamp(
                    0.0,
                    SpecSplitHandle.width,
                  );
                } else {
                  _treeDragOffset = SpecSplitHandle.width / 2;
                }
              },
              onHorizontalDragUpdate: (details) {
                final box =
                    _splitRowKey.currentContext?.findRenderObject()
                        as RenderBox?;
                if (box == null || availableWidth <= 0) return;
                final localX = box.globalToLocal(details.globalPosition).dx;
                final nextWidth = localX - _treeDragOffset;
                final minFrac =
                    availableWidth > minTreeWidth + minInspectorWidth
                    ? (minTreeWidth / availableWidth)
                    : 0.20;
                final maxFrac =
                    availableWidth > minTreeWidth + minInspectorWidth
                    ? ((availableWidth - minInspectorWidth) / availableWidth)
                    : 0.78;
                setState(() {
                  _treePaneFraction = (nextWidth / availableWidth).clamp(
                    minFrac,
                    maxFrac,
                  );
                });
              },
            ),
            Expanded(
              key: const ValueKey('spec-objects-inspector-pane'),
              child: selectedAttr != null && target != null
                  ? AttributeInspectorPane(
                      project: project,
                      object: selectedObject,
                      attribute: selectedAttr,
                      attributePath: target.attributePath,
                      attributeDiffEntry: selectedAttrDiff,
                      diffReferenceLabel: selectedPrimaryReport?.target.label,
                      onOpenDiffDialog:
                          (selectedBundle != null &&
                              selectedBundle.hasAnyReference)
                          ? () => openObjectDiffDialog(
                              context,
                              selectedObject,
                              bundle: selectedBundle,
                            )
                          : null,
                      onBackToObject: () {
                        _clearTreeSelections();
                        _lastFocusedObjectId = selectedObject.id;
                        _lastFocusedAttrPath = const <String>[];
                        widget.controller.focusBusinessSelection(
                          objectId: selectedObject.id,
                        );
                        setState(() => _selectedNodePath = null);
                      },
                      onEditAttribute: () => _editAttributeDialog(
                        context,
                        project,
                        selectedObject,
                        parentAttrPath: target.attributePath.sublist(
                          0,
                          target.attributePath.length - 1,
                        ),
                        existing: selectedAttr,
                        showTechnicalInfo: showTechnicalInfo,
                      ),
                      onAddChildAttribute:
                          selectedAttr.type == BusinessAttributeType.object
                          ? () => _editAttributeDialog(
                              context,
                              project,
                              selectedObject,
                              parentAttrPath: target.attributePath,
                              showTechnicalInfo: showTechnicalInfo,
                            )
                          : null,
                      onDeleteAttribute: () => _deleteAttributeAtPath(
                        project,
                        selectedObject,
                        target.attributePath,
                      ),
                      onExtractToSeparateObject: selectedAttr.isArray
                          ? () => _extractArrayToSeparateObject(
                              project,
                              selectedObject,
                              target.attributePath,
                              selectedAttr,
                            )
                          : null,
                      onOpenReferencedObject: (targetObj) =>
                          _openAndScrollToObject(targetObj.id),
                    )
                  : BusinessObjectInspectorPane(
                      project: project,
                      object: selectedObject,
                      controller: widget.controller,
                      diffBundle: selectedBundle,
                      isThreeWaySyncedUpToDateOverride:
                          syncStatuses[selectedObject.id]
                              ?.isPrimaryTargetSyncedUpToDate ??
                          false,
                      onOpenObject: (targetObj) =>
                          _openAndScrollToObject(targetObj.id),
                      onOpenDiffDialog:
                          (selectedBundle != null &&
                              selectedBundle.hasAnyReference)
                          ? () => openObjectDiffDialog(
                              context,
                              selectedObject,
                              bundle: selectedBundle,
                            )
                          : null,
                      onEditMeta: () => _editObjectDialog(
                        context,
                        project,
                        existing: selectedObject,
                        showTechnicalInfo: showTechnicalInfo,
                      ),
                      onAddAttribute: () => _editAttributeDialog(
                        context,
                        project,
                        selectedObject,
                        showTechnicalInfo: showTechnicalInfo,
                      ),
                      onEditAttribute: (attr) => _editAttributeDialog(
                        context,
                        project,
                        selectedObject,
                        existing: attr,
                        showTechnicalInfo: showTechnicalInfo,
                      ),
                      onDeleteAttribute: (attr) => _deleteAttributeAtPath(
                        project,
                        selectedObject,
                        [attr.id],
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }

  bool _isPurelyAdditiveReport(BusinessObjectDiffReport report) =>
      !report.isIdentical &&
      report.addedCount > 0 &&
      report.modifiedCount == 0 &&
      report.removedCount == 0 &&
      report.metadataDiffs.isEmpty &&
      report.relations.every(
        (r) =>
            r.kind == AttributeDiffKind.unchanged ||
            r.kind == AttributeDiffKind.added,
      ) &&
      report.lifecycle.every(
        (l) =>
            l.kind == AttributeDiffKind.unchanged ||
            l.kind == AttributeDiffKind.added,
      );

  ({
    Widget? badge,
    bool isFeatureSyncedUpToDate,
    bool isDesignSyncedUpToDate,
  }) _buildObjectSyncBadge({
    required BuildContext context,
    required SpecForgeProject project,
    required BusinessObjectSpec object,
    required ObjectCrossFeatureReport? objReport,
    required FeatureObjectSyncBaseline? syncBase,
    required ObjectMultiSourceDiffBundle? bundle,
    required BusinessObjectSyncUpToDateStatus syncStatus,
    required void Function({String? initialTargetKey}) onOpenDiffDialog,
    required ColorScheme colors,
    required bool isDark,
  }) {
    final badgeWidgets = <Widget>[];
    var isFeatureSyncedUpToDate = false;
    var isDesignSyncedUpToDate = false;

    BusinessObjectDiffReport? siblingDiffReport;
    if (bundle != null && bundle.siblingFeatureReports.isNotEmpty) {
      if (syncBase != null &&
          syncBase.sourceKind == ObjectSyncSourceKind.feature &&
          syncBase.sourceFeatureId.trim().isNotEmpty) {
        siblingDiffReport = bundle.siblingFeatureReports
            .where((r) => r.target.featureId == syncBase.sourceFeatureId.trim())
            .firstOrNull;
      }
      siblingDiffReport ??= bundle.siblingFeatureReports
          .where((r) => r.target.isValidatedFeature)
          .firstOrNull;
      siblingDiffReport ??= bundle.siblingFeatureReports.first;
    }

    if (objReport != null && objReport.isSharedAcrossFeatures) {
      if (objReport.hasBreakingValidatedWarning) {
        badgeWidgets.add(
          Flexible(
            child: _ObjectSyncBadgePill(
              key: ValueKey('spec-object-shared-badge-${object.id}'),
              label: '⚠ Impact ${objReport.sharedFeaturesSummary}',
              deltaLabel:
                  siblingDiffReport != null && !siblingDiffReport.isIdentical
                  ? siblingDiffReport.compactDeltaLabel
                  : null,
              tooltip:
                  'Impact inter-features (${objReport.sharedFeaturesSummary})'
                  '${siblingDiffReport == null ? '' : ' — ${siblingDiffReport.detailedDeltaLabel}'}',
              backgroundColor: Colors.orange.withValues(
                alpha: isDark ? 0.24 : 0.15,
              ),
              foregroundColor: isDark
                  ? Colors.amber.shade200
                  : Colors.deepOrange.shade900,
              borderColor: Colors.orange.withValues(alpha: isDark ? 0.55 : 0.42),
              onTap: () => _openCrossFeatureImpactDialog(
                context,
                project,
                <ObjectCrossFeatureReport>[objReport],
                focusedObjectName: object.name,
              ),
            ),
          ),
        );
      } else {
        final deltaLabel = siblingDiffReport?.compactDeltaLabel ?? '=';
        final isIdentical =
            siblingDiffReport == null || siblingDiffReport.isIdentical;
        final isAdditive =
            siblingDiffReport != null &&
            _isPurelyAdditiveReport(siblingDiffReport);
        final matchedSiblingId = siblingDiffReport?.target.featureId?.trim();
        final hasFeatureSyncBase =
            syncBase != null &&
            syncBase.sourceKind == ObjectSyncSourceKind.feature &&
            matchedSiblingId != null &&
            matchedSiblingId.isNotEmpty &&
            syncBase.sourceFeatureId.trim() == matchedSiblingId;
        isFeatureSyncedUpToDate =
            hasFeatureSyncBase && syncStatus.isFeatureSyncedUpToDate;
        final isFeatureDrifted =
            hasFeatureSyncBase && !isFeatureSyncedUpToDate;

        final Color bgColor;
        final Color fgColor;
        final Color borderColor;
        if (isIdentical || isFeatureSyncedUpToDate) {
          bgColor = Colors.teal.withValues(alpha: isDark ? 0.22 : 0.12);
          fgColor = isDark ? Colors.teal.shade200 : Colors.teal.shade800;
          borderColor = Colors.teal.withValues(alpha: isDark ? 0.48 : 0.34);
        } else if (isAdditive && !isFeatureDrifted) {
          bgColor = Colors.blue.withValues(alpha: isDark ? 0.22 : 0.12);
          fgColor = isDark ? Colors.lightBlue.shade200 : Colors.blue.shade800;
          borderColor = Colors.blue.withValues(alpha: isDark ? 0.48 : 0.36);
        } else {
          bgColor = Colors.orange.withValues(alpha: isDark ? 0.22 : 0.13);
          fgColor = isDark ? Colors.amber.shade200 : Colors.orange.shade900;
          borderColor = Colors.orange.withValues(alpha: isDark ? 0.50 : 0.38);
        }

        final IconData pillIcon;
        final String effectiveDeltaLabel;
        final String pillTooltip;
        if (isFeatureSyncedUpToDate) {
          pillIcon = Icons.check_circle_outline_rounded;
          effectiveDeltaLabel = isIdentical ? 'À jour · =' : 'À jour · $deltaLabel';
          pillTooltip =
              'Synchronisé en 3-voies avec ${objReport.sharedFeaturesSummary}'
              '${isIdentical ? ' (identique)' : ' (source à jour · ${siblingDiffReport.detailedDeltaLabel})'}'
              ' (cliquer pour voir le diff)';
        } else if (isFeatureDrifted) {
          pillIcon = Icons.sync_problem_rounded;
          effectiveDeltaLabel = 'Sync requis · $deltaLabel';
          pillTooltip =
              'Source ${objReport.sharedFeaturesSummary} modifiée depuis la dernière synchro'
              ' ($deltaLabel) (cliquer pour voir le diff)';
        } else {
          pillIcon = objReport.sharedWithValidatedFeature
              ? Icons.verified_rounded
              : Icons.share_outlined;
          effectiveDeltaLabel = deltaLabel;
          pillTooltip =
              'Partagé · ${objReport.sharedFeaturesSummary} · $deltaLabel'
              ' (cliquer pour voir le diff)';
        }

        badgeWidgets.add(
          Flexible(
            child: _ObjectSyncBadgePill(
              key: ValueKey('spec-object-shared-badge-${object.id}'),
              icon: pillIcon,
              label: 'Partagé · ${objReport.sharedFeaturesSummary}',
              deltaLabel: effectiveDeltaLabel,
              tooltip: pillTooltip,
              backgroundColor: bgColor,
              foregroundColor: fgColor,
              borderColor: borderColor,
              onTap: () {
                if (bundle != null && bundle.hasAnyReference) {
                  onOpenDiffDialog(
                    initialTargetKey: siblingDiffReport?.target.key,
                  );
                } else {
                  _openCrossFeatureImpactDialog(
                    context,
                    project,
                    <ObjectCrossFeatureReport>[objReport],
                    focusedObjectName: object.name,
                  );
                }
              },
            ),
          ),
        );
      }
    }

    BusinessObjectDiffReport? designReport;
    if (bundle != null && bundle.designDomainReports.isNotEmpty) {
      if (syncBase != null && syncBase.sourceDomainId.trim().isNotEmpty) {
        designReport = bundle.designDomainReports
            .where((r) => r.target.domainId == syncBase.sourceDomainId.trim())
            .firstOrNull;
      }
      designReport ??= bundle.designDomainReports.first;
    }

    if (syncBase != null &&
        syncBase.sourceKind == ObjectSyncSourceKind.designDomain) {
      final effectiveDesignReport = designReport ?? bundle?.syncBaselineReport;
      final isIdentical = effectiveDesignReport?.isIdentical ?? true;
      final isAdditive =
          effectiveDesignReport != null &&
          _isPurelyAdditiveReport(effectiveDesignReport);
      isDesignSyncedUpToDate = syncStatus.isDesignSyncedUpToDate;

      final Color bgColor;
      final Color fgColor;
      final Color borderColor;
      if (isDesignSyncedUpToDate && isIdentical) {
        bgColor = Colors.indigo.withValues(alpha: isDark ? 0.22 : 0.11);
        fgColor = isDark ? Colors.indigo.shade200 : Colors.indigo.shade800;
        borderColor = Colors.indigo.withValues(alpha: isDark ? 0.48 : 0.34);
      } else if (isDesignSyncedUpToDate && isAdditive) {
        bgColor = Colors.teal.withValues(alpha: isDark ? 0.22 : 0.12);
        fgColor = isDark ? Colors.teal.shade200 : Colors.teal.shade800;
        borderColor = Colors.teal.withValues(alpha: isDark ? 0.48 : 0.35);
      } else if (isDesignSyncedUpToDate) {
        bgColor = Colors.indigo.withValues(alpha: isDark ? 0.22 : 0.11);
        fgColor = isDark ? Colors.indigo.shade200 : Colors.indigo.shade800;
        borderColor = Colors.indigo.withValues(alpha: isDark ? 0.48 : 0.34);
      } else {
        bgColor = Colors.orange.withValues(alpha: isDark ? 0.22 : 0.13);
        fgColor = isDark ? Colors.amber.shade200 : Colors.orange.shade900;
        borderColor = Colors.orange.withValues(alpha: isDark ? 0.50 : 0.38);
      }

      final IconData designIcon = isDesignSyncedUpToDate
          ? Icons.check_circle_outline_rounded
          : Icons.sync_problem_rounded;
      final String designDeltaLabel = isDesignSyncedUpToDate
          ? (isIdentical
                ? 'À jour · ='
                : 'À jour · ${effectiveDesignReport!.compactDeltaLabel}')
          : (effectiveDesignReport == null
                ? 'Sync requis'
                : 'Sync requis · ${effectiveDesignReport.compactDeltaLabel}');
      final String designTooltip = isDesignSyncedUpToDate
          ? 'Synchronisé en 3-voies avec ${syncBase.sourceDisplayLabel}'
                '${isIdentical ? ' (identique)' : ' (source à jour · ${effectiveDesignReport!.detailedDeltaLabel})'}'
                ' (cliquer pour voir le diff)'
          : (effectiveDesignReport == null
                ? 'Domaine applicatif ${syncBase.sourceDisplayLabel} modifié depuis la dernière synchro (cliquer pour synchroniser)'
                : '${effectiveDesignReport.target.label} — '
                      '${effectiveDesignReport.detailedDeltaLabel} · synchro requise (cliquer pour voir le diff)');

      badgeWidgets.add(
        Flexible(
          child: _ObjectSyncBadgePill(
            key: ValueKey('spec-object-design-sync-badge-${object.id}'),
            icon: designIcon,
            label: 'Sync · ${syncBase.sourceDisplayLabel}',
            deltaLabel: designDeltaLabel,
            tooltip: designTooltip,
            backgroundColor: bgColor,
            foregroundColor: fgColor,
            borderColor: borderColor,
            onTap: () {
              if (bundle != null && bundle.hasAnyReference) {
                onOpenDiffDialog(
                  initialTargetKey: effectiveDesignReport?.target.key,
                );
              } else {
                _openImportSyncDialog(
                  context,
                  initialSourceKind: ObjectSyncSourceKind.designDomain,
                  initialSourceDomainId: syncBase.sourceDomainId,
                  preselectedObjectIdOrTechName:
                      syncBase.sourceEntryId.isNotEmpty
                      ? syncBase.sourceEntryId
                      : object.technicalName,
                );
              }
            },
          ),
        ),
      );
    } else if (designReport != null) {
      badgeWidgets.add(
        Flexible(
          child: ObjectDeltaSummaryBadge(
            key: ValueKey('spec-object-design-sync-badge-${object.id}'),
            report: designReport,
            compact: true,
            onTap: () =>
                onOpenDiffDialog(initialTargetKey: designReport!.target.key),
          ),
        ),
      );
    }

    if (bundle != null && bundle.hasAnyReference) {
      badgeWidgets.add(
        Tooltip(
          message:
              'Voir le diff détaillé (${bundle.primaryReport?.detailedDeltaLabel ?? ''})',
          child: IconButton(
            key: ValueKey('spec-object-open-diff-${object.id}'),
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 22, height: 22),
            style: IconButton.styleFrom(
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: () => onOpenDiffDialog(),
            icon: Icon(
              Icons.difference_outlined,
              size: 15,
              color: colors.primary,
            ),
          ),
        ),
      );
    }

    if (badgeWidgets.isEmpty) {
      return (
        badge: null,
        isFeatureSyncedUpToDate: isFeatureSyncedUpToDate,
        isDesignSyncedUpToDate: isDesignSyncedUpToDate,
      );
    }

    return (
      badge: ClipRect(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: badgeWidgets,
        ),
      ),
      isFeatureSyncedUpToDate: isFeatureSyncedUpToDate,
      isDesignSyncedUpToDate: isDesignSyncedUpToDate,
    );
  }

  List<Widget> _buildRepositorySlivers(
    BuildContext context,
    SpecForgeProject project,
    RepoTreeEntry entry, {
    required FeatureCrossObjectReport crossReport,
    required ObjectMultiSourceDiffBundle? bundle,
    required BusinessObjectSyncUpToDateStatus syncStatus,
    required BusinessObjectSchemaValidationSummary? schemaValidation,
    required void Function({String? initialTargetKey}) onOpenDiffDialog,
    required double treeWidth,
    required ThemeData theme,
    required ColorScheme colors,
    required bool showTechnicalInfo,
    required bool canEdit,
  }) {
    final effectiveEntry = schemaValidation == null
        ? entry
        : entry.withSchemaValidation(
            isSchemaValid: schemaValidation.isValid,
            schemaIssueCount: schemaValidation.issueCount,
            schemaAnomalies: schemaValidation.anomalies,
          );
    final obj = effectiveEntry.object;
    final isExpanded = _expandedObjectIds.contains(obj.id);
    final isObjectSelected = _selectedObjectId == obj.id;
    final isHeaderHighlighted = isObjectSelected && _selectedNodePath == null;
    final totalAttrs = obj.totalAttributeCount;
    final overAttrLimit =
        totalAttrs > BusinessObjectSpec.maxAttributesPerObject;
    final headerColumnWidth = ((treeWidth - 44) * 0.55).clamp(120.0, 225.0);
    final borderColor =
        isObjectSelected ? colors.primary : colors.outlineVariant;
    final borderWidth = isObjectSelected ? 1.35 : 1.0;
    final isDark = theme.brightness == Brightness.dark;
    final hasActiveFilter =
        widget.controller.businessObjectFilter.trim().isNotEmpty;
    final shouldInitiallyExpandSubNodes =
        hasActiveFilter ||
        (_lastFocusedObjectId == obj.id && _lastFocusedAttrPath.length > 1) ||
        totalAttrs <= 40;

    final objReport = crossReport.reportFor(obj.id);
    final syncBase = project.activeFeature.syncBaselineFor(obj.id);
    final syncBadgeInfo = _buildObjectSyncBadge(
      context: context,
      project: project,
      object: obj,
      objReport: objReport,
      syncBase: syncBase,
      bundle: bundle,
      syncStatus: syncStatus,
      onOpenDiffDialog: onOpenDiffDialog,
      colors: colors,
      isDark: isDark,
    );
    final syncBadge = syncBadgeInfo.badge;
    final badgeSignature = <String>[
      if (objReport != null && objReport.isSharedAcrossFeatures)
        'shared:${objReport.hasBreakingValidatedWarning}:'
            '${objReport.sharedWithValidatedFeature}:'
            '${objReport.sharedFeaturesSummary}:'
            '${objReport.totalDownstreamImpactCount}',
      if (syncBase != null)
        'sync:${syncBase.sourceKind.name}:${syncBase.sourceFeatureId}:'
            '${syncBase.sourceDomainId}:${syncBase.sourceDisplayLabel}:'
            '${syncBase.syncedAt.toIso8601String()}',
      'upToDate:${syncBadgeInfo.isFeatureSyncedUpToDate}:'
          '${syncBadgeInfo.isDesignSyncedUpToDate}',
      if (bundle != null && bundle.hasAnyReference)
        for (final t in bundle.availableTargets)
          'diff:${t.key}:'
              '${bundle.reportsByTargetKey[t.key]?.compactDeltaLabel ?? ''}:'
              '${bundle.reportsByTargetKey[t.key]?.detailedDeltaLabel ?? ''}',
    ].join('|');

    void handleSelectObject() {
      _clearTreeSelections();
      _lastFocusedObjectId = obj.id;
      _lastFocusedAttrPath = const <String>[];
      widget.controller.focusBusinessSelection(objectId: obj.id);
      setState(() {
        _selectedObjectId = obj.id;
        _selectedNodePath = null;
        if (widget.controller.modelPreferences.singleExpandedBusinessObject) {
          _expandedObjectIds.clear();
        }
        _expandedObjectIds.add(obj.id);
      });
    }

    void handleToggleExpanded() {
      setState(() {
        if (isExpanded) {
          _expandedObjectIds.remove(obj.id);
        } else {
          if (widget.controller.modelPreferences.singleExpandedBusinessObject) {
            _expandedObjectIds.clear();
          }
          _expandedObjectIds.add(obj.id);
        }
      });
    }

    final baseHeaderDelegate = syncBadge == null
        ? RepoStickyHeaderDelegate(
            entry: effectiveEntry,
            isExpanded: isExpanded,
            isObjectSelected: isObjectSelected,
            isHeaderHighlighted: isHeaderHighlighted,
            overAttrLimit: overAttrLimit,
            borderColor: borderColor,
            borderWidth: borderWidth,
            theme: theme,
            colors: colors,
            showTechnicalInfo: showTechnicalInfo,
            onSelectObject: handleSelectObject,
            onToggleExpanded: handleToggleExpanded,
          )
        : _RepoStickyHeaderWithSyncBadgeDelegate(
            entry: effectiveEntry,
            isExpanded: isExpanded,
            isObjectSelected: isObjectSelected,
            isHeaderHighlighted: isHeaderHighlighted,
            overAttrLimit: overAttrLimit,
            borderColor: borderColor,
            borderWidth: borderWidth,
            theme: theme,
            colors: colors,
            showTechnicalInfo: showTechnicalInfo,
            syncBadge: syncBadge,
            badgeSignature: '$badgeSignature|${project.implementationStateOf(obj.id).name}',
            stateChip: ImplementationStateChip(
              key: ValueKey('spec-state-${obj.id}'),
              controller: widget.controller,
              artifactIds: [obj.id],
              state: project.implementationStateOf(obj.id),
              enabled: canEdit,
              compact: true,
            ),
            moderationEntry: project.activeFeature.reverseSpecModeration
                .entryFor(
                  ReverseSpecArtifactKind.businessObject,
                  effectiveEntry.object.id,
                ),
            onModerate: (status, {reviewerNote}) => widget.controller
                .moderateReverseSpecArtifact(
                  kind: ReverseSpecArtifactKind.businessObject,
                  artifactId: effectiveEntry.object.id,
                  status: status,
                  reviewerNote: reviewerNote,
                ),
            onSelectObject: handleSelectObject,
            onToggleExpanded: handleToggleExpanded,
          );

    _headerExtentByObjectId[obj.id] = syncBadge == null
        ? RepoStickyHeaderDelegate.headerHeight
        : _RepoStickyHeaderWithSyncBadgeDelegate._headerHeight;

    if (isExpanded && effectiveEntry.childNodes.isNotEmpty) {
      _ensureRepoSynced(effectiveEntry);
    }

    return [
      SliverPadding(
        key: _sliverKeyForObject(effectiveEntry.object.id),
        padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
        sliver: SliverMainAxisGroup(
          slivers: [
            SliverPersistentHeader(
              pinned: true,
              delegate: _HighlightedStickyHeaderDelegate(
                inner: baseHeaderDelegate,
                objectId: effectiveEntry.object.id,
                highlightActive:
                    widget.controller.focusHighlightTargetKey ==
                    'object:${effectiveEntry.object.id}',
                highlightRevision: widget.controller.focusHighlightRevision,
              ),
            ),
            if (isExpanded && effectiveEntry.childNodes.isEmpty)
              SliverToBoxAdapter(
                child: ClipRRect(
                  borderRadius: const BorderRadius.vertical(
                    bottom: Radius.circular(10),
                  ),
                  child: Container(
                    decoration: BoxDecoration(
                      color: colors.surface,
                      border: Border(
                        left: BorderSide(color: borderColor, width: borderWidth),
                        right: BorderSide(
                          color: borderColor,
                          width: borderWidth,
                        ),
                        bottom: BorderSide(
                          color: borderColor,
                          width: borderWidth,
                        ),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Aucun attribut ni relation.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                          if (canEdit)
                            TextButton.icon(
                              onPressed: () => _editAttributeDialog(
                                context,
                                project,
                                obj,
                                showTechnicalInfo: showTechnicalInfo,
                              ),
                              icon: const Icon(Icons.add_rounded, size: 15),
                              label: const Text('Ajouter'),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              )
            else if (isExpanded)
              DecoratedSliver(
                decoration: BoxDecoration(
                  color: colors.surface,
                  border: Border(
                    left: BorderSide(color: borderColor, width: borderWidth),
                    right: BorderSide(color: borderColor, width: borderWidth),
                    bottom: BorderSide(color: borderColor, width: borderWidth),
                  ),
                ),
                sliver: SliverPadding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  sliver: SuperTreeView(
                    key: ValueKey('spec-objects-tree-${obj.id}'),
                    id: 'spec-objects-tree-${obj.id}',
                    sliver: true,
                    renderToken: badgeSignature,
                    showScrollbar: false,
                    config: SuperTreeViewConfig(
                      binding: JsonTextBinding(
                        repositoryId: effectiveEntry.repoId,
                        path: 'nodes',
                      ),
                      rowHeight: 34,
                      headerSize: headerColumnWidth,
                      indent: 18,
                      initiallyExpanded: shouldInitiallyExpandSubNodes,
                      showConnectors: true,
                      emptyText: 'Aucun attribut défini',
                      placements: const {
                        SuperTreeViewConfig.headerZone: ['header'],
                        SuperTreeViewConfig.dataZone: ['data'],
                      },
                    ),
                            onNodeSelected: (nodePath) {
                              _clearTreeSelections(exceptObjectId: obj.id);
                              final liveEntry =
                                  _repoEntriesByObjectId[obj.id] ?? entry;
                              final meta =
                                  liveEntry.targetsByNodePath[nodePath];
                              final attrPath =
                                  meta?.attributePath ?? const <String>[];
                              _lastFocusedObjectId = obj.id;
                              _lastFocusedAttrPath = List<String>.unmodifiable(
                                attrPath,
                              );
                              widget.controller.focusBusinessSelection(
                                objectId: obj.id,
                                attributePath: attrPath,
                              );
                              setState(() {
                                _selectedObjectId = obj.id;
                                _selectedNodePath = nodePath;
                              });
                            },
                            header: Builder(
                              builder: (cellContext) {
                                final cellTheme = Theme.of(cellContext);
                                final cellColors = cellTheme.colorScheme;
                                final cellPrism =
                                    SpecForgePrismScope.of(cellContext);
                                final cellShowTech =
                                    !cellPrism.infoLevel.isLight &&
                                    SpecForgePageVisibilityScope.isNotionVisible(
                                      cellContext,
                                      descriptor: SpecForgePageVisibilityCatalog
                                          .specWizard,
                                      notionId: SpecWizardNotions
                                          .objectsTechnicalNamesSchema,
                                    );
                                final liveProject =
                                    widget.controller.project ?? project;
                                final liveEntry =
                                    _repoEntriesByObjectId[obj.id] ?? entry;
                                final liveBundle = _diffBundles[obj.id];
                                final listScope =
                                    JsonListScope.maybeOf(cellContext);
                                final meta = listScope?.nodePath != null
                                    ? liveEntry.targetsByNodePath[listScope!
                                          .nodePath!]
                                    : null;
                                final attrDiff =
                                    (meta != null &&
                                        !meta.isRelation &&
                                        meta.attributePath.isNotEmpty)
                                    ? liveBundle?.primaryReport
                                          ?.entryForAttributePath(
                                            meta.attributePath,
                                          )
                                    : null;
                                final visual = visualForBusinessObjectNode(
                                  meta,
                                  cellColors,
                                  cellTheme.brightness,
                                  showTechnicalInfo: cellShowTech,
                                );
                                final labelText = _resolveTreeNodeNameText(
                                  project: liveProject,
                                  object: liveEntry.object,
                                  meta: meta,
                                  showTechnicalInfo: cellShowTech,
                                );
                                return _wrapWithNodeTooltip(
                                  context: cellContext,
                                  project: liveProject,
                                  meta: meta,
                                  showTechnicalInfo: cellShowTech,
                                  child: Row(
                                    children: [
                                      Icon(
                                        visual.icon,
                                        size: 15,
                                        color: visual.fgColor,
                                      ),
                                      const SizedBox(width: 7),
                                      Expanded(
                                        child: Text(
                                          labelText,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: cellTheme.textTheme.bodyMedium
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
                                          padding: const EdgeInsets.only(
                                            left: 4,
                                          ),
                                          child: Text(
                                            '*',
                                            style: TextStyle(
                                              color: cellColors.error,
                                              fontWeight: FontWeight.w800,
                                              fontSize: 14,
                                            ),
                                          ),
                                        ),
                                      if (attrDiff != null &&
                                          attrDiff.hasSubtreeChanges)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            left: 5,
                                          ),
                                          child: AttributeDiffStatusPill(
                                            key: ValueKey(
                                              'spec-tree-attr-diff-${obj.id}-${meta!.attributePath.join('_')}',
                                            ),
                                            entry: attrDiff,
                                            compact: true,
                                          ),
                                        ),
                                    ],
                                  ),
                                );
                              },
                            ),
                            data: Builder(
                              builder: (cellContext) {
                                final cellTheme = Theme.of(cellContext);
                                final cellColors = cellTheme.colorScheme;
                                final cellPrism =
                                    SpecForgePrismScope.of(cellContext);
                                final cellShowTech =
                                    !cellPrism.infoLevel.isLight &&
                                    SpecForgePageVisibilityScope.isNotionVisible(
                                      cellContext,
                                      descriptor: SpecForgePageVisibilityCatalog
                                          .specWizard,
                                      notionId: SpecWizardNotions
                                          .objectsTechnicalNamesSchema,
                                    );
                                final liveProject =
                                    widget.controller.project ?? project;
                                final liveEntry =
                                    _repoEntriesByObjectId[obj.id] ?? entry;
                                final listScope =
                                    JsonListScope.maybeOf(cellContext);
                                final meta = listScope?.nodePath != null
                                    ? liveEntry.targetsByNodePath[listScope!
                                          .nodePath!]
                                    : null;
                                final visual = visualForBusinessObjectNode(
                                  meta,
                                  cellColors,
                                  cellTheme.brightness,
                                  showTechnicalInfo: cellShowTech,
                                );
                                final overLimit =
                                    cellShowTech &&
                                    meta?.isArray == true &&
                                    meta?.estimatedMaxRows != null &&
                                    meta!.estimatedMaxRows! >
                                        BusinessObjectSpec
                                            .maxEmbeddedArrayRows;
                                final typeText = _resolveTreeNodeTypeText(
                                  project: liveProject,
                                  object: liveEntry.object,
                                  meta: meta,
                                  showTechnicalInfo: cellShowTech,
                                );
                                final targetObject =
                                    _resolveTreeNodeTargetObject(
                                      project: liveProject,
                                      object: liveEntry.object,
                                      meta: meta,
                                    );
                                final typeStyle = TextStyle(
                                  fontSize: 12,
                                  fontWeight:
                                      (meta?.isRelation == true ||
                                          meta?.attrType == 'object' ||
                                          meta?.isArray == true ||
                                          targetObject != null)
                                      ? FontWeight.w600
                                      : FontWeight.w500,
                                  color: visual.fgColor,
                                  decoration: targetObject != null
                                      ? TextDecoration.underline
                                      : null,
                                  decorationColor: targetObject != null
                                      ? visual.fgColor.withValues(alpha: 0.65)
                                      : null,
                                );
                                return _wrapWithNodeTooltip(
                                  context: cellContext,
                                  project: liveProject,
                                  meta: meta,
                                  showTechnicalInfo: cellShowTech,
                                  child: Row(
                                    children: [
                                      if (targetObject != null)
                                        Flexible(
                                          child: Material(
                                            type: MaterialType.transparency,
                                            child: MouseRegion(
                                              cursor: SystemMouseCursors.click,
                                              child: InkWell(
                                                key: ValueKey(
                                                  meta!.isRelation
                                                      ? 'spec-tree-open-rel-${obj.id}-${meta.relationId}'
                                                      : 'spec-tree-open-ref-${obj.id}-${meta.attributePath.join('_')}',
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(4),
                                                onTap: () =>
                                                    _openAndScrollToObject(
                                                      targetObject.id,
                                                    ),
                                                child: Padding(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        vertical: 2,
                                                      ),
                                                  child: Row(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      Flexible(
                                                        child: Text(
                                                          typeText,
                                                          maxLines: 1,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style: typeStyle,
                                                        ),
                                                      ),
                                                      const SizedBox(width: 4),
                                                      Icon(
                                                        Icons
                                                            .open_in_new_rounded,
                                                        size: 12,
                                                        color: visual.fgColor,
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        )
                                      else
                                        Expanded(
                                          child: Text(
                                            typeText,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: typeStyle,
                                          ),
                                        ),
                                      if (overLimit) ...[
                                        const SizedBox(width: 6),
                                        Icon(
                                          Icons.warning_amber_rounded,
                                          size: 16,
                                          color: cellColors.error,
                                        ),
                                      ],
                                    ],
                                  ),
                                );
                              },
                            ),
                          ),
                ),
              ),
          ],
        ),
      ),
    ];
  }

  Widget _buildYamlSourceTab(
    BuildContext context,
    SpecForgeProject project,
    ColorScheme colors,
    ThemeData theme, {
    required bool canEdit,
  }) {
    final isDark = theme.brightness == Brightness.dark;
    _codeEditorConfig.style = SuperCodeStyle(
      theme: isDark ? SuperCodeTheme.atomOneDark : SuperCodeTheme.atomOneLight,
      fontSize: 13.5,
      lineHeight: 1.45,
      showLineNumbers: true,
      showFoldingHandles: true,
    );

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'DSL YAML (Yaml2JsonSchemasParser)',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (canEdit)
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () {
                        _yamlDirty = false;
                        final vos = _resolveWorkspaceValueObjects();
                        _yamlText = SpecSchemaDslBridge.toYamlLight(
                          project,
                          valueObjects: vos.specs,
                        );
                        _yamlErrorNotifier.value = '';
                        _codeEditorConfig.repaintCode();
                        setState(() {});
                      },
                      icon: const Icon(Icons.refresh_rounded, size: 16),
                      label: const Text('Réinitialiser'),
                    ),
                    FilledButton.icon(
                      key: const ValueKey('spec-objects-apply-yaml'),
                      onPressed: () => _applyYamlSource(project),
                      icon: const Icon(Icons.check_rounded, size: 16),
                      label: const Text('Appliquer le YAML'),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Container(
                decoration: BoxDecoration(
                  border: Border.all(color: colors.outlineVariant),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: CodeEditor(
                  key: const ValueKey('spec-objects-yaml-editor'),
                  config: _codeEditorConfig,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildJsonExamplesTab(SpecForgeProject project) {
    final vos = _resolveWorkspaceValueObjects();
    return BusinessObjectsJsonExamplesView(
      key: const ValueKey('spec-objects-examples-viewer'),
      project: project,
      modelPreferencesOverride: widget.controller.modelPreferences,
      valueObjects: vos.specs,
      valueObjectScopes: vos.scopes,
    );
  }

  Future<void> _openMermaidVisualizer(
    BuildContext context,
    SpecForgeProject project,
  ) async {
    final markdown = SpecMarkdownExporter.buildBusinessObjectsMermaidMarkdown(
      project,
    );
    final safeProject = _safeFileSlug(project.name);
    final safeId = _safeFileSlug(project.id);
    await showSpecMarkdownViewerDialog(
      context,
      markdown: markdown,
      title: 'Visualisation Mermaid — Objets métiers (${project.name})',
      filenameStem: '${safeProject}_objets_metiers_mermaid',
      exportDirectory: Directory(
        '${widget.controller.store.rootDirectory.path}${Platform.pathSeparator}exports${Platform.pathSeparator}$safeId',
      ),
      openInBrowser: widget.schemaBrowserLauncher,
      surfaceBuilder: widget.schemaViewerSurfaceBuilder,
      initialShowToc: false,
    );
  }

  Widget _buildJsonSchemaAndSeedTab(SpecForgeProject project) {
    final bundle = _resolveRepositoriesBundle(project);
    final safeProject = _safeFileSlug(project.name);
    final safeId = _safeFileSlug(project.id);
    return SpecJsonSchemaViewerView(
      key: const ValueKey('spec-objects-schema-viewer'),
      bundle: bundle,
      title: 'JSON Schema & Seed — ${project.name}',
      filenameStem: '${safeProject}_repositories_schema',
      exportDirectory: Directory(
        '${widget.controller.store.rootDirectory.path}${Platform.pathSeparator}exports${Platform.pathSeparator}$safeId',
      ),
      openInBrowser: widget.schemaBrowserLauncher,
      htmlSurfaceBuilder: widget.schemaViewerSurfaceBuilder,
      showTitle: false,
    );
  }

  static String _safeFileSlug(String raw) {
    final s = raw
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_-]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return s.isEmpty ? 'spec_forge' : s;
  }

  Future<void> _deleteAttributeAtPath(
    SpecForgeProject project,
    BusinessObjectSpec object,
    List<String> pathIds,
  ) async {
    if (pathIds.isEmpty) return;
    final updated = BusinessObjectOperations.deleteAttributeAtPath(
      object,
      pathIds,
    );
    await _replaceObject(project, updated);
  }

  Future<void> _extractArrayToSeparateObject(
    SpecForgeProject project,
    BusinessObjectSpec parentObject,
    List<String> attrPath,
    BusinessAttribute arrayAttr,
  ) async {
    final nextList = BusinessObjectOperations.extractArrayToSeparateObject(
      project.businessObjects,
      parentObject: parentObject,
      attrPath: attrPath,
      arrayAttr: arrayAttr,
    );
    await widget.controller.updateProject(
      project.copyWith(businessObjects: nextList),
    );
  }

  Future<void> _replaceObject(
    SpecForgeProject project,
    BusinessObjectSpec updated,
  ) async {
    final nextList = BusinessObjectOperations.replaceObject(
      project.businessObjects,
      updated,
    );
    await widget.controller.updateProject(
      project.copyWith(businessObjects: nextList),
    );
  }

  Future<void> _editObjectDialog(
    BuildContext context,
    SpecForgeProject project, {
    BusinessObjectSpec? existing,
    bool showTechnicalInfo = true,
  }) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final techCtrl = TextEditingController(text: existing?.technicalName ?? '');
    final aliasCtrl = TextEditingController(
      text: existing?.repositoryAlias ?? '',
    );
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    var aggregateRoot = existing?.aggregateRoot ?? true;
    var implementationState = existing == null
        ? ImplementationState.toCreate
        : project.implementationStateOf(existing.id);

    final govCatalog = widget.controller.glossaryGovernance;
    final guardActive =
        govCatalog.policy.enforceOnCreateAndRename &&
        govCatalog.activeRulesCount > 0;
    final linkedDomainId = existing == null
        ? null
        : project.activeFeature.objectSyncBaselines[existing.id]?.sourceDomainId;

    GlossaryIdentifierCheckResult checkObjName(
      String candidate,
      GlossaryTargetKind kind,
    ) => widget.controller.checkGlossaryIdentifier(
      identifier: candidate,
      scope: GlossaryModelingScope.specBusinessObjects,
      targetKind: kind,
      domainId: linkedDomainId,
    );

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final nameCheck = guardActive
              ? checkObjName(
                  nameCtrl.text,
                  GlossaryTargetKind.specBusinessObjectName,
                )
              : null;
          final techCheck = guardActive && techCtrl.text.trim().isNotEmpty
              ? checkObjName(
                  techCtrl.text,
                  GlossaryTargetKind.specBusinessObjectTechnicalName,
                )
              : null;
          final rawAlias = aliasCtrl.text.trim();
          final aliasInvalid =
              rawAlias.isNotEmpty && !isValidRepositoryId(rawAlias);
          final previewTech = techCtrl.text.trim().isNotEmpty
              ? techCtrl.text.trim()
              : BusinessAttribute.toPascalCaseDslIdentifier(
                  nameCtrl.text.trim(),
                );
          final previewProbe = BusinessObjectSpec(
            id: existing?.id ?? 'preview',
            name: nameCtrl.text.trim().isEmpty ? 'Objet' : nameCtrl.text.trim(),
            technicalName: BusinessAttribute.isValidDslIdentifier(previewTech)
                ? previewTech
                : 'Objet',
          );
          final autoAlias = SpecSuperDesignerExporter.repoAliasFor(
            previewProbe,
          );
          final autoTruncated =
              rawAlias.isEmpty &&
              SpecSuperDesignerExporter.isAutoAliasTruncated(previewProbe);
          final isBlocked =
              aliasInvalid ||
              (nameCheck?.hasBlockingViolation ?? false) ||
              (techCheck?.hasBlockingViolation ?? false);

          return AlertDialog(
            title: Text(
              existing == null
                  ? 'Nouvel objet métier'
                  : 'Modifier ${existing.name}',
            ),
            content: SizedBox(
              width: double.maxFinite,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    key: const ValueKey('spec-object-name-field'),
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Nom métier *',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => setDialogState(() {}),
                  ),
                  if (nameCheck != null &&
                      (nameCheck.hasViolations ||
                          nameCheck.exemptedViolations.isNotEmpty))
                    GlossaryGovernanceGuardBanner(
                      checkResult: nameCheck,
                      compact: true,
                      onApplySuggestion: (suggestion) {
                        nameCtrl.text = suggestion;
                        setDialogState(() {});
                      },
                    ),
                  if (showTechnicalInfo) ...[
                    const SizedBox(height: 10),
                    TextField(
                      key: const ValueKey('spec-object-tech-name-field'),
                      controller: techCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Nom technique PascalCase (optionnel)',
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (_) => setDialogState(() {}),
                    ),
                    if (techCheck != null &&
                        (techCheck.hasViolations ||
                            techCheck.exemptedViolations.isNotEmpty))
                      GlossaryGovernanceGuardBanner(
                        checkResult: techCheck,
                        compact: true,
                        onApplySuggestion: (suggestion) {
                          techCtrl.text = suggestion;
                          setDialogState(() {});
                        },
                      ),
                    const SizedBox(height: 10),
                    TextField(
                      key: const ValueKey('spec-object-repo-alias-field'),
                      controller: aliasCtrl,
                      decoration: InputDecoration(
                        labelText: 'Alias de repository (optionnel)',
                        hintText: autoAlias,
                        helperText: autoTruncated
                            ? 'Attention : alias auto « $autoAlias » tronqué à $repositoryIdMaxLength car. — saisissez un alias court si besoin.'
                            : 'Auto : $autoAlias (a-z, 0-9, _, max $repositoryIdMaxLength car.)',
                        helperMaxLines: 2,
                        errorText: aliasInvalid
                            ? 'Format requis : a-z, 0-9 et _ (1 à $repositoryIdMaxLength car.)'
                            : null,
                        border: const OutlineInputBorder(),
                      ),
                      onChanged: (_) => setDialogState(() {}),
                    ),
                  ],
                  const SizedBox(height: 10),
                  TextField(
                    controller: descCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Description',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      showTechnicalInfo
                          ? 'Agrégat racine (entité principale)'
                          : 'Objet principal',
                    ),
                    value: aggregateRoot,
                    onChanged: (v) => setDialogState(() => aggregateRoot = v),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<ImplementationState>(
                    key: const ValueKey('spec-object-state-field'),
                    initialValue: implementationState,
                    decoration: const InputDecoration(
                      labelText: 'État dans le SI',
                      helperText: 'Seul l’écart à réaliser est chiffré.',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      for (final state in ImplementationState.values)
                        DropdownMenuItem(
                          value: state,
                          child: Text(state.label),
                        ),
                    ],
                    onChanged: (v) => setDialogState(
                      () => implementationState = v ?? implementationState,
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Annuler'),
              ),
              FilledButton(
                key: const ValueKey('spec-object-save-btn'),
                onPressed: isBlocked || nameCtrl.text.trim().isEmpty
                    ? null
                    : () => Navigator.pop(ctx, true),
                child: const Text('Enregistrer'),
              ),
            ],
          );
        },
      ),
    );

    if (saved == true && nameCtrl.text.trim().isNotEmpty) {
      final rawTech = techCtrl.text.trim();
      final effectiveTech = rawTech.isEmpty
          ? BusinessAttribute.toPascalCaseDslIdentifier(nameCtrl.text.trim())
          : (BusinessAttribute.isValidDslIdentifier(rawTech)
                ? rawTech
                : BusinessAttribute.toPascalCaseDslIdentifier(rawTech));
      final rawAlias = aliasCtrl.text.trim();
      final obj = BusinessObjectSpec(
        id: existing?.id ?? 'obj_${shortid.generate()}',
        name: nameCtrl.text.trim(),
        technicalName: effectiveTech,
        repositoryAlias: rawAlias.isEmpty ? null : rawAlias,
        extendsObjectId: existing?.extendsObjectId,
        description: descCtrl.text.trim(),
        aggregateRoot: aggregateRoot,
        valueObject: existing?.valueObject ?? false,
        attributes: existing?.attributes ?? const [],
        relations: existing?.relations ?? const [],
        lifecycleStates: existing?.lifecycleStates ?? const [],
        lifecycleTransitions: existing?.lifecycleTransitions ?? const [],
      );
      final list = BusinessObjectOperations.upsertObject(
        project.businessObjects,
        obj,
      );
      await widget.controller.updateProject(
        project.copyWith(
          businessObjects: list,
          implementationStates: {
            ...project.implementationStates,
            obj.id: implementationState,
          },
        ),
      );
    }

    nameCtrl.dispose();
    techCtrl.dispose();
    aliasCtrl.dispose();
    descCtrl.dispose();
  }

  Future<void> _editAttributeDialog(
    BuildContext context,
    SpecForgeProject project,
    BusinessObjectSpec object, {
    List<String> parentAttrPath = const <String>[],
    BusinessAttribute? existing,
    bool showTechnicalInfo = true,
  }) async {
    final linkedDomainId =
        project.activeFeature.objectSyncBaselines[object.id]?.sourceDomainId;
    final linkedDomain = linkedDomainId == null
        ? null
        : widget.controller.domainCatalog.domains
              .where((d) => d.id == linkedDomainId)
              .firstOrNull;
    final linkedBc = linkedDomain == null
        ? null
        : widget.controller.domainCatalog.boundedContexts
              .where((b) => b.domainId == linkedDomain.id)
              .firstOrNull;
    final attr = await showBusinessAttributeEditorDialog(
      context,
      project: project,
      existing: existing,
      isSubAttribute: parentAttrPath.isNotEmpty,
      showTechnicalInfo: showTechnicalInfo,
      glossaryGovernance: widget.controller.glossaryGovernance,
      modelPreferences: widget.controller.modelPreferences,
      governanceScope: GlossaryModelingScope.specAttributes,
      governanceTargetKind: GlossaryTargetKind.specAttributeName,
      domainId: linkedDomain?.id,
      domainName: linkedDomain?.name,
      boundedContextId: linkedBc?.id,
      boundedContextName: linkedBc?.name,
    );
    if (attr == null) return;

    final updatedObj = BusinessObjectOperations.upsertAttributeAtPath(
      object,
      parentAttrPath: parentAttrPath,
      attribute: attr,
    );
    try {
      updatedObj.validate();
      await _replaceObject(project, updatedObj);
    } on FormatException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  String _resolveTreeNodeNameText({
    required SpecForgeProject project,
    required BusinessObjectSpec object,
    required BusinessObjectTreeSelectionTarget? meta,
    required bool showTechnicalInfo,
  }) {
    if (meta == null) return '';
    if (showTechnicalInfo) {
      if (meta.displayName.isNotEmpty) return meta.displayName;
    } else {
      if (meta.businessName.isNotEmpty) return meta.businessName;
    }
    if (meta.isRelation && meta.relationId.isNotEmpty) {
      final rel = object.relations
          .where((r) => r.id == meta.relationId)
          .firstOrNull;
      if (rel != null) return rel.name;
    }
    if (meta.attributePath.isNotEmpty) {
      final attr = BusinessObjectOperations.findAttributeByPath(
        object.attributes,
        meta.attributePath,
      );
      if (attr != null) {
        if (!showTechnicalInfo) {
          final title = attr.schemaConstraints.title?.trim() ?? '';
          if (title.isNotEmpty) return title;
        }
        return attr.name;
      }
    }
    return meta.displayName;
  }

  String _resolveTreeNodeTypeText({
    required SpecForgeProject project,
    required BusinessObjectSpec object,
    required BusinessObjectTreeSelectionTarget? meta,
    required bool showTechnicalInfo,
  }) {
    if (meta == null) return '';
    if (showTechnicalInfo) {
      return meta.displayType;
    }
    if (meta.businessType.isNotEmpty) {
      return meta.businessType;
    }
    if (meta.isRelation && meta.relationId.isNotEmpty) {
      final rel = object.relations
          .where((r) => r.id == meta.relationId)
          .firstOrNull;
      if (rel != null) {
        final target = project.findBusinessObject(rel.targetObjectId);
        final prefix = switch (rel.cardinality) {
          BusinessRelationCardinality.oneToOne => 'Lien',
          BusinessRelationCardinality.oneToMany => 'Liste',
          BusinessRelationCardinality.manyToMany => 'Liens',
        };
        return '$prefix → ${target?.name ?? 'Objet lié'}';
      }
    }
    if (meta.attributePath.isNotEmpty) {
      final attr = BusinessObjectOperations.findAttributeByPath(
        object.attributes,
        meta.attributePath,
      );
      if (attr != null) {
        if (attr.type == BusinessAttributeType.reference) {
          final target = project.findBusinessObject(attr.referenceObjectId);
          final targetName = target?.name ?? 'Objet lié';
          return attr.isArray ? 'Liste → $targetName' : 'Référence → $targetName';
        }
        if (attr.type == BusinessAttributeType.object) {
          return attr.isArray ? 'Liste de sous-objets' : 'Sous-objet';
        }
        return attr.isArray ? 'Liste · ${attr.type.label}' : attr.type.label;
      }
    }
    return meta.displayType;
  }

  Widget _wrapWithNodeTooltip({
    required BuildContext context,
    required SpecForgeProject project,
    required BusinessObjectTreeSelectionTarget? meta,
    required Widget child,
    bool showTechnicalInfo = true,
  }) {
    if (meta == null) return child;
    return _LazyTreeNodeTooltip(
      project: project,
      meta: meta,
      showTechnicalInfo: showTechnicalInfo,
      child: child,
    );
  }

  Future<void> _normalizeAllIdentifiers(SpecForgeProject project) async {
    final result =
        BusinessObjectOperations.autoFixIdentifiersAndMissingReferences(
          project,
          catalog: widget.controller.domainCatalog,
        );
    if (result.hasChanges) {
      await widget.controller.updateProject(result.project);
    }
    if (!mounted) return;
    if (result.importedObjectNames.isNotEmpty) {
      final importedLabel = result.importedObjectNames.join(', ');
      final suffix = result.unresolvedReferences.isNotEmpty
          ? ' (${result.unresolvedReferences.length} référence(s) toujours introuvable(s))'
          : '';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Objet(s) récupéré(s) depuis les autres features : $importedLabel$suffix.',
          ),
        ),
      );
    } else if (!result.hasChanges && result.unresolvedReferences.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Aucun objet correspondant trouvé dans les autres features du projet / évolution (${result.unresolvedReferences.join(', ')}).',
          ),
        ),
      );
    }
  }
}

class _ObjectSyncBadgePill extends StatelessWidget {
  const _ObjectSyncBadgePill({
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.borderColor,
    required this.onTap,
    this.icon,
    this.deltaLabel,
    this.tooltip,
    super.key,
  });

  final String label;
  final String? deltaLabel;
  final String? tooltip;
  final Color backgroundColor;
  final Color foregroundColor;
  final Color borderColor;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final pill = Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(
            color: backgroundColor,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: borderColor),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final hasBoundedWidth = constraints.maxWidth.isFinite;
              final showDelta =
                  deltaLabel != null &&
                  deltaLabel!.isNotEmpty &&
                  (!hasBoundedWidth || constraints.maxWidth >= 90);
              final maxDeltaWidth = hasBoundedWidth
                  ? (constraints.maxWidth * 0.52).clamp(0.0, 124.0)
                  : 124.0;
              return Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 4,
                children: [
                  if (icon != null)
                    Icon(icon, size: 12, color: foregroundColor),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: foregroundColor,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        height: 1.15,
                      ),
                    ),
                  ),
                  if (showDelta) ...[
                    Text(
                      '·',
                      style: TextStyle(
                        color: foregroundColor.withValues(alpha: 0.72),
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        height: 1.15,
                      ),
                    ),
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: maxDeltaWidth),
                      child: Text(
                        deltaLabel!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: foregroundColor,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          height: 1.15,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
    if (tooltip == null || tooltip!.isEmpty) return pill;
    return Tooltip(message: tooltip!, child: pill);
  }
}

class _RepoStickyHeaderWithSyncBadgeDelegate
    extends SliverPersistentHeaderDelegate {
  const _RepoStickyHeaderWithSyncBadgeDelegate({
    required this.entry,
    required this.isExpanded,
    required this.isObjectSelected,
    required this.isHeaderHighlighted,
    required this.overAttrLimit,
    required this.borderColor,
    required this.borderWidth,
    required this.theme,
    required this.colors,
    required this.syncBadge,
    required this.badgeSignature,
    required this.stateChip,
    required this.onSelectObject,
    required this.onToggleExpanded,
    this.moderationEntry,
    this.onModerate,
    this.showTechnicalInfo = true,
  });

  static const double _headerHeight = 88.0;

  final RepoTreeEntry entry;
  final bool isExpanded;
  final bool isObjectSelected;
  final bool isHeaderHighlighted;
  final bool overAttrLimit;
  final Color borderColor;
  final double borderWidth;
  final ThemeData theme;
  final ColorScheme colors;
  final Widget syncBadge;
  final String badgeSignature;
  final Widget stateChip;
  final VoidCallback onSelectObject;
  final VoidCallback onToggleExpanded;
  final ReverseSpecModerationEntry? moderationEntry;
  final ReverseSpecModerateCallback? onModerate;
  final bool showTechnicalInfo;

  @override
  double get minExtent => _headerHeight;

  @override
  double get maxExtent => _headerHeight;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final obj = entry.object;
    final totalAttrs = obj.totalAttributeCount;
    final bgColor = isHeaderHighlighted
        ? Color.alphaBlend(
            colors.primaryContainer.withValues(alpha: 0.42),
            colors.surface,
          )
        : colors.surfaceContainerLow;
    final borderSide = BorderSide(color: borderColor, width: borderWidth);

    return Container(
      key: ValueKey('spec-objects-repo-tile-${obj.id}'),
      height: _headerHeight,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: isExpanded
            ? const BorderRadius.vertical(top: Radius.circular(10))
            : BorderRadius.circular(10),
        border: Border.fromBorderSide(borderSide),
        boxShadow: overlapsContent
            ? [
                BoxShadow(
                  color: colors.shadow.withValues(alpha: 0.08),
                  blurRadius: 4,
                  offset: const Offset(0, 2),
                ),
              ]
            : null,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onSelectObject,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 5, 10, 5),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                IconButton(
                  key: ValueKey('spec-objects-repo-toggle-${obj.id}'),
                  tooltip: isExpanded ? 'Replier' : 'Déplier',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 28,
                    minHeight: 28,
                  ),
                  onPressed: onToggleExpanded,
                  icon: Icon(
                    isExpanded
                        ? Icons.expand_more_rounded
                        : Icons.chevron_right_rounded,
                    size: 20,
                    color: colors.onSurfaceVariant,
                  ),
                ),
                SpecChatFocusToggle(itemId: obj.id),
                const SizedBox(width: 4),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            obj.aggregateRoot
                                ? Icons.hub_rounded
                                : Icons.account_tree_outlined,
                            size: 15,
                            color: obj.aggregateRoot
                                ? colors.primary
                                : colors.secondary,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              obj.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (moderationEntry != null) ...[
                            const SizedBox(width: 6),
                            ReverseSpecModerationBadge(
                              entry: moderationEntry,
                              showQuickApprove: onModerate != null,
                              onModerate: onModerate,
                            ),
                          ],
                          if (showTechnicalInfo) ...[
                            const SizedBox(width: 6),
                            buildRepoSchemaStatusBadge(
                              context,
                              entry: entry,
                              theme: theme,
                              colors: colors,
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 3),
                      LayoutBuilder(
                        builder: (context, rowConstraints) {
                          final maxChipsWidth =
                              (rowConstraints.maxWidth * 0.58).clamp(
                                0.0,
                                180.0,
                              );
                          final subtitleText = showTechnicalInfo
                              ? '${entry.repoAlias} · ${obj.technicalName}'
                              : (obj.description.trim().isNotEmpty
                                    ? obj.description.trim()
                                    : (obj.aggregateRoot
                                          ? 'Objet principal'
                                          : 'Objet lié'));
                          final showAlert = showTechnicalInfo && overAttrLimit;
                          return Row(
                            children: [
                              Expanded(
                                child: Text(
                                  subtitleText,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontFamily: showTechnicalInfo
                                        ? 'monospace'
                                        : null,
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth: maxChipsWidth,
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerRight,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (showTechnicalInfo ||
                                          obj.description.trim().isNotEmpty) ...[
                                        RepoCardChip(
                                          label: showTechnicalInfo
                                              ? obj.kindLabel
                                              : (obj.aggregateRoot
                                                    ? 'Principal'
                                                    : 'Lié'),
                                          bg: obj.aggregateRoot
                                              ? colors.primaryContainer
                                                    .withValues(alpha: 0.7)
                                              : colors.surfaceContainerHighest,
                                          fg: obj.aggregateRoot
                                              ? colors.onPrimaryContainer
                                              : colors.onSurfaceVariant,
                                        ),
                                        const SizedBox(width: 4),
                                      ],
                                      RepoCardChip(
                                        key: showAlert
                                            ? ValueKey(
                                                'spec-object-attr-limit-badge-${obj.id}',
                                              )
                                            : null,
                                        label: showTechnicalInfo
                                            ? '$totalAttrs/${BusinessObjectSpec.maxAttributesPerObject} attr.'
                                            : '$totalAttrs champ${totalAttrs > 1 ? 's' : ''}',
                                        bg: showAlert
                                            ? colors.errorContainer
                                            : colors.surfaceContainerHighest,
                                        fg: showAlert
                                            ? colors.onErrorContainer
                                            : colors.onSurfaceVariant,
                                        onTap: showAlert
                                            ? () => showObjectAttrLimitAnomalyDialog(
                                                context,
                                                object: obj,
                                                totalAttrs: totalAttrs,
                                              )
                                            : null,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          stateChip,
                          const SizedBox(width: 6),
                          Flexible(child: syncBadge),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(
    covariant _RepoStickyHeaderWithSyncBadgeDelegate oldDelegate,
  ) {
    return oldDelegate.entry.object != entry.object ||
        oldDelegate.entry.repoAlias != entry.repoAlias ||
        oldDelegate.entry.isSchemaValid != entry.isSchemaValid ||
        oldDelegate.entry.schemaIssueCount != entry.schemaIssueCount ||
        oldDelegate.isExpanded != isExpanded ||
        oldDelegate.isObjectSelected != isObjectSelected ||
        oldDelegate.isHeaderHighlighted != isHeaderHighlighted ||
        oldDelegate.overAttrLimit != overAttrLimit ||
        oldDelegate.showTechnicalInfo != showTechnicalInfo ||
        oldDelegate.borderColor != borderColor ||
        oldDelegate.borderWidth != borderWidth ||
        oldDelegate.badgeSignature != badgeSignature ||
        oldDelegate.moderationEntry != moderationEntry ||
        oldDelegate.theme.brightness != theme.brightness;
  }
}

class _HighlightedStickyHeaderDelegate extends SliverPersistentHeaderDelegate {
  const _HighlightedStickyHeaderDelegate({
    required this.inner,
    required this.objectId,
    required this.highlightActive,
    required this.highlightRevision,
  });

  final SliverPersistentHeaderDelegate inner;
  final String objectId;
  final bool highlightActive;
  final int highlightRevision;

  @override
  double get minExtent => inner.minExtent;

  @override
  double get maxExtent => inner.maxExtent;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) => SpecFocusHighlight(
    key: ValueKey('spec-focus-highlight-object-$objectId'),
    active: highlightActive,
    revision: highlightRevision,
    borderRadius: 10,
    autoScroll: false,
    child: inner.build(context, shrinkOffset, overlapsContent),
  );

  @override
  bool shouldRebuild(covariant _HighlightedStickyHeaderDelegate oldDelegate) =>
      oldDelegate.objectId != objectId ||
      oldDelegate.highlightActive != highlightActive ||
      oldDelegate.highlightRevision != highlightRevision ||
      oldDelegate.inner.runtimeType != inner.runtimeType ||
      inner.shouldRebuild(oldDelegate.inner);
}

/// Tooltip paresseux pour les cellules de `SuperTreeView` : ne résout l'objet,
/// l'attribut/relation et ne construit [TreeNodeTooltipCard] qu'après 2 secondes
/// de survol effectif, évitant des centaines d'allocations au montage de l'arbre.
class _LazyTreeNodeTooltip extends StatefulWidget {
  const _LazyTreeNodeTooltip({
    required this.project,
    required this.meta,
    required this.showTechnicalInfo,
    required this.child,
  });

  final SpecForgeProject project;
  final BusinessObjectTreeSelectionTarget meta;
  final bool showTechnicalInfo;
  final Widget child;

  @override
  State<_LazyTreeNodeTooltip> createState() => _LazyTreeNodeTooltipState();
}

class _LazyTreeNodeTooltipState extends State<_LazyTreeNodeTooltip> {
  static const Duration _waitDuration = Duration(seconds: 2);
  static const Duration _showDuration = Duration(seconds: 12);

  final OverlayPortalController _portalController = OverlayPortalController();
  Timer? _showTimer;
  Timer? _hideTimer;
  Offset _anchorGlobal = Offset.zero;
  Size _anchorSize = Size.zero;

  void _cancelTimers() {
    _showTimer?.cancel();
    _showTimer = null;
    _hideTimer?.cancel();
    _hideTimer = null;
  }

  void _onEnter() {
    _cancelTimers();
    _showTimer = Timer(_waitDuration, () {
      if (!mounted) return;
      final ro = context.findRenderObject();
      if (ro is RenderBox && ro.attached) {
        _anchorGlobal = ro.localToGlobal(Offset.zero);
        _anchorSize = ro.size;
      }
      _portalController.show();
      _hideTimer = Timer(_showDuration, _hide);
    });
  }

  void _hide() {
    _cancelTimers();
    if (_portalController.isShowing) {
      _portalController.hide();
    }
  }

  @override
  void dispose() {
    _cancelTimers();
    super.dispose();
  }

  Widget _buildOverlay(BuildContext context) {
    final object = widget.project.findBusinessObject(widget.meta.objectId);
    if (object == null) return const SizedBox.shrink();
    final attr = widget.meta.attributePath.isNotEmpty
        ? BusinessObjectOperations.findAttributeByPath(
            object.attributes,
            widget.meta.attributePath,
          )
        : null;
    final rel = widget.meta.isRelation && widget.meta.relationId.isNotEmpty
        ? object.relations
            .where((r) => r.id == widget.meta.relationId)
            .firstOrNull
        : null;
    final theme = Theme.of(context);
    final visual = visualForBusinessObjectNode(
      widget.meta,
      theme.colorScheme,
      theme.brightness,
      showTechnicalInfo: widget.showTechnicalInfo,
    );
    final screen = MediaQuery.sizeOf(context);
    const maxTooltipWidth = 420.0;
    const margin = 12.0;
    final preferredLeft = _anchorGlobal.dx.clamp(
      margin,
      (screen.width - maxTooltipWidth - margin).clamp(margin, screen.width),
    );
    final showAbove = _anchorGlobal.dy > 260;

    return Positioned(
      left: preferredLeft,
      top: showAbove ? null : (_anchorGlobal.dy + _anchorSize.height + 6),
      bottom: showAbove ? (screen.height - _anchorGlobal.dy + 6) : null,
      child: IgnorePointer(
        child: Material(
          type: MaterialType.transparency,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: maxTooltipWidth),
            child: TreeNodeTooltipCard(
              project: widget.project,
              object: object,
              attribute: attr,
              attributePath: widget.meta.attributePath,
              relation: rel,
              visual: visual,
              showTechnicalInfo: widget.showTechnicalInfo,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => OverlayPortal(
    controller: _portalController,
    overlayChildBuilder: _buildOverlay,
    child: MouseRegion(
      opaque: false,
      onEnter: (_) => _onEnter(),
      onExit: (_) => _hide(),
      child: widget.child,
    ),
  );
}



