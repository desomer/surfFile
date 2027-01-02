/// Page des points d'entrée entrants (endpoints API), contextualisée par un
/// domaine du workspace ([InboundEntryPointsView]).
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show VibeChatAttachment;
import 'package:super_schema_dsl/super_schema_dsl.dart' show JsonNode;

import '../../models/domain_catalog.dart';
import '../../models/domain_contracts.dart';
import '../../models/domain_inbound_endpoints.dart';
import '../../models/reverse_spec_moderation.dart';
import '../../services/spec_forge_controller.dart';
import '../reverse_spec_moderation_badge.dart';
import '../spec_chat_focus.dart';
import '../spec_forge_glass.dart';
import '../spec_split_handle.dart';
import 'capability_links_dialog.dart';
import 'design_domain_breadcrumb.dart';
import 'domain_inbound_endpoints_editor.dart';
import 'inbound_endpoint_detail_view.dart';
import 'inbound_endpoints_chat_pane.dart';

/// Contrôleur permettant au shell parent de piloter et observer le niveau
/// courant de [InboundEntryPointsView] pour le bouton retour de l'`AppBar`.
class InboundEntryPointsNavigationController extends ChangeNotifier {
  int _level = 0;
  VoidCallback? _backCallback;
  Object? _owner;

  /// Niveau courant du fil d'Ariane (`0` = liste, `1` = fiche d'un endpoint).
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

  /// Réinitialise le niveau mémorisé sans notifier.
  void reset() {
    _level = 0;
  }

  /// Remonte d'un niveau dans [InboundEntryPointsView], ou revient au menu
  /// Design si l'écran est déjà sur la liste.
  void goBack() {
    _backCallback?.call();
  }
}

/// Vue principale *Concevoir › Entrées* :
/// - Niveau 0 : DSL YAML (`endpoint`) à gauche + `SuperTreeView` détaillé à droite
/// - Niveau 1 : Fiche complète de l'endpoint (Definition, Documentation,
///   Parameters book, Swagger spec preview)
class InboundEntryPointsView extends StatefulWidget {
  /// Crée la page à partir des domaines du catalogue actif de [controller].
  const InboundEntryPointsView({
    required this.controller,
    required this.onBack,
    required this.onManageDomains,
    this.initialDomainId,
    this.initialEndpointId,
    this.initialSearchQuery,
    this.initialProtocolFilter,
    this.onOpenEndpointChanged,
    this.onJumpToUseCase,
    this.onJumpToSaga,
    this.onJumpToBusinessRule,
    this.navigationController,
    this.pickAttachments,
    this.pasteAttachments,
    this.hasClipboardMedia,
    this.pasteClipboardMedia,
    super.key,
  });

  /// Contrôleur principal fournissant et persistant les domaines.
  final SpecForgeController controller;

  /// Revient aux liens Design lorsque le retour remonte au-dessus de la liste.
  final VoidCallback onBack;

  /// Ouvre la gestion des domaines quand le workspace n'en a aucun.
  final VoidCallback onManageDomains;

  /// Identifiant optionnel du domaine sélectionné à l'ouverture.
  final String? initialDomainId;

  /// Identifiant optionnel de la fiche (point d’entrée) à ouvrir directement au niveau 1.
  final String? initialEndpointId;

  /// Requête de recherche initiale appliquée dans la barre de filtres.
  final String? initialSearchQuery;

  /// Filtre de protocole initial (`'all'`, `'rest'` ou `'asyncapi'`).
  final String? initialProtocolFilter;

  /// Signale au shell l'endpoint ouvert, ou le retour à la liste.
  final void Function(String? domainId, String? endpointId)?
  onOpenEndpointChanged;

  /// Callback de navigation directe vers un Use Case Design.
  final ValueChanged<CapabilityUseCaseJumpTarget>? onJumpToUseCase;

  /// Callback de navigation directe vers une Saga Design `(domainId, sagaId)`.
  final void Function(String domainId, String sagaId)? onJumpToSaga;

  /// Callback de navigation directe vers une règle de gestion.
  final ValueChanged<CapabilityBusinessRuleJumpTarget>? onJumpToBusinessRule;

  /// Contrôleur optionnel exposant le niveau courant à l'`AppBar` du shell.
  final InboundEntryPointsNavigationController? navigationController;

  /// Sélecteurs optionnels de pièces jointes et presse-papiers pour le chat IA.
  final Future<List<VibeChatAttachment>> Function()? pickAttachments;
  final Future<List<VibeChatAttachment>> Function()? pasteAttachments;
  final bool Function()? hasClipboardMedia;
  final Future<List<VibeChatAttachment>> Function()? pasteClipboardMedia;

  @override
  State<InboundEntryPointsView> createState() => _InboundEntryPointsViewState();
}

class _InboundEntryPointsViewState extends State<InboundEntryPointsView> {
  static const double _defaultChatFraction = 0.30;

  final GlobalKey _chatSplitKey = GlobalKey();
  double _chatFraction = _defaultChatFraction;
  double _chatDragOffset = SpecSplitHandle.width / 2;

  String? _selectedId;
  String? _openId;
  int _level = 0;
  double _codeFraction = DomainInboundEndpointsEditor.defaultCodeFraction;
  late final PageController _pages;

  @override
  void initState() {
    super.initState();
    _selectedId =
        widget.initialDomainId ?? widget.controller.activeDesignDomainId;
    final initialOpenId = widget.initialEndpointId;
    if (initialOpenId != null && initialOpenId.isNotEmpty) {
      _openId = initialOpenId;
      _level = 1;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _openId != initialOpenId) return;
        widget.navigationController?._updateLevel(_level);
        widget.onOpenEndpointChanged?.call(_selectedId, initialOpenId);
      });
    }
    _pages = PageController(initialPage: _level);
    widget.navigationController?._attach(this, _level, _handleBackFromShell);
  }

  @override
  void didUpdateWidget(InboundEntryPointsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.navigationController != widget.navigationController) {
      oldWidget.navigationController?._detach(this);
      widget.navigationController?._attach(this, _level, _handleBackFromShell);
    }
    if (widget.initialDomainId != null &&
        widget.initialDomainId != oldWidget.initialDomainId) {
      _selectedId = widget.initialDomainId;
      _level = 0;
      _openId = null;
      widget.navigationController?._attach(this, _level, _handleBackFromShell);
      if (_pages.hasClients) {
        _pages.jumpToPage(0);
      }
    }
  }

  @override
  void dispose() {
    widget.navigationController?._detach(this);
    _pages.dispose();
    super.dispose();
  }

  void _handleBackFromShell() {
    _goTo(_level - 1);
  }

  void _goTo(int level, {String? domainId, String? endpointId}) {
    if (level < 0) return widget.onBack();
    setState(() {
      _level = level;
      _openId = endpointId ?? _openId;
    });
    widget.navigationController?._updateLevel(level);
    widget.onOpenEndpointChanged?.call(
      level > 0 ? domainId : null,
      level > 0 ? endpointId : null,
    );
    if (_pages.hasClients) {
      unawaited(
        _pages.animateToPage(
          level,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOutCubic,
        ),
      );
    }
  }

  Set<String> _externalTypesFor(FunctionalDomain domain) {
    final types = <String>{};
    final contracts = domain.contracts;
    if (contracts != null) {
      for (final group in contracts.groups) {
        for (final entry in group.children) {
          types.add(DomainContracts.technicalNameOf(entry));
          types.add(entry.name);
        }
      }
    }
    for (final vo in widget.controller.domainCatalog
        .resolvedValueObjectsForDomain(domain.id)) {
      types.add(vo.spec.technicalName);
    }
    return types;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) => _buildContent(context),
  );

  Widget _buildContent(BuildContext context) {
    final catalog = widget.controller.domainCatalog;
    final domains = catalog.domains;
    final effectiveId = _selectedId ?? widget.controller.activeDesignDomainId;
    final selected =
        domains.where((d) => d.id == effectiveId).firstOrNull ??
        domains.firstOrNull;
    final backendServices = selected == null
        ? const <Microservice>[]
        : catalog.backendServicesForDomain(selected.id);
    final selectedServiceId = widget.controller.activeDesignBackendServiceIdFor(
      selected?.id,
    );
    final selectedService = selectedServiceId == null
        ? null
        : backendServices.where((s) => s.id == selectedServiceId).firstOrNull;
    final document = selected?.inboundEndpoints ?? DomainInboundEndpoints.empty;
    final opened = document.endpointById(_openId);
    final endpoint = _level >= 1 ? opened : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DesignDomainBreadcrumbBar(
          domains: domains,
          selectedDomain: selected,
          onDomainSelected: (domain) {
            final changed = domain.id != selected?.id;
            if (changed && _pages.hasClients) {
              _pages.jumpToPage(0);
            }
            setState(() {
              if (changed) {
                _level = 0;
                _openId = null;
              }
              _selectedId = domain.id;
            });
            widget.controller.setActiveDesignDomainId(domain.id);
            if (changed) {
              widget.navigationController?._updateLevel(0);
              widget.onOpenEndpointChanged?.call(null, null);
            }
          },
          segments: [
            if (selected != null && backendServices.isNotEmpty)
              buildDesignServiceBreadcrumbSegment(
                services: backendServices,
                selectedService: selectedService,
                onServiceSelected: (serviceId) => widget.controller
                    .setActiveDesignBackendServiceId(selected.id, serviceId),
              ),
            DesignBreadcrumbSegment(
              key: const ValueKey('inbound-list-crumb'),
              label: 'Points d’entrée entrants',
              isParent: true,
              onTap: _level > 0 ? () => _goTo(0) : null,
            ),
            if (endpoint != null) ...[
              DesignBreadcrumbSegment(
                key: const ValueKey('inbound-endpoint-crumb'),
                label:
                    '${DomainInboundEndpoints.methodOf(endpoint)} '
                    '${DomainInboundEndpoints.openApiPathOf(endpoint)}',
              ),
              DesignBreadcrumbSegment(
                label: document.detailsFor(endpoint.id).version,
                isSecondary: true,
              ),
            ],
          ],
        ),
        Expanded(
          child: selected == null
              ? Center(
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
                        FilledButton.tonalIcon(
                          key: const ValueKey('inbound-manage-domains-btn'),
                          onPressed: widget.onManageDomains,
                          icon: const Icon(Icons.domain),
                          label: const Text('Gestion des domaines applicatifs'),
                        ),
                      ],
                    ),
                  ),
                )
              : _buildWorkspaceWithChat(
                  context,
                  selected: selected,
                  backendServices: backendServices,
                  selectedServiceId: selectedServiceId,
                  document: document,
                  opened: opened,
                  focusedEndpointId: endpoint?.id,
                ),
        ),
      ],
    );
  }

  Widget _buildWorkspaceWithChat(
    BuildContext context, {
    required FunctionalDomain selected,
    required List<Microservice> backendServices,
    required String? selectedServiceId,
    required DomainInboundEndpoints document,
    required JsonNode? opened,
    required String? focusedEndpointId,
  }) {
    final colors = Theme.of(context).colorScheme;
    final moderation = widget.controller.domainCatalog.reverseSpecModeration;
    final pageView = PageView(
      controller: _pages,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        _KeepAlive(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (moderation
                  .entriesForKinds(const <ReverseSpecArtifactKind>{
                    ReverseSpecArtifactKind.inboundEndpoint,
                  })
                  .isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                  child: ReverseSpecModerationBanner(
                    registry: moderation,
                    kinds: const <ReverseSpecArtifactKind>{
                      ReverseSpecArtifactKind.inboundEndpoint,
                    },
                    onApproveAll: () => unawaited(
                      widget.controller.approveAllDesignReverseSpecArtifacts(
                        const <ReverseSpecArtifactKind>{
                          ReverseSpecArtifactKind.inboundEndpoint,
                        },
                      ),
                    ),
                    onClearApproved: () => unawaited(
                      widget.controller.clearApprovedDesignReverseSpecArtifacts(
                        const <ReverseSpecArtifactKind>{
                          ReverseSpecArtifactKind.inboundEndpoint,
                        },
                      ),
                    ),
                  ),
                ),
              Expanded(
                child: DomainInboundEndpointsEditor(
                  key: ValueKey(selected.id),
                  document: document,
                  externalTypes: _externalTypesFor(selected),
                  backendServices: backendServices,
                  selectedServiceId: selectedServiceId,
                  initialSearchQuery: widget.initialSearchQuery,
                  initialProtocolFilter: widget.initialProtocolFilter,
                  moderationRegistry: moderation,
                  onModerateArtifact: (artifactId, status, {reviewerNote}) =>
                      widget.controller.moderateDesignReverseSpecArtifact(
                        kind: ReverseSpecArtifactKind.inboundEndpoint,
                        artifactId: artifactId,
                        status: status,
                        reviewerNote: reviewerNote,
                      ),
                    onDismissArtifact: (artifactId) => unawaited(
                      widget.controller.dismissDesignReverseSpecArtifact(
                        kind: ReverseSpecArtifactKind.inboundEndpoint,
                        artifactId: artifactId,
                      ),
                    ),
                  onOpen: (id) =>
                      _goTo(1, domainId: selected.id, endpointId: id),
                  onSave: (next) => widget.controller
                      .updateDomainInboundEndpoints(selected.id, next),
                  codeFraction: _codeFraction,
                  onCodeFractionChanged: (value) =>
                      setState(() => _codeFraction = value),
                ),
              ),
            ],
          ),
        ),
        if (opened == null)
          const Center(child: Text('Cet endpoint n’existe plus.'))
        else
          InboundEndpointDetailView(
            key: ValueKey('inbound-detail-${opened.id}'),
            controller: widget.controller,
            domainId: selected.id,
            document: document,
            endpoint: opened,
            onJumpToUseCase: widget.onJumpToUseCase,
            onJumpToSaga: widget.onJumpToSaga,
            onJumpToBusinessRule: widget.onJumpToBusinessRule,
          ),
      ],
    );

    final workspace = LayoutBuilder(
      builder: (context, constraints) {
        final collapsed = _chatFraction <= 0;
        const minChatWidth = 260.0;
        const minWorkspaceWidth = 460.0;
        final available = math.max(
          0.0,
          constraints.maxWidth - SpecSplitHandle.width,
        );
        final roomy = available > minChatWidth + minWorkspaceWidth;
        final minFrac = roomy ? minChatWidth / available : 0.22;
        final maxFrac = roomy
            ? (available - minWorkspaceWidth) / available
            : 0.62;
        final leadingWidth = collapsed
            ? 38.0
            : available * _chatFraction.clamp(minFrac, maxFrac);

        return SpecChatSplitRow(
          key: _chatSplitKey,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (collapsed)
              Container(
                key: const ValueKey('inbound-endpoints-chat-collapsed'),
                width: 38,
                color: SpecForgeGlass.fill(colors),
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(
                  spacing: 8,
                  children: [
                    IconButton(
                      key: const ValueKey('inbound-endpoints-chat-expand'),
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Afficher le chat IA',
                      onPressed: () =>
                          setState(() => _chatFraction = _defaultChatFraction),
                      icon: const Icon(Icons.chevron_right_rounded),
                    ),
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
                key: const ValueKey('inbound-endpoints-chat-pane'),
                width: leadingWidth,
                child: InboundEndpointsChatPane(
                  key: ValueKey('inbound-chat-${selected.id}'),
                  controller: widget.controller,
                  domain: selected,
                  focusedEndpointId: focusedEndpointId,
                  onCollapse: () => setState(() => _chatFraction = 0),
                  pickAttachments: widget.pickAttachments,
                  pasteAttachments: widget.pasteAttachments,
                  hasClipboardMedia: widget.hasClipboardMedia,
                  pasteClipboardMedia: widget.pasteClipboardMedia,
                ),
              ),
            SpecSplitHandle(
              key: const ValueKey('inbound-endpoints-chat-split-handle'),
              onDoubleTap: () =>
                  setState(() => _chatFraction = _defaultChatFraction),
              onHorizontalDragDown: (drag) {
                final box =
                    _chatSplitKey.currentContext?.findRenderObject()
                        as RenderBox?;
                _chatDragOffset = box == null || collapsed
                    ? SpecSplitHandle.width / 2
                    : (box.globalToLocal(drag.globalPosition).dx - leadingWidth)
                          .clamp(0.0, SpecSplitHandle.width);
              },
              onHorizontalDragUpdate: (drag) {
                final box =
                    _chatSplitKey.currentContext?.findRenderObject()
                        as RenderBox?;
                if (box == null || available <= 0) return;
                final x = box.globalToLocal(drag.globalPosition).dx;
                final nextWidth = x - _chatDragOffset;
                if (nextWidth < 120) {
                  setState(() => _chatFraction = 0);
                  return;
                }
                setState(() {
                  _chatFraction = (nextWidth / available).clamp(
                    minFrac,
                    maxFrac,
                  );
                });
              },
            ),
            Expanded(child: pageView),
          ],
        );
      },
    );
    return SpecChatFocusScope(
      scopeId: (
        widget.controller.workspaceDirectory.path,
        widget.controller.project?.id,
        selected.id,
        selectedServiceId,
      ),
      items: {
        for (final node in document.endpoints)
          if (document.detailsFor(node.id).matchesService(selectedServiceId))
            node.id:
                '${DomainInboundEndpoints.methodOf(node)} '
                '${DomainInboundEndpoints.openApiPathOf(node)}',
      },
      child: workspace,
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
