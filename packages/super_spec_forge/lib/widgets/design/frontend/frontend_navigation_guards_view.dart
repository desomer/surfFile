/// Page Design « Navigation, Shell & Guards » ([FrontendNavigationGuardsView]) :
/// fil d'Ariane par domaine, filtre d'applicatif Front, promotion depuis Spec UX,
/// bandeau de diagnostics temps réel, chat IA Architecte Frontend et atelier
/// structuré en 4 onglets (`Shells & Layouts`, `Routes & Paramètres`,
/// `Guards & Matrice d'accès`, `Deep Links & Erreurs`).
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:shortid/shortid.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show VibeChatAttachment;

import '../../../ai/frontend_design_ai.dart';
import '../../../models/contract_stage.dart';
import '../../../models/domain_catalog.dart';
import '../../../models/frontend_design_spec.dart';
import '../../../models/ux/ux_navigation_spec.dart';
import '../../../services/frontend_navigation_diagnostics.dart';
import '../../../services/spec_forge_controller.dart';
import '../../spec_chat_focus.dart';
import '../../spec_split_handle.dart';
import '../contract_entry_view.dart' show ContractPhaseStatusStrip;
import '../design_domain_breadcrumb.dart';
import 'figma_and_mockups_section.dart';
import 'frontend_design_chat_pane.dart';

final RegExp _asciiNavIdPattern = RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$');
final RegExp _semVerNavPattern = RegExp(
  r'^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$',
);

String _suggestPascalName(String raw, {required String suffix}) {
  final cleaned = raw
      .replaceAll(RegExp(r'[àáâãäå]', caseSensitive: false), 'a')
      .replaceAll(RegExp(r'[èéêë]', caseSensitive: false), 'e')
      .replaceAll(RegExp(r'[ìíîï]', caseSensitive: false), 'i')
      .replaceAll(RegExp(r'[òóôõö]', caseSensitive: false), 'o')
      .replaceAll(RegExp(r'[ùúûü]', caseSensitive: false), 'u')
      .replaceAll(RegExp(r'[ç]', caseSensitive: false), 'c');
  final parts = cleaned
      .split(RegExp(r'[^A-Za-z0-9]+'))
      .where((p) => p.isNotEmpty)
      .toList(growable: false);
  if (parts.isEmpty) return 'Main$suffix';
  var pascal = parts
      .map(
        (p) => p.length == 1
            ? p.toUpperCase()
            : '${p[0].toUpperCase()}${p.substring(1)}',
      )
      .join();
  if (RegExp(r'^[0-9]').hasMatch(pascal)) {
    pascal = '$suffix$pascal';
  }
  if (!pascal.toLowerCase().endsWith(suffix.toLowerCase())) {
    pascal = '$pascal$suffix';
  }
  return pascal;
}

List<String> _splitNavCsv(String raw) => <String>[
  for (final token in raw.split(RegExp(r'[\r\n,]+')))
    if (token.trim().isNotEmpty) token.trim(),
];

/// Atelier complet de conception de la navigation Frontend : shells/layouts,
/// routes typées & paramètres, guards & matrice d'accès interactive, deep links
/// et politique d'erreurs système.
class FrontendNavigationGuardsView extends StatefulWidget {
  /// Crée la vue connectée au [controller].
  const FrontendNavigationGuardsView({
    required this.controller,
    this.onBack,
    this.onManageDomains,
    this.initialDomainId,
    this.onDomainChanged,
    this.pickAttachments,
    this.pasteAttachments,
    this.hasClipboardMedia,
    this.pasteClipboardMedia,
    super.key,
  });

  /// Contrôleur principal portant le catalogue des domaines et le projet actif.
  final SpecForgeController controller;

  /// Callback optionnel de retour à la rubrique du menu.
  final VoidCallback? onBack;

  /// Callback optionnel ouvrant la gestion des domaines.
  final VoidCallback? onManageDomains;

  /// Identifiant optionnel du domaine présélectionné à l'ouverture.
  final String? initialDomainId;

  /// Callback notifiant le parent d'un changement de domaine actif.
  final ValueChanged<String?>? onDomainChanged;

  /// Sélecteur optionnel de fichiers injectable pour les tests.
  final Future<List<VibeChatAttachment>> Function()? pickAttachments;

  /// Lecteur optionnel du presse-papiers injectable pour les tests.
  final Future<List<VibeChatAttachment>> Function()? pasteAttachments;

  /// Prédicat optionnel indiquant la présence d'un média dans le presse-papiers.
  final bool Function()? hasClipboardMedia;

  /// Lecteur optionnel d'images du presse-papiers lors d'un `Ctrl+V`.
  final Future<List<VibeChatAttachment>> Function()? pasteClipboardMedia;

  @override
  State<FrontendNavigationGuardsView> createState() =>
      _FrontendNavigationGuardsViewState();
}

class _FrontendNavigationGuardsViewState
    extends State<FrontendNavigationGuardsView>
    with SingleTickerProviderStateMixin {
  static const double _defaultChatFraction = 0.34;

  final GlobalKey _splitKey = GlobalKey();
  double _chatFraction = _defaultChatFraction;
  double _dragOffset = SpecSplitHandle.width / 2;

  late final TabController _tabController;

  String? _selectedDomainId;
  String? _targetApplicationId;
  String _routeSearchQuery = '';
  String? _selectedRouteId;
  bool _diagnosticsExpanded = false;

  // Contrôleurs pour l'onglet 4 (Politique d'erreurs)
  final TextEditingController _errorFallbackMsgCtrl = TextEditingController();
  String? _syncedPolicyDomainId;
  String? _syncedPolicyMsg;

  @override
  void initState() {
    super.initState();
    _selectedDomainId =
        widget.initialDomainId ??
        widget.controller.activeDesignDomainId ??
        widget.controller.domainCatalog.domains.firstOrNull?.id;
    _tabController = TabController(length: 4, vsync: this);
  }

  @override
  void didUpdateWidget(FrontendNavigationGuardsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialDomainId != null &&
        widget.initialDomainId != oldWidget.initialDomainId) {
      _selectedDomainId = widget.initialDomainId;
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _errorFallbackMsgCtrl.dispose();
    super.dispose();
  }

  FunctionalDomain? _resolveSelectedDomain(DomainCatalog catalog) {
    final domains = catalog.domains;
    if (domains.isEmpty) return null;
    final effectiveId =
        _selectedDomainId ?? widget.controller.activeDesignDomainId;
    return domains.where((d) => d.id == effectiveId).firstOrNull ??
        domains.first;
  }

  List<Microservice> _frontApplicationsFor(
    DomainCatalog catalog,
    FunctionalDomain domain,
  ) => catalog.microservices
      .where((s) => s.domainId == domain.id && s.kind.isFrontend)
      .toList(growable: false);

  String? _effectiveTargetAppId(
    FunctionalDomain? domain,
    List<Microservice> frontApps,
  ) {
    final candidate =
        _targetApplicationId ??
        widget.controller.activeDesignFrontendServiceIdFor(domain?.id);
    return frontApps.any((a) => a.id == candidate) ? candidate : null;
  }

  void _selectDomain(FunctionalDomain domain) {
    if (domain.id == _selectedDomainId &&
        widget.controller.activeDesignDomainId == domain.id) {
      return;
    }
    setState(() {
      _selectedDomainId = domain.id;
      _targetApplicationId = null;
      _selectedRouteId = null;
    });
    widget.controller.setActiveDesignDomainId(domain.id);
    widget.onDomainChanged?.call(domain.id);
  }

  void _syncErrorPolicyController(
    String domainId,
    FrontendNavigationErrorPolicy policy,
  ) {
    if (_syncedPolicyDomainId == domainId &&
        _syncedPolicyMsg == policy.errorFallbackMessage) {
      return;
    }
    _syncedPolicyDomainId = domainId;
    _syncedPolicyMsg = policy.errorFallbackMessage;
    _errorFallbackMsgCtrl.text = policy.errorFallbackMessage;
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _promoteFromUx(
    FunctionalDomain domain,
    String? targetAppId,
  ) async {
    try {
      final result = await widget.controller.promoteActiveUxToFrontendDesign(
        domainId: domain.id,
        targetApplicationId: targetAppId,
      );
      if (result == null) return;
      _showMessage(result.summary);
    } on Object catch (error) {
      _showMessage(error is FormatException ? error.message : '$error');
    }
  }

  Future<void> _cycleRouteStage(
    String domainId,
    FrontendRouteSpec route,
    ContractStage stage,
  ) async {
    final nextStates = Map<ContractStage, ContractStatus>.from(route.states)
      ..[stage] = nextContractStatus(route.states[stage]);
    await widget.controller.upsertFrontendRoute(
      domainId,
      route.copyWith(states: nextStates),
    );
  }

  Future<void> _cycleGuardStage(
    String domainId,
    FrontendRouteGuardSpec guard,
    ContractStage stage,
  ) async {
    final nextStates = Map<ContractStage, ContractStatus>.from(guard.states)
      ..[stage] = nextContractStatus(guard.states[stage]);
    await widget.controller.upsertFrontendGuard(
      domainId,
      guard.copyWith(states: nextStates),
    );
  }

  // ---------------------------------------------------------------------------
  // Dialogues CRUD : Shells, Routes, Paramètres, Guards, Deep Links
  // ---------------------------------------------------------------------------

  Future<void> _openShellDialog({
    required FunctionalDomain domain,
    required FrontendDesignSpec spec,
    required List<Microservice> frontApps,
    FrontendShellSpec? existing,
    String? defaultAppId,
  }) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final techCtrl = TextEditingController(text: existing?.technicalName ?? '');
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');
    var desktopPattern = existing?.desktopPattern ?? UxShellPattern.navigationRail;
    var tabletPattern = existing?.tabletPattern ?? UxShellPattern.navigationRail;
    var mobilePattern = existing?.mobilePattern ?? UxShellPattern.tabs;
    var persistenceMode =
        existing?.persistenceMode ?? FrontendShellPersistenceMode.indexedStack;
    var hasAppBar = existing?.hasAppBar ?? true;
    var hasBreadcrumbs = existing?.hasBreadcrumbs ?? true;
    var hasGlobalSearch = existing?.hasGlobalSearch ?? false;
    var hasOfflineBanner = existing?.hasOfflineBanner ?? false;
    var homeRouteId = existing?.homeRouteId ?? '';
    var postLoginRouteId = existing?.postLoginRouteId ?? '';
    var appId = existing != null
        ? (frontApps.any((a) => a.id == existing.applicationId)
              ? existing.applicationId
              : null)
        : defaultAppId;
    var selectedCompIds = Set<String>.from(
      existing?.linkedComponentIds ?? const <String>[],
    );
    var techManuallyEdited = existing != null;
    String? dialogError;

    final routes = spec.navigation.routesForApplication(appId);
    final components = spec.componentsForApplication(appId);

    final saved = await showDialog<FrontendShellSpec>(
      context: context,
      builder: (dialogCtx) => DialogControllersScope(
        controllers: <ChangeNotifier>[nameCtrl, techCtrl, notesCtrl],
        child: StatefulBuilder(
          builder: (dialogCtx, setLocal) => AlertDialog(
            title: Text(
              existing == null
                  ? 'Nouveau shell applicatif'
                  : 'Modifier ${existing.technicalName}',
            ),
            content: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 12,
                  children: [
                    if (dialogError != null)
                      Text(
                        dialogError!,
                        style: TextStyle(
                          color: Theme.of(dialogCtx).colorScheme.error,
                          fontSize: 12,
                        ),
                      ),
                    Row(
                      spacing: 12,
                      children: [
                        Expanded(
                          child: TextField(
                            key: const ValueKey('shell-dialog-name'),
                            controller: nameCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Nom fonctionnel *',
                              hintText: 'ex. Shell applicatif principal',
                              isDense: true,
                            ),
                            onChanged: (v) {
                              if (!techManuallyEdited) {
                                techCtrl.text = _suggestPascalName(
                                  v,
                                  suffix: 'Shell',
                                );
                              }
                            },
                          ),
                        ),
                        Expanded(
                          child: TextField(
                            key: const ValueKey('shell-dialog-tech'),
                            controller: techCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Nom technique (PascalCase) *',
                              hintText: 'ex. MainAppShell',
                              isDense: true,
                            ),
                            onChanged: (_) => techManuallyEdited = true,
                          ),
                        ),
                      ],
                    ),
                    if (frontApps.isNotEmpty)
                      DropdownButtonFormField<String?>(
                        isExpanded: true,
                        initialValue: appId,
                        decoration: const InputDecoration(
                          labelText: 'Portée applicative',
                          isDense: true,
                        ),
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('Partagé (tous les fronts)'),
                          ),
                          for (final app in frontApps)
                            DropdownMenuItem<String?>(
                              value: app.id,
                              child: Text('${app.name} (${app.kind.shortLabel})'),
                            ),
                        ],
                        onChanged: (v) => setLocal(() => appId = v),
                      ),
                    Row(
                      spacing: 8,
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<UxShellPattern>(
                            isExpanded: true,
                            initialValue: desktopPattern,
                            decoration: const InputDecoration(
                              labelText: 'Desktop',
                              isDense: true,
                            ),
                            items: [
                              for (final p in UxShellPattern.values)
                                DropdownMenuItem(
                                  value: p,
                                  child: Text(
                                    p.label,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: (v) {
                              if (v != null) setLocal(() => desktopPattern = v);
                            },
                          ),
                        ),
                        Expanded(
                          child: DropdownButtonFormField<UxShellPattern>(
                            isExpanded: true,
                            initialValue: tabletPattern,
                            decoration: const InputDecoration(
                              labelText: 'Tablette',
                              isDense: true,
                            ),
                            items: [
                              for (final p in UxShellPattern.values)
                                DropdownMenuItem(
                                  value: p,
                                  child: Text(
                                    p.label,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: (v) {
                              if (v != null) setLocal(() => tabletPattern = v);
                            },
                          ),
                        ),
                        Expanded(
                          child: DropdownButtonFormField<UxShellPattern>(
                            isExpanded: true,
                            initialValue: mobilePattern,
                            decoration: const InputDecoration(
                              labelText: 'Mobile',
                              isDense: true,
                            ),
                            items: [
                              for (final p in UxShellPattern.values)
                                DropdownMenuItem(
                                  value: p,
                                  child: Text(
                                    p.label,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: (v) {
                              if (v != null) setLocal(() => mobilePattern = v);
                            },
                          ),
                        ),
                      ],
                    ),
                    DropdownButtonFormField<FrontendShellPersistenceMode>(
                      isExpanded: true,
                      initialValue: persistenceMode,
                      decoration: const InputDecoration(
                        labelText: 'Persistance d’état des branches',
                        isDense: true,
                      ),
                      items: [
                        for (final mode in FrontendShellPersistenceMode.values)
                          DropdownMenuItem(value: mode, child: Text(mode.label)),
                      ],
                      onChanged: (v) {
                        if (v != null) setLocal(() => persistenceMode = v);
                      },
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        FilterChip(
                          label: const Text('AppBar / Header'),
                          selected: hasAppBar,
                          onSelected: (v) => setLocal(() => hasAppBar = v),
                        ),
                        FilterChip(
                          label: const Text('Breadcrumbs'),
                          selected: hasBreadcrumbs,
                          onSelected: (v) => setLocal(() => hasBreadcrumbs = v),
                        ),
                        FilterChip(
                          label: const Text('Recherche globale'),
                          selected: hasGlobalSearch,
                          onSelected: (v) => setLocal(() => hasGlobalSearch = v),
                        ),
                        FilterChip(
                          label: const Text('Bandeau hors-ligne'),
                          selected: hasOfflineBanner,
                          onSelected: (v) =>
                              setLocal(() => hasOfflineBanner = v),
                        ),
                      ],
                    ),
                    if (routes.isNotEmpty)
                      Row(
                        spacing: 12,
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              isExpanded: true,
                              initialValue: routes.any((r) => r.id == homeRouteId)
                                  ? homeRouteId
                                  : '',
                              decoration: const InputDecoration(
                                labelText: 'Route d’accueil',
                                isDense: true,
                              ),
                              items: [
                                const DropdownMenuItem(
                                  value: '',
                                  child: Text('— Aucune —'),
                                ),
                                for (final r in routes)
                                  DropdownMenuItem(
                                    value: r.id,
                                    child: Text(
                                      '${r.technicalName} (${r.path})',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                              onChanged: (v) =>
                                  setLocal(() => homeRouteId = v ?? ''),
                            ),
                          ),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              isExpanded: true,
                              initialValue:
                                  routes.any((r) => r.id == postLoginRouteId)
                                  ? postLoginRouteId
                                  : '',
                              decoration: const InputDecoration(
                                labelText: 'Route post-login',
                                isDense: true,
                              ),
                              items: [
                                const DropdownMenuItem(
                                  value: '',
                                  child: Text('— Aucune —'),
                                ),
                                for (final r in routes)
                                  DropdownMenuItem(
                                    value: r.id,
                                    child: Text(
                                      '${r.technicalName} (${r.path})',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                              onChanged: (v) =>
                                  setLocal(() => postLoginRouteId = v ?? ''),
                            ),
                          ),
                        ],
                      ),
                    if (components.isNotEmpty) ...[
                      Text(
                        'Composants UI du shell',
                        style: Theme.of(dialogCtx).textTheme.labelMedium,
                      ),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          for (final comp in components)
                            FilterChip(
                              label: Text(comp.technicalName),
                              selected: selectedCompIds.contains(comp.id),
                              onSelected: (v) => setLocal(() {
                                if (v) {
                                  selectedCompIds.add(comp.id);
                                } else {
                                  selectedCompIds.remove(comp.id);
                                }
                              }),
                            ),
                        ],
                      ),
                    ],
                    TextField(
                      controller: notesCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Notes d’architecture',
                        isDense: true,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogCtx).pop(),
                child: const Text('Annuler'),
              ),
              FilledButton(
                key: const ValueKey('shell-dialog-save'),
                onPressed: () {
                  final name = nameCtrl.text.trim();
                  final tech = techCtrl.text.trim();
                  if (name.isEmpty) {
                    setLocal(() => dialogError = 'Le nom est requis.');
                    return;
                  }
                  if (!_asciiNavIdPattern.hasMatch(tech)) {
                    setLocal(
                      () => dialogError =
                          'Le nom technique doit être un identifiant ASCII valide.',
                    );
                    return;
                  }
                  Navigator.of(dialogCtx).pop(
                    FrontendShellSpec(
                      id: existing?.id ?? 'fe_shell_${shortid.generate()}',
                      technicalName: tech,
                      name: name,
                      applicationId: appId,
                      desktopPattern: desktopPattern,
                      tabletPattern: tabletPattern,
                      mobilePattern: mobilePattern,
                      persistenceMode: persistenceMode,
                      hasAppBar: hasAppBar,
                      hasBreadcrumbs: hasBreadcrumbs,
                      hasGlobalSearch: hasGlobalSearch,
                      hasOfflineBanner: hasOfflineBanner,
                      homeRouteId: homeRouteId,
                      postLoginRouteId: postLoginRouteId,
                      linkedComponentIds: selectedCompIds.toList(),
                      notes: notesCtrl.text.trim(),
                    ),
                  );
                },
                child: const Text('Enregistrer'),
              ),
            ],
          ),
        ),
      ),
    );
    if (saved == null) return;
    try {
      await widget.controller.upsertFrontendShell(domain.id, saved);
    } on Object catch (error) {
      _showMessage(error is FormatException ? error.message : '$error');
    }
  }

  Future<void> _openRouteDialog({
    required FunctionalDomain domain,
    required FrontendDesignSpec spec,
    required List<Microservice> frontApps,
    FrontendRouteSpec? existing,
    String? defaultAppId,
  }) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final techCtrl = TextEditingController(text: existing?.technicalName ?? '');
    final routeNameCtrl = TextEditingController(text: existing?.routeName ?? '');
    final pathCtrl = TextEditingController(text: existing?.path ?? '/');
    final versionCtrl = TextEditingController(
      text: existing?.version ?? '0.1.0',
    );
    final navOrderCtrl = TextEditingController(
      text: '${existing?.navOrder ?? spec.navigation.routes.length}',
    );
    final badgeCtrl = TextEditingController(text: existing?.badgeSource ?? '');
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');

    var presentation = existing?.presentation ?? FrontendRoutePresentation.page;
    var showInPrimaryNav = existing?.showInPrimaryNav ?? true;
    var isPublic = existing?.isPublic ?? false;
    var appId = existing != null
        ? (frontApps.any((a) => a.id == existing.applicationId)
              ? existing.applicationId
              : null)
        : defaultAppId;
    var linkedScreenId = existing?.linkedScreenId;
    var shellId = existing?.shellId;
    var parentRouteId = existing?.parentRouteId ?? '';
    var techManuallyEdited = existing != null;
    String? dialogError;

    final screens = spec.screensForApplication(appId);
    final shells = spec.navigation.shellsForApplication(appId);
    final otherRoutes = spec.navigation
        .routesForApplication(appId)
        .where((r) => r.id != existing?.id)
        .toList();

    final saved = await showDialog<FrontendRouteSpec>(
      context: context,
      builder: (dialogCtx) => DialogControllersScope(
        controllers: <ChangeNotifier>[
          nameCtrl,
          techCtrl,
          routeNameCtrl,
          pathCtrl,
          versionCtrl,
          navOrderCtrl,
          badgeCtrl,
          notesCtrl,
        ],
        child: StatefulBuilder(
          builder: (dialogCtx, setLocal) => AlertDialog(
            title: Text(
              existing == null
                  ? 'Nouvelle route typée'
                  : 'Modifier ${existing.technicalName}',
            ),
            content: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 12,
                  children: [
                    if (dialogError != null)
                      Text(
                        dialogError!,
                        style: TextStyle(
                          color: Theme.of(dialogCtx).colorScheme.error,
                          fontSize: 12,
                        ),
                      ),
                    Row(
                      spacing: 12,
                      children: [
                        Expanded(
                          child: TextField(
                            key: const ValueKey('route-dialog-name'),
                            controller: nameCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Libellé de la route *',
                              hintText: 'ex. Détail commande',
                              isDense: true,
                            ),
                            onChanged: (v) {
                              if (!techManuallyEdited) {
                                techCtrl.text = _suggestPascalName(
                                  v,
                                  suffix: 'Route',
                                );
                              }
                            },
                          ),
                        ),
                        Expanded(
                          child: TextField(
                            key: const ValueKey('route-dialog-tech'),
                            controller: techCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Nom technique (PascalCase) *',
                              hintText: 'ex. OrderDetailRoute',
                              isDense: true,
                            ),
                            onChanged: (_) => techManuallyEdited = true,
                          ),
                        ),
                      ],
                    ),
                    Row(
                      spacing: 12,
                      children: [
                        Expanded(
                          flex: 2,
                          child: TextField(
                            key: const ValueKey('route-dialog-path'),
                            controller: pathCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Chemin URL *',
                              hintText: '/orders/:orderId',
                              isDense: true,
                            ),
                          ),
                        ),
                        Expanded(
                          child: TextField(
                            controller: routeNameCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Clé nommée',
                              hintText: 'orders.detail',
                              isDense: true,
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 96,
                          child: TextField(
                            controller: versionCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Version',
                              isDense: true,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Row(
                      spacing: 12,
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<FrontendRoutePresentation>(
                            isExpanded: true,
                            initialValue: presentation,
                            decoration: const InputDecoration(
                              labelText: 'Présentation',
                              isDense: true,
                            ),
                            items: [
                              for (final p in FrontendRoutePresentation.values)
                                DropdownMenuItem(
                                  value: p,
                                  child: Text(
                                    p.label,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: (v) {
                              if (v != null) setLocal(() => presentation = v);
                            },
                          ),
                        ),
                        Expanded(
                          child: DropdownButtonFormField<String?>(
                            isExpanded: true,
                            initialValue:
                                shells.any((s) => s.id == shellId) ? shellId : null,
                            decoration: const InputDecoration(
                              labelText: 'Shell englobant',
                              isDense: true,
                            ),
                            items: [
                              const DropdownMenuItem<String?>(
                                value: null,
                                child: Text('— Hors shell —'),
                              ),
                              for (final s in shells)
                                DropdownMenuItem<String?>(
                                  value: s.id,
                                  child: Text(
                                    s.technicalName,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: (v) => setLocal(() => shellId = v),
                          ),
                        ),
                      ],
                    ),
                    Row(
                      spacing: 12,
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String?>(
                            isExpanded: true,
                            initialValue:
                                screens.any((s) => s.id == linkedScreenId)
                                ? linkedScreenId
                                : null,
                            decoration: const InputDecoration(
                              labelText: 'Écran lié',
                              isDense: true,
                            ),
                            items: [
                              const DropdownMenuItem<String?>(
                                value: null,
                                child: Text('— Aucun —'),
                              ),
                              for (final sc in screens)
                                DropdownMenuItem<String?>(
                                  value: sc.id,
                                  child: Text(
                                    '${sc.technicalName} (${sc.name})',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: (v) => setLocal(() => linkedScreenId = v),
                          ),
                        ),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            isExpanded: true,
                            initialValue:
                                otherRoutes.any((r) => r.id == parentRouteId)
                                ? parentRouteId
                                : '',
                            decoration: const InputDecoration(
                              labelText: 'Route parente',
                              isDense: true,
                            ),
                            items: [
                              const DropdownMenuItem(
                                value: '',
                                child: Text('— Racine —'),
                              ),
                              for (final r in otherRoutes)
                                DropdownMenuItem(
                                  value: r.id,
                                  child: Text(
                                    '${r.technicalName} (${r.path})',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: (v) =>
                                setLocal(() => parentRouteId = v ?? ''),
                          ),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 12,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        FilterChip(
                          key: const ValueKey('route-dialog-public'),
                          label: const Text('Route publique (sans auth)'),
                          selected: isPublic,
                          onSelected: (v) => setLocal(() => isPublic = v),
                        ),
                        FilterChip(
                          label: const Text('Afficher dans nav primaire'),
                          selected: showInPrimaryNav,
                          onSelected: (v) =>
                              setLocal(() => showInPrimaryNav = v),
                        ),
                      ],
                    ),
                    Row(
                      spacing: 12,
                      children: [
                        SizedBox(
                          width: 110,
                          child: TextField(
                            controller: navOrderCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Ordre nav',
                              isDense: true,
                            ),
                          ),
                        ),
                        Expanded(
                          child: TextField(
                            controller: badgeCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Badge dynamique (optionnel)',
                              hintText: 'ex. unreadAlertsCount',
                              isDense: true,
                            ),
                          ),
                        ),
                      ],
                    ),
                    TextField(
                      controller: notesCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Notes',
                        isDense: true,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogCtx).pop(),
                child: const Text('Annuler'),
              ),
              FilledButton(
                key: const ValueKey('route-dialog-save'),
                onPressed: () {
                  final name = nameCtrl.text.trim();
                  final tech = techCtrl.text.trim();
                  final path = FrontendRouteSpec.normalizePath(pathCtrl.text);
                  final version = versionCtrl.text.trim();
                  if (name.isEmpty) {
                    setLocal(() => dialogError = 'Le libellé est requis.');
                    return;
                  }
                  if (!_asciiNavIdPattern.hasMatch(tech)) {
                    setLocal(
                      () => dialogError =
                          'Le nom technique doit être un identifiant ASCII valide.',
                    );
                    return;
                  }
                  if (path.isEmpty || !path.startsWith('/')) {
                    setLocal(
                      () => dialogError = 'Le chemin doit commencer par "/".',
                    );
                    return;
                  }
                  if (!_semVerNavPattern.hasMatch(version)) {
                    setLocal(
                      () => dialogError = 'Version invalide (attendu x.y.z).',
                    );
                    return;
                  }
                  // Auto-déclare les nouveaux segments :param absents des params existants.
                  final baseParams = existing?.params ?? const <FrontendRouteParamSpec>[];
                  final existingPathNames = <String>{
                    for (final p in baseParams)
                      if (p.location == FrontendRouteParamLocation.path)
                        p.name.toLowerCase(),
                  };
                  final mergedParams = <FrontendRouteParamSpec>[
                    ...baseParams,
                    for (final seg in FrontendRouteSpec.extractPathParamNames(path))
                      if (!existingPathNames.contains(seg.toLowerCase()))
                        FrontendRouteParamSpec(
                          name: seg,
                          location: FrontendRouteParamLocation.path,
                          type: seg.toLowerCase().endsWith('id')
                              ? 'UUID'
                              : 'String',
                          required: true,
                        ),
                  ];
                  Navigator.of(dialogCtx).pop(
                    FrontendRouteSpec(
                      id: existing?.id ?? 'fe_route_${shortid.generate()}',
                      technicalName: tech,
                      routeName: routeNameCtrl.text.trim(),
                      name: name,
                      path: path,
                      applicationId: appId,
                      sourceUxRouteId: existing?.sourceUxRouteId ?? '',
                      linkedScreenId: linkedScreenId,
                      shellId: shellId,
                      parentRouteId: parentRouteId,
                      presentation: presentation,
                      showInPrimaryNav: showInPrimaryNav,
                      navOrder: int.tryParse(navOrderCtrl.text.trim()) ?? 0,
                      iconName: existing?.iconName ?? 'alt_route_rounded',
                      badgeSource: badgeCtrl.text.trim(),
                      isPublic: isPublic,
                      guardIds: existing?.guardIds ?? const <String>[],
                      params: mergedParams,
                      version: version,
                      states:
                          existing?.states ??
                          const <ContractStage, ContractStatus>{
                            ContractStage.design: ContractStatus.inProgress,
                          },
                      notes: notesCtrl.text.trim(),
                    ),
                  );
                },
                child: const Text('Enregistrer'),
              ),
            ],
          ),
        ),
      ),
    );
    if (saved == null) return;
    try {
      await widget.controller.upsertFrontendRoute(domain.id, saved);
      if (mounted) {
        setState(() => _selectedRouteId = saved.id);
      }
    } on Object catch (error) {
      _showMessage(error is FormatException ? error.message : '$error');
    }
  }

  Future<void> _openParamDialog({
    required FunctionalDomain domain,
    required FrontendRouteSpec route,
    FrontendRouteParamSpec? existing,
    int? existingIndex,
  }) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final typeCtrl = TextEditingController(text: existing?.type ?? 'String');
    final defaultCtrl = TextEditingController(
      text: existing?.defaultValue ?? '',
    );
    final voCtrl = TextEditingController(
      text: existing?.linkedValueObjectName ?? '',
    );
    final ruleCtrl = TextEditingController(
      text: existing?.validationRule ?? '',
    );
    var location = existing?.location ?? FrontendRouteParamLocation.query;
    var required = existing?.required ?? false;
    var invalidPolicy =
        existing?.invalidPolicy ?? FrontendInvalidParamPolicy.fallbackDefault;
    String? dialogError;

    final saved = await showDialog<FrontendRouteParamSpec>(
      context: context,
      builder: (dialogCtx) => DialogControllersScope(
        controllers: <ChangeNotifier>[
          nameCtrl,
          typeCtrl,
          defaultCtrl,
          voCtrl,
          ruleCtrl,
        ],
        child: StatefulBuilder(
          builder: (dialogCtx, setLocal) => AlertDialog(
            title: Text(
              existing == null
                  ? 'Nouveau paramètre de route'
                  : 'Modifier paramètre ${existing.name}',
            ),
            content: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 12,
                  children: [
                    if (dialogError != null)
                      Text(
                        dialogError!,
                        style: TextStyle(
                          color: Theme.of(dialogCtx).colorScheme.error,
                          fontSize: 12,
                        ),
                      ),
                    Row(
                      spacing: 12,
                      children: [
                        Expanded(
                          child: TextField(
                            key: const ValueKey('param-dialog-name'),
                            controller: nameCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Nom *',
                              hintText: 'ex. orderId, page, sort',
                              isDense: true,
                            ),
                          ),
                        ),
                        Expanded(
                          child: DropdownButtonFormField<FrontendRouteParamLocation>(
                            isExpanded: true,
                            initialValue: location,
                            decoration: const InputDecoration(
                              labelText: 'Emplacement',
                              isDense: true,
                            ),
                            items: [
                              for (final l in FrontendRouteParamLocation.values)
                                DropdownMenuItem(value: l, child: Text(l.label)),
                            ],
                            onChanged: (v) {
                              if (v != null) {
                                setLocal(() {
                                  location = v;
                                  if (v == FrontendRouteParamLocation.path) {
                                    required = true;
                                  }
                                });
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                    Row(
                      spacing: 12,
                      children: [
                        Expanded(
                          child: TextField(
                            key: const ValueKey('param-dialog-type'),
                            controller: typeCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Type *',
                              hintText: 'UUID, int, String, enum',
                              isDense: true,
                            ),
                          ),
                        ),
                        Expanded(
                          child: DropdownButtonFormField<FrontendInvalidParamPolicy>(
                            isExpanded: true,
                            initialValue: invalidPolicy,
                            decoration: const InputDecoration(
                              labelText: 'Si invalide',
                              isDense: true,
                            ),
                            items: [
                              for (final p in FrontendInvalidParamPolicy.values)
                                DropdownMenuItem(value: p, child: Text(p.label)),
                            ],
                            onChanged: (v) {
                              if (v != null) setLocal(() => invalidPolicy = v);
                            },
                          ),
                        ),
                      ],
                    ),
                    CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Paramètre obligatoire'),
                      value: required,
                      onChanged: (v) => setLocal(() => required = v ?? false),
                    ),
                    Row(
                      spacing: 12,
                      children: [
                        Expanded(
                          child: TextField(
                            controller: defaultCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Valeur par défaut',
                              isDense: true,
                            ),
                          ),
                        ),
                        Expanded(
                          child: TextField(
                            controller: voCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Value Object lié',
                              hintText: 'ex. OrderId',
                              isDense: true,
                            ),
                          ),
                        ),
                      ],
                    ),
                    TextField(
                      controller: ruleCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Règle de validation',
                        hintText: 'ex. UUID v4, entier >= 1',
                        isDense: true,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogCtx).pop(),
                child: const Text('Annuler'),
              ),
              FilledButton(
                key: const ValueKey('param-dialog-save'),
                onPressed: () {
                  final name = nameCtrl.text.trim();
                  final type = typeCtrl.text.trim();
                  if (!_asciiNavIdPattern.hasMatch(name)) {
                    setLocal(() => dialogError = 'Nom de paramètre invalide.');
                    return;
                  }
                  if (type.isEmpty) {
                    setLocal(() => dialogError = 'Le type est requis.');
                    return;
                  }
                  Navigator.of(dialogCtx).pop(
                    FrontendRouteParamSpec(
                      name: name,
                      location: location,
                      type: type,
                      required: required,
                      defaultValue: defaultCtrl.text.trim(),
                      linkedValueObjectName: voCtrl.text.trim(),
                      validationRule: ruleCtrl.text.trim(),
                      invalidPolicy: invalidPolicy,
                    ),
                  );
                },
                child: const Text('Enregistrer'),
              ),
            ],
          ),
        ),
      ),
    );
    if (saved == null) return;
    final nextParams = List<FrontendRouteParamSpec>.from(route.params);
    if (existingIndex != null && existingIndex < nextParams.length) {
      nextParams[existingIndex] = saved;
    } else {
      nextParams.add(saved);
    }
    try {
      await widget.controller.upsertFrontendRoute(
        domain.id,
        route.copyWith(params: nextParams),
      );
    } on Object catch (error) {
      _showMessage(error is FormatException ? error.message : '$error');
    }
  }

  Future<void> _openGuardDialog({
    required FunctionalDomain domain,
    required FrontendDesignSpec spec,
    required List<Microservice> frontApps,
    FrontendRouteGuardSpec? existing,
    String? defaultAppId,
  }) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final techCtrl = TextEditingController(text: existing?.technicalName ?? '');
    final priorityCtrl = TextEditingController(
      text: '${existing?.priority ?? 10}',
    );
    final reactiveCtrl = TextEditingController(
      text: existing?.reactiveStateSource ?? 'authSessionState',
    );
    final rolesCtrl = TextEditingController(
      text: existing?.requiredRolesOrPermissions.join(', ') ?? '',
    );
    final rulesCtrl = TextEditingController(
      text: existing?.linkedRuleCodes.join(', ') ?? '',
    );
    final redirectParamCtrl = TextEditingController(
      text: existing?.redirectParamName ?? 'redirect',
    );
    final versionCtrl = TextEditingController(
      text: existing?.version ?? '0.1.0',
    );
    final descCtrl = TextEditingController(text: existing?.description ?? '');

    var kind = existing?.kind ?? FrontendGuardKind.authentication;
    var failureAction =
        existing?.failureAction ?? FrontendGuardFailureAction.redirect;
    var redirectRouteId = existing?.redirectRouteId ?? '';
    var preserveRedirect = existing?.preserveRedirectParam ?? true;
    var enforceInternal = existing?.enforceInternalRelativeRedirect ?? true;
    var appId = existing != null
        ? (frontApps.any((a) => a.id == existing.applicationId)
              ? existing.applicationId
              : null)
        : defaultAppId;
    var techManuallyEdited = existing != null;
    String? dialogError;

    final routes = spec.navigation.routesForApplication(appId);

    final saved = await showDialog<FrontendRouteGuardSpec>(
      context: context,
      builder: (dialogCtx) => DialogControllersScope(
        controllers: <ChangeNotifier>[
          nameCtrl,
          techCtrl,
          priorityCtrl,
          reactiveCtrl,
          rolesCtrl,
          rulesCtrl,
          redirectParamCtrl,
          versionCtrl,
          descCtrl,
        ],
        child: StatefulBuilder(
          builder: (dialogCtx, setLocal) => AlertDialog(
            title: Text(
              existing == null
                  ? 'Nouveau guard de navigation'
                  : 'Modifier ${existing.technicalName}',
            ),
            content: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 12,
                  children: [
                    if (dialogError != null)
                      Text(
                        dialogError!,
                        style: TextStyle(
                          color: Theme.of(dialogCtx).colorScheme.error,
                          fontSize: 12,
                        ),
                      ),
                    Row(
                      spacing: 12,
                      children: [
                        Expanded(
                          child: TextField(
                            key: const ValueKey('guard-dialog-name'),
                            controller: nameCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Nom fonctionnel *',
                              hintText: 'ex. Authentification requise',
                              isDense: true,
                            ),
                            onChanged: (v) {
                              if (!techManuallyEdited) {
                                techCtrl.text = _suggestPascalName(
                                  v,
                                  suffix: 'Guard',
                                );
                              }
                            },
                          ),
                        ),
                        Expanded(
                          child: TextField(
                            key: const ValueKey('guard-dialog-tech'),
                            controller: techCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Nom technique *',
                              hintText: 'ex. AuthGuard',
                              isDense: true,
                            ),
                            onChanged: (_) => techManuallyEdited = true,
                          ),
                        ),
                      ],
                    ),
                    Row(
                      spacing: 12,
                      children: [
                        Expanded(
                          flex: 2,
                          child: DropdownButtonFormField<FrontendGuardKind>(
                            isExpanded: true,
                            initialValue: kind,
                            decoration: const InputDecoration(
                              labelText: 'Type de guard',
                              isDense: true,
                            ),
                            items: [
                              for (final k in FrontendGuardKind.values)
                                DropdownMenuItem(value: k, child: Text(k.label)),
                            ],
                            onChanged: (v) {
                              if (v != null) setLocal(() => kind = v);
                            },
                          ),
                        ),
                        SizedBox(
                          width: 96,
                          child: TextField(
                            controller: priorityCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Priorité',
                              isDense: true,
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 96,
                          child: TextField(
                            controller: versionCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Version',
                              isDense: true,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Row(
                      spacing: 12,
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<FrontendGuardFailureAction>(
                            isExpanded: true,
                            initialValue: failureAction,
                            decoration: const InputDecoration(
                              labelText: 'Action en cas d’échec',
                              isDense: true,
                            ),
                            items: [
                              for (final a in FrontendGuardFailureAction.values)
                                DropdownMenuItem(value: a, child: Text(a.label)),
                            ],
                            onChanged: (v) {
                              if (v != null) setLocal(() => failureAction = v);
                            },
                          ),
                        ),
                        Expanded(
                          child: TextField(
                            controller: reactiveCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Source d’état réactive',
                              hintText: 'ex. authSessionState',
                              isDense: true,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (failureAction == FrontendGuardFailureAction.redirect) ...[
                      Row(
                        spacing: 12,
                        children: [
                          Expanded(
                            flex: 2,
                            child: DropdownButtonFormField<String>(
                              isExpanded: true,
                              initialValue:
                                  routes.any((r) => r.id == redirectRouteId)
                                  ? redirectRouteId
                                  : '',
                              decoration: const InputDecoration(
                                labelText: 'Route de redirection cible',
                                isDense: true,
                              ),
                              items: [
                                const DropdownMenuItem(
                                  value: '',
                                  child: Text('— Non définie —'),
                                ),
                                for (final r in routes)
                                  DropdownMenuItem(
                                    value: r.id,
                                    child: Text('${r.technicalName} (${r.path})'),
                                  ),
                              ],
                              onChanged: (v) =>
                                  setLocal(() => redirectRouteId = v ?? ''),
                            ),
                          ),
                          Expanded(
                            child: TextField(
                              controller: redirectParamCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Param. destination',
                                hintText: 'redirect / from',
                                isDense: true,
                              ),
                            ),
                          ),
                        ],
                      ),
                      Wrap(
                        spacing: 8,
                        children: [
                          FilterChip(
                            label: const Text('Préserver la destination'),
                            selected: preserveRedirect,
                            onSelected: (v) =>
                                setLocal(() => preserveRedirect = v),
                          ),
                          FilterChip(
                            label: const Text(
                              'Anti-open-redirect (chemin interne uniquement)',
                            ),
                            selected: enforceInternal,
                            onSelected: (v) =>
                                setLocal(() => enforceInternal = v),
                          ),
                        ],
                      ),
                    ],
                    Row(
                      spacing: 12,
                      children: [
                        Expanded(
                          child: TextField(
                            controller: rolesCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Rôles / Permissions (virgules)',
                              hintText: 'ex. admin, orders:write',
                              isDense: true,
                            ),
                          ),
                        ),
                        Expanded(
                          child: TextField(
                            controller: rulesCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Règles métier RG-xxx',
                              hintText: 'ex. RG-001, RG-012',
                              isDense: true,
                            ),
                          ),
                        ),
                      ],
                    ),
                    TextField(
                      controller: descCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Description & cas limites',
                        isDense: true,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogCtx).pop(),
                child: const Text('Annuler'),
              ),
              FilledButton(
                key: const ValueKey('guard-dialog-save'),
                onPressed: () {
                  final name = nameCtrl.text.trim();
                  final tech = techCtrl.text.trim();
                  final version = versionCtrl.text.trim();
                  if (name.isEmpty) {
                    setLocal(() => dialogError = 'Le nom est requis.');
                    return;
                  }
                  if (!_asciiNavIdPattern.hasMatch(tech)) {
                    setLocal(
                      () => dialogError =
                          'Nom technique invalide (identifiant ASCII requis).',
                    );
                    return;
                  }
                  if (!_semVerNavPattern.hasMatch(version)) {
                    setLocal(
                      () => dialogError = 'Version invalide (attendu x.y.z).',
                    );
                    return;
                  }
                  Navigator.of(dialogCtx).pop(
                    FrontendRouteGuardSpec(
                      id: existing?.id ?? 'fe_guard_${shortid.generate()}',
                      technicalName: tech,
                      name: name,
                      kind: kind,
                      applicationId: appId,
                      priority: (int.tryParse(priorityCtrl.text.trim()) ?? 10)
                          .clamp(0, 9999),
                      reactiveStateSource: reactiveCtrl.text.trim(),
                      requiredRolesOrPermissions: _splitNavCsv(rolesCtrl.text),
                      linkedRuleCodes: _splitNavCsv(rulesCtrl.text),
                      failureAction: failureAction,
                      redirectRouteId: redirectRouteId,
                      preserveRedirectParam: preserveRedirect,
                      redirectParamName: redirectParamCtrl.text.trim().isEmpty
                          ? 'redirect'
                          : redirectParamCtrl.text.trim(),
                      enforceInternalRelativeRedirect: enforceInternal,
                      version: version,
                      states:
                          existing?.states ??
                          const <ContractStage, ContractStatus>{
                            ContractStage.design: ContractStatus.inProgress,
                          },
                      description: descCtrl.text.trim(),
                    ),
                  );
                },
                child: const Text('Enregistrer'),
              ),
            ],
          ),
        ),
      ),
    );
    if (saved == null) return;
    try {
      await widget.controller.upsertFrontendGuard(domain.id, saved);
    } on Object catch (error) {
      _showMessage(error is FormatException ? error.message : '$error');
    }
  }

  Future<void> _openDeepLinkDialog({
    required FunctionalDomain domain,
    required FrontendDesignSpec spec,
    required List<Microservice> frontApps,
    FrontendDeepLinkSpec? existing,
    String? defaultAppId,
  }) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final uriCtrl = TextEditingController(text: existing?.uriPattern ?? '');
    final fallbackCtrl = TextEditingController(
      text: existing?.fallbackUrl ?? '',
    );
    final mappingCtrl = TextEditingController(
      text: existing == null
          ? ''
          : existing.paramMapping.entries
                .map((e) => '${e.key}=${e.value}')
                .join(', '),
    );
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');

    var appId = existing != null
        ? (frontApps.any((a) => a.id == existing.applicationId)
              ? existing.applicationId
              : null)
        : defaultAppId;
    var targetRouteId = existing?.targetRouteId ?? '';
    var unauthPolicy =
        existing?.unauthenticatedPolicy ??
        FrontendDeepLinkUnauthPolicy.preserveAndRedirectLogin;
    String? dialogError;

    final routes = spec.navigation.routesForApplication(appId);

    final saved = await showDialog<FrontendDeepLinkSpec>(
      context: context,
      builder: (dialogCtx) => DialogControllersScope(
        controllers: <ChangeNotifier>[
          nameCtrl,
          uriCtrl,
          fallbackCtrl,
          mappingCtrl,
          notesCtrl,
        ],
        child: StatefulBuilder(
          builder: (dialogCtx, setLocal) => AlertDialog(
            title: Text(
              existing == null ? 'Nouveau deep link' : 'Modifier ${existing.name}',
            ),
            content: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 12,
                  children: [
                    if (dialogError != null)
                      Text(
                        dialogError!,
                        style: TextStyle(
                          color: Theme.of(dialogCtx).colorScheme.error,
                          fontSize: 12,
                        ),
                      ),
                    TextField(
                      key: const ValueKey('deeplink-dialog-name'),
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Libellé *',
                        hintText: 'ex. Ouverture commande depuis e-mail',
                        isDense: true,
                      ),
                    ),
                    TextField(
                      key: const ValueKey('deeplink-dialog-uri'),
                      controller: uriCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Motif d’URI *',
                        hintText: 'https://app.example.com/orders/:orderId',
                        isDense: true,
                      ),
                    ),
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: routes.any((r) => r.id == targetRouteId)
                          ? targetRouteId
                          : '',
                      decoration: const InputDecoration(
                        labelText: 'Route interne cible',
                        isDense: true,
                      ),
                      items: [
                        const DropdownMenuItem(
                          value: '',
                          child: Text('— Sélectionner une route —'),
                        ),
                        for (final r in routes)
                          DropdownMenuItem(
                            value: r.id,
                            child: Text(
                              '${r.technicalName} (${r.path})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) => setLocal(() => targetRouteId = v ?? ''),
                    ),
                    DropdownButtonFormField<FrontendDeepLinkUnauthPolicy>(
                      isExpanded: true,
                      initialValue: unauthPolicy,
                      decoration: const InputDecoration(
                        labelText: 'Si utilisateur non authentifié',
                        isDense: true,
                      ),
                      items: [
                        for (final p in FrontendDeepLinkUnauthPolicy.values)
                          DropdownMenuItem(value: p, child: Text(p.label)),
                      ],
                      onChanged: (v) {
                        if (v != null) setLocal(() => unauthPolicy = v);
                      },
                    ),
                    TextField(
                      controller: mappingCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Mapping paramètres (ext=interne, virgules)',
                        hintText: 'ex. id=orderId, ref=trackingCode',
                        isDense: true,
                      ),
                    ),
                    TextField(
                      controller: fallbackCtrl,
                      decoration: const InputDecoration(
                        labelText: 'URL / route de repli',
                        hintText: '/orders',
                        isDense: true,
                      ),
                    ),
                    TextField(
                      controller: notesCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Notes',
                        isDense: true,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogCtx).pop(),
                child: const Text('Annuler'),
              ),
              FilledButton(
                key: const ValueKey('deeplink-dialog-save'),
                onPressed: () {
                  final name = nameCtrl.text.trim();
                  final uri = uriCtrl.text.trim();
                  if (name.isEmpty || uri.isEmpty) {
                    setLocal(
                      () => dialogError =
                          'Le libellé et le motif d’URI sont requis.',
                    );
                    return;
                  }
                  final mapping = <String, String>{};
                  for (final token in _splitNavCsv(mappingCtrl.text)) {
                    final eq = token.indexOf('=');
                    if (eq > 0 && eq < token.length - 1) {
                      mapping[token.substring(0, eq).trim()] = token
                          .substring(eq + 1)
                          .trim();
                    }
                  }
                  Navigator.of(dialogCtx).pop(
                    FrontendDeepLinkSpec(
                      id: existing?.id ?? 'fe_dl_${shortid.generate()}',
                      name: name,
                      uriPattern: uri,
                      applicationId: appId,
                      targetRouteId: targetRouteId,
                      paramMapping: mapping,
                      unauthenticatedPolicy: unauthPolicy,
                      fallbackUrl: fallbackCtrl.text.trim(),
                      notes: notesCtrl.text.trim(),
                    ),
                  );
                },
                child: const Text('Enregistrer'),
              ),
            ],
          ),
        ),
      ),
    );
    if (saved == null) return;
    try {
      await widget.controller.upsertFrontendDeepLink(domain.id, saved);
    } on Object catch (error) {
      _showMessage(error is FormatException ? error.message : '$error');
    }
  }

  // ---------------------------------------------------------------------------
  // Construction de l'interface principale
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final catalog = widget.controller.domainCatalog;
        final domains = catalog.domains;
        final selectedDomain = _resolveSelectedDomain(catalog);
        final frontApps = selectedDomain == null
            ? const <Microservice>[]
            : _frontApplicationsFor(catalog, selectedDomain);
        final effectiveAppId = _effectiveTargetAppId(selectedDomain, frontApps);
        final selectedFrontApp = effectiveAppId == null
            ? null
            : frontApps.where((a) => a.id == effectiveAppId).firstOrNull;
        final canPromoteUx =
            selectedDomain != null &&
            widget.controller.project != null &&
            widget.controller.project!.uxSpec.hasContent;

        return Column(
          key: const ValueKey('frontend-navigation-guards-view'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DesignDomainBreadcrumbBar(
              domains: domains,
              selectedDomain: selectedDomain,
              onDomainSelected: _selectDomain,
              segments: [
                if (selectedDomain != null && frontApps.isNotEmpty)
                  buildDesignServiceBreadcrumbSegment(
                    crumbKey: const ValueKey('frontend-app-scope-selector'),
                    optionKeyPrefix: 'frontend-app-scope-option',
                    services: frontApps,
                    selectedService: selectedFrontApp,
                    globalLabel: 'Tous les fronts',
                    globalTooltip:
                        'Afficher et rattacher la navigation partagée sur tous les fronts du domaine applicatif',
                    tooltip: 'Choisir l’applicatif Frontend associé',
                    onServiceSelected: (id) {
                      setState(() {
                        _targetApplicationId = id;
                        _selectedRouteId = null;
                      });
                      widget.controller.setActiveDesignFrontendServiceId(
                        selectedDomain.id,
                        id,
                      );
                    },
                  ),
                const DesignBreadcrumbSegment(
                  key: ValueKey('front-nav-crumb'),
                  label: 'Navigation, Shell & Guards',
                  icon: Icons.alt_route_rounded,
                ),
              ],
              trailing: selectedDomain == null
                  ? null
                  : Tooltip(
                      message: canPromoteUx
                          ? 'Promouvoir non destructivement la navigation Spec UX (shell, routes, guards initiaux)'
                          : 'Ouvrez un projet avec une Spec UX renseignée pour promouvoir',
                      child: OutlinedButton.icon(
                        key: const ValueKey('front-nav-promote-ux-btn'),
                        onPressed: canPromoteUx
                            ? () =>
                                  _promoteFromUx(selectedDomain, effectiveAppId)
                            : null,
                        icon: const Icon(Icons.auto_fix_high_outlined, size: 16),
                        label: const Text('Promouvoir Spec UX'),
                      ),
                    ),
            ),
            const Divider(height: 1, thickness: 1),
            Expanded(
              child: selectedDomain == null
                  ? _buildNoDomainsState(context)
                  : _buildSplitWorkspace(
                      context,
                      domain: selectedDomain,
                      frontApps: frontApps,
                      effectiveAppId: effectiveAppId,
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildNoDomainsState(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 12,
          children: [
            Icon(Icons.alt_route_rounded, size: 42, color: colors.outline),
            Text(
              'Aucun domaine applicatif configuré',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(
              'Créez un domaine applicatif pour concevoir ses shells, routes typées, guards et deep links.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            FilledButton.tonalIcon(
              key: const ValueKey('front-nav-manage-domains-btn'),
              onPressed: () => widget.onManageDomains?.call(),
              icon: const Icon(Icons.domain),
              label: const Text('Gestion des domaines applicatifs'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSplitWorkspace(
    BuildContext context, {
    required FunctionalDomain domain,
    required List<Microservice> frontApps,
    required String? effectiveAppId,
  }) {
    final colors = Theme.of(context).colorScheme;
    final spec = widget.controller.frontendDesignForDomain(domain.id);
    final nav = spec.navigation;
    Widget withFocus(Widget child) => SpecChatFocusScope(
      scopeId: (domain.id, effectiveAppId),
      items: {
        for (final shell in nav.shellsForApplication(effectiveAppId))
          shell.id: 'Shell : ${shell.technicalName}',
        for (final route in nav.routesForApplication(effectiveAppId))
          route.id: 'Route : ${route.path}',
        for (final guard in nav.guardsForApplication(effectiveAppId))
          guard.id: 'Guard : ${guard.technicalName}',
        for (final link in nav.deepLinksForApplication(effectiveAppId))
          link.id: 'Deep link : ${link.uriPattern}',
      },
      child: child,
    );
    final chatPane = FrontendDesignChatPane(
      key: ValueKey('front-nav-chat-${domain.id}'),
      controller: widget.controller,
      domain: domain,
      mode: FrontendDesignWorkspaceMode.navigationAndGuards,
      targetApplicationId: effectiveAppId,
      onCollapse: () => setState(() => _chatFraction = 0),
      pickAttachments: widget.pickAttachments,
      pasteAttachments: widget.pasteAttachments,
      hasClipboardMedia: widget.hasClipboardMedia,
      pasteClipboardMedia: widget.pasteClipboardMedia,
    );
    final rightPane = _buildNavigationWorkbench(
      context,
      domain: domain,
      spec: spec,
      frontApps: frontApps,
      effectiveAppId: effectiveAppId,
    );

    if (_chatFraction <= 0) {
      final split = SpecChatSplitRow(
        children: [
          Container(
            key: const ValueKey('front-nav-chat-collapsed'),
            width: 38,
            color: colors.surfaceContainerLow,
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              spacing: 8,
              children: [
                IconButton(
                  key: const ValueKey('front-nav-chat-expand'),
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Afficher le chat IA',
                  onPressed: () =>
                      setState(() => _chatFraction = _defaultChatFraction),
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
                Icon(
                  Icons.alt_route_rounded,
                  size: 16,
                  color: colors.onSurfaceVariant,
                ),
              ],
            ),
          ),
          const VerticalDivider(width: 1, thickness: 1),
          Expanded(child: rightPane),
        ],
      );
      return withFocus(split);
    }

    final split = LayoutBuilder(
      builder: (context, bounds) {
        final totalWidth = bounds.maxWidth;
        const minChat = 260.0;
        const minRight = 460.0;
        final usable = math.max(0.0, totalWidth - SpecSplitHandle.width);
        final chatWidth = (usable * _chatFraction)
            .clamp(
              math.min(minChat, usable),
              math.max(minChat, usable - minRight),
            )
            .toDouble();
        return SpecChatSplitRow(
          key: _splitKey,
          children: [
            SizedBox(width: chatWidth, child: chatPane),
            SpecSplitHandle(
              onHorizontalDragDown: (details) {
                final box =
                    _splitKey.currentContext?.findRenderObject() as RenderBox?;
                if (box == null) return;
                final localX = box.globalToLocal(details.globalPosition).dx;
                _dragOffset = localX - chatWidth;
              },
              onHorizontalDragUpdate: (details) {
                final box =
                    _splitKey.currentContext?.findRenderObject() as RenderBox?;
                if (box == null || usable <= 0) return;
                final localX = box.globalToLocal(details.globalPosition).dx;
                final next = ((localX - _dragOffset) / usable).clamp(0.18, 0.55);
                setState(() => _chatFraction = next);
              },
              onDoubleTap: () =>
                  setState(() => _chatFraction = _defaultChatFraction),
            ),
            Expanded(child: rightPane),
          ],
        );
      },
    );
    return withFocus(split);
  }

  Widget _buildNavigationWorkbench(
    BuildContext context, {
    required FunctionalDomain domain,
    required FrontendDesignSpec spec,
    required List<Microservice> frontApps,
    required String? effectiveAppId,
  }) {
    final nav = spec.navigation;
    final shells = nav.shellsForApplication(effectiveAppId);
    final routes = nav.routesForApplication(effectiveAppId);
    final guards = nav.guardsForApplication(effectiveAppId);
    final deepLinks = nav.deepLinksForApplication(effectiveAppId);
    final diagnostics = FrontendNavigationDiagnostics.analyze(
      spec,
      targetApplicationId: effectiveAppId,
    );

    _syncErrorPolicyController(domain.id, nav.errorPolicy);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (diagnostics.isNotEmpty) _buildDiagnosticsBanner(context, diagnostics),
        TabBar(
          controller: _tabController,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: [
            Tab(
              key: const ValueKey('front-nav-tab-shells'),
              text: 'Shells & Layouts (${shells.length})',
            ),
            Tab(
              key: const ValueKey('front-nav-tab-routes'),
              text: 'Routes & Paramètres (${routes.length})',
            ),
            Tab(
              key: const ValueKey('front-nav-tab-guards'),
              text: 'Guards & Matrice (${guards.length})',
            ),
            Tab(
              key: const ValueKey('front-nav-tab-deeplinks'),
              text: 'Deep Links & Erreurs (${deepLinks.length})',
            ),
          ],
        ),
        const Divider(height: 1, thickness: 1),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              _buildShellsTab(
                context,
                domain: domain,
                spec: spec,
                frontApps: frontApps,
                effectiveAppId: effectiveAppId,
                shells: shells,
              ),
              _buildRoutesTab(
                context,
                domain: domain,
                spec: spec,
                frontApps: frontApps,
                effectiveAppId: effectiveAppId,
                routes: routes,
              ),
              _buildGuardsAndMatrixTab(
                context,
                domain: domain,
                spec: spec,
                frontApps: frontApps,
                effectiveAppId: effectiveAppId,
                routes: routes,
                guards: guards,
              ),
              _buildDeepLinksAndErrorsTab(
                context,
                domain: domain,
                spec: spec,
                frontApps: frontApps,
                effectiveAppId: effectiveAppId,
                routes: routes,
                guards: guards,
                deepLinks: deepLinks,
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Bandeau de diagnostics temps réel
  // ---------------------------------------------------------------------------

  Widget _buildDiagnosticsBanner(
    BuildContext context,
    List<FrontendNavigationDiagnostic> diagnostics,
  ) {
    final colors = Theme.of(context).colorScheme;
    final errors = diagnostics
        .where((d) => d.severity == FrontendNavigationDiagnosticSeverity.error)
        .length;
    final warnings = diagnostics
        .where(
          (d) => d.severity == FrontendNavigationDiagnosticSeverity.warning,
        )
        .length;
    final infos = diagnostics.length - errors - warnings;

    final bannerBg = errors > 0
        ? colors.errorContainer.withValues(alpha: 0.45)
        : (warnings > 0
              ? Colors.amber.withValues(alpha: 0.16)
              : colors.surfaceContainerHighest);
    final accent = errors > 0
        ? colors.error
        : (warnings > 0 ? Colors.amber.shade800 : colors.primary);

    return Container(
      key: const ValueKey('front-nav-diagnostics-banner'),
      color: bannerBg,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            spacing: 8,
            children: [
              Icon(
                errors > 0
                    ? Icons.error_outline_rounded
                    : (warnings > 0
                          ? Icons.warning_amber_rounded
                          : Icons.info_outline_rounded),
                size: 16,
                color: accent,
              ),
              Expanded(
                child: Text(
                  'Diagnostics de cohérence : '
                  '${errors > 0 ? '$errors erreur(s) · ' : ''}'
                  '${warnings > 0 ? '$warnings avertissement(s)' : ''}'
                  '${infos > 0 ? '${(errors > 0 || warnings > 0) ? ' · ' : ''}$infos info(s)' : ''}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: colors.onSurface,
                  ),
                ),
              ),
              TextButton(
                key: const ValueKey('front-nav-diagnostics-toggle'),
                onPressed: () => setState(
                  () => _diagnosticsExpanded = !_diagnosticsExpanded,
                ),
                child: Text(_diagnosticsExpanded ? 'Masquer' : 'Détails'),
              ),
            ],
          ),
          if (_diagnosticsExpanded)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 4,
                children: [
                  for (final diag in diagnostics)
                    InkWell(
                      onTap: () {
                        _tabController.animateTo(diag.tabIndex.clamp(0, 3));
                        if (diag.tabIndex == 1 && diag.targetId.isNotEmpty) {
                          setState(() => _selectedRouteId = diag.targetId);
                        }
                      },
                      borderRadius: BorderRadius.circular(6),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        child: Row(
                          spacing: 6,
                          children: [
                            Icon(
                              diag.severity ==
                                      FrontendNavigationDiagnosticSeverity.error
                                  ? Icons.cancel_outlined
                                  : (diag.severity ==
                                            FrontendNavigationDiagnosticSeverity
                                                .warning
                                        ? Icons.warning_amber_outlined
                                        : Icons.info_outline),
                              size: 14,
                              color:
                                  diag.severity ==
                                      FrontendNavigationDiagnosticSeverity.error
                                  ? colors.error
                                  : (diag.severity ==
                                            FrontendNavigationDiagnosticSeverity
                                                .warning
                                        ? Colors.amber.shade800
                                        : colors.primary),
                            ),
                            Expanded(
                              child: Text(
                                diag.message,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ),
                            const Icon(Icons.chevron_right_rounded, size: 14),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Onglet 1 : Shells & Layouts
  // ---------------------------------------------------------------------------

  Widget _buildShellsTab(
    BuildContext context, {
    required FunctionalDomain domain,
    required FrontendDesignSpec spec,
    required List<Microservice> frontApps,
    required String? effectiveAppId,
    required List<FrontendShellSpec> shells,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final nav = spec.navigation;

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Shells & Layouts applicatifs',
                      style: theme.textTheme.titleMedium,
                    ),
                    Text(
                      'Coques de navigation responsives (Desktop / Tablette / Mobile), persistance d’état et slots permanents.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              FilledButton.tonalIcon(
                key: const ValueKey('front-nav-add-shell-btn'),
                onPressed: () => _openShellDialog(
                  domain: domain,
                  spec: spec,
                  frontApps: frontApps,
                  defaultAppId: effectiveAppId,
                ),
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Ajouter un shell'),
              ),
            ],
          ),
          Expanded(
            child: shells.isEmpty
                ? Center(
                    child: Text(
                      'Aucun shell défini. Ajoutez un shell ou cliquez sur « Promouvoir Spec UX ».',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  )
                : ListView.separated(
                    itemCount: shells.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final shell = shells[index];
                      final homeRoute = nav.routeById(shell.homeRouteId);
                      final postLogin = nav.routeById(shell.postLoginRouteId);
                      final attachedRoutesCount = nav.routes
                          .where((r) => r.shellId == shell.id)
                          .length;
                      return Card(
                        key: ValueKey('shell-card-${shell.id}'),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 8,
                            children: [
                              Row(
                                spacing: 8,
                                children: [
                                  SpecChatFocusToggle(itemId: shell.id),
                                  Icon(
                                    Icons.view_quilt_outlined,
                                    color: colors.primary,
                                  ),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${shell.technicalName} — ${shell.name}',
                                          style: theme.textTheme.titleSmall
                                              ?.copyWith(
                                                fontWeight: FontWeight.w600,
                                              ),
                                        ),
                                        Text(
                                          '$attachedRoutesCount route(s) rattachée(s) · ${shell.persistenceMode.label}',
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: colors.onSurfaceVariant,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Modifier',
                                    icon: const Icon(Icons.edit_outlined, size: 18),
                                    onPressed: () => _openShellDialog(
                                      domain: domain,
                                      spec: spec,
                                      frontApps: frontApps,
                                      existing: shell,
                                      defaultAppId: effectiveAppId,
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Supprimer',
                                    icon: Icon(
                                      Icons.delete_outline,
                                      size: 18,
                                      color: colors.error,
                                    ),
                                    onPressed: () => widget.controller
                                        .deleteFrontendShell(
                                          domain.id,
                                          shell.id,
                                        ),
                                  ),
                                ],
                              ),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  _InfoPill(
                                    icon: Icons.desktop_windows_outlined,
                                    label: 'Desktop: ${shell.desktopPattern.label}',
                                  ),
                                  _InfoPill(
                                    icon: Icons.tablet_mac_outlined,
                                    label: 'Tablette: ${shell.tabletPattern.label}',
                                  ),
                                  _InfoPill(
                                    icon: Icons.phone_android_outlined,
                                    label: 'Mobile: ${shell.mobilePattern.label}',
                                  ),
                                  if (shell.hasAppBar)
                                    const _InfoPill(label: 'AppBar'),
                                  if (shell.hasBreadcrumbs)
                                    const _InfoPill(label: 'Breadcrumbs'),
                                  if (shell.hasGlobalSearch)
                                    const _InfoPill(label: 'Recherche globale'),
                                  if (shell.hasOfflineBanner)
                                    const _InfoPill(label: 'Bandeau hors-ligne'),
                                ],
                              ),
                              if (homeRoute != null || postLogin != null)
                                Wrap(
                                  spacing: 12,
                                  children: [
                                    if (homeRoute != null)
                                      Text(
                                        'Accueil : ${homeRoute.technicalName} (${homeRoute.path})',
                                        style: theme.textTheme.bodySmall,
                                      ),
                                    if (postLogin != null)
                                      Text(
                                        'Post-login : ${postLogin.technicalName} (${postLogin.path})',
                                        style: theme.textTheme.bodySmall,
                                      ),
                                  ],
                                ),
                              if (shell.notes.isNotEmpty)
                                Text(
                                  shell.notes,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Onglet 2 : Routes typées & Paramètres (Maître-Détail)
  // ---------------------------------------------------------------------------

  Widget _buildRoutesTab(
    BuildContext context, {
    required FunctionalDomain domain,
    required FrontendDesignSpec spec,
    required List<Microservice> frontApps,
    required String? effectiveAppId,
    required List<FrontendRouteSpec> routes,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final query = _routeSearchQuery.trim().toLowerCase();
    final filtered = routes
        .where(
          (r) =>
              query.isEmpty ||
              r.name.toLowerCase().contains(query) ||
              r.technicalName.toLowerCase().contains(query) ||
              r.path.toLowerCase().contains(query),
        )
        .toList();

    final selectedRoute =
        filtered.where((r) => r.id == _selectedRouteId).firstOrNull ??
        filtered.firstOrNull;

    int depthOf(FrontendRouteSpec route) {
      var depth = 0;
      var currentParent = route.parentRouteId;
      final visited = <String>{route.id};
      while (currentParent.isNotEmpty && depth < 4) {
        if (!visited.add(currentParent)) break;
        final parent = spec.navigation.routeById(currentParent);
        if (parent == null) break;
        depth++;
        currentParent = parent.parentRouteId;
      }
      return depth;
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Colonne gauche : Arborescence des routes
        SizedBox(
          width: 320,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.all(10),
                child: Row(
                  spacing: 6,
                  children: [
                    Expanded(
                      child: TextField(
                        decoration: const InputDecoration(
                          hintText: 'Filtrer les routes…',
                          prefixIcon: Icon(Icons.search, size: 16),
                          isDense: true,
                        ),
                        onChanged: (v) => setState(() => _routeSearchQuery = v),
                      ),
                    ),
                    IconButton.filledTonal(
                      key: const ValueKey('front-nav-add-route-btn'),
                      tooltip: 'Nouvelle route typée',
                      onPressed: () => _openRouteDialog(
                        domain: domain,
                        spec: spec,
                        frontApps: frontApps,
                        defaultAppId: effectiveAppId,
                      ),
                      icon: const Icon(Icons.add, size: 18),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, thickness: 1),
              Expanded(
                child: filtered.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            'Aucune route définie.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                      )
                    : ListView.separated(
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) =>
                            const Divider(height: 1, thickness: 0.5),
                        itemBuilder: (context, index) {
                          final route = filtered[index];
                          final isSelected = selectedRoute?.id == route.id;
                          final depth = depthOf(route);
                          return InkWell(
                            key: ValueKey('route-tile-${route.id}'),
                            onTap: () =>
                                setState(() => _selectedRouteId = route.id),
                            child: Container(
                              color: isSelected
                                  ? colors.primaryContainer.withValues(
                                      alpha: 0.45,
                                    )
                                  : null,
                              padding: EdgeInsets.fromLTRB(
                                12.0 + depth * 14.0,
                                8,
                                10,
                                8,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                spacing: 4,
                                children: [
                                  Row(
                                    spacing: 6,
                                    children: [
                                      SpecChatFocusToggle(itemId: route.id),
                                      Icon(
                                        route.isPublic
                                            ? Icons.lock_open_outlined
                                            : Icons.alt_route_rounded,
                                        size: 15,
                                        color: route.isPublic
                                            ? Colors.green.shade700
                                            : colors.primary,
                                      ),
                                      Expanded(
                                        child: Text(
                                          route.technicalName,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.labelLarge
                                              ?.copyWith(
                                                fontWeight: FontWeight.w600,
                                              ),
                                        ),
                                      ),
                                      if (route.guardIds.isNotEmpty)
                                        _InfoPill(
                                          label: '${route.guardIds.length}G',
                                        ),
                                    ],
                                  ),
                                  Text(
                                    '${route.path} · ${route.name}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                  ContractPhaseStatusStrip(
                                    keyPrefix: 'front-route-${route.id}',
                                    states: route.states,
                                    onStageTap: (stage) => _cycleRouteStage(
                                      domain.id,
                                      route,
                                      stage,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
        const VerticalDivider(width: 1, thickness: 1),
        // Colonne droite : Inspecteur de la route sélectionnée
        Expanded(
          child: selectedRoute == null
              ? Center(
                  child: Text(
                    'Sélectionnez ou ajoutez une route pour configurer ses paramètres typés.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                )
              : _buildRouteInspector(
                  context,
                  domain: domain,
                  spec: spec,
                  frontApps: frontApps,
                  effectiveAppId: effectiveAppId,
                  route: selectedRoute,
                ),
        ),
      ],
    );
  }

  Widget _buildRouteInspector(
    BuildContext context, {
    required FunctionalDomain domain,
    required FrontendDesignSpec spec,
    required List<Microservice> frontApps,
    required String? effectiveAppId,
    required FrontendRouteSpec route,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final shell = spec.navigation.shellById(route.shellId);
    final screen = spec.screenById(route.linkedScreenId);
    final parent = spec.navigation.routeById(route.parentRouteId);
    final guards = <FrontendRouteGuardSpec>[
      for (final gid in route.guardIds) ?spec.navigation.guardById(gid),
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          Row(
            spacing: 8,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${route.technicalName} — ${route.name}',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      '${route.path}'
                      '${route.routeName.isNotEmpty ? ' · nom: ${route.routeName}' : ''}'
                      ' · v${route.version}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              OutlinedButton.icon(
                onPressed: () => _openRouteDialog(
                  domain: domain,
                  spec: spec,
                  frontApps: frontApps,
                  existing: route,
                  defaultAppId: effectiveAppId,
                ),
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: const Text('Modifier'),
              ),
              IconButton(
                tooltip: 'Supprimer cette route',
                icon: Icon(Icons.delete_outline, color: colors.error),
                onPressed: () =>
                    widget.controller.deleteFrontendRoute(domain.id, route.id),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _InfoPill(label: route.presentation.label),
              _InfoPill(
                label: route.isPublic ? 'Publique' : 'Protégée',
              ),
              if (shell != null)
                _InfoPill(
                  icon: Icons.view_quilt_outlined,
                  label: 'Shell: ${shell.technicalName}',
                ),
              if (screen != null)
                _InfoPill(
                  icon: Icons.web_outlined,
                  label: 'Écran: ${screen.technicalName}',
                ),
              if (parent != null)
                _InfoPill(
                  icon: Icons.subdirectory_arrow_right,
                  label: 'Parent: ${parent.technicalName}',
                ),
            ],
          ),
          if (guards.isNotEmpty)
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('Guards actifs :', style: theme.textTheme.labelMedium),
                for (final g in guards)
                  Chip(
                    visualDensity: VisualDensity.compact,
                    avatar: const Icon(Icons.shield_outlined, size: 14),
                    label: Text('P${g.priority} · ${g.technicalName}'),
                  ),
              ],
            ),
          const Divider(),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Paramètres typés (${route.params.length})',
                  style: theme.textTheme.titleSmall,
                ),
              ),
              FilledButton.tonalIcon(
                key: const ValueKey('front-nav-add-param-btn'),
                onPressed: () => _openParamDialog(domain: domain, route: route),
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Ajouter paramètre'),
              ),
            ],
          ),
          if (route.params.isEmpty)
            Text(
              'Aucun paramètre déclaré (ajoutez des paramètres :path ou ?query).',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            )
          else
            Column(
              spacing: 8,
              children: [
                for (var i = 0; i < route.params.length; i++)
                  _buildParamCard(context, domain, route, route.params[i], i),
              ],
            ),
          if (route.notes.isNotEmpty) ...[
            const Divider(),
            Text('Notes', style: theme.textTheme.labelMedium),
            Text(route.notes, style: theme.textTheme.bodySmall),
          ],
        ],
      ),
    );
  }

  Widget _buildParamCard(
    BuildContext context,
    FunctionalDomain domain,
    FrontendRouteSpec route,
    FrontendRouteParamSpec param,
    int index,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        dense: true,
        title: Row(
          spacing: 8,
          children: [
            _InfoPill(label: param.location.name.toUpperCase()),
            Text(
              '${param.name} : ${param.type}',
              style: theme.textTheme.labelLarge,
            ),
            if (param.required) const _InfoPill(label: 'Requis'),
            if (param.linkedValueObjectName.isNotEmpty)
              _InfoPill(label: 'VO: ${param.linkedValueObjectName}'),
          ],
        ),
        subtitle: Text(
          [
            if (param.defaultValue.isNotEmpty) 'défaut: ${param.defaultValue}',
            if (param.validationRule.isNotEmpty) param.validationRule,
            'si invalide: ${param.invalidPolicy.label}',
          ].join(' · '),
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(Icons.edit_outlined, size: 16),
              onPressed: () => _openParamDialog(
                domain: domain,
                route: route,
                existing: param,
                existingIndex: index,
              ),
            ),
            IconButton(
              icon: Icon(Icons.delete_outline, size: 16, color: colors.error),
              onPressed: () {
                final next = List<FrontendRouteParamSpec>.from(route.params)
                  ..removeAt(index);
                widget.controller.upsertFrontendRoute(
                  domain.id,
                  route.copyWith(params: next),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Onglet 3 : Guards & Matrice d'accès interactive
  // ---------------------------------------------------------------------------

  Widget _buildGuardsAndMatrixTab(
    BuildContext context, {
    required FunctionalDomain domain,
    required FrontendDesignSpec spec,
    required List<Microservice> frontApps,
    required String? effectiveAppId,
    required List<FrontendRouteSpec> routes,
    required List<FrontendRouteGuardSpec> guards,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final nav = spec.navigation;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Catalogue des Guards (ordonnés par priorité)',
                      style: theme.textTheme.titleMedium,
                    ),
                    Text(
                      'Pipeline réactif d’authentification, RBAC, feature flags et garde de sortie.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              FilledButton.tonalIcon(
                key: const ValueKey('front-nav-add-guard-btn'),
                onPressed: () => _openGuardDialog(
                  domain: domain,
                  spec: spec,
                  frontApps: frontApps,
                  defaultAppId: effectiveAppId,
                ),
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Ajouter un guard'),
              ),
            ],
          ),
          if (guards.isEmpty)
            Text(
              'Aucun guard défini pour cette portée.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            )
          else
            Column(
              spacing: 8,
              children: [
                for (final guard in guards)
                  Card(
                    key: ValueKey('guard-card-${guard.id}'),
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 6,
                        children: [
                          Row(
                            spacing: 8,
                            children: [
                              SpecChatFocusToggle(itemId: guard.id),
                              _InfoPill(label: 'P${guard.priority}'),
                              Icon(
                                Icons.shield_outlined,
                                size: 16,
                                color: colors.primary,
                              ),
                              Expanded(
                                child: Text(
                                  '${guard.technicalName} — ${guard.name}',
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              ContractPhaseStatusStrip(
                                keyPrefix: 'front-guard-${guard.id}',
                                states: guard.states,
                                onStageTap: (stage) => _cycleGuardStage(
                                  domain.id,
                                  guard,
                                  stage,
                                ),
                              ),
                              IconButton(
                                tooltip: 'Modifier',
                                icon: const Icon(Icons.edit_outlined, size: 17),
                                onPressed: () => _openGuardDialog(
                                  domain: domain,
                                  spec: spec,
                                  frontApps: frontApps,
                                  existing: guard,
                                  defaultAppId: effectiveAppId,
                                ),
                              ),
                              IconButton(
                                tooltip: 'Supprimer',
                                icon: Icon(
                                  Icons.delete_outline,
                                  size: 17,
                                  color: colors.error,
                                ),
                                onPressed: () => widget.controller
                                    .deleteFrontendGuard(domain.id, guard.id),
                              ),
                            ],
                          ),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              _InfoPill(label: guard.kind.label),
                              _InfoPill(label: guard.failureAction.label),
                              if (guard.reactiveStateSource.isNotEmpty)
                                _InfoPill(
                                  label: 'État: ${guard.reactiveStateSource}',
                                ),
                              if (guard.failureAction ==
                                  FrontendGuardFailureAction.redirect)
                                _InfoPill(
                                  label:
                                      '→ ${nav.routeById(guard.redirectRouteId)?.path ?? (guard.redirectRouteId.isEmpty ? 'non défini' : guard.redirectRouteId)}',
                                ),
                              if (guard.failureAction ==
                                      FrontendGuardFailureAction.redirect &&
                                  guard.preserveRedirectParam)
                                _InfoPill(
                                  label: guard.enforceInternalRelativeRedirect
                                      ? 'Anti-open-redirect ✓'
                                      : 'Open-redirect non protégé !',
                                ),
                              if (guard.requiredRolesOrPermissions.isNotEmpty)
                                _InfoPill(
                                  label:
                                      'Rôles: ${guard.requiredRolesOrPermissions.join(', ')}',
                                ),
                              if (guard.linkedRuleCodes.isNotEmpty)
                                _InfoPill(
                                  label:
                                      'Règles: ${guard.linkedRuleCodes.join(', ')}',
                                ),
                            ],
                          ),
                          if (guard.description.isNotEmpty)
                            Text(
                              guard.description,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          const Divider(),
          Text(
            'Matrice interactive Routes × Guards',
            style: theme.textTheme.titleMedium,
          ),
          if (routes.isEmpty || guards.isEmpty)
            Text(
              'Ajoutez au moins une route et un guard pour activer la matrice d’accès.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            )
          else
            SingleChildScrollView(
              key: const ValueKey('front-nav-access-matrix'),
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columnSpacing: 18,
                headingRowHeight: 40,
                dataRowMinHeight: 40,
                dataRowMaxHeight: 48,
                columns: [
                  const DataColumn(label: Text('Route')),
                  const DataColumn(label: Text('Accès')),
                  for (final guard in guards)
                    DataColumn(
                      label: Tooltip(
                        message: '${guard.name} (P${guard.priority})',
                        child: Text(guard.technicalName),
                      ),
                    ),
                ],
                rows: [
                  for (final route in routes)
                    DataRow(
                      cells: [
                        DataCell(
                          Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                route.technicalName,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                route.path,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        DataCell(
                          _InfoPill(
                            label: route.isPublic ? 'Publique' : 'Protégée',
                          ),
                        ),
                        for (final guard in guards)
                          DataCell(
                            Checkbox(
                              key: ValueKey(
                                'front-nav-matrix-cell-${route.id}-${guard.id}',
                              ),
                              value: route.guardIds.contains(guard.id),
                              onChanged: (_) => widget.controller
                                  .toggleFrontendRouteGuard(
                                    domain.id,
                                    routeId: route.id,
                                    guardId: guard.id,
                                  ),
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Onglet 4 : Deep Links, Politique d'Erreurs & Checklist Tests Build
  // ---------------------------------------------------------------------------

  Widget _buildDeepLinksAndErrorsTab(
    BuildContext context, {
    required FunctionalDomain domain,
    required FrontendDesignSpec spec,
    required List<Microservice> frontApps,
    required String? effectiveAppId,
    required List<FrontendRouteSpec> routes,
    required List<FrontendRouteGuardSpec> guards,
    required List<FrontendDeepLinkSpec> deepLinks,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final policy = spec.navigation.errorPolicy;

    Future<void> updatePolicy(FrontendNavigationErrorPolicy next) async {
      await widget.controller.updateFrontendNavigationErrorPolicy(
        domain.id,
        next,
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Deep Links externes', style: theme.textTheme.titleMedium),
                    Text(
                      'Correspondance entre URIs externes et routes internes, incluant la reprise post-authentification.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              FilledButton.tonalIcon(
                key: const ValueKey('front-nav-add-deeplink-btn'),
                onPressed: () => _openDeepLinkDialog(
                  domain: domain,
                  spec: spec,
                  frontApps: frontApps,
                  defaultAppId: effectiveAppId,
                ),
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Ajouter un deep link'),
              ),
            ],
          ),
          if (deepLinks.isEmpty)
            Text(
              'Aucun deep link configuré.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            )
          else
            Column(
              spacing: 8,
              children: [
                for (final link in deepLinks)
                  Card(
                    key: ValueKey('deeplink-card-${link.id}'),
                    margin: EdgeInsets.zero,
                    child: ListTile(
                      leading: SpecChatFocusToggle(itemId: link.id),
                      title: Text(
                        '${link.name} — ${link.uriPattern}',
                        style: theme.textTheme.labelLarge,
                      ),
                      subtitle: Text(
                        'Cible : ${spec.navigation.routeById(link.targetRouteId)?.path ?? link.targetRouteId} · '
                        'Non authentifié : ${link.unauthenticatedPolicy.label}'
                        '${link.fallbackUrl.isNotEmpty ? ' · Fallback : ${link.fallbackUrl}' : ''}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.edit_outlined, size: 17),
                            onPressed: () => _openDeepLinkDialog(
                              domain: domain,
                              spec: spec,
                              frontApps: frontApps,
                              existing: link,
                              defaultAppId: effectiveAppId,
                            ),
                          ),
                          IconButton(
                            icon: Icon(
                              Icons.delete_outline,
                              size: 17,
                              color: colors.error,
                            ),
                            onPressed: () => widget.controller
                                .deleteFrontendDeepLink(domain.id, link.id),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          const Divider(),
          Text(
            'Politique d’erreurs système (404 / 403 / 401 / 500)',
            style: theme.textTheme.titleMedium,
          ),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [
                  Row(
                    spacing: 12,
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          key: const ValueKey('front-nav-error-404'),
                          isExpanded: true,
                          initialValue:
                              routes.any((r) => r.id == policy.notFoundRouteId)
                              ? policy.notFoundRouteId
                              : '',
                          decoration: const InputDecoration(
                            labelText: 'Route 404 (Introuvable)',
                            isDense: true,
                          ),
                          items: [
                            const DropdownMenuItem(
                              value: '',
                              child: Text(
                                '— Vue 404 par défaut —',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            for (final r in routes)
                              DropdownMenuItem(
                                value: r.id,
                                child: Text(
                                  '${r.technicalName} (${r.path})',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: (v) => updatePolicy(
                            policy.copyWith(notFoundRouteId: v ?? ''),
                          ),
                        ),
                      ),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          key: const ValueKey('front-nav-error-403'),
                          isExpanded: true,
                          initialValue:
                              routes.any((r) => r.id == policy.forbiddenRouteId)
                              ? policy.forbiddenRouteId
                              : '',
                          decoration: const InputDecoration(
                            labelText: 'Route 403 (Accès refusé)',
                            isDense: true,
                          ),
                          items: [
                            const DropdownMenuItem(
                              value: '',
                              child: Text(
                                '— Vue 403 par défaut —',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            for (final r in routes)
                              DropdownMenuItem(
                                value: r.id,
                                child: Text(
                                  '${r.technicalName} (${r.path})',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: (v) => updatePolicy(
                            policy.copyWith(forbiddenRouteId: v ?? ''),
                          ),
                        ),
                      ),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          key: const ValueKey('front-nav-error-401'),
                          isExpanded: true,
                          initialValue:
                              routes.any(
                                (r) =>
                                    r.id == policy.unauthorizedRedirectRouteId,
                              )
                              ? policy.unauthorizedRedirectRouteId
                              : '',
                          decoration: const InputDecoration(
                            labelText: 'Redirection 401 (Session expirée)',
                            isDense: true,
                          ),
                          items: [
                            const DropdownMenuItem(
                              value: '',
                              child: Text(
                                '— Route login par défaut —',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            for (final r in routes)
                              DropdownMenuItem(
                                value: r.id,
                                child: Text(
                                  '${r.technicalName} (${r.path})',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: (v) => updatePolicy(
                            policy.copyWith(
                              unauthorizedRedirectRouteId: v ?? '',
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  TextField(
                    key: const ValueKey('front-nav-error-fallback-msg'),
                    controller: _errorFallbackMsgCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Message de repli (erreur 500 / route cassée)',
                      hintText:
                          'ex. Une erreur inattendue est survenue. Veuillez réessayer.',
                      isDense: true,
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: CheckboxListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: const Text(
                            'Proposer une action « Réessayer / Retour accueil »',
                          ),
                          value: policy.allowRetryAction,
                          onChanged: (v) => updatePolicy(
                            policy.copyWith(allowRetryAction: v ?? true),
                          ),
                        ),
                      ),
                      FilledButton.tonal(
                        key: const ValueKey('front-nav-save-error-policy-btn'),
                        onPressed: () async {
                          await updatePolicy(
                            policy.copyWith(
                              errorFallbackMessage:
                                  _errorFallbackMsgCtrl.text.trim(),
                            ),
                          );
                          _showMessage('Politique d’erreurs enregistrée.');
                        },
                        child: const Text('Enregistrer le message'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const Divider(),
          Text(
            'Checklist de tests unitaires générés pour Build',
            style: theme.textTheme.titleSmall,
          ),
          Card(
            margin: EdgeInsets.zero,
            color: colors.surfaceContainerLow,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  Text(
                    '• ${routes.length} route(s) typée(s) : résolution nominale, montage shell et validation des paramètres path/query.',
                    style: theme.textTheme.bodySmall,
                  ),
                  Text(
                    '• ${guards.length} guard(s) : redirections 401/403, réactivité au changement d’état et rejet des redirections externes (anti-open-redirect).',
                    style: theme.textTheme.bodySmall,
                  ),
                  Text(
                    '• ${deepLinks.length} deep link(s) : ouverture à froid, mapping de paramètres et reprise après login.',
                    style: theme.textTheme.bodySmall,
                  ),
                  Text(
                    '• Routes d’erreurs : rendu 404 sur URL inconnue, 403 sur accès refusé et bouton de reprise.',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoPill extends StatelessWidget {
  const _InfoPill({required this.label, this.icon});

  final String label;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          if (icon != null) Icon(icon, size: 12, color: colors.onSurfaceVariant),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
