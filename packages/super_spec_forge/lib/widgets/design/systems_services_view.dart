/// Page « Systèmes & Services » de l'espace Design, contextualisée par le
/// domaine en cours via son fil d'Ariane ([SystemsServicesView]) : chat IA
/// d'urbaniste à gauche et inventaire structuré par catégorie à droite
/// (Applications externes, Fronts Web/Mobile, BFF, Microservices, Monolithes).
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shortid/shortid.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show VibeChatAttachment;

import '../../ai/systems_services_ai.dart';
import '../../models/domain_catalog.dart';
import '../../models/spec_forge_project.dart';
import '../../services/spec_forge_controller.dart';
import '../spec_forge_glass.dart';
import '../spec_split_handle.dart';
import 'applicatif_card.dart';
import 'capability_links_dialog.dart';
import 'design_domain_breadcrumb.dart';
import 'reverse_engineering_dialog.dart';
import 'system_capabilities_view.dart';
import 'system_service_edit_dialog.dart';
import 'systems_services_chat_pane.dart';

/// Contrôleur permettant au shell parent de piloter et observer le niveau
/// courant de [SystemsServicesView] pour le bouton retour de l'`AppBar`.
class SystemsServicesNavigationController extends ChangeNotifier {
  int _level = 0;
  bool _enteredDirectlyAtCapabilities = false;
  String? _openServiceId;
  VoidCallback? _backCallback;
  Object? _owner;

  /// Niveau courant du fil d'Ariane (`0` = liste systèmes, `1` = capabilities d'un système).
  int get level => _level;

  /// Indique que la vue a été ouverte directement au niveau 1 (« Fonctions applicatives »)
  /// via [SystemsServicesView.initialServiceId], sans passer par la liste « Applicatifs ».
  /// Repasse à `false` dès que l'utilisateur revient au niveau 0.
  bool get enteredDirectlyAtCapabilities => _enteredDirectlyAtCapabilities;

  /// Identifiant de l'applicatif actuellement ouvert au niveau 1 (`null` au niveau 0).
  String? get openServiceId => _openServiceId;

  void _attach(
    Object owner,
    int level,
    VoidCallback backCallback, {
    bool enteredDirectlyAtCapabilities = false,
    String? openServiceId,
  }) {
    _owner = owner;
    _level = level;
    _enteredDirectlyAtCapabilities = level > 0 && enteredDirectlyAtCapabilities;
    _openServiceId = level > 0 ? openServiceId : null;
    _backCallback = backCallback;
  }

  void _detach(Object owner) {
    if (_owner != owner) return;
    _owner = null;
    _backCallback = null;
    _level = 0;
    _enteredDirectlyAtCapabilities = false;
    _openServiceId = null;
  }

  void _updateLevel(
    int level, {
    bool? enteredDirectlyAtCapabilities,
    String? openServiceId,
  }) {
    final nextDirect = level > 0
        ? (enteredDirectlyAtCapabilities ?? _enteredDirectlyAtCapabilities)
        : false;
    final nextServiceId = level > 0 ? (openServiceId ?? _openServiceId) : null;
    if (_level == level &&
        _enteredDirectlyAtCapabilities == nextDirect &&
        _openServiceId == nextServiceId) {
      return;
    }
    _level = level;
    _enteredDirectlyAtCapabilities = nextDirect;
    _openServiceId = nextServiceId;
    notifyListeners();
  }

  void _notifyLevelChanged() {
    notifyListeners();
  }

  /// Réinitialise le niveau mémorisé sans notifier.
  void reset() {
    _level = 0;
    _enteredDirectlyAtCapabilities = false;
    _openServiceId = null;
  }

  /// Remonte d'un niveau dans [SystemsServicesView], ou revient à la rubrique du menu
  /// si l'écran est déjà au niveau 0.
  void goBack() {
    _backCallback?.call();
  }
}

/// Vue Design « Systèmes & Services » permettant de définir, par domaine, la
/// liste des applications externes et Tools openSource (aidant l'Event Storming
/// `EXT-*`), des fronts (Web, App Mobile), des BFF, des (micro)services et des
/// monolithes.
class SystemsServicesView extends StatefulWidget {
  /// Crée la page à partir des domaines du catalogue actif de [controller].
  const SystemsServicesView({
    required this.controller,
    required this.onBack,
    required this.onManageDomains,
    this.initialDomainId,
    this.initialServiceId,
    this.onDomainChanged,
    this.onOpenEventStorming,
    this.onOpenAdr,
    this.onJumpToBusinessRule,
    this.onJumpToUseCase,
    this.navigationController,
    this.pickAttachments,
    this.pasteAttachments,
    this.hasClipboardMedia,
    this.pasteClipboardMedia,
    super.key,
  });

  /// Contrôleur principal portant le catalogue des domaines et le projet actif.
  final SpecForgeController controller;

  /// Revient à la rubrique du menu.
  final VoidCallback onBack;

  /// Ouvre la gestion des domaines lorsqu'aucun domaine n'est défini.
  final VoidCallback onManageDomains;

  /// Identifiant optionnel du domaine sélectionné à l'ouverture de la vue.
  final String? initialDomainId;

  /// Identifiant optionnel de l'applicatif dont les Fonctions applicatives
  /// doivent être ouvertes directement à l'affichage de la vue (niveau 1).
  final String? initialServiceId;

  /// Notifie le parent lorsqu'un autre domaine est sélectionné.
  final ValueChanged<String?>? onDomainChanged;

  /// Callback optionnelle ouvrant directement l'étape Event Storming du projet Spec actif.
  final VoidCallback? onOpenEventStorming;

  /// Callback optionnelle ouvrant l'atelier ADR ciblé sur [domainId] et [adrId].
  final void Function(String domainId, String? adrId)? onOpenAdr;

  /// Callback optionnelle de saut vers une Règle de gestion (Spec ou contrat Design).
  final ValueChanged<CapabilityBusinessRuleJumpTarget>? onJumpToBusinessRule;

  /// Callback optionnelle de saut vers un Use Case Design.
  final ValueChanged<CapabilityUseCaseJumpTarget>? onJumpToUseCase;

  /// Contrôleur optionnel exposant le niveau courant (0 = systèmes, 1 = capabilities) à l'`AppBar`.
  final SystemsServicesNavigationController? navigationController;

  /// Sélecteurs optionnels de pièces jointes et presse-papiers pour le chat IA.
  final Future<List<VibeChatAttachment>> Function()? pickAttachments;
  final Future<List<VibeChatAttachment>> Function()? pasteAttachments;
  final bool Function()? hasClipboardMedia;
  final Future<List<VibeChatAttachment>> Function()? pasteClipboardMedia;

  @override
  State<SystemsServicesView> createState() => _SystemsServicesViewState();
}

class _SystemsServicesViewState extends State<SystemsServicesView> {
  static const double _defaultChatFraction = 0.36;

  final GlobalKey _splitKey = GlobalKey();
  final TextEditingController _searchCtrl = TextEditingController();
  late final PageController _pages;
  double _chatFraction = _defaultChatFraction;
  double _dragOffset = SpecSplitHandle.width / 2;
  String? _selectedDomainId;
  bool _allDomainsMode = false;
  final Set<String> _focusedServiceIds = <String>{};
  String? _openServiceId;
  int _level = 0;
  bool _enteredDirectlyAtCapabilities = false;
  String _searchQuery = '';

  Microservice? _resolveInitialService(String? serviceId) {
    if (serviceId == null || serviceId.isEmpty) return null;
    final match = widget.controller.domainCatalog.microservices
        .where((s) => s.id == serviceId)
        .firstOrNull;
    if (match == null) return null;
    if (_selectedDomainId != null && match.domainId != _selectedDomainId) {
      return null;
    }
    return match;
  }

  @override
  void initState() {
    super.initState();
    _selectedDomainId = widget.initialDomainId;
    final initialService = _resolveInitialService(widget.initialServiceId);
    if (initialService != null) {
      _selectedDomainId ??= initialService.domainId;
      _openServiceId = initialService.id;
      _level = 1;
      _enteredDirectlyAtCapabilities = true;
    }
    _pages = PageController(initialPage: _level);
    widget.navigationController?._attach(
      this,
      _level,
      _handleBackFromShell,
      enteredDirectlyAtCapabilities: _enteredDirectlyAtCapabilities,
      openServiceId: _openServiceId,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final selected = _resolveSelectedDomain();
      if (selected != null) {
        widget.onDomainChanged?.call(selected.id);
      }
      if (_level > 0) {
        widget.navigationController?._notifyLevelChanged();
      }
    });
  }

  @override
  void didUpdateWidget(SystemsServicesView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.navigationController != widget.navigationController) {
      oldWidget.navigationController?._detach(this);
      widget.navigationController?._attach(
        this,
        _level,
        _handleBackFromShell,
        enteredDirectlyAtCapabilities: _enteredDirectlyAtCapabilities,
        openServiceId: _openServiceId,
      );
    }
    final domainChanged =
        widget.initialDomainId != null &&
        widget.initialDomainId != oldWidget.initialDomainId;
    final serviceChanged =
        widget.initialServiceId != oldWidget.initialServiceId;
    if (domainChanged || serviceChanged) {
      if (domainChanged) {
        _selectedDomainId = widget.initialDomainId;
      }
      final nextService = _resolveInitialService(widget.initialServiceId);
      if (nextService != null) {
        _selectedDomainId ??= nextService.domainId;
        _level = 1;
        _openServiceId = nextService.id;
        _enteredDirectlyAtCapabilities = true;
      } else {
        _level = 0;
        _openServiceId = null;
        _enteredDirectlyAtCapabilities = false;
      }
      widget.navigationController?._attach(
        this,
        _level,
        _handleBackFromShell,
        enteredDirectlyAtCapabilities: _enteredDirectlyAtCapabilities,
        openServiceId: _openServiceId,
      );
      if (_pages.hasClients) {
        _pages.jumpToPage(_level);
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        widget.navigationController?._notifyLevelChanged();
      });
    }
  }

  @override
  void dispose() {
    widget.navigationController?._detach(this);
    _pages.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _handleBackFromShell() {
    _goTo(_level - 1);
  }

  void _goTo(int level, {String? serviceId}) {
    if (level < 0) return widget.onBack();
    setState(() {
      _level = level;
      if (level == 0) {
        _openServiceId = null;
        _enteredDirectlyAtCapabilities = false;
      } else if (serviceId != null) {
        _openServiceId = serviceId;
      }
    });
    widget.navigationController?._updateLevel(
      level,
      enteredDirectlyAtCapabilities: _enteredDirectlyAtCapabilities,
      openServiceId: _openServiceId,
    );
    if (_pages.hasClients) {
      unawaited(
        _pages.animateToPage(
          level,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
        ),
      );
    }
  }

  void _openServiceCapabilities(Microservice service) {
    _goTo(1, serviceId: service.id);
  }

  FunctionalDomain? _resolveSelectedDomain() {
    final domains = widget.controller.domainCatalog.domains;
    final effectiveId =
        _selectedDomainId ?? widget.controller.activeDesignDomainId;
    return domains.where((d) => d.id == effectiveId).firstOrNull ??
        domains.firstOrNull;
  }

  void _selectDomain(FunctionalDomain domain) {
    final changed = domain.id != _selectedDomainId || _allDomainsMode;
    if (!changed && widget.controller.activeDesignDomainId == domain.id) {
      return;
    }
    if (changed && _pages.hasClients) {
      _pages.jumpToPage(0);
    }
    final domainSvcIds = widget.controller.domainCatalog.microservices
        .where((s) => s.domainId == domain.id)
        .map((s) => s.id)
        .toSet();
    setState(() {
      _allDomainsMode = false;
      _selectedDomainId = domain.id;
      _focusedServiceIds.removeWhere((id) => !domainSvcIds.contains(id));
      if (changed) {
        _level = 0;
        _openServiceId = null;
        _enteredDirectlyAtCapabilities = false;
      }
    });
    if (changed) {
      widget.navigationController?._updateLevel(
        0,
        enteredDirectlyAtCapabilities: false,
        openServiceId: null,
      );
    }
    widget.controller.setActiveDesignDomainId(domain.id);
    widget.onDomainChanged?.call(domain.id);
  }

  void _selectAllDomains() {
    if (_allDomainsMode && _level == 0) return;
    if (_pages.hasClients) {
      _pages.jumpToPage(0);
    }
    setState(() {
      _allDomainsMode = true;
      _level = 0;
      _openServiceId = null;
      _enteredDirectlyAtCapabilities = false;
    });
    widget.navigationController?._updateLevel(
      0,
      enteredDirectlyAtCapabilities: false,
      openServiceId: null,
    );
  }

  void _toggleFocusedService(String serviceId) {
    setState(() {
      if (!_focusedServiceIds.add(serviceId)) {
        _focusedServiceIds.remove(serviceId);
      }
    });
  }

  void _removeFocusedService(String serviceId) {
    if (!_focusedServiceIds.contains(serviceId)) return;
    setState(() => _focusedServiceIds.remove(serviceId));
  }

  void _clearFocusedServices() {
    if (_focusedServiceIds.isEmpty) return;
    setState(() => _focusedServiceIds.clear());
  }

  Future<void> _saveCatalog(DomainCatalog next) async {
    try {
      await widget.controller.updateDomainCatalog(next);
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

  AuditLogEntry _buildAudit(
    String domainId, {
    required DomainAuditAction action,
    required String details,
  }) => AuditLogEntry(
    id: 'audit_${shortid.generate()}',
    recordedAt: DateTime.now().toUtc(),
    actorUsername: 'local-user',
    domainId: domainId,
    actionType: action,
    details: details,
  );

  void _triggerDiscoverWithAi(
    FunctionalDomain? domain,
    SpecForgeProject? project,
    List<String> focusedServiceIds,
  ) {
    if (widget.controller.isSending) return;
    if (_chatFraction <= 0) {
      setState(() => _chatFraction = _defaultChatFraction);
    }
    final scopeId = domain?.id ?? SystemsServicesAiAgent.allDomainsScopeId;
    final scopeText = domain == null
        ? 'l’ensemble des domaines applicatifs du workspace'
        : 'le domaine applicatif « ${domain.name} » (${domain.domainCode})';
    final prompt = project == null
        ? 'Analyse $scopeText et ses contrats, '
              'puis propose la liste structurée des applications externes et Tools openSource (pour l’Event Storming EXT-*), '
              'des fronts (Web, App Mobile), BFF éventuels et (micro)services ou application monolithique.'
        : 'À partir du projet actif « ${project.name} » (vision, cahier d’exigence, Event Storming, écrans UX) '
              'et de $scopeText, cartographie les applications externes et Tools openSource (pour alimenter les post-its EXT-*), '
              'les fronts Web & Mobile, les BFF et les (micro)services ou monolithes.';
    unawaited(
      widget.controller.sendSystemsServicesMessage(
        scopeId,
        prompt,
        focusedServiceIds: focusedServiceIds,
      ),
    );
  }

  Future<void> _toggleActive(
    DomainCatalog catalog,
    FunctionalDomain domain,
    Microservice service,
    bool nextActive,
  ) async {
    final updated = service.copyWith(isActive: nextActive);
    final audit = _buildAudit(
      domain.id,
      action: DomainAuditAction.update,
      details:
          '${service.kind.shortLabel} « ${service.name} » ${nextActive ? 'activé' : 'désactivé'}.',
    );
    await _saveCatalog(
      catalog.copyWith(
        microservices: [
          for (final item in catalog.microservices)
            if (item.id == service.id) updated else item,
        ],
        auditLog: [...catalog.auditLog, audit],
        updatedAt: audit.recordedAt,
      ),
    );
  }

  Future<void> _deleteSystemService(
    BuildContext context,
    DomainCatalog catalog,
    FunctionalDomain domain,
    Microservice service,
  ) async {
    final boundConfigs = catalog.configurationEntries
        .where((c) => c.microserviceId == service.id)
        .length;
    if (boundConfigs > 0) {
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'Suppression impossible : $boundConfigs entrée(s) de configuration d’environnement ciblent « ${service.name} ».',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirmation'),
        content: Text(
          'Supprimer « ${service.name} » (${service.kind.label}) du domaine applicatif « ${domain.name} » ?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            key: const ValueKey('systems-services-confirm-delete-btn'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final audit = _buildAudit(
      domain.id,
      action: DomainAuditAction.delete,
      details: '${service.kind.label} « ${service.name} » supprimé.',
    );
    if (_openServiceId == service.id && _level > 0) {
      _goTo(0);
    }
    _focusedServiceIds.remove(service.id);
    await _saveCatalog(
      catalog
          .withoutService(service.id)
          .copyWith(
            auditLog: [...catalog.auditLog, audit],
            updatedAt: audit.recordedAt,
          ),
    );
  }

  Future<void> _editSystemService(
    BuildContext context,
    DomainCatalog catalog,
    FunctionalDomain domain, {
    Microservice? existing,
    DomainSystemKind? defaultKind,
    List<FunctionalDomain>? selectableDomains,
  }) async {
    final result = await showSystemServiceEditDialog(
      context: context,
      catalog: catalog,
      domain: domain,
      existing: existing,
      defaultKind: defaultKind,
      selectableDomains: selectableDomains,
    );
    if (result == null || !mounted) return;

    final service = result.service;
    final targetDomainId = service.domainId;
    final current = widget.controller.domainCatalog;
    final exists = current.microservices.any((s) => s.id == service.id);
    final audit = _buildAudit(
      targetDomainId,
      action: exists ? DomainAuditAction.update : DomainAuditAction.create,
      details: exists
          ? '${service.kind.label} « ${service.name} » modifié.'
          : '${service.kind.label} « ${service.name} » créé.',
    );
    await _saveCatalog(
      current.copyWith(
        microservices: [
          for (final item in current.microservices)
            if (item.id == service.id) service else item,
          if (!exists) service,
        ],
        boundedContexts: result.applyBoundedContexts(
          current.boundedContexts,
          domainId: targetDomainId,
        ),
        enterpriseCapabilities: result.applyEnterpriseCapabilities(
          current.enterpriseCapabilities,
        ),
        auditLog: [...current.auditLog, audit],
        updatedAt: audit.recordedAt,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final catalog = widget.controller.domainCatalog;
        final domains = catalog.domains;
        final selected = _resolveSelectedDomain();
        final isAllDomains = _allDomainsMode && domains.isNotEmpty;
        final activeDomain = isAllDomains ? null : selected;
        final visibleSystems = isAllDomains
            ? catalog.microservices
            : (selected == null
                  ? const <Microservice>[]
                  : catalog.microservices
                        .where((s) => s.domainId == selected.id)
                        .toList());
        final openedService = _level >= 1 && _openServiceId != null
            ? visibleSystems
                  .where((s) => s.id == _openServiceId)
                  .firstOrNull
            : null;
        final openedServiceDomain = openedService == null
            ? null
            : domains
                  .where((d) => d.id == openedService.domainId)
                  .firstOrNull;
        final effectiveLevel =
            openedService != null && openedServiceDomain != null ? 1 : 0;

        return Column(
          key: const ValueKey('systems-services-view'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DesignDomainBreadcrumbBar(
              domains: domains,
              selectedDomain: selected,
              allDomainsSelected: isAllDomains,
              onAllDomainsSelected: domains.isNotEmpty
                  ? _selectAllDomains
                  : null,
              onDomainSelected: _selectDomain,
              segments: [
                DesignBreadcrumbSegment(
                  key: const ValueKey('systems-services-crumb'),
                  label: 'Applicatifs',
                  isParent: effectiveLevel > 0,
                  onTap: effectiveLevel > 0 ? () => _goTo(0) : null,
                ),
                if (openedService != null) ...[
                  DesignBreadcrumbSegment(
                    key: const ValueKey('systems-services-service-crumb'),
                    label: openedService.name,
                    icon: iconForApplicatifKind(openedService.kind),
                    badge: openedService.kind.shortLabel,
                    isParent: true,
                    tooltip: 'Changer d’applicatif',
                    menuOptions: [
                      for (final item in visibleSystems)
                        DesignBreadcrumbMenuOption(
                          key: ValueKey(
                            'systems-services-crumb-option-${item.id}',
                          ),
                          label: item.name,
                          icon: iconForApplicatifKind(item.kind),
                          tooltip: '${item.name} (${item.serviceCode})',
                          selected: item.id == openedService.id,
                          onSelected: () {
                            setState(() => _openServiceId = item.id);
                            widget.navigationController?._updateLevel(
                              _level,
                              enteredDirectlyAtCapabilities:
                                  _enteredDirectlyAtCapabilities,
                              openServiceId: item.id,
                            );
                          },
                        ),
                    ],
                  ),
                  const DesignBreadcrumbSegment(
                    key: ValueKey('systems-services-capabilities-crumb'),
                    label: 'Fonctions applicatives',
                    icon: Icons.account_tree_rounded,
                    isAccent: true,
                  ),
                ],
              ],
            ),
            Expanded(
              child: domains.isEmpty || (selected == null && !isAllDomains)
                  ? _buildEmptyDomainsState(context)
                  : PageView(
                      controller: _pages,
                      physics: const NeverScrollableScrollPhysics(),
                      children: [
                        _buildDomainWorkspace(
                          context,
                          catalog,
                          activeDomain,
                          fallbackDomain: selected ?? domains.first,
                        ),
                        openedService == null || openedServiceDomain == null
                            ? const SizedBox.shrink()
                            : SystemCapabilitiesView(
                                key: ValueKey(
                                  '${openedServiceDomain.id}:${openedService.id}',
                                ),
                                controller: widget.controller,
                                domain: openedServiceDomain,
                                service: openedService,
                                onJumpToBusinessRule:
                                    widget.onJumpToBusinessRule,
                                onJumpToUseCase: widget.onJumpToUseCase,
                                pickAttachments: widget.pickAttachments,
                                pasteAttachments: widget.pasteAttachments,
                                hasClipboardMedia: widget.hasClipboardMedia,
                                pasteClipboardMedia: widget.pasteClipboardMedia,
                              ),
                      ],
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildEmptyDomainsState(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 12,
          children: [
            Icon(Icons.apps_rounded, size: 42, color: colors.outline),
            Text(
              'Aucun domaine applicatif défini.\nCréez d’abord un domaine applicatif pour inventorier ses applications externes, fronts, BFF et services.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            FilledButton.tonalIcon(
              key: const ValueKey('systems-services-manage-domains-btn'),
              onPressed: widget.onManageDomains,
              icon: const Icon(Icons.domain_rounded),
              label: const Text('Gestion des domaines applicatifs'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDomainWorkspace(
    BuildContext context,
    DomainCatalog catalog,
    FunctionalDomain? domain, {
    required FunctionalDomain fallbackDomain,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final project = widget.controller.project;
    final scopeId = domain?.id ?? SystemsServicesAiAgent.allDomainsScopeId;
    final activeFilters = widget.controller.systemsServicesActiveFilters(
      scopeId,
    );
    final singleActiveFilter =
        activeFilters.length == 1 ? activeFilters.first : null;
    final scopedSystems = domain == null
        ? catalog.microservices
        : catalog.microservices.where((s) => s.domainId == domain.id).toList();
    final focusedServices = _focusedServiceIds.isEmpty
        ? const <Microservice>[]
        : scopedSystems
              .where((s) => _focusedServiceIds.contains(s.id))
              .toList();
    final focusedServiceIds = [for (final s in focusedServices) s.id];

    final externalCount = scopedSystems.where((s) => s.kind.isExternal).length;
    final infraCount = scopedSystems
        .where((s) => s.kind.isInfrastructure)
        .length;
    final frontCount = scopedSystems.where((s) => s.kind.isFrontend).length;
    final backendCount = scopedSystems.where((s) => s.kind.isBackend).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // En-tête du domaine (ou de tous les domaines)
        Container(
          color: SpecForgeGlass.fill(colors),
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
                  Icon(Icons.apps_rounded, size: 22, color: colors.primary),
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
                            'Applicatifs',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Chip(
                            key: const ValueKey(
                              'systems-services-active-domain-chip',
                            ),
                            visualDensity: VisualDensity.compact,
                            avatar: Icon(
                              domain == null
                                  ? Icons.public_rounded
                                  : Icons.domain_rounded,
                              size: 15,
                            ),
                            label: Text(
                              domain == null
                                  ? 'Tous les domaines (${catalog.domains.length})'
                                  : '${domain.name} (${domain.domainCode})',
                            ),
                          ),
                          if (catalog.domains.length > 1)
                            FilterChip(
                              key: const ValueKey(
                                'systems-services-all-domains-toggle',
                              ),
                              visualDensity: VisualDensity.compact,
                              avatar: const Icon(
                                Icons.public_rounded,
                                size: 15,
                              ),
                              label: const Text('Tous les domaines'),
                              selected: domain == null,
                              onSelected: (all) {
                                if (all) {
                                  _selectAllDomains();
                                } else {
                                  _selectDomain(fallbackDomain);
                                }
                              },
                            ),
                          if (domain != null && !domain.isActive)
                            Chip(
                              visualDensity: VisualDensity.compact,
                              label: const Text('Inactif'),
                              backgroundColor: colors.errorContainer,
                            ),
                        ],
                      ),
                      Text(
                        '$frontCount front(s) Web/Mobile · '
                        '$backendCount backend(s) / worker(s) · '
                        '$infraCount donnée(s) / infra · '
                        '$externalCount app(s) externe(s) (EXT-*)',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (project != null && widget.onOpenEventStorming != null)
                    OutlinedButton.icon(
                      key: const ValueKey(
                        'systems-services-open-event-storming-btn',
                      ),
                      onPressed: widget.onOpenEventStorming,
                      icon: const Icon(Icons.bolt_rounded, size: 16),
                      label: const Text('Event Storming'),
                    ),
                  FilledButton.tonalIcon(
                    key: const ValueKey('systems-services-ai-generate-btn'),
                    onPressed: widget.controller.isSending
                        ? null
                        : () => _triggerDiscoverWithAi(
                            domain,
                            project,
                            focusedServiceIds,
                          ),
                    icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                    label: const Text('Découvrir via l’IA'),
                  ),
                  OutlinedButton.icon(
                    key: const ValueKey(
                      'systems-services-reverse-engineering-btn',
                    ),
                    onPressed: () => showReverseEngineeringDialog(
                      context,
                      controller: widget.controller,
                    ),
                    icon: const Icon(Icons.manage_search_rounded, size: 16),
                    label: const Text('Reverse engineering'),
                  ),
                  FilledButton.icon(
                    key: const ValueKey('systems-services-add-btn'),
                    onPressed: () => _editSystemService(
                      context,
                      catalog,
                      domain ?? fallbackDomain,
                      defaultKind: singleActiveFilter,
                      selectableDomains: domain == null
                          ? catalog.domains
                          : null,
                    ),
                    icon: const Icon(Icons.add_rounded, size: 17),
                    label: Text(
                      singleActiveFilter == null
                          ? 'Ajouter'
                          : 'Ajouter (${singleActiveFilter.shortLabel})',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        // Split pane Chat IA (gauche) / Inventaire structuré (droite)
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

              return SpecChatSplitRow(
                key: _splitKey,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (isCollapsed)
                    Container(
                      key: const ValueKey('systems-services-chat-collapsed'),
                      width: collapsedRailWidth,
                      color: SpecForgeGlass.fill(colors),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Column(
                        children: [
                          IconButton(
                            key: const ValueKey(
                              'systems-services-chat-expand-btn',
                            ),
                            visualDensity: VisualDensity.compact,
                            tooltip: 'Afficher l’assistant IA',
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
                      child: SystemsServicesChatPane(
                        controller: widget.controller,
                        domain: domain,
                        activeFilterKinds: activeFilters,
                        focusedServices: focusedServices,
                        onRemoveFocusedService: _removeFocusedService,
                        onClearFocusedServices: _clearFocusedServices,
                        onCollapse: () => setState(() => _chatFraction = 0.0),
                        pickAttachments: widget.pickAttachments,
                        pasteAttachments: widget.pasteAttachments,
                        hasClipboardMedia: widget.hasClipboardMedia,
                        pasteClipboardMedia: widget.pasteClipboardMedia,
                      ),
                    ),
                  SpecSplitHandle(
                    key: const ValueKey('systems-services-split-handle'),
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
                    child: _buildSystemsPane(
                      context,
                      catalog,
                      domain,
                      fallbackDomain: fallbackDomain,
                      scopeId: scopeId,
                      scopedSystems: scopedSystems,
                      activeFilters: activeFilters,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildSystemsPane(
    BuildContext context,
    DomainCatalog catalog,
    FunctionalDomain? domain, {
    required FunctionalDomain fallbackDomain,
    required String scopeId,
    required List<Microservice> scopedSystems,
    required Set<DomainSystemKind> activeFilters,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final query = _searchQuery.trim().toLowerCase();
    final domainsById = <String, FunctionalDomain>{
      for (final d in catalog.domains) d.id: d,
    };

    final countByKind = <DomainSystemKind, int>{
      for (final kind in DomainSystemKind.values)
        kind: scopedSystems.where((s) => s.kind == kind).length,
    };
    final countByFamily = <DomainSystemFamily, int>{
      for (final family in DomainSystemFamily.values)
        family: scopedSystems.where((s) => s.kind.family == family).length,
    };

    final filtered = scopedSystems.where((s) {
      if (activeFilters.isNotEmpty && !activeFilters.contains(s.kind)) {
        return false;
      }
      if (query.isEmpty) return true;
      final svcDom = domainsById[s.domainId];
      return s.name.toLowerCase().contains(query) ||
          s.serviceCode.toLowerCase().contains(query) ||
          s.vendor.toLowerCase().contains(query) ||
          s.description.toLowerCase().contains(query) ||
          s.kind.label.toLowerCase().contains(query) ||
          (domain == null &&
              svcDom != null &&
              (svcDom.name.toLowerCase().contains(query) ||
                  svcDom.domainCode.toLowerCase().contains(query)));
    }).toList()..sort((a, b) => a.name.compareTo(b.name));

    final visibleKinds = activeFilters.isNotEmpty
        ? DomainSystemKind.values.where(activeFilters.contains).toList()
        : DomainSystemKind.values;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Barre de recherche et puces de filtrage multi-sélection par famille et catégorie
        Container(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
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
            spacing: 6,
            children: [
              // Recherche + raccourcis rapides par famille sur la même ligne
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 280,
                    child: TextField(
                      key: const ValueKey('systems-services-search-field'),
                      controller: _searchCtrl,
                      decoration: InputDecoration(
                        isDense: true,
                        prefixIcon: const Icon(Icons.search_rounded, size: 18),
                        hintText: domain == null
                            ? 'Filtrer par nom, code, domaine, fournisseur…'
                            : 'Filtrer par nom, code, fournisseur ou description…',
                        suffixIcon: _searchQuery.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Effacer le filtre',
                                icon: const Icon(Icons.clear_rounded, size: 16),
                                onPressed: () {
                                  _searchCtrl.clear();
                                  setState(() => _searchQuery = '');
                                },
                              ),
                      ),
                      onChanged: (v) => setState(() => _searchQuery = v),
                    ),
                  ),
                  FilterChip(
                    key: const ValueKey('systems-services-filter-all'),
                    visualDensity: VisualDensity.compact,
                    label: Text('Tous (${scopedSystems.length})'),
                    selected: activeFilters.isEmpty,
                    onSelected: (_) => widget.controller
                        .setSystemsServicesActiveFilters(
                          scopeId,
                          const <DomainSystemKind>{},
                        ),
                  ),
                  for (final family in DomainSystemFamily.values)
                    FilterChip(
                      key: ValueKey('systems-services-family-${family.name}'),
                      visualDensity: VisualDensity.compact,
                      label: Text(
                        '${family.shortLabel} (${countByFamily[family] ?? 0})',
                      ),
                      tooltip:
                          'Basculer toute la famille ${family.label} (multi-sélection)',
                      selected:
                          activeFilters.isNotEmpty &&
                          family.kinds.every(activeFilters.contains),
                      onSelected: (_) => widget.controller
                          .toggleSystemsServicesFamilyFilter(scopeId, family),
                    ),
                  if (activeFilters.isNotEmpty)
                    TextButton.icon(
                      key: const ValueKey('systems-services-filter-clear'),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () => widget.controller
                          .setSystemsServicesActiveFilters(
                            scopeId,
                            const <DomainSystemKind>{},
                          ),
                      icon: const Icon(Icons.filter_alt_off_outlined, size: 15),
                      label: Text('Effacer (${activeFilters.length})'),
                    ),
                ],
              ),
              // Puces multi-sélection par catégorie fine
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final kind in DomainSystemKind.values)
                    FilterChip(
                      key: ValueKey('systems-services-filter-${kind.name}'),
                      visualDensity: VisualDensity.compact,
                      avatar: Icon(iconForApplicatifKind(kind), size: 15),
                      label: Text(
                        '${kind.shortLabel} (${countByKind[kind] ?? 0})',
                      ),
                      selected: activeFilters.contains(kind),
                      onSelected: (_) => widget.controller
                          .toggleSystemsServicesFilter(scopeId, kind),
                    ),
                ],
              ),
            ],
          ),
        ),

        // Liste structurée par catégorie
        Expanded(
          child: scopedSystems.isEmpty
              ? _buildEmptyDomainSystems(
                  context,
                  catalog,
                  domain,
                  fallbackDomain: fallbackDomain,
                )
              : filtered.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Aucun applicatif ne correspond au filtre actif.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                )
              : ListView(
                  key: const ValueKey('systems-services-list'),
                  padding: const EdgeInsets.all(16),
                  children: [
                    for (final kind in visibleKinds)
                      if (filtered.any((s) => s.kind == kind)) ...[
                        _buildKindSectionHeader(
                          context,
                          catalog,
                          domain,
                          fallbackDomain: fallbackDomain,
                          kind: kind,
                          count: filtered.where((s) => s.kind == kind).length,
                        ),
                        const SizedBox(height: 8),
                        for (final service in filtered.where(
                          (s) => s.kind == kind,
                        ))
                          () {
                            final svcDomain =
                                domainsById[service.domainId] ?? fallbackDomain;
                            return ApplicatifCard(
                              key: ValueKey(
                                'systems-services-card-${service.id}',
                              ),
                              catalog: catalog,
                              domain: svcDomain,
                              service: service,
                              adrCatalog: widget.controller.adrCatalog,
                              keyPrefix: 'systems-services',
                              variant: ApplicatifCardVariant.compact,
                              isSelected: _focusedServiceIds.contains(
                                service.id,
                              ),
                              onToggleSelect: () =>
                                  _toggleFocusedService(service.id),
                              showDomainBadge: domain == null,
                              onToggleActive: (val) => _toggleActive(
                                catalog,
                                svcDomain,
                                service,
                                val,
                              ),
                              onEdit: () => _editSystemService(
                                context,
                                catalog,
                                svcDomain,
                                existing: service,
                              ),
                              onDelete: () => _deleteSystemService(
                                context,
                                catalog,
                                svcDomain,
                                service,
                              ),
                              onOpenCapabilities: () =>
                                  _openServiceCapabilities(service),
                              onOpenAdr: widget.onOpenAdr,
                            );
                          }(),
                        const SizedBox(height: 16),
                      ],
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildEmptyDomainSystems(
    BuildContext context,
    DomainCatalog catalog,
    FunctionalDomain? domain, {
    required FunctionalDomain fallbackDomain,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 14,
            children: [
              Icon(Icons.hub_outlined, size: 44, color: colors.primary),
              Text(
                domain == null
                    ? 'Aucun applicatif déclaré dans le workspace'
                    : 'Aucun applicatif déclaré pour « ${domain.name} »',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                'Recensez les applications externes (Stripe, email, ERP…), les Tools openSource '
                '(Keycloak, Kafka, MinIO, Meilisearch…) qui alimentent les systèmes externes EXT-* '
                'de l’Event Storming, ainsi que les fronts Web & Mobile, BFF, microservices ou '
                'applications monolithiques.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  for (final kind in DomainSystemKind.values)
                    ActionChip(
                      key: ValueKey('systems-services-empty-add-${kind.name}'),
                      avatar: Icon(iconForApplicatifKind(kind), size: 16),
                      label: Text('+ ${kind.shortLabel}'),
                      onPressed: () => _editSystemService(
                        context,
                        catalog,
                        domain ?? fallbackDomain,
                        defaultKind: kind,
                        selectableDomains: domain == null
                            ? catalog.domains
                            : null,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildKindSectionHeader(
    BuildContext context,
    DomainCatalog catalog,
    FunctionalDomain? domain, {
    required FunctionalDomain fallbackDomain,
    required DomainSystemKind kind,
    required int count,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Row(
      children: [
        Icon(iconForApplicatifKind(kind), size: 18, color: colors.primary),
        const SizedBox(width: 8),
        Expanded(
          child: Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '${kind.pluralLabel} ($count)',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (kind.isExternal)
                Text(
                  '· Alimente les post-its Rose pâle EXT-* en Event Storming',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                )
              else if (kind.isWorker)
                Text(
                  '· Traitements batch, consumers asynchrones et outils CLI (projetés en C4 Worker)',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                )
              else if (kind.isDataStore)
                Text(
                  '· Bases de données, caches et stockages (projetés en C4 DB/Cache)',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                )
              else if (kind.isMessaging)
                Text(
                  '· Brokers, bus d’événements et gateways (projetés en C4 Broker)',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                )
              else if (kind.isOpenSourceTool)
                Text(
                  '· Outils open-source auto-hébergés (importables en EXT-* en Event Storming)',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
        TextButton.icon(
          key: ValueKey('systems-services-section-add-${kind.name}'),
          style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
          onPressed: () => _editSystemService(
            context,
            catalog,
            domain ?? fallbackDomain,
            defaultKind: kind,
            selectableDomains: domain == null ? catalog.domains : null,
          ),
          icon: const Icon(Icons.add_rounded, size: 16),
          label: Text('Ajouter ${kind.shortLabel}'),
        ),
      ],
    );
  }
}
