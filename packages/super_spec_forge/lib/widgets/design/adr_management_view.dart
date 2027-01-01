/// Page « Décisions d’architecture (ADR) » de l'espace Design
/// ([AdrManagementView]), combinant un Architecte IA ADR à gauche et un
/// registre maître-détail MADR (portée transverse workspace + par domaine) à
/// droite, avec export Markdown et remplacement (`Supersedes`).
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shortid/shortid.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show VibeChatAttachment;

import '../../models/architecture_decision_record.dart';
import '../../models/build_tech_stack_profile.dart';
import '../../models/domain_catalog.dart';
import '../../models/spec_coherence_issue.dart';
import '../../services/exporters/adr_markdown_exporter.dart';
import '../../services/search/workspace_similarity_analyzer.dart';
import '../../services/spec_forge_controller.dart';
import '../workspace/hybrid_similarity_widgets.dart';
import '../spec_anomaly_dialog.dart';
import '../spec_chat_focus.dart';
import '../spec_forge_prism_scope.dart';
import '../spec_split_handle.dart';
import '../workspace/markdown_viewer_dialog.dart';
import 'adr_chat_pane.dart';

/// Couleur sémantique associée à un [AdrStatus].
Color adrStatusColor(AdrStatus status, ColorScheme colors) => switch (status) {
  AdrStatus.proposed => colors.tertiary,
  AdrStatus.accepted => Colors.green.shade700,
  AdrStatus.rejected => colors.error,
  AdrStatus.deprecated => colors.outline,
  AdrStatus.superseded => Colors.deepOrange.shade700,
};

/// Ouvre le formulaire d'édition ou de création d'un [ArchitectureDecisionRecord].
Future<ArchitectureDecisionRecord?> showAdrEditDialog(
  BuildContext context, {
  required DomainCatalog domainCatalog,
  required AdrCatalog adrCatalog,
  ArchitectureDecisionRecord? existing,
  AdrScope initialScope = AdrScope.workspace,
  String? initialDomainId,
  AdrKind initialKind = AdrKind.functional,
  ArchitectureDecisionRecord? superseding,
}) => showDialog<ArchitectureDecisionRecord>(
  context: context,
  builder: (_) => _AdrEditDialog(
    domainCatalog: domainCatalog,
    adrCatalog: adrCatalog,
    existing: existing,
    initialScope: initialScope,
    initialDomainId: initialDomainId,
    initialKind: initialKind,
    superseding: superseding,
  ),
);

/// Vue complète de gouvernance des Architecture Decision Records (ADR).
class AdrManagementView extends StatefulWidget {
  /// Nombre d'ADR affichés par page dans la liste paginée.
  static const int pageSize = 50;

  /// Crée la page ADR connectée à [controller].
  const AdrManagementView({
    required this.controller,
    this.initialDomainId,
    this.initialSelectedAdrId,
    this.initialSortOrder = AdrSortOrder.newestFirst,
    this.onBack,
    this.pickAttachments,
    this.pasteAttachments,
    this.hasClipboardMedia,
    this.pasteClipboardMedia,
    this.markdownViewerSurfaceBuilder,
    this.markdownBrowserLauncher,
    super.key,
  });

  /// Contrôleur principal.
  final SpecForgeController controller;

  /// Identifiant optionnel du domaine pré-filtré à l'ouverture (`null` = tous).
  final String? initialDomainId;

  /// Identifiant optionnel de la fiche ADR pré-sélectionnée.
  final String? initialSelectedAdrId;

  /// Ordre de tri initial de la liste des ADR (les plus récents d'abord par défaut).
  final AdrSortOrder initialSortOrder;

  /// Callback de retour à la rubrique du menu.
  final VoidCallback? onBack;

  /// Sélecteurs optionnels de pièces jointes et presse-papiers pour le chat IA.
  final Future<List<VibeChatAttachment>> Function()? pickAttachments;
  final Future<List<VibeChatAttachment>> Function()? pasteAttachments;
  final bool Function()? hasClipboardMedia;
  final Future<List<VibeChatAttachment>> Function()? pasteClipboardMedia;

  /// Substitut optionnel de la WebView dans le visualisateur Markdown (tests).
  final SpecMarkdownViewerSurfaceBuilder? markdownViewerSurfaceBuilder;

  /// Lanceur navigateur optionnel pour le visualisateur Markdown (tests).
  final SpecMarkdownBrowserLauncher? markdownBrowserLauncher;

  @override
  State<AdrManagementView> createState() => _AdrManagementViewState();
}

enum _AdrScopeFilter { all, workspace, domain }

class _AdrManagementViewState extends State<AdrManagementView> {
  static const double _defaultChatFraction = 0.35;
  static const double _defaultMasterWidth = 340.0;
  static const double _minMasterWidth = 230.0;
  static const double _minDetailWidth = 320.0;

  final GlobalKey _splitKey = GlobalKey();
  final GlobalKey _masterSplitKey = GlobalKey();
  final TextEditingController _searchCtrl = TextEditingController();
  double _chatFraction = _defaultChatFraction;
  double _dragOffset = SpecSplitHandle.width / 2;
  double _masterDragOffset = SpecSplitHandle.width / 2;

  _AdrScopeFilter _scopeFilter = _AdrScopeFilter.all;
  String? _domainFilterId;
  AdrKind? _kindFilter;
  AdrStatus? _statusFilter;
  AdrCategory? _categoryFilter;
  late AdrSortOrder _sortOrder;
  int _currentPage = 0;
  String? _selectedAdrId;
  String? _pendingPageSyncAdrId;
  String _searchQuery = '';
  late int _lastHandledAdrFocusRevision;

  AdrScope? get _effectiveScopeFilter => switch (_scopeFilter) {
    _AdrScopeFilter.all => null,
    _AdrScopeFilter.workspace => AdrScope.workspace,
    _AdrScopeFilter.domain => AdrScope.domain,
  };

  @override
  void initState() {
    super.initState();
    _sortOrder = widget.initialSortOrder;
    _selectedAdrId = widget.initialSelectedAdrId;
    _pendingPageSyncAdrId = widget.initialSelectedAdrId;
    _lastHandledAdrFocusRevision = widget.controller.adrFocusRevision;
    if (widget.initialDomainId != null &&
        widget.initialDomainId!.trim().isNotEmpty) {
      _scopeFilter = _AdrScopeFilter.domain;
      _domainFilterId = widget.initialDomainId!.trim();
    }
  }

  void _applyAiToolFocusIfNeeded(AdrCatalog adrCatalog) {
    final rev = widget.controller.adrFocusRevision;
    if (rev == _lastHandledAdrFocusRevision) return;
    _lastHandledAdrFocusRevision = rev;

    final aiScope = widget.controller.focusedAdrScope;
    _scopeFilter = switch (aiScope) {
      null => _AdrScopeFilter.all,
      AdrScope.workspace => _AdrScopeFilter.workspace,
      AdrScope.domain => _AdrScopeFilter.domain,
    };
    _domainFilterId = widget.controller.focusedAdrDomainId;
    _kindFilter = widget.controller.focusedAdrKind;
    _statusFilter = widget.controller.focusedAdrStatus;
    _categoryFilter = widget.controller.focusedAdrCategory;

    final aiAdrId = widget.controller.focusedAdrId;
    if (aiAdrId != null) {
      _selectedAdrId = aiAdrId;
      _pendingPageSyncAdrId = aiAdrId;
      final target = adrCatalog.recordById(aiAdrId);
      if (target != null) {
        if (_scopeFilter == _AdrScopeFilter.workspace &&
            target.scope != AdrScope.workspace) {
          _scopeFilter = _AdrScopeFilter.all;
        } else if (_scopeFilter == _AdrScopeFilter.domain &&
            (target.scope != AdrScope.domain ||
                (_domainFilterId != null &&
                    _domainFilterId != target.domainId))) {
          _scopeFilter = _AdrScopeFilter.all;
          _domainFilterId = null;
        }
        if (_kindFilter != null && target.kind != _kindFilter) {
          _kindFilter = null;
        }
        if (_statusFilter != null && target.status != _statusFilter) {
          _statusFilter = null;
        }
        if (_categoryFilter != null && target.category != _categoryFilter) {
          _categoryFilter = null;
        }
        if (_searchQuery.trim().isNotEmpty &&
            !target.matchesQuery(_searchQuery)) {
          _searchQuery = '';
          _searchCtrl.clear();
        }
      }
    }
  }

  @override
  void didUpdateWidget(covariant AdrManagementView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialSelectedAdrId != oldWidget.initialSelectedAdrId &&
        widget.initialSelectedAdrId != null) {
      _selectedAdrId = widget.initialSelectedAdrId;
      _pendingPageSyncAdrId = widget.initialSelectedAdrId;
    }
  }

  void _selectAdrAndSyncPage(String adrId) {
    _selectedAdrId = adrId;
    _pendingPageSyncAdrId = adrId;
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  FunctionalDomain? _focusedDomain(DomainCatalog catalog) {
    if (_scopeFilter != _AdrScopeFilter.domain || _domainFilterId == null) {
      return null;
    }
    return catalog.domains.where((d) => d.id == _domainFilterId).firstOrNull;
  }

  bool _isInScope(ArchitectureDecisionRecord adr) => switch (_scopeFilter) {
    _AdrScopeFilter.all => true,
    _AdrScopeFilter.workspace => adr.scope == AdrScope.workspace,
    _AdrScopeFilter.domain =>
      adr.scope == AdrScope.domain &&
          (_domainFilterId == null ||
              _domainFilterId!.isEmpty ||
              adr.domainId == _domainFilterId),
  };

  List<ArchitectureDecisionRecord> _filteredRecords(
    Iterable<ArchitectureDecisionRecord> scopedRecords,
  ) {
    final list =
        scopedRecords.where((adr) {
          if (_kindFilter != null && adr.kind != _kindFilter) return false;
          if (_statusFilter != null && adr.status != _statusFilter) {
            return false;
          }
          if (_categoryFilter != null && adr.category != _categoryFilter) {
            return false;
          }
          if (_searchQuery.trim().isNotEmpty &&
              !adr.matchesQuery(_searchQuery)) {
            return false;
          }
          return true;
        }).toList()..sort(
          (a, b) =>
              ArchitectureDecisionRecord.compareBySortOrder(a, b, _sortOrder),
        );
    return list;
  }

  Future<void> _createOrEditAdr(
    BuildContext context, {
    ArchitectureDecisionRecord? existing,
    ArchitectureDecisionRecord? superseding,
  }) async {
    final domainCatalog = widget.controller.domainCatalog;
    final adrCatalog = widget.controller.adrCatalog;
    final defaultScope =
        _scopeFilter == _AdrScopeFilter.domain &&
            _domainFilterId != null &&
            domainCatalog.domains.any((d) => d.id == _domainFilterId)
        ? AdrScope.domain
        : AdrScope.workspace;

    final result = await showAdrEditDialog(
      context,
      domainCatalog: domainCatalog,
      adrCatalog: adrCatalog,
      existing: existing,
      initialScope: superseding?.scope ?? defaultScope,
      initialDomainId: superseding?.domainId ?? _domainFilterId,
      initialKind: superseding?.kind ?? _kindFilter ?? AdrKind.functional,
      superseding: superseding,
    );
    if (result == null || !mounted) return;
    try {
      final saved = await widget.controller.upsertAdr(result);
      if (!mounted) return;
      setState(() => _selectAdrAndSyncPage(saved.id));
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(this.context)?.showSnackBar(
        SnackBar(
          content: Text(error is FormatException ? error.message : '$error'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _acceptAdr(ArchitectureDecisionRecord adr) async {
    try {
      await widget.controller.upsertAdr(
        adr.copyWith(
          status: AdrStatus.accepted,
          decidedAt: adr.decidedAt ?? DateTime.now().toUtc(),
        ),
      );
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text('$error')));
    }
  }

  Future<void> _deleteAdr(
    BuildContext context,
    ArchitectureDecisionRecord adr,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer l’ADR'),
        content: Text(
          'Supprimer définitivement ${adr.code} — « ${adr.title} » ?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            key: const ValueKey('adr-confirm-delete-btn'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await widget.controller.deleteAdr(adr.id);
    if (mounted && _selectedAdrId == adr.id) {
      setState(() => _selectedAdrId = null);
    }
  }

  Future<void> _exportMarkdown(BuildContext context) async {
    try {
      final result = await widget.controller.exportAdrsMarkdown();
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(this.context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              '${result.exportedFiles.length} ADR exporté(s) + README.md dans ${result.outputDirectory.path}',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(this.context)
          ?.showSnackBar(SnackBar(content: Text('Erreur d’export : $error')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      key: const ValueKey('adr-management-view'),
      listenable: widget.controller,
      builder: (context, _) {
        final domainCatalog = widget.controller.domainCatalog;
        final adrCatalog = widget.controller.adrCatalog;
        _applyAiToolFocusIfNeeded(adrCatalog);
        final scopedRecords = adrCatalog.records.where(_isInScope);
        final filtered = _filteredRecords(scopedRecords);
        if (_pendingPageSyncAdrId != null) {
          final syncIdx = filtered.indexWhere(
            (r) => r.id == _pendingPageSyncAdrId,
          );
          if (syncIdx >= 0) {
            _currentPage = syncIdx ~/ AdrManagementView.pageSize;
          }
          _pendingPageSyncAdrId = null;
        }
        final totalPages = filtered.isEmpty
            ? 1
            : ((filtered.length - 1) ~/ AdrManagementView.pageSize) + 1;
        final effectivePage = _currentPage.clamp(0, totalPages - 1);
        final startIndex = effectivePage * AdrManagementView.pageSize;
        final endIndex = (startIndex + AdrManagementView.pageSize).clamp(
          0,
          filtered.length,
        );
        final pageRecords = filtered.isEmpty
            ? const <ArchitectureDecisionRecord>[]
            : filtered.sublist(startIndex, endIndex);
        final selected =
            filtered.where((r) => r.id == _selectedAdrId).firstOrNull ??
            adrCatalog.recordById(_selectedAdrId) ??
            pageRecords.firstOrNull;
        final focusedDomain = _focusedDomain(domainCatalog);

        widget.controller.focusAdr(
          adrId: selected?.id,
          updateAdrId: true,
          scope: _effectiveScopeFilter,
          updateScope: true,
          domainId: focusedDomain?.id,
          updateDomainId: true,
          kind: _kindFilter,
          updateKind: true,
          status: _statusFilter,
          updateStatus: true,
          category: _categoryFilter,
          updateCategory: true,
          searchQuery: _searchQuery,
          updateSearchQuery: true,
          notify: false,
        );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(context, adrCatalog, domainCatalog),
            const Divider(height: 1),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final totalWidth = constraints.maxWidth;
                  final collapsed = _chatFraction <= 0;
                  final chatWidth = collapsed
                      ? 44.0
                      : (totalWidth * _chatFraction).clamp(260.0, 560.0);
                  final split = SpecChatSplitRow(
                    key: _splitKey,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        width: chatWidth,
                        child: collapsed
                            ? _buildCollapsedChatRail(context)
                            : AdrChatPane(
                                controller: widget.controller,
                                focusedDomain: focusedDomain,
                                selectedAdr: selected,
                                activeScopeFilter: _effectiveScopeFilter,
                                hasExplicitScopeFilter: true,
                                activeKindFilter: _kindFilter,
                                hasExplicitKindFilter: true,
                                activeStatusFilter: _statusFilter,
                                hasExplicitStatusFilter: true,
                                activeCategoryFilter: _categoryFilter,
                                hasExplicitCategoryFilter: true,
                                activeSearchQuery: _searchQuery,
                                onCollapse: () =>
                                    setState(() => _chatFraction = 0),
                                pickAttachments: widget.pickAttachments,
                                pasteAttachments: widget.pasteAttachments,
                                hasClipboardMedia: widget.hasClipboardMedia,
                                pasteClipboardMedia: widget.pasteClipboardMedia,
                              ),
                      ),
                      if (!collapsed)
                        SpecSplitHandle(
                          onHorizontalDragDown: (details) {
                            final box =
                                _splitKey.currentContext?.findRenderObject()
                                    as RenderBox?;
                            if (box == null) return;
                            final localX = box
                                .globalToLocal(details.globalPosition)
                                .dx;
                            _dragOffset = (localX - chatWidth).clamp(
                              0.0,
                              SpecSplitHandle.width,
                            );
                          },
                          onHorizontalDragUpdate: (details) {
                            final box =
                                _splitKey.currentContext?.findRenderObject()
                                    as RenderBox?;
                            if (box == null || totalWidth <= 0) return;
                            final localX = box
                                .globalToLocal(details.globalPosition)
                                .dx;
                            final nextFraction =
                                (localX - _dragOffset) / totalWidth;
                            setState(() {
                              _chatFraction = nextFraction.clamp(0.18, 0.55);
                            });
                          },
                          onDoubleTap: () => setState(
                            () => _chatFraction = _defaultChatFraction,
                          ),
                        )
                      else
                        const VerticalDivider(width: 1),
                      Expanded(
                        child: _buildWorkspace(
                          context,
                          adrCatalog,
                          domainCatalog,
                          filtered,
                          pageRecords,
                          selected,
                          currentPage: effectivePage,
                          totalPages: totalPages,
                          startIndex: startIndex,
                          endIndex: endIndex,
                        ),
                      ),
                    ],
                  );
                  return SpecChatFocusScope(
                    scopeId: (
                      widget.controller.workspaceDirectory.path,
                      widget.controller.project?.id,
                      _scopeFilter,
                      _scopeFilter == _AdrScopeFilter.domain
                          ? _domainFilterId
                          : null,
                    ),
                    items: {
                      for (final adr in scopedRecords)
                        adr.id: '${adr.code} — ${adr.title}',
                    },
                    child: split,
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildCollapsedChatRail(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      color: colors.surfaceContainerLow,
      child: Column(
        children: [
          const SizedBox(height: 8),
          IconButton(
            key: const ValueKey('adr-chat-expand'),
            tooltip: 'Afficher l’Architecte IA ADR',
            icon: const Icon(Icons.chevron_right_rounded),
            onPressed: () =>
                setState(() => _chatFraction = _defaultChatFraction),
          ),
          const SizedBox(height: 8),
          Icon(Icons.gavel_rounded, size: 18, color: colors.primary),
        ],
      ),
    );
  }

  Widget _buildHeader(
    BuildContext context,
    AdrCatalog adrCatalog,
    DomainCatalog domainCatalog,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final acceptedCount = adrCatalog.records
        .where((r) => r.status == AdrStatus.accepted)
        .length;
    final proposedCount = adrCatalog.records
        .where((r) => r.status == AdrStatus.proposed)
        .length;

    return Container(
      color: colors.surfaceContainerLow,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.gavel_rounded, size: 22, color: colors.primary),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Décisions d’architecture (ADR)',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '${adrCatalog.records.length} fiche(s) · '
                    '$acceptedCount accepté(s) · $proposedCount proposé(s)',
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
              SegmentedButton<_AdrScopeFilter>(
                key: const ValueKey('adr-scope-filter'),
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: _AdrScopeFilter.all,
                    label: Text('Tous'),
                  ),
                  ButtonSegment(
                    value: _AdrScopeFilter.workspace,
                    label: Text('Transverse'),
                  ),
                  ButtonSegment(
                    value: _AdrScopeFilter.domain,
                    label: Text('Domaine applicatif'),
                  ),
                ],
                selected: {_scopeFilter},
                onSelectionChanged: (next) {
                  setState(() {
                    _scopeFilter = next.first;
                    _currentPage = 0;
                    if (_scopeFilter == _AdrScopeFilter.domain &&
                        _domainFilterId == null) {
                      _domainFilterId =
                          widget.controller.activeDesignDomainId ??
                          domainCatalog.domains.firstOrNull?.id;
                    }
                  });
                },
              ),
              if (_scopeFilter == _AdrScopeFilter.domain)
                SizedBox(
                  width: 210,
                  child: DropdownButtonFormField<String?>(
                    key: const ValueKey('adr-domain-filter-dropdown'),
                    isExpanded: true,
                    isDense: true,
                    initialValue:
                        domainCatalog.domains.any(
                          (d) => d.id == _domainFilterId,
                        )
                        ? _domainFilterId
                        : null,
                    decoration: const InputDecoration(
                      labelText: 'Domaine applicatif',
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('Tous les domaines applicatifs'),
                      ),
                      for (final d in domainCatalog.domains)
                        DropdownMenuItem<String?>(
                          value: d.id,
                          child: Text(d.name, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (next) {
                      setState(() {
                        _domainFilterId = next;
                        _currentPage = 0;
                      });
                      if (next != null) {
                        widget.controller.setActiveDesignDomainId(next);
                      }
                    },
                  ),
                ),
              OutlinedButton.icon(
                key: const ValueKey('adr-preview-index-btn'),
                onPressed: adrCatalog.isEmpty
                    ? null
                    : () => showSpecMarkdownViewerDialog(
                        context,
                        markdown: AdrMarkdownExporter.formatIndexMarkdown(
                          adrCatalog,
                          domainCatalog: domainCatalog,
                        ),
                        title: 'Registre ADR (Index)',
                        filenameStem: 'adr_index',
                        surfaceBuilder: widget.markdownViewerSurfaceBuilder,
                        openInBrowser: widget.markdownBrowserLauncher,
                      ),
                icon: const Icon(Icons.menu_book_outlined, size: 17),
                label: const Text('Index'),
              ),
              OutlinedButton.icon(
                key: const ValueKey('adr-export-md-btn'),
                onPressed: adrCatalog.isEmpty
                    ? null
                    : () => _exportMarkdown(context),
                icon: const Icon(Icons.download_outlined, size: 17),
                label: const Text('Exporter docs/adr'),
              ),
              FilledButton.icon(
                key: const ValueKey('adr-add-btn'),
                onPressed: SpecForgePrismScope.of(context).canEdit
                    ? () => _createOrEditAdr(context)
                    : null,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Nouvel ADR'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildWorkspace(
    BuildContext context,
    AdrCatalog adrCatalog,
    DomainCatalog domainCatalog,
    List<ArchitectureDecisionRecord> filtered,
    List<ArchitectureDecisionRecord> pageRecords,
    ArchitectureDecisionRecord? selected, {
    required int currentPage,
    required int totalPages,
    required int startIndex,
    required int endIndex,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
          child: Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 245,
                child: TextField(
                  key: const ValueKey('adr-search-field'),
                  controller: _searchCtrl,
                  decoration: InputDecoration(
                    hintText: 'Rechercher ADR-xxxx, titre, tag…',
                    prefixIcon: const Icon(Icons.search_rounded, size: 18),
                    isDense: true,
                    border: const OutlineInputBorder(),
                    suffixIcon: _searchQuery.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 16),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() {
                                _searchQuery = '';
                                _currentPage = 0;
                              });
                            },
                          ),
                  ),
                  onChanged: (v) => setState(() {
                    _searchQuery = v;
                    _currentPage = 0;
                  }),
                ),
              ),
              SizedBox(
                width: 195,
                child: DropdownButtonFormField<AdrSortOrder>(
                  key: const ValueKey('adr-sort-dropdown'),
                  isExpanded: true,
                  isDense: true,
                  initialValue: _sortOrder,
                  decoration: const InputDecoration(
                    labelText: 'Tri',
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                  ),
                  items: [
                    for (final order in AdrSortOrder.values)
                      DropdownMenuItem<AdrSortOrder>(
                        value: order,
                        child: Text(
                          order.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (next) {
                    if (next != null) {
                      setState(() {
                        _sortOrder = next;
                        _currentPage = 0;
                      });
                    }
                  },
                ),
              ),
              SizedBox(
                width: 165,
                child: DropdownButtonFormField<AdrKind?>(
                  key: const ValueKey('adr-kind-filter'),
                  isExpanded: true,
                  isDense: true,
                  initialValue: _kindFilter,
                  decoration: const InputDecoration(
                    labelText: 'Nature',
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                  ),
                  items: [
                    const DropdownMenuItem<AdrKind?>(
                      value: null,
                      child: Text('Toutes natures'),
                    ),
                    for (final k in AdrKind.values)
                      DropdownMenuItem<AdrKind?>(
                        value: k,
                        child: Text(k.label),
                      ),
                  ],
                  onChanged: (next) => setState(() {
                    _kindFilter = next;
                    _currentPage = 0;
                  }),
                ),
              ),
              SizedBox(
                width: 170,
                child: DropdownButtonFormField<AdrStatus?>(
                  key: const ValueKey('adr-status-filter'),
                  isExpanded: true,
                  isDense: true,
                  initialValue: _statusFilter,
                  decoration: const InputDecoration(
                    labelText: 'Statut',
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                  ),
                  items: [
                    const DropdownMenuItem<AdrStatus?>(
                      value: null,
                      child: Text('Tous les statuts'),
                    ),
                    for (final s in AdrStatus.values)
                      DropdownMenuItem<AdrStatus?>(
                        value: s,
                        child: Text(s.label),
                      ),
                  ],
                  onChanged: (next) => setState(() {
                    _statusFilter = next;
                    _currentPage = 0;
                  }),
                ),
              ),
              SizedBox(
                width: 195,
                child: DropdownButtonFormField<AdrCategory?>(
                  key: const ValueKey('adr-category-filter'),
                  isExpanded: true,
                  isDense: true,
                  initialValue: _categoryFilter,
                  decoration: const InputDecoration(
                    labelText: 'Catégorie',
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                  ),
                  items: [
                    const DropdownMenuItem<AdrCategory?>(
                      value: null,
                      child: Text('Toutes catégories'),
                    ),
                    for (final c in AdrCategory.values)
                      DropdownMenuItem<AdrCategory?>(
                        value: c,
                        child: Text(c.label),
                      ),
                  ],
                  onChanged: (next) => setState(() {
                    _categoryFilter = next;
                    _currentPage = 0;
                  }),
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              const dividerWidth = SpecSplitHandle.width;
              final availableWidth =
                  (constraints.maxWidth - dividerWidth).clamp(
                    0.0,
                    double.infinity,
                  );
              final double minMasterWidth;
              final double maxMasterWidth;
              if (availableWidth <= _minMasterWidth + _minDetailWidth) {
                minMasterWidth = availableWidth * 0.25;
                maxMasterWidth = availableWidth * 0.65;
              } else {
                minMasterWidth = _minMasterWidth;
                maxMasterWidth = availableWidth - _minDetailWidth;
              }
              final storedWidth =
                  widget.controller.panelWidth(
                    SpecForgeController.adrMasterPanelKey,
                  ) ??
                  _defaultMasterWidth;
              final masterWidth = storedWidth
                  .clamp(minMasterWidth, maxMasterWidth)
                  .toDouble();

              return Row(
                key: _masterSplitKey,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    key: const ValueKey('adr-master-pane'),
                    width: masterWidth,
                    child: Container(
                      color: colors.surfaceContainerLow.withValues(alpha: 0.4),
                      child: filtered.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(20),
                                child: Text(
                                  adrCatalog.isEmpty
                                      ? 'Aucun ADR enregistré.\nUtilisez « Nouvel ADR » ou l’Architecte IA à gauche.'
                                      : 'Aucun ADR ne correspond aux filtres actifs.',
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: colors.onSurfaceVariant,
                                      ),
                                ),
                              ),
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(
                                  child: KeyedSubtree(
                                    key: const ValueKey('adr-list'),
                                    child: ListView.builder(
                                      key: ValueKey(
                                        'adr-list-page-$currentPage',
                                      ),
                                      padding: const EdgeInsets.all(8),
                                      itemCount: pageRecords.length,
                                      itemBuilder: (context, index) {
                                        final adr = pageRecords[index];
                                        return _buildAdrListTile(
                                          context,
                                          adr,
                                          domainCatalog,
                                          selected?.id == adr.id,
                                        );
                                      },
                                    ),
                                  ),
                                ),
                                _buildPaginationBar(
                                  context,
                                  totalCount: filtered.length,
                                  currentPage: currentPage,
                                  totalPages: totalPages,
                                  startIndex: startIndex,
                                  endIndex: endIndex,
                                ),
                              ],
                            ),
                    ),
                  ),
                  SpecSplitHandle(
                    key: const ValueKey('adr-master-split-handle'),
                    onDoubleTap: () => setState(() {
                      unawaited(
                        widget.controller.clearPanelWidth(
                          SpecForgeController.adrMasterPanelKey,
                        ),
                      );
                    }),
                    onHorizontalDragDown: (details) {
                      final box =
                          _masterSplitKey.currentContext?.findRenderObject()
                              as RenderBox?;
                      if (box != null) {
                        final localX = box
                            .globalToLocal(details.globalPosition)
                            .dx;
                        _masterDragOffset = (localX - masterWidth).clamp(
                          0.0,
                          SpecSplitHandle.width,
                        );
                      } else {
                        _masterDragOffset = SpecSplitHandle.width / 2;
                      }
                    },
                    onHorizontalDragUpdate: (details) {
                      final box =
                          _masterSplitKey.currentContext?.findRenderObject()
                              as RenderBox?;
                      if (box == null || availableWidth <= 0) return;
                      final localX = box
                          .globalToLocal(details.globalPosition)
                          .dx;
                      final nextWidth = (localX - _masterDragOffset)
                          .clamp(minMasterWidth, maxMasterWidth)
                          .toDouble();
                      setState(() {
                        widget.controller.setPanelWidth(
                          SpecForgeController.adrMasterPanelKey,
                          nextWidth,
                        );
                      });
                    },
                    onHorizontalDragEnd: (_) =>
                        unawaited(widget.controller.persistPanelWidths()),
                  ),
                  Expanded(
                    child: selected == null
                        ? Center(
                            child: Text(
                              'Sélectionnez ou créez un ADR pour consulter ses détails.',
                              style: Theme.of(context).textTheme.bodyLarge
                                  ?.copyWith(color: colors.onSurfaceVariant),
                            ),
                          )
                        : _buildAdrDetail(
                            context,
                            adrCatalog,
                            domainCatalog,
                            selected,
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

  Widget _buildPaginationBar(
    BuildContext context, {
    required int totalCount,
    required int currentPage,
    required int totalPages,
    required int startIndex,
    required int endIndex,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final canPrev = currentPage > 0;
    final canNext = currentPage < totalPages - 1;

    const compactButtonStyle = ButtonStyle(
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );

    return Container(
      key: const ValueKey('adr-pagination-bar'),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border(top: BorderSide(color: colors.outlineVariant)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '${startIndex + 1}–$endIndex sur $totalCount',
              key: const ValueKey('adr-pagination-range'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
          IconButton(
            key: const ValueKey('adr-page-first-btn'),
            tooltip: 'Première page',
            style: compactButtonStyle,
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints.tightFor(width: 28, height: 28),
            padding: EdgeInsets.zero,
            iconSize: 18,
            onPressed: canPrev ? () => setState(() => _currentPage = 0) : null,
            icon: const Icon(Icons.first_page_rounded),
          ),
          IconButton(
            key: const ValueKey('adr-page-prev-btn'),
            tooltip: 'Page précédente',
            style: compactButtonStyle,
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints.tightFor(width: 28, height: 28),
            padding: EdgeInsets.zero,
            iconSize: 18,
            onPressed: canPrev
                ? () => setState(() => _currentPage = currentPage - 1)
                : null,
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              '${currentPage + 1} / $totalPages',
              key: const ValueKey('adr-pagination-page'),
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          IconButton(
            key: const ValueKey('adr-page-next-btn'),
            tooltip: 'Page suivante',
            style: compactButtonStyle,
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints.tightFor(width: 28, height: 28),
            padding: EdgeInsets.zero,
            iconSize: 18,
            onPressed: canNext
                ? () => setState(() => _currentPage = currentPage + 1)
                : null,
            icon: const Icon(Icons.chevron_right_rounded),
          ),
          IconButton(
            key: const ValueKey('adr-page-last-btn'),
            tooltip: 'Dernière page',
            style: compactButtonStyle,
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints.tightFor(width: 28, height: 28),
            padding: EdgeInsets.zero,
            iconSize: 18,
            onPressed: canNext
                ? () => setState(() => _currentPage = totalPages - 1)
                : null,
            icon: const Icon(Icons.last_page_rounded),
          ),
        ],
      ),
    );
  }

  Widget _buildAdrListTile(
    BuildContext context,
    ArchitectureDecisionRecord adr,
    DomainCatalog domainCatalog,
    bool isSelected,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final statusColor = adrStatusColor(adr.status, colors);
    final domain = adr.domainId == null
        ? null
        : domainCatalog.domains.where((d) => d.id == adr.domainId).firstOrNull;
    final scopeBadge = adr.scope == AdrScope.workspace
        ? 'Transverse'
        : (domain?.domainCode ?? adr.domainId ?? 'Domaine applicatif');
    final stack = adr.techStackId == null
        ? null
        : domainCatalog.techStacks
              .where((s) => s.id == adr.techStackId)
              .firstOrNull;
    final dateLabel = adr.referenceDate?.toIso8601String().substring(0, 10);
    final kindSummary = [
      adr.kind.label,
      if (adr.kind == AdrKind.build && stack != null) stack.code,
      if (adr.kind == AdrKind.build && adr.buildLayers.isNotEmpty)
        '${adr.buildLayers.length} couche(s)',
      adr.category.label,
      ?dateLabel,
    ].join(' · ');

    return Card(
      key: ValueKey('adr-item-${adr.id}'),
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 6),
      color: isSelected
          ? colors.secondaryContainer.withValues(alpha: 0.65)
          : colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: isSelected ? colors.primary : colors.outlineVariant,
          width: isSelected ? 1.4 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => setState(() => _selectedAdrId = adr.id),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 6,
            children: [
              Row(
                spacing: 8,
                children: [
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '${adr.code} · ${adr.status.label}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: statusColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  Flexible(
                    child: Text(
                      scopeBadge,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.end,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                  SpecChatFocusToggle(itemId: adr.id),
                ],
              ),
              Text(
                adr.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                kindSummary,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAdrDetail(
    BuildContext context,
    AdrCatalog adrCatalog,
    DomainCatalog domainCatalog,
    ArchitectureDecisionRecord adr,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final statusColor = adrStatusColor(adr.status, colors);
    final domain = adr.domainId == null
        ? null
        : domainCatalog.domains.where((d) => d.id == adr.domainId).firstOrNull;
    final successor = adrCatalog.recordById(adr.supersededById);
    final markdown = AdrMarkdownExporter.formatAdrMarkdown(
      adr,
      domainCatalog: domainCatalog,
      adrCatalog: adrCatalog,
    );

    return ListView(
      key: ValueKey('adr-detail-${adr.id}'),
      padding: const EdgeInsets.all(20),
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Chip(
                      label: Text(adr.code),
                      visualDensity: VisualDensity.compact,
                    ),
                    Chip(
                      backgroundColor: statusColor.withValues(alpha: 0.14),
                      label: Text(
                        adr.status.label,
                        style: TextStyle(
                          color: statusColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                    Chip(
                      avatar: Icon(
                        adr.kind == AdrKind.build
                            ? Icons.build_outlined
                            : Icons.account_tree_outlined,
                        size: 15,
                      ),
                      label: Text(adr.kind.label),
                      visualDensity: VisualDensity.compact,
                    ),
                    Chip(
                      label: Text(
                        adr.scope == AdrScope.workspace
                            ? 'Transverse (Workspace)'
                            : 'Domaine applicatif : ${domain?.name ?? adr.domainId ?? ''}',
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                    Chip(
                      label: Text(adr.category.label),
                      visualDensity: VisualDensity.compact,
                    ),
                    if (adr.reviewDate != null)
                      adr.isReviewOverdue()
                          ? ActionChip(
                              key: ValueKey(
                                'adr-overdue-review-badge-${adr.id}',
                              ),
                              avatar: Icon(
                                Icons.warning_amber_rounded,
                                size: 16,
                                color: colors.error,
                              ),
                              backgroundColor: colors.errorContainer.withValues(
                                alpha: 0.45,
                              ),
                              tooltip:
                                  'Échéance de révision dépassée — cliquer pour détails',
                              label: Text(
                                'Révision : ${adr.reviewDate!.toIso8601String().substring(0, 10)}',
                                style: TextStyle(
                                  color: colors.onErrorContainer,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              visualDensity: VisualDensity.compact,
                              onPressed: () {
                                final dueStr = adr.reviewDate!
                                    .toIso8601String()
                                    .substring(0, 10);
                                showSpecAnomalyDialog(
                                  context,
                                  title:
                                      'Échéance de révision ADR dépassée — ${adr.code}',
                                  subtitle: adr.title,
                                  items: <SpecAnomalyCauseItem>[
                                    SpecAnomalyCauseItem(
                                      code: adr.code,
                                      title:
                                          'Date de révision fixée au $dueStr dépassée',
                                      description:
                                          'La décision d’architecture « ${adr.code} — ${adr.title} » '
                                          '(statut : ${adr.status.label}) devait être réévaluée le $dueStr.',
                                      suggestion:
                                          'Réexaminez les hypothèses techniques de cet ADR puis mettez à jour sa date de révision ou remplacez-le par un nouvel ADR.',
                                      severity: CoherenceSeverity.warning,
                                    ),
                                  ],
                                );
                              },
                            )
                          : Chip(
                              avatar: Icon(
                                Icons.event_repeat_rounded,
                                size: 16,
                                color: colors.onSurfaceVariant,
                              ),
                              label: Text(
                                'Révision : ${adr.reviewDate!.toIso8601String().substring(0, 10)}',
                              ),
                              visualDensity: VisualDensity.compact,
                            ),
                  ],
                ),
                Text(
                  adr.title,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (SpecForgePrismScope.of(context).canEdit &&
                    adr.status == AdrStatus.proposed)
                  FilledButton.tonalIcon(
                    key: const ValueKey('adr-accept-btn'),
                    onPressed: () => _acceptAdr(adr),
                    icon: const Icon(Icons.check_circle_outline, size: 17),
                    label: const Text('Accepter'),
                  ),
                if (SpecForgePrismScope.of(context).canEdit &&
                    (adr.status == AdrStatus.accepted ||
                        adr.status == AdrStatus.proposed))
                  OutlinedButton.icon(
                    key: const ValueKey('adr-supersede-btn'),
                    onPressed: () =>
                        _createOrEditAdr(context, superseding: adr),
                    icon: const Icon(Icons.swap_horiz_rounded, size: 17),
                    label: const Text('Remplacer'),
                  ),
                IconButton(
                  key: const ValueKey('adr-preview-md-btn'),
                  tooltip: 'Aperçu Markdown MADR',
                  onPressed: () => showSpecMarkdownViewerDialog(
                    context,
                    markdown: markdown,
                    title: '${adr.code} — ${adr.title}',
                    filenameStem: adr.code.toLowerCase(),
                    surfaceBuilder: widget.markdownViewerSurfaceBuilder,
                    openInBrowser: widget.markdownBrowserLauncher,
                  ),
                  icon: const Icon(Icons.visibility_outlined),
                ),
                IconButton(
                  key: const ValueKey('adr-copy-md-btn'),
                  tooltip: 'Copier le Markdown',
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: markdown));
                    ScaffoldMessenger.maybeOf(context)
                      ?..hideCurrentSnackBar()
                      ..showSnackBar(
                        SnackBar(
                          content: Text('${adr.code} copié en Markdown.'),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                  },
                  icon: const Icon(Icons.copy_all_outlined),
                ),
                IconButton(
                  key: const ValueKey('adr-edit-btn'),
                  tooltip: 'Modifier',
                  onPressed: SpecForgePrismScope.of(context).canEdit
                      ? () => _createOrEditAdr(context, existing: adr)
                      : null,
                  icon: const Icon(Icons.edit_outlined),
                ),
                IconButton(
                  key: const ValueKey('adr-delete-btn'),
                  tooltip: 'Supprimer',
                  onPressed: SpecForgePrismScope.of(context).canEdit
                      ? () => _deleteAdr(context, adr)
                      : null,
                  icon: const Icon(Icons.delete_outline_rounded),
                ),
              ],
            ),
          ],
        ),
        if (adr.isReviewOverdue()) ...[
          const SizedBox(height: 12),
          Card(
            key: const ValueKey('adr-review-overdue-banner'),
            color: colors.tertiaryContainer.withValues(alpha: 0.6),
            elevation: 0,
            child: ListTile(
              leading: Icon(Icons.schedule_rounded, color: colors.tertiary),
              title: Text(
                'Date de révision dépassée (${adr.reviewDate!.toIso8601String().substring(0, 10)})',
              ),
              subtitle: adr.reviewTrigger.isEmpty
                  ? null
                  : Text('Critère : ${adr.reviewTrigger}'),
            ),
          ),
        ],
        if (successor != null) ...[
          const SizedBox(height: 12),
          Card(
            color: colors.errorContainer.withValues(alpha: 0.4),
            elevation: 0,
            child: ListTile(
              leading: const Icon(Icons.info_outline_rounded),
              title: Text(
                'Cet ADR a été remplacé par ${successor.code} — ${successor.title}',
              ),
              trailing: TextButton(
                onPressed: () =>
                    setState(() => _selectAdrAndSyncPage(successor.id)),
                child: const Text('Voir le successeur'),
              ),
            ),
          ),
        ],
        if (adr.supersedesIds.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            children: [
              for (final prevId in adr.supersedesIds)
                ActionChip(
                  avatar: const Icon(Icons.history_rounded, size: 16),
                  label: Text(
                    'Remplace ${adrCatalog.recordById(prevId)?.code ?? prevId}',
                  ),
                  onPressed: adrCatalog.recordById(prevId) == null
                      ? null
                      : () => setState(() => _selectAdrAndSyncPage(prevId)),
                ),
            ],
          ),
        ],
        const SizedBox(height: 16),
        SimilarWorkspaceItemsBanner(
          itemKey: 'adr:${adr.id}:${adr.updatedAt?.millisecondsSinceEpoch ?? 0}',
          title: 'ADR similaires ou potentiellement redondants',
          keyPrefix: 'adr-similar',
          loader: () => WorkspaceSimilarityAnalyzer.findSimilarAdrs(
            index: widget.controller.searchIndexService,
            adr: adr,
          ),
          onSelectCandidate: (candidate) {
            if (adrCatalog.recordById(candidate.entityId) != null) {
              setState(() => _selectAdrAndSyncPage(candidate.entityId));
            }
          },
        ),
        _sectionCard(
          context,
          title: 'Contexte & problème',
          icon: Icons.help_outline_rounded,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              Text(
                adr.context.isEmpty ? 'Aucun contexte renseigné.' : adr.context,
              ),
              if (adr.decisionDrivers.isNotEmpty)
                _bulletGroup(
                  'Critères de décision (Drivers)',
                  adr.decisionDrivers,
                ),
              if (adr.reviewTrigger.isNotEmpty && !adr.isReviewOverdue())
                Text(
                  'Critère de révision : ${adr.reviewTrigger}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _sectionCard(
          context,
          title: 'Options envisagées',
          icon: Icons.compare_arrows_rounded,
          child: adr.optionsConsidered.isEmpty
              ? const Text('Aucune option comparée.')
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 10,
                  children: [
                    for (final opt in adr.optionsConsidered)
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: opt.isChosen
                                ? Colors.green.shade600
                                : colors.outlineVariant,
                            width: opt.isChosen ? 1.5 : 1,
                          ),
                          color: opt.isChosen
                              ? Colors.green.withValues(alpha: 0.06)
                              : null,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 4,
                          children: [
                            Row(
                              children: [
                                if (opt.isChosen)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 6),
                                    child: Icon(
                                      Icons.check_circle_rounded,
                                      size: 17,
                                      color: Colors.green.shade700,
                                    ),
                                  ),
                                Expanded(
                                  child: Text(
                                    opt.title,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                if (opt.isChosen)
                                  Text(
                                    'Retenue',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: Colors.green.shade700,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                              ],
                            ),
                            if (opt.description.isNotEmpty)
                              Text(opt.description),
                            if (opt.pros.isNotEmpty)
                              Text(
                                'Avantages : ${opt.pros.join(' · ')}',
                                style: theme.textTheme.bodySmall,
                              ),
                            if (opt.cons.isNotEmpty)
                              Text(
                                'Inconvénients : ${opt.cons.join(' · ')}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
        ),
        const SizedBox(height: 12),
        _sectionCard(
          context,
          title: 'Décision retenue',
          icon: Icons.gavel_rounded,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              Text(
                adr.decision.isEmpty
                    ? 'Décision en attente de rédaction.'
                    : adr.decision,
              ),
              if (adr.mermaidDiagram.isNotEmpty)
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: colors.outlineVariant),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 6,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.schema_outlined,
                            size: 16,
                            color: colors.primary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Diagramme Mermaid',
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const Spacer(),
                          TextButton.icon(
                            key: const ValueKey('adr-mermaid-preview-btn'),
                            onPressed: () => showSpecMarkdownViewerDialog(
                              context,
                              markdown:
                                  '# ${adr.code} — ${adr.title}\n\n```mermaid\n${adr.mermaidDiagram}\n```\n',
                              title: '${adr.code} — Schéma',
                              filenameStem: '${adr.code.toLowerCase()}_diagram',
                              surfaceBuilder:
                                  widget.markdownViewerSurfaceBuilder,
                              openInBrowser: widget.markdownBrowserLauncher,
                            ),
                            icon: const Icon(
                              Icons.visibility_outlined,
                              size: 16,
                            ),
                            label: const Text('Aperçu Mermaid'),
                          ),
                        ],
                      ),
                      SelectableText(
                        adr.mermaidDiagram,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontFamily: 'monospace',
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _sectionCard(
          context,
          title: 'Impacts envisagés sur les applicatifs existants',
          icon: Icons.hub_outlined,
          child: adr.systemImpacts.isEmpty
              ? const Text(
                  'Aucun impact applicatif qualifié pour le moment.',
                )
              : Column(
                  key: const ValueKey('adr-system-impacts-list'),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 8,
                  children: [
                    for (final impact in adr.systemImpacts)
                      _buildSystemImpactCard(context, domainCatalog, impact),
                  ],
                ),
        ),
        const SizedBox(height: 12),
        _sectionCard(
          context,
          title: 'Conséquences & Risques',
          icon: Icons.balance_rounded,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              _bulletGroup('Conséquences positives', adr.positiveConsequences),
              _bulletGroup(
                'Compromis / conséquences négatives',
                adr.negativeConsequences,
              ),
              _bulletGroup('Risques & mitigations', adr.risks),
              if (adr.positiveConsequences.isEmpty &&
                  adr.negativeConsequences.isEmpty &&
                  adr.risks.isEmpty)
                const Text('Aucune conséquence ou risque renseigné.'),
            ],
          ),
        ),
        if (adr.enforcementRules.isNotEmpty ||
            adr.verificationCriteria.isNotEmpty) ...[
          const SizedBox(height: 12),
          _sectionCard(
            context,
            title: 'Règles d’application (Build) & Vérification',
            icon: Icons.rule_rounded,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                _bulletGroup(
                  'Règles impératives injectées dans Build',
                  adr.enforcementRules,
                ),
                _bulletGroup(
                  'Critères de vérification (Fitness Functions)',
                  adr.verificationCriteria,
                ),
              ],
            ),
          ),
        ],
        if (adr.implementationSteps.isNotEmpty) ...[
          const SizedBox(height: 12),
          _sectionCard(
            context,
            title: 'Plan d’action / Migration',
            icon: Icons.checklist_rounded,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 2,
              children: [
                for (var i = 0; i < adr.implementationSteps.length; i++)
                  CheckboxListTile(
                    key: ValueKey('adr-step-${adr.id}-$i'),
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: adr.implementationSteps[i].done,
                    title: Text(
                      adr.implementationSteps[i].title,
                      style: TextStyle(
                        decoration: adr.implementationSteps[i].done
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                    subtitle: adr.implementationSteps[i].owner.isEmpty
                        ? null
                        : Text(
                            'Responsable : ${adr.implementationSteps[i].owner}',
                          ),
                    onChanged: !SpecForgePrismScope.of(context).canEdit
                        ? null
                        : (checked) async {
                      final nextSteps = [
                        for (var j = 0; j < adr.implementationSteps.length; j++)
                          if (j == i)
                            adr.implementationSteps[j].copyWith(
                              done: checked ?? false,
                            )
                          else
                            adr.implementationSteps[j],
                      ];
                      await widget.controller.upsertAdr(
                        adr.copyWith(implementationSteps: nextSteps),
                      );
                    },
                  ),
              ],
            ),
          ),
        ],
        if (adr.costImpact != null || adr.qualityImpacts.isNotEmpty) ...[
          const SizedBox(height: 12),
          _sectionCard(
            context,
            title: 'Impact FinOps & Attributs Qualité',
            icon: Icons.analytics_outlined,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                if (adr.costImpact != null) ...[
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      if (adr.costImpact!.buildEffortDelta.isNotEmpty)
                        Chip(
                          avatar: const Icon(Icons.build_outlined, size: 15),
                          label: Text(
                            'Build : ${adr.costImpact!.buildEffortDelta}',
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                      if (adr.costImpact!.monthlyRunDelta.isNotEmpty)
                        Chip(
                          avatar: const Icon(Icons.payments_outlined, size: 15),
                          label: Text(
                            'Run : ${adr.costImpact!.monthlyRunDelta}',
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                    ],
                  ),
                  if (adr.costImpact!.summary.isNotEmpty)
                    Text(adr.costImpact!.summary),
                ],
                if (adr.qualityImpacts.isNotEmpty)
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final q in adr.qualityImpacts)
                        Chip(
                          avatar: Icon(
                            switch (q.direction) {
                              AdrQualityDirection.improved =>
                                Icons.trending_up_rounded,
                              AdrQualityDirection.neutral =>
                                Icons.trending_flat_rounded,
                              AdrQualityDirection.degraded =>
                                Icons.trending_down_rounded,
                            },
                            size: 16,
                            color: switch (q.direction) {
                              AdrQualityDirection.improved =>
                                Colors.green.shade700,
                              AdrQualityDirection.neutral =>
                                colors.onSurfaceVariant,
                              AdrQualityDirection.degraded => colors.error,
                            },
                          ),
                          label: Text(
                            '${q.attribute.label} (${q.direction.label})'
                            '${q.notes.isEmpty ? '' : ' — ${q.notes}'}',
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ],
        if (adr.kind == AdrKind.build ||
            adr.techStackId != null ||
            adr.buildLayers.isNotEmpty ||
            adr.allImpactedServiceIds.isNotEmpty ||
            adr.linkedBoundedContextIds.isNotEmpty ||
            adr.linkedCapabilityIds.isNotEmpty ||
            adr.linkedContractIds.isNotEmpty ||
            adr.linkedValueObjectIds.isNotEmpty ||
            adr.linkedUseCaseIds.isNotEmpty ||
            adr.linkedSagaIds.isNotEmpty ||
            adr.linkedSpecRefs.isNotEmpty ||
            adr.tags.isNotEmpty ||
            adr.deciders.isNotEmpty) ...[
          const SizedBox(height: 12),
          _sectionCard(
            context,
            title: 'Traçabilité Design & Métadonnées',
            icon: Icons.link_rounded,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [
                if (adr.kind == AdrKind.build) ...[
                  Text(
                    'Stack Build : '
                    '${adr.techStackId == null ? 'Aucune' : (domainCatalog.techStacks.where((s) => s.id == adr.techStackId).firstOrNull?.name ?? adr.techStackId)}',
                  ),
                  if (adr.buildLayers.isEmpty)
                    const Text('Couches Build : Aucune')
                  else
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Text('Couches Build :'),
                        for (final layer in adr.buildLayers)
                          Chip(
                            label: Text(layer.label),
                            visualDensity: VisualDensity.compact,
                          ),
                      ],
                    ),
                  if (adr.techStackId == null || adr.buildLayers.isEmpty)
                    Text(
                      'Non injecté dans les prompts Build tant qu’une stack et au moins une couche ne sont pas associées.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                ],
                if (adr.allImpactedServiceIds.isNotEmpty)
                  Text(
                    'Applicatifs : ${adr.allImpactedServiceIds.map((id) => domainCatalog.microservices.where((m) => m.id == id).firstOrNull?.name ?? id).join(', ')}',
                  ),
                if (adr.linkedBoundedContextIds.isNotEmpty)
                  Text(
                    'Bounded Contexts : ${adr.linkedBoundedContextIds.map((id) => domainCatalog.boundedContextById(id)?.name ?? id).join(', ')}',
                  ),
                if (adr.linkedCapabilityIds.isNotEmpty)
                  Text(
                    'Business Capabilities : ${adr.linkedCapabilityIds.map((id) => domainCatalog.enterpriseCapabilities.where((c) => c.id == id).firstOrNull?.name ?? id).join(', ')}',
                  ),
                if (adr.linkedContractIds.isNotEmpty)
                  Text(
                    'Modèles & Contrats : ${adr.linkedContractIds.map((id) => domain?.contracts?.entryById(id)?.name ?? id).join(', ')}',
                  ),
                if (adr.linkedValueObjectIds.isNotEmpty)
                  Text(
                    'Value Objects : ${adr.linkedValueObjectIds.map((id) {
                      final vo = [...?domain?.valueObjects, ...domainCatalog.sharedValueObjects].where((v) => v.id == id).firstOrNull;
                      return vo == null ? id : '${vo.technicalName} (${vo.name})';
                    }).join(', ')}',
                  ),
                if (adr.linkedUseCaseIds.isNotEmpty)
                  Text(
                    'Cas d’usage : ${adr.linkedUseCaseIds.map((id) {
                      final uc = domain?.useCaseOrchestration?.useCases.where((u) => u.id == id).firstOrNull;
                      return uc == null ? id : '${uc.code} · ${uc.name}';
                    }).join(', ')}',
                  ),
                if (adr.linkedSagaIds.isNotEmpty)
                  Text(
                    'Sagas : ${adr.linkedSagaIds.map((id) {
                      final saga = domain?.useCaseOrchestration?.sagas.where((s) => s.id == id).firstOrNull;
                      return saga == null ? id : '${saga.code} · ${saga.name}';
                    }).join(', ')}',
                  ),
                if (adr.linkedSpecRefs.isNotEmpty)
                  Text('Références Spec : ${adr.linkedSpecRefs.join(', ')}'),
                if (adr.deciders.isNotEmpty)
                  Text('Décideurs : ${adr.deciders.join(', ')}'),
                if (adr.tags.isNotEmpty)
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final tag in adr.tags)
                        Chip(
                          label: Text('#$tag'),
                          visualDensity: VisualDensity.compact,
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildSystemImpactCard(
    BuildContext context,
    DomainCatalog domainCatalog,
    AdrSystemImpact impact,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final svc = domainCatalog.microservices
        .where((m) => m.id == impact.systemId)
        .firstOrNull;
    final svcTitle = svc != null
        ? '${svc.name} (${svc.serviceCode})'
        : (impact.systemLabel.isNotEmpty
              ? impact.systemLabel
              : impact.systemId);
    final impDomainId = impact.domainId ?? svc?.domainId;
    final impDomain = impDomainId == null
        ? null
        : domainCatalog.domains.where((d) => d.id == impDomainId).firstOrNull;
    final severityColor = switch (impact.severity) {
      AdrImpactSeverity.low => colors.outline,
      AdrImpactSeverity.medium => colors.primary,
      AdrImpactSeverity.high => Colors.orange.shade800,
      AdrImpactSeverity.critical => colors.error,
    };

    return Container(
      key: ValueKey('adr-system-impact-${impact.systemId}'),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: impact.breakingChange
              ? colors.error.withValues(alpha: 0.7)
              : colors.outlineVariant,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                svcTitle,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (svc != null)
                Chip(
                  label: Text(svc.kind.shortLabel),
                  visualDensity: VisualDensity.compact,
                ),
              if (impDomain != null)
                Chip(
                  label: Text(impDomain.name),
                  visualDensity: VisualDensity.compact,
                ),
              Chip(
                label: Text(impact.impactType.label),
                visualDensity: VisualDensity.compact,
              ),
              Chip(
                backgroundColor: severityColor.withValues(alpha: 0.14),
                label: Text(
                  impact.severity.label,
                  style: TextStyle(
                    color: severityColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                visualDensity: VisualDensity.compact,
              ),
              if (impact.breakingChange)
                Chip(
                  avatar: Icon(
                    Icons.warning_amber_rounded,
                    size: 15,
                    color: colors.error,
                  ),
                  backgroundColor: colors.errorContainer.withValues(alpha: 0.5),
                  label: Text(
                    'Breaking / Indispo',
                    style: TextStyle(
                      color: colors.error,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
          if (impact.summary.isNotEmpty) Text(impact.summary),
          if (impact.requiredActions.isNotEmpty)
            _bulletGroup('Actions requises', impact.requiredActions),
        ],
      ),
    );
  }

  Widget _sectionCard(
    BuildContext context, {
    required String title,
    required IconData icon,
    required Widget child,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Row(
              spacing: 8,
              children: [
                Icon(icon, size: 18, color: colors.primary),
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            child,
          ],
        ),
      ),
    );
  }

  Widget _bulletGroup(String label, List<String> items) {
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 2,
      children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
        for (final item in items) Text('• $item'),
      ],
    );
  }
}

class _OptionEditorState {
  _OptionEditorState({
    String title = '',
    String description = '',
    String pros = '',
    String cons = '',
    this.isChosen = false,
  }) : titleCtrl = TextEditingController(text: title),
       descriptionCtrl = TextEditingController(text: description),
       prosCtrl = TextEditingController(text: pros),
       consCtrl = TextEditingController(text: cons);

  final TextEditingController titleCtrl;
  final TextEditingController descriptionCtrl;
  final TextEditingController prosCtrl;
  final TextEditingController consCtrl;
  bool isChosen;

  void dispose() {
    titleCtrl.dispose();
    descriptionCtrl.dispose();
    prosCtrl.dispose();
    consCtrl.dispose();
  }
}

class _SystemImpactEditorState {
  _SystemImpactEditorState({
    required this.systemId,
    this.domainId,
    String systemLabel = '',
    this.impactType = AdrSystemImpactType.modification,
    this.severity = AdrImpactSeverity.medium,
    this.breakingChange = false,
    String summary = '',
    String requiredActions = '',
  }) : systemLabelCtrl = TextEditingController(text: systemLabel),
       summaryCtrl = TextEditingController(text: summary),
       actionsCtrl = TextEditingController(text: requiredActions);

  String systemId;
  String? domainId;
  final TextEditingController systemLabelCtrl;
  AdrSystemImpactType impactType;
  AdrImpactSeverity severity;
  bool breakingChange;
  final TextEditingController summaryCtrl;
  final TextEditingController actionsCtrl;

  void dispose() {
    systemLabelCtrl.dispose();
    summaryCtrl.dispose();
    actionsCtrl.dispose();
  }
}

class _StepEditorState {
  _StepEditorState({String title = '', this.done = false, String owner = ''})
    : titleCtrl = TextEditingController(text: title),
      ownerCtrl = TextEditingController(text: owner);

  final TextEditingController titleCtrl;
  bool done;
  final TextEditingController ownerCtrl;

  void dispose() {
    titleCtrl.dispose();
    ownerCtrl.dispose();
  }
}

class _QualityImpactEditorState {
  _QualityImpactEditorState({
    this.attribute = AdrQualityAttribute.maintainability,
    this.direction = AdrQualityDirection.improved,
    String notes = '',
  }) : notesCtrl = TextEditingController(text: notes);

  AdrQualityAttribute attribute;
  AdrQualityDirection direction;
  final TextEditingController notesCtrl;

  void dispose() {
    notesCtrl.dispose();
  }
}

class _AdrEditDialog extends StatefulWidget {
  const _AdrEditDialog({
    required this.domainCatalog,
    required this.adrCatalog,
    this.existing,
    this.initialScope = AdrScope.workspace,
    this.initialDomainId,
    this.initialKind = AdrKind.functional,
    this.superseding,
  });

  final DomainCatalog domainCatalog;
  final AdrCatalog adrCatalog;
  final ArchitectureDecisionRecord? existing;
  final AdrScope initialScope;
  final String? initialDomainId;
  final AdrKind initialKind;
  final ArchitectureDecisionRecord? superseding;

  @override
  State<_AdrEditDialog> createState() => _AdrEditDialogState();
}

class _AdrEditDialogState extends State<_AdrEditDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleCtrl;
  late final TextEditingController _contextCtrl;
  late final TextEditingController _driversCtrl;
  late final TextEditingController _decisionCtrl;
  late final TextEditingController _mermaidCtrl;
  late final TextEditingController _reviewDateCtrl;
  late final TextEditingController _reviewTriggerCtrl;
  late final TextEditingController _posCtrl;
  late final TextEditingController _negCtrl;
  late final TextEditingController _risksCtrl;
  late final TextEditingController _enforcementCtrl;
  late final TextEditingController _verificationCtrl;
  late final TextEditingController _costBuildCtrl;
  late final TextEditingController _costRunCtrl;
  late final TextEditingController _costSummaryCtrl;
  late final TextEditingController _specRefsCtrl;
  late final TextEditingController _tagsCtrl;
  late final TextEditingController _decidersCtrl;

  late AdrStatus _status;
  late AdrScope _scope;
  String? _domainId;
  late AdrKind _kind;
  late AdrCategory _category;
  String? _techStackId;
  late Set<BuildTechStackSection> _selectedBuildLayers;
  late List<String> _selectedServiceIds;
  late List<String> _selectedBoundedContextIds;
  late List<String> _selectedCapabilityIds;
  late List<String> _selectedContractIds;
  late List<String> _selectedValueObjectIds;
  late List<String> _selectedUseCaseIds;
  late List<String> _selectedSagaIds;
  late List<_OptionEditorState> _options;
  late List<_SystemImpactEditorState> _systemImpacts;
  late List<_StepEditorState> _steps;
  late List<_QualityImpactEditorState> _qualityImpacts;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    final sup = widget.superseding;
    _titleCtrl = TextEditingController(
      text: e?.title ?? (sup != null ? 'Remplacement : ${sup.title}' : ''),
    );
    _contextCtrl = TextEditingController(
      text:
          e?.context ??
          (sup != null
              ? 'Évolution de ${sup.code} (${sup.title}) :\n${sup.context}'
              : ''),
    );
    _driversCtrl = TextEditingController(
      text: (e?.decisionDrivers ?? sup?.decisionDrivers ?? const []).join('\n'),
    );
    _decisionCtrl = TextEditingController(text: e?.decision ?? '');
    _mermaidCtrl = TextEditingController(text: e?.mermaidDiagram ?? '');
    _reviewDateCtrl = TextEditingController(
      text: e?.reviewDate == null
          ? ''
          : e!.reviewDate!.toIso8601String().substring(0, 10),
    );
    _reviewTriggerCtrl = TextEditingController(text: e?.reviewTrigger ?? '');
    _posCtrl = TextEditingController(
      text: (e?.positiveConsequences ?? const []).join('\n'),
    );
    _negCtrl = TextEditingController(
      text: (e?.negativeConsequences ?? const []).join('\n'),
    );
    _risksCtrl = TextEditingController(text: (e?.risks ?? const []).join('\n'));
    _enforcementCtrl = TextEditingController(
      text: (e?.enforcementRules ?? const []).join('\n'),
    );
    _verificationCtrl = TextEditingController(
      text: (e?.verificationCriteria ?? const []).join('\n'),
    );
    _costBuildCtrl = TextEditingController(
      text: e?.costImpact?.buildEffortDelta ?? '',
    );
    _costRunCtrl = TextEditingController(
      text: e?.costImpact?.monthlyRunDelta ?? '',
    );
    _costSummaryCtrl = TextEditingController(
      text: e?.costImpact?.summary ?? '',
    );
    _specRefsCtrl = TextEditingController(
      text: (e?.linkedSpecRefs ?? sup?.linkedSpecRefs ?? const []).join(', '),
    );
    _tagsCtrl = TextEditingController(
      text: (e?.tags ?? sup?.tags ?? const []).join(', '),
    );
    _decidersCtrl = TextEditingController(
      text: (e?.deciders ?? sup?.deciders ?? const []).join(', '),
    );

    _status = e?.status ?? AdrStatus.proposed;
    _scope = e?.scope ?? sup?.scope ?? widget.initialScope;
    _domainId = e?.domainId ?? sup?.domainId ?? widget.initialDomainId;
    if (_scope == AdrScope.domain &&
        (_domainId == null ||
            !widget.domainCatalog.domains.any((d) => d.id == _domainId))) {
      _domainId = widget.domainCatalog.domains.firstOrNull?.id;
      if (_domainId == null) _scope = AdrScope.workspace;
    }
    _kind = e?.kind ?? sup?.kind ?? widget.initialKind;
    _category = e?.category ?? sup?.category ?? AdrCategory.architecture;
    _techStackId = e?.techStackId ?? sup?.techStackId;
    if (_techStackId != null &&
        !widget.domainCatalog.techStacks.any((s) => s.id == _techStackId)) {
      _techStackId = null;
    }
    _selectedBuildLayers = Set<BuildTechStackSection>.from(
      e?.buildLayers ?? sup?.buildLayers ?? const <BuildTechStackSection>[],
    );
    _selectedServiceIds = List<String>.from(
      e?.linkedServiceIds ?? sup?.linkedServiceIds ?? const [],
    );
    _selectedBoundedContextIds = List<String>.from(
      e?.linkedBoundedContextIds ?? sup?.linkedBoundedContextIds ?? const [],
    );
    _selectedCapabilityIds = List<String>.from(
      e?.linkedCapabilityIds ?? sup?.linkedCapabilityIds ?? const [],
    );
    _selectedContractIds = List<String>.from(
      e?.linkedContractIds ?? sup?.linkedContractIds ?? const [],
    );
    _selectedValueObjectIds = List<String>.from(
      e?.linkedValueObjectIds ?? sup?.linkedValueObjectIds ?? const [],
    );
    _selectedUseCaseIds = List<String>.from(
      e?.linkedUseCaseIds ?? sup?.linkedUseCaseIds ?? const [],
    );
    _selectedSagaIds = List<String>.from(
      e?.linkedSagaIds ?? sup?.linkedSagaIds ?? const [],
    );
    _options = [
      for (final opt in e?.optionsConsidered ?? const <AdrOptionConsidered>[])
        _OptionEditorState(
          title: opt.title,
          description: opt.description,
          pros: opt.pros.join('\n'),
          cons: opt.cons.join('\n'),
          isChosen: opt.isChosen,
        ),
    ];
    _systemImpacts = [
      for (final imp in e?.systemImpacts ?? const <AdrSystemImpact>[])
        _SystemImpactEditorState(
          systemId: imp.systemId,
          domainId: imp.domainId,
          systemLabel: imp.systemLabel,
          impactType: imp.impactType,
          severity: imp.severity,
          breakingChange: imp.breakingChange,
          summary: imp.summary,
          requiredActions: imp.requiredActions.join('\n'),
        ),
    ];
    _steps = [
      for (final step
          in e?.implementationSteps ?? const <AdrImplementationStep>[])
        _StepEditorState(title: step.title, done: step.done, owner: step.owner),
    ];
    _qualityImpacts = [
      for (final q in e?.qualityImpacts ?? const <AdrQualityImpact>[])
        _QualityImpactEditorState(
          attribute: q.attribute,
          direction: q.direction,
          notes: q.notes,
        ),
    ];
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _contextCtrl.dispose();
    _driversCtrl.dispose();
    _decisionCtrl.dispose();
    _mermaidCtrl.dispose();
    _reviewDateCtrl.dispose();
    _reviewTriggerCtrl.dispose();
    _posCtrl.dispose();
    _negCtrl.dispose();
    _risksCtrl.dispose();
    _enforcementCtrl.dispose();
    _verificationCtrl.dispose();
    _costBuildCtrl.dispose();
    _costRunCtrl.dispose();
    _costSummaryCtrl.dispose();
    _specRefsCtrl.dispose();
    _tagsCtrl.dispose();
    _decidersCtrl.dispose();
    for (final opt in _options) {
      opt.dispose();
    }
    for (final imp in _systemImpacts) {
      imp.dispose();
    }
    for (final step in _steps) {
      step.dispose();
    }
    for (final q in _qualityImpacts) {
      q.dispose();
    }
    super.dispose();
  }

  List<String> _splitLines(String raw) => [
    for (final line in raw.split(RegExp(r'\r?\n')))
      if (line.trim().isNotEmpty) line.trim(),
  ];

  List<String> _splitCsv(String raw) => [
    for (final part in raw.split(RegExp(r'[\r\n,;]+')))
      if (part.trim().isNotEmpty) part.trim(),
  ];

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    final e = widget.existing;
    final sup = widget.superseding;
    final now = DateTime.now().toUtc();
    final options = <AdrOptionConsidered>[
      for (final opt in _options)
        if (opt.titleCtrl.text.trim().isNotEmpty)
          AdrOptionConsidered(
            title: opt.titleCtrl.text.trim(),
            description: opt.descriptionCtrl.text.trim(),
            pros: _splitLines(opt.prosCtrl.text),
            cons: _splitLines(opt.consCtrl.text),
            isChosen: opt.isChosen,
          ),
    ];
    final systemImpacts = <AdrSystemImpact>[
      for (final imp in _systemImpacts)
        if (imp.systemId.trim().isNotEmpty ||
            imp.systemLabelCtrl.text.trim().isNotEmpty)
          () {
            final svc = widget.domainCatalog.microservices
                .where((m) => m.id == imp.systemId)
                .firstOrNull;
            return AdrSystemImpact(
              systemId: imp.systemId,
              domainId: svc?.domainId ?? imp.domainId,
              systemLabel: svc?.name ?? imp.systemLabelCtrl.text.trim(),
              impactType: imp.impactType,
              severity: imp.severity,
              breakingChange: imp.breakingChange,
              summary: imp.summaryCtrl.text.trim(),
              requiredActions: _splitLines(imp.actionsCtrl.text),
            );
          }(),
    ];
    final mergedServices = <String>{
      ..._selectedServiceIds,
      for (final imp in systemImpacts)
        if (imp.systemId.trim().isNotEmpty) imp.systemId.trim(),
    }.toList();

    final steps = <AdrImplementationStep>[
      for (final s in _steps)
        if (s.titleCtrl.text.trim().isNotEmpty)
          AdrImplementationStep(
            title: s.titleCtrl.text.trim(),
            done: s.done,
            owner: s.ownerCtrl.text.trim(),
          ),
    ];

    final costImpact = AdrCostImpact(
      buildEffortDelta: _costBuildCtrl.text.trim(),
      monthlyRunDelta: _costRunCtrl.text.trim(),
      summary: _costSummaryCtrl.text.trim(),
    );

    final qualityImpacts = <AdrQualityImpact>[
      for (final q in _qualityImpacts)
        AdrQualityImpact(
          attribute: q.attribute,
          direction: q.direction,
          notes: q.notesCtrl.text.trim(),
        ),
    ];

    final reviewDateText = _reviewDateCtrl.text.trim();
    final parsedReviewDate = reviewDateText.isEmpty
        ? null
        : DateTime.tryParse(reviewDateText)?.toUtc();

    final record = ArchitectureDecisionRecord(
      id: e?.id ?? 'adr_${shortid.generate()}',
      number: e?.number ?? widget.adrCatalog.nextNumber,
      title: _titleCtrl.text.trim(),
      status: _status,
      scope: _scope,
      domainId: _scope == AdrScope.domain ? _domainId : null,
      kind: _kind,
      category: _category,
      context: _contextCtrl.text.trim(),
      decision: _decisionCtrl.text.trim(),
      optionsConsidered: options,
      positiveConsequences: _splitLines(_posCtrl.text),
      negativeConsequences: _splitLines(_negCtrl.text),
      risks: _splitLines(_risksCtrl.text),
      supersededById: e?.supersededById,
      supersedesIds: sup != null
          ? <String>{...e?.supersedesIds ?? const [], sup.id}.toList()
          : (e?.supersedesIds ?? const <String>[]),
      linkedServiceIds: mergedServices,
      linkedBoundedContextIds: _selectedBoundedContextIds,
      linkedCapabilityIds: _selectedCapabilityIds,
      linkedContractIds: _selectedContractIds,
      linkedValueObjectIds: _selectedValueObjectIds,
      linkedUseCaseIds: _selectedUseCaseIds,
      linkedSagaIds: _selectedSagaIds,
      techStackId: _kind == AdrKind.build ? _techStackId : null,
      buildLayers: _kind == AdrKind.build
          ? _selectedBuildLayers.toList()
          : const <BuildTechStackSection>[],
      linkedSpecRefs: _splitCsv(_specRefsCtrl.text),
      systemImpacts: systemImpacts,
      decisionDrivers: _splitLines(_driversCtrl.text),
      mermaidDiagram: _mermaidCtrl.text.trim(),
      reviewDate: parsedReviewDate,
      reviewTrigger: _reviewTriggerCtrl.text.trim(),
      enforcementRules: _splitLines(_enforcementCtrl.text),
      verificationCriteria: _splitLines(_verificationCtrl.text),
      implementationSteps: steps,
      costImpact: costImpact.isEmpty ? null : costImpact,
      qualityImpacts: qualityImpacts,
      tags: _splitCsv(_tagsCtrl.text),
      deciders: _splitCsv(_decidersCtrl.text),
      decidedAt: _status == AdrStatus.accepted
          ? (e?.decidedAt ?? now)
          : e?.decidedAt,
      createdAt: e?.createdAt ?? now,
      updatedAt: now,
    );
    Navigator.of(context).pop(record);
  }

  @override
  Widget build(BuildContext context) {
    final domains = widget.domainCatalog.domains;
    final services = _scope == AdrScope.domain && _domainId != null
        ? widget.domainCatalog.microservices
              .where((s) => s.domainId == _domainId)
              .toList()
        : widget.domainCatalog.microservices;

    return AlertDialog(
      key: const ValueKey('adr-edit-dialog'),
      title: Text(
        widget.existing != null
            ? 'Modifier ${widget.existing!.code}'
            : (widget.superseding != null
                  ? 'Remplacer ${widget.superseding!.code}'
                  : 'Nouvel ADR'),
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                TextFormField(
                  key: const ValueKey('adr-title-field'),
                  controller: _titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Titre de la décision',
                    hintText: 'Utiliser Kafka et le pattern Outbox pour les événements',
                  ),
                  validator: (v) => (v?.trim().length ?? 0) < 2
                      ? 'Titre requis (2 caractères minimum).'
                      : null,
                ),
                Row(
                  spacing: 10,
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<AdrStatus>(
                        key: const ValueKey('adr-status-field'),
                        isExpanded: true,
                        initialValue: _status,
                        decoration: const InputDecoration(labelText: 'Statut'),
                        items: [
                          for (final s in AdrStatus.values)
                            DropdownMenuItem(
                              value: s,
                              child: Text(
                                s.label,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _status = v);
                        },
                      ),
                    ),
                    Expanded(
                      child: DropdownButtonFormField<AdrCategory>(
                        key: const ValueKey('adr-category-field'),
                        isExpanded: true,
                        initialValue: _category,
                        decoration: const InputDecoration(
                          labelText: 'Catégorie',
                        ),
                        items: [
                          for (final c in AdrCategory.values)
                            DropdownMenuItem(
                              value: c,
                              child: Text(
                                c.label,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _category = v);
                        },
                      ),
                    ),
                  ],
                ),
                Row(
                  spacing: 10,
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<AdrScope>(
                        key: const ValueKey('adr-scope-field'),
                        isExpanded: true,
                        initialValue: _scope,
                        decoration: const InputDecoration(labelText: 'Portée'),
                        items: [
                          const DropdownMenuItem(
                            value: AdrScope.workspace,
                            child: Text(
                              'Transverse (Workspace)',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (domains.isNotEmpty)
                            const DropdownMenuItem(
                              value: AdrScope.domain,
                              child: Text(
                                'Domaine applicatif spécifique',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (v) {
                          if (v == null) return;
                          setState(() {
                            _scope = v;
                            if (_scope == AdrScope.domain &&
                                _domainId == null) {
                              _domainId = domains.firstOrNull?.id;
                            }
                          });
                        },
                      ),
                    ),
                    if (_scope == AdrScope.domain)
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          key: const ValueKey('adr-domain-field'),
                          isExpanded: true,
                          initialValue: _domainId,
                          decoration: const InputDecoration(
                            labelText: 'Domaine applicatif',
                          ),
                          items: [
                            for (final d in domains)
                              DropdownMenuItem(
                                value: d.id,
                                child: Text(
                                  d.name,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: (v) => setState(() => _domainId = v),
                        ),
                      ),
                  ],
                ),
                _buildKindAndBuildTargetingSection(context),
                TextFormField(
                  key: const ValueKey('adr-context-field'),
                  controller: _contextCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Contexte & problème',
                    alignLabelWithHint: true,
                  ),
                ),
                TextFormField(
                  key: const ValueKey('adr-drivers-field'),
                  controller: _driversCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Critères de décision / Drivers (1 par ligne)',
                    hintText:
                        'Latence P99 < 100 ms\nIsolation des données par domaine applicatif',
                  ),
                ),
                TextFormField(
                  key: const ValueKey('adr-decision-field'),
                  controller: _decisionCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Décision retenue',
                    alignLabelWithHint: true,
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Options envisagées (${_options.length})',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    TextButton.icon(
                      key: const ValueKey('adr-add-option-btn'),
                      onPressed: () =>
                          setState(() => _options.add(_OptionEditorState())),
                      icon: const Icon(Icons.add_rounded, size: 17),
                      label: const Text('Ajouter une option'),
                    ),
                  ],
                ),
                for (var i = 0; i < _options.length; i++)
                  Card(
                    elevation: 0,
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Column(
                        spacing: 8,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: TextFormField(
                                  controller: _options[i].titleCtrl,
                                  decoration: InputDecoration(
                                    labelText: 'Option ${i + 1}',
                                  ),
                                ),
                              ),
                              Checkbox(
                                value: _options[i].isChosen,
                                onChanged: (v) => setState(
                                  () => _options[i].isChosen = v ?? false,
                                ),
                              ),
                              const Text('Retenue'),
                              IconButton(
                                onPressed: () => setState(() {
                                  _options.removeAt(i).dispose();
                                }),
                                icon: const Icon(Icons.delete_outline_rounded),
                              ),
                            ],
                          ),
                          TextFormField(
                            controller: _options[i].descriptionCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Description',
                            ),
                          ),
                          Row(
                            spacing: 8,
                            children: [
                              Expanded(
                                child: TextFormField(
                                  controller: _options[i].prosCtrl,
                                  maxLines: 2,
                                  decoration: const InputDecoration(
                                    labelText: 'Avantages (1 par ligne)',
                                  ),
                                ),
                              ),
                              Expanded(
                                child: TextFormField(
                                  controller: _options[i].consCtrl,
                                  maxLines: 2,
                                  decoration: const InputDecoration(
                                    labelText: 'Inconvénients (1 par ligne)',
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                Row(
                  spacing: 10,
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _posCtrl,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: 'Conséquences positives (1/ligne)',
                        ),
                      ),
                    ),
                    Expanded(
                      child: TextFormField(
                        controller: _negCtrl,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: 'Compromis négatifs (1/ligne)',
                        ),
                      ),
                    ),
                  ],
                ),
                TextFormField(
                  controller: _risksCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Risques & mitigations (1/ligne)',
                  ),
                ),
                const Divider(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        'Impacts envisagés sur les applicatifs (${_systemImpacts.length})',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    TextButton.icon(
                      key: const ValueKey('adr-add-system-impact-btn'),
                      onPressed: () {
                        final allServices = widget.domainCatalog.microservices;
                        final firstSvc =
                            allServices
                                .where(
                                  (s) =>
                                      _domainId == null ||
                                      s.domainId == _domainId,
                                )
                                .firstOrNull ??
                            allServices.firstOrNull;
                        setState(() {
                          _systemImpacts.add(
                            _SystemImpactEditorState(
                              systemId: firstSvc?.id ?? '',
                              domainId: firstSvc?.domainId,
                              systemLabel: firstSvc?.name ?? '',
                            ),
                          );
                        });
                      },
                      icon: const Icon(Icons.add_rounded, size: 17),
                      label: const Text('Ajouter un impact applicatif'),
                    ),
                  ],
                ),
                for (var i = 0; i < _systemImpacts.length; i++)
                  _buildSystemImpactEditorCard(context, i),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: Text(
                    'Diagramme Mermaid & Révision',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  childrenPadding: const EdgeInsets.only(top: 6, bottom: 8),
                  children: [
                    TextFormField(
                      key: const ValueKey('adr-mermaid-field'),
                      controller: _mermaidCtrl,
                      maxLines: 4,
                      decoration: const InputDecoration(
                        labelText: 'Diagramme Mermaid (optionnel)',
                        hintText: 'flowchart LR\n  A[API] --> B[(DB)]',
                        alignLabelWithHint: true,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      spacing: 10,
                      children: [
                        Expanded(
                          child: TextFormField(
                            key: const ValueKey('adr-review-date-field'),
                            controller: _reviewDateCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Date de révision (YYYY-MM-DD)',
                              hintText: '2027-06-01',
                            ),
                            validator: (v) {
                              final t = v?.trim() ?? '';
                              if (t.isEmpty) return null;
                              return DateTime.tryParse(t) == null
                                  ? 'Format attendu : YYYY-MM-DD'
                                  : null;
                            },
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: TextFormField(
                            key: const ValueKey('adr-review-trigger-field'),
                            controller: _reviewTriggerCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Condition / critère de révision',
                              hintText: 'Si > 5 000 req/sec ou lot 2',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: Text(
                    'Exécutabilité Build & Plan d’action (${_steps.length} étape(s))',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  childrenPadding: const EdgeInsets.only(top: 6, bottom: 8),
                  children: [
                    TextFormField(
                      key: const ValueKey('adr-enforcement-field'),
                      controller: _enforcementCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Règles impératives Build / Code (1/ligne)',
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      key: const ValueKey('adr-verification-field'),
                      controller: _verificationCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Critères de vérification / Fitness Functions (1/ligne)',
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Étapes de mise en œuvre / migration',
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                        TextButton.icon(
                          key: const ValueKey('adr-add-step-btn'),
                          onPressed: () =>
                              setState(() => _steps.add(_StepEditorState())),
                          icon: const Icon(Icons.add_rounded, size: 17),
                          label: const Text('Ajouter une étape'),
                        ),
                      ],
                    ),
                    for (var i = 0; i < _steps.length; i++)
                      Row(
                        spacing: 8,
                        children: [
                          Checkbox(
                            value: _steps[i].done,
                            onChanged: (v) =>
                                setState(() => _steps[i].done = v ?? false),
                          ),
                          Expanded(
                            flex: 2,
                            child: TextFormField(
                              controller: _steps[i].titleCtrl,
                              decoration: InputDecoration(
                                labelText: 'Étape ${i + 1}',
                              ),
                            ),
                          ),
                          Expanded(
                            child: TextFormField(
                              controller: _steps[i].ownerCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Responsable',
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: () => setState(() {
                              _steps.removeAt(i).dispose();
                            }),
                            icon: const Icon(Icons.delete_outline_rounded),
                          ),
                        ],
                      ),
                  ],
                ),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: Text(
                    'Impact FinOps & Attributs Qualité (${_qualityImpacts.length})',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  childrenPadding: const EdgeInsets.only(top: 6, bottom: 8),
                  children: [
                    Row(
                      spacing: 10,
                      children: [
                        Expanded(
                          child: TextFormField(
                            key: const ValueKey('adr-cost-build-field'),
                            controller: _costBuildCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Delta Build (CAPEX)',
                              hintText: '+5 j/h',
                            ),
                          ),
                        ),
                        Expanded(
                          child: TextFormField(
                            key: const ValueKey('adr-cost-run-field'),
                            controller: _costRunCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Delta Run mensuel (OPEX)',
                              hintText: '+80 EUR/mois',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      key: const ValueKey('adr-cost-summary-field'),
                      controller: _costSummaryCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Synthèse FinOps',
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Axes qualité impactés',
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                        TextButton.icon(
                          key: const ValueKey('adr-add-quality-btn'),
                          onPressed: () => setState(
                            () => _qualityImpacts.add(
                              _QualityImpactEditorState(),
                            ),
                          ),
                          icon: const Icon(Icons.add_rounded, size: 17),
                          label: const Text('Ajouter un axe'),
                        ),
                      ],
                    ),
                    for (var i = 0; i < _qualityImpacts.length; i++)
                      Row(
                        spacing: 8,
                        children: [
                          Expanded(
                            flex: 2,
                            child: DropdownButtonFormField<AdrQualityAttribute>(
                              isExpanded: true,
                              initialValue: _qualityImpacts[i].attribute,
                              decoration: const InputDecoration(
                                labelText: 'Attribut',
                              ),
                              items: [
                                for (final a in AdrQualityAttribute.values)
                                  DropdownMenuItem(
                                    value: a,
                                    child: Text(
                                      a.label,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                              onChanged: (v) {
                                if (v != null) {
                                  setState(
                                    () => _qualityImpacts[i].attribute = v,
                                  );
                                }
                              },
                            ),
                          ),
                          Expanded(
                            child: DropdownButtonFormField<AdrQualityDirection>(
                              isExpanded: true,
                              initialValue: _qualityImpacts[i].direction,
                              decoration: const InputDecoration(
                                labelText: 'Sens',
                              ),
                              items: [
                                for (final d in AdrQualityDirection.values)
                                  DropdownMenuItem(
                                    value: d,
                                    child: Text(
                                      d.label,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                              onChanged: (v) {
                                if (v != null) {
                                  setState(
                                    () => _qualityImpacts[i].direction = v,
                                  );
                                }
                              },
                            ),
                          ),
                          Expanded(
                            flex: 2,
                            child: TextFormField(
                              controller: _qualityImpacts[i].notesCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Justification',
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: () => setState(() {
                              _qualityImpacts.removeAt(i).dispose();
                            }),
                            icon: const Icon(Icons.delete_outline_rounded),
                          ),
                        ],
                      ),
                  ],
                ),
                if (services.isNotEmpty)
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final svc in services)
                        FilterChip(
                          label: Text(svc.serviceCode),
                          selected: _selectedServiceIds.contains(svc.id),
                          onSelected: (sel) => setState(() {
                            if (sel) {
                              _selectedServiceIds.add(svc.id);
                            } else {
                              _selectedServiceIds.remove(svc.id);
                            }
                          }),
                        ),
                    ],
                  ),
                _buildDesignLinksSection(context),
                Row(
                  spacing: 10,
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _specRefsCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Références Spec (virgules)',
                          hintText: 'NFR-001, EXF-002',
                        ),
                      ),
                    ),
                    Expanded(
                      child: TextFormField(
                        controller: _tagsCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Tags (virgules)',
                          hintText: 'messaging, security',
                        ),
                      ),
                    ),
                  ],
                ),
                TextFormField(
                  controller: _decidersCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Décideurs (virgules)',
                    hintText: 'Architecte SI, Tech Lead',
                  ),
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
          key: const ValueKey('adr-save-btn'),
          onPressed: _submit,
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }

  Widget _buildKindAndBuildTargetingSection(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final techStacks = widget.domainCatalog.techStacks;

    return Container(
      key: const ValueKey('adr-kind-section'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Text('Nature de l’ADR', style: theme.textTheme.titleSmall),
              SegmentedButton<AdrKind>(
                key: const ValueKey('adr-kind-field'),
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment<AdrKind>(
                    value: AdrKind.functional,
                    icon: Icon(Icons.account_tree_outlined, size: 16),
                    label: Text('Fonctionnel'),
                  ),
                  ButtonSegment<AdrKind>(
                    value: AdrKind.build,
                    icon: Icon(Icons.build_outlined, size: 16),
                    label: Text('Build'),
                  ),
                ],
                selected: <AdrKind>{_kind},
                onSelectionChanged: (next) {
                  if (next.isEmpty) return;
                  setState(() => _kind = next.first);
                },
              ),
            ],
          ),
          Text(
            _kind == AdrKind.functional
                ? 'Injecté dans les agents IA Design et uniquement dans les couches métier Build (Domain, UseCase / Saga).'
                : 'Exclu des agents IA Design. Injecté dans les prompts Build uniquement pour la stack et les couches sélectionnées (optionnel : si vide, aucune stack ni aucune couche associée).',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          if (_kind == AdrKind.build) ...[
            if (techStacks.isEmpty)
              Text(
                'Aucune stack technique n’est configurée dans le catalogue Build.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              )
            else
              DropdownButtonFormField<String?>(
                key: const ValueKey('adr-tech-stack-field'),
                isExpanded: true,
                initialValue: techStacks.any((s) => s.id == _techStackId)
                    ? _techStackId
                    : null,
                decoration: const InputDecoration(
                  labelText: 'Stack technique associée (optionnel)',
                  isDense: true,
                ),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('Aucune stack'),
                  ),
                  for (final s in techStacks)
                    DropdownMenuItem<String?>(
                      value: s.id,
                      child: Text(
                        '${s.name} (${s.code})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => _techStackId = v),
              ),
            Builder(
              builder: (context) {
                final selectedStack = _techStackId == null
                    ? null
                    : techStacks.where((s) => s.id == _techStackId).firstOrNull;
                final stackType = selectedStack?.stackType;
                final visibleLayers = stackType != null
                    ? <BuildTechStackSection>[
                        ...stackType.sections,
                        for (final layer in _selectedBuildLayers)
                          if (!stackType.sections.contains(layer)) layer,
                      ]
                    : BuildTechStackSection.values;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 8,
                  children: [
                    Row(
                      spacing: 8,
                      children: [
                        Expanded(
                          child: Text(
                            'Couches associées (${_selectedBuildLayers.length}/${visibleLayers.length})',
                            style: theme.textTheme.labelLarge,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        TextButton(
                          key: const ValueKey('adr-build-layers-all-btn'),
                          onPressed: () => setState(() {
                            _selectedBuildLayers =
                                Set<BuildTechStackSection>.from(visibleLayers);
                          }),
                          child: const Text('Toutes'),
                        ),
                        TextButton(
                          key: const ValueKey('adr-build-layers-clear-btn'),
                          onPressed: _selectedBuildLayers.isEmpty
                              ? null
                              : () => setState(
                                  () => _selectedBuildLayers.clear(),
                                ),
                          child: const Text('Aucune'),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final section in visibleLayers)
                          FilterChip(
                            key: ValueKey('adr-build-layer-${section.name}'),
                            label: Text(
                              stackType != null
                                  ? section.labelFor(stackType)
                                  : section.label,
                            ),
                            selected: _selectedBuildLayers.contains(section),
                            onSelected: (selected) => setState(() {
                              if (selected) {
                                _selectedBuildLayers.add(section);
                              } else {
                                _selectedBuildLayers.remove(section);
                              }
                            }),
                          ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSystemImpactEditorCard(BuildContext context, int index) {
    final imp = _systemImpacts[index];
    final allServices = widget.domainCatalog.microservices;
    final domainNames = <String, String>{
      for (final d in widget.domainCatalog.domains) d.id: d.name,
    };
    final hasKnownService = allServices.any((s) => s.id == imp.systemId);

    return Card(
      key: ValueKey('adr-edit-impact-$index'),
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Row(
              spacing: 8,
              children: [
                Expanded(
                  child: allServices.isEmpty
                      ? TextFormField(
                          controller: imp.systemLabelCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Applicatif impacté',
                          ),
                        )
                      : DropdownButtonFormField<String>(
                          key: ValueKey('adr-impact-system-$index'),
                          isExpanded: true,
                          initialValue: hasKnownService ? imp.systemId : null,
                          decoration: const InputDecoration(
                            labelText: 'Applicatif existant',
                          ),
                          items: [
                            for (final svc in allServices)
                              DropdownMenuItem(
                                value: svc.id,
                                child: Text(
                                  '[${domainNames[svc.domainId] ?? svc.domainId}] '
                                  '${svc.name} (${svc.kind.shortLabel})',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: (v) {
                            if (v == null) return;
                            final svc = allServices
                                .where((s) => s.id == v)
                                .firstOrNull;
                            setState(() {
                              imp.systemId = v;
                              imp.domainId = svc?.domainId;
                              imp.systemLabelCtrl.text = svc?.name ?? '';
                            });
                          },
                        ),
                ),
                IconButton(
                  tooltip: 'Retirer cet impact',
                  onPressed: () => setState(() {
                    _systemImpacts.removeAt(index).dispose();
                  }),
                  icon: const Icon(Icons.delete_outline_rounded),
                ),
              ],
            ),
            Row(
              spacing: 10,
              children: [
                Expanded(
                  child: DropdownButtonFormField<AdrSystemImpactType>(
                    key: ValueKey('adr-impact-type-$index'),
                    isExpanded: true,
                    initialValue: imp.impactType,
                    decoration: const InputDecoration(
                      labelText: 'Type d’impact',
                    ),
                    items: [
                      for (final t in AdrSystemImpactType.values)
                        DropdownMenuItem(
                          value: t,
                          child: Text(t.label, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => imp.impactType = v);
                    },
                  ),
                ),
                Expanded(
                  child: DropdownButtonFormField<AdrImpactSeverity>(
                    key: ValueKey('adr-impact-severity-$index'),
                    isExpanded: true,
                    initialValue: imp.severity,
                    decoration: const InputDecoration(labelText: 'Criticité'),
                    items: [
                      for (final s in AdrImpactSeverity.values)
                        DropdownMenuItem(
                          value: s,
                          child: Text(s.label, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => imp.severity = v);
                    },
                  ),
                ),
              ],
            ),
            Row(
              children: [
                Checkbox(
                  key: ValueKey('adr-impact-breaking-$index'),
                  value: imp.breakingChange,
                  onChanged: (v) =>
                      setState(() => imp.breakingChange = v ?? false),
                ),
                const Expanded(
                  child: Text('Rupture de contrat / indisponibilité à prévoir'),
                ),
              ],
            ),
            TextFormField(
              key: ValueKey('adr-impact-summary-$index'),
              controller: imp.summaryCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Impact envisagé sur cet applicatif',
                hintText: 'Ajout d’un endpoint webhook et migration du schéma client…',
              ),
            ),
            TextFormField(
              key: ValueKey('adr-impact-actions-$index'),
              controller: imp.actionsCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Actions techniques requises (1 par ligne)',
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDesignLinksSection(BuildContext context) {
    final targetDomains = _scope == AdrScope.domain && _domainId != null
        ? widget.domainCatalog.domains.where((d) => d.id == _domainId).toList()
        : widget.domainCatalog.domains;
    final targetDomainIds = <String>{for (final d in targetDomains) d.id};

    final boundedContexts = [
      for (final bc in widget.domainCatalog.boundedContexts)
        if (_scope == AdrScope.workspace || targetDomainIds.contains(bc.domainId))
          bc,
    ];
    final capabilities = [
      for (final cap in widget.domainCatalog.enterpriseCapabilities)
        if (_scope == AdrScope.workspace ||
            cap.linkedDomainIds.isEmpty ||
            cap.linkedDomainIds.any(targetDomainIds.contains) ||
            cap.linkedBoundedContextIds.any(
              (id) => targetDomainIds.contains(
                widget.domainCatalog.boundedContextById(id)?.domainId,
              ),
            ))
          cap,
    ];
    final contractEntries = [
      for (final d in targetDomains)
        if (d.contracts != null)
          for (final g in d.contracts!.groups)
            for (final entry in g.children) (domain: d, entry: entry),
    ];
    final valueObjects = [
      for (final vo in widget.domainCatalog.sharedValueObjects)
        (label: '[Shared] ${vo.technicalName}', id: vo.id),
      for (final d in targetDomains)
        for (final vo in d.valueObjects)
          (label: '[${d.domainCode}] ${vo.technicalName}', id: vo.id),
    ];
    final useCases = [
      for (final d in targetDomains)
        for (final uc in d.useCaseOrchestration?.useCases ?? const [])
          (label: '${uc.code} · ${uc.name}', id: uc.id),
    ];
    final sagas = [
      for (final d in targetDomains)
        for (final saga in d.useCaseOrchestration?.sagas ?? const [])
          (label: '${saga.code} · ${saga.name}', id: saga.id),
    ];

    if (boundedContexts.isEmpty &&
        capabilities.isEmpty &&
        contractEntries.isEmpty &&
        valueObjects.isEmpty &&
        useCases.isEmpty &&
        sagas.isEmpty) {
      return const SizedBox.shrink();
    }

    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: Text(
        'Liaisons Urbanisme & Design (BC, Capabilities, Contrats, VO, UC, Sagas)',
        style: Theme.of(context).textTheme.titleSmall,
      ),
      childrenPadding: const EdgeInsets.only(top: 6, bottom: 8),
      children: [
        if (boundedContexts.isNotEmpty) ...[
          const Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Bounded Contexts',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final bc in boundedContexts)
                FilterChip(
                  key: ValueKey('adr-link-bc-${bc.id}'),
                  label: Text('${bc.name} (${bc.code})'),
                  selected: _selectedBoundedContextIds.contains(bc.id),
                  onSelected: (sel) => setState(() {
                    if (sel) {
                      _selectedBoundedContextIds.add(bc.id);
                    } else {
                      _selectedBoundedContextIds.remove(bc.id);
                    }
                  }),
                ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        if (capabilities.isNotEmpty) ...[
          const Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Business Capabilities',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final cap in capabilities)
                FilterChip(
                  key: ValueKey('adr-link-cap-${cap.id}'),
                  label: Text('${cap.name} (${cap.code})'),
                  selected: _selectedCapabilityIds.contains(cap.id),
                  onSelected: (sel) => setState(() {
                    if (sel) {
                      _selectedCapabilityIds.add(cap.id);
                    } else {
                      _selectedCapabilityIds.remove(cap.id);
                    }
                  }),
                ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        if (contractEntries.isNotEmpty) ...[
          const Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Modèles & Contrats',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final item in contractEntries)
                FilterChip(
                  label: Text('${item.entry.name} (${item.domain.domainCode})'),
                  selected: _selectedContractIds.contains(item.entry.id),
                  onSelected: (sel) => setState(() {
                    if (sel) {
                      _selectedContractIds.add(item.entry.id);
                    } else {
                      _selectedContractIds.remove(item.entry.id);
                    }
                  }),
                ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        if (valueObjects.isNotEmpty) ...[
          const Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Value Objects',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final vo in valueObjects)
                FilterChip(
                  label: Text(vo.label),
                  selected: _selectedValueObjectIds.contains(vo.id),
                  onSelected: (sel) => setState(() {
                    if (sel) {
                      _selectedValueObjectIds.add(vo.id);
                    } else {
                      _selectedValueObjectIds.remove(vo.id);
                    }
                  }),
                ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        if (useCases.isNotEmpty) ...[
          const Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Cas d’usage',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final uc in useCases)
                FilterChip(
                  label: Text(uc.label),
                  selected: _selectedUseCaseIds.contains(uc.id),
                  onSelected: (sel) => setState(() {
                    if (sel) {
                      _selectedUseCaseIds.add(uc.id);
                    } else {
                      _selectedUseCaseIds.remove(uc.id);
                    }
                  }),
                ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        if (sagas.isNotEmpty) ...[
          const Align(
            alignment: Alignment.centerLeft,
            child: Text('Sagas', style: TextStyle(fontWeight: FontWeight.w600)),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final s in sagas)
                FilterChip(
                  label: Text(s.label),
                  selected: _selectedSagaIds.contains(s.id),
                  onSelected: (sel) => setState(() {
                    if (sel) {
                      _selectedSagaIds.add(s.id);
                    } else {
                      _selectedSagaIds.remove(s.id);
                    }
                  }),
                ),
            ],
          ),
        ],
      ],
    );
  }
}
