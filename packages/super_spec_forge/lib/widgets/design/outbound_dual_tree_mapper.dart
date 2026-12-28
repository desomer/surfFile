/// Éditeur visuel « Double arbre côte-à-côte » pour l'Anti-Corruption Layer :
/// Arbre du Modèle Domaine à gauche | Table interactive des règles au centre |
/// Arbre du Contrat API externe à droite, plus onglet de traduction des erreurs
/// ([OutboundDualTreeMapper]).
library;

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:shortid/shortid.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_schema_dsl/super_schema_dsl.dart';

import '../../models/business_object_spec.dart';
import '../../models/domain_catalog.dart';
import '../../models/domain_contracts.dart';
import '../../models/domain_inbound_endpoints.dart' show EndpointPropertyMeta;
import '../../models/domain_outbound_mappings.dart';
import '../../models/schema_type_index.dart';
import '../../models/spec_coherence_issue.dart';
import '../spec_anomaly_dialog.dart';
import '../spec_split_handle.dart';
import 'domain_inbound_endpoints_editor.dart' show httpStatusCodeColor;
import 'schema_type_pill.dart';

/// Mode actif dans l'atelier de mapping Modèle ↔ API.
enum OutboundMappingSubMode {
  /// Mapping Aller : Modèle Domaine → Requête API externe.
  request,

  /// Mapping Retour : Réponse API externe → Modèle Domaine.
  response,

  /// Traduction des codes d'erreur externes → Erreurs métier du domaine.
  errors,
}

/// Atelier visuel à 3 colonnes permettant de relier les attributs d'un modèle
/// du domaine et les propriétés d'un contrat d'API externe.
class OutboundDualTreeMapper extends StatefulWidget {
  /// Crée l'éditeur double arbre Modèle ↔ API.
  const OutboundDualTreeMapper({
    required this.domain,
    required this.catalog,
    required this.details,
    required this.requestSections,
    required this.responseSections,
    required this.onSaveDetails,
    this.sharedSchemaTypes = const <JsonNode>[],
    super.key,
  });

  /// Domaine fonctionnel propriétaire.
  final FunctionalDomain domain;

  /// Catalogue des domaines (Value Objects, configurations/secrets).
  final DomainCatalog catalog;

  /// Détails courants de l'appel sortant.
  final OutboundCallDetails details;

  /// Sections parsées du contrat externe Aller (`path`, `query`, `header`, `body`…).
  final List<JsonNode> requestSections;

  /// Sections parsées du contrat externe Retour (`200`, `201`, `ack`…).
  final List<JsonNode> responseSections;

  /// Types SDL partagés (`input`, `type`, `interface`) déclarés au niveau du document.
  final List<JsonNode> sharedSchemaTypes;

  /// Persiste une mise à jour de [OutboundCallDetails].
  final Future<void> Function(OutboundCallDetails) onSaveDetails;

  @override
  State<OutboundDualTreeMapper> createState() => _OutboundDualTreeMapperState();
}

class _OutboundDualTreeMapperState extends State<OutboundDualTreeMapper> {
  static const _domainRepo = 'outbound_dual_domain_tree';
  static const _externalRepo = 'outbound_dual_external_tree';
  static const double _defaultDomainFraction = 0.30;
  static const double _defaultExternalFraction = 0.30;
  static const double _minSideWidth = 180.0;
  static const double _minCenterWidth = 220.0;

  final _store = JsonRepositoryStore(Directory.systemTemp);
  final _domainTreeCtrl = SuperTreeViewController();
  final _externalTreeCtrl = SuperTreeViewController();
  final _domainSearchCtrl = TextEditingController();
  final _externalSearchCtrl = TextEditingController();
  final _domainByNodePath = <String, SchemaTreeItem>{};
  final _externalByNodePath = <String, SchemaTreeItem>{};
  final _splitRowKey = GlobalKey();

  OutboundMappingSubMode _subMode = OutboundMappingSubMode.request;
  String? _selectedDomainFieldPath;
  String? _selectedExternalFieldPath;
  bool _domainSingleExpand = false;
  bool _externalSingleExpand = false;
  double _domainFraction = _defaultDomainFraction;
  double _externalFraction = _defaultExternalFraction;
  double _leftDragOffset = SpecSplitHandle.width / 2;
  double _rightDragOffset = SpecSplitHandle.width / 2;

  bool get _isRequestMode => _subMode == OutboundMappingSubMode.request;

  String? get _activeDomainEntryId => _isRequestMode
      ? widget.details.requestDomainEntryId
      : widget.details.responseDomainEntryId;

  String? get _activeRootCanonicalKey {
    final entryId = _activeDomainEntryId;
    if (entryId == null || entryId.isEmpty) return null;
    if (entryId.startsWith('vo:')) return entryId;
    return 'contract:$entryId';
  }

  List<JsonNode> get _activeExternalSections =>
      _isRequestMode ? widget.requestSections : widget.responseSections;

  Map<String, EndpointPropertyMeta> get _activeExternalPropertyMeta =>
      _isRequestMode
      ? widget.details.requestPropertyMeta
      : widget.details.responsePropertyMeta;

  List<OutboundFieldMappingRule> get _activeRules => _isRequestMode
      ? widget.details.requestMappings
      : widget.details.responseMappings;

  SchemaTypeIndex _buildTypeIndex() => SchemaTypeIndex(
    contracts: widget.domain.contracts,
    fallbackContracts: [
      for (final other in widget.catalog.domains)
        if (other.id != widget.domain.id && other.contracts != null)
          other.contracts!,
    ],
    valueObjects: [
      for (final resolved in widget.catalog.resolvedValueObjectsForDomain(
        widget.domain.id,
      ))
        resolved.spec,
    ],
    sharedSchemaTypes: widget.sharedSchemaTypes,
  );

  static bool _isPathCovered(String leafPath, Set<String> mappedPaths) {
    if (mappedPaths.contains(leafPath)) return true;
    var dot = leafPath.lastIndexOf('.');
    while (dot > 0) {
      final prefix = leafPath.substring(0, dot);
      if (mappedPaths.contains(prefix)) return true;
      dot = prefix.lastIndexOf('.');
    }
    return false;
  }

  static bool _isExternalItemLeaf(SchemaTreeItem item) {
    final node = item.dslNode;
    final isRoot = node != null && node.parent == null;
    return !isRoot &&
        !item.hasChildren &&
        item.rawType != 'null' &&
        item.rawType != Yaml2JsonSchemasParser.objectType;
  }

  List<({String id, String label})> get _domainModelOptions {
    final items = <({String id, String label})>[];
    final contracts = widget.domain.contracts;
    if (contracts != null) {
      for (final group in contracts.groups) {
        for (final entry in group.children) {
          items.add((
            id: entry.id,
            label:
                '${DomainContracts.technicalNameOf(entry)} (${entry.type})',
          ));
        }
      }
    }
    for (final vo in widget.catalog.resolvedValueObjectsForDomain(
      widget.domain.id,
    )) {
      items.add((
        id: 'vo:${vo.spec.id}',
        label: '${vo.spec.technicalName} (VO)',
      ));
    }
    return items;
  }

  BusinessObjectSpec? _resolveSelectedBusinessObject() {
    final entryId = _activeDomainEntryId;
    if (entryId == null || entryId.isEmpty) return null;
    if (entryId.startsWith('vo:')) {
      final voId = entryId.substring(3);
      for (final resolved in widget.catalog.resolvedValueObjectsForDomain(
        widget.domain.id,
      )) {
        if (resolved.spec.id == voId) {
          final vo = resolved.spec;
          return BusinessObjectSpec(
            id: vo.id,
            name: vo.name,
            technicalName: vo.technicalName,
            attributes: vo.fields.isEmpty
                ? [
                    BusinessAttribute(
                      id: '${vo.id}_value',
                      name: 'value',
                      type: BusinessAttributeType.fromJson(
                        vo.primitiveType.dslKeyword,
                      ),
                      required: true,
                    ),
                  ]
                : vo.fields,
          );
        }
      }
      return null;
    }
    final contracts = widget.domain.contracts;
    final entry = contracts?.entryById(entryId);
    if (entry == null || contracts == null) return null;
    return contracts.effectiveObjectFor(entry);
  }

  List<Map<String, Object?>> _buildDomainTreeRows([SchemaTypeIndex? index]) {
    final obj = _resolveSelectedBusinessObject();
    if (obj == null) {
      _domainByNodePath.clear();
      return const [];
    }
    return SchemaTreeBuilder.buildBusinessObjectRows(
      object: obj,
      typeIndex: index ?? _buildTypeIndex(),
      byNodePath: _domainByNodePath,
      rootCanonicalKey: _activeRootCanonicalKey,
      query: _domainSearchCtrl.text,
    );
  }

  List<Map<String, Object?>> _buildExternalTreeRows([SchemaTypeIndex? index]) {
    final query = _externalSearchCtrl.text.trim().toLowerCase();
    final metaMap = _activeExternalPropertyMeta;
    return SchemaTreeBuilder.buildDslSectionRows(
      sections: _activeExternalSections,
      typeIndex: index ?? _buildTypeIndex(),
      byNodePath: _externalByNodePath,
      query: query,
      extraMatcher: query.isEmpty
          ? null
          : (item) {
              final dsl = item.dslNode;
              if (dsl == null) return false;
              final meta = metaMap[dsl.path] ?? EndpointPropertyMeta.empty;
              return meta.description.toLowerCase().contains(query) ||
                  meta.example.toLowerCase().contains(query);
            },
    );
  }

  @override
  void initState() {
    super.initState();
    final typeIndex = _buildTypeIndex();
    _store.registerRepository(
      RepositoryImpl(
        id: _domainRepo,
        json: {'nodes': _buildDomainTreeRows(typeIndex)},
      ),
    );
    _store.registerRepository(
      RepositoryImpl(
        id: _externalRepo,
        json: {'nodes': _buildExternalTreeRows(typeIndex)},
      ),
    );
  }

  @override
  void didUpdateWidget(OutboundDualTreeMapper oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncTrees();
  }

  void _syncTrees() {
    final typeIndex = _buildTypeIndex();
    unawaited(
      _store.replaceArray(
        _domainRepo,
        'nodes',
        _buildDomainTreeRows(typeIndex),
      ),
    );
    unawaited(
      _store.replaceArray(
        _externalRepo,
        'nodes',
        _buildExternalTreeRows(typeIndex),
      ),
    );
  }

  void _applyDomainFilter() {
    unawaited(
      _store.replaceArray(_domainRepo, 'nodes', _buildDomainTreeRows()),
    );
    if (mounted) setState(() {});
  }

  void _applyExternalFilter() {
    unawaited(
      _store.replaceArray(_externalRepo, 'nodes', _buildExternalTreeRows()),
    );
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _domainSearchCtrl.dispose();
    _externalSearchCtrl.dispose();
    _store.dispose();
    super.dispose();
  }

  void _switchSubMode(OutboundMappingSubMode next) {
    if (_subMode == next) return;
    setState(() {
      _subMode = next;
      _selectedDomainFieldPath = null;
      _selectedExternalFieldPath = null;
    });
    _syncTrees();
  }

  Future<void> _selectDomainModel(String? nextEntryId) async {
    final normalized = (nextEntryId == null || nextEntryId.isEmpty)
        ? null
        : nextEntryId;
    final nextDetails = _isRequestMode
        ? widget.details.copyWith(
            requestDomainEntryId: normalized,
            clearRequestDomainEntryId: normalized == null,
          )
        : widget.details.copyWith(
            responseDomainEntryId: normalized,
            clearResponseDomainEntryId: normalized == null,
          );
    setState(() => _selectedDomainFieldPath = null);
    await widget.onSaveDetails(nextDetails);
  }

  Future<void> _linkCurrentSelection() async {
    final domPath = _selectedDomainFieldPath;
    final extPath = _selectedExternalFieldPath;
    if (domPath == null || extPath == null) return;

    final sourcePath = _isRequestMode ? domPath : extPath;
    final targetPath = _isRequestMode ? extPath : domPath;
    final sourceLeaf = sourcePath.split('.').last;
    final targetLeaf = targetPath.split('.').last;

    final rule = OutboundFieldMappingRule(
      id: 'fmap_${shortid.generate()}',
      sourceKind: OutboundFieldSourceKind.domainField,
      sourcePath: sourcePath,
      targetPath: targetPath,
      transformKind: sourceLeaf == targetLeaf
          ? OutboundTransformKind.direct
          : OutboundTransformKind.rename,
    );

    final updated = [
      for (final r in _activeRules)
        if (r.targetPath != targetPath) r,
      rule,
    ];
    await _saveActiveRules(updated);
  }

  Future<void> _runAutoMap() async {
    final obj = _resolveSelectedBusinessObject();
    if (obj == null) return;
    final nextRules = DomainOutboundMappings.autoMatchFields(
      domainObject: obj,
      externalSections: _activeExternalSections,
      existingRules: _activeRules,
      isRequestDirection: _isRequestMode,
      typeIndex: _buildTypeIndex(),
      rootCanonicalKey: _activeRootCanonicalKey,
    );
    await _saveActiveRules(nextRules);
  }

  Future<void> _saveActiveRules(List<OutboundFieldMappingRule> next) async {
    final nextDetails = _isRequestMode
        ? widget.details.copyWith(requestMappings: next)
        : widget.details.copyWith(responseMappings: next);
    await widget.onSaveDetails(nextDetails);
  }

  Future<void> _openFieldRuleDialog({OutboundFieldMappingRule? existing}) async {
    final configKeys = widget.catalog.configurationEntries
        .where((c) => c.domainId == widget.domain.id)
        .map((c) => c.configKey)
        .toSet()
        .toList();
    final result = await showDialog<OutboundFieldMappingRule>(
      context: context,
      builder: (_) => _FieldMappingRuleDialog(
        existing: existing,
        isRequestMode: _isRequestMode,
        suggestedDomainPath: _selectedDomainFieldPath,
        suggestedExternalPath: _selectedExternalFieldPath,
        availableConfigKeys: configKeys,
      ),
    );
    if (result == null || !mounted) return;
    final next = existing == null
        ? [..._activeRules, result]
        : [
            for (final r in _activeRules)
              if (r.id == existing.id) result else r,
          ];
    await _saveActiveRules(next);
  }

  Future<void> _openErrorRuleDialog({OutboundErrorMappingRule? existing}) async {
    final knownErrors = <String>{
      for (final uc
          in widget.domain.useCaseOrchestration?.useCases ?? const [])
        ...uc.possibleErrors,
    }.toList()..sort();

    final result = await showDialog<OutboundErrorMappingRule>(
      context: context,
      builder: (_) => _ErrorMappingRuleDialog(
        existing: existing,
        suggestedDomainErrors: knownErrors,
      ),
    );
    if (result == null || !mounted) return;
    final current = widget.details.errorMappings;
    final next = existing == null
        ? [...current, result]
        : [
            for (final e in current)
              if (e.id == existing.id) result else e,
          ];
    await widget.onSaveDetails(widget.details.copyWith(errorMappings: next));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final typeIndex = _buildTypeIndex();
    final reqLeaves = DomainOutboundMappings.collectExternalLeafFields(
      widget.requestSections,
      typeIndex: typeIndex,
    );
    final requiredExtLeaves = reqLeaves.where((f) => f.required).toList();
    final requiredExtLeafPaths = <String>{
      for (final f in requiredExtLeaves) f.path,
    };
    final mappedReqTargets = <String>{
      for (final r in widget.details.requestMappings) r.targetPath,
    };
    final coveredRequired = requiredExtLeaves
        .where((f) => _isPathCovered(f.path, mappedReqTargets))
        .length;

    return JsonRepositoryScope(
      store: _store,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Barre d'outils supérieure du Mapper
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: colors.surfaceContainerLow,
              border: Border(bottom: BorderSide(color: colors.outlineVariant)),
            ),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SegmentedButton<OutboundMappingSubMode>(
                  key: const ValueKey('outbound-mapper-mode-segmented'),
                  segments: [
                    ButtonSegment(
                      value: OutboundMappingSubMode.request,
                      icon: const Icon(Icons.arrow_forward_rounded, size: 15),
                      label: Text(
                        'Aller · Modèle → API (${widget.details.requestMappings.length})',
                      ),
                    ),
                    ButtonSegment(
                      value: OutboundMappingSubMode.response,
                      icon: const Icon(Icons.arrow_back_rounded, size: 15),
                      label: Text(
                        'Retour · API → Modèle (${widget.details.responseMappings.length})',
                      ),
                    ),
                    ButtonSegment(
                      value: OutboundMappingSubMode.errors,
                      icon: const Icon(Icons.warning_amber_rounded, size: 15),
                      label: Text(
                        'Erreurs (${widget.details.errorMappings.length})',
                      ),
                    ),
                  ],
                  selected: {_subMode},
                  onSelectionChanged: (s) => _switchSubMode(s.first),
                  showSelectedIcon: false,
                  style: const ButtonStyle(
                    visualDensity: VisualDensity.compact,
                  ),
                ),
                if (_subMode != OutboundMappingSubMode.errors) ...[
                  if (_isRequestMode && requiredExtLeaves.isNotEmpty)
                    coveredRequired < requiredExtLeaves.length
                        ? ActionChip(
                            key: const ValueKey(
                              'outbound-required-coverage-chip',
                            ),
                            avatar: Icon(
                              Icons.warning_amber_rounded,
                              size: 15,
                              color: Colors.orange.shade800,
                            ),
                            tooltip:
                                'Champs externes obligatoires non mappés — cliquer pour détails',
                            label: Text(
                              '$coveredRequired/${requiredExtLeaves.length} requis mappé(s)',
                            ),
                            visualDensity: VisualDensity.compact,
                            onPressed: () {
                              final missing = requiredExtLeaves
                                  .where(
                                    (f) => !_isPathCovered(
                                      f.path,
                                      mappedReqTargets,
                                    ),
                                  )
                                  .toList();
                              showSpecAnomalyDialog(
                                context,
                                title:
                                    'Champs externes obligatoires non mappés (${missing.length})',
                                subtitle:
                                    'Aller · Modèle Domaine → Requête API externe',
                                items: <SpecAnomalyCauseItem>[
                                  for (final leaf in missing)
                                    SpecAnomalyCauseItem(
                                      code: leaf.path,
                                      title:
                                          'Champ requis « ${leaf.path} » non alimenté',
                                      description:
                                          'Le contrat API externe exige le champ obligatoire « ${leaf.path} », '
                                          'mais aucune règle de mapping Aller ne cible encore ce chemin.',
                                      suggestion:
                                          'Sélectionnez un attribut domaine et « ${leaf.path} » puis cliquez sur « Lier la sélection », ou utilisez « Auto-mapper ».',
                                      severity: CoherenceSeverity.warning,
                                    ),
                                ],
                              );
                            },
                          )
                        : Chip(
                            key: const ValueKey(
                              'outbound-required-coverage-chip',
                            ),
                            avatar: const Icon(
                              Icons.check_circle,
                              size: 15,
                              color: Colors.green,
                            ),
                            label: Text(
                              '$coveredRequired/${requiredExtLeaves.length} requis mappé(s)',
                            ),
                            visualDensity: VisualDensity.compact,
                          ),
                  FilledButton.icon(
                    key: const ValueKey('outbound-link-selection-btn'),
                    onPressed:
                        (_selectedDomainFieldPath != null &&
                            _selectedExternalFieldPath != null)
                        ? _linkCurrentSelection
                        : null,
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: const Icon(Icons.link_rounded, size: 16),
                    label: const Text('Lier la sélection'),
                  ),
                  OutlinedButton.icon(
                    key: const ValueKey('outbound-auto-map-btn'),
                    onPressed: _resolveSelectedBusinessObject() == null
                        ? null
                        : _runAutoMap,
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: const Icon(Icons.auto_fix_high_rounded, size: 15),
                    label: const Text('Auto-mapper'),
                  ),
                  OutlinedButton.icon(
                    key: const ValueKey('outbound-add-field-rule-btn'),
                    onPressed: () => _openFieldRuleDialog(),
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: const Icon(Icons.add, size: 15),
                    label: const Text('Règle / Constante'),
                  ),
                ] else
                  FilledButton.icon(
                    key: const ValueKey('outbound-add-error-rule-btn'),
                    onPressed: () => _openErrorRuleDialog(),
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('Ajouter une traduction d’erreur'),
                  ),
              ],
            ),
          ),

          // Corps : Double arbre 3 colonnes (Aller/Retour) ou Table des erreurs
          Expanded(
            child: _subMode == OutboundMappingSubMode.errors
                ? _buildErrorMappingsPane(theme, colors)
                : _buildDualTreeColumns(
                    theme,
                    colors,
                    requiredExtLeafPaths: requiredExtLeafPaths,
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildTreeSearchBar(
    ThemeData theme,
    ColorScheme colors, {
    required Key fieldKey,
    required TextEditingController controller,
    required VoidCallback onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      child: SizedBox(
        height: 26,
        child: TextField(
          key: fieldKey,
          controller: controller,
          onChanged: (_) => onChanged(),
          style: theme.textTheme.bodySmall,
          decoration: InputDecoration(
            hintText: 'Filtrer…',
            hintStyle: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
            prefixIcon: const Icon(Icons.search, size: 14),
            prefixIconConstraints: const BoxConstraints(minWidth: 26),
            suffixIcon: controller.text.isEmpty
                ? null
                : InkWell(
                    onTap: () {
                      controller.clear();
                      onChanged();
                    },
                    child: const Icon(Icons.close, size: 13),
                  ),
            suffixIconConstraints: const BoxConstraints(minWidth: 22),
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 6,
              vertical: 5,
            ),
            border: const OutlineInputBorder(),
          ),
        ),
      ),
    );
  }

  Widget _buildItemMetaDataRow(
    ThemeData theme,
    ColorScheme colors,
    SchemaTreeItem item, {
    required bool mapped,
    bool showMissingRequiredWarning = false,
    EndpointPropertyMeta? dslMeta,
  }) {
    final badges = <String>[
      if (item.defaultValue != null && item.defaultValue!.trim().isNotEmpty)
        '= ${item.defaultValue!.trim()}',
      if (item.enumValues.isNotEmpty) 'enum(${item.enumValues.join(', ')})',
      if (item.constraints.trim().isNotEmpty) item.constraints.trim(),
      if (dslMeta != null && dslMeta.format.isNotEmpty)
        'format:${dslMeta.format}',
      if (dslMeta != null && dslMeta.example.isNotEmpty)
        'ex:${dslMeta.example}',
    ];
    final effectiveDesc = (dslMeta != null && dslMeta.description.isNotEmpty)
        ? dslMeta.description
        : item.description;
    final fallbackHint = item.isRecursiveRef
        ? 'Référence récursive vers ${item.recursiveTargetName ?? item.rawType}'
        : (item.isDepthCapped
              ? 'Profondeur maximale atteinte'
              : (badges.isNotEmpty ? badges.join(' · ') : ''));

    return Row(
      spacing: 6,
      children: [
        Expanded(
          child: Text(
            effectiveDesc.isNotEmpty ? effectiveDesc : fallbackHint,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: effectiveDesc.isNotEmpty
                  ? colors.onSurface.withValues(alpha: 0.80)
                  : colors.onSurfaceVariant,
              fontStyle: item.isRecursiveRef ? FontStyle.italic : null,
            ),
          ),
        ),
        if (mapped)
          Icon(Icons.check_circle, size: 13, color: Colors.green.shade700)
        else if (showMissingRequiredWarning)
          Tooltip(
            message: 'Champ externe obligatoire non encore mappé',
            child: Icon(
              Icons.error_outline,
              size: 14,
              color: Colors.orange.shade800,
            ),
          ),
      ],
    );
  }

  Widget _buildDualTreeColumns(
    ThemeData theme,
    ColorScheme colors, {
    required Set<String> requiredExtLeafPaths,
  }) {
    final options = _domainModelOptions;
    final activeEntryId = _activeDomainEntryId;
    final hasValidSelection = options.any((o) => o.id == activeEntryId);
    final activeMeta = _activeExternalPropertyMeta;

    final mappedDomainPaths = <String>{
      for (final r in _activeRules)
        if (_isRequestMode && r.sourceKind == OutboundFieldSourceKind.domainField)
          r.sourcePath
        else if (!_isRequestMode)
          r.targetPath,
    };
    final mappedExternalPaths = <String>{
      for (final r in _activeRules)
        if (_isRequestMode) r.targetPath else r.sourcePath,
    };

    // Colonne 1 : Arbre du Modèle Domaine
    final domainColumn = Column(
      key: const ValueKey('outbound-dual-domain-column'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: colors.surfaceContainerHighest.withValues(alpha: 0.55),
            border: Border(bottom: BorderSide(color: colors.outlineVariant)),
          ),
          child: Row(
            spacing: 4,
            children: [
              Icon(Icons.data_object_rounded, size: 15, color: colors.primary),
              Expanded(
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    key: const ValueKey('outbound-dual-model-selector'),
                    isDense: true,
                    isExpanded: true,
                    value: hasValidSelection ? activeEntryId! : '',
                    items: [
                      DropdownMenuItem(
                        value: '',
                        child: Text(
                          _isRequestMode
                              ? 'Choisir le modèle source…'
                              : 'Choisir le modèle retour…',
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                      for (final opt in options)
                        DropdownMenuItem(
                          value: opt.id,
                          child: Text(
                            opt.label,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                    onChanged: _selectDomainModel,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Tout ouvrir',
                icon: const Icon(Icons.unfold_more_rounded, size: 15),
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
                onPressed: () {
                  if (_domainSingleExpand) {
                    setState(() => _domainSingleExpand = false);
                    _domainTreeCtrl.setSingleExpand(false);
                  }
                  _domainTreeCtrl.expandAll();
                },
              ),
              IconButton(
                tooltip: 'Tout fermer',
                icon: const Icon(Icons.unfold_less_rounded, size: 15),
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
                onPressed: _domainTreeCtrl.collapseAll,
              ),
              Tooltip(
                message: 'Ouvrir un seul à la fois (accordéon)',
                child: InkWell(
                  borderRadius: BorderRadius.circular(4),
                  onTap: () {
                    final next = !_domainSingleExpand;
                    setState(() => _domainSingleExpand = next);
                    _domainTreeCtrl.setSingleExpand(next);
                  },
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: _domainSingleExpand
                          ? colors.primaryContainer
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Icon(
                      Icons.view_agenda_outlined,
                      size: 14,
                      color: _domainSingleExpand
                          ? colors.onPrimaryContainer
                          : colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        _buildTreeSearchBar(
          theme,
          colors,
          fieldKey: const ValueKey('outbound-dual-domain-search'),
          controller: _domainSearchCtrl,
          onChanged: _applyDomainFilter,
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, bounds) {
              final treeWidth = math.max(360.0, bounds.maxWidth);
              final headerWidth = (treeWidth * 0.68)
                  .clamp(230.0, 440.0)
                  .toDouble();
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: treeWidth,
                  child: SuperTreeView(
                    id: 'outbound-dual-domain-tree-view',
                    treeController: _domainTreeCtrl,
                    renderToken: Object.hash(
                      _selectedDomainFieldPath,
                      _activeRules,
                      _subMode,
                    ),
                    onNodeSelected: (nodePath) {
                      final item = _domainByNodePath[nodePath];
                      if (item != null && !item.hasChildren) {
                        setState(
                          () => _selectedDomainFieldPath = item.fieldPath,
                        );
                      }
                    },
                    config: SuperTreeViewConfig(
                      binding: JsonTextBinding(
                        repositoryId: _domainRepo,
                        path: 'nodes',
                      ),
                      headerSize: headerWidth,
                      rowHeight: 28,
                      emptyText: options.isEmpty
                          ? 'Aucun modèle dans Modèles & Contrats.'
                          : 'Sélectionnez un modèle du domaine ci-dessus.',
                      placements: const {
                        'header': ['header'],
                        'data': ['data'],
                      },
                    ),
                    header: Builder(
                      builder: (ctx) {
                        final item =
                            _domainByNodePath[JsonListScope.maybeOf(
                              ctx,
                            )?.nodePath];
                        if (item == null) return const SizedBox.shrink();
                        final isLeaf = !item.hasChildren;
                        final isSel =
                            _selectedDomainFieldPath == item.fieldPath;
                        final leadingIcon = isLeaf && isSel
                            ? Icons.radio_button_checked
                            : (item.isRecursiveRef
                                  ? Icons.loop_rounded
                                  : (item.hasChildren
                                        ? Icons.data_object_rounded
                                        : (item.isExpandedMember
                                              ? Icons
                                                    .subdirectory_arrow_right_rounded
                                              : Icons.label_outline_rounded)));
                        final leadingColor = isLeaf && isSel
                            ? colors.primary
                            : (item.isRecursiveRef
                                  ? Colors.amber.shade700
                                  : (item.hasChildren && item.isRef
                                        ? Colors.teal
                                        : colors.onSurfaceVariant));
                        return InkWell(
                          key: ValueKey('domain-leaf-${item.fieldPath}'),
                          onTap: isLeaf
                              ? () => setState(
                                  () =>
                                      _selectedDomainFieldPath = item.fieldPath,
                                )
                              : null,
                          child: Row(
                            spacing: 6,
                            children: [
                              Icon(leadingIcon, size: 14, color: leadingColor),
                              Flexible(
                                flex: 3,
                                child: Text(
                                  item.required ? '${item.name}*' : item.name,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontFamily: 'monospace',
                                    fontWeight: isSel || item.required
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: isSel
                                        ? colors.primary
                                        : (item.isExpandedMember
                                              ? colors.onSurface.withValues(
                                                  alpha: 0.88,
                                                )
                                              : colors.onSurface),
                                  ),
                                ),
                              ),
                              Flexible(
                                flex: 4,
                                child: SchemaTypePill(
                                  label: item.displayType,
                                  color: item.isRef
                                      ? Colors.teal
                                      : colors.primary,
                                  tooltip: item.displayType,
                                ),
                              ),
                              if (item.isRecursiveRef)
                                Tooltip(
                                  message:
                                      'Référence récursive vers ${item.recursiveTargetName ?? item.rawType} (développement interrompu pour éviter une boucle infinie)',
                                  child: const SchemaTypePill(
                                    label: '↻ récursif',
                                    color: Colors.amber,
                                  ),
                                )
                              else if (item.isDepthCapped)
                                const Tooltip(
                                  message:
                                      'Profondeur maximale d’affichage atteinte pour ce sous-objet',
                                  child: SchemaTypePill(
                                    label: '… prof. max',
                                    color: Colors.blueGrey,
                                  ),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                    data: Builder(
                      builder: (ctx) {
                        final item =
                            _domainByNodePath[JsonListScope.maybeOf(
                              ctx,
                            )?.nodePath];
                        if (item == null) return const SizedBox.shrink();
                        final mapped = !item.hasChildren
                            ? _isPathCovered(item.fieldPath, mappedDomainPaths)
                            : mappedDomainPaths.contains(item.fieldPath);
                        return _buildItemMetaDataRow(
                          theme,
                          colors,
                          item,
                          mapped: mapped,
                        );
                      },
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );

    // Colonne 2 : Table centrale des règles de mapping
    final centerColumn = Column(
      key: const ValueKey('outbound-dual-rules-column'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: colors.surfaceContainerHighest.withValues(alpha: 0.55),
            border: Border(bottom: BorderSide(color: colors.outlineVariant)),
          ),
          child: Row(
            children: [
              Icon(Icons.compare_arrows_rounded, size: 16, color: colors.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _isRequestMode
                      ? 'Règles Aller : Modèle → API (${_activeRules.length})'
                      : 'Règles Retour : API → Modèle (${_activeRules.length})',
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_selectedDomainFieldPath != null ||
            _selectedExternalFieldPath != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            color: colors.primaryContainer.withValues(alpha: 0.35),
            child: Text(
              _isRequestMode
                  ? 'Sélection : ${_selectedDomainFieldPath ?? '…'} → ${_selectedExternalFieldPath ?? '…'}'
                  : 'Sélection : ${_selectedExternalFieldPath ?? '…'} → ${_selectedDomainFieldPath ?? '…'}',
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                fontFamily: 'monospace',
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        Expanded(
          child: _activeRules.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      'Sélectionnez un champ à gauche et un champ à droite puis cliquez sur « Lier la sélection », ou utilisez « Auto-mapper ».',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(8),
                  itemCount: _activeRules.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (_, idx) {
                    final rule = _activeRules[idx];
                    return Card(
                      key: ValueKey('mapping-rule-card-${rule.id}'),
                      elevation: 0,
                      margin: EdgeInsets.zero,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                        side: BorderSide(color: colors.outlineVariant),
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => _openFieldRuleDialog(existing: rule),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 7,
                          ),
                          child: LayoutBuilder(
                            builder: (_, cardBounds) => Row(
                              spacing: 6,
                              children: [
                                if (rule.sourceKind !=
                                    OutboundFieldSourceKind.domainField)
                                  DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: colors.tertiaryContainer,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                        vertical: 1,
                                      ),
                                      child: Text(
                                        rule.sourceKind.shortLabel,
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w700,
                                          color: colors.onTertiaryContainer,
                                        ),
                                      ),
                                    ),
                                  ),
                                Expanded(
                                  child: Text(
                                    rule.sourcePath,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      fontFamily: 'monospace',
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                ConstrainedBox(
                                  constraints: BoxConstraints(
                                    maxWidth: math.max(
                                      60.0,
                                      cardBounds.maxWidth * 0.38,
                                    ),
                                  ),
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: colors.secondaryContainer,
                                      borderRadius: BorderRadius.circular(5),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      child: Text(
                                        rule.transformationSummary,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                          color: colors.onSecondaryContainer,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const Icon(
                                  Icons.arrow_forward_rounded,
                                  size: 13,
                                ),
                                Expanded(
                                  child: Text(
                                    rule.targetPath,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      fontFamily: 'monospace',
                                      fontWeight: FontWeight.w600,
                                      color: colors.primary,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(
                                    Icons.delete_outline,
                                    size: 16,
                                  ),
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(
                                    minWidth: 24,
                                    minHeight: 24,
                                  ),
                                  tooltip: 'Supprimer cette règle',
                                  onPressed: () {
                                    final next = [..._activeRules]
                                      ..removeAt(idx);
                                    unawaited(_saveActiveRules(next));
                                  },
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );

    // Colonne 3 : Arbre du Contrat API Externe
    final externalColumn = Column(
      key: const ValueKey('outbound-dual-external-column'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: colors.surfaceContainerHighest.withValues(alpha: 0.55),
            border: Border(bottom: BorderSide(color: colors.outlineVariant)),
          ),
          child: Row(
            spacing: 4,
            children: [
              Icon(Icons.public_rounded, size: 15, color: Colors.teal.shade700),
              Expanded(
                child: Text(
                  _isRequestMode
                      ? 'Contrat API externe (Request)'
                      : 'Contrat API externe (Responses)',
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Tout ouvrir',
                icon: const Icon(Icons.unfold_more_rounded, size: 15),
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
                onPressed: () {
                  if (_externalSingleExpand) {
                    setState(() => _externalSingleExpand = false);
                    _externalTreeCtrl.setSingleExpand(false);
                  }
                  _externalTreeCtrl.expandAll();
                },
              ),
              IconButton(
                tooltip: 'Tout fermer',
                icon: const Icon(Icons.unfold_less_rounded, size: 15),
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
                onPressed: _externalTreeCtrl.collapseAll,
              ),
              Tooltip(
                message: 'Ouvrir un seul à la fois (accordéon)',
                child: InkWell(
                  borderRadius: BorderRadius.circular(4),
                  onTap: () {
                    final next = !_externalSingleExpand;
                    setState(() => _externalSingleExpand = next);
                    _externalTreeCtrl.setSingleExpand(next);
                  },
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: _externalSingleExpand
                          ? colors.primaryContainer
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Icon(
                      Icons.view_agenda_outlined,
                      size: 14,
                      color: _externalSingleExpand
                          ? colors.onPrimaryContainer
                          : colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        _buildTreeSearchBar(
          theme,
          colors,
          fieldKey: const ValueKey('outbound-dual-external-search'),
          controller: _externalSearchCtrl,
          onChanged: _applyExternalFilter,
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, bounds) {
              final treeWidth = math.max(360.0, bounds.maxWidth);
              final headerWidth = (treeWidth * 0.68)
                  .clamp(230.0, 440.0)
                  .toDouble();
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: treeWidth,
                  child: SuperTreeView(
                    id: 'outbound-dual-external-tree-view',
                    treeController: _externalTreeCtrl,
                    renderToken: Object.hash(
                      _selectedExternalFieldPath,
                      _activeRules,
                      _subMode,
                    ),
                    onNodeSelected: (nodePath) {
                      final item = _externalByNodePath[nodePath];
                      if (item != null && _isExternalItemLeaf(item)) {
                        setState(
                          () => _selectedExternalFieldPath = item.fieldPath,
                        );
                      }
                    },
                    config: SuperTreeViewConfig(
                      binding: JsonTextBinding(
                        repositoryId: _externalRepo,
                        path: 'nodes',
                      ),
                      headerSize: headerWidth,
                      rowHeight: 28,
                      emptyText:
                          'Définissez les champs externes dans l’onglet « Contrat externe ».',
                      placements: const {
                        'header': ['header'],
                        'data': ['data'],
                      },
                    ),
                    header: Builder(
                      builder: (ctx) {
                        final item =
                            _externalByNodePath[JsonListScope.maybeOf(
                              ctx,
                            )?.nodePath];
                        if (item == null) return const SizedBox.shrink();
                        final node = item.dslNode;
                        final isRoot = node != null && node.parent == null;
                        if (isRoot && !_isRequestMode) {
                          final statusColor = httpStatusCodeColor(node.name);
                          return Row(
                            spacing: 6,
                            children: [
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  color: statusColor.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(5),
                                  border: Border.all(
                                    color: statusColor.withValues(alpha: 0.55),
                                  ),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 1,
                                  ),
                                  child: Text(
                                    node.name,
                                    style: TextStyle(
                                      color: statusColor,
                                      fontFamily: 'monospace',
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                              if (node.type != 'null' &&
                                  node.type !=
                                      Yaml2JsonSchemasParser.objectType)
                                Flexible(
                                  child: SchemaTypePill(
                                    label: item.displayType,
                                    color: item.isRef
                                        ? Colors.teal
                                        : colors.primary,
                                    tooltip: item.displayType,
                                  ),
                                ),
                            ],
                          );
                        }
                        if (isRoot && _isRequestMode) {
                          final icon = switch (node.name.toLowerCase()) {
                            'path' ||
                            'params' ||
                            'parameters' => Icons.link_rounded,
                            'query' => Icons.help_outline_rounded,
                            'header' || 'headers' => Icons.http_rounded,
                            'cookie' => Icons.cookie_outlined,
                            'body' ||
                            'payload' ||
                            'arguments' => Icons.data_object_rounded,
                            _ => Icons.folder_outlined,
                          };
                          return Row(
                            spacing: 6,
                            children: [
                              Icon(icon, size: 15, color: colors.primary),
                              Flexible(
                                flex: 3,
                                child: Text(
                                  node.name,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontFamily: 'monospace',
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              if (node.type != 'null' &&
                                  node.type !=
                                      Yaml2JsonSchemasParser.objectType)
                                Flexible(
                                  flex: 4,
                                  child: SchemaTypePill(
                                    label: item.displayType,
                                    color: item.isRef
                                        ? Colors.teal
                                        : colors.primary,
                                    tooltip: item.displayType,
                                  ),
                                ),
                            ],
                          );
                        }

                        final isLeaf = _isExternalItemLeaf(item);
                        final isSel =
                            _selectedExternalFieldPath == item.fieldPath;
                        final showStar =
                            item.required ||
                            node?.parent?.name == 'path' ||
                            node?.parent?.name == 'parameters';
                        final leadingIcon = isLeaf && isSel
                            ? Icons.radio_button_checked
                            : (item.isRecursiveRef
                                  ? Icons.loop_rounded
                                  : (item.hasChildren
                                        ? Icons.data_object_rounded
                                        : (item.isExpandedMember
                                              ? Icons
                                                    .subdirectory_arrow_right_rounded
                                              : Icons.label_outline_rounded)));
                        final leadingColor = isLeaf && isSel
                            ? colors.primary
                            : (item.isRecursiveRef
                                  ? Colors.amber.shade700
                                  : (item.hasChildren && item.isRef
                                        ? Colors.teal
                                        : colors.onSurfaceVariant));
                        return InkWell(
                          key: ValueKey('external-leaf-${item.fieldPath}'),
                          onTap: isLeaf
                              ? () => setState(
                                  () => _selectedExternalFieldPath =
                                      item.fieldPath,
                                )
                              : null,
                          child: Row(
                            spacing: 6,
                            children: [
                              Icon(leadingIcon, size: 14, color: leadingColor),
                              Flexible(
                                flex: 3,
                                child: Text(
                                  showStar ? '${item.name}*' : item.name,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontFamily: 'monospace',
                                    fontWeight: isSel || !isLeaf || showStar
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: isSel
                                        ? colors.primary
                                        : (item.isExpandedMember
                                              ? colors.onSurface.withValues(
                                                  alpha: 0.88,
                                                )
                                              : colors.onSurface),
                                  ),
                                ),
                              ),
                              Flexible(
                                flex: 4,
                                child: SchemaTypePill(
                                  label: item.displayType,
                                  color: item.isRef
                                      ? Colors.teal
                                      : colors.primary,
                                  tooltip: item.displayType,
                                ),
                              ),
                              if (item.isRecursiveRef)
                                Tooltip(
                                  message:
                                      'Référence récursive vers ${item.recursiveTargetName ?? item.rawType} (développement interrompu pour éviter une boucle infinie)',
                                  child: const SchemaTypePill(
                                    label: '↻ récursif',
                                    color: Colors.amber,
                                  ),
                                )
                              else if (item.isDepthCapped)
                                const Tooltip(
                                  message:
                                      'Profondeur maximale d’affichage atteinte pour ce sous-objet',
                                  child: SchemaTypePill(
                                    label: '… prof. max',
                                    color: Colors.blueGrey,
                                  ),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                    data: Builder(
                      builder: (ctx) {
                        final item =
                            _externalByNodePath[JsonListScope.maybeOf(
                              ctx,
                            )?.nodePath];
                        if (item == null) return const SizedBox.shrink();
                        final node = item.dslNode;
                        final isRoot = node != null && node.parent == null;
                        if (isRoot &&
                            (node.type == 'null' ||
                                node.type ==
                                    Yaml2JsonSchemasParser.objectType)) {
                          return Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              '${item.childCount} champ(s)',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          );
                        }
                        final isLeaf = _isExternalItemLeaf(item);
                        final mapped = isLeaf
                            ? _isPathCovered(
                                item.fieldPath,
                                mappedExternalPaths,
                              )
                            : mappedExternalPaths.contains(item.fieldPath);
                        final isMissingReq =
                            _isRequestMode &&
                            isLeaf &&
                            requiredExtLeafPaths.contains(item.fieldPath);
                        final dslMeta = node == null
                            ? null
                            : activeMeta[node.path];
                        return _buildItemMetaDataRow(
                          theme,
                          colors,
                          item,
                          mapped: mapped,
                          showMissingRequiredWarning: isMissingReq,
                          dslMeta: dslMeta,
                        );
                      },
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final totalWidth = constraints.maxWidth;
        final available = math.max(0.0, totalWidth - SpecSplitHandle.width * 2);
        if (available <= 0) {
          return Row(
            key: _splitRowKey,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(flex: 3, child: domainColumn),
              SpecSplitHandle(
                key: const ValueKey('outbound-dual-left-split-handle'),
                onHorizontalDragUpdate: (_) {},
              ),
              Expanded(flex: 4, child: centerColumn),
              SpecSplitHandle(
                key: const ValueKey('outbound-dual-right-split-handle'),
                onHorizontalDragUpdate: (_) {},
              ),
              Expanded(flex: 3, child: externalColumn),
            ],
          );
        }

        final minLeft = math.min(_minSideWidth, available * 0.20);
        final minRight = math.min(_minSideWidth, available * 0.20);
        final minCenter = math.min(_minCenterWidth, available * 0.25);

        final maxLeft = math.max(minLeft, available - minCenter - minRight);
        final domainW = (_domainFraction * available).clamp(minLeft, maxLeft);

        final maxRight = math.max(minRight, available - domainW - minCenter);
        final externalW = (_externalFraction * available).clamp(
          minRight,
          maxRight,
        );

        return Row(
          key: _splitRowKey,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(width: domainW, child: domainColumn),
            SpecSplitHandle(
              key: const ValueKey('outbound-dual-left-split-handle'),
              onDoubleTap: () => setState(() {
                _domainFraction = _defaultDomainFraction;
              }),
              onHorizontalDragDown: (details) {
                final box =
                    _splitRowKey.currentContext?.findRenderObject()
                        as RenderBox?;
                _leftDragOffset = box == null
                    ? SpecSplitHandle.width / 2
                    : (box.globalToLocal(details.globalPosition).dx - domainW)
                          .clamp(0.0, SpecSplitHandle.width);
              },
              onHorizontalDragUpdate: (details) {
                final box =
                    _splitRowKey.currentContext?.findRenderObject()
                        as RenderBox?;
                if (box == null) return;
                final maxCurrentLeft = math.max(
                  minLeft,
                  available - externalW - minCenter,
                );
                final nextDomainW =
                    (box.globalToLocal(details.globalPosition).dx -
                            _leftDragOffset)
                        .clamp(minLeft, maxCurrentLeft);
                setState(() {
                  _domainFraction = nextDomainW / available;
                });
              },
            ),
            Expanded(child: centerColumn),
            SpecSplitHandle(
              key: const ValueKey('outbound-dual-right-split-handle'),
              onDoubleTap: () => setState(() {
                _externalFraction = _defaultExternalFraction;
              }),
              onHorizontalDragDown: (details) {
                final box =
                    _splitRowKey.currentContext?.findRenderObject()
                        as RenderBox?;
                final handleLeft =
                    totalWidth - externalW - SpecSplitHandle.width;
                _rightDragOffset = box == null
                    ? SpecSplitHandle.width / 2
                    : (box.globalToLocal(details.globalPosition).dx -
                              handleLeft)
                          .clamp(0.0, SpecSplitHandle.width);
              },
              onHorizontalDragUpdate: (details) {
                final box =
                    _splitRowKey.currentContext?.findRenderObject()
                        as RenderBox?;
                if (box == null) return;
                final handleLeft =
                    box.globalToLocal(details.globalPosition).dx -
                    _rightDragOffset;
                final maxCurrentRight = math.max(
                  minRight,
                  available - domainW - minCenter,
                );
                final nextExternalW =
                    (totalWidth - SpecSplitHandle.width - handleLeft).clamp(
                      minRight,
                      maxCurrentRight,
                    );
                setState(() {
                  _externalFraction = nextExternalW / available;
                });
              },
            ),
            SizedBox(width: externalW, child: externalColumn),
          ],
        );
      },
    );
  }

  Widget _buildErrorMappingsPane(ThemeData theme, ColorScheme colors) {
    final errors = widget.details.errorMappings;
    if (errors.isEmpty) {
      return Center(
        child: Text(
          'Aucune règle de traduction d’erreur externe définie.\n'
          'Ajoutez par exemple 402 → PaymentDeclinedError ou 429 → GatewayRateLimitedError.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          columns: const [
            DataColumn(label: Text('Code / Statut externe')),
            DataColumn(label: Text('Erreur Métier Domaine')),
            DataColumn(label: Text('Retryable')),
            DataColumn(label: Text('Stratégie de repli')),
            DataColumn(label: Text('Description')),
            DataColumn(label: Text('')),
          ],
          rows: [
            for (final (idx, err) in errors.indexed)
              DataRow(
                cells: [
                  DataCell(
                    Text(
                      err.externalStatusOrCode,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  DataCell(
                    Text(
                      err.domainErrorName.isEmpty
                          ? '— (repli)'
                          : err.domainErrorName,
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w600,
                        color: err.domainErrorName.isEmpty
                            ? colors.onSurfaceVariant
                            : colors.primary,
                      ),
                    ),
                  ),
                  DataCell(
                    Icon(
                      err.retryable ? Icons.replay_rounded : Icons.block,
                      size: 16,
                      color: err.retryable
                          ? Colors.orange.shade800
                          : colors.outline,
                    ),
                  ),
                  DataCell(Text(err.fallbackStrategy)),
                  DataCell(Text(err.description)),
                  DataCell(
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.edit_outlined, size: 16),
                          onPressed: () => _openErrorRuleDialog(existing: err),
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline, size: 16),
                          onPressed: () {
                            final next = [...errors]..removeAt(idx);
                            unawaited(
                              widget.onSaveDetails(
                                widget.details.copyWith(errorMappings: next),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _FieldMappingRuleDialog extends StatefulWidget {
  const _FieldMappingRuleDialog({
    required this.isRequestMode,
    this.existing,
    this.suggestedDomainPath,
    this.suggestedExternalPath,
    this.availableConfigKeys = const [],
  });

  final OutboundFieldMappingRule? existing;
  final bool isRequestMode;
  final String? suggestedDomainPath;
  final String? suggestedExternalPath;
  final List<String> availableConfigKeys;

  @override
  State<_FieldMappingRuleDialog> createState() =>
      _FieldMappingRuleDialogState();
}

class _FieldMappingRuleDialogState extends State<_FieldMappingRuleDialog> {
  late OutboundFieldSourceKind _sourceKind =
      widget.existing?.sourceKind ?? OutboundFieldSourceKind.domainField;
  late final TextEditingController _sourceCtrl = TextEditingController(
    text:
        widget.existing?.sourcePath ??
        (widget.isRequestMode
            ? (widget.suggestedDomainPath ?? '')
            : (widget.suggestedExternalPath ?? '')),
  );
  late final TextEditingController _targetCtrl = TextEditingController(
    text:
        widget.existing?.targetPath ??
        (widget.isRequestMode
            ? (widget.suggestedExternalPath ?? '')
            : (widget.suggestedDomainPath ?? '')),
  );
  late OutboundTransformKind _transformKind =
      widget.existing?.transformKind ?? OutboundTransformKind.direct;
  late final TextEditingController _exprCtrl = TextEditingController(
    text: widget.existing?.transformExpression ?? '',
  );
  late final TextEditingController _enumsCtrl = TextEditingController(
    text: widget.existing == null
        ? ''
        : widget.existing!.enumMappings.entries
              .map((e) => '${e.key}=${e.value}')
              .join('\n'),
  );
  late final TextEditingController _notesCtrl = TextEditingController(
    text: widget.existing?.notes ?? '',
  );

  @override
  void dispose() {
    _sourceCtrl.dispose();
    _targetCtrl.dispose();
    _exprCtrl.dispose();
    _enumsCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Map<String, String> _parseEnumPairs(String raw) {
    final map = <String, String>{};
    for (final line in raw.split(RegExp(r'[\r\n,]+'))) {
      final idx = line.indexOf('=');
      if (idx <= 0) continue;
      final k = line.substring(0, idx).trim();
      final v = line.substring(idx + 1).trim();
      if (k.isNotEmpty && v.isNotEmpty) map[k] = v;
    }
    return map;
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.existing == null
            ? 'Nouvelle règle de mapping'
            : 'Modifier la règle de mapping',
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 10,
            children: [
              if (widget.isRequestMode)
                DropdownButtonFormField<OutboundFieldSourceKind>(
                  initialValue: _sourceKind,
                  decoration: const InputDecoration(
                    labelText: 'Origine de la valeur',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: [
                    for (final kind in OutboundFieldSourceKind.values)
                      DropdownMenuItem(value: kind, child: Text(kind.label)),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _sourceKind = v);
                  },
                ),
              TextField(
                key: const ValueKey('mapping-rule-source-field'),
                controller: _sourceCtrl,
                decoration: InputDecoration(
                  labelText: widget.isRequestMode
                      ? (_sourceKind == OutboundFieldSourceKind.constant
                            ? 'Valeur constante (ex. "EUR", 100)'
                            : _sourceKind == OutboundFieldSourceKind.envSecret
                            ? 'Clé Config / Secret (ex. STRIPE_ACCOUNT_ID)'
                            : 'Champ source Domaine (ex. totalAmount)')
                      : 'Champ source Réponse API (ex. 200.id, data.id)',
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              if (widget.isRequestMode &&
                  _sourceKind == OutboundFieldSourceKind.envSecret &&
                  widget.availableConfigKeys.isNotEmpty)
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final key in widget.availableConfigKeys)
                      ActionChip(
                        label: Text(key),
                        visualDensity: VisualDensity.compact,
                        onPressed: () => setState(() => _sourceCtrl.text = key),
                      ),
                  ],
                ),
              TextField(
                key: const ValueKey('mapping-rule-target-field'),
                controller: _targetCtrl,
                decoration: InputDecoration(
                  labelText: widget.isRequestMode
                      ? 'Champ cible API externe (ex. body.amount_cents, arguments.id)'
                      : 'Champ cible Modèle Domaine (ex. externalRef)',
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              DropdownButtonFormField<OutboundTransformKind>(
                initialValue: _transformKind,
                decoration: const InputDecoration(
                  labelText: 'Transformation',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                items: [
                  for (final kind in OutboundTransformKind.values)
                    DropdownMenuItem(
                      value: kind,
                      child: Text('${kind.label} (${kind.badge})'),
                    ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _transformKind = v);
                },
              ),
              if (_transformKind == OutboundTransformKind.formula ||
                  _transformKind == OutboundTransformKind.dateFormat)
                TextField(
                  key: const ValueKey('mapping-rule-expression-field'),
                  controller: _exprCtrl,
                  decoration: InputDecoration(
                    labelText: _transformKind == OutboundTransformKind.formula
                        ? 'Formule / Expression (ex. (totalAmount * 100).round())'
                        : 'Format de date (ex. ISO-8601 UTC, epochSeconds)',
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              if (_transformKind == OutboundTransformKind.enumMap)
                TextField(
                  controller: _enumsCtrl,
                  minLines: 2,
                  maxLines: 5,
                  decoration: const InputDecoration(
                    labelText: 'Correspondances Enum (source=cible par ligne)',
                    hintText: 'paid=succeeded\nfailed=canceled',
                    border: OutlineInputBorder(),
                  ),
                ),
              TextField(
                controller: _notesCtrl,
                decoration: const InputDecoration(
                  labelText: 'Notes / Gestion du null',
                  border: OutlineInputBorder(),
                  isDense: true,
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
        FilledButton(
          key: const ValueKey('mapping-rule-save-btn'),
          onPressed: () {
            if (_sourceCtrl.text.trim().isEmpty ||
                _targetCtrl.text.trim().isEmpty) {
              return;
            }
            Navigator.of(context).pop(
              OutboundFieldMappingRule(
                id: widget.existing?.id ?? 'fmap_${shortid.generate()}',
                sourceKind: widget.isRequestMode
                    ? _sourceKind
                    : OutboundFieldSourceKind.domainField,
                sourcePath: _sourceCtrl.text.trim(),
                targetPath: _targetCtrl.text.trim(),
                transformKind: _transformKind,
                transformExpression: _exprCtrl.text.trim(),
                enumMappings: _transformKind == OutboundTransformKind.enumMap
                    ? _parseEnumPairs(_enumsCtrl.text)
                    : const {},
                notes: _notesCtrl.text.trim(),
              ),
            );
          },
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}

class _ErrorMappingRuleDialog extends StatefulWidget {
  const _ErrorMappingRuleDialog({
    this.existing,
    this.suggestedDomainErrors = const [],
  });

  final OutboundErrorMappingRule? existing;
  final List<String> suggestedDomainErrors;

  @override
  State<_ErrorMappingRuleDialog> createState() =>
      _ErrorMappingRuleDialogState();
}

class _ErrorMappingRuleDialogState extends State<_ErrorMappingRuleDialog> {
  late final TextEditingController _codeCtrl = TextEditingController(
    text: widget.existing?.externalStatusOrCode ?? '',
  );
  late final TextEditingController _errorCtrl = TextEditingController(
    text: widget.existing?.domainErrorName ?? '',
  );
  late final TextEditingController _fallbackCtrl = TextEditingController(
    text: widget.existing?.fallbackStrategy ?? '',
  );
  late final TextEditingController _descCtrl = TextEditingController(
    text: widget.existing?.description ?? '',
  );
  late bool _retryable = widget.existing?.retryable ?? false;

  @override
  void dispose() {
    _codeCtrl.dispose();
    _errorCtrl.dispose();
    _fallbackCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.existing == null
            ? 'Nouvelle traduction d’erreur externe'
            : 'Modifier la traduction d’erreur',
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 10,
            children: [
              TextField(
                key: const ValueKey('error-rule-code-field'),
                controller: _codeCtrl,
                decoration: const InputDecoration(
                  labelText: 'Code HTTP / Erreur externe',
                  hintText: 'ex. 402, 404, 429, 503, TIMEOUT',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              TextField(
                key: const ValueKey('error-rule-domain-name-field'),
                controller: _errorCtrl,
                decoration: const InputDecoration(
                  labelText: 'Erreur Métier du Domaine',
                  hintText: 'ex. PaymentDeclinedError',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              if (widget.suggestedDomainErrors.isNotEmpty)
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final err in widget.suggestedDomainErrors.take(8))
                      ActionChip(
                        label: Text(err),
                        visualDensity: VisualDensity.compact,
                        onPressed: () => setState(() => _errorCtrl.text = err),
                      ),
                  ],
                ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Erreur transitoire (Retryable)'),
                value: _retryable,
                onChanged: (v) => setState(() => _retryable = v),
              ),
              TextField(
                controller: _fallbackCtrl,
                decoration: const InputDecoration(
                  labelText: 'Stratégie de repli (optionnel)',
                  hintText: 'ex. Retry-After, Cache stale, DLQ',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              TextField(
                controller: _descCtrl,
                decoration: const InputDecoration(
                  labelText: 'Description',
                  border: OutlineInputBorder(),
                  isDense: true,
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
        FilledButton(
          key: const ValueKey('error-rule-save-btn'),
          onPressed: () {
            if (_codeCtrl.text.trim().isEmpty ||
                (_errorCtrl.text.trim().isEmpty &&
                    _fallbackCtrl.text.trim().isEmpty)) {
              return;
            }
            Navigator.of(context).pop(
              OutboundErrorMappingRule(
                id: widget.existing?.id ?? 'emap_${shortid.generate()}',
                externalStatusOrCode: _codeCtrl.text.trim(),
                domainErrorName: _errorCtrl.text.trim(),
                retryable: _retryable,
                fallbackStrategy: _fallbackCtrl.text.trim(),
                description: _descCtrl.text.trim(),
              ),
            );
          },
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}
