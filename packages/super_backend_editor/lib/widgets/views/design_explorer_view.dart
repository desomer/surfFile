/// Explorateur en lecture seule de la spécification Design ([DesignExplorerView]) :
/// modèles & couche Domain hexagonale (7 onglets), contrats DTO & messages + YAML DSL,
/// Value Objects, Use Cases CQRS, Sagas & compensations Mermaid, et urbanisme.
library;

import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/domain_design_spec.dart';

const JsonEncoder _prettyJson = JsonEncoder.withIndent('  ');

String _formatJsonMap(Map<String, Object?> map) =>
    map.isEmpty ? '{}' : _prettyJson.convert(map);

List<String> _extractStringList(Object? raw) {
  if (raw is String) {
    final trimmed = raw.trim();
    return trimmed.isEmpty ? const <String>[] : <String>[trimmed];
  }
  if (raw is List) {
    return <String>[
      for (final item in raw)
        if (item != null && '$item'.trim().isNotEmpty) '$item'.trim(),
    ];
  }
  return const <String>[];
}

String _pickStr(Map<String, Object?> map, List<String> keys) {
  for (final key in keys) {
    final val = map[key];
    if (val != null) {
      final str = '$val'.trim();
      if (str.isNotEmpty) return str;
    }
  }
  return '';
}

/// Les 6 sous-onglets principaux de [DesignExplorerView].
enum DesignExplorerSectionTab {
  /// Modèles métier persistants, sous-composants et couche Domain hexagonale.
  models('models', 'Modèles & Couche Domain', Icons.account_tree_outlined),

  /// Contrats DTO, messages d'événements et source YAML DSL.
  contracts('contracts', 'Contrats DTO & Messages', Icons.data_object_rounded),

  /// Catalogue des Value Objects (`Domaine` et `Shared Kernel`).
  valueObjects('value-objects', 'Value Objects', Icons.diamond_outlined),

  /// Use Cases applicatifs CQRS (`COMMAND` / `QUERY`) et scénarios Given/When/Then.
  useCases('use-cases', 'Use Cases CQRS', Icons.bolt_rounded),

  /// Sagas distribuées, matrice des compensations et diagramme Mermaid.
  sagas('sagas', 'Sagas & Compensations', Icons.route_outlined),

  /// Systèmes d'urbanisme et environnements logiques.
  systems('systems', 'Systèmes & Environnements', Icons.dns_outlined);

  const DesignExplorerSectionTab(this.keySuffix, this.label, this.icon);

  /// Suffixe stable utilisé dans `ValueKey('design-explorer-tab-<keySuffix>')`.
  final String keySuffix;

  /// Libellé affiché dans la barre d'onglets.
  final String label;

  /// Icône associée à la section.
  final IconData icon;
}

/// Les 7 onglets de la couche Domain en Architecture Hexagonale d'un modèle.
enum HexagonalDomainLayerSection {
  /// Règles d'intégrité permanentes garanties par l'agrégat.
  invariants('invariants', 'Invariants'),

  /// Méthodes et commandes modifiant l'état interne de l'agrégat.
  stateChanging('state-changing', 'State changing'),

  /// Méthodes pures et calculs sans effet de bord.
  query('query', 'Query'),

  /// Services du domaine et politiques métier sans état.
  policyServices('policy-services', 'Policy Services'),

  /// Fabriques et constructeurs métier.
  factory('factory', 'Factory'),

  /// Événements du domaine publiés par l'agrégat.
  domainEvents('domain-events', 'Domain events'),

  /// Politique de persistance et contrat du port sortant Repository.
  persistencePolicy('persistence-policy', 'Persistence policy');

  const HexagonalDomainLayerSection(this.keySuffix, this.label);

  /// Suffixe stable pour les clés de test (`domain-layer-tab-<keySuffix>`).
  final String keySuffix;

  /// Libellé exact de l'onglet hexagonal.
  final String label;
}

/// Vue d'exploration complète et strictement en lecture seule d'une [DomainDesignSpec].
class DesignExplorerView extends StatefulWidget {
  /// Crée l'explorateur de spécification Design.
  const DesignExplorerView({
    required this.designSpec,
    this.onOpenCollectionForModel,
    this.onOpenEndpointForUseCase,
    super.key,
  });

  /// Spécification Design importée (source de vérité en lecture seule).
  final DomainDesignSpec designSpec;

  /// Callback optionnel ouvrant la collection Backend associée à un modèle persistant.
  final void Function(ImportedContractEntry)? onOpenCollectionForModel;

  /// Callback optionnel ouvrant l'endpoint Backend associé à un Use Case CQRS.
  final void Function(ImportedUseCaseSpec)? onOpenEndpointForUseCase;

  @override
  State<DesignExplorerView> createState() => _DesignExplorerViewState();
}

class _DesignExplorerViewState extends State<DesignExplorerView>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  late final TextEditingController _searchController;

  String _searchQuery = '';
  String? _selectedModelEntryId;
  HexagonalDomainLayerSection _activeDomainLayerTab =
      HexagonalDomainLayerSection.invariants;
  String? _selectedContractEntryId;
  bool _showDslSourceInContracts = false;
  String? _selectedValueObjectId;
  String? _selectedUseCaseId;
  String? _selectedSagaId;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: DesignExplorerSectionTab.values.length,
      vsync: this,
    )..addListener(_onTabChanged);
    _searchController = TextEditingController();
  }

  @override
  void dispose() {
    _tabController
      ..removeListener(_onTabChanged)
      ..dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onTabChanged() {
    if (!mounted) return;
    setState(() {});
  }

  bool _matchesQuery(Iterable<String> haystacks) {
    final needle = _searchQuery.trim().toLowerCase();
    if (needle.isEmpty) return true;
    for (final text in haystacks) {
      if (text.toLowerCase().contains(needle)) return true;
    }
    return false;
  }

  List<ImportedContractEntry> get _modelsAndComponents {
    final seen = <String>{};
    final combined = <ImportedContractEntry>[];
    for (final entry in <ImportedContractEntry>[
      ...widget.designSpec.models,
      ...widget.designSpec.components,
    ]) {
      if (seen.add(entry.entryId) &&
          _matchesQuery(<String>[
            entry.name,
            entry.technicalName,
            entry.title,
            entry.dslType,
            entry.groupName,
            entry.description,
          ])) {
        combined.add(entry);
      }
    }
    return combined;
  }

  List<ImportedContractEntry> get _dtosAndMessages {
    final seen = <String>{};
    final combined = <ImportedContractEntry>[];
    for (final entry in <ImportedContractEntry>[
      ...widget.designSpec.dtos,
      ...widget.designSpec.messages,
    ]) {
      if (seen.add(entry.entryId) &&
          _matchesQuery(<String>[
            entry.name,
            entry.technicalName,
            entry.title,
            entry.dslType,
            entry.groupName,
            entry.description,
          ])) {
        combined.add(entry);
      }
    }
    return combined;
  }

  List<ImportedValueObjectSpec> get _filteredValueObjects => widget
      .designSpec
      .valueObjects
      .where(
        (vo) => _matchesQuery(<String>[
          vo.name,
          vo.technicalName,
          vo.scope,
          vo.kind,
          vo.primitiveType ?? '',
          vo.description,
        ]),
      )
      .toList(growable: false);

  List<ImportedUseCaseSpec> get _filteredUseCases => widget.designSpec.useCases
      .where(
        (uc) => _matchesQuery(<String>[
          uc.code,
          uc.name,
          uc.title,
          uc.cqrsType,
          uc.boundedContext,
          uc.targetAggregate,
          uc.businessGoal,
        ]),
      )
      .toList(growable: false);

  List<ImportedSagaSpec> get _filteredSagas => widget.designSpec.sagas
      .where(
        (s) => _matchesQuery(<String>[
          s.code,
          s.name,
          s.title,
          s.coordinationMode,
          s.boundedContext,
          s.triggerEvent,
        ]),
      )
      .toList(growable: false);

  List<ImportedSystemSpec> get _filteredSystems => widget.designSpec.systems
      .where(
        (s) => _matchesQuery(<String>[
          s.name,
          s.serviceCode,
          s.kind,
          s.vendor,
          s.description,
        ]),
      )
      .toList(growable: false);

  List<ImportedEnvironmentSpec> get _filteredEnvironments => widget
      .designSpec
      .environments
      .where(
        (e) => _matchesQuery(<String>[
          e.name,
          e.environmentCode,
          e.status,
          e.description,
        ]),
      )
      .toList(growable: false);

  Future<void> _copyTextToClipboard(String text, String label) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text('$label copié dans le presse-papiers.'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  int _countForTab(DesignExplorerSectionTab tab) => switch (tab) {
    DesignExplorerSectionTab.models => <String>{
      for (final e in widget.designSpec.models) e.entryId,
      for (final e in widget.designSpec.components) e.entryId,
    }.length,
    DesignExplorerSectionTab.contracts => <String>{
      for (final e in widget.designSpec.dtos) e.entryId,
      for (final e in widget.designSpec.messages) e.entryId,
    }.length,
    DesignExplorerSectionTab.valueObjects =>
      widget.designSpec.valueObjects.length,
    DesignExplorerSectionTab.useCases => widget.designSpec.useCases.length,
    DesignExplorerSectionTab.sagas => widget.designSpec.sagas.length,
    DesignExplorerSectionTab.systems =>
      widget.designSpec.systems.length + widget.designSpec.environments.length,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildReadOnlyBannerAndSearchBar(theme, colors),
        Material(
          color: colors.surfaceContainerLow,
          child: TabBar(
            controller: _tabController,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: <Widget>[
              for (final tab in DesignExplorerSectionTab.values)
                Tab(
                  key: ValueKey('design-explorer-tab-${tab.keySuffix}'),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(tab.icon, size: 16),
                      const SizedBox(width: 6),
                      Text('${tab.label} (${_countForTab(tab)})'),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child:
              switch (DesignExplorerSectionTab.values[_tabController.index]) {
                DesignExplorerSectionTab.models => _buildModelsAndDomainTab(
                  theme,
                  colors,
                ),
                DesignExplorerSectionTab.contracts =>
                  _buildContractsAndMessagesTab(theme, colors),
                DesignExplorerSectionTab.valueObjects => _buildValueObjectsTab(
                  theme,
                  colors,
                ),
                DesignExplorerSectionTab.useCases => _buildUseCasesTab(
                  theme,
                  colors,
                ),
                DesignExplorerSectionTab.sagas => _buildSagasTab(theme, colors),
                DesignExplorerSectionTab.systems =>
                  _buildSystemsAndEnvironmentsTab(theme, colors),
              },
        ),
      ],
    );
  }

  Widget _buildReadOnlyBannerAndSearchBar(ThemeData theme, ColorScheme colors) {
    final isDark = colors.brightness == Brightness.dark;
    final bannerFg = isDark ? Colors.indigo.shade200 : Colors.indigo.shade900;
    final bannerBg = Colors.indigo.withValues(alpha: isDark ? 0.22 : 0.09);
    final bannerBorder = Colors.indigo.withValues(alpha: isDark ? 0.48 : 0.30);

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      color: colors.surfaceContainerLow,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 720;
          final banner = Container(
            key: const ValueKey('design-explorer-readonly-banner'),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: bannerBg,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: bannerBorder),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.lock_outline_rounded, size: 16, color: bannerFg),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'Spécification Design en lecture seule — source de vérité : SuperSpecForge',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: bannerFg,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          );

          final searchBox = SizedBox(
            width: compact ? double.infinity : 300,
            child: TextField(
              key: const ValueKey('design-explorer-search-field'),
              controller: _searchController,
              onChanged: (val) => setState(() => _searchQuery = val),
              decoration: InputDecoration(
                isDense: true,
                hintText: 'Filtrer les artefacts Design…',
                prefixIcon: const Icon(Icons.search_rounded, size: 18),
                suffixIcon: _searchQuery.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Effacer la recherche',
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                        icon: const Icon(Icons.clear_rounded, size: 16),
                      ),
                border: const OutlineInputBorder(),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
              ),
            ),
          );

          if (compact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [banner, const SizedBox(height: 8), searchBox],
            );
          }
          return Row(
            children: [
              Expanded(
                child: Align(alignment: Alignment.centerLeft, child: banner),
              ),
              const SizedBox(width: 12),
              searchBox,
            ],
          );
        },
      ),
    );
  }

  Widget _buildResponsiveMasterDetail({
    required Widget masterPane,
    required Widget detailPane,
  }) => LayoutBuilder(
    builder: (context, constraints) {
      if (constraints.maxWidth < 740) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: math.min(185, constraints.maxHeight * 0.36),
              child: masterPane,
            ),
            const Divider(height: 1),
            Expanded(child: detailPane),
          ],
        );
      }
      final masterWidth = math.min(
        320.0,
        math.max(230.0, constraints.maxWidth * 0.30),
      );
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(width: masterWidth, child: masterPane),
          const VerticalDivider(width: 1),
          Expanded(child: detailPane),
        ],
      );
    },
  );

  // ===========================================================================
  // 1. Modèles & Couche Domain (7 onglets hexagonaux)
  // ===========================================================================

  Widget _buildModelsAndDomainTab(ThemeData theme, ColorScheme colors) {
    final items = _modelsAndComponents;
    if (items.isEmpty) {
      return _buildSectionEmptyState(
        theme,
        colors,
        'Aucun modèle ni sous-composant ne correspond aux critères.',
      );
    }
    final selected =
        items.where((e) => e.entryId == _selectedModelEntryId).firstOrNull ??
        items.first;

    final master = ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 6),
      itemBuilder: (context, index) {
        final item = items[index];
        final isSelected = item.entryId == selected.entryId;
        return _SelectableMasterCard(
          key: ValueKey('design-model-item-${item.entryId}'),
          isSelected: isSelected,
          title: item.effectiveLabel,
          subtitle: item.technicalName,
          badges: <Widget>[
            _Pill(
              label: item.dslType,
              backgroundColor: item.isPersistentModel
                  ? colors.primaryContainer
                  : colors.secondaryContainer,
              foregroundColor: item.isPersistentModel
                  ? colors.onPrimaryContainer
                  : colors.onSecondaryContainer,
              monospace: true,
            ),
            _Pill(
              label: 'v${item.version}',
              backgroundColor: colors.surfaceContainerHighest,
              foregroundColor: colors.onSurfaceVariant,
              monospace: true,
            ),
          ],
          onTap: () => setState(() => _selectedModelEntryId = item.entryId),
        );
      },
    );

    final detail = ListView(
      padding: const EdgeInsets.all(20),
      children: [
        _buildContractHeaderCard(
          theme: theme,
          colors: colors,
          entry: selected,
          trailingAction:
              (selected.isPersistentModel &&
                  widget.onOpenCollectionForModel != null)
              ? FilledButton.tonalIcon(
                  key: ValueKey('design-open-collection-${selected.entryId}'),
                  onPressed: () => widget.onOpenCollectionForModel!(selected),
                  icon: const Icon(Icons.storage_rounded, size: 16),
                  label: const Text('Ouvrir la collection'),
                )
              : null,
        ),
        const SizedBox(height: 16),
        _buildAttributesAndRelationsCard(theme, colors, selected),
        const SizedBox(height: 16),
        _buildHexagonalDomainLayerCard(theme, colors, selected),
        const SizedBox(height: 16),
        _buildCodeBlockCard(
          theme: theme,
          colors: colors,
          title: 'JSON Schema Draft 2020-12 — ${selected.technicalName}',
          content: _formatJsonMap(selected.jsonSchema),
          copyButtonKey: ValueKey('copy-model-schema-${selected.entryId}'),
          copyLabel: 'JSON Schema de ${selected.technicalName}',
        ),
      ],
    );

    return _buildResponsiveMasterDetail(masterPane: master, detailPane: detail);
  }

  Widget _buildContractHeaderCard({
    required ThemeData theme,
    required ColorScheme colors,
    required ImportedContractEntry entry,
    Widget? trailingAction,
  }) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: colors.outlineVariant),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  entry.effectiveLabel,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                _Pill(
                  label: entry.technicalName,
                  backgroundColor: colors.surfaceContainerHighest,
                  foregroundColor: colors.onSurface,
                  monospace: true,
                ),
                _Pill(
                  label: entry.dslType,
                  backgroundColor: colors.primaryContainer,
                  foregroundColor: colors.onPrimaryContainer,
                  monospace: true,
                ),
                _Pill(
                  label: 'v${entry.version}',
                  backgroundColor: colors.secondaryContainer,
                  foregroundColor: colors.onSecondaryContainer,
                  monospace: true,
                ),
                if (entry.isPersistentModel && entry.isAggregateRoot)
                  _Pill(
                    label: 'Aggregate Root',
                    backgroundColor: colors.tertiaryContainer,
                    foregroundColor: colors.onTertiaryContainer,
                  ),
              ],
            ),
            ?trailingAction,
          ],
        ),
        if (entry.description.trim().isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            entry.description.trim(),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ],
    ),
  );

  Widget _buildAttributesAndRelationsCard(
    ThemeData theme,
    ColorScheme colors,
    ImportedContractEntry entry,
  ) {
    final attrs = entry.attributes;
    final rels = entry.relations;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Attributs (${attrs.length}) & Relations (${rels.length})',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          if (attrs.isEmpty)
            Text(
              'Aucun attribut explicite déclaré dans objectSpecJson.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            )
          else
            for (final attr in attrs) ...[
              _buildAttributeRow(theme, colors, attr, depth: 0),
              const SizedBox(height: 6),
            ],
          if (rels.isNotEmpty) ...[
            const Divider(height: 20),
            Text(
              'Relations inter-objets',
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            for (final rel in rels) ...[
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: colors.outlineVariant),
                ),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Icon(Icons.link_rounded, size: 16),
                    Text(
                      _pickStr(rel, const <String>['name', 'id']),
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    _Pill(
                      label: _pickStr(rel, const <String>[
                        'cardinality',
                        'type',
                      ]).ifEmpty('1:N'),
                      backgroundColor: colors.secondaryContainer,
                      foregroundColor: colors.onSecondaryContainer,
                      monospace: true,
                    ),
                    Text(
                      '→ ${_pickStr(rel, const <String>['targetObjectId', 'target', 'referenceObjectId']).ifEmpty('Cible')}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontFamily: 'monospace',
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildAttributeRow(
    ThemeData theme,
    ColorScheme colors,
    Map<String, Object?> attr, {
    required int depth,
  }) {
    final name = _pickStr(attr, const <String>['name', 'id']).ifEmpty('field');
    final rawType = _pickStr(attr, const <String>['type']).ifEmpty('string');
    final isArray = attr['isArray'] == true;
    final required = attr['required'] == true;
    final nullable = attr['nullable'] == true;
    final unique = attr['unique'] == true;
    final voRef = _pickStr(attr, const <String>['valueObjectId']);
    final objRef = _pickStr(attr, const <String>['referenceObjectId']);
    final desc = _pickStr(attr, const <String>['description']);
    final constraints = _pickStr(attr, const <String>['constraints']);
    final children = attr['children'] is List
        ? <Map<String, Object?>>[
            for (final c in attr['children'] as List)
              if (c is Map)
                <String, Object?>{
                  for (final e in c.entries) '${e.key}': e.value,
                },
          ]
        : const <Map<String, Object?>>[];

    return Padding(
      padding: EdgeInsets.only(left: depth * 16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      name,
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    _Pill(
                      label:
                          '$rawType${isArray ? '[]' : ''}${nullable ? '?' : ''}',
                      backgroundColor: colors.primaryContainer,
                      foregroundColor: colors.onPrimaryContainer,
                      monospace: true,
                    ),
                    if (required)
                      _Pill(
                        label: 'requis',
                        backgroundColor: colors.tertiaryContainer,
                        foregroundColor: colors.onTertiaryContainer,
                      ),
                    if (unique)
                      _Pill(
                        label: 'unique',
                        backgroundColor: colors.secondaryContainer,
                        foregroundColor: colors.onSecondaryContainer,
                      ),
                    if (voRef.isNotEmpty)
                      _Pill(
                        label: 'VO: $voRef',
                        backgroundColor: colors.tertiaryContainer,
                        foregroundColor: colors.onTertiaryContainer,
                        monospace: true,
                      ),
                    if (objRef.isNotEmpty)
                      _Pill(
                        label: 'Ref: $objRef',
                        backgroundColor: colors.secondaryContainer,
                        foregroundColor: colors.onSecondaryContainer,
                        monospace: true,
                      ),
                  ],
                ),
                if (desc.isNotEmpty || constraints.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    [
                      if (desc.isNotEmpty) desc,
                      if (constraints.isNotEmpty) '[$constraints]',
                    ].join(' · '),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          for (final child in children) ...[
            const SizedBox(height: 4),
            _buildAttributeRow(theme, colors, child, depth: depth + 1),
          ],
        ],
      ),
    );
  }

  Widget _buildHexagonalDomainLayerCard(
    ThemeData theme,
    ColorScheme colors,
    ImportedContractEntry entry,
  ) {
    int countForLayer(HexagonalDomainLayerSection tab) => switch (tab) {
      HexagonalDomainLayerSection.invariants => entry.invariants.length,
      HexagonalDomainLayerSection.stateChanging =>
        entry.stateChangingMethods.length,
      HexagonalDomainLayerSection.query => entry.queryMethods.length,
      HexagonalDomainLayerSection.policyServices => entry.policyServices.length,
      HexagonalDomainLayerSection.factory => entry.factories.length,
      HexagonalDomainLayerSection.domainEvents => entry.domainEvents.length,
      HexagonalDomainLayerSection.persistencePolicy =>
        entry.persistencePolicy.isEmpty
            ? 0
            : (entry.repositoryPortMethods.isNotEmpty
                  ? entry.repositoryPortMethods.length
                  : 1),
    };

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.hexagon_outlined, size: 18, color: colors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Couche Domain Hexagonale (7 onglets)',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final tab in HexagonalDomainLayerSection.values)
                ChoiceChip(
                  key: ValueKey('domain-layer-tab-${tab.keySuffix}'),
                  label: Text('${tab.label} (${countForLayer(tab)})'),
                  selected: _activeDomainLayerTab == tab,
                  onSelected: (_) =>
                      setState(() => _activeDomainLayerTab = tab),
                ),
            ],
          ),
          const SizedBox(height: 12),
          switch (_activeDomainLayerTab) {
            HexagonalDomainLayerSection.invariants => _buildDomainBehaviorList(
              theme: theme,
              colors: colors,
              items: entry.invariants,
              emptyLabel: 'Aucun invariant métier déclaré sur ce modèle.',
            ),
            HexagonalDomainLayerSection.stateChanging =>
              _buildDomainBehaviorList(
                theme: theme,
                colors: colors,
                items: entry.stateChangingMethods,
                emptyLabel:
                    'Aucune commande State changing déclarée sur ce modèle.',
              ),
            HexagonalDomainLayerSection.query => _buildDomainBehaviorList(
              theme: theme,
              colors: colors,
              items: entry.queryMethods,
              emptyLabel: 'Aucune méthode Query pure déclarée sur ce modèle.',
            ),
            HexagonalDomainLayerSection.policyServices =>
              _buildDomainBehaviorList(
                theme: theme,
                colors: colors,
                items: entry.policyServices,
                emptyLabel: 'Aucun Policy Service déclaré sur ce modèle.',
              ),
            HexagonalDomainLayerSection.factory => _buildDomainBehaviorList(
              theme: theme,
              colors: colors,
              items: entry.factories,
              emptyLabel: 'Aucune Factory déclarée sur ce modèle.',
            ),
            HexagonalDomainLayerSection.domainEvents =>
              _buildDomainBehaviorList(
                theme: theme,
                colors: colors,
                items: entry.domainEvents,
                emptyLabel: 'Aucun Domain event déclaré sur ce modèle.',
              ),
            HexagonalDomainLayerSection.persistencePolicy =>
              _buildPersistencePolicyPane(theme, colors, entry),
          },
        ],
      ),
    );
  }

  Widget _buildDomainBehaviorList({
    required ThemeData theme,
    required ColorScheme colors,
    required List<Map<String, Object?>> items,
    required String emptyLabel,
  }) {
    if (items.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: colors.outlineVariant),
        ),
        child: Text(
          emptyLabel,
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          Builder(
            builder: (context) {
              final item = items[i];
              final title = _pickStr(item, const <String>[
                'title',
                'titleFr',
                'name',
                'eventName',
                'code',
                'id',
              ]).ifEmpty('Élément ${i + 1}');
              final codeOrName = _pickStr(item, const <String>[
                'code',
                'name',
                'eventName',
                'methodSignature',
              ]);
              final description = _pickStr(item, const <String>[
                'description',
                'expression',
                'formula',
                'stateChangeRule',
                'trigger',
              ]);
              final methods = <String>[
                ..._extractStringList(
                  item['associatedMethods'] ?? item['methods'],
                ),
                if (_pickStr(item, const <String>[
                  'methodSignature',
                ]).isNotEmpty)
                  _pickStr(item, const <String>['methodSignature']),
              ];
              final rules = <String>[
                ..._extractStringList(item['rules']),
                ..._extractStringList(item['preconditions']),
                ..._extractStringList(item['mutations']),
              ];
              final events = _extractStringList(item['emittedEvents']);
              final payloadFields = _extractStringList(
                item['payloadAttributes'] ?? item['payloadFields'],
              );

              return Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: colors.outlineVariant),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          title,
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (codeOrName.isNotEmpty && codeOrName != title)
                          _Pill(
                            label: codeOrName,
                            backgroundColor: colors.surfaceContainerHighest,
                            foregroundColor: colors.onSurfaceVariant,
                            monospace: true,
                          ),
                      ],
                    ),
                    if (description.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        description,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                    if (methods.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          for (final m in methods.toSet())
                            _Pill(
                              label: m,
                              backgroundColor: colors.primaryContainer,
                              foregroundColor: colors.onPrimaryContainer,
                              monospace: true,
                            ),
                        ],
                      ),
                    ],
                    if (rules.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      for (final rule in rules)
                        Text('• $rule', style: theme.textTheme.bodySmall),
                    ],
                    if (events.isNotEmpty || payloadFields.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          for (final ev in events)
                            _Pill(
                              label: 'Event: $ev',
                              backgroundColor: colors.tertiaryContainer,
                              foregroundColor: colors.onTertiaryContainer,
                              monospace: true,
                            ),
                          for (final pf in payloadFields)
                            _Pill(
                              label: pf,
                              backgroundColor: colors.secondaryContainer,
                              foregroundColor: colors.onSecondaryContainer,
                              monospace: true,
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _buildPersistencePolicyPane(
    ThemeData theme,
    ColorScheme colors,
    ImportedContractEntry entry,
  ) {
    final policy = entry.persistencePolicy;
    final portMethods = entry.repositoryPortMethods;
    if (policy.isEmpty && portMethods.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: colors.outlineVariant),
        ),
        child: Text(
          'Aucune politique de persistance spécifique déclarée sur ce modèle.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      );
    }

    final repoPort = _pickStr(policy, const <String>['repositoryPortName']);
    final concurrency = _pickStr(policy, const <String>['concurrencyStrategy']);
    final deletion = _pickStr(policy, const <String>['deletionStrategy']);
    final boundary = _pickStr(policy, const <String>['transactionalBoundary']);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              if (repoPort.isNotEmpty)
                _Pill(
                  label: 'Port: $repoPort',
                  backgroundColor: colors.primaryContainer,
                  foregroundColor: colors.onPrimaryContainer,
                  monospace: true,
                ),
              if (concurrency.isNotEmpty)
                _Pill(
                  label: 'Concurrence: $concurrency',
                  backgroundColor: colors.secondaryContainer,
                  foregroundColor: colors.onSecondaryContainer,
                  monospace: true,
                ),
              if (deletion.isNotEmpty)
                _Pill(
                  label: 'Suppression: $deletion',
                  backgroundColor: colors.tertiaryContainer,
                  foregroundColor: colors.onTertiaryContainer,
                  monospace: true,
                ),
            ],
          ),
          if (boundary.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Frontière transactionnelle : $boundary',
              style: theme.textTheme.bodySmall,
            ),
          ],
          if (portMethods.isNotEmpty) ...[
            const SizedBox(height: 10),
            _buildDomainBehaviorList(
              theme: theme,
              colors: colors,
              items: portMethods,
              emptyLabel: '',
            ),
          ],
        ],
      ),
    );
  }

  // ===========================================================================
  // 2. Contrats DTO & Messages + dslSource
  // ===========================================================================

  Widget _buildContractsAndMessagesTab(ThemeData theme, ColorScheme colors) {
    final items = _dtosAndMessages;
    final dslSource = widget.designSpec.dslSource;

    if (items.isEmpty && dslSource.trim().isEmpty) {
      return _buildSectionEmptyState(
        theme,
        colors,
        'Aucun contrat DTO, message d’événement ni source DSL disponible.',
      );
    }

    final selected = (_showDslSourceInContracts || items.isEmpty)
        ? null
        : (items
                  .where((e) => e.entryId == _selectedContractEntryId)
                  .firstOrNull ??
              items.first);

    final master = ListView(
      padding: const EdgeInsets.all(12),
      children: [
        if (dslSource.trim().isNotEmpty) ...[
          _SelectableMasterCard(
            key: const ValueKey('design-contracts-dsl-source-btn'),
            isSelected: selected == null,
            title: 'Source YAML du catalogue DSL',
            subtitle: 'dslSource (${dslSource.split('\n').length} lignes)',
            badges: <Widget>[
              _Pill(
                label: 'YAML DSL',
                backgroundColor: colors.tertiaryContainer,
                foregroundColor: colors.onTertiaryContainer,
                monospace: true,
              ),
            ],
            onTap: () => setState(() => _showDslSourceInContracts = true),
          ),
          const SizedBox(height: 8),
        ],
        for (final item in items) ...[
          _SelectableMasterCard(
            key: ValueKey('design-contract-item-${item.entryId}'),
            isSelected: selected?.entryId == item.entryId,
            title: item.effectiveLabel,
            subtitle: item.technicalName,
            badges: <Widget>[
              _Pill(
                label: item.dslType,
                backgroundColor: item.groupName == 'message'
                    ? colors.tertiaryContainer
                    : colors.secondaryContainer,
                foregroundColor: item.groupName == 'message'
                    ? colors.onTertiaryContainer
                    : colors.onSecondaryContainer,
                monospace: true,
              ),
              _Pill(
                label: 'v${item.version}',
                backgroundColor: colors.surfaceContainerHighest,
                foregroundColor: colors.onSurfaceVariant,
                monospace: true,
              ),
            ],
            onTap: () => setState(() {
              _showDslSourceInContracts = false;
              _selectedContractEntryId = item.entryId;
            }),
          ),
          const SizedBox(height: 6),
        ],
      ],
    );

    final detail = ListView(
      padding: const EdgeInsets.all(20),
      children: [
        if (selected != null) ...[
          _buildContractHeaderCard(
            theme: theme,
            colors: colors,
            entry: selected,
          ),
          const SizedBox(height: 16),
          _buildAttributesAndRelationsCard(theme, colors, selected),
          const SizedBox(height: 16),
          _buildCodeBlockCard(
            theme: theme,
            colors: colors,
            title: 'JSON Schema Draft 2020-12 — ${selected.technicalName}',
            content: _formatJsonMap(selected.jsonSchema),
            copyButtonKey: ValueKey('copy-contract-schema-${selected.entryId}'),
            copyLabel: 'JSON Schema de ${selected.technicalName}',
          ),
          if (dslSource.trim().isNotEmpty) ...[
            const SizedBox(height: 16),
            _buildCodeBlockCard(
              theme: theme,
              colors: colors,
              title: 'Source YAML du catalogue DSL (dslSource)',
              content: dslSource,
              copyButtonKey: const ValueKey('copy-dsl-source-btn'),
              copyLabel: 'Source YAML DSL',
            ),
          ],
        ] else
          _buildCodeBlockCard(
            theme: theme,
            colors: colors,
            title: 'Source YAML du catalogue DSL (dslSource)',
            content: dslSource,
            copyButtonKey: const ValueKey('copy-dsl-source-btn'),
            copyLabel: 'Source YAML DSL',
          ),
      ],
    );

    return _buildResponsiveMasterDetail(masterPane: master, detailPane: detail);
  }

  // ===========================================================================
  // 3. Value Objects
  // ===========================================================================

  Widget _buildValueObjectsTab(ThemeData theme, ColorScheme colors) {
    final items = _filteredValueObjects;
    if (items.isEmpty) {
      return _buildSectionEmptyState(
        theme,
        colors,
        'Aucun Value Object ne correspond aux critères.',
      );
    }
    final selected =
        items.where((v) => v.id == _selectedValueObjectId).firstOrNull ??
        items.first;

    final master = ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 6),
      itemBuilder: (context, index) {
        final vo = items[index];
        return _SelectableMasterCard(
          key: ValueKey('design-vo-item-${vo.id}'),
          isSelected: vo.id == selected.id,
          title: vo.name,
          subtitle: vo.technicalName,
          badges: <Widget>[
            _Pill(
              label: vo.isShared ? 'Shared Kernel' : 'Domaine',
              backgroundColor: vo.isShared
                  ? colors.tertiaryContainer
                  : colors.primaryContainer,
              foregroundColor: vo.isShared
                  ? colors.onTertiaryContainer
                  : colors.onPrimaryContainer,
            ),
            _Pill(
              label: vo.kind,
              backgroundColor: colors.secondaryContainer,
              foregroundColor: colors.onSecondaryContainer,
              monospace: true,
            ),
          ],
          onTap: () => setState(() => _selectedValueObjectId = vo.id),
        );
      },
    );

    final rawConstraints = _pickStr(selected.specJson, const <String>[
      'constraints',
    ]);
    final normalizationRules = _extractStringList(
      selected.specJson['normalizationRules'],
    );
    final crossFieldRules = _extractStringList(
      selected.specJson['crossFieldRules'],
    );
    final enumValues = _extractStringList(selected.specJson['enumValues']);
    final schemaConstraints = selected.specJson['schemaConstraints'] is Map
        ? <String, Object?>{
            for (final e
                in (selected.specJson['schemaConstraints'] as Map).entries)
              if (e.value != null) '${e.key}': e.value,
          }
        : const <String, Object?>{};

    final detail = ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    selected.name,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  _Pill(
                    label: selected.technicalName,
                    backgroundColor: colors.surfaceContainerHighest,
                    foregroundColor: colors.onSurface,
                    monospace: true,
                  ),
                  _Pill(
                    label: selected.isShared ? 'Shared Kernel' : 'Domaine',
                    backgroundColor: selected.isShared
                        ? colors.tertiaryContainer
                        : colors.primaryContainer,
                    foregroundColor: selected.isShared
                        ? colors.onTertiaryContainer
                        : colors.onPrimaryContainer,
                  ),
                  _Pill(
                    label: selected.kind,
                    backgroundColor: colors.secondaryContainer,
                    foregroundColor: colors.onSecondaryContainer,
                    monospace: true,
                  ),
                  if (selected.primitiveType != null)
                    _Pill(
                      label: selected.primitiveType!,
                      backgroundColor: colors.surfaceContainerHighest,
                      foregroundColor: colors.onSurfaceVariant,
                      monospace: true,
                    ),
                  _Pill(
                    label: 'v${selected.version}',
                    backgroundColor: colors.surfaceContainerHighest,
                    foregroundColor: colors.onSurfaceVariant,
                    monospace: true,
                  ),
                ],
              ),
              if (selected.description.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  selected.description.trim(),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Contraintes, règles & structure',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              if (rawConstraints.isEmpty &&
                  normalizationRules.isEmpty &&
                  crossFieldRules.isEmpty &&
                  enumValues.isEmpty &&
                  schemaConstraints.isEmpty &&
                  selected.fields.isEmpty)
                Text(
                  'Aucune contrainte complémentaire hors JSON Schema.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              if (rawConstraints.isNotEmpty)
                Text(
                  '• Contrainte : $rawConstraints',
                  style: theme.textTheme.bodySmall,
                ),
              if (enumValues.isNotEmpty) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final v in enumValues)
                      _Pill(
                        label: v,
                        backgroundColor: colors.secondaryContainer,
                        foregroundColor: colors.onSecondaryContainer,
                        monospace: true,
                      ),
                  ],
                ),
              ],
              if (schemaConstraints.isNotEmpty) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final entry in schemaConstraints.entries)
                      _Pill(
                        label: '${entry.key}: ${entry.value}',
                        backgroundColor: colors.surfaceContainerHighest,
                        foregroundColor: colors.onSurface,
                        monospace: true,
                      ),
                  ],
                ),
              ],
              for (final norm in normalizationRules)
                Text(
                  '• Normalisation : $norm',
                  style: theme.textTheme.bodySmall,
                ),
              for (final cross in crossFieldRules)
                Text(
                  '• Règle inter-champs : $cross',
                  style: theme.textTheme.bodySmall,
                ),
              if (selected.fields.isNotEmpty) ...[
                const SizedBox(height: 10),
                for (final field in selected.fields) ...[
                  _buildAttributeRow(theme, colors, field, depth: 0),
                  const SizedBox(height: 6),
                ],
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Exemples valides & contre-exemples (${selected.examples.length})',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              if (selected.examples.isEmpty)
                Text(
                  'Aucun exemple renseigné pour ce Value Object.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                )
              else
                for (final ex in selected.examples) ...[
                  Builder(
                    builder: (context) {
                      final isValid =
                          ex['isValid'] != false && ex['valid'] != false;
                      final value = _pickStr(ex, const <String>['value']);
                      final reason = _pickStr(ex, const <String>[
                        'reason',
                        'expectedError',
                      ]);
                      final fg = isValid ? Colors.teal : colors.error;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: colors.surface,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: colors.outlineVariant),
                        ),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Icon(
                              isValid
                                  ? Icons.check_circle_outline_rounded
                                  : Icons.cancel_outlined,
                              size: 16,
                              color: fg,
                            ),
                            _Pill(
                              label: isValid ? 'Valide' : 'Invalide',
                              backgroundColor: fg.withValues(alpha: 0.14),
                              foregroundColor: fg,
                            ),
                            SelectableText(
                              value,
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontFamily: 'monospace',
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (reason.isNotEmpty)
                              Text(
                                '— $reason',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        _buildCodeBlockCard(
          theme: theme,
          colors: colors,
          title: 'JSON Schema Draft 2020-12 — ${selected.technicalName}',
          content: _formatJsonMap(selected.jsonSchema),
          copyButtonKey: ValueKey('copy-vo-schema-${selected.id}'),
          copyLabel: 'JSON Schema de ${selected.technicalName}',
        ),
      ],
    );

    return _buildResponsiveMasterDetail(masterPane: master, detailPane: detail);
  }

  // ===========================================================================
  // 4. Use Cases CQRS
  // ===========================================================================

  Widget _buildUseCasesTab(ThemeData theme, ColorScheme colors) {
    final items = _filteredUseCases;
    if (items.isEmpty) {
      return _buildSectionEmptyState(
        theme,
        colors,
        'Aucun Use Case CQRS ne correspond aux critères.',
      );
    }
    final selected =
        items.where((u) => u.id == _selectedUseCaseId).firstOrNull ??
        items.first;

    final master = ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 6),
      itemBuilder: (context, index) {
        final uc = items[index];
        return _SelectableMasterCard(
          key: ValueKey('design-uc-item-${uc.id}'),
          isSelected: uc.id == selected.id,
          title: '${uc.code} — ${uc.effectiveTitle}',
          subtitle: uc.name,
          badges: <Widget>[
            _Pill(
              label: uc.isCommand ? 'COMMAND' : 'QUERY',
              backgroundColor: uc.isCommand
                  ? colors.primaryContainer
                  : colors.tertiaryContainer,
              foregroundColor: uc.isCommand
                  ? colors.onPrimaryContainer
                  : colors.onTertiaryContainer,
              monospace: true,
            ),
            _Pill(
              label: 'v${uc.version}',
              backgroundColor: colors.surfaceContainerHighest,
              foregroundColor: colors.onSurfaceVariant,
              monospace: true,
            ),
          ],
          onTap: () => setState(() => _selectedUseCaseId = uc.id),
        );
      },
    );

    final detail = ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _Pill(
                        label: selected.isCommand ? 'COMMAND' : 'QUERY',
                        backgroundColor: selected.isCommand
                            ? colors.primaryContainer
                            : colors.tertiaryContainer,
                        foregroundColor: selected.isCommand
                            ? colors.onPrimaryContainer
                            : colors.onTertiaryContainer,
                        monospace: true,
                      ),
                      Text(
                        '${selected.code} — ${selected.effectiveTitle}',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      _Pill(
                        label: selected.name,
                        backgroundColor: colors.surfaceContainerHighest,
                        foregroundColor: colors.onSurface,
                        monospace: true,
                      ),
                      _Pill(
                        label: 'v${selected.version}',
                        backgroundColor: colors.secondaryContainer,
                        foregroundColor: colors.onSecondaryContainer,
                        monospace: true,
                      ),
                    ],
                  ),
                  if (widget.onOpenEndpointForUseCase != null)
                    FilledButton.tonalIcon(
                      key: ValueKey('design-open-endpoint-${selected.id}'),
                      onPressed: () =>
                          widget.onOpenEndpointForUseCase!(selected),
                      icon: const Icon(Icons.api_rounded, size: 16),
                      label: const Text('Ouvrir l’endpoint'),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (selected.boundedContext.isNotEmpty)
                    _Pill(
                      label: 'Bounded Context: ${selected.boundedContext}',
                      backgroundColor: colors.surface,
                      foregroundColor: colors.onSurface,
                    ),
                  if (selected.targetAggregate.isNotEmpty)
                    _Pill(
                      label: 'Agrégat: ${selected.targetAggregate}',
                      backgroundColor: colors.surface,
                      foregroundColor: colors.onSurface,
                      monospace: true,
                    ),
                  if (selected.inboundPort.isNotEmpty)
                    _Pill(
                      label: 'Port entrant: ${selected.inboundPort}',
                      backgroundColor: colors.surface,
                      foregroundColor: colors.onSurface,
                      monospace: true,
                    ),
                ],
              ),
              if (selected.businessGoal.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  selected.businessGoal,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Ports sortants, règles métier & événements émis',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              if (selected.outboundPorts.isNotEmpty) ...[
                Text(
                  'Ports sortants :',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final port in selected.outboundPorts)
                      _Pill(
                        label: port,
                        backgroundColor: colors.secondaryContainer,
                        foregroundColor: colors.onSecondaryContainer,
                        monospace: true,
                      ),
                  ],
                ),
                const SizedBox(height: 10),
              ],
              if (selected.emittedEvents.isNotEmpty) ...[
                Text(
                  'Événements émis :',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final ev in selected.emittedEvents)
                      _Pill(
                        label: ev,
                        backgroundColor: colors.tertiaryContainer,
                        foregroundColor: colors.onTertiaryContainer,
                        monospace: true,
                      ),
                  ],
                ),
                const SizedBox(height: 10),
              ],
              if (selected.businessRules.isNotEmpty) ...[
                Text(
                  'Règles métier :',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                for (final rule in selected.businessRules)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Text('• $rule', style: theme.textTheme.bodySmall),
                  ),
                if (selected.detailedProcess.isNotEmpty ||
                    selected.possibleErrors.isNotEmpty)
                  const SizedBox(height: 10),
              ],
              if (selected.detailedProcess.isNotEmpty) ...[
                Text(
                  'Processus d’orchestration :',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                for (var i = 0; i < selected.detailedProcess.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Text(
                      '${i + 1}. ${selected.detailedProcess[i]}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                if (selected.possibleErrors.isNotEmpty)
                  const SizedBox(height: 10),
              ],
              if (selected.possibleErrors.isNotEmpty) ...[
                Text(
                  'Erreurs métier possibles :',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final err in selected.possibleErrors)
                      _Pill(
                        label: err,
                        backgroundColor: colors.errorContainer,
                        foregroundColor: colors.onErrorContainer,
                        monospace: true,
                      ),
                  ],
                ),
              ],
              if (selected.outboundPorts.isEmpty &&
                  selected.emittedEvents.isEmpty &&
                  selected.businessRules.isEmpty &&
                  selected.detailedProcess.isEmpty &&
                  selected.possibleErrors.isEmpty)
                Text(
                  'Aucun port sortant, événement ou règle métier renseigné.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _buildCodeBlockCard(
          theme: theme,
          colors: colors,
          title: 'inputJsonSchema — ${selected.name}',
          content: _formatJsonMap(selected.inputJsonSchema),
          copyButtonKey: ValueKey('copy-uc-input-schema-${selected.id}'),
          copyLabel: 'inputJsonSchema de ${selected.name}',
        ),
        const SizedBox(height: 16),
        _buildCodeBlockCard(
          theme: theme,
          colors: colors,
          title: 'outputJsonSchema — ${selected.name}',
          content: _formatJsonMap(selected.outputJsonSchema),
          copyButtonKey: ValueKey('copy-uc-output-schema-${selected.id}'),
          copyLabel: 'outputJsonSchema de ${selected.name}',
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Scénarios Given / When / Then (${selected.scenarios.length})',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              if (selected.scenarios.isEmpty)
                Text(
                  'Aucun scénario comportemental renseigné.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                )
              else
                for (var i = 0; i < selected.scenarios.length; i++) ...[
                  if (i > 0) const SizedBox(height: 10),
                  _buildScenarioCard(theme, colors, selected.scenarios[i], i),
                ],
            ],
          ),
        ),
      ],
    );

    return _buildResponsiveMasterDetail(masterPane: master, detailPane: detail);
  }

  Widget _buildScenarioCard(
    ThemeData theme,
    ColorScheme colors,
    Map<String, Object?> scenario,
    int index,
  ) {
    final name = _pickStr(scenario, const <String>[
      'name',
      'title',
    ]).ifEmpty('Scénario ${index + 1}');
    final isNominal = scenario['isNominal'] as bool? ?? true;
    final given = _extractStringList(scenario['given']);
    final when = _extractStringList(scenario['when']);
    final then = _extractStringList(scenario['then']);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _Pill(
                label: isNominal ? 'Nominal' : 'Erreur',
                backgroundColor: isNominal
                    ? Colors.teal.withValues(alpha: 0.14)
                    : colors.errorContainer,
                foregroundColor: isNominal
                    ? Colors.teal
                    : colors.onErrorContainer,
              ),
              Text(
                name,
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          if (given.isNotEmpty) ...[
            const SizedBox(height: 6),
            for (final g in given)
              Text('Given $g', style: theme.textTheme.bodySmall),
          ],
          if (when.isNotEmpty) ...[
            const SizedBox(height: 4),
            for (final w in when)
              Text('When $w', style: theme.textTheme.bodySmall),
          ],
          if (then.isNotEmpty) ...[
            const SizedBox(height: 4),
            for (final t in then)
              Text('Then $t', style: theme.textTheme.bodySmall),
          ],
        ],
      ),
    );
  }

  // ===========================================================================
  // 5. Sagas & Compensations
  // ===========================================================================

  Widget _buildSagasTab(ThemeData theme, ColorScheme colors) {
    final items = _filteredSagas;
    if (items.isEmpty) {
      return _buildSectionEmptyState(
        theme,
        colors,
        'Aucune Saga distribuée ne correspond aux critères.',
      );
    }
    final selected =
        items.where((s) => s.id == _selectedSagaId).firstOrNull ?? items.first;

    String modeLabelOf(ImportedSagaSpec s) =>
        s.coordinationMode.toLowerCase().contains('chore')
        ? 'Chorégraphie'
        : 'Orchestration';

    final master = ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 6),
      itemBuilder: (context, index) {
        final saga = items[index];
        return _SelectableMasterCard(
          key: ValueKey('design-saga-item-${saga.id}'),
          isSelected: saga.id == selected.id,
          title: '${saga.code} — ${saga.title}',
          subtitle: saga.name,
          badges: <Widget>[
            _Pill(
              label: modeLabelOf(saga),
              backgroundColor: colors.primaryContainer,
              foregroundColor: colors.onPrimaryContainer,
            ),
            _Pill(
              label: 'v${saga.version}',
              backgroundColor: colors.surfaceContainerHighest,
              foregroundColor: colors.onSurfaceVariant,
              monospace: true,
            ),
          ],
          onTap: () => setState(() => _selectedSagaId = saga.id),
        );
      },
    );

    final detail = ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _Pill(
                    label: modeLabelOf(selected),
                    backgroundColor: colors.primaryContainer,
                    foregroundColor: colors.onPrimaryContainer,
                  ),
                  Text(
                    '${selected.code} — ${selected.title}',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  _Pill(
                    label: selected.name,
                    backgroundColor: colors.surfaceContainerHighest,
                    foregroundColor: colors.onSurface,
                    monospace: true,
                  ),
                  _Pill(
                    label: 'v${selected.version}',
                    backgroundColor: colors.secondaryContainer,
                    foregroundColor: colors.onSecondaryContainer,
                    monospace: true,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (selected.triggerEvent.isNotEmpty)
                    _Pill(
                      label: 'Déclencheur: ${selected.triggerEvent}',
                      backgroundColor: colors.tertiaryContainer,
                      foregroundColor: colors.onTertiaryContainer,
                      monospace: true,
                    ),
                  if (selected.boundedContext.isNotEmpty)
                    _Pill(
                      label: 'Contextes: ${selected.boundedContext}',
                      backgroundColor: colors.surface,
                      foregroundColor: colors.onSurface,
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Étapes de la Saga (${selected.steps.length})',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              if (selected.steps.isEmpty)
                Text(
                  'Aucune étape structurée déclarée.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                )
              else
                for (var i = 0; i < selected.steps.length; i++) ...[
                  Builder(
                    builder: (context) {
                      final step = selected.steps[i];
                      final stepTitle = _pickStr(step, const <String>[
                        'name',
                        'step',
                        'title',
                        'action',
                      ]).ifEmpty('Étape ${i + 1}');
                      final participant = _pickStr(step, const <String>[
                        'participant',
                        'service',
                        'boundedContext',
                      ]);
                      final desc = _pickStr(step, const <String>[
                        'description',
                        'command',
                        'emittedEvent',
                      ]);
                      return Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: colors.surface,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: colors.outlineVariant),
                        ),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _Pill(
                              label: '#${i + 1}',
                              backgroundColor: colors.primaryContainer,
                              foregroundColor: colors.onPrimaryContainer,
                              monospace: true,
                            ),
                            Text(
                              stepTitle,
                              style: theme.textTheme.labelLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (participant.isNotEmpty)
                              _Pill(
                                label: participant,
                                backgroundColor: colors.secondaryContainer,
                                foregroundColor: colors.onSecondaryContainer,
                              ),
                            if (desc.isNotEmpty)
                              Text(
                                desc,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Matrice des compensations (${selected.compensations.length})',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              if (selected.compensations.isEmpty)
                Text(
                  'Aucune ligne de compensation déclarée.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                )
              else
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    headingRowHeight: 38,
                    dataRowMinHeight: 38,
                    dataRowMaxHeight: 60,
                    columns: const <DataColumn>[
                      DataColumn(label: Text('Étape')),
                      DataColumn(label: Text('Action nominale')),
                      DataColumn(label: Text('Compensation (Rollback)')),
                      DataColumn(label: Text('Déclencheur')),
                      DataColumn(label: Text('Criticité')),
                    ],
                    rows: <DataRow>[
                      for (final row in selected.compensations)
                        DataRow(
                          cells: <DataCell>[
                            DataCell(
                              Text(
                                _pickStr(row, const <String>['step', 'name']),
                              ),
                            ),
                            DataCell(
                              Text(
                                _pickStr(row, const <String>[
                                  'nominalAction',
                                  'action',
                                ]),
                              ),
                            ),
                            DataCell(
                              Text(
                                _pickStr(row, const <String>[
                                  'compensationAction',
                                  'compensation',
                                ]),
                              ),
                            ),
                            DataCell(
                              Text(
                                _pickStr(row, const <String>[
                                  'rollbackTrigger',
                                  'trigger',
                                ]),
                              ),
                            ),
                            DataCell(
                              Text(
                                _pickStr(row, const <String>[
                                  'criticality',
                                ]).ifEmpty('medium'),
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _buildCodeBlockCard(
          theme: theme,
          colors: colors,
          title: 'Diagramme Mermaid — ${selected.name}',
          content: selected.mermaidDiagram.trim().isEmpty
              ? '// Aucun diagramme Mermaid défini.'
              : selected.mermaidDiagram,
          copyButtonKey: ValueKey('copy-saga-mermaid-${selected.id}'),
          copyLabel: 'Diagramme Mermaid de ${selected.name}',
        ),
      ],
    );

    return _buildResponsiveMasterDetail(masterPane: master, detailPane: detail);
  }

  // ===========================================================================
  // 6. Systèmes & Environnements
  // ===========================================================================

  Widget _buildSystemsAndEnvironmentsTab(ThemeData theme, ColorScheme colors) {
    final systems = _filteredSystems;
    final envs = _filteredEnvironments;

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          'Systèmes & Services d’urbanisme (${systems.length})',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 10),
        if (systems.isEmpty)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: colors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Text(
              'Aucun système ou microservice déclaré.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          )
        else
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final sys in systems)
                ConstrainedBox(
                  key: ValueKey('design-system-card-${sys.id}'),
                  constraints: const BoxConstraints(
                    minWidth: 260,
                    maxWidth: 380,
                  ),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: colors.outlineVariant),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Icon(
                              Icons.hub_outlined,
                              size: 18,
                              color: colors.primary,
                            ),
                            Text(
                              sys.name,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            _Pill(
                              label: sys.serviceCode,
                              backgroundColor: colors.surfaceContainerHighest,
                              foregroundColor: colors.onSurface,
                              monospace: true,
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            _Pill(
                              label: sys.kind,
                              backgroundColor: colors.primaryContainer,
                              foregroundColor: colors.onPrimaryContainer,
                              monospace: true,
                            ),
                            _Pill(
                              label: sys.isActive ? 'Actif' : 'Inactif',
                              backgroundColor: sys.isActive
                                  ? Colors.teal.withValues(alpha: 0.15)
                                  : colors.errorContainer,
                              foregroundColor: sys.isActive
                                  ? Colors.teal
                                  : colors.onErrorContainer,
                            ),
                            if (sys.vendor.trim().isNotEmpty)
                              _Pill(
                                label: 'Vendor: ${sys.vendor}',
                                backgroundColor: colors.secondaryContainer,
                                foregroundColor: colors.onSecondaryContainer,
                              ),
                          ],
                        ),
                        if (sys.description.trim().isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(
                            sys.description.trim(),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
            ],
          ),
        const SizedBox(height: 24),
        Text(
          'Environnements logiques (${envs.length})',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 10),
        if (envs.isEmpty)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: colors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Text(
              'Aucun environnement logique déclaré.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          )
        else
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final env in envs)
                Builder(
                  builder: (context) {
                    final cfgCount = widget.designSpec.configurations
                        .where((c) => c.environmentId == env.id)
                        .length;
                    return ConstrainedBox(
                      key: ValueKey('design-env-card-${env.id}'),
                      constraints: const BoxConstraints(
                        minWidth: 260,
                        maxWidth: 380,
                      ),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: colors.outlineVariant),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Icon(
                                  Icons.cloud_outlined,
                                  size: 18,
                                  color: colors.tertiary,
                                ),
                                Text(
                                  env.name,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                _Pill(
                                  label: env.environmentCode,
                                  backgroundColor:
                                      colors.surfaceContainerHighest,
                                  foregroundColor: colors.onSurface,
                                  monospace: true,
                                ),
                                _Pill(
                                  label: env.status,
                                  backgroundColor: colors.secondaryContainer,
                                  foregroundColor: colors.onSecondaryContainer,
                                ),
                                _Pill(
                                  label: '$cfgCount clés',
                                  backgroundColor: colors.tertiaryContainer,
                                  foregroundColor: colors.onTertiaryContainer,
                                ),
                              ],
                            ),
                            if (env.description.trim().isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Text(
                                env.description.trim(),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
      ],
    );
  }

  // ===========================================================================
  // Composants utilitaires partagés
  // ===========================================================================

  Widget _buildCodeBlockCard({
    required ThemeData theme,
    required ColorScheme colors,
    required String title,
    required String content,
    required Key copyButtonKey,
    required String copyLabel,
  }) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: colors.outlineVariant),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 6,
          children: [
            Text(
              title,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            OutlinedButton.icon(
              key: copyButtonKey,
              onPressed: () => _copyTextToClipboard(content, copyLabel),
              icon: const Icon(Icons.copy_rounded, size: 15),
              label: const Text('Copier'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          constraints: const BoxConstraints(maxHeight: 360),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: SingleChildScrollView(
            child: SelectableText(
              content,
              style: theme.textTheme.bodySmall?.copyWith(
                fontFamily: 'monospace',
                height: 1.4,
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _buildSectionEmptyState(
    ThemeData theme,
    ColorScheme colors,
    String message,
  ) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: colors.onSurfaceVariant,
        ),
      ),
    ),
  );
}

extension on String {
  String ifEmpty(String fallback) => trim().isEmpty ? fallback : this;
}

class _SelectableMasterCard extends StatelessWidget {
  const _SelectableMasterCard({
    required this.isSelected,
    required this.title,
    required this.subtitle,
    required this.badges,
    required this.onTap,
    super.key,
  });

  final bool isSelected;
  final String title;
  final String subtitle;
  final List<Widget> badges;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Material(
      color: isSelected
          ? colors.primaryContainer.withValues(alpha: 0.48)
          : colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: isSelected ? colors.primary : colors.outlineVariant,
          width: isSelected ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  fontFamily: 'monospace',
                ),
              ),
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 4, children: badges),
            ],
          ),
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
    this.monospace = false,
  });

  final String label;
  final Color backgroundColor;
  final Color foregroundColor;
  final bool monospace;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(
      color: backgroundColor,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      label,
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        color: foregroundColor,
        fontWeight: FontWeight.w600,
        fontFamily: monospace ? 'monospace' : null,
      ),
    ),
  );
}
