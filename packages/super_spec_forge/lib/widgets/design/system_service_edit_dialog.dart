/// Boîte de dialogue plein écran en 2 colonnes de création et d'édition d'un
/// applicatif ([Microservice]) au sein d'un domaine applicatif
/// ([SystemServiceEditDialog]) : métadonnées à gauche, rattachements Bounded
/// Contexts et Business Capabilities (via Fonctions applicatives, ArchiMate
/// *Realization*) à droite.
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:shortid/shortid.dart';

import '../../ai/systems_services_ai.dart';
import '../../models/context_map_spec.dart';
import '../../models/domain_catalog.dart';
import '../../models/system_capability.dart';
import 'applicatif_card.dart';
import 'context_map/capability_map_tab.dart' show strategicTypeColor;

final RegExp _kebabCodePattern = RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$');

enum _ServiceCapabilityViewMode { byCapability, byFunction }

/// Résultat retourné par [SystemServiceEditDialog], contenant l'applicatif
/// enregistré, les identifiants des Bounded Contexts du domaine rattachés,
/// ainsi que les affectations de ses fonctions applicatives vers les Business
/// Capabilities ([EnterpriseCapability.linkedSystemCapabilityIds]).
@immutable
class SystemServiceEditResult {
  /// Crée un résultat d'édition d'applicatif.
  const SystemServiceEditResult({
    required this.service,
    required this.boundedContextIds,
    this.enterpriseCapabilitySystemIds = const <String, Set<String>>{},
  });

  /// Applicatif créé ou modifié.
  final Microservice service;

  /// Identifiants des Bounded Contexts du domaine rattachés à [service].
  final Set<String> boundedContextIds;

  /// Map `enterpriseCapabilityId -> Set<SystemCapability.id>` décrivant les
  /// fonctions applicatives de [service] qui réalisent chaque Business
  /// Capability.
  final Map<String, Set<String>> enterpriseCapabilitySystemIds;

  /// Applique les rattachements [boundedContextIds] aux Bounded Contexts du
  /// domaine [domainId].
  List<BoundedContext> applyBoundedContexts(
    List<BoundedContext> boundedContexts, {
    required String domainId,
  }) => [
    for (final bc in boundedContexts)
      if (bc.domainId != domainId)
        bc
      else if (boundedContextIds.contains(bc.id))
        bc.systemIds.contains(service.id)
            ? bc
            : bc.copyWith(systemIds: [...bc.systemIds, service.id])
      else
        bc.systemIds.contains(service.id)
            ? bc.copyWith(
                systemIds: bc.systemIds
                    .where((id) => id != service.id)
                    .toList(),
              )
            : bc,
  ];

  /// Applique les liaisons [enterpriseCapabilitySystemIds] aux
  /// [EnterpriseCapability] du catalogue sans altérer les fonctions portées
  /// par d'autres applicatifs.
  List<EnterpriseCapability> applyEnterpriseCapabilities(
    List<EnterpriseCapability> enterpriseCapabilities,
  ) {
    final ownedIds = <String>{for (final sc in service.capabilities) sc.id};
    if (ownedIds.isEmpty) return enterpriseCapabilities;
    final orderedOwnedIds = <String>[
      for (final sc in service.capabilities) sc.id,
    ];
    return [
      for (final ecap in enterpriseCapabilities)
        () {
          final desired =
              (enterpriseCapabilitySystemIds[ecap.id] ?? const <String>{})
                  .where(ownedIds.contains)
                  .toSet();
          final currentOwned = ecap.linkedSystemCapabilityIds
              .where(ownedIds.contains)
              .toSet();
          if (currentOwned.length == desired.length &&
              currentOwned.containsAll(desired)) {
            return ecap;
          }
          final others = ecap.linkedSystemCapabilityIds
              .where((id) => !ownedIds.contains(id))
              .toList();
          final addedInOrder = <String>[
            for (final id in orderedOwnedIds)
              if (desired.contains(id)) id,
          ];
          return ecap.copyWith(
            linkedSystemCapabilityIds: <String>[...others, ...addedInOrder],
          );
        }(),
    ];
  }
}

/// Ouvre la boîte de dialogue plein écran de création ou d'édition d'un
/// applicatif ([Microservice]) rattaché au domaine [domain].
Future<SystemServiceEditResult?> showSystemServiceEditDialog({
  required BuildContext context,
  required DomainCatalog catalog,
  required FunctionalDomain domain,
  Microservice? existing,
  DomainSystemKind? defaultKind,
  List<FunctionalDomain>? selectableDomains,
}) => showDialog<SystemServiceEditResult>(
  context: context,
  useSafeArea: false,
  builder: (ctx) => SystemServiceEditDialog(
    catalog: catalog,
    domain: domain,
    existing: existing,
    defaultKind: existing?.kind ?? defaultKind ?? DomainSystemKind.microservice,
    selectableDomains: selectableDomains,
  ),
);

/// Formulaire modal plein écran en 2 colonnes permettant de créer ou modifier
/// un applicatif ([Microservice]) dans [domain], ses Bounded Contexts et les
/// liaisons ArchiMate de ses fonctions applicatives vers les Business
/// Capabilities.
class SystemServiceEditDialog extends StatefulWidget {
  /// Crée le dialogue d'édition d'un applicatif.
  const SystemServiceEditDialog({
    required this.catalog,
    required this.domain,
    required this.defaultKind,
    this.existing,
    this.selectableDomains,
    super.key,
  });

  /// Catalogue courant (unicité du code, BC, capabilities et stacks).
  final DomainCatalog catalog;

  /// Domaine applicatif propriétaire initial de l'applicatif.
  final FunctionalDomain domain;

  /// Applicatif existant à modifier (`null` en création).
  final Microservice? existing;

  /// Catégorie pré-sélectionnée en création.
  final DomainSystemKind defaultKind;

  /// Liste optionnelle de domaines sélectionnables (utile en création depuis le
  /// mode « Tous les domaines »).
  final List<FunctionalDomain>? selectableDomains;

  @override
  State<SystemServiceEditDialog> createState() =>
      _SystemServiceEditDialogState();
}

class _SystemServiceEditDialogState extends State<SystemServiceEditDialog>
    with SingleTickerProviderStateMixin {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TabController _assocTabController;
  late final TextEditingController _nameCtrl;
  late final TextEditingController _codeCtrl;
  late final TextEditingController _vendorCtrl;
  late final TextEditingController _descCtrl;

  final TextEditingController _bcSearchCtrl = TextEditingController();
  final TextEditingController _capSearchCtrl = TextEditingController();

  late DomainSystemKind _kind;
  late FunctionalDomain _activeDomain;
  late String? _techStackId;
  late bool _isActive;
  late Set<String> _boundedContextIds;

  /// Map `enterpriseCapabilityId -> Set<SystemCapability.id>` pour les
  /// fonctions appartenant à `widget.existing`.
  late Map<String, Set<String>> _capToSysCapIds;
  late final Set<String> _initialDirectCapIds;
  late final Set<String> _initialInheritedCapIds;

  bool _codeManuallyEdited = false;
  String? _duplicateError;

  // Filtres onglet Bounded Contexts.
  String _bcSearchQuery = '';
  bool _bcOnlySelected = false;

  // Filtres onglet Business Capabilities.
  String _capSearchQuery = '';
  bool _capOnlyLinked = false;
  bool _capOnlyLinkedBcs = false;
  _ServiceCapabilityViewMode _capViewMode =
      _ServiceCapabilityViewMode.byCapability;
  final Set<String> _expandedCapIds = <String>{};
  final Set<String> _expandedFunctionIds = <String>{};

  // Index actif en mode étroit (< 760px) : 0 = Général, 1 = BC, 2 = Capabilities.
  int _compactTabIndex = 0;

  List<SystemCapability> get _serviceFunctions =>
      widget.existing?.capabilities ?? const <SystemCapability>[];

  @override
  void initState() {
    super.initState();
    _assocTabController = TabController(length: 2, vsync: this);
    final existing = widget.existing;
    _kind = existing?.kind ?? widget.defaultKind;
    _activeDomain = widget.domain;
    _nameCtrl = TextEditingController(text: existing?.name ?? '');
    _codeCtrl = TextEditingController(text: existing?.serviceCode ?? '');
    _vendorCtrl = TextEditingController(text: existing?.vendor ?? '');
    _descCtrl = TextEditingController(text: existing?.description ?? '');
    _techStackId = existing?.techStackId ??
        (_kind.isOffTheShelf ? null : _activeDomain.techStackId);
    if (_techStackId != null &&
        !widget.catalog.techStacks.any((s) => s.id == _techStackId)) {
      _techStackId = null;
    }
    _isActive = existing?.isActive ?? true;
    _boundedContextIds = existing == null
        ? <String>{}
        : widget.catalog
              .boundedContextsForDomain(_activeDomain.id)
              .where((bc) => bc.systemIds.contains(existing.id))
              .map((bc) => bc.id)
              .toSet();
    _codeManuallyEdited = existing != null;

    final ownedSysCapIds = <String>{
      for (final sc in _serviceFunctions) sc.id,
    };
    _capToSysCapIds = <String, Set<String>>{};
    if (ownedSysCapIds.isNotEmpty) {
      for (final ecap in widget.catalog.enterpriseCapabilities) {
        final matched = ecap.linkedSystemCapabilityIds
            .where(ownedSysCapIds.contains)
            .toSet();
        if (matched.isNotEmpty) {
          _capToSysCapIds[ecap.id] = matched;
        }
      }
    }
    _initialDirectCapIds = Set<String>.unmodifiable(_capToSysCapIds.keys);
    _initialInheritedCapIds = Set<String>.unmodifiable(_inheritedCapIdsViaBcs());
  }

  @override
  void dispose() {
    _assocTabController.dispose();
    _nameCtrl.dispose();
    _codeCtrl.dispose();
    _vendorCtrl.dispose();
    _descCtrl.dispose();
    _bcSearchCtrl.dispose();
    _capSearchCtrl.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Helpers de données & cohérence BC ↔ Business Capabilities
  // ---------------------------------------------------------------------------

  List<EnterpriseCapability> get _activeEnterpriseCaps =>
      widget.catalog.enterpriseCapabilities.where((c) => c.isActive).toList();

  /// Identifiants des Business Capabilities héritées via les Bounded Contexts
  /// actuellement sélectionnés sur cet applicatif.
  Set<String> _inheritedCapIdsViaBcs() {
    if (_boundedContextIds.isEmpty) return const <String>{};
    final inherited = <String>{};
    for (final bc in widget.catalog.boundedContexts) {
      if (_boundedContextIds.contains(bc.id)) {
        inherited.addAll(bc.capabilityIds);
      }
    }
    for (final cap in _activeEnterpriseCaps) {
      if (cap.linkedBoundedContextIds.any(_boundedContextIds.contains)) {
        inherited.add(cap.id);
      }
    }
    return inherited;
  }

  /// Toutes les Business Capabilities réalisées par cet applicatif (via BC ou
  /// via au moins une fonction applicative).
  Set<String> _allRealizedCapIds() {
    final ids = <String>{..._inheritedCapIdsViaBcs()};
    for (final entry in _capToSysCapIds.entries) {
      if (entry.value.isNotEmpty) ids.add(entry.key);
    }
    return ids;
  }

  int _totalDirectLinksCount() => _capToSysCapIds.values.fold<int>(
    0,
    (sum, set) => sum + set.length,
  );

  int _capCountForBc(BoundedContext bc) {
    final ids = <String>{...bc.capabilityIds};
    for (final cap in _activeEnterpriseCaps) {
      if (cap.linkedBoundedContextIds.contains(bc.id)) {
        ids.add(cap.id);
      }
    }
    return ids.length;
  }

  /// Bounded Contexts du même domaine non encore rattachés à cet applicatif mais
  /// réalisant au moins une Business Capability directement liée par une
  /// fonction de cet applicatif.
  List<BoundedContext> _suggestedDomainBcsToLink() {
    final directCapIds = <String>{
      for (final e in _capToSysCapIds.entries)
        if (e.value.isNotEmpty) e.key,
    };
    if (directCapIds.isEmpty) return const <BoundedContext>[];
    final capById = <String, EnterpriseCapability>{
      for (final c in _activeEnterpriseCaps) c.id: c,
    };
    final domainBcs = widget.catalog.boundedContextsForDomain(_activeDomain.id);
    final suggestions = <BoundedContext>[
      for (final bc in domainBcs)
        if (!_boundedContextIds.contains(bc.id) &&
            (bc.capabilityIds.any(directCapIds.contains) ||
                directCapIds.any(
                  (capId) =>
                      capById[capId]?.linkedBoundedContextIds.contains(bc.id) ??
                      false,
                )))
          bc,
    ];
    suggestions.sort(
      (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    );
    return suggestions;
  }

  void _toggleLink(String enterpriseCapId, String sysCapId, bool linked) {
    setState(() {
      final current = _capToSysCapIds.putIfAbsent(
        enterpriseCapId,
        () => <String>{},
      );
      if (linked) {
        current.add(sysCapId);
      } else {
        current.remove(sysCapId);
        if (current.isEmpty) {
          _capToSysCapIds.remove(enterpriseCapId);
        }
      }
    });
  }

  void _setAllFunctionsForCap(String enterpriseCapId, bool linked) {
    setState(() {
      if (linked) {
        _capToSysCapIds[enterpriseCapId] = <String>{
          for (final fn in _serviceFunctions) fn.id,
        };
      } else {
        _capToSysCapIds.remove(enterpriseCapId);
      }
    });
  }

  /// Ordonne les Business Capabilities (L1 suivies de leurs L2) en plaçant en
  /// tête celles déjà liées à l'ouverture (ordre stable pendant l'édition).
  List<({EnterpriseCapability cap, bool isChild})> _orderedEnterpriseCaps(
    List<EnterpriseCapability> caps,
  ) {
    int priority(EnterpriseCapability c) {
      if (_initialDirectCapIds.contains(c.id)) return 0;
      if (_initialInheritedCapIds.contains(c.id)) return 1;
      return 2;
    }

    final roots = caps.where((c) => c.isRoot).toList()
      ..sort((a, b) {
        final p = priority(a).compareTo(priority(b));
        return p != 0
            ? p
            : a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    final childrenByParent = <String, List<EnterpriseCapability>>{};
    for (final c in caps) {
      if (!c.isRoot && c.parentCapabilityId != null) {
        childrenByParent
            .putIfAbsent(c.parentCapabilityId!, () => <EnterpriseCapability>[])
            .add(c);
      }
    }
    for (final list in childrenByParent.values) {
      list.sort((a, b) {
        final p = priority(a).compareTo(priority(b));
        return p != 0
            ? p
            : a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    }
    final ordered = <({EnterpriseCapability cap, bool isChild})>[];
    final placed = <String>{};
    for (final root in roots) {
      if (placed.add(root.id)) {
        ordered.add((cap: root, isChild: false));
      }
      for (final sub in childrenByParent[root.id] ?? const []) {
        if (placed.add(sub.id)) {
          ordered.add((cap: sub, isChild: true));
        }
      }
    }
    for (final cap in caps) {
      if (placed.add(cap.id)) {
        ordered.add((cap: cap, isChild: !cap.isRoot));
      }
    }
    return ordered;
  }

  String? _validateCode(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.length < 2 ||
        trimmed.length > 64 ||
        !_kebabCodePattern.hasMatch(trimmed)) {
      return 'Code requis en kebab-case (2 à 64 car., ex. stripe-psp).';
    }
    return null;
  }

  void _submit() {
    setState(() => _duplicateError = null);
    if (!_formKey.currentState!.validate()) {
      if (_compactTabIndex != 0) {
        setState(() => _compactTabIndex = 0);
      }
      return;
    }
    final trimmedCode = _codeCtrl.text.trim();
    final duplicate = widget.catalog.microservices.any(
      (item) =>
          item.domainId == _activeDomain.id &&
          item.serviceCode == trimmedCode &&
          item.id != widget.existing?.id,
    );
    if (duplicate) {
      setState(() {
        _duplicateError =
            'Le code « $trimmedCode » est déjà utilisé dans ce domaine applicatif.';
        if (_compactTabIndex != 0) _compactTabIndex = 0;
      });
      return;
    }

    final frozenCapMap = <String, Set<String>>{
      for (final entry in _capToSysCapIds.entries)
        if (entry.value.isNotEmpty)
          entry.key: Set<String>.unmodifiable(entry.value),
    };

    Navigator.of(context).pop(
      SystemServiceEditResult(
        service: Microservice(
          id: widget.existing?.id ?? 'service_${shortid.generate()}',
          domainId: _activeDomain.id,
          serviceCode: trimmedCode,
          name: _nameCtrl.text.trim(),
          kind: _kind,
          description: _descCtrl.text.trim(),
          isActive: _isActive,
          techStackId: _kind.isOffTheShelf ? null : _techStackId,
          promptsExportDirectory: widget.existing?.promptsExportDirectory,
          vendor: _vendorCtrl.text.trim(),
          capabilities: widget.existing?.capabilities ?? const [],
          capabilitiesChat: widget.existing?.capabilitiesChat ?? const [],
          canvasX: widget.existing?.canvasX,
          canvasY: widget.existing?.canvasY,
        ),
        boundedContextIds: Set<String>.unmodifiable(_boundedContextIds),
        enterpriseCapabilitySystemIds: Map<String, Set<String>>.unmodifiable(
          frozenCapMap,
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Build principal (Dialog.fullscreen 2 colonnes)
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Dialog.fullscreen(
      key: const ValueKey('systems-services-fullscreen-dialog'),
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
    final bcCount = _boundedContextIds.length;
    final capCount = _allRealizedCapIds().length;
    final fnCount = _serviceFunctions.length;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 12, 14),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: colors.primaryContainer.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              iconForApplicatifKind(_kind),
              size: 20,
              color: colors.onPrimaryContainer,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.existing == null
                      ? 'Nouvel applicatif'
                      : 'Modifier « ${widget.existing!.name} »',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${_activeDomain.name} · '
                  '$bcCount Bounded Context${bcCount > 1 ? 's' : ''} · '
                  '$capCount Business Capabilit${capCount > 1 ? 'ies' : 'y'} · '
                  '$fnCount fonction${fnCount > 1 ? 's' : ''} applicative${fnCount > 1 ? 's' : ''}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                  overflow: TextOverflow.ellipsis,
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
    final directLinks = _totalDirectLinksCount();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(
        children: [
          if (directLinks > 0)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.verified_outlined,
                  size: 16,
                  color: colors.primary,
                ),
                const SizedBox(width: 6),
                Text(
                  '$directLinks liaison${directLinks > 1 ? 's' : ''} ArchiMate fonction → capability',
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
            key: const ValueKey('systems-services-dialog-save-btn'),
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
                label: Text('BC (${_boundedContextIds.length})'),
                icon: const Icon(Icons.workspaces_outline, size: 16),
              ),
              ButtonSegment<int>(
                value: 2,
                label: Text('Capabilities (${_allRealizedCapIds().length})'),
                icon: const Icon(Icons.grid_view_rounded, size: 16),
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
              _buildBusinessCapabilitiesTab(context),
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
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            if (widget.existing == null &&
                widget.selectableDomains != null &&
                widget.selectableDomains!.length > 1)
              DropdownButtonFormField<String>(
                key: const ValueKey('systems-services-dialog-domain'),
                initialValue: _activeDomain.id,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Domaine applicatif *',
                ),
                items: [
                  for (final dom in widget.selectableDomains!)
                    DropdownMenuItem<String>(
                      value: dom.id,
                      child: Text(
                        '${dom.name} (${dom.domainCode})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (val) {
                  if (val == null) return;
                  final next = widget.selectableDomains!
                      .where((d) => d.id == val)
                      .firstOrNull;
                  if (next == null || next.id == _activeDomain.id) return;
                  setState(() {
                    _activeDomain = next;
                    _boundedContextIds.clear();
                    _duplicateError = null;
                    if (!_kind.isOffTheShelf && _techStackId == null) {
                      _techStackId = next.techStackId;
                    }
                  });
                },
              ),
            DropdownButtonFormField<DomainSystemKind>(
              key: const ValueKey('systems-services-dialog-kind'),
              initialValue: _kind,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Catégorie *'),
              items: [
                for (final kind in DomainSystemKind.values)
                  DropdownMenuItem(
                    value: kind,
                    child: Row(
                      children: [
                        Icon(iconForApplicatifKind(kind), size: 17),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            kind.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
              onChanged: (val) {
                if (val == null) return;
                setState(() {
                  _kind = val;
                  if (_kind.isOffTheShelf) {
                    _techStackId = null;
                  }
                });
              },
            ),
            if (_kind.isOffTheShelf)
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  switch (_kind) {
                    DomainSystemKind.externalApp =>
                      'Cette application externe sera proposée comme système externe Rose pâle (`EXT-*`) dans l’Event Storming.',
                    DomainSystemKind.dataStore =>
                      'Cette brique de données / stockage (PostgreSQL, MongoDB, Redis, S3…) sera projetée en Base/Cache dans le Modèle C4 et utilisable en `EXT-*`.',
                    DomainSystemKind.messaging =>
                      'Ce broker / bus / gateway (Kafka, RabbitMQ, NATS, Kong…) sera projeté en Message Broker dans le Modèle C4 et utilisable en `EXT-*`.',
                    _ =>
                      'Cet outil open-source (Keycloak, Camunda, Grafana…) pourra être importé comme système externe (`EXT-*`) dans l’Event Storming.',
                  },
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            TextFormField(
              key: const ValueKey('systems-services-dialog-name'),
              controller: _nameCtrl,
              decoration: InputDecoration(
                labelText: 'Nom affiché *',
                hintText: switch (_kind) {
                  DomainSystemKind.externalApp => 'Stripe Paiement',
                  DomainSystemKind.openSourceTool => 'Keycloak IAM',
                  DomainSystemKind.dataStore => 'MongoDB Partenaires',
                  DomainSystemKind.messaging => 'Apache Kafka Event Bus',
                  DomainSystemKind.webFront => 'Portail Client Web',
                  DomainSystemKind.mobileApp => 'App Mobile Boutique',
                  DomainSystemKind.bff => 'BFF Mobile Checkout',
                  DomainSystemKind.microservice => 'Service Commandes',
                  DomainSystemKind.monolith => 'Cœur ERP Commandes',
                  DomainSystemKind.worker => 'CLI Batch Réconciliation',
                },
              ),
              validator: (val) => (val?.trim().length ?? 0) < 2
                  ? 'Le nom doit contenir au moins 2 caractères.'
                  : null,
              onChanged: (val) {
                if (!_codeManuallyEdited && val.trim().isNotEmpty) {
                  _codeCtrl.text = SystemsServicesAiAgent.normalizeKebabCode(
                    val,
                  );
                }
              },
            ),
            TextFormField(
              key: const ValueKey('systems-services-dialog-code'),
              controller: _codeCtrl,
              decoration: InputDecoration(
                labelText: 'Code technique (kebab-case) *',
                hintText: switch (_kind) {
                  DomainSystemKind.openSourceTool => 'keycloak-iam',
                  DomainSystemKind.dataStore => 'mongodb-partners',
                  DomainSystemKind.messaging => 'kafka-event-bus',
                  DomainSystemKind.worker => 'cli-batch-reconciliation',
                  _ => 'stripe-psp',
                },
                errorText: _duplicateError,
              ),
              validator: _validateCode,
              onChanged: (_) {
                _codeManuallyEdited = true;
                if (_duplicateError != null) {
                  setState(() => _duplicateError = null);
                }
              },
            ),
            TextFormField(
              key: const ValueKey('systems-services-dialog-vendor'),
              controller: _vendorCtrl,
              decoration: InputDecoration(
                labelText: switch (_kind) {
                  DomainSystemKind.externalApp =>
                    'Fournisseur / Éditeur tiers (ex. Stripe, SendGrid, SAP)',
                  DomainSystemKind.openSourceTool =>
                    'Projet / Communauté / Licence (ex. Apache 2.0, MIT)',
                  DomainSystemKind.dataStore =>
                    'Moteur / Hébergement / Licence (ex. MongoDB Atlas, PostgreSQL 16)',
                  DomainSystemKind.messaging =>
                    'Produit / Protocole / Licence (ex. Apache Kafka, RabbitMQ, Kong)',
                  _ => 'Éditeur / Équipe responsable (optionnel)',
                },
                hintText: switch (_kind) {
                  DomainSystemKind.externalApp => 'Stripe',
                  DomainSystemKind.openSourceTool => 'Apache 2.0',
                  DomainSystemKind.dataStore => 'MongoDB 7 / Atlas',
                  DomainSystemKind.messaging => 'Apache Kafka',
                  _ => '',
                },
              ),
            ),
            if (!_kind.isOffTheShelf && widget.catalog.techStacks.isNotEmpty)
              DropdownButtonFormField<String?>(
                key: const ValueKey('systems-services-dialog-stack'),
                initialValue: _techStackId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Stack technique (optionnel)',
                ),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('Aucune stack spécifique'),
                  ),
                  for (final stack in widget.catalog.techStacks)
                    DropdownMenuItem<String?>(
                      value: stack.id,
                      child: Text(
                        '${stack.name} (${stack.code})',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (val) => setState(() => _techStackId = val),
              ),
            TextFormField(
              key: const ValueKey('systems-services-dialog-description'),
              controller: _descCtrl,
              minLines: 3,
              maxLines: 6,
              decoration: const InputDecoration(
                labelText: 'Description / Responsabilité',
                alignLabelWithHint: true,
              ),
            ),
            SwitchListTile(
              key: const ValueKey('systems-services-dialog-active'),
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text('Actif'),
              value: _isActive,
              onChanged: (val) => setState(() => _isActive = val),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Colonne droite : Onglets Bounded Contexts & Business Capabilities
  // ---------------------------------------------------------------------------

  Widget _buildAssociationsPane(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final realizedCount = _allRealizedCapIds().length;
    final hasSuggestedBcs = _suggestedDomainBcsToLink().isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TabBar(
          controller: _assocTabController,
          tabs: [
            Tab(
              key: const ValueKey('systems-services-tab-bc'),
              child: _ServiceTabBadgeTitle(
                icon: Icons.workspaces_outline,
                label: 'Bounded Contexts',
                count: _boundedContextIds.length,
                hasAttention: hasSuggestedBcs,
                badgeColor: colors.primaryContainer,
                badgeTextColor: colors.onPrimaryContainer,
              ),
            ),
            Tab(
              key: const ValueKey('systems-services-tab-capabilities'),
              child: _ServiceTabBadgeTitle(
                icon: Icons.grid_view_rounded,
                label: 'Business Capabilities',
                count: realizedCount,
                hasAttention: false,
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
              _buildBusinessCapabilitiesTab(context),
            ],
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Onglet 1 : Bounded Contexts du domaine
  // ---------------------------------------------------------------------------

  Widget _buildBoundedContextsTab(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final domainBcs = widget.catalog.boundedContextsForDomain(_activeDomain.id);

    if (domainBcs.isEmpty) {
      return _buildCenteredHint(
        context,
        icon: Icons.workspaces_outline,
        title: 'Aucun Bounded Context dans « ${_activeDomain.name} »',
        subtitle:
            'Déclarez des Bounded Contexts dans l’étape 2 pour les rattacher à cet applicatif.',
      );
    }

    final q = _bcSearchQuery.trim().toLowerCase();
    final filtered = <BoundedContext>[
      for (final bc in domainBcs)
        if (!_bcOnlySelected || _boundedContextIds.contains(bc.id))
          if (q.isEmpty ||
              bc.name.toLowerCase().contains(q) ||
              bc.code.toLowerCase().contains(q) ||
              bc.ownerTeam.toLowerCase().contains(q) ||
              bc.description.toLowerCase().contains(q))
            bc,
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    final selectedBcs = <BoundedContext>[
      for (final bc in domainBcs)
        if (_boundedContextIds.contains(bc.id)) bc,
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (selectedBcs.isNotEmpty)
          _buildSelectedStrip(
            context,
            title: 'Rattachés (${selectedBcs.length})',
            clearKey: const ValueKey('systems-services-bc-clear-btn'),
            onClearAll: () => setState(() => _boundedContextIds.clear()),
            chips: [
              for (final bc in selectedBcs)
                InputChip(
                  key: ValueKey('systems-services-bc-selected-${bc.id}'),
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  avatar: CircleAvatar(
                    radius: 5,
                    backgroundColor: strategicTypeColor(
                      bc.strategicType,
                      colors,
                    ),
                  ),
                  label: Text(bc.name),
                  onDeleted: () =>
                      setState(() => _boundedContextIds.remove(bc.id)),
                ),
            ],
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              TextField(
                key: const ValueKey('systems-services-bc-search'),
                controller: _bcSearchCtrl,
                decoration: InputDecoration(
                  isDense: true,
                  hintText:
                      'Rechercher un Bounded Context du domaine (nom, code, équipe)…',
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
                children: [
                  FilterChip(
                    key: const ValueKey('systems-services-bc-only-selected'),
                    visualDensity: VisualDensity.compact,
                    label: Text('Sélectionnés (${_boundedContextIds.length})'),
                    selected: _bcOnlySelected,
                    onSelected: (v) => setState(() => _bcOnlySelected = v),
                  ),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: filtered.isEmpty
              ? _buildCenteredHint(
                  context,
                  icon: Icons.filter_list_off,
                  title: 'Aucun Bounded Context ne correspond aux filtres.',
                  actionLabel: 'Réinitialiser les filtres',
                  onAction: () {
                    _bcSearchCtrl.clear();
                    setState(() {
                      _bcSearchQuery = '';
                      _bcOnlySelected = false;
                    });
                  },
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 4),
                  itemBuilder: (context, index) {
                    final bc = filtered[index];
                    final selected = _boundedContextIds.contains(bc.id);
                    final typeColor = strategicTypeColor(
                      bc.strategicType,
                      colors,
                    );
                    final capCount = _capCountForBc(bc);
                    final meta = <String>[
                      if (bc.ownerTeam.trim().isNotEmpty) bc.ownerTeam.trim(),
                      if (capCount > 0)
                        '$capCount Business Capabilit${capCount > 1 ? 'ies' : 'y'}',
                    ];

                    return Material(
                      color: selected
                          ? colors.primaryContainer.withValues(alpha: 0.28)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                      child: InkWell(
                        key: ValueKey('systems-services-dialog-bc-${bc.id}'),
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => setState(() {
                          if (selected) {
                            _boundedContextIds.remove(bc.id);
                          } else {
                            _boundedContextIds.add(bc.id);
                          }
                        }),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 8,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width: 32,
                                height: 24,
                                child: Checkbox(
                                  value: selected,
                                  visualDensity: VisualDensity.compact,
                                  onChanged: (v) => setState(() {
                                    if (v ?? false) {
                                      _boundedContextIds.add(bc.id);
                                    } else {
                                      _boundedContextIds.remove(bc.id);
                                    }
                                  }),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            bc.name,
                                            style: theme.textTheme.bodyMedium
                                                ?.copyWith(
                                                  fontWeight: selected
                                                      ? FontWeight.w600
                                                      : FontWeight.w500,
                                                ),
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        _PillTag(
                                          label: bc.strategicType.label,
                                          background: typeColor.withValues(
                                            alpha: 0.14,
                                          ),
                                          foreground: typeColor,
                                          borderColor: typeColor.withValues(
                                            alpha: 0.35,
                                          ),
                                        ),
                                      ],
                                    ),
                                    if (meta.isNotEmpty) ...[
                                      const SizedBox(height: 2),
                                      Text(
                                        meta.join(' · '),
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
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
                  },
                ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Onglet 2 : Business Capabilities (via Fonctions applicatives — ArchiMate)
  // ---------------------------------------------------------------------------

  Widget _buildBusinessCapabilitiesTab(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final allCaps = _activeEnterpriseCaps;
    final functions = _serviceFunctions;

    if (allCaps.isEmpty) {
      return _buildCenteredHint(
        context,
        icon: Icons.grid_view_rounded,
        title: 'Aucune Business Capability dans le catalogue',
        subtitle:
            'Déclarez vos Business Capabilities dans la Capability Map (étape 1) pour y affecter les fonctions de cet applicatif.',
      );
    }

    final inheritedViaBc = _inheritedCapIdsViaBcs();
    final realizedIds = _allRealizedCapIds();
    final realizedCaps = <EnterpriseCapability>[
      for (final cap in allCaps)
        if (realizedIds.contains(cap.id)) cap,
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    // Cas où l'applicatif ne porte encore aucune fonction applicative.
    if (functions.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            key: const ValueKey('systems-services-no-functions-banner'),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: colors.surfaceContainerLow,
              border: Border(
                bottom: BorderSide(
                  color: colors.outlineVariant.withValues(alpha: 0.6),
                ),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline, size: 18, color: colors.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    widget.existing == null
                        ? 'Enregistrez d’abord cet applicatif puis ajoutez ses Fonctions applicatives pour créer des liens ArchiMate Realization directs vers les Business Capabilities.'
                        : 'En mode ArchiMate, la réalisation directe d’une Business Capability passe par les Fonctions applicatives de cet applicatif. Ajoutez des fonctions dans l’atelier « Fonctions applicatives » ou rattachez un Bounded Context dans l’onglet précédent.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: realizedCaps.isEmpty
                ? _buildCenteredHint(
                    context,
                    icon: Icons.extension_outlined,
                    title: 'Aucune Business Capability rattachée',
                    subtitle:
                        'Rattachez un Bounded Context réalisant des capabilities ou ajoutez des fonctions applicatives sur cet applicatif.',
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: realizedCaps.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (context, index) {
                      final cap = realizedCaps[index];
                      final typeColor = strategicTypeColor(
                        cap.strategicType,
                        colors,
                      );
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: colors.outlineVariant.withValues(alpha: 0.7),
                          ),
                          color: colors.surfaceContainerLow,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.grid_view_rounded,
                              size: 16,
                              color: typeColor,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                cap.name,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            _PillTag(
                              label: 'Via BC',
                              background: colors.primaryContainer,
                              foreground: colors.onPrimaryContainer,
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      );
    }

    final suggestedBcs = _suggestedDomainBcsToLink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Bandeau synthétique des Business Capabilities réalisées
        if (realizedCaps.isNotEmpty)
          _buildSelectedStrip(
            context,
            title: 'Capabilities réalisées (${realizedCaps.length})',
            clearKey: _totalDirectLinksCount() > 0
                ? const ValueKey('systems-services-cap-clear-direct-btn')
                : null,
            clearLabel: 'Effacer liens directs',
            onClearAll: _totalDirectLinksCount() > 0
                ? () => setState(() => _capToSysCapIds.clear())
                : null,
            chips: [
              for (final cap in realizedCaps)
                () {
                  final directCount = _capToSysCapIds[cap.id]?.length ?? 0;
                  final viaBc = inheritedViaBc.contains(cap.id);
                  final label = directCount > 0
                      ? '${cap.name} ($directCount fn.)'
                      : '${cap.name} (Via BC)';
                  return InputChip(
                    key: ValueKey('systems-services-cap-summary-${cap.id}'),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    avatar: Icon(
                      directCount > 0
                          ? Icons.verified_outlined
                          : Icons.grid_view_rounded,
                      size: 14,
                      color: strategicTypeColor(cap.strategicType, colors),
                    ),
                    label: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 260),
                      child: Text(label, overflow: TextOverflow.ellipsis),
                    ),
                    tooltip: viaBc && directCount > 0
                        ? '${cap.name} · $directCount fonction(s) + Bounded Context'
                        : label,
                    onDeleted: directCount > 0
                        ? () => _setAllFunctionsForCap(cap.id, false)
                        : null,
                  );
                }(),
            ],
          ),
        // Barre de recherche, filtres et sélecteur de vue (Par Capability / Par Fonction)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              TextField(
                key: const ValueKey('systems-services-cap-search'),
                controller: _capSearchCtrl,
                decoration: InputDecoration(
                  isDense: true,
                  hintText:
                      'Rechercher une Business Capability ou une fonction de cet applicatif…',
                  prefixIcon: const Icon(Icons.search, size: 18),
                  suffixIcon: _capSearchQuery.isNotEmpty
                      ? IconButton(
                          tooltip: 'Effacer la recherche',
                          icon: const Icon(Icons.close, size: 16),
                          onPressed: () {
                            _capSearchCtrl.clear();
                            setState(() => _capSearchQuery = '');
                          },
                        )
                      : null,
                  border: const OutlineInputBorder(),
                ),
                onChanged: (v) => setState(() => _capSearchQuery = v),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      FilterChip(
                        key: const ValueKey('systems-services-cap-only-linked'),
                        visualDensity: VisualDensity.compact,
                        label: Text('Liées (${realizedCaps.length})'),
                        selected: _capOnlyLinked,
                        onSelected: (v) => setState(() => _capOnlyLinked = v),
                      ),
                      if (_boundedContextIds.isNotEmpty)
                        FilterChip(
                          key: const ValueKey('systems-services-cap-only-bc'),
                          visualDensity: VisualDensity.compact,
                          label: const Text('BC liés uniquement'),
                          selected: _capOnlyLinkedBcs,
                          onSelected: (v) =>
                              setState(() => _capOnlyLinkedBcs = v),
                        ),
                    ],
                  ),
                  SegmentedButton<_ServiceCapabilityViewMode>(
                    key: const ValueKey('systems-services-cap-view-mode'),
                    style: SegmentedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    segments: const [
                      ButtonSegment<_ServiceCapabilityViewMode>(
                        value: _ServiceCapabilityViewMode.byCapability,
                        label: Text('Par Capability'),
                        icon: Icon(Icons.grid_view_rounded, size: 14),
                      ),
                      ButtonSegment<_ServiceCapabilityViewMode>(
                        value: _ServiceCapabilityViewMode.byFunction,
                        label: Text('Par Fonction'),
                        icon: Icon(Icons.extension_outlined, size: 14),
                      ),
                    ],
                    selected: <_ServiceCapabilityViewMode>{_capViewMode},
                    onSelectionChanged: (s) =>
                        setState(() => _capViewMode = s.first),
                  ),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: _capViewMode == _ServiceCapabilityViewMode.byCapability
              ? _buildByCapabilityList(
                  context,
                  allCaps: allCaps,
                  functions: functions,
                  inheritedViaBc: inheritedViaBc,
                )
              : _buildByFunctionList(
                  context,
                  allCaps: allCaps,
                  functions: functions,
                  inheritedViaBc: inheritedViaBc,
                ),
        ),
        if (suggestedBcs.isNotEmpty)
          _buildSuggestDomainBcBanner(context, suggestedBcs),
      ],
    );
  }

  Widget _buildByCapabilityList(
    BuildContext context, {
    required List<EnterpriseCapability> allCaps,
    required List<SystemCapability> functions,
    required Set<String> inheritedViaBc,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final q = _capSearchQuery.trim().toLowerCase();
    final ordered = _orderedEnterpriseCaps(allCaps);
    final fnById = <String, SystemCapability>{
      for (final fn in functions) fn.id: fn,
    };

    final visible = ordered.where((row) {
      final cap = row.cap;
      final directIds = _capToSysCapIds[cap.id] ?? const <String>{};
      final viaBc = inheritedViaBc.contains(cap.id);
      if (_capOnlyLinked && directIds.isEmpty && !viaBc) return false;
      if (_capOnlyLinkedBcs && _boundedContextIds.isNotEmpty && !viaBc) {
        return false;
      }
      if (q.isEmpty) return true;
      if (cap.name.toLowerCase().contains(q) ||
          cap.code.toLowerCase().contains(q) ||
          cap.description.toLowerCase().contains(q)) {
        return true;
      }
      return functions.any(
        (fn) =>
            fn.name.toLowerCase().contains(q) ||
            fn.code.toLowerCase().contains(q),
      );
    }).toList();

    if (visible.isEmpty) {
      return _buildCenteredHint(
        context,
        icon: Icons.filter_list_off,
        title: 'Aucune Business Capability ne correspond aux filtres.',
        actionLabel: 'Réinitialiser les filtres',
        onAction: () {
          _capSearchCtrl.clear();
          setState(() {
            _capSearchQuery = '';
            _capOnlyLinked = false;
            _capOnlyLinkedBcs = false;
          });
        },
      );
    }

    return ListView.builder(
      key: const ValueKey('systems-services-cap-list'),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      itemCount: visible.length,
      itemBuilder: (context, index) {
        final row = visible[index];
        final cap = row.cap;
        final directIds = _capToSysCapIds[cap.id] ?? const <String>{};
        final viaBc = inheritedViaBc.contains(cap.id);
        final isExpanded = _expandedCapIds.contains(cap.id);
        final typeColor = strategicTypeColor(cap.strategicType, colors);
        final allLinked =
            functions.isNotEmpty && directIds.length == functions.length;

        // Fonctions filtrées si la recherche cible des fonctions.
        final matchingFunctions = q.isEmpty ||
                cap.name.toLowerCase().contains(q) ||
                cap.code.toLowerCase().contains(q)
            ? functions
            : functions
                  .where(
                    (fn) =>
                        fn.name.toLowerCase().contains(q) ||
                        fn.code.toLowerCase().contains(q),
                  )
                  .toList();

        return Padding(
          padding: EdgeInsets.only(left: row.isChild ? 18 : 0, bottom: 8),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: directIds.isNotEmpty
                    ? colors.primary.withValues(alpha: 0.45)
                    : viaBc
                    ? colors.secondary.withValues(alpha: 0.35)
                    : colors.outlineVariant.withValues(alpha: 0.7),
              ),
              color: directIds.isNotEmpty
                  ? colors.primaryContainer.withValues(alpha: 0.14)
                  : colors.surfaceContainerLow.withValues(alpha: 0.5),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                InkWell(
                  key: ValueKey('systems-services-cap-card-${cap.id}'),
                  borderRadius: BorderRadius.vertical(
                    top: const Radius.circular(10),
                    bottom: isExpanded
                        ? Radius.zero
                        : const Radius.circular(10),
                  ),
                  onTap: () => setState(() {
                    if (isExpanded) {
                      _expandedCapIds.remove(cap.id);
                    } else {
                      _expandedCapIds.add(cap.id);
                    }
                  }),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Icon(
                              isExpanded
                                  ? Icons.expand_more
                                  : Icons.chevron_right,
                              size: 18,
                              color: colors.onSurfaceVariant,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  if (row.isChild)
                                    Text(
                                      'L2',
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            color: colors.onSurfaceVariant,
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                  Text(
                                    cap.name,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  _PillTag(
                                    label: cap.strategicType.label,
                                    background: typeColor.withValues(
                                      alpha: 0.14,
                                    ),
                                    foreground: typeColor,
                                    borderColor: typeColor.withValues(
                                      alpha: 0.35,
                                    ),
                                  ),
                                  if (viaBc)
                                    _PillTag(
                                      label: 'Via BC',
                                      background: colors.secondaryContainer,
                                      foreground: colors.onSecondaryContainer,
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '${directIds.length}/${functions.length} fn.',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: directIds.isNotEmpty
                                    ? colors.primary
                                    : colors.onSurfaceVariant,
                                fontWeight: directIds.isNotEmpty
                                    ? FontWeight.w700
                                    : FontWeight.normal,
                              ),
                            ),
                            const SizedBox(width: 4),
                            TextButton(
                              key: ValueKey(
                                'systems-services-cap-toggle-all-${cap.id}',
                              ),
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                                minimumSize: const Size(0, 28),
                              ),
                              onPressed: () =>
                                  _setAllFunctionsForCap(cap.id, !allLinked),
                              child: Text(
                                allLinked ? 'Tout délier' : 'Tout lier',
                              ),
                            ),
                          ],
                        ),
                        // Aperçu direct des fonctions liées lorsque replié
                        if (!isExpanded && directIds.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Padding(
                            padding: const EdgeInsets.only(left: 24),
                            child: Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                for (final fnId in directIds)
                                  if (fnById[fnId] != null)
                                    InputChip(
                                      visualDensity: VisualDensity.compact,
                                      materialTapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                      label: ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          maxWidth: 260,
                                        ),
                                        child: Text(
                                          fnById[fnId]!.name,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      onDeleted: () =>
                                          _toggleLink(cap.id, fnId, false),
                                    ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                if (isExpanded) ...[
                  const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.all(6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final fn in matchingFunctions)
                          _buildFunctionCheckTile(
                            context,
                            capId: cap.id,
                            fn: fn,
                            checked: directIds.contains(fn.id),
                            colors: colors,
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildFunctionCheckTile(
    BuildContext context, {
    required String capId,
    required SystemCapability fn,
    required bool checked,
    required ColorScheme colors,
  }) {
    final theme = Theme.of(context);
    return Material(
      color: checked
          ? colors.secondaryContainer.withValues(alpha: 0.35)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        key: ValueKey('systems-services-cap-fn-$capId-${fn.id}'),
        borderRadius: BorderRadius.circular(6),
        onTap: () => _toggleLink(capId, fn.id, !checked),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 32,
                height: 24,
                child: Checkbox(
                  value: checked,
                  visualDensity: VisualDensity.compact,
                  onChanged: (v) => _toggleLink(capId, fn.id, v ?? false),
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      fn.name,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: checked
                            ? FontWeight.w600
                            : FontWeight.normal,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (fn.code.trim().isNotEmpty ||
                        fn.description.trim().isNotEmpty)
                      Text(
                        <String>[
                          if (fn.code.trim().isNotEmpty) fn.code.trim(),
                          if (fn.description.trim().isNotEmpty)
                            fn.description.trim(),
                        ].join(' · '),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildByFunctionList(
    BuildContext context, {
    required List<EnterpriseCapability> allCaps,
    required List<SystemCapability> functions,
    required Set<String> inheritedViaBc,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final q = _capSearchQuery.trim().toLowerCase();
    final orderedCaps = _orderedEnterpriseCaps(allCaps);
    final capById = <String, EnterpriseCapability>{
      for (final c in allCaps) c.id: c,
    };

    final visibleFunctions = functions.where((fn) {
      final linkedCapIds = <String>{
        for (final e in _capToSysCapIds.entries)
          if (e.value.contains(fn.id)) e.key,
      };
      if (_capOnlyLinked && linkedCapIds.isEmpty) return false;
      if (q.isEmpty) return true;
      if (fn.name.toLowerCase().contains(q) ||
          fn.code.toLowerCase().contains(q) ||
          fn.description.toLowerCase().contains(q)) {
        return true;
      }
      return allCaps.any(
        (c) =>
            c.name.toLowerCase().contains(q) ||
            c.code.toLowerCase().contains(q),
      );
    }).toList();

    if (visibleFunctions.isEmpty) {
      return _buildCenteredHint(
        context,
        icon: Icons.filter_list_off,
        title: 'Aucune fonction applicative ne correspond aux filtres.',
        actionLabel: 'Réinitialiser les filtres',
        onAction: () {
          _capSearchCtrl.clear();
          setState(() {
            _capSearchQuery = '';
            _capOnlyLinked = false;
            _capOnlyLinkedBcs = false;
          });
        },
      );
    }

    return ListView.builder(
      key: const ValueKey('systems-services-fn-list'),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      itemCount: visibleFunctions.length,
      itemBuilder: (context, index) {
        final fn = visibleFunctions[index];
        final linkedCapIds = <String>{
          for (final e in _capToSysCapIds.entries)
            if (e.value.contains(fn.id)) e.key,
        };
        final isExpanded = _expandedFunctionIds.contains(fn.id);

        final candidateCaps = orderedCaps.where((row) {
          if (_capOnlyLinkedBcs &&
              _boundedContextIds.isNotEmpty &&
              !inheritedViaBc.contains(row.cap.id)) {
            return false;
          }
          if (q.isEmpty ||
              fn.name.toLowerCase().contains(q) ||
              fn.code.toLowerCase().contains(q)) {
            return true;
          }
          return row.cap.name.toLowerCase().contains(q) ||
              row.cap.code.toLowerCase().contains(q);
        }).toList();

        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: linkedCapIds.isNotEmpty
                  ? colors.primary.withValues(alpha: 0.45)
                  : colors.outlineVariant.withValues(alpha: 0.7),
            ),
            color: colors.surfaceContainerLow.withValues(alpha: 0.5),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InkWell(
                key: ValueKey('systems-services-fn-card-${fn.id}'),
                borderRadius: BorderRadius.vertical(
                  top: const Radius.circular(10),
                  bottom: isExpanded
                      ? Radius.zero
                      : const Radius.circular(10),
                ),
                onTap: () => setState(() {
                  if (isExpanded) {
                    _expandedFunctionIds.remove(fn.id);
                  } else {
                    _expandedFunctionIds.add(fn.id);
                  }
                }),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Icon(
                            isExpanded
                                ? Icons.expand_more
                                : Icons.chevron_right,
                            size: 18,
                            color: colors.onSurfaceVariant,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  fn.name,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (fn.code.trim().isNotEmpty)
                                  Text(
                                    fn.code,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${linkedCapIds.length} cap.',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: linkedCapIds.isNotEmpty
                                  ? colors.primary
                                  : colors.onSurfaceVariant,
                              fontWeight: linkedCapIds.isNotEmpty
                                  ? FontWeight.w700
                                  : FontWeight.normal,
                            ),
                          ),
                        ],
                      ),
                      if (!isExpanded && linkedCapIds.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Padding(
                          padding: const EdgeInsets.only(left: 24),
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              for (final capId in linkedCapIds)
                                if (capById[capId] != null)
                                  InputChip(
                                    visualDensity: VisualDensity.compact,
                                    materialTapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    label: Text(capById[capId]!.name),
                                    onDeleted: () =>
                                        _toggleLink(capId, fn.id, false),
                                  ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              if (isExpanded) ...[
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.all(6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final row in candidateCaps)
                        () {
                          final cap = row.cap;
                          final checked = linkedCapIds.contains(cap.id);
                          final viaBc = inheritedViaBc.contains(cap.id);
                          final typeColor = strategicTypeColor(
                            cap.strategicType,
                            colors,
                          );
                          return Material(
                            color: checked
                                ? colors.secondaryContainer.withValues(
                                    alpha: 0.35,
                                  )
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(6),
                            child: InkWell(
                              key: ValueKey(
                                'systems-services-fn-cap-${fn.id}-${cap.id}',
                              ),
                              borderRadius: BorderRadius.circular(6),
                              onTap: () => _toggleLink(cap.id, fn.id, !checked),
                              child: Padding(
                                padding: EdgeInsets.fromLTRB(
                                  row.isChild ? 20 : 6,
                                  5,
                                  6,
                                  5,
                                ),
                                child: Row(
                                  children: [
                                    SizedBox(
                                      width: 32,
                                      height: 24,
                                      child: Checkbox(
                                        value: checked,
                                        visualDensity: VisualDensity.compact,
                                        onChanged: (v) => _toggleLink(
                                          cap.id,
                                          fn.id,
                                          v ?? false,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Text(
                                        cap.name,
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
                                              fontWeight: checked
                                                  ? FontWeight.w600
                                                  : FontWeight.normal,
                                            ),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    if (viaBc) ...[
                                      const SizedBox(width: 6),
                                      _PillTag(
                                        label: 'Via BC',
                                        background: colors.secondaryContainer,
                                        foreground: colors.onSecondaryContainer,
                                      ),
                                    ],
                                    const SizedBox(width: 6),
                                    _PillTag(
                                      label: cap.strategicType.label,
                                      background: typeColor.withValues(
                                        alpha: 0.14,
                                      ),
                                      foreground: typeColor,
                                      borderColor: typeColor.withValues(
                                        alpha: 0.35,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        }(),
                    ],
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildSuggestDomainBcBanner(
    BuildContext context,
    List<BoundedContext> suggestedBcs,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isSingle = suggestedBcs.length == 1;
    final message = isSingle
        ? 'Des capabilities liées appartiennent au BC « ${suggestedBcs.first.name} » (non rattaché).'
        : 'Des capabilities liées appartiennent à ${suggestedBcs.length} BC du domaine non rattachés.';

    return Container(
      key: const ValueKey('systems-services-suggest-bc-banner'),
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
          FilledButton.tonal(
            key: isSingle
                ? ValueKey('systems-services-suggest-bc-${suggestedBcs.first.id}')
                : const ValueKey('systems-services-suggest-bc-all'),
            style: FilledButton.styleFrom(visualDensity: VisualDensity.compact),
            onPressed: () => setState(() {
              for (final bc in suggestedBcs) {
                _boundedContextIds.add(bc.id);
              }
            }),
            child: Text(
              isSingle
                  ? 'Rattacher ce BC'
                  : 'Rattacher les ${suggestedBcs.length} BC',
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Sous-widgets utilitaires
  // ---------------------------------------------------------------------------

  Widget _buildSelectedStrip(
    BuildContext context, {
    required String title,
    required List<Widget> chips,
    Key? clearKey,
    String clearLabel = 'Tout effacer',
    VoidCallback? onClearAll,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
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
              if (onClearAll != null)
                TextButton(
                  key: clearKey,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(0, 26),
                  ),
                  onPressed: onClearAll,
                  child: Text(clearLabel),
                ),
            ],
          ),
          const SizedBox(height: 4),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 88),
            child: SingleChildScrollView(
              child: Wrap(spacing: 6, runSpacing: 6, children: chips),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCenteredHint(
    BuildContext context, {
    required IconData icon,
    required String title,
    String? subtitle,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [
            Icon(icon, size: 34, color: colors.outline),
            Text(
              title,
              style: theme.textTheme.titleSmall,
              textAlign: TextAlign.center,
            ),
            if (subtitle != null)
              Text(
                subtitle,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            if (actionLabel != null && onAction != null)
              OutlinedButton(onPressed: onAction, child: Text(actionLabel)),
          ],
        ),
      ),
    );
  }
}

class _ServiceTabBadgeTitle extends StatelessWidget {
  const _ServiceTabBadgeTitle({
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

class _PillTag extends StatelessWidget {
  const _PillTag({
    required this.label,
    required this.background,
    required this.foreground,
    this.borderColor,
  });

  final String label;
  final Color background;
  final Color foreground;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
        border: borderColor == null ? null : Border.all(color: borderColor!),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: foreground,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
