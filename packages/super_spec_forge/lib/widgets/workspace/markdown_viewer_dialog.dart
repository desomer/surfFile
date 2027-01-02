/// Visualisateur Markdown avancé intégré (`webview_flutter` / WebView2) avec support
/// Mermaid, Sommaire (TOC), Highlight.js, KaTeX, résumé IA configurable,
/// ouverture navigateur et export HTML/PDF ([showSpecMarkdownViewerDialog]).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:markdown_widget/markdown_widget.dart' as mdw;
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:webview_flutter/webview_flutter.dart' as wf;
import 'package:webview_flutter_windows/webview_flutter_windows.dart' as winwv;

import '../../ai/markdown_summary_ai.dart';
import '../../ai/spec_ai_service.dart';
import '../../models/spec_forge_prism.dart';
import '../../models/spec_forge_stage.dart';
import '../../services/exporters/spec_markdown_html_builder.dart';
import '../dialog_controllers.dart';
import '../form_dialog.dart';
import '../spec_forge_glass.dart';
import '../spec_forge_prism_scope.dart';
import 'markdown_summary_config_dialog.dart';

/// Signature permettant d'ouvrir le fichier HTML généré dans un navigateur externe.
typedef SpecMarkdownBrowserLauncher = Future<void> Function(File htmlFile);

/// Signature optionnelle permettant d'injecter la surface de rendu WebView (utile en test).
typedef SpecMarkdownViewerSurfaceBuilder = Widget Function(
  BuildContext context,
  File htmlFile,
  void Function(Future<void> Function(String js) runner) registerJsRunner,
);

/// Ouvre [htmlFile] dans le navigateur système par défaut.
Future<void> openHtmlFileInSystemBrowser(File htmlFile) async {
  if (Platform.isWindows) {
    await Process.start('cmd', [
      '/c',
      'start',
      '',
      htmlFile.path,
    ], runInShell: false);
    return;
  }
  if (Platform.isMacOS) {
    await Process.start('open', [htmlFile.path]);
    return;
  }
  await Process.start('xdg-open', [htmlFile.path]);
}

/// Génère et écrit un fichier `.html` autonome (100 % hors-ligne) pour [markdown].
Future<File> writeStandaloneMarkdownHtmlFile({
  required String markdown,
  required String title,
  String filenameStem = 'cahier_des_charges',
  Directory? targetDirectory,
  bool darkMode = false,
  bool showToc = true,
}) async {
  final assets = await SpecMarkdownHtmlBuilder.loadAssets();
  final html = SpecMarkdownHtmlBuilder.buildHtml(
    markdown: markdown,
    title: title,
    assets: assets,
    darkMode: darkMode,
    showToc: showToc,
  );
  final sep = Platform.pathSeparator;
  final dir =
      targetDirectory ??
      Directory('${Directory.systemTemp.path}${sep}super_spec_forge_md');
  await dir.create(recursive: true);
  final safeStem = filenameStem
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9_-]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
  final file = File(
    '${dir.path}$sep${safeStem.isEmpty ? 'document' : safeStem}.html',
  );
  await file.writeAsString(html, flush: true);
  return file;
}

/// Ouvre la fenêtre modale de visualisation Markdown avancée (Mermaid, TOC, KaTeX, Highlight.js).
Future<void> showSpecMarkdownViewerDialog(
  BuildContext context, {
  required String markdown,
  required String title,
  String filenameStem = 'cahier_des_charges',
  Directory? exportDirectory,
  SpecMarkdownBrowserLauncher? openInBrowser,
  SpecMarkdownViewerSurfaceBuilder? surfaceBuilder,
  SpecAiService? aiService,
  SpecForgePrism? initialPrism,
  bool initialShowToc = true,
  bool initialFullscreen = false,
  MarkdownSummaryOptions? autoStartSummaryOptions,
  VibeAiSpeedMode summarySpeedMode = VibeAiSpeedMode.fast,
  String? summarySystemInstructionOverride,
  String summaryDialogTitle = 'Résumer le document',
  String summaryGenerateButtonLabel = 'Générer le résumé',
  String summaryProgressTitle = 'Génération du résumé en cours…',
  String summaryProgressSubtitle = 'Analyse du document et rédaction du résumé…',
}) {
  // Résoudre les scopes sur le contexte appelant avant l'ouverture dans
  // l'Overlay racine afin d'hériter du fournisseur IA et du prisme actifs.
  final resolvedAiService = aiService ?? SpecAiServiceScope.maybeOf(context);
  final resolvedPrism = initialPrism ?? SpecForgePrismScope.maybeOf(context);
  return showDialog<void>(
    context: context,
    builder: (_) => _SpecMarkdownViewerDialog(
      markdown: markdown,
      title: title,
      filenameStem: filenameStem,
      exportDirectory: exportDirectory,
      openInBrowser: openInBrowser,
      surfaceBuilder: surfaceBuilder,
      aiService: resolvedAiService,
      initialPrism: resolvedPrism,
      initialShowToc: initialShowToc,
      initialFullscreen: initialFullscreen,
      autoStartSummaryOptions: autoStartSummaryOptions,
      summarySpeedMode: summarySpeedMode,
      summarySystemInstructionOverride: summarySystemInstructionOverride,
      summaryDialogTitle: summaryDialogTitle,
      summaryGenerateButtonLabel: summaryGenerateButtonLabel,
      summaryProgressTitle: summaryProgressTitle,
      summaryProgressSubtitle: summaryProgressSubtitle,
    ),
  );
}

class _SpecMarkdownViewerDialog extends StatefulWidget {
  const _SpecMarkdownViewerDialog({
    required this.markdown,
    required this.title,
    required this.filenameStem,
    this.exportDirectory,
    this.openInBrowser,
    this.surfaceBuilder,
    this.aiService,
    this.initialPrism,
    this.initialShowToc = true,
    this.initialFullscreen = false,
    this.autoStartSummaryOptions,
    this.summarySpeedMode = VibeAiSpeedMode.fast,
    this.summarySystemInstructionOverride,
    this.summaryDialogTitle = 'Résumer le document',
    this.summaryGenerateButtonLabel = 'Générer le résumé',
    this.summaryProgressTitle = 'Génération du résumé en cours…',
    this.summaryProgressSubtitle =
        'Analyse du document et rédaction du résumé…',
  });

  final String markdown;
  final String title;
  final String filenameStem;
  final Directory? exportDirectory;
  final SpecMarkdownBrowserLauncher? openInBrowser;
  final SpecMarkdownViewerSurfaceBuilder? surfaceBuilder;
  final SpecAiService? aiService;
  final SpecForgePrism? initialPrism;
  final bool initialShowToc;
  final bool initialFullscreen;
  final MarkdownSummaryOptions? autoStartSummaryOptions;
  final VibeAiSpeedMode summarySpeedMode;
  final String? summarySystemInstructionOverride;
  final String summaryDialogTitle;
  final String summaryGenerateButtonLabel;
  final String summaryProgressTitle;
  final String summaryProgressSubtitle;

  @override
  State<_SpecMarkdownViewerDialog> createState() =>
      _SpecMarkdownViewerDialogState();
}

class _SpecMarkdownViewerDialogState extends State<_SpecMarkdownViewerDialog> {
  bool _initializedTheme = false;
  bool _darkMode = false;
  late bool _showToc = widget.initialShowToc;
  late bool _fullscreen = widget.initialFullscreen;
  bool _loading = true;
  String? _error;
  File? _htmlFile;
  winwv.WebviewController? _winWebViewController;
  wf.WebViewController? _webViewController;
  Future<void> Function(String js)? _jsRunner;

  late MarkdownSummaryOptions _summaryOptions =
      MarkdownSummaryOptions.fromPrism(widget.initialPrism);
  StreamSubscription<GeminiStreamEvent>? _summarySubscription;
  bool _summarizing = false;
  String _streamingSummaryBuffer = '';
  String? _summaryMarkdown;
  String? _summaryError;
  bool _showingSummary = false;

  bool get _hasSummary =>
      _summaryMarkdown != null && _summaryMarkdown!.trim().isNotEmpty;

  String get _activeMarkdown =>
      (_showingSummary && _hasSummary) ? _summaryMarkdown! : widget.markdown;

  String get _activeTitle =>
      (_showingSummary && _hasSummary) ? 'Résumé — ${widget.title}' : widget.title;

  String get _activeFilenameStem => (_showingSummary && _hasSummary)
      ? '${widget.filenameStem}_resume'
      : widget.filenameStem;

  bool get _showFallbackPrintButton =>
      _error != null || !SpecMarkdownHtmlBuilder.embedsPrintButton;

  @override
  void dispose() {
    unawaited(_summarySubscription?.cancel());
    final winCtrl = _winWebViewController;
    _winWebViewController = null;
    if (winCtrl != null) {
      unawaited(winCtrl.dispose());
      unawaited(winwv.WebviewController.releaseFocus());
    }
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initializedTheme) {
      _initializedTheme = true;
      _darkMode = Theme.of(context).brightness == Brightness.dark;
      final autoOptions = widget.autoStartSummaryOptions;
      if (autoOptions != null) {
        _startSummarize(autoOptions);
      }
      unawaited(_prepareViewer());
    }
  }

  Future<void> _prepareViewer() async {
    final preparedMarkdown = _activeMarkdown;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final file = await writeStandaloneMarkdownHtmlFile(
        markdown: preparedMarkdown,
        title: _activeTitle,
        filenameStem: _activeFilenameStem,
        darkMode: _darkMode,
        showToc: _showToc,
      );
      if (!mounted) return;

      if (widget.surfaceBuilder == null) {
        if (Platform.isWindows) {
          try {
            final prev = _winWebViewController;
            if (prev != null) {
              _winWebViewController = null;
              await prev.dispose();
            }
            final controller = winwv.WebviewController();
            await controller.initialize();
            await controller.setBackgroundColor(
              _darkMode ? const Color(0xFF0B1120) : const Color(0xFFF8FAFC),
            );
            await controller.loadUrl(Uri.file(file.path).toString());
            if (!mounted) {
              await controller.dispose();
              return;
            }
            _winWebViewController = controller;
            _jsRunner = (js) => controller.executeScript(js);
          } catch (err) {
            _winWebViewController = null;
            _jsRunner = null;
            _error =
                'WebView2 indisponible sur cet environnement ($err). '
                'Utilisez « Ouvrir dans le navigateur ».';
          }
        } else {
          try {
            final controller = wf.WebViewController()
              ..setJavaScriptMode(wf.JavaScriptMode.unrestricted)
              ..setBackgroundColor(
                _darkMode ? const Color(0xFF0B1120) : const Color(0xFFF8FAFC),
              );
            await controller.loadFile(file.path);
            _webViewController = controller;
            _jsRunner = controller.runJavaScript;
          } catch (err) {
            _webViewController = null;
            _jsRunner = null;
            _error =
                'WebView intégrée indisponible sur cet environnement ($err). '
                'Utilisez « Ouvrir dans le navigateur ».';
          }
        }
      }

      if (!mounted) return;
      setState(() {
        _htmlFile = file;
        _loading = false;
      });
      if (_activeMarkdown != preparedMarkdown) {
        unawaited(_syncWebViewMarkdown());
      }
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _error = 'Impossible de générer l’aperçu HTML : $err';
        _loading = false;
      });
    }
  }

  void _registerJsRunner(Future<void> Function(String js) runner) {
    _jsRunner = runner;
  }

  Future<void> _runJs(String js) async {
    final runner = _jsRunner;
    if (runner == null) return;
    try {
      await runner(js);
    } catch (_) {}
  }

  Future<void> _toggleTheme() async {
    setState(() => _darkMode = !_darkMode);
    if (_winWebViewController != null) {
      unawaited(
        _winWebViewController!.setBackgroundColor(
          _darkMode ? const Color(0xFF0B1120) : const Color(0xFFF8FAFC),
        ),
      );
    }
    await _runJs(
      "window.ssfViewer && window.ssfViewer.setTheme('${_darkMode ? 'dark' : 'light'}');",
    );
  }

  Future<void> _toggleToc() async {
    setState(() => _showToc = !_showToc);
    await _runJs(
      'window.ssfViewer && window.ssfViewer.setTocVisible($_showToc);',
    );
  }

  Future<void> _openExternalBrowser() async {
    final file = await writeStandaloneMarkdownHtmlFile(
      markdown: _activeMarkdown,
      title: _activeTitle,
      filenameStem: _activeFilenameStem,
      darkMode: _darkMode,
      showToc: _showToc,
    );
    _htmlFile = file;
    final launcher = widget.openInBrowser ?? openHtmlFileInSystemBrowser;
    await launcher(file);
  }

  Future<void> _exportHtml() async {
    final sep = Platform.pathSeparator;
    final baseDir =
        widget.exportDirectory?.path ??
        '${Directory.systemTemp.path}${sep}super_spec_forge_exports';
    final pathCtrl = TextEditingController(
      text: '$baseDir$sep$_activeFilenameStem.html',
    );
    final confirmed = await showDialogWithControllers<bool>(
      context: context,
      controllers: [pathCtrl],
      builder: (ctx) => FormDialog(
        icon: Icons.file_upload_outlined,
        title: const Text('Exporter le document HTML autonome'),
        width: 640,
        content: TextField(
          key: const ValueKey('spec-md-export-html-path'),
          controller: pathCtrl,
          decoration: const InputDecoration(
            labelText: 'Chemin du fichier .html',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            key: const ValueKey('spec-md-export-html-confirm'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
    final outPath = pathCtrl.text.trim();
    if (confirmed != true || outPath.isEmpty) return;

    final assets = await SpecMarkdownHtmlBuilder.loadAssets();
    final html = SpecMarkdownHtmlBuilder.buildHtml(
      markdown: _activeMarkdown,
      title: _activeTitle,
      assets: assets,
      darkMode: _darkMode,
      showToc: _showToc,
    );
    final outFile = File(outPath);
    await outFile.parent.create(recursive: true);
    await outFile.writeAsString(html, flush: true);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('HTML exporté vers ${outFile.path}')),
      );
    }
  }

  Future<void> _printOrPdf() async {
    if (_jsRunner != null) {
      await _runJs('window.print();');
      return;
    }
    await _openExternalBrowser();
  }

  Future<void> _syncWebViewMarkdown() async {
    if (_jsRunner != null) {
      final encoded = jsonEncode(_activeMarkdown);
      await _runJs(
        'window.ssfViewer && window.ssfViewer.setMarkdown($encoded);',
      );
      return;
    }
    if (_htmlFile != null && _error == null) {
      await _prepareViewer();
    }
  }

  Future<void> _selectViewMode({required bool summary}) async {
    if (summary && !_hasSummary && !_summarizing && _summaryError == null) {
      return;
    }
    final changed = _showingSummary != summary;
    setState(() {
      _showingSummary = summary;
      if (!summary) {
        _summaryError = null;
      }
    });
    if (changed && !(_showingSummary && (_summarizing || _summaryError != null))) {
      await _syncWebViewMarkdown();
    }
  }

  Future<void> _openSummarizeDialog() async {
    final chosen = await showMarkdownSummaryConfigDialog(
      context,
      title: widget.title,
      markdown: widget.markdown,
      initialOptions: _summaryOptions,
      dialogTitle: widget.summaryDialogTitle,
      generateButtonLabel: widget.summaryGenerateButtonLabel,
      systemInstructionOverride: widget.summarySystemInstructionOverride,
    );
    if (chosen == null || !mounted) return;
    _startSummarize(chosen);
  }

  void _startSummarize(MarkdownSummaryOptions options) {
    unawaited(_summarySubscription?.cancel());
    setState(() {
      _summaryOptions = options;
      _summarizing = true;
      _summaryError = null;
      _streamingSummaryBuffer = '';
      _showingSummary = true;
    });

    final service = widget.aiService ?? const GeminiSpecAiService();
    final prompt = MarkdownSummaryAi.buildPrompt(
      title: widget.title,
      markdown: widget.markdown,
      options: options,
    );
    final stream = service.streamTurn(
      stage: SpecForgeStage.reviewExport,
      prompt: prompt,
      speedMode: widget.summarySpeedMode,
      enforceJsonResponse: false,
      systemInstructionOverride:
          widget.summarySystemInstructionOverride ??
          MarkdownSummaryAi.systemInstruction,
      staticGuideOverride: '',
    );

    _summarySubscription = stream.listen(
      (event) {
        if (!mounted) return;
        setState(() {
          if (event.accumulatedText.isNotEmpty) {
            _streamingSummaryBuffer = event.accumulatedText;
          } else if (event.deltaText.isNotEmpty) {
            _streamingSummaryBuffer += event.deltaText;
          }
        });
      },
      onError: (Object error) {
        if (!mounted) return;
        setState(() {
          _summarizing = false;
          _summaryError = 'Impossible de générer le résumé IA : $error';
        });
      },
      onDone: () {
        if (!mounted || _summaryError != null) return;
        final sanitized = MarkdownSummaryAi.sanitizeSummaryMarkdown(
          _streamingSummaryBuffer,
        );
        if (sanitized.isEmpty) {
          setState(() {
            _summarizing = false;
            _summaryError = 'L’IA a renvoyé un résumé vide.';
          });
          return;
        }
        final shouldShowImmediately = _showingSummary;
        setState(() {
          _summarizing = false;
          _summaryError = null;
          _summaryMarkdown = sanitized;
        });
        if (shouldShowImmediately) {
          unawaited(_syncWebViewMarkdown());
        } else {
          ScaffoldMessenger.maybeOf(context)
            ?..hideCurrentSnackBar()
            ..showSnackBar(
              const SnackBar(
                content: Text('Résumé prêt — cliquez sur « Résumé » pour le consulter.'),
              ),
            );
        }
      },
      cancelOnError: true,
    );
  }

  void _cancelSummarize() {
    unawaited(_summarySubscription?.cancel());
    _summarySubscription = null;
    setState(() {
      _summarizing = false;
      _summaryError = null;
      if (!_hasSummary) {
        _showingSummary = false;
      }
    });
    if (!_showingSummary || _hasSummary) {
      unawaited(_syncWebViewMarkdown());
    }
  }

  Future<void> _copySummaryPrompt() async {
    final prompt = MarkdownSummaryAi.buildCopyablePrompt(
      title: widget.title,
      markdown: widget.markdown,
      options: _summaryOptions,
      systemInstructionOverride: widget.summarySystemInstructionOverride,
    );
    await Clipboard.setData(ClipboardData(text: prompt));
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('Prompt de résumé copié dans le presse-papiers.')),
      );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final screen = MediaQuery.sizeOf(context);

    return Dialog(
      key: const ValueKey('spec-md-viewer-dialog'),
      insetPadding: EdgeInsets.all(_fullscreen ? 10 : 20),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: SizedBox(
        key: const ValueKey('spec-md-viewer-container'),
        width: _fullscreen
            ? (screen.width - 20).clamp(640.0, double.infinity)
            : (screen.width * 0.92).clamp(640.0, 1400.0),
        height: _fullscreen
            ? (screen.height - 20).clamp(480.0, double.infinity)
            : (screen.height * 0.92).clamp(480.0, 960.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: SpecForgeGlass.fill(colors),
                border: Border(
                  bottom: BorderSide(color: colors.outlineVariant),
                ),
              ),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.article_outlined,
                        size: 20,
                        color: colors.primary,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 300),
                          child: Text(
                            _activeTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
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
                          'Mermaid · TOC · Code · KaTeX',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.onPrimaryContainer,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (_hasSummary || _summarizing || _summaryError != null) ...[
                        ChoiceChip(
                          key: const ValueKey('spec-md-viewer-view-original'),
                          label: const Text('Document'),
                          selected: !_showingSummary,
                          visualDensity: VisualDensity.compact,
                          onSelected: (_) => _selectViewMode(summary: false),
                        ),
                        ChoiceChip(
                          key: const ValueKey('spec-md-viewer-view-summary'),
                          label: Text(_summarizing ? 'Résumé…' : 'Résumé'),
                          selected: _showingSummary,
                          visualDensity: VisualDensity.compact,
                          onSelected: (_) => _selectViewMode(summary: true),
                        ),
                      ],
                      FilterChip(
                        key: const ValueKey('spec-md-viewer-toggle-toc'),
                        selected: _showToc,
                        onSelected: (_) => _toggleToc(),
                        avatar: const Icon(Icons.toc_rounded, size: 16),
                        label: const Text('Sommaire'),
                        visualDensity: VisualDensity.compact,
                      ),
                      IconButton(
                        key: const ValueKey('spec-md-viewer-toggle-theme'),
                        tooltip: _darkMode
                            ? 'Passer en thème clair'
                            : 'Passer en thème sombre',
                        onPressed: _toggleTheme,
                        icon: Icon(
                          _darkMode
                              ? Icons.light_mode_outlined
                              : Icons.dark_mode_outlined,
                        ),
                      ),
                      OutlinedButton.icon(
                        key: const ValueKey('spec-md-viewer-open-browser'),
                        onPressed: _openExternalBrowser,
                        icon: const Icon(
                          Icons.open_in_browser_rounded,
                          size: 16,
                        ),
                        label: const Text('Navigateur'),
                      ),
                      OutlinedButton.icon(
                        key: const ValueKey('spec-md-viewer-export-html'),
                        onPressed: _exportHtml,
                        icon: const Icon(Icons.html_rounded, size: 18),
                        label: const Text('Exporter .html'),
                      ),
                      FilledButton.tonalIcon(
                        key: const ValueKey('spec-md-viewer-summarize'),
                        onPressed: _summarizing ? null : _openSummarizeDialog,
                        icon: _summarizing
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(
                                Icons.auto_awesome_outlined,
                                size: 16,
                              ),
                        label: Text(_hasSummary ? 'Résumer…' : 'Résumer'),
                      ),
                      if (_showFallbackPrintButton)
                        FilledButton.tonalIcon(
                          key: const ValueKey('spec-md-viewer-print'),
                          onPressed: _printOrPdf,
                          icon: const Icon(Icons.print_outlined, size: 16),
                          label: const Text('Imprimer / PDF'),
                        ),
                      IconButton(
                        key: const ValueKey('spec-md-viewer-toggle-fullscreen'),
                        tooltip: _fullscreen
                            ? 'Revenir à la taille normale'
                            : 'Agrandir (presque plein écran)',
                        onPressed: () =>
                            setState(() => _fullscreen = !_fullscreen),
                        icon: Icon(
                          _fullscreen
                              ? Icons.fullscreen_exit_rounded
                              : Icons.fullscreen_rounded,
                        ),
                      ),
                      IconButton(
                        key: const ValueKey('spec-md-viewer-close'),
                        tooltip: 'Fermer',
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(child: _buildBody(theme, colors)),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(ThemeData theme, ColorScheme colors) {
    final showSummaryOverlay =
        _showingSummary && (_summarizing || _summaryError != null);
    return IndexedStack(
      index: showSummaryOverlay ? 1 : 0,
      children: [
        _buildWebViewContent(theme, colors),
        if (showSummaryOverlay)
          _buildSummaryProgressOrError(theme, colors)
        else
          const SizedBox.shrink(),
      ],
    );
  }

  Widget _buildSummaryProgressOrError(ThemeData theme, ColorScheme colors) {
    if (_summaryError != null) {
      return Center(
        key: const ValueKey('spec-md-viewer-summary-error'),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Card(
              elevation: 0,
              color: colors.errorContainer.withValues(alpha: 0.45),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.error_outline_rounded,
                      color: colors.error,
                      size: 36,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      _summaryError!,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onErrorContainer,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: [
                        FilledButton.icon(
                          key: const ValueKey('spec-md-viewer-summary-retry'),
                          onPressed: () => _startSummarize(_summaryOptions),
                          icon: const Icon(Icons.refresh_rounded, size: 16),
                          label: const Text('Réessayer'),
                        ),
                        OutlinedButton.icon(
                          key: const ValueKey(
                            'spec-md-viewer-summary-error-copy-prompt',
                          ),
                          onPressed: _copySummaryPrompt,
                          icon: const Icon(Icons.copy_rounded, size: 16),
                          label: const Text('Copier le prompt'),
                        ),
                        TextButton(
                          key: const ValueKey(
                            'spec-md-viewer-summary-back-original',
                          ),
                          onPressed: () => _selectViewMode(summary: false),
                          child: const Text('Retour au document'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    final dark = theme.brightness == Brightness.dark;
    final mdBase = dark
        ? mdw.MarkdownConfig.darkConfig
        : mdw.MarkdownConfig.defaultConfig;
    final mdConfig = mdBase.copy(
      configs: [if (dark) mdw.PreConfig.darkConfig],
    );
    final previewText = _streamingSummaryBuffer.trim();

    return Column(
      key: const ValueKey('spec-md-viewer-summary-streaming'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const LinearProgressIndicator(minHeight: 3),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          decoration: BoxDecoration(
            color: SpecForgeGlass.fill(colors),
            border: Border(bottom: BorderSide(color: colors.outlineVariant)),
          ),
          child: Row(
            children: [
              Icon(
                Icons.auto_awesome_rounded,
                size: 18,
                color: colors.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      widget.summaryProgressTitle,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      _summaryOptions.compactDescription,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                key: const ValueKey('spec-md-viewer-summary-cancel'),
                onPressed: _cancelSummarize,
                icon: const Icon(Icons.stop_circle_outlined, size: 16),
                label: const Text('Annuler'),
              ),
            ],
          ),
        ),
        Expanded(
          child: previewText.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(),
                      const SizedBox(height: 12),
                      Text(
                        widget.summaryProgressSubtitle,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                )
              : SelectionArea(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 32,
                      vertical: 16,
                    ),
                    child: mdw.MarkdownBlock(
                      key: const ValueKey(
                        'spec-md-viewer-summary-streaming-body',
                      ),
                      data: previewText,
                      config: mdConfig,
                      selectable: false,
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildWebViewContent(ThemeData theme, ColorScheme colors) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Card(
              elevation: 0,
              color: colors.errorContainer.withValues(alpha: 0.45),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.web_asset_off_rounded,
                      color: colors.error,
                      size: 36,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onErrorContainer,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 10,
                      children: [
                        FilledButton.icon(
                          onPressed: _openExternalBrowser,
                          icon: const Icon(
                            Icons.open_in_browser_rounded,
                            size: 16,
                          ),
                          label: const Text('Ouvrir dans le navigateur'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _prepareViewer,
                          icon: const Icon(Icons.refresh_rounded, size: 16),
                          label: const Text('Réessayer'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    final file = _htmlFile;
    if (file == null) return const SizedBox.shrink();

    if (widget.surfaceBuilder != null) {
      return widget.surfaceBuilder!(context, file, _registerJsRunner);
    }

    final winController = _winWebViewController;
    if (winController != null) {
      return winwv.Webview(winController);
    }

    final controller = _webViewController;
    if (controller == null) return const SizedBox.shrink();
    return wf.WebViewWidget(controller: controller);
  }
}

/// Panneau WebView embarqué réutilisable affichant un document Markdown rendu
/// en HTML autonome (Mermaid, Sommaire TOC, Highlight.js, KaTeX) directement
/// dans une vue sans boîte de dialogue modale ([SpecMarkdownWebViewPane]).
///
/// L'instance WebView est conservée lors des changements de [markdown],
/// [showToc] ou [darkMode] et mise à jour à chaud via `window.ssfViewer`.
class SpecMarkdownWebViewPane extends StatefulWidget {
  /// Crée un panneau WebView embarqué pour afficher [markdown].
  const SpecMarkdownWebViewPane({
    required this.markdown,
    required this.title,
    this.filenameStem = 'documentation',
    this.showToc = true,
    this.darkMode,
    this.surfaceBuilder,
    this.openInBrowser,
    this.onJsRunnerChanged,
    super.key,
  });

  /// Contenu Markdown source à rendre.
  final String markdown;

  /// Titre du document affiché dans l'onglet HTML.
  final String title;

  /// Racine de nom de fichier pour le fichier `.html` temporaire.
  final String filenameStem;

  /// Affiche ou masque le sommaire latéral (TOC) dans la WebView.
  final bool showToc;

  /// Force le thème clair/sombre dans la WebView (`null` = suit le thème Flutter).
  final bool? darkMode;

  /// Constructeur optionnel pour remplacer la WebView (tests).
  final SpecMarkdownViewerSurfaceBuilder? surfaceBuilder;

  /// Lanceur navigateur optionnel pour le bouton de repli « Ouvrir dans le navigateur ».
  final SpecMarkdownBrowserLauncher? openInBrowser;

  /// Notifie le parent dès que le pont d'exécution JS de la WebView est prêt ou libéré.
  final ValueChanged<Future<void> Function(String js)?>? onJsRunnerChanged;

  @override
  State<SpecMarkdownWebViewPane> createState() =>
      _SpecMarkdownWebViewPaneState();
}

class _SpecMarkdownWebViewPaneState extends State<SpecMarkdownWebViewPane> {
  bool _initialized = false;
  bool _effectiveDarkMode = false;
  bool _loading = true;
  String? _error;
  File? _htmlFile;
  int _generation = 0;
  String _loadedMarkdown = '';

  winwv.WebviewController? _winWebViewController;
  wf.WebViewController? _webViewController;
  Future<void> Function(String js)? _jsRunner;

  @override
  void dispose() {
    widget.onJsRunnerChanged?.call(null);
    final winCtrl = _winWebViewController;
    _winWebViewController = null;
    if (winCtrl != null) {
      unawaited(winCtrl.dispose());
      unawaited(winwv.WebviewController.releaseFocus());
    }
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextDark =
        widget.darkMode ?? Theme.of(context).brightness == Brightness.dark;
    if (!_initialized) {
      _initialized = true;
      _effectiveDarkMode = nextDark;
      unawaited(_prepareViewer());
    } else if (nextDark != _effectiveDarkMode) {
      _effectiveDarkMode = nextDark;
      unawaited(_syncTheme());
    }
  }

  @override
  void didUpdateWidget(covariant SpecMarkdownWebViewPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextDark =
        widget.darkMode ?? Theme.of(context).brightness == Brightness.dark;
    if (nextDark != _effectiveDarkMode) {
      _effectiveDarkMode = nextDark;
      unawaited(_syncTheme());
    }
    if (widget.showToc != oldWidget.showToc) {
      unawaited(
        _runJs(
          'window.ssfViewer && window.ssfViewer.setTocVisible(${widget.showToc});',
        ),
      );
    }
    if (widget.markdown != oldWidget.markdown ||
        widget.title != oldWidget.title ||
        widget.filenameStem != oldWidget.filenameStem) {
      unawaited(_syncMarkdownChange());
    }
  }

  Future<void> _prepareViewer() async {
    final gen = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
    });
    final initialMarkdown = widget.markdown;
    try {
      final file = await writeStandaloneMarkdownHtmlFile(
        markdown: initialMarkdown,
        title: widget.title,
        filenameStem: widget.filenameStem,
        darkMode: _effectiveDarkMode,
        showToc: widget.showToc,
      );
      if (!mounted || gen != _generation) return;

      if (widget.surfaceBuilder == null) {
        if (Platform.isWindows) {
          try {
            final prev = _winWebViewController;
            if (prev != null) {
              _winWebViewController = null;
              await prev.dispose();
            }
            final controller = winwv.WebviewController();
            await controller.initialize();
            await controller.setBackgroundColor(
              _effectiveDarkMode
                  ? const Color(0xFF0B1120)
                  : const Color(0xFFF8FAFC),
            );
            await controller.loadUrl(Uri.file(file.path).toString());
            if (!mounted || gen != _generation) {
              await controller.dispose();
              return;
            }
            _winWebViewController = controller;
            _jsRunner = (js) => controller.executeScript(js);
            widget.onJsRunnerChanged?.call(_jsRunner);
          } catch (err) {
            _winWebViewController = null;
            _jsRunner = null;
            widget.onJsRunnerChanged?.call(null);
            _error =
                'WebView2 indisponible sur cet environnement ($err). '
                'Utilisez « Ouvrir dans le navigateur ».';
          }
        } else {
          try {
            final controller = wf.WebViewController()
              ..setJavaScriptMode(wf.JavaScriptMode.unrestricted)
              ..setBackgroundColor(
                _effectiveDarkMode
                    ? const Color(0xFF0B1120)
                    : const Color(0xFFF8FAFC),
              );
            await controller.loadFile(file.path);
            if (!mounted || gen != _generation) return;
            _webViewController = controller;
            _jsRunner = controller.runJavaScript;
            widget.onJsRunnerChanged?.call(_jsRunner);
          } catch (err) {
            _webViewController = null;
            _jsRunner = null;
            widget.onJsRunnerChanged?.call(null);
            _error =
                'WebView intégrée indisponible sur cet environnement ($err). '
                'Utilisez « Ouvrir dans le navigateur ».';
          }
        }
      }

      if (!mounted || gen != _generation) return;
      _loadedMarkdown = initialMarkdown;
      setState(() {
        _htmlFile = file;
        _loading = false;
      });
      if (widget.markdown != _loadedMarkdown) {
        unawaited(_syncMarkdownChange());
      }
    } catch (err) {
      if (!mounted || gen != _generation) return;
      setState(() {
        _error = 'Impossible de générer l’aperçu HTML : $err';
        _loading = false;
      });
    }
  }

  Future<void> _syncMarkdownChange() async {
    if (widget.surfaceBuilder != null) {
      final gen = ++_generation;
      try {
        final file = await writeStandaloneMarkdownHtmlFile(
          markdown: widget.markdown,
          title: widget.title,
          filenameStem: widget.filenameStem,
          darkMode: _effectiveDarkMode,
          showToc: widget.showToc,
        );
        if (!mounted || gen != _generation) return;
        setState(() {
          _htmlFile = file;
          _loading = false;
          _error = null;
        });
      } catch (err) {
        if (!mounted || gen != _generation) return;
        setState(() => _error = 'Impossible de mettre à jour l’aperçu HTML : $err');
      }
      if (_jsRunner != null) {
        final encodedMd = jsonEncode(widget.markdown);
        final encodedTitle = jsonEncode(widget.title);
        await _runJs(
          'document.title = $encodedTitle; '
          'window.ssfViewer && window.ssfViewer.setMarkdown($encodedMd);',
        );
      }
      return;
    }

    if (_jsRunner != null) {
      final targetMarkdown = widget.markdown;
      final encodedMd = jsonEncode(targetMarkdown);
      final encodedTitle = jsonEncode(widget.title);
      _loadedMarkdown = targetMarkdown;
      await _runJs(
        'document.title = $encodedTitle; '
        'window.ssfViewer && window.ssfViewer.setMarkdown($encodedMd);',
      );
      return;
    }

    if (!_loading) {
      await _prepareViewer();
    }
  }

  Future<void> _syncTheme() async {
    if (_winWebViewController != null) {
      unawaited(
        _winWebViewController!.setBackgroundColor(
          _effectiveDarkMode
              ? const Color(0xFF0B1120)
              : const Color(0xFFF8FAFC),
        ),
      );
    }
    await _runJs(
      "window.ssfViewer && window.ssfViewer.setTheme('${_effectiveDarkMode ? 'dark' : 'light'}');",
    );
  }

  void _registerJsRunner(Future<void> Function(String js) runner) {
    _jsRunner = runner;
    widget.onJsRunnerChanged?.call(runner);
  }

  Future<void> _runJs(String js) async {
    final runner = _jsRunner;
    if (runner == null) return;
    try {
      await runner(js);
    } catch (_) {}
  }

  Future<void> _openExternalBrowser() async {
    final file = await writeStandaloneMarkdownHtmlFile(
      markdown: widget.markdown,
      title: widget.title,
      filenameStem: widget.filenameStem,
      darkMode: _effectiveDarkMode,
      showToc: widget.showToc,
    );
    _htmlFile = file;
    final launcher = widget.openInBrowser ?? openHtmlFileInSystemBrowser;
    await launcher(file);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    if (_loading) {
      return const Center(
        key: ValueKey('spec-md-webview-loading'),
        child: CircularProgressIndicator(),
      );
    }

    if (_error != null) {
      return Center(
        key: const ValueKey('spec-md-webview-error'),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Card(
              elevation: 0,
              color: colors.errorContainer.withValues(alpha: 0.45),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.web_asset_off_rounded,
                      color: colors.error,
                      size: 36,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onErrorContainer,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 10,
                      children: [
                        FilledButton.icon(
                          onPressed: _openExternalBrowser,
                          icon: const Icon(
                            Icons.open_in_browser_rounded,
                            size: 16,
                          ),
                          label: const Text('Ouvrir dans le navigateur'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _prepareViewer,
                          icon: const Icon(Icons.refresh_rounded, size: 16),
                          label: const Text('Réessayer'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    final file = _htmlFile;
    if (file == null) return const SizedBox.shrink();

    if (widget.surfaceBuilder != null) {
      return KeyedSubtree(
        key: const ValueKey('spec-md-webview-surface'),
        child: widget.surfaceBuilder!(context, file, _registerJsRunner),
      );
    }

    final winController = _winWebViewController;
    if (winController != null) {
      return KeyedSubtree(
        key: const ValueKey('spec-md-webview-surface'),
        child: winwv.Webview(winController),
      );
    }

    final controller = _webViewController;
    if (controller == null) return const SizedBox.shrink();
    return KeyedSubtree(
      key: const ValueKey('spec-md-webview-surface'),
      child: wf.WebViewWidget(controller: controller),
    );
  }
}
