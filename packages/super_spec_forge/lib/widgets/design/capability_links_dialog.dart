/// Dialogue de gestion et de navigation des liens entre une Fonction applicative
/// (ou Sous-fonction L2) et les Règles de gestion (Spec / promues Design) ainsi
/// que les Use Cases (Design) ([CapabilityLinksDialog]).
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../models/domain_catalog.dart';
import '../../models/spec_forge_prism.dart';
import '../../models/spec_forge_project.dart';
import '../../models/system_capability.dart';
import '../../models/usecase_orchestration_spec.dart';
import '../../services/capability_links_resolver.dart';
import '../../services/spec_forge_controller.dart';
import '../spec_forge_glass.dart';
import '../spec_forge_prism_scope.dart';

/// Onglet initial à afficher dans [CapabilityLinksDialog].
enum CapabilityLinksTab {
  /// Onglet Règles de gestion (RG Spec & promues Design).
  businessRules,

  /// Onglet Use Cases applicatifs (Design).
  useCases,
}

/// Cible d'un saut contextuel depuis le dialogue vers une Règle de gestion.
@immutable
class CapabilityBusinessRuleJumpTarget {
  /// Crée une cible de saut vers une RG.
  const CapabilityBusinessRuleJumpTarget({
    required this.ruleId,
    this.projectId,
    this.featureId,
    this.designDomainId,
    this.designEntryId,
  });

  /// Identifiant canonique de la règle ([BusinessRuleSpec.id]).
  final String ruleId;

  /// Identifiant du projet Spec d'origine (`null` si règle uniquement Design).
  final String? projectId;

  /// Identifiant de la feature Spec d'origine.
  final String? featureId;

  /// Identifiant du domaine Design portant la règle promue (le cas échéant).
  final String? designDomainId;

  /// Identifiant de l'entrée de contrat Design portant la règle promue.
  final String? designEntryId;
}

/// Cible d'un saut contextuel depuis le dialogue vers un Use Case Design.
@immutable
class CapabilityUseCaseJumpTarget {
  /// Crée une cible de saut vers un Use Case.
  const CapabilityUseCaseJumpTarget({
    required this.domainId,
    required this.useCaseId,
  });

  /// Identifiant du domaine Design propriétaire.
  final String domainId;

  /// Identifiant du Use Case ([ApplicationUseCaseSpec.id]).
  final String useCaseId;
}

/// Résultat validé par l'utilisateur lors de l'édition des liens RG / Use Cases.
@immutable
class CapabilityLinksEditResult {
  /// Crée un résultat d'édition de liens.
  const CapabilityLinksEditResult({
    required this.linkedBusinessRuleIds,
    required this.linkedUseCaseIds,
  });

  /// Identifiants de règles de gestion retenus.
  final List<String> linkedBusinessRuleIds;

  /// Identifiants de Use Cases Design retenus.
  final List<String> linkedUseCaseIds;
}

/// Ouvre le dialogue de consultation / édition des liens RG et Use Cases pour
/// [subCapability] (L2) ou [capability] (L1).
///
/// En mode éditable (L2, ou L1 sans L2), renvoie un [CapabilityLinksEditResult]
/// lorsque l'utilisateur clique sur « Enregistrer », ou `null` en cas d'annulation
/// ou de saut contextuel.
Future<CapabilityLinksEditResult?> showCapabilityLinksDialog(
  BuildContext context, {
  required SpecForgeController controller,
  required FunctionalDomain domain,
  required Microservice service,
  required SystemCapability capability,
  SystemSubCapability? subCapability,
  CapabilityLinksTab initialTab = CapabilityLinksTab.businessRules,
  List<SpecForgeProject> initialWorkspaceProjects = const <SpecForgeProject>[],
  ValueChanged<CapabilityBusinessRuleJumpTarget>? onJumpToBusinessRule,
  ValueChanged<CapabilityUseCaseJumpTarget>? onJumpToUseCase,
  void Function(SystemSubCapability sub, CapabilityLinksTab tab)?
  onOpenSubCapabilityLinks,
  bool? canEdit,
  SpecForgeInfoLevel? infoLevel,
}) {
  final inheritedPrism = SpecForgePrismScope.of(context);
  final effectiveCanEdit = canEdit ?? inheritedPrism.canEdit;
  final effectiveInfoLevel = infoLevel ?? inheritedPrism.infoLevel;
  return showDialog<CapabilityLinksEditResult>(
    context: context,
    builder: (ctx) => CapabilityLinksDialog(
      controller: controller,
      domain: domain,
      service: service,
      capability: capability,
      subCapability: subCapability,
      initialTab: initialTab,
      initialWorkspaceProjects: initialWorkspaceProjects,
      onJumpToBusinessRule: onJumpToBusinessRule,
      onJumpToUseCase: onJumpToUseCase,
      onOpenSubCapabilityLinks: onOpenSubCapabilityLinks,
      canEdit: effectiveCanEdit,
      infoLevel: effectiveInfoLevel,
    ),
  );
}

/// Dialogue à 2 onglets permettant d'associer des RG (avec filtre promues / non promues)
/// et des Use Cases Design à une fonction/sous-fonction applicative, et de sauter
/// directement vers chaque RG ou Use Case.
class CapabilityLinksDialog extends StatefulWidget {
  /// Crée le dialogue de liens RG / Use Cases.
  const CapabilityLinksDialog({
    required this.controller,
    required this.domain,
    required this.service,
    required this.capability,
    this.subCapability,
    this.initialTab = CapabilityLinksTab.businessRules,
    this.initialWorkspaceProjects = const <SpecForgeProject>[],
    this.onJumpToBusinessRule,
    this.onJumpToUseCase,
    this.onOpenSubCapabilityLinks,
    this.canEdit,
    this.infoLevel,
    super.key,
  });

  /// Contrôleur principal.
  final SpecForgeController controller;

  /// Domaine propriétaire.
  final FunctionalDomain domain;

  /// Applicatif propriétaire.
  final Microservice service;

  /// Fonction applicative (L1).
  final SystemCapability capability;

  /// Sous-fonction applicative (L2) si l'édition porte sur un L2.
  final SystemSubCapability? subCapability;

  /// Onglet sélectionné à l'ouverture.
  final CapabilityLinksTab initialTab;

  /// Projets Spec déjà chargés par l'écran appelant.
  final List<SpecForgeProject> initialWorkspaceProjects;

  /// Callback de saut direct vers une règle de gestion (Spec ou contrat Design).
  final ValueChanged<CapabilityBusinessRuleJumpTarget>? onJumpToBusinessRule;

  /// Callback de saut direct vers un Use Case Design.
  final ValueChanged<CapabilityUseCaseJumpTarget>? onJumpToUseCase;

  /// Callback pour ouvrir directement le dialogue d'édition d'une sous-fonction L2
  /// depuis la vue consolidée d'une fonction L1.
  final void Function(SystemSubCapability sub, CapabilityLinksTab tab)?
  onOpenSubCapabilityLinks;

  /// Autorise l'édition des associations (`false` en mode Lecteur du prisme).
  final bool? canEdit;

  /// Niveau d'information IHM hérité du prisme actif.
  final SpecForgeInfoLevel? infoLevel;

  @override
  State<CapabilityLinksDialog> createState() => _CapabilityLinksDialogState();
}

class _CapabilityLinksDialogState extends State<CapabilityLinksDialog>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final TextEditingController _rgSearchCtrl = TextEditingController();
  final TextEditingController _ucSearchCtrl = TextEditingController();

  late final Set<String> _selectedRuleIds;
  late final Set<String> _selectedUseCaseIds;

  BusinessRulePromotionFilter _promotionFilter =
      BusinessRulePromotionFilter.all;
  bool _onlyLinkedRules = true;
  bool _onlyCurrentServiceUseCases = false;
  bool _onlyLinkedUseCases = true;
  bool _loadingProjects = false;
  bool _editingDirectL1 = false;

  late List<SpecForgeProject> _workspaceProjects;
  late CapabilityLinksCatalog _linksCatalog;

  bool get _isSubCapability => widget.subCapability != null;

  bool get _isAggregatedOverview =>
      !_isSubCapability &&
      widget.capability.hasSubCapabilities &&
      !_editingDirectL1;

  bool _canEdit(BuildContext context) =>
      widget.canEdit ?? SpecForgePrismScope.of(context).canEdit;

  SpecForgeInfoLevel _infoLevel(BuildContext context) =>
      widget.infoLevel ?? SpecForgePrismScope.of(context).infoLevel;

  bool _isEditableIn(BuildContext context) =>
      _canEdit(context) && !_isAggregatedOverview;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTab.index,
    );
    _selectedRuleIds = <String>{
      ...(widget.subCapability?.linkedBusinessRuleIds ??
          widget.capability.linkedBusinessRuleIds),
    };
    _selectedUseCaseIds = <String>{
      ...(widget.subCapability?.linkedUseCaseIds ??
          widget.capability.linkedUseCaseIds),
    };
    _workspaceProjects = <SpecForgeProject>[
      if (widget.controller.project != null) widget.controller.project!,
      ...widget.initialWorkspaceProjects,
      ...widget.controller.cachedWorkspaceProjects,
    ];
    _rebuildCatalog();
    unawaited(_loadAllWorkspaceProjects());
  }

  @override
  void dispose() {
    _tabController.dispose();
    _rgSearchCtrl.dispose();
    _ucSearchCtrl.dispose();
    super.dispose();
  }

  void _rebuildCatalog() {
    _linksCatalog = CapabilityLinksResolver.build(
      catalog: widget.controller.domainCatalog,
      domain: widget.domain,
      service: widget.service,
      activeProject: widget.controller.project,
      workspaceProjects: _workspaceProjects,
    );
  }

  Future<void> _loadAllWorkspaceProjects() async {
    if (mounted) {
      setState(() => _loadingProjects = true);
    }
    try {
      final loaded = await widget.controller.loadAllWorkspaceProjects();
      if (!mounted) return;
      setState(() {
        _workspaceProjects = <SpecForgeProject>[
          if (widget.controller.project != null) widget.controller.project!,
          ...loaded,
        ];
        _rebuildCatalog();
        _loadingProjects = false;
      });
    } on Object {
      if (!mounted) return;
      setState(() => _loadingProjects = false);
    }
  }

  Map<String, List<SystemSubCapability>> _subOwnersByRuleId() {
    final map = <String, List<SystemSubCapability>>{};
    for (final sub in widget.capability.subCapabilities) {
      for (final id in sub.linkedBusinessRuleIds) {
        map.putIfAbsent(id, () => <SystemSubCapability>[]).add(sub);
      }
    }
    return map;
  }

  Map<String, List<SystemSubCapability>> _subOwnersByUseCaseId() {
    final map = <String, List<SystemSubCapability>>{};
    for (final sub in widget.capability.subCapabilities) {
      for (final id in sub.linkedUseCaseIds) {
        map.putIfAbsent(id, () => <SystemSubCapability>[]).add(sub);
      }
    }
    return map;
  }

  void _jumpToRule(CapabilityBusinessRuleOption option) {
    final onJump = widget.onJumpToBusinessRule;
    if (onJump == null) return;
    final primaryDesign = option.promotedLocations.firstOrNull;
    Navigator.of(context).pop();
    onJump(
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
    final onJump = widget.onJumpToUseCase;
    if (onJump == null) return;
    Navigator.of(context).pop();
    onJump(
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
    final sub = widget.subCapability;
    final cap = widget.capability;
    final canEdit = _canEdit(context);
    final isEditable = _isEditableIn(context);

    final displayedRuleIds = _isAggregatedOverview
        ? cap.aggregatedBusinessRuleIds.toSet()
        : _selectedRuleIds;
    final displayedUseCaseIds = _isAggregatedOverview
        ? cap.aggregatedUseCaseIds.toSet()
        : _selectedUseCaseIds;

    final titleText = sub != null
        ? 'Liens RG & Use Cases · ${sub.name}'
        : 'Liens RG & Use Cases · ${cap.name}';
    final subtitleText = sub != null
        ? 'Sous-fonction (L2) de « ${cap.name} » · ${widget.service.name}'
        : cap.hasSubCapabilities
        ? 'Vue consolidée des ${cap.subCapabilities.length} sous-fonctions (L2) · ${widget.service.name}'
        : 'Fonction applicative (L1 sans sous-fonction L2) · ${widget.service.name}';

    return AlertDialog(
      key: const ValueKey('capability-links-dialog'),
      titlePadding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
      contentPadding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      title: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          Icon(Icons.link_rounded, color: colors.primary),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Text(
                  titleText,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  subtitleText,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (_loadingProjects)
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
        ],
      ),
      content: SizedBox(
        width: 780,
        height: 540,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_isAggregatedOverview)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: colors.secondaryContainer.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: colors.outlineVariant.withValues(alpha: 0.6),
                  ),
                ),
                child: Row(
                  spacing: 8,
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      size: 16,
                      color: colors.onSecondaryContainer,
                    ),
                    Expanded(
                      child: Text(
                        canEdit
                            ? 'Les RG et Use Cases sont rattachés de préférence aux sous-fonctions (L2). '
                                  'Cliquez sur une sous-fonction pour modifier ses liens, ou utilisez le bouton de saut pour ouvrir la RG / le Use Case.'
                            : 'Mode Lecteur : les RG et Use Cases sont consolidés depuis les sous-fonctions (L2). '
                                  'Utilisez le bouton d’ouverture pour consulter une RG ou un Use Case.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSecondaryContainer,
                        ),
                      ),
                    ),
                    if (canEdit &&
                        (cap.linkedBusinessRuleIds.isNotEmpty ||
                            cap.linkedUseCaseIds.isNotEmpty))
                      TextButton(
                        key: const ValueKey('capability-links-edit-direct-l1'),
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: () =>
                            setState(() => _editingDirectL1 = true),
                        child: const Text('Éditer liens directs L1'),
                      ),
                  ],
                ),
              ),
            TabBar(
              controller: _tabController,
              tabs: [
                Tab(
                  key: const ValueKey('capability-links-tab-rg'),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 6,
                    children: [
                      const Icon(Icons.gavel_rounded, size: 16),
                      Text(
                        'Règles de gestion (${displayedRuleIds.length})',
                      ),
                    ],
                  ),
                ),
                Tab(
                  key: const ValueKey('capability-links-tab-uc'),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 6,
                    children: [
                      const Icon(Icons.rule_folder_outlined, size: 16),
                      Text(
                        'Use Cases Design (${displayedUseCaseIds.length})',
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _buildBusinessRulesTab(context, displayedRuleIds),
                  _buildUseCasesTab(context, displayedUseCaseIds),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        if (isEditable) ...[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Annuler'),
          ),
          FilledButton(
            key: const ValueKey('capability-links-save-btn'),
            onPressed: () => Navigator.of(context).pop(
              CapabilityLinksEditResult(
                linkedBusinessRuleIds: _selectedRuleIds.toList(),
                linkedUseCaseIds: _selectedUseCaseIds.toList(),
              ),
            ),
            child: const Text('Enregistrer'),
          ),
        ] else
          FilledButton.tonal(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Fermer'),
          ),
      ],
    );
  }

  Widget _buildBusinessRulesTab(
    BuildContext context,
    Set<String> activeRuleIds,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isEditable = _isEditableIn(context);
    final query = _rgSearchCtrl.text.trim().toLowerCase();
    final subOwnersByRuleId = _isAggregatedOverview
        ? _subOwnersByRuleId()
        : const <String, List<SystemSubCapability>>{};

    final basePool = !isEditable
        ? _linksCatalog.businessRules
              .where((opt) => activeRuleIds.contains(opt.rule.id))
              .toList()
        : _linksCatalog.businessRules;

    final promotedCount = basePool.where((o) => o.isPromoted).length;
    final unpromotedCount = basePool.where((o) => !o.isPromoted).length;

    final filtered = basePool.where((opt) {
      if (!opt.matchesPromotionFilter(_promotionFilter)) return false;
      if (isEditable &&
          _onlyLinkedRules &&
          !_selectedRuleIds.contains(opt.rule.id)) {
        return false;
      }
      if (query.isEmpty) return true;
      final r = opt.rule;
      if (r.code.toLowerCase().contains(query) ||
          r.title.toLowerCase().contains(query) ||
          r.description.toLowerCase().contains(query) ||
          opt.specProjectName.toLowerCase().contains(query) ||
          opt.specFeatureName.toLowerCase().contains(query)) {
        return true;
      }
      for (final loc in opt.promotedLocations) {
        if (loc.entryName.toLowerCase().contains(query) ||
            loc.domainName.toLowerCase().contains(query)) {
          return true;
        }
      }
      return false;
    }).toList();

    final orphanRuleIds = activeRuleIds
        .where((id) => _linksCatalog.ruleById(id) == null)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        TextField(
          key: const ValueKey('capability-links-rg-search'),
          controller: _rgSearchCtrl,
          decoration: InputDecoration(
            isDense: true,
            prefixIcon: const Icon(Icons.search_rounded, size: 18),
            hintText: 'Filtrer par code RG, titre, projet, feature ou contrat…',
            suffixIcon: _rgSearchCtrl.text.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.clear_rounded, size: 16),
                    onPressed: () {
                      _rgSearchCtrl.clear();
                      setState(() {});
                    },
                  ),
          ),
          onChanged: (_) => setState(() {}),
        ),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilterChip(
              key: const ValueKey('capability-links-rg-filter-all'),
              visualDensity: VisualDensity.compact,
              label: Text('Toutes (${basePool.length})'),
              selected: _promotionFilter == BusinessRulePromotionFilter.all,
              onSelected: (_) => setState(
                () => _promotionFilter = BusinessRulePromotionFilter.all,
              ),
            ),
            FilterChip(
              key: const ValueKey('capability-links-rg-filter-promoted'),
              visualDensity: VisualDensity.compact,
              label: Text('Promues ($promotedCount)'),
              selected:
                  _promotionFilter == BusinessRulePromotionFilter.promoted,
              onSelected: (_) => setState(
                () => _promotionFilter = BusinessRulePromotionFilter.promoted,
              ),
            ),
            FilterChip(
              key: const ValueKey('capability-links-rg-filter-unpromoted'),
              visualDensity: VisualDensity.compact,
              label: Text('Non promues ($unpromotedCount)'),
              selected:
                  _promotionFilter == BusinessRulePromotionFilter.unpromoted,
              onSelected: (_) => setState(
                () => _promotionFilter = BusinessRulePromotionFilter.unpromoted,
              ),
            ),
            if (isEditable) ...[
              const SizedBox(width: 8),
              FilterChip(
                key: const ValueKey('capability-links-rg-filter-linked-only'),
                visualDensity: VisualDensity.compact,
                label: Text('Liées (${_selectedRuleIds.length})'),
                selected: _onlyLinkedRules,
                onSelected: (v) => setState(() => _onlyLinkedRules = v),
              ),
            ],
          ],
        ),
        Expanded(
          child: filtered.isEmpty && orphanRuleIds.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 10,
                    children: [
                      Text(
                        _isAggregatedOverview
                            ? 'Aucune règle de gestion liée sur les sous-fonctions (L2) pour ce filtre.'
                            : !isEditable
                            ? 'Aucune règle de gestion liée pour ce filtre.'
                            : basePool.isEmpty
                            ? 'Aucune règle de gestion trouvée dans le workspace.'
                            : _onlyLinkedRules && _selectedRuleIds.isEmpty
                            ? 'Aucune règle de gestion liée pour le moment.'
                            : 'Aucune règle de gestion ne correspond aux filtres actifs.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      if (isEditable &&
                          _onlyLinkedRules &&
                          basePool.isNotEmpty)
                        FilledButton.tonal(
                          key: const ValueKey(
                            'capability-links-rg-show-all-btn',
                          ),
                          onPressed: () =>
                              setState(() => _onlyLinkedRules = false),
                          child: Text(
                            'Afficher toutes les RG (${basePool.length})',
                          ),
                        ),
                    ],
                  ),
                )
              : ListView(
                  key: const ValueKey('capability-links-rg-list'),
                  children: [
                    for (final orphanId in orphanRuleIds)
                      _buildOrphanTile(
                        context,
                        label: 'RG introuvable ($orphanId)',
                        onRemove: isEditable
                            ? () => setState(
                                () => _selectedRuleIds.remove(orphanId),
                              )
                            : null,
                      ),
                    for (final opt in filtered)
                      _buildBusinessRuleRow(
                        context,
                        opt,
                        isEditable: isEditable,
                        isSelected: _selectedRuleIds.contains(opt.rule.id),
                        subOwners:
                            subOwnersByRuleId[opt.rule.id] ??
                            const <SystemSubCapability>[],
                        isDirectL1:
                            _isAggregatedOverview &&
                            widget.capability.linkedBusinessRuleIds.contains(
                              opt.rule.id,
                            ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildBusinessRuleRow(
    BuildContext context,
    CapabilityBusinessRuleOption opt, {
    required bool isEditable,
    required bool isSelected,
    required List<SystemSubCapability> subOwners,
    required bool isDirectL1,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isLight = _infoLevel(context).isLight;
    final rule = opt.rule;
    final canJump =
        widget.onJumpToBusinessRule != null &&
        (opt.hasSpecOrigin || opt.promotedLocations.isNotEmpty);
    final promotedColor = const Color(0xFF2E7D32);
    final unpromotedColor = const Color(0xFFEF6C00);

    return Container(
      key: ValueKey('capability-links-rg-row-${rule.id}'),
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: isSelected && isEditable
            ? colors.primaryContainer.withValues(alpha: 0.25)
            : SpecForgeGlass.fill(colors),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isSelected && isEditable
              ? colors.primary.withValues(alpha: 0.5)
              : colors.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          if (isEditable)
            Checkbox(
              key: ValueKey('capability-links-rg-check-${rule.id}'),
              visualDensity: VisualDensity.compact,
              value: isSelected,
              onChanged: (checked) => setState(() {
                if (checked == true) {
                  _selectedRuleIds.add(rule.id);
                } else {
                  _selectedRuleIds.remove(rule.id);
                }
              }),
            ),
          Expanded(
            child: InkWell(
              onTap: isEditable
                  ? () => setState(() {
                      if (isSelected) {
                        _selectedRuleIds.remove(rule.id);
                      } else {
                        _selectedRuleIds.add(rule.id);
                      }
                    })
                  : null,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _badge(
                        context,
                        rule.code,
                        bg: colors.surfaceContainerHighest,
                        fg: colors.onSurface,
                        mono: true,
                        bold: true,
                      ),
                      Text(
                        rule.title,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (!isLight) ...[
                        _badge(
                          context,
                          opt.isPromoted ? 'Promue' : 'Non promue',
                          bg: (opt.isPromoted ? promotedColor : unpromotedColor)
                              .withValues(alpha: 0.14),
                          fg: opt.isPromoted ? promotedColor : unpromotedColor,
                          bold: true,
                        ),
                        _badge(
                          context,
                          rule.category.label,
                          bg: colors.surfaceContainerHighest.withValues(
                            alpha: 0.7,
                          ),
                          fg: colors.onSurfaceVariant,
                        ),
                      ],
                    ],
                  ),
                  if (rule.description.isNotEmpty)
                    Text(
                      rule.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  if (!isLight || isDirectL1 || subOwners.isNotEmpty)
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        if (!isLight && opt.hasSpecOrigin)
                          _badge(
                            context,
                            'Spec : ${opt.specOriginLabel}',
                            bg: colors.secondaryContainer.withValues(
                              alpha: 0.5,
                            ),
                            fg: colors.onSecondaryContainer,
                          ),
                        if (!isLight) ...[
                          for (final loc in opt.promotedLocations.take(2))
                            _badge(
                              context,
                              'Design : ${loc.label}',
                              bg: promotedColor.withValues(alpha: 0.1),
                              fg: promotedColor,
                            ),
                          if (opt.promotedLocations.length > 2)
                            _badge(
                              context,
                              '+${opt.promotedLocations.length - 2} contrat(s)',
                              bg: promotedColor.withValues(alpha: 0.1),
                              fg: promotedColor,
                            ),
                        ],
                        if (isDirectL1)
                          _badge(
                            context,
                            'Lien direct L1',
                            bg: colors.tertiaryContainer.withValues(
                              alpha: 0.55,
                            ),
                            fg: colors.onTertiaryContainer,
                          ),
                        for (final ownerSub in subOwners)
                          ActionChip(
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            label: Text(
                              'L2 · ${ownerSub.name}',
                              style: theme.textTheme.labelSmall,
                            ),
                            onPressed: widget.onOpenSubCapabilityLinks == null
                                ? null
                                : () {
                                    Navigator.of(context).pop();
                                    widget.onOpenSubCapabilityLinks!(
                                      ownerSub,
                                      CapabilityLinksTab.businessRules,
                                    );
                                  },
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
          if (canJump)
            IconButton(
              key: ValueKey('capability-links-rg-jump-${rule.id}'),
              visualDensity: VisualDensity.compact,
              tooltip: opt.hasSpecOrigin
                  ? 'Ouvrir ${rule.code} dans Spec (${opt.specOriginLabel})'
                  : 'Ouvrir ${rule.code} dans Design (${opt.promotedLocations.first.label})',
              iconSize: 18,
              onPressed: () => _jumpToRule(opt),
              icon: const Icon(Icons.open_in_new_rounded),
            ),
        ],
      ),
    );
  }

  Widget _buildUseCasesTab(
    BuildContext context,
    Set<String> activeUseCaseIds,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isEditable = _isEditableIn(context);
    final query = _ucSearchCtrl.text.trim().toLowerCase();
    final subOwnersByUcId = _isAggregatedOverview
        ? _subOwnersByUseCaseId()
        : const <String, List<SystemSubCapability>>{};

    final basePool = !isEditable
        ? _linksCatalog.useCases
              .where((opt) => activeUseCaseIds.contains(opt.useCase.id))
              .toList()
        : _linksCatalog.useCases;

    final matchingServiceCount = basePool
        .where((opt) => opt.matchesCurrentService)
        .length;
    final hasOtherServiceUcs = matchingServiceCount < basePool.length;

    final filtered = basePool.where((opt) {
      if (_onlyCurrentServiceUseCases && !opt.matchesCurrentService) {
        return false;
      }
      if (isEditable &&
          _onlyLinkedUseCases &&
          !_selectedUseCaseIds.contains(opt.useCase.id)) {
        return false;
      }
      if (query.isEmpty) return true;
      final uc = opt.useCase;
      return uc.code.toLowerCase().contains(query) ||
          uc.name.toLowerCase().contains(query) ||
          uc.title.toLowerCase().contains(query) ||
          uc.boundedContext.toLowerCase().contains(query) ||
          uc.businessGoal.toLowerCase().contains(query) ||
          opt.serviceName.toLowerCase().contains(query);
    }).toList();

    final orphanUcIds = activeUseCaseIds
        .where((id) => _linksCatalog.useCaseById(id) == null)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        TextField(
          key: const ValueKey('capability-links-uc-search'),
          controller: _ucSearchCtrl,
          decoration: InputDecoration(
            isDense: true,
            prefixIcon: const Icon(Icons.search_rounded, size: 18),
            hintText:
                'Filtrer par code UC, nom, titre, Bounded Context ou applicatif…',
            suffixIcon: _ucSearchCtrl.text.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.clear_rounded, size: 16),
                    onPressed: () {
                      _ucSearchCtrl.clear();
                      setState(() {});
                    },
                  ),
          ),
          onChanged: (_) => setState(() {}),
        ),
        if (hasOtherServiceUcs || isEditable)
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (hasOtherServiceUcs) ...[
                FilterChip(
                  key: const ValueKey('capability-links-uc-filter-all'),
                  visualDensity: VisualDensity.compact,
                  label: Text('Tout le domaine (${basePool.length})'),
                  selected: !_onlyCurrentServiceUseCases,
                  onSelected: (_) =>
                      setState(() => _onlyCurrentServiceUseCases = false),
                ),
                FilterChip(
                  key: const ValueKey('capability-links-uc-filter-service'),
                  visualDensity: VisualDensity.compact,
                  label: Text('Cet applicatif ($matchingServiceCount)'),
                  selected: _onlyCurrentServiceUseCases,
                  onSelected: (_) =>
                      setState(() => _onlyCurrentServiceUseCases = true),
                ),
              ],
              if (isEditable)
                FilterChip(
                  key: const ValueKey('capability-links-uc-filter-linked-only'),
                  visualDensity: VisualDensity.compact,
                  label: Text('Liés (${_selectedUseCaseIds.length})'),
                  selected: _onlyLinkedUseCases,
                  onSelected: (v) => setState(() => _onlyLinkedUseCases = v),
                ),
            ],
          ),
        Expanded(
          child: filtered.isEmpty && orphanUcIds.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 10,
                    children: [
                      Text(
                        _isAggregatedOverview
                            ? 'Aucun Use Case lié sur les sous-fonctions (L2).'
                            : !isEditable
                            ? 'Aucun Use Case lié pour ce filtre.'
                            : basePool.isEmpty
                            ? 'Aucun Use Case Design déclaré sur le domaine « ${widget.domain.name} ».'
                            : _onlyLinkedUseCases && _selectedUseCaseIds.isEmpty
                            ? 'Aucun Use Case lié pour le moment.'
                            : 'Aucun Use Case ne correspond aux filtres actifs.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      if (isEditable &&
                          _onlyLinkedUseCases &&
                          basePool.isNotEmpty)
                        FilledButton.tonal(
                          key: const ValueKey(
                            'capability-links-uc-show-all-btn',
                          ),
                          onPressed: () =>
                              setState(() => _onlyLinkedUseCases = false),
                          child: Text(
                            'Afficher tous les Use Cases (${basePool.length})',
                          ),
                        ),
                    ],
                  ),
                )
              : ListView(
                  key: const ValueKey('capability-links-uc-list'),
                  children: [
                    for (final orphanId in orphanUcIds)
                      _buildOrphanTile(
                        context,
                        label: 'Use Case introuvable ($orphanId)',
                        onRemove: isEditable
                            ? () => setState(
                                () => _selectedUseCaseIds.remove(orphanId),
                              )
                            : null,
                      ),
                    for (final opt in filtered)
                      _buildUseCaseRow(
                        context,
                        opt,
                        isEditable: isEditable,
                        isSelected: _selectedUseCaseIds.contains(
                          opt.useCase.id,
                        ),
                        subOwners:
                            subOwnersByUcId[opt.useCase.id] ??
                            const <SystemSubCapability>[],
                        isDirectL1:
                            _isAggregatedOverview &&
                            widget.capability.linkedUseCaseIds.contains(
                              opt.useCase.id,
                            ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildUseCaseRow(
    BuildContext context,
    CapabilityUseCaseOption opt, {
    required bool isEditable,
    required bool isSelected,
    required List<SystemSubCapability> subOwners,
    required bool isDirectL1,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isLight = _infoLevel(context).isLight;
    final uc = opt.useCase;
    final cqrsColor = uc.cqrsType == UseCaseCqrsType.command
        ? colors.primary
        : colors.tertiary;

    return Container(
      key: ValueKey('capability-links-uc-row-${uc.id}'),
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: isSelected && isEditable
            ? colors.primaryContainer.withValues(alpha: 0.25)
            : SpecForgeGlass.fill(colors),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isSelected && isEditable
              ? colors.primary.withValues(alpha: 0.5)
              : colors.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          if (isEditable)
            Checkbox(
              key: ValueKey('capability-links-uc-check-${uc.id}'),
              visualDensity: VisualDensity.compact,
              value: isSelected,
              onChanged: (checked) => setState(() {
                if (checked == true) {
                  _selectedUseCaseIds.add(uc.id);
                } else {
                  _selectedUseCaseIds.remove(uc.id);
                }
              }),
            ),
          Expanded(
            child: InkWell(
              onTap: isEditable
                  ? () => setState(() {
                      if (isSelected) {
                        _selectedUseCaseIds.remove(uc.id);
                      } else {
                        _selectedUseCaseIds.add(uc.id);
                      }
                    })
                  : null,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (uc.code.trim().isNotEmpty)
                        _badge(
                          context,
                          uc.code,
                          bg: colors.surfaceContainerHighest,
                          fg: colors.onSurface,
                          mono: true,
                          bold: true,
                        ),
                      if (!isLight)
                        _badge(
                          context,
                          uc.cqrsType.label,
                          bg: cqrsColor.withValues(alpha: 0.14),
                          fg: cqrsColor,
                          bold: true,
                        ),
                      Text(
                        uc.title.trim().isNotEmpty ? uc.title : uc.name,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (!isLight &&
                          uc.title.trim().isNotEmpty &&
                          uc.name.trim().isNotEmpty &&
                          uc.title.trim() != uc.name.trim())
                        _badge(
                          context,
                          uc.name,
                          bg: colors.surfaceContainerHighest.withValues(
                            alpha: 0.65,
                          ),
                          fg: colors.onSurfaceVariant,
                          mono: true,
                        ),
                    ],
                  ),
                  if (uc.businessGoal.trim().isNotEmpty)
                    Text(
                      uc.businessGoal,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  if (!isLight || isDirectL1 || subOwners.isNotEmpty)
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        if (!isLight && uc.boundedContext.trim().isNotEmpty)
                          _badge(
                            context,
                            uc.boundedContext,
                            bg: colors.secondaryContainer.withValues(
                              alpha: 0.5,
                            ),
                            fg: colors.onSecondaryContainer,
                          ),
                        if (!isLight && opt.serviceName.isNotEmpty)
                          _badge(
                            context,
                            opt.serviceName,
                            bg: colors.surfaceContainerHighest,
                            fg: colors.onSurfaceVariant,
                          ),
                        if (isDirectL1)
                          _badge(
                            context,
                            'Lien direct L1',
                            bg: colors.tertiaryContainer.withValues(
                              alpha: 0.55,
                            ),
                            fg: colors.onTertiaryContainer,
                          ),
                        for (final ownerSub in subOwners)
                          ActionChip(
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            label: Text(
                              'L2 · ${ownerSub.name}',
                              style: theme.textTheme.labelSmall,
                            ),
                            onPressed: widget.onOpenSubCapabilityLinks == null
                                ? null
                                : () {
                                    Navigator.of(context).pop();
                                    widget.onOpenSubCapabilityLinks!(
                                      ownerSub,
                                      CapabilityLinksTab.useCases,
                                    );
                                  },
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
          if (widget.onJumpToUseCase != null)
            IconButton(
              key: ValueKey('capability-links-uc-jump-${uc.id}'),
              visualDensity: VisualDensity.compact,
              tooltip: 'Ouvrir ${uc.code.isEmpty ? uc.name : uc.code} dans Design',
              iconSize: 18,
              onPressed: () => _jumpToUseCase(opt),
              icon: const Icon(Icons.open_in_new_rounded),
            ),
        ],
      ),
    );
  }

  Widget _buildOrphanTile(
    BuildContext context, {
    required String label,
    VoidCallback? onRemove,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: colors.errorContainer.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(Icons.link_off_rounded, size: 16, color: colors.error),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: colors.error),
            ),
          ),
          if (onRemove != null)
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'Retirer ce lien orphelin',
              iconSize: 16,
              onPressed: onRemove,
              icon: const Icon(Icons.close_rounded),
            ),
        ],
      ),
    );
  }

  Widget _badge(
    BuildContext context,
    String text, {
    required Color bg,
    required Color fg,
    bool mono = false,
    bool bold = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: fg,
          fontFamily: mono ? 'monospace' : null,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
    );
  }
}
