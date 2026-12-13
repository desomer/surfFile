/// Studio complet d'édition des machines à états applicatives et des gardes de
/// navigation ([AppStateMachineEditorDialog], raccourci `F4`).
///
/// Réunit :
/// - la gestion multi-machines (création vierge ou depuis les 4 templates
///   architecturaux, duplication, suppression) ;
/// - le graphe interactif ([StatechartCanvas]) + inspecteur contextuel
///   ([StatechartInspectorPanel]) ;
/// - le simulateur pas-à-pas ([StatechartSimulatorPanel]) avec surbrillance
///   temps réel sur le canvas ;
/// - la matrice des gardes de route ([RouteGuardsEditorTab]) ;
/// - l'éditeur de code standard **XState v5 JSON** ↔ **W3C SCXML**
///   ([StatechartCodeTab]) et le bandeau de diagnostics statiques.
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../models/component_behavior.dart';
import '../../../models/state_machines/state_machine_analyzer.dart';
import '../../../models/state_machines/state_machine_models.dart';
import '../../../models/state_machines/state_machine_templates.dart';
import '../../../services/state_machines/app_state_machine_runtime.dart';
import '../../../services/state_machines/route_guard_coordinator.dart';
import '../../../services/state_machines/state_machine_interpreter.dart';
import '../../../theme/appearance.dart';
import '../../appearance/appearance_scope.dart';
import '../../appearance/state_machine_scope.dart';
import '../dialogs/editor_dialog.dart';
import '../history/editor_history.dart';
import '../overlay/editor_zoom.dart';
import '../slots/editor_slot.dart' show StyleEditScope;
import 'route_guards_editor_tab.dart';
import 'statechart_ai_chat_pane.dart';
import 'statechart_auto_layout.dart';
import 'statechart_canvas.dart';
import 'statechart_code_tab.dart';
import 'statechart_history_dialog.dart';
import 'statechart_inspector_panel.dart';
import 'statechart_runtime_monitor_tab.dart';
import 'statechart_simulator_panel.dart';

/// Mode principal affiché dans la fenêtre `F4` ([AppStateMachineEditorDialog]).
enum AppStateMachineStudioMode {
  /// Onglet « État du moteur » connecté en temps réel à [AppStateMachineRuntime].
  runtime('État du moteur'),

  /// Onglet « Édition » (Graphe, Inspecteur, Simulateur isolé, Code).
  editor('Édition'),

  /// Onglet « Gardes » (matrice applicative des gardes de navigation).
  guards('Gardes');

  /// Construit un mode principal.
  const AppStateMachineStudioMode(this.label);

  /// Libellé affiché sur l'onglet principal.
  final String label;
}

/// Sous-onglet d'édition actif dans [AppStateMachineEditorDialog].
enum _StudioTab { graph, code }

/// Boîte de dialogue Studio d'édition et d'inspection des états applicatifs (XState v5 / SCXML).
class AppStateMachineEditorDialog extends StatefulWidget {
  /// Crée le Studio d'édition et d'inspection temps réel des machines à états.
  const AppStateMachineEditorDialog({
    required this.appearance,
    this.history,
    this.runtime,
    this.guardCoordinator,
    this.editModeListenable,
    this.initialMachineId,
    this.initialMode,
    this.aiGenerator,
    super.key,
  });

  /// Contrôleur d'apparence dans lequel est persisté `Appearance.stateMachines`.
  final ValueNotifier<Appearance> appearance;

  /// Contrôleur d'historique undo/redo optionnel.
  final EditorHistoryController? history;

  /// Moteur runtime vivant observé dans l'onglet « État du moteur ».
  final AppStateMachineRuntime? runtime;

  /// Coordinateur de gardes de navigation vivant.
  final RouteGuardCoordinator? guardCoordinator;

  /// État réactif du mode édition (`F12`).
  final ValueNotifier<bool>? editModeListenable;

  /// Identifiant optionnel de machine présélectionnée à l'ouverture.
  final String? initialMachineId;

  /// Onglet principal initial (`runtime` ou `editor`).
  ///
  /// Par défaut : `runtime` lorsqu'un [runtime] est présent et que le mode
  /// édition (`F12`) est inactif, sinon `editor`.
  final AppStateMachineStudioMode? initialMode;

  /// Générateur IA optionnel injectable pour le chat dédié (par défaut `callGemini`).
  final StatechartAiGenerator? aiGenerator;

  static int _openCount = 0;

  /// Indique si au moins une fenêtre d'éditeur d'états est actuellement ouverte.
  static bool get isOpen => _openCount > 0;

  /// Ouvre le Studio d'états (onglets « État du moteur » et « Édition ») dans un dialogue éditeur large.
  static Future<void> show(
    BuildContext context, {
    ValueNotifier<Appearance>? appearance,
    AppStateMachineRuntime? runtime,
    RouteGuardCoordinator? guardCoordinator,
    ValueNotifier<bool>? editModeListenable,
    String? initialMachineId,
    AppStateMachineStudioMode? initialMode,
    StatechartAiGenerator? aiGenerator,
  }) async {
    final resolvedAppearance =
        appearance ?? AppearanceScope.controllerOf(context);
    if (resolvedAppearance == null) return;
    final resolvedRuntime = runtime ?? AppStateMachineScope.maybeReadOf(context);
    final resolvedCoordinator =
        guardCoordinator ?? AppStateMachineScope.coordinatorReadOf(context);
    final resolvedEditMode =
        editModeListenable ?? StyleEditScope.maybeReadOf(context);
    final history = EditorHistoryScope.controllerOf(context);
    final zoom = EditorZoomScope.controllerOf(context);
    final viewport = MediaQuery.sizeOf(context);
    final width = ValueNotifier<double>(
      math.min(1480, math.max(820, viewport.width - 40)),
    );
    _openCount++;
    try {
      await showEditorDialog<void>(
        context: context,
        target: zoom?.contentContext,
        preferredWidth: width,
        barrierDismissible: false,
        builder: (_) => AppStateMachineEditorDialog(
          appearance: resolvedAppearance,
          history: history,
          runtime: resolvedRuntime,
          guardCoordinator: resolvedCoordinator,
          editModeListenable: resolvedEditMode,
          initialMachineId: initialMachineId,
          initialMode: initialMode,
          aiGenerator: aiGenerator,
        ),
      );
    } finally {
      if (_openCount > 0) _openCount--;
      width.dispose();
    }
  }

  @override
  State<AppStateMachineEditorDialog> createState() =>
      _AppStateMachineEditorDialogState();
}

class _AppStateMachineEditorDialogState
    extends State<AppStateMachineEditorDialog> {
  late AppStateMachineStudioMode _mode;
  late AppStateMachineCatalog _draft;
  late Map<String, List<ComponentBehavior>> _draftBehaviors;
  final Set<String> _pendingBehaviorIds = <String>{};
  String? _selectedMachineId;
  String? _selectedStateId;
  SelectedTransitionRef? _selectedTransition;
  _StudioTab _activeTab = _StudioTab.graph;
  bool _simulatorOpen = false;
  double _aiChatWidth = 330;
  StateMachineInterpreter? _simulator;

  static const double _minAiChatWidth = 240;
  static const double _maxAiChatWidth = 600;

  bool get _dirty =>
      _draft != widget.appearance.value.stateMachines ||
      _pendingBehaviorIds.isNotEmpty;

  StateMachineConfig? get _currentMachine => _selectedMachineId == null
      ? null
      : _draft.machines[_selectedMachineId!];

  @override
  void initState() {
    super.initState();
    final isEditing = widget.editModeListenable?.value ?? false;
    _mode =
        widget.initialMode ??
        (widget.runtime != null && !isEditing
            ? AppStateMachineStudioMode.runtime
            : AppStateMachineStudioMode.editor);
    _draft = widget.appearance.value.stateMachines;
    _draftBehaviors = <String, List<ComponentBehavior>>{
      for (final entry in widget.appearance.value.behaviors.entries)
        entry.key: List<ComponentBehavior>.of(entry.value),
    };
    _selectedMachineId =
        widget.initialMachineId != null &&
            _draft.machines.containsKey(widget.initialMachineId)
        ? widget.initialMachineId
        : _draft.machines.keys.firstOrNull;
  }

  @override
  void dispose() {
    _simulator?.dispose();
    super.dispose();
  }

  void _rebuildSimulator() {
    _simulator?.dispose();
    _simulator = null;
    final machine = _currentMachine;
    if (_simulatorOpen && machine != null) {
      _simulator = StateMachineInterpreter(
        machine,
        manualAsyncMode: true,
        autoStartTimers: false,
      );
    }
  }

  void _toggleSimulator() {
    setState(() {
      _simulatorOpen = !_simulatorOpen;
      _rebuildSimulator();
    });
  }

  void _selectMachine(String? id) {
    setState(() {
      _selectedMachineId = id;
      _selectedStateId = null;
      _selectedTransition = null;
      _rebuildSimulator();
    });
  }

  void _updateCurrentMachine(StateMachineConfig updated) {
    setState(() {
      _draft = _draft.withMachine(updated);
      _selectedMachineId = updated.id;
      if (_simulatorOpen) {
        _rebuildSimulator();
      }
    });
  }

  void _applyAutoLayout() {
    final machine = _currentMachine;
    if (machine == null) return;
    final layout = computeStatechartAutoLayout(machine);
    _updateCurrentMachine(machine.copyWith(editorLayout: layout));
  }

  Future<void> _addStateAt(StateNodePosition position) async {
    final machine = _currentMachine;
    if (machine == null) return;
    final idCtrl = TextEditingController(
      text: 'state_${machine.states.length + 1}',
    );
    var kind = StateSemanticKind.stable;
    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Nouvel état'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: idCtrl,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Identifiant (ex. submitting_credentials)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<StateSemanticKind>(
                initialValue: kind,
                decoration: const InputDecoration(
                  labelText: 'Nature front-end',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final k in StateSemanticKind.values)
                    DropdownMenuItem(value: k, child: Text(k.label)),
                ],
                onChanged: (v) {
                  if (v != null) setLocal(() => kind = v);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Créer'),
            ),
          ],
        ),
      ),
    );
    final newId = idCtrl.text.trim();
    idCtrl.dispose();
    if (created != true || newId.isEmpty || machine.states.containsKey(newId)) {
      return;
    }

    final nextStates = Map<String, StateNodeConfig>.of(machine.states);
    nextStates[newId] = StateNodeConfig(
      kind: kind,
      after: kind == StateSemanticKind.transient
          ? <int, List<StateTransitionConfig>>{
              10000: <StateTransitionConfig>[
                StateTransitionConfig(
                  target: machine.initial ?? machine.states.keys.first,
                ),
              ],
            }
          : const <int, List<StateTransitionConfig>>{},
    );
    final nextLayout = Map<String, StateNodePosition>.of(machine.editorLayout)
      ..[newId] = position;
    _updateCurrentMachine(
      machine.copyWith(states: nextStates, editorLayout: nextLayout),
    );
    setState(() {
      _selectedStateId = newId;
      _selectedTransition = null;
    });
  }

  Future<void> _connectStates(String fromId, String toId) async {
    final machine = _currentMachine;
    if (machine == null) return;
    final eventCtrl = TextEditingController(
      text: fromId == toId ? 'RETRY' : 'TO_${toId.toUpperCase()}',
    );
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Transition $fromId → $toId'),
        content: TextField(
          controller: eventCtrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Événement déclencheur',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Connecter'),
          ),
        ],
      ),
    );
    final ev = eventCtrl.text.trim();
    eventCtrl.dispose();
    if (confirmed != true || ev.isEmpty) return;

    final fromNode = machine.states[fromId]!;
    final nextOn = Map<String, List<StateTransitionConfig>>.of(fromNode.on);
    nextOn[ev] = <StateTransitionConfig>[
      ...(nextOn[ev] ?? const []),
      StateTransitionConfig(target: toId),
    ];
    final nextStates = Map<String, StateNodeConfig>.of(machine.states);
    nextStates[fromId] = fromNode.copyWith(on: nextOn);
    _updateCurrentMachine(machine.copyWith(states: nextStates));
  }

  String _uniqueMachineId(String base) {
    if (!_draft.machines.containsKey(base)) return base;
    var suffix = 2;
    while (_draft.machines.containsKey('${base}_$suffix')) {
      suffix++;
    }
    return '${base}_$suffix';
  }

  Future<void> _showCreateMachineMenu() async {
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nouvelle machine à états'),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ListTile(
                  leading: const Icon(Icons.add_circle_outline),
                  title: const Text('Machine vierge (idle → active)'),
                  subtitle: const Text(
                    'Démarre avec 2 états simples prêts à personnaliser.',
                  ),
                  onTap: () => Navigator.pop(ctx, '__blank__'),
                ),
                const Divider(),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  child: Text(
                    'Modèles d’architecture front-end prêts à l’emploi',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
                for (final tpl in StateMachineTemplates.all)
                  ListTile(
                    key: ValueKey('statechart-template-${tpl.id}'),
                    leading: const Icon(Icons.auto_awesome_outlined),
                    title: Text(tpl.title),
                    subtitle: Text(
                      tpl.subtitle,
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    trailing: Chip(
                      label: Text(
                        tpl.category,
                        style: const TextStyle(fontSize: 10.5),
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                    onTap: () => Navigator.pop(ctx, tpl.id),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Annuler'),
          ),
        ],
      ),
    );
    if (choice == null || !mounted) return;

    if (choice == '__blank__') {
      final id = _uniqueMachineId('appFlow');
      final blank = StateMachineConfig(
        id: id,
        name: 'Nouveau flux ($id)',
        initial: 'idle',
        states: <String, StateNodeConfig>{
          'idle': StateNodeConfig(
            kind: StateSemanticKind.stable,
            description: 'État initial',
            on: <String, List<StateTransitionConfig>>{
              'START': <StateTransitionConfig>[
                StateTransitionConfig(target: 'active'),
              ],
            },
          ),
          'active': StateNodeConfig(
            kind: StateSemanticKind.stable,
            description: 'État actif',
            on: <String, List<StateTransitionConfig>>{
              'RESET': <StateTransitionConfig>[
                StateTransitionConfig(target: 'idle'),
              ],
            },
          ),
        },
        editorLayout: const <String, StateNodePosition>{
          'idle': StateNodePosition(100, 180),
          'active': StateNodePosition(420, 180),
        },
      );
      setState(() {
        _draft = _draft.withMachine(blank);
        _selectedMachineId = blank.id;
        _selectedStateId = null;
        _selectedTransition = null;
        _rebuildSimulator();
      });
      return;
    }

    final tpl = StateMachineTemplates.all
        .where((t) => t.id == choice)
        .firstOrNull;
    if (tpl == null) return;
    final sample = tpl.buildMachine();
    final uniqueId = _uniqueMachineId(sample.id);
    final created = tpl.buildMachine(customId: uniqueId);
    var nextCatalog = _draft.withMachine(created);
    if (tpl.buildDefaultGuard != null) {
      nextCatalog = nextCatalog.withRouteGuard(
        tpl.buildDefaultGuard!(created.id),
      );
    }
    setState(() {
      _draft = nextCatalog;
      _selectedMachineId = created.id;
      _selectedStateId = null;
      _selectedTransition = null;
      _rebuildSimulator();
    });
  }

  void _deleteCurrentMachine() {
    final id = _selectedMachineId;
    if (id == null) return;
    setState(() {
      _draft = _draft.withoutMachine(id);
      _selectedMachineId = _draft.machines.keys.firstOrNull;
      _selectedStateId = null;
      _selectedTransition = null;
      _rebuildSimulator();
    });
  }

  void _showDiagnosticsDialog(List<StateMachineDiagnostic> diagnostics) {
    final scheme = Theme.of(context).colorScheme;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Diagnostics d’architecture (${diagnostics.length})'),
        content: SizedBox(
          width: 560,
          child: diagnostics.isEmpty
              ? const Text('Aucun problème détecté : tous les états sont cohérents.')
              : ListView.separated(
                  shrinkWrap: true,
                  itemCount: diagnostics.length,
                  separatorBuilder: (_, _) => const Divider(height: 12),
                  itemBuilder: (_, idx) {
                    final d = diagnostics[idx];
                    final color = switch (d.severity) {
                      StateMachineDiagnosticSeverity.error => scheme.error,
                      StateMachineDiagnosticSeverity.warning =>
                        Colors.amber.shade800,
                      StateMachineDiagnosticSeverity.info => scheme.primary,
                    };
                    return ListTile(
                      dense: true,
                      leading: Icon(
                        d.severity == StateMachineDiagnosticSeverity.error
                            ? Icons.error_outline
                            : d.severity ==
                                  StateMachineDiagnosticSeverity.warning
                            ? Icons.warning_amber_rounded
                            : Icons.info_outline,
                        color: color,
                      ),
                      title: Text(
                        '[${d.machineId}] ${d.message}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: d.suggestion != null
                          ? Text(
                              d.suggestion!,
                              style: const TextStyle(fontSize: 11.5),
                            )
                          : null,
                      onTap: d.stateId != null &&
                              _draft.machines.containsKey(d.machineId)
                          ? () {
                              Navigator.pop(ctx);
                              setState(() {
                                _selectedMachineId = d.machineId;
                                _selectedStateId = d.stateId!.split('.').first;
                                _selectedTransition = null;
                                _activeTab = _StudioTab.graph;
                                _rebuildSimulator();
                              });
                            }
                          : null,
                    );
                  },
                ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
  }

  void _applyAiPatch(StatechartAiPatchResult patch) {
    setState(() {
      if (patch.nextStateMachines != null) {
        final previousKeys = _draft.machines.keys.toSet();
        _draft = patch.nextStateMachines!;
        final addedKey = _draft.machines.keys
            .where((k) => !previousKeys.contains(k))
            .firstOrNull;
        if (addedKey != null) {
          _selectedMachineId = addedKey;
          _selectedStateId = null;
          _selectedTransition = null;
        } else if (_selectedMachineId == null ||
            !_draft.machines.containsKey(_selectedMachineId)) {
          _selectedMachineId = _draft.machines.keys.firstOrNull;
          _selectedStateId = null;
          _selectedTransition = null;
        }
        if (_simulatorOpen) {
          _rebuildSimulator();
        }
      }

      if (patch.updatedBehaviors.isNotEmpty) {
        for (final entry in patch.updatedBehaviors.entries) {
          if (entry.value == null || entry.value!.isEmpty) {
            _draftBehaviors.remove(entry.key);
          } else {
            _draftBehaviors[entry.key] = List<ComponentBehavior>.unmodifiable(
              entry.value!,
            );
          }
          _pendingBehaviorIds.add(entry.key);
        }
      }

      if (patch.hasChanges && _mode == AppStateMachineStudioMode.runtime) {
        _mode = AppStateMachineStudioMode.editor;
      }
    });
  }

  void _saveAndClose() {
    var next = widget.appearance.value.withStateMachines(_draft);
    for (final componentId in _pendingBehaviorIds) {
      next = next.withBehaviors(
        componentId,
        _draftBehaviors[componentId] ?? const <ComponentBehavior>[],
      );
    }
    if (widget.history != null) {
      widget.history!.beginTransaction();
      widget.appearance.value = next;
      widget.history!.commitTransaction();
    } else {
      widget.appearance.value = next;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final viewport = MediaQuery.sizeOf(context);
    final dialogHeight = math.min(820.0, math.max(540.0, viewport.height - 64));
    final pageCatalog = widget.appearance.value.pageCatalog;
    final allDiagnostics = StateMachineAnalyzer.analyzeCatalog(
      _draft,
      pageCatalog: pageCatalog,
    );
    final currentMachine = _currentMachine;
    final machineDiagnostics = currentMachine == null
        ? const <StateMachineDiagnostic>[]
        : allDiagnostics
              .where((d) => d.machineId == currentMachine.id)
              .toList(growable: false);
    final errorCount = allDiagnostics
        .where((d) => d.severity == StateMachineDiagnosticSeverity.error)
        .length;
    final warningCount = allDiagnostics
        .where((d) => d.severity == StateMachineDiagnosticSeverity.warning)
        .length;

    return Dialog(
      insetPadding: const EdgeInsets.all(20),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        height: dialogHeight,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Bandeau supérieur : 2 onglets principaux (État du moteur / Édition).
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHigh,
                border: Border(
                  bottom: BorderSide(color: scheme.outlineVariant),
                ),
              ),
              child: Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.account_tree_outlined, color: scheme.primary),
                      const SizedBox(width: 8),
                      const Text(
                        'États & Transitions (F4)',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  SegmentedButton<AppStateMachineStudioMode>(
                    segments: [
                      const ButtonSegment<AppStateMachineStudioMode>(
                        value: AppStateMachineStudioMode.runtime,
                        label: Text(
                          'État du moteur',
                          key: ValueKey('statechart-mode-runtime'),
                        ),
                        icon: Icon(Icons.monitor_heart_outlined, size: 16),
                      ),
                      ButtonSegment<AppStateMachineStudioMode>(
                        value: AppStateMachineStudioMode.editor,
                        label: Text(
                          _dirty ? 'Édition *' : 'Édition',
                          key: const ValueKey('statechart-mode-editor'),
                        ),
                        icon: const Icon(Icons.edit_outlined, size: 16),
                      ),
                      ButtonSegment<AppStateMachineStudioMode>(
                        value: AppStateMachineStudioMode.guards,
                        label: Text(
                          'Gardes (${_draft.routeGuards.length})',
                          key: const ValueKey('statechart-mode-guards'),
                        ),
                        icon: const Icon(Icons.shield_outlined, size: 16),
                      ),
                    ],
                    selected: <AppStateMachineStudioMode>{_mode},
                    onSelectionChanged: (selection) =>
                        setState(() => _mode = selection.first),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ListenableBuilder(
                        listenable: Listenable.merge(<Listenable>[
                          if (widget.runtime != null) widget.runtime!,
                          if (widget.guardCoordinator != null)
                            widget.guardCoordinator!,
                        ]),
                        builder: (context, _) {
                          final count = StatechartHistoryDialog.totalEntryCount(
                            runtime: widget.runtime,
                            guardCoordinator: widget.guardCoordinator,
                          );
                          return Tooltip(
                            message: 'Historique du moteur (F5)',
                            child: OutlinedButton.icon(
                              key: const ValueKey('statechart-history-btn'),
                              onPressed: () => StatechartHistoryDialog.show(
                                context,
                                runtime: widget.runtime,
                                guardCoordinator: widget.guardCoordinator,
                              ),
                              icon: const Icon(Icons.history_rounded, size: 16),
                              label: Text(
                                count > 0
                                    ? 'Historique ($count)'
                                    : 'Historique',
                              ),
                              style: OutlinedButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                              ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: 'Fermer (Échap)',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.close, size: 20),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // Barre d'outils spécifique à l'onglet Édition.
            if (_mode == AppStateMachineStudioMode.editor)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainer,
                  border: Border(
                    bottom: BorderSide(color: scheme.outlineVariant),
                  ),
                ),
                child: Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_draft.machines.isNotEmpty) ...[
                          SizedBox(
                            width: 220,
                            child: DropdownButtonFormField<String>(
                              key: const ValueKey(
                                'statechart-machine-selector',
                              ),
                              initialValue: _selectedMachineId,
                              isExpanded: true,
                              isDense: true,
                              decoration: const InputDecoration(
                                isDense: true,
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                                border: OutlineInputBorder(),
                              ),
                              items: [
                                for (final m in _draft.machines.values)
                                  DropdownMenuItem(
                                    value: m.id,
                                    child: Text(
                                      '${m.name} (${m.id})',
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ),
                              ],
                              onChanged: _selectMachine,
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        FilledButton.tonalIcon(
                          key: const ValueKey('statechart-new-machine-btn'),
                          onPressed: _showCreateMachineMenu,
                          icon: const Icon(Icons.add, size: 16),
                          label: const Text('Nouvelle'),
                          style: FilledButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                        if (currentMachine != null)
                          IconButton(
                            tooltip: 'Supprimer cette machine',
                            visualDensity: VisualDensity.compact,
                            color: scheme.error,
                            icon: const Icon(Icons.delete_outline, size: 18),
                            onPressed: _deleteCurrentMachine,
                          ),
                      ],
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SegmentedButton<_StudioTab>(
                          segments: const [
                            ButtonSegment(
                              value: _StudioTab.graph,
                              label: Text('Graphe'),
                              icon: Icon(Icons.hub_outlined, size: 15),
                            ),
                            ButtonSegment(
                              value: _StudioTab.code,
                              label: Text('Code'),
                              icon: Icon(Icons.code, size: 15),
                            ),
                          ],
                          selected: <_StudioTab>{_activeTab},
                          onSelectionChanged: (s) =>
                              setState(() => _activeTab = s.first),
                        ),
                        if (currentMachine != null &&
                            _activeTab == _StudioTab.graph) ...[
                          const SizedBox(width: 8),
                          FilterChip(
                            key: const ValueKey('statechart-toggle-simulator'),
                            avatar: Icon(
                              Icons.play_arrow_rounded,
                              size: 16,
                              color: _simulatorOpen
                                  ? Colors.green.shade700
                                  : null,
                            ),
                            label: const Text('Simulateur'),
                            selected: _simulatorOpen,
                            onSelected: (_) => _toggleSimulator(),
                          ),
                        ],
                        const SizedBox(width: 6),
                        IconButton(
                          tooltip: allDiagnostics.isEmpty
                              ? 'Aucun diagnostic'
                              : '${allDiagnostics.length} diagnostic(s)',
                          onPressed: () =>
                              _showDiagnosticsDialog(allDiagnostics),
                          icon: Badge(
                            isLabelVisible: errorCount > 0 || warningCount > 0,
                            backgroundColor: errorCount > 0
                                ? scheme.error
                                : Colors.amber.shade700,
                            label: Text('${errorCount + warningCount}'),
                            child: const Icon(
                              Icons.fact_check_outlined,
                              size: 20,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

            // Corps principal : Chat IA toujours présent à gauche + poignée split + onglet actif à droite.
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final maxAllowed = math.max(
                    _minAiChatWidth,
                    math.min(_maxAiChatWidth, constraints.maxWidth * 0.45),
                  );
                  final effectiveChatWidth = _aiChatWidth.clamp(
                    _minAiChatWidth,
                    maxAllowed,
                  );
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        width: effectiveChatWidth,
                        child: StatechartAiChatPane(
                          appearance: widget.appearance.value,
                          draftStateMachines: _draft,
                          draftBehaviors: _draftBehaviors,
                          selectedMachineId: _selectedMachineId,
                          diagnostics: allDiagnostics,
                          aiGenerator: widget.aiGenerator,
                          onApplyPatch: _applyAiPatch,
                        ),
                      ),
                      _StatechartSplitHandle(
                        onDragDelta: (dx) {
                          setState(() {
                            _aiChatWidth = (effectiveChatWidth + dx).clamp(
                              _minAiChatWidth,
                              maxAllowed,
                            );
                          });
                        },
                      ),
                      Expanded(
                        child: switch (_mode) {
                          AppStateMachineStudioMode.runtime =>
                            StatechartRuntimeMonitorTab(
                              runtime: widget.runtime,
                              guardCoordinator: widget.guardCoordinator,
                              editModeListenable: widget.editModeListenable,
                              initialMachineId: _selectedMachineId,
                              onOpenEditor: () => setState(
                                () => _mode = AppStateMachineStudioMode.editor,
                              ),
                            ),
                          AppStateMachineStudioMode.guards =>
                            RouteGuardsEditorTab(
                              catalog: _draft,
                              pageCatalog: pageCatalog,
                              onCatalogChanged: (next) =>
                                  setState(() => _draft = next),
                            ),
                          AppStateMachineStudioMode.editor =>
                            switch (_activeTab) {
                              _StudioTab.code =>
                                currentMachine == null
                                    ? _buildEmptyState(context)
                                    : StatechartCodeTab(
                                        machine: currentMachine,
                                        onApplyMachine: _updateCurrentMachine,
                                      ),
                              _StudioTab.graph =>
                  currentMachine == null
                      ? _buildEmptyState(context)
                      : Column(
                          children: [
                            Expanded(
                              child: Row(
                                children: [
                                  Expanded(
                                    child: _simulator != null
                                        ? ListenableBuilder(
                                            listenable: _simulator!,
                                            builder: (context, _) =>
                                                StatechartCanvas(
                                                  machine: currentMachine,
                                                  selectedStateId:
                                                      _selectedStateId,
                                                  selectedTransition:
                                                      _selectedTransition,
                                                  activeSimulatorStates:
                                                      _simulator!
                                                          .snapshot
                                                          .activeStates,
                                                  diagnostics:
                                                      machineDiagnostics,
                                                  onSelectMachine: () =>
                                                      setState(() {
                                                        _selectedStateId = null;
                                                        _selectedTransition =
                                                            null;
                                                      }),
                                                  onSelectState: (id) =>
                                                      setState(() {
                                                        _selectedStateId = id;
                                                        _selectedTransition =
                                                            null;
                                                      }),
                                                  onSelectTransition: (ref) =>
                                                      setState(() {
                                                        _selectedTransition =
                                                            ref;
                                                        _selectedStateId =
                                                            ref.fromStateId;
                                                      }),
                                                  onMoveState: (id, pos) {
                                                    final nextLayout =
                                                        Map<
                                                          String,
                                                          StateNodePosition
                                                        >.of(
                                                          currentMachine
                                                              .editorLayout,
                                                        )..[id] = pos;
                                                    _updateCurrentMachine(
                                                      currentMachine.copyWith(
                                                        editorLayout:
                                                            nextLayout,
                                                      ),
                                                    );
                                                  },
                                                  onConnectStates:
                                                      _connectStates,
                                                  onAddState: _addStateAt,
                                                  onAutoLayout:
                                                      _applyAutoLayout,
                                                ),
                                          )
                                        : StatechartCanvas(
                                            machine: currentMachine,
                                            selectedStateId: _selectedStateId,
                                            selectedTransition:
                                                _selectedTransition,
                                            activeSimulatorStates:
                                                const <String>{},
                                            diagnostics: machineDiagnostics,
                                            onSelectMachine: () => setState(() {
                                              _selectedStateId = null;
                                              _selectedTransition = null;
                                            }),
                                            onSelectState: (id) => setState(() {
                                              _selectedStateId = id;
                                              _selectedTransition = null;
                                            }),
                                            onSelectTransition: (ref) =>
                                                setState(() {
                                                  _selectedTransition = ref;
                                                  _selectedStateId =
                                                      ref.fromStateId;
                                                }),
                                            onMoveState: (id, pos) {
                                              final nextLayout =
                                                  Map<
                                                    String,
                                                    StateNodePosition
                                                  >.of(
                                                    currentMachine.editorLayout,
                                                  )..[id] = pos;
                                              _updateCurrentMachine(
                                                currentMachine.copyWith(
                                                  editorLayout: nextLayout,
                                                ),
                                              );
                                            },
                                            onConnectStates: _connectStates,
                                            onAddState: _addStateAt,
                                            onAutoLayout: _applyAutoLayout,
                                          ),
                                  ),
                                  StatechartInspectorPanel(
                                    machine: currentMachine,
                                    pageCatalog: pageCatalog,
                                    selectedStateId: _selectedStateId,
                                    selectedTransition: _selectedTransition,
                                    onMachineChanged: _updateCurrentMachine,
                                    onSelectState: (id) => setState(() {
                                      _selectedStateId = id;
                                      _selectedTransition = null;
                                    }),
                                    onSelectTransition: (ref) => setState(
                                      () => _selectedTransition = ref,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (_simulatorOpen && _simulator != null)
                              StatechartSimulatorPanel(
                                interpreter: _simulator!,
                                onClose: _toggleSimulator,
                              ),
                          ],
                        ),
                            },
                        },
                      ),
                    ],
                  );
                },
              ),
            ),

            // Pied de dialogue.
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                border: Border(top: BorderSide(color: scheme.outlineVariant)),
              ),
              child: Row(
                children: [
                  Text(
                    '${_draft.machines.length} machine(s) · '
                    '${_draft.routeGuards.length} garde(s) de navigation'
                    '${_pendingBehaviorIds.isNotEmpty ? ' · ${_pendingBehaviorIds.length} composant(s) branché(s)' : ''}',
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Annuler'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    key: const ValueKey('statechart-save-btn'),
                    onPressed: _dirty ? _saveAndClose : () => Navigator.pop(context),
                    icon: const Icon(Icons.save_outlined, size: 16),
                    label: Text(_dirty ? 'Enregistrer' : 'Fermer'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.account_tree_outlined,
                size: 52,
                color: scheme.primary,
              ),
              const SizedBox(height: 12),
              const Text(
                'Modélisez les états et transitions de votre application',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                'Format standard XState v5 JSON avec import/export W3C SCXML : '
                'états transitoires bornés, timeouts, acteurs asynchrones, gardes de route et simulation pas-à-pas.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 18),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                alignment: WrapAlignment.center,
                children: [
                  for (final tpl in StateMachineTemplates.all)
                    OutlinedButton.icon(
                      key: ValueKey('statechart-empty-template-${tpl.id}'),
                      onPressed: () {
                        final sample = tpl.buildMachine();
                        final id = _uniqueMachineId(sample.id);
                        final created = tpl.buildMachine(customId: id);
                        var nextCatalog = _draft.withMachine(created);
                        if (tpl.buildDefaultGuard != null) {
                          nextCatalog = nextCatalog.withRouteGuard(
                            tpl.buildDefaultGuard!(created.id),
                          );
                        }
                        setState(() {
                          _draft = nextCatalog;
                          _selectedMachineId = created.id;
                        });
                      },
                      icon: const Icon(Icons.auto_awesome_outlined, size: 16),
                      label: Text(tpl.title),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: _showCreateMachineMenu,
                icon: const Icon(Icons.add),
                label: const Text('Créer une machine personnalisée'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatechartSplitHandle extends StatefulWidget {
  const _StatechartSplitHandle({required this.onDragDelta});

  final ValueChanged<double> onDragDelta;

  @override
  State<_StatechartSplitHandle> createState() => _StatechartSplitHandleState();
}

class _StatechartSplitHandleState extends State<_StatechartSplitHandle> {
  bool _hovered = false;
  bool _dragging = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final active = _hovered || _dragging;
    return MouseRegion(
      cursor: SystemMouseCursors.resizeLeftRight,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        key: const ValueKey('statechart-ai-split-handle'),
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: (_) => setState(() => _dragging = true),
        onHorizontalDragUpdate: (details) =>
            widget.onDragDelta(details.delta.dx),
        onHorizontalDragEnd: (_) => setState(() => _dragging = false),
        onHorizontalDragCancel: () => setState(() => _dragging = false),
        child: Container(
          width: 8,
          color: active
              ? scheme.primary.withValues(alpha: 0.12)
              : Colors.transparent,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: active ? 2 : 1,
                color: active ? scheme.primary : scheme.outlineVariant,
              ),
              Container(
                width: 4,
                height: 36,
                decoration: BoxDecoration(
                  color: active
                      ? scheme.primary
                      : scheme.outlineVariant.withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

