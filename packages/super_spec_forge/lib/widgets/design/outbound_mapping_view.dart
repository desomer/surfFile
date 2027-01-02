/// Page « Mapping sortant » (Anti-Corruption Layer & appels externes),
/// contextualisée par un domaine du workspace ([OutboundMappingView]).
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show VibeChatAttachment;
import 'package:super_schema_dsl/super_schema_dsl.dart' show JsonNode;

import '../../models/domain_catalog.dart';
import '../../models/domain_contracts.dart';
import '../../models/domain_outbound_mappings.dart';
import '../../models/reverse_spec_moderation.dart';
import '../../services/spec_forge_controller.dart';
import '../reverse_spec_moderation_badge.dart';
import '../spec_chat_focus.dart';
import '../spec_forge_glass.dart';
import '../spec_split_handle.dart';
import 'capability_links_dialog.dart';
import 'design_domain_breadcrumb.dart';
import 'domain_outbound_mappings_editor.dart';
import 'outbound_mapping_detail_view.dart';
import 'outbound_mappings_chat_pane.dart';

/// Contrôleur permettant au shell parent d'observer et piloter le niveau
/// courant de [OutboundMappingView] (`0` = catalogue, `1` = fiche mapping).
class OutboundMappingNavigationController extends ChangeNotifier {
  int _level = 0;
  VoidCallback? _backCallback;
  Object? _owner;

  /// Niveau courant (`0` = liste, `1` = fiche d'un appel sortant).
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

  /// Remonte d'un niveau ou revient à la rubrique du menu.
  void goBack() {
    _backCallback?.call();
  }
}

/// Vue principale *Concevoir › Sorties* :
/// - À gauche : Chat IA « Architecte Outbound & ACL »
/// - Niveau 0 : DSL YAML (`POST /v1/...`, `PUBLISH ...`) + `SuperTreeView` filtrable
/// - Niveau 1 : Fiche complète avec **Double arbre côte-à-côte** Modèle ↔ API
class OutboundMappingView extends StatefulWidget {
  /// Crée la vue Mapping sortant.
  const OutboundMappingView({
    required this.controller,
    required this.onBack,
    required this.onManageDomains,
    this.initialDomainId,
    this.initialCallId,
    this.initialSearchQuery,
    this.initialProtocolFilter,
    this.onOpenCallChanged,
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

  /// Contrôleur principal.
  final SpecForgeController controller;

  /// Retour à la rubrique du menu.
  final VoidCallback onBack;

  /// Ouvre la gestion des domaines si aucun domaine n'existe.
  final VoidCallback onManageDomains;

  /// Domaine initial sélectionné.
  final String? initialDomainId;

  /// Identifiant optionnel de la fiche (appel sortant) à ouvrir directement au niveau 1.
  final String? initialCallId;

  /// Requête de recherche initiale appliquée dans la barre de filtres.
  final String? initialSearchQuery;

  /// Filtre de protocole initial (`'all'`, `'rest'` ou `'asyncapi'`).
  final String? initialProtocolFilter;

  /// Notifie le shell de l'appel ouvert (ou du retour à la liste).
  final void Function(String? domainId, String? callId)? onOpenCallChanged;

  /// Callback de navigation directe vers un Use Case Design.
  final ValueChanged<CapabilityUseCaseJumpTarget>? onJumpToUseCase;

  /// Callback de navigation directe vers une Saga Design `(domainId, sagaId)`.
  final void Function(String domainId, String sagaId)? onJumpToSaga;

  /// Callback de navigation directe vers une règle de gestion.
  final ValueChanged<CapabilityBusinessRuleJumpTarget>? onJumpToBusinessRule;

  /// Contrôleur de navigation pour le bouton retour de l'`AppBar`.
  final OutboundMappingNavigationController? navigationController;

  /// Sélecteurs optionnels de pièces jointes et presse-papiers.
  final Future<List<VibeChatAttachment>> Function()? pickAttachments;
  final Future<List<VibeChatAttachment>> Function()? pasteAttachments;
  final bool Function()? hasClipboardMedia;
  final Future<List<VibeChatAttachment>> Function()? pasteClipboardMedia;

  @override
  State<OutboundMappingView> createState() => _OutboundMappingViewState();
}

class _OutboundMappingViewState extends State<OutboundMappingView> {
  static const double _defaultChatFraction = 0.30;

  final GlobalKey _chatSplitKey = GlobalKey();
  double _chatFraction = _defaultChatFraction;
  double _chatDragOffset = SpecSplitHandle.width / 2;

  String? _selectedId;
  String? _openId;
  int _level = 0;
  double _codeFraction = DomainOutboundMappingsEditor.defaultCodeFraction;
  late final PageController _pages;

  @override
  void initState() {
    super.initState();
    _selectedId =
        widget.initialDomainId ?? widget.controller.activeDesignDomainId;
    final initialOpenId = widget.initialCallId;
    if (initialOpenId != null && initialOpenId.isNotEmpty) {
      _openId = initialOpenId;
      _level = 1;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _openId != initialOpenId) return;
        widget.navigationController?._updateLevel(_level);
        widget.onOpenCallChanged?.call(_selectedId, initialOpenId);
      });
    }
    _pages = PageController(initialPage: _level);
    widget.navigationController?._attach(this, _level, _handleBackFromShell);
  }

  @override
  void didUpdateWidget(OutboundMappingView oldWidget) {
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
      if (_pages.hasClients) _pages.jumpToPage(0);
    }
  }

  @override
  void dispose() {
    widget.navigationController?._detach(this);
    _pages.dispose();
    super.dispose();
  }

  void _handleBackFromShell() => _goTo(_level - 1);

  void _goTo(int level, {String? domainId, String? callId}) {
    if (level < 0) return widget.onBack();
    setState(() {
      _level = level;
      _openId = callId ?? _openId;
    });
    widget.navigationController?._updateLevel(level);
    widget.onOpenCallChanged?.call(
      level > 0 ? domainId : null,
      level > 0 ? callId : null,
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
      for (final g in contracts.groups) {
        for (final e in g.children) {
          types.add(DomainContracts.technicalNameOf(e));
          types.add(e.name);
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
    final document = selected?.outboundMappings ?? DomainOutboundMappings.empty;
    final opened = document.callById(_openId);
    final activeCall = _level >= 1 ? opened : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DesignDomainBreadcrumbBar(
          domains: domains,
          selectedDomain: selected,
          onDomainSelected: (domain) {
            final changed = domain.id != selected?.id;
            if (changed && _pages.hasClients) _pages.jumpToPage(0);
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
              widget.onOpenCallChanged?.call(null, null);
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
              key: const ValueKey('outbound-list-crumb'),
              label: 'Mapping sortant',
              isParent: true,
              onTap: _level > 0 ? () => _goTo(0) : null,
            ),
            if (activeCall != null) ...[
              DesignBreadcrumbSegment(
                key: const ValueKey('outbound-call-crumb'),
                label:
                    '${DomainOutboundMappings.methodOf(activeCall)} '
                    '${DomainOutboundMappings.openApiPathOf(activeCall)}',
              ),
              DesignBreadcrumbSegment(
                label: document.detailsFor(activeCall.id).version,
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
                          key: const ValueKey('outbound-manage-domains-btn'),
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
                  catalog: catalog,
                  backendServices: backendServices,
                  selectedServiceId: selectedServiceId,
                  document: document,
                  opened: opened,
                  focusedCallId: activeCall?.id,
                ),
        ),
      ],
    );
  }

  Widget _buildWorkspaceWithChat(
    BuildContext context, {
    required FunctionalDomain selected,
    required DomainCatalog catalog,
    required List<Microservice> backendServices,
    required String? selectedServiceId,
    required DomainOutboundMappings document,
    required JsonNode? opened,
    required String? focusedCallId,
  }) {
    final colors = Theme.of(context).colorScheme;
    final moderation = catalog.reverseSpecModeration;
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
                    ReverseSpecArtifactKind.outboundCall,
                  })
                  .isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                  child: ReverseSpecModerationBanner(
                    registry: moderation,
                    kinds: const <ReverseSpecArtifactKind>{
                      ReverseSpecArtifactKind.outboundCall,
                    },
                    onApproveAll: () => unawaited(
                      widget.controller.approveAllDesignReverseSpecArtifacts(
                        const <ReverseSpecArtifactKind>{
                          ReverseSpecArtifactKind.outboundCall,
                        },
                      ),
                    ),
                    onClearApproved: () => unawaited(
                      widget.controller.clearApprovedDesignReverseSpecArtifacts(
                        const <ReverseSpecArtifactKind>{
                          ReverseSpecArtifactKind.outboundCall,
                        },
                      ),
                    ),
                  ),
                ),
              Expanded(
                child: DomainOutboundMappingsEditor(
                  key: ValueKey(selected.id),
                  document: document,
                  domain: selected,
                  catalog: catalog,
                  externalTypes: _externalTypesFor(selected),
                  backendServices: backendServices,
                  selectedServiceId: selectedServiceId,
                  initialSearchQuery: widget.initialSearchQuery,
                  initialProtocolFilter: widget.initialProtocolFilter,
                  moderationRegistry: moderation,
                  onModerateArtifact: (artifactId, status, {reviewerNote}) =>
                      widget.controller.moderateDesignReverseSpecArtifact(
                        kind: ReverseSpecArtifactKind.outboundCall,
                        artifactId: artifactId,
                        status: status,
                        reviewerNote: reviewerNote,
                      ),
                    onDismissArtifact: (artifactId) => unawaited(
                      widget.controller.dismissDesignReverseSpecArtifact(
                        kind: ReverseSpecArtifactKind.outboundCall,
                        artifactId: artifactId,
                      ),
                    ),
                  onOpen: (id) => _goTo(1, domainId: selected.id, callId: id),
                  onSave: (next) => widget.controller
                      .updateDomainOutboundMappings(selected.id, next),
                  codeFraction: _codeFraction,
                  onCodeFractionChanged: (v) =>
                      setState(() => _codeFraction = v),
                ),
              ),
            ],
          ),
        ),
        if (opened == null)
          const Center(child: Text('Cet appel sortant n’existe plus.'))
        else
          OutboundMappingDetailView(
            key: ValueKey('outbound-detail-${opened.id}'),
            controller: widget.controller,
            domainId: selected.id,
            document: document,
            call: opened,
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
        const minWorkspaceWidth = 480.0;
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
                key: const ValueKey('outbound-mappings-chat-collapsed'),
                width: 38,
                color: SpecForgeGlass.fill(colors),
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(
                  spacing: 8,
                  children: [
                    IconButton(
                      key: const ValueKey('outbound-mappings-chat-expand'),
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
                key: const ValueKey('outbound-mappings-chat-pane'),
                width: leadingWidth,
                child: OutboundMappingsChatPane(
                  key: ValueKey('outbound-chat-${selected.id}'),
                  controller: widget.controller,
                  domain: selected,
                  focusedCallId: focusedCallId,
                  onCollapse: () => setState(() => _chatFraction = 0),
                  pickAttachments: widget.pickAttachments,
                  pasteAttachments: widget.pasteAttachments,
                  hasClipboardMedia: widget.hasClipboardMedia,
                  pasteClipboardMedia: widget.pasteClipboardMedia,
                ),
              ),
            SpecSplitHandle(
              key: const ValueKey('outbound-mappings-chat-split-handle'),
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
                final nextWidth =
                    box.globalToLocal(drag.globalPosition).dx - _chatDragOffset;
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
        for (final node in document.calls)
          if (document.detailsFor(node.id).matchesService(selectedServiceId))
            node.id:
                '${DomainOutboundMappings.methodOf(node)} '
                '${DomainOutboundMappings.openApiPathOf(node)}',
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
