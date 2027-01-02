/// Éditeurs visuels interactifs de Value Streams ([ValueStreamSpec]) et de
/// Processus métier ([BusinessProcessSpec]) avec canevas zoomable, alignement
/// Capabilities / Bounded Contexts / Applicatifs, vue en couloirs (swimlanes)
/// et inspecteur de propriétés ([showValueStreamVisualEditor],
/// [showBusinessProcessVisualEditor]).
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:shortid/shortid.dart';

import '../../../models/context_map_spec.dart';
import '../../../models/domain_catalog.dart';
import '../../../models/usecase_orchestration_spec.dart';
import '../../spec_forge_glass.dart';
import 'capability_map_tab.dart' show strategicTypeColor;

final RegExp _visualCodeRegex = RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$');

String _visualSlugify(String raw) {
  final slug = raw
      .toLowerCase()
      .replaceAll(RegExp(r'[àâä]'), 'a')
      .replaceAll(RegExp(r'[éèêë]'), 'e')
      .replaceAll(RegExp(r'[îï]'), 'i')
      .replaceAll(RegExp(r'[ôö]'), 'o')
      .replaceAll(RegExp(r'[ùûü]'), 'u')
      .replaceAll('ç', 'c')
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  return slug.length >= 2 ? slug : 'item-${shortid.generate().toLowerCase()}';
}

/// Ouvre l'éditeur visuel de [ValueStreamSpec] en tant que page dédiée avec
/// bouton de retour et retourne la version enregistrée, ou `null` en cas de
/// retour sans sauvegarde / mode lecture seule.
Future<ValueStreamSpec?> showValueStreamVisualEditor(
  BuildContext context, {
  required DomainCatalog catalog,
  ValueStreamSpec? existing,
  bool readOnly = false,
}) {
  final page = InheritedTheme.captureAll(
    context,
    ValueStreamVisualEditorPage(
      catalog: catalog,
      existing: existing,
      readOnly: readOnly,
    ),
  );
  return Navigator.of(context).push<ValueStreamSpec>(
    MaterialPageRoute<ValueStreamSpec>(builder: (_) => page),
  );
}

/// Ouvre l'éditeur visuel de [BusinessProcessSpec] en tant que page dédiée
/// avec bouton de retour et retourne la version enregistrée, ou `null` en cas
/// de retour sans sauvegarde / mode lecture seule.
Future<BusinessProcessSpec?> showBusinessProcessVisualEditor(
  BuildContext context, {
  required DomainCatalog catalog,
  BusinessProcessSpec? existing,
  bool readOnly = false,
}) {
  final page = InheritedTheme.captureAll(
    context,
    BusinessProcessVisualEditorPage(
      catalog: catalog,
      existing: existing,
      readOnly: readOnly,
    ),
  );
  return Navigator.of(context).push<BusinessProcessSpec>(
    MaterialPageRoute<BusinessProcessSpec>(builder: (_) => page),
  );
}

// ============================================================================
// 1. ÉDITEUR VISUEL DE VALUE STREAM
// ============================================================================

/// Page plein écran dédiée à l'édition visuelle d'un [ValueStreamSpec] :
/// flux horizontal d'étapes créatrices de valeur, matrice d'alignement
/// Capabilities / Bounded Contexts, processus liés et inspecteur.
class ValueStreamVisualEditorPage extends StatefulWidget {
  /// Crée l'éditeur visuel de Value Stream.
  const ValueStreamVisualEditorPage({
    required this.catalog,
    this.existing,
    this.readOnly = false,
    super.key,
  });

  /// Catalogue courant (Capabilities, Bounded Contexts, Processus).
  final DomainCatalog catalog;

  /// Value Stream existant, ou `null` pour une création.
  final ValueStreamSpec? existing;

  /// Mode lecture seule.
  final bool readOnly;

  @override
  State<ValueStreamVisualEditorPage> createState() =>
      _ValueStreamVisualEditorPageState();
}

class _ValueStreamVisualEditorPageState
    extends State<ValueStreamVisualEditorPage> {
  final _formKey = GlobalKey<FormState>();
  final TransformationController _transformCtrl = TransformationController();
  final GlobalKey _canvasViewportKey = GlobalKey();

  late final TextEditingController _nameCtrl;
  late final TextEditingController _codeCtrl;
  late final TextEditingController _segmentCtrl;
  late final TextEditingController _ownerCtrl;
  late final TextEditingController _descCtrl;

  late final TextEditingController _stepNameCtrl;
  late final TextEditingController _stepOutcomeCtrl;
  late final TextEditingController _stepDescCtrl;

  late List<ValueStreamStepSpec> _steps;
  late Set<String> _linkedCapIds;
  late Set<String> _linkedBcIds;
  late bool _isActive;
  int? _selectedStepIndex;
  bool _inspectingStreamProps = false;
  double _zoomScale = 1.0;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    _nameCtrl = TextEditingController(text: ex?.name ?? '');
    _codeCtrl = TextEditingController(text: ex?.code ?? '');
    _segmentCtrl = TextEditingController(text: ex?.customerSegment ?? '');
    _ownerCtrl = TextEditingController(text: ex?.ownerTeam ?? '');
    _descCtrl = TextEditingController(text: ex?.description ?? '');

    _steps = List<ValueStreamStepSpec>.from(ex?.steps ?? const []);
    _linkedCapIds = <String>{...?ex?.linkedCapabilityIds};
    _linkedBcIds = <String>{...?ex?.linkedBoundedContextIds};
    _isActive = ex?.isActive ?? true;

    _selectedStepIndex = _steps.isNotEmpty ? 0 : null;
    _inspectingStreamProps = _steps.isEmpty;

    final first = _selectedStepIndex != null ? _steps[0] : null;
    _stepNameCtrl = TextEditingController(text: first?.name ?? '');
    _stepOutcomeCtrl = TextEditingController(text: first?.outcome ?? '');
    _stepDescCtrl = TextEditingController(text: first?.description ?? '');

    _transformCtrl.addListener(_onTransformChanged);
  }

  @override
  void dispose() {
    _transformCtrl.removeListener(_onTransformChanged);
    _transformCtrl.dispose();
    _nameCtrl.dispose();
    _codeCtrl.dispose();
    _segmentCtrl.dispose();
    _ownerCtrl.dispose();
    _descCtrl.dispose();
    _stepNameCtrl.dispose();
    _stepOutcomeCtrl.dispose();
    _stepDescCtrl.dispose();
    super.dispose();
  }

  void _onTransformChanged() {
    final next = _transformCtrl.value.getMaxScaleOnAxis();
    if ((next - _zoomScale).abs() >= 0.01) {
      setState(() => _zoomScale = next);
    }
  }

  void _selectStep(int? index) {
    setState(() {
      if (index == null || index < 0 || index >= _steps.length) {
        _selectedStepIndex = null;
        _inspectingStreamProps = true;
        _stepNameCtrl.text = '';
        _stepOutcomeCtrl.text = '';
        _stepDescCtrl.text = '';
      } else {
        _selectedStepIndex = index;
        _inspectingStreamProps = false;
        final step = _steps[index];
        _stepNameCtrl.text = step.name;
        _stepOutcomeCtrl.text = step.outcome;
        _stepDescCtrl.text = step.description;
      }
    });
  }

  void _updateSelectedStep(
    ValueStreamStepSpec Function(ValueStreamStepSpec current) updater,
  ) {
    final idx = _selectedStepIndex;
    if (idx == null || idx < 0 || idx >= _steps.length) return;
    setState(() {
      final updated = updater(_steps[idx]);
      _steps[idx] = updated;
      if (updated.capabilityId != null) {
        _linkedCapIds.add(updated.capabilityId!);
      }
      if (updated.boundedContextId != null) {
        _linkedBcIds.add(updated.boundedContextId!);
      }
    });
  }

  void _insertStepAt(int index) {
    if (widget.readOnly) return;
    final clamped = index.clamp(0, _steps.length);
    final nextNumber = _steps.length + 1;
    final newStep = ValueStreamStepSpec(
      id: 'vstep_${shortid.generate()}',
      name: 'Étape $nextNumber',
    );
    setState(() {
      _steps.insert(clamped, newStep);
    });
    _selectStep(clamped);
  }

  void _moveStep(int fromIndex, int delta) {
    if (widget.readOnly) return;
    final toIndex = fromIndex + delta;
    if (toIndex < 0 || toIndex >= _steps.length) return;
    setState(() {
      final item = _steps.removeAt(fromIndex);
      _steps.insert(toIndex, item);
      if (_selectedStepIndex == fromIndex) {
        _selectedStepIndex = toIndex;
      } else if (_selectedStepIndex == toIndex) {
        _selectedStepIndex = fromIndex;
      }
    });
  }

  void _duplicateStep(int index) {
    if (widget.readOnly || index < 0 || index >= _steps.length) return;
    final src = _steps[index];
    final copy = src.copyWith(
      id: 'vstep_${shortid.generate()}',
      name: '${src.name} (copie)',
    );
    setState(() {
      _steps.insert(index + 1, copy);
    });
    _selectStep(index + 1);
  }

  void _deleteStep(int index) {
    if (widget.readOnly || index < 0 || index >= _steps.length) return;
    setState(() {
      _steps.removeAt(index);
    });
    if (_steps.isEmpty) {
      _selectStep(null);
    } else {
      final nextIdx = index >= _steps.length ? _steps.length - 1 : index;
      _selectStep(nextIdx);
    }
  }

  void _syncLinksFromSteps() {
    setState(() {
      for (final step in _steps) {
        if (step.capabilityId != null &&
            widget.catalog.enterpriseCapabilities.any(
              (c) => c.id == step.capabilityId,
            )) {
          _linkedCapIds.add(step.capabilityId!);
        }
        if (step.boundedContextId != null &&
            widget.catalog.boundedContextById(step.boundedContextId) != null) {
          _linkedBcIds.add(step.boundedContextId!);
        }
      }
    });
  }

  void _stepZoom(double delta) {
    final current = _transformCtrl.value.getMaxScaleOnAxis();
    final next = (current + delta).clamp(0.45, 1.85);
    if ((next - current).abs() < 0.005) return;
    final box =
        _canvasViewportKey.currentContext?.findRenderObject() as RenderBox?;
    final focalViewport = box != null
        ? Offset(box.size.width / 2, box.size.height / 2)
        : Offset.zero;
    final focalScene = _transformCtrl.toScene(focalViewport);
    _transformCtrl.value = Matrix4.diagonal3Values(next, next, 1.0)
      ..setTranslationRaw(
        focalViewport.dx - focalScene.dx * next,
        focalViewport.dy - focalScene.dy * next,
        0.0,
      );
  }

  void _resetZoom() {
    _transformCtrl.value = Matrix4.identity();
  }

  void _save() {
    if (widget.readOnly) return;
    final rawName = _nameCtrl.text.trim();
    if (rawName.length < 2) {
      setState(() => _inspectingStreamProps = true);
      _formKey.currentState?.validate();
      _showError('Le nom du Value Stream doit contenir au moins 2 caractères.');
      return;
    }
    final rawCode = _codeCtrl.text.trim();
    final code = rawCode.isNotEmpty ? rawCode : _visualSlugify(rawName);
    if (code.length < 2 || code.length > 64 || !_visualCodeRegex.hasMatch(code)) {
      setState(() => _inspectingStreamProps = true);
      _showError('Le code doit respecter le format kebab-case (2 à 64 car.).');
      return;
    }
    final duplicateCode = widget.catalog.valueStreams.any(
      (v) =>
          v.id != widget.existing?.id &&
          v.code.toLowerCase() == code.toLowerCase(),
    );
    if (duplicateCode) {
      setState(() => _inspectingStreamProps = true);
      _showError('Le code « $code » est déjà utilisé par un autre Value Stream.');
      return;
    }
    for (var i = 0; i < _steps.length; i++) {
      if (_steps[i].name.trim().length < 2) {
        _selectStep(i);
        _showError(
          'L’étape #${i + 1} doit avoir un nom d’au moins 2 caractères.',
        );
        return;
      }
    }

    final validCapIds = {
      for (final c in widget.catalog.enterpriseCapabilities) c.id,
    };
    final validBcIds = {for (final b in widget.catalog.boundedContexts) b.id};

    final sanitizedSteps = [
      for (final s in _steps)
        ValueStreamStepSpec(
          id: s.id,
          name: s.name.trim(),
          description: s.description.trim(),
          outcome: s.outcome.trim(),
          capabilityId:
              (s.capabilityId != null && validCapIds.contains(s.capabilityId))
                  ? s.capabilityId
                  : null,
          boundedContextId: (s.boundedContextId != null &&
                  validBcIds.contains(s.boundedContextId))
              ? s.boundedContextId
              : null,
        ),
    ];

    final result = ValueStreamSpec(
      id: widget.existing?.id ?? 'vs_${shortid.generate()}',
      code: code,
      name: rawName,
      description: _descCtrl.text.trim(),
      customerSegment: _segmentCtrl.text.trim(),
      ownerTeam: _ownerCtrl.text.trim(),
      steps: sanitizedSteps,
      linkedCapabilityIds: _linkedCapIds
          .where(validCapIds.contains)
          .toList(),
      linkedBoundedContextIds: _linkedBcIds
          .where(validBcIds.contains)
          .toList(),
      isActive: _isActive,
    );

    try {
      result.validate();
    } on FormatException catch (e) {
      _showError(e.message);
      return;
    }

    Navigator.of(context).pop(result);
  }

  void _showError(String message) {
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final linkedProcesses = widget.existing == null
        ? const <BusinessProcessSpec>[]
        : widget.catalog.businessProcesses
              .where((p) => p.valueStreamId == widget.existing!.id)
              .toList();

    final displayName = _nameCtrl.text.trim().isEmpty
        ? 'Nouveau Value Stream'
        : _nameCtrl.text.trim();

    return Scaffold(
      key: const ValueKey('vs-visual-editor-page'),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(context, theme, colors, displayName, linkedProcesses),
            const Divider(height: 1),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _buildCanvasArea(
                      context,
                      theme,
                      colors,
                      linkedProcesses,
                    ),
                  ),
                  const VerticalDivider(width: 1),
                  SizedBox(
                    width: 370,
                    child: _buildInspector(context, theme, colors),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(
    BuildContext context,
    ThemeData theme,
    ColorScheme colors,
    String displayName,
    List<BusinessProcessSpec> linkedProcesses,
  ) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 16, 10),
      color: colors.surfaceContainerLow,
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 10,
            children: [
              OutlinedButton.icon(
                key: const ValueKey('vs-visual-back-btn'),
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.arrow_back_rounded, size: 17),
                label: const Text('Retour'),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: colors.primary.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 4,
                  children: [
                    Icon(
                      Icons.view_timeline_outlined,
                      size: 15,
                      color: colors.primary,
                    ),
                    Text(
                      'VALUE STREAM',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.primary,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ],
                ),
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 340),
                child: Text(
                  displayName,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              _StatPill(
                label: '${_steps.length} étape(s)',
                color: colors.primary,
              ),
              _StatPill(
                label: '${_linkedCapIds.length} cap. · ${_linkedBcIds.length} BC',
                color: colors.secondary,
              ),
              if (linkedProcesses.isNotEmpty)
                _StatPill(
                  label: '${linkedProcesses.length} processus lié(s)',
                  color: colors.tertiary,
                ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _ZoomControlsBar(
                zoomScale: _zoomScale,
                onZoomOut: () => _stepZoom(-0.15),
                onZoomIn: () => _stepZoom(0.15),
                onReset: _resetZoom,
              ),
              if (!widget.readOnly)
                FilledButton.tonalIcon(
                  key: const ValueKey('vs-visual-add-step-btn'),
                  onPressed: () => _insertStepAt(_steps.length),
                  icon: const Icon(Icons.add_rounded, size: 17),
                  label: const Text('Ajouter une étape'),
                ),
              if (!widget.readOnly)
                FilledButton.icon(
                  key: const ValueKey('vs-visual-save-btn'),
                  onPressed: _save,
                  icon: const Icon(Icons.check_rounded, size: 17),
                  label: const Text('Enregistrer'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCanvasArea(
    BuildContext context,
    ThemeData theme,
    ColorScheme colors,
    List<BusinessProcessSpec> linkedProcesses,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Container(
            key: _canvasViewportKey,
            color: colors.surface,
            child: Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _DotGridPainter(
                      dotColor: colors.outlineVariant.withValues(alpha: 0.35),
                    ),
                  ),
                ),
                if (_steps.isEmpty)
                  Center(
                    child: Card(
                      elevation: 0,
                      color: colors.surfaceContainerLow,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(color: colors.outlineVariant),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          spacing: 10,
                          children: [
                            Icon(
                              Icons.view_timeline_outlined,
                              size: 38,
                              color: colors.primary,
                            ),
                            Text(
                              'Aucune étape dans ce Value Stream',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              'Modélisez la chaîne de valeur étape par étape et '
                              'reliez chaque étape à une Capability et un Bounded Context.',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                            if (!widget.readOnly)
                              FilledButton.icon(
                                onPressed: () => _insertStepAt(0),
                                icon: const Icon(Icons.add_rounded, size: 18),
                                label: const Text('Créer la première étape'),
                              ),
                          ],
                        ),
                      ),
                    ),
                  )
                else
                  InteractiveViewer(
                    key: const ValueKey('vs-visual-interactive-viewer'),
                    transformationController: _transformCtrl,
                    constrained: false,
                    minScale: 0.45,
                    maxScale: 1.85,
                    boundaryMargin: const EdgeInsets.all(140),
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Pôle Client / Bénéficiaire en entrée
                          _ValueStreamAnchorCard(
                            icon: Icons.person_pin_circle_outlined,
                            badge: 'BÉNÉFICIAIRE',
                            title: _segmentCtrl.text.trim().isEmpty
                                ? 'Segment client'
                                : _segmentCtrl.text.trim(),
                            subtitle: _ownerCtrl.text.trim().isEmpty
                                ? null
                                : 'Owner : ${_ownerCtrl.text.trim()}',
                            accent: colors.secondary,
                            selected: _inspectingStreamProps,
                            onTap: () =>
                                setState(() => _inspectingStreamProps = true),
                          ),
                          _StageArrowConnector(
                            accent: colors.primary,
                            canInsert: !widget.readOnly,
                            insertKey: const ValueKey('vs-visual-insert-at-0'),
                            onInsert: () => _insertStepAt(0),
                          ),
                          for (var i = 0; i < _steps.length; i++) ...[
                            _ValueStreamStageColumn(
                              index: i,
                              total: _steps.length,
                              step: _steps[i],
                              catalog: widget.catalog,
                              selected:
                                  !_inspectingStreamProps &&
                                  _selectedStepIndex == i,
                              readOnly: widget.readOnly,
                              onSelect: () => _selectStep(i),
                              onMoveLeft: i > 0 ? () => _moveStep(i, -1) : null,
                              onMoveRight: i < _steps.length - 1
                                  ? () => _moveStep(i, 1)
                                  : null,
                              onDelete: () => _deleteStep(i),
                            ),
                            _StageArrowConnector(
                              accent: colors.primary,
                              canInsert: !widget.readOnly,
                              insertKey: ValueKey('vs-visual-insert-after-$i'),
                              onInsert: () => _insertStepAt(i + 1),
                            ),
                          ],
                          if (!widget.readOnly)
                            Padding(
                              padding: const EdgeInsets.only(top: 24),
                              child: OutlinedButton.icon(
                                key: const ValueKey(
                                  'vs-visual-append-step-card-btn',
                                ),
                                onPressed: () => _insertStepAt(_steps.length),
                                icon: const Icon(Icons.add_rounded, size: 18),
                                label: const Text('Nouvelle étape'),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (linkedProcesses.isNotEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: colors.surfaceContainerLow,
              border: Border(top: BorderSide(color: colors.outlineVariant)),
            ),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Processus rattachés (${linkedProcesses.length}) :',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                for (final proc in linkedProcesses)
                  Chip(
                    visualDensity: VisualDensity.compact,
                    avatar: Icon(
                      Icons.schema_outlined,
                      size: 14,
                      color: colors.tertiary,
                    ),
                    label: Text(
                      '${proc.name} (${proc.steps.length} ét.)',
                      style: theme.textTheme.labelSmall,
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildInspector(
    BuildContext context,
    ThemeData theme,
    ColorScheme colors,
  ) {
    final hasSelectedStep =
        _selectedStepIndex != null &&
        _selectedStepIndex! >= 0 &&
        _selectedStepIndex! < _steps.length;

    return Container(
      color: colors.surfaceContainerLowest,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
            child: SegmentedButton<bool>(
              key: const ValueKey('vs-visual-inspector-toggle'),
              style: SegmentedButton.styleFrom(
                visualDensity: VisualDensity.compact,
              ),
              segments: [
                ButtonSegment<bool>(
                  value: false,
                  enabled: hasSelectedStep,
                  icon: const Icon(Icons.edit_note_rounded, size: 16),
                  label: Text(
                    hasSelectedStep
                        ? 'Étape #${_selectedStepIndex! + 1}'
                        : 'Étape',
                  ),
                ),
                const ButtonSegment<bool>(
                  value: true,
                  icon: Icon(Icons.tune_rounded, size: 16),
                  label: Text('Value Stream'),
                ),
              ],
              selected: {_inspectingStreamProps || !hasSelectedStep},
              onSelectionChanged: (sel) {
                setState(() => _inspectingStreamProps = sel.first);
              },
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(14),
              child: (_inspectingStreamProps || !hasSelectedStep)
                  ? _buildStreamPropertiesForm(theme, colors)
                  : _buildStepPropertiesForm(
                      theme,
                      colors,
                      _selectedStepIndex!,
                      _steps[_selectedStepIndex!],
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStepPropertiesForm(
    ThemeData theme,
    ColorScheme colors,
    int index,
    ValueStreamStepSpec step,
  ) {
    final caps = widget.catalog.enterpriseCapabilities;
    final bcs = widget.catalog.boundedContexts;
    final currentCapId = caps.any((c) => c.id == step.capabilityId)
        ? step.capabilityId
        : null;
    final currentBcId = bcs.any((b) => b.id == step.boundedContextId)
        ? step.boundedContextId
        : null;

    return Column(
      key: ValueKey('vs-step-form-${step.id}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Row(
          children: [
            IconButton(
              key: const ValueKey('vs-visual-prev-step-btn'),
              tooltip: 'Étape précédente',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.chevron_left_rounded, size: 20),
              onPressed: index > 0 ? () => _selectStep(index - 1) : null,
            ),
            Text(
              'Étape #${index + 1} / ${_steps.length}',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            IconButton(
              key: const ValueKey('vs-visual-next-step-btn'),
              tooltip: 'Étape suivante',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.chevron_right_rounded, size: 20),
              onPressed: index < _steps.length - 1
                  ? () => _selectStep(index + 1)
                  : null,
            ),
            const Spacer(),
            if (!widget.readOnly) ...[
              IconButton(
                tooltip: 'Dupliquer l’étape',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.copy_outlined, size: 16),
                onPressed: () => _duplicateStep(index),
              ),
              IconButton(
                tooltip: 'Supprimer l’étape',
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  Icons.delete_outline,
                  size: 17,
                  color: colors.error,
                ),
                onPressed: () => _deleteStep(index),
              ),
            ],
          ],
        ),
        TextFormField(
          key: const ValueKey('vs-visual-step-name-field'),
          controller: _stepNameCtrl,
          enabled: !widget.readOnly,
          decoration: const InputDecoration(
            labelText: 'Nom de l’étape *',
            isDense: true,
            border: OutlineInputBorder(),
          ),
          onChanged: (v) => _updateSelectedStep((s) => s.copyWith(name: v)),
        ),
        TextFormField(
          key: const ValueKey('vs-visual-step-outcome-field'),
          controller: _stepOutcomeCtrl,
          enabled: !widget.readOnly,
          minLines: 2,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Valeur délivrée (Outcome)',
            hintText: 'Ex. Dossier validé & prêt pour provisionnement',
            isDense: true,
            border: OutlineInputBorder(),
          ),
          onChanged: (v) => _updateSelectedStep((s) => s.copyWith(outcome: v)),
        ),
        TextFormField(
          key: const ValueKey('vs-visual-step-desc-field'),
          controller: _stepDescCtrl,
          enabled: !widget.readOnly,
          minLines: 2,
          maxLines: 4,
          decoration: const InputDecoration(
            labelText: 'Description des activités',
            isDense: true,
            border: OutlineInputBorder(),
          ),
          onChanged: (v) =>
              _updateSelectedStep((s) => s.copyWith(description: v)),
        ),
        DropdownButtonFormField<String?>(
          key: ValueKey('vs-visual-step-cap-${step.id}'),
          isExpanded: true,
          initialValue: currentCapId,
          decoration: const InputDecoration(
            labelText: 'Business Capability mobilisée',
            isDense: true,
            border: OutlineInputBorder(),
          ),
          items: [
            const DropdownMenuItem<String?>(
              value: null,
              child: Text('Aucune'),
            ),
            for (final c in caps)
              DropdownMenuItem<String?>(
                value: c.id,
                child: Text(
                  '${c.name} (${c.strategicType.label})',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: widget.readOnly
              ? null
              : (v) => _updateSelectedStep(
                  (s) => v == null
                      ? s.copyWith(clearCapabilityId: true)
                      : s.copyWith(capabilityId: v),
                ),
        ),
        DropdownButtonFormField<String?>(
          key: ValueKey('vs-visual-step-bc-${step.id}'),
          isExpanded: true,
          initialValue: currentBcId,
          decoration: const InputDecoration(
            labelText: 'Bounded Context mobilisé',
            isDense: true,
            border: OutlineInputBorder(),
          ),
          items: [
            const DropdownMenuItem<String?>(
              value: null,
              child: Text('Aucun'),
            ),
            for (final bc in bcs)
              DropdownMenuItem<String?>(
                value: bc.id,
                child: Text(
                  '${bc.name} (${bc.strategicType.label})',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: widget.readOnly
              ? null
              : (v) => _updateSelectedStep(
                  (s) => v == null
                      ? s.copyWith(clearBoundedContextId: true)
                      : s.copyWith(boundedContextId: v),
                ),
        ),
        if (!widget.readOnly) ...[
          Row(
            spacing: 8,
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  key: const ValueKey('vs-visual-move-left-btn'),
                  onPressed: index > 0 ? () => _moveStep(index, -1) : null,
                  icon: const Icon(Icons.arrow_back_rounded, size: 15),
                  label: const Text('Déplacer ◀'),
                ),
              ),
              Expanded(
                child: OutlinedButton.icon(
                  key: const ValueKey('vs-visual-move-right-btn'),
                  onPressed: index < _steps.length - 1
                      ? () => _moveStep(index, 1)
                      : null,
                  icon: const Icon(Icons.arrow_forward_rounded, size: 15),
                  label: const Text('Déplacer ▶'),
                ),
              ),
            ],
          ),
          OutlinedButton.icon(
            onPressed: () => _insertStepAt(index + 1),
            icon: const Icon(Icons.add_rounded, size: 16),
            label: const Text('Insérer une étape après'),
          ),
        ],
      ],
    );
  }

  Widget _buildStreamPropertiesForm(ThemeData theme, ColorScheme colors) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Text(
            'Propriétés du Value Stream',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          TextFormField(
            key: const ValueKey('vs-visual-name-field'),
            controller: _nameCtrl,
            enabled: !widget.readOnly,
            decoration: const InputDecoration(
              labelText: 'Nom *',
              isDense: true,
              border: OutlineInputBorder(),
            ),
            onChanged: (_) => setState(() {}),
            validator: (v) => (v == null || v.trim().length < 2)
                ? 'Au moins 2 caractères.'
                : null,
          ),
          TextFormField(
            key: const ValueKey('vs-visual-code-field'),
            controller: _codeCtrl,
            enabled: !widget.readOnly,
            decoration: const InputDecoration(
              labelText: 'Code kebab-case (auto si vide)',
              isDense: true,
              border: OutlineInputBorder(),
            ),
            validator: (v) {
              final s = v?.trim() ?? '';
              if (s.isNotEmpty && !_visualCodeRegex.hasMatch(s)) {
                return 'Format kebab-case requis.';
              }
              return null;
            },
          ),
          TextFormField(
            key: const ValueKey('vs-visual-segment-field'),
            controller: _segmentCtrl,
            enabled: !widget.readOnly,
            decoration: const InputDecoration(
              labelText: 'Segment client / Bénéficiaire',
              isDense: true,
              border: OutlineInputBorder(),
            ),
            onChanged: (_) => setState(() {}),
          ),
          TextFormField(
            key: const ValueKey('vs-visual-owner-field'),
            controller: _ownerCtrl,
            enabled: !widget.readOnly,
            decoration: const InputDecoration(
              labelText: 'Équipe owner',
              isDense: true,
              border: OutlineInputBorder(),
            ),
            onChanged: (_) => setState(() {}),
          ),
          TextFormField(
            key: const ValueKey('vs-visual-desc-field'),
            controller: _descCtrl,
            enabled: !widget.readOnly,
            minLines: 2,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: 'Description',
              isDense: true,
              border: OutlineInputBorder(),
            ),
          ),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: const Text('Value Stream actif'),
            value: _isActive,
            onChanged: widget.readOnly
                ? null
                : (v) => setState(() => _isActive = v),
          ),
          if (widget.catalog.enterpriseCapabilities.isNotEmpty ||
              widget.catalog.boundedContexts.isNotEmpty)
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Alignement transverse',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (!widget.readOnly)
                  TextButton.icon(
                    onPressed: _syncLinksFromSteps,
                    icon: const Icon(Icons.sync_rounded, size: 15),
                    label: const Text('Sync étapes'),
                  ),
              ],
            ),
          if (widget.catalog.enterpriseCapabilities.isNotEmpty) ...[
            Text(
              'Capabilities associées (${_linkedCapIds.length})',
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final cap in widget.catalog.enterpriseCapabilities)
                  FilterChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(cap.name),
                    selected: _linkedCapIds.contains(cap.id),
                    onSelected: widget.readOnly
                        ? null
                        : (sel) => setState(() {
                            if (sel) {
                              _linkedCapIds.add(cap.id);
                            } else {
                              _linkedCapIds.remove(cap.id);
                            }
                          }),
                  ),
              ],
            ),
          ],
          if (widget.catalog.boundedContexts.isNotEmpty) ...[
            Text(
              'Bounded Contexts traversés (${_linkedBcIds.length})',
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final bc in widget.catalog.boundedContexts)
                  FilterChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(bc.name),
                    selected: _linkedBcIds.contains(bc.id),
                    onSelected: widget.readOnly
                        ? null
                        : (sel) => setState(() {
                            if (sel) {
                              _linkedBcIds.add(bc.id);
                            } else {
                              _linkedBcIds.remove(bc.id);
                            }
                          }),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ValueStreamAnchorCard extends StatelessWidget {
  const _ValueStreamAnchorCard({
    required this.icon,
    required this.badge,
    required this.title,
    required this.accent,
    required this.selected,
    required this.onTap,
    this.subtitle,
  });

  final IconData icon;
  final String badge;
  final String title;
  final String? subtitle;
  final Color accent;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Material(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            width: 176,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: selected ? accent : colors.outlineVariant,
                width: selected ? 2 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [
                Row(
                  spacing: 6,
                  children: [
                    Icon(icon, size: 15, color: accent),
                    Text(
                      badge,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: accent,
                        fontWeight: FontWeight.w800,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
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

class _ValueStreamStageColumn extends StatelessWidget {
  const _ValueStreamStageColumn({
    required this.index,
    required this.total,
    required this.step,
    required this.catalog,
    required this.selected,
    required this.readOnly,
    required this.onSelect,
    required this.onMoveLeft,
    required this.onMoveRight,
    required this.onDelete,
  });

  final int index;
  final int total;
  final ValueStreamStepSpec step;
  final DomainCatalog catalog;
  final bool selected;
  final bool readOnly;
  final VoidCallback onSelect;
  final VoidCallback? onMoveLeft;
  final VoidCallback? onMoveRight;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final cap = step.capabilityId != null
        ? catalog.enterpriseCapabilities
              .where((c) => c.id == step.capabilityId)
              .firstOrNull
        : null;
    final bc = catalog.boundedContextById(step.boundedContextId);

    return SizedBox(
      width: 236,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Carte d'étape principale
          Material(
            color: selected
                ? colors.primaryContainer.withValues(alpha: 0.28)
                : colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              key: ValueKey('vs-visual-step-node-$index'),
              onTap: onSelect,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: selected ? colors.primary : colors.outlineVariant,
                    width: selected ? 2 : 1,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 8,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: colors.primary.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '#${index + 1}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.primary,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const Spacer(),
                        if (!readOnly) ...[
                          _MiniIconAction(
                            icon: Icons.chevron_left_rounded,
                            tooltip: 'Déplacer à gauche',
                            onTap: onMoveLeft,
                          ),
                          _MiniIconAction(
                            icon: Icons.chevron_right_rounded,
                            tooltip: 'Déplacer à droite',
                            onTap: onMoveRight,
                          ),
                          _MiniIconAction(
                            icon: Icons.close_rounded,
                            tooltip: 'Supprimer',
                            color: colors.error,
                            onTap: onDelete,
                          ),
                        ],
                      ],
                    ),
                    Text(
                      step.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (step.description.isNotEmpty)
                      Text(
                        step.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: step.outcome.isNotEmpty
                            ? Colors.teal.withValues(alpha: 0.12)
                            : colors.surfaceContainerHighest.withValues(
                                alpha: 0.45,
                              ),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: step.outcome.isNotEmpty
                              ? Colors.teal.withValues(alpha: 0.35)
                              : colors.outlineVariant.withValues(alpha: 0.6),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 6,
                        children: [
                          Icon(
                            Icons.trending_up_rounded,
                            size: 14,
                            color: step.outcome.isNotEmpty
                                ? Colors.teal.shade400
                                : colors.onSurfaceVariant,
                          ),
                          Expanded(
                            child: Text(
                              step.outcome.isNotEmpty
                                  ? step.outcome
                                  : 'Outcome à définir',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: step.outcome.isNotEmpty
                                    ? colors.onSurface
                                    : colors.onSurfaceVariant,
                                fontStyle: step.outcome.isEmpty
                                    ? FontStyle.italic
                                    : FontStyle.normal,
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
          ),
          // Connecteur vertical vers les rails d'architecture
          Center(
            child: Container(
              width: 1.5,
              height: 16,
              color: colors.outlineVariant,
            ),
          ),
          // Carte Capability mobilisée
          _AlignmentSlotCard(
            icon: Icons.grid_view_rounded,
            kindLabel: 'Capability',
            title: cap?.name ?? 'Aucune capability liée',
            accent: cap != null
                ? strategicTypeColor(cap.strategicType, colors)
                : colors.outlineVariant,
            isLinked: cap != null,
            badgeText: cap?.strategicType.label,
            onTap: onSelect,
          ),
          Center(
            child: Container(
              width: 1.5,
              height: 10,
              color: colors.outlineVariant,
            ),
          ),
          // Carte Bounded Context mobilisé
          _AlignmentSlotCard(
            icon: Icons.account_tree_outlined,
            kindLabel: 'Bounded Context',
            title: bc?.name ?? 'Aucun Bounded Context lié',
            subtitle: bc != null && bc.ownerTeam.isNotEmpty
                ? bc.ownerTeam
                : null,
            accent: bc != null
                ? strategicTypeColor(bc.strategicType, colors)
                : colors.outlineVariant,
            isLinked: bc != null,
            badgeText: bc?.strategicType.label,
            onTap: onSelect,
          ),
        ],
      ),
    );
  }
}

class _AlignmentSlotCard extends StatelessWidget {
  const _AlignmentSlotCard({
    required this.icon,
    required this.kindLabel,
    required this.title,
    required this.accent,
    required this.isLinked,
    required this.onTap,
    this.subtitle,
    this.badgeText,
  });

  final IconData icon;
  final String kindLabel;
  final String title;
  final String? subtitle;
  final Color accent;
  final bool isLinked;
  final String? badgeText;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Material(
      color: isLinked
          ? accent.withValues(alpha: 0.08)
          : colors.surfaceContainerLow.withValues(alpha: 0.6),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isLinked
                  ? accent.withValues(alpha: 0.55)
                  : colors.outlineVariant.withValues(alpha: 0.6),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 3,
            children: [
              Row(
                spacing: 5,
                children: [
                  Icon(
                    icon,
                    size: 13,
                    color: isLinked ? accent : colors.onSurfaceVariant,
                  ),
                  Expanded(
                    child: Text(
                      kindLabel,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 10,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                  if (badgeText != null)
                    Text(
                      badgeText!,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 10,
                        color: accent,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                ],
              ),
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: isLinked ? FontWeight.w600 : FontWeight.w400,
                  color: isLinked ? colors.onSurface : colors.onSurfaceVariant,
                  fontStyle: isLinked ? FontStyle.normal : FontStyle.italic,
                ),
              ),
              if (subtitle != null)
                Text(
                  subtitle!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 10,
                    color: colors.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// 2. ÉDITEUR VISUEL DE PROCESSUS MÉTIER
// ============================================================================

enum _ProcessCanvasLayout {
  sequential('Flux séquentiel', Icons.linear_scale_rounded),
  swimlaneByBc('Couloirs · BC', Icons.view_stream_outlined),
  swimlaneByActor('Couloirs · Acteur', Icons.groups_outlined);

  const _ProcessCanvasLayout(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// Page plein écran dédiée à l'édition visuelle d'un [BusinessProcessSpec] :
/// flux séquentiel Déclencheur → Activités → Résultat, vue en couloirs
/// (Swimlanes) par Bounded Context ou par Acteur, liaison Applicatifs / Use
/// Cases et inspecteur de propriétés.
class BusinessProcessVisualEditorPage extends StatefulWidget {
  /// Crée l'éditeur visuel de processus métier.
  const BusinessProcessVisualEditorPage({
    required this.catalog,
    this.existing,
    this.readOnly = false,
    super.key,
  });

  /// Catalogue courant.
  final DomainCatalog catalog;

  /// Processus métier existant, ou `null` pour une création.
  final BusinessProcessSpec? existing;

  /// Mode lecture seule.
  final bool readOnly;

  @override
  State<BusinessProcessVisualEditorPage> createState() =>
      _BusinessProcessVisualEditorPageState();
}

class _BusinessProcessVisualEditorPageState
    extends State<BusinessProcessVisualEditorPage> {
  static const double _laneHeaderWidth = 192.0;
  static const double _laneHeight = 232.0;
  static const double _swimStepWidth = 236.0;
  static const double _swimStepHeight = 196.0;
  static const double _swimColGap = 62.0;

  final _formKey = GlobalKey<FormState>();
  final TransformationController _transformCtrl = TransformationController();
  final GlobalKey _canvasViewportKey = GlobalKey();

  late final TextEditingController _nameCtrl;
  late final TextEditingController _codeCtrl;
  late final TextEditingController _ownerCtrl;
  late final TextEditingController _triggerCtrl;
  late final TextEditingController _outcomeCtrl;
  late final TextEditingController _descCtrl;

  late final TextEditingController _stepNameCtrl;
  late final TextEditingController _stepActorCtrl;
  late final TextEditingController _stepUseCaseCtrl;
  late final TextEditingController _stepEventCtrl;
  late final TextEditingController _stepDescCtrl;

  late List<BusinessProcessStepSpec> _steps;
  String? _valueStreamId;
  late Set<String> _linkedBcIds;
  late bool _isActive;
  int? _selectedStepIndex;
  bool _inspectingProcessProps = false;
  _ProcessCanvasLayout _layout = _ProcessCanvasLayout.sequential;
  double _zoomScale = 1.0;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    _nameCtrl = TextEditingController(text: ex?.name ?? '');
    _codeCtrl = TextEditingController(text: ex?.code ?? '');
    _ownerCtrl = TextEditingController(text: ex?.ownerTeam ?? '');
    _triggerCtrl = TextEditingController(text: ex?.trigger ?? '');
    _outcomeCtrl = TextEditingController(text: ex?.outcome ?? '');
    _descCtrl = TextEditingController(text: ex?.description ?? '');

    _steps = List<BusinessProcessStepSpec>.from(ex?.steps ?? const []);
    _valueStreamId = ex?.valueStreamId;
    _linkedBcIds = <String>{...?ex?.linkedBoundedContextIds};
    _isActive = ex?.isActive ?? true;

    _selectedStepIndex = _steps.isNotEmpty ? 0 : null;
    _inspectingProcessProps = _steps.isEmpty;

    final first = _selectedStepIndex != null ? _steps[0] : null;
    _stepNameCtrl = TextEditingController(text: first?.name ?? '');
    _stepActorCtrl = TextEditingController(text: first?.actorOrRole ?? '');
    _stepUseCaseCtrl = TextEditingController(text: first?.useCaseRef ?? '');
    _stepEventCtrl = TextEditingController(text: first?.eventOrOutput ?? '');
    _stepDescCtrl = TextEditingController(text: first?.description ?? '');

    _transformCtrl.addListener(_onTransformChanged);
  }

  @override
  void dispose() {
    _transformCtrl.removeListener(_onTransformChanged);
    _transformCtrl.dispose();
    _nameCtrl.dispose();
    _codeCtrl.dispose();
    _ownerCtrl.dispose();
    _triggerCtrl.dispose();
    _outcomeCtrl.dispose();
    _descCtrl.dispose();
    _stepNameCtrl.dispose();
    _stepActorCtrl.dispose();
    _stepUseCaseCtrl.dispose();
    _stepEventCtrl.dispose();
    _stepDescCtrl.dispose();
    super.dispose();
  }

  void _onTransformChanged() {
    final next = _transformCtrl.value.getMaxScaleOnAxis();
    if ((next - _zoomScale).abs() >= 0.01) {
      setState(() => _zoomScale = next);
    }
  }

  void _selectStep(int? index) {
    setState(() {
      if (index == null || index < 0 || index >= _steps.length) {
        _selectedStepIndex = null;
        _inspectingProcessProps = true;
        _stepNameCtrl.text = '';
        _stepActorCtrl.text = '';
        _stepUseCaseCtrl.text = '';
        _stepEventCtrl.text = '';
        _stepDescCtrl.text = '';
      } else {
        _selectedStepIndex = index;
        _inspectingProcessProps = false;
        final step = _steps[index];
        _stepNameCtrl.text = step.name;
        _stepActorCtrl.text = step.actorOrRole;
        _stepUseCaseCtrl.text = step.useCaseRef;
        _stepEventCtrl.text = step.eventOrOutput;
        _stepDescCtrl.text = step.description;
      }
    });
  }

  void _updateSelectedStep(
    BusinessProcessStepSpec Function(BusinessProcessStepSpec current) updater,
  ) {
    final idx = _selectedStepIndex;
    if (idx == null || idx < 0 || idx >= _steps.length) return;
    setState(() {
      final updated = updater(_steps[idx]);
      _steps[idx] = updated;
      if (updated.boundedContextId != null) {
        _linkedBcIds.add(updated.boundedContextId!);
      }
    });
  }

  void _insertStepAt(int index) {
    if (widget.readOnly) return;
    final clamped = index.clamp(0, _steps.length);
    final nextNumber = _steps.length + 1;
    final newStep = BusinessProcessStepSpec(
      id: 'pstep_${shortid.generate()}',
      name: 'Activité $nextNumber',
    );
    setState(() {
      _steps.insert(clamped, newStep);
    });
    _selectStep(clamped);
  }

  void _moveStep(int fromIndex, int delta) {
    if (widget.readOnly) return;
    final toIndex = fromIndex + delta;
    if (toIndex < 0 || toIndex >= _steps.length) return;
    setState(() {
      final item = _steps.removeAt(fromIndex);
      _steps.insert(toIndex, item);
      if (_selectedStepIndex == fromIndex) {
        _selectedStepIndex = toIndex;
      } else if (_selectedStepIndex == toIndex) {
        _selectedStepIndex = fromIndex;
      }
    });
  }

  void _duplicateStep(int index) {
    if (widget.readOnly || index < 0 || index >= _steps.length) return;
    final src = _steps[index];
    final copy = src.copyWith(
      id: 'pstep_${shortid.generate()}',
      name: '${src.name} (copie)',
    );
    setState(() {
      _steps.insert(index + 1, copy);
    });
    _selectStep(index + 1);
  }

  void _deleteStep(int index) {
    if (widget.readOnly || index < 0 || index >= _steps.length) return;
    setState(() {
      _steps.removeAt(index);
    });
    if (_steps.isEmpty) {
      _selectStep(null);
    } else {
      final nextIdx = index >= _steps.length ? _steps.length - 1 : index;
      _selectStep(nextIdx);
    }
  }

  void _syncBcsFromSteps() {
    setState(() {
      for (final step in _steps) {
        if (step.boundedContextId != null &&
            widget.catalog.boundedContextById(step.boundedContextId) != null) {
          _linkedBcIds.add(step.boundedContextId!);
        }
      }
    });
  }

  void _stepZoom(double delta) {
    final current = _transformCtrl.value.getMaxScaleOnAxis();
    final next = (current + delta).clamp(0.45, 1.85);
    if ((next - current).abs() < 0.005) return;
    final box =
        _canvasViewportKey.currentContext?.findRenderObject() as RenderBox?;
    final focalViewport = box != null
        ? Offset(box.size.width / 2, box.size.height / 2)
        : Offset.zero;
    final focalScene = _transformCtrl.toScene(focalViewport);
    _transformCtrl.value = Matrix4.diagonal3Values(next, next, 1.0)
      ..setTranslationRaw(
        focalViewport.dx - focalScene.dx * next,
        focalViewport.dy - focalScene.dy * next,
        0.0,
      );
  }

  void _resetZoom() {
    _transformCtrl.value = Matrix4.identity();
  }

  void _save() {
    if (widget.readOnly) return;
    final rawName = _nameCtrl.text.trim();
    if (rawName.length < 2) {
      setState(() => _inspectingProcessProps = true);
      _formKey.currentState?.validate();
      _showError('Le nom du processus doit contenir au moins 2 caractères.');
      return;
    }
    final rawCode = _codeCtrl.text.trim();
    final code = rawCode.isNotEmpty ? rawCode : _visualSlugify(rawName);
    if (code.length < 2 || code.length > 64 || !_visualCodeRegex.hasMatch(code)) {
      setState(() => _inspectingProcessProps = true);
      _showError('Le code doit respecter le format kebab-case (2 à 64 car.).');
      return;
    }
    final duplicateCode = widget.catalog.businessProcesses.any(
      (p) =>
          p.id != widget.existing?.id &&
          p.code.toLowerCase() == code.toLowerCase(),
    );
    if (duplicateCode) {
      setState(() => _inspectingProcessProps = true);
      _showError(
        'Le code « $code » est déjà utilisé par un autre processus métier.',
      );
      return;
    }
    for (var i = 0; i < _steps.length; i++) {
      if (_steps[i].name.trim().length < 2) {
        _selectStep(i);
        _showError(
          'L’étape #${i + 1} doit avoir un nom d’au moins 2 caractères.',
        );
        return;
      }
    }

    final validBcIds = {for (final b in widget.catalog.boundedContexts) b.id};
    final validSvcIds = {for (final s in widget.catalog.microservices) s.id};
    final validVsIds = {for (final v in widget.catalog.valueStreams) v.id};

    final sanitizedSteps = [
      for (final s in _steps)
        BusinessProcessStepSpec(
          id: s.id,
          name: s.name.trim(),
          actorOrRole: s.actorOrRole.trim(),
          description: s.description.trim(),
          boundedContextId: (s.boundedContextId != null &&
                  validBcIds.contains(s.boundedContextId))
              ? s.boundedContextId
              : null,
          serviceId: (s.serviceId != null && validSvcIds.contains(s.serviceId))
              ? s.serviceId
              : null,
          useCaseRef: s.useCaseRef.trim(),
          eventOrOutput: s.eventOrOutput.trim(),
        ),
    ];

    final result = BusinessProcessSpec(
      id: widget.existing?.id ?? 'proc_${shortid.generate()}',
      code: code,
      name: rawName,
      description: _descCtrl.text.trim(),
      valueStreamId:
          (_valueStreamId != null && validVsIds.contains(_valueStreamId))
              ? _valueStreamId
              : null,
      ownerTeam: _ownerCtrl.text.trim(),
      trigger: _triggerCtrl.text.trim(),
      outcome: _outcomeCtrl.text.trim(),
      steps: sanitizedSteps,
      linkedBoundedContextIds: _linkedBcIds.where(validBcIds.contains).toList(),
      isActive: _isActive,
    );

    try {
      result.validate();
    } on FormatException catch (e) {
      _showError(e.message);
      return;
    }

    Navigator.of(context).pop(result);
  }

  void _showError(String message) {
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final displayName = _nameCtrl.text.trim().isEmpty
        ? 'Nouveau processus métier'
        : _nameCtrl.text.trim();
    final parentVs = widget.catalog.valueStreams
        .where((v) => v.id == _valueStreamId)
        .firstOrNull;

    return Scaffold(
      key: const ValueKey('proc-visual-editor-page'),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(context, theme, colors, displayName, parentVs),
            const Divider(height: 1),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _buildCanvasArea(context, theme, colors),
                  ),
                  const VerticalDivider(width: 1),
                  SizedBox(
                    width: 370,
                    child: _buildInspector(context, theme, colors),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(
    BuildContext context,
    ThemeData theme,
    ColorScheme colors,
    String displayName,
    ValueStreamSpec? parentVs,
  ) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 16, 10),
      color: colors.surfaceContainerLow,
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 10,
            children: [
              OutlinedButton.icon(
                key: const ValueKey('proc-visual-back-btn'),
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.arrow_back_rounded, size: 17),
                label: const Text('Retour'),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: colors.tertiary.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 4,
                  children: [
                    Icon(
                      Icons.schema_outlined,
                      size: 15,
                      color: colors.tertiary,
                    ),
                    Text(
                      'PROCESSUS MÉTIER',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.tertiary,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ],
                ),
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 300),
                child: Text(
                  displayName,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              _StatPill(
                label: '${_steps.length} étape(s)',
                color: colors.tertiary,
              ),
              if (parentVs != null)
                _StatPill(
                  label: 'VS : ${parentVs.name}',
                  color: colors.primary,
                ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SegmentedButton<_ProcessCanvasLayout>(
                key: const ValueKey('proc-visual-layout-toggle'),
                style: SegmentedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                segments: [
                  for (final mode in _ProcessCanvasLayout.values)
                    ButtonSegment<_ProcessCanvasLayout>(
                      value: mode,
                      icon: Icon(mode.icon, size: 15),
                      label: Text(mode.label),
                    ),
                ],
                selected: {_layout},
                onSelectionChanged: (sel) {
                  setState(() => _layout = sel.first);
                  _resetZoom();
                },
              ),
              _ZoomControlsBar(
                zoomScale: _zoomScale,
                onZoomOut: () => _stepZoom(-0.15),
                onZoomIn: () => _stepZoom(0.15),
                onReset: _resetZoom,
              ),
              if (!widget.readOnly)
                FilledButton.tonalIcon(
                  key: const ValueKey('proc-visual-add-step-btn'),
                  onPressed: () => _insertStepAt(_steps.length),
                  icon: const Icon(Icons.add_rounded, size: 17),
                  label: const Text('Ajouter une étape'),
                ),
              if (!widget.readOnly)
                FilledButton.icon(
                  key: const ValueKey('proc-visual-save-btn'),
                  onPressed: _save,
                  icon: const Icon(Icons.check_rounded, size: 17),
                  label: const Text('Enregistrer'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCanvasArea(
    BuildContext context,
    ThemeData theme,
    ColorScheme colors,
  ) {
    return Container(
      key: _canvasViewportKey,
      color: colors.surface,
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _DotGridPainter(
                dotColor: colors.outlineVariant.withValues(alpha: 0.35),
              ),
            ),
          ),
          if (_steps.isEmpty)
            Center(
              child: Card(
                elevation: 0,
                color: colors.surfaceContainerLow,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: colors.outlineVariant),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 10,
                    children: [
                      Icon(
                        Icons.schema_outlined,
                        size: 38,
                        color: colors.tertiary,
                      ),
                      Text(
                        'Aucune étape dans ce processus métier',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'Enchaînez les activités métier et assignez à chaque étape '
                        'son acteur, son Bounded Context, son applicatif et l’événement produit.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      if (!widget.readOnly)
                        FilledButton.icon(
                          onPressed: () => _insertStepAt(0),
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: const Text('Créer la première étape'),
                        ),
                    ],
                  ),
                ),
              ),
            )
          else
            InteractiveViewer(
              key: const ValueKey('proc-visual-interactive-viewer'),
              transformationController: _transformCtrl,
              constrained: false,
              minScale: 0.45,
              maxScale: 1.85,
              boundaryMargin: const EdgeInsets.all(140),
              child: _layout == _ProcessCanvasLayout.sequential
                  ? _buildSequentialCanvas(context, theme, colors)
                  : _buildSwimlaneCanvas(context, theme, colors),
            ),
        ],
      ),
    );
  }

  Widget _buildSequentialCanvas(
    BuildContext context,
    ThemeData theme,
    ColorScheme colors,
  ) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Nœud de départ : Déclencheur
          _ProcessTerminalNode(
            icon: Icons.bolt_rounded,
            badge: 'DÉCLENCHEUR',
            title: _triggerCtrl.text.trim().isEmpty
                ? 'Déclencheur à définir'
                : _triggerCtrl.text.trim(),
            accent: Colors.teal.shade500,
            selected: _inspectingProcessProps,
            onTap: () => setState(() => _inspectingProcessProps = true),
          ),
          _StageArrowConnector(
            accent: colors.tertiary,
            canInsert: !widget.readOnly,
            topPadding: 0,
            insertKey: const ValueKey('proc-visual-insert-at-0'),
            onInsert: () => _insertStepAt(0),
          ),
          for (var i = 0; i < _steps.length; i++) ...[
            _ProcessStepCard(
              key: ValueKey('proc-visual-step-node-$i'),
              index: i,
              step: _steps[i],
              catalog: widget.catalog,
              selected: !_inspectingProcessProps && _selectedStepIndex == i,
              readOnly: widget.readOnly,
              onSelect: () => _selectStep(i),
              onMoveLeft: i > 0 ? () => _moveStep(i, -1) : null,
              onMoveRight: i < _steps.length - 1
                  ? () => _moveStep(i, 1)
                  : null,
              onDelete: () => _deleteStep(i),
            ),
            _StageArrowConnector(
              accent: colors.tertiary,
              canInsert: !widget.readOnly,
              topPadding: 0,
              insertKey: ValueKey('proc-visual-insert-after-$i'),
              onInsert: () => _insertStepAt(i + 1),
            ),
          ],
          // Nœud de fin : Résultat attendu
          _ProcessTerminalNode(
            icon: Icons.flag_rounded,
            badge: 'RÉSULTAT',
            title: _outcomeCtrl.text.trim().isEmpty
                ? 'Résultat à définir'
                : _outcomeCtrl.text.trim(),
            accent: colors.primary,
            selected: _inspectingProcessProps,
            onTap: () => setState(() => _inspectingProcessProps = true),
          ),
        ],
      ),
    );
  }

  Widget _buildSwimlaneCanvas(
    BuildContext context,
    ThemeData theme,
    ColorScheme colors,
  ) {
    final byBc = _layout == _ProcessCanvasLayout.swimlaneByBc;
    final lanes = <({String key, String label, String? subtitle, Color color})>[];
    final laneIndexByKey = <String, int>{};

    String laneKeyFor(BusinessProcessStepSpec step) {
      if (byBc) {
        final bc = widget.catalog.boundedContextById(step.boundedContextId);
        return bc != null ? 'bc:${bc.id}' : 'bc:__unassigned';
      } else {
        final actor = step.actorOrRole.trim();
        return actor.isNotEmpty
            ? 'actor:${actor.toLowerCase()}'
            : 'actor:__unassigned';
      }
    }

    for (final step in _steps) {
      final k = laneKeyFor(step);
      if (laneIndexByKey.containsKey(k)) continue;
      laneIndexByKey[k] = lanes.length;
      if (byBc) {
        final bc = widget.catalog.boundedContextById(step.boundedContextId);
        lanes.add((
          key: k,
          label: bc?.name ?? 'Transverse / Non assigné',
          subtitle: bc != null
              ? (bc.ownerTeam.isNotEmpty ? bc.ownerTeam : bc.strategicType.label)
              : null,
          color: bc != null
              ? strategicTypeColor(bc.strategicType, colors)
              : colors.outline,
        ));
      } else {
        final actor = step.actorOrRole.trim();
        lanes.add((
          key: k,
          label: actor.isNotEmpty ? actor : 'Acteur non assigné',
          subtitle: null,
          color: actor.isNotEmpty ? SpecForgeGlass.tone(Colors.amber.shade700, colors) : colors.outline,
        ));
      }
    }

    final totalWidth =
        _laneHeaderWidth +
        28.0 +
        _steps.length * (_swimStepWidth + _swimColGap) +
        40.0;
    final totalHeight = math.max(320.0, lanes.length * _laneHeight);

    final stepRects = <Rect>[];
    final stepLaneIndices = <int>[];
    for (var i = 0; i < _steps.length; i++) {
      final laneIdx = laneIndexByKey[laneKeyFor(_steps[i])]!;
      final left = _laneHeaderWidth + 24.0 + i * (_swimStepWidth + _swimColGap);
      final top = laneIdx * _laneHeight + (_laneHeight - _swimStepHeight) / 2;
      stepRects.add(Rect.fromLTWH(left, top, _swimStepWidth, _swimStepHeight));
      stepLaneIndices.add(laneIdx);
    }

    return Padding(
      padding: const EdgeInsets.all(24),
      child: SizedBox(
        key: const ValueKey('proc-visual-swimlane-board'),
        width: totalWidth,
        height: totalHeight,
        child: Container(
          decoration: BoxDecoration(
            border: Border.all(color: colors.outlineVariant),
            borderRadius: BorderRadius.circular(12),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              // Couloirs de fond + en-têtes
              for (var l = 0; l < lanes.length; l++)
                Positioned(
                  left: 0,
                  top: l * _laneHeight,
                  right: 0,
                  height: _laneHeight,
                  child: Container(
                    decoration: BoxDecoration(
                      color: l.isEven
                          ? colors.surfaceContainerLow.withValues(alpha: 0.45)
                          : colors.surface,
                      border: Border(
                        bottom: l < lanes.length - 1
                            ? BorderSide(color: colors.outlineVariant)
                            : BorderSide.none,
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: _laneHeaderWidth,
                          height: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: lanes[l].color.withValues(alpha: 0.10),
                            border: Border(
                              right: BorderSide(color: colors.outlineVariant),
                              left: BorderSide(color: lanes[l].color, width: 4),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            spacing: 4,
                            children: [
                              Icon(
                                byBc
                                    ? Icons.account_tree_outlined
                                    : Icons.person_outline_rounded,
                                size: 16,
                                color: lanes[l].color,
                              ),
                              Text(
                                lanes[l].label,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (lanes[l].subtitle != null)
                                Text(
                                  lanes[l].subtitle!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              // Connecteurs de flux inter-couloirs
              Positioned.fill(
                child: CustomPaint(
                  painter: _SwimlaneConnectorPainter(
                    stepRects: stepRects,
                    stepLaneIndices: stepLaneIndices,
                    sameLaneColor: colors.outline,
                    handoffColor: colors.tertiary,
                  ),
                ),
              ),
              // Cartes d'étapes positionnées dans leur couloir
              for (var i = 0; i < _steps.length; i++)
                Positioned(
                  left: stepRects[i].left,
                  top: stepRects[i].top,
                  width: stepRects[i].width,
                  height: stepRects[i].height,
                  child: _ProcessStepCard(
                    key: ValueKey('proc-visual-swimlane-step-$i'),
                    index: i,
                    step: _steps[i],
                    catalog: widget.catalog,
                    compactHeight: true,
                    selected:
                        !_inspectingProcessProps && _selectedStepIndex == i,
                    readOnly: widget.readOnly,
                    onSelect: () => _selectStep(i),
                    onMoveLeft: i > 0 ? () => _moveStep(i, -1) : null,
                    onMoveRight: i < _steps.length - 1
                        ? () => _moveStep(i, 1)
                        : null,
                    onDelete: () => _deleteStep(i),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInspector(
    BuildContext context,
    ThemeData theme,
    ColorScheme colors,
  ) {
    final hasSelectedStep =
        _selectedStepIndex != null &&
        _selectedStepIndex! >= 0 &&
        _selectedStepIndex! < _steps.length;

    return Container(
      color: colors.surfaceContainerLowest,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
            child: SegmentedButton<bool>(
              key: const ValueKey('proc-visual-inspector-toggle'),
              style: SegmentedButton.styleFrom(
                visualDensity: VisualDensity.compact,
              ),
              segments: [
                ButtonSegment<bool>(
                  value: false,
                  enabled: hasSelectedStep,
                  icon: const Icon(Icons.edit_note_rounded, size: 16),
                  label: Text(
                    hasSelectedStep
                        ? 'Étape #${_selectedStepIndex! + 1}'
                        : 'Étape',
                  ),
                ),
                const ButtonSegment<bool>(
                  value: true,
                  icon: Icon(Icons.tune_rounded, size: 16),
                  label: Text('Processus'),
                ),
              ],
              selected: {_inspectingProcessProps || !hasSelectedStep},
              onSelectionChanged: (sel) {
                setState(() => _inspectingProcessProps = sel.first);
              },
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(14),
              child: (_inspectingProcessProps || !hasSelectedStep)
                  ? _buildProcessPropertiesForm(theme, colors)
                  : _buildStepPropertiesForm(
                      theme,
                      colors,
                      _selectedStepIndex!,
                      _steps[_selectedStepIndex!],
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStepPropertiesForm(
    ThemeData theme,
    ColorScheme colors,
    int index,
    BusinessProcessStepSpec step,
  ) {
    final bcs = widget.catalog.boundedContexts;
    final currentBcId = bcs.any((b) => b.id == step.boundedContextId)
        ? step.boundedContextId
        : null;
    final selectedBc = widget.catalog.boundedContextById(currentBcId);

    // Priorise les applicatifs rattachés au Bounded Context sélectionné.
    final bcServiceIds = selectedBc?.systemIds.toSet() ?? const <String>{};
    final orderedServices = <Microservice>[
      for (final svc in widget.catalog.microservices)
        if (bcServiceIds.contains(svc.id)) svc,
      for (final svc in widget.catalog.microservices)
        if (!bcServiceIds.contains(svc.id)) svc,
    ];
    final currentSvcId =
        orderedServices.any((s) => s.id == step.serviceId)
            ? step.serviceId
            : null;

    // Suggestions de Use Cases depuis le domaine du service ou du BC.
    final candidateDomainIds = <String>{
      if (selectedBc != null) selectedBc.domainId,
      if (currentSvcId != null &&
          widget.catalog.serviceById(currentSvcId) != null)
        widget.catalog.serviceById(currentSvcId)!.domainId,
    };
    final suggestedUseCases = <ApplicationUseCaseSpec>[
      for (final domain in widget.catalog.domains)
        if ((candidateDomainIds.isEmpty ||
                candidateDomainIds.contains(domain.id)) &&
            domain.useCaseOrchestration != null)
          ...domain.useCaseOrchestration!.useCases,
    ];

    final existingActors = <String>{
      for (final s in _steps)
        if (s.actorOrRole.trim().isNotEmpty) s.actorOrRole.trim(),
    };

    return Column(
      key: ValueKey('proc-step-form-${step.id}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Row(
          children: [
            IconButton(
              key: const ValueKey('proc-visual-prev-step-btn'),
              tooltip: 'Étape précédente',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.chevron_left_rounded, size: 20),
              onPressed: index > 0 ? () => _selectStep(index - 1) : null,
            ),
            Text(
              'Étape #${index + 1} / ${_steps.length}',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            IconButton(
              key: const ValueKey('proc-visual-next-step-btn'),
              tooltip: 'Étape suivante',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.chevron_right_rounded, size: 20),
              onPressed: index < _steps.length - 1
                  ? () => _selectStep(index + 1)
                  : null,
            ),
            const Spacer(),
            if (!widget.readOnly) ...[
              IconButton(
                tooltip: 'Dupliquer l’étape',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.copy_outlined, size: 16),
                onPressed: () => _duplicateStep(index),
              ),
              IconButton(
                tooltip: 'Supprimer l’étape',
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  Icons.delete_outline,
                  size: 17,
                  color: colors.error,
                ),
                onPressed: () => _deleteStep(index),
              ),
            ],
          ],
        ),
        TextFormField(
          key: const ValueKey('proc-visual-step-name-field'),
          controller: _stepNameCtrl,
          enabled: !widget.readOnly,
          decoration: const InputDecoration(
            labelText: 'Nom de l’activité *',
            isDense: true,
            border: OutlineInputBorder(),
          ),
          onChanged: (v) => _updateSelectedStep((s) => s.copyWith(name: v)),
        ),
        TextFormField(
          key: const ValueKey('proc-visual-step-actor-field'),
          controller: _stepActorCtrl,
          enabled: !widget.readOnly,
          decoration: const InputDecoration(
            labelText: 'Acteur / Rôle',
            hintText: 'Ex. Opérateur Back-Office, Client B2B, Système',
            isDense: true,
            border: OutlineInputBorder(),
          ),
          onChanged: (v) =>
              _updateSelectedStep((s) => s.copyWith(actorOrRole: v)),
        ),
        if (!widget.readOnly && existingActors.isNotEmpty)
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final actor in existingActors.take(6))
                ActionChip(
                  visualDensity: VisualDensity.compact,
                  label: Text(actor),
                  onPressed: () {
                    _stepActorCtrl.text = actor;
                    _updateSelectedStep((s) => s.copyWith(actorOrRole: actor));
                  },
                ),
            ],
          ),
        DropdownButtonFormField<String?>(
          key: ValueKey('proc-visual-step-bc-${step.id}'),
          isExpanded: true,
          initialValue: currentBcId,
          decoration: const InputDecoration(
            labelText: 'Bounded Context',
            isDense: true,
            border: OutlineInputBorder(),
          ),
          items: [
            const DropdownMenuItem<String?>(
              value: null,
              child: Text('Aucun'),
            ),
            for (final bc in bcs)
              DropdownMenuItem<String?>(
                value: bc.id,
                child: Text(
                  '${bc.name} (${bc.strategicType.label})',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: widget.readOnly
              ? null
              : (v) => _updateSelectedStep(
                  (s) => v == null
                      ? s.copyWith(clearBoundedContextId: true)
                      : s.copyWith(boundedContextId: v),
                ),
        ),
        DropdownButtonFormField<String?>(
          key: ValueKey('proc-visual-step-svc-${step.id}'),
          isExpanded: true,
          initialValue: currentSvcId,
          decoration: const InputDecoration(
            labelText: 'Applicatif / Microservice',
            isDense: true,
            border: OutlineInputBorder(),
          ),
          items: [
            const DropdownMenuItem<String?>(
              value: null,
              child: Text('Aucun'),
            ),
            for (final svc in orderedServices)
              DropdownMenuItem<String?>(
                value: svc.id,
                child: Text(
                  bcServiceIds.contains(svc.id)
                      ? '★ ${svc.name} (${svc.kind.shortLabel})'
                      : '${svc.name} (${svc.kind.shortLabel})',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: widget.readOnly
              ? null
              : (v) => _updateSelectedStep(
                  (s) => v == null
                      ? s.copyWith(clearServiceId: true)
                      : s.copyWith(serviceId: v),
                ),
        ),
        TextFormField(
          key: const ValueKey('proc-visual-step-uc-field'),
          controller: _stepUseCaseCtrl,
          enabled: !widget.readOnly,
          decoration: const InputDecoration(
            labelText: 'Use Case associé',
            hintText: 'Ex. UC-01 · EnrichirEntreprise',
            isDense: true,
            border: OutlineInputBorder(),
          ),
          onChanged: (v) =>
              _updateSelectedStep((s) => s.copyWith(useCaseRef: v)),
        ),
        if (!widget.readOnly && suggestedUseCases.isNotEmpty)
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final uc in suggestedUseCases.take(5))
                ActionChip(
                  visualDensity: VisualDensity.compact,
                  label: Text('${uc.code} · ${uc.name}'),
                  onPressed: () {
                    final ref = '${uc.code} · ${uc.name}';
                    _stepUseCaseCtrl.text = ref;
                    _updateSelectedStep((s) => s.copyWith(useCaseRef: ref));
                  },
                ),
            ],
          ),
        TextFormField(
          key: const ValueKey('proc-visual-step-event-field'),
          controller: _stepEventCtrl,
          enabled: !widget.readOnly,
          decoration: const InputDecoration(
            labelText: 'Événement / Livrable produit',
            hintText: 'Ex. EntrepriseEnrichiePubSub',
            isDense: true,
            border: OutlineInputBorder(),
          ),
          onChanged: (v) =>
              _updateSelectedStep((s) => s.copyWith(eventOrOutput: v)),
        ),
        TextFormField(
          key: const ValueKey('proc-visual-step-desc-field'),
          controller: _stepDescCtrl,
          enabled: !widget.readOnly,
          minLines: 2,
          maxLines: 4,
          decoration: const InputDecoration(
            labelText: 'Description',
            isDense: true,
            border: OutlineInputBorder(),
          ),
          onChanged: (v) =>
              _updateSelectedStep((s) => s.copyWith(description: v)),
        ),
        if (!widget.readOnly) ...[
          Row(
            spacing: 8,
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  key: const ValueKey('proc-visual-move-left-btn'),
                  onPressed: index > 0 ? () => _moveStep(index, -1) : null,
                  icon: const Icon(Icons.arrow_back_rounded, size: 15),
                  label: const Text('Déplacer ◀'),
                ),
              ),
              Expanded(
                child: OutlinedButton.icon(
                  key: const ValueKey('proc-visual-move-right-btn'),
                  onPressed: index < _steps.length - 1
                      ? () => _moveStep(index, 1)
                      : null,
                  icon: const Icon(Icons.arrow_forward_rounded, size: 15),
                  label: const Text('Déplacer ▶'),
                ),
              ),
            ],
          ),
          OutlinedButton.icon(
            onPressed: () => _insertStepAt(index + 1),
            icon: const Icon(Icons.add_rounded, size: 16),
            label: const Text('Insérer une étape après'),
          ),
        ],
      ],
    );
  }

  Widget _buildProcessPropertiesForm(ThemeData theme, ColorScheme colors) {
    final validVsId =
        widget.catalog.valueStreams.any((v) => v.id == _valueStreamId)
            ? _valueStreamId
            : null;
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Text(
            'Propriétés du processus',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          TextFormField(
            key: const ValueKey('proc-visual-name-field'),
            controller: _nameCtrl,
            enabled: !widget.readOnly,
            decoration: const InputDecoration(
              labelText: 'Nom *',
              isDense: true,
              border: OutlineInputBorder(),
            ),
            onChanged: (_) => setState(() {}),
            validator: (v) => (v == null || v.trim().length < 2)
                ? 'Au moins 2 caractères.'
                : null,
          ),
          TextFormField(
            key: const ValueKey('proc-visual-code-field'),
            controller: _codeCtrl,
            enabled: !widget.readOnly,
            decoration: const InputDecoration(
              labelText: 'Code kebab-case (auto si vide)',
              isDense: true,
              border: OutlineInputBorder(),
            ),
            validator: (v) {
              final s = v?.trim() ?? '';
              if (s.isNotEmpty && !_visualCodeRegex.hasMatch(s)) {
                return 'Format kebab-case requis.';
              }
              return null;
            },
          ),
          if (widget.catalog.valueStreams.isNotEmpty)
            DropdownButtonFormField<String?>(
              isExpanded: true,
              initialValue: validVsId,
              decoration: const InputDecoration(
                labelText: 'Value Stream associé',
                isDense: true,
                border: OutlineInputBorder(),
              ),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('Aucun'),
                ),
                for (final vs in widget.catalog.valueStreams)
                  DropdownMenuItem<String?>(
                    value: vs.id,
                    child: Text(vs.name, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: widget.readOnly
                  ? null
                  : (v) => setState(() => _valueStreamId = v),
            ),
          TextFormField(
            key: const ValueKey('proc-visual-owner-field'),
            controller: _ownerCtrl,
            enabled: !widget.readOnly,
            decoration: const InputDecoration(
              labelText: 'Équipe owner',
              isDense: true,
              border: OutlineInputBorder(),
            ),
          ),
          TextFormField(
            key: const ValueKey('proc-visual-trigger-field'),
            controller: _triggerCtrl,
            enabled: !widget.readOnly,
            decoration: const InputDecoration(
              labelText: 'Déclencheur',
              isDense: true,
              border: OutlineInputBorder(),
            ),
            onChanged: (_) => setState(() {}),
          ),
          TextFormField(
            key: const ValueKey('proc-visual-outcome-field'),
            controller: _outcomeCtrl,
            enabled: !widget.readOnly,
            decoration: const InputDecoration(
              labelText: 'Résultat attendu (Outcome)',
              isDense: true,
              border: OutlineInputBorder(),
            ),
            onChanged: (_) => setState(() {}),
          ),
          TextFormField(
            key: const ValueKey('proc-visual-desc-field'),
            controller: _descCtrl,
            enabled: !widget.readOnly,
            minLines: 2,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: 'Description',
              isDense: true,
              border: OutlineInputBorder(),
            ),
          ),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: const Text('Processus actif'),
            value: _isActive,
            onChanged: widget.readOnly
                ? null
                : (v) => setState(() => _isActive = v),
          ),
          if (widget.catalog.boundedContexts.isNotEmpty) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Bounded Contexts impliqués (${_linkedBcIds.length})',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (!widget.readOnly)
                  TextButton.icon(
                    onPressed: _syncBcsFromSteps,
                    icon: const Icon(Icons.sync_rounded, size: 15),
                    label: const Text('Sync étapes'),
                  ),
              ],
            ),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final bc in widget.catalog.boundedContexts)
                  FilterChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(bc.name),
                    selected: _linkedBcIds.contains(bc.id),
                    onSelected: widget.readOnly
                        ? null
                        : (sel) => setState(() {
                            if (sel) {
                              _linkedBcIds.add(bc.id);
                            } else {
                              _linkedBcIds.remove(bc.id);
                            }
                          }),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ProcessTerminalNode extends StatelessWidget {
  const _ProcessTerminalNode({
    required this.icon,
    required this.badge,
    required this.title,
    required this.accent,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String badge;
  final String title;
  final Color accent;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Material(
      color: accent.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: 184,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? accent : accent.withValues(alpha: 0.55),
              width: selected ? 2 : 1.2,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              Row(
                spacing: 6,
                children: [
                  Icon(icon, size: 16, color: accent),
                  Text(
                    badge,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: accent,
                      fontWeight: FontWeight.w800,
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
              Text(
                title,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: colors.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProcessStepCard extends StatelessWidget {
  const _ProcessStepCard({
    required this.index,
    required this.step,
    required this.catalog,
    required this.selected,
    required this.readOnly,
    required this.onSelect,
    required this.onMoveLeft,
    required this.onMoveRight,
    required this.onDelete,
    this.compactHeight = false,
    super.key,
  });

  final int index;
  final BusinessProcessStepSpec step;
  final DomainCatalog catalog;
  final bool selected;
  final bool readOnly;
  final bool compactHeight;
  final VoidCallback onSelect;
  final VoidCallback? onMoveLeft;
  final VoidCallback? onMoveRight;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final bc = catalog.boundedContextById(step.boundedContextId);
    final svc = catalog.serviceById(step.serviceId);

    return Material(
      color: selected
          ? colors.tertiaryContainer.withValues(alpha: 0.30)
          : colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onSelect,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: 236,
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? colors.tertiary : colors.outlineVariant,
              width: selected ? 2 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: compactHeight ? MainAxisSize.max : MainAxisSize.min,
            spacing: 6,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: colors.tertiary.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '#${index + 1}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.tertiary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  if (step.actorOrRole.isNotEmpty)
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.amber.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          step.actorOrRole,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: 10,
                            color: SpecForgeGlass.tone(Colors.amber.shade700, colors),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    )
                  else
                    const Spacer(),
                  if (!readOnly) ...[
                    _MiniIconAction(
                      icon: Icons.chevron_left_rounded,
                      tooltip: 'Déplacer à gauche',
                      onTap: onMoveLeft,
                    ),
                    _MiniIconAction(
                      icon: Icons.chevron_right_rounded,
                      tooltip: 'Déplacer à droite',
                      onTap: onMoveRight,
                    ),
                    _MiniIconAction(
                      icon: Icons.close_rounded,
                      tooltip: 'Supprimer',
                      color: colors.error,
                      onTap: onDelete,
                    ),
                  ],
                ],
              ),
              Text(
                step.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (!compactHeight && step.description.isNotEmpty)
                Text(
                  step.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              if (bc != null || svc != null || step.useCaseRef.isNotEmpty)
                if (compactHeight)
                  Expanded(
                    child: SingleChildScrollView(
                      physics: const ClampingScrollPhysics(),
                      child: Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        children: [
                          if (bc != null)
                            _MiniTagChip(
                              icon: Icons.account_tree_outlined,
                              label: bc.name,
                              color: strategicTypeColor(
                                bc.strategicType,
                                colors,
                              ),
                            ),
                          if (svc != null)
                            _MiniTagChip(
                              icon: Icons.dns_outlined,
                              label: svc.name,
                              color: colors.secondary,
                            ),
                          if (step.useCaseRef.isNotEmpty)
                            _MiniTagChip(
                              icon: Icons.check_circle_outline_rounded,
                              label: step.useCaseRef,
                              color: colors.primary,
                            ),
                        ],
                      ),
                    ),
                  )
                else
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      if (bc != null)
                        _MiniTagChip(
                          icon: Icons.account_tree_outlined,
                          label: bc.name,
                          color: strategicTypeColor(bc.strategicType, colors),
                        ),
                      if (svc != null)
                        _MiniTagChip(
                          icon: Icons.dns_outlined,
                          label: svc.name,
                          color: colors.secondary,
                        ),
                      if (step.useCaseRef.isNotEmpty)
                        _MiniTagChip(
                          icon: Icons.check_circle_outline_rounded,
                          label: step.useCaseRef,
                          color: colors.primary,
                        ),
                    ],
                  )
              else if (compactHeight)
                const Spacer(),
              if (step.eventOrOutput.isNotEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.deepOrange.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: Colors.deepOrange.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    spacing: 5,
                    children: [
                      Icon(
                        Icons.output_rounded,
                        size: 13,
                        color: Colors.deepOrange.shade400,
                      ),
                      Expanded(
                        child: Text(
                          step.eventOrOutput,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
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
    );
  }
}

// ============================================================================
// WIDGETS & PAINTERS PARTAGÉS
// ============================================================================

class _StatPill extends StatelessWidget {
  const _StatPill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _ZoomControlsBar extends StatelessWidget {
  const _ZoomControlsBar({
    required this.zoomScale,
    required this.onZoomOut,
    required this.onZoomIn,
    required this.onReset,
  });

  final double zoomScale;
  final VoidCallback onZoomOut;
  final VoidCallback onZoomIn;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final pct = (zoomScale * 100).round();
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Dézoomer',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.zoom_out_rounded, size: 17),
            onPressed: onZoomOut,
          ),
          InkWell(
            onTap: onReset,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Text(
                '$pct%',
                style: Theme.of(
                  context,
                ).textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Zoomer',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.zoom_in_rounded, size: 17),
            onPressed: onZoomIn,
          ),
        ],
      ),
    );
  }
}

class _StageArrowConnector extends StatelessWidget {
  const _StageArrowConnector({
    required this.accent,
    required this.canInsert,
    required this.onInsert,
    this.insertKey,
    this.topPadding = 38,
  });

  final Color accent;
  final bool canInsert;
  final VoidCallback onInsert;
  final Key? insertKey;
  final double topPadding;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.only(top: topPadding),
      child: SizedBox(
        width: 56,
        height: 36,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _HorizontalArrowPainter(
                  color: accent.withValues(alpha: 0.75),
                ),
              ),
            ),
            if (canInsert)
              Tooltip(
                message: 'Insérer une étape ici',
                child: Material(
                  color: colors.surface,
                  shape: CircleBorder(
                    side: BorderSide(color: accent.withValues(alpha: 0.65)),
                  ),
                  child: InkWell(
                    key: insertKey,
                    onTap: onInsert,
                    customBorder: const CircleBorder(),
                    child: SizedBox(
                      width: 24,
                      height: 24,
                      child: Icon(Icons.add_rounded, size: 15, color: accent),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _MiniIconAction extends StatelessWidget {
  const _MiniIconAction({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.color,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: Padding(
          padding: const EdgeInsets.all(2),
          child: Icon(
            icon,
            size: 15,
            color: onTap == null
                ? colors.onSurfaceVariant.withValues(alpha: 0.35)
                : (color ?? colors.onSurfaceVariant),
          ),
        ),
      ),
    );
  }
}

class _MiniTagChip extends StatelessWidget {
  const _MiniTagChip({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 208),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          Icon(icon, size: 11, color: color),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                fontSize: 10,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DotGridPainter extends CustomPainter {
  const _DotGridPainter({required this.dotColor});

  final Color dotColor;

  @override
  void paint(Canvas canvas, Size size) {
    const step = 24.0;
    final paint = Paint()..color = dotColor;
    for (double x = 12; x < size.width; x += step) {
      for (double y = 12; y < size.height; y += step) {
        canvas.drawCircle(Offset(x, y), 1.1, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DotGridPainter oldDelegate) =>
      oldDelegate.dotColor != dotColor;
}

class _HorizontalArrowPainter extends CustomPainter {
  const _HorizontalArrowPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;
    canvas.drawLine(Offset(2, y), Offset(size.width - 7, y), paint);

    final head = Path()
      ..moveTo(size.width - 2, y)
      ..lineTo(size.width - 9, y - 4.5)
      ..lineTo(size.width - 9, y + 4.5)
      ..close();
    canvas.drawPath(head, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _HorizontalArrowPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _SwimlaneConnectorPainter extends CustomPainter {
  const _SwimlaneConnectorPainter({
    required this.stepRects,
    required this.stepLaneIndices,
    required this.sameLaneColor,
    required this.handoffColor,
  });

  final List<Rect> stepRects;
  final List<int> stepLaneIndices;
  final Color sameLaneColor;
  final Color handoffColor;

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < stepRects.length - 1; i++) {
      final from = stepRects[i];
      final to = stepRects[i + 1];
      final isHandoff = stepLaneIndices[i] != stepLaneIndices[i + 1];
      final color = isHandoff ? handoffColor : sameLaneColor;
      final start = Offset(from.right, from.center.dy);
      final end = Offset(to.left - 2, to.center.dy);
      final midX = (start.dx + end.dx) / 2;

      final paint = Paint()
        ..color = color.withValues(alpha: 0.85)
        ..strokeWidth = isHandoff ? 2.2 : 1.8
        ..style = PaintingStyle.stroke;

      final path = Path()
        ..moveTo(start.dx, start.dy)
        ..cubicTo(midX, start.dy, midX, end.dy, end.dx - 6, end.dy);
      canvas.drawPath(path, paint);

      final head = Path()
        ..moveTo(end.dx, end.dy)
        ..lineTo(end.dx - 7, end.dy - 4.5)
        ..lineTo(end.dx - 7, end.dy + 4.5)
        ..close();
      canvas.drawPath(head, Paint()..color = color.withValues(alpha: 0.9));
    }
  }

  @override
  bool shouldRepaint(covariant _SwimlaneConnectorPainter oldDelegate) =>
      oldDelegate.stepRects != stepRects ||
      oldDelegate.stepLaneIndices != stepLaneIndices ||
      oldDelegate.sameLaneColor != sameLaneColor ||
      oldDelegate.handoffColor != handoffColor;
}
