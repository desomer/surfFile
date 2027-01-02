/// Atelier structuré de l'étape 4 : **Event Storming DSL v1.0**
/// (1 fichier `<slug>.es.yaml` par Bounded Context, 3 vues : Frise chronologique
/// par étapes, Catalogue `ACT/AGG/EXT`, YAML `.es.yaml` & schéma JSON)
/// ([EventStormingEditorView]).
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/event_storming_spec.dart';
import '../../models/reverse_spec_moderation.dart';
import '../../models/spec_coherence_issue.dart';
import '../../models/spec_forge_project.dart';
import '../../models/spec_forge_stage.dart';
import '../../services/exporters/event_storming_dsl_codec.dart';
import '../../services/project_wizard_moderation_tracker.dart';
import '../../services/spec_forge_controller.dart';
import '../spec_chat_focus.dart';
import '../project_wizard_moderation_widgets.dart';
import '../reverse_spec_moderation_badge.dart';
import '../spec_anomaly_dialog.dart';
import '../spec_focus_highlight.dart';
import '../spec_forge_glass.dart';
import '../spec_forge_prism_scope.dart';
import '../spec_split_handle.dart';
import 'event_storming/event_storming_dialogs.dart';
import 'event_storming/event_storming_step_column.dart';
import 'spec_forge_notions_help_dialog.dart';

/// Vue interactive de l'étape 4 Event Storming (DSL v1.0) pour un [SpecForgeProject].
class EventStormingEditorView extends StatefulWidget {
  /// Crée l'atelier connecté au [controller].
  const EventStormingEditorView({required this.controller, super.key});

  /// Contrôleur principal orchestrant l'état, Undo/Redo et les appels IA.
  final SpecForgeController controller;

  @override
  State<EventStormingEditorView> createState() =>
      _EventStormingEditorViewState();
}

class _EventStormingEditorViewState extends State<EventStormingEditorView> {
  static const double _defaultMasterWidth = 256.0;
  static const double _minMasterWidth = 180.0;
  static const double _minDetailWidth = 280.0;

  final GlobalKey _splitRowKey = GlobalKey();
  final ScrollController _timelineScrollController = ScrollController();
  final ScrollController _timelineVerticalScrollController = ScrollController();
  double _masterDragOffset = SpecSplitHandle.width / 2;
  bool _onlyPendingModeration = false;

  @override
  void dispose() {
    _timelineScrollController.dispose();
    _timelineVerticalScrollController.dispose();
    super.dispose();
  }

  /// Faux en lecture seule : mode Lecteur ou feature close.
  bool get _canEdit => SpecForgePrismScope.of(context).canEdit;

  Future<void> _importYaml(BuildContext context) async {
    final yaml = await showEventStormYamlImportDialog(context);
    if (yaml == null || !context.mounted) return;
    try {
      final res = await widget.controller.importEventStormingYaml(yaml);
      if (!context.mounted || res == null) return;
      final msg = res.createdNew
          ? 'Bounded Context « ${res.boundedContext} » importé.'
          : 'Bounded Context « ${res.boundedContext} » mis à jour depuis YAML.';
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text(msg)));
    } on FormatException catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text('Erreur YAML : ${e.message}')));
    }
  }

  Future<void> _promotePolicy(
    BuildContext context, {
    required String documentId,
    required int stepNumber,
  }) async {
    final res = await widget.controller.promoteEventStormPolicyToBusinessRule(
      documentId: documentId,
      stepNumber: stepNumber,
    );
    if (!context.mounted || res == null) return;
    final msg = res.createdNew
        ? 'Règle ${res.rule.code} créée dans les Règles de gestion.'
        : 'Politique synchronisée avec la règle ${res.rule.code}.';
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _saveEventStorming(
    SpecForgeProject project,
    EventStormingSpec nextEs, {
    String? focusDocumentId,
    int? focusStepNumber,
  }) async {
    await widget.controller.updateProject(
      project.copyWith(eventStorming: nextEs),
    );
    if (focusDocumentId != null) {
      widget.controller.focusEventStormSelection(
        flowId: focusDocumentId,
        nodeId: focusStepNumber?.toString(),
      );
    }
  }

  Future<void> _updateDocument(
    SpecForgeProject project,
    EventStormDocument updated, {
    int? focusStepNumber,
  }) async {
    final docs = List<EventStormDocument>.from(project.eventStorming.documents);
    final idx = docs.indexWhere((d) => d.id == updated.id);
    if (idx >= 0) {
      docs[idx] = updated;
    } else {
      docs.add(updated);
    }
    await _saveEventStorming(
      project,
      project.eventStorming.copyWith(documents: docs),
      focusDocumentId: updated.id,
      focusStepNumber: focusStepNumber,
    );
  }

  Future<void> _createOrEditDocument(
    BuildContext context,
    SpecForgeProject project, {
    EventStormDocument? document,
  }) async {
    final saved = await showEventStormDocumentDialog(
      context,
      defaultDomain: project.name.isEmpty ? 'Domaine métier' : project.name,
      existingDocuments: project.eventStorming.documents,
      document: document,
    );
    if (saved == null) return;
    await _updateDocument(project, saved);
  }

  Future<void> _deleteDocument(
    SpecForgeProject project,
    EventStormDocument doc,
  ) async {
    final nextDocs = project.eventStorming.documents
        .where((d) => d.id != doc.id)
        .toList();
    await _saveEventStorming(
      project,
      project.eventStorming.copyWith(documents: nextDocs),
      focusDocumentId: nextDocs.firstOrNull?.id,
    );
  }

  Future<void> _addOrEditStep(
    BuildContext context,
    SpecForgeProject project,
    EventStormDocument doc, {
    EventStormStep? step,
  }) async {
    final saved = await showEventStormStepDialog(
      context,
      document: doc,
      step: step,
    );
    if (saved == null) return;
    final nextSteps = List<EventStormStep>.from(doc.flow);
    if (step != null) {
      nextSteps.removeWhere((s) => s.step == step.step);
    }
    // Évite collision si le numéro d'étape cible existe déjà
    nextSteps.removeWhere((s) => s.step == saved.step);
    nextSteps.add(saved);
    nextSteps.sort((a, b) => a.step.compareTo(b.step));
    await _updateDocument(
      project,
      doc.copyWith(flow: nextSteps),
      focusStepNumber: saved.step,
    );
  }

  Future<void> _deleteStep(
    SpecForgeProject project,
    EventStormDocument doc,
    int stepNumber,
  ) async {
    final nextSteps = doc.sortedSteps
        .where((s) => s.step != stepNumber)
        .toList();
    final renumbered = [
      for (var i = 0; i < nextSteps.length; i++)
        nextSteps[i].copyWith(step: i + 1),
    ];
    await _updateDocument(project, doc.copyWith(flow: renumbered));
  }

  Future<void> _swapSteps(
    SpecForgeProject project,
    EventStormDocument doc,
    int indexA,
    int indexB,
  ) async {
    final sorted = List<EventStormStep>.from(doc.sortedSteps);
    final moved = sorted.removeAt(indexA);
    sorted.insert(indexB, moved);
    final renumbered = [
      for (var i = 0; i < sorted.length; i++) sorted[i].copyWith(step: i + 1),
    ];
    await _updateDocument(
      project,
      doc.copyWith(flow: renumbered),
      focusStepNumber: indexB + 1,
    );
  }

  Future<void> _resolveOrEditHotspot(
    BuildContext context,
    SpecForgeProject project,
    EventStormDocument doc,
    EventStormStep step,
    EventStormHotspot hotspot,
  ) async {
    final saved = await showEventStormHotspotResolveDialog(
      context,
      hotspot: hotspot,
      stepNumber: step.step,
      commandName: step.command.name,
    );
    if (saved == null) return;
    final updatedStep = step.copyWith(
      hotspots: [
        for (final h in step.hotspots)
          if (h.id == hotspot.id) saved else h,
      ],
    );
    final nextSteps = [
      for (final s in doc.flow)
        if (s.step == step.step) updatedStep else s,
    ];
    await _updateDocument(
      project,
      doc.copyWith(flow: nextSteps),
      focusStepNumber: step.step,
    );
  }

  Future<void> _reopenHotspot(
    SpecForgeProject project,
    EventStormDocument doc,
    EventStormStep step,
    EventStormHotspot hotspot,
  ) async {
    final updatedStep = step.copyWith(
      hotspots: [
        for (final h in step.hotspots)
          if (h.id == hotspot.id)
            h.copyWith(status: EventStormHotspotStatus.open)
          else
            h,
      ],
    );
    final nextSteps = [
      for (final s in doc.flow)
        if (s.step == step.step) updatedStep else s,
    ];
    await _updateDocument(
      project,
      doc.copyWith(flow: nextSteps),
      focusStepNumber: step.step,
    );
  }

  void _arbitrateHotspotWithAi(
    EventStormDocument doc,
    EventStormStep step,
    EventStormHotspot hotspot,
  ) {
    widget.controller.focusEventStormSelection(
      flowId: doc.id,
      nodeId: step.step.toString(),
    );
    unawaited(
      widget.controller.sendUserMessage(
        'Arbitrons le hotspot ${hotspot.id} (${hotspot.severity.label}) du Bounded Context « ${doc.meta.boundedContext} » '
        '(étape #${step.step}, commande « ${step.command.name} ») : « ${hotspot.question} »'
        '${hotspot.owner.isEmpty ? '' : ' (owner : ${hotspot.owner})'}. '
        'Propose-moi des options métier claires via askUser puis enregistre la décision retenue dans `resolution`, '
        'passe le hotspot au statut `resolved` et ajuste le flux Event Storming si nécessaire.',
      ),
    );
  }

  Future<void> _addOrEditCatalogItem(
    BuildContext context,
    SpecForgeProject project,
    EventStormDocument doc, {
    required EventStormCatalogCategory category,
    EventStormCatalogItem? item,
  }) async {
    final existingIds = <String>{
      for (final a in doc.catalog.actors) a.id,
      for (final a in doc.catalog.aggregates) a.id,
      for (final e in doc.catalog.externalSystems) e.id,
    };
    if (item != null) existingIds.remove(item.id);

    final externalSuggestions =
        category == EventStormCatalogCategory.externalSystem && item == null
        ? resolveEventStormExternalCandidates(
            widget.controller.domainCatalog,
            doc,
          )
        : const <EventStormExternalSystemCandidate>[];

    final saved = await showEventStormCatalogItemDialog(
      context,
      category: category,
      existingIds: existingIds,
      item: item,
      externalSuggestions: externalSuggestions,
    );
    if (saved == null) return;

    List<EventStormCatalogItem> upsert(List<EventStormCatalogItem> list) {
      final copy = List<EventStormCatalogItem>.from(list);
      if (item != null) {
        final idx = copy.indexWhere((x) => x.id == item.id);
        if (idx >= 0) {
          copy[idx] = saved;
          return copy;
        }
      }
      final existingIdx = copy.indexWhere((x) => x.id == saved.id);
      if (existingIdx >= 0) {
        copy[existingIdx] = saved;
      } else {
        copy.add(saved);
      }
      return copy;
    }

    final nextCatalog = switch (category) {
      EventStormCatalogCategory.actor => doc.catalog.copyWith(
        actors: upsert(doc.catalog.actors),
      ),
      EventStormCatalogCategory.aggregate => doc.catalog.copyWith(
        aggregates: upsert(doc.catalog.aggregates),
      ),
      EventStormCatalogCategory.externalSystem => doc.catalog.copyWith(
        externalSystems: upsert(doc.catalog.externalSystems),
      ),
    };
    await _updateDocument(project, doc.copyWith(catalog: nextCatalog));
  }

  Future<void> _deleteCatalogItem(
    SpecForgeProject project,
    EventStormDocument doc, {
    required EventStormCatalogCategory category,
    required String id,
  }) async {
    final nextCatalog = switch (category) {
      EventStormCatalogCategory.actor => doc.catalog.copyWith(
        actors: doc.catalog.actors.where((a) => a.id != id).toList(),
      ),
      EventStormCatalogCategory.aggregate => doc.catalog.copyWith(
        aggregates: doc.catalog.aggregates.where((a) => a.id != id).toList(),
      ),
      EventStormCatalogCategory.externalSystem => doc.catalog.copyWith(
        externalSystems: doc.catalog.externalSystems
            .where((e) => e.id != id)
            .toList(),
      ),
    };
    await _updateDocument(project, doc.copyWith(catalog: nextCatalog));
  }

  Future<void> _importExternalSystemsFromDomainCatalog(
    BuildContext context,
    SpecForgeProject project,
    EventStormDocument doc,
  ) async {
    final imported = await showEventStormImportSystemsDialog(
      context,
      document: doc,
      catalog: widget.controller.domainCatalog,
    );
    if (imported == null || imported.isEmpty) return;
    final nextCatalog = doc.catalog.copyWith(
      externalSystems: <EventStormCatalogItem>[
        ...doc.catalog.externalSystems,
        ...imported,
      ],
    );
    await _updateDocument(project, doc.copyWith(catalog: nextCatalog));
  }

  @override
  Widget build(BuildContext context) {
    final project = widget.controller.project;
    if (project == null) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final es = project.eventStorming;
    final moderation = projectPrunedModeration(project);
    final effectiveOnlyPending =
        _onlyPendingModeration &&
        moderation.pendingCountForKinds(
              ProjectWizardModerationTracker.eventStormingKinds,
            ) >
            0;
    final visibleDocs = effectiveOnlyPending
        ? es.documents
              .where(
                (d) => moderation.hasPendingFor(
                  ReverseSpecArtifactKind.eventStorm,
                  d.id,
                ),
              )
              .toList()
        : es.documents;

    final focusedDocId = widget.controller.focusedEventStormFlowId;
    final selectedDoc =
        visibleDocs.where((d) => d.id == focusedDocId).firstOrNull ??
        visibleDocs.firstOrNull;

    return Column(
      key: const ValueKey('event-storming-editor-view'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Bandeau principal
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
          child: Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Event Storming (${es.documents.length} contexte(s))',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '${es.totalStepCount} étape(s) · ${es.totalEventCount} événement(s) · '
                    '${es.totalPolicyCount} politique(s) · ${es.openHotspotCount} hotspot(s) ouvert(s)',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const SpecForgeNotionsHelpButton(
                    stage: SpecForgeStage.eventStorming,
                  ),
                  OutlinedButton.icon(
                    key: const ValueKey('spec-es-help-btn'),
                    onPressed: () => showEventStormCardsHelpDialog(context),
                    icon: const Icon(Icons.help_outline_rounded, size: 16),
                    label: const Text('Aide cartes'),
                  ),
                  if (_canEdit)
                    FilledButton.tonalIcon(
                      key: const ValueKey('spec-es-add-doc-btn'),
                      onPressed: () => _createOrEditDocument(context, project),
                      icon: const Icon(Icons.add_rounded, size: 16),
                      label: const Text('Nouveau contexte'),
                    ),
                ],
              ),
            ],
          ),
        ),
        ProjectModerationBanner(
          bannerKey: const ValueKey('spec-es-moderation-banner'),
          controller: widget.controller,
          kinds: ProjectWizardModerationTracker.eventStormingKinds,
          onlyPendingFilter: effectiveOnlyPending,
          onToggleOnlyPending: (v) =>
              setState(() => _onlyPendingModeration = v),
        ),
        const Divider(height: 1),

        // Corps Maître / Détail
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final masterPane = _buildDocumentsMasterList(
                context,
                visibleDocs,
                selectedDoc,
                moderation,
                theme,
                colors,
              );
              final detailPane = selectedDoc == null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.bolt_rounded,
                              size: 44,
                              color: colors.primary.withValues(alpha: 0.7),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'Aucun Bounded Context Event Storming (.es.yaml) modélisé.\n'
                              'Créez un contexte ou discutez avec « Event Storming Facilitator » à gauche.',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : _buildDocumentDetail(
                      context,
                      project,
                      selectedDoc,
                      theme,
                      colors,
                      isDark,
                    );

              if (constraints.maxWidth >= 560) {
                const dividerWidth = SpecSplitHandle.width;
                final availableWidth = (constraints.maxWidth - dividerWidth)
                    .clamp(0.0, double.infinity);
                final maxMasterWidth = math.max(
                  _minMasterWidth,
                  availableWidth - _minDetailWidth,
                );
                final storedWidth =
                    widget.controller.panelWidth(
                      SpecForgeController.eventStormingMasterPanelKey,
                    ) ??
                    _defaultMasterWidth;
                final masterWidth = storedWidth.clamp(
                  _minMasterWidth,
                  maxMasterWidth,
                );
                return Row(
                  key: _splitRowKey,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      key: const ValueKey('spec-es-master-pane'),
                      width: masterWidth,
                      child: masterPane,
                    ),
                    SpecSplitHandle(
                      key: const ValueKey('spec-es-master-split-handle'),
                      onDoubleTap: () => setState(() {
                        unawaited(
                          widget.controller.clearPanelWidth(
                            SpecForgeController.eventStormingMasterPanelKey,
                          ),
                        );
                      }),
                      onHorizontalDragDown: (details) {
                        final box =
                            _splitRowKey.currentContext?.findRenderObject()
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
                            _splitRowKey.currentContext?.findRenderObject()
                                as RenderBox?;
                        if (box == null || availableWidth <= 0) return;
                        final localX = box
                            .globalToLocal(details.globalPosition)
                            .dx;
                        final nextWidth = localX - _masterDragOffset;
                        final clamped = nextWidth
                            .clamp(_minMasterWidth, maxMasterWidth)
                            .toDouble();
                        setState(() {
                          widget.controller.setPanelWidth(
                            SpecForgeController.eventStormingMasterPanelKey,
                            clamped,
                          );
                        });
                      },
                      onHorizontalDragEnd: (_) =>
                          unawaited(widget.controller.persistPanelWidths()),
                    ),
                    Expanded(child: detailPane),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: math.min(180, constraints.maxHeight * 0.30),
                    child: masterPane,
                  ),
                  const Divider(height: 1),
                  Expanded(child: detailPane),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildDocumentsMasterList(
    BuildContext context,
    List<EventStormDocument> docs,
    EventStormDocument? selectedDoc,
    ReverseSpecModerationRegistry moderation,
    ThemeData theme,
    ColorScheme colors,
  ) {
    if (docs.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: Text(
            'Aucun Bounded Context.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(10),
      itemCount: docs.length,
      itemBuilder: (context, index) {
        final doc = docs[index];
        final isSelected = selectedDoc?.id == doc.id;
        final modEntry = moderation.entryFor(
          ReverseSpecArtifactKind.eventStorm,
          doc.id,
        );
        final modStyle = moderationCardDecoration(modEntry, colors);
        return Card(
          key: ValueKey('spec-es-doc-tile-${doc.id}'),
          elevation: 0,
          margin: const EdgeInsets.only(bottom: 8),
          color:
              modStyle.cardBg ??
              (isSelected
                  ? colors.primaryContainer.withValues(alpha: 0.55)
                  : SpecForgeGlass.fill(colors)),
          shape: RoundedRectangleBorder(
            borderRadius: SpecForgeGlass.borderRadius,
            side: BorderSide(
              color:
                  modStyle.cardBorder ??
                  (isSelected ? colors.primary : SpecForgeGlass.border(colors)),
              width: modStyle.cardBorder != null
                  ? modStyle.borderWidth
                  : (isSelected ? 1.5 : 1),
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => widget.controller.focusEventStormFlow(doc.id),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (modEntry != null) ...[
                    ProjectModerationBadge(
                      controller: widget.controller,
                      kind: ReverseSpecArtifactKind.eventStorm,
                      artifactId: doc.id,
                      registry: moderation,
                    ),
                    const SizedBox(height: 6),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          doc.fileName,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.w700,
                            color: colors.primary,
                          ),
                        ),
                      ),
                      SpecChatFocusToggle(itemId: doc.id),
                      if (doc.openHotspotCount > 0)
                        Tooltip(
                          message:
                              'Cliquer pour voir les ${doc.openHotspotCount} hotspot(s) ouvert(s)',
                          child: Material(
                            type: MaterialType.transparency,
                            child: InkWell(
                              key: ValueKey('spec-es-hotspot-badge-${doc.id}'),
                              borderRadius: BorderRadius.circular(6),
                              onTap: () => showSpecAnomalyDialog(
                                context,
                                title:
                                    'Hotspots ouverts — ${doc.meta.boundedContext} (${doc.openHotspotCount})',
                                subtitle: doc.fileName,
                                items: <SpecAnomalyCauseItem>[
                                  for (final step in doc.flow)
                                    for (final hs in step.hotspots)
                                      if (hs.isOpen)
                                        SpecAnomalyCauseItem(
                                          code:
                                              '${hs.id} · Étape #${step.step}',
                                          title:
                                              'Commande « ${step.command.name} » (${hs.severity.name})',
                                          description:
                                              '${hs.question}'
                                              '${hs.owner.trim().isNotEmpty ? '\nResponsable : ${hs.owner.trim()}' : ''}',
                                          suggestion: 'Tranchez cette question métier, consignez la réponse (`resolution`) puis marquez le hotspot comme résolu.',
                                          severity:
                                              hs.severity ==
                                                      EventStormHotspotSeverity
                                                          .blocker ||
                                                  hs.severity ==
                                                      EventStormHotspotSeverity
                                                          .high
                                              ? CoherenceSeverity.error
                                              : CoherenceSeverity.warning,
                                        ),
                                ],
                              ),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.errorContainer,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  '${doc.openHotspotCount} HS',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: colors.onErrorContainer,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    doc.meta.boundedContext,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${doc.meta.format.label} · ${doc.flow.length} étape(s) · ${doc.domainEventCount} évts',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildDocumentDetail(
    BuildContext context,
    SpecForgeProject project,
    EventStormDocument doc,
    ThemeData theme,
    ColorScheme colors,
    bool isDark,
  ) {
    final diagnostics = EventStormingDslCodec.validateDocument(
      doc,
      allDocuments: project.eventStorming.documents,
    );
    final errorCount = diagnostics
        .where((d) => d.severity == EventStormDslSeverity.error)
        .length;
    final warningCount = diagnostics
        .where((d) => d.severity == EventStormDslSeverity.warning)
        .length;

    return DefaultTabController(
      length: 3,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // En-tête du Bounded Context sélectionné
          Container(
            color: SpecForgeGlass.fill(colors),
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          doc.meta.boundedContext,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Chip(
                          visualDensity: VisualDensity.compact,
                          label: Text(doc.fileName),
                          labelStyle: theme.textTheme.labelSmall?.copyWith(
                            fontFamily: 'monospace',
                          ),
                        ),
                        Chip(
                          visualDensity: VisualDensity.compact,
                          label: Text(doc.meta.format.yamlValue),
                          labelStyle: theme.textTheme.labelSmall,
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Domaine : ${doc.meta.domain} · Date : ${doc.meta.date}'
                      '${doc.meta.facilitator.isEmpty ? '' : ' · Facilitateur : ${doc.meta.facilitator}'}'
                      ' · DSL v${doc.dslVersion}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  alignment: WrapAlignment.end,
                  children: [
                    if (_canEdit)
                      IconButton(
                        tooltip: 'Modifier les métadonnées (meta)',
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        onPressed: () => _createOrEditDocument(
                          context,
                          project,
                          document: doc,
                        ),
                      ),
                    if (_canEdit)
                      IconButton(
                        tooltip: 'Supprimer ce Bounded Context',
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          size: 18,
                        ),
                        onPressed: () => _deleteDocument(project, doc),
                      ),
                    Tooltip(
                      message: 'Ouvrir en grand la frise des étapes',
                      child: OutlinedButton.icon(
                        key: const ValueKey('spec-es-maximize-timeline-btn'),
                        onPressed: () =>
                            _openMaximizedTimeline(context, doc.id),
                        icon: const Icon(Icons.open_in_full_rounded, size: 16),
                        label: const Text('Maximiser'),
                      ),
                    ),
                    if (_canEdit)
                      FilledButton.icon(
                        key: const ValueKey('spec-es-add-step-btn'),
                        onPressed: () => _addOrEditStep(context, project, doc),
                        icon: const Icon(Icons.add_rounded, size: 16),
                        label: const Text('Nouvelle étape'),
                      ),
                  ],
                ),
              ],
            ),
          ),

          // 3 sous-onglets : Frise & Étapes / Catalogue / YAML & Schéma
          TabBar(
            isScrollable: true,
            tabs: [
              Tab(text: 'Frise & Étapes (${doc.flow.length})'),
              Tab(
                text:
                    'Catalogue (${doc.catalog.actors.length + doc.catalog.aggregates.length + doc.catalog.externalSystems.length})',
              ),
              Tab(
                text: errorCount > 0
                    ? 'YAML (.es.yaml) · $errorCount err'
                    : (warningCount > 0
                          ? 'YAML (.es.yaml) · $warningCount warn'
                          : 'YAML (.es.yaml) ✓'),
              ),
            ],
          ),

          Expanded(
            child: TabBarView(
              children: [
                _buildFlowTimelineTab(
                  context,
                  project,
                  doc,
                  diagnostics,
                  theme,
                  colors,
                  isDark,
                ),
                _buildCatalogTab(context, project, doc, theme, colors, isDark),
                _buildYamlTab(
                  context,
                  project,
                  doc,
                  diagnostics,
                  theme,
                  colors,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openMaximizedTimeline(
    BuildContext context,
    String initialDocumentId,
  ) {
    final themes = InheritedTheme.captureAll(
      context,
      _MaximizedEventStormTimelinePage(
        controller: widget.controller,
        initialDocumentId: initialDocumentId,
        onAddOrEditStep: _addOrEditStep,
        onDeleteStep: _deleteStep,
        onSwapSteps: _swapSteps,
        onPromotePolicy: _promotePolicy,
        onResolveHotspot: _resolveOrEditHotspot,
        onReopenHotspot: _reopenHotspot,
        onArbitrateHotspotWithAi: _arbitrateHotspotWithAi,
        canEdit: _canEdit,
      ),
    );
    return Navigator.of(context)
        .push<void>(MaterialPageRoute<void>(builder: (_) => themes));
  }

  Widget _buildFlowTimelineTab(
    BuildContext context,
    SpecForgeProject project,
    EventStormDocument doc,
    List<EventStormDslDiagnostic> diagnostics,
    ThemeData theme,
    ColorScheme colors,
    bool isDark,
  ) {
    return _EventStormTimelineContent(
      controller: widget.controller,
      project: project,
      doc: doc,
      diagnostics: diagnostics,
      horizontalController: _timelineScrollController,
      verticalController: _timelineVerticalScrollController,
      keyPrefix: 'spec-es',
      canEdit: _canEdit,
      onEditStep: (step) => _addOrEditStep(context, project, doc, step: step),
      onDeleteStep: (stepNumber) => _deleteStep(project, doc, stepNumber),
      onSwapSteps: (indexA, indexB) => _swapSteps(project, doc, indexA, indexB),
      onPromotePolicy: (stepNumber) =>
          _promotePolicy(context, documentId: doc.id, stepNumber: stepNumber),
      onResolveHotspot: (step, hs) =>
          _resolveOrEditHotspot(context, project, doc, step, hs),
      onReopenHotspot: (step, hs) => _reopenHotspot(project, doc, step, hs),
      onArbitrateHotspotWithAi: (step, hs) =>
          _arbitrateHotspotWithAi(doc, step, hs),
    );
  }

  Widget _buildCatalogTab(
    BuildContext context,
    SpecForgeProject project,
    EventStormDocument doc,
    ThemeData theme,
    ColorScheme colors,
    bool isDark,
  ) {
    Widget section({
      required String title,
      required EventStormCatalogCategory category,
      required List<EventStormCatalogItem> items,
      required EventStormPostItColors palette,
    }) {
      return Card(
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: SpecForgeGlass.borderRadius,
          side: BorderSide(color: palette.border.withValues(alpha: 0.65)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: palette.border,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          '$title (${items.length})',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (_canEdit &&
                          category ==
                              EventStormCatalogCategory.externalSystem &&
                          widget.controller.domainCatalog.microservices.any(
                            (s) => s.isActive,
                          ))
                        TextButton.icon(
                          key: const ValueKey('spec-es-import-ext-systems-btn'),
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: () =>
                              _importExternalSystemsFromDomainCatalog(
                                context,
                                project,
                                doc,
                              ),
                          icon: const Icon(Icons.download_rounded, size: 16),
                          label: const Text('Importer Applicatifs'),
                        ),
                      if (_canEdit)
                        TextButton.icon(
                          key: ValueKey('spec-es-cat-add-${category.name}'),
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: () => _addOrEditCatalogItem(
                            context,
                            project,
                            doc,
                            category: category,
                          ),
                          icon: const Icon(Icons.add_rounded, size: 16),
                          label: const Text('Ajouter'),
                        ),
                    ],
                  ),
                ],
              ),
              if (items.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'Aucune entrée dans cette catégorie.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                )
              else
                for (final item in items)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: palette.background,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: palette.border),
                      ),
                      child: Text(
                        item.id,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.w700,
                          color: palette.foreground,
                        ),
                      ),
                    ),
                    title: Text(item.name),
                    subtitle: item.type != null
                        ? Text(
                            'Type : ${item.type!.label} (${item.type!.yamlValue})',
                          )
                        : null,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_canEdit)
                          IconButton(
                            tooltip: 'Modifier',
                            iconSize: 16,
                            onPressed: () => _addOrEditCatalogItem(
                              context,
                              project,
                              doc,
                              category: category,
                              item: item,
                            ),
                            icon: const Icon(Icons.edit_outlined),
                          ),
                        if (_canEdit)
                          IconButton(
                            tooltip: 'Supprimer',
                            iconSize: 16,
                            onPressed: () => _deleteCatalogItem(
                              project,
                              doc,
                              category: category,
                              id: item.id,
                            ),
                            icon: const Icon(Icons.delete_outline_rounded),
                          ),
                      ],
                    ),
                  ),
            ],
          ),
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          section(
            title: 'Acteurs — Petit Jaune (`ACT-*`)',
            category: EventStormCatalogCategory.actor,
            items: doc.catalog.actors,
            palette: EventStormPostItColors.actor(isDark),
          ),
          section(
            title: 'Agrégats — Grand Jaune (`AGG-*`)',
            category: EventStormCatalogCategory.aggregate,
            items: doc.catalog.aggregates,
            palette: EventStormPostItColors.aggregate(isDark),
          ),
          section(
            title: 'Systèmes externes — Rose pâle (`EXT-*`)',
            category: EventStormCatalogCategory.externalSystem,
            items: doc.catalog.externalSystems,
            palette: EventStormPostItColors.externalSystem(isDark),
          ),
        ],
      ),
    );
  }

  Widget _buildYamlTab(
    BuildContext context,
    SpecForgeProject project,
    EventStormDocument doc,
    List<EventStormDslDiagnostic> diagnostics,
    ThemeData theme,
    ColorScheme colors,
  ) {
    final yaml = EventStormingDslCodec.toYaml(doc);

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    diagnostics.isEmpty
                        ? Icons.verified_outlined
                        : Icons.warning_amber_rounded,
                    size: 18,
                    color: diagnostics.isEmpty ? Colors.green : colors.error,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    diagnostics.isEmpty
                        ? '${doc.fileName} — Conforme au schéma DSL v1.0'
                        : '${doc.fileName} — ${diagnostics.length} diagnostic(s)',
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  OutlinedButton.icon(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: yaml));
                      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                        SnackBar(content: Text('${doc.fileName} copié.')),
                      );
                    },
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    label: const Text('Copier YAML'),
                  ),
                  if (_canEdit)
                    OutlinedButton.icon(
                      key: const ValueKey('spec-es-import-yaml-btn'),
                      onPressed: () => _importYaml(context),
                      icon: const Icon(Icons.upload_file_outlined, size: 16),
                      label: const Text('Importer .es.yaml'),
                    ),
                  if (_canEdit)
                    OutlinedButton.icon(
                      key: const ValueKey('spec-es-edit-yaml-btn'),
                      onPressed: () async {
                        final edited = await showEventStormYamlImportDialog(
                          context,
                          initialYaml: yaml,
                          title: 'Éditer ${doc.fileName}',
                        );
                        if (edited == null || !context.mounted) return;
                        await widget.controller.importEventStormingYaml(
                          edited,
                          idHint: doc.id,
                        );
                      },
                      icon: const Icon(Icons.edit_note_rounded, size: 16),
                      label: const Text('Éditer YAML'),
                    ),
                  OutlinedButton.icon(
                    key: const ValueKey('spec-es-view-schema-btn'),
                    onPressed: () => showEventStormSchemaDialog(context),
                    icon: const Icon(Icons.schema_outlined, size: 16),
                    label: const Text('es-dsl.schema.json'),
                  ),
                ],
              ),
            ],
          ),
          if (diagnostics.isNotEmpty)
            Container(
              constraints: const BoxConstraints(maxHeight: 130),
              padding: const EdgeInsets.all(8),
              decoration: SpecForgeGlass.panel(
                colors,
                radius: SpecForgeGlass.innerRadius,
              ),
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: diagnostics.length,
                itemBuilder: (ctx, i) {
                  final d = diagnostics[i];
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Text(
                      '[${d.severity.name.toUpperCase()} · ${d.code}] ${d.message}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: d.severity == EventStormDslSeverity.error
                            ? colors.error
                            : colors.onSurfaceVariant,
                      ),
                    ),
                  );
                },
              ),
            ),
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: SpecForgeGlass.panel(
                colors,
                radius: SpecForgeGlass.innerRadius,
              ),
              child: SingleChildScrollView(
                child: SelectableText(
                  key: const ValueKey('spec-es-yaml-preview'),
                  yaml,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Contenu réutilisable de la frise chronologique des étapes Event Storming.
class _EventStormTimelineContent extends StatelessWidget {
  const _EventStormTimelineContent({
    required this.controller,
    required this.project,
    required this.doc,
    required this.diagnostics,
    required this.horizontalController,
    required this.verticalController,
    required this.keyPrefix,
    required this.onEditStep,
    required this.onDeleteStep,
    required this.onSwapSteps,
    required this.onPromotePolicy,
    required this.onResolveHotspot,
    required this.onReopenHotspot,
    required this.onArbitrateHotspotWithAi,
    required this.canEdit,
  });

  final SpecForgeController controller;
  final bool canEdit;
  final SpecForgeProject project;
  final EventStormDocument doc;
  final List<EventStormDslDiagnostic> diagnostics;
  final ScrollController horizontalController;
  final ScrollController verticalController;
  final String keyPrefix;
  final ValueChanged<EventStormStep> onEditStep;
  final ValueChanged<int> onDeleteStep;
  final void Function(int indexA, int indexB) onSwapSteps;
  final ValueChanged<int> onPromotePolicy;
  final void Function(EventStormStep step, EventStormHotspot hotspot)
  onResolveHotspot;
  final void Function(EventStormStep step, EventStormHotspot hotspot)
  onReopenHotspot;
  final void Function(EventStormStep step, EventStormHotspot hotspot)
  onArbitrateHotspotWithAi;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final steps = doc.sortedSteps;
    final focusedStepNum = int.tryParse(
      controller.focusedEventStormNodeId ?? '',
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (diagnostics.isNotEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            color: colors.secondaryContainer.withValues(alpha: 0.4),
            child: Row(
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 16,
                  color: colors.onSecondaryContainer,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${diagnostics.length} remarque(s) DSL/grammaire — ${diagnostics.first.message}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSecondaryContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: steps.isEmpty
              ? Center(
                  child: Text(
                    'Aucune étape dans `flow[]` pour « ${doc.meta.boundedContext} ».\n'
                    'Cliquez sur « Nouvelle étape » ou demandez à l’agent IA de modéliser le parcours.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                )
              : Scrollbar(
                  key: ValueKey('$keyPrefix-timeline-h-scrollbar'),
                  controller: horizontalController,
                  thumbVisibility: true,
                  trackVisibility: true,
                  interactive: true,
                  scrollbarOrientation: ScrollbarOrientation.top,
                  notificationPredicate: (notification) =>
                      notification.metrics.axis == Axis.horizontal,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: SingleChildScrollView(
                      key: ValueKey('$keyPrefix-timeline-v-scroll'),
                      controller: verticalController,
                      child: ScrollConfiguration(
                        behavior: ScrollConfiguration.of(context)
                            .copyWith(scrollbars: false),
                        child: SingleChildScrollView(
                          key: ValueKey('$keyPrefix-timeline-h-scroll'),
                          controller: horizontalController,
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              for (var i = 0; i < steps.length; i++) ...[
                                if (i > 0)
                                  Padding(
                                    padding: const EdgeInsets.only(
                                      top: 96,
                                      left: 6,
                                      right: 6,
                                    ),
                                    child: Icon(
                                      Icons.arrow_forward_rounded,
                                      size: 20,
                                      color: colors.outline,
                                    ),
                                  ),
                                SpecFocusHighlight(
                                  key: ValueKey(
                                    'spec-focus-highlight-es-${doc.id}-${steps[i].step}',
                                  ),
                                  active:
                                      controller.focusHighlightTargetKey ==
                                      'es:${doc.id}#${steps[i].step}',
                                  revision: controller.focusHighlightRevision,
                                  borderRadius: 14,
                                  child: EventStormStepColumn(
                                    key: ValueKey(
                                      '$keyPrefix-step-${doc.id}-${steps[i].step}',
                                    ),
                                    document: doc,
                                    step: steps[i],
                                    isFocused: focusedStepNum == steps[i].step,
                                    isDark: isDark,
                                    onTap: () =>
                                        controller.focusEventStormSelection(
                                          flowId: doc.id,
                                          nodeId: steps[i].step.toString(),
                                        ),
                                    onMoveLeft: !canEdit || i == 0
                                        ? null
                                        : () => onSwapSteps(i, i - 1),
                                    onMoveRight:
                                        !canEdit || i == steps.length - 1
                                        ? null
                                        : () => onSwapSteps(i, i + 1),
                                    onEdit: canEdit
                                        ? () => onEditStep(steps[i])
                                        : null,
                                    onDelete: canEdit
                                        ? () => onDeleteStep(steps[i].step)
                                        : null,
                                    onPromotePolicy:
                                        canEdit && steps[i].policy != null
                                        ? () => onPromotePolicy(steps[i].step)
                                        : null,
                                    onResolveHotspot: canEdit
                                        ? (hs) => onResolveHotspot(steps[i], hs)
                                        : null,
                                    onReopenHotspot: canEdit
                                        ? (hs) => onReopenHotspot(steps[i], hs)
                                        : null,
                                    onArbitrateHotspotWithAi: canEdit
                                        ? (hs) => onArbitrateHotspotWithAi(
                                            steps[i],
                                            hs,
                                          )
                                        : null,
                                    isAiBusy: controller.isSending,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}

/// Page affichant en grand la frise des étapes d'un Bounded Context.
class _MaximizedEventStormTimelinePage extends StatefulWidget {
  const _MaximizedEventStormTimelinePage({
    required this.controller,
    required this.initialDocumentId,
    required this.onAddOrEditStep,
    required this.onDeleteStep,
    required this.onSwapSteps,
    required this.onPromotePolicy,
    required this.onResolveHotspot,
    required this.onReopenHotspot,
    required this.onArbitrateHotspotWithAi,
    required this.canEdit,
  });

  final SpecForgeController controller;

  /// Transmis par la page d'origine : cette route est hors de sa portée de
  /// lecture seule.
  final bool canEdit;
  final String initialDocumentId;
  final Future<void> Function(
    BuildContext context,
    SpecForgeProject project,
    EventStormDocument doc, {
    EventStormStep? step,
  })
  onAddOrEditStep;
  final Future<void> Function(
    SpecForgeProject project,
    EventStormDocument doc,
    int stepNumber,
  )
  onDeleteStep;
  final Future<void> Function(
    SpecForgeProject project,
    EventStormDocument doc,
    int indexA,
    int indexB,
  )
  onSwapSteps;
  final Future<void> Function(
    BuildContext context, {
    required String documentId,
    required int stepNumber,
  })
  onPromotePolicy;
  final Future<void> Function(
    BuildContext context,
    SpecForgeProject project,
    EventStormDocument doc,
    EventStormStep step,
    EventStormHotspot hotspot,
  )
  onResolveHotspot;
  final Future<void> Function(
    SpecForgeProject project,
    EventStormDocument doc,
    EventStormStep step,
    EventStormHotspot hotspot,
  )
  onReopenHotspot;
  final void Function(
    EventStormDocument doc,
    EventStormStep step,
    EventStormHotspot hotspot,
  )
  onArbitrateHotspotWithAi;

  @override
  State<_MaximizedEventStormTimelinePage> createState() =>
      _MaximizedEventStormTimelinePageState();
}

class _MaximizedEventStormTimelinePageState
    extends State<_MaximizedEventStormTimelinePage> {
  final ScrollController _hScrollController = ScrollController();
  final ScrollController _vScrollController = ScrollController();
  late String _documentId = widget.initialDocumentId;

  @override
  void dispose() {
    _hScrollController.dispose();
    _vScrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Focus(
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.escape) {
          Navigator.of(context).pop();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Scaffold(
        key: const ValueKey('spec-es-maximized-timeline-page'),
        body: ListenableBuilder(
          key: const ValueKey('spec-es-maximized-timeline-surface'),
          listenable: widget.controller,
          builder: (context, _) {
            final project = widget.controller.project;
            final docs =
                project?.eventStorming.documents ??
                const <EventStormDocument>[];
            final doc =
                project?.eventStorming.findDocument(_documentId) ??
                docs.firstOrNull;

            if (project == null || doc == null) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    color: SpecForgeGlass.fill(colors),
                    padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
                    child: Row(
                      children: [
                        IconButton(
                          key: const ValueKey('spec-es-max-close-btn'),
                          tooltip: 'Retour à Event Storming (Échap)',
                          icon: const Icon(Icons.arrow_back_rounded),
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                        const Expanded(child: Text('Frise Event Storming')),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  const Expanded(
                    child: Center(
                      child: Text('Aucun Bounded Context disponible.'),
                    ),
                  ),
                ],
              );
            }

            final diagnostics = EventStormingDslCodec.validateDocument(
              doc,
              allDocuments: docs,
            );

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  color: SpecForgeGlass.fill(colors),
                  padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
                  child: Row(
                    children: [
                      IconButton(
                        key: const ValueKey('spec-es-max-close-btn'),
                        tooltip: 'Retour à Event Storming (Échap)',
                        icon: const Icon(Icons.arrow_back_rounded),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                      Icon(Icons.bolt_rounded, size: 20, color: colors.primary),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                if (docs.length > 1)
                                  DropdownButtonHideUnderline(
                                    child: DropdownButton<String>(
                                      key: const ValueKey(
                                        'spec-es-max-doc-selector',
                                      ),
                                      isDense: true,
                                      value: doc.id,
                                      style: theme.textTheme.titleMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                      items: [
                                        for (final d in docs)
                                          DropdownMenuItem(
                                            value: d.id,
                                            child: Text(d.meta.boundedContext),
                                          ),
                                      ],
                                      onChanged: (nextId) {
                                        if (nextId == null) return;
                                        setState(() => _documentId = nextId);
                                        widget.controller.focusEventStormFlow(
                                          nextId,
                                        );
                                      },
                                    ),
                                  )
                                else
                                  Text(
                                    doc.meta.boundedContext,
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                Chip(
                                  visualDensity: VisualDensity.compact,
                                  label: Text(doc.fileName),
                                  labelStyle: theme.textTheme.labelSmall
                                      ?.copyWith(fontFamily: 'monospace'),
                                ),
                                Chip(
                                  visualDensity: VisualDensity.compact,
                                  label: Text(doc.meta.format.yamlValue),
                                  labelStyle: theme.textTheme.labelSmall,
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${doc.flow.length} étape(s) · ${doc.domainEventCount} événement(s) · '
                              '${doc.policyCount} politique(s) · ${doc.openHotspotCount} hotspot(s) ouvert(s)',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        key: const ValueKey('spec-es-max-help-btn'),
                        onPressed: () => showEventStormCardsHelpDialog(context),
                        icon: const Icon(Icons.help_outline_rounded, size: 16),
                        label: const Text('Aide cartes'),
                      ),
                      const SizedBox(width: 8),
                      if (widget.canEdit)
                        FilledButton.icon(
                          key: const ValueKey('spec-es-max-add-step-btn'),
                          onPressed: () =>
                              widget.onAddOrEditStep(context, project, doc),
                          icon: const Icon(Icons.add_rounded, size: 16),
                          label: const Text('Nouvelle étape'),
                        ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: _EventStormTimelineContent(
                    controller: widget.controller,
                    project: project,
                    doc: doc,
                    diagnostics: diagnostics,
                    horizontalController: _hScrollController,
                    verticalController: _vScrollController,
                    keyPrefix: 'spec-es-max',
                    canEdit: widget.canEdit,
                    onEditStep: (step) => widget.onAddOrEditStep(
                      context,
                      project,
                      doc,
                      step: step,
                    ),
                    onDeleteStep: (stepNumber) =>
                        widget.onDeleteStep(project, doc, stepNumber),
                    onSwapSteps: (indexA, indexB) =>
                        widget.onSwapSteps(project, doc, indexA, indexB),
                    onPromotePolicy: (stepNumber) => widget.onPromotePolicy(
                      context,
                      documentId: doc.id,
                      stepNumber: stepNumber,
                    ),
                    onResolveHotspot: (step, hs) => widget.onResolveHotspot(
                      context,
                      project,
                      doc,
                      step,
                      hs,
                    ),
                    onReopenHotspot: (step, hs) =>
                        widget.onReopenHotspot(project, doc, step, hs),
                    onArbitrateHotspotWithAi: (step, hs) {
                      Navigator.of(context).pop();
                      widget.onArbitrateHotspotWithAi(doc, step, hs);
                    },
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
