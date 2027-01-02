/// Dialogue d'édition amélioré d'une Capability d'entreprise
/// ([EnterpriseCapabilityEditorDialog]) en deux colonnes : métadonnées métier
/// à gauche et sélecteurs filtrables/groupés de Bounded Contexts et de
/// Fonctions applicatives à droite, avec assistance de cohérence BC ↔ Fonctions.
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:shortid/shortid.dart';

import '../../../models/context_map_spec.dart';
import '../../../models/domain_catalog.dart';
import '../../../models/system_capability.dart';
import '../../spec_forge_glass.dart';
import 'capability_map_tab.dart';

final RegExp _capCodeRegex = RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$');

/// Ouvre le dialogue de création ou d'édition d'une [EnterpriseCapability].
Future<EnterpriseCapability?> showEnterpriseCapabilityEditorDialog(
  BuildContext context, {
  required DomainCatalog catalog,
  EnterpriseCapability? existing,
  String? initialParentId,
}) {
  return showDialog<EnterpriseCapability>(
    context: context,
    useSafeArea: false,
    builder: (_) => EnterpriseCapabilityEditorDialog(
      catalog: catalog,
      existing: existing,
      initialParentId: initialParentId,
    ),
  );
}

/// Dialogue desktop en 2 colonnes pour créer ou modifier une
/// [EnterpriseCapability] et ses réalisations (Bounded Contexts & Fonctions
/// applicatives).
class EnterpriseCapabilityEditorDialog extends StatefulWidget {
  /// Crée le dialogue d'édition d'une capability d'entreprise.
  const EnterpriseCapabilityEditorDialog({
    required this.catalog,
    this.existing,
    this.initialParentId,
    super.key,
  });

  /// Catalogue courant fournissant domaines, Bounded Contexts et applicatifs.
  final DomainCatalog catalog;

  /// Capability existante en mode modification, ou `null` en création.
  final EnterpriseCapability? existing;

  /// Identifiant optionnel de capability parente L1 pré-sélectionnée.
  final String? initialParentId;

  @override
  State<EnterpriseCapabilityEditorDialog> createState() =>
      _EnterpriseCapabilityEditorDialogState();
}

class _EnterpriseCapabilityEditorDialogState
    extends State<EnterpriseCapabilityEditorDialog>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  late final TabController _assocTabController;

  late final TextEditingController _nameCtrl;
  late final TextEditingController _codeCtrl;
  late final TextEditingController _ownerCtrl;
  late final TextEditingController _descCtrl;

  final TextEditingController _bcSearchCtrl = TextEditingController();
  final TextEditingController _sysCapSearchCtrl = TextEditingController();

  late CapabilityStrategicType _strategicType;
  late CapabilityMaturity _maturity;
  String? _parentId;
  late Set<String> _selectedBcIds;
  late Set<String> _selectedSysCapIds;

  // Filtres de l'onglet Bounded Contexts.
  String _bcSearchQuery = '';
  bool _bcOnlySelected = false;
  String? _bcDomainFilterId;

  // Filtres de l'onglet Fonctions applicatives.
  String _sysCapSearchQuery = '';
  bool _sysCapOnlySelected = false;
  bool _sysCapOnlyLinkedBc = false;
  bool _sysCapOnlyLinkedBcTouched = false;
  String? _sysCapServiceFilterId;
  final Set<String> _collapsedServiceIds = <String>{};

  // Index actif en mode étroit (< 760px) : 0 = Général, 1 = BC, 2 = Fonctions.
  int _compactTabIndex = 0;

  @override
  void initState() {
    super.initState();
    _assocTabController = TabController(length: 2, vsync: this);
    final ex = widget.existing;
    _nameCtrl = TextEditingController(text: ex?.name ?? '');
    _codeCtrl = TextEditingController(text: ex?.code ?? '');
    _ownerCtrl = TextEditingController(text: ex?.ownerTeam ?? '');
    _descCtrl = TextEditingController(text: ex?.description ?? '');
    _strategicType = ex?.strategicType ?? CapabilityStrategicType.core;
    _maturity = ex?.maturity ?? CapabilityMaturity.existing;
    _parentId = ex?.parentCapabilityId ?? widget.initialParentId;
    _selectedBcIds = <String>{...?ex?.linkedBoundedContextIds};
    _selectedSysCapIds = <String>{...?ex?.linkedSystemCapabilityIds};

    // Active par défaut le filtre « BC liés uniquement » si au moins un BC lié
    // possède des applicatifs portant des fonctions applicatives.
    if (_selectedBcIds.isNotEmpty && _linkedBcServicesHaveFunctions()) {
      _sysCapOnlyLinkedBc = true;
    }
  }

  @override
  void dispose() {
    _assocTabController.dispose();
    _nameCtrl.dispose();
    _codeCtrl.dispose();
    _ownerCtrl.dispose();
    _descCtrl.dispose();
    _bcSearchCtrl.dispose();
    _sysCapSearchCtrl.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Helpers de données & cohérence BC ↔ Fonctions applicatives
  // ---------------------------------------------------------------------------

  Map<String, FunctionalDomain> get _domainsById => <String, FunctionalDomain>{
    for (final d in widget.catalog.domains) d.id: d,
  };

  Map<String, BoundedContext> get _bcsById => <String, BoundedContext>{
    for (final bc in widget.catalog.boundedContexts) bc.id: bc,
  };

  Map<String, List<BoundedContext>> _bcsByServiceId() {
    final map = <String, List<BoundedContext>>{};
    for (final bc in widget.catalog.boundedContexts) {
      for (final sysId in bc.systemIds) {
        map.putIfAbsent(sysId, () => <BoundedContext>[]).add(bc);
      }
    }
    return map;
  }

  Set<String> get _selectedBcServiceIds => <String>{
    for (final bcId in _selectedBcIds)
      ...?widget.catalog.boundedContextById(bcId)?.systemIds,
  };

  List<({Microservice service, SystemCapability cap})> get _allSysCaps =>
      <({Microservice service, SystemCapability cap})>[
        for (final svc in widget.catalog.microservices)
          for (final sc in svc.capabilities) (service: svc, cap: sc),
      ];

  bool _linkedBcServicesHaveFunctions() {
    final svcIds = _selectedBcServiceIds;
    if (svcIds.isEmpty) return false;
    return widget.catalog.microservices.any(
      (svc) => svcIds.contains(svc.id) && svc.capabilities.isNotEmpty,
    );
  }

  int _functionCountForBc(BoundedContext bc) {
    if (bc.systemIds.isEmpty) return 0;
    final sysSet = bc.systemIds.toSet();
    var count = 0;
    for (final svc in widget.catalog.microservices) {
      if (sysSet.contains(svc.id)) {
        count += svc.capabilities.length;
      }
    }
    return count;
  }

  /// Bounded Contexts non encore liés mais contenant au moins un applicatif
  /// dont une fonction applicative est actuellement sélectionnée.
  List<BoundedContext> _suggestedBcsToLink() {
    if (_selectedSysCapIds.isEmpty) return const <BoundedContext>[];
    final selectedServiceIds = <String>{};
    for (final entry in _allSysCaps) {
      if (_selectedSysCapIds.contains(entry.cap.id)) {
        selectedServiceIds.add(entry.service.id);
      }
    }
    if (selectedServiceIds.isEmpty) return const <BoundedContext>[];
    final suggestions = <BoundedContext>[
      for (final bc in widget.catalog.boundedContexts)
        if (!_selectedBcIds.contains(bc.id) &&
            bc.systemIds.any(selectedServiceIds.contains))
          bc,
    ];
    suggestions.sort(
      (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    );
    return suggestions;
  }

  /// Identifiants des fonctions applicatives sélectionnées dont l'applicatif
  /// n'appartient à aucun des Bounded Contexts actuellement liés.
  Set<String> _orphanSelectedSysCapIds() {
    if (_selectedBcIds.isEmpty || _selectedSysCapIds.isEmpty) {
      return const <String>{};
    }
    final linkedSvcIds = _selectedBcServiceIds;
    final orphans = <String>{};
    for (final entry in _allSysCaps) {
      if (_selectedSysCapIds.contains(entry.cap.id) &&
          !linkedSvcIds.contains(entry.service.id)) {
        orphans.add(entry.cap.id);
      }
    }
    return orphans;
  }

  void _toggleBc(String bcId, bool selected) {
    final wasEmpty = _selectedBcIds.isEmpty;
    setState(() {
      if (selected) {
        _selectedBcIds.add(bcId);
        if (wasEmpty &&
            !_sysCapOnlyLinkedBcTouched &&
            _linkedBcServicesHaveFunctions()) {
          _sysCapOnlyLinkedBc = true;
        }
      } else {
        _selectedBcIds.remove(bcId);
        if (_selectedBcIds.isEmpty) {
          _sysCapOnlyLinkedBc = false;
        }
      }
    });
  }

  void _linkBcs(Iterable<String> bcIds) {
    final wasEmpty = _selectedBcIds.isEmpty;
    setState(() {
      _selectedBcIds.addAll(bcIds);
      if (wasEmpty &&
          !_sysCapOnlyLinkedBcTouched &&
          _linkedBcServicesHaveFunctions()) {
        _sysCapOnlyLinkedBc = true;
      }
    });
  }

  void _toggleSysCap(String sysCapId, bool selected) {
    setState(() {
      if (selected) {
        _selectedSysCapIds.add(sysCapId);
      } else {
        _selectedSysCapIds.remove(sysCapId);
      }
    });
  }

  void _autoSlug(String name) {
    if (widget.existing != null || _codeCtrl.text.trim().isNotEmpty) return;
    final slug = name
        .toLowerCase()
        .replaceAll(RegExp(r'[àâä]'), 'a')
        .replaceAll(RegExp(r'[éèêë]'), 'e')
        .replaceAll(RegExp(r'[îï]'), 'i')
        .replaceAll(RegExp(r'[ôö]'), 'o')
        .replaceAll(RegExp(r'[ùûü]'), 'u')
        .replaceAll('ç', 'c')
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    if (slug.length >= 2) _codeCtrl.text = slug;
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) {
      if (_compactTabIndex != 0) {
        setState(() => _compactTabIndex = 0);
      }
      return;
    }
    final linkedDomains = <String>{
      for (final bcId in _selectedBcIds)
        if (widget.catalog.boundedContextById(bcId) != null)
          widget.catalog.boundedContextById(bcId)!.domainId,
    };
    final result = EnterpriseCapability(
      id: widget.existing?.id ?? 'ecap_${shortid.generate()}',
      code: _codeCtrl.text.trim(),
      name: _nameCtrl.text.trim(),
      description: _descCtrl.text.trim(),
      parentCapabilityId: _parentId,
      strategicType: _strategicType,
      maturity: _maturity,
      ownerTeam: _ownerCtrl.text.trim(),
      linkedDomainIds: linkedDomains.toList(),
      linkedBoundedContextIds: _selectedBcIds.toList(),
      linkedSystemCapabilityIds: _selectedSysCapIds.toList(),
    );
    Navigator.of(context).pop(result);
  }

  // ---------------------------------------------------------------------------
  // Build principal
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Dialog.fullscreen(
      key: const ValueKey('ecap-editor-fullscreen-dialog'),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(context, colors),
            const Divider(height: 1),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final isWide = constraints.maxWidth >= 760;
                  if (isWide) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          width: math.min(440, constraints.maxWidth * 0.36),
                          child: _buildMetadataForm(context),
                        ),
                        const VerticalDivider(width: 1),
                        Expanded(child: _buildAssociationsPane(context)),
                      ],
                    );
                  }
                  return _buildCompactBody(context);
                },
              ),
            ),
            const Divider(height: 1),
            _buildFooter(context, colors),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, ColorScheme colors) {
    final theme = Theme.of(context);
    final bcCount = _selectedBcIds.length;
    final fnCount = _selectedSysCapIds.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 12, 14),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: strategicTypeColor(_strategicType, colors)
                  .withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              Icons.account_tree_outlined,
              size: 20,
              color: strategicTypeColor(_strategicType, colors),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.existing == null
                      ? 'Nouvelle capability d’entreprise'
                      : 'Modifier la capability',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$bcCount Bounded Context${bcCount > 1 ? 's' : ''} · '
                  '$fnCount fonction${fnCount > 1 ? 's' : ''} applicative${fnCount > 1 ? 's' : ''}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Fermer',
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close),
          ),
        ],
      ),
    );
  }

  Widget _buildFooter(BuildContext context, ColorScheme colors) {
    final linkedDomainCount = <String>{
      for (final bcId in _selectedBcIds)
        if (widget.catalog.boundedContextById(bcId) != null)
          widget.catalog.boundedContextById(bcId)!.domainId,
    }.length;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(
        children: [
          if (linkedDomainCount > 0)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.domain_outlined,
                  size: 16,
                  color: colors.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Text(
                  '$linkedDomainCount domaine${linkedDomainCount > 1 ? 's' : ''} déduit${linkedDomainCount > 1 ? 's' : ''} des Bounded Contexts',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          const Spacer(),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Annuler'),
          ),
          const SizedBox(width: 8),
          FilledButton(
            key: const ValueKey('ecap-save-btn'),
            onPressed: _submit,
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
  }

  Widget _buildCompactBody(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
          child: SegmentedButton<int>(
            segments: [
              const ButtonSegment<int>(
                value: 0,
                label: Text('Général'),
                icon: Icon(Icons.tune, size: 16),
              ),
              ButtonSegment<int>(
                value: 1,
                label: Text('BC (${_selectedBcIds.length})'),
                icon: const Icon(Icons.workspaces_outline, size: 16),
              ),
              ButtonSegment<int>(
                value: 2,
                label: Text('Fonctions (${_selectedSysCapIds.length})'),
                icon: const Icon(Icons.extension_outlined, size: 16),
              ),
            ],
            selected: <int>{_compactTabIndex},
            onSelectionChanged: (sel) =>
                setState(() => _compactTabIndex = sel.first),
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: IndexedStack(
            index: _compactTabIndex,
            children: [
              _buildMetadataForm(context),
              _buildBoundedContextsTab(context),
              _buildSystemCapabilitiesTab(context),
            ],
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Colonne gauche : Formulaire métadonnées
  // ---------------------------------------------------------------------------

  Widget _buildMetadataForm(BuildContext context) {
    final parentCandidates = widget.catalog.enterpriseCapabilities
        .where((c) => c.id != widget.existing?.id && c.isRoot)
        .toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            TextFormField(
              key: const ValueKey('ecap-name-field'),
              controller: _nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Nom métier *',
                hintText: 'Ex. Gestion des commandes',
              ),
              onEditingComplete: () => _autoSlug(_nameCtrl.text),
              validator: (v) => (v == null || v.trim().length < 2)
                  ? 'Au moins 2 caractères requis.'
                  : null,
            ),
            TextFormField(
              key: const ValueKey('ecap-code-field'),
              controller: _codeCtrl,
              decoration: const InputDecoration(
                labelText: 'Code kebab-case *',
                hintText: 'Ex. order-management',
              ),
              validator: (v) {
                final s = v?.trim() ?? '';
                if (s.length < 2 || !_capCodeRegex.hasMatch(s)) {
                  return 'Code kebab-case requis (ex. order-management).';
                }
                final dup = widget.catalog.enterpriseCapabilities.any(
                  (c) =>
                      c.id != widget.existing?.id &&
                      c.code.toLowerCase() == s.toLowerCase(),
                );
                if (dup) return 'Ce code existe déjà.';
                return null;
              },
            ),
            Row(
              spacing: 12,
              children: [
                Expanded(
                  child: DropdownButtonFormField<CapabilityStrategicType>(
                    isExpanded: true,
                    initialValue: _strategicType,
                    decoration: const InputDecoration(
                      labelText: 'Classification DDD',
                    ),
                    items: [
                      for (final t in CapabilityStrategicType.values)
                        DropdownMenuItem(value: t, child: Text(t.label)),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _strategicType = v);
                    },
                  ),
                ),
                Expanded(
                  child: DropdownButtonFormField<CapabilityMaturity>(
                    isExpanded: true,
                    initialValue: _maturity,
                    decoration: const InputDecoration(
                      labelText: 'Maturité',
                    ),
                    items: [
                      for (final m in CapabilityMaturity.values)
                        DropdownMenuItem(value: m, child: Text(m.label)),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _maturity = v);
                    },
                  ),
                ),
              ],
            ),
            if (parentCandidates.isNotEmpty)
              DropdownButtonFormField<String?>(
                isExpanded: true,
                initialValue: parentCandidates.any((c) => c.id == _parentId)
                    ? _parentId
                    : null,
                decoration: const InputDecoration(
                  labelText: 'Capability parente L1 (optionnel)',
                ),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('Aucune (Capability racine L1)'),
                  ),
                  for (final p in parentCandidates)
                    DropdownMenuItem<String?>(
                      value: p.id,
                      child: Text(p.name, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) => setState(() => _parentId = v),
              ),
            TextFormField(
              controller: _ownerCtrl,
              decoration: const InputDecoration(
                labelText: 'Owner Team / Direction métier',
                hintText: 'Ex. Squad Checkout',
              ),
            ),
            TextFormField(
              controller: _descCtrl,
              minLines: 3,
              maxLines: 6,
              decoration: const InputDecoration(
                labelText: 'Description',
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Colonne droite : Onglets d'associations
  // ---------------------------------------------------------------------------

  Widget _buildAssociationsPane(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final orphanCount = _orphanSelectedSysCapIds().length;
    final suggestedCount = _suggestedBcsToLink().length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TabBar(
          controller: _assocTabController,
          tabs: [
            Tab(
              key: const ValueKey('ecap-tab-bc'),
              child: _TabTitleWithBadge(
                icon: Icons.workspaces_outline,
                label: 'Bounded Contexts',
                count: _selectedBcIds.length,
                hasAttention: orphanCount > 0,
                badgeColor: colors.primaryContainer,
                badgeTextColor: colors.onPrimaryContainer,
              ),
            ),
            Tab(
              key: const ValueKey('ecap-tab-syscap'),
              child: _TabTitleWithBadge(
                icon: Icons.extension_outlined,
                label: 'Fonctions applicatives',
                count: _selectedSysCapIds.length,
                hasAttention: suggestedCount > 0,
                badgeColor: colors.secondaryContainer,
                badgeTextColor: colors.onSecondaryContainer,
              ),
            ),
          ],
        ),
        const Divider(height: 1),
        Expanded(
          child: TabBarView(
            controller: _assocTabController,
            children: [
              _buildBoundedContextsTab(context),
              _buildSystemCapabilitiesTab(context),
            ],
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Onglet 1 : Bounded Contexts
  // ---------------------------------------------------------------------------

  Widget _buildBoundedContextsTab(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final allBcs = widget.catalog.boundedContexts;

    if (allBcs.isEmpty) {
      return _buildEmptyMessage(
        context,
        icon: Icons.workspaces_outline,
        title: 'Aucun Bounded Context dans le catalogue',
        subtitle:
            'Créez d’abord des Bounded Contexts dans l’onglet dédié pour les relier à cette capability.',
      );
    }

    final domainsById = _domainsById;
    final bcsById = _bcsById;
    final q = _bcSearchQuery.trim().toLowerCase();

    final filtered = <BoundedContext>[
      for (final bc in allBcs)
        if (!_bcOnlySelected || _selectedBcIds.contains(bc.id))
          if (_bcDomainFilterId == null || bc.domainId == _bcDomainFilterId)
            if (q.isEmpty ||
                bc.name.toLowerCase().contains(q) ||
                bc.code.toLowerCase().contains(q) ||
                bc.ownerTeam.toLowerCase().contains(q) ||
                bc.description.toLowerCase().contains(q) ||
                (domainsById[bc.domainId]?.name.toLowerCase().contains(q) ??
                    false))
              bc,
    ];

    // Groupement par domaine fonctionnel.
    final grouped = <String, List<BoundedContext>>{};
    for (final bc in filtered) {
      grouped.putIfAbsent(bc.domainId, () => <BoundedContext>[]).add(bc);
    }
    final domainIds = grouped.keys.toList()
      ..sort((a, b) {
        final nameA = domainsById[a]?.name.toLowerCase() ?? 'zzz';
        final nameB = domainsById[b]?.name.toLowerCase() ?? 'zzz';
        return nameA.compareTo(nameB);
      });
    for (final list in grouped.values) {
      list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    }

    final selectedBcs = <BoundedContext>[
      for (final id in _selectedBcIds)
        if (bcsById[id] != null) bcsById[id]!,
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    final orphanSysCapIds = _orphanSelectedSysCapIds();
    final availableDomains = <FunctionalDomain>[
      for (final d in widget.catalog.domains)
        if (allBcs.any((bc) => bc.domainId == d.id)) d,
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (selectedBcs.isNotEmpty)
          _buildSelectedStrip(
            context,
            title: 'Sélectionnés (${selectedBcs.length})',
            clearButtonKey: const ValueKey('ecap-bc-clear-btn'),
            onClearAll: () => setState(() {
              _selectedBcIds.clear();
              _sysCapOnlyLinkedBc = false;
            }),
            chips: [
              for (final bc in selectedBcs)
                InputChip(
                  key: ValueKey('ecap-bc-selected-chip-${bc.id}'),
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  label: Text(bc.name),
                  onDeleted: () => _toggleBc(bc.id, false),
                ),
            ],
          ),
        // Barre de recherche & filtres
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              TextField(
                key: const ValueKey('ecap-bc-search'),
                controller: _bcSearchCtrl,
                decoration: InputDecoration(
                  isDense: true,
                  hintText:
                      'Rechercher un Bounded Context (nom, code, équipe, domaine)…',
                  prefixIcon: const Icon(Icons.search, size: 18),
                  suffixIcon: _bcSearchQuery.isNotEmpty
                      ? IconButton(
                          tooltip: 'Effacer la recherche',
                          icon: const Icon(Icons.close, size: 16),
                          onPressed: () {
                            _bcSearchCtrl.clear();
                            setState(() => _bcSearchQuery = '');
                          },
                        )
                      : null,
                  border: const OutlineInputBorder(),
                ),
                onChanged: (v) => setState(() => _bcSearchQuery = v),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilterChip(
                    key: const ValueKey('ecap-bc-only-selected'),
                    visualDensity: VisualDensity.compact,
                    label: Text('Sélectionnés (${_selectedBcIds.length})'),
                    selected: _bcOnlySelected,
                    onSelected: (v) => setState(() => _bcOnlySelected = v),
                  ),
                  if (availableDomains.length > 1)
                    _CompactDropdownFilter<String?>(
                      key: const ValueKey('ecap-bc-domain-filter'),
                      value: availableDomains
                              .any((d) => d.id == _bcDomainFilterId)
                          ? _bcDomainFilterId
                          : null,
                      hint: 'Tous les domaines',
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('Tous les domaines'),
                        ),
                        for (final d in availableDomains)
                          DropdownMenuItem<String?>(
                            value: d.id,
                            child: Text(
                              d.name,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) => setState(() => _bcDomainFilterId = v),
                    ),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        // Liste groupée par domaine
        Expanded(
          child: filtered.isEmpty
              ? _buildNoMatchMessage(
                  context,
                  label: 'Aucun Bounded Context ne correspond aux filtres.',
                  onReset: () {
                    _bcSearchCtrl.clear();
                    setState(() {
                      _bcSearchQuery = '';
                      _bcOnlySelected = false;
                      _bcDomainFilterId = null;
                    });
                  },
                )
              : ListView.builder(
                  key: const ValueKey('ecap-bc-list'),
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                  itemCount: domainIds.length,
                  itemBuilder: (context, index) {
                    final domainId = domainIds[index];
                    final domain = domainsById[domainId];
                    final items = grouped[domainId]!;
                    final selectedInGroup = items
                        .where((bc) => _selectedBcIds.contains(bc.id))
                        .length;
                    final allSelectedInGroup =
                        items.isNotEmpty && selectedInGroup == items.length;
                    final showHeader =
                        domainIds.length > 1 || domain != null;

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (showHeader)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(4, 6, 4, 4),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.domain_outlined,
                                  size: 15,
                                  color: colors.onSurfaceVariant,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    domain?.name ?? 'Domaine non rattaché',
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(
                                      color: colors.onSurfaceVariant,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                Text(
                                  '$selectedInGroup/${items.length}',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                                if (items.length > 1) ...[
                                  const SizedBox(width: 6),
                                  TextButton(
                                    style: TextButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                      ),
                                      minimumSize: const Size(0, 28),
                                    ),
                                    onPressed: () {
                                      setState(() {
                                        if (allSelectedInGroup) {
                                          for (final bc in items) {
                                            _selectedBcIds.remove(bc.id);
                                          }
                                          if (_selectedBcIds.isEmpty) {
                                            _sysCapOnlyLinkedBc = false;
                                          }
                                        } else {
                                          final wasEmpty =
                                              _selectedBcIds.isEmpty;
                                          for (final bc in items) {
                                            _selectedBcIds.add(bc.id);
                                          }
                                          if (wasEmpty &&
                                              !_sysCapOnlyLinkedBcTouched &&
                                              _linkedBcServicesHaveFunctions()) {
                                            _sysCapOnlyLinkedBc = true;
                                          }
                                        }
                                      });
                                    },
                                    child: Text(
                                      allSelectedInGroup
                                          ? 'Tout décocher'
                                          : 'Tout cocher',
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        for (final bc in items)
                          _buildBcTile(context, bc, colors),
                        const SizedBox(height: 6),
                      ],
                    );
                  },
                ),
        ),
        // Bonus #2 : Alerte si des fonctions applicatives restent liées hors des BC sélectionnés
        if (orphanSysCapIds.isNotEmpty)
          _buildOrphanFunctionsBanner(
            context,
            orphanSysCapIds: orphanSysCapIds,
            showViewAction: true,
          ),
      ],
    );
  }

  Widget _buildBcTile(
    BuildContext context,
    BoundedContext bc,
    ColorScheme colors,
  ) {
    final theme = Theme.of(context);
    final selected = _selectedBcIds.contains(bc.id);
    final typeColor = strategicTypeColor(bc.strategicType, colors);
    final fnCount = _functionCountForBc(bc);
    final metaParts = <String>[
      if (bc.ownerTeam.trim().isNotEmpty) bc.ownerTeam.trim(),
      '${bc.systemIds.length} applicatif${bc.systemIds.length > 1 ? 's' : ''}',
      if (fnCount > 0) '$fnCount fonction${fnCount > 1 ? 's' : ''}',
    ];

    return Material(
      color: selected
          ? colors.primaryContainer.withValues(alpha: 0.28)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        key: ValueKey('ecap-bc-tile-${bc.id}'),
        borderRadius: BorderRadius.circular(8),
        onTap: () => _toggleBc(bc.id, !selected),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 32,
                height: 24,
                child: Checkbox(
                  value: selected,
                  visualDensity: VisualDensity.compact,
                  onChanged: (v) => _toggleBc(bc.id, v ?? false),
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Text(
                            bc.name,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: selected
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: typeColor.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: typeColor.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Text(
                            bc.strategicType.label,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: typeColor,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (metaParts.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        metaParts.join(' · '),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Onglet 2 : Fonctions applicatives (ArchiMate Realization)
  // ---------------------------------------------------------------------------

  Widget _buildSystemCapabilitiesTab(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final allSysCaps = _allSysCaps;

    if (allSysCaps.isEmpty) {
      return _buildEmptyMessage(
        context,
        icon: Icons.extension_outlined,
        title: 'Aucune fonction applicative dans le catalogue',
        subtitle:
            'Ajoutez des fonctions applicatives sur vos applicatifs pour modéliser la réalisation ArchiMate.',
      );
    }

    final bcsByService = _bcsByServiceId();
    final linkedBcServiceIds = _selectedBcServiceIds;
    final effectiveOnlyLinkedBc =
        _sysCapOnlyLinkedBc && _selectedBcIds.isNotEmpty;
    final q = _sysCapSearchQuery.trim().toLowerCase();

    bool matchesNonBcFilters(({Microservice service, SystemCapability cap}) e) {
      if (_sysCapOnlySelected && !_selectedSysCapIds.contains(e.cap.id)) {
        return false;
      }
      if (_sysCapServiceFilterId != null &&
          e.service.id != _sysCapServiceFilterId) {
        return false;
      }
      if (q.isEmpty) return true;
      final owningBcs = bcsByService[e.service.id] ?? const <BoundedContext>[];
      return e.cap.name.toLowerCase().contains(q) ||
          e.cap.code.toLowerCase().contains(q) ||
          e.cap.description.toLowerCase().contains(q) ||
          e.service.name.toLowerCase().contains(q) ||
          e.service.serviceCode.toLowerCase().contains(q) ||
          owningBcs.any((bc) => bc.name.toLowerCase().contains(q));
    }

    final matchingAllScope = allSysCaps.where(matchesNonBcFilters).toList();
    final visible = effectiveOnlyLinkedBc
        ? matchingAllScope
            .where((e) => linkedBcServiceIds.contains(e.service.id))
            .toList()
        : matchingAllScope;
    final hiddenOutsideLinkedBcCount =
        effectiveOnlyLinkedBc ? matchingAllScope.length - visible.length : 0;

    // Groupement par Microservice.
    final groupedByService = <String, List<SystemCapability>>{};
    final serviceById = <String, Microservice>{};
    for (final entry in visible) {
      serviceById[entry.service.id] = entry.service;
      groupedByService
          .putIfAbsent(entry.service.id, () => <SystemCapability>[])
          .add(entry.cap);
    }
    final serviceIds = groupedByService.keys.toList()
      ..sort((a, b) {
        final aInBc = linkedBcServiceIds.contains(a) ? 0 : 1;
        final bInBc = linkedBcServiceIds.contains(b) ? 0 : 1;
        if (aInBc != bInBc) return aInBc.compareTo(bInBc);
        return serviceById[a]!
            .name
            .toLowerCase()
            .compareTo(serviceById[b]!.name.toLowerCase());
      });
    for (final list in groupedByService.values) {
      list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    }

    // Services disponibles pour le filtre Dropdown.
    final servicesWithCaps = <Microservice>[
      for (final svc in widget.catalog.microservices)
        if (svc.capabilities.isNotEmpty) svc,
    ]..sort((a, b) {
        final aInBc = linkedBcServiceIds.contains(a.id) ? 0 : 1;
        final bInBc = linkedBcServiceIds.contains(b.id) ? 0 : 1;
        if (aInBc != bInBc) return aInBc.compareTo(bInBc);
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });

    // Fonctions sélectionnées pour le bandeau supérieur.
    final selectedEntries = <({Microservice service, SystemCapability cap})>[
      for (final entry in allSysCaps)
        if (_selectedSysCapIds.contains(entry.cap.id)) entry,
    ]..sort((a, b) {
        final svcCmp =
            a.service.name.toLowerCase().compareTo(b.service.name.toLowerCase());
        return svcCmp != 0
            ? svcCmp
            : a.cap.name.toLowerCase().compareTo(b.cap.name.toLowerCase());
      });

    final suggestedBcs = _suggestedBcsToLink();
    final orphanSysCapIds = _orphanSelectedSysCapIds();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (selectedEntries.isNotEmpty)
          _buildSelectedStrip(
            context,
            title: 'Sélectionnées (${selectedEntries.length})',
            clearButtonKey: const ValueKey('ecap-syscap-clear-btn'),
            onClearAll: () => setState(() => _selectedSysCapIds.clear()),
            chips: [
              for (final entry in selectedEntries)
                InputChip(
                  key: ValueKey('ecap-syscap-selected-chip-${entry.cap.id}'),
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  tooltip: '${entry.cap.name} · ${entry.service.name}',
                  label: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 260),
                    child: Text(
                      '${entry.cap.name} · ${entry.service.name}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  onDeleted: () => _toggleSysCap(entry.cap.id, false),
                ),
            ],
          ),
        // Barre de recherche & filtres rapides
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              TextField(
                key: const ValueKey('ecap-syscap-search'),
                controller: _sysCapSearchCtrl,
                decoration: InputDecoration(
                  isDense: true,
                  hintText:
                      'Rechercher une fonction applicative, un code ou un applicatif…',
                  prefixIcon: const Icon(Icons.search, size: 18),
                  suffixIcon: _sysCapSearchQuery.isNotEmpty
                      ? IconButton(
                          tooltip: 'Effacer la recherche',
                          icon: const Icon(Icons.close, size: 16),
                          onPressed: () {
                            _sysCapSearchCtrl.clear();
                            setState(() => _sysCapSearchQuery = '');
                          },
                        )
                      : null,
                  border: const OutlineInputBorder(),
                ),
                onChanged: (v) => setState(() => _sysCapSearchQuery = v),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (_selectedBcIds.isNotEmpty)
                    FilterChip(
                      key: const ValueKey('ecap-syscap-only-linked-bc'),
                      visualDensity: VisualDensity.compact,
                      label: const Text('BC liés uniquement'),
                      selected: effectiveOnlyLinkedBc,
                      onSelected: (v) => setState(() {
                        _sysCapOnlyLinkedBcTouched = true;
                        _sysCapOnlyLinkedBc = v;
                      }),
                    ),
                  FilterChip(
                    key: const ValueKey('ecap-syscap-only-selected'),
                    visualDensity: VisualDensity.compact,
                    label: Text('Sélectionnées (${_selectedSysCapIds.length})'),
                    selected: _sysCapOnlySelected,
                    onSelected: (v) => setState(() => _sysCapOnlySelected = v),
                  ),
                  if (servicesWithCaps.length > 1)
                    _CompactDropdownFilter<String?>(
                      key: const ValueKey('ecap-syscap-service-filter'),
                      value: servicesWithCaps
                              .any((s) => s.id == _sysCapServiceFilterId)
                          ? _sysCapServiceFilterId
                          : null,
                      hint: 'Tous les applicatifs',
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('Tous les applicatifs'),
                        ),
                        for (final svc in servicesWithCaps)
                          DropdownMenuItem<String?>(
                            value: svc.id,
                            child: Text(
                              svc.name,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) =>
                          setState(() => _sysCapServiceFilterId = v),
                    ),
                  if (hiddenOutsideLinkedBcCount > 0)
                    ActionChip(
                      key: const ValueKey('ecap-syscap-show-all-btn'),
                      visualDensity: VisualDensity.compact,
                      avatar: const Icon(Icons.unfold_more, size: 16),
                      label: Text(
                        '+ $hiddenOutsideLinkedBcCount hors BC liés',
                      ),
                      onPressed: () => setState(() {
                        _sysCapOnlyLinkedBcTouched = true;
                        _sysCapOnlyLinkedBc = false;
                      }),
                    ),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        // Liste groupée par applicatif (sections pliables)
        Expanded(
          child: visible.isEmpty
              ? _buildNoMatchMessage(
                  context,
                  label: effectiveOnlyLinkedBc && hiddenOutsideLinkedBcCount > 0
                      ? 'Aucune fonction applicative dans les BC liés ($hiddenOutsideLinkedBcCount disponible${hiddenOutsideLinkedBcCount > 1 ? 's' : ''} hors BC liés).'
                      : 'Aucune fonction applicative ne correspond aux filtres.',
                  primaryActionLabel:
                      effectiveOnlyLinkedBc && hiddenOutsideLinkedBcCount > 0
                          ? 'Afficher toutes les fonctions'
                          : null,
                  onPrimaryAction:
                      effectiveOnlyLinkedBc && hiddenOutsideLinkedBcCount > 0
                          ? () => setState(() {
                                _sysCapOnlyLinkedBcTouched = true;
                                _sysCapOnlyLinkedBc = false;
                              })
                          : null,
                  onReset: () {
                    _sysCapSearchCtrl.clear();
                    setState(() {
                      _sysCapSearchQuery = '';
                      _sysCapOnlySelected = false;
                      _sysCapServiceFilterId = null;
                      _sysCapOnlyLinkedBcTouched = true;
                      _sysCapOnlyLinkedBc = false;
                    });
                  },
                )
              : ListView.builder(
                  key: const ValueKey('ecap-syscap-list'),
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                  itemCount: serviceIds.length,
                  itemBuilder: (context, index) {
                    final svcId = serviceIds[index];
                    final svc = serviceById[svcId]!;
                    final caps = groupedByService[svcId]!;
                    final isInLinkedBc = linkedBcServiceIds.contains(svc.id);
                    final owningBcs =
                        bcsByService[svc.id] ?? const <BoundedContext>[];
                    final isCollapsed = _collapsedServiceIds.contains(svc.id);
                    final selectedInSvc = caps
                        .where((c) => _selectedSysCapIds.contains(c.id))
                        .length;
                    final allSelectedInSvc =
                        caps.isNotEmpty && selectedInSvc == caps.length;

                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isInLinkedBc
                              ? colors.primary.withValues(alpha: 0.35)
                              : colors.outlineVariant.withValues(alpha: 0.7),
                        ),
                        color: colors.surfaceContainerLow.withValues(
                          alpha: 0.5,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // En-tête du groupe Applicatif
                          InkWell(
                            key: ValueKey('ecap-syscap-group-${svc.id}'),
                            borderRadius: BorderRadius.vertical(
                              top: const Radius.circular(10),
                              bottom: isCollapsed
                                  ? const Radius.circular(10)
                                  : Radius.zero,
                            ),
                            onTap: () => setState(() {
                              if (isCollapsed) {
                                _collapsedServiceIds.remove(svc.id);
                              } else {
                                _collapsedServiceIds.add(svc.id);
                              }
                            }),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
                              child: Row(
                                children: [
                                  Icon(
                                    isCollapsed
                                        ? Icons.chevron_right
                                        : Icons.expand_more,
                                    size: 18,
                                    color: colors.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Text(
                                          svc.name,
                                          style: theme.textTheme.titleSmall
                                              ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        _MicroBadge(
                                          label: svc.kind.shortLabel,
                                          background:
                                              colors.surfaceContainerHighest,
                                          foreground: colors.onSurfaceVariant,
                                        ),
                                        if (isInLinkedBc)
                                          _MicroBadge(
                                            label: owningBcs
                                                    .where(
                                                      (bc) => _selectedBcIds
                                                          .contains(bc.id),
                                                    )
                                                    .map((bc) => bc.name)
                                                    .take(1)
                                                    .firstOrNull ??
                                                'BC lié',
                                            icon: Icons.link,
                                            background: colors.primaryContainer,
                                            foreground:
                                                colors.onPrimaryContainer,
                                          )
                                        else if (owningBcs.isNotEmpty)
                                          _MicroBadge(
                                            label: owningBcs.first.name,
                                            background: colors
                                                .surfaceContainerHighest
                                                .withValues(alpha: 0.7),
                                            foreground: colors.onSurfaceVariant,
                                          ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    '$selectedInSvc/${caps.length}',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: selectedInSvc > 0
                                          ? colors.primary
                                          : colors.onSurfaceVariant,
                                      fontWeight: selectedInSvc > 0
                                          ? FontWeight.w600
                                          : FontWeight.normal,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  TextButton(
                                    key: ValueKey(
                                      'ecap-syscap-group-toggle-${svc.id}',
                                    ),
                                    style: TextButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                      ),
                                      minimumSize: const Size(0, 28),
                                    ),
                                    onPressed: () {
                                      setState(() {
                                        if (allSelectedInSvc) {
                                          for (final c in caps) {
                                            _selectedSysCapIds.remove(c.id);
                                          }
                                        } else {
                                          for (final c in caps) {
                                            _selectedSysCapIds.add(c.id);
                                          }
                                        }
                                      });
                                    },
                                    child: Text(
                                      allSelectedInSvc
                                          ? 'Tout décocher'
                                          : 'Tout cocher',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (!isCollapsed) ...[
                            const Divider(height: 1),
                            Padding(
                              padding: const EdgeInsets.all(6),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  for (final cap in caps)
                                    _buildSysCapTile(
                                      context,
                                      cap: cap,
                                      isOutsideLinkedBc:
                                          _selectedBcIds.isNotEmpty &&
                                          !isInLinkedBc,
                                      colors: colors,
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                ),
        ),
        // Bonus #1 : Suggestion de lier automatiquement le(s) BC propriétaire(s)
        if (suggestedBcs.isNotEmpty)
          _buildSuggestBcBanner(
            context,
            suggestedBcs: suggestedBcs,
            orphanSysCapIds: orphanSysCapIds,
          )
        // Bonus #2 : Si des fonctions sélectionnées sont hors BC liés (sans BC propriétaire à suggérer)
        else if (orphanSysCapIds.isNotEmpty)
          _buildOrphanFunctionsBanner(
            context,
            orphanSysCapIds: orphanSysCapIds,
            showViewAction: false,
          ),
      ],
    );
  }

  Widget _buildSysCapTile(
    BuildContext context, {
    required SystemCapability cap,
    required bool isOutsideLinkedBc,
    required ColorScheme colors,
  }) {
    final theme = Theme.of(context);
    final selected = _selectedSysCapIds.contains(cap.id);
    final subtitleParts = <String>[
      if (cap.code.trim().isNotEmpty) cap.code.trim(),
      if (cap.description.trim().isNotEmpty) cap.description.trim(),
    ];

    return Material(
      color: selected
          ? colors.secondaryContainer.withValues(alpha: 0.35)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        key: ValueKey('ecap-syscap-tile-${cap.id}'),
        borderRadius: BorderRadius.circular(6),
        onTap: () => _toggleSysCap(cap.id, !selected),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 32,
                height: 24,
                child: Checkbox(
                  value: selected,
                  visualDensity: VisualDensity.compact,
                  onChanged: (v) => _toggleSysCap(cap.id, v ?? false),
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            cap.name,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: selected
                                  ? FontWeight.w600
                                  : FontWeight.normal,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (selected && isOutsideLinkedBc) ...[
                          const SizedBox(width: 6),
                          _MicroBadge(
                            label: 'Hors BC liés',
                            background: colors.tertiaryContainer,
                            foreground: colors.onTertiaryContainer,
                          ),
                        ],
                      ],
                    ),
                    if (subtitleParts.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitleParts.join(' · '),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Bonus : Bandeaux de cohérence BC ↔ Fonctions applicatives
  // ---------------------------------------------------------------------------

  Widget _buildSuggestBcBanner(
    BuildContext context, {
    required List<BoundedContext> suggestedBcs,
    required Set<String> orphanSysCapIds,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isSingle = suggestedBcs.length == 1;
    final message = isSingle
        ? 'Des fonctions sélectionnées appartiennent au BC « ${suggestedBcs.first.name} » (non lié).'
        : 'Des fonctions sélectionnées appartiennent à ${suggestedBcs.length} BC non liés (${suggestedBcs.map((b) => b.name).take(2).join(', ')}${suggestedBcs.length > 2 ? '…' : ''}).';

    return Container(
      key: const ValueKey('ecap-suggest-bc-banner'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: colors.primaryContainer.withValues(alpha: 0.35),
        border: Border(
          top: BorderSide(color: colors.primary.withValues(alpha: 0.28)),
        ),
      ),
      child: Row(
        children: [
          Icon(Icons.link_rounded, size: 18, color: colors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurface,
              ),
            ),
          ),
          const SizedBox(width: 8),
          if (orphanSysCapIds.isNotEmpty) ...[
            TextButton(
              key: const ValueKey('ecap-suggest-unlink-orphans-btn'),
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
              ),
              onPressed: () => setState(
                () => _selectedSysCapIds.removeAll(orphanSysCapIds),
              ),
              child: Text('Délier (${orphanSysCapIds.length})'),
            ),
            const SizedBox(width: 4),
          ],
          FilledButton.tonal(
            key: isSingle
                ? ValueKey('ecap-suggest-link-bc-${suggestedBcs.first.id}')
                : const ValueKey('ecap-suggest-link-all-bcs'),
            style: FilledButton.styleFrom(
              visualDensity: VisualDensity.compact,
            ),
            onPressed: () => _linkBcs(suggestedBcs.map((b) => b.id)),
            child: Text(
              isSingle ? 'Lier ce BC' : 'Lier les ${suggestedBcs.length} BC',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOrphanFunctionsBanner(
    BuildContext context, {
    required Set<String> orphanSysCapIds,
    required bool showViewAction,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final count = orphanSysCapIds.length;
    return Container(
      key: const ValueKey('ecap-orphan-syscap-banner'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: colors.tertiaryContainer.withValues(alpha: 0.45),
        border: Border(
          top: BorderSide(color: colors.tertiary.withValues(alpha: 0.35)),
        ),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline, size: 18, color: colors.tertiary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '$count fonction${count > 1 ? 's' : ''} applicative${count > 1 ? 's' : ''} sélectionnée${count > 1 ? 's' : ''} hors des BC liés.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurface,
              ),
            ),
          ),
          const SizedBox(width: 8),
          if (showViewAction) ...[
            TextButton(
              key: const ValueKey('ecap-orphan-view-btn'),
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
              ),
              onPressed: () {
                setState(() {
                  _sysCapOnlyLinkedBcTouched = true;
                  _sysCapOnlyLinkedBc = false;
                  _sysCapOnlySelected = true;
                  _compactTabIndex = 2;
                });
                _assocTabController.animateTo(1);
              },
              child: const Text('Voir'),
            ),
            const SizedBox(width: 4),
          ],
          FilledButton.tonal(
            key: const ValueKey('ecap-orphan-unlink-btn'),
            style: FilledButton.styleFrom(
              visualDensity: VisualDensity.compact,
            ),
            onPressed: () => setState(
              () => _selectedSysCapIds.removeAll(orphanSysCapIds),
            ),
            child: Text('Délier ($count)'),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Sous-widgets partagés
  // ---------------------------------------------------------------------------

  Widget _buildSelectedStrip(
    BuildContext context, {
    required String title,
    required Key clearButtonKey,
    required VoidCallback onClearAll,
    required List<Widget> chips,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
      decoration: BoxDecoration(
        color: SpecForgeGlass.fill(colors),
        border: Border(
          bottom: BorderSide(
            color: colors.outlineVariant.withValues(alpha: 0.6),
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                title,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              TextButton(
                key: clearButtonKey,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 26),
                ),
                onPressed: onClearAll,
                child: const Text('Tout effacer'),
              ),
            ],
          ),
          const SizedBox(height: 4),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 88),
            child: SingleChildScrollView(
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: chips,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyMessage(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 36, color: colors.outline),
            const SizedBox(height: 10),
            Text(
              title,
              style: theme.textTheme.titleSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNoMatchMessage(
    BuildContext context, {
    required String label,
    required VoidCallback onReset,
    String? primaryActionLabel,
    VoidCallback? onPrimaryAction,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 10,
          children: [
            Icon(Icons.filter_list_off, size: 30, color: colors.outline),
            Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            Wrap(
              spacing: 8,
              alignment: WrapAlignment.center,
              children: [
                if (primaryActionLabel != null && onPrimaryAction != null)
                  FilledButton.tonal(
                    onPressed: onPrimaryAction,
                    child: Text(primaryActionLabel),
                  ),
                OutlinedButton(
                  onPressed: onReset,
                  child: const Text('Réinitialiser les filtres'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TabTitleWithBadge extends StatelessWidget {
  const _TabTitleWithBadge({
    required this.icon,
    required this.label,
    required this.count,
    required this.hasAttention,
    required this.badgeColor,
    required this.badgeTextColor,
  });

  final IconData icon;
  final String label;
  final int count;
  final bool hasAttention;
  final Color badgeColor;
  final Color badgeTextColor;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16),
        const SizedBox(width: 6),
        Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
        const SizedBox(width: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
          decoration: BoxDecoration(
            color: count > 0 ? badgeColor : colors.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            '$count',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: count > 0 ? badgeTextColor : colors.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        if (hasAttention) ...[
          const SizedBox(width: 4),
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: colors.tertiary,
              shape: BoxShape.circle,
            ),
          ),
        ],
      ],
    );
  }
}

class _MicroBadge extends StatelessWidget {
  const _MicroBadge({
    required this.label,
    required this.background,
    required this.foreground,
    this.icon,
  });

  final String label;
  final Color background;
  final Color foreground;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 11, color: foreground),
            const SizedBox(width: 3),
          ],
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 160),
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: foreground,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CompactDropdownFilter<T> extends StatelessWidget {
  const _CompactDropdownFilter({
    required this.value,
    required this.hint,
    required this.items,
    required this.onChanged,
    super.key,
  });

  final T value;
  final String hint;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: DropdownButtonHideUnderline(
        child: SizedBox(
          width: 200,
          child: DropdownButton<T>(
            value: value,
            isDense: true,
            isExpanded: true,
            hint: Text(hint, overflow: TextOverflow.ellipsis),
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: colors.onSurface,
            ),
            items: items,
            onChanged: onChanged,
          ),
        ),
      ),
    );
  }
}
