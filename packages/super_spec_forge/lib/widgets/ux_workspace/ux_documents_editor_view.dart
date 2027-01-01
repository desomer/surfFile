/// Atelier structuré de l'étape UX 5 : modèles de documents éditables A4 / PDF,
/// découpage en régions (`header`, `body`, `footer`), liaisons aux objets métiers,
/// traçabilité RG et lien d'aperçu/édition dans `SuperDesigner` ([UxDocumentsEditorView]).
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shortid/shortid.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../../models/business_object_spec.dart';
import '../../models/spec_forge_project.dart';
import '../../models/spec_forge_stage.dart';
import '../../models/ux/ux_document_spec.dart';
import '../../models/ux/ux_forge_stage.dart';
import '../../models/ux/ux_navigation_spec.dart';
import '../../models/ux/ux_screen_spec.dart';
import '../../services/spec_forge_controller.dart';
import '../spec_forge_prism_scope.dart';
import '../../services/ux_project_aggregator.dart';
import '../../models/reverse_spec_moderation.dart';
import '../../services/project_wizard_moderation_tracker.dart';
import '../project_wizard_moderation_widgets.dart';
import '../reverse_spec_moderation_badge.dart';
import '../spec_chat_focus.dart';
import '../spec_split_handle.dart';
import 'ux_feature_scope_widgets.dart';
import 'ux_stage_close_button.dart';
import 'ux_super_designer_preview_dialog.dart';

/// Atelier interactif de conception des documents A4 / PDF (`DOC-xxx`) avec
/// ouverture directe en aperçu/édition dans `SuperDesigner`.
class UxDocumentsEditorView extends StatefulWidget {
  /// Construit l'atelier d'édition des documents UX connecté au [controller].
  const UxDocumentsEditorView({
    required this.controller,
    this.onJumpToSpecStage,
    super.key,
  });

  /// Contrôleur principal de la forge de spécifications et du volet UX.
  final SpecForgeController controller;

  /// Callback optionnel de saut contextuel vers une étape du wizard métier ([SpecForgeStage]).
  final void Function(SpecForgeStage stage, {String? objectId})?
  onJumpToSpecStage;

  @override
  State<UxDocumentsEditorView> createState() => _UxDocumentsEditorViewState();
}

class _UxDocumentsEditorViewState extends State<UxDocumentsEditorView> {
  static const double _defaultMasterWidth = 260.0;
  static const double _minMasterWidth = 180.0;
  static const double _minDetailWidth = 280.0;

  final GlobalKey _splitRowKey = GlobalKey();
  double _masterWidth = _defaultMasterWidth;
  bool _onlyPendingModeration = false;
  double _masterDragOffset = SpecSplitHandle.width / 2;
  UxDocumentRegion _selectedRegion = UxDocumentRegion.body;

  List<UxDocumentSpec> _visibleDocuments(
    SpecForgeProject rawProject,
    SpecForgeProject consolidatedProject,
  ) {
    final all = consolidatedProject.uxSpec.documents;
    if (widget.controller.uxScopeMode == UxWorkspaceScopeMode.wholeProject ||
        rawProject.totalFeatureCount <= 1) {
      return all;
    }
    final ownership = widget.controller.consolidatedUxOwnershipMap;
    return <UxDocumentSpec>[
      for (final d in all)
        if (ownership.ownerOfDocument(d.id)?.featureId ==
            rawProject.activeFeatureId)
          d,
    ];
  }

  List<UxRouteNode> _candidateA4RoutesForSeeding(
    SpecForgeProject rawProject,
    SpecForgeProject consolidatedProject,
  ) {
    final allA4 = consolidatedProject.uxSpec.navigation.routes
        .where((r) => r.pageType == EditorPageType.a4Document)
        .toList();
    if (widget.controller.uxScopeMode == UxWorkspaceScopeMode.wholeProject ||
        rawProject.totalFeatureCount <= 1) {
      return allA4;
    }
    final ownership = widget.controller.consolidatedUxOwnershipMap;
    return <UxRouteNode>[
      for (final r in allA4)
        if (ownership.ownerOfRoute(r.id)?.featureId ==
            rawProject.activeFeatureId)
          r,
    ];
  }

  UxDocumentSpec? _resolveSelectedDocument(List<UxDocumentSpec> visibleDocs) {
    if (visibleDocs.isEmpty) return null;
    final focusedId = widget.controller.focusedDocumentId;
    if (focusedId != null && focusedId.trim().isNotEmpty) {
      for (final d in visibleDocs) {
        if (d.id == focusedId) return d;
      }
      final needle = focusedId.trim().toLowerCase();
      for (final d in visibleDocs) {
        if (d.code.toLowerCase() == needle) return d;
      }
    }
    return visibleDocs.first;
  }

  Future<void> _openSuperDesignerPreview(
    BuildContext context,
    SpecForgeProject project,
    UxDocumentSpec document,
  ) => showUxDocumentSuperDesignerPreviewDialog(
    context,
    workspaceRoot: widget.controller.store.rootDirectory,
    project: widget.controller.project ?? project,
    document: document,
    wholeProject: true,
    modelPreferences: widget.controller.modelPreferences,
  );

  Future<void> _replaceDocument(
    SpecForgeProject project,
    UxDocumentSpec updated,
  ) async {
    final nextDocs = <UxDocumentSpec>[
      for (final d in project.uxSpec.documents)
        if (d.id == updated.id) updated else d,
    ];
    await widget.controller.updateConsolidatedUxSpec(
      project.uxSpec.copyWith(documents: nextDocs),
    );
  }

  String _nextDocumentCode(List<UxDocumentSpec> existing) {
    var maxNum = 0;
    for (final d in existing) {
      final match = RegExp(r'^DOC-(\d+)$', caseSensitive: false).firstMatch(
        d.code.trim(),
      );
      if (match != null) {
        final parsed = int.tryParse(match.group(1)!) ?? 0;
        if (parsed > maxNum) maxNum = parsed;
      }
    }
    return 'DOC-${(maxNum + 1).toString().padLeft(3, '0')}';
  }

  Future<void> _seedDocumentsFromA4Routes(
    BuildContext context,
    SpecForgeProject project,
  ) async {
    final ux = project.uxSpec;
    final raw = widget.controller.project ?? project;
    final a4Routes = _candidateA4RoutesForSeeding(raw, project);
    if (a4Routes.isEmpty) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(
          content: Text(
            'Aucune route de type Document PDF A4 n’est définie à l’étape Navigation.',
          ),
        ),
      );
      return;
    }

    final allExistingDocs = <UxDocumentSpec>[
      for (final f in raw.allFeatures) ...f.uxSpec.documents,
      ...ux.documents,
    ];
    final existingDocs = List<UxDocumentSpec>.from(ux.documents);
    final defaultObj =
        project.businessObjects.where((o) => o.aggregateRoot).firstOrNull ??
        project.businessObjects.firstOrNull;
    var added = 0;

    for (final route in a4Routes) {
      final alreadyCovered = existingDocs.any(
        (d) => d.routeId.toLowerCase() == route.id.toLowerCase(),
      );
      if (alreadyCovered) continue;
      final code = _nextDocumentCode(<UxDocumentSpec>[
        ...allExistingDocs,
        ...existingDocs,
      ]);
      final token = shortid.generate().replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
      existingDocs.add(
        UxDocumentSpec(
          id: 'doc_${token.isEmpty ? existingDocs.length + 1 : token}',
          code: code,
          name: route.title,
          routeId: route.id,
          primaryObjectId: defaultObj?.id ?? '',
          personaIds: route.allowedPersonaIds,
          businessRuleIds: route.permissionRuleIds,
        ),
      );
      added++;
    }

    if (added == 0) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(
          content: Text('Toutes les routes A4 disposent déjà d’un document.'),
        ),
      );
      return;
    }

    await widget.controller.updateConsolidatedUxSpec(
      ux.copyWith(documents: existingDocs),
    );
    if (!mounted) return;
    widget.controller.focusUxItem(
      journeyId: widget.controller.focusedJourneyId,
      routeId: existingDocs.last.routeId,
      screenId: widget.controller.focusedScreenId,
      documentId: existingDocs.last.id,
    );
  }

  Future<void> _openDocumentMetaDialog(
    BuildContext context,
    SpecForgeProject project, {
    UxDocumentSpec? existing,
  }) async {
    final raw = widget.controller.project ?? project;
    final edited = await showDialog<UxDocumentSpec>(
      context: context,
      builder: (_) => _DocumentMetaDialog(
        project: project,
        existing: existing,
        suggestedCode:
            existing?.code ??
            (raw.totalFeatureCount > 1
                ? UxProjectAggregator.nextDocumentCode(raw)
                : _nextDocumentCode(project.uxSpec.documents)),
      ),
    );
    if (edited == null || !mounted) return;

    final freshProject = widget.controller.consolidatedUxProject ?? project;
    if (existing == null) {
      final nextDocs = <UxDocumentSpec>[...freshProject.uxSpec.documents, edited];
      await widget.controller.updateConsolidatedUxSpec(
        freshProject.uxSpec.copyWith(documents: nextDocs),
      );
      if (!mounted) return;
      widget.controller.focusUxItem(
        journeyId: widget.controller.focusedJourneyId,
        routeId: edited.routeId.isNotEmpty
            ? edited.routeId
            : widget.controller.focusedRouteId,
        screenId: widget.controller.focusedScreenId,
        documentId: edited.id,
      );
    } else {
      await _replaceDocument(freshProject, edited);
    }
  }

  Future<void> _deleteDocument(
    BuildContext context,
    SpecForgeProject project,
    UxDocumentSpec target,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer le document ?'),
        content: Text(
          'Voulez-vous supprimer le modèle de document « ${target.code} — ${target.name} » ?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final nextDocs = project.uxSpec.documents
        .where((d) => d.id != target.id)
        .toList();
    await widget.controller.updateConsolidatedUxSpec(
      project.uxSpec.copyWith(documents: nextDocs),
    );
    if (!mounted) return;
    final raw = widget.controller.project;
    final consolidated = widget.controller.consolidatedUxProject;
    final remainingVisible = (raw != null && consolidated != null)
        ? _visibleDocuments(raw, consolidated)
        : nextDocs;
    widget.controller.focusUxItem(
      journeyId: widget.controller.focusedJourneyId,
      routeId: widget.controller.focusedRouteId,
      screenId: widget.controller.focusedScreenId,
      documentId: remainingVisible.firstOrNull?.id,
    );
  }

  Future<void> _openSectionDialog(
    BuildContext context,
    SpecForgeProject project,
    UxDocumentSpec doc, {
    UxDocumentSectionSpec? existing,
    UxDocumentRegion? initialRegion,
  }) async {
    final edited = await showDialog<UxDocumentSectionSpec>(
      context: context,
      builder: (_) => _DocumentSectionDialog(
        project: project,
        document: doc,
        existing: existing,
        initialRegion: initialRegion ?? _selectedRegion,
      ),
    );
    if (edited == null || !mounted) return;

    final List<UxDocumentSectionSpec> nextSections;
    if (existing == null) {
      nextSections = <UxDocumentSectionSpec>[...doc.sections, edited];
    } else {
      nextSections = <UxDocumentSectionSpec>[
        for (final s in doc.sections) if (s.id == existing.id) edited else s,
      ];
    }
    await _replaceDocument(project, doc.copyWith(sections: nextSections));
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final rawProject = widget.controller.project;
        final project = widget.controller.consolidatedUxProject;
        if (rawProject == null || project == null) {
          return const SizedBox.shrink();
        }

        final theme = Theme.of(context);
        final colors = theme.colorScheme;
        final allVisibleDocs = _visibleDocuments(rawProject, project);
        final moderation = projectPrunedModeration(rawProject);
        final effectiveOnlyPending =
            _onlyPendingModeration &&
            moderation.pendingCountForKinds(
                  ProjectWizardModerationTracker.uxDocumentsKinds,
                ) >
                0;
        final visibleDocs = effectiveOnlyPending
            ? allVisibleDocs
                  .where(
                    (d) => moderation.hasPendingFor(
                      ReverseSpecArtifactKind.uxDocument,
                      d.id,
                    ),
                  )
                  .toList()
            : allVisibleDocs;
        final selectedDoc = _resolveSelectedDocument(visibleDocs);

        return Column(
          key: const ValueKey('ux-documents-editor-view'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildTopBar(
              context,
              rawProject,
              project,
              visibleDocs,
              selectedDoc,
              theme,
              colors,
            ),
            ProjectModerationBanner(
              bannerKey: const ValueKey('ux-documents-moderation-banner'),
              controller: widget.controller,
              kinds: ProjectWizardModerationTracker.uxDocumentsKinds,
              onlyPendingFilter: effectiveOnlyPending,
              onToggleOnlyPending: (v) =>
                  setState(() => _onlyPendingModeration = v),
            ),
            Divider(height: 1, color: colors.outlineVariant),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final isCompact =
                      constraints.maxWidth <
                      (_minMasterWidth +
                          _minDetailWidth +
                          SpecSplitHandle.width +
                          40);
                  if (visibleDocs.isEmpty) {
                    return _buildEmptyWorkspace(context, project, theme, colors);
                  }
                  if (isCompact) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          height: 140,
                          child: _buildMasterList(
                            context,
                            project,
                            visibleDocs,
                            selectedDoc,
                            theme,
                            colors,
                          ),
                        ),
                        Divider(height: 1, color: colors.outlineVariant),
                        Expanded(
                          child: _buildDetailWorkspace(
                            context,
                            project,
                            selectedDoc!,
                            theme,
                            colors,
                          ),
                        ),
                      ],
                    );
                  }

                  final maxMaster =
                      (constraints.maxWidth -
                              _minDetailWidth -
                              SpecSplitHandle.width)
                          .clamp(_minMasterWidth, 420.0);
                  final effectiveMaster = _masterWidth.clamp(
                    _minMasterWidth,
                    maxMaster,
                  );

                  return Row(
                    key: _splitRowKey,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        width: effectiveMaster,
                        child: _buildMasterList(
                          context,
                          project,
                          visibleDocs,
                          selectedDoc,
                          theme,
                          colors,
                        ),
                      ),
                      SpecSplitHandle(
                        onHorizontalDragDown: (details) {
                          final box =
                              _splitRowKey.currentContext?.findRenderObject()
                                  as RenderBox?;
                          if (box != null) {
                            final localX = box
                                .globalToLocal(details.globalPosition)
                                .dx;
                            _masterDragOffset = (localX - effectiveMaster)
                                .clamp(0.0, SpecSplitHandle.width);
                          }
                        },
                        onHorizontalDragUpdate: (details) {
                          final box =
                              _splitRowKey.currentContext?.findRenderObject()
                                  as RenderBox?;
                          if (box == null) return;
                          final localX = box
                              .globalToLocal(details.globalPosition)
                              .dx;
                          setState(() {
                            _masterWidth = (localX - _masterDragOffset).clamp(
                              _minMasterWidth,
                              maxMaster,
                            );
                          });
                        },
                      ),
                      Expanded(
                        child: _buildDetailWorkspace(
                          context,
                          project,
                          selectedDoc!,
                          theme,
                          colors,
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildTopBar(
    BuildContext context,
    SpecForgeProject rawProject,
    SpecForgeProject project,
    List<UxDocumentSpec> visibleDocs,
    UxDocumentSpec? selectedDoc,
    ThemeData theme,
    ColorScheme colors,
  ) {
    final a4RoutesCount = _candidateA4RoutesForSeeding(rawProject, project).length;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.description_outlined,
                    size: 20,
                    color: colors.primary,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'Documents & Éditions A4',
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _DocBadge(
                    label: visibleDocs.length == project.uxSpec.documents.length
                        ? '${visibleDocs.length}'
                        : '${visibleDocs.length}/${project.uxSpec.documents.length}',
                    background: colors.primaryContainer,
                    foreground: colors.onPrimaryContainer,
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  UxStageCloseButton(
                    key: const ValueKey('ux-documents-close-stage-btn'),
                    controller: widget.controller,
                    stage: UxForgeStage.documentBlueprints,
                  ),
                  if (a4RoutesCount > 0)
                    OutlinedButton.icon(
                      key: const ValueKey('ux-seed-docs-from-routes-btn'),
                      onPressed: SpecForgePrismScope.of(context).canEdit
                          ? () => _seedDocumentsFromA4Routes(context, project)
                          : null,
                      icon: const Icon(Icons.auto_fix_high_rounded, size: 16),
                      label: const Text('Créer depuis routes A4'),
                    ),
                  FilledButton.icon(
                    key: const ValueKey('ux-add-document-btn'),
                    onPressed: SpecForgePrismScope.of(context).canEdit
                        ? () => _openDocumentMetaDialog(context, project)
                        : null,
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: const Text('+ Nouveau document'),
                  ),
                ],
              ),
            ],
          ),
          if (widget.onJumpToSpecStage != null) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Pont Métier :',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                TextButton.icon(
                  key: const ValueKey('ux-docs-jump-objects-btn'),
                  onPressed: () {
                    final objId = selectedDoc?.primaryObjectId.trim();
                    widget.onJumpToSpecStage!(
                      SpecForgeStage.businessObjects,
                      objectId: (objId == null || objId.isEmpty) ? null : objId,
                    );
                  },
                  icon: const Icon(Icons.open_in_new_rounded, size: 15),
                  label: const Text('Objets métiers ↗'),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                ),
                TextButton.icon(
                  key: const ValueKey('ux-docs-jump-rules-btn'),
                  onPressed: () =>
                      widget.onJumpToSpecStage!(SpecForgeStage.businessRules),
                  icon: const Icon(Icons.open_in_new_rounded, size: 15),
                  label: const Text('Règles RG ↗'),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildEmptyWorkspace(
    BuildContext context,
    SpecForgeProject project,
    ThemeData theme,
    ColorScheme colors,
  ) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.picture_as_pdf_outlined,
                size: 48,
                color: colors.primary.withValues(alpha: 0.75),
              ),
              const SizedBox(height: 12),
              Text(
                'Aucun modèle de document A4 / PDF',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                'Définissez vos documents imprimables ou exportables en PDF (devis, factures, bons, rapports) et prévisualisez-les directement au format A4 dans SuperDesigner.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => _openDocumentMetaDialog(context, project),
                icon: const Icon(Icons.add_rounded, size: 16),
                label: const Text('+ Nouveau document'),
              ),
              if (widget.controller.uxScopeMode ==
                      UxWorkspaceScopeMode.activeFeature &&
                  widget.controller.project != null)
                UxSiblingItemsHintBanner(
                  activeFeatureLabel:
                      widget.controller.project!.activeFeature.displayLabel,
                  siblingItemCount: UxProjectAggregator.countSiblingUxItems(
                    widget.controller.project!,
                  ).documentCount,
                  itemNounPlural: 'document(s)',
                  onShowWholeProject: () => widget.controller.setUxScopeMode(
                    UxWorkspaceScopeMode.wholeProject,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMasterList(
    BuildContext context,
    SpecForgeProject project,
    List<UxDocumentSpec> docs,
    UxDocumentSpec? selectedDoc,
    ThemeData theme,
    ColorScheme colors,
  ) {
    return ListView.builder(
      padding: const EdgeInsets.all(10),
      itemCount: docs.length,
      itemBuilder: (context, index) {
        final doc = docs[index];
        final isSelected = selectedDoc?.id == doc.id;
        final primaryObj = doc.primaryObjectId.trim().isNotEmpty
            ? project.findBusinessObject(doc.primaryObjectId)
            : null;
        final rawProject = widget.controller.project;
        final owner =
            widget.controller.uxScopeMode ==
                    UxWorkspaceScopeMode.wholeProject &&
                rawProject != null &&
                rawProject.totalFeatureCount > 1
            ? widget.controller.consolidatedUxOwnershipMap.ownerOfDocument(
                doc.id,
              )
            : null;

        final moderation = rawProject == null
            ? ReverseSpecModerationRegistry.empty
            : projectPrunedModeration(rawProject);
        final modStyle = moderationCardDecoration(
          moderation.entryFor(ReverseSpecArtifactKind.uxDocument, doc.id),
          colors,
        );

        return Card(
          elevation: 0,
          margin: const EdgeInsets.only(bottom: 8),
          color:
              modStyle.cardBg ??
              (isSelected
                  ? colors.primaryContainer.withValues(alpha: 0.45)
                  : colors.surfaceContainerLow),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(
              color:
                  modStyle.cardBorder ??
                  (isSelected ? colors.primary : colors.outlineVariant),
              width: modStyle.cardBorder != null
                  ? modStyle.borderWidth
                  : (isSelected ? 1.5 : 1.0),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: ValueKey('ux-document-master-card-${doc.id}'),
            onTap: () => widget.controller.focusUxItem(
              journeyId: widget.controller.focusedJourneyId,
              routeId: doc.routeId.isNotEmpty
                  ? doc.routeId
                  : widget.controller.focusedRouteId,
              screenId: widget.controller.focusedScreenId,
              documentId: doc.id,
            ),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (moderation.entryFor(
                        ReverseSpecArtifactKind.uxDocument,
                        doc.id,
                      ) !=
                      null) ...[
                    ProjectModerationBadge(
                      controller: widget.controller,
                      kind: ReverseSpecArtifactKind.uxDocument,
                      artifactId: doc.id,
                      registry: moderation,
                    ),
                    const SizedBox(height: 6),
                  ],
                  Row(
                    children: [
                      _DocBadge(
                        label: doc.code,
                        background: isSelected
                            ? colors.primary
                            : colors.secondaryContainer,
                        foreground: isSelected
                            ? colors.onPrimary
                            : colors.onSecondaryContainer,
                      ),
                      SpecChatFocusToggle(itemId: doc.id),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          doc.effectiveFileName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.onSurfaceVariant,
                            fontFamily: 'monospace',
                          ),
                        ),
                      ),
                      IconButton(
                        key: ValueKey('ux-doc-preview-icon-${doc.id}'),
                        tooltip: 'Aperçu SuperDesigner A4 (${doc.code})',
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 26,
                          minHeight: 26,
                        ),
                        icon: Icon(
                          Icons.preview_rounded,
                          size: 16,
                          color: colors.primary,
                        ),
                        onPressed: SpecForgePrismScope.of(context).canEdit
                            ? () {
                                widget.controller.focusUxItem(
                                  journeyId: widget.controller.focusedJourneyId,
                                  routeId: doc.routeId.isNotEmpty
                                      ? doc.routeId
                                      : widget.controller.focusedRouteId,
                                  screenId: widget.controller.focusedScreenId,
                                  documentId: doc.id,
                                );
                                _openSuperDesignerPreview(context, project, doc);
                              }
                            : null,
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    doc.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      if (owner != null && rawProject != null)
                        UxFeatureOwnerBadge(
                          key: ValueKey('ux-doc-feat-badge-${doc.id}'),
                          owner: owner,
                          activeFeatureId: rawProject.activeFeatureId,
                          onTapFeature: () => unawaited(
                            widget.controller.selectActiveFeature(
                              owner.featureId,
                            ),
                          ),
                        ),
                      _DocBadge(
                        label: 'A4 ${doc.orientation.label}',
                        background: colors.surfaceContainerHighest,
                        foreground: colors.onSurfaceVariant,
                      ),
                      if (primaryObj != null)
                        _DocBadge(
                          icon: Icons.hub_outlined,
                          label: primaryObj.name,
                          background: colors.tertiaryContainer.withValues(
                            alpha: 0.65,
                          ),
                          foreground: colors.onTertiaryContainer,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildDetailWorkspace(
    BuildContext context,
    SpecForgeProject project,
    UxDocumentSpec doc,
    ThemeData theme,
    ColorScheme colors,
  ) {
    final primaryObj = doc.primaryObjectId.trim().isNotEmpty
        ? project.findBusinessObject(doc.primaryObjectId)
        : null;
    final route = doc.routeId.trim().isNotEmpty
        ? project.uxSpec.navigation.findRoute(doc.routeId)
        : null;

    return DefaultTabController(
      length: 2,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
            child: Wrap(
              spacing: 10,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _DocBadge(
                            label: doc.code,
                            background: colors.primaryContainer,
                            foreground: colors.onPrimaryContainer,
                          ),
                          Text(
                            doc.name,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          _DocBadge(
                            icon: Icons.aspect_ratio_rounded,
                            label: 'A4 ${doc.orientation.label}',
                            background: colors.secondaryContainer,
                            foreground: colors.onSecondaryContainer,
                          ),
                          _DocBadge(
                            icon: Icons.picture_as_pdf_outlined,
                            label: doc.effectiveFileName,
                            background: colors.surfaceContainerHighest,
                            foreground: colors.onSurfaceVariant,
                          ),
                          if (route != null)
                            _DocBadge(
                              icon: Icons.route_outlined,
                              label: route.path,
                              background: colors.surfaceContainerHighest,
                              foreground: colors.onSurfaceVariant,
                            ),
                          if (primaryObj != null)
                            _DocBadge(
                              icon: Icons.hub_outlined,
                              label: primaryObj.name,
                              background: colors.tertiaryContainer,
                              foreground: colors.onTertiaryContainer,
                            ),
                        ],
                      ),
                      if (doc.purpose.trim().isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          doc.purpose,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Tooltip(
                      message:
                          'Ouvrir la feuille A4 interactive dans SuperDesigner (aperçu live, édition visuelle, export PDF et Vibe IA)',
                      child: FilledButton.tonalIcon(
                        key: const ValueKey('ux-doc-preview-super-designer-btn'),
                        onPressed: SpecForgePrismScope.of(context).canEdit
                            ? () => _openSuperDesignerPreview(context, project, doc)
                            : null,
                        icon: const Icon(Icons.preview_rounded, size: 16),
                        label: const Text('Aperçu SuperDesigner'),
                        style: FilledButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                    ),
                    OutlinedButton.icon(
                      key: const ValueKey('ux-edit-doc-meta-btn'),
                      onPressed: SpecForgePrismScope.of(context).canEdit
                          ? () => _openDocumentMetaDialog(context, project, existing: doc)
                          : null,
                      icon: const Icon(Icons.edit_outlined, size: 16),
                      label: const Text('Métadonnées'),
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Supprimer ce document',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                      onPressed: SpecForgePrismScope.of(context).canEdit
                          ? () => _deleteDocument(context, project, doc)
                          : null,
                    ),
                  ],
                ),
              ],
            ),
          ),
          TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: 'Feuille A4 & Sections (${doc.sections.length})'),
              Tab(
                text:
                    'Règles RG & Traçabilité (${doc.businessRuleIds.length})',
              ),
            ],
          ),
          const Divider(height: 1),
          Expanded(
            child: TabBarView(
              children: [
                _buildSectionsTab(context, project, doc, theme, colors),
                _buildTraceabilityTab(context, project, doc, theme, colors),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionsTab(
    BuildContext context,
    SpecForgeProject project,
    UxDocumentSpec doc,
    ThemeData theme,
    ColorScheme colors,
  ) {
    final regionSections = doc.sectionsForRegion(_selectedRegion);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Réglages rapides de la feuille A4
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: colors.outlineVariant),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SegmentedButton<UxDocumentOrientation>(
                  key: const ValueKey('ux-doc-orientation-selector'),
                  showSelectedIcon: false,
                  style: const ButtonStyle(
                    visualDensity: VisualDensity.compact,
                  ),
                  segments: const [
                    ButtonSegment(
                      value: UxDocumentOrientation.portrait,
                      icon: Icon(Icons.stay_current_portrait_rounded, size: 15),
                      label: Text('Portrait'),
                    ),
                    ButtonSegment(
                      value: UxDocumentOrientation.landscape,
                      icon: Icon(
                        Icons.stay_current_landscape_rounded,
                        size: 15,
                      ),
                      label: Text('Paysage'),
                    ),
                  ],
                  selected: {doc.orientation},
                  onSelectionChanged: (sel) {
                    _replaceDocument(
                      project,
                      doc.copyWith(orientation: sel.first),
                    );
                  },
                ),
                FilterChip(
                  visualDensity: VisualDensity.compact,
                  label: const Text('Numérotation pages'),
                  selected: doc.showPageNumbers,
                  onSelected: (v) => _replaceDocument(
                    project,
                    doc.copyWith(showPageNumbers: v),
                  ),
                ),
                FilterChip(
                  visualDensity: VisualDensity.compact,
                  label: const Text('Répéter en-tête / pied'),
                  selected: doc.repeatHeaderFooter,
                  onSelected: (v) => _replaceDocument(
                    project,
                    doc.copyWith(repeatHeaderFooter: v),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Sélecteur visuel des 3 régions A4 (En-tête, Corps, Pied)
        Card(
          elevation: 0,
          color: colors.surfaceContainerLowest,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: colors.outlineVariant),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Gabarit de la feuille A4 (${doc.orientation.label})',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                for (final region in UxDocumentRegion.values) ...[
                  if (region != UxDocumentRegion.header)
                    const SizedBox(height: 6),
                  _buildRegionBox(doc, region, theme, colors),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Sections de la région sélectionnée
        Wrap(
          spacing: 8,
          runSpacing: 6,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'Sections — ${_selectedRegion.label} (${regionSections.length})',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            FilledButton.tonalIcon(
              key: const ValueKey('ux-doc-add-section-btn'),
              onPressed: () => _openSectionDialog(
                context,
                project,
                doc,
                initialRegion: _selectedRegion,
              ),
              icon: const Icon(Icons.add_rounded, size: 16),
              label: const Text('+ Section'),
              style: FilledButton.styleFrom(
                visualDensity: VisualDensity.compact,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (regionSections.isEmpty)
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: BorderSide(color: colors.outlineVariant),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                'Aucune section dans « ${_selectedRegion.label} ».',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
          )
        else
          for (final sec in regionSections)
            Card(
              elevation: 0,
              margin: const EdgeInsets.only(bottom: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: BorderSide(color: colors.outlineVariant),
              ),
              child: ListTile(
                dense: true,
                title: Text(
                  sec.title,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  [
                    sec.kind.label,
                    if (sec.attributeNames.isNotEmpty)
                      'Champs : ${sec.attributeNames.join(', ')}',
                    if (sec.summary.isNotEmpty) sec.summary,
                  ].join(' · '),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.edit_outlined, size: 17),
                      onPressed: () => _openSectionDialog(
                        context,
                        project,
                        doc,
                        existing: sec,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline_rounded, size: 17),
                      onPressed: () {
                        final next = doc.sections
                            .where((s) => s.id != sec.id)
                            .toList();
                        _replaceDocument(
                          project,
                          doc.copyWith(sections: next),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
      ],
    );
  }

  Widget _buildRegionBox(
    UxDocumentSpec doc,
    UxDocumentRegion region,
    ThemeData theme,
    ColorScheme colors,
  ) {
    final isSelected = _selectedRegion == region;
    final secs = doc.sectionsForRegion(region);
    final minHeight = region == UxDocumentRegion.body ? 84.0 : 52.0;

    return InkWell(
      key: ValueKey('ux-doc-region-${region.name}'),
      borderRadius: BorderRadius.circular(8),
      onTap: () => setState(() => _selectedRegion = region),
      child: Container(
        constraints: BoxConstraints(minHeight: minHeight),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? colors.primaryContainer.withValues(alpha: 0.45)
              : colors.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected ? colors.primary : colors.outlineVariant,
            width: isSelected ? 1.5 : 1.0,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    region.label,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: isSelected
                          ? colors.onPrimaryContainer
                          : colors.onSurface,
                    ),
                  ),
                ),
                Text(
                  '${secs.length} bloc(s)',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            if (secs.isNotEmpty) ...[
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final s in secs)
                    _DocBadge(
                      label: '${s.title} (${s.kind.label})',
                      background: colors.surfaceContainerHighest,
                      foreground: colors.onSurfaceVariant,
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildTraceabilityTab(
    BuildContext context,
    SpecForgeProject project,
    UxDocumentSpec doc,
    ThemeData theme,
    ColorScheme colors,
  ) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Règles de gestion applicables (${doc.businessRuleIds.length})',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        if (project.businessRules.isEmpty)
          Text(
            'Aucune règle de gestion définie dans le projet.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          )
        else
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final rule in project.businessRules)
                FilterChip(
                  visualDensity: VisualDensity.compact,
                  label: Text('${rule.code} — ${rule.title}'),
                  selected:
                      doc.businessRuleIds.contains(rule.id) ||
                      doc.businessRuleIds.contains(rule.code),
                  onSelected: (checked) {
                    final next = List<String>.from(doc.businessRuleIds);
                    if (checked) {
                      if (!next.contains(rule.id)) next.add(rule.id);
                    } else {
                      next.remove(rule.id);
                      next.remove(rule.code);
                    }
                    _replaceDocument(
                      project,
                      doc.copyWith(businessRuleIds: next),
                    );
                  },
                ),
            ],
          ),
        const SizedBox(height: 18),
        Text(
          'Personas destinataires (${doc.personaIds.length})',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        if (project.vision.personas.isEmpty)
          Text(
            'Aucun persona défini.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          )
        else
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final p in project.vision.personas)
                FilterChip(
                  visualDensity: VisualDensity.compact,
                  label: Text(p.name),
                  selected: doc.personaIds.contains(p.id),
                  onSelected: (checked) {
                    final next = List<String>.from(doc.personaIds);
                    if (checked) {
                      if (!next.contains(p.id)) next.add(p.id);
                    } else {
                      next.remove(p.id);
                    }
                    _replaceDocument(project, doc.copyWith(personaIds: next));
                  },
                ),
            ],
          ),
      ],
    );
  }
}

class _DocumentMetaDialog extends StatefulWidget {
  const _DocumentMetaDialog({
    required this.project,
    required this.suggestedCode,
    this.existing,
  });

  final SpecForgeProject project;
  final String suggestedCode;
  final UxDocumentSpec? existing;

  @override
  State<_DocumentMetaDialog> createState() => _DocumentMetaDialogState();
}

class _DocumentMetaDialogState extends State<_DocumentMetaDialog> {
  late final TextEditingController _codeCtrl;
  late final TextEditingController _nameCtrl;
  late final TextEditingController _purposeCtrl;
  late final TextEditingController _fileCtrl;
  late UxDocumentOrientation _orientation;
  late String _primaryObjectId;
  late String _routeId;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _codeCtrl = TextEditingController(text: e?.code ?? widget.suggestedCode);
    _nameCtrl = TextEditingController(text: e?.name ?? '');
    _purposeCtrl = TextEditingController(text: e?.purpose ?? '');
    _fileCtrl = TextEditingController(text: e?.defaultFileName ?? '');
    _orientation = e?.orientation ?? UxDocumentOrientation.portrait;
    _primaryObjectId =
        e?.primaryObjectId ??
        (widget.project.businessObjects.firstOrNull?.id ?? '');
    _routeId = e?.routeId ?? '';
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    _nameCtrl.dispose();
    _purposeCtrl.dispose();
    _fileCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _nameCtrl.text.trim();
    final code = _codeCtrl.text.trim();
    if (name.isEmpty || code.isEmpty) return;
    final token = shortid.generate().replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
    final doc = (widget.existing ??
            UxDocumentSpec(
              id: 'doc_${token.isEmpty ? '1' : token}',
              code: code,
              name: name,
              primaryObjectId: _primaryObjectId,
            ))
        .copyWith(
          code: code,
          name: name,
          purpose: _purposeCtrl.text.trim(),
          defaultFileName: _fileCtrl.text.trim(),
          orientation: _orientation,
          primaryObjectId: _primaryObjectId,
          routeId: _routeId,
        );
    Navigator.of(context).pop(doc);
  }

  @override
  Widget build(BuildContext context) {
    final objects = widget.project.businessObjects;
    final routes = widget.project.uxSpec.navigation.routes;

    return AlertDialog(
      title: Text(
        widget.existing == null
            ? 'Nouveau document A4 / PDF'
            : 'Métadonnées du document',
      ),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  SizedBox(
                    width: 120,
                    child: TextField(
                      key: const ValueKey('ux-doc-meta-code-field'),
                      controller: _codeCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Code',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      key: const ValueKey('ux-doc-meta-name-field'),
                      controller: _nameCtrl,
                      autofocus: true,
                      decoration: const InputDecoration(
                        labelText: 'Nom du document',
                        hintText: 'Ex. Facture client détaillée',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _purposeCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Objectif métier / contexte d’émission',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<UxDocumentOrientation>(
                      initialValue: _orientation,
                      decoration: const InputDecoration(
                        labelText: 'Orientation A4',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: [
                        for (final o in UxDocumentOrientation.values)
                          DropdownMenuItem(value: o, child: Text(o.label)),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _orientation = v);
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _fileCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Fichier PDF par défaut',
                        hintText: 'facture.pdf',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: objects.any((o) => o.id == _primaryObjectId)
                    ? _primaryObjectId
                    : '',
                decoration: const InputDecoration(
                  labelText: 'Objet métier principal',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                items: [
                  const DropdownMenuItem(value: '', child: Text('Aucun')),
                  for (final BusinessObjectSpec o in objects)
                    DropdownMenuItem(
                      value: o.id,
                      child: Text('${o.name} (${o.technicalName})'),
                    ),
                ],
                onChanged: (v) => setState(() => _primaryObjectId = v ?? ''),
              ),
              if (routes.isNotEmpty) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: routes.any((r) => r.id == _routeId)
                      ? _routeId
                      : '',
                  decoration: const InputDecoration(
                    labelText: 'Route associée (optionnel)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: '',
                      child: Text('Auto (/documents/...)'),
                    ),
                    for (final r in routes)
                      DropdownMenuItem(
                        value: r.id,
                        child: Text('${r.path} — ${r.title}'),
                      ),
                  ],
                  onChanged: (v) => setState(() => _routeId = v ?? ''),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          key: const ValueKey('ux-doc-meta-save-btn'),
          onPressed: _submit,
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}

class _DocumentSectionDialog extends StatefulWidget {
  const _DocumentSectionDialog({
    required this.project,
    required this.document,
    required this.initialRegion,
    this.existing,
  });

  final SpecForgeProject project;
  final UxDocumentSpec document;
  final UxDocumentRegion initialRegion;
  final UxDocumentSectionSpec? existing;

  @override
  State<_DocumentSectionDialog> createState() => _DocumentSectionDialogState();
}

class _DocumentSectionDialogState extends State<_DocumentSectionDialog> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _summaryCtrl;
  late UxDocumentRegion _region;
  late UxWidgetKind _kind;
  late String _objectId;
  late Set<String> _selectedAttrs;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _titleCtrl = TextEditingController(text: e?.title ?? '');
    _summaryCtrl = TextEditingController(text: e?.summary ?? '');
    _region = e?.region ?? widget.initialRegion;
    _kind = e?.kind ?? UxWidgetKind.detailCard;
    _objectId = e?.businessObjectId.isNotEmpty == true
        ? e!.businessObjectId
        : widget.document.primaryObjectId;
    _selectedAttrs = Set<String>.from(e?.attributeNames ?? const <String>[]);
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _summaryCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final selectedObj = _objectId.isNotEmpty
        ? widget.project.findBusinessObject(_objectId)
        : null;
    const allowedKinds = <UxWidgetKind>[
      UxWidgetKind.detailCard,
      UxWidgetKind.dataTable,
      UxWidgetKind.kpiRow,
      UxWidgetKind.statusBanner,
    ];

    return AlertDialog(
      title: Text(
        widget.existing == null ? 'Nouvelle section A4' : 'Modifier la section',
      ),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const ValueKey('ux-doc-sec-title-field'),
                controller: _titleCtrl,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Titre de la section',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<UxDocumentRegion>(
                      initialValue: _region,
                      decoration: const InputDecoration(
                        labelText: 'Région A4',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: [
                        for (final r in UxDocumentRegion.values)
                          DropdownMenuItem(value: r, child: Text(r.label)),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _region = v);
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<UxWidgetKind>(
                      initialValue: allowedKinds.contains(_kind)
                          ? _kind
                          : UxWidgetKind.detailCard,
                      decoration: const InputDecoration(
                        labelText: 'Type de bloc',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: [
                        for (final k in allowedKinds)
                          DropdownMenuItem(value: k, child: Text(k.label)),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _kind = v);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: widget.project.businessObjects.any(
                  (o) => o.id == _objectId,
                )
                    ? _objectId
                    : '',
                decoration: const InputDecoration(
                  labelText: 'Objet métier lié',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                items: [
                  const DropdownMenuItem(value: '', child: Text('Aucun')),
                  for (final o in widget.project.businessObjects)
                    DropdownMenuItem(value: o.id, child: Text(o.name)),
                ],
                onChanged: (v) => setState(() {
                  _objectId = v ?? '';
                  _selectedAttrs.clear();
                }),
              ),
              if (selectedObj != null && selectedObj.attributes.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final attr in selectedObj.attributes)
                      FilterChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(attr.name),
                        selected: _selectedAttrs.contains(attr.name),
                        onSelected: (v) => setState(() {
                          if (v) {
                            _selectedAttrs.add(attr.name);
                          } else {
                            _selectedAttrs.remove(attr.name);
                          }
                        }),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                controller: _summaryCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Consignes / résumé de mise en forme',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          key: const ValueKey('ux-doc-sec-save-btn'),
          onPressed: () {
            final title = _titleCtrl.text.trim();
            if (title.isEmpty) return;
            final token = shortid.generate().replaceAll(
              RegExp(r'[^A-Za-z0-9]'),
              '',
            );
            Navigator.of(context).pop(
              UxDocumentSectionSpec(
                id: widget.existing?.id ?? 'sec_${token.isEmpty ? '1' : token}',
                region: _region,
                title: title,
                kind: _kind,
                businessObjectId: _objectId,
                attributeNames: _selectedAttrs.toList(),
                summary: _summaryCtrl.text.trim(),
              ),
            );
          },
          child: const Text('Valider'),
        ),
      ],
    );
  }
}

class _DocBadge extends StatelessWidget {
  const _DocBadge({
    required this.label,
    required this.background,
    required this.foreground,
    this.icon,
  });

  final String label;
  final Color background;
  final Color foreground;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: foreground),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: foreground,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
