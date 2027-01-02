/// Modale d'aperçu et d'exécution locale (sandbox QuickJS) du code
/// **JavaScript pur (ES2022)** généré à la demande par l'IA pour un Use Case
/// ou une Saga ([showPureJsPreviewDialog]).
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:highlight/languages/javascript.dart' as js_lang;
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_schema_dsl/super_schema_dsl.dart';

import '../../models/domain_catalog.dart';
import '../../models/domain_contracts.dart';
import '../../models/usecase_orchestration_spec.dart';
import '../../services/pure_js_sandbox_runner.dart';
import '../../services/spec_forge_controller.dart';
import '../spec_forge_glass.dart';
import 'design_pattern_picker_dialog.dart';

/// Bouton icône **JS** stylisé (fond et bordure ambre) utilisé pour ouvrir
/// la modale d'aperçu JavaScript pur + sandbox QuickJS.
class PureJsPreviewIconButton extends StatelessWidget {
  /// Crée un bouton JS compact avec fond coloré et bordure ambre.
  const PureJsPreviewIconButton({
    required this.onPressed,
    this.tooltip = 'Aperçu JavaScript pur (IA & QuickJS)',
    super.key,
  });

  /// Action déclenchée au clic.
  final VoidCallback? onPressed;

  /// Info-bulle affichée au survol.
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return IconButton(
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      style: IconButton.styleFrom(
        backgroundColor: Colors.amber.withValues(alpha: isDark ? 0.22 : 0.16),
        foregroundColor: isDark ? Colors.amber.shade200 : Colors.amber.shade900,
        side: BorderSide(
          color: Colors.amber.withValues(alpha: isDark ? 0.55 : 0.65),
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      icon: const Icon(Icons.javascript_rounded, size: 22),
      onPressed: onPressed,
    );
  }
}

/// Ouvre la modale d'aperçu JavaScript pur + sandbox QuickJS pour une entrée
/// de la **Couche Domain** (agrégat complet ou fiche unitaire ciblée).
Future<void> showDomainLayerPureJsPreviewDialog(
  BuildContext context, {
  required SpecForgeController controller,
  required FunctionalDomain domain,
  required DomainContracts document,
  required JsonNode entry,
  required String badgeLabel,
  required String title,
  required String subtitle,
  required String prompt,
  String? itemScope,
  JsSandboxExecutor? sandboxExecutor,
}) => showDialog<void>(
  context: context,
  builder: (_) => _PureJsPreviewDialog(
    controller: controller,
    cacheKey: SpecForgeController.pureJsPreviewCacheKeyForDomainLayer(
      domain.id,
      entry.id,
      itemScope: itemScope,
    ),
    artifactCode: badgeLabel,
    artifactName: title,
    artifactSubtitle: subtitle,
    designPatterns: const <AppliedDesignPattern>[],
    streamFactory: () => controller.streamPureJsPreviewForDomainLayer(
      domain: domain,
      document: document,
      entry: entry,
      itemScope: itemScope,
      prompt: prompt,
    ),
    sandboxExecutor: sandboxExecutor ?? QuickJsSandboxRunner(),
  ),
);

/// Ouvre la modale d'aperçu JavaScript pur + sandbox QuickJS pour un
/// [ApplicationUseCaseSpec].
Future<void> showUseCasePureJsPreviewDialog(
  BuildContext context, {
  required SpecForgeController controller,
  required FunctionalDomain domain,
  required ApplicationUseCaseSpec useCase,
  JsSandboxExecutor? sandboxExecutor,
}) => showDialog<void>(
  context: context,
  builder: (_) => _PureJsPreviewDialog(
    controller: controller,
    cacheKey: SpecForgeController.pureJsPreviewCacheKeyForUseCase(
      domain.id,
      useCase.id,
    ),
    artifactCode: useCase.code,
    artifactName: useCase.name,
    artifactSubtitle: useCase.title.isNotEmpty && useCase.title != useCase.name
        ? useCase.title
        : 'Use Case ${useCase.cqrsType.label}',
    designPatterns: useCase.designPatterns,
    streamFactory: () => controller.streamPureJsPreviewForUseCase(
      domain: domain,
      useCase: useCase,
    ),
    sandboxExecutor: sandboxExecutor ?? QuickJsSandboxRunner(),
  ),
);

/// Ouvre la modale d'aperçu JavaScript pur + sandbox QuickJS pour une
/// [OrchestrationSagaSpec].
Future<void> showSagaPureJsPreviewDialog(
  BuildContext context, {
  required SpecForgeController controller,
  required FunctionalDomain domain,
  required OrchestrationSagaSpec saga,
  JsSandboxExecutor? sandboxExecutor,
}) => showDialog<void>(
  context: context,
  builder: (_) => _PureJsPreviewDialog(
    controller: controller,
    cacheKey: SpecForgeController.pureJsPreviewCacheKeyForSaga(
      domain.id,
      saga.id,
    ),
    artifactCode: saga.code,
    artifactName: saga.name,
    artifactSubtitle: saga.title.isNotEmpty && saga.title != saga.name
        ? saga.title
        : 'Saga (${saga.coordinationMode.label})',
    designPatterns: saga.designPatterns,
    streamFactory: () =>
        controller.streamPureJsPreviewForSaga(domain: domain, saga: saga),
    sandboxExecutor: sandboxExecutor ?? QuickJsSandboxRunner(),
  ),
);

class _PureJsPreviewDialog extends StatefulWidget {
  const _PureJsPreviewDialog({
    required this.controller,
    required this.cacheKey,
    required this.artifactCode,
    required this.artifactName,
    required this.artifactSubtitle,
    required this.designPatterns,
    required this.streamFactory,
    required this.sandboxExecutor,
  });

  final SpecForgeController controller;
  final String cacheKey;
  final String artifactCode;
  final String artifactName;
  final String artifactSubtitle;
  final List<AppliedDesignPattern> designPatterns;
  final Stream<String> Function() streamFactory;
  final JsSandboxExecutor sandboxExecutor;

  @override
  State<_PureJsPreviewDialog> createState() => _PureJsPreviewDialogState();
}

class _PureJsPreviewDialogState extends State<_PureJsPreviewDialog> {
  final ValueNotifier<String> _editorErrorNotifier = ValueNotifier<String>('');
  late final CodeEditorConfig _editorConfig;

  String _code = '';
  bool _fromSessionCache = false;
  bool _generating = false;
  bool _running = false;
  String? _aiError;
  JsSandboxExecutionResult? _lastRun;
  StreamSubscription<String>? _aiSubscription;

  @override
  void initState() {
    super.initState();
    final cached = widget.controller.pureJsPreviewOf(widget.cacheKey);
    if (cached != null && cached.trim().isNotEmpty) {
      _code = cached;
      _fromSessionCache = true;
    }

    _editorConfig = CodeEditorConfig(
      mode: js_lang.javascript,
      type: 'javascript',
      getText: () => _code,
      onChange: (String value, CodeEditorConfig _) {
        _code = value;
        widget.controller.setPureJsPreview(widget.cacheKey, value);
      },
      notifError: _editorErrorNotifier,
      useLargeTextViewer: false,
    );

    if (!_fromSessionCache) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(_generateWithAi());
        }
      });
    }
  }

  @override
  void dispose() {
    unawaited(_aiSubscription?.cancel());
    _editorErrorNotifier.dispose();
    super.dispose();
  }

  Future<void> _generateWithAi() async {
    await _aiSubscription?.cancel();
    _aiSubscription = null;
    if (!mounted) return;

    setState(() {
      _generating = true;
      _aiError = null;
      _fromSessionCache = false;
      _lastRun = null;
    });

    final completer = Completer<void>();
    _aiSubscription = widget.streamFactory().listen(
      (chunk) {
        if (!mounted) return;
        setState(() {
          _code = chunk;
        });
        _editorConfig.repaintCode();
      },
      onError: (Object error) {
        if (!mounted) return;
        setState(() {
          _generating = false;
          _aiError = 'Erreur lors de la génération IA : $error';
        });
        if (!completer.isCompleted) completer.complete();
      },
      onDone: () {
        if (!mounted) return;
        setState(() {
          _generating = false;
          if (_code.trim().isEmpty && _aiError == null) {
            _aiError = 'L’IA n’a renvoyé aucun code JavaScript.';
          }
        });
        _editorConfig.repaintCode();
        if (!completer.isCompleted) completer.complete();
      },
      cancelOnError: true,
    );

    await completer.future;
  }

  Future<void> _stopGeneration() async {
    await _aiSubscription?.cancel();
    _aiSubscription = null;
    if (!mounted) return;
    setState(() {
      _generating = false;
    });
  }

  Future<void> _runInSandbox() async {
    if (_running || _generating || _code.trim().isEmpty) return;
    setState(() => _running = true);
    try {
      final result = await widget.sandboxExecutor.execute(_code);
      if (!mounted) return;
      setState(() {
        _lastRun = result;
        _running = false;
      });
    } on Object catch (err) {
      if (!mounted) return;
      setState(() {
        _lastRun = JsSandboxExecutionResult(
          success: false,
          errorMessage: '$err',
        );
        _running = false;
      });
    }
  }

  Future<void> _copyCode() async {
    if (_code.trim().isEmpty) return;
    await Clipboard.setData(ClipboardData(text: _code));
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Code JavaScript copié dans le presse-papiers.'),
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: 2),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final screen = MediaQuery.sizeOf(context);
    final isDark = theme.brightness == Brightness.dark;

    return Dialog(
      key: const ValueKey('pure-js-preview-dialog'),
      insetPadding: const EdgeInsets.all(20),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: SizedBox(
        width: (screen.width * 0.90).clamp(720.0, 1360.0),
        height: (screen.height * 0.88).clamp(520.0, 900.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(theme, colors),
            if (_aiError != null)
              Container(
                key: const ValueKey('js-preview-ai-error'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                color: colors.errorContainer,
                child: Row(
                  spacing: 8,
                  children: [
                    Icon(
                      Icons.error_outline_rounded,
                      size: 18,
                      color: colors.onErrorContainer,
                    ),
                    Expanded(
                      child: Text(
                        _aiError!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onErrorContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, bounds) {
                  final wide = bounds.maxWidth >= 900;
                  final editorPane = _buildEditorPane(theme, colors, isDark);
                  final consolePane = _buildConsolePane(theme, colors, isDark);
                  if (wide) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(flex: 6, child: editorPane),
                        const VerticalDivider(width: 1, thickness: 1),
                        Expanded(flex: 4, child: consolePane),
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(flex: 6, child: editorPane),
                      const Divider(height: 1, thickness: 1),
                      Expanded(flex: 4, child: consolePane),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(ThemeData theme, ColorScheme colors) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: SpecForgeGlass.fill(colors),
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: [
                  Icon(
                    Icons.javascript_rounded,
                    size: 24,
                    color: colors.primary,
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: colors.primaryContainer,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      widget.artifactCode,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colors.onPrimaryContainer,
                      ),
                    ),
                  ),
                  Flexible(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 320),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'JavaScript pur — ${widget.artifactName}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            widget.artifactSubtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_fromSessionCache && !_generating)
                    Container(
                      key: const ValueKey('js-preview-cache-badge'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'Cache session',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  if (_generating)
                    Row(
                      key: const ValueKey('js-preview-generating-indicator'),
                      mainAxisSize: MainAxisSize.min,
                      spacing: 6,
                      children: [
                        const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        Text(
                          'Génération IA…',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.primary,
                            fontWeight: FontWeight.w600,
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
                  FilledButton.icon(
                    key: const ValueKey('js-preview-run-btn'),
                    onPressed: _generating || _running || _code.trim().isEmpty
                        ? null
                        : () => unawaited(_runInSandbox()),
                    icon: _running
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.play_arrow_rounded, size: 18),
                    label: const Text('Exécuter (QuickJS)'),
                  ),
                  if (_generating)
                    OutlinedButton.icon(
                      key: const ValueKey('js-preview-stop-btn'),
                      onPressed: () => unawaited(_stopGeneration()),
                      icon: const Icon(Icons.stop_rounded, size: 16),
                      label: const Text('Arrêter'),
                    )
                  else
                    OutlinedButton.icon(
                      key: const ValueKey('js-preview-regenerate-btn'),
                      onPressed: () => unawaited(_generateWithAi()),
                      icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                      label: const Text('Régénérer avec l’IA'),
                    ),
                  OutlinedButton.icon(
                    key: const ValueKey('js-preview-copy-btn'),
                    onPressed: _code.trim().isEmpty
                        ? null
                        : () => unawaited(_copyCode()),
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    label: const Text('Copier'),
                  ),
                  IconButton(
                    key: const ValueKey('js-preview-close-btn'),
                    tooltip: 'Fermer',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ],
          ),
          if (widget.designPatterns.isNotEmpty)
            Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Design Patterns :',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                for (final item in widget.designPatterns)
                  () {
                    final (bg, fg) = designPatternCategoryColors(
                      item.pattern.category,
                      colors,
                    );
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: bg,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        item.rationale.trim().isEmpty
                            ? item.pattern.label
                            : '${item.pattern.label} — ${item.rationale.trim()}',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: fg,
                        ),
                      ),
                    );
                  }(),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildEditorPane(ThemeData theme, ColorScheme colors, bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: SpecForgeGlass.fill(colors),
            border: Border(
              bottom: BorderSide(
                color: colors.outlineVariant.withValues(alpha: 0.7),
              ),
            ),
          ),
          child: Row(
            children: [
              Icon(Icons.code_rounded, size: 15, color: colors.primary),
              const SizedBox(width: 6),
              Text(
                'JavaScript pur (ES2022 · modifiable)',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              Text(
                '${_code.isEmpty ? 0 : _code.split('\n').length} ligne(s)',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: _generating && _code.isEmpty
              ? const Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 12,
                    children: [
                      CircularProgressIndicator(),
                      Text('Génération du code JavaScript pur par l’IA…'),
                    ],
                  ),
                )
              : Container(
                  color: isDark
                      ? const Color(0xFF0D1117)
                      : SpecForgeGlass.fill(colors),
                  padding: const EdgeInsets.all(8),
                  child: CodeEditor(
                    key: ValueKey('js-preview-code-editor-${widget.cacheKey}'),
                    config: _editorConfig,
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildConsolePane(ThemeData theme, ColorScheme colors, bool isDark) {
    final run = _lastRun;
    return Column(
      key: const ValueKey('js-preview-console-pane'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: SpecForgeGlass.fill(colors),
            border: Border(
              bottom: BorderSide(
                color: colors.outlineVariant.withValues(alpha: 0.7),
              ),
            ),
          ),
          child: Row(
            spacing: 8,
            children: [
              Icon(Icons.terminal_rounded, size: 15, color: colors.primary),
              Text(
                'Console QuickJS',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (run != null)
                Container(
                  key: const ValueKey('js-preview-console-status'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: run.success
                        ? Colors.green.withValues(alpha: isDark ? 0.24 : 0.14)
                        : colors.errorContainer,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '${run.success ? 'OK' : 'Erreur'} · ${run.durationMs} ms',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: run.success
                          ? (isDark
                                ? Colors.green.shade200
                                : Colors.green.shade800)
                          : colors.onErrorContainer,
                    ),
                  ),
                ),
              const Spacer(),
              if (run != null)
                TextButton.icon(
                  key: const ValueKey('js-preview-clear-console-btn'),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () => setState(() => _lastRun = null),
                  icon: const Icon(Icons.cleaning_services_outlined, size: 14),
                  label: const Text('Effacer'),
                ),
            ],
          ),
        ),
        Expanded(
          child: Container(
            color: isDark
                ? const Color(0xFF0B1120)
                : SpecForgeGlass.fill(colors),
            child: run == null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text(
                        'Cliquez sur « Exécuter (QuickJS) » pour lancer ce code JavaScript pur dans la sandbox locale.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  )
                : SelectionArea(
                    child: ListView(
                      padding: const EdgeInsets.all(12),
                      children: [
                        if (run.logs.isEmpty &&
                            run.returnValue == null &&
                            run.errorMessage == null)
                          Text(
                            '(Aucune sortie console)',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontStyle: FontStyle.italic,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        for (var i = 0; i < run.logs.length; i++)
                          _buildConsoleLogRow(
                            theme,
                            colors,
                            isDark,
                            run.logs[i],
                          ),
                        if (run.returnValue != null)
                          Container(
                            margin: const EdgeInsets.only(top: 8),
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: colors.primaryContainer.withValues(
                                alpha: 0.35,
                              ),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: colors.primary.withValues(alpha: 0.4),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 4,
                              children: [
                                Text(
                                  'Valeur retournée',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: colors.primary,
                                  ),
                                ),
                                Text(
                                  run.returnValue!,
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 12,
                                    height: 1.4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if (run.errorMessage != null)
                          Container(
                            key: const ValueKey('js-preview-console-error'),
                            margin: const EdgeInsets.only(top: 8),
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: colors.errorContainer.withValues(
                                alpha: 0.55,
                              ),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: colors.error.withValues(alpha: 0.6),
                              ),
                            ),
                            child: Text(
                              run.errorMessage!,
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 12,
                                height: 1.4,
                                color: colors.onErrorContainer,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildConsoleLogRow(
    ThemeData theme,
    ColorScheme colors,
    bool isDark,
    JsConsoleEntry entry,
  ) {
    final (badgeBg, badgeFg) = switch (entry.level) {
      JsConsoleLevel.log => (
        colors.surfaceContainerHighest,
        colors.onSurfaceVariant,
      ),
      JsConsoleLevel.info => (
        Colors.blue.withValues(alpha: isDark ? 0.25 : 0.14),
        isDark ? Colors.blue.shade200 : Colors.blue.shade800,
      ),
      JsConsoleLevel.warn => (
        Colors.amber.withValues(alpha: isDark ? 0.25 : 0.18),
        isDark ? Colors.amber.shade200 : Colors.orange.shade900,
      ),
      JsConsoleLevel.error => (colors.errorContainer, colors.onErrorContainer),
    };

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(
              color: badgeBg,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              entry.level.badgeLabel,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: badgeFg,
              ),
            ),
          ),
          Expanded(
            child: Text(
              entry.message,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 12,
                height: 1.4,
                color: entry.level == JsConsoleLevel.error
                    ? colors.error
                    : colors.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
