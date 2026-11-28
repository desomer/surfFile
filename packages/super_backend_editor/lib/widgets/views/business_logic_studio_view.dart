/// Atelier d'édition et de test interactif des scripts métier JavaScript QuickJS
/// ([BusinessLogicStudioView]) : catalogue des invariants de modèles, Use Cases
/// CQRS et Sagas, éditeur monospace, exécution avec `ctx.input` et console du
/// bus d'événements du domaine.
library;

import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:super_backend/super_backend.dart';

import '../../models/backend_domain_project.dart';
import '../../models/backend_overlay_config.dart';
import '../../services/runtime/backend_quickjs_engine.dart';

const JsonEncoder _prettyJson = JsonEncoder.withIndent('  ');

String _normalizeRelPath(String raw) =>
    raw.trim().replaceAll('\\', '/').replaceFirst(RegExp(r'^/+'), '');

String _twoDigits(int v) => v.toString().padLeft(2, '0');

String _formatTime(DateTime dt) {
  final local = dt.toLocal();
  return '${_twoDigits(local.hour)}:${_twoDigits(local.minute)}:${_twoDigits(local.second)}';
}

Map<String, Object?> _sampleFromJsonSchema(Map<String, Object?> schema) {
  final props = schema['properties'];
  if (props is! Map || props.isEmpty) return const <String, Object?>{};
  final out = <String, Object?>{};
  for (final entry in props.entries) {
    final key = '${entry.key}';
    final prop = entry.value;
    if (prop is! Map) {
      out[key] = 'sample';
      continue;
    }
    final enumVals = prop['enum'];
    if (enumVals is List && enumVals.isNotEmpty) {
      out[key] = enumVals.first;
      continue;
    }
    final rawType = prop['type'];
    final type = rawType is List
        ? rawType.whereType<String>().firstWhere(
            (t) => t != 'null',
            orElse: () => 'string',
          )
        : (rawType as String? ?? 'string');
    out[key] = switch (type) {
      'integer' => 1,
      'number' => 10.0,
      'boolean' => true,
      'array' => const <Object?>[],
      'object' => _sampleFromJsonSchema(<String, Object?>{
        for (final e in prop.entries) '${e.key}': e.value,
      }),
      _ =>
        prop['format'] == 'date-time' ? '2026-01-15T10:00:00Z' : 'sample-$key',
    };
  }
  return out;
}

class _LogicCatalogTarget {
  const _LogicCatalogTarget({
    required this.section,
    required this.scriptPath,
    required this.title,
    required this.subtitle,
    required this.defaultOperation,
    required this.binding,
    required this.starterBuilder,
    required this.sampleInput,
    required this.hasBoundOverlayEntry,
  });

  final String section;
  final String scriptPath;
  final String title;
  final String subtitle;
  final String defaultOperation;
  final BackendScriptBinding binding;
  final String Function() starterBuilder;
  final Map<String, Object?> sampleInput;
  final bool hasBoundOverlayEntry;
}

/// Studio interactif en trois volets pour éditer, générer et tester les scripts
/// JavaScript QuickJS rattachés au domaine métier.
class BusinessLogicStudioView extends StatefulWidget {
  /// Crée la vue Business Logic Studio pour [project] et [quickJsEngine].
  const BusinessLogicStudioView({
    required this.project,
    required this.quickJsEngine,
    this.initialSelectedScriptPath,
    this.onLoadScript,
    this.onSaveScript,
    this.onUpsertScriptBinding,
    super.key,
  });

  /// Projet de domaine complet courant (couche Design et surcouche Backend).
  final BackendDomainProject project;

  /// Moteur d'exécution QuickJS et bus inspectable d'événements du domaine.
  final BackendQuickJsEngine quickJsEngine;

  /// Chemin relatif sous `scripts/` sélectionné à l'ouverture.
  final String? initialSelectedScriptPath;

  /// Callback optionnel chargeant le code source d'un script depuis l'espace de travail.
  final Future<String?> Function(String scriptPath)? onLoadScript;

  /// Callback optionnel enregistrant le code source d'un script sur disque.
  final Future<void> Function(String scriptPath, String jsSource)? onSaveScript;

  /// Callback optionnel créant ou mettant à jour une [BackendScriptBinding] dans l'overlay.
  final Future<void> Function(
    BackendScriptBinding binding, {
    String? initialJsSource,
  })?
  onUpsertScriptBinding;

  @override
  State<BusinessLogicStudioView> createState() =>
      _BusinessLogicStudioViewState();
}

class _BusinessLogicStudioViewState extends State<BusinessLogicStudioView> {
  late final TextEditingController _codeController;
  late final TextEditingController _inputController;

  String? _selectedScriptPath;
  bool _loadingScript = false;
  bool _savingScript = false;
  bool _runningScript = false;
  bool _isDirty = false;
  bool _suppressDirtyTracking = false;
  int _loadToken = 0;

  BackendScriptExecutionResult? _lastResult;
  String? _assertionError;
  String? _runtimeError;
  String? _statusNotice;

  List<_LogicCatalogTarget> _buildCatalogTargets() {
    final spec = widget.project.designSpec;
    final overlay = widget.project.overlay;
    final items = <_LogicCatalogTarget>[];
    final coveredPaths = <String>{};

    BackendScriptBinding? findBinding(
      BackendScriptTargetKind kind,
      String targetId,
    ) {
      for (final s in overlay.scripts) {
        if (s.targetKind == kind && s.targetId == targetId) return s;
      }
      return null;
    }

    for (final model in spec.models) {
      final existing = findBinding(
        BackendScriptTargetKind.modelInvariant,
        model.entryId,
      );
      final col = overlay.findCollectionForContract(model.entryId);
      final rawPath =
          existing?.scriptPath ??
          col?.invariantScriptPath ??
          'invariants/${model.entryId}.js';
      final path = _normalizeRelPath(rawPath);
      coveredPaths.add(path);
      final binding =
          existing ??
          BackendScriptBinding(
            id: 'script_inv_${model.entryId}',
            targetKind: BackendScriptTargetKind.modelInvariant,
            targetId: model.entryId,
            label: 'Invariants ${model.effectiveLabel}',
            scriptPath: path,
          );
      items.add(
        _LogicCatalogTarget(
          section: 'Invariants de Modèles',
          scriptPath: path,
          title: model.effectiveLabel,
          subtitle: '${model.technicalName} • ${model.invariants.length} inv.',
          defaultOperation: 'create',
          binding: binding,
          starterBuilder: () =>
              BackendQuickJsTemplates.starterForModelInvariant(model),
          sampleInput: widget.quickJsEngine.backendService.generateSampleEntity(
            model,
          ),
          hasBoundOverlayEntry:
              existing != null || col?.invariantScriptPath != null,
        ),
      );
    }

    for (final uc in spec.useCases) {
      final existing = findBinding(BackendScriptTargetKind.useCase, uc.id);
      final linkedEp = overlay.endpoints
          .where((e) => e.useCaseId == uc.id)
          .firstOrNull;
      final path = _normalizeRelPath(
        existing?.scriptPath ??
            linkedEp?.handlerScriptPath ??
            'usecases/${uc.id}.js',
      );
      coveredPaths.add(path);
      String? targetCollectionName;
      if (linkedEp?.collectionId != null) {
        targetCollectionName = overlay
            .findCollectionById(linkedEp!.collectionId!)
            ?.collectionName;
      } else if (uc.targetAggregate.trim().isNotEmpty) {
        final contract = spec.findContractByTechnicalName(uc.targetAggregate);
        if (contract != null) {
          targetCollectionName = overlay
              .findCollectionForContract(contract.entryId)
              ?.collectionName;
        }
      }
      final binding =
          existing ??
          BackendScriptBinding(
            id: 'script_uc_${uc.id}',
            targetKind: BackendScriptTargetKind.useCase,
            targetId: uc.id,
            label: '${uc.code} — ${uc.effectiveTitle}',
            scriptPath: path,
          );
      items.add(
        _LogicCatalogTarget(
          section: 'Use Cases CQRS',
          scriptPath: path,
          title: '${uc.code} — ${uc.effectiveTitle}',
          subtitle: '${uc.cqrsType.toUpperCase()} • $path',
          defaultOperation: uc.isQuery ? 'query' : 'command',
          binding: binding,
          starterBuilder: () => BackendQuickJsTemplates.starterForUseCase(
            uc,
            targetCollectionName: targetCollectionName,
          ),
          sampleInput: _sampleFromJsonSchema(uc.inputJsonSchema),
          hasBoundOverlayEntry:
              existing != null || linkedEp?.handlerScriptPath != null,
        ),
      );
    }

    for (final saga in spec.sagas) {
      final existing = findBinding(BackendScriptTargetKind.saga, saga.id);
      final path = _normalizeRelPath(
        existing?.scriptPath ?? 'sagas/${saga.id}.js',
      );
      coveredPaths.add(path);
      final displayTitle = saga.title.trim().isNotEmpty
          ? saga.title.trim()
          : saga.name;
      final binding =
          existing ??
          BackendScriptBinding(
            id: 'script_saga_${saga.id}',
            targetKind: BackendScriptTargetKind.saga,
            targetId: saga.id,
            label: '${saga.code} — $displayTitle',
            scriptPath: path,
          );
      items.add(
        _LogicCatalogTarget(
          section: 'Sagas',
          scriptPath: path,
          title: '${saga.code} — $displayTitle',
          subtitle: '${saga.coordinationMode} • ${saga.steps.length} étape(s)',
          defaultOperation: 'saga',
          binding: binding,
          starterBuilder: () => BackendQuickJsTemplates.starterForSaga(saga),
          sampleInput: <String, Object?>{
            'triggerEvent': saga.triggerEvent.trim().isNotEmpty
                ? saga.triggerEvent.trim()
                : 'ManualTrigger',
            'correlationId': 'corr-001',
          },
          hasBoundOverlayEntry: existing != null,
        ),
      );
    }

    for (final extra in overlay.scripts) {
      final path = _normalizeRelPath(extra.scriptPath);
      if (!coveredPaths.add(path)) continue;
      items.add(
        _LogicCatalogTarget(
          section: 'Scripts additionnels',
          scriptPath: path,
          title: extra.label,
          subtitle: '${extra.targetKind.label} • $path',
          defaultOperation: extra.targetKind.name,
          binding: extra,
          starterBuilder: () =>
              '// Script personnalisé : ${extra.label}\n'
              'export default function handle(ctx) {\n'
              '  return { ok: true, input: ctx.input };\n'
              '}\n',
          sampleInput: const <String, Object?>{},
          hasBoundOverlayEntry: true,
        ),
      );
    }

    return items;
  }

  _LogicCatalogTarget? _findSelectedTarget(List<_LogicCatalogTarget> targets) {
    if (targets.isEmpty) return null;
    final sel = _selectedScriptPath;
    if (sel != null) {
      for (final item in targets) {
        if (item.scriptPath == sel) return item;
      }
    }
    return targets.first;
  }

  @override
  void initState() {
    super.initState();
    _codeController = TextEditingController();
    _inputController = TextEditingController(text: '{}');
    _codeController.addListener(() {
      if (!_suppressDirtyTracking && !_isDirty) {
        setState(() => _isDirty = true);
      }
    });
    widget.quickJsEngine.updateProject(
      widget.project,
      localSecretValues: widget.project.localSecretValues,
    );
    final targets = _buildCatalogTargets();
    final initialNorm = widget.initialSelectedScriptPath != null
        ? _normalizeRelPath(widget.initialSelectedScriptPath!)
        : null;
    final initialTarget = initialNorm != null
        ? targets.where((t) => t.scriptPath == initialNorm).firstOrNull ??
              targets.firstOrNull
        : targets.firstOrNull;
    if (initialTarget != null) {
      _selectedScriptPath = initialTarget.scriptPath;
      unawaited(_selectAndLoadTarget(initialTarget));
    }
  }

  @override
  void didUpdateWidget(covariant BusinessLogicStudioView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.project != widget.project ||
        oldWidget.quickJsEngine != widget.quickJsEngine) {
      widget.quickJsEngine.updateProject(
        widget.project,
        localSecretValues: widget.project.localSecretValues,
      );
    }
    final domainChanged =
        oldWidget.project.domainCode != widget.project.domainCode;
    final initPathChanged =
        oldWidget.initialSelectedScriptPath !=
            widget.initialSelectedScriptPath &&
        widget.initialSelectedScriptPath != null;
    if (domainChanged || initPathChanged) {
      final targets = _buildCatalogTargets();
      final desired = widget.initialSelectedScriptPath != null
          ? _normalizeRelPath(widget.initialSelectedScriptPath!)
          : null;
      final next = desired != null
          ? targets.where((t) => t.scriptPath == desired).firstOrNull ??
                targets.firstOrNull
          : targets.firstOrNull;
      if (next != null) {
        unawaited(_selectAndLoadTarget(next));
      }
    }
  }

  @override
  void dispose() {
    _codeController.dispose();
    _inputController.dispose();
    super.dispose();
  }

  void _setEditorCode(String code, {required bool dirty}) {
    _suppressDirtyTracking = true;
    _codeController.text = code;
    _suppressDirtyTracking = false;
    _isDirty = dirty;
  }

  Future<void> _selectAndLoadTarget(_LogicCatalogTarget target) async {
    final token = ++_loadToken;
    setState(() {
      _selectedScriptPath = target.scriptPath;
      _loadingScript = true;
      _lastResult = null;
      _assertionError = null;
      _runtimeError = null;
      _statusNotice = null;
      _inputController.text = _prettyJson.convert(target.sampleInput);
    });

    String? loaded;
    try {
      if (widget.onLoadScript != null) {
        loaded = await widget.onLoadScript!(target.scriptPath);
      }
      loaded ??= await widget.quickJsEngine.readScriptSource(target.scriptPath);
    } on Object catch (error) {
      if (!mounted || token != _loadToken) return;
      setState(() {
        _loadingScript = false;
        _runtimeError = 'Erreur de chargement du script : $error';
      });
      return;
    }

    if (!mounted || token != _loadToken) return;
    final hasExisting = loaded != null && loaded.trim().isNotEmpty;
    final effectiveCode = hasExisting ? loaded : target.starterBuilder();
    setState(() {
      _loadingScript = false;
      _setEditorCode(effectiveCode, dirty: !hasExisting);
      if (!hasExisting) {
        _statusNotice = 'Squelette DDD généré pour « ${target.scriptPath} ».';
      }
    });
  }

  void _generateStarter(_LogicCatalogTarget? target) {
    if (target == null) return;
    setState(() {
      _setEditorCode(target.starterBuilder(), dirty: true);
      _statusNotice = 'Squelette DDD régénéré.';
      _assertionError = null;
      _runtimeError = null;
    });
  }

  Future<void> _saveCurrentScript(_LogicCatalogTarget? target) async {
    if (target == null || _savingScript) return;
    final code = _codeController.text;
    setState(() {
      _savingScript = true;
      _runtimeError = null;
      _statusNotice = null;
    });
    try {
      widget.quickJsEngine.setInMemoryScript(target.scriptPath, code);
      if (widget.onSaveScript != null) {
        await widget.onSaveScript!(target.scriptPath, code);
      }
      if (widget.onUpsertScriptBinding != null) {
        await widget.onUpsertScriptBinding!(
          target.binding,
          initialJsSource: code,
        );
      }
      if (!mounted) return;
      setState(() {
        _savingScript = false;
        _isDirty = false;
        _statusNotice = 'Script enregistré : scripts/${target.scriptPath}';
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _savingScript = false;
        _runtimeError = 'Échec de sauvegarde : $error';
      });
    }
  }

  Future<void> _runCurrentScript(_LogicCatalogTarget? target) async {
    if (target == null || _runningScript) return;
    final rawInput = _inputController.text.trim();
    final Object? decodedInput;
    try {
      decodedInput = rawInput.isEmpty
          ? const <String, Object?>{}
          : jsonDecode(rawInput);
    } on FormatException catch (error) {
      setState(() {
        _lastResult = null;
        _assertionError = null;
        _runtimeError = 'JSON ctx.input invalide : ${error.message}';
      });
      return;
    }

    setState(() {
      _runningScript = true;
      _lastResult = null;
      _assertionError = null;
      _runtimeError = null;
    });

    final code = _codeController.text;
    widget.quickJsEngine.setInMemoryScript(target.scriptPath, code);

    try {
      final res = await widget.quickJsEngine.executeScript(
        code,
        context: BackendScriptExecutionContext(
          input: decodedInput,
          operation: target.defaultOperation,
          scriptPath: target.scriptPath,
          sourceKind: target.binding.targetKind.name,
        ),
      );
      if (!mounted) return;
      setState(() {
        _runningScript = false;
        _lastResult = res;
      });
    } on BackendScriptAssertionException catch (error) {
      if (!mounted) return;
      setState(() {
        _runningScript = false;
        _assertionError = error.message;
      });
    } on SuperBackendException catch (error) {
      if (!mounted) return;
      setState(() {
        _runningScript = false;
        _runtimeError = '[${error.code}] ${error.message}';
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _runningScript = false;
        _runtimeError = error.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final targets = _buildCatalogTargets();
    final selected = _findSelectedTarget(targets);

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth;
        if (maxWidth < 560) {
          return SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                SizedBox(
                  height: 250,
                  child: _buildLeftCatalogPane(context, targets, selected),
                ),
                const Divider(height: 1),
                SizedBox(
                  height: 360,
                  child: _buildCenterEditorPane(context, selected),
                ),
                const Divider(height: 1),
                SizedBox(height: 420, child: _buildRightConsolePane(context)),
              ],
            ),
          );
        }

        final leftWidth = maxWidth >= 1040
            ? 280.0
            : (maxWidth * 0.27).clamp(175.0, 280.0);
        final rightWidth = maxWidth >= 1040
            ? 360.0
            : (maxWidth * 0.35).clamp(220.0, 360.0);

        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            SizedBox(
              width: leftWidth,
              child: _buildLeftCatalogPane(context, targets, selected),
            ),
            const VerticalDivider(width: 1),
            Expanded(child: _buildCenterEditorPane(context, selected)),
            const VerticalDivider(width: 1),
            SizedBox(width: rightWidth, child: _buildRightConsolePane(context)),
          ],
        );
      },
    );
  }

  Widget _buildLeftCatalogPane(
    BuildContext context,
    List<_LogicCatalogTarget> targets,
    _LogicCatalogTarget? selected,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    const sections = <String>[
      'Invariants de Modèles',
      'Use Cases CQRS',
      'Sagas',
      'Scripts additionnels',
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
          child: Text(
            'Catalogue QuickJS (${targets.length})',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: targets.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      'Aucun modèle, Use Case ou Saga disponible.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  children: <Widget>[
                    for (final section in sections) ...[
                      if (section != 'Scripts additionnels' ||
                          targets.any((t) => t.section == section)) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
                          child: Text(
                            section,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        for (final item in targets.where(
                          (t) => t.section == section,
                        ))
                          ListTile(
                            dense: true,
                            selected: item.scriptPath == selected?.scriptPath,
                            selectedTileColor: colors.primaryContainer
                                .withValues(alpha: 0.45),
                            title: Text(
                              item.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              item.subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 11.5,
                              ),
                            ),
                            trailing: item.hasBoundOverlayEntry
                                ? Icon(
                                    Icons.check_circle_rounded,
                                    size: 16,
                                    color: colors.primary,
                                  )
                                : null,
                            onTap: () => _selectAndLoadTarget(item),
                          ),
                      ],
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildCenterEditorPane(
    BuildContext context,
    _LogicCatalogTarget? selected,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  selected != null
                      ? 'scripts/${selected.scriptPath}${_isDirty ? ' *' : ''}'
                      : 'Aucun script sélectionné',
                  style: const TextStyle(fontFamily: 'Consolas', fontSize: 12),
                ),
              ),
              OutlinedButton.icon(
                key: const ValueKey('logic-generate-starter-btn'),
                onPressed: selected == null
                    ? null
                    : () => _generateStarter(selected),
                icon: const Icon(Icons.auto_fix_high_rounded, size: 16),
                label: const Text('Générer squelette DDD'),
              ),
              OutlinedButton.icon(
                key: const ValueKey('logic-save-script-btn'),
                onPressed: (selected == null || _savingScript)
                    ? null
                    : () => _saveCurrentScript(selected),
                icon: const Icon(Icons.save_outlined, size: 16),
                label: const Text('Enregistrer'),
              ),
              FilledButton.icon(
                key: const ValueKey('logic-run-script-btn'),
                onPressed: (selected == null || _runningScript)
                    ? null
                    : () => _runCurrentScript(selected),
                icon: const Icon(Icons.play_arrow_rounded, size: 18),
                label: const Text('Tester le script'),
              ),
            ],
          ),
        ),
        if (_statusNotice != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            color: colors.primaryContainer.withValues(alpha: 0.4),
            child: Text(
              _statusNotice!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onPrimaryContainer,
              ),
            ),
          ),
        const Divider(height: 1),
        Expanded(
          child: _loadingScript
              ? const Center(child: CircularProgressIndicator())
              : Padding(
                  padding: const EdgeInsets.all(12),
                  child: TextField(
                    key: const ValueKey('logic-code-editor'),
                    controller: _codeController,
                    enabled: selected != null,
                    expands: true,
                    maxLines: null,
                    minLines: null,
                    textAlignVertical: TextAlignVertical.top,
                    style: const TextStyle(
                      fontFamily: 'Consolas',
                      fontSize: 13,
                      height: 1.45,
                    ),
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.all(12),
                      hintText: 'export default function handle(ctx) { ... }',
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildRightConsolePane(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return ListenableBuilder(
      listenable: widget.quickJsEngine,
      builder: (context, _) {
        final events = widget.quickJsEngine.eventLog.reversed.toList(
          growable: false,
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Expanded(
              flex: 6,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Text(
                      'Entrée de test (ctx.input)',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      key: const ValueKey('logic-test-input-field'),
                      controller: _inputController,
                      minLines: 4,
                      maxLines: 6,
                      style: const TextStyle(
                        fontFamily: 'Consolas',
                        fontSize: 12,
                      ),
                      decoration: const InputDecoration(
                        isDense: true,
                        border: OutlineInputBorder(),
                        hintText: '{ "amount": 100 }',
                      ),
                    ),
                    const SizedBox(height: 12),
                    _buildExecutionResultCard(theme, colors),
                  ],
                ),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 6),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      'Bus d’Événements du Domaine (${events.length})',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    key: const ValueKey('logic-clear-events-btn'),
                    onPressed: events.isEmpty
                        ? null
                        : widget.quickJsEngine.clearEventLog,
                    icon: const Icon(Icons.delete_sweep_outlined, size: 16),
                    label: const Text('Vider'),
                  ),
                ],
              ),
            ),
            Expanded(
              flex: 5,
              child: events.isEmpty
                  ? Center(
                      child: Text(
                        'Aucun événement métier émis.',
                        style: theme.textTheme.bodySmall,
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                      itemCount: events.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final ev = events[index];
                        return Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: colors.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: colors.outlineVariant),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Row(
                                children: <Widget>[
                                  Expanded(
                                    child: Text(
                                      ev.name,
                                      style: theme.textTheme.labelMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                            color: colors.primary,
                                          ),
                                    ),
                                  ),
                                  Text(
                                    _formatTime(ev.emittedAt),
                                    style: theme.textTheme.labelSmall,
                                  ),
                                ],
                              ),
                              if (ev.sourceScriptPath != null)
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Text(
                                    ev.sourceScriptPath!,
                                    style: const TextStyle(
                                      fontFamily: 'Consolas',
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
                              const SizedBox(height: 4),
                              SelectableText(
                                _prettyJson.convert(ev.payload),
                                style: const TextStyle(
                                  fontFamily: 'Consolas',
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildExecutionResultCard(ThemeData theme, ColorScheme colors) {
    if (_assertionError != null) {
      return Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.orange.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.orange),
        ),
        child: Text(
          'Assertion métier violée (422) : $_assertionError',
          style: theme.textTheme.bodySmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
      );
    }
    if (_runtimeError != null) {
      return Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: colors.errorContainer,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          _runtimeError!,
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onErrorContainer,
          ),
        ),
      );
    }
    final res = _lastResult;
    if (res == null) {
      return Text(
        'Cliquez sur « Tester le script » pour évaluer le handler.',
        style: theme.textTheme.bodySmall,
      );
    }
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            'Résultat (${res.durationMs} ms)',
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: Colors.green,
            ),
          ),
          const SizedBox(height: 6),
          SelectableText(
            _prettyJson.convert(res.output),
            style: const TextStyle(fontFamily: 'Consolas', fontSize: 12),
          ),
          if (res.consoleLogs.isNotEmpty) ...[
            const Divider(height: 14),
            Text(
              'Console (${res.consoleLogs.length}) :\n${res.consoleLogs.join('\n')}',
              style: const TextStyle(fontFamily: 'Consolas', fontSize: 11.5),
            ),
          ],
        ],
      ),
    );
  }
}
