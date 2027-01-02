/// Boîte de dialogue « Règle détaillée » d'une règle de gestion : chat IA
/// dédié à gauche, éditeur Markdown (barre d'outils, aperçu, images jointes)
/// et zone de pièces jointes (Excel, Word, PDF, images…) à droite
/// ([showBusinessRuleDetailDialog], [BusinessRuleDetailDialog]).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:markdown_widget/markdown_widget.dart' as mdw;
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../../models/business_rule_spec.dart';
import '../../models/collab/workshop_collab_target.dart';
import '../../services/search/workspace_similarity_analyzer.dart';
import '../../services/spec_forge_controller.dart';
import '../spec_forge_glass.dart';
import 'hybrid_similarity_widgets.dart';
import '../collab/workshop_collab_target_factory.dart';
import '../spec_ai_context_dialog.dart';
import '../spec_chat_widgets.dart';
import '../spec_split_handle.dart';
import 'markdown_viewer_dialog.dart';

/// Chargeur injectable de pièces jointes (sélecteur, presse-papiers).
typedef BusinessRuleAttachmentLoader =
    Future<List<VibeChatAttachment>> Function();

/// Ouvre la boîte de dialogue « Règle détaillée » de la règle [ruleId].
///
/// [canEdit] doit être capturé avant l'ouverture (le prisme de l'atelier
/// n'est pas disponible dans la route du dialogue). Les chargeurs optionnels
/// remplacent le sélecteur de fichiers et le presse-papiers Win32 en test.
Future<void> showBusinessRuleDetailDialog(
  BuildContext context, {
  required SpecForgeController controller,
  required String ruleId,
  bool canEdit = true,
  BusinessRuleAttachmentLoader? pickAttachments,
  BusinessRuleAttachmentLoader? pasteAttachments,
  bool Function()? hasClipboardMedia,
  BusinessRuleAttachmentLoader? pasteClipboardMedia,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) {
      final size = MediaQuery.sizeOf(dialogContext);
      return Dialog(
        key: const ValueKey('rule-detail-dialog'),
        insetPadding: const EdgeInsets.all(24),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          width: math.min(1400, size.width - 48),
          height: math.min(900, size.height - 48),
          child: BusinessRuleDetailDialog(
            controller: controller,
            ruleId: ruleId,
            canEdit: canEdit,
            pickAttachments: pickAttachments,
            pasteAttachments: pasteAttachments,
            hasClipboardMedia: hasClipboardMedia,
            pasteClipboardMedia: pasteClipboardMedia,
          ),
        ),
      );
    },
  );
}

/// Modes d'affichage de l'éditeur Markdown de la règle détaillée.
enum BusinessRuleDetailViewMode {
  /// Source Markdown seule.
  edit,

  /// Source et aperçu côte à côte.
  split,

  /// Aperçu seul.
  preview,
}

/// Contenu de la boîte de dialogue « Règle détaillée » (chat IA, éditeur
/// Markdown avec aperçu et pièces jointes de la règle).
class BusinessRuleDetailDialog extends StatefulWidget {
  /// Crée le contenu du dialogue pour la règle [ruleId].
  const BusinessRuleDetailDialog({
    required this.controller,
    required this.ruleId,
    this.canEdit = true,
    this.pickAttachments,
    this.pasteAttachments,
    this.hasClipboardMedia,
    this.pasteClipboardMedia,
    super.key,
  });

  /// Contrôleur principal.
  final SpecForgeController controller;

  /// Identifiant de la règle de gestion éditée.
  final String ruleId;

  /// Autorise l'édition (sinon lecture seule : aperçu, pièces jointes, chat).
  final bool canEdit;

  /// Sélecteur de fichiers (remplace [VibeChatAttachment.pickFiles] en test).
  final BusinessRuleAttachmentLoader? pickAttachments;

  /// Lecteur du presse-papiers (remplace [VibeChatAttachment.fromClipboard]).
  final BusinessRuleAttachmentLoader? pasteAttachments;

  /// Détection de médias dans le presse-papiers (Ctrl+V dans l'éditeur).
  final bool Function()? hasClipboardMedia;

  /// Lecteur des médias du presse-papiers (Ctrl+V dans l'éditeur).
  final BusinessRuleAttachmentLoader? pasteClipboardMedia;

  @override
  State<BusinessRuleDetailDialog> createState() =>
      _BusinessRuleDetailDialogState();
}

class _BusinessRuleDetailDialogState extends State<BusinessRuleDetailDialog> {
  static const double _defaultChatFraction = 0.36;
  static const Duration _saveDelay = Duration(milliseconds: 600);
  static const int _largeAttachmentBytes = 2 * 1024 * 1024;

  final TextEditingController _text = TextEditingController();
  final FocusNode _editorFocus = FocusNode(debugLabel: 'rule-detail-editor');

  Timer? _saveTimer;
  String _lastSynced = '';
  double _chatFraction = _defaultChatFraction;
  double _dragStartFraction = _defaultChatFraction;
  double _dragStartX = 0;
  BusinessRuleDetailViewMode _mode = BusinessRuleDetailViewMode.split;
  bool _importing = false;
  String? _attachmentError;

  SpecForgeController get _controller => widget.controller;

  BusinessRuleSpec? get _rule => _controller.businessRuleById(widget.ruleId);

  @override
  void initState() {
    super.initState();
    final rule = _rule;
    _lastSynced = rule?.detailedSpec ?? '';
    _text.text = _lastSynced;
    if (!widget.canEdit) _mode = BusinessRuleDetailViewMode.preview;
    _text.addListener(_onTextChanged);
    _controller.addListener(_onControllerChanged);
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    if (_saveTimer?.isActive ?? false) {
      _saveTimer!.cancel();
      unawaited(_save());
    }
    _text.removeListener(_onTextChanged);
    _text.dispose();
    _editorFocus.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    if (!widget.canEdit || _text.text == _lastSynced) return;
    _saveTimer?.cancel();
    _saveTimer = Timer(_saveDelay, () => unawaited(_save()));
    setState(() {});
  }

  void _onControllerChanged() {
    final rule = _rule;
    if (rule == null || (_saveTimer?.isActive ?? false)) return;
    if (rule.detailedSpec == _lastSynced) return;
    _lastSynced = rule.detailedSpec;
    if (_text.text != rule.detailedSpec) {
      _text.value = TextEditingValue(
        text: rule.detailedSpec,
        selection: TextSelection.collapsed(offset: rule.detailedSpec.length),
      );
    }
  }

  Future<void> _save() async {
    _saveTimer?.cancel();
    final markdown = _text.text;
    if (markdown == _lastSynced) return;
    _lastSynced = markdown;
    await _controller.updateBusinessRuleDetailedSpec(widget.ruleId, markdown);
    if (mounted) setState(() {});
  }

  Future<void> _flushPendingSave() async {
    if (_saveTimer?.isActive ?? false) await _save();
  }

  void _close() {
    unawaited(_flushPendingSave());
    Navigator.of(context).pop();
  }

  // ---------------------------------------------------------------------
  // Chat IA
  // ---------------------------------------------------------------------

  Future<void> _sendChat(
    String text, {
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    bool requestsMoreQuestions = false,
  }) async {
    if (_controller.isSending) return;
    await _flushPendingSave();
    await _controller.sendBusinessRuleDetailMessage(
      widget.ruleId,
      text,
      attachments: attachments,
      requestsMoreQuestions: requestsMoreQuestions,
    );
  }

  // ---------------------------------------------------------------------
  // Édition Markdown
  // ---------------------------------------------------------------------

  TextSelection _currentSelection() {
    final selection = _text.selection;
    if (selection.isValid) return selection;
    return TextSelection.collapsed(offset: _text.text.length);
  }

  void _replaceSelection(String replacement, {int? selectFrom, int? selectTo}) {
    final selection = _currentSelection();
    final text = _text.text;
    final next = text.replaceRange(selection.start, selection.end, replacement);
    final base = selection.start;
    _text.value = TextEditingValue(
      text: next,
      selection: TextSelection(
        baseOffset: base + (selectFrom ?? replacement.length),
        extentOffset: base + (selectTo ?? replacement.length),
      ),
    );
    _editorFocus.requestFocus();
  }

  void _wrapSelection(String prefix, String suffix, String placeholder) {
    if (!widget.canEdit) return;
    final selection = _currentSelection();
    final selected = selection.textInside(_text.text);
    final inner = selected.isEmpty ? placeholder : selected;
    _replaceSelection(
      '$prefix$inner$suffix',
      selectFrom: prefix.length,
      selectTo: prefix.length + inner.length,
    );
  }

  void _prefixLines(String Function(int index) prefixFor) {
    if (!widget.canEdit) return;
    final selection = _currentSelection();
    final text = _text.text;
    final lineStart = selection.start == 0
        ? 0
        : text.lastIndexOf('\n', selection.start - 1) + 1;
    var lineEnd = text.indexOf('\n', selection.end);
    if (lineEnd < 0) lineEnd = text.length;
    final lines = text.substring(lineStart, lineEnd).split('\n');
    final replaced = [
      for (final (i, line) in lines.indexed) '${prefixFor(i)}$line',
    ].join('\n');
    _text.value = TextEditingValue(
      text: text.replaceRange(lineStart, lineEnd, replaced),
      selection: TextSelection.collapsed(offset: lineStart + replaced.length),
    );
    _editorFocus.requestFocus();
  }

  void _insertBlock(String block) {
    if (!widget.canEdit) return;
    final selection = _currentSelection();
    final text = _text.text;
    final before = text.substring(0, selection.start);
    final needsLeadingBreak = before.isNotEmpty && !before.endsWith('\n\n');
    final leading = needsLeadingBreak
        ? (before.endsWith('\n') ? '\n' : '\n\n')
        : '';
    _replaceSelection('$leading$block\n');
  }

  static String _attachmentUrl(String name) =>
      'attachment:${Uri.encodeComponent(name)}';

  void _insertAttachmentImage(VibeChatAttachment attachment) {
    final alt = attachment.name.replaceAll(RegExp(r'\.[^.]+$'), '');
    _insertBlock('![$alt](${_attachmentUrl(attachment.name)})');
  }

  KeyEventResult _handleEditorKey(FocusNode node, KeyEvent event) {
    if (!widget.canEdit || event is! KeyDownEvent) {
      return KeyEventResult.ignored;
    }
    final keyboard = HardwareKeyboard.instance;
    final ctrl =
        (keyboard.isControlPressed || keyboard.isMetaPressed) &&
        !keyboard.isAltPressed &&
        !keyboard.isShiftPressed;
    if (!ctrl) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.keyB) {
      _wrapSelection('**', '**', 'texte en gras');
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyI) {
      _wrapSelection('*', '*', 'texte en italique');
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyK) {
      _insertLink();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyS) {
      unawaited(_flushPendingSave());
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyV) {
      final hasMedia =
          (widget.hasClipboardMedia ??
          VibeChatAttachment.hasClipboardImageOrFiles)();
      if (!hasMedia) return KeyEventResult.ignored;
      unawaited(_pasteMediaIntoEditor());
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _insertLink() {
    final selection = _currentSelection();
    final selected = selection.textInside(_text.text);
    final label = selected.isEmpty ? 'libellé' : selected;
    const url = 'https://';
    _replaceSelection(
      '[$label]($url)',
      selectFrom: label.length + 3,
      selectTo: label.length + 3 + url.length,
    );
  }

  Future<void> _pasteMediaIntoEditor() async {
    final loader =
        widget.pasteClipboardMedia ??
        VibeChatAttachment.fromClipboardImagesOrFiles;
    final added = await _importFrom(
      loader,
      failurePrefix: 'Collage impossible',
    );
    if (!mounted) return;
    final images = added.where((a) => a.isImage).toList();
    if (images.isEmpty) return;
    _insertBlock(
      images
          .map(
            (a) =>
                '![${a.name.replaceAll(RegExp(r'\.[^.]+$'), '')}](${_attachmentUrl(a.name)})',
          )
          .join('\n\n'),
    );
  }

  // ---------------------------------------------------------------------
  // Pièces jointes
  // ---------------------------------------------------------------------

  Future<List<VibeChatAttachment>> _importFrom(
    BusinessRuleAttachmentLoader loader, {
    required String failurePrefix,
    String? emptyMessage,
  }) async {
    if (_importing || !widget.canEdit) return const <VibeChatAttachment>[];
    setState(() {
      _importing = true;
      _attachmentError = null;
    });
    try {
      final picked = await loader();
      if (!mounted) return const <VibeChatAttachment>[];
      if (picked.isEmpty) {
        if (emptyMessage != null) {
          setState(() => _attachmentError = emptyMessage);
        }
        return const <VibeChatAttachment>[];
      }
      await _controller.addBusinessRuleDetailAttachments(widget.ruleId, picked);
      return picked;
    } catch (error) {
      if (mounted) setState(() => _attachmentError = '$failurePrefix : $error');
      return const <VibeChatAttachment>[];
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  static String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes o';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} Ko';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} Mo';
  }

  static IconData _iconForAttachment(VibeChatAttachment doc) {
    if (doc.isImage) return Icons.image_outlined;
    final lower = doc.name.toLowerCase();
    if (lower.endsWith('.pdf') || doc.mimeType == 'application/pdf') {
      return Icons.picture_as_pdf_outlined;
    }
    if (lower.endsWith('.xlsx') ||
        lower.endsWith('.xlsm') ||
        lower.endsWith('.csv')) {
      return Icons.table_chart_outlined;
    }
    if (lower.endsWith('.docx') ||
        lower.endsWith('.md') ||
        lower.endsWith('.txt')) {
      return Icons.description_outlined;
    }
    if (lower.endsWith('.json') ||
        lower.endsWith('.yaml') ||
        lower.endsWith('.yml')) {
      return Icons.data_object_rounded;
    }
    return Icons.insert_drive_file_outlined;
  }

  // ---------------------------------------------------------------------
  // Aperçu
  // ---------------------------------------------------------------------

  static VibeChatAttachment? _findAttachment(
    BusinessRuleSpec rule,
    String url,
  ) {
    if (!url.startsWith('attachment:')) return null;
    final raw = url.substring('attachment:'.length);
    String decoded;
    try {
      decoded = Uri.decodeComponent(raw);
    } on ArgumentError {
      decoded = raw;
    }
    for (final a in rule.detailAttachments) {
      if (a.name == decoded || a.name == raw) return a;
    }
    final lower = decoded.toLowerCase();
    for (final a in rule.detailAttachments) {
      if (a.name.toLowerCase() == lower) return a;
    }
    return null;
  }

  Widget _buildPreviewImage(
    BuildContext context,
    BusinessRuleSpec rule,
    String url,
  ) {
    final colors = Theme.of(context).colorScheme;
    Widget missing(String label) => Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: colors.errorContainer.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          Icon(Icons.broken_image_outlined, size: 16, color: colors.error),
          Flexible(
            child: Text(label, style: TextStyle(color: colors.error)),
          ),
        ],
      ),
    );
    Widget errorBuilder(BuildContext _, Object _, StackTrace? _) =>
        missing('Image illisible : $url');

    final attachment = _findAttachment(rule, url);
    if (url.startsWith('attachment:')) {
      if (attachment == null || !attachment.isImage) {
        return missing('Pièce jointe introuvable : $url');
      }
      return Image.memory(attachment.bytes, errorBuilder: errorBuilder);
    }
    if (url.startsWith('http://') || url.startsWith('https://')) {
      return Image.network(url, errorBuilder: errorBuilder);
    }
    if (url.startsWith('data:')) {
      final data = Uri.tryParse(url)?.data;
      if (data == null) return missing('Image illisible : data URI');
      return Image.memory(data.contentAsBytes(), errorBuilder: errorBuilder);
    }
    return Image.file(File(url), errorBuilder: errorBuilder);
  }

  Widget _buildPreview(BuildContext context, BusinessRuleSpec rule) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final base = dark
        ? mdw.MarkdownConfig.darkConfig
        : mdw.MarkdownConfig.defaultConfig;
    final config = base.copy(
      configs: [
        mdw.ImgConfig(
          builder: (url, attributes) => _buildPreviewImage(context, rule, url),
        ),
        if (dark) mdw.PreConfig.darkConfig,
      ],
    );
    final markdown = _text.text;
    return Container(
      key: const ValueKey('rule-detail-preview'),
      color: SpecForgeGlass.fill(theme.colorScheme),
      child: markdown.trim().isEmpty
          ? Center(
              child: Text(
                'Aucune règle détaillée pour l’instant.\n'
                'Rédigez-la ici ou demandez à l’IA de la générer.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            )
          : SelectionArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: mdw.MarkdownBlock(
                  data: markdown,
                  config: config,
                  selectable: false,
                ),
              ),
            ),
    );
  }

  /// Markdown dont les références `attachment:` sont remplacées par des data
  /// URIs, pour l'aperçu complet (WebView) hors de l'application.
  static String _markdownWithInlineImages(BusinessRuleSpec rule, String md) {
    return md.replaceAllMapped(RegExp(r'\]\((attachment:[^)\s]+)\)'), (m) {
      final attachment = _findAttachment(rule, m.group(1)!);
      if (attachment == null || !attachment.isImage) return m.group(0)!;
      final encoded = base64Encode(attachment.bytes);
      return '](data:${attachment.mimeType};base64,$encoded)';
    });
  }

  Future<void> _openFullPreview(BusinessRuleSpec rule) async {
    await _flushPendingSave();
    if (!mounted) return;
    final header = '# ${rule.code} — ${rule.title}\n\n';
    await showSpecMarkdownViewerDialog(
      context,
      markdown: _markdownWithInlineImages(rule, '$header${_text.text}'),
      title: 'Règle détaillée · ${rule.code}',
      filenameStem: 'regle_${rule.code.toLowerCase()}',
    );
  }

  // ---------------------------------------------------------------------
  // Construction
  // ---------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final rule = _rule;
        if (rule == null) return _buildMissingRule(context);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(context, rule),
            const Divider(height: 1, thickness: 1),
            if (_controller.project != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: SimilarWorkspaceItemsBanner(
                  itemKey:
                      'rg:${_controller.project!.id}:${_controller.project!.activeFeatureId}:${rule.id}:${rule.title}',
                  title: 'Règles de gestion (RG) similaires dans le workspace',
                  keyPrefix: 'rg-similar',
                  loader: () =>
                      WorkspaceSimilarityAnalyzer.findSimilarBusinessRules(
                        index: _controller.searchIndexService,
                        projectId: _controller.project!.id,
                        featureId: _controller.project!.activeFeatureId,
                        rule: rule,
                      ),
                ),
              ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final total = constraints.maxWidth;
                  final chatWidth = (total * _chatFraction)
                      .clamp(280.0, math.max(280.0, total - 420))
                      .toDouble();
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        width: chatWidth,
                        child: _RuleDetailChatPane(
                          controller: _controller,
                          rule: rule,
                          canEdit: widget.canEdit,
                          onSend: _sendChat,
                          pickAttachments: widget.pickAttachments,
                          pasteAttachments: widget.pasteAttachments,
                          hasClipboardMedia: widget.hasClipboardMedia,
                          pasteClipboardMedia: widget.pasteClipboardMedia,
                        ),
                      ),
                      SpecSplitHandle(
                        key: const ValueKey('rule-detail-split-handle'),
                        onHorizontalDragDown: (details) {
                          _dragStartX = details.globalPosition.dx;
                          _dragStartFraction = _chatFraction;
                        },
                        onHorizontalDragUpdate: (details) {
                          if (total <= 0) return;
                          final delta = details.globalPosition.dx - _dragStartX;
                          setState(() {
                            _chatFraction = (_dragStartFraction + delta / total)
                                .clamp(0.2, 0.7);
                          });
                        },
                        onDoubleTap: () => setState(
                          () => _chatFraction = _defaultChatFraction,
                        ),
                      ),
                      Expanded(child: _buildDocumentPane(context, rule)),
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

  Widget _buildMissingRule(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 12,
        children: [
          const Text('Cette règle de gestion n’existe plus.'),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context, BusinessRuleSpec rule) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final pending = _saveTimer?.isActive ?? false;
    return Container(
      color: SpecForgeGlass.fill(colors),
      padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
      child: Row(
        spacing: 10,
        children: [
          Icon(Icons.article_outlined, color: colors.primary),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Règle détaillée · ${rule.code} — ${rule.title}',
                  key: const ValueKey('rule-detail-title'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  !widget.canEdit
                      ? 'Lecture seule'
                      : (pending
                            ? 'Modification en cours…'
                            : 'Enregistré automatiquement'),
                  key: const ValueKey('rule-detail-save-status'),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          SegmentedButton<BusinessRuleDetailViewMode>(
            key: const ValueKey('rule-detail-mode'),
            showSelectedIcon: false,
            style: const ButtonStyle(visualDensity: VisualDensity.compact),
            segments: [
              if (widget.canEdit)
                const ButtonSegment(
                  value: BusinessRuleDetailViewMode.edit,
                  icon: Icon(Icons.edit_note_rounded, size: 16),
                  label: Text('Édition'),
                ),
              if (widget.canEdit)
                const ButtonSegment(
                  value: BusinessRuleDetailViewMode.split,
                  icon: Icon(Icons.vertical_split_outlined, size: 16),
                  label: Text('Côte à côte'),
                ),
              const ButtonSegment(
                value: BusinessRuleDetailViewMode.preview,
                icon: Icon(Icons.visibility_outlined, size: 16),
                label: Text('Aperçu'),
              ),
            ],
            selected: {_mode},
            onSelectionChanged: (value) => setState(() => _mode = value.first),
          ),
          IconButton(
            key: const ValueKey('rule-detail-full-preview'),
            tooltip: 'Aperçu complet (Mermaid, export)',
            icon: const Icon(Icons.open_in_full_rounded),
            onPressed: () => unawaited(_openFullPreview(rule)),
          ),
          IconButton(
            key: const ValueKey('rule-detail-close'),
            tooltip: 'Fermer',
            icon: const Icon(Icons.close_rounded),
            onPressed: _close,
          ),
        ],
      ),
    );
  }

  Widget _buildDocumentPane(BuildContext context, BusinessRuleSpec rule) {
    final colors = Theme.of(context).colorScheme;
    final showEditor =
        widget.canEdit && _mode != BusinessRuleDetailViewMode.preview;
    final showPreview =
        !widget.canEdit || _mode != BusinessRuleDetailViewMode.edit;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showEditor) _buildToolbar(context, rule),
        if (showEditor) const Divider(height: 1, thickness: 1),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (showEditor) Expanded(child: _buildEditor(context)),
              if (showEditor && showPreview)
                VerticalDivider(width: 1, color: colors.outlineVariant),
              if (showPreview) Expanded(child: _buildPreview(context, rule)),
            ],
          ),
        ),
        const Divider(height: 1, thickness: 1),
        SizedBox(height: 190, child: _buildAttachmentsZone(context, rule)),
      ],
    );
  }

  Widget _buildEditor(BuildContext context) {
    final theme = Theme.of(context);
    return Focus(
      onKeyEvent: _handleEditorKey,
      child: TextField(
        key: const ValueKey('rule-detail-editor'),
        controller: _text,
        focusNode: _editorFocus,
        maxLines: null,
        expands: true,
        textAlignVertical: TextAlignVertical.top,
        keyboardType: TextInputType.multiline,
        style: theme.textTheme.bodyMedium?.copyWith(
          fontFamily: 'Consolas',
          fontFamilyFallback: const ['Courier New', 'monospace'],
          height: 1.45,
        ),
        decoration: const InputDecoration(
          border: InputBorder.none,
          contentPadding: EdgeInsets.all(16),
          hintText:
              '# Objectif\n\nRédigez la règle détaillée en Markdown : contexte, '
              'déclencheur, conditions, calculs, exemples (tableaux), '
              'cas limites, messages d’erreur, diagrammes Mermaid…\n\n'
              'Ctrl+V colle une image (ajoutée aux pièces jointes).',
        ),
      ),
    );
  }

  Widget _buildToolbar(BuildContext context, BusinessRuleSpec rule) {
    final colors = Theme.of(context).colorScheme;
    final images = rule.detailAttachments.where((a) => a.isImage).toList();
    Widget button(
      String id,
      String tooltip,
      IconData icon,
      VoidCallback onPressed,
    ) => IconButton(
      key: ValueKey('rule-detail-tool-$id'),
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      iconSize: 18,
      icon: Icon(icon),
      onPressed: onPressed,
    );
    Widget heading(int level) => TextButton(
      key: ValueKey('rule-detail-tool-h$level'),
      style: TextButton.styleFrom(
        visualDensity: VisualDensity.compact,
        minimumSize: const Size(32, 32),
        padding: const EdgeInsets.symmetric(horizontal: 6),
      ),
      onPressed: () => _prefixLines((_) => '${'#' * level} '),
      child: Text(
        'H$level',
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
    );
    Widget separator() => SizedBox(
      height: 20,
      child: VerticalDivider(width: 12, color: colors.outlineVariant),
    );
    return Container(
      color: SpecForgeGlass.fill(colors),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            heading(1),
            heading(2),
            heading(3),
            separator(),
            button(
              'bold',
              'Gras (Ctrl+B)',
              Icons.format_bold_rounded,
              () => _wrapSelection('**', '**', 'texte en gras'),
            ),
            button(
              'italic',
              'Italique (Ctrl+I)',
              Icons.format_italic_rounded,
              () => _wrapSelection('*', '*', 'texte en italique'),
            ),
            button(
              'strike',
              'Barré',
              Icons.format_strikethrough_rounded,
              () => _wrapSelection('~~', '~~', 'texte barré'),
            ),
            button(
              'code',
              'Code en ligne',
              Icons.code_rounded,
              () => _wrapSelection('`', '`', 'code'),
            ),
            button(
              'code-block',
              'Bloc de code',
              Icons.integration_instructions_outlined,
              () => _insertBlock('```\ncode\n```'),
            ),
            separator(),
            button(
              'bullets',
              'Liste à puces',
              Icons.format_list_bulleted_rounded,
              () => _prefixLines((_) => '- '),
            ),
            button(
              'numbered',
              'Liste numérotée',
              Icons.format_list_numbered_rounded,
              () => _prefixLines((i) => '${i + 1}. '),
            ),
            button(
              'checklist',
              'Liste de contrôle',
              Icons.checklist_rounded,
              () => _prefixLines((_) => '- [ ] '),
            ),
            button(
              'quote',
              'Citation',
              Icons.format_quote_rounded,
              () => _prefixLines((_) => '> '),
            ),
            separator(),
            button('link', 'Lien (Ctrl+K)', Icons.link_rounded, _insertLink),
            button(
              'table',
              'Tableau',
              Icons.table_chart_outlined,
              () => _insertBlock(
                '| Cas | Entrée | Résultat attendu |\n'
                '| --- | --- | --- |\n'
                '| Nominal |  |  |\n'
                '| Limite |  |  |\n'
                '| Erreur |  |  |',
              ),
            ),
            PopupMenuButton<VibeChatAttachment>(
              key: const ValueKey('rule-detail-tool-image'),
              tooltip: 'Insérer une image jointe',
              icon: const Icon(Icons.image_outlined, size: 18),
              enabled: images.isNotEmpty,
              onSelected: _insertAttachmentImage,
              itemBuilder: (context) => [
                for (final image in images)
                  PopupMenuItem(value: image, child: Text(image.name)),
              ],
            ),
            button(
              'rule',
              'Ligne horizontale',
              Icons.horizontal_rule_rounded,
              () => _insertBlock('---'),
            ),
            button(
              'mermaid',
              'Diagramme Mermaid',
              Icons.account_tree_outlined,
              () => _insertBlock(
                '```mermaid\nflowchart TD\n  A[Déclencheur] --> B{Condition ?}\n'
                '  B -- Oui --> C[Effet]\n  B -- Non --> D[Message d’erreur]\n```',
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAttachmentsZone(BuildContext context, BusinessRuleSpec rule) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final docs = rule.detailAttachments;
    return Container(
      key: const ValueKey('rule-detail-attachments'),
      color: SpecForgeGlass.fill(colors),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          Row(
            spacing: 8,
            children: [
              Icon(Icons.attach_file_rounded, size: 16, color: colors.primary),
              Expanded(
                child: Text(
                  'Pièces jointes (${docs.length}) · Excel, Word, PDF, images, '
                  'CSV… transmises à l’IA à chaque échange',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (_importing)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              if (widget.canEdit) ...[
                OutlinedButton.icon(
                  key: const ValueKey('rule-detail-import'),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: _importing
                      ? null
                      : () => unawaited(
                          _importFrom(
                            widget.pickAttachments ??
                                VibeChatAttachment.pickFiles,
                            failurePrefix: 'Import impossible',
                          ),
                        ),
                  icon: const Icon(Icons.upload_file_rounded, size: 16),
                  label: const Text('Importer'),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('rule-detail-paste'),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: _importing
                      ? null
                      : () => unawaited(
                          _importFrom(
                            widget.pasteAttachments ??
                                VibeChatAttachment.fromClipboard,
                            failurePrefix: 'Collage impossible',
                            emptyMessage: 'Le presse-papiers ne contient ni fichier, ni image, ni texte.',
                          ),
                        ),
                  icon: const Icon(Icons.content_paste_rounded, size: 16),
                  label: const Text('Coller'),
                ),
              ],
            ],
          ),
          if (_attachmentError != null)
            Text(
              _attachmentError!,
              key: const ValueKey('rule-detail-attachment-error'),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(color: colors.error),
            ),
          Expanded(
            child: docs.isEmpty
                ? Center(
                    child: Text(
                      widget.canEdit
                          ? 'Importez ou collez des fichiers (tableaux Excel de '
                                'calcul, documents Word, captures…) pour que '
                                'l’IA s’en serve pour rédiger la règle.'
                          : 'Aucune pièce jointe.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  )
                : ListView.separated(
                    itemCount: docs.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 2),
                    itemBuilder: (context, i) =>
                        _buildAttachmentTile(context, docs[i], i),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildAttachmentTile(
    BuildContext context,
    VibeChatAttachment doc,
    int index,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final large = doc.bytes.length > _largeAttachmentBytes;
    return Material(
      key: ValueKey('rule-detail-attachment-$index'),
      color: SpecForgeGlass.fill(colors),
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: Row(
          spacing: 8,
          children: [
            Icon(_iconForAttachment(doc), size: 18, color: colors.primary),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    doc.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    '${doc.mimeType} · ${_formatSize(doc.bytes.isNotEmpty ? doc.bytes.length : (doc.textContent?.length ?? 0))}'
                    '${large ? ' · volumineux : augmente le coût des échanges IA' : ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: large ? colors.error : colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (widget.canEdit && doc.isImage)
              IconButton(
                key: ValueKey('rule-detail-attachment-insert-$index'),
                tooltip: 'Insérer dans le document',
                visualDensity: VisualDensity.compact,
                iconSize: 16,
                icon: const Icon(Icons.add_photo_alternate_outlined),
                onPressed: () => _insertAttachmentImage(doc),
              ),
            if (widget.canEdit)
              IconButton(
                key: ValueKey('rule-detail-attachment-remove-$index'),
                tooltip: 'Retirer la pièce jointe',
                visualDensity: VisualDensity.compact,
                iconSize: 16,
                icon: const Icon(Icons.close_rounded),
                onPressed: () => unawaited(
                  _controller.removeBusinessRuleDetailAttachment(
                    widget.ruleId,
                    doc.name,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Volet de chat IA dédié à la rédaction de la règle détaillée.
class _RuleDetailChatPane extends StatefulWidget {
  const _RuleDetailChatPane({
    required this.controller,
    required this.rule,
    required this.canEdit,
    required this.onSend,
    this.pickAttachments,
    this.pasteAttachments,
    this.hasClipboardMedia,
    this.pasteClipboardMedia,
  });

  final SpecForgeController controller;
  final BusinessRuleSpec rule;
  final bool canEdit;
  final Future<void> Function(
    String text, {
    List<VibeChatAttachment> attachments,
    bool requestsMoreQuestions,
  })
  onSend;
  final BusinessRuleAttachmentLoader? pickAttachments;
  final BusinessRuleAttachmentLoader? pasteAttachments;
  final bool Function()? hasClipboardMedia;
  final BusinessRuleAttachmentLoader? pasteClipboardMedia;

  @override
  State<_RuleDetailChatPane> createState() => _RuleDetailChatPaneState();
}

class _RuleDetailChatPaneState extends State<_RuleDetailChatPane> {
  static const String _keyPrefix = 'rule-detail-chat';
  static const String _agentTitle = 'Analyste règles de gestion';

  final ScrollController _scroll = ScrollController();
  int _lastCount = 0;

  SpecForgeController get _controller => widget.controller;
  String get _ruleId => widget.rule.id;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  void _send(
    String text, {
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    bool requestsMoreQuestions = false,
  }) {
    unawaited(
      widget.onSend(
        text,
        attachments: attachments,
        requestsMoreQuestions: requestsMoreQuestions,
      ),
    );
  }

  List<String> _quickPrompts() => <String>[
    if (widget.rule.detailAttachments.isNotEmpty)
      'Rédige la règle détaillée complète à partir des pièces jointes.'
    else
      'Rédige la règle détaillée complète à partir de la définition de la règle.',
    'Ajoute des exemples chiffrés sous forme de tableau (cas nominaux, limites et erreurs).',
    'Ajoute un diagramme Mermaid du déroulement de la règle.',
    'Liste les cas limites et exceptions à traiter, avec le comportement attendu.',
  ];

  @override
  Widget build(BuildContext context) {
    final messages = widget.rule.detailChatMessages;
    if (messages.length != _lastCount) {
      _lastCount = messages.length;
      _scrollToBottom();
    }
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final busy = _controller.isSending;
    final sendingThis = _controller.isSendingBusinessRuleDetail(_ruleId);
    final canChat = widget.canEdit;

    return Column(
      key: const ValueKey('rule-detail-chat-pane'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          color: SpecForgeGlass.fill(colors),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            spacing: 8,
            children: [
              Icon(Icons.auto_awesome_rounded, size: 18, color: colors.primary),
              Expanded(
                child: Text(
                  _agentTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              SpecChatContextButton(
                keyPrefix: _keyPrefix,
                onPressed: () {
                  final inspection = _controller
                      .inspectBusinessRuleDetailAiContext(_ruleId);
                  if (inspection == null) return;
                  showSpecAiContextDialog(context, inspection: inspection);
                },
              ),
              if (canChat && messages.isNotEmpty)
                IconButton(
                  key: const ValueKey('$_keyPrefix-ask-more'),
                  tooltip: '+ Questions',
                  icon: const Icon(Icons.quiz_outlined, size: 18),
                  onPressed: busy
                      ? null
                      : () => _send('', requestsMoreQuestions: true),
                ),
              if (canChat && messages.isNotEmpty)
                IconButton(
                  key: const ValueKey('$_keyPrefix-clear'),
                  tooltip: 'Effacer la conversation',
                  icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                  onPressed: busy
                      ? null
                      : () => unawaited(
                          _controller.clearBusinessRuleDetailChat(_ruleId),
                        ),
                ),
            ],
          ),
        ),
        const Divider(height: 1, thickness: 1),
        Expanded(
          child: messages.isEmpty && !sendingThis
              ? SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 12,
                    children: [
                      Text(
                        'Décrivez la règle, collez un tableau Excel de calcul ou '
                        'un document Word : l’assistant rédige la règle détaillée '
                        'en Markdown (conditions, calculs, exemples, cas limites, '
                        'diagrammes) et pose des questions si besoin.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      if (canChat)
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final (i, prompt) in _quickPrompts().indexed)
                              ActionChip(
                                key: ValueKey('$_keyPrefix-quick-$i'),
                                label: Text(prompt),
                                onPressed: busy ? null : () => _send(prompt),
                              ),
                          ],
                        ),
                    ],
                  ),
                )
              : ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.all(12),
                  itemCount: messages.length + (sendingThis ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (index == messages.length) {
                      return SpecStreamingBubble(
                        keyPrefix: _keyPrefix,
                        agentTitle: _agentTitle,
                        status: _controller.streamingStatus,
                        partialText: _controller.streamingMessage,
                        toolTraces: _controller.streamingToolTraces,
                        startedAt: _controller.streamingStartedAt,
                        liveUsage: _controller.streamingLiveUsage,
                        streamedCharCount: _controller.streamingCharCount,
                        onStop: _controller.stopAiGeneration,
                      );
                    }
                    final message = messages[index];
                    return SpecChatMessageTile(
                      keyPrefix: _keyPrefix,
                      message: message,
                      sending: busy || !canChat,
                      aiService: _controller.aiService,
                      onSubmitAskUser: (answers) =>
                          _controller.submitBusinessRuleDetailAskUserAnswers(
                            _ruleId,
                            message.id,
                            answers,
                          ),
                      onAskMore: (answers) =>
                          _controller.submitBusinessRuleDetailAskUserAnswers(
                            _ruleId,
                            message.id,
                            answers,
                            askMore: true,
                          ),
                      onSkipAskUser: () => _controller
                          .skipBusinessRuleDetailAskUser(_ruleId, message.id),
                      onRetry: () =>
                          _controller.retryLastBusinessRuleDetailTurn(_ruleId),
                    );
                  },
                ),
        ),
        if (canChat)
          SpecChatComposer(
            conversationUsages: messages.map((m) => m.usage),
            workshopCollab: WorkshopCollabTargetFactory.build(
              controller: _controller,
              scopeKey:
                  'rule_detail:${_controller.project?.id ?? 'workspace'}:${widget.rule.id}',
              workshopKind: SpecWorkshopKind.businessRuleDetail,
              title: 'Règle ${widget.rule.code} — ${widget.rule.title}',
              contextInspectionBuilder: () => _controller
                  .inspectBusinessRuleDetailAiContext(widget.rule.id),
              onApplyToNativeAgent: (prompt) async => _send(prompt),
            ),
            keyPrefix: _keyPrefix,
            sending: busy,
            hintText: 'Préciser ou générer la règle ${widget.rule.code}…',
            onSend: (text, attachments) =>
                _send(text, attachments: attachments),
            onStop: _controller.stopAiGeneration,
            pickAttachments: widget.pickAttachments,
            pasteAttachments: widget.pasteAttachments,
            hasClipboardMedia: widget.hasClipboardMedia,
            pasteClipboardMedia: widget.pasteClipboardMedia,
          ),
      ],
    );
  }
}
