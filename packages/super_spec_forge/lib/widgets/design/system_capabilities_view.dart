/// Sous-page « Capabilities & Sous-capabilities » d'un système ou service,
/// ouverte depuis sa carte dans « Systèmes & Services » ([SystemCapabilitiesView]).
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shortid/shortid.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show VibeChatAttachment;

import '../../ai/systems_services_ai.dart';
import '../../models/context_map_spec.dart';
import '../../models/domain_catalog.dart';
import '../../models/spec_forge_prism.dart';
import '../../models/spec_forge_project.dart';
import '../../models/system_capability.dart';
import '../../services/capability_links_resolver.dart';
import '../../services/spec_forge_controller.dart';
import '../spec_chat_focus.dart';
import '../spec_forge_prism_scope.dart';
import '../spec_split_handle.dart';
import 'capability_ai_proposal_dialog.dart';
import 'capability_links_dialog.dart';
import 'system_capabilities_chat_pane.dart';

final RegExp _capCodePattern = RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$');

/// Atelier de gestion des Capabilities (niveau 1) et Sous-capabilities
/// (niveau 2) portées par un système/service, combinant chat IA d'Architecte
/// Capacitaire à gauche et arbre CRUD + découverte IA sélectionnable à droite.
class SystemCapabilitiesView extends StatefulWidget {
  /// Crée la vue Capabilities pour [service] dans [domain].
  const SystemCapabilitiesView({
    required this.controller,
    required this.domain,
    required this.service,
    this.onJumpToBusinessRule,
    this.onJumpToUseCase,
    this.pickAttachments,
    this.pasteAttachments,
    this.hasClipboardMedia,
    this.pasteClipboardMedia,
    super.key,
  });

  /// Contrôleur principal.
  final SpecForgeController controller;

  /// Domaine fonctionnel parent.
  final FunctionalDomain domain;

  /// Système ou service cible.
  final Microservice service;

  /// Callback de saut direct vers une Règle de gestion (Spec ou contrat Design).
  final ValueChanged<CapabilityBusinessRuleJumpTarget>? onJumpToBusinessRule;

  /// Callback de saut direct vers un Use Case Design.
  final ValueChanged<CapabilityUseCaseJumpTarget>? onJumpToUseCase;

  /// Sélecteurs optionnels de pièces jointes et presse-papiers pour le chat IA.
  final Future<List<VibeChatAttachment>> Function()? pickAttachments;
  final Future<List<VibeChatAttachment>> Function()? pasteAttachments;
  final bool Function()? hasClipboardMedia;
  final Future<List<VibeChatAttachment>> Function()? pasteClipboardMedia;

  @override
  State<SystemCapabilitiesView> createState() => _SystemCapabilitiesViewState();
}

class _SystemCapabilitiesViewState extends State<SystemCapabilitiesView> {
  static const double _defaultChatFraction = 0.34;

  final GlobalKey _splitKey = GlobalKey();
  final TextEditingController _searchCtrl = TextEditingController();
  final Set<String> _collapsedCapabilityIds = <String>{};

  double _chatFraction = _defaultChatFraction;
  double _dragOffset = SpecSplitHandle.width / 2;
  String _searchQuery = '';
  CapabilityStrategicType? _strategicFilter;
  CapabilityMaturity? _maturityFilter;
  List<SpecForgeProject> _workspaceProjects = const <SpecForgeProject>[];

  @override
  void initState() {
    super.initState();
    _workspaceProjects = widget.controller.cachedWorkspaceProjects;
    unawaited(_refreshWorkspaceProjects());
  }

  Future<void> _refreshWorkspaceProjects() async {
    try {
      final loaded = await widget.controller.loadAllWorkspaceProjects();
      if (!mounted) return;
      setState(() => _workspaceProjects = loaded);
    } on Object {
      // Dégradé silencieux : on conserve le projet actif + cache existant.
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  AuditLogEntry _buildAudit({
    required DomainAuditAction action,
    required String details,
  }) => AuditLogEntry(
    id: 'audit_${shortid.generate()}',
    recordedAt: DateTime.now().toUtc(),
    actorUsername: 'local-user',
    domainId: widget.domain.id,
    actionType: action,
    details: details,
  );

  Future<void> _saveServiceCapabilities(
    Microservice service,
    List<SystemCapability> nextCapabilities, {
    required DomainAuditAction action,
    required String auditDetails,
    List<EnterpriseCapability>? nextEnterpriseCapabilities,
  }) async {
    final currentCatalog = widget.controller.domainCatalog;
    final audit = _buildAudit(action: action, details: auditDetails);
    try {
      await widget.controller.updateDomainCatalog(
        currentCatalog.copyWith(
          microservices: [
            for (final item in currentCatalog.microservices)
              if (item.id == service.id && item.domainId == widget.domain.id)
                item.copyWith(capabilities: nextCapabilities)
              else
                item,
          ],
          enterpriseCapabilities:
              nextEnterpriseCapabilities ?? currentCatalog.enterpriseCapabilities,
          auditLog: [...currentCatalog.auditLog, audit],
          updatedAt: audit.recordedAt,
        ),
      );
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(error is FormatException ? error.message : '$error'),
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
  }

  Future<void> _openAiProposals(
    Microservice service, {
    SystemCapability? parentCapability,
  }) async {
    final selected = await showCapabilityAiProposalDialog(
      context,
      controller: widget.controller,
      domain: widget.domain,
      service: service,
      parentCapability: parentCapability,
    );
    if (selected == null || selected.isEmpty || !mounted) return;
    try {
      final applied = await widget.controller.applySystemCapabilityProposals(
        widget.domain.id,
        service.id,
        selected,
      );
      if (!mounted) return;
      if (applied.hasChanges) {
        ScaffoldMessenger.maybeOf(context)
          ?..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text('Propositions IA appliquées : ${applied.summary}'),
              behavior: SnackBarBehavior.floating,
            ),
          );
      }
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(error is FormatException ? error.message : '$error'),
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
  }

  Future<void> _editCapability(
    BuildContext context,
    DomainCatalog catalog,
    Microservice service, {
    SystemCapability? existing,
  }) async {
    final siblingSystems = catalog.microservices
        .where((s) => s.domainId == widget.domain.id && s.id != service.id)
        .toList();
    final takenCodes = service.capabilities
        .where((c) => c.id != existing?.id)
        .map((c) => c.code.toLowerCase())
        .toSet();

    final initialEnterpriseCapIds = existing == null
        ? const <String>[]
        : catalog
              .enterpriseCapabilitiesForSystemCapability(existing.id)
              .map((c) => c.id)
              .toList();

    final formResult = await showDialog<_CapabilityFormValue>(
      context: context,
      builder: (ctx) => _CapabilityFormDialog(
        isSubCapability: false,
        title: existing == null
            ? 'Nouvelle fonction applicative · ${service.name}'
            : 'Modifier la fonction applicative « ${existing.name} »',
        initialName: existing?.name ?? '',
        initialCode: existing?.code ?? '',
        initialDescription: existing?.description ?? '',
        initialStrategicType:
            existing?.strategicType ?? CapabilityStrategicType.core,
        initialMaturity: existing?.maturity ?? CapabilityMaturity.target,
        initialOwner: existing?.owner ?? '',
        initialLinkedSystemIds: existing?.linkedSystemIds ?? const <String>[],
        initialLinkedEnterpriseCapabilityIds: initialEnterpriseCapIds,
        availableEnterpriseCapabilities: catalog.enterpriseCapabilities,
        initialIsActive: existing?.isActive ?? true,
        isEditing: existing != null,
        takenCodesLower: takenCodes,
        siblingSystems: siblingSystems,
      ),
    );
    if (formResult == null || !mounted) return;

    final nextCap = SystemCapability(
      id: existing?.id ?? 'cap_${shortid.generate()}',
      code: formResult.code,
      name: formResult.name,
      description: formResult.description,
      strategicType: formResult.strategicType,
      maturity: formResult.maturity,
      owner: formResult.owner,
      linkedSystemIds: formResult.linkedSystemIds,
      linkedBusinessRuleIds: existing?.linkedBusinessRuleIds ?? const <String>[],
      linkedUseCaseIds: existing?.linkedUseCaseIds ?? const <String>[],
      subCapabilities: existing?.subCapabilities ?? const <SystemSubCapability>[],
      isActive: formResult.isActive,
    );

    final selectedEnterpriseIds = formResult.linkedEnterpriseCapabilityIds
        .toSet();
    final nextEnterpriseCaps = <EnterpriseCapability>[
      for (final ecap in catalog.enterpriseCapabilities)
        if (selectedEnterpriseIds.contains(ecap.id) &&
            !ecap.linkedSystemCapabilityIds.contains(nextCap.id))
          ecap.copyWith(
            linkedSystemCapabilityIds: [
              ...ecap.linkedSystemCapabilityIds,
              nextCap.id,
            ],
          )
        else if (!selectedEnterpriseIds.contains(ecap.id) &&
            ecap.linkedSystemCapabilityIds.contains(nextCap.id))
          ecap.copyWith(
            linkedSystemCapabilityIds: ecap.linkedSystemCapabilityIds
                .where((id) => id != nextCap.id)
                .toList(),
          )
        else
          ecap,
    ];

    final nextList = [
      for (final cap in service.capabilities)
        if (cap.id == nextCap.id) nextCap else cap,
      if (existing == null) nextCap,
    ];
    await _saveServiceCapabilities(
      service,
      nextList,
      nextEnterpriseCapabilities: nextEnterpriseCaps,
      action: existing == null
          ? DomainAuditAction.create
          : DomainAuditAction.update,
      auditDetails: existing == null
          ? 'Fonction applicative « ${nextCap.name} » (${nextCap.code}) créée sur ${service.serviceCode}.'
          : 'Fonction applicative « ${nextCap.name} » (${nextCap.code}) modifiée sur ${service.serviceCode}.',
    );
  }

  Future<void> _deleteCapability(
    BuildContext context,
    Microservice service,
    SystemCapability capability,
  ) async {
    final subCount = capability.subCapabilities.length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirmation'),
        content: Text(
          subCount > 0
              ? 'Supprimer la fonction applicative « ${capability.name} » ainsi que ses $subCount sous-fonction(s) ?'
              : 'Supprimer la fonction applicative « ${capability.name} » de « ${service.name} » ?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            key: const ValueKey('system-capabilities-confirm-delete-btn'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final currentEnterpriseCaps =
        widget.controller.domainCatalog.enterpriseCapabilities;
    final cleanedEnterpriseCaps = [
      for (final ecap in currentEnterpriseCaps)
        ecap.linkedSystemCapabilityIds.contains(capability.id)
            ? ecap.copyWith(
                linkedSystemCapabilityIds: ecap.linkedSystemCapabilityIds
                    .where((id) => id != capability.id)
                    .toList(),
              )
            : ecap,
    ];
    await _saveServiceCapabilities(
      service,
      service.capabilities.where((c) => c.id != capability.id).toList(),
      nextEnterpriseCapabilities: cleanedEnterpriseCaps,
      action: DomainAuditAction.delete,
      auditDetails:
          'Fonction applicative « ${capability.name} » (${capability.code}) supprimée de ${service.serviceCode}.',
    );
  }

  Future<void> _toggleCapabilityActive(
    Microservice service,
    SystemCapability capability,
    bool nextActive,
  ) => _saveServiceCapabilities(
    service,
    [
      for (final cap in service.capabilities)
        if (cap.id == capability.id)
          cap.copyWith(isActive: nextActive)
        else
          cap,
    ],
    action: DomainAuditAction.update,
    auditDetails:
        'Fonction applicative « ${capability.name} » ${nextActive ? 'activée' : 'désactivée'} sur ${service.serviceCode}.',
  );

  Future<void> _editSubCapability(
    BuildContext context,
    DomainCatalog catalog,
    Microservice service,
    SystemCapability parent, {
    SystemSubCapability? existing,
  }) async {
    final siblingSystems = catalog.microservices
        .where((s) => s.domainId == widget.domain.id && s.id != service.id)
        .toList();
    final takenCodes = parent.subCapabilities
        .where((s) => s.id != existing?.id)
        .map((s) => s.code.toLowerCase())
        .toSet();

    final formResult = await showDialog<_CapabilityFormValue>(
      context: context,
      builder: (ctx) => _CapabilityFormDialog(
        isSubCapability: true,
        title: existing == null
            ? 'Nouvelle sous-fonction · ${parent.name}'
            : 'Modifier la sous-fonction « ${existing.name} »',
        initialName: existing?.name ?? '',
        initialCode: existing?.code ?? '',
        initialDescription: existing?.description ?? '',
        initialStrategicType: existing?.strategicType ?? parent.strategicType,
        initialMaturity: existing?.maturity ?? parent.maturity,
        initialOwner: existing?.owner ?? parent.owner,
        initialLinkedSystemIds: existing?.linkedSystemIds ?? const <String>[],
        initialIsActive: existing?.isActive ?? true,
        isEditing: existing != null,
        takenCodesLower: takenCodes,
        siblingSystems: siblingSystems,
      ),
    );
    if (formResult == null || !mounted) return;

    final nextSub = SystemSubCapability(
      id: existing?.id ?? 'subcap_${shortid.generate()}',
      code: formResult.code,
      name: formResult.name,
      description: formResult.description,
      strategicType: formResult.strategicType,
      maturity: formResult.maturity,
      owner: formResult.owner,
      linkedSystemIds: formResult.linkedSystemIds,
      linkedBusinessRuleIds: existing?.linkedBusinessRuleIds ?? const <String>[],
      linkedUseCaseIds: existing?.linkedUseCaseIds ?? const <String>[],
      isActive: formResult.isActive,
    );

    final updatedParent = parent.copyWith(
      subCapabilities: [
        for (final sub in parent.subCapabilities)
          if (sub.id == nextSub.id) nextSub else sub,
        if (existing == null) nextSub,
      ],
    );
    _collapsedCapabilityIds.remove(parent.id);

    await _saveServiceCapabilities(
      service,
      [
        for (final cap in service.capabilities)
          if (cap.id == parent.id) updatedParent else cap,
      ],
      action: existing == null
          ? DomainAuditAction.create
          : DomainAuditAction.update,
      auditDetails: existing == null
          ? 'Sous-fonction « ${nextSub.name} » (${nextSub.code}) ajoutée dans ${parent.code} (${service.serviceCode}).'
          : 'Sous-fonction « ${nextSub.name} » (${nextSub.code}) modifiée dans ${parent.code} (${service.serviceCode}).',
    );
  }

  Future<void> _deleteSubCapability(
    BuildContext context,
    Microservice service,
    SystemCapability parent,
    SystemSubCapability sub,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirmation'),
        content: Text(
          'Supprimer la sous-fonction « ${sub.name} » de « ${parent.name} » ?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            key: const ValueKey('system-capabilities-confirm-delete-btn'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final updatedParent = parent.copyWith(
      subCapabilities: parent.subCapabilities
          .where((item) => item.id != sub.id)
          .toList(),
    );
    await _saveServiceCapabilities(
      service,
      [
        for (final cap in service.capabilities)
          if (cap.id == parent.id) updatedParent else cap,
      ],
      action: DomainAuditAction.delete,
      auditDetails:
          'Sous-fonction « ${sub.name} » (${sub.code}) supprimée de ${parent.code} (${service.serviceCode}).',
    );
  }

  Future<void> _toggleSubCapabilityActive(
    Microservice service,
    SystemCapability parent,
    SystemSubCapability sub,
    bool nextActive,
  ) {
    final updatedParent = parent.copyWith(
      subCapabilities: [
        for (final item in parent.subCapabilities)
          if (item.id == sub.id) item.copyWith(isActive: nextActive) else item,
      ],
    );
    return _saveServiceCapabilities(
      service,
      [
        for (final cap in service.capabilities)
          if (cap.id == parent.id) updatedParent else cap,
      ],
      action: DomainAuditAction.update,
      auditDetails:
          'Sous-fonction « ${sub.name} » ${nextActive ? 'activée' : 'désactivée'} sur ${service.serviceCode}.',
    );
  }

  Future<void> _openLinksDialog(
    BuildContext context,
    Microservice service,
    SystemCapability capability, {
    SystemSubCapability? subCapability,
    CapabilityLinksTab initialTab = CapabilityLinksTab.businessRules,
    bool? canEdit,
    SpecForgeInfoLevel? infoLevel,
  }) async {
    final inheritedPrism = SpecForgePrismScope.of(context);
    final effectiveCanEdit = canEdit ?? inheritedPrism.canEdit;
    final effectiveInfoLevel = infoLevel ?? inheritedPrism.infoLevel;
    final liveDomain =
        widget.controller.domainCatalog.domains
            .where((d) => d.id == widget.domain.id)
            .firstOrNull ??
        widget.domain;
    final result = await showCapabilityLinksDialog(
      context,
      controller: widget.controller,
      domain: liveDomain,
      service: service,
      capability: capability,
      subCapability: subCapability,
      initialTab: initialTab,
      initialWorkspaceProjects: _workspaceProjects,
      onJumpToBusinessRule: widget.onJumpToBusinessRule,
      onJumpToUseCase: widget.onJumpToUseCase,
      canEdit: effectiveCanEdit,
      infoLevel: effectiveInfoLevel,
      onOpenSubCapabilityLinks: (targetSub, tab) {
        if (!mounted) return;
        final freshService =
            widget.controller.domainCatalog.microservices
                .where(
                  (s) => s.id == service.id && s.domainId == widget.domain.id,
                )
                .firstOrNull ??
            service;
        final freshCap =
            freshService.capabilities
                .where((c) => c.id == capability.id)
                .firstOrNull ??
            capability;
        final freshSub =
            freshCap.subCapabilities
                .where((s) => s.id == targetSub.id)
                .firstOrNull ??
            targetSub;
        unawaited(
          _openLinksDialog(
            context,
            freshService,
            freshCap,
            subCapability: freshSub,
            initialTab: tab,
            canEdit: effectiveCanEdit,
            infoLevel: effectiveInfoLevel,
          ),
        );
      },
    );
    if (result == null || !mounted || !effectiveCanEdit) return;

    if (subCapability != null) {
      final updatedParent = capability.copyWith(
        subCapabilities: [
          for (final item in capability.subCapabilities)
            if (item.id == subCapability.id)
              item.copyWith(
                linkedBusinessRuleIds: result.linkedBusinessRuleIds,
                linkedUseCaseIds: result.linkedUseCaseIds,
              )
            else
              item,
        ],
      );
      await _saveServiceCapabilities(
        service,
        [
          for (final cap in service.capabilities)
            if (cap.id == capability.id) updatedParent else cap,
        ],
        action: DomainAuditAction.update,
        auditDetails:
            'Liens RG (${result.linkedBusinessRuleIds.length}) / Use Cases (${result.linkedUseCaseIds.length}) '
            'mis à jour sur la sous-fonction « ${subCapability.name} » (${subCapability.code}).',
      );
    } else {
      final updatedCap = capability.copyWith(
        linkedBusinessRuleIds: result.linkedBusinessRuleIds,
        linkedUseCaseIds: result.linkedUseCaseIds,
      );
      await _saveServiceCapabilities(
        service,
        [
          for (final cap in service.capabilities)
            if (cap.id == capability.id) updatedCap else cap,
        ],
        action: DomainAuditAction.update,
        auditDetails:
            'Liens RG (${result.linkedBusinessRuleIds.length}) / Use Cases (${result.linkedUseCaseIds.length}) '
            'mis à jour sur la fonction « ${capability.name} » (${capability.code}).',
      );
    }
  }

  bool _matchesCapability(
    SystemCapability cap,
    Map<String, Microservice> systemById,
    CapabilityLinksCatalog linksCatalog,
    String query,
  ) {
    final capMatchesFilters =
        (_strategicFilter == null || cap.strategicType == _strategicFilter) &&
        (_maturityFilter == null || cap.maturity == _maturityFilter);
    final anySubMatchesFilters = cap.subCapabilities.any(
      (sub) =>
          (_strategicFilter == null || sub.strategicType == _strategicFilter) &&
          (_maturityFilter == null || sub.maturity == _maturityFilter),
    );
    if (!capMatchesFilters && !anySubMatchesFilters) return false;
    if (query.isEmpty) return true;

    bool textMatches(
      String name,
      String code,
      String desc,
      String owner,
      List<String> linkedIds,
      List<String> linkedRuleIds,
      List<String> linkedUcIds,
    ) {
      if (name.toLowerCase().contains(query) ||
          code.toLowerCase().contains(query) ||
          desc.toLowerCase().contains(query) ||
          owner.toLowerCase().contains(query)) {
        return true;
      }
      for (final id in linkedIds) {
        final target = systemById[id];
        if (target != null &&
            (target.name.toLowerCase().contains(query) ||
                target.serviceCode.toLowerCase().contains(query))) {
          return true;
        }
      }
      for (final ruleId in linkedRuleIds) {
        if (ruleId.toLowerCase().contains(query)) return true;
        final opt = linksCatalog.ruleById(ruleId);
        if (opt != null &&
            (opt.rule.code.toLowerCase().contains(query) ||
                opt.rule.title.toLowerCase().contains(query))) {
          return true;
        }
      }
      for (final ucId in linkedUcIds) {
        if (ucId.toLowerCase().contains(query)) return true;
        final opt = linksCatalog.useCaseById(ucId);
        if (opt != null &&
            (opt.useCase.code.toLowerCase().contains(query) ||
                opt.useCase.name.toLowerCase().contains(query) ||
                opt.useCase.title.toLowerCase().contains(query))) {
          return true;
        }
      }
      return false;
    }

    if (textMatches(
      cap.name,
      cap.code,
      cap.description,
      cap.owner,
      cap.linkedSystemIds,
      cap.linkedBusinessRuleIds,
      cap.linkedUseCaseIds,
    )) {
      return true;
    }
    return cap.subCapabilities.any(
      (sub) => textMatches(
        sub.name,
        sub.code,
        sub.description,
        sub.owner,
        sub.linkedSystemIds,
        sub.linkedBusinessRuleIds,
        sub.linkedUseCaseIds,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) => _buildContent(context),
    );
  }

  String _capabilityFocusId(SystemCapability capability) =>
      Uri.encodeComponent(capability.id);

  // Les identifiants des sous-fonctions ne sont uniques que sous leur parent.
  String _subCapabilityFocusId(
    SystemCapability parent,
    SystemSubCapability sub,
  ) => '${_capabilityFocusId(parent)}/${Uri.encodeComponent(sub.id)}';

  Widget _buildContent(BuildContext context) {
    final catalog = widget.controller.domainCatalog;
    final liveService =
        catalog.microservices
            .where(
              (s) => s.id == widget.service.id && s.domainId == widget.domain.id,
            )
            .firstOrNull ??
        widget.service;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final prism = SpecForgePrismScope.of(context);
    final isLight = prism.infoLevel.isLight;
    final isExpert = prism.infoLevel.isExpert;
    final canEdit = prism.canEdit;
    final capabilities = liveService.capabilities;
    final subCount = liveService.totalSubCapabilitiesCount;
    final inactiveCapsCount = capabilities.where((c) => !c.isActive).length;
    final totalDistinctRg = <String>{
      for (final cap in capabilities) ...cap.aggregatedBusinessRuleIds,
    }.length;
    final totalDistinctUc = <String>{
      for (final cap in capabilities) ...cap.aggregatedUseCaseIds,
    }.length;

    return Column(
      key: ValueKey('system-capabilities-view-${liveService.id}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // En-tête du système & actions principales
        Container(
          color: colors.surfaceContainerLow,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          child: Wrap(
            spacing: 12,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.account_tree_rounded,
                    size: 22,
                    color: colors.primary,
                  ),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'Fonctions applicatives · ${liveService.name}',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Chip(
                            visualDensity: VisualDensity.compact,
                            label: Text(liveService.kind.shortLabel),
                          ),
                          if (!isLight)
                            Container(
                              key: const ValueKey(
                                'system-capabilities-header-service-code',
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: colors.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                liveService.serviceCode,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontFamily: 'monospace',
                                ),
                              ),
                            ),
                          if (isExpert)
                            Container(
                              key: const ValueKey(
                                'system-capabilities-header-service-id',
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: colors.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                'id: ${liveService.id}',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontFamily: 'monospace',
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ),
                        ],
                      ),
                      Text(
                        isExpert
                            ? '${capabilities.length} fonction(s) applicative(s) · $subCount sous-fonction(s)'
                                  '${inactiveCapsCount > 0 ? ' · $inactiveCapsCount inactive(s)' : ''}'
                                  ' · $totalDistinctRg RG · $totalDistinctUc UC'
                            : '${capabilities.length} fonction(s) applicative(s) · $subCount sous-fonction(s)',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              if (canEdit)
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    FilledButton.tonalIcon(
                      key: const ValueKey('system-capabilities-ai-propose-btn'),
                      onPressed: widget.controller.isSending
                          ? null
                          : () => _openAiProposals(liveService),
                      icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                      label: const Text('Proposer / Découvrir avec l’IA'),
                    ),
                    FilledButton.icon(
                      key: const ValueKey('system-capabilities-add-btn'),
                      onPressed: () =>
                          _editCapability(context, catalog, liveService),
                      icon: const Icon(Icons.add_rounded, size: 17),
                      label: const Text('Ajouter une fonction applicative'),
                    ),
                  ],
                ),
            ],
          ),
        ),
        const Divider(height: 1),
        // Split pane Chat IA (gauche) / Inventaire hiérarchique Capabilities (droite)
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              const dividerWidth = SpecSplitHandle.width;
              const collapsedRailWidth = 38.0;
              const minChatWidth = 260.0;
              const minWorkspaceWidth = 380.0;
              final totalWidth = constraints.maxWidth;
              final availableWidth = (totalWidth - dividerWidth).clamp(
                0.0,
                double.infinity,
              );
              final isCollapsed = _chatFraction <= 0.0;
              final chatWidth = isCollapsed
                  ? 0.0
                  : (availableWidth <= minChatWidth + minWorkspaceWidth
                        ? availableWidth * _chatFraction
                        : (availableWidth * _chatFraction).clamp(
                            minChatWidth,
                            availableWidth - minWorkspaceWidth,
                          ));

              final split = SpecChatSplitRow(
                key: _splitKey,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (isCollapsed)
                    Container(
                      key: const ValueKey('system-capabilities-chat-collapsed'),
                      width: collapsedRailWidth,
                      color: colors.surfaceContainerLow,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Column(
                        children: [
                          IconButton(
                            key: const ValueKey(
                              'system-capabilities-chat-expand-btn',
                            ),
                            visualDensity: VisualDensity.compact,
                            tooltip: 'Afficher le chat IA',
                            onPressed: () => setState(
                              () => _chatFraction = _defaultChatFraction,
                            ),
                            icon: const Icon(Icons.chevron_right_rounded),
                          ),
                          const SizedBox(height: 8),
                          Icon(
                            Icons.chat_bubble_outline_rounded,
                            size: 16,
                            color: colors.onSurfaceVariant,
                          ),
                        ],
                      ),
                    )
                  else
                    SizedBox(
                      width: chatWidth,
                      child: SystemCapabilitiesChatPane(
                        controller: widget.controller,
                        domain: widget.domain,
                        service: liveService,
                        onCollapse: () => setState(() => _chatFraction = 0.0),
                        pickAttachments: widget.pickAttachments,
                        pasteAttachments: widget.pasteAttachments,
                        hasClipboardMedia: widget.hasClipboardMedia,
                        pasteClipboardMedia: widget.pasteClipboardMedia,
                      ),
                    ),
                  SpecSplitHandle(
                    key: const ValueKey('system-capabilities-split-handle'),
                    onDoubleTap: () =>
                        setState(() => _chatFraction = _defaultChatFraction),
                    onHorizontalDragDown: (details) {
                      final box =
                          _splitKey.currentContext?.findRenderObject()
                              as RenderBox?;
                      if (box != null && !isCollapsed) {
                        final localX = box
                            .globalToLocal(details.globalPosition)
                            .dx;
                        _dragOffset = (localX - chatWidth).clamp(
                          0.0,
                          SpecSplitHandle.width,
                        );
                      } else {
                        _dragOffset = SpecSplitHandle.width / 2;
                      }
                    },
                    onHorizontalDragUpdate: (details) {
                      final box =
                          _splitKey.currentContext?.findRenderObject()
                              as RenderBox?;
                      if (box == null || availableWidth <= 0) return;
                      final localX = box
                          .globalToLocal(details.globalPosition)
                          .dx;
                      final nextWidth = localX - _dragOffset;
                      final minFrac =
                          availableWidth > minChatWidth + minWorkspaceWidth
                          ? (minChatWidth / availableWidth)
                          : 0.22;
                      final maxFrac =
                          availableWidth > minChatWidth + minWorkspaceWidth
                          ? ((availableWidth - minWorkspaceWidth) /
                                availableWidth)
                          : 0.68;
                      setState(() {
                        if (isCollapsed) {
                          if (nextWidth > 60) {
                            _chatFraction = (nextWidth / availableWidth).clamp(
                              minFrac,
                              maxFrac,
                            );
                          }
                          return;
                        }
                        if (nextWidth < 140) {
                          _chatFraction = 0.0;
                        } else {
                          _chatFraction = (nextWidth / availableWidth).clamp(
                            minFrac,
                            maxFrac,
                          );
                        }
                      });
                    },
                  ),
                  Expanded(
                    child: _buildCapabilitiesPane(
                      context,
                      catalog,
                      liveService,
                    ),
                  ),
                ],
              );
              return SpecChatFocusScope(
                scopeId: (
                  widget.controller.workspaceDirectory.path,
                  widget.controller.project?.id,
                  widget.domain.id,
                  liveService.id,
                ),
                items: {
                  for (final cap in capabilities) ...{
                    _capabilityFocusId(cap): cap.name,
                    for (final sub in cap.subCapabilities)
                      _subCapabilityFocusId(cap, sub):
                          '${cap.name} › ${sub.name}',
                  },
                },
                child: split,
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildCapabilitiesPane(
    BuildContext context,
    DomainCatalog catalog,
    Microservice service,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final prism = SpecForgePrismScope.of(context);
    final isLight = prism.infoLevel.isLight;
    final showStrategicFilters = !isLight || _strategicFilter != null;
    final showMaturityFilters = !isLight || _maturityFilter != null;
    final systemById = <String, Microservice>{
      for (final s in catalog.microservices)
        if (s.domainId == widget.domain.id) s.id: s,
    };
    final liveDomain =
        catalog.domains.where((d) => d.id == widget.domain.id).firstOrNull ??
        widget.domain;
    final linksCatalog = CapabilityLinksResolver.build(
      catalog: catalog,
      domain: liveDomain,
      service: service,
      activeProject: widget.controller.project,
      workspaceProjects: _workspaceProjects,
    );
    final query = _searchQuery.trim().toLowerCase();
    final capabilities = service.capabilities;
    final filtered = capabilities
        .where((c) => _matchesCapability(c, systemById, linksCatalog, query))
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Recherche + filtres Type stratégique & Maturité
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
          decoration: BoxDecoration(
            color: colors.surface,
            border: Border(
              bottom: BorderSide(
                color: colors.outlineVariant.withValues(alpha: 0.6),
              ),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              TextField(
                key: const ValueKey('system-capabilities-search-field'),
                controller: _searchCtrl,
                decoration: InputDecoration(
                  isDense: true,
                  prefixIcon: const Icon(Icons.search_rounded, size: 18),
                  hintText: isLight
                      ? 'Filtrer fonctions et sous-fonctions…'
                      : 'Filtrer fonctions, sous-fonctions, code, owner, RG, Use Case ou système lié…',
                  suffixIcon: _searchQuery.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Effacer la recherche',
                          icon: const Icon(Icons.clear_rounded, size: 16),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() => _searchQuery = '');
                          },
                        ),
                ),
                onChanged: (v) => setState(() => _searchQuery = v),
              ),
              if (showStrategicFilters || showMaturityFilters)
                Wrap(
                  key: const ValueKey('system-capabilities-filter-chips'),
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (showStrategicFilters) ...[
                      Text(
                        'Type :',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      FilterChip(
                        key: const ValueKey(
                          'system-capabilities-filter-type-all',
                        ),
                        visualDensity: VisualDensity.compact,
                        label: const Text('Tous'),
                        selected: _strategicFilter == null,
                        onSelected: (_) =>
                            setState(() => _strategicFilter = null),
                      ),
                      for (final type in CapabilityStrategicType.values)
                        FilterChip(
                          key: ValueKey(
                            'system-capabilities-filter-type-${type.name}',
                          ),
                          visualDensity: VisualDensity.compact,
                          label: Text(type.label),
                          selected: _strategicFilter == type,
                          onSelected: (selected) => setState(
                            () => _strategicFilter = selected ? type : null,
                          ),
                        ),
                    ],
                    if (showStrategicFilters && showMaturityFilters)
                      const SizedBox(width: 8),
                    if (showMaturityFilters) ...[
                      Text(
                        'Maturité :',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      FilterChip(
                        key: const ValueKey(
                          'system-capabilities-filter-maturity-all',
                        ),
                        visualDensity: VisualDensity.compact,
                        label: const Text('Toutes'),
                        selected: _maturityFilter == null,
                        onSelected: (_) =>
                            setState(() => _maturityFilter = null),
                      ),
                      for (final mat in CapabilityMaturity.values)
                        FilterChip(
                          key: ValueKey(
                            'system-capabilities-filter-maturity-${mat.name}',
                          ),
                          visualDensity: VisualDensity.compact,
                          label: Text(mat.shortLabel),
                          selected: _maturityFilter == mat,
                          onSelected: (selected) => setState(
                            () => _maturityFilter = selected ? mat : null,
                          ),
                        ),
                    ],
                  ],
                ),
            ],
          ),
        ),
        // Arbre des capabilities & sous-capabilities
        Expanded(
          child: capabilities.isEmpty
              ? _buildEmptyState(context, catalog, service)
              : filtered.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Aucune fonction ou sous-fonction ne correspond aux filtres actifs.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                )
              : ListView.separated(
                  key: const ValueKey('system-capabilities-list'),
                  padding: const EdgeInsets.all(16),
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) => _buildCapabilityCard(
                    context,
                    catalog,
                    service,
                    filtered[index],
                    systemById,
                    linksCatalog,
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildEmptyState(
    BuildContext context,
    DomainCatalog catalog,
    Microservice service,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final prism = SpecForgePrismScope.of(context);
    final isLight = prism.infoLevel.isLight;
    final canEdit = prism.canEdit;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 14,
            children: [
              Icon(Icons.account_tree_rounded, size: 44, color: colors.primary),
              Text(
                'Aucune fonction applicative déclarée pour « ${service.name} »',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                !canEdit
                    ? 'Passez en mode Éditeur dans le Prisme d’affichage pour ajouter ou proposer des fonctions applicatives.'
                    : isLight
                    ? 'Ajoutez les grandes fonctions et sous-fonctions portées par cet applicatif.'
                    : 'Structurez les Fonctions applicatives (Application Functions L1) et Sous-fonctions (L2) '
                          'portées par cet applicatif (classification Core / Supporting / Generic, '
                          'maturité, équipe responsable et applicatifs collaborateurs).',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              if (canEdit)
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    FilledButton.tonalIcon(
                      key: const ValueKey(
                        'system-capabilities-empty-ai-propose-btn',
                      ),
                      onPressed: widget.controller.isSending
                          ? null
                          : () => _openAiProposals(service),
                      icon: const Icon(Icons.auto_awesome_rounded, size: 17),
                      label: const Text('Découvrir & proposer avec l’IA'),
                    ),
                    FilledButton.icon(
                      key: const ValueKey('system-capabilities-empty-add-btn'),
                      onPressed: () =>
                          _editCapability(context, catalog, service),
                      icon: const Icon(Icons.add_rounded, size: 17),
                      label: const Text('Ajouter une fonction applicative'),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCapabilityCard(
    BuildContext context,
    DomainCatalog catalog,
    Microservice service,
    SystemCapability cap,
    Map<String, Microservice> systemById,
    CapabilityLinksCatalog linksCatalog,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isExpanded = !_collapsedCapabilityIds.contains(cap.id);
    final stratColor = capabilityStrategicColor(cap.strategicType, colors);
    final matColor = capabilityMaturityColor(cap.maturity, colors);

    return PrismCardExpertScope(
      toggleKey: ValueKey('prism-card-expert-syscap-${cap.id}'),
      builder: (cardCtx, expertToggle, isLocalExpert) {
        final cardPrism = SpecForgePrismScope.of(cardCtx);
        final cardIsLight = cardPrism.infoLevel.isLight;
        final cardIsExpert = cardPrism.infoLevel.isExpert;
        final cardCanEdit = cardPrism.canEdit;
        final showSubBar = cap.subCapabilities.isNotEmpty || cardCanEdit;

        return Card(
          key: ValueKey('system-capability-card-${cap.id}'),
          elevation: 0,
          margin: EdgeInsets.zero,
          color: colors.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: isLocalExpert
                  ? colors.primary.withValues(alpha: 0.65)
                  : colors.outlineVariant.withValues(alpha: 0.75),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    IconButton(
                      key: ValueKey('system-capability-toggle-${cap.id}'),
                      visualDensity: VisualDensity.compact,
                      tooltip: isExpanded ? 'Replier' : 'Déplier',
                      onPressed: () => setState(() {
                        if (isExpanded) {
                          _collapsedCapabilityIds.add(cap.id);
                        } else {
                          _collapsedCapabilityIds.remove(cap.id);
                        }
                      }),
                      icon: Icon(
                        isExpanded
                            ? Icons.expand_more_rounded
                            : Icons.chevron_right_rounded,
                        size: 20,
                      ),
                    ),
                    SpecChatFocusToggle(itemId: _capabilityFocusId(cap)),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 5,
                        children: [
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                cap.name,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: cap.isActive
                                      ? colors.onSurface
                                      : colors.onSurfaceVariant,
                                ),
                              ),
                              if (!cardIsLight) ...[
                                _pill(
                                  cardCtx,
                                  cap.code,
                                  bg: colors.surfaceContainerHighest,
                                  fg: colors.onSurface,
                                  mono: true,
                                ),
                                _pill(
                                  cardCtx,
                                  cap.strategicType.label,
                                  bg: stratColor.withValues(alpha: 0.14),
                                  fg: stratColor,
                                  bold: true,
                                ),
                                _pill(
                                  cardCtx,
                                  cap.maturity.label,
                                  bg: matColor.withValues(alpha: 0.14),
                                  fg: matColor,
                                ),
                                if (cap.owner.isNotEmpty)
                                  _pill(
                                    cardCtx,
                                    cap.owner,
                                    bg: colors.surfaceContainerHighest,
                                    fg: colors.onSurfaceVariant,
                                    icon: Icons.groups_outlined,
                                  ),
                              ],
                              if (!cap.isActive)
                                _pill(
                                  cardCtx,
                                  'Inactif',
                                  bg: colors.errorContainer.withValues(
                                    alpha: 0.5,
                                  ),
                                  fg: colors.error,
                                ),
                            ],
                          ),
                          if (cardIsExpert)
                            Text(
                              'id: ${cap.id} · code: ${cap.code}'
                              ' · ${cap.subCapabilities.length} L2'
                              ' · ${cap.linkedSystemIds.length} sys.'
                              ' · ${cap.linkedBusinessRuleIds.length} RG directs (${cap.aggregatedBusinessRuleIds.length} ∑)'
                              ' · ${cap.linkedUseCaseIds.length} UC directs (${cap.aggregatedUseCaseIds.length} ∑)'
                              ' · ${cap.isActive ? 'actif' : 'inactif'}',
                              key: ValueKey(
                                'system-capability-expert-meta-${cap.id}',
                              ),
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontFamily: 'monospace',
                                fontSize: 10,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          if (cap.description.isNotEmpty)
                            Text(
                              cap.description,
                              maxLines: cardIsLight ? 2 : null,
                              overflow: cardIsLight
                                  ? TextOverflow.ellipsis
                                  : TextOverflow.visible,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          if (!cardIsLight && cap.linkedSystemIds.isNotEmpty)
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                for (final linkedId in cap.linkedSystemIds)
                                  if (systemById[linkedId] != null)
                                    _pill(
                                      cardCtx,
                                      cardIsExpert
                                          ? '${systemById[linkedId]!.name} (${systemById[linkedId]!.serviceCode})'
                                          : '${systemById[linkedId]!.name} (${systemById[linkedId]!.kind.shortLabel})',
                                      bg: colors.secondaryContainer.withValues(
                                        alpha: 0.55,
                                      ),
                                      fg: colors.onSecondaryContainer,
                                      icon: Icons.link_rounded,
                                    ),
                              ],
                            ),
                          Builder(
                            builder: (context) {
                              final realizedBizCaps = catalog
                                  .enterpriseCapabilitiesForSystemCapability(
                                    cap.id,
                                  );
                              if (realizedBizCaps.isEmpty) {
                                return const SizedBox.shrink();
                              }
                              return Wrap(
                                key: ValueKey(
                                  'system-capability-biz-caps-${cap.id}',
                                ),
                                spacing: 6,
                                runSpacing: 4,
                                children: [
                                  for (final bcap in realizedBizCaps)
                                    _pill(
                                      cardCtx,
                                      'Réalise : ${bcap.name}',
                                      bg: colors.primaryContainer.withValues(
                                        alpha: 0.65,
                                      ),
                                      fg: colors.onPrimaryContainer,
                                      icon: Icons.grid_view_rounded,
                                    ),
                                ],
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    _buildLinkCounters(
                      cardCtx,
                      keyPrefix: 'system-capability-links-${cap.id}',
                      ruleIds: cap.hasSubCapabilities
                          ? cap.aggregatedBusinessRuleIds
                          : cap.linkedBusinessRuleIds,
                      useCaseIds: cap.hasSubCapabilities
                          ? cap.aggregatedUseCaseIds
                          : cap.linkedUseCaseIds,
                      linksCatalog: linksCatalog,
                      isAggregatedFromSubCapabilities: cap.hasSubCapabilities,
                      isLight: cardIsLight,
                      canEdit: cardCanEdit,
                      onTapRg: () => unawaited(
                        _openLinksDialog(
                          cardCtx,
                          service,
                          cap,
                          initialTab: CapabilityLinksTab.businessRules,
                          canEdit: cardCanEdit,
                          infoLevel: cardPrism.infoLevel,
                        ),
                      ),
                      onTapUc: () => unawaited(
                        _openLinksDialog(
                          cardCtx,
                          service,
                          cap,
                          initialTab: CapabilityLinksTab.useCases,
                          canEdit: cardCanEdit,
                          infoLevel: cardPrism.infoLevel,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        expertToggle,
                        if (cardCanEdit) ...[
                          Tooltip(
                            message: cap.isActive ? 'Désactiver' : 'Activer',
                            child: Switch(
                              key: ValueKey(
                                'system-capability-active-${cap.id}',
                              ),
                              value: cap.isActive,
                              onChanged: (val) =>
                                  _toggleCapabilityActive(service, cap, val),
                            ),
                          ),
                          IconButton(
                            key: ValueKey('system-capability-edit-${cap.id}'),
                            tooltip: 'Modifier ${cap.name}',
                            iconSize: 18,
                            onPressed: () => _editCapability(
                              context,
                              catalog,
                              service,
                              existing: cap,
                            ),
                            icon: const Icon(Icons.edit_outlined),
                          ),
                          IconButton(
                            key: ValueKey('system-capability-delete-${cap.id}'),
                            tooltip: 'Supprimer ${cap.name}',
                            iconSize: 18,
                            onPressed: () =>
                                _deleteCapability(context, service, cap),
                            icon: const Icon(Icons.delete_outline_rounded),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
                // Barre d'actions Sous-capabilities
                if (showSubBar)
                  Padding(
                    padding: const EdgeInsets.only(left: 36),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          'Sous-fonctions applicatives (${cap.subCapabilities.length})',
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        if (cardCanEdit) ...[
                          TextButton.icon(
                            key: ValueKey('system-capability-add-sub-${cap.id}'),
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                            ),
                            onPressed: () => _editSubCapability(
                              context,
                              catalog,
                              service,
                              cap,
                            ),
                            icon: const Icon(Icons.add_rounded, size: 15),
                            label: const Text('Sous-fonction'),
                          ),
                          TextButton.icon(
                            key: ValueKey('system-capability-ai-sub-${cap.id}'),
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                            ),
                            onPressed: widget.controller.isSending
                                ? null
                                : () => _openAiProposals(
                                    service,
                                    parentCapability: cap,
                                  ),
                            icon: const Icon(
                              Icons.auto_awesome_rounded,
                              size: 15,
                            ),
                            label: const Text('Proposer sous-fct. (IA)'),
                          ),
                        ],
                      ],
                    ),
                  ),
                if (isExpanded && cap.subCapabilities.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(left: 36),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 6,
                      children: [
                        for (final sub in cap.subCapabilities)
                          _buildSubCapabilityTile(
                            cardCtx,
                            catalog,
                            service,
                            cap,
                            sub,
                            systemById,
                            linksCatalog,
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildSubCapabilityTile(
    BuildContext context,
    DomainCatalog catalog,
    Microservice service,
    SystemCapability parent,
    SystemSubCapability sub,
    Map<String, Microservice> systemById,
    CapabilityLinksCatalog linksCatalog,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final prism = SpecForgePrismScope.of(context);
    final isLight = prism.infoLevel.isLight;
    final isExpert = prism.infoLevel.isExpert;
    final canEdit = prism.canEdit;
    final stratColor = capabilityStrategicColor(sub.strategicType, colors);
    final matColor = capabilityMaturityColor(sub.maturity, colors);

    return Container(
      key: ValueKey('system-subcapability-card-${sub.id}'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: colors.outlineVariant.withValues(alpha: 0.65),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(
              Icons.subdirectory_arrow_right_rounded,
              size: 16,
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 8),
          SpecChatFocusToggle(itemId: _subCapabilityFocusId(parent, sub)),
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
                    Text(
                      sub.name,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: sub.isActive
                            ? colors.onSurface
                            : colors.onSurfaceVariant,
                      ),
                    ),
                    if (!isLight) ...[
                      _pill(
                        context,
                        sub.code,
                        bg: colors.surfaceContainerHighest,
                        fg: colors.onSurface,
                        mono: true,
                      ),
                      _pill(
                        context,
                        sub.strategicType.label,
                        bg: stratColor.withValues(alpha: 0.14),
                        fg: stratColor,
                      ),
                      _pill(
                        context,
                        sub.maturity.shortLabel,
                        bg: matColor.withValues(alpha: 0.14),
                        fg: matColor,
                      ),
                      if (sub.owner.isNotEmpty)
                        _pill(
                          context,
                          sub.owner,
                          bg: colors.surfaceContainerHighest,
                          fg: colors.onSurfaceVariant,
                          icon: Icons.groups_outlined,
                        ),
                    ],
                    if (!sub.isActive)
                      _pill(
                        context,
                        'Inactif',
                        bg: colors.errorContainer.withValues(alpha: 0.5),
                        fg: colors.error,
                      ),
                  ],
                ),
                if (isExpert)
                  Text(
                    'id: ${sub.id} · code: ${sub.code}'
                    ' · ${sub.linkedSystemIds.length} sys.'
                    ' · ${sub.linkedBusinessRuleIds.length} RG'
                    ' · ${sub.linkedUseCaseIds.length} UC'
                    ' · ${sub.isActive ? 'actif' : 'inactif'}',
                    key: ValueKey('system-subcapability-expert-meta-${sub.id}'),
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontFamily: 'monospace',
                      fontSize: 10,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                if (sub.description.isNotEmpty)
                  Text(
                    sub.description,
                    maxLines: isLight ? 2 : null,
                    overflow: isLight
                        ? TextOverflow.ellipsis
                        : TextOverflow.visible,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                if (!isLight && sub.linkedSystemIds.isNotEmpty)
                  Wrap(
                    spacing: 5,
                    runSpacing: 4,
                    children: [
                      for (final linkedId in sub.linkedSystemIds)
                        if (systemById[linkedId] != null)
                          _pill(
                            context,
                            isExpert
                                ? '${systemById[linkedId]!.name} (${systemById[linkedId]!.serviceCode})'
                                : systemById[linkedId]!.name,
                            bg: colors.secondaryContainer.withValues(
                              alpha: 0.55,
                            ),
                            fg: colors.onSecondaryContainer,
                            icon: Icons.link_rounded,
                          ),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _buildLinkCounters(
            context,
            keyPrefix: 'system-subcapability-links-${sub.id}',
            ruleIds: sub.linkedBusinessRuleIds,
            useCaseIds: sub.linkedUseCaseIds,
            linksCatalog: linksCatalog,
            isAggregatedFromSubCapabilities: false,
            isLight: isLight,
            canEdit: canEdit,
            onTapRg: () => unawaited(
              _openLinksDialog(
                context,
                service,
                parent,
                subCapability: sub,
                initialTab: CapabilityLinksTab.businessRules,
                canEdit: canEdit,
                infoLevel: prism.infoLevel,
              ),
            ),
            onTapUc: () => unawaited(
              _openLinksDialog(
                context,
                service,
                parent,
                subCapability: sub,
                initialTab: CapabilityLinksTab.useCases,
                canEdit: canEdit,
                infoLevel: prism.infoLevel,
              ),
            ),
          ),
          if (canEdit) ...[
            const SizedBox(width: 8),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Switch(
                  key: ValueKey('system-subcapability-active-${sub.id}'),
                  value: sub.isActive,
                  onChanged: (val) =>
                      _toggleSubCapabilityActive(service, parent, sub, val),
                ),
                IconButton(
                  key: ValueKey('system-subcapability-edit-${sub.id}'),
                  tooltip: 'Modifier ${sub.name}',
                  iconSize: 17,
                  onPressed: () => _editSubCapability(
                    context,
                    catalog,
                    service,
                    parent,
                    existing: sub,
                  ),
                  icon: const Icon(Icons.edit_outlined),
                ),
                IconButton(
                  key: ValueKey('system-subcapability-delete-${sub.id}'),
                  tooltip: 'Supprimer ${sub.name}',
                  iconSize: 17,
                  onPressed: () =>
                      _deleteSubCapability(context, service, parent, sub),
                  icon: const Icon(Icons.delete_outline_rounded),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildLinkCounters(
    BuildContext context, {
    required String keyPrefix,
    required List<String> ruleIds,
    required List<String> useCaseIds,
    required CapabilityLinksCatalog linksCatalog,
    required bool isAggregatedFromSubCapabilities,
    required bool isLight,
    required bool canEdit,
    required VoidCallback onTapRg,
    required VoidCallback onTapUc,
  }) {
    final showRg = !isLight || ruleIds.isNotEmpty;
    final showUc = !isLight || useCaseIds.isNotEmpty;
    if (!showRg && !showUc) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final rgCanTap = canEdit || ruleIds.isNotEmpty;
    final ucCanTap = canEdit || useCaseIds.isNotEmpty;

    String buildRgTooltip() {
      if (!canEdit && ruleIds.isEmpty) {
        return 'Aucune règle de gestion liée';
      }
      final prefix = isAggregatedFromSubCapabilities
          ? 'RG agrégées depuis les sous-fonctions (L2) — cliquer pour consulter / ouvrir'
          : canEdit
          ? 'Règles de gestion liées — cliquer pour associer / ouvrir'
          : 'Règles de gestion liées — cliquer pour consulter / ouvrir';
      if (ruleIds.isEmpty) return prefix;
      final preview = ruleIds
          .take(6)
          .map((id) {
            final opt = linksCatalog.ruleById(id);
            return opt == null ? id : '${opt.rule.code} · ${opt.rule.title}';
          })
          .join('\n');
      final more = ruleIds.length > 6 ? '\n+${ruleIds.length - 6} autre(s)' : '';
      return '$prefix\n\n$preview$more';
    }

    String buildUcTooltip() {
      if (!canEdit && useCaseIds.isEmpty) {
        return 'Aucun Use Case Design lié';
      }
      final prefix = isAggregatedFromSubCapabilities
          ? 'Use Cases agrégés depuis les sous-fonctions (L2) — cliquer pour consulter / ouvrir'
          : canEdit
          ? 'Use Cases Design liés — cliquer pour associer / ouvrir'
          : 'Use Cases Design liés — cliquer pour consulter / ouvrir';
      if (useCaseIds.isEmpty) return prefix;
      final preview = useCaseIds
          .take(6)
          .map((id) {
            final opt = linksCatalog.useCaseById(id);
            if (opt == null) return id;
            final uc = opt.useCase;
            final label = uc.title.trim().isNotEmpty ? uc.title : uc.name;
            return uc.code.trim().isNotEmpty ? '${uc.code} · $label' : label;
          })
          .join('\n');
      final more = useCaseIds.length > 6
          ? '\n+${useCaseIds.length - 6} autre(s)'
          : '';
      return '$prefix\n\n$preview$more';
    }

    Widget counterPill({
      required Key key,
      required IconData icon,
      required String label,
      required String tooltip,
      required bool hasLinks,
      required Color accent,
      required VoidCallback? onTap,
    }) {
      final bg = hasLinks
          ? accent.withValues(
              alpha: isAggregatedFromSubCapabilities ? 0.10 : 0.16,
            )
          : colors.surfaceContainerHighest.withValues(alpha: 0.45);
      final fg = hasLinks ? accent : colors.onSurfaceVariant;
      final borderColor = hasLinks
          ? accent.withValues(
              alpha: isAggregatedFromSubCapabilities ? 0.35 : 0.45,
            )
          : colors.outlineVariant.withValues(alpha: 0.65);

      return Tooltip(
        message: tooltip,
        child: Material(
          color: bg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: BorderSide(color: borderColor),
          ),
          child: InkWell(
            key: key,
            borderRadius: BorderRadius.circular(8),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 4,
                children: [
                  Icon(icon, size: 13, color: fg),
                  Text(
                    label,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: fg,
                      fontWeight: hasLinks ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final rgLabel = isAggregatedFromSubCapabilities
        ? '∑ ${ruleIds.length} RG'
        : '${ruleIds.length} RG';
    final ucLabel = isAggregatedFromSubCapabilities
        ? '∑ ${useCaseIds.length} UC'
        : '${useCaseIds.length} UC';

    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          if (showRg)
            counterPill(
              key: ValueKey('$keyPrefix-rg'),
              icon: Icons.gavel_rounded,
              label: rgLabel,
              tooltip: buildRgTooltip(),
              hasLinks: ruleIds.isNotEmpty,
              accent: colors.tertiary,
              onTap: rgCanTap ? onTapRg : null,
            ),
          if (showUc)
            counterPill(
              key: ValueKey('$keyPrefix-uc'),
              icon: Icons.rule_folder_outlined,
              label: ucLabel,
              tooltip: buildUcTooltip(),
              hasLinks: useCaseIds.isNotEmpty,
              accent: colors.primary,
              onTap: ucCanTap ? onTapUc : null,
            ),
        ],
      ),
    );
  }

  Widget _pill(
    BuildContext context,
    String label, {
    required Color bg,
    required Color fg,
    bool mono = false,
    bool bold = false,
    IconData? icon,
  }) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(6),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 4,
      children: [
        if (icon != null) Icon(icon, size: 12, color: fg),
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            fontFamily: mono ? 'monospace' : null,
            fontWeight: bold ? FontWeight.w700 : null,
            color: fg,
          ),
        ),
      ],
    ),
  );
}

class _CapabilityFormValue {
  const _CapabilityFormValue({
    required this.name,
    required this.code,
    required this.description,
    required this.strategicType,
    required this.maturity,
    required this.owner,
    required this.linkedSystemIds,
    this.linkedEnterpriseCapabilityIds = const <String>[],
    required this.isActive,
  });

  final String name;
  final String code;
  final String description;
  final CapabilityStrategicType strategicType;
  final CapabilityMaturity maturity;
  final String owner;
  final List<String> linkedSystemIds;
  final List<String> linkedEnterpriseCapabilityIds;
  final bool isActive;
}

class _CapabilityFormDialog extends StatefulWidget {
  const _CapabilityFormDialog({
    required this.isSubCapability,
    required this.title,
    required this.initialName,
    required this.initialCode,
    required this.initialDescription,
    required this.initialStrategicType,
    required this.initialMaturity,
    required this.initialOwner,
    required this.initialLinkedSystemIds,
    this.initialLinkedEnterpriseCapabilityIds = const <String>[],
    this.availableEnterpriseCapabilities = const <EnterpriseCapability>[],
    required this.initialIsActive,
    required this.isEditing,
    required this.takenCodesLower,
    required this.siblingSystems,
  });

  final bool isSubCapability;
  final String title;
  final String initialName;
  final String initialCode;
  final String initialDescription;
  final CapabilityStrategicType initialStrategicType;
  final CapabilityMaturity initialMaturity;
  final String initialOwner;
  final List<String> initialLinkedSystemIds;
  final List<String> initialLinkedEnterpriseCapabilityIds;
  final List<EnterpriseCapability> availableEnterpriseCapabilities;
  final bool initialIsActive;
  final bool isEditing;
  final Set<String> takenCodesLower;
  final List<Microservice> siblingSystems;

  @override
  State<_CapabilityFormDialog> createState() => _CapabilityFormDialogState();
}

class _CapabilityFormDialogState extends State<_CapabilityFormDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _codeCtrl;
  late final TextEditingController _ownerCtrl;
  late final TextEditingController _descCtrl;
  late CapabilityStrategicType _strategicType;
  late CapabilityMaturity _maturity;
  late final Set<String> _linkedSystemIds;
  late final Set<String> _linkedEnterpriseCapIds;
  late bool _isActive;
  bool _codeManuallyEdited = false;
  String? _duplicateError;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.initialName);
    _codeCtrl = TextEditingController(text: widget.initialCode);
    _ownerCtrl = TextEditingController(text: widget.initialOwner);
    _descCtrl = TextEditingController(text: widget.initialDescription);
    _strategicType = widget.initialStrategicType;
    _maturity = widget.initialMaturity;
    _linkedSystemIds = Set<String>.from(widget.initialLinkedSystemIds);
    _linkedEnterpriseCapIds = Set<String>.from(
      widget.initialLinkedEnterpriseCapabilityIds,
    );
    _isActive = widget.initialIsActive;
    _codeManuallyEdited = widget.isEditing;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _codeCtrl.dispose();
    _ownerCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  String? _validateCode(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.length < 2 ||
        trimmed.length > 64 ||
        !_capCodePattern.hasMatch(trimmed)) {
      return 'Code requis en kebab-case (2 à 64 car., ex. gestion-commandes).';
    }
    return null;
  }

  void _submit() {
    setState(() => _duplicateError = null);
    if (!_formKey.currentState!.validate()) return;
    final trimmedCode = _codeCtrl.text.trim();
    if (widget.takenCodesLower.contains(trimmedCode.toLowerCase())) {
      setState(
        () => _duplicateError = 'Le code « $trimmedCode » est déjà utilisé.',
      );
      return;
    }
    Navigator.of(context).pop(
      _CapabilityFormValue(
        name: _nameCtrl.text.trim(),
        code: trimmedCode,
        description: _descCtrl.text.trim(),
        strategicType: _strategicType,
        maturity: _maturity,
        owner: _ownerCtrl.text.trim(),
        linkedSystemIds: _linkedSystemIds.toList(),
        linkedEnterpriseCapabilityIds: _linkedEnterpriseCapIds.toList(),
        isActive: _isActive,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final keyPrefix = widget.isSubCapability
        ? 'subcapability-dialog'
        : 'capability-dialog';

    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: double.maxFinite,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                TextFormField(
                  key: ValueKey('$keyPrefix-name'),
                  controller: _nameCtrl,
                  decoration: InputDecoration(
                    labelText: 'Nom *',
                    hintText: widget.isSubCapability
                        ? 'Validation du panier'
                        : 'Gestion des commandes',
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
                  key: ValueKey('$keyPrefix-code'),
                  controller: _codeCtrl,
                  decoration: InputDecoration(
                    labelText: 'Code (kebab-case) *',
                    hintText: widget.isSubCapability
                        ? 'validation-panier'
                        : 'gestion-commandes',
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
                Row(
                  spacing: 10,
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<CapabilityStrategicType>(
                        key: ValueKey('$keyPrefix-strategic-type'),
                        initialValue: _strategicType,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Type stratégique DDD',
                        ),
                        items: [
                          for (final type in CapabilityStrategicType.values)
                            DropdownMenuItem(
                              value: type,
                              child: Text(
                                '${type.label} · ${type.description}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (val) {
                          if (val != null) setState(() => _strategicType = val);
                        },
                      ),
                    ),
                    Expanded(
                      child: DropdownButtonFormField<CapabilityMaturity>(
                        key: ValueKey('$keyPrefix-maturity'),
                        initialValue: _maturity,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Maturité / Statut',
                        ),
                        items: [
                          for (final mat in CapabilityMaturity.values)
                            DropdownMenuItem(
                              value: mat,
                              child: Text(
                                mat.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (val) {
                          if (val != null) setState(() => _maturity = val);
                        },
                      ),
                    ),
                  ],
                ),
                TextFormField(
                  key: ValueKey('$keyPrefix-owner'),
                  controller: _ownerCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Responsable / Équipe métier (owner)',
                    hintText: 'Ex. Squad Checkout, Équipe Finance',
                  ),
                ),
                if (widget.siblingSystems.isNotEmpty)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 6,
                    children: [
                      Text(
                        'Applicatifs associés du domaine applicatif',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final sys in widget.siblingSystems)
                            FilterChip(
                              key: ValueKey('$keyPrefix-link-${sys.id}'),
                              visualDensity: VisualDensity.compact,
                              label: Text(
                                '${sys.name} (${sys.kind.shortLabel})',
                              ),
                              selected: _linkedSystemIds.contains(sys.id),
                              onSelected: (selected) => setState(() {
                                if (selected) {
                                  _linkedSystemIds.add(sys.id);
                                } else {
                                  _linkedSystemIds.remove(sys.id);
                                }
                              }),
                            ),
                        ],
                      ),
                    ],
                  ),
                if (!widget.isSubCapability &&
                    widget.availableEnterpriseCapabilities.isNotEmpty)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 6,
                    children: [
                      Text(
                        'Business Capabilities réalisées (ArchiMate Realization)',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Wrap(
                        key: const ValueKey('capability-dialog-biz-cap-chips'),
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final bcap
                              in widget.availableEnterpriseCapabilities)
                            FilterChip(
                              key: ValueKey('$keyPrefix-biz-cap-${bcap.id}'),
                              visualDensity: VisualDensity.compact,
                              label: Text(bcap.name),
                              selected: _linkedEnterpriseCapIds.contains(
                                bcap.id,
                              ),
                              onSelected: (selected) => setState(() {
                                if (selected) {
                                  _linkedEnterpriseCapIds.add(bcap.id);
                                } else {
                                  _linkedEnterpriseCapIds.remove(bcap.id);
                                }
                              }),
                            ),
                        ],
                      ),
                    ],
                  ),
                TextFormField(
                  key: ValueKey('$keyPrefix-description'),
                  controller: _descCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Description / Périmètre fonctionnel',
                  ),
                ),
                SwitchListTile(
                  key: ValueKey('$keyPrefix-active'),
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text('Actif'),
                  value: _isActive,
                  onChanged: (val) => setState(() => _isActive = val),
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
          key: ValueKey('$keyPrefix-save-btn'),
          onPressed: _submit,
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}
