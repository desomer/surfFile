/// Page *Design › Écrans & agrégation BFF* : matrice écrans × microservices et
/// fiche d'écran, en lecture seule ([BffAggregationView]).
library;

import 'package:material_ui/material_ui.dart';

import '../../../models/domain_catalog.dart';
import '../../../models/domain_inbound_endpoints.dart';
import '../../../models/domain_outbound_mappings.dart';
import '../../../services/bff_screen_chain_resolver.dart';
import '../../../services/spec_forge_controller.dart';
import '../design_domain_breadcrumb.dart';
import 'bff_aggregation_matrix.dart';
import 'bff_screen_chain_sheet.dart';

/// Conserve l'écran ouvert, le BFF ciblé et les lignes dépliées, pour que le
/// shell pilote le retour et retrouve la page après une visite ailleurs.
class BffAggregationNavigationController extends ChangeNotifier {
  String? _screenId;
  int _callIndex = 0;
  String? _bffId;
  Set<String> _expandedScreenIds = const <String>{};

  /// Écran ouvert, ou `null` sur la matrice.
  String? get screenId => _screenId;

  /// Rang de l'appel API sélectionné dans la fiche.
  int get callIndex => _callIndex;

  /// BFF ciblé, ou `null` pour tous.
  String? get bffId => _bffId;

  /// Écrans dépliés dans la matrice.
  Set<String> get expandedScreenIds => _expandedScreenIds;

  /// Niveau courant (`0` = matrice, `1` = fiche d'un écran).
  int get level => _screenId == null ? 0 : 1;

  /// Ouvre la fiche de [screenId] sur l'appel [callIndex].
  void openScreen(String screenId, {int callIndex = 0}) {
    _screenId = screenId;
    _callIndex = callIndex;
    notifyListeners();
  }

  /// Revient à la matrice.
  void closeScreen() {
    if (_screenId == null) return;
    _screenId = null;
    _callIndex = 0;
    notifyListeners();
  }

  /// Cible [bffId], ou tous les BFF avec `null`.
  void selectBff(String? bffId) {
    _bffId = bffId;
    _screenId = null;
    _callIndex = 0;
    notifyListeners();
  }

  /// Déplie ou replie [screenId].
  void toggleExpanded(String screenId) {
    _expandedScreenIds = _expandedScreenIds.contains(screenId)
        ? _expandedScreenIds.difference(<String>{screenId})
        : _expandedScreenIds.union(<String>{screenId});
    notifyListeners();
  }

  /// Oublie tout, sans notifier (le shell se reconstruit ensuite).
  void reset() {
    _screenId = null;
    _callIndex = 0;
    _bffId = null;
    _expandedScreenIds = const <String>{};
  }
}

/// Ouvre un atelier filtré sur un service et une recherche.
typedef BffWorkshopOpener = void Function(
  String domainId, {
  String? serviceId,
  String? searchQuery,
});

/// Montre de quels microservices dépend chaque écran, à travers le BFF.
class BffAggregationView extends StatefulWidget {
  /// Crée la page à partir du catalogue actif de [controller].
  const BffAggregationView({
    required this.controller,
    required this.onManageDomains,
    required this.onOpenScreen,
    required this.onOpenInbound,
    required this.onOpenOutbound,
    required this.onOpenUseCase,
    required this.onOpenContracts,
    required this.onOpenReverseFront,
    this.navigationController,
    this.initialDomainId,
    this.onDomainChanged,
    super.key,
  });

  /// Contrôleur principal.
  final SpecForgeController controller;

  /// Ouvre la gestion des domaines.
  final VoidCallback onManageDomains;

  /// Ouvre un écran dans l'atelier des écrans (`null` = atelier seul).
  final void Function(String domainId, String? screenId) onOpenScreen;

  /// Ouvre les points d'entrée entrants.
  final BffWorkshopOpener onOpenInbound;

  /// Ouvre les mappings sortants.
  final BffWorkshopOpener onOpenOutbound;

  /// Ouvre les cas d'usage (`null` = liste seule).
  final void Function(String domainId, String? useCaseId) onOpenUseCase;

  /// Ouvre les modèles et contrats.
  final ValueChanged<String> onOpenContracts;

  /// Ouvre l'import d'un front existant.
  final VoidCallback onOpenReverseFront;

  /// État de navigation partagé avec le shell.
  final BffAggregationNavigationController? navigationController;

  /// Domaine affiché à l'ouverture.
  final String? initialDomainId;

  /// Signale un changement de domaine.
  final ValueChanged<String?>? onDomainChanged;

  @override
  State<BffAggregationView> createState() => _BffAggregationViewState();
}

class _BffAggregationViewState extends State<BffAggregationView> {
  final BffAggregationNavigationController _localNav =
      BffAggregationNavigationController();
  String? _domainId;

  BffAggregationNavigationController get _nav =>
      widget.navigationController ?? _localNav;

  @override
  void initState() {
    super.initState();
    _domainId = widget.initialDomainId;
  }

  @override
  void didUpdateWidget(BffAggregationView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialDomainId != null &&
        widget.initialDomainId != oldWidget.initialDomainId) {
      _domainId = widget.initialDomainId;
    }
  }

  @override
  void dispose() {
    _localNav.dispose();
    super.dispose();
  }

  void _selectDomain(FunctionalDomain domain, FunctionalDomain? current) {
    if (domain.id == current?.id) return;
    setState(() => _domainId = domain.id);
    _nav.selectBff(null);
    widget.controller.setActiveDesignDomainId(domain.id);
    widget.onDomainChanged?.call(domain.id);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge(<Listenable>[widget.controller, _nav]),
    builder: (context, _) => _buildContent(context),
  );

  Widget _buildContent(BuildContext context) {
    final catalog = widget.controller.domainCatalog;
    final domains = catalog.domains;
    final wantedId = _domainId ?? widget.controller.activeDesignDomainId;
    final domain =
        domains.where((d) => d.id == wantedId).firstOrNull ??
        domains.firstOrNull;
    final bffs = domain == null
        ? const <Microservice>[]
        : catalog
              .backendServicesForDomain(domain.id)
              .where((s) => s.kind == DomainSystemKind.bff)
              .toList(growable: false);
    final bff = bffs.where((s) => s.id == _nav.bffId).firstOrNull;
    final overview = domain == null
        ? null
        : BffScreenChainResolver.resolve(
            domain,
            catalog: catalog,
            bffId: bff?.id,
          );
    final opened = overview?.screens
        .where((s) => s.screen.id == _nav.screenId)
        .firstOrNull;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DesignDomainBreadcrumbBar(
          domains: domains,
          selectedDomain: domain,
          onDomainSelected: (next) => _selectDomain(next, domain),
          segments: [
            if (bffs.isNotEmpty)
              buildDesignServiceBreadcrumbSegment(
                services: bffs,
                selectedService: bff,
                onServiceSelected: _nav.selectBff,
                crumbKey: const ValueKey('bff-crumb'),
                optionKeyPrefix: 'bff-option',
                globalLabel: 'Tous les BFF',
                globalTooltip: 'Afficher les écrans de tous les BFF du domaine',
                tooltip: 'Choisir un BFF',
              ),
            DesignBreadcrumbSegment(
              key: const ValueKey('bff-matrix-crumb'),
              label: 'Écrans & agrégation BFF',
              isParent: opened != null,
              onTap: opened == null ? null : _nav.closeScreen,
            ),
            if (opened != null)
              DesignBreadcrumbSegment(
                key: const ValueKey('bff-screen-crumb'),
                label: opened.screen.name,
              ),
          ],
        ),
        Expanded(
          child: domain == null
              ? _EmptyState(
                  message: 'Ajoute un domaine applicatif pour commencer.',
                  actions: [
                    FilledButton.tonalIcon(
                      key: const ValueKey('bff-manage-domains-btn'),
                      onPressed: widget.onManageDomains,
                      icon: const Icon(Icons.domain),
                      label: const Text('Gestion des domaines applicatifs'),
                    ),
                  ],
                )
              : !overview!.hasCalls
              ? _EmptyState(
                  message: overview.screens.isEmpty
                      ? 'Aucun écran à afficher ici. Importe un front existant, ou décris ses écrans.'
                      : 'Les écrans de ce domaine ne décrivent aucun appel API. Importe le front pour les retrouver, ou demande-les au chat IA des écrans.',
                  actions: [
                    FilledButton.tonalIcon(
                      key: const ValueKey('bff-open-reverse-front-btn'),
                      onPressed: widget.onOpenReverseFront,
                      icon: const Icon(Icons.web_rounded),
                      label: const Text('Reverse Front'),
                    ),
                    OutlinedButton.icon(
                      key: const ValueKey('bff-open-screens-btn'),
                      onPressed: () => widget.onOpenScreen(domain.id, null),
                      icon: const Icon(Icons.dashboard_customize_outlined),
                      label: const Text('Écrans, Vues & Formulaires'),
                    ),
                  ],
                )
              : opened == null
              ? BffAggregationMatrix(
                  key: ValueKey('bff-matrix-${domain.id}-${bff?.id}'),
                  overview: overview,
                  hasBff: bffs.isNotEmpty,
                  expandedScreenIds: _nav.expandedScreenIds,
                  onToggleExpanded: _nav.toggleExpanded,
                  onOpenScreen: (screenId, callIndex) =>
                      _nav.openScreen(screenId, callIndex: callIndex),
                  onOpenOutbound: (target) => widget.onOpenOutbound(
                    domain.id,
                    searchQuery: target.name,
                  ),
                )
              : BffScreenChainSheet(
                  key: ValueKey('bff-sheet-${opened.screen.id}'),
                  overview: overview,
                  chain: opened,
                  callIndex: _nav.callIndex,
                  onSelectCall: (index) =>
                      _nav.openScreen(opened.screen.id, callIndex: index),
                  onOpenChain: (screenId, callIndex) =>
                      _nav.openScreen(screenId, callIndex: callIndex),
                  onBack: _nav.closeScreen,
                  onOpenScreen: () =>
                      widget.onOpenScreen(domain.id, opened.screen.id),
                  onOpenEndpoint: (endpoint) => widget.onOpenInbound(
                    domain.id,
                    serviceId: endpoint.owner?.id,
                    searchQuery: endpoint.match == null
                        ? null
                        : DomainInboundEndpoints.pathOf(
                            endpoint.match!.endpoint,
                          ),
                  ),
                  onOpenContracts: () => widget.onOpenContracts(domain.id),
                  onOpenUseCase: (useCaseId) =>
                      widget.onOpenUseCase(domain.id, useCaseId),
                  onOpenOutbound: (endpoint, outbound) => widget.onOpenOutbound(
                    domain.id,
                    serviceId: endpoint.owner?.id,
                    searchQuery: outbound == null
                        ? null
                        : DomainOutboundMappings.pathOf(outbound.node),
                  ),
                ),
        ),
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.message, required this.actions});

  final String message;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Column(
          key: const ValueKey('bff-empty-state'),
          mainAxisSize: MainAxisSize.min,
          spacing: 16,
          children: [
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: actions,
            ),
          ],
        ),
      ),
    ),
  );
}
