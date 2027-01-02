/// Vue principale de Construire ([BuildDesignItemsView]),
/// présentant par domaine fonctionnel la liste des items de design porteurs des
/// 4 indicateurs d'avancement (`Value Objects` Domaine & Shared Kernel,
/// `Modèles & Contrats`, `Cas d'usage` et `Sagas`), la gouvernance des jalons
/// d'itération ([DomainIterationSnapshotBar]) et les indicateurs non-intrusifs
/// de dérive (`badge_only`).
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../../models/build_design_item.dart';
import '../../models/domain_catalog.dart';
import '../../models/domain_contracts.dart';
import '../../models/frontend_design_spec.dart';
import '../../models/value_object_spec.dart';
import '../../services/design_evolution_analyzer.dart';
import '../../services/exporters/build_hexa_prompt_generator.dart';
import '../../services/exporters/build_prompts_folder_exporter.dart';
import '../../services/spec_forge_controller.dart';
import '../design/contract_entry_view.dart'
    show
        ContractPhaseStatusStrip,
        contractStageIcons,
        contractStageLabels,
        contractStatusColor,
        contractStatusLabels,
        contractTypeColor;
import '../design/design_domain_breadcrumb.dart';
import '../design/iteration_snapshot_dialogs.dart'
    show
        ArtifactEvolutionDiffDialog,
        DomainIterationSnapshotBar,
        EvolutionDriftBadge,
        SemVerBumpActionChip;
import '../spec_forge_glass.dart';
import '../spec_forge_prism_scope.dart';
import '../workspace/markdown_viewer_dialog.dart';
import 'build_prompts_selection_view.dart';
import 'build_tech_stacks_dialog.dart';

/// Contrôleur permettant au shell parent d'observer le niveau courant de
/// [BuildDesignItemsView] (`0` = items de design, `1` = sélection des prompts IA)
/// et de déclencher le retour arrière depuis l'`AppBar`.
class BuildNavigationController extends ChangeNotifier {
  int _level = 0;
  VoidCallback? _backCallback;
  Object? _owner;

  /// Niveau courant du fil d'Ariane (`0` = liste des items, `1` = prompts IA).
  int get level => _level;

  void _attach(Object owner, int level, VoidCallback backCallback) {
    _owner = owner;
    _level = level;
    _backCallback = backCallback;
  }

  void _detach(Object owner) {
    if (_owner != owner) return;
    _owner = null;
    _backCallback = null;
    _level = 0;
  }

  void _updateLevel(int level) {
    if (_level == level) return;
    _level = level;
    notifyListeners();
  }

  /// Réinitialise le niveau mémorisé sans notifier (appelé lors du changement d'onglet).
  void reset() {
    _level = 0;
  }

  /// Remonte d'un niveau dans [BuildDesignItemsView].
  void goBack() {
    _backCallback?.call();
  }
}

/// Vue de suivi Build affichant, pour le domaine sélectionné dans le fil
/// d'Ariane, la sélection multiple des cartes des modèles/contrats, cas d'usage
/// et sagas ainsi que leurs 4 indicateurs d'avancement ([ContractStage]), puis
/// la page « Sélection des Prompts IA » en Architecture Hexagonale.
class BuildDesignItemsView extends StatefulWidget {
  /// Crée la vue Build connectée au [controller].
  const BuildDesignItemsView({
    required this.controller,
    this.onManageDomains,
    this.onItemTap,
    this.initialDomainId,
    this.navigationController,
    this.editableIndicators = true,
    this.showFilters = true,
    this.onCopiedPrompt,
    this.pickDirectory,
    this.onExportedPrompts,
    this.nowProvider,
    this.markdownViewerSurfaceBuilder,
    this.markdownBrowserLauncher,
    super.key,
  });

  /// Contrôleur principal exposant le catalogue des domaines et la persistance.
  final SpecForgeController controller;

  /// Ouvre la gestion des domaines lorsqu'aucun domaine n'existe encore.
  final VoidCallback? onManageDomains;

  /// Callback optionnelle notifiée lors du clic sur la carte d'un item Build
  /// (en complément du basculement de sa sélection multiple).
  final ValueChanged<BuildDesignItem>? onItemTap;

  /// Identifiant optionnel du domaine sélectionné à l'ouverture.
  final String? initialDomainId;

  /// Contrôleur optionnel exposant le niveau courant à l'`AppBar` du shell.
  final BuildNavigationController? navigationController;

  /// Autorise la modification directe des 4 indicateurs d'avancement au clic.
  final bool editableIndicators;

  /// Affiche la barre de recherche et de filtrage rapide en haut du domaine.
  final bool showFilters;

  /// Callback optionnelle notifiée avec le Markdown copié dans la page Prompts IA (tests).
  final ValueChanged<String>? onCopiedPrompt;

  /// Sélecteur de dossier injectable pour l'export des prompts (natif Windows par défaut).
  final DirectoryPickerCallback? pickDirectory;

  /// Callback optionnelle notifiée après l'export des prompts vers un dossier.
  final ValueChanged<BuildPromptsFolderExportResult>? onExportedPrompts;

  /// Fournisseur d'horodatage injectable pour les tests déterministes.
  final DateTime Function()? nowProvider;

  /// Substitut optionnel de la WebView pour l'aperçu Markdown des prompts (tests).
  final SpecMarkdownViewerSurfaceBuilder? markdownViewerSurfaceBuilder;

  /// Lanceur navigateur optionnel pour l'aperçu Markdown des prompts (tests).
  final SpecMarkdownBrowserLauncher? markdownBrowserLauncher;

  @override
  State<BuildDesignItemsView> createState() => _BuildDesignItemsViewState();
}

class _BuildDesignItemsViewState extends State<BuildDesignItemsView> {
  final TextEditingController _searchController = TextEditingController();
  final PageController _pages = PageController();
  final Set<BuildDesignItemKind> _collapsedKinds = <BuildDesignItemKind>{};
  final Map<String, Set<String>> _selectedKeysByDomain =
      <String, Set<String>>{};
  final Map<String, String?> _selectedServiceIdByDomain = <String, String?>{};
  String? _selectedDomainId;
  int _level = 0;
  ContractStage? _stageFilter;
  ContractStatus? _statusFilter;
  final Map<ContractStage, BuildStageFlagFilter> _stageFlags =
      <ContractStage, BuildStageFlagFilter>{};
  ArtifactEvolutionState? _evolutionFilter;
  bool _actionableOnlyFilter = false;
  bool _removedBannerExpanded = true;
  BuildPromptGenerationMode _promptMode =
      BuildPromptGenerationMode.autoByBaseline;

  static String _selectionKey(BuildDesignItem item) =>
      '${item.kind.name}:${item.id}';

  bool get _isCodeReadyActive =>
      _stageFlags.length ==
          BuildDomainDesignItems.codeReadyStageFlags.length &&
      BuildDomainDesignItems.codeReadyStageFlags.entries.every(
        (entry) => _stageFlags[entry.key] == entry.value,
      );

  bool get _hasActiveFilters =>
      _searchController.text.trim().isNotEmpty ||
      _stageFilter != null ||
      _statusFilter != null ||
      _stageFlags.isNotEmpty ||
      _evolutionFilter != null ||
      _actionableOnlyFilter;

  bool _hasEffectiveFilters(BuildDomainDesignItems projection) =>
      _searchController.text.trim().isNotEmpty ||
      _stageFilter != null ||
      _statusFilter != null ||
      _stageFlags.isNotEmpty ||
      (projection.hasBaseline &&
          (_evolutionFilter != null || _actionableOnlyFilter));

  @override
  void initState() {
    super.initState();
    if (widget.showFilters) {
      _stageFlags.addAll(BuildDomainDesignItems.codeReadyStageFlags);
    }
    _selectedDomainId =
        widget.initialDomainId ?? widget.controller.activeDesignDomainId;
    _searchController.addListener(_onSearchChanged);
    widget.navigationController?._attach(this, _level, _handleBackFromShell);
  }

  @override
  void didUpdateWidget(BuildDesignItemsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.navigationController != widget.navigationController) {
      oldWidget.navigationController?._detach(this);
      widget.navigationController?._attach(this, _level, _handleBackFromShell);
    }
    if (widget.initialDomainId != null &&
        widget.initialDomainId != oldWidget.initialDomainId) {
      _selectedDomainId = widget.initialDomainId;
      _level = 0;
      widget.navigationController?._updateLevel(0);
      if (_pages.hasClients) {
        _pages.jumpToPage(0);
      }
    }
  }

  @override
  void dispose() {
    widget.navigationController?._detach(this);
    _pages.dispose();
    _searchController
      ..removeListener(_onSearchChanged)
      ..dispose();
    super.dispose();
  }

  void _handleBackFromShell() {
    if (_level > 0) {
      _goToLevel(_level - 1);
    }
  }

  void _goToLevel(int level) {
    final clamped = level.clamp(0, 1);
    if (_level == clamped) return;
    setState(() => _level = clamped);
    widget.navigationController?._updateLevel(clamped);
    if (_pages.hasClients) {
      unawaited(
        _pages.animateToPage(
          clamped,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOutCubic,
        ),
      );
    }
  }

  void _onSearchChanged() {
    if (mounted) setState(() {});
  }

  FunctionalDomain? _resolveSelectedDomain(List<FunctionalDomain> domains) {
    final effectiveId =
        _selectedDomainId ?? widget.controller.activeDesignDomainId;
    return domains.where((domain) => domain.id == effectiveId).firstOrNull ??
        domains.firstOrNull;
  }

  void _selectDomain(FunctionalDomain domain, FunctionalDomain? current) {
    final changed = domain.id != current?.id;
    if (!changed && widget.controller.activeDesignDomainId == domain.id) {
      return;
    }
    if (changed && _pages.hasClients) {
      _pages.jumpToPage(0);
    }
    setState(() {
      if (changed) _level = 0;
      _selectedDomainId = domain.id;
    });
    widget.controller.setActiveDesignDomainId(domain.id);
    if (changed) {
      widget.navigationController?._updateLevel(0);
    }
  }

  bool _isItemSelected(String domainId, BuildDesignItem item) =>
      _selectedKeysByDomain[domainId]?.contains(_selectionKey(item)) ?? false;

  List<BuildDesignItem> _selectedItemsOf(BuildDomainDesignItems projection) {
    final selectedKeys = _selectedKeysByDomain[projection.domainId];
    if (selectedKeys == null || selectedKeys.isEmpty) {
      return const <BuildDesignItem>[];
    }
    return <BuildDesignItem>[
      for (final item in projection.allItems)
        if (selectedKeys.contains(_selectionKey(item))) item,
    ];
  }

  void _toggleItemSelection(String domainId, BuildDesignItem item) {
    setState(() {
      final set = _selectedKeysByDomain.putIfAbsent(domainId, () => <String>{});
      final key = _selectionKey(item);
      if (!set.remove(key)) {
        set.add(key);
      }
    });
    widget.onItemTap?.call(item);
  }

  void _toggleItemsBatch(
    String domainId,
    Iterable<BuildDesignItem> items, {
    required bool select,
  }) {
    setState(() {
      final set = _selectedKeysByDomain.putIfAbsent(domainId, () => <String>{});
      for (final item in items) {
        final key = _selectionKey(item);
        if (select) {
          set.add(key);
        } else {
          set.remove(key);
        }
      }
    });
  }

  void _clearDomainSelection(String domainId) {
    setState(() {
      _selectedKeysByDomain[domainId]?.clear();
    });
  }

  void _toggleSection(BuildDesignItemKind kind) {
    setState(() {
      if (!_collapsedKinds.remove(kind)) {
        _collapsedKinds.add(kind);
      }
    });
  }

  void _resetFilters() {
    _searchController.clear();
    setState(() {
      _stageFilter = null;
      _statusFilter = null;
      _stageFlags.clear();
      _evolutionFilter = null;
      _actionableOnlyFilter = false;
    });
  }

  Future<void> _applyItemVersionBump(
    FunctionalDomain domain,
    BuildDesignItem item,
    String newVersion,
  ) async {
    final evolution = item.evolution;
    if (evolution == null) return;
    try {
      await widget.controller.applyDesignArtifactVersionBump(
        domainId: domain.id,
        kind: evolution.kind,
        artifactId: item.id,
        newVersion: newVersion,
        valueObjectScope: item.valueObjectScope,
      );
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(error is FormatException ? error.message : '$error'),
        ),
      );
    }
  }

  Future<void> _cycleItemStage(
    FunctionalDomain domain,
    BuildDesignItem item,
    ContractStage stage,
  ) async {
    try {
      switch (item.kind) {
        case BuildDesignItemKind.valueObject:
          await widget.controller.updateValueObjectStageStatus(
            voId: item.id,
            scope: item.valueObjectScope ?? ValueObjectScope.domain,
            domainId: domain.id,
            stage: stage,
          );
        case BuildDesignItemKind.model:
          final contracts = domain.contracts;
          final node = contracts?.entryById(item.id);
          if (contracts == null || node == null) return;
          final prevDetail =
              contracts.details[node.id] ?? ContractDetails.defaults;
          final nextStates = Map<ContractStage, ContractStatus>.from(
            prevDetail.states,
          )..[stage] = nextContractStatus(prevDetail.states[stage]);
          final updated = contracts.edit(
            node,
            node.type,
            prevDetail.copyWith(states: nextStates),
          );
          await widget.controller.updateDomainContracts(domain.id, updated);
        case BuildDesignItemKind.useCase:
          final spec = domain.useCaseOrchestration;
          if (spec == null) return;
          var found = false;
          final nextUseCases = [
            for (final uc in spec.useCases)
              if (uc.id == item.id)
                () {
                  found = true;
                  final nextStates = Map<ContractStage, ContractStatus>.from(
                    uc.states,
                  )..[stage] = nextContractStatus(uc.states[stage]);
                  return uc.copyWith(states: nextStates);
                }()
              else
                uc,
          ];
          if (!found) return;
          await widget.controller.updateUseCaseOrchestration(
            domain.id,
            spec.copyWith(useCases: nextUseCases),
          );
        case BuildDesignItemKind.saga:
          final spec = domain.useCaseOrchestration;
          if (spec == null) return;
          var found = false;
          final nextSagas = [
            for (final saga in spec.sagas)
              if (saga.id == item.id)
                () {
                  found = true;
                  final nextStates = Map<ContractStage, ContractStatus>.from(
                    saga.states,
                  )..[stage] = nextContractStatus(saga.states[stage]);
                  return saga.copyWith(states: nextStates);
                }()
              else
                saga,
          ];
          if (!found) return;
          await widget.controller.updateUseCaseOrchestration(
            domain.id,
            spec.copyWith(sagas: nextSagas),
          );
        case BuildDesignItemKind.uiComponent:
          final frontend = domain.frontendDesign;
          if (frontend == null) return;
          var found = false;
          final nextComponents = <FrontendUiComponentSpec>[
            for (final comp in frontend.components)
              if (comp.id == item.id)
                () {
                  found = true;
                  final nextStates = Map<ContractStage, ContractStatus>.from(
                    comp.states,
                  )..[stage] = nextContractStatus(comp.states[stage]);
                  return comp.copyWith(states: nextStates);
                }()
              else
                comp,
          ];
          if (!found) return;
          final updatedFrontend = frontend.copyWith(components: nextComponents);
          final catalog = widget.controller.domainCatalog;
          await widget.controller.updateDomainCatalog(
            catalog.copyWith(
              domains: <FunctionalDomain>[
                for (final existing in catalog.domains)
                  if (existing.id == domain.id)
                    existing.copyWith(frontendDesign: updatedFrontend)
                  else
                    existing,
              ],
              updatedAt: DateTime.now().toUtc(),
            ),
          );
        case BuildDesignItemKind.frontScreen:
          final frontend = domain.frontendDesign;
          if (frontend == null) return;
          var found = false;
          final nextScreens = <FrontendScreenDesignSpec>[
            for (final scr in frontend.screens)
              if (scr.id == item.id)
                () {
                  found = true;
                  final nextStates = Map<ContractStage, ContractStatus>.from(
                    scr.states,
                  )..[stage] = nextContractStatus(scr.states[stage]);
                  return scr.copyWith(states: nextStates);
                }()
              else
                scr,
          ];
          if (!found) return;
          final updatedFrontend = frontend.copyWith(screens: nextScreens);
          final catalog = widget.controller.domainCatalog;
          await widget.controller.updateDomainCatalog(
            catalog.copyWith(
              domains: <FunctionalDomain>[
                for (final existing in catalog.domains)
                  if (existing.id == domain.id)
                    existing.copyWith(frontendDesign: updatedFrontend)
                  else
                    existing,
              ],
              updatedAt: DateTime.now().toUtc(),
            ),
          );
        case BuildDesignItemKind.frontRoute:
          final frontend = domain.frontendDesign;
          if (frontend == null) return;
          var found = false;
          final nextRoutes = <FrontendRouteSpec>[
            for (final route in frontend.navigation.routes)
              if (route.id == item.id)
                () {
                  found = true;
                  final nextStates = Map<ContractStage, ContractStatus>.from(
                    route.states,
                  )..[stage] = nextContractStatus(route.states[stage]);
                  return route.copyWith(states: nextStates);
                }()
              else
                route,
          ];
          if (!found) return;
          final updatedFrontend = frontend.copyWith(
            navigation: frontend.navigation.copyWith(routes: nextRoutes),
          );
          final catalog = widget.controller.domainCatalog;
          await widget.controller.updateDomainCatalog(
            catalog.copyWith(
              domains: <FunctionalDomain>[
                for (final existing in catalog.domains)
                  if (existing.id == domain.id)
                    existing.copyWith(frontendDesign: updatedFrontend)
                  else
                    existing,
              ],
              updatedAt: DateTime.now().toUtc(),
            ),
          );
        case BuildDesignItemKind.frontGuard:
          final frontend = domain.frontendDesign;
          if (frontend == null) return;
          var found = false;
          final nextGuards = <FrontendRouteGuardSpec>[
            for (final guard in frontend.navigation.guards)
              if (guard.id == item.id)
                () {
                  found = true;
                  final nextStates = Map<ContractStage, ContractStatus>.from(
                    guard.states,
                  )..[stage] = nextContractStatus(guard.states[stage]);
                  return guard.copyWith(states: nextStates);
                }()
              else
                guard,
          ];
          if (!found) return;
          final updatedFrontend = frontend.copyWith(
            navigation: frontend.navigation.copyWith(guards: nextGuards),
          );
          final catalog = widget.controller.domainCatalog;
          await widget.controller.updateDomainCatalog(
            catalog.copyWith(
              domains: <FunctionalDomain>[
                for (final existing in catalog.domains)
                  if (existing.id == domain.id)
                    existing.copyWith(frontendDesign: updatedFrontend)
                  else
                    existing,
              ],
              updatedAt: DateTime.now().toUtc(),
            ),
          );
      }
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(error is FormatException ? error.message : '$error'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) => _buildContent(context),
    );
  }

  Widget _buildContent(BuildContext context) {
    final catalog = widget.controller.domainCatalog;
    final domains = catalog.domains;
    final selected = _resolveSelectedDomain(domains);
    final availableServices = selected == null
        ? const <Microservice>[]
        : catalog.buildableServicesForDomain(selected.id);
    final targetService = selected == null
        ? null
        : _resolveSelectedService(selected, availableServices);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DesignDomainBreadcrumbBar(
          domainCrumbKey: const ValueKey('build-domain-crumb'),
          domains: domains,
          selectedDomain: selected,
          onDomainSelected: (domain) => _selectDomain(domain, selected),
          segments: [
            if (selected != null && availableServices.isNotEmpty)
              buildDesignServiceBreadcrumbSegment(
                crumbKey: const ValueKey('build-application-crumb'),
                optionKeyPrefix: 'build-application-option',
                services: availableServices,
                selectedService: targetService,
                tooltip: 'Choisir l’applicatif cible du domaine applicatif',
                onServiceSelected: (serviceId) =>
                    _selectService(selected.id, serviceId),
              ),
            DesignBreadcrumbSegment(
              key: const ValueKey('build-items-crumb'),
              label: 'Items de design & avancement',
              isParent: true,
              onTap: _level > 0 ? () => _goToLevel(0) : null,
            ),
            if (_level >= 1)
              const DesignBreadcrumbSegment(
                key: ValueKey('build-prompts-crumb'),
                label: 'Sélection des Prompts IA',
              ),
          ],
        ),
        if (selected != null && !SpecForgePrismScope.of(context).infoLevel.isLight)
          DomainIterationSnapshotBar(
            controller: widget.controller,
            domain: selected,
            compact: true,
          ),
        Expanded(
          child: selected == null
              ? _buildNoDomainState(context)
              : _buildDomainPages(
                  context,
                  selected,
                  availableServices,
                  targetService,
                ),
        ),
      ],
    );
  }

  Microservice? _resolveSelectedService(
    FunctionalDomain domain,
    List<Microservice> availableServices,
  ) {
    if (availableServices.isEmpty) return null;
    if (_selectedServiceIdByDomain.containsKey(domain.id)) {
      final storedId = _selectedServiceIdByDomain[domain.id];
      if (storedId == null) return null;
      return availableServices.where((s) => s.id == storedId).firstOrNull ??
          availableServices.first;
    }
    return availableServices.first;
  }

  void _selectService(String domainId, String? serviceId) {
    setState(() {
      _selectedServiceIdByDomain[domainId] = serviceId;
    });
  }

  Future<void> _updateTargetTechStack(
    FunctionalDomain domain,
    Microservice? targetService,
    String? stackId,
  ) async {
    final catalog = widget.controller.domainCatalog;
    final normalized = (stackId == null || stackId.trim().isEmpty)
        ? null
        : stackId.trim();
    if (targetService != null) {
      if (targetService.techStackId == normalized) return;
      try {
        await widget.controller.updateDomainCatalog(
          catalog.copyWith(
            microservices: <Microservice>[
              for (final item in catalog.microservices)
                if (item.id == targetService.id)
                  normalized == null
                      ? item.copyWith(clearTechStackId: true)
                      : item.copyWith(techStackId: normalized)
                else
                  item,
            ],
            updatedAt: DateTime.now().toUtc(),
          ),
        );
      } on Object catch (error) {
        if (!mounted) return;
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            content: Text(error is FormatException ? error.message : '$error'),
          ),
        );
      }
      return;
    }
    if (domain.techStackId == normalized) return;
    try {
      await widget.controller.updateDomainCatalog(
        catalog.copyWith(
          domains: <FunctionalDomain>[
            for (final item in catalog.domains)
              if (item.id == domain.id)
                normalized == null
                    ? item.copyWith(clearTechStackId: true)
                    : item.copyWith(techStackId: normalized)
              else
                item,
          ],
          updatedAt: DateTime.now().toUtc(),
        ),
      );
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(error is FormatException ? error.message : '$error'),
        ),
      );
    }
  }

  Future<void> _updateTargetPromptsExportDirectory(
    FunctionalDomain domain,
    Microservice? targetService,
    String directoryPath,
  ) async {
    final catalog = widget.controller.domainCatalog;
    final normalized = directoryPath.trim();
    if (normalized.isEmpty) return;
    if (targetService != null) {
      if (targetService.promptsExportDirectory == normalized) return;
      await widget.controller.updateDomainCatalog(
        catalog.copyWith(
          microservices: <Microservice>[
            for (final item in catalog.microservices)
              if (item.id == targetService.id)
                item.copyWith(promptsExportDirectory: normalized)
              else
                item,
          ],
          updatedAt: DateTime.now().toUtc(),
        ),
      );
      return;
    }
    if (domain.promptsExportDirectory == normalized) {
      return;
    }
    await widget.controller.updateDomainCatalog(
      catalog.copyWith(
        domains: <FunctionalDomain>[
          for (final item in catalog.domains)
            if (item.id == domain.id)
              item.copyWith(promptsExportDirectory: normalized)
            else
              item,
        ],
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> _openTechStacksDialog(
    BuildContext context,
    FunctionalDomain domain,
    Microservice? targetService,
  ) => showBuildTechStacksDialog(
    context,
    controller: widget.controller,
    initialStackId: targetService != null
        ? targetService.techStackId
        : domain.techStackId,
    pickDirectory: widget.pickDirectory,
    onStackSaved: (profile, {required created}) {
      final latestCatalog = widget.controller.domainCatalog;
      final latestDomain =
          latestCatalog.domains.where((d) => d.id == domain.id).firstOrNull ??
          domain;
      final latestService = targetService == null
          ? null
          : latestCatalog.microservices
                .where((s) => s.id == targetService.id)
                .firstOrNull;
      final currentStackId = latestService != null
          ? latestService.techStackId
          : latestDomain.techStackId;
      if (created || currentStackId == null) {
        unawaited(
          _updateTargetTechStack(latestDomain, latestService, profile.id),
        );
      }
    },
  );

  Widget _buildDomainPages(
    BuildContext context,
    FunctionalDomain domain,
    List<Microservice> availableServices,
    Microservice? targetService,
  ) {
    final catalog = widget.controller.domainCatalog;
    final activeStackId = targetService != null
        ? targetService.techStackId
        : domain.techStackId;
    final activeExportDirectory =
        targetService?.promptsExportDirectory ?? domain.promptsExportDirectory;
    final projection = BuildDomainDesignItems.fromDomain(
      domain,
      catalog: catalog,
      targetApplicationId: targetService?.id,
    );
    final selectedItems = _selectedItemsOf(projection);
    final promptGroups = _level >= 1
        ? BuildHexaPromptGenerator.generateGroups(
            domain: domain,
            selectedItems: selectedItems,
            catalog: catalog,
            adrCatalog: widget.controller.adrCatalog,
            targetService: targetService,
            glossary: widget.controller.companyGlossary,
            modelPreferences: widget.controller.modelPreferences,
            mode: _promptMode,
            specProject: widget.controller.project,
          )
        : const <BuildItemPromptGroup>[];

    return PageView(
      controller: _pages,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        _KeepAlive(
          child: _buildDomainBody(
            context,
            domain,
            targetService,
            activeStackId,
            projection,
            selectedItems,
          ),
        ),
        BuildPromptsSelectionView(
          key: ValueKey('build-prompts-view-${domain.id}'),
          domain: domain,
          groups: promptGroups,
          selectedApplication: targetService,
          techStacks: catalog.techStacks,
          selectedTechStackId: activeStackId,
          onTechStackChanged: (stackId) =>
              unawaited(_updateTargetTechStack(domain, targetService, stackId)),
          onManageTechStacks: () =>
              unawaited(_openTechStacksDialog(context, domain, targetService)),
          onBackToItems: () => _goToLevel(0),
          onStageTap:
              (widget.editableIndicators &&
                  SpecForgePrismScope.of(context).canEdit)
              ? (item, stage) => unawaited(_cycleItemStage(domain, item, stage))
              : null,
          onCopiedPrompt: widget.onCopiedPrompt,
          exportDirectory: activeExportDirectory,
          onExportDirectoryChanged: (dirPath) =>
              _updateTargetPromptsExportDirectory(
                domain,
                targetService,
                dirPath,
              ),
          pickDirectory: widget.pickDirectory,
          onExportedPrompts: widget.onExportedPrompts,
          nowProvider: widget.nowProvider,
          markdownViewerSurfaceBuilder: widget.markdownViewerSurfaceBuilder,
          markdownBrowserLauncher: widget.markdownBrowserLauncher,
          promptMode: _promptMode,
          hasActiveBaseline: projection.hasBaseline,
          activeBaselineLabel: projection.baselineSnapshot?.label,
          onPromptModeChanged: (mode) => setState(() => _promptMode = mode),
        ),
      ],
    );
  }

  Widget _buildNoDomainState(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 12,
          children: [
            Text(
              'Ajoutez un domaine applicatif pour commencer.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            if (widget.onManageDomains != null)
              FilledButton.tonalIcon(
                key: const ValueKey('build-manage-domains-btn'),
                onPressed: widget.onManageDomains,
                icon: const Icon(Icons.domain),
                label: const Text('Gestion des domaines applicatifs'),
              ),
          ],
        ),
      ),
    );
  }

  static bool _isFrontendKind(BuildDesignItemKind kind) =>
      kind == BuildDesignItemKind.uiComponent ||
      kind == BuildDesignItemKind.frontScreen ||
      kind == BuildDesignItemKind.frontRoute ||
      kind == BuildDesignItemKind.frontGuard;

  List<BuildDesignItemKind> _availableKinds(
    FunctionalDomain domain,
    BuildDomainDesignItems projection,
    Microservice? targetService,
  ) {
    if (targetService != null) {
      if (targetService.kind.isFrontend) {
        return <BuildDesignItemKind>[
          for (final kind in BuildDesignItemKind.values)
            if (_isFrontendKind(kind)) kind,
        ];
      }
      if (targetService.kind.isBackend) {
        return <BuildDesignItemKind>[
          for (final kind in BuildDesignItemKind.values)
            if (!_isFrontendKind(kind)) kind,
        ];
      }
    }
    final hasFrontend =
        (domain.frontendDesign?.hasContent ?? false) ||
        projection.uiComponents.isNotEmpty ||
        projection.frontScreens.isNotEmpty ||
        projection.frontRoutes.isNotEmpty ||
        projection.frontGuards.isNotEmpty;
    return <BuildDesignItemKind>[
      for (final kind in BuildDesignItemKind.values)
        if (hasFrontend || !_isFrontendKind(kind)) kind,
    ];
  }

  Widget _buildDomainBody(
    BuildContext context,
    FunctionalDomain domain,
    Microservice? targetService,
    String? activeStackId,
    BuildDomainDesignItems projection,
    List<BuildDesignItem> selectedItems,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final query = _searchController.text;
    final hasEffectiveFilters = _hasEffectiveFilters(projection);
    final effectiveEvolutionFilter = projection.hasBaseline
        ? _evolutionFilter
        : null;
    final effectiveActionableOnly =
        projection.hasBaseline && _actionableOnlyFilter;
    final availableKinds = _availableKinds(domain, projection, targetService);

    final filteredByKind = <BuildDesignItemKind, List<BuildDesignItem>>{
      for (final kind in availableKinds)
        kind: projection.filterItems(
          kind,
          query: query,
          stageFilter: _stageFilter,
          statusFilter: _statusFilter,
          stageFlags: _stageFlags,
          evolutionFilter: effectiveEvolutionFilter,
          actionableOnly: effectiveActionableOnly,
        ),
    };
    final visibleFilteredItems = <BuildDesignItem>[
      for (final kind in availableKinds) ...filteredByKind[kind]!,
    ];
    final totalFiltered = filteredByKind.values.fold<int>(
      0,
      (sum, list) => sum + list.length,
    );

    final visibleKinds = <BuildDesignItemKind>[
      for (final kind in availableKinds)
        if (!hasEffectiveFilters || filteredByKind[kind]!.isNotEmpty) kind,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildTopToolbar(
          theme: theme,
          colors: colors,
          domain: domain,
          targetService: targetService,
          activeStackId: activeStackId,
          projection: projection,
          visibleFilteredItems: visibleFilteredItems,
          selectedItems: selectedItems,
        ),
        if (projection.removedArtifacts.isNotEmpty)
          _buildRemovedArtifactsBanner(
            context,
            theme: theme,
            colors: colors,
            projection: projection,
          ),
        Expanded(
          child: projection.isEmpty
              ? _buildEmptyDomainItemsState(
                  theme,
                  colors,
                  domain,
                  targetService: targetService,
                )
              : (hasEffectiveFilters && totalFiltered == 0)
              ? _buildFilteredEmptyState(theme, colors)
              : Align(
                  alignment: Alignment.topLeft,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 28,
                      vertical: 24,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (var i = 0; i < visibleKinds.length; i++) ...[
                          if (i > 0) const SizedBox(height: 28),
                          _buildSection(
                            context,
                            theme: theme,
                            colors: colors,
                            domain: domain,
                            projection: projection,
                            kind: visibleKinds[i],
                            items: filteredByKind[visibleKinds[i]]!,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildTopToolbar({
    required ThemeData theme,
    required ColorScheme colors,
    required FunctionalDomain domain,
    required Microservice? targetService,
    required String? activeStackId,
    required BuildDomainDesignItems projection,
    required List<BuildDesignItem> visibleFilteredItems,
    required List<BuildDesignItem> selectedItems,
  }) {
    final allVisibleSelected =
        visibleFilteredItems.isNotEmpty &&
        visibleFilteredItems.every((item) => _isItemSelected(domain.id, item));

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      decoration: BoxDecoration(
        color: SpecForgeGlass.fill(colors),
        border: Border(
          bottom: BorderSide(
            color: colors.outlineVariant.withValues(alpha: 0.65),
          ),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (widget.showFilters && !projection.isEmpty) ...[
                  ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: 200,
                      maxWidth: 250,
                    ),
                    child: SizedBox(
                      height: 34,
                      child: TextField(
                        key: const ValueKey('build-search-field'),
                        controller: _searchController,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 13,
                        ),
                        decoration: InputDecoration(
                          hintText: 'Rechercher un item…',
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            size: 17,
                          ),
                          prefixIconConstraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          suffixIcon: _searchController.text.isEmpty
                              ? null
                              : IconButton(
                                  key: const ValueKey('build-search-clear-btn'),
                                  tooltip: 'Effacer la recherche',
                                  padding: EdgeInsets.zero,
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    size: 16,
                                  ),
                                  onPressed: _searchController.clear,
                                ),
                          suffixIconConstraints: const BoxConstraints(
                            minWidth: 30,
                            minHeight: 30,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ),
                  ),
                  _StageFilterDropdown(
                    selectedStage: _stageFilter,
                    onChanged: (value) => setState(() => _stageFilter = value),
                  ),
                  _StatusFilterDropdown(
                    selectedStatus: _statusFilter,
                    onChanged: (value) => setState(() => _statusFilter = value),
                  ),
                  FilterChip(
                    key: const ValueKey('build-filter-code-ready'),
                    avatar: const Icon(Icons.code_rounded, size: 15),
                    label: Text('Code ready (${projection.codeReadyCount})'),
                    tooltip: 'Validation = Terminé et Code ≠ Terminé',
                    selected: _isCodeReadyActive,
                    visualDensity: VisualDensity.compact,
                    onSelected: (selected) => setState(() {
                      _stageFlags.clear();
                      if (selected) {
                        _stageFlags.addAll(
                          BuildDomainDesignItems.codeReadyStageFlags,
                        );
                      }
                    }),
                  ),
                  for (final stage in ContractStage.values)
                    _StageFlagFilterChip(
                      stage: stage,
                      activeFilter: _stageFlags[stage],
                      onChanged: (value) => setState(() {
                        if (value == null) {
                          _stageFlags.remove(stage);
                        } else {
                          _stageFlags[stage] = value;
                        }
                      }),
                    ),
                  if (projection.hasBaseline) ...[
                    FilterChip(
                      key: const ValueKey('build-filter-evolved-actionable'),
                      label: Text('Évolués (${projection.actionableCount})'),
                      selected: _actionableOnlyFilter,
                      visualDensity: VisualDensity.compact,
                      onSelected: (selected) => setState(() {
                        _actionableOnlyFilter = selected;
                        if (selected) _evolutionFilter = null;
                      }),
                    ),
                    for (final (state, label)
                        in const <(ArtifactEvolutionState, String)>[
                          (ArtifactEvolutionState.added, 'Nouveaux'),
                          (ArtifactEvolutionState.modified, 'Δ Modifiés'),
                          (ArtifactEvolutionState.impacted, '⇄ Impactés'),
                          (ArtifactEvolutionState.unchanged, 'Conformes'),
                        ])
                      ChoiceChip(
                        key: ValueKey('build-filter-evolution-${state.name}'),
                        label: Text(label),
                        selected: _evolutionFilter == state,
                        visualDensity: VisualDensity.compact,
                        onSelected: (selected) => setState(() {
                          _evolutionFilter = selected ? state : null;
                          if (selected) _actionableOnlyFilter = false;
                        }),
                      ),
                  ],
                  if (_hasActiveFilters)
                    TextButton.icon(
                      key: const ValueKey('build-filter-reset-btn'),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: _resetFilters,
                      icon: const Icon(Icons.filter_alt_off_outlined, size: 16),
                      label: const Text('Réinitialiser'),
                    ),
                ],
                DomainTechStackSelector(
                  dropdownKey: const ValueKey('build-domain-stack-selector'),
                  manageButtonKey: const ValueKey('build-manage-stacks-btn'),
                  techStacks: widget.controller.domainCatalog.techStacks,
                  selectedStackId: activeStackId,
                  onChanged: (stackId) => unawaited(
                    _updateTargetTechStack(domain, targetService, stackId),
                  ),
                  onManageStacks: () => unawaited(
                    _openTechStacksDialog(context, domain, targetService),
                  ),
                ),
                if (!projection.isEmpty) ...[
                  if (projection.actionableCount > 0)
                    TextButton.icon(
                      key: const ValueKey('build-select-all-evolved'),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () => _toggleItemsBatch(
                        domain.id,
                        projection.allItems.where((item) => item.isEvolved),
                        select: true,
                      ),
                      icon: const Icon(Icons.bolt_rounded, size: 16),
                      label: Text(
                        'Sélectionner les évolués (${projection.actionableCount})',
                      ),
                    ),
                  TextButton.icon(
                    key: const ValueKey('build-select-all-btn'),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: visibleFilteredItems.isEmpty
                        ? null
                        : () => _toggleItemsBatch(
                            domain.id,
                            visibleFilteredItems,
                            select: !allVisibleSelected,
                          ),
                    icon: Icon(
                      allVisibleSelected
                          ? Icons.deselect_rounded
                          : Icons.select_all_rounded,
                      size: 16,
                    ),
                    label: Text(
                      allVisibleSelected
                          ? 'Désélectionner visibles'
                          : 'Tout sélectionner',
                    ),
                  ),
                  if (selectedItems.isNotEmpty)
                    TextButton(
                      key: const ValueKey('build-clear-selection-btn'),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () => _clearDomainSelection(domain.id),
                      child: const Text('Effacer la sélection'),
                    ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          Tooltip(
            message: selectedItems.isEmpty
                ? 'Accéder aux prompts du domaine applicatif (Boilerplate, Dev Tools, Outbound, Inbound, Playground…)'
                : 'Ouvrir les prompts IA des ${selectedItems.length} item(s) sélectionné(s) et du domaine applicatif',
            child: FilledButton.icon(
              key: const ValueKey('build-next-prompts-btn'),
              style: FilledButton.styleFrom(
                visualDensity: VisualDensity.compact,
              ),
              onPressed: () => _goToLevel(1),
              iconAlignment: IconAlignment.end,
              icon: const Icon(Icons.arrow_forward_rounded, size: 17),
              label: Text(
                selectedItems.isEmpty
                    ? 'Sélection des Prompts IA'
                    : 'Sélection des Prompts IA (${selectedItems.length})',
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyDomainItemsState(
    ThemeData theme,
    ColorScheme colors,
    FunctionalDomain domain, {
    Microservice? targetService,
  }) {
    return Center(
      key: const ValueKey('build-domain-empty-state'),
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 10,
          children: [
            Icon(
              Icons.construction_outlined,
              size: 36,
              color: colors.onSurfaceVariant,
            ),
            Text(
              targetService == null
                  ? 'Aucun élément de design dans le domaine applicatif « ${domain.name} ».'
                  : 'Aucun élément de design rattaché à « ${targetService.name} » dans « ${domain.name} ».',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              targetService == null
                  ? 'Définissez vos modèles & contrats, cas d’usage ou sagas dans l’espace Design pour suivre leur avancement ici.\n'
                        'Vous pouvez tout de même accéder aux Prompts IA pour initier le dépôt (Boilerplate, Dev Tools, Playground, adaptateurs…).'
                  : 'Affectez des éléments à « ${targetService.name} » depuis l’espace Design (via le fil d’Ariane) ou basculez sur « Domaine applicatif global ».\n'
                        'Vous pouvez tout de même accéder aux Prompts IA pour initier le dépôt.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                if (targetService != null)
                  OutlinedButton.icon(
                    key: const ValueKey('build-empty-switch-global-btn'),
                    onPressed: () => _selectService(domain.id, null),
                    icon: const Icon(Icons.domain_rounded, size: 17),
                    label: const Text('Voir le Domaine applicatif global'),
                  ),
                FilledButton.tonalIcon(
                  key: const ValueKey('build-empty-next-prompts-btn'),
                  onPressed: () => _goToLevel(1),
                  icon: const Icon(Icons.terminal_rounded, size: 17),
                  label: const Text('Accéder aux Prompts IA'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilteredEmptyState(ThemeData theme, ColorScheme colors) {
    return Center(
      key: const ValueKey('build-filtered-empty-state'),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 10,
          children: [
            Icon(
              Icons.search_off_rounded,
              size: 32,
              color: colors.onSurfaceVariant,
            ),
            Text(
              'Aucun élément ne correspond aux filtres actifs.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
            if (_isCodeReadyActive)
              Text(
                'Filtre « Code ready » actif par défaut (Validation = Terminé et Code ≠ Terminé).',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            FilledButton.tonalIcon(
              key: const ValueKey('build-filtered-empty-reset-btn'),
              onPressed: _resetFilters,
              icon: const Icon(Icons.filter_alt_off_outlined, size: 16),
              label: const Text('Réinitialiser les filtres'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRemovedArtifactsBanner(
    BuildContext context, {
    required ThemeData theme,
    required ColorScheme colors,
    required BuildDomainDesignItems projection,
  }) {
    final isDark = colors.brightness == Brightness.dark;
    final warningFg = isDark ? Colors.red.shade200 : Colors.red.shade900;
    final warningBg = Colors.red.withValues(alpha: isDark ? 0.16 : 0.08);
    final warningBorder = Colors.red.withValues(alpha: isDark ? 0.45 : 0.30);
    final baselineLabel = projection.baselineSnapshot?.label;

    return Container(
      key: const ValueKey('build-removed-artifacts-banner'),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      decoration: BoxDecoration(
        color: warningBg,
        border: Border(bottom: BorderSide(color: warningBorder)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          InkWell(
            key: const ValueKey('build-removed-artifacts-toggle'),
            borderRadius: BorderRadius.circular(8),
            onTap: () => setState(
              () => _removedBannerExpanded = !_removedBannerExpanded,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                spacing: 8,
                children: [
                  Icon(Icons.warning_amber_rounded, size: 18, color: warningFg),
                  Expanded(
                    child: Text(
                      'Éléments supprimés depuis « ${baselineLabel ?? ''} » (${projection.removedArtifacts.length}) — à décommissionner',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: warningFg,
                      ),
                    ),
                  ),
                  Icon(
                    _removedBannerExpanded
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    size: 20,
                    color: warningFg,
                  ),
                ],
              ),
            ),
          ),
          if (_removedBannerExpanded) ...[
            Text(
              'Les prompts Delta de niveau domaine (Outbound / Inbound / Check Integration) incluent automatiquement les consignes de décommissionnement pour ces éléments.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final removed in projection.removedArtifacts)
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      key: ValueKey(
                        'build-removed-artifact-${removed.kind.name}-${removed.id}',
                      ),
                      borderRadius: BorderRadius.circular(7),
                      onTap: () => unawaited(
                        ArtifactEvolutionDiffDialog.show(
                          context,
                          report: removed,
                          baselineLabel: baselineLabel,
                        ),
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: colors.surface.withValues(alpha: 0.85),
                          borderRadius: BorderRadius.circular(7),
                          border: Border.all(color: warningBorder),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          spacing: 5,
                          children: [
                            Icon(
                              Icons.delete_sweep_outlined,
                              size: 14,
                              color: warningFg,
                            ),
                            Flexible(
                              child: Text(
                                '${removed.kind.shortLabel} · ${removed.name} (v${removed.baselineVersion ?? removed.currentVersion})',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: warningFg,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSection(
    BuildContext context, {
    required ThemeData theme,
    required ColorScheme colors,
    required FunctionalDomain domain,
    required BuildDomainDesignItems projection,
    required BuildDesignItemKind kind,
    required List<BuildDesignItem> items,
  }) {
    final isCollapsed = _collapsedKinds.contains(kind);
    final selectedInSection = items
        .where((item) => _isItemSelected(domain.id, item))
        .length;
    final allSectionSelected =
        items.isNotEmpty && selectedInSection == items.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            InkWell(
              key: ValueKey('build-section-header-${kind.name}'),
              onTap: () => _toggleSection(kind),
              borderRadius: BorderRadius.circular(10),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(_iconForKind(kind), size: 20, color: colors.primary),
                    const SizedBox(width: 8),
                    Text(
                      '${kind.sectionTitle} (${items.length})',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w500,
                        fontSize: 18,
                        color: colors.onSurface,
                      ),
                    ),
                    const SizedBox(width: 10),
                    AnimatedRotation(
                      turns: isCollapsed ? -0.25 : 0.0,
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOut,
                      child: Icon(
                        Icons.arrow_circle_down_outlined,
                        size: 22,
                        color: colors.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (items.isNotEmpty)
              TextButton(
                key: ValueKey('build-section-select-all-${kind.name}'),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () => _toggleItemsBatch(
                  domain.id,
                  items,
                  select: !allSectionSelected,
                ),
                child: Text(
                  allSectionSelected
                      ? 'Désélectionner (${items.length})'
                      : selectedInSection > 0
                      ? 'Tout sélectionner ($selectedInSection/${items.length})'
                      : 'Tout sélectionner',
                ),
              ),
          ],
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeInOut,
          alignment: Alignment.topLeft,
          child: isCollapsed
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: items.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Text(
                            'Aucun élément dans cette catégorie.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        )
                      : Wrap(
                          spacing: 16,
                          runSpacing: 14,
                          children: [
                            for (final item in items)
                              _BuildDesignItemCard(
                                item: item,
                                selected: _isItemSelected(domain.id, item),
                                onTap: () =>
                                    _toggleItemSelection(domain.id, item),
                                onStageTap:
                                    (widget.editableIndicators &&
                                        SpecForgePrismScope.of(context).canEdit)
                                    ? (stage) => unawaited(
                                        _cycleItemStage(domain, item, stage),
                                      )
                                    : null,
                                onOpenDiff: item.evolution == null
                                    ? null
                                    : () => unawaited(
                                        ArtifactEvolutionDiffDialog.show(
                                          context,
                                          report: item.evolution!,
                                          baselineLabel: projection
                                              .baselineSnapshot
                                              ?.label,
                                          onApplyRecommendedVersion:
                                              SpecForgePrismScope.of(
                                                context,
                                              ).canEdit
                                              ? (v) => unawaited(
                                                  _applyItemVersionBump(
                                                    domain,
                                                    item,
                                                    v,
                                                  ),
                                                )
                                              : null,
                                        ),
                                      ),
                                onApplyVersionBump:
                                    (item.evolution == null ||
                                        !SpecForgePrismScope.of(
                                          context,
                                        ).canEdit)
                                    ? null
                                    : (v) => unawaited(
                                        _applyItemVersionBump(domain, item, v),
                                      ),
                              ),
                          ],
                        ),
                ),
        ),
      ],
    );
  }
}

class _KeepAlive extends StatefulWidget {
  const _KeepAlive({required this.child});

  final Widget child;

  @override
  State<_KeepAlive> createState() => _KeepAliveState();
}

class _KeepAliveState extends State<_KeepAlive>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

IconData _iconForKind(BuildDesignItemKind kind) => switch (kind) {
  BuildDesignItemKind.valueObject => Icons.verified_outlined,
  BuildDesignItemKind.model => Icons.data_object_rounded,
  BuildDesignItemKind.useCase => Icons.check_circle_outline_rounded,
  BuildDesignItemKind.saga => Icons.account_tree_outlined,
  BuildDesignItemKind.uiComponent => Icons.widgets_outlined,
  BuildDesignItemKind.frontScreen => Icons.web_outlined,
  BuildDesignItemKind.frontRoute => Icons.alt_route_rounded,
  BuildDesignItemKind.frontGuard => Icons.shield_outlined,
};

class _StageFilterDropdown extends StatelessWidget {
  const _StageFilterDropdown({
    required this.selectedStage,
    required this.onChanged,
  });

  final ContractStage? selectedStage;
  final ValueChanged<ContractStage?> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: selectedStage != null ? colors.primary : colors.outlineVariant,
        ),
        color: selectedStage != null
            ? colors.primaryContainer.withValues(alpha: 0.35)
            : SpecForgeGlass.fill(colors),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<ContractStage?>(
          key: const ValueKey('build-filter-stage'),
          value: selectedStage,
          isDense: true,
          style: theme.textTheme.labelMedium?.copyWith(color: colors.onSurface),
          items: [
            const DropdownMenuItem<ContractStage?>(
              value: null,
              child: Text('Toutes étapes'),
            ),
            for (final stage in ContractStage.values)
              DropdownMenuItem<ContractStage?>(
                value: stage,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 6,
                  children: [
                    Icon(contractStageIcons[stage], size: 14),
                    Text(contractStageLabels[stage]!),
                  ],
                ),
              ),
          ],
          onChanged: onChanged,
        ),
      ),
    );
  }
}

class _StatusFilterDropdown extends StatelessWidget {
  const _StatusFilterDropdown({
    required this.selectedStatus,
    required this.onChanged,
  });

  final ContractStatus? selectedStatus;
  final ValueChanged<ContractStatus?> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: selectedStatus != null
              ? colors.primary
              : colors.outlineVariant,
        ),
        color: selectedStatus != null
            ? colors.primaryContainer.withValues(alpha: 0.35)
            : SpecForgeGlass.fill(colors),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<ContractStatus?>(
          key: const ValueKey('build-filter-status'),
          value: selectedStatus,
          isDense: true,
          style: theme.textTheme.labelMedium?.copyWith(color: colors.onSurface),
          items: [
            const DropdownMenuItem<ContractStatus?>(
              value: null,
              child: Text('Tous statuts'),
            ),
            for (final status in ContractStatus.values)
              DropdownMenuItem<ContractStatus?>(
                value: status,
                child: Text(contractStatusLabels[status]!),
              ),
          ],
          onChanged: onChanged,
        ),
      ),
    );
  }
}

class _StageFlagFilterChip extends StatelessWidget {
  const _StageFlagFilterChip({
    required this.stage,
    required this.activeFilter,
    required this.onChanged,
  });

  final ContractStage stage;
  final BuildStageFlagFilter? activeFilter;
  final ValueChanged<BuildStageFlagFilter?> onChanged;

  static const String _allChoice = '__all__';

  Color _accentColor(ColorScheme colors) => switch (activeFilter) {
    BuildStageFlagFilter.pending => contractStatusColor(
      ContractStatus.pending,
      colors,
    ),
    BuildStageFlagFilter.inProgress => contractStatusColor(
      ContractStatus.inProgress,
      colors,
    ),
    BuildStageFlagFilter.done => contractStatusColor(
      ContractStatus.done,
      colors,
    ),
    BuildStageFlagFilter.notDone => colors.primary,
    null => colors.onSurfaceVariant,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isActive = activeFilter != null;
    final stageLabel = contractStageLabels[stage]!;
    final text = isActive
        ? '$stageLabel : ${activeFilter!.shortLabel}'
        : stageLabel;

    return Tooltip(
      message: 'Filtrer sur l’étape $stageLabel',
      child: PopupMenuButton<String>(
        key: ValueKey('build-filter-flag-${stage.name}'),
        initialValue: activeFilter?.name ?? _allChoice,
        onSelected: (choice) {
          if (choice == _allChoice) {
            onChanged(null);
            return;
          }
          onChanged(
            BuildStageFlagFilter.values.firstWhere((f) => f.name == choice),
          );
        },
        itemBuilder: (context) => <PopupMenuEntry<String>>[
          PopupMenuItem<String>(
            key: ValueKey('build-filter-flag-${stage.name}-all'),
            value: _allChoice,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: [
                if (!isActive)
                  Icon(Icons.check_rounded, size: 16, color: colors.primary)
                else
                  const SizedBox(width: 16, height: 16),
                Flexible(
                  child: Text(
                    '$stageLabel : Tous',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          const PopupMenuDivider(height: 6),
          for (final filter in BuildStageFlagFilter.values)
            PopupMenuItem<String>(
              key: ValueKey('build-filter-flag-${stage.name}-${filter.name}'),
              value: filter.name,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: [
                  if (activeFilter == filter)
                    Icon(Icons.check_rounded, size: 16, color: colors.primary)
                  else
                    const SizedBox(width: 16, height: 16),
                  Flexible(
                    child: Text(
                      filter.label,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
        ],
        child: Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isActive ? colors.primary : colors.outlineVariant,
            ),
            color: isActive
                ? colors.primaryContainer.withValues(alpha: 0.35)
                : SpecForgeGlass.fill(colors),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 5,
            children: [
              Icon(
                contractStageIcons[stage],
                size: 14,
                color: _accentColor(colors),
              ),
              Text(
                text,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: isActive ? colors.onSurface : colors.onSurfaceVariant,
                  fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
              Icon(
                Icons.arrow_drop_down_rounded,
                size: 16,
                color: isActive ? colors.primary : colors.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BuildDesignItemCard extends StatefulWidget {
  const _BuildDesignItemCard({
    required this.item,
    required this.selected,
    required this.onTap,
    this.onStageTap,
    this.onOpenDiff,
    this.onApplyVersionBump,
  });

  final BuildDesignItem item;
  final bool selected;
  final VoidCallback onTap;
  final ValueChanged<ContractStage>? onStageTap;
  final VoidCallback? onOpenDiff;
  final ValueChanged<String>? onApplyVersionBump;

  @override
  State<_BuildDesignItemCard> createState() => _BuildDesignItemCardState();
}

class _BuildDesignItemCardState extends State<_BuildDesignItemCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final item = widget.item;
    final isSelected = widget.selected;

    final topColor = isSelected
        ? Color.lerp(
            colors.surfaceContainerLowest,
            colors.primaryContainer,
            isDark ? 0.36 : 0.45,
          )!
        : (isDark
              ? Color.lerp(
                  colors.surfaceContainerHighest,
                  colors.onSurface,
                  _hovered ? 0.16 : 0.10,
                )!
              : Color.lerp(
                  colors.surfaceContainerLowest,
                  colors.primary,
                  _hovered ? 0.07 : 0.02,
                )!);
    final bottomColor = isSelected
        ? Color.lerp(
            colors.surfaceContainer,
            colors.primaryContainer,
            isDark ? 0.24 : 0.30,
          )!
        : (isDark
              ? Color.lerp(
                  colors.surfaceContainerHigh,
                  colors.surfaceContainer,
                  _hovered ? 0.10 : 0.45,
                )!
              : Color.lerp(
                  colors.surfaceContainerHigh,
                  colors.surfaceContainer,
                  _hovered ? 0.25 : 0.55,
                )!);
    final borderColor = isSelected
        ? colors.primary
        : (isDark
              ? colors.outline.withValues(alpha: _hovered ? 0.85 : 0.55)
              : (_hovered
                    ? colors.primary.withValues(alpha: 0.55)
                    : colors.outlineVariant));

    final (primaryBg, primaryFg) = _badgeColors(item, colors);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        constraints: const BoxConstraints(
          minWidth: 332,
          maxWidth: 332,
          minHeight: 78,
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [topColor, bottomColor],
          ),
          border: Border.all(
            color: borderColor,
            width: isSelected ? 1.8 : 1.15,
          ),
          boxShadow: [
            BoxShadow(
              color: colors.shadow.withValues(alpha: isDark ? 0.22 : 0.06),
              blurRadius: _hovered || isSelected ? 10 : 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            key: ValueKey('build-item-${item.kind.name}-${item.id}'),
            borderRadius: BorderRadius.circular(18),
            onTap: widget.onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              child: Row(
                children: [
                  Icon(
                    isSelected
                        ? Icons.check_box_rounded
                        : Icons.check_box_outline_blank_rounded,
                    key: ValueKey(
                      'build-item-check-${item.kind.name}-${item.id}',
                    ),
                    size: 20,
                    color: isSelected ? colors.primary : colors.outline,
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    _iconForKind(item.kind),
                    size: 20,
                    color: colors.onSurface,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            fontSize: 13.5,
                            height: 1.22,
                            color: colors.onSurface,
                          ),
                        ),
                        if (item.subtitle.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            item.subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontSize: 11.5,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Expanded(
                              child: Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  if (item.primaryBadge.isNotEmpty)
                                    _CompactBadge(
                                      label: item.primaryBadge,
                                      background: primaryBg,
                                      foreground: primaryFg,
                                    ),
                                  if (item.serviceName != null &&
                                      item.serviceName!.isNotEmpty)
                                    _CompactBadge(
                                      key: ValueKey(
                                        'build-item-service-${item.kind.name}-${item.id}',
                                      ),
                                      label: item.serviceName!,
                                      background: colors.tertiaryContainer
                                          .withValues(alpha: 0.72),
                                      foreground: colors.onTertiaryContainer,
                                    ),
                                  if (item.kind ==
                                          BuildDesignItemKind.valueObject &&
                                      item.valueObjectScope ==
                                          ValueObjectScope.shared) ...[
                                    _CompactBadge(
                                      key: ValueKey(
                                        'build-item-shared-vo-${item.id}',
                                      ),
                                      label: 'Shared Kernel',
                                      background: colors.tertiaryContainer
                                          .withValues(alpha: 0.75),
                                      foreground: colors.onTertiaryContainer,
                                    ),
                                    if (item.version.isNotEmpty)
                                      _CompactBadge(
                                        label: 'v${item.version}',
                                        background:
                                            colors.surfaceContainerHighest,
                                        foreground: colors.onSurfaceVariant,
                                      ),
                                  ] else if (item.secondaryBadge.isNotEmpty)
                                    _CompactBadge(
                                      label: item.secondaryBadge,
                                      background:
                                          colors.surfaceContainerHighest,
                                      foreground: colors.onSurfaceVariant,
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 6),
                            ContractPhaseStatusStrip(
                              keyPrefix:
                                  'build-item-phase-${item.kind.name}-${item.id}',
                              states: item.states,
                              iconSize: 15,
                              onStageTap: widget.onStageTap,
                            ),
                          ],
                        ),
                        if (!SpecForgePrismScope.of(context).infoLevel.isLight &&
                            _hasVisibleEvolutionWidgets(item)) ...[
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (_hasVisibleDriftBadge(item))
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: EvolutionDriftBadge(
                                    key: ValueKey(
                                      'build-item-drift-${item.kind.name}-${item.id}',
                                    ),
                                    report: item.evolution,
                                    compact: true,
                                    onTap: widget.onOpenDiff,
                                  ),
                                ),
                              if (widget.onApplyVersionBump != null &&
                                  (item.evolution?.needsVersionBump ?? false))
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: SemVerBumpActionChip(
                                    key: ValueKey(
                                      'build-item-bump-${item.kind.name}-${item.id}',
                                    ),
                                    report: item.evolution,
                                    compact: true,
                                    onApplyVersion: widget.onApplyVersionBump!,
                                  ),
                                ),
                            ],
                          ),
                        ],
                        if (SpecForgePrismScope.of(
                          context,
                        ).infoLevel.isExpert) ...[
                          const SizedBox(height: 4),
                          Text(
                            'id=${item.id} · kind=${item.kind.name}',
                            key: ValueKey(
                              'build-item-expert-meta-${item.kind.name}-${item.id}',
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontFamily: 'monospace',
                              fontSize: 10,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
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

  static bool _hasVisibleDriftBadge(BuildDesignItem item) {
    final state = item.evolution?.state;
    return state != null &&
        state != ArtifactEvolutionState.noBaseline &&
        state != ArtifactEvolutionState.unchanged;
  }

  bool _hasVisibleEvolutionWidgets(BuildDesignItem item) =>
      _hasVisibleDriftBadge(item) ||
      (widget.onApplyVersionBump != null &&
          (item.evolution?.needsVersionBump ?? false));

  static (Color, Color) _badgeColors(BuildDesignItem item, ColorScheme colors) {
    switch (item.kind) {
      case BuildDesignItemKind.valueObject:
        final base = Colors.cyan.shade700;
        return (base.withValues(alpha: 0.15), base);
      case BuildDesignItemKind.model:
        final base = contractTypeColor(item.primaryBadge);
        return (base.withValues(alpha: 0.15), base);
      case BuildDesignItemKind.useCase:
        return (colors.secondaryContainer, colors.onSecondaryContainer);
      case BuildDesignItemKind.saga:
        return (colors.tertiaryContainer, colors.onTertiaryContainer);
      case BuildDesignItemKind.uiComponent:
        final base = Colors.purple.shade700;
        return (base.withValues(alpha: 0.15), base);
      case BuildDesignItemKind.frontScreen:
        final base = Colors.teal.shade700;
        return (base.withValues(alpha: 0.15), base);
      case BuildDesignItemKind.frontRoute:
        final base = Colors.indigo.shade700;
        return (base.withValues(alpha: 0.15), base);
      case BuildDesignItemKind.frontGuard:
        final base = Colors.deepOrange.shade700;
        return (base.withValues(alpha: 0.15), base);
    }
  }
}

class _CompactBadge extends StatelessWidget {
  const _CompactBadge({
    required this.label,
    required this.background,
    required this.foreground,
    super.key,
  });

  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: foreground,
        ),
      ),
    );
  }
}
