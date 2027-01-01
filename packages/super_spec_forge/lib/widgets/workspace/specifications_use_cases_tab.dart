/// Onglet enrichi des capacités fonctionnelles du Cahier d'exigence ([SpecificationsUseCasesTab])
/// et boîte de dialogue pédagogique comparant la philosophie des Capacités fonctionnelles
/// et de l'Event Storming ([showUseCaseVsEventStormingHelpDialog]).
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:shortid/shortid.dart';

import '../../models/reverse_spec_moderation.dart';
import '../../models/spec_cahier_des_charges.dart';
import '../../models/spec_forge_project.dart';
import '../../models/spec_vision.dart';
import '../../services/spec_forge_controller.dart';
import '../project_wizard_moderation_widgets.dart';
import '../reverse_spec_moderation_badge.dart';
import '../spec_chat_focus.dart';
import '../spec_forge_prism_scope.dart';
import '../spec_split_handle.dart';

/// Palette dédiée aux sections sémantiques des cartes de capacités fonctionnelles,
/// adaptée aux thèmes clair et sombre.
class _UseCaseSectionPalette {
  const _UseCaseSectionPalette({
    required this.background,
    required this.border,
    required this.accent,
    required this.foreground,
    required this.badgeBackground,
  });

  final Color background;
  final Color border;
  final Color accent;
  final Color foreground;
  final Color badgeBackground;

  /// Teinte bleu/ardoise — Préconditions (conditions d'entrée).
  static _UseCaseSectionPalette precondition(bool isDark) => isDark
      ? const _UseCaseSectionPalette(
          background: Color(0xFF152538),
          border: Color(0xFF2D4D70),
          accent: Color(0xFF64B5F6),
          foreground: Color(0xFFD6EAFF),
          badgeBackground: Color(0xFF1E3A5F),
        )
      : const _UseCaseSectionPalette(
          background: Color(0xFFF0F6FF),
          border: Color(0xFFBBDEFB),
          accent: Color(0xFF1976D2),
          foreground: Color(0xFF0D3B66),
          badgeBackground: Color(0xFFDCEEFF),
        );

  /// Teinte ambre/orange — Scénarios alternatifs & cas d'erreur.
  static _UseCaseSectionPalette alternative(bool isDark) => isDark
      ? const _UseCaseSectionPalette(
          background: Color(0xFF342312),
          border: Color(0xFF6B4620),
          accent: Color(0xFFFFB74D),
          foreground: Color(0xFFFFE5C2),
          badgeBackground: Color(0xFF5A3714),
        )
      : const _UseCaseSectionPalette(
          background: Color(0xFFFFF8EE),
          border: Color(0xFFFFD8A8),
          accent: Color(0xFFE67700),
          foreground: Color(0xFF5C2D00),
          badgeBackground: Color(0xFFFFE8CC),
        );

  /// Teinte émeraude/vert — Postconditions (résultat garanti).
  static _UseCaseSectionPalette postcondition(bool isDark) => isDark
      ? const _UseCaseSectionPalette(
          background: Color(0xFF132D22),
          border: Color(0xFF275C45),
          accent: Color(0xFF66BB6A),
          foreground: Color(0xFFD2F4E0),
          badgeBackground: Color(0xFF1C4734),
        )
      : const _UseCaseSectionPalette(
          background: Color(0xFFF0FBF4),
          border: Color(0xFFB7E4C7),
          accent: Color(0xFF2E7D32),
          foreground: Color(0xFF14452F),
          badgeBackground: Color(0xFFD8F3DC),
        );
}

/// Onglet structuré et visuel dédié aux [UseCaseSpec] du Cahier d'exigence.
class SpecificationsUseCasesTab extends StatefulWidget {
  /// Crée l'onglet connecté au [controller] pour le [project] actif.
  const SpecificationsUseCasesTab({
    required this.project,
    required this.controller,
    this.onlyPendingModeration = false,
    this.actorFilterRequest,
    this.useCaseSelectionRequest,
    this.navigationRevision = 0,
    this.onOpenActor,
    this.onOpenRequirement,
    this.onOpenModule,
    super.key,
  });

  /// Projet de spécification actif.
  final SpecForgeProject project;

  /// Contrôleur principal orchestrant les mises à jour et l'historique Undo/Redo.
  final SpecForgeController controller;

  /// Filtre uniquement les capacités fonctionnelles en attente de modération.
  final bool onlyPendingModeration;

  /// Filtre acteur demandé depuis un autre onglet du Cahier d'exigence.
  final String? actorFilterRequest;

  /// Identifiant de capacité fonctionnelle à sélectionner lors d'une navigation croisée.
  final String? useCaseSelectionRequest;

  /// Compteur incrémenté à chaque demande de navigation croisée.
  final int navigationRevision;

  /// Callback pour ouvrir l'onglet Acteurs sur un acteur donné.
  final ValueChanged<String>? onOpenActor;

  /// Callback pour ouvrir l'onglet Exigences filtré sur une référence d'acteur.
  final ValueChanged<String>? onOpenRequirement;

  /// Callback pour ouvrir l'onglet Modules filtré sur une référence d'acteur.
  final ValueChanged<String>? onOpenModule;

  @override
  State<SpecificationsUseCasesTab> createState() =>
      _SpecificationsUseCasesTabState();
}

class _SpecificationsUseCasesTabState extends State<SpecificationsUseCasesTab> {
  static const double _defaultMasterWidth = 264.0;
  static const double _minMasterWidth = 190.0;
  static const double _minDetailWidth = 280.0;

  final GlobalKey _splitRowKey = GlobalKey();
  double _masterDragOffset = SpecSplitHandle.width / 2;
  String? _selectedActorKey;
  String? _selectedModuleId;
  String? _selectedUseCaseId;
  final Set<String> _collapsedIds = <String>{};

  @override
  void initState() {
    super.initState();
    _applyExternalNavigationRequest();
  }

  @override
  void didUpdateWidget(covariant SpecificationsUseCasesTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.navigationRevision != widget.navigationRevision) {
      _applyExternalNavigationRequest();
    }
  }

  void _applyExternalNavigationRequest() {
    final actorReq = widget.actorFilterRequest?.trim();
    if (actorReq != null && actorReq.isNotEmpty) {
      _selectedActorKey = _actorDisplayLabel(actorReq).toLowerCase();
      _selectedModuleId = null;
    }
    final ucReq = widget.useCaseSelectionRequest?.trim();
    if (ucReq != null && ucReq.isNotEmpty) {
      _selectedUseCaseId = ucReq;
      _collapsedIds.remove(ucReq);
    }
  }

  void _selectUseCase(String id) {
    setState(() {
      _selectedUseCaseId = id;
    });
  }

  void _toggleExpanded(String id) {
    setState(() {
      if (!_collapsedIds.remove(id)) {
        _collapsedIds.add(id);
      }
    });
  }

  SpecPersona? _resolvePersona(String actorId) {
    final trimmed = actorId.trim();
    if (trimmed.isEmpty) return null;
    final lower = trimmed.toLowerCase();
    for (final persona in widget.project.vision.personas) {
      if (persona.id.trim().toLowerCase() == lower ||
          persona.name.trim().toLowerCase() == lower) {
        return persona;
      }
    }
    return null;
  }

  String _actorDisplayLabel(String actorId) {
    final persona = _resolvePersona(actorId);
    if (persona != null) return persona.name;
    return actorId.trim();
  }

  bool _requirementMatchesActor(FunctionalRequirement req, String actorRef) {
    final persona = _resolvePersona(actorRef);
    final refLower = actorRef.trim().toLowerCase();
    for (final id in req.actorIds) {
      final norm = id.trim().toLowerCase();
      if (norm.isEmpty) continue;
      if (norm == refLower) return true;
      if (persona != null &&
          (norm == persona.id.trim().toLowerCase() ||
              norm == persona.name.trim().toLowerCase())) {
        return true;
      }
    }
    return false;
  }

  List<FunctionalRequirement> _linkedRequirementsFor(UseCaseSpec uc) {
    final actorRef = uc.actorId.trim();
    if (actorRef.isEmpty) return const <FunctionalRequirement>[];
    return [
      for (final req in widget.project.cahierDesCharges.functionalRequirements)
        if (_requirementMatchesActor(req, actorRef)) req,
    ];
  }

  List<SpecModule> _linkedModulesFor(UseCaseSpec uc) {
    final reqs = _linkedRequirementsFor(uc);
    if (reqs.isEmpty) return const <SpecModule>[];
    final modIds = {
      for (final r in reqs)
        if (r.moduleId.trim().isNotEmpty) r.moduleId.trim(),
    };
    return [
      for (final m in widget.project.cahierDesCharges.modules)
        if (modIds.contains(m.id)) m,
    ];
  }

  Future<void> _openUseCaseDialog(
    BuildContext context, {
    UseCaseSpec? existing,
  }) async {
    final project = widget.project;
    final cdc = project.cahierDesCharges;

    final saved = await showDialog<UseCaseSpec>(
      context: context,
      builder: (_) => _UseCaseFormDialog(
        personas: project.vision.personas,
        existing: existing,
        matchedPersonaId: existing == null
            ? null
            : _resolvePersona(existing.actorId)?.id,
      ),
    );
    if (saved == null) return;

    final list = List<UseCaseSpec>.from(cdc.useCases);
    final idx = list.indexWhere((u) => u.id == saved.id);
    if (idx >= 0) {
      list[idx] = saved;
    } else {
      list.add(saved);
    }
    if (mounted) {
      setState(() {
        _selectedUseCaseId = saved.id;
        _collapsedIds.remove(saved.id);
      });
    }
    await widget.controller.updateProject(
      project.copyWith(
        cahierDesCharges: cdc.copyWith(useCases: list),
      ),
    );
  }

  Future<void> _deleteUseCase(UseCaseSpec uc) async {
    _collapsedIds.remove(uc.id);
    if (_selectedUseCaseId == uc.id) {
      _selectedUseCaseId = null;
    }
    final cdc = widget.project.cahierDesCharges;
    final next = cdc.useCases.where((x) => x.id != uc.id).toList();
    await widget.controller.updateProject(
      widget.project.copyWith(
        cahierDesCharges: cdc.copyWith(useCases: next),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isLight = SpecForgePrismScope.of(context).infoLevel.isLight;
    final cases = widget.project.cahierDesCharges.useCases;

    // Collecte les acteurs distincts présents dans les capacités fonctionnelles pour le filtre.
    final actorFilterEntries = <String, String>{};
    for (final uc in cases) {
      final label = _actorDisplayLabel(uc.actorId);
      if (label.isNotEmpty) {
        actorFilterEntries[label.toLowerCase()] = label;
      }
    }
    final activeActorFilter =
        _selectedActorKey != null &&
            actorFilterEntries.containsKey(_selectedActorKey)
        ? _selectedActorKey
        : null;

    // Modules joignables via les exigences des acteurs associés aux capacités.
    final moduleFilterEntries = <String, SpecModule>{};
    for (final uc in cases) {
      for (final mod in _linkedModulesFor(uc)) {
        moduleFilterEntries[mod.id] = mod;
      }
    }
    final activeModuleFilter =
        _selectedModuleId != null &&
            moduleFilterEntries.containsKey(_selectedModuleId)
        ? _selectedModuleId
        : null;

    final moderation = projectPrunedModeration(widget.project);
    final effectiveOnlyPending =
        widget.onlyPendingModeration &&
        moderation.pendingCountForKinds(const {
              ReverseSpecArtifactKind.useCase,
            }) >
            0;
    final filteredCases = cases.where((uc) {
      if (effectiveOnlyPending &&
          !moderation.hasPendingFor(ReverseSpecArtifactKind.useCase, uc.id)) {
        return false;
      }
      if (activeActorFilter != null &&
          _actorDisplayLabel(uc.actorId).toLowerCase() != activeActorFilter) {
        return false;
      }
      if (activeModuleFilter != null &&
          !_linkedModulesFor(uc).any((m) => m.id == activeModuleFilter)) {
        return false;
      }
      return true;
    }).toList();

    final selectedUseCase =
        (_selectedUseCaseId != null
            ? filteredCases
                  .where((uc) => uc.id == _selectedUseCaseId)
                  .firstOrNull
            : null) ??
        filteredCases.firstOrNull;

    final totalSteps = cases.fold<int>(0, (sum, u) => sum + u.mainFlow.length);
    final totalAlts = cases.fold<int>(
      0,
      (sum, u) => sum + u.alternativeFlows.length,
    );

    return Column(
      key: const ValueKey('spec-use-cases-tab'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Barre d'outils dédiée aux capacités fonctionnelles
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow.withValues(alpha: 0.6),
            border: Border(
              bottom: BorderSide(color: colors.outlineVariant),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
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
                      Container(
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          color: colors.primaryContainer,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          Icons.auto_stories_rounded,
                          size: 18,
                          color: colors.onPrimaryContainer,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              cases.isEmpty
                                  ? 'Scénarios & capacités fonctionnelles'
                                  : '${cases.length} capacité(s) fonctionnelle(s) formalisée(s)',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              cases.isEmpty
                                  ? (SpecForgePrismScope.of(
                                          context,
                                        ).infoLevel.isLight
                                        ? 'Contrat fonctionnel centré acteur : scénario nominal'
                                        : 'Contrat fonctionnel centré acteur : préconditions, étapes, alternatives et résultat garanti')
                                  : (SpecForgePrismScope.of(
                                          context,
                                        ).infoLevel.isLight
                                        ? '$totalSteps étape(s) nominale(s) · ${actorFilterEntries.length} acteur(s)'
                                        : '$totalSteps étape(s) nominale(s) · $totalAlts scénario(s) alternatif(s) · ${actorFilterEntries.length} acteur(s)'),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        key: const ValueKey('spec-uc-philosophy-help-btn'),
                        onPressed: () =>
                            showUseCaseVsEventStormingHelpDialog(context),
                        icon: const Icon(Icons.help_outline_rounded, size: 16),
                        label: const Text('Capacités fonctionnelles vs Event Storming'),
                      ),
                      if (SpecForgePrismScope.of(context).canEdit)
                        FilledButton.tonalIcon(
                          key: const ValueKey('spec-uc-add-btn'),
                          onPressed: () => _openUseCaseDialog(context),
                          icon: const Icon(Icons.add_rounded, size: 16),
                          label: const Text('Ajouter une capacité fonctionnelle'),
                        ),
                    ],
                  ),
                ],
              ),
              if (!isLight &&
                  (actorFilterEntries.length > 1 ||
                      activeActorFilter != null ||
                      moduleFilterEntries.isNotEmpty))
                Wrap(
                  key: const ValueKey('spec-uc-filters-bar'),
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (actorFilterEntries.length > 1 ||
                        activeActorFilter != null) ...[
                      Text(
                        'Acteur :',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      FilterChip(
                        label: Text('Tous (${cases.length})'),
                        selected: activeActorFilter == null,
                        visualDensity: VisualDensity.compact,
                        onSelected: (_) =>
                            setState(() => _selectedActorKey = null),
                      ),
                      for (final entry in actorFilterEntries.entries)
                        FilterChip(
                          avatar: const Icon(
                            Icons.person_outline_rounded,
                            size: 15,
                          ),
                          label: Text(entry.value),
                          selected: activeActorFilter == entry.key,
                          visualDensity: VisualDensity.compact,
                          onSelected: (_) => setState(
                            () => _selectedActorKey =
                                activeActorFilter == entry.key
                                    ? null
                                    : entry.key,
                          ),
                        ),
                    ],
                    if (moduleFilterEntries.isNotEmpty)
                      DropdownButton<String?>(
                        key: const ValueKey('spec-uc-module-filter'),
                        value: activeModuleFilter,
                        hint: const Text('Tous les modules'),
                        underline: const SizedBox.shrink(),
                        isDense: true,
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('Tous les modules'),
                          ),
                          for (final mod in moduleFilterEntries.values)
                            DropdownMenuItem<String?>(
                              value: mod.id,
                              child: Text(mod.name),
                            ),
                        ],
                        onChanged: (val) =>
                            setState(() => _selectedModuleId = val),
                      ),
                    if (activeActorFilter != null || activeModuleFilter != null)
                      TextButton.icon(
                        onPressed: () => setState(() {
                          _selectedActorKey = null;
                          _selectedModuleId = null;
                        }),
                        icon: const Icon(Icons.filter_alt_off_outlined, size: 15),
                        label: const Text('Réinitialiser'),
                      ),
                  ],
                ),
            ],
          ),
        ),
        Expanded(
          child: cases.isEmpty
              ? _UseCasesEmptyState(
                  onAdd: () => _openUseCaseDialog(context),
                  onOpenHelp: () =>
                      showUseCaseVsEventStormingHelpDialog(context),
                )
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final masterPane = _buildUseCasesMasterList(
                      context,
                      allCases: cases,
                      visibleCases: filteredCases,
                      selected: selectedUseCase,
                      theme: theme,
                      colors: colors,
                    );
                    final detailPane = _buildUseCaseDetailPane(
                      context,
                      allCases: cases,
                      selected: selectedUseCase,
                      theme: theme,
                      colors: colors,
                    );

                    if (constraints.maxWidth >= 560) {
                      const dividerWidth = SpecSplitHandle.width;
                      final availableWidth =
                          (constraints.maxWidth - dividerWidth).clamp(
                            0.0,
                            double.infinity,
                          );
                      final maxMasterWidth = math.max(
                        _minMasterWidth,
                        availableWidth - _minDetailWidth,
                      );
                      final storedWidth =
                          widget.controller.panelWidth(
                            SpecForgeController.useCasesMasterPanelKey,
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
                            key: const ValueKey('spec-uc-master-pane'),
                            width: masterWidth,
                            child: masterPane,
                          ),
                          SpecSplitHandle(
                            key: const ValueKey('spec-uc-master-split-handle'),
                            onDoubleTap: () => setState(() {
                              unawaited(
                                widget.controller.clearPanelWidth(
                                  SpecForgeController.useCasesMasterPanelKey,
                                ),
                              );
                            }),
                            onHorizontalDragDown: (details) {
                              final box =
                                  _splitRowKey.currentContext
                                          ?.findRenderObject()
                                      as RenderBox?;
                              if (box != null) {
                                final localX = box
                                    .globalToLocal(details.globalPosition)
                                    .dx;
                                _masterDragOffset = (localX - masterWidth)
                                    .clamp(0.0, SpecSplitHandle.width);
                              } else {
                                _masterDragOffset = SpecSplitHandle.width / 2;
                              }
                            },
                            onHorizontalDragUpdate: (details) {
                              final box =
                                  _splitRowKey.currentContext
                                          ?.findRenderObject()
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
                                  SpecForgeController.useCasesMasterPanelKey,
                                  clamped,
                                );
                              });
                            },
                            onHorizontalDragEnd: (_) => unawaited(
                              widget.controller.persistPanelWidths(),
                            ),
                          ),
                          Expanded(child: detailPane),
                        ],
                      );
                    }

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          key: const ValueKey('spec-uc-master-pane'),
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

  Widget _buildUseCasesMasterList(
    BuildContext context, {
    required List<UseCaseSpec> allCases,
    required List<UseCaseSpec> visibleCases,
    required UseCaseSpec? selected,
    required ThemeData theme,
    required ColorScheme colors,
  }) {
    if (visibleCases.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: Text(
            'Aucune capacité fonctionnelle pour ce filtre.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    final isDark = theme.brightness == Brightness.dark;
    final altPalette = _UseCaseSectionPalette.alternative(isDark);

    return ListView.builder(
      padding: const EdgeInsets.all(10),
      itemCount: visibleCases.length,
      itemBuilder: (context, index) {
        final uc = visibleCases[index];
        final originalIndex = allCases.indexOf(uc);
        final displayNumber = (originalIndex >= 0 ? originalIndex : index) + 1;
        final ucCode = 'UC-${displayNumber.toString().padLeft(2, '0')}';
        final isSelected = selected?.id == uc.id;
        final actorLabel = _actorDisplayLabel(uc.actorId);
        final moderation = projectPrunedModeration(widget.project);
        final modEntry = moderation.entryFor(
          ReverseSpecArtifactKind.useCase,
          uc.id,
        );
        final modStyle = moderationCardDecoration(modEntry, colors);

        return Card(
          key: ValueKey('spec-uc-tile-${uc.id}'),
          elevation: 0,
          margin: const EdgeInsets.only(bottom: 8),
          color:
              modStyle.cardBg ??
              (isSelected
                  ? colors.primaryContainer.withValues(alpha: 0.55)
                  : colors.surfaceContainerLow),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(
              color:
                  modStyle.cardBorder ??
                  (isSelected ? colors.primary : colors.outlineVariant),
              width: modStyle.cardBorder != null
                  ? modStyle.borderWidth
                  : (isSelected ? 1.5 : 1),
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => _selectUseCase(uc.id),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (modEntry != null) ...[
                    ProjectModerationBadge(
                      controller: widget.controller,
                      kind: ReverseSpecArtifactKind.useCase,
                      artifactId: uc.id,
                      registry: moderation,
                    ),
                    const SizedBox(height: 6),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          ucCode,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.w800,
                            color: colors.primary,
                          ),
                        ),
                      ),
                      SpecChatFocusToggle(itemId: uc.id),
                      if (!SpecForgePrismScope.of(context).infoLevel.isLight &&
                          uc.alternativeFlows.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: altPalette.badgeBackground,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '${uc.alternativeFlows.length} alt.',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: altPalette.foreground,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    uc.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    [
                      if (actorLabel.isNotEmpty) actorLabel,
                      '${uc.mainFlow.length} étape(s)',
                      if (!SpecForgePrismScope.of(context).infoLevel.isLight &&
                          uc.postconditions.isNotEmpty)
                        '${uc.postconditions.length} résultat(s)',
                    ].join(' · '),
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
      },
    );
  }

  Widget _buildUseCaseDetailPane(
    BuildContext context, {
    required List<UseCaseSpec> allCases,
    required UseCaseSpec? selected,
    required ThemeData theme,
    required ColorScheme colors,
  }) {
    if (selected == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Sélectionnez une capacité fonctionnelle dans la liste pour afficher sa fiche détaillée.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    final originalIndex = allCases.indexOf(selected);
    final displayNumber = (originalIndex >= 0 ? originalIndex : 0) + 1;

    final persona = _resolvePersona(selected.actorId);
    final linkedReqs = _linkedRequirementsFor(selected);
    final linkedMods = _linkedModulesFor(selected);

    return SingleChildScrollView(
      key: ValueKey('spec-uc-detail-pane-${selected.id}'),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      child: _UseCaseCard(
        useCase: selected,
        number: displayNumber,
        persona: persona,
        linkedRequirements: linkedReqs,
        linkedModules: linkedMods,
        traceability: _computeTraceability(selected),
        isExpanded: !_collapsedIds.contains(selected.id),
        onToggleExpanded: () => _toggleExpanded(selected.id),
        onEdit: () => _openUseCaseDialog(context, existing: selected),
        onDelete: () => _deleteUseCase(selected),
        onOpenActor: persona == null
            ? null
            : () => widget.onOpenActor?.call(persona.id),
        onOpenRequirement: widget.onOpenRequirement == null
            ? null
            : () => widget.onOpenRequirement?.call(
                persona?.id ?? selected.actorId.trim(),
              ),
        onOpenModule: widget.onOpenModule == null
            ? null
            : (modId) => widget.onOpenModule?.call(modId),
      ),
    );
  }

  _UseCaseTraceability _computeTraceability(UseCaseSpec uc) {
    final project = widget.project;
    final idLower = uc.id.trim().toLowerCase();
    final titleLower = uc.title.trim().toLowerCase();

    bool matches(String ref) {
      final norm = ref.trim().toLowerCase();
      return norm.isNotEmpty && (norm == idLower || norm == titleLower);
    }

    final exampleMaps = project.exampleMappings
        .where((m) => matches(m.useCaseId))
        .length;
    final uxJourneys = project.uxSpec.journeys
        .where((j) => j.useCaseIds.any(matches))
        .length;
    final uxScreens = project.uxSpec.screens
        .where((s) => s.useCaseIds.any(matches))
        .length;
    var gherkinScenarios = 0;
    for (final feature in project.qaSpec.features) {
      gherkinScenarios += feature.scenarios
          .where((sc) => sc.useCaseIds.any(matches))
          .length;
    }

    return _UseCaseTraceability(
      exampleMaps: exampleMaps,
      uxJourneys: uxJourneys,
      uxScreens: uxScreens,
      gherkinScenarios: gherkinScenarios,
    );
  }
}

class _UseCaseFormDialog extends StatefulWidget {
  const _UseCaseFormDialog({
    required this.personas,
    this.existing,
    this.matchedPersonaId,
  });

  final List<SpecPersona> personas;
  final UseCaseSpec? existing;
  final String? matchedPersonaId;

  @override
  State<_UseCaseFormDialog> createState() => _UseCaseFormDialogState();
}

class _UseCaseFormDialogState extends State<_UseCaseFormDialog> {
  static const String _customActorSentinel = '__custom_actor__';

  late final TextEditingController _titleCtrl;
  late final TextEditingController _customActorCtrl;
  late final TextEditingController _preconditionsCtrl;
  late final TextEditingController _mainFlowCtrl;
  late final TextEditingController _altFlowsCtrl;
  late final TextEditingController _postconditionsCtrl;
  late String _selectedActorOption;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _titleCtrl = TextEditingController(text: existing?.title ?? '');
    _customActorCtrl = TextEditingController();
    _preconditionsCtrl = TextEditingController(
      text: existing?.preconditions.join('\n') ?? '',
    );
    _mainFlowCtrl = TextEditingController(
      text: existing?.mainFlow.join('\n') ?? '',
    );
    _altFlowsCtrl = TextEditingController(
      text: existing?.alternativeFlows.join('\n') ?? '',
    );
    _postconditionsCtrl = TextEditingController(
      text: existing?.postconditions.join('\n') ?? '',
    );

    final initialActor = existing?.actorId.trim() ?? '';
    if (widget.matchedPersonaId != null) {
      _selectedActorOption = widget.matchedPersonaId!;
    } else if (initialActor.isEmpty) {
      _selectedActorOption = '';
    } else {
      _selectedActorOption = _customActorSentinel;
      _customActorCtrl.text = initialActor;
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _customActorCtrl.dispose();
    _preconditionsCtrl.dispose();
    _mainFlowCtrl.dispose();
    _altFlowsCtrl.dispose();
    _postconditionsCtrl.dispose();
    super.dispose();
  }

  List<String> _parseLines(String raw) => raw
      .split(RegExp(r'[\r\n]+'))
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();

  void _submit() {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) return;
    final resolvedActorId = _selectedActorOption == _customActorSentinel
        ? _customActorCtrl.text.trim()
        : _selectedActorOption;
    Navigator.pop(
      context,
      UseCaseSpec(
        id: widget.existing?.id ?? 'uc_${shortid.generate()}',
        title: title,
        actorId: resolvedActorId,
        preconditions: _parseLines(_preconditionsCtrl.text),
        mainFlow: _parseLines(_mainFlowCtrl.text),
        alternativeFlows: _parseLines(_altFlowsCtrl.text),
        postconditions: _parseLines(_postconditionsCtrl.text),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isCreate = widget.existing == null;

    return AlertDialog(
      key: const ValueKey('spec-uc-edit-dialog'),
      title: Row(
        children: [
          Icon(
            isCreate ? Icons.add_task_rounded : Icons.edit_note_rounded,
            size: 22,
            color: colors.primary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              isCreate
                  ? 'Nouvelle capacité fonctionnelle'
                  : 'Modifier la capacité fonctionnelle',
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              TextField(
                key: const ValueKey('spec-uc-title-field'),
                controller: _titleCtrl,
                decoration: const InputDecoration(
                  labelText: 'Titre de la capacité fonctionnelle *',
                  hintText: 'Ex. Valider une commande client',
                  border: OutlineInputBorder(),
                ),
              ),
              DropdownButtonFormField<String>(
                initialValue: _selectedActorOption,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Acteur principal',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.person_outline_rounded),
                ),
                items: [
                  const DropdownMenuItem(
                    value: '',
                    child: Text(
                      'Non spécifié',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  for (final p in widget.personas)
                    DropdownMenuItem(
                      value: p.id,
                      child: Text(
                        p.role.trim().isEmpty
                            ? p.name
                            : '${p.name} — ${p.role}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  const DropdownMenuItem(
                    value: _customActorSentinel,
                    child: Text(
                      'Autre acteur (saisie libre)…',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
                onChanged: (val) {
                  if (val != null) {
                    setState(() => _selectedActorOption = val);
                  }
                },
              ),
              if (_selectedActorOption == _customActorSentinel)
                TextField(
                  controller: _customActorCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nom de l’acteur',
                    hintText: 'Ex. Gestionnaire de stock',
                    border: OutlineInputBorder(),
                  ),
                ),
              TextField(
                key: const ValueKey('spec-uc-preconditions-field'),
                controller: _preconditionsCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Préconditions (une par ligne)',
                  hintText:
                      'La commande est au statut Brouillon\nAu moins une ligne produit est présente',
                  border: OutlineInputBorder(),
                ),
              ),
              TextField(
                key: const ValueKey('spec-uc-mainflow-field'),
                controller: _mainFlowCtrl,
                maxLines: 5,
                decoration: const InputDecoration(
                  labelText: 'Scénario nominal (une étape par ligne)',
                  hintText:
                      'L’acteur sélectionne la commande à valider\nLe système contrôle le stock et les plafonds\nLa commande est confirmée',
                  border: OutlineInputBorder(),
                ),
              ),
              TextField(
                key: const ValueKey('spec-uc-altflows-field'),
                controller: _altFlowsCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText:
                      'Scénarios alternatifs & cas d’erreur (un par ligne)',
                  hintText:
                      '2a. Stock insuffisant : blocage et proposition de reliquat',
                  border: OutlineInputBorder(),
                ),
              ),
              TextField(
                key: const ValueKey('spec-uc-postconditions-field'),
                controller: _postconditionsCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Postconditions garanties (une par ligne)',
                  hintText:
                      'La commande passe au statut Validée\nLe stock est réservé',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        FilledButton(
          key: const ValueKey('spec-uc-save-btn'),
          onPressed: _submit,
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}

class _UseCaseTraceability {
  const _UseCaseTraceability({
    required this.exampleMaps,
    required this.uxJourneys,
    required this.uxScreens,
    required this.gherkinScenarios,
  });

  final int exampleMaps;
  final int uxJourneys;
  final int uxScreens;
  final int gherkinScenarios;

  bool get hasAny =>
      exampleMaps > 0 ||
      uxJourneys > 0 ||
      uxScreens > 0 ||
      gherkinScenarios > 0;
}

class _UseCasesEmptyState extends StatelessWidget {
  const _UseCasesEmptyState({
    required this.onAdd,
    required this.onOpenHelp,
  });

  final VoidCallback onAdd;
  final VoidCallback onOpenHelp;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: colors.primaryContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.route_rounded,
                    size: 28,
                    color: colors.onPrimaryContainer,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Aucune capacité fonctionnelle formalisée',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  'Décrivez les interactions clés entre vos acteurs et le système '
                  '(préconditions, scénario nominal, alternatives et résultat garanti) '
                  'avec le Business Analyst ou en créant une fiche manuellement.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 18),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    FilledButton.icon(
                      onPressed: onAdd,
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Créer une capacité fonctionnelle'),
                    ),
                    OutlinedButton.icon(
                      onPressed: onOpenHelp,
                      icon: const Icon(Icons.help_outline_rounded, size: 18),
                      label: const Text('Différence avec l’Event Storming'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _UseCaseCard extends StatelessWidget {
  const _UseCaseCard({
    required this.useCase,
    required this.number,
    required this.persona,
    required this.linkedRequirements,
    required this.linkedModules,
    required this.traceability,
    required this.isExpanded,
    required this.onToggleExpanded,
    required this.onEdit,
    required this.onDelete,
    this.onOpenActor,
    this.onOpenRequirement,
    this.onOpenModule,
  });

  final UseCaseSpec useCase;
  final int number;
  final SpecPersona? persona;
  final List<FunctionalRequirement> linkedRequirements;
  final List<SpecModule> linkedModules;
  final _UseCaseTraceability traceability;
  final bool isExpanded;
  final VoidCallback onToggleExpanded;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback? onOpenActor;
  final VoidCallback? onOpenRequirement;
  final ValueChanged<String>? onOpenModule;

  static final RegExp _leadingStepPrefix = RegExp(
    r'^\s*(?:étape\s+)?\d+\s*[.):\-–]\s*',
    caseSensitive: false,
  );

  static final RegExp _altBranchPrefix = RegExp(
    r'^\s*([0-9]+[a-zA-Z]+(?:\.[0-9]+)?)\s*[.):\-–]\s*(.+)$',
  );

  String _cleanMainStep(String raw) {
    final cleaned = raw.replaceFirst(_leadingStepPrefix, '').trim();
    return cleaned.isEmpty ? raw.trim() : cleaned;
  }

  ({String badge, String text}) _splitAlternative(String raw, int index) {
    final trimmed = raw.trim();
    final match = _altBranchPrefix.firstMatch(trimmed);
    if (match != null) {
      return (badge: match.group(1)!, text: match.group(2)!.trim());
    }
    return (badge: 'Alt ${index + 1}', text: trimmed);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final ucCode = 'UC-${number.toString().padLeft(2, '0')}';

    final actorLabel = persona != null
        ? (persona!.role.trim().isEmpty
              ? persona!.name
              : '${persona!.name} · ${persona!.role}')
        : useCase.actorId.trim();

    final prePalette = _UseCaseSectionPalette.precondition(isDark);
    final altPalette = _UseCaseSectionPalette.alternative(isDark);
    final postPalette = _UseCaseSectionPalette.postcondition(isDark);

    return PrismCardExpertScope(
      toggleKey: ValueKey('prism-card-expert-uc-${useCase.id}'),
      builder: (cardCtx, expertToggle, isLocalExpert) {
        final cardPrism = SpecForgePrismScope.of(cardCtx);
        final cardIsLight = cardPrism.infoLevel.isLight;
        final cardIsExpert = cardPrism.infoLevel.isExpert;
        final hasVisibleBody =
            useCase.mainFlow.isNotEmpty ||
            (!cardIsLight &&
                (useCase.preconditions.isNotEmpty ||
                    useCase.alternativeFlows.isNotEmpty ||
                    useCase.postconditions.isNotEmpty));
        return Container(
          key: ValueKey('spec-uc-card-${useCase.id}'),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isLocalExpert
                  ? colors.primary.withValues(alpha: 0.7)
                  : colors.outlineVariant.withValues(
                      alpha: isDark ? 0.85 : 0.75,
                    ),
            ),
            boxShadow: [
              BoxShadow(
                color: colors.shadow.withValues(alpha: isDark ? 0.24 : 0.06),
                blurRadius: 12,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // En-tête teinté cliquable avec badge UC-xx, titre, acteur, métriques et chevron
              Material(
                type: MaterialType.transparency,
                child: InkWell(
                  key: ValueKey('spec-uc-header-${useCase.id}'),
              onTap: onToggleExpanded,
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      colors.primaryContainer.withValues(
                        alpha: isDark ? 0.36 : 0.48,
                      ),
                      colors.surfaceContainerLow.withValues(
                        alpha: isDark ? 0.45 : 0.65,
                      ),
                    ],
                  ),
                  border: isExpanded
                      ? Border(
                          bottom: BorderSide(
                            color: colors.outlineVariant.withValues(alpha: 0.7),
                          ),
                        )
                      : null,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Tooltip(
                      message: 'Identifiant technique : ${useCase.id}',
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: colors.primary,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          ucCode,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: colors.onPrimary,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            useCase.title,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              height: 1.25,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              _MetaPill(
                                icon: Icons.person_outline_rounded,
                                label: actorLabel.isNotEmpty
                                    ? actorLabel
                                    : 'Acteur à préciser',
                                background: actorLabel.isNotEmpty
                                    ? colors.secondaryContainer
                                    : colors.surfaceContainerHighest,
                                foreground: actorLabel.isNotEmpty
                                    ? colors.onSecondaryContainer
                                    : colors.onSurfaceVariant,
                              ),
                              if (useCase.mainFlow.isNotEmpty)
                                _MetaPill(
                                  icon: Icons.format_list_numbered_rounded,
                                  label:
                                      '${useCase.mainFlow.length} étape${useCase.mainFlow.length > 1 ? 's' : ''}',
                                  background: colors.surfaceContainerHighest
                                      .withValues(alpha: 0.85),
                                  foreground: colors.onSurfaceVariant,
                                ),
                              if (!cardIsLight &&
                                  useCase.alternativeFlows.isNotEmpty)
                                _MetaPill(
                                  icon: Icons.alt_route_rounded,
                                  label:
                                      '${useCase.alternativeFlows.length} alternatif${useCase.alternativeFlows.length > 1 ? 's' : ''}',
                                  background: altPalette.badgeBackground,
                                  foreground: altPalette.foreground,
                                ),
                              if (!cardIsLight &&
                                  useCase.postconditions.isNotEmpty)
                                _MetaPill(
                                  icon: Icons.verified_outlined,
                                  label:
                                      '${useCase.postconditions.length} résultat${useCase.postconditions.length > 1 ? 's' : ''}',
                                  background: postPalette.badgeBackground,
                                  foreground: postPalette.foreground,
                                ),
                            ],
                          ),
                          if (cardIsExpert)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                'id=${useCase.id}'
                                '${useCase.actorId.isNotEmpty ? ' · actorId=${useCase.actorId}' : ''}'
                                ' · pré=${useCase.preconditions.length} · étapes=${useCase.mainFlow.length} · alt=${useCase.alternativeFlows.length}',
                                key: ValueKey(
                                  'spec-uc-expert-meta-${useCase.id}',
                                ),
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontFamily: 'monospace',
                                  fontSize: 10.5,
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        expertToggle,
                        if (cardPrism.canEdit) ...[
                          IconButton(
                            key: ValueKey('spec-uc-edit-${useCase.id}'),
                            tooltip: 'Modifier la capacité fonctionnelle',
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            visualDensity: VisualDensity.compact,
                            onPressed: onEdit,
                          ),
                          IconButton(
                            key: ValueKey('spec-uc-delete-${useCase.id}'),
                            tooltip: 'Supprimer la capacité fonctionnelle',
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              size: 18,
                            ),
                            visualDensity: VisualDensity.compact,
                            onPressed: onDelete,
                          ),
                        ],
                        IconButton(
                          key: ValueKey('spec-uc-toggle-${useCase.id}'),
                          tooltip: isExpanded
                              ? 'Replier la capacité fonctionnelle'
                              : 'Déplier la capacité fonctionnelle',
                          visualDensity: VisualDensity.compact,
                          onPressed: onToggleExpanded,
                          icon: AnimatedRotation(
                            turns: isExpanded ? 0.5 : 0.0,
                            duration: const Duration(milliseconds: 200),
                            curve: Curves.easeOutCubic,
                            child: const Icon(
                              Icons.expand_more_rounded,
                              size: 20,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Corps dépliable structuré en blocs lisibles + pied de traçabilité
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: !isExpanded
                ? const SizedBox.shrink()
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: 14,
                          children: [
                if (!hasVisibleBody)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: colors.outlineVariant),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.info_outline_rounded,
                          size: 18,
                          color: colors.onSurfaceVariant,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Cette capacité fonctionnelle ne détaille pas encore ses étapes. Cliquez sur « Modifier » ou demandez au Business Analyst de compléter le scénario.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                // 1. Préconditions
                if (!cardIsLight && useCase.preconditions.isNotEmpty)
                  _AccentSectionBox(
                    palette: prePalette,
                    icon: Icons.login_rounded,
                    title: 'Préconditions',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 6,
                      children: [
                        for (final pre in useCase.preconditions)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(top: 3),
                                child: Icon(
                                  Icons.subdirectory_arrow_right_rounded,
                                  size: 15,
                                  color: prePalette.accent,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  pre,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: prePalette.foreground,
                                    height: 1.35,
                                  ),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),

                // 2. Scénario nominal (frise verticale numérotée)
                if (useCase.mainFlow.isNotEmpty)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.route_rounded,
                            size: 16,
                            color: colors.primary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Scénario nominal',
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: colors.primary,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      for (var i = 0; i < useCase.mainFlow.length; i++)
                        _TimelineStepRow(
                          stepNumber: i + 1,
                          text: _cleanMainStep(useCase.mainFlow[i]),
                          isLast: i == useCase.mainFlow.length - 1,
                        ),
                    ],
                  ),

                // 3. Scénarios alternatifs & erreurs
                if (!cardIsLight && useCase.alternativeFlows.isNotEmpty)
                  _AccentSectionBox(
                    palette: altPalette,
                    icon: Icons.alt_route_rounded,
                    title: 'Scénarios alternatifs & cas d’erreur',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 8,
                      children: [
                        for (
                          var i = 0;
                          i < useCase.alternativeFlows.length;
                          i++
                        )
                          Builder(
                            builder: (context) {
                              final parsed = _splitAlternative(
                                useCase.alternativeFlows[i],
                                i,
                              );
                              return Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: altPalette.badgeBackground,
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: altPalette.accent.withValues(
                                          alpha: 0.45,
                                        ),
                                      ),
                                    ),
                                    child: Text(
                                      parsed.badge,
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            color: altPalette.foreground,
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      parsed.text,
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                            color: altPalette.foreground,
                                            height: 1.35,
                                          ),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                      ],
                    ),
                  ),

                // 4. Postconditions
                if (!cardIsLight && useCase.postconditions.isNotEmpty)
                  _AccentSectionBox(
                    palette: postPalette,
                    icon: Icons.verified_rounded,
                    title: 'Postconditions · Résultat garanti',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 6,
                      children: [
                        for (final post in useCase.postconditions)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Icon(
                                  Icons.check_circle_outline_rounded,
                                  size: 16,
                                  color: postPalette.accent,
                                ),
                              ),
                              const SizedBox(width: 7),
                              Expanded(
                                child: Text(
                                  post,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: postPalette.foreground,
                                    height: 1.35,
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
          ),

          // Dépendances avec les autres notions de la page (Prism Normal / Expert)
          if (!cardIsLight &&
              (persona != null ||
                  linkedModules.isNotEmpty ||
                  linkedRequirements.isNotEmpty))
            Container(
              key: ValueKey('spec-uc-deps-${useCase.id}'),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow.withValues(alpha: 0.5),
                border: Border(
                  top: BorderSide(
                    color: colors.outlineVariant.withValues(alpha: 0.65),
                  ),
                ),
              ),
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Dépendances :',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (persona != null)
                    _MetaPill(
                      icon: Icons.person_outline_rounded,
                      label: 'Acteur : ${persona!.name}',
                      background: colors.secondaryContainer,
                      foreground: colors.onSecondaryContainer,
                      onTap: onOpenActor,
                    ),
                  for (final mod in linkedModules)
                    _MetaPill(
                      icon: Icons.widgets_outlined,
                      label: mod.name,
                      background: colors.primaryContainer.withValues(alpha: 0.65),
                      foreground: colors.onPrimaryContainer,
                      onTap: onOpenModule == null
                          ? null
                          : () => onOpenModule!(mod.id),
                    ),
                  for (final req in linkedRequirements)
                    _MetaPill(
                      icon: Icons.checklist_rtl_rounded,
                      label: req.code,
                      background: colors.tertiaryContainer.withValues(alpha: 0.7),
                      foreground: colors.onTertiaryContainer,
                      onTap: onOpenRequirement,
                    ),
                ],
              ),
            ),

          // Pied de carte discret : traçabilité aval & identifiant
          if (traceability.hasAny)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow.withValues(alpha: 0.7),
                border: Border(
                  top: BorderSide(
                    color: colors.outlineVariant.withValues(alpha: 0.65),
                  ),
                ),
              ),
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Traçabilité :',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (traceability.exampleMaps > 0)
                    _MetaPill(
                      icon: Icons.view_kanban_outlined,
                      label: '${traceability.exampleMaps} Example Map',
                      background: colors.surfaceContainerHighest,
                      foreground: colors.onSurfaceVariant,
                    ),
                  if (traceability.uxJourneys > 0)
                    _MetaPill(
                      icon: Icons.timeline_rounded,
                      label: '${traceability.uxJourneys} parcours UX',
                      background: colors.surfaceContainerHighest,
                      foreground: colors.onSurfaceVariant,
                    ),
                  if (traceability.uxScreens > 0)
                    _MetaPill(
                      icon: Icons.desktop_windows_outlined,
                      label:
                          '${traceability.uxScreens} écran${traceability.uxScreens > 1 ? 's' : ''} UX',
                      background: colors.surfaceContainerHighest,
                      foreground: colors.onSurfaceVariant,
                    ),
                  if (traceability.gherkinScenarios > 0)
                    _MetaPill(
                      icon: Icons.fact_check_outlined,
                      label:
                          '${traceability.gherkinScenarios} scénario${traceability.gherkinScenarios > 1 ? 's' : ''} Gherkin',
                      background: colors.surfaceContainerHighest,
                      foreground: colors.onSurfaceVariant,
                    ),
                ],
              ),
            ),
                    ],
                  ),
          ),
        ],
      ),
    );
      },
    );
  }
}

class _AccentSectionBox extends StatelessWidget {
  const _AccentSectionBox({
    required this.palette,
    required this.icon,
    required this.title,
    required this.child,
  });

  final _UseCaseSectionPalette palette;
  final IconData icon;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 4, color: palette.accent),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 11),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 8,
                  children: [
                    Row(
                      children: [
                        Icon(icon, size: 15, color: palette.accent),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            title,
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: palette.foreground,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.15,
                            ),
                          ),
                        ),
                      ],
                    ),
                    child,
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TimelineStepRow extends StatelessWidget {
  const _TimelineStepRow({
    required this.stepNumber,
    required this.text,
    required this.isLast,
  });

  final int stepNumber;
  final String text;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 28,
            child: Column(
              children: [
                Container(
                  width: 24,
                  height: 24,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: colors.primaryContainer,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: colors.primary.withValues(alpha: 0.5),
                      width: 1.2,
                    ),
                  ),
                  child: Text(
                    '$stepNumber',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onPrimaryContainer,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 2),
                      color: colors.primary.withValues(alpha: 0.24),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: 2, bottom: isLast ? 2 : 10),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerLow.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: colors.outlineVariant.withValues(alpha: 0.55),
                  ),
                ),
                child: Text(
                  text,
                  style: theme.textTheme.bodyMedium?.copyWith(height: 1.35),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({
    required this.icon,
    required this.label,
    required this.background,
    required this.foreground,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final Color background;
  final Color foreground;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: foreground),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: foreground,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return pill;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: pill,
      ),
    );
  }
}

/// Affiche une boîte de dialogue pédagogique expliquant la différence de
/// philosophie et la complémentarité entre les **Capacités fonctionnelles du Cahier des
/// charges** (étape 3) et l'**Event Storming** (étape 4) dans SuperSpecForge.
Future<void> showUseCaseVsEventStormingHelpDialog(BuildContext context) async {
  await showDialog<void>(
    context: context,
    builder: (ctx) {
      final theme = Theme.of(ctx);
      final colors = theme.colorScheme;
      final isDark = theme.brightness == Brightness.dark;

      final useCaseAccent = isDark
          ? const Color(0xFF64B5F6)
          : const Color(0xFF1565C0);
      final useCaseBg = isDark
          ? const Color(0xFF14263B)
          : const Color(0xFFF0F6FF);
      final useCaseBorder = isDark
          ? const Color(0xFF2D5480)
          : const Color(0xFFBBDEFB);

      final esAccent = isDark
          ? const Color(0xFFFFB74D)
          : const Color(0xFFE65100);
      final esBg = isDark
          ? const Color(0xFF362210)
          : const Color(0xFFFFF6EA);
      final esBorder = isDark
          ? const Color(0xFF70451E)
          : const Color(0xFFFFCC80);

      final bridges = <({IconData icon, String title, String detail})>[
        (
          icon: Icons.bolt_rounded,
          title: '1. Amorçage (Étape 3 → Étape 4)',
          detail:
              'Un clic sur « Amorcer depuis CdC » dans l’Event Storming transforme vos modules en Bounded Contexts et vos capacités fonctionnelles en commandes (infinitif), agrégats et événements/outcomes.',
        ),
        (
          icon: Icons.fact_check_outlined,
          title: '2. Fil rouge UX & QA (Capacités fonctionnelles)',
          detail:
              'Les Capacités fonctionnelles portent la traçabilité fonctionnelle (useCaseIds) vers l’Example Mapping, les Parcours & Écrans UX et les scénarios d’acceptation Gherkin.',
        ),
        (
          icon: Icons.hub_outlined,
          title: '3. Moteur DDD & Architecture (Event Storming)',
          detail:
              'L’Event Storming nourrit les Objets métiers depuis les agrégats (AGG-*), les Règles RG-xxx depuis les politiques violettes, les Systèmes externes (EXT-*) et les risques FinOps (Hotspots).',
        ),
        (
          icon: Icons.account_tree_outlined,
          title: '4. Convergence dans Design & Build',
          detail:
              'Dans Design → Cas d’usage & orchestration, les deux sont combinés : une commande sur un seul agrégat devient un Use Case CQRS unitaire ; un enchaînement multi-agrégats ou inter-contextes devient une Saga avec matrice de compensations.',
        ),
      ];

      return AlertDialog(
        key: const ValueKey('spec-uc-philosophy-help-dialog'),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.compare_arrows_rounded,
                size: 20,
                color: colors.onPrimaryContainer,
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'Capacités fonctionnelles vs Event Storming : deux philosophies',
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: double.maxFinite,
          height: 560,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 14,
              children: [
                // Bandeau de synthèse
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: colors.outlineVariant),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 6,
                    children: [
                      Text(
                        'Deux lunettes complémentaires sur le même métier',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'Ces deux étapes ne font pas doublon : les Capacités fonctionnelles capturent la promesse fonctionnelle vue par l’utilisateur (boîte noire), '
                        'tandis que l’Event Storming révèle la mécanique événementielle du domaine au fil du temps (boîte blanche DDD).',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),

                // Comparaison côte à côte
                LayoutBuilder(
                  builder: (context, constraints) {
                    final leftCard = _PhilosophyComparisonCard(
                      badge: 'ÉTAPE 3 · CAHIER D’EXIGENCE',
                      title: 'Capacités fonctionnelles',
                      subtitle: 'Centré Utilisateur & Contrat fonctionnel',
                      icon: Icons.auto_stories_rounded,
                      accent: useCaseAccent,
                      background: useCaseBg,
                      border: useCaseBorder,
                      centralQuestion:
                          '« Qu’est-ce que l’utilisateur veut accomplir et quel résultat lui garantit-on ? »',
                      points: const [
                        (
                          label: 'Angle de vue',
                          value:
                              'Boîte noire orientée dialogue Acteur ↔ Système, sur un scénario isolé.',
                        ),
                        (
                          label: 'Structure',
                          value:
                              'Acteur, Préconditions, Scénario nominal, Alternatifs/erreurs et Postconditions.',
                        ),
                        (
                          label: 'Force clé',
                          value:
                              'Immédiatement lisible par le métier pour valider le périmètre, concevoir l’UX et rédiger les tests BDD / Gherkin.',
                        ),
                      ],
                    );

                    final rightCard = _PhilosophyComparisonCard(
                      badge: 'ÉTAPE 4 · OPTIONNELLE (DDD)',
                      title: 'Event Storming',
                      subtitle: 'Centré Temps, Causalité & Bounded Contexts',
                      icon: Icons.bolt_rounded,
                      accent: esAccent,
                      background: esBg,
                      border: esBorder,
                      centralQuestion:
                          '« Que se passe-t-il dans le domaine et quel événement déclenche la suite ? »',
                      points: const [
                        (
                          label: 'Angle de vue',
                          value:
                              'Boîte blanche chronologique découpée par Bounded Context (.es.yaml).',
                        ),
                        (
                          label: 'Structure',
                          value:
                              'Read Model → Acteur / Politique → Commande (infinitif) → Agrégat / Système externe → Événement (passé composé) / Outcomes + Hotspots.',
                        ),
                        (
                          label: 'Force clé',
                          value:
                              'Expose le parallélisme (all_of / any_of), les automatismes, les frontières d’agrégats et les dépendances inter-services.',
                        ),
                      ],
                    );

                    if (constraints.maxWidth < 600) {
                      return Column(
                        spacing: 12,
                        children: [leftCard, rightCard],
                      );
                    }
                    return IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: leftCard),
                          const SizedBox(width: 12),
                          Expanded(child: rightCard),
                        ],
                      ),
                    );
                  },
                ),

                // Articulation dans SuperSpecForge
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: colors.outlineVariant),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 10,
                    children: [
                      Text(
                        'Comment ils s’articulent dans SuperSpecForge',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      for (final b in bridges)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(5),
                              decoration: BoxDecoration(
                                color: colors.primaryContainer.withValues(
                                  alpha: 0.7,
                                ),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Icon(
                                b.icon,
                                size: 15,
                                color: colors.onPrimaryContainer,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                spacing: 2,
                                children: [
                                  Text(
                                    b.title,
                                    style: theme.textTheme.labelLarge?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    b.detail,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: colors.onSurfaceVariant,
                                      height: 1.35,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),

                // Conseil pratique
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: colors.tertiaryContainer.withValues(
                      alpha: isDark ? 0.32 : 0.45,
                    ),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: colors.tertiary.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.tips_and_updates_outlined,
                        size: 18,
                        color: colors.tertiary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Règle pratique : formalisez toujours vos Capacités fonctionnelles d’abord pour aligner le métier sur le « quoi ». '
                          'Appuyez-vous ensuite sur l’Event Storming dès que le processus implique des réactions en chaîne, '
                          'des automatismes, plusieurs agrégats ou des services externes.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Compris'),
          ),
        ],
      );
    },
  );
}

class _PhilosophyComparisonCard extends StatelessWidget {
  const _PhilosophyComparisonCard({
    required this.badge,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.accent,
    required this.background,
    required this.border,
    required this.centralQuestion,
    required this.points,
  });

  final String badge;
  final String title;
  final String subtitle;
  final IconData icon;
  final Color accent;
  final Color background;
  final Color border;
  final String centralQuestion;
  final List<({String label, String value})> points;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: accent.withValues(alpha: 0.4)),
                ),
                child: Text(
                  badge,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: accent,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
              const Spacer(),
              Icon(icon, size: 20, color: accent),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 2,
            children: [
              Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                subtitle,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: accent,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: colors.surface.withValues(alpha: 0.72),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: border.withValues(alpha: 0.7)),
            ),
            child: Text(
              centralQuestion,
              style: theme.textTheme.bodySmall?.copyWith(
                fontStyle: FontStyle.italic,
                fontWeight: FontWeight.w600,
                height: 1.35,
              ),
            ),
          ),
          for (final point in points)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Text(
                  point.label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: accent,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.2,
                  ),
                ),
                Text(
                  point.value,
                  style: theme.textTheme.bodySmall?.copyWith(height: 1.35),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
