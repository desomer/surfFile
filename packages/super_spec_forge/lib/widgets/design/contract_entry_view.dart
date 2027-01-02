/// Fiche d'un modèle ou contrat ouverte depuis le catalogue d'un domaine :
/// chat IA et détail de son unique objet (arbre `SuperTreeView` + inspecteur).
library;

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:highlight/languages/yaml.dart' as yaml_lang;
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_schema_dsl/super_schema_dsl.dart';

import '../../ai/domain_model_ai.dart';
import '../../models/business_object_spec.dart';
import '../../models/domain_contracts.dart';
import '../../models/domain_layer_spec.dart';
import '../../models/glossary_governance.dart';
import '../../models/spec_coherence_issue.dart';
import '../../models/spec_forge_project.dart';
import '../../models/value_object_spec.dart';
import '../../services/business_object_operations.dart';
import '../../services/contract_delivery_tracker.dart';
import '../../services/design_evolution_analyzer.dart';
import '../../services/exporters/spec_super_designer_exporter.dart';
import '../../services/glossary_governance_analyzer.dart';
import '../../services/spec_design_drift_analyzer.dart';
import '../../services/spec_forge_controller.dart';
import '../../services/spec_schema_dsl_bridge.dart';
import '../../services/value_object_primitive_detector.dart';
import '../dialog_controllers.dart';
import '../form_dialog.dart';
import '../spec_anomaly_dialog.dart';
import '../spec_forge_glass.dart';
import '../spec_forge_prism_scope.dart';
import '../spec_split_handle.dart';
import '../workspace/attribute_constraints_editor.dart';
import '../workspace/business_objects/business_object_inspector_panes.dart';
import '../workspace/business_objects/business_object_tree_models.dart';
import '../workspace/json_schema_viewer_dialog.dart';
import '../workspace/markdown_viewer_dialog.dart';
import 'contract_model_chat_pane.dart';
import 'contract_usages_tab.dart';
import 'iteration_snapshot_dialogs.dart';
import 'value_object_editor_dialog.dart';

/// Icône de chaque étape, partagée par l'arbre, le formulaire et la fiche.
const contractStageIcons = {
  ContractStage.design: Icons.build,
  ContractStage.validation: Icons.check_circle,
  ContractStage.code: Icons.code,
  ContractStage.delivery: Icons.flag,
};

/// Libellé de chaque étape.
const contractStageLabels = {
  ContractStage.design: 'Conception',
  ContractStage.validation: 'Validation',
  ContractStage.code: 'Code',
  ContractStage.delivery: 'Livraison',
};

/// Libellé de chaque avancement.
const contractStatusLabels = {
  ContractStatus.pending: 'À faire',
  ContractStatus.inProgress: 'En cours',
  ContractStatus.done: 'Terminé',
};

/// Libellé de l'étape « Livraison » d'un contrat modifié après sa livraison.
const modifiedSinceDeliveryLabel = 'Livré, modifié depuis';

/// Couleur de l'indicateur d'une étape selon son avancement.
Color contractStatusColor(ContractStatus? status, ColorScheme colors) =>
    switch (status) {
      ContractStatus.done => Colors.green,
      ContractStatus.inProgress => Colors.orange,
      _ => colors.outline,
    };

/// Couleur du badge d'un type DSL.
Color contractTypeColor(String type) => switch (type) {
  'model' || 'part' => Colors.blue.shade700,
  'component' => Colors.teal.shade700,
  'eventxpayloaddto' || 'eventxenvelopedto' => Colors.deepPurple,
  'flatfile' => Colors.blueGrey.shade700,
  _ => Colors.indigo,
};

/// Bandeau compact des 4 indicateurs d'avancement ([ContractStage]),
/// cliquables lorsque [onStageTap] est renseigné.
class ContractPhaseStatusStrip extends StatelessWidget {
  /// Crée un bandeau d'indicateurs d'avancement.
  const ContractPhaseStatusStrip({
    required this.keyPrefix,
    required this.states,
    this.onStageTap,
    this.iconSize = 16,
    this.isModifiedSinceDelivery = false,
    super.key,
  });

  /// Préfixe de clé appliqué à chaque icône (`$keyPrefix-${stage.name}`).
  final String keyPrefix;

  /// Statuts par étape (les étapes absentes valent [ContractStatus.pending]).
  final Map<ContractStage, ContractStatus> states;

  /// Callback optionnel déclenché lorsqu'on clique sur une étape.
  final ValueChanged<ContractStage>? onStageTap;

  /// Taille des icônes d'étape.
  final double iconSize;

  /// Vrai pour un contrat modifié après sa livraison.
  final bool isModifiedSinceDelivery;

  Color _colorOf(ContractStage stage, ColorScheme colors) => contractStatusColor(
    isModifiedSinceDelivery && stage == ContractStage.delivery
        ? ContractStatus.inProgress
        : states[stage],
    colors,
  );

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final callback = onStageTap;
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 4,
      children: [
        for (final stage in ContractStage.values)
          Tooltip(
            message: isModifiedSinceDelivery && stage == ContractStage.delivery
                ? '$modifiedSinceDeliveryLabel'
                      '${callback != null ? ' (cliquer quand la modification est livrée)' : ''}'
                : '${contractStageLabels[stage]} : '
                      '${contractStatusLabels[states[stage] ?? ContractStatus.pending]}'
                      '${callback != null ? ' (cliquer pour changer)' : ''}',
            child: callback == null
                ? Padding(
                    key: ValueKey('$keyPrefix-${stage.name}'),
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      contractStageIcons[stage],
                      size: iconSize,
                      color: _colorOf(stage, colors),
                    ),
                  )
                : InkWell(
                    key: ValueKey('$keyPrefix-${stage.name}'),
                    borderRadius: BorderRadius.circular(6),
                    onTap: () => callback(stage),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(
                        contractStageIcons[stage],
                        size: iconSize,
                        color: _colorOf(stage, colors),
                      ),
                    ),
                  ),
          ),
      ],
    );
  }
}

/// Page de détail d'une entrée du catalogue : identité et avancement, puis
/// chat IA | détail de l'objet, comme l'étape Spec « Objets métier » mais
/// pour un seul objet stocké dans le domaine sous l'ID de l'entrée.
class ContractEntryView extends StatefulWidget {
  /// Crée la fiche de [entry] dans le document [document] du domaine [domainId].
  const ContractEntryView({
    required this.controller,
    required this.domainId,
    required this.document,
    required this.entry,
    this.onOpenDomainLayer,
    this.onOpenValueObjectsCatalog,
    this.onOpenEntry,
    this.onOpenUseCase,
    this.onOpenValueObject,
    this.initiallyShowUsages = false,
    this.pickAttachments,
    this.pasteAttachments,
    this.hasClipboardMedia,
    this.pasteClipboardMedia,
    this.schemaViewerSurfaceBuilder,
    this.schemaBrowserLauncher,
    this.repositoryPreviewBuilder,
    super.key,
  });

  /// Contrôleur qui persiste l'objet et le chat dans le domaine.
  final SpecForgeController controller;

  /// Domaine propriétaire du document.
  final String domainId;

  /// Document du domaine, dernière version enregistrée.
  final DomainContracts document;

  /// Entrée DSL affichée.
  final JsonNode entry;

  /// Ouvre la page dédiée à la couche Domain (Architecture Hexagonale) de cet objet.
  final VoidCallback? onOpenDomainLayer;

  /// Ouvre le Catalogue des Value Objects contextualisé sur [domainId].
  final VoidCallback? onOpenValueObjectsCatalog;

  /// Ouvre la fiche d'un autre objet du même domaine.
  final ValueChanged<String>? onOpenEntry;

  /// Ouvre un cas d'usage du même domaine.
  final ValueChanged<String>? onOpenUseCase;

  /// Ouvre un Value Object dans son catalogue.
  final ValueChanged<ResolvedValueObject>? onOpenValueObject;

  /// Ouvre la fiche sur l'onglet « Utilisé par ».
  final bool initiallyShowUsages;

  /// Remplacent les accès fichiers et presse-papiers du chat (tests).
  final Future<List<VibeChatAttachment>> Function()? pickAttachments;
  final Future<List<VibeChatAttachment>> Function()? pasteAttachments;
  final bool Function()? hasClipboardMedia;
  final Future<List<VibeChatAttachment>> Function()? pasteClipboardMedia;

  /// Constructeur optionnel pour remplacer la WebView dans l'onglet « Repository » (tests).
  final SpecMarkdownViewerSurfaceBuilder? schemaViewerSurfaceBuilder;

  /// Lanceur navigateur optionnel pour l'ouverture du `.html` généré (tests).
  final SpecMarkdownBrowserLauncher? schemaBrowserLauncher;

  /// Surcharge optionnelle du calcul d'aperçu Repository (utilisée en test pour
  /// vérifier la résilience de l'onglet « Repository » face à un schéma invalide).
  @visibleForTesting
  final ({
    String alias,
    Map<String, Object?> schema,
    Map<String, Object?> seed,
  })
  Function(SpecForgeProject project, BusinessObjectSpec object)?
  repositoryPreviewBuilder;

  @override
  State<ContractEntryView> createState() => _ContractEntryViewState();
}

/// Objet affiché, projet temporaire servant aux éditeurs d'attributs, et
/// index des nœuds de l'arbre par `nodePath`.
typedef _ModelSnapshot = ({
  SpecForgeProject project,
  BusinessObjectSpec object,
  Map<String, BusinessObjectTreeSelectionTarget> targets,
  String? error,
});

class _ContractEntryViewState extends State<ContractEntryView> {
  static const _repo = 'contract_model_tree';
  static const _defaultChatFraction = 0.36;
  static const _defaultTreeFraction = 0.5;

  final _store = JsonRepositoryStore(Directory.systemTemp);
  bool _registered = false;
  double _chatFraction = _defaultChatFraction;
  double _treeFraction = _defaultTreeFraction;
  DomainContracts? _syncedDocument;
  String? _syncedEntryId;
  int _syncedVoHash = 0;
  Object? _syncedModelPreferences;
  late _ModelSnapshot _model;
  ({
    SuperDesignerExportBundle? bundle,
    String? error,
    String title,
    String filenameStem,
    String exportDomainSlug,
  })
  _repositoryPreview = (
    bundle: null,
    error: null,
    title: '',
    filenameStem: '',
    exportDomainSlug: '',
  );

  List<ResolvedValueObject> get _resolvedValueObjects =>
      widget.controller.domainCatalog.resolvedValueObjectsForDomain(
        widget.domainId,
      );

  List<ValueObjectSpec> get _valueObjectSpecs => [
    for (final item in _resolvedValueObjects) item.spec,
  ];

  DomainContracts get _effectiveDocument =>
      widget.controller.domainCatalog.domains
          .where((d) => d.id == widget.domainId)
          .firstOrNull
          ?.contracts ??
      widget.document;

  JsonNode get _effectiveEntry =>
      _effectiveDocument.entryById(widget.entry.id) ?? widget.entry;

  void _onControllerChanged() {
    if (!mounted) return;
    setState(_sync);
  }

  final _filterCtrl = TextEditingController();
  bool _showFilterBar = false;
  String? _syncedFilter;
  List<String> _syncedFocus = const [];
  bool _syncedShowSubObjects = false;
  final _treeController = SuperTreeViewController();

  /// Cible du type de chaque nœud de l'arbre, indexée comme les nœuds.
  Map<String, ({String attributeId, String objectName, String valueObjectId})>
  _links = const {};

  /// Nœud sélectionné à l'intérieur d'un sous-objet déplié. Le chemin porté par
  /// le contrôleur ne désigne que les attributs de l'objet affiché.
  String? _nestedNodePath;
  final ValueNotifier<String> _yamlErrorNotifier = ValueNotifier<String>('');
  late final CodeEditorConfig _codeEditorConfig;
  String _yamlText = '';
  bool _yamlDirty = false;

  /// Attribut sélectionné (vide = objet entier), repéré par ses IDs et porté
  /// par le contrôleur : il survit aux réordonnancements et l'IA le pilote
  /// (`focus_stage_or_object`) comme dans l'étape Spec « Objets métier ».
  List<String> get _focusPath => widget.controller.domainModelAttributePath(
    widget.domainId,
    widget.entry.id,
  );

  /// Filtre de l'arbre, partagé avec l'outil IA `filter_business_objects`.
  String get _filter =>
      widget.controller.domainModelFilter(widget.domainId, widget.entry.id);

  @override
  void initState() {
    super.initState();
    _codeEditorConfig = CodeEditorConfig(
      mode: yaml_lang.yaml,
      type: 'yaml',
      getText: () => _yamlText,
      onChange: (String value, CodeEditorConfig _) {
        _yamlText = value;
        _yamlDirty = true;
        var err = '';
        try {
          SpecSchemaDslBridge.applySingleObjectYamlSource(
            value,
            current: _model.object,
            referenceTargets: _effectiveDocument.referenceTargetsOf(
              _effectiveEntry,
            ),
            valueObjects: _valueObjectSpecs,
            inheritedAttributes: _inheritedAttributes,
          );
        } on FormatException catch (e) {
          err = e.message;
        }
        _yamlErrorNotifier.value = err;
      },
      notifError: _yamlErrorNotifier,
      useLargeTextViewer: false,
    );
    widget.controller.addListener(_onControllerChanged);
    _sync(forceYaml: true);
  }

  @override
  void didUpdateWidget(ContractEntryView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
    }
    _sync();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    _filterCtrl.dispose();
    _yamlErrorNotifier.dispose();
    _store.dispose();
    super.dispose();
  }

  String? get _selectedNodePath {
    if (_nestedNodePath != null) return _nestedNodePath;
    final path = _focusPath;
    if (path.isEmpty) return null;
    for (final MapEntry(key: nodePath, value: target)
        in _model.targets.entries) {
      if (target.objectId == _model.object.id &&
          _samePath(target.attributePath, path)) {
        return nodePath;
      }
    }
    return null;
  }

  static bool _samePath(List<String> a, List<String> b) =>
      a.length == b.length &&
      [for (var i = 0; i < a.length; i++) a[i] == b[i]].every((same) => same);

  /// Reconstruit l'objet et l'arbre quand le document, l'entrée ou le filtre
  /// change ; un simple changement de focus ne fait que resurligner le nœud.
  void _sync({bool forceYaml = false}) {
    final document = _effectiveDocument;
    final entry = _effectiveEntry;
    final filter = _filter;
    final entryChanged = entry.id != _syncedEntryId;
    if (entryChanged || filter != _syncedFilter) {
      if (_filterCtrl.text != filter) {
        _filterCtrl.value = TextEditingValue(
          text: filter,
          selection: TextSelection.collapsed(offset: filter.length),
        );
      }
      if (entryChanged) {
        _showFilterBar = false;
        _yamlDirty = false;
      }
      if (filter.trim().isNotEmpty) _showFilterBar = true;
    }
    final voSpecs = _valueObjectSpecs;
    final voHash = Object.hashAll(voSpecs);
    final modelPrefs = widget.controller.modelPreferences;
    final showSubObjects = widget.controller.showDomainModelSubObjects;
    if (!forceYaml &&
        identical(document, _syncedDocument) &&
        !entryChanged &&
        filter == _syncedFilter &&
        voHash == _syncedVoHash &&
        showSubObjects == _syncedShowSubObjects &&
        modelPrefs == _syncedModelPreferences) {
      if (!_samePath(_focusPath, _syncedFocus)) {
        _syncedFocus = _focusPath;
        _nestedNodePath = null;
        if (_registered) _highlightSelection();
      }
      return;
    }
    _syncedDocument = document;
    _syncedEntryId = entry.id;
    _syncedFilter = filter;
    _syncedFocus = _focusPath;
    _syncedVoHash = voHash;
    _syncedModelPreferences = modelPrefs;
    _syncedShowSubObjects = showSubObjects;
    _nestedNodePath = null;

    // Même projet temporaire que l'agent IA : l'objet et, comme cibles des
    // références / de l'héritage, les autres entrées du domaine.
    final project = DomainModelAiAgent.modelProject(
      document,
      entry,
      domainId: widget.domainId,
      modelPreferences: widget.controller.modelPreferences,
    );
    final object = project.businessObjects.first;
    final effectiveAttrs = document.effectiveAttributesOf(entry);

    var nodes = const <Map<String, Object?>>[];
    String? error;
    // Sans attribut (propre ni hérité), le DSL écrirait un `id` fictif : l'arbre reste vide.
    if (effectiveAttrs.isNotEmpty) {
      try {
        final roots = SpecSchemaDslBridge.buildTreeNodes(
          project,
          valueObjects: voSpecs,
        );
        final root = roots
            .where((node) => node['objectId'] == object.id)
            .firstOrNull;
        final own = [
          if (root?['children'] case final List children)
            for (final child in children)
              if (child is Map<String, Object?>) child,
        ];
        nodes = BusinessObjectOperations.filterTreeNodes(
          showSubObjects
              ? BusinessObjectOperations.expandReferencedNodes(
                  own,
                  rootNodes: roots,
                  openObjectIds: {object.id},
                )
              : own,
          filter,
        );
      } on FormatException catch (e) {
        error = e.message;
      }
    }

    final targets = <String, BusinessObjectTreeSelectionTarget>{};
    final links =
        <
          String,
          ({String attributeId, String objectName, String valueObjectId})
        >{};
    void index(Map<String, Object?> node, String nodePath) {
      final relationId = (node['relationId'] as String?) ?? '';
      targets[nodePath] = BusinessObjectTreeSelectionTarget(
        nodePath: nodePath,
        objectId: '${node['objectId']}',
        relationId: relationId,
        attributePath: [
          if (node['attributePath'] case final List path)
            for (final id in path) '$id',
        ],
        isRootObject: false,
        isRelation: relationId.isNotEmpty,
        isArray: node['isArray'] == true,
        isRequired: node['isRequired'] == true,
        attrType: (node['attrType'] as String?) ?? '',
        totalAttributes: (node['totalAttributes'] as int?) ?? 0,
        estimatedMaxRows: node['estimatedMaxRows'] as int?,
        typeIcon: (node['typeIcon'] as String?) ?? 'value',
        displayType: (node['displayType'] as String?) ?? '',
      );
      final isReference =
          relationId.isNotEmpty ||
          node['attrType'] == BusinessAttributeType.reference.name;
      links[nodePath] = (
        attributeId: '${node['attributeId'] ?? ''}',
        objectName: isReference ? '${node['type']}' : '',
        valueObjectId: node['isValueObject'] == true
            ? '${node['valueObjectId'] ?? ''}'
            : '',
      );
      if (node['children'] case final List children) {
        for (final (i, child) in children.indexed) {
          if (child is Map<String, Object?>) {
            index(child, '$nodePath.children[$i]');
          }
        }
      }
    }

    for (final (i, node) in nodes.indexed) {
      index(node, 'nodes[$i]');
    }
    _model = (project: project, object: object, targets: targets, error: error);
    _links = links;
    _repositoryPreview = _computeRepositoryPreview(
      document: document,
      entry: entry,
      project: project,
      object: object,
      resolvedVos: _resolvedValueObjects,
    );

    if (!_yamlDirty || forceYaml || entryChanged) {
      _yamlText = SpecSchemaDslBridge.toSingleObjectYamlLight(
        project,
        object,
        valueObjects: voSpecs,
      );
      _yamlErrorNotifier.value = '';
      _yamlDirty = false;
      _codeEditorConfig.repaintCode();
    }

    if (_registered) {
      unawaited(
        _store.replaceArray(_repo, 'nodes', nodes).then((_) {
          if (mounted) _highlightSelection();
        }),
      );
    } else {
      _store.registerRepository(
        RepositoryImpl(id: _repo, json: {'nodes': nodes}),
      );
      _registered = true;
    }
  }

  /// Reporte la sélection courante dans le store après un remplacement.
  void _highlightSelection() {
    final binding = _store.bindingOf(_repo).array('nodes');
    final nodePath = _selectedNodePath;
    if (nodePath == null) return binding.clear();
    final root = RegExp(r'^nodes\[(\d+)\]').firstMatch(nodePath);
    binding.select(
      const [],
      root == null ? 0 : int.parse(root.group(1)!),
      nodePath: nodePath,
    );
  }

  void _clearSelection() {
    _nestedNodePath = null;
    _syncedFocus = const [];
    widget.controller.focusDomainModelAttribute(
      widget.domainId,
      widget.entry.id,
      const [],
    );
    _store.bindingOf(_repo).array('nodes').clear();
    setState(() {});
  }

  void _setFilter(String query) {
    if (query.isEmpty && _filterCtrl.text.isNotEmpty) _filterCtrl.clear();
    widget.controller.setDomainModelFilter(
      widget.domainId,
      widget.entry.id,
      query,
    );
  }

  Future<void> _save(BusinessObjectSpec next) async {
    try {
      next.validate();
      await widget.controller.updateDomainModelObject(widget.domainId, next);
    } on Object catch (e) {
      if (e is! FormatException && e is! StateError) rethrow;
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text(e is FormatException ? e.message : '$e')),
      );
    }
  }

  Future<void> _editAttribute({
    List<String> parentPath = const <String>[],
    BusinessAttribute? existing,
  }) async {
    final domain = widget.controller.domainCatalog.domains
        .where((d) => d.id == widget.domainId)
        .firstOrNull;
    final bc = widget.controller.domainCatalog.boundedContexts
        .where((b) => b.domainId == widget.domainId)
        .firstOrNull;
    final attribute = await showBusinessAttributeEditorDialog(
      context,
      project: _model.project,
      existing: existing,
      isSubAttribute: parentPath.isNotEmpty,
      availableValueObjects: _resolvedValueObjects,
      glossaryGovernance: widget.controller.glossaryGovernance,
      modelPreferences: widget.controller.modelPreferences,
      governanceScope: GlossaryModelingScope.designContractsModels,
      governanceTargetKind: GlossaryTargetKind.designContractAttributeName,
      domainId: widget.domainId,
      domainName: domain?.name,
      boundedContextId: bc?.id,
      boundedContextName: bc?.name,
    );
    if (attribute == null || !mounted) return;
    // Relu après le dialogue : l'IA a pu modifier l'objet entre-temps.
    await _save(
      BusinessObjectOperations.upsertAttributeAtPath(
        _model.object,
        parentAttrPath: parentPath,
        attribute: attribute,
      ),
    );
  }

  Future<void> _promoteAttribute(
    BusinessAttribute attribute,
    List<String> path, {
    PrimitiveObsessionSuggestion? suggestion,
  }) async {
    final result = await showPromoteToValueObjectDialog(
      context,
      attribute: attribute,
      availableValueObjects: _resolvedValueObjects,
      suggestedSpec: suggestion?.proposedSpec,
      suggestedExisting: suggestion?.matchedVo,
      initialScope: suggestion?.suggestedScope ?? ValueObjectScope.domain,
    );
    if (result == null || !mounted) return;
    await widget.controller.promoteAttributeToValueObject(
      domainId: widget.domainId,
      entryId: widget.entry.id,
      attributePath: path,
      valueObject: result.valueObject,
      scope: result.scope,
      createIfMissing: !result.useExisting,
    );
  }

  Future<void> _openPrimitiveSuggestionsDialog(
    List<PrimitiveObsessionSuggestion> suggestions,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text(
          'Suggestions Value Objects — ${widget.entry.name} (${suggestions.length})',
        ),
        content: SizedBox(
          width: double.maxFinite,
          height: 380,
          child: ListView.builder(
            itemCount: suggestions.length,
            itemBuilder: (_, index) {
              final s = suggestions[index];
              final isExisting =
                  s.matchKind == PrimitiveObsessionMatchKind.existingCatalogVo;
              return Card(
                elevation: 0,
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  title: Text(
                    '${s.attribute.name} (${s.attribute.type.dslKeyword}) → ${s.proposedSpec.technicalName}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(s.reason),
                  trailing: FilledButton.tonal(
                    key: ValueKey('contract-vo-suggest-apply-${s.attribute.id}'),
                    onPressed: () async {
                      Navigator.pop(dialogCtx);
                      await _promoteAttribute(
                        s.attribute,
                        s.attributePath,
                        suggestion: s,
                      );
                    },
                    child: Text(isExisting ? 'Réutiliser' : 'Promouvoir'),
                  ),
                ),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteAttribute(List<String> path) => _save(
    BusinessObjectOperations.deleteAttributeAtPath(_model.object, path),
  );

  List<BusinessAttribute> get _inheritedAttributes => [
    for (final item in _effectiveDocument.resolvedAttributesOf(_effectiveEntry))
      if (item.isInherited) item.attribute,
  ];

  Future<void> _applyYamlSource() async {
    try {
      final updated = SpecSchemaDslBridge.applySingleObjectYamlSource(
        _yamlText,
        current: _model.object,
        referenceTargets: _effectiveDocument.referenceTargetsOf(
          _effectiveEntry,
        ),
        valueObjects: _valueObjectSpecs,
        inheritedAttributes: _inheritedAttributes,
      );
      _yamlErrorNotifier.value = '';
      setState(() {
        _yamlDirty = false;
      });
      await _save(updated);
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(
            content: Text('Schéma YAML appliqué au modèle.'),
          ),
        );
      }
    } on FormatException catch (e) {
      _yamlErrorNotifier.value = e.message;
    } on Object catch (e) {
      _yamlErrorNotifier.value = '$e';
    }
  }

  Future<void> _editDescription() async {
    final input = TextEditingController(text: _model.object.description);
    final description = await showDialogWithControllers<String>(
      context: context,
      controllers: [input],
      builder: (dialogContext) => FormDialog(
        title: Text('Description de ${widget.entry.name}'),
        width: 640,
        content: TextField(
          key: const ValueKey('contract-model-description-field'),
          controller: input,
          autofocus: true,
          minLines: 3,
          maxLines: 8,
          decoration: const InputDecoration(
            hintText: 'Rôle métier du modèle',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, input.text.trim()),
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
    if (description == null || !mounted) return;
    await _save(_model.object.copyWith(description: description));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final document = _effectiveDocument;
    final entry = _effectiveEntry;
    final details = document.details[entry.id] ?? ContractDetails.defaults;
    final canEdit = SpecForgePrismScope.of(context).canEdit;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildHeader(theme, colors, details, canEdit),
        const Divider(height: 1, thickness: 1),
        Expanded(
          child: _SplitPane(
            isChat: true,
            fraction: _chatFraction,
            defaultFraction: _defaultChatFraction,
            onChanged: (value) => setState(() => _chatFraction = value),
            handleKey: const ValueKey('contract-chat-split-handle'),
            minLeading: 240,
            minTrailing: 420,
            collapsedRail: Container(
              key: const ValueKey('contract-chat-collapsed'),
              width: 38,
              color: SpecForgeGlass.fill(colors),
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                spacing: 8,
                children: [
                  IconButton(
                    key: const ValueKey('contract-chat-expand'),
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Afficher le chat IA',
                    onPressed: () =>
                        setState(() => _chatFraction = _defaultChatFraction),
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                  Icon(
                    Icons.auto_awesome_outlined,
                    size: 16,
                    color: colors.onSurfaceVariant,
                  ),
                ],
              ),
            ),
            leading: KeyedSubtree(
              key: const ValueKey('contract-chat-pane'),
              child: ContractModelChatPane(
                key: ValueKey('${widget.domainId}/${widget.entry.id}'),
                controller: widget.controller,
                domainId: widget.domainId,
                entryId: widget.entry.id,
                modelName: widget.entry.name,
                onCollapse: () => setState(() => _chatFraction = 0),
                pickAttachments: widget.pickAttachments,
                pasteAttachments: widget.pasteAttachments,
                hasClipboardMedia: widget.hasClipboardMedia,
                pasteClipboardMedia: widget.pasteClipboardMedia,
              ),
            ),
            trailing: DefaultTabController(
              length: 4,
              initialIndex: widget.initiallyShowUsages ? 1 : 0,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const TabBar(
                    tabs: [
                      Tab(
                        key: ValueKey('contract-model-object-tab'),
                        text: 'Objet',
                      ),
                      Tab(
                        key: ValueKey('contract-model-rg-tab'),
                        text: 'Utilisé par',
                      ),
                      Tab(
                        key: ValueKey('contract-model-repository-tab'),
                        text: 'Repository',
                      ),
                      Tab(
                        key: ValueKey('contract-model-dsl-tab'),
                        text: 'DSL',
                      ),
                    ],
                  ),
                  Expanded(
                    child: TabBarView(
                      children: [
                        _SplitPane(
                          fraction: _treeFraction,
                          defaultFraction: _defaultTreeFraction,
                          onChanged: (value) =>
                              setState(() => _treeFraction = value),
                          handleKey: const ValueKey(
                            'contract-detail-split-handle',
                          ),
                          minLeading: 220,
                          minTrailing: 260,
                          leading: _buildTree(theme, colors),
                          trailing: KeyedSubtree(
                            key: const ValueKey('contract-model-inspector'),
                            child: _buildInspector(canEdit),
                          ),
                        ),
                        ContractUsagesTab(
                          key: const ValueKey('contract-model-usages-pane'),
                          controller: widget.controller,
                          domainId: widget.domainId,
                          document: document,
                          entry: entry,
                          onOpenEntry: widget.onOpenEntry,
                          onOpenUseCase: widget.onOpenUseCase,
                        ),
                        _buildRepositoryTab(),
                        _buildYamlSourceTab(colors, theme, canEdit),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHeader(
    ThemeData theme,
    ColorScheme colors,
    ContractDetails details,
    bool canEdit,
  ) {
    final document = _effectiveDocument;
    final entry = _effectiveEntry;
    final isDark = colors.brightness == Brightness.dark;
    final domainLayerCount = document.domainLayerFor(entry).totalItemsCount;
    final showDomainLayerBtn =
        widget.onOpenDomainLayer != null &&
        HexagonalDomainLayerSpec.isEligibleType(entry.type);
    final domainEvolution = widget.controller.analyzeDomainEvolution(
      widget.domainId,
    );
    final evolutionReport = domainEvolution.models[entry.id];

    final liveDomain = widget.controller.domainCatalog.domains
        .where((d) => d.id == widget.domainId)
        .firstOrNull;
    final activeProject = widget.controller.project;
    final contractSpecDrift = (activeProject != null && liveDomain != null)
        ? SpecDesignDriftAnalyzer.analyzeDomain(
            project: activeProject,
            domain: liveDomain,
            catalog: widget.controller.domainCatalog,
          ).driftForEntry(entry.id)
        : null;
    final specOrigin = details.specOrigin;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Row(
            spacing: 12,
            children: [
              Icon(Icons.data_object, size: 26, color: colors.primary),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(entry.name, style: theme.textTheme.titleLarge),
                    Text(
                      details.title.isEmpty ? 'Sans titre' : details.title,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  alignment: WrapAlignment.end,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (showDomainLayerBtn)
                      FilledButton.tonalIcon(
                        key: const ValueKey('contract-open-domain-layer-btn'),
                        onPressed: widget.onOpenDomainLayer,
                        icon: const Icon(Icons.hexagon_outlined, size: 17),
                        label: Text(
                          domainLayerCount > 0
                              ? 'Couche Domain ($domainLayerCount)'
                              : 'Couche Domain',
                        ),
                      ),
                    Builder(
                      builder: (context) {
                        final suggestions =
                            ValueObjectPrimitiveDetector.detectForObject(
                              domainId: widget.domainId,
                              entryId: entry.id,
                              entryName: entry.name,
                              object: _model.object,
                              catalogVos: _resolvedValueObjects,
                            );
                        if (suggestions.isEmpty) return const SizedBox.shrink();
                        return OutlinedButton.icon(
                          key: const ValueKey('contract-vo-suggestions-btn'),
                          onPressed: () =>
                              _openPrimitiveSuggestionsDialog(suggestions),
                          icon: const Icon(
                            Icons.troubleshoot_rounded,
                            size: 16,
                          ),
                          label: Text(
                            'Suggestions VO (${suggestions.length})',
                          ),
                        );
                      },
                    ),
                    if (widget.onOpenValueObjectsCatalog != null)
                      OutlinedButton.icon(
                        key: const ValueKey('contract-open-vo-catalog-btn'),
                        onPressed: widget.onOpenValueObjectsCatalog,
                        icon: const Icon(Icons.diamond_outlined, size: 16),
                        label: Text(
                          'Value Objects (${_resolvedValueObjects.length})',
                        ),
                      ),
                    Chip(
                      label: Text(
                        entry.type,
                        style: const TextStyle(color: Colors.white),
                      ),
                      backgroundColor: contractTypeColor(entry.type),
                      side: BorderSide.none,
                    ),
                  ],
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('Rubrique : ${entry.parent?.name ?? ''}'),
              Text('Version : ${details.version}'),
              ContractPhaseStatusStrip(
                keyPrefix: 'contract-stage-${entry.id}',
                states: details.states,
                isModifiedSinceDelivery: document.isModifiedSinceDelivery(
                  entry.id,
                ),
                iconSize: 16,
                onStageTap: !canEdit ? null : (stage) {
                  unawaited(
                    widget.controller.updateDomainContracts(
                      widget.domainId,
                      document.edit(
                        entry,
                        entry.type,
                        document.detailsAfterStageTap(entry.id, stage),
                      ),
                    ),
                  );
                },
              ),
              if (evolutionReport != null &&
                  evolutionReport.state != ArtifactEvolutionState.noBaseline &&
                  evolutionReport.state != ArtifactEvolutionState.unchanged)
                EvolutionDriftBadge(
                  key: ValueKey('contract-evolution-badge-${entry.id}'),
                  report: evolutionReport,
                  onTap: () => ArtifactEvolutionDiffDialog.show(
                    context,
                    report: evolutionReport,
                    baselineLabel: domainEvolution.baseline?.label,
                    onApplyRecommendedVersion: !canEdit ? null : (v) => unawaited(
                      widget.controller.applyDesignArtifactVersionBump(
                        domainId: widget.domainId,
                        kind: DesignArtifactKind.model,
                        artifactId: entry.id,
                        newVersion: v,
                      ),
                    ),
                  ),
                ),
              if (canEdit && evolutionReport != null && evolutionReport.needsVersionBump)
                SemVerBumpActionChip(
                  key: ValueKey('contract-semver-bump-${entry.id}'),
                  report: evolutionReport,
                  onApplyVersion: (v) => unawaited(
                    widget.controller.applyDesignArtifactVersionBump(
                      domainId: widget.domainId,
                      kind: DesignArtifactKind.model,
                      artifactId: entry.id,
                      newVersion: v,
                    ),
                  ),
                ),
              if (specOrigin != null)
                Builder(
                  builder: (_) {
                    final isMissing =
                        contractSpecDrift?.isMissingInSpec ?? false;
                    final isModified = contractSpecDrift?.hasDrift ?? false;
                    final Color bg;
                    final Color fg;
                    final Color border;
                    final String suffix;
                    if (isMissing) {
                      bg = colors.errorContainer;
                      fg = colors.onErrorContainer;
                      border = colors.error.withValues(alpha: 0.45);
                      suffix = ' · Supprimé de la Spec';
                    } else if (isModified) {
                      bg = Colors.amber.withValues(
                        alpha: isDark ? 0.24 : 0.15,
                      );
                      fg = isDark
                          ? Colors.amber.shade200
                          : Colors.amber.shade900;
                      border = Colors.amber.withValues(
                        alpha: isDark ? 0.52 : 0.40,
                      );
                      suffix = ' · Spec modifiée';
                    } else {
                      bg = colors.surfaceContainerHighest;
                      fg = colors.onSurfaceVariant;
                      border = colors.outlineVariant;
                      suffix = '';
                    }
                    final featuresLabel =
                        specOrigin.featuresSummaryLabel.isNotEmpty
                        ? specOrigin.featuresSummaryLabel
                        : specOrigin.featureCode;
                    final originLabel =
                        'Origine Spec : ${specOrigin.projectName} ($featuresLabel)$suffix';
                    final contributionLines = <String>[
                      for (final c in specOrigin.contributingFeatures)
                        c.featureCode.trim().isNotEmpty &&
                                c.featureName.trim().isNotEmpty
                            ? '• ${c.featureCode.trim()} · ${c.featureName.trim()}'
                            : '• ${c.displayLabel}',
                    ];
                    final baseTooltip =
                        contractSpecDrift?.summary ??
                        'Promu depuis la Spec « ${specOrigin.projectName} » ($featuresLabel).';
                    final tooltipMsg = contributionLines.isEmpty
                        ? baseTooltip
                        : '$baseTooltip\nFeatures contributrices :\n${contributionLines.join('\n')}';
                    final pill = Container(
                      key: (isMissing || isModified)
                          ? null
                          : ValueKey('contract-spec-origin-badge-${entry.id}'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: bg,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: border),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 5,
                        children: [
                          Icon(
                            isMissing
                                ? Icons.link_off_rounded
                                : (isModified
                                      ? Icons.sync_problem_rounded
                                      : Icons.link_rounded),
                            size: 14,
                            color: fg,
                          ),
                          Text(
                            originLabel,
                            style: TextStyle(
                              color: fg,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    );
                    if (!isMissing && !isModified) {
                      return Tooltip(message: tooltipMsg, child: pill);
                    }
                    return Tooltip(
                      message: '$tooltipMsg\nCliquer pour voir le détail.',
                      child: Material(
                        type: MaterialType.transparency,
                        child: InkWell(
                          key: ValueKey(
                            'contract-spec-origin-badge-${entry.id}',
                          ),
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => showSpecAnomalyDialog(
                            context,
                            title: isMissing
                                ? 'Objet d’origine supprimé de la Spec — ${entry.name}'
                                : 'Dérive Spec ↔ Design détectée — ${entry.name}',
                            subtitle:
                                'Origine : ${specOrigin.projectName} ($featuresLabel)',
                            summary: contributionLines.isNotEmpty
                                ? 'Features contributrices :\n${contributionLines.join('\n')}'
                                : null,
                            items: <SpecAnomalyCauseItem>[
                              SpecAnomalyCauseItem(
                                code: entry.name,
                                title: contractSpecDrift != null
                                    ? contractSpecDrift.status.label
                                    : (isMissing
                                          ? 'Objet métier introuvable dans la Spec'
                                          : 'Spécification amont modifiée'),
                                description: baseTooltip,
                                suggestion: isMissing
                                    ? 'Vérifiez si l’objet métier a été renommé ou retiré dans la Spec, ou dissociez l’origine si ce contrat vit désormais de manière autonome.'
                                    : 'Ouvrez la bannière de dérive dans « Modèles & Contrats » pour fusionner les changements amont ou acquitter l’écart.',
                                severity: isMissing
                                    ? CoherenceSeverity.error
                                    : CoherenceSeverity.warning,
                              ),
                            ],
                          ),
                          child: pill,
                        ),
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

  Widget _buildTree(ThemeData theme, ColorScheme colors) {
    final document = _effectiveDocument;
    final entry = _effectiveEntry;
    final effectiveAttrs = document.effectiveAttributesOf(entry);
    final effectiveTotalCount = effectiveAttrs.fold<int>(
      0,
      (sum, attr) => sum + attr.totalAttributeCount,
    );
    final error = _model.error;
    final filtering = _showFilterBar || _filter.trim().isNotEmpty;
    final Widget body;
    if (error != null) {
      body = Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          'Arbre indisponible : $error',
          style: theme.textTheme.bodySmall?.copyWith(color: colors.error),
        ),
      );
    } else if (effectiveAttrs.isNotEmpty && _model.targets.isEmpty) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 8,
            children: [
              Text(
                'Aucun attribut ne correspond à « ${_filter.trim()} ».',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              TextButton.icon(
                onPressed: () => _setFilter(''),
                icon: const Icon(Icons.clear_rounded, size: 15),
                label: const Text('Effacer le filtre'),
              ),
            ],
          ),
        ),
      );
    } else if (effectiveAttrs.isEmpty) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Aucun attribut : décrivez le modèle à l’assistant IA '
            'ou ajoutez-en un depuis l’inspecteur.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
      );
    } else {
      body = LayoutBuilder(
        builder: (context, bounds) => JsonRepositoryScope(
          store: _store,
          child: SuperTreeView(
            // Un autre objet ou un autre réglage repart d'un arbre déplié.
            key: ValueKey(
              'contract-model-tree-${entry.id}-$_syncedShowSubObjects',
            ),
            id: 'contract-model-tree',
            treeController: _treeController,
            config: SuperTreeViewConfig(
              binding: const JsonTextBinding(
                repositoryId: _repo,
                path: 'nodes',
              ),
              rowHeight: 34,
              headerSize: ((bounds.maxWidth - 44) * 0.55).clamp(120.0, 260.0),
              indent: 18,
              initiallyExpanded: true,
              showConnectors: true,
              emptyText: 'Aucun attribut défini',
              placements: const {
                SuperTreeViewConfig.headerZone: ['header'],
                SuperTreeViewConfig.dataZone: ['data'],
              },
            ),
            onNodeSelected: (nodePath) {
              final target = _model.targets[nodePath];
              final isNested =
                  target != null && target.objectId != _model.object.id;
              _nestedNodePath = isNested ? nodePath : null;
              final path = isNested || target == null
                  ? const <String>[]
                  : target.attributePath;
              // Déjà surligné par l'arbre : _sync ne doit pas le resélectionner.
              _syncedFocus = path;
              widget.controller.focusDomainModelAttribute(
                widget.domainId,
                widget.entry.id,
                path,
              );
              setState(() {});
            },
            header: Builder(
              builder: (cell) {
                final meta = _metaOf(cell);
                final visual = visualForBusinessObjectNode(
                  meta,
                  colors,
                  theme.brightness,
                );
                final strong =
                    meta?.isRelation == true ||
                    meta?.attrType == 'object' ||
                    meta?.isArray == true;
                return Row(
                  children: [
                    Icon(visual.icon, size: 15, color: visual.fgColor),
                    const SizedBox(width: 7),
                    Expanded(
                      child: SuperValue(
                        id: 'contract-tree-node-name',
                        config: SuperValueConfig(
                          mode: SuperValueMode.display,
                          color: colors.onSurface,
                          fontWeight: strong
                              ? FontWeight.w600
                              : FontWeight.w400,
                          binding: const JsonTextBinding(
                            repositoryId: _repo,
                            path: 'nodes[?].displayName',
                          ),
                        ),
                      ),
                    ),
                    if (meta?.isRequired == true)
                      Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: Text(
                          '*',
                          style: TextStyle(
                            color: colors.error,
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
            data: Builder(
              builder: (cell) {
                final meta = _metaOf(cell);
                final visual = visualForBusinessObjectNode(
                  meta,
                  colors,
                  theme.brightness,
                );
                final target = _targetOf(meta);
                final typeValue = SuperValue(
                  id: 'contract-tree-node-type',
                  config: SuperValueConfig(
                    mode: SuperValueMode.display,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: visual.fgColor,
                    binding: const JsonTextBinding(
                      repositoryId: _repo,
                      path: 'nodes[?].displayType',
                    ),
                  ),
                );
                if (target == null) return typeValue;
                return Align(
                  alignment: Alignment.centerLeft,
                  child: Tooltip(
                    message: 'Ouvrir ${target.name}',
                    child: Material(
                      type: MaterialType.transparency,
                      child: InkWell(
                        key: ValueKey(
                          'contract-tree-open-ref-'
                          '${meta!.objectId == _model.object.id ? '' : '${meta.nodePath}-'}'
                          '${meta.isRelation ? meta.relationId : meta.attributePath.join('_')}',
                        ),
                        borderRadius: BorderRadius.circular(4),
                        onTap: target.open,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            spacing: 4,
                            children: [
                              Flexible(
                                child: Text(
                                  meta.displayType,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: visual.fgColor,
                                    decoration: TextDecoration.underline,
                                    decorationColor: visual.fgColor.withValues(
                                      alpha: 0.65,
                                    ),
                                  ),
                                ),
                              ),
                              Icon(
                                Icons.open_in_new_rounded,
                                size: 12,
                                color: visual.fgColor,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      );
    }
    return Container(
      key: const ValueKey('contract-model-tree-pane'),
      color: SpecForgeGlass.fill(colors),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
            child: Row(
              spacing: 8,
              children: [
                Icon(
                  Icons.account_tree_outlined,
                  size: 18,
                  color: colors.primary,
                ),
                Expanded(
                  child: Text(
                    'Attributs ($effectiveTotalCount)',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  key: const ValueKey('contract-model-sub-objects-toggle'),
                  tooltip: _syncedShowSubObjects
                      ? 'Masquer les attributs des sous-objets'
                      : 'Afficher les attributs des sous-objets',
                  visualDensity: VisualDensity.compact,
                  iconSize: 18,
                  isSelected: _syncedShowSubObjects,
                  color: _syncedShowSubObjects
                      ? colors.primary
                      : colors.onSurfaceVariant,
                  onPressed: () =>
                      widget.controller.setShowDomainModelSubObjects(
                        !_syncedShowSubObjects,
                      ),
                  icon: const Icon(Icons.schema_outlined),
                ),
                if (_syncedShowSubObjects) ...[
                  IconButton(
                    key: const ValueKey('contract-model-expand-all'),
                    tooltip: 'Tout déplier',
                    visualDensity: VisualDensity.compact,
                    iconSize: 18,
                    onPressed: _treeController.expandAll,
                    icon: const Icon(Icons.unfold_more_rounded),
                  ),
                  IconButton(
                    key: const ValueKey('contract-model-collapse-all'),
                    tooltip: 'Tout replier',
                    visualDensity: VisualDensity.compact,
                    iconSize: 18,
                    onPressed: _treeController.collapseAll,
                    icon: const Icon(Icons.unfold_less_rounded),
                  ),
                ],
                IconButton(
                  key: const ValueKey('contract-model-filter-toggle'),
                  tooltip: 'Filtrer les attributs',
                  visualDensity: VisualDensity.compact,
                  iconSize: 18,
                  color: filtering ? colors.primary : colors.onSurfaceVariant,
                  onPressed: () => setState(() {
                    if (_showFilterBar && _filter.trim().isNotEmpty) {
                      _setFilter('');
                      _showFilterBar = false;
                    } else {
                      _showFilterBar = !_showFilterBar;
                    }
                  }),
                  icon: Icon(
                    filtering ? Icons.filter_alt_rounded : Icons.search_rounded,
                  ),
                ),
              ],
            ),
          ),
          if (filtering)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
              child: TextField(
                key: const ValueKey('contract-model-filter-field'),
                controller: _filterCtrl,
                onChanged: _setFilter,
                style: theme.textTheme.bodySmall,
                decoration: InputDecoration(
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  prefixIcon: const Icon(Icons.search_rounded, size: 16),
                  suffixIcon: _filter.isNotEmpty
                      ? IconButton(
                          key: const ValueKey('contract-model-filter-clear'),
                          tooltip: 'Effacer le filtre',
                          iconSize: 16,
                          onPressed: () => _setFilter(''),
                          icon: const Icon(Icons.close_rounded),
                        )
                      : null,
                  hintText: 'Filtrer nom ou type d’attribut…',
                  border: const OutlineInputBorder(),
                ),
              ),
            ),
          const Divider(height: 1, thickness: 1),
          Expanded(child: body),
        ],
      ),
    );
  }

  BusinessObjectTreeSelectionTarget? _metaOf(BuildContext cell) {
    final nodePath = JsonListScope.maybeOf(cell)?.nodePath;
    return nodePath == null ? null : _model.targets[nodePath];
  }

  /// Fiche ouverte par le type d'un nœud de l'arbre (objet référencé, relation
  /// ou Value Object), ou `null` si le nœud ne mène nulle part.
  ({String name, VoidCallback open})? _targetOf(
    BusinessObjectTreeSelectionTarget? meta,
  ) {
    if (meta == null) return null;
    final link = _links[meta.nodePath];
    if (link == null) return null;
    if (link.valueObjectId.isNotEmpty) {
      final openValueObject = widget.onOpenValueObject;
      final resolved = widget.controller.domainCatalog.findValueObject(
        link.valueObjectId,
        domainId: widget.domainId,
      );
      if (openValueObject == null || resolved == null) return null;
      return (
        name: resolved.spec.technicalName,
        open: () => openValueObject(resolved),
      );
    }
    final openEntry = widget.onOpenEntry;
    final target = _model.project.businessObjects
        .where((o) => o.technicalName == link.objectName)
        .firstOrNull;
    if (openEntry == null || target == null || target.id == widget.entry.id) {
      return null;
    }
    final targetEntry = _effectiveDocument.entryById(target.id);
    if (targetEntry == null) return null;
    return (
      name: DomainContracts.technicalNameOf(targetEntry),
      open: () => openEntry(targetEntry.id),
    );
  }

  /// Attribut d'un sous-objet déplié, en lecture seule : il se modifie dans la
  /// fiche de l'objet qui le porte.
  Widget? _buildNestedInspector() {
    final target = _model.targets[_nestedNodePath];
    final link = _links[_nestedNodePath];
    if (target == null || link == null) return null;
    final document = _effectiveDocument;
    final owner = document.entryById(target.objectId);
    if (owner == null) return null;
    final object = document.effectiveObjectFor(owner);
    // Un attribut hérité n'a pas de chemin dans l'arbre.
    final path = target.attributePath.isEmpty
        ? [link.attributeId]
        : target.attributePath;
    final attribute = BusinessObjectOperations.findAttributeByPath(
      object.attributes,
      path,
    );
    if (attribute == null) return null;
    final openEntry = widget.onOpenEntry;
    return AttributeInspectorPane(
      key: ValueKey('contract-nested-inspector-$_nestedNodePath'),
      project: _model.project,
      object: object,
      attribute: attribute,
      attributePath: path,
      readOnly: true,
      onBackToObject: openEntry == null
          ? _clearSelection
          : () => openEntry(owner.id),
      onEditAttribute: null,
      onAddChildAttribute: null,
      onDeleteAttribute: null,
      onExtractToSeparateObject: null,
      availableValueObjects: _resolvedValueObjects,
      onOpenReferencedObject: openEntry == null
          ? null
          : (target) => openEntry(target.id),
      onOpenValueObject: widget.onOpenValueObject,
    );
  }

  Widget _buildInspector(bool canEdit) {
    final nested = _buildNestedInspector();
    if (nested != null) return nested;
    final object = _model.object;
    final path = _focusPath;
    final attribute = path.isEmpty
        ? null
        : BusinessObjectOperations.findAttributeByPath(object.attributes, path);
    if (attribute != null) {
      return AttributeInspectorPane(
        project: _model.project,
        object: object,
        attribute: attribute,
        attributePath: path,
        readOnly: !canEdit,
        onBackToObject: _clearSelection,
        onEditAttribute: !canEdit ? null : () => _editAttribute(
          parentPath: path.sublist(0, path.length - 1),
          existing: attribute,
        ),
        onAddChildAttribute: canEdit && attribute.type == BusinessAttributeType.object
            ? () => _editAttribute(parentPath: path)
            : null,
        onDeleteAttribute: canEdit ? () => _deleteAttribute(path) : null,
        onExtractToSeparateObject: null,
        availableValueObjects: _resolvedValueObjects,
        onPromoteToValueObject: canEdit
            ? () => _promoteAttribute(attribute, path)
            : null,
        onOpenReferencedObject: widget.onOpenEntry == null
            ? null
            : (target) => widget.onOpenEntry!(target.id),
        onOpenValueObject: widget.onOpenValueObject,
      );
    }
    final document = _effectiveDocument;
    final entry = _effectiveEntry;
    final parentEntry = document.parentEntryOf(entry);
    final inheritedResolved = [
      for (final item in document.resolvedAttributesOf(entry))
        if (item.isInherited)
          (
            attribute: item.attribute,
            sourceTechnicalName: DomainContracts.technicalNameOf(
              item.sourceEntry,
            ),
          ),
    ];
    return _ModelInspector(
      project: _model.project,
      object: object,
      parentTechnicalName: parentEntry != null
          ? DomainContracts.technicalNameOf(parentEntry)
          : null,
      inheritedAttributes: inheritedResolved,
      availableValueObjects: _resolvedValueObjects,
      onEditDescription: canEdit ? _editDescription : null,
      onAddAttribute: canEdit ? _editAttribute : null,
      onEditAttribute: !canEdit ? null : (attribute) => _editAttribute(existing: attribute),
      onDeleteAttribute: !canEdit ? null : (attribute) => _deleteAttribute([attribute.id]),
    );
  }

  SpecForgeProject _domainResolutionProject({
    required DomainContracts document,
    required JsonNode entry,
    required SpecForgeProject baseProject,
    required BusinessObjectSpec object,
  }) {
    final others = <BusinessObjectSpec>[
      for (final MapEntry(key: id, value: technicalName)
          in document.referenceTargetsOf(entry).entries)
        if (document.entryById(id) case final otherEntry?)
          document.objectFor(otherEntry).copyWith(technicalName: technicalName),
    ];
    return baseProject.copyWith(
      businessObjects: <BusinessObjectSpec>[object, ...others],
      businessObjectModelPreferences: widget.controller.modelPreferences,
    );
  }

  ({
    SuperDesignerExportBundle? bundle,
    String? error,
    String title,
    String filenameStem,
    String exportDomainSlug,
  })
  _computeRepositoryPreview({
    required DomainContracts document,
    required JsonNode entry,
    required SpecForgeProject project,
    required BusinessObjectSpec object,
    required List<ResolvedValueObject> resolvedVos,
  }) {
    final safeDomain = _safeFileSlug(widget.domainId);
    final safeTech = _safeFileSlug(object.technicalName);
    final title = 'JSON Schema & Seed — ${object.name}';
    final filenameStem = '${safeDomain}_${safeTech}_repository_schema';
    try {
      final resolutionProject = _domainResolutionProject(
        document: document,
        entry: entry,
        baseProject: project,
        object: object,
      );
      final voSpecs = [for (final item in resolvedVos) item.spec];
      final voScopes = {for (final item in resolvedVos) item.spec.id: item.scope};
      final preview = widget.repositoryPreviewBuilder != null
          ? widget.repositoryPreviewBuilder!(resolutionProject, object)
          : SpecSuperDesignerExporter.buildRepositoryPreview(
              resolutionProject,
              object,
              modelPreferencesOverride: widget.controller.modelPreferences,
              valueObjects: voSpecs,
              valueObjectScopes: voScopes,
            );
      JsonSchemaValidator.validateSchemaDefinition(preview.schema);
      final yamlLight = SpecSchemaDslBridge.toSingleObjectYamlLight(
        resolutionProject,
        object,
        valueObjects: voSpecs,
      );
      final bundle = SuperDesignerExportBundle(
        yamlLightSchema: yamlLight,
        repositoriesJsonSchemas: Map<String, Map<String, Object?>>.unmodifiable(
          <String, Map<String, Object?>>{preview.alias: preview.schema},
        ),
        repositoriesSeedData: Map<String, Map<String, Object?>>.unmodifiable(
          <String, Map<String, Object?>>{preview.alias: preview.seed},
        ),
      );
      return (
        bundle: bundle,
        error: null,
        title: title,
        filenameStem: filenameStem,
        exportDomainSlug: safeDomain,
      );
    } on Object catch (e) {
      final message = e is FormatException ? e.message : e.toString();
      return (
        bundle: null,
        error: message,
        title: title,
        filenameStem: filenameStem,
        exportDomainSlug: safeDomain,
      );
    }
  }

  Widget _buildRepositoryTab() {
    final preview = _repositoryPreview;
    if (preview.error != null || preview.bundle == null) {
      final theme = Theme.of(context);
      final colors = theme.colorScheme;
      return Center(
        key: const ValueKey('contract-model-schema-error'),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Card(
              elevation: 0,
              color: colors.errorContainer.withValues(alpha: 0.35),
              shape: RoundedRectangleBorder(
                borderRadius: SpecForgeGlass.borderRadius,
                side: BorderSide(color: colors.error.withValues(alpha: 0.45)),
              ),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 10,
                  children: [
                    Row(
                      spacing: 10,
                      children: [
                        Icon(
                          Icons.error_outline_rounded,
                          color: colors.error,
                          size: 24,
                        ),
                        Expanded(
                          child: Text(
                            'Impossible de générer le schéma Repository',
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: colors.onErrorContainer,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    SelectableText(
                      preview.error ??
                          'Le schéma généré pour ce modèle est invalide.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onErrorContainer,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return SpecJsonSchemaViewerView(
      key: const ValueKey('contract-model-schema-viewer'),
      bundle: preview.bundle!,
      title: preview.title,
      filenameStem: preview.filenameStem,
      exportDirectory: Directory(
        '${widget.controller.store.rootDirectory.path}${Platform.pathSeparator}exports${Platform.pathSeparator}domains${Platform.pathSeparator}${preview.exportDomainSlug}',
      ),
      openInBrowser: widget.schemaBrowserLauncher,
      htmlSurfaceBuilder: widget.schemaViewerSurfaceBuilder,
      showTitle: false,
    );
  }

  Widget _buildYamlSourceTab(ColorScheme colors, ThemeData theme, bool canEdit) {
    final isDark = theme.brightness == Brightness.dark;
    _codeEditorConfig.readOnly = !canEdit;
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
          if (canEdit) Wrap(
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
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  OutlinedButton.icon(
                    key: const ValueKey('contract-model-reset-yaml'),
                    onPressed: () {
                      _yamlDirty = false;
                      _yamlText = SpecSchemaDslBridge.toSingleObjectYamlLight(
                        _model.project,
                        _model.object,
                        valueObjects: _valueObjectSpecs,
                      );
                      _yamlErrorNotifier.value = '';
                      _codeEditorConfig.repaintCode();
                      setState(() {});
                    },
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: const Text('Réinitialiser'),
                  ),
                  FilledButton.icon(
                    key: const ValueKey('contract-model-apply-yaml'),
                    onPressed: _applyYamlSource,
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
                  key: const ValueKey('contract-model-yaml-editor'),
                  config: _codeEditorConfig,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _safeFileSlug(String raw) {
    final s = raw
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_-]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return s.isEmpty ? 'model' : s;
  }
}

/// Inspecteur de l'objet d'un modèle : description, jauge, aperçu JSON Schema
/// et attributs racine.
class _ModelInspector extends StatelessWidget {
  const _ModelInspector({
    required this.project,
    required this.object,
    this.parentTechnicalName,
    this.inheritedAttributes =
        const <({BusinessAttribute attribute, String sourceTechnicalName})>[],
    required this.availableValueObjects,
    required this.onEditDescription,
    required this.onAddAttribute,
    required this.onEditAttribute,
    required this.onDeleteAttribute,
  });

  final SpecForgeProject project;
  final BusinessObjectSpec object;
  final String? parentTechnicalName;
  final List<({BusinessAttribute attribute, String sourceTechnicalName})>
  inheritedAttributes;
  final List<ResolvedValueObject> availableValueObjects;
  final VoidCallback? onEditDescription;
  final VoidCallback? onAddAttribute;
  final ValueChanged<BusinessAttribute>? onEditAttribute;
  final ValueChanged<BusinessAttribute>? onDeleteAttribute;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final inheritedTotal = inheritedAttributes.fold<int>(
      0,
      (sum, item) => sum + item.attribute.totalAttributeCount,
    );
    final total = object.totalAttributeCount + inheritedTotal;
    const max = BusinessObjectSpec.maxAttributesPerObject;
    final gaugeColor = total > max
        ? colors.error
        : (total >= 160 ? colors.tertiary : colors.primary);
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${object.name} (${object.technicalName})',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (parentTechnicalName != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4, bottom: 2),
                      child: Wrap(
                        spacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Icon(
                            Icons.subdirectory_arrow_right_rounded,
                            size: 14,
                            color: colors.primary,
                          ),
                          Text(
                            'Hérite de $parentTechnicalName',
                            key: const ValueKey('contract-model-extends-badge'),
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: colors.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  Text(
                    object.description.isEmpty
                        ? 'Aucune description'
                        : object.description,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Modifier la description',
              icon: const Icon(Icons.edit_outlined),
              onPressed: onEditDescription,
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          spacing: 10,
          children: [
            Expanded(
              child: LinearProgressIndicator(
                value: (total / max).clamp(0.0, 1.0),
                color: gaugeColor,
                minHeight: 6,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            Text(
              '$total / $max attributs',
              style: theme.textTheme.labelMedium?.copyWith(
                color: gaugeColor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        AttributeSchemaPreviewCard(
          title: 'Aperçu JSON Schema (${object.technicalName})',
          schemaMap: SpecSuperDesignerExporter.objectToJsonSchema(
            project,
            object,
            valueObjects: [for (final item in availableValueObjects) item.spec],
            valueObjectScopes: {
              for (final item in availableValueObjects)
                item.spec.id: item.scope,
            },
          ),
          badges: ['$total/$max attributs'],
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: Text(
                parentTechnicalName != null
                    ? 'Attributs propres (${object.attributes.length})'
                    : 'Attributs racine (${object.attributes.length})',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            OutlinedButton.icon(
              key: const ValueKey('contract-model-add-attr'),
              onPressed: onAddAttribute,
              icon: const Icon(Icons.add_rounded, size: 16),
              label: const Text('Ajouter'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (object.attributes.isEmpty)
          Text(
            parentTechnicalName != null
                ? 'Aucun attribut propre ajouté (tous les champs sont hérités de $parentTechnicalName).'
                : 'Aucun attribut défini.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        for (final attribute in object.attributes)
          Card(
            elevation: 0,
            margin: const EdgeInsets.only(bottom: 6),
            child: ListTile(
              dense: true,
              title: Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    attribute.required ? '${attribute.name} *' : attribute.name,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  Chip(
                    label: Text(
                      attribute.isArray
                          ? '${attribute.type.dslKeyword}[]'
                          : attribute.type.dslKeyword,
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
              subtitle: attribute.description.isEmpty
                  ? null
                  : Text(attribute.description),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Modifier ${attribute.name}',
                    icon: const Icon(Icons.edit_outlined, size: 16),
                    onPressed: onEditAttribute == null
                        ? null
                        : () => onEditAttribute!(attribute),
                  ),
                  IconButton(
                    tooltip: 'Supprimer ${attribute.name}',
                    icon: const Icon(Icons.close_rounded, size: 16),
                    onPressed: onDeleteAttribute == null
                        ? null
                        : () => onDeleteAttribute!(attribute),
                  ),
                ],
              ),
            ),
          ),
        if (inheritedAttributes.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            'Attributs hérités (${inheritedAttributes.length})',
            key: const ValueKey('contract-model-inherited-attrs-header'),
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: colors.primary,
            ),
          ),
          const SizedBox(height: 8),
          for (final item in inheritedAttributes)
            Card(
              elevation: 0,
              margin: const EdgeInsets.only(bottom: 6),
              color: SpecForgeGlass.fill(colors),
              shape: RoundedRectangleBorder(
                borderRadius: SpecForgeGlass.borderRadius,
                side: BorderSide(
                  color: colors.outlineVariant.withValues(alpha: 0.6),
                ),
              ),
              child: ListTile(
                dense: true,
                title: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      item.attribute.required
                          ? '${item.attribute.name} *'
                          : item.attribute.name,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    Chip(
                      label: Text(
                        item.attribute.isArray
                            ? '${item.attribute.type.dslKeyword}[]'
                            : item.attribute.type.dslKeyword,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                    Chip(
                      label: Text('hérité · ${item.sourceTechnicalName}'),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
                subtitle: item.attribute.description.isEmpty
                    ? null
                    : Text(item.attribute.description),
              ),
            ),
        ],
      ],
    );
  }
}

/// Deux panneaux séparés par une [SpecSplitHandle] déplaçable.
///
/// Avec [collapsedRail], glisser la poignée sous 140 px replie le panneau de
/// gauche (fraction 0) et la tirer au-delà de 60 px le rouvre ; un
/// double-clic rétablit [defaultFraction].
class _SplitPane extends StatefulWidget {
  const _SplitPane({
    required this.fraction,
    required this.defaultFraction,
    required this.onChanged,
    required this.handleKey,
    required this.minLeading,
    required this.minTrailing,
    required this.leading,
    required this.trailing,
    this.collapsedRail,
    this.isChat = false,
  });

  final double fraction;
  final double defaultFraction;
  final ValueChanged<double> onChanged;
  final Key handleKey;
  final double minLeading;
  final double minTrailing;
  final Widget leading;
  final Widget trailing;
  final Widget? collapsedRail;
  final bool isChat;

  @override
  State<_SplitPane> createState() => _SplitPaneState();
}

class _SplitPaneState extends State<_SplitPane> {
  final _rowKey = GlobalKey();
  double _dragOffset = SpecSplitHandle.width / 2;

  double? _localX(Offset global) {
    final box = _rowKey.currentContext?.findRenderObject() as RenderBox?;
    return box?.globalToLocal(global).dx;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, bounds) {
        final available = math.max(
          0.0,
          bounds.maxWidth - SpecSplitHandle.width,
        );
        final roomy = available > widget.minLeading + widget.minTrailing;
        final minFraction = roomy ? widget.minLeading / available : 0.20;
        final maxFraction = roomy
            ? (available - widget.minTrailing) / available
            : 0.72;
        final rail = widget.collapsedRail;
        final collapsed = rail != null && widget.fraction <= 0;
        final leadingWidth = collapsed
            ? 0.0
            : available * widget.fraction.clamp(minFraction, maxFraction);
        final children = <Widget>[
          if (collapsed)
            rail
          else
            SizedBox(width: leadingWidth, child: widget.leading),
          SpecSplitHandle(
            key: widget.handleKey,
            onDoubleTap: () => widget.onChanged(widget.defaultFraction),
            onHorizontalDragDown: (details) {
              final x = _localX(details.globalPosition);
              _dragOffset = x == null || collapsed
                  ? SpecSplitHandle.width / 2
                  : (x - leadingWidth).clamp(0.0, SpecSplitHandle.width);
            },
            onHorizontalDragUpdate: (details) {
              final x = _localX(details.globalPosition);
              if (x == null || available <= 0) return;
              final next = x - _dragOffset;
              final fraction = (next / available).clamp(
                minFraction,
                maxFraction,
              );
              if (rail == null) return widget.onChanged(fraction);
              if (collapsed) {
                if (next > 60) widget.onChanged(fraction);
              } else {
                widget.onChanged(next < 140 ? 0.0 : fraction);
              }
            },
          ),
          Expanded(child: widget.trailing),
        ];
        if (widget.isChat) {
          return SpecChatSplitRow(
            key: _rowKey,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          );
        }
        return Row(
          key: _rowKey,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        );
      },
    );
  }
}
