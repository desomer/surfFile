/// Onglet réutilisable « Use Cases & RG » pour les fiches détaillées d'un appel
/// sortant ([OutboundMappingDetailView]) et d'un point d'entrée entrant
/// ([InboundEndpointDetailView]) ([EndpointUseCasesRulesTab]).
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../models/business_rule_spec.dart';
import '../../models/usecase_orchestration_spec.dart';
import '../../services/capability_links_resolver.dart';
import '../../services/endpoint_usecase_links_resolver.dart';
import '../spec_forge_glass.dart';
import 'capability_links_dialog.dart';

/// Mode d'affichage de l'onglet « Use Cases & RG ».
enum _LinksViewMode {
  /// Affiche uniquement les Use Cases et RG liés (persistés ou détectés auto).
  linkedOnly,

  /// Affiche tout le catalogue du domaine / workspace avec cases à cocher pour
  /// éditer les liens persistés.
  catalogEdit,
}

/// Onglet « Use Cases & RG » listant les dépendances associées (liens persistés
/// et détection automatique) et permettant d'associer, épingler, retirer ou
/// ouvrir directement chaque Use Case ou Règle de gestion.
class EndpointUseCasesRulesTab extends StatefulWidget {
  /// Crée l'onglet « Use Cases & RG ».
  const EndpointUseCasesRulesTab({
    required this.summary,
    required this.explicitUseCaseIds,
    required this.explicitBusinessRuleIds,
    required this.onSaveLinks,
    this.keyPrefix = 'endpoint-links',
    this.loadingProjects = false,
    this.onJumpToUseCase,
    this.onJumpToBusinessRule,
    this.sagas,
    this.explicitSagaIds = const <String>[],
    this.onSaveSagaLinks,
    this.onJumpToSaga,
    super.key,
  });

  /// Dépendances résolues (liens manuels + détection automatique + catalogue).
  final EndpointDependenciesSummary summary;

  /// Identifiants de Use Cases explicitement persistés.
  final List<String> explicitUseCaseIds;

  /// Identifiants de règles de gestion explicitement persistées.
  final List<String> explicitBusinessRuleIds;

  /// Persiste la nouvelle sélection de liens explicites.
  final Future<void> Function(
    List<String> linkedUseCaseIds,
    List<String> linkedBusinessRuleIds,
  )
  onSaveLinks;

  /// Préfixe des clés de widget (`outbound-links` ou `inbound-links`).
  final String keyPrefix;

  /// Indique que les projets Spec du workspace sont en cours de chargement.
  final bool loadingProjects;

  /// Callback de navigation directe vers un Use Case Design.
  final ValueChanged<CapabilityUseCaseJumpTarget>? onJumpToUseCase;

  /// Callback de navigation directe vers une règle de gestion (Spec ou Design).
  final ValueChanged<CapabilityBusinessRuleJumpTarget>? onJumpToBusinessRule;

  /// Sagas du domaine associables ; `null` masque le volet « Sagas liées ».
  final List<OrchestrationSagaSpec>? sagas;

  /// Identifiants des Sagas explicitement liées (aucune détection automatique).
  final List<String> explicitSagaIds;

  /// Persiste la nouvelle sélection de Sagas liées.
  final Future<void> Function(List<String> linkedSagaIds)? onSaveSagaLinks;

  /// Callback de navigation directe vers une Saga Design.
  final ValueChanged<OrchestrationSagaSpec>? onJumpToSaga;

  @override
  State<EndpointUseCasesRulesTab> createState() =>
      _EndpointUseCasesRulesTabState();
}

class _EndpointUseCasesRulesTabState extends State<EndpointUseCasesRulesTab> {
  final TextEditingController _searchCtrl = TextEditingController();
  _LinksViewMode _mode = _LinksViewMode.linkedOnly;
  BusinessRulePromotionFilter _promotionFilter =
      BusinessRulePromotionFilter.all;
  bool _saving = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _updateLinks({
    List<String>? useCaseIds,
    List<String>? ruleIds,
  }) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await widget.onSaveLinks(
        useCaseIds ?? widget.explicitUseCaseIds,
        ruleIds ?? widget.explicitBusinessRuleIds,
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _toggleUseCase(String id, bool selected) {
    final next = List<String>.from(widget.explicitUseCaseIds);
    if (selected) {
      if (!next.contains(id)) next.add(id);
    } else {
      next.remove(id);
    }
    return _updateLinks(useCaseIds: next);
  }

  Future<void> _toggleSaga(String id, bool selected) async {
    final save = widget.onSaveSagaLinks;
    if (save == null || _saving) return;
    final next = List<String>.from(widget.explicitSagaIds);
    if (selected) {
      if (!next.contains(id)) next.add(id);
    } else {
      next.remove(id);
    }
    setState(() => _saving = true);
    try {
      await save(next);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _toggleRule(String id, bool selected) {
    final next = List<String>.from(widget.explicitBusinessRuleIds);
    if (selected) {
      if (!next.contains(id)) next.add(id);
    } else {
      next.remove(id);
    }
    return _updateLinks(ruleIds: next);
  }

  Future<void> _pinAllAutoDetected() {
    final nextUc = <String>[...widget.explicitUseCaseIds];
    for (final item in widget.summary.useCases) {
      if (!nextUc.contains(item.useCase.id)) {
        nextUc.add(item.useCase.id);
      }
    }
    final nextRg = <String>[...widget.explicitBusinessRuleIds];
    for (final item in widget.summary.businessRules) {
      if (!nextRg.contains(item.rule.id)) {
        nextRg.add(item.rule.id);
      }
    }
    return _updateLinks(useCaseIds: nextUc, ruleIds: nextRg);
  }

  bool _matchesQuery(String haystack) {
    final q = _searchCtrl.text.trim().toLowerCase();
    if (q.isEmpty) return true;
    return haystack.toLowerCase().contains(q);
  }

  void _jumpToRule(CapabilityBusinessRuleOption option) {
    final cb = widget.onJumpToBusinessRule;
    if (cb == null) return;
    final primaryDesign = option.promotedLocations.firstOrNull;
    cb(
      CapabilityBusinessRuleJumpTarget(
        ruleId: option.rule.id,
        projectId: option.specProjectId,
        featureId: option.specFeatureId,
        designDomainId: primaryDesign?.domainId,
        designEntryId: primaryDesign?.entryId,
      ),
    );
  }

  void _jumpToUseCase(CapabilityUseCaseOption option) {
    final cb = widget.onJumpToUseCase;
    if (cb == null) return;
    cb(
      CapabilityUseCaseJumpTarget(
        domainId: option.domainId,
        useCaseId: option.useCase.id,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final summary = widget.summary;

    final unpinnedAutoCount =
        summary.useCases.where((u) => !u.isExplicit).length +
        summary.businessRules.where((r) => !r.isExplicit).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Barre d'outils supérieure
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: SpecForgeGlass.fill(colors),
            border: Border(bottom: BorderSide(color: colors.outlineVariant)),
          ),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 240,
                height: 30,
                child: TextField(
                  key: ValueKey('${widget.keyPrefix}-search'),
                  controller: _searchCtrl,
                  onChanged: (_) => setState(() {}),
                  style: theme.textTheme.bodySmall,
                  decoration: InputDecoration(
                    hintText: 'Filtrer Use Cases, codes, RG…',
                    hintStyle: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                    prefixIcon: const Icon(Icons.search, size: 15),
                    prefixIconConstraints: const BoxConstraints(minWidth: 28),
                    suffixIcon: _searchCtrl.text.isEmpty
                        ? null
                        : InkWell(
                            onTap: () {
                              _searchCtrl.clear();
                              setState(() {});
                            },
                            child: const Icon(Icons.close, size: 14),
                          ),
                    suffixIconConstraints: const BoxConstraints(minWidth: 24),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
              SegmentedButton<_LinksViewMode>(
                key: ValueKey('${widget.keyPrefix}-mode-segmented'),
                segments: [
                  ButtonSegment(
                    value: _LinksViewMode.linkedOnly,
                    icon: const Icon(Icons.link_rounded, size: 15),
                    label: Text(
                      'Associés (${summary.useCases.length} UC · ${summary.totalRulesCount} RG)',
                    ),
                  ),
                  ButtonSegment(
                    value: _LinksViewMode.catalogEdit,
                    icon: const Icon(Icons.checklist_rounded, size: 15),
                    label: Text(
                      'Gérer les liens (${summary.catalog.useCases.length} UC · ${summary.catalog.businessRules.length} RG)',
                    ),
                  ),
                ],
                selected: {_mode},
                onSelectionChanged: (sel) => setState(() => _mode = sel.first),
                showSelectedIcon: false,
                style: const ButtonStyle(visualDensity: VisualDensity.compact),
              ),
              if (unpinnedAutoCount > 0)
                OutlinedButton.icon(
                  key: ValueKey('${widget.keyPrefix}-pin-all-auto-btn'),
                  onPressed: _saving
                      ? null
                      : () => unawaited(_pinAllAutoDetected()),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: const Icon(Icons.push_pin_outlined, size: 15),
                  label: Text('Persister auto ($unpinnedAutoCount)'),
                ),
              if (widget.loadingProjects)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 6,
                  children: [
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    Text(
                      'Chargement des RG Spec…',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),

        // Corps responsive 2 colonnes : Use Cases à gauche, RG à droite
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final useCasePane = _buildUseCasesColumn(theme, colors);
              final rulesPane = _buildBusinessRulesColumn(theme, colors);
              final sagaPane = widget.sagas == null
                  ? null
                  : _buildSagasColumn(theme, colors, widget.sagas!);
              if (constraints.maxWidth >= 760) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: sagaPane == null
                          ? useCasePane
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(flex: 3, child: useCasePane),
                                Divider(
                                  height: 1,
                                  color: colors.outlineVariant,
                                ),
                                Expanded(flex: 2, child: sagaPane),
                              ],
                            ),
                    ),
                    VerticalDivider(
                      width: 1,
                      thickness: 1,
                      color: colors.outlineVariant,
                    ),
                    Expanded(child: rulesPane),
                  ],
                );
              }
              return ListView(
                padding: const EdgeInsets.only(bottom: 16),
                children: [
                  SizedBox(height: 360, child: useCasePane),
                  Divider(height: 1, color: colors.outlineVariant),
                  if (sagaPane != null) ...[
                    SizedBox(height: 260, child: sagaPane),
                    Divider(height: 1, color: colors.outlineVariant),
                  ],
                  SizedBox(height: 360, child: rulesPane),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildUseCasesColumn(ThemeData theme, ColorScheme colors) {
    final summary = widget.summary;
    final explicitSet = widget.explicitUseCaseIds.toSet();
    final autoById = <String, List<String>>{
      for (final item in summary.useCases)
        if (item.autoReasons.isNotEmpty) item.useCase.id: item.autoReasons,
    };

    final isCatalogMode = _mode == _LinksViewMode.catalogEdit;
    final items = isCatalogMode
        ? [
            for (final opt in summary.catalog.useCases)
              if (_matchesQuery(
                '${opt.useCase.code} ${opt.useCase.name} ${opt.useCase.title} '
                '${opt.useCase.boundedContext} ${opt.useCase.inboundPort} '
                '${opt.useCase.outboundPorts.join(' ')}',
              ))
                EndpointLinkedUseCase(
                  option: opt,
                  isExplicit: explicitSet.contains(opt.useCase.id),
                  autoReasons:
                      autoById[opt.useCase.id] ?? const <String>[],
                ),
          ]
        : [
            for (final item in summary.useCases)
              if (_matchesQuery(
                '${item.useCase.code} ${item.useCase.name} ${item.useCase.title} '
                '${item.useCase.boundedContext} ${item.autoReasons.join(' ')}',
              ))
                item,
          ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: colors.surfaceContainerHighest.withValues(alpha: 0.55),
            border: Border(bottom: BorderSide(color: colors.outlineVariant)),
          ),
          child: Row(
            spacing: 6,
            children: [
              Icon(Icons.account_tree_outlined, size: 16, color: colors.primary),
              Expanded(
                child: Text(
                  isCatalogMode
                      ? 'Catalogue des Use Cases (${items.length}/${summary.catalog.useCases.length})'
                      : 'Use Cases associés (${items.length})',
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (!isCatalogMode && summary.catalog.useCases.isNotEmpty)
                TextButton.icon(
                  key: ValueKey('${widget.keyPrefix}-add-uc-btn'),
                  onPressed: () =>
                      setState(() => _mode = _LinksViewMode.catalogEdit),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  icon: const Icon(Icons.add_link_rounded, size: 15),
                  label: const Text('Associer'),
                ),
            ],
          ),
        ),
        Expanded(
          child: items.isEmpty
              ? _buildEmptyState(
                  theme: theme,
                  colors: colors,
                  icon: Icons.account_tree_outlined,
                  title: summary.catalog.useCases.isEmpty
                      ? 'Aucun Use Case dans ce domaine'
                      : (isCatalogMode
                            ? 'Aucun Use Case ne correspond à la recherche.'
                            : 'Aucun Use Case associé pour le moment'),
                  subtitle: summary.catalog.useCases.isEmpty
                      ? 'Déclarez des Use Cases dans « Cas d’usage & orchestration » pour les associer ici.'
                      : (isCatalogMode
                            ? 'Essayez un autre mot-clé.'
                            : 'Basculez sur « Gérer les liens » pour associer manuellement des Use Cases, ou renseignez un port / operationId pour la détection automatique.'),
                  actionLabel:
                      !isCatalogMode && summary.catalog.useCases.isNotEmpty
                      ? 'Associer un Use Case'
                      : null,
                  onAction: () =>
                      setState(() => _mode = _LinksViewMode.catalogEdit),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(10),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) => _buildUseCaseCard(
                    theme,
                    colors,
                    items[index],
                    isCatalogMode: isCatalogMode,
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildUseCaseCard(
    ThemeData theme,
    ColorScheme colors,
    EndpointLinkedUseCase item, {
    required bool isCatalogMode,
  }) {
    final uc = item.useCase;
    final isCommand = uc.cqrsType == UseCaseCqrsType.command;
    final cqrsColor = isCommand ? Colors.indigo : Colors.teal;

    return Card(
      key: ValueKey('${widget.keyPrefix}-uc-card-${uc.id}'),
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: SpecForgeGlass.borderRadius,
        side: BorderSide(
          color: item.isExplicit
              ? colors.primary.withValues(alpha: 0.55)
              : SpecForgeGlass.border(colors),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            if (isCatalogMode)
              Checkbox(
                key: ValueKey('${widget.keyPrefix}-uc-checkbox-${uc.id}'),
                value: item.isExplicit,
                visualDensity: VisualDensity.compact,
                onChanged: _saving
                    ? null
                    : (v) => unawaited(_toggleUseCase(uc.id, v ?? false)),
              ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (uc.code.isNotEmpty)
                        _Badge(label: uc.code, color: colors.primary),
                      _Badge(label: uc.cqrsType.label, color: cqrsColor),
                      if (item.isExplicit)
                        _Badge(
                          label: 'Lien persisté',
                          color: SpecForgeGlass.tone(Colors.green.shade700, colors),
                          icon: Icons.push_pin_rounded,
                        ),
                      for (final reason in item.autoReasons)
                        _Badge(
                          label: 'Auto · $reason',
                          color: Colors.blueGrey.shade600,
                          icon: Icons.auto_awesome_rounded,
                        ),
                    ],
                  ),
                  Text(
                    uc.title.isNotEmpty ? uc.title : uc.name,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (uc.name.isNotEmpty && uc.title.isNotEmpty)
                    Text(
                      uc.name,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontFamily: 'monospace',
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  if (uc.boundedContext.isNotEmpty ||
                      uc.inboundPort.isNotEmpty ||
                      uc.outboundPorts.isNotEmpty)
                    Text(
                      [
                        if (uc.boundedContext.isNotEmpty)
                          'BC : ${uc.boundedContext}',
                        if (uc.inboundPort.isNotEmpty)
                          'In : ${uc.inboundPort}',
                        if (uc.outboundPorts.isNotEmpty)
                          'Out : ${uc.outboundPorts.take(3).join(', ')}'
                              '${uc.outboundPorts.length > 3 ? '…' : ''}',
                      ].join(' · '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!isCatalogMode && !item.isExplicit)
                  IconButton(
                    key: ValueKey('${widget.keyPrefix}-pin-uc-${uc.id}'),
                    tooltip: 'Persister ce lien manuellement',
                    icon: const Icon(Icons.push_pin_outlined, size: 17),
                    visualDensity: VisualDensity.compact,
                    onPressed: _saving
                        ? null
                        : () => unawaited(_toggleUseCase(uc.id, true)),
                  ),
                if (!isCatalogMode && item.isExplicit)
                  IconButton(
                    key: ValueKey('${widget.keyPrefix}-unpin-uc-${uc.id}'),
                    tooltip: 'Retirer le lien persisté',
                    icon: const Icon(Icons.link_off_rounded, size: 17),
                    visualDensity: VisualDensity.compact,
                    onPressed: _saving
                        ? null
                        : () => unawaited(_toggleUseCase(uc.id, false)),
                  ),
                if (widget.onJumpToUseCase != null)
                  IconButton(
                    key: ValueKey('${widget.keyPrefix}-jump-uc-${uc.id}'),
                    tooltip: 'Ouvrir le Use Case',
                    icon: const Icon(Icons.open_in_new_rounded, size: 17),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _jumpToUseCase(item.option),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBusinessRulesColumn(ThemeData theme, ColorScheme colors) {
    final summary = widget.summary;
    final explicitSet = widget.explicitBusinessRuleIds.toSet();
    final autoById = <String, List<String>>{
      for (final item in summary.businessRules)
        if (item.autoReasons.isNotEmpty) item.rule.id: item.autoReasons,
    };

    final isCatalogMode = _mode == _LinksViewMode.catalogEdit;
    final items = isCatalogMode
        ? [
            for (final opt in summary.catalog.businessRules)
              if (opt.matchesPromotionFilter(_promotionFilter) &&
                  _matchesQuery(
                    '${opt.rule.code} ${opt.rule.title} ${opt.rule.description} '
                    '${opt.specOriginLabel} '
                    '${opt.promotedLocations.map((l) => l.label).join(' ')}',
                  ))
                EndpointLinkedBusinessRule(
                  option: opt,
                  isExplicit: explicitSet.contains(opt.rule.id),
                  autoReasons: autoById[opt.rule.id] ?? const <String>[],
                ),
          ]
        : [
            for (final item in summary.businessRules)
              if (_matchesQuery(
                '${item.rule.code} ${item.rule.title} ${item.rule.description} '
                '${item.autoReasons.join(' ')} ${item.option.specOriginLabel}',
              ))
                item,
          ];

    final inlineRules = isCatalogMode
        ? const <EndpointInlineUseCaseRule>[]
        : [
            for (final inline in summary.inlineUseCaseRules)
              if (_matchesQuery(
                '${inline.useCaseCode} ${inline.useCaseName} ${inline.text}',
              ))
                inline,
          ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: colors.surfaceContainerHighest.withValues(alpha: 0.55),
            border: Border(bottom: BorderSide(color: colors.outlineVariant)),
          ),
          child: Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 6,
                children: [
                  Icon(Icons.gavel_rounded, size: 16, color: colors.secondary),
                  Text(
                    isCatalogMode
                        ? 'Catalogue des RG (${items.length}/${summary.catalog.businessRules.length})'
                        : 'Règles de gestion associées (${items.length + inlineRules.length})',
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              if (isCatalogMode)
                for (final filter in BusinessRulePromotionFilter.values)
                  ChoiceChip(
                    key: ValueKey(
                      '${widget.keyPrefix}-rg-filter-${filter.name}',
                    ),
                    label: Text(filter.label),
                    selected: _promotionFilter == filter,
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    onSelected: (_) =>
                        setState(() => _promotionFilter = filter),
                  )
              else if (summary.catalog.businessRules.isNotEmpty)
                TextButton.icon(
                  key: ValueKey('${widget.keyPrefix}-add-rg-btn'),
                  onPressed: () =>
                      setState(() => _mode = _LinksViewMode.catalogEdit),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  icon: const Icon(Icons.add_link_rounded, size: 15),
                  label: const Text('Associer'),
                ),
            ],
          ),
        ),
        Expanded(
          child: (items.isEmpty && inlineRules.isEmpty)
              ? _buildEmptyState(
                  theme: theme,
                  colors: colors,
                  icon: Icons.gavel_rounded,
                  title: summary.catalog.businessRules.isEmpty
                      ? 'Aucune règle de gestion recensée'
                      : (isCatalogMode
                            ? 'Aucune RG ne correspond aux filtres.'
                            : 'Aucune règle de gestion associée'),
                  subtitle: summary.catalog.businessRules.isEmpty
                      ? 'Les RG promues dans Modèles & Contrats et les RG Spec apparaîtront ici.'
                      : (isCatalogMode
                            ? 'Modifiez le filtre de promotion ou la recherche.'
                            : 'Les RG des Use Cases liés et des modèles utilisés apparaissent automatiquement, ou vous pouvez en associer manuellement.'),
                  actionLabel:
                      !isCatalogMode && summary.catalog.businessRules.isNotEmpty
                      ? 'Associer une RG'
                      : null,
                  onAction: () =>
                      setState(() => _mode = _LinksViewMode.catalogEdit),
                )
              : ListView(
                  padding: const EdgeInsets.all(10),
                  children: [
                    for (var i = 0; i < items.length; i++) ...[
                      if (i > 0) const SizedBox(height: 8),
                      _buildRuleCard(
                        theme,
                        colors,
                        items[i],
                        isCatalogMode: isCatalogMode,
                      ),
                    ],
                    if (inlineRules.isNotEmpty) ...[
                      if (items.isNotEmpty) const SizedBox(height: 14),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          'Règles métier déclarées sur les Use Cases liés (${inlineRules.length})',
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                      for (var i = 0; i < inlineRules.length; i++) ...[
                        if (i > 0) const SizedBox(height: 6),
                        _buildInlineRuleTile(theme, colors, inlineRules[i]),
                      ],
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildSagasColumn(
    ThemeData theme,
    ColorScheme colors,
    List<OrchestrationSagaSpec> sagas,
  ) {
    final explicitSet = widget.explicitSagaIds.toSet();
    final isCatalogMode = _mode == _LinksViewMode.catalogEdit;
    final canEdit = widget.onSaveSagaLinks != null;
    final items = [
      for (final saga in sagas)
        if ((isCatalogMode || explicitSet.contains(saga.id)) &&
            _matchesQuery(
              '${saga.code} ${saga.name} ${saga.title} '
              '${saga.triggerEventOrCommand}',
            ))
          saga,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: colors.surfaceContainerHighest.withValues(alpha: 0.55),
            border: Border(bottom: BorderSide(color: colors.outlineVariant)),
          ),
          child: Row(
            spacing: 6,
            children: [
              Icon(Icons.hub_outlined, size: 16, color: colors.tertiary),
              Expanded(
                child: Text(
                  isCatalogMode
                      ? 'Catalogue des Sagas (${items.length}/${sagas.length})'
                      : 'Sagas liées (${items.length})',
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (!isCatalogMode && canEdit && sagas.isNotEmpty)
                TextButton.icon(
                  key: ValueKey('${widget.keyPrefix}-add-saga-btn'),
                  onPressed: () =>
                      setState(() => _mode = _LinksViewMode.catalogEdit),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  icon: const Icon(Icons.add_link_rounded, size: 15),
                  label: const Text('Associer'),
                ),
            ],
          ),
        ),
        Expanded(
          child: items.isEmpty
              ? _buildEmptyState(
                  theme: theme,
                  colors: colors,
                  icon: Icons.hub_outlined,
                  title: sagas.isEmpty
                      ? 'Aucune Saga dans ce domaine'
                      : (isCatalogMode
                            ? 'Aucune Saga ne correspond à la recherche.'
                            : 'Aucune Saga liée'),
                  subtitle: sagas.isEmpty
                      ? 'Modélisez des Sagas dans « Cas d’usage & orchestration » pour les associer ici.'
                      : (isCatalogMode
                            ? 'Essayez un autre mot-clé.'
                            : 'Les Sagas ne sont jamais détectées automatiquement : cochez-les en mode gestion des liens.'),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(10),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) => _buildSagaCard(
                    theme,
                    colors,
                    items[index],
                    isExplicit: explicitSet.contains(items[index].id),
                    isCatalogMode: isCatalogMode,
                    canEdit: canEdit,
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildSagaCard(
    ThemeData theme,
    ColorScheme colors,
    OrchestrationSagaSpec saga, {
    required bool isExplicit,
    required bool isCatalogMode,
    required bool canEdit,
  }) {
    return Card(
      key: ValueKey('${widget.keyPrefix}-saga-card-${saga.id}'),
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: SpecForgeGlass.borderRadius,
        side: BorderSide(
          color: isExplicit
              ? colors.tertiary.withValues(alpha: 0.6)
              : SpecForgeGlass.border(colors),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            if (isCatalogMode)
              Checkbox(
                key: ValueKey('${widget.keyPrefix}-saga-checkbox-${saga.id}'),
                value: isExplicit,
                visualDensity: VisualDensity.compact,
                onChanged: _saving || !canEdit
                    ? null
                    : (v) => unawaited(_toggleSaga(saga.id, v ?? false)),
              ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      if (saga.code.isNotEmpty)
                        _Badge(label: saga.code, color: colors.tertiary),
                      _Badge(
                        label: saga.coordinationMode.label,
                        color: Colors.blueGrey.shade600,
                      ),
                    ],
                  ),
                  Text(
                    saga.title.isNotEmpty ? saga.title : saga.name,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (saga.name.isNotEmpty && saga.title.isNotEmpty)
                    Text(
                      saga.name,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontFamily: 'monospace',
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!isCatalogMode && isExplicit && canEdit)
                  IconButton(
                    key: ValueKey('${widget.keyPrefix}-unpin-saga-${saga.id}'),
                    tooltip: 'Retirer le lien',
                    icon: const Icon(Icons.link_off_rounded, size: 17),
                    visualDensity: VisualDensity.compact,
                    onPressed: _saving
                        ? null
                        : () => unawaited(_toggleSaga(saga.id, false)),
                  ),
                if (widget.onJumpToSaga != null)
                  IconButton(
                    key: ValueKey('${widget.keyPrefix}-jump-saga-${saga.id}'),
                    tooltip: 'Ouvrir la Saga',
                    icon: const Icon(Icons.open_in_new_rounded, size: 17),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => widget.onJumpToSaga!(saga),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRuleCard(
    ThemeData theme,
    ColorScheme colors,
    EndpointLinkedBusinessRule item, {
    required bool isCatalogMode,
  }) {
    final rule = item.rule;
    final opt = item.option;
    final priorityColor = switch (rule.priority) {
      BusinessRulePriority.critical => SpecForgeGlass.tone(Colors.red.shade700, colors),
      BusinessRulePriority.high => SpecForgeGlass.tone(Colors.orange.shade800, colors),
      BusinessRulePriority.medium => SpecForgeGlass.tone(Colors.blue.shade700, colors),
      BusinessRulePriority.low => colors.outline,
    };

    return Card(
      key: ValueKey('${widget.keyPrefix}-rg-card-${rule.id}'),
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: SpecForgeGlass.borderRadius,
        side: BorderSide(
          color: item.isExplicit
              ? colors.secondary.withValues(alpha: 0.6)
              : SpecForgeGlass.border(colors),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            if (isCatalogMode)
              Checkbox(
                key: ValueKey('${widget.keyPrefix}-rg-checkbox-${rule.id}'),
                value: item.isExplicit,
                visualDensity: VisualDensity.compact,
                onChanged: _saving
                    ? null
                    : (v) => unawaited(_toggleRule(rule.id, v ?? false)),
              ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (rule.code.isNotEmpty)
                        _Badge(label: rule.code, color: priorityColor),
                      _Badge(
                        label: opt.isPromoted ? 'Promue Design' : 'Spec',
                        color: opt.isPromoted
                            ? SpecForgeGlass.tone(Colors.teal.shade700, colors)
                            : Colors.deepPurple,
                      ),
                      if (item.isExplicit)
                        _Badge(
                          label: 'Lien persisté',
                          color: SpecForgeGlass.tone(Colors.green.shade700, colors),
                          icon: Icons.push_pin_rounded,
                        ),
                      for (final reason in item.autoReasons)
                        _Badge(
                          label: 'Auto · $reason',
                          color: Colors.blueGrey.shade600,
                          icon: Icons.auto_awesome_rounded,
                        ),
                    ],
                  ),
                  Text(
                    rule.title,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (rule.description.trim().isNotEmpty)
                    Text(
                      rule.description.trim(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  if (opt.specOriginLabel.isNotEmpty ||
                      opt.promotedLocations.isNotEmpty)
                    Text(
                      [
                        if (opt.specOriginLabel.isNotEmpty)
                          'Spec : ${opt.specOriginLabel}',
                        if (opt.promotedLocations.isNotEmpty)
                          'Contrat : ${opt.promotedLocations.map((l) => l.entryName).toSet().join(', ')}',
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!isCatalogMode && !item.isExplicit)
                  IconButton(
                    key: ValueKey('${widget.keyPrefix}-pin-rg-${rule.id}'),
                    tooltip: 'Persister ce lien manuellement',
                    icon: const Icon(Icons.push_pin_outlined, size: 17),
                    visualDensity: VisualDensity.compact,
                    onPressed: _saving
                        ? null
                        : () => unawaited(_toggleRule(rule.id, true)),
                  ),
                if (!isCatalogMode && item.isExplicit)
                  IconButton(
                    key: ValueKey('${widget.keyPrefix}-unpin-rg-${rule.id}'),
                    tooltip: 'Retirer le lien persisté',
                    icon: const Icon(Icons.link_off_rounded, size: 17),
                    visualDensity: VisualDensity.compact,
                    onPressed: _saving
                        ? null
                        : () => unawaited(_toggleRule(rule.id, false)),
                  ),
                if (widget.onJumpToBusinessRule != null &&
                    (opt.hasSpecOrigin || opt.promotedLocations.isNotEmpty))
                  IconButton(
                    key: ValueKey('${widget.keyPrefix}-jump-rg-${rule.id}'),
                    tooltip: 'Ouvrir la règle de gestion',
                    icon: const Icon(Icons.open_in_new_rounded, size: 17),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _jumpToRule(opt),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInlineRuleTile(
    ThemeData theme,
    ColorScheme colors,
    EndpointInlineUseCaseRule inline,
  ) {
    final ucLabel = inline.useCaseCode.isNotEmpty
        ? inline.useCaseCode
        : inline.useCaseName;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: SpecForgeGlass.panel(colors, radius: SpecForgeGlass.innerRadius),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          _Badge(
            label: ucLabel,
            color: colors.primary,
            icon: Icons.auto_awesome_rounded,
          ),
          Expanded(
            child: Text(inline.text, style: theme.textTheme.bodySmall),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState({
    required ThemeData theme,
    required ColorScheme colors,
    required IconData icon,
    required String title,
    required String subtitle,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 8,
            children: [
              Icon(icon, size: 32, color: colors.onSurfaceVariant),
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: 4),
                FilledButton.tonalIcon(
                  onPressed: onAction,
                  icon: const Icon(Icons.add_link_rounded, size: 16),
                  label: Text(actionLabel),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.label, required this.color, this.icon});

  final String label;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 3,
          children: [
            if (icon != null) Icon(icon, size: 11, color: color),
            Text(
              label,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
