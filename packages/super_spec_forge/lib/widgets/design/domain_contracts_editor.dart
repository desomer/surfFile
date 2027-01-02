/// Atelier à deux volets : source YAML SuperCode et catalogue SuperTreeView.
library;

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';
import 'package:super_container_extensions/super_container_extensions.dart'
    show SuperCode, SuperCodeConfig;
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_schema_dsl/super_schema_dsl.dart';

import '../../models/domain_catalog.dart';
import '../../models/domain_contracts.dart';
import '../../models/domain_layer_spec.dart';
import '../../models/reverse_spec_moderation.dart';
import '../../services/contract_delivery_tracker.dart';
import '../../services/spec_design_drift_analyzer.dart';
import '../build/build_application_selector.dart' show iconForDomainSystemKind;
import '../form_dialog.dart';
import '../reverse_spec_moderation_badge.dart';
import '../spec_chat_focus.dart';
import '../spec_forge_prism_scope.dart';
import '../spec_split_handle.dart';
import 'contract_entry_view.dart';
import 'domain_contracts_filter.dart';

const _repo = 'domain_contracts';

/// Éditeur isolé par domaine ; le repository d’interface ne contient que le brouillon local.
class DomainContractsEditor extends StatefulWidget {
  const DomainContractsEditor({
    required this.document,
    required this.onSave,
    required this.onOpen,
    required this.codeFraction,
    required this.onCodeFractionChanged,
    this.onOpenDomainLayer,
    this.specDriftReport,
    this.backendServices = const <Microservice>[],
    this.selectedServiceId,
    this.moderationRegistry,
    this.onModerateArtifact,
    this.onDismissArtifact,
    super.key,
  });

  /// Part initiale du volet DSL, rétablie par double-clic sur la poignée.
  static const defaultCodeFraction = 0.22;

  final DomainContracts document;

  /// Services backend du domaine disponibles pour rattacher les contrats.
  final List<Microservice> backendServices;

  /// Identifiant du service backend sélectionné dans le fil d'Ariane (`null` = Domaine global).
  final String? selectedServiceId;

  /// Part de la largeur occupée par le volet DSL ; conservée par la page
  /// pour survivre au changement de domaine.
  final double codeFraction;
  final ValueChanged<double> onCodeFractionChanged;
  final Future<void> Function(DomainContracts) onSave;

  /// Ouvre la fiche de l'entrée d'ID donné (clic sur son nom souligné).
  final ValueChanged<String> onOpen;

  /// Ouvre directement la couche Domain (Architecture Hexagonale) d'une entrée éligible.
  final ValueChanged<String>? onOpenDomainLayer;

  /// Rapport de dérive Spec ↔ Design du domaine courant permettant de signaler
  /// les contrats modifiés par la Spec sur le bouton « Couche Domain ».
  final DomainSpecDriftReport? specDriftReport;

  /// Registre optionnel de modération Reverse Spec / Reverse Design.
  final ReverseSpecModerationRegistry? moderationRegistry;

  /// Callback de modération d'une entrée de contrat par son `node.id`.
  final Future<void> Function(
    String artifactId,
    ReverseSpecModerationStatus status, {
    String? reviewerNote,
  })?
  onModerateArtifact;

  /// Callback retirant une entrée de modération par son `node.id`.
  final ValueChanged<String>? onDismissArtifact;

  @override
  State<DomainContractsEditor> createState() => _DomainContractsEditorState();
}

class _DomainContractsEditorState extends State<DomainContractsEditor> {
  final _store = JsonRepositoryStore(Directory.systemTemp);
  final _source = JsonTextBinding(repositoryId: _repo, path: 'source');
  final _error = JsonTextBinding(repositoryId: _repo, path: 'error');
  final _byPath = <String, JsonNode>{};
  final _treeController = SuperTreeViewController();
  final _searchController = TextEditingController();
  DomainContractsFilter _filter = DomainContractsFilter.empty;

  /// Entrées affichées et total avant filtrage, par ID de rubrique.
  final _groupCounts = <String, ({int visible, int total})>{};
  int _treeRevision = 0;
  Timer? _sourceSyncTimer;
  int _sourceSyncRevision = 0;
  bool _suppressSourceSync = false;
  bool _saving = false;
  bool _forceShowDslInLight = false;

  /// Volets déjà montés : 0 = cadre seul, 1 = arbre, 2 = arbre et DSL.
  /// Sur un gros catalogue, tout monter d'un coup fige l'ouverture de la page.
  int _mountedPanes = 0;
  final _splitRowKey = GlobalKey();
  double _dragOffset = SpecSplitHandle.width / 2;
  final ValueNotifier<({String? header, String? data})> _hoveredRow =
      ValueNotifier<({String? header, String? data})>((
        header: null,
        data: null,
      ));
  late final ValueNotifier<DomainSpecDriftReport?> _specDriftNotifier =
      ValueNotifier<DomainSpecDriftReport?>(widget.specDriftReport);

  double? _splitX(Offset global) {
    final box = _splitRowKey.currentContext?.findRenderObject() as RenderBox?;
    return box?.globalToLocal(global).dx;
  }

  List<Map<String, Object?>> _tree() {
    _byPath.clear();
    _groupCounts.clear();
    final filterServiceId = widget.selectedServiceId;
    final visible = <JsonNode, List<JsonNode>>{};
    for (final group in widget.document.groups) {
      final scoped = [
        for (final child in group.children)
          if ((widget.document.details[child.id] ?? ContractDetails.defaults)
              .matchesService(filterServiceId))
            child,
      ];
      final matching = _filter.isActive
          ? [
              for (final child in scoped)
                if (_filter.matches(
                  widget.document,
                  child,
                  drift: widget.specDriftReport,
                ))
                  child,
            ]
          : scoped;
      _groupCounts[group.id] = (
        visible: matching.length,
        total: scoped.length,
      );
      // Une rubrique sans résultat n'apporte rien pendant une recherche.
      if (!_filter.isActive || matching.isNotEmpty) visible[group] = matching;
    }

    Map<String, Object?> row(JsonNode node, String path) {
      _byPath[path] = node;
      final children = node.parent == null ? visible[node]! : node.children;
      return {
        'name': node.name,
        'type': node.type,
        if (node.parent != null)
          'detail': widget.document.details[node.id]?.toJson(),
        'children': [
          for (final (i, child) in children.indexed)
            row(child, '$path.children[$i]'),
        ],
      };
    }

    return [
      for (final (i, group) in visible.keys.indexed)
        row(group, 'nodes[$i]'),
    ];
  }

  void _applyFilter(DomainContractsFilter next) {
    if (next == _filter) return;
    setState(() {
      _filter = next;
      _treeRevision++;
      unawaited(_store.replaceArray(_repo, 'nodes', _tree()));
    });
    // Une rubrique repliée masquerait ses résultats.
    _treeController.expandAll();
  }

  void _resetFilter() {
    _searchController.clear();
    _applyFilter(DomainContractsFilter.empty);
  }

  @override
  void initState() {
    super.initState();
    _store.registerRepository(
      RepositoryImpl(
        id: _repo,
        json: {'source': widget.document.source, 'error': '', 'nodes': _tree()},
        // Seules les saisies du DSL relancent la synchro, pas l'erreur ni l'arbre.
        onChanged: (change) {
          if (change.path == _source.path) _scheduleSourceSync();
        },
      ),
    );
    _mountNextPane();
  }

  /// Monte un volet de plus après chaque image, une fois la page affichée.
  void _mountNextPane() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _mountedPanes++);
      if (_mountedPanes < 2) _mountNextPane();
    });
  }

  @override
  void didUpdateWidget(DomainContractsEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.specDriftReport != widget.specDriftReport) {
      _specDriftNotifier.value = widget.specDriftReport;
      _treeRevision++;
    }
    if (oldWidget.moderationRegistry != widget.moderationRegistry) {
      _treeRevision++;
    }
    if (oldWidget.document != widget.document ||
        oldWidget.selectedServiceId != widget.selectedServiceId ||
        (_filter.domainLayers.isNotEmpty &&
            oldWidget.specDriftReport != widget.specDriftReport) ||
        !listEquals(oldWidget.backendServices, widget.backendServices)) {
      _treeRevision++;
      unawaited(_store.replaceArray(_repo, 'nodes', _tree()));
      if (oldWidget.document.source != widget.document.source) {
        unawaited(_syncExternalSource(widget.document.source));
      }
    }
  }

  Future<void> _syncExternalSource(String nextSource) async {
    final currentDraft = (await _store.readAttribute(_source)).text;
    if (!mounted || currentDraft == nextSource) return;
    _suppressSourceSync = true;
    try {
      await _store.writeAttribute(
        _source,
        nextSource,
        expectedValue: currentDraft,
      );
    } finally {
      _suppressSourceSync = false;
    }
  }

  @override
  void dispose() {
    _sourceSyncTimer?.cancel();
    _searchController.dispose();
    _hoveredRow.dispose();
    _specDriftNotifier.dispose();
    _store.dispose();
    super.dispose();
  }

  /// Affiche [message] dans la zone d'erreur en bas du SuperCode (vide = aucune).
  Future<void> _showError(String? message) async {
    if (!mounted) return;
    await _store.updateValue(_repo, _error.path, (_) => message ?? '');
  }

  static String _failure(Object error) => switch (error) {
    FormatException(:final message) => message,
    FileSystemException(:final message) =>
      'Enregistrement impossible : $message',
    StateError(:final message) => 'Enregistrement impossible : $message',
    _ => 'Enregistrement impossible : $error',
  };

  void _scheduleSourceSync() {
    if (_suppressSourceSync) return;
    final revision = ++_sourceSyncRevision;
    _sourceSyncTimer?.cancel();
    _sourceSyncTimer = Timer(const Duration(milliseconds: 300), () {
      unawaited(_syncSource(revision));
    });
  }

  Future<void> _syncSource(int revision) async {
    try {
      await _store.flushBindings();
      final source = (await _store.readAttribute(_source)).text;
      if (!mounted || revision != _sourceSyncRevision) return;
      if (source != widget.document.source) {
        await widget.onSave(
          widget.document.patch(source, null, widget.selectedServiceId),
        );
      }
      if (mounted && revision == _sourceSyncRevision) await _showError(null);
    } on StateError catch (error) {
      if (mounted && revision == _sourceSyncRevision) {
        await _showError(_failure(error));
      }
    } on Exception catch (error) {
      if (mounted && revision == _sourceSyncRevision) {
        await _showError(_failure(error));
      }
    }
  }

  Future<void> _commit([
    JsonNode? node,
    String? type,
    ContractDetails? details,
  ]) async {
    if (_saving) return;
    _sourceSyncTimer?.cancel();
    final revision = ++_sourceSyncRevision;
    setState(() => _saving = true);
    try {
      await _store.flushBindings();
      final draft = (await _store.readAttribute(_source)).text;
      if (!mounted) return;
      final current = widget.document;
      final parsed = draft == current.source
          ? current
          : current.patch(draft, null, widget.selectedServiceId);
      final next = node == null
          ? parsed
          : parsed.edit(
              parsed.entryById(node.id) ??
                  (throw FormatException('Entrée introuvable : ${node.path}.')),
              type!,
              details!,
            );
      if (next != current) {
        await widget.onSave(next);
      }
      if (mounted && next.source != draft) {
        _suppressSourceSync = true;
        try {
          await _store.writeAttribute(
            _source,
            next.source,
            expectedValue: draft,
          );
        } finally {
          _suppressSourceSync = false;
        }
      }
      await _showError(null);
    } on StateError catch (error) {
      await _showError(_failure(error));
    } on Exception catch (error) {
      await _showError(_failure(error));
    } finally {
      if (mounted) {
        setState(() => _saving = false);
        if (revision != _sourceSyncRevision) {
          _scheduleSourceSync();
        }
      }
    }
  }

  Future<void> _edit(JsonNode node) async {
    final result = await showDialog<({String type, ContractDetails details})>(
      context: context,
      builder: (_) => _ContractForm(
        node: node,
        details: widget.document.details[node.id] ?? ContractDetails.defaults,
        backendServices: widget.backendServices,
      ),
    );
    if (mounted && result != null) {
      await _commit(node, result.type, result.details);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final prism = SpecForgePrismScope.of(context);
    final isLight = prism.infoLevel.isLight;
    final isExpert = prism.infoLevel.isExpert;
    final canEdit = prism.canEdit;
    final code = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: _mountedPanes < 2
              ? const SizedBox.shrink()
              : SuperCode(
                    id: 'domain-contracts-source',
                    config: SuperCodeConfig(
                      binding: _source,
                      errorBinding: _error,
                      readOnly: _saving || !canEdit,
                      style: SuperCodeStyle(
                        theme: theme.brightness == Brightness.dark
                            ? SuperCodeTheme.monokaiSublime
                            : SuperCodeTheme.atomOneLight,
                      ),
                    ),
                  ),
        ),
      ],
    );
    final tree = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, bounds) => SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: math.max(960, bounds.maxWidth),
                child: SuperTreeView(
                  id: 'domain-contracts-tree',
                  treeController: _treeController,
                  renderToken: _treeRevision,
                  config: SuperTreeViewConfig(
                    binding: JsonTextBinding(
                      repositoryId: _repo,
                      path: 'nodes',
                    ),
                    headerSize: (bounds.maxWidth * 0.30)
                        .clamp(220.0, 340.0)
                        .toDouble(),
                    rowHeight: 28,
                    emptyText: 'Ajoutez une rubrique dans le DSL.',
                    placements: const {
                      'header': ['header'],
                      'data': ['data'],
                    },
                  ),
                  header: Builder(
                    builder: (context) {
                      final rowCanEdit = SpecForgePrismScope.of(context).canEdit;
                      final node =
                          _byPath[JsonListScope.maybeOf(context)?.nodePath];
                      if (node == null) return const SizedBox.shrink();
                      return MouseRegion(
                        opaque: false,
                        onEnter: (_) => _hoveredRow.value = (
                          header: node.path,
                          data: _hoveredRow.value.data,
                        ),
                        onExit: (_) {
                          if (_hoveredRow.value.header == node.path) {
                            _hoveredRow.value = (
                              header: null,
                              data: _hoveredRow.value.data,
                            );
                          }
                        },
                        child: Row(
                          spacing: 4,
                          children: [
                            if (node.parent != null)
                              SpecChatFocusToggle(itemId: node.id),
                            Icon(
                              node.parent == null
                                  ? Icons.folder
                                  : Icons.data_object,
                              size: 15,
                            ),
                            Expanded(
                              child: node.parent == null
                                  ? Text(
                                      node.name,
                                      overflow: TextOverflow.ellipsis,
                                    )
                                  : InkWell(
                                      key: ValueKey('open-${node.path}'),
                                      onTap: () => widget.onOpen(node.id),
                                      child: Text(
                                        node.name,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          decoration:
                                              TextDecoration.underline,
                                        ),
                                      ),
                                    ),
                            ),
                            if (node.parent != null)
                              Align(
                                alignment: AlignmentDirectional.centerEnd,
                                widthFactor: 1,
                                child: _typeBadge(
                                  node,
                                  canEdit: rowCanEdit,
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                  data: Builder(
                    builder: (context) {
                      final rowCanEdit = SpecForgePrismScope.of(context).canEdit;
                      final node =
                          _byPath[JsonListScope.maybeOf(context)?.nodePath];
                      if (node == null) return const SizedBox.shrink();
                      if (node.parent == null) {
                        final counts = _groupCounts[node.id];
                        return Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            _filter.isActive && counts != null
                                ? '${counts.visible} / ${counts.total} entrée(s)'
                                : '${node.children.length} entrée(s)',
                            style: theme.textTheme.bodySmall,
                          ),
                        );
                      }
                      final detail =
                          widget.document.details[node.id] ??
                          ContractDetails.defaults;
                      final canOpenDomainLayer =
                          widget.onOpenDomainLayer != null &&
                          HexagonalDomainLayerSpec.isEligibleType(node.type);
                      return MouseRegion(
                        opaque: false,
                        onEnter: (_) => _hoveredRow.value = (
                          header: _hoveredRow.value.header,
                          data: node.path,
                        ),
                        onExit: (_) {
                          if (_hoveredRow.value.data == node.path) {
                            _hoveredRow.value = (
                              header: _hoveredRow.value.header,
                              data: null,
                            );
                          }
                        },
                        child: InkWell(
                          key: ValueKey('edit-${node.path}'),
                          onTap: (_saving || !rowCanEdit)
                              ? null
                              : () => _edit(node),
                          child: Row(
                            spacing: 8,
                            children: [
                              Expanded(
                                child: Row(
                                  children: [
                                    Flexible(
                                      child: Tooltip(
                                        waitDuration: const Duration(
                                          milliseconds: 450,
                                        ),
                                        showDuration: const Duration(
                                          seconds: 10,
                                        ),
                                        preferBelow: false,
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(),
                                        decoration: const BoxDecoration(
                                          color: Colors.transparent,
                                        ),
                                        richMessage: WidgetSpan(
                                          child: _ContractTitleTooltipCard(
                                            node: node,
                                            documentProvider: () =>
                                                widget.document,
                                            specDriftProvider: () =>
                                                _specDriftNotifier.value
                                                    ?.driftForEntry(node.id),
                                          ),
                                        ),
                                        child: Text(
                                          key: ValueKey('title-${node.path}'),
                                          detail.title.isEmpty
                                              ? 'Titre…'
                                              : detail.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ),
                                    if (canOpenDomainLayer)
                                      Flexible(
                                        child: ListenableBuilder(
                                        listenable: Listenable.merge([
                                          _hoveredRow,
                                          _specDriftNotifier,
                                        ]),
                                        builder: (context, _) {
                                          final hovered = _hoveredRow.value;
                                          final isHovered =
                                              hovered.header == node.path ||
                                              hovered.data == node.path;
                                          final domainLayerCount = widget
                                              .document
                                              .domainLayerFor(node)
                                              .totalItemsCount;
                                          final contractDrift =
                                              _specDriftNotifier.value
                                                  ?.driftForEntry(node.id);
                                          final isMissing =
                                              domainLayerCount == 0;
                                          final isSpecModified =
                                              contractDrift?.hasDrift ?? false;
                                          final status = isMissing
                                              ? _DomainLayerButtonStatus.missing
                                              : (isSpecModified
                                                    ? _DomainLayerButtonStatus
                                                          .specModified
                                                    : _DomainLayerButtonStatus
                                                          .normal);
                                          if (status ==
                                                  _DomainLayerButtonStatus
                                                      .normal &&
                                              !isHovered) {
                                            return const SizedBox.shrink();
                                          }
                                          return Padding(
                                            padding: const EdgeInsets.only(
                                              left: 8,
                                            ),
                                            child: _DomainLayerHoverButton(
                                              key: ValueKey(
                                                'domain-layer-${node.path}',
                                              ),
                                              count: domainLayerCount,
                                              status: status,
                                              specDriftSummary:
                                                  contractDrift?.summary,
                                              onPressed: _saving || !rowCanEdit
                                                  ? null
                                                  : () {
                                                      _hoveredRow.value = (
                                                        header: null,
                                                        data: null,
                                                      );
                                                      widget.onOpenDomainLayer!(
                                                        node.id,
                                                      );
                                                    },
                                            ),
                                          );
                                        },
                                      ),
                                      ),
                                  ],
                                ),
                              ),
                              if (widget.moderationRegistry != null)
                                Builder(
                                  builder: (context) {
                                    final modEntry = widget.moderationRegistry!
                                        .entryFor(
                                          ReverseSpecArtifactKind.domainContract,
                                          node.id,
                                        );
                                    if (modEntry == null) {
                                      return const SizedBox.shrink();
                                    }
                                    return ReverseSpecModerationBadge(
                                      key: ValueKey(
                                        'contract-moderation-badge-${node.id}',
                                      ),
                                      entry: modEntry,
                                      showOrigin: false,
                                      showQuickApprove: true,
                                      onModerate:
                                          !rowCanEdit || widget.onModerateArtifact == null
                                          ? null
                                          : (status, {reviewerNote}) => widget
                                                .onModerateArtifact!(
                                                  node.id,
                                                  status,
                                                  reviewerNote: reviewerNote,
                                                ),
                                      onDismiss:
                                          !rowCanEdit || widget.onDismissArtifact == null
                                          ? null
                                          : () => widget.onDismissArtifact!(
                                              node.id,
                                            ),
                                    );
                                  },
                                ),
                              _serviceBadge(
                                context,
                                node,
                                detail,
                                canEdit: rowCanEdit,
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                spacing: 2,
                                children: [
                                  for (final stage in ContractStage.values)
                                    Tooltip(
                                      message:
                                          stage == ContractStage.delivery &&
                                              widget.document
                                                  .isModifiedSinceDelivery(
                                                    node.id,
                                                  )
                                          ? '$modifiedSinceDeliveryLabel'
                                                '${rowCanEdit ? ' — cliquer quand la modification est livrée' : ''}'
                                          : rowCanEdit
                                          ? '${contractStageLabels[stage]} : ${contractStatusLabels[detail.states[stage] ?? ContractStatus.pending]} — cliquer pour changer l’état'
                                          : '${contractStageLabels[stage]} : ${contractStatusLabels[detail.states[stage] ?? ContractStatus.pending]}',
                                      child: InkResponse(
                                        key: ValueKey(
                                          'state-${node.path}-${stage.name}',
                                        ),
                                        radius: 12,
                                        onTap: (_saving || !rowCanEdit)
                                            ? null
                                            : () {
                                                _commit(
                                                  node,
                                                  node.type,
                                                  widget.document
                                                      .detailsAfterStageTap(
                                                        node.id,
                                                        stage,
                                                      ),
                                                );
                                              },
                                        child: Padding(
                                          padding: const EdgeInsets.all(2),
                                          child: Icon(
                                            contractStageIcons[stage],
                                            size: 15,
                                            color: contractStatusColor(
                                              stage == ContractStage.delivery &&
                                                      widget.document
                                                          .isModifiedSinceDelivery(
                                                            node.id,
                                                          )
                                                  ? ContractStatus.inProgress
                                                  : detail.states[stage],
                                              theme.colorScheme,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              Text(detail.version),
                              if (rowCanEdit)
                                const Icon(Icons.edit_outlined, size: 14),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
    final visibleCount = _groupCounts.values.fold(0, (n, c) => n + c.visible);
    final totalCount = _groupCounts.values.fold(0, (n, c) => n + c.total);
    final hideCodePane = !canEdit || (isLight && !_forceShowDslInLight);
    final effectiveTree = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isLight && canEdit)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 2),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  key: const ValueKey('domain-contracts-toggle-dsl-btn'),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () => setState(
                    () => _forceShowDslInLight = !_forceShowDslInLight,
                  ),
                  icon: Icon(
                    hideCodePane
                        ? Icons.code_rounded
                        : Icons.code_off_rounded,
                    size: 15,
                  ),
                  label: Text(
                    hideCodePane ? 'Afficher le DSL' : 'Masquer le DSL',
                  ),
                ),
              ],
            ),
          ),
        if (isExpert)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 2),
            child: Text(
              'DSL: ${widget.document.groups.length} groupe(s) · '
              '${widget.document.groups.fold<int>(0, (sum, g) => sum + g.children.length)} contrat(s) · '
              '${widget.document.details.length} fiche(s)',
              key: const ValueKey('domain-contracts-expert-bar'),
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                fontFamily: 'monospace',
                fontSize: 10.5,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        if (totalCount > 0 || _filter.isActive)
          DomainContractsFilterBar(
            filter: _filter,
            searchController: _searchController,
            availableTypes: {
              for (final group in widget.document.groups)
                for (final entry in group.children) entry.type,
            },
            visibleCount: visibleCount,
            totalCount: totalCount,
            onChanged: _applyFilter,
            onReset: _resetFilter,
          ),
        Expanded(
          child: _filter.isActive && visibleCount == 0
              ? const Center(
                  child: Text(
                    'Aucun modèle ou contrat ne correspond aux filtres.',
                    key: ValueKey('domain-contracts-filter-empty'),
                    textAlign: TextAlign.center,
                  ),
                )
              // Empêche les lignes défilées de passer sur la barre de filtres.
              : _mountedPanes < 1
              ? const Center(
                  child: CircularProgressIndicator(
                    key: ValueKey('domain-contracts-tree-loading'),
                  ),
                )
              : ClipRect(child: tree),
        ),
      ],
    );

    return JsonRepositoryScope(
      store: _store,
      child: hideCodePane
          ? effectiveTree
          : LayoutBuilder(
              builder: (_, bounds) {
                const minCodeWidth = 240.0;
                const minTreeWidth = 360.0;
                final available = math.max(
                  0.0,
                  bounds.maxWidth - SpecSplitHandle.width,
                );
                final roomy = available > minCodeWidth + minTreeWidth;
                final minFraction = roomy ? minCodeWidth / available : 0.20;
                final maxFraction = roomy
                    ? (available - minTreeWidth) / available
                    : 0.72;
                final codeWidth =
                    available *
                    widget.codeFraction.clamp(minFraction, maxFraction);
                return Row(
                  key: _splitRowKey,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      key: const ValueKey('domain-contracts-code-pane'),
                      width: codeWidth,
                      child: code,
                    ),
                    SpecSplitHandle(
                      key: const ValueKey('domain-contracts-split-handle'),
                      onDoubleTap: () => widget.onCodeFractionChanged(
                        DomainContractsEditor.defaultCodeFraction,
                      ),
                      onHorizontalDragDown: (details) {
                        final x = _splitX(details.globalPosition);
                        _dragOffset = x == null
                            ? SpecSplitHandle.width / 2
                            : (x - codeWidth).clamp(0.0, SpecSplitHandle.width);
                      },
                      onHorizontalDragUpdate: (details) {
                        final x = _splitX(details.globalPosition);
                        if (x == null || available <= 0) return;
                        widget.onCodeFractionChanged(
                          ((x - _dragOffset) / available).clamp(
                            minFraction,
                            maxFraction,
                          ),
                        );
                      },
                    ),
                    Expanded(child: effectiveTree),
                  ],
                );
              },
            ),
    );
  }

  Widget _typeBadge(JsonNode node, {required bool canEdit}) {
    return PopupMenuButton<String>(
      key: ValueKey('type-${node.path}'),
      tooltip: canEdit ? 'Modifier le type de ${node.name}' : node.type,
      enabled: !_saving && canEdit,
      initialValue: node.type,
      itemBuilder: (_) => [
        for (final type in DomainContracts.types)
          PopupMenuItem(value: type, child: Text(type)),
      ],
      onSelected: (type) {
        if (type == node.type) return;
        _commit(
          node,
          type,
          widget.document.details[node.id] ?? ContractDetails.defaults,
        );
      },
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: contractTypeColor(node.type),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  node.type,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                ),
              ),
              const Icon(Icons.arrow_drop_down, color: Colors.white, size: 14),
            ],
          ),
        ),
      ),
    );
  }

  Widget _serviceBadge(
    BuildContext context,
    JsonNode node,
    ContractDetails detail, {
    required bool canEdit,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final svc = detail.serviceId == null
        ? null
        : widget.backendServices
              .where((s) => s.id == detail.serviceId)
              .firstOrNull;
    final hasUnknownService = detail.serviceId != null && svc == null;
    final currentValue = svc?.id ?? '';

    final IconData icon;
    final String label;
    final Color bgColor;
    final Color fgColor;
    final Color borderColor;
    if (svc != null) {
      icon = iconForDomainSystemKind(svc.kind);
      label = svc.name;
      bgColor = colors.tertiaryContainer.withValues(alpha: 0.75);
      fgColor = colors.onTertiaryContainer;
      borderColor = colors.tertiary.withValues(alpha: 0.35);
    } else if (hasUnknownService) {
      icon = Icons.warning_amber_rounded;
      label = 'Service inconnu';
      bgColor = colors.errorContainer.withValues(alpha: 0.65);
      fgColor = colors.onErrorContainer;
      borderColor = colors.error.withValues(alpha: 0.4);
    } else {
      icon = Icons.domain_rounded;
      label = 'Domaine applicatif global';
      bgColor = colors.surfaceContainerHighest.withValues(alpha: 0.75);
      fgColor = colors.onSurfaceVariant;
      borderColor = colors.outlineVariant;
    }

    final tooltip = canEdit
        ? (svc != null
              ? 'Service associé : ${svc.name} (${svc.kind.shortLabel}) — cliquer pour modifier'
              : (hasUnknownService
                    ? 'Service introuvable (${detail.serviceId}) — cliquer pour modifier'
                    : 'Domaine applicatif global (partagé) — cliquer pour associer un service'))
        : 'Service associé : $label';

    return PopupMenuButton<String>(
      key: ValueKey('service-${node.path}'),
      tooltip: tooltip,
      enabled: !_saving && canEdit,
      initialValue: hasUnknownService ? null : currentValue,
      itemBuilder: (_) => [
        PopupMenuItem<String>(
          key: ValueKey('service-option-${node.path}-global'),
          value: '',
          child: Row(
            spacing: 8,
            children: [
              Icon(
                Icons.domain_rounded,
                size: 15,
                color: detail.serviceId == null
                    ? colors.primary
                    : colors.onSurfaceVariant,
              ),
              const Expanded(
                child: Text('Domaine applicatif global (partagé)'),
              ),
              if (detail.serviceId == null)
                Icon(Icons.check_rounded, size: 15, color: colors.primary),
            ],
          ),
        ),
        if (widget.backendServices.isNotEmpty) ...[
          const PopupMenuDivider(),
          for (final item in widget.backendServices)
            PopupMenuItem<String>(
              key: ValueKey('service-option-${node.path}-${item.id}'),
              value: item.id,
              child: Row(
                spacing: 8,
                children: [
                  Icon(
                    iconForDomainSystemKind(item.kind),
                    size: 15,
                    color: item.id == detail.serviceId
                        ? colors.primary
                        : colors.onSurfaceVariant,
                  ),
                  Expanded(
                    child: Text('${item.name} (${item.kind.shortLabel})'),
                  ),
                  if (item.id == detail.serviceId)
                    Icon(Icons.check_rounded, size: 15, color: colors.primary),
                ],
              ),
            ),
        ] else ...[
          const PopupMenuDivider(),
          PopupMenuItem<String>(
            enabled: false,
            value: '__empty__',
            child: Text(
              'Aucun service backend configuré',
              style: theme.textTheme.bodySmall?.copyWith(
                fontStyle: FontStyle.italic,
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ],
      onSelected: (value) {
        final nextServiceId = value.isEmpty ? null : value;
        if (nextServiceId == detail.serviceId) return;
        _commit(
          node,
          node.type,
          detail.copyWith(
            serviceId: nextServiceId,
            clearServiceId: nextServiceId == null,
          ),
        );
      },
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 170),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(5),
            border: Border.all(color: borderColor),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 4,
              children: [
                Icon(icon, size: 11, color: fgColor),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: fgColor,
                    ),
                  ),
                ),
                if (canEdit) Icon(Icons.arrow_drop_down, size: 13, color: fgColor),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

enum _DomainLayerButtonStatus {
  /// Couche Domain absente (`totalItemsCount == 0`) : badge rouge persistant.
  missing,

  /// Modèle/contrat modifié côté Spec (`hasDrift == true`) : badge orange persistant.
  specModified,

  /// Couche Domain renseignée et alignée avec la Spec : visible au survol uniquement.
  normal,
}

class _DomainLayerHoverButton extends StatelessWidget {
  const _DomainLayerHoverButton({
    required this.count,
    required this.status,
    required this.onPressed,
    this.specDriftSummary,
    super.key,
  });

  final int count;
  final _DomainLayerButtonStatus status;
  final String? specDriftSummary;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDark = colors.brightness == Brightness.dark;
    final Color bgColor;
    final Color fgColor;
    final Color? borderColor;
    final String tooltipMessage;
    final summary = specDriftSummary?.trim() ?? '';

    switch (status) {
      case _DomainLayerButtonStatus.missing:
        bgColor = Colors.red.withValues(alpha: isDark ? 0.24 : 0.12);
        fgColor = isDark ? Colors.red.shade200 : Colors.red.shade800;
        borderColor = Colors.red.withValues(alpha: isDark ? 0.55 : 0.42);
        tooltipMessage = summary.isNotEmpty
            ? 'Couche Domain manquante · $summary\nCliquer pour ouvrir la Couche Domain'
            : 'Couche Domain manquante — cliquer pour la définir';
      case _DomainLayerButtonStatus.specModified:
        bgColor = Colors.orange.withValues(alpha: isDark ? 0.24 : 0.14);
        fgColor = isDark ? Colors.orange.shade200 : Colors.orange.shade900;
        borderColor = Colors.orange.withValues(alpha: isDark ? 0.55 : 0.45);
        tooltipMessage = summary.isNotEmpty
            ? 'Modifié par les Spec : $summary\nCliquer pour ouvrir la Couche Domain'
            : 'Modifié par les Spec — cliquer pour ouvrir la Couche Domain';
      case _DomainLayerButtonStatus.normal:
        bgColor = colors.secondaryContainer;
        fgColor = colors.onSecondaryContainer;
        borderColor = null;
        tooltipMessage = 'Ouvrir la Couche Domain';
    }

    return Tooltip(
      message: tooltipMessage,
      child: Material(
        color: bgColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: borderColor == null
              ? BorderSide.none
              : BorderSide(color: borderColor),
        ),
        child: InkWell(
          customBorder: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 4,
              children: [
                Icon(Icons.hexagon_outlined, size: 13, color: fgColor),
                Flexible(
                  child: Text(
                    count > 0 ? 'Couche Domain ($count)' : 'Couche Domain',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: fgColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ContractTitleTooltipCard extends StatelessWidget {
  const _ContractTitleTooltipCard({
    required this.node,
    required this.documentProvider,
    this.specDriftProvider,
  });

  final JsonNode node;
  final DomainContracts Function() documentProvider;
  final ContractSpecDrift? Function()? specDriftProvider;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = colors.brightness == Brightness.dark;
    final document = documentProvider();
    final liveNode = document.entryById(node.id) ?? node;
    final detail = document.details[liveNode.id] ?? ContractDetails.defaults;
    final spec = document.objects[liveNode.id];
    final description = spec?.description.trim() ?? '';
    final attrCount = spec?.totalAttributeCount ?? 0;
    final relCount = spec?.relations.length ?? 0;
    final isDomainEligible = HexagonalDomainLayerSpec.isEligibleType(
      liveNode.type,
    );
    final domainLayerCount = document.domainLayerFor(liveNode).totalItemsCount;
    final contractDrift = specDriftProvider?.call();
    final isSpecModified = contractDrift?.hasDrift ?? false;
    final typeColor = contractTypeColor(liveNode.type);
    final titleText = detail.title.trim().isEmpty
        ? 'Sans titre'
        : detail.title.trim();

    return Material(
      type: MaterialType.transparency,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 270, maxWidth: 400),
        child: Card(
          key: ValueKey('contract-title-tooltip-${liveNode.path}'),
          elevation: 8,
          shadowColor: colors.shadow.withValues(alpha: 0.35),
          color: colors.surfaceContainerHighest,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: typeColor.withValues(alpha: 0.55),
              width: 1.2,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: DefaultTextStyle(
              style:
                  theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurface,
                  ) ??
                  const TextStyle(fontSize: 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: typeColor.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: typeColor.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Icon(
                          Icons.data_object_rounded,
                          size: 16,
                          color: typeColor,
                        ),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              titleText,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: detail.title.trim().isEmpty
                                    ? colors.onSurfaceVariant
                                    : colors.onSurface,
                              ),
                            ),
                            Text(
                              liveNode.path,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colors.onSurfaceVariant,
                                fontFamily: 'monospace',
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        spacing: 4,
                        children: [
                          _ContractTooltipPill(
                            label: liveNode.type,
                            bgColor: typeColor,
                            fgColor: Colors.white,
                            borderColor: typeColor,
                          ),
                          _ContractTooltipPill(
                            label: 'v${detail.version}',
                            bgColor: colors.surfaceContainerLow,
                            fgColor: colors.onSurfaceVariant,
                            borderColor: colors.outlineVariant,
                          ),
                        ],
                      ),
                    ],
                  ),
                  if (description.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      description,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurface,
                      ),
                    ),
                  ],
                  const SizedBox(height: 9),
                  Wrap(
                    spacing: 5,
                    runSpacing: 5,
                    children: [
                      for (final stage in ContractStage.values)
                        Builder(
                          builder: (_) {
                            final isModified =
                                stage == ContractStage.delivery &&
                                document.isModifiedSinceDelivery(liveNode.id);
                            final status = isModified
                                ? ContractStatus.inProgress
                                : detail.states[stage] ??
                                      ContractStatus.pending;
                            final statusColor = contractStatusColor(
                              status,
                              colors,
                            );
                            return _ContractTooltipPill(
                              icon: contractStageIcons[stage],
                              label: isModified
                                  ? modifiedSinceDeliveryLabel
                                  : '${contractStageLabels[stage]} : ${contractStatusLabels[status]}',
                              bgColor: statusColor.withValues(alpha: 0.12),
                              fgColor: status == ContractStatus.pending
                                  ? colors.onSurfaceVariant
                                  : statusColor,
                              borderColor: statusColor.withValues(alpha: 0.35),
                            );
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      _ContractTooltipPill(
                        icon: Icons.list_alt_rounded,
                        label: '$attrCount attribut(s)',
                        bgColor: colors.surfaceContainerLow,
                        fgColor: colors.onSurface,
                        borderColor: colors.outlineVariant,
                      ),
                      if (relCount > 0)
                        _ContractTooltipPill(
                          icon: Icons.hub_outlined,
                          label: '$relCount relation(s)',
                          bgColor: colors.surfaceContainerLow,
                          fgColor: colors.onSurface,
                          borderColor: colors.outlineVariant,
                        ),
                      if (isDomainEligible)
                        _ContractTooltipPill(
                          icon: Icons.hexagon_outlined,
                          label: domainLayerCount == 0
                              ? 'Couche Domain : manquante'
                              : (isSpecModified
                                    ? 'Couche Domain : $domainLayerCount · Spec modifiée'
                                    : 'Couche Domain : $domainLayerCount'),
                          bgColor: domainLayerCount == 0
                              ? Colors.red.withValues(
                                  alpha: isDark ? 0.24 : 0.12,
                                )
                              : (isSpecModified
                                    ? Colors.orange.withValues(
                                        alpha: isDark ? 0.24 : 0.14,
                                      )
                                    : colors.secondaryContainer.withValues(
                                        alpha: 0.6,
                                      )),
                          fgColor: domainLayerCount == 0
                              ? (isDark
                                    ? Colors.red.shade200
                                    : Colors.red.shade800)
                              : (isSpecModified
                                    ? (isDark
                                          ? Colors.orange.shade200
                                          : Colors.orange.shade900)
                                    : colors.onSecondaryContainer),
                          borderColor: domainLayerCount == 0
                              ? Colors.red.withValues(
                                  alpha: isDark ? 0.55 : 0.42,
                                )
                              : (isSpecModified
                                    ? Colors.orange.withValues(
                                        alpha: isDark ? 0.55 : 0.45,
                                      )
                                    : colors.secondary.withValues(alpha: 0.35)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Cliquer pour modifier le titre, la version ou les statuts',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontStyle: FontStyle.italic,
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
}

class _ContractTooltipPill extends StatelessWidget {
  const _ContractTooltipPill({
    required this.label,
    required this.bgColor,
    required this.fgColor,
    required this.borderColor,
    this.icon,
  });

  final String label;
  final Color bgColor;
  final Color fgColor;
  final Color borderColor;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: borderColor),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            if (icon != null) Icon(icon, size: 12, color: fgColor),
            Text(
              label,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: fgColor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ContractForm extends StatefulWidget {
  const _ContractForm({
    required this.node,
    required this.details,
    this.backendServices = const <Microservice>[],
  });
  final JsonNode node;
  final ContractDetails details;
  final List<Microservice> backendServices;

  @override
  State<_ContractForm> createState() => _ContractFormState();
}

class _ContractFormState extends State<_ContractForm> {
  final _form = GlobalKey<FormState>();
  late String _type = widget.node.type;
  late String _title = widget.details.title;
  late String _version = widget.details.version;
  late String? _serviceId =
      widget.backendServices.any((s) => s.id == widget.details.serviceId)
      ? widget.details.serviceId
      : null;
  late final _states = Map.of(widget.details.states);

  @override
  Widget build(BuildContext context) => FormDialog(
    title: Text(widget.node.path),
    width: 640,
    content: Form(
      key: _form,
      child: Column(
        spacing: 12,
        mainAxisSize: MainAxisSize.min,
        children: [
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: _type,
            decoration: const InputDecoration(labelText: 'Type'),
            items: [
              for (final type in DomainContracts.types)
                DropdownMenuItem(value: type, child: Text(type)),
            ],
            onChanged: (value) => _type = value!,
          ),
          if (widget.backendServices.isNotEmpty)
            DropdownButtonFormField<String?>(
              isExpanded: true,
              key: const ValueKey('contract-form-service-dropdown'),
              initialValue: _serviceId,
              decoration: const InputDecoration(labelText: 'Service associé'),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('Domaine applicatif global (partagé)'),
                ),
                for (final svc in widget.backendServices)
                  DropdownMenuItem<String?>(
                    value: svc.id,
                    child: Text('${svc.name} (${svc.kind.shortLabel})'),
                  ),
              ],
              onChanged: (value) => setState(() => _serviceId = value),
            ),
          TextFormField(
            initialValue: _title,
            decoration: const InputDecoration(labelText: 'Titre'),
            onChanged: (value) => _title = value,
          ),
          TextFormField(
            initialValue: _version,
            decoration: const InputDecoration(labelText: 'Version'),
            validator: (s) =>
                ContractDetails.versionPattern.hasMatch(s?.trim() ?? '')
                ? null
                : 'Version attendue : x.y.z',
            onChanged: (value) => _version = value.trim(),
          ),
          for (final stage in ContractStage.values)
            DropdownButtonFormField<ContractStatus>(
              isExpanded: true,
              initialValue: _states[stage] ?? ContractStatus.pending,
              decoration: InputDecoration(
                labelText: contractStageLabels[stage],
                icon: Icon(contractStageIcons[stage]),
              ),
              items: [
                for (final status in ContractStatus.values)
                  DropdownMenuItem(
                    value: status,
                    child: Text(contractStatusLabels[status]!),
                  ),
              ],
              onChanged: (value) => _states[stage] = value!,
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Annuler'),
      ),
      FilledButton(
        onPressed: () {
          if (_form.currentState!.validate()) {
            Navigator.pop(context, (
              type: _type,
              details: ContractDetails(
                title: _title.trim(),
                version: _version,
                states: _states,
                specOrigin: widget.details.specOrigin,
                serviceId:
                    _serviceId ??
                    (widget.backendServices.isEmpty
                        ? widget.details.serviceId
                        : null),
              ),
            ));
          }
        },
        child: const Text('Enregistrer'),
      ),
    ],
  );
}
