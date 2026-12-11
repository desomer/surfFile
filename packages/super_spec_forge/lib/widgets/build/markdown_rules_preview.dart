/// Aperçu Markdown natif léger pour la lecture des règles, consignes techniques
/// et dossiers OpenSpec ([MarkdownRulesPreview], [MarkdownInlineContent]).
library;

import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../models/run/user_story_wizard_models.dart';

/// Résolveur optionnel transformant une référence relative Markdown (ex.
/// `attachments/capture-a1b2c3.png`) en [File] local affichable.
typedef MarkdownImageFileResolver = File? Function(String href);

/// Rend un texte Markdown formaté (titres, tableaux GFM, citations, listes
/// imbriquées, cases à cocher, blocs de code, images locales zoomables et liens
/// cliquables) directement dans un flux vertical non scrollable.
class MarkdownInlineContent extends StatelessWidget {
  /// Crée un bloc de rendu Markdown inline sélectionnable.
  const MarkdownInlineContent({
    required this.markdown,
    this.selectable = true,
    this.imageFileResolver,
    this.onTapLink,
    super.key,
  });

  /// Texte Markdown source à afficher.
  final String markdown;

  /// Enveloppe le rendu dans une [SelectionArea] pour permettre la copie.
  final bool selectable;

  /// Résolveur optionnel d'images locales (`![alt](attachments/...)`).
  final MarkdownImageFileResolver? imageFileResolver;

  /// Callback déclenché lorsqu'un lien Markdown (`[label](href)`) est cliqué.
  final ValueChanged<String>? onTapLink;

  @override
  Widget build(BuildContext context) {
    final trimmed = markdown.trim();
    if (trimmed.isEmpty) return const SizedBox.shrink();
    final blocks = _parseMarkdownBlocks(markdown);
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final block in blocks)
          _buildMarkdownBlockWidget(
            context,
            block,
            imageFileResolver: imageFileResolver,
            onTapLink: onTapLink,
          ),
      ],
    );
    return selectable ? SelectionArea(child: content) : content;
  }
}

/// Affiche un contenu Markdown formaté (titres, tableaux GFM, citations,
/// listes, cases à cocher, blocs de code et styles en ligne) dans un panneau
/// scrollable et sélectionnable homogène avec le thème de l'application.
class MarkdownRulesPreview extends StatelessWidget {
  /// Crée un aperçu Markdown encadré avec [label] et [helperText] optionnels.
  const MarkdownRulesPreview({
    required this.markdown,
    required this.label,
    this.helperText,
    this.emptyPlaceholder = 'Aucun contenu saisi.',
    this.onOpenFullViewer,
    super.key,
  });

  /// Texte Markdown source à rendre.
  final String markdown;

  /// Titre du panneau affiché en en-tête.
  final String label;

  /// Indication optionnelle affichée sous le panneau.
  final String? helperText;

  /// Message affiché lorsque [markdown] est vide.
  final String emptyPlaceholder;

  /// Callback optionnelle ouvrant le visualiseur HTML complet.
  final VoidCallback? onOpenFullViewer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final trimmed = markdown.trim();
    final blocks = trimmed.isEmpty
        ? const <_MdBlock>[]
        : _parseMarkdownBlocks(markdown);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              color: colors.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: colors.outline.withValues(alpha: 0.7)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLow,
                    border: Border(
                      bottom: BorderSide(
                        color: colors.outlineVariant.withValues(alpha: 0.75),
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.visibility_outlined,
                        size: 15,
                        color: colors.primary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (onOpenFullViewer != null && trimmed.isNotEmpty)
                        Tooltip(
                          message: 'Ouvrir dans le visualiseur complet',
                          child: InkWell(
                            borderRadius: BorderRadius.circular(6),
                            onTap: onOpenFullViewer,
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Icon(
                                Icons.open_in_new_rounded,
                                size: 15,
                                color: colors.primary,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: trimmed.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.all(14),
                          child: Text(
                            emptyPlaceholder,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        )
                      : SelectionArea(
                          child: ListView.builder(
                            padding: const EdgeInsets.all(14),
                            itemCount: blocks.length,
                            itemBuilder: (context, index) =>
                                _buildMarkdownBlockWidget(
                                  context,
                                  blocks[index],
                                ),
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
        if (helperText != null && helperText!.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
            child: Text(
              helperText!,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 11.5,
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }
}

Widget _buildMarkdownBlockWidget(
  BuildContext context,
  _MdBlock block, {
  MarkdownImageFileResolver? imageFileResolver,
  ValueChanged<String>? onTapLink,
}) {
  final theme = Theme.of(context);
  final colors = theme.colorScheme;

    return switch (block) {
      _MdImageBlock(:final alt, :final href) => _MdImageView(
        alt: alt,
        href: href,
        imageFileResolver: imageFileResolver,
        onTapLink: onTapLink,
      ),
      _MdHeadingBlock(:final level, :final text) => Padding(
        padding: EdgeInsets.only(
          top: level <= 2 ? 10 : 8,
          bottom: level <= 2 ? 5 : 3,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text.rich(
              _parseInlineSpans(
                text,
                baseStyle: (switch (level) {
                  1 => theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: colors.primary,
                  ),
                  2 => theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colors.onSurface,
                  ),
                  3 => theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colors.onSurface,
                  ),
                  4 => theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colors.onSurface,
                  ),
                  _ => theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: colors.onSurfaceVariant,
                  ),
                })!,
                colors: colors,
                onTapLink: onTapLink,
              ),
            ),
            if (level <= 2)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Divider(
                  height: 1,
                  color: colors.outlineVariant.withValues(alpha: 0.65),
                ),
              ),
          ],
        ),
      ),
      _MdTableBlock(:final headers, :final alignments, :final rows) =>
        _MdTableView(
          headers: headers,
          alignments: alignments,
          rows: rows,
        ),
      _MdBlockquoteBlock(:final text) => Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        decoration: BoxDecoration(
          color: colors.surfaceContainerLow.withValues(alpha: 0.65),
          borderRadius: const BorderRadius.only(
            topRight: Radius.circular(6),
            bottomRight: Radius.circular(6),
          ),
          border: Border(
            left: BorderSide(
              color: colors.primary.withValues(alpha: 0.75),
              width: 3,
            ),
          ),
        ),
        child: Text.rich(
          _parseInlineSpans(
            text,
            baseStyle: theme.textTheme.bodySmall!.copyWith(
              height: 1.45,
              color: colors.onSurfaceVariant,
            ),
            colors: colors,
            onTapLink: onTapLink,
          ),
        ),
      ),
      _MdCodeBlock(:final language, :final code) => Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: colors.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (language.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  language,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontFamily: 'monospace',
                  ),
                ),
              ),
            Text(
              code,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 12,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
      _MdListItemBlock(
        :final indent,
        :final marker,
        :final checked,
        :final text,
      ) =>
        Padding(
          padding: EdgeInsets.only(
            left: (indent * 16.0).clamp(0.0, 64.0),
            top: 2,
            bottom: 2,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (checked != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2, right: 6),
                  child: Icon(
                    checked
                        ? Icons.check_box_rounded
                        : Icons.check_box_outline_blank_rounded,
                    size: 15,
                    color: checked ? colors.primary : colors.onSurfaceVariant,
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Text(
                    marker,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: colors.primary,
                      height: 1.45,
                    ),
                  ),
                ),
              Expanded(
                child: Text.rich(
                  _parseInlineSpans(
                    text,
                    baseStyle: theme.textTheme.bodySmall!.copyWith(
                      height: 1.45,
                      color: colors.onSurface,
                    ),
                    colors: colors,
                    onTapLink: onTapLink,
                  ),
                ),
              ),
            ],
          ),
        ),
      _MdDividerBlock() => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Divider(height: 1, color: colors.outlineVariant),
      ),
      _MdParagraphBlock(:final text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Text.rich(
          _parseInlineSpans(
            text,
            baseStyle: theme.textTheme.bodySmall!.copyWith(
              height: 1.45,
              color: colors.onSurface,
            ),
            colors: colors,
            onTapLink: onTapLink,
          ),
        ),
      ),
    };
}

class _MdImageView extends StatelessWidget {
  const _MdImageView({
    required this.alt,
    required this.href,
    this.imageFileResolver,
    this.onTapLink,
  });

  final String alt;
  final String href;
  final MarkdownImageFileResolver? imageFileResolver;
  final ValueChanged<String>? onTapLink;

  void _openZoomDialog(BuildContext context, File file) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        insetPadding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100, maxHeight: 820),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
                child: Row(
                  spacing: 8,
                  children: [
                    const Icon(Icons.image_outlined, size: 18),
                    Expanded(
                      child: Text(
                        alt.isNotEmpty ? alt : href,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(dialogContext).textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    if (onTapLink != null)
                      TextButton.icon(
                        onPressed: () => onTapLink!(href),
                        icon: const Icon(Icons.open_in_new_rounded, size: 16),
                        label: const Text('Ouvrir'),
                      ),
                    IconButton(
                      tooltip: 'Fermer',
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: InteractiveViewer(
                  minScale: 0.5,
                  maxScale: 5.0,
                  child: Center(
                    child: Image.file(file, fit: BoxFit.contain),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final file = imageFileResolver?.call(href);
    final exists = file != null && file.existsSync();

    if (!exists) {
      return Container(
        key: ValueKey('md-image-missing-$href'),
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: colors.outlineVariant),
        ),
        child: Row(
          spacing: 8,
          children: [
            Icon(
              Icons.broken_image_outlined,
              size: 18,
              color: colors.onSurfaceVariant,
            ),
            Expanded(
              child: Text(
                alt.isNotEmpty
                    ? 'Image introuvable : $alt ($href)'
                    : 'Image introuvable : $href',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      key: ValueKey('md-image-$href'),
      margin: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => _openZoomDialog(context, file),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 340),
              child: Center(
                child: Image.file(
                  file,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      'Impossible de décoder l’image ($href).',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.error,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            color: colors.surfaceContainerLowest,
            child: Row(
              spacing: 6,
              children: [
                Icon(Icons.image_outlined, size: 14, color: colors.primary),
                Expanded(
                  child: Text(
                    alt.isNotEmpty ? alt : href,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
                Tooltip(
                  message: 'Agrandir l’image',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: () => _openZoomDialog(context, file),
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: Icon(
                        Icons.zoom_in_rounded,
                        size: 16,
                        color: colors.primary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MdTableView extends StatefulWidget {
  const _MdTableView({
    required this.headers,
    required this.alignments,
    required this.rows,
  });

  final List<String> headers;
  final List<TextAlign> alignments;
  final List<List<String>> rows;

  @override
  State<_MdTableView> createState() => _MdTableViewState();
}

class _MdTableViewState extends State<_MdTableView> {
  final ScrollController _horizontalController = ScrollController();

  @override
  void dispose() {
    _horizontalController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final colCount = widget.headers.length;
    if (colCount == 0) return const SizedBox.shrink();

    final headerStyle = theme.textTheme.labelMedium!.copyWith(
      fontWeight: FontWeight.w700,
      color: colors.onSurface,
      height: 1.35,
    );
    final cellStyle = theme.textTheme.bodySmall!.copyWith(
      height: 1.45,
      color: colors.onSurface,
    );

    final colMaxChars = List<int>.generate(colCount, (c) {
      var maxLen = _maxVisibleLineLength(widget.headers[c]);
      for (final row in widget.rows) {
        if (c < row.length) {
          final len = _maxVisibleLineLength(row[c]);
          if (len > maxLen) maxLen = len;
        }
      }
      return maxLen;
    });

    const compactCharThreshold = 24;
    final isCompact = <bool>[
      for (final len in colMaxChars) len <= compactCharThreshold,
    ];
    final compactWidths = <double>[
      for (final len in colMaxChars) (len * 8.2 + 28.0).clamp(56.0, 224.0),
    ];
    final wideMinWidths = <double>[
      for (final len in colMaxChars) (len * 6.5 + 28.0).clamp(200.0, 360.0),
    ];

    var totalMinWidth = 0.0;
    for (var c = 0; c < colCount; c++) {
      totalMinWidth += isCompact[c] ? compactWidths[c] : 200.0;
    }

    final hasWideColumn = isCompact.any((compact) => !compact);

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: colors.outlineVariant.withValues(alpha: 0.75),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final availableWidth = constraints.maxWidth.isFinite
              ? constraints.maxWidth
              : totalMinWidth;
          if (availableWidth <= 0) return const SizedBox.shrink();
          final needsScroll = totalMinWidth > availableWidth;

          final columnWidths = <int, TableColumnWidth>{};
          var scrollTableWidth = 0.0;

          if (needsScroll) {
            for (var c = 0; c < colCount; c++) {
              final w = isCompact[c] ? compactWidths[c] : wideMinWidths[c];
              columnWidths[c] = FixedColumnWidth(w);
              scrollTableWidth += w;
            }
          } else if (hasWideColumn) {
            for (var c = 0; c < colCount; c++) {
              if (isCompact[c]) {
                columnWidths[c] = FixedColumnWidth(compactWidths[c]);
              } else {
                columnWidths[c] = FlexColumnWidth(
                  colMaxChars[c].clamp(24, 160).toDouble(),
                );
              }
            }
          } else {
            for (var c = 0; c < colCount; c++) {
              columnWidths[c] = FlexColumnWidth(compactWidths[c]);
            }
          }

          final table = Table(
            columnWidths: columnWidths,
            defaultVerticalAlignment: TableCellVerticalAlignment.top,
            border: TableBorder.symmetric(
              inside: BorderSide(
                color: colors.outlineVariant.withValues(alpha: 0.45),
              ),
            ),
            children: [
              TableRow(
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHigh.withValues(alpha: 0.72),
                  border: Border(
                    bottom: BorderSide(
                      color: colors.outlineVariant.withValues(alpha: 0.9),
                    ),
                  ),
                ),
                children: [
                  for (var c = 0; c < colCount; c++)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      child: Text.rich(
                        _parseInlineSpans(
                          widget.headers[c],
                          baseStyle: headerStyle,
                          colors: colors,
                        ),
                        textAlign: widget.alignments[c],
                      ),
                    ),
                ],
              ),
              for (var r = 0; r < widget.rows.length; r++)
                TableRow(
                  decoration: r.isOdd
                      ? BoxDecoration(
                          color: colors.surfaceContainerLow.withValues(
                            alpha: 0.5,
                          ),
                        )
                      : null,
                  children: [
                    for (var c = 0; c < colCount; c++)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        child: Text.rich(
                          _parseInlineSpans(
                            c < widget.rows[r].length ? widget.rows[r][c] : '',
                            baseStyle: cellStyle,
                            colors: colors,
                          ),
                          textAlign: widget.alignments[c],
                        ),
                      ),
                  ],
                ),
            ],
          );

          if (!needsScroll) {
            return table;
          }

          return Scrollbar(
            controller: _horizontalController,
            thumbVisibility: true,
            child: SingleChildScrollView(
              controller: _horizontalController,
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: scrollTableWidth,
                child: table,
              ),
            ),
          );
        },
      ),
    );
  }
}

sealed class _MdBlock {
  const _MdBlock();
}

final class _MdHeadingBlock extends _MdBlock {
  const _MdHeadingBlock({required this.level, required this.text});

  final int level;
  final String text;
}

final class _MdImageBlock extends _MdBlock {
  const _MdImageBlock({required this.alt, required this.href});

  final String alt;
  final String href;
}

final class _MdTableBlock extends _MdBlock {
  const _MdTableBlock({
    required this.headers,
    required this.alignments,
    required this.rows,
  });

  final List<String> headers;
  final List<TextAlign> alignments;
  final List<List<String>> rows;
}

final class _MdBlockquoteBlock extends _MdBlock {
  const _MdBlockquoteBlock({required this.text});

  final String text;
}

final class _MdCodeBlock extends _MdBlock {
  const _MdCodeBlock({required this.language, required this.code});

  final String language;
  final String code;
}

final class _MdListItemBlock extends _MdBlock {
  const _MdListItemBlock({
    required this.indent,
    required this.marker,
    required this.text,
    this.checked,
  });

  final int indent;
  final String marker;
  final bool? checked;
  final String text;
}

final class _MdDividerBlock extends _MdBlock {
  const _MdDividerBlock();
}

final class _MdParagraphBlock extends _MdBlock {
  const _MdParagraphBlock({required this.text});

  final String text;
}

List<_MdBlock> _parseMarkdownBlocks(String raw) {
  final lines = raw.replaceAll('\r\n', '\n').split('\n');
  final blocks = <_MdBlock>[];
  var inCode = false;
  var codeLang = '';
  final codeBuffer = StringBuffer();

  final headingRe = RegExp(r'^(#{1,6})\s+(.*)$');
  final imageRe = RegExp(r'^!\[([^\]]*)\]\(([^\)\n]+)\)$');
  final taskRe = RegExp(r'^(\s*)[-*]\s+\[([ xX])\]\s+(.*)$');
  final bulletRe = RegExp(r'^(\s*)[-*]\s+(.*)$');
  final orderedRe = RegExp(r'^(\s*)(\d+\.)\s+(.*)$');
  final dividerRe = RegExp(r'^\s*([-*_])\1{2,}\s*$');

  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    final trimmed = line.trim();
    if (trimmed.startsWith('```')) {
      if (!inCode) {
        inCode = true;
        codeLang = trimmed.substring(3).trim();
        codeBuffer.clear();
      } else {
        blocks.add(
          _MdCodeBlock(
            language: codeLang,
            code: codeBuffer.toString().trimRight(),
          ),
        );
        inCode = false;
        codeLang = '';
        codeBuffer.clear();
      }
      continue;
    }

    if (inCode) {
      codeBuffer.writeln(line);
      continue;
    }

    if (trimmed.isEmpty) continue;

    if (dividerRe.hasMatch(line)) {
      blocks.add(const _MdDividerBlock());
      continue;
    }

    if (imageRe.firstMatch(trimmed) case final m?) {
      blocks.add(
        _MdImageBlock(alt: m.group(1)!.trim(), href: m.group(2)!.trim()),
      );
      continue;
    }

    if (headingRe.firstMatch(trimmed) case final m?) {
      blocks.add(
        _MdHeadingBlock(level: m.group(1)!.length, text: m.group(2)!.trim()),
      );
      continue;
    }

    if (trimmed.startsWith('>')) {
      final quoteLines = <String>[];
      var j = i;
      while (j < lines.length) {
        final qTrimmed = lines[j].trim();
        if (!qTrimmed.startsWith('>')) break;
        var content = qTrimmed.substring(1);
        if (content.startsWith(' ')) content = content.substring(1);
        quoteLines.add(content);
        j++;
      }
      blocks.add(_MdBlockquoteBlock(text: quoteLines.join('\n').trim()));
      i = j - 1;
      continue;
    }

    // Détection d'un tableau GFM : ligne d'en-tête avec `|` suivie d'une ligne
    // séparatrice d'alignement (`| :--- | :---: | ---: |`).
    if (i + 1 < lines.length && _containsUnescapedPipe(line)) {
      final alignments = _tryParseTableSeparator(lines[i + 1]);
      if (alignments != null) {
        final headers = _splitTableRow(line);
        if (headers.isNotEmpty && headers.length == alignments.length) {
          final rows = <List<String>>[];
          var j = i + 2;
          while (j < lines.length) {
            final rowLine = lines[j];
            final rowTrimmed = rowLine.trim();
            if (rowTrimmed.isEmpty ||
                rowTrimmed.startsWith('```') ||
                rowTrimmed.startsWith('>') ||
                headingRe.hasMatch(rowTrimmed) ||
                dividerRe.hasMatch(rowLine) ||
                !_containsUnescapedPipe(rowLine)) {
              break;
            }
            final rawCells = _splitTableRow(rowLine);
            final normalized = List<String>.generate(
              headers.length,
              (c) => c < rawCells.length ? rawCells[c] : '',
            );
            rows.add(normalized);
            j++;
          }
          blocks.add(
            _MdTableBlock(
              headers: headers,
              alignments: alignments,
              rows: rows,
            ),
          );
          i = j - 1;
          continue;
        }
      }
    }

    if (taskRe.firstMatch(line) case final m?) {
      final spaces = m.group(1)!.length;
      blocks.add(
        _MdListItemBlock(
          indent: spaces ~/ 2,
          marker: '',
          checked: m.group(2)!.toLowerCase() == 'x',
          text: m.group(3)!,
        ),
      );
      continue;
    }

    if (bulletRe.firstMatch(line) case final m?) {
      final spaces = m.group(1)!.length;
      blocks.add(
        _MdListItemBlock(
          indent: spaces ~/ 2,
          marker: '•',
          text: m.group(2)!,
        ),
      );
      continue;
    }

    if (orderedRe.firstMatch(line) case final m?) {
      final spaces = m.group(1)!.length;
      blocks.add(
        _MdListItemBlock(
          indent: spaces ~/ 2,
          marker: m.group(2)!,
          text: m.group(3)!,
        ),
      );
      continue;
    }

    blocks.add(_MdParagraphBlock(text: trimmed));
  }

  if (inCode && codeBuffer.isNotEmpty) {
    blocks.add(
      _MdCodeBlock(
        language: codeLang,
        code: codeBuffer.toString().trimRight(),
      ),
    );
  }

  return blocks;
}

final RegExp _tableSeparatorCellRe = RegExp(r'^:?-+:?$');
final RegExp _htmlBrRe = RegExp(r'<br\s*/?>', caseSensitive: false);
final RegExp _markdownLinkRe = RegExp(r'\[([^\]\n]+)\]\([^\)\n]+\)');

bool _containsUnescapedPipe(String line) {
  var inCode = false;
  for (var i = 0; i < line.length; i++) {
    final ch = line[i];
    if (ch == '\\' && i + 1 < line.length) {
      i++;
      continue;
    }
    if (ch == '`') {
      inCode = !inCode;
      continue;
    }
    if (ch == '|' && !inCode) return true;
  }
  return false;
}

List<TextAlign>? _tryParseTableSeparator(String line) {
  if (!_containsUnescapedPipe(line)) return null;
  final cells = _splitTableRow(line, unescapeHtmlBreaks: false);
  if (cells.isEmpty) return null;

  final alignments = <TextAlign>[];
  for (final cell in cells) {
    final c = cell.trim();
    if (!_tableSeparatorCellRe.hasMatch(c)) return null;
    final leftColon = c.startsWith(':');
    final rightColon = c.endsWith(':');
    if (leftColon && rightColon) {
      alignments.add(TextAlign.center);
    } else if (rightColon) {
      alignments.add(TextAlign.right);
    } else {
      alignments.add(TextAlign.left);
    }
  }
  return alignments;
}

List<String> _splitTableRow(String line, {bool unescapeHtmlBreaks = true}) {
  var s = line.trim();
  if (s.startsWith('|')) {
    s = s.substring(1);
  }
  if (s.endsWith('|') && !_isEscapedAt(s, s.length - 1)) {
    s = s.substring(0, s.length - 1);
  }

  final cells = <String>[];
  final buf = StringBuffer();
  var inCode = false;

  for (var i = 0; i < s.length; i++) {
    final ch = s[i];
    if (ch == '\\' && i + 1 < s.length && s[i + 1] == '|') {
      buf.write('|');
      i++;
      continue;
    }
    if (ch == '`') {
      inCode = !inCode;
      buf.write(ch);
      continue;
    }
    if (ch == '|' && !inCode) {
      cells.add(_normalizeTableCell(buf.toString(), unescapeHtmlBreaks));
      buf.clear();
      continue;
    }
    buf.write(ch);
  }
  cells.add(_normalizeTableCell(buf.toString(), unescapeHtmlBreaks));
  return cells;
}

bool _isEscapedAt(String s, int index) {
  var backslashes = 0;
  for (var i = index - 1; i >= 0 && s[i] == '\\'; i--) {
    backslashes++;
  }
  return backslashes.isOdd;
}

String _normalizeTableCell(String raw, bool unescapeHtmlBreaks) {
  var trimmed = raw.trim();
  if (unescapeHtmlBreaks && trimmed.contains('<')) {
    trimmed = trimmed.replaceAll(_htmlBrRe, '\n');
  }
  return trimmed;
}

int _maxVisibleLineLength(String markdown) {
  final stripped = markdown
      .replaceAllMapped(_markdownLinkRe, (m) => m.group(1) ?? '')
      .replaceAll('`', '')
      .replaceAll('**', '')
      .replaceAll('~~', '');
  var maxLen = 0;
  for (final line in stripped.split('\n')) {
    final len = line.trim().length;
    if (len > maxLen) maxLen = len;
  }
  return maxLen;
}

TextSpan _parseInlineSpans(
  String text, {
  required TextStyle baseStyle,
  required ColorScheme colors,
  ValueChanged<String>? onTapLink,
}) {
  final spans = <InlineSpan>[];
  final tokenRe = RegExp(
    r'(`[^`]+`|\[[^\]\n]+\]\([^\)\n]+\)|\*\*[^*\n]+\*\*|~~[^~\n]+~~|\*(?!\s)[^*\n]+?(?<!\s)\*|(?<![\w])_(?!\s)[^_\n]+?(?<!\s)_(?![\w]))',
  );
  var cursor = 0;

  for (final match in tokenRe.allMatches(text)) {
    if (match.start > cursor) {
      spans.add(
        TextSpan(text: text.substring(cursor, match.start), style: baseStyle),
      );
    }
    final token = match.group(0)!;
    if (token.startsWith('`') && token.endsWith('`') && token.length >= 2) {
      final inner = token.substring(1, token.length - 1);
      final artifactHref = onTapLink != null
          ? SpecForgeArtifactNavigationTarget.tryBuildHrefFromToken(inner)
          : null;
      if (artifactHref != null && onTapLink != null) {
        final target = SpecForgeArtifactNavigationTarget.tryParseHref(
          artifactHref,
        );
        final icon = _artifactKindIcon(target?.kind);
        final tooltip = target != null
            ? 'Ouvrir $inner dans ${target.kind.destinationLabel}'
            : 'Ouvrir $inner';
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Tooltip(
              message: tooltip,
              child: InkWell(
                key: ValueKey('md-artifact-$inner'),
                borderRadius: BorderRadius.circular(5),
                onTap: () => onTapLink(artifactHref),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: colors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(
                      color: colors.primary.withValues(alpha: 0.34),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 4,
                    children: [
                      Icon(icon, size: 12, color: colors.primary),
                      Text(
                        inner,
                        style: baseStyle.copyWith(
                          fontFamily: 'monospace',
                          fontSize: (baseStyle.fontSize ?? 12.5) - 0.5,
                          fontWeight: FontWeight.w700,
                          color: colors.primary,
                          decoration: TextDecoration.underline,
                          decorationColor: colors.primary.withValues(alpha: 0.5),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      } else {
        spans.add(
          TextSpan(
            text: inner,
            style: baseStyle.copyWith(
              fontFamily: 'monospace',
              fontSize: (baseStyle.fontSize ?? 12.5) - 0.5,
              backgroundColor: colors.surfaceContainerHighest.withValues(
                alpha: 0.75,
              ),
              color: colors.primary,
            ),
          ),
        );
      }
    } else if (token.startsWith('[') && token.endsWith(')')) {
      final sep = token.indexOf('](');
      if (sep > 1) {
        final label = token.substring(1, sep);
        final href = token.substring(sep + 2, token.length - 1).trim();
        if (onTapLink != null && href.isNotEmpty) {
          final isWebUrl =
              href.toLowerCase().startsWith('http://') ||
              href.toLowerCase().startsWith('https://');
          final artifactTarget = SpecForgeArtifactNavigationTarget.tryParseHref(
            href,
          );
          final tooltipMessage = artifactTarget != null
              ? 'Ouvrir $label dans ${artifactTarget.kind.destinationLabel}'
              : (isWebUrl ? 'Ouvrir $href' : 'Ouvrir le document ($href)');
          final linkIcon = artifactTarget != null
              ? _artifactKindIcon(artifactTarget.kind)
              : (isWebUrl
                    ? Icons.open_in_new_rounded
                    : Icons.attach_file_rounded);
          spans.add(
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Tooltip(
                message: tooltipMessage,
                child: InkWell(
                  key: ValueKey('md-link-$href'),
                  borderRadius: BorderRadius.circular(5),
                  onTap: () => onTapLink(href),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: colors.primary.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(
                        color: colors.primary.withValues(alpha: 0.30),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 4,
                      children: [
                        Icon(linkIcon, size: 13, color: colors.primary),
                        Text(
                          label,
                          style: baseStyle.copyWith(
                            color: colors.primary,
                            fontWeight: FontWeight.w600,
                            decoration: TextDecoration.underline,
                            decorationColor: colors.primary.withValues(
                              alpha: 0.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        } else {
          spans.add(
            _parseInlineSpans(
              label,
              baseStyle: baseStyle.copyWith(
                color: colors.primary,
                decoration: TextDecoration.underline,
                decorationColor: colors.primary.withValues(alpha: 0.5),
              ),
              colors: colors,
              onTapLink: onTapLink,
            ),
          );
        }
      } else {
        spans.add(TextSpan(text: token, style: baseStyle));
      }
    } else if (token.startsWith('**') &&
        token.endsWith('**') &&
        token.length >= 4) {
      spans.add(
        _parseInlineSpans(
          token.substring(2, token.length - 2),
          baseStyle: baseStyle.copyWith(fontWeight: FontWeight.w700),
          colors: colors,
          onTapLink: onTapLink,
        ),
      );
    } else if (token.startsWith('~~') &&
        token.endsWith('~~') &&
        token.length >= 4) {
      spans.add(
        TextSpan(
          text: token.substring(2, token.length - 2),
          style: baseStyle.copyWith(decoration: TextDecoration.lineThrough),
        ),
      );
    } else if (((token.startsWith('*') && token.endsWith('*')) ||
            (token.startsWith('_') && token.endsWith('_'))) &&
        token.length >= 2) {
      spans.add(
        TextSpan(
          text: token.substring(1, token.length - 1),
          style: baseStyle.copyWith(fontStyle: FontStyle.italic),
        ),
      );
    } else {
      spans.add(TextSpan(text: token, style: baseStyle));
    }
    cursor = match.end;
  }

  if (cursor < text.length) {
    spans.add(TextSpan(text: text.substring(cursor), style: baseStyle));
  }

  return TextSpan(children: spans, style: baseStyle);
}

IconData _artifactKindIcon(SpecForgeArtifactLinkKind? kind) => switch (kind) {
  SpecForgeArtifactLinkKind.requirement => Icons.description_outlined,
  SpecForgeArtifactLinkKind.businessRule => Icons.gavel_outlined,
  SpecForgeArtifactLinkKind.screen => Icons.design_services_outlined,
  SpecForgeArtifactLinkKind.journey => Icons.route_outlined,
  SpecForgeArtifactLinkKind.gherkin => Icons.science_outlined,
  SpecForgeArtifactLinkKind.fixture => Icons.dataset_outlined,
  SpecForgeArtifactLinkKind.feature => Icons.auto_stories_rounded,
  null => Icons.open_in_new_rounded,
};
