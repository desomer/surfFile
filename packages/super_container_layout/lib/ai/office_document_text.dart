/// Extraction texte des documents Office Open XML ([OfficeDocumentText]).
///
/// Convertit les classeurs Excel (`.xlsx`, `.xlsm`) en tableaux Markdown (une
/// section par feuille) et les documents Word (`.docx`) en Markdown simple
/// (titres, paragraphes, tableaux), afin de les joindre comme texte aux
/// prompts IA via [VibeChatAttachment].
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

/// Convertisseur texte des documents Office Open XML (Excel, Word).
abstract final class OfficeDocumentText {
  /// Extensions des classeurs Excel pris en charge.
  static const spreadsheetExtensions = <String>{'.xlsx', '.xlsm'};

  /// Extensions des documents Word pris en charge.
  static const wordExtensions = <String>{'.docx'};

  /// Extensions Office binaires historiques non prises en charge.
  static const legacyExtensions = <String>{'.xls', '.doc', '.ppt'};

  /// Nombre maximal de lignes exportées par feuille.
  static const int maxRowsPerSheet = 1000;

  /// Nombre maximal de colonnes exportées par feuille.
  static const int maxColumns = 60;

  /// Longueur maximale du texte produit (en caractères).
  static const int maxOutputChars = 400000;

  /// Type MIME d'un classeur Excel Open XML.
  static const spreadsheetMimeType =
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

  /// Type MIME d'un document Word Open XML.
  static const wordMimeType =
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document';

  /// Indique si [extension] (avec le point, en minuscules) est un format
  /// Office convertible en texte.
  static bool supportsExtension(String? extension) =>
      spreadsheetExtensions.contains(extension) ||
      wordExtensions.contains(extension);

  /// Convertit un classeur `.xlsx` en Markdown (une section `##` par feuille).
  ///
  /// Lève une [FormatException] si [bytes] n'est pas un classeur valide.
  static String spreadsheetToMarkdown(Uint8List bytes, {String? name}) {
    final archive = _decodeZip(bytes, name);
    final workbook = _readXml(archive, 'xl/workbook.xml');
    if (workbook == null) {
      throw FormatException(
        'Classeur Excel invalide${name == null ? '' : ' ("$name")'}.',
      );
    }
    final sharedStrings = _readSharedStrings(archive);
    final targets = _readWorkbookRelationships(archive);
    final buffer = StringBuffer();
    var sheetIndex = 0;
    for (final sheet in _elements(workbook, 'sheet')) {
      sheetIndex++;
      final sheetName = sheet.getAttribute('name') ?? 'Feuille $sheetIndex';
      final relId = _attribute(sheet, 'id');
      final target = relId == null ? null : targets[relId];
      final path = target ?? 'xl/worksheets/sheet$sheetIndex.xml';
      final document = _readXml(archive, path);
      if (document == null) continue;
      final rows = _readSheetRows(document, sharedStrings);
      if (buffer.isNotEmpty) buffer.writeln();
      buffer.writeln('## Feuille : $sheetName');
      buffer.writeln();
      if (rows.isEmpty) {
        buffer.writeln('_(feuille vide)_');
      } else {
        _writeMarkdownTable(buffer, rows.rows);
        if (rows.truncated) {
          buffer.writeln();
          buffer.writeln(
            '_(… feuille tronquée à $maxRowsPerSheet lignes et '
            '$maxColumns colonnes)_',
          );
        }
      }
      if (buffer.length > maxOutputChars) break;
    }
    return _clip(buffer.toString().trimRight());
  }

  /// Convertit un document `.docx` en Markdown (titres, paragraphes, tableaux).
  ///
  /// Lève une [FormatException] si [bytes] n'est pas un document valide.
  static String wordToMarkdown(Uint8List bytes, {String? name}) {
    final archive = _decodeZip(bytes, name);
    final document = _readXml(archive, 'word/document.xml');
    if (document == null) {
      throw FormatException(
        'Document Word invalide${name == null ? '' : ' ("$name")'}.',
      );
    }
    final body = _elements(document, 'body').firstOrNull;
    if (body == null) return '';
    final buffer = StringBuffer();
    for (final child in body.childElements) {
      if (child.localName == 'p') {
        final text = _paragraphText(child).trim();
        if (text.isEmpty) continue;
        final level = _headingLevel(child);
        if (level != null) {
          buffer.writeln('${'#' * level} $text');
        } else if (_isListItem(child)) {
          buffer.writeln('- $text');
        } else {
          buffer.writeln(text);
        }
        buffer.writeln();
      } else if (child.localName == 'tbl') {
        final rows = <List<String>>[
          for (final row in child.childElements.where(
            (e) => e.localName == 'tr',
          ))
            [
              for (final cell in row.childElements.where(
                (e) => e.localName == 'tc',
              ))
                _elements(
                  cell,
                  'p',
                ).map(_paragraphText).where((t) => t.isNotEmpty).join(' '),
            ],
        ];
        if (rows.isNotEmpty) {
          _writeMarkdownTable(buffer, rows);
          buffer.writeln();
        }
      }
      if (buffer.length > maxOutputChars) break;
    }
    return _clip(buffer.toString().trimRight());
  }

  static Archive _decodeZip(Uint8List bytes, String? name) {
    try {
      return ZipDecoder().decodeBytes(bytes);
    } on Object {
      throw FormatException(
        'Fichier Office illisible${name == null ? '' : ' ("$name")'} : '
        'archive Open XML invalide.',
      );
    }
  }

  static XmlDocument? _readXml(Archive archive, String path) {
    final normalized = path.startsWith('/') ? path.substring(1) : path;
    final file = archive.findFile(normalized);
    if (file == null) return null;
    final content = file.readBytes();
    if (content == null) return null;
    try {
      return XmlDocument.parse(utf8.decode(content, allowMalformed: true));
    } on XmlException {
      return null;
    }
  }

  static Iterable<XmlElement> _elements(XmlNode node, String localName) =>
      node.descendantElements.where((e) => e.localName == localName);

  static String? _attribute(XmlElement element, String localName) {
    for (final attribute in element.attributes) {
      if (attribute.localName == localName) return attribute.value;
    }
    return null;
  }

  static List<String> _readSharedStrings(Archive archive) {
    final document = _readXml(archive, 'xl/sharedStrings.xml');
    if (document == null) return const <String>[];
    return [
      for (final item in _elements(document, 'si')) _richText(item),
    ];
  }

  /// Concatène les `<t>` d'un texte enrichi en ignorant la phonétique `<rPh>`.
  static String _richText(XmlElement element) {
    final buffer = StringBuffer();
    for (final t in _elements(element, 't')) {
      if (t.ancestorElements.any((a) => a.localName == 'rPh')) continue;
      buffer.write(t.innerText);
    }
    return buffer.toString();
  }

  static Map<String, String> _readWorkbookRelationships(Archive archive) {
    final document = _readXml(archive, 'xl/_rels/workbook.xml.rels');
    if (document == null) return const <String, String>{};
    final result = <String, String>{};
    for (final rel in _elements(document, 'Relationship')) {
      final id = rel.getAttribute('Id');
      final target = rel.getAttribute('Target');
      if (id == null || target == null) continue;
      result[id] = target.startsWith('/')
          ? target.substring(1)
          : 'xl/${target.replaceFirst(RegExp(r'^\./'), '')}';
    }
    return result;
  }

  static _SheetRows _readSheetRows(
    XmlDocument document,
    List<String> sharedStrings,
  ) {
    final cellsByRow = <int, Map<int, String>>{};
    var truncated = false;
    var maxCol = -1;
    var implicitRow = 0;
    for (final row in _elements(document, 'row')) {
      final rowIndex =
          (int.tryParse(row.getAttribute('r') ?? '') ?? implicitRow + 1) - 1;
      implicitRow = rowIndex + 1;
      if (rowIndex >= maxRowsPerSheet) {
        truncated = true;
        break;
      }
      var implicitCol = 0;
      for (final cell in row.childElements.where((e) => e.localName == 'c')) {
        final col = _columnIndex(cell.getAttribute('r')) ?? implicitCol;
        implicitCol = col + 1;
        if (col >= maxColumns) {
          truncated = true;
          continue;
        }
        final value = _cellValue(cell, sharedStrings);
        if (value.isEmpty) continue;
        (cellsByRow[rowIndex] ??= <int, String>{})[col] = value;
        if (col > maxCol) maxCol = col;
      }
    }
    if (cellsByRow.isEmpty) return const _SheetRows(<List<String>>[], false);
    final rowIndexes = cellsByRow.keys.toList()..sort();
    final rows = <List<String>>[
      for (final index in rowIndexes)
        [for (var c = 0; c <= maxCol; c++) cellsByRow[index]![c] ?? ''],
    ];
    return _SheetRows(rows, truncated);
  }

  static String _cellValue(XmlElement cell, List<String> sharedStrings) {
    final type = cell.getAttribute('t');
    if (type == 'inlineStr') {
      final inline = cell.childElements.where((e) => e.localName == 'is');
      return inline.isEmpty ? '' : _richText(inline.first);
    }
    final v = cell.childElements.where((e) => e.localName == 'v');
    final raw = v.isEmpty ? '' : v.first.innerText;
    switch (type) {
      case 's':
        final index = int.tryParse(raw);
        return index != null && index >= 0 && index < sharedStrings.length
            ? sharedStrings[index]
            : '';
      case 'b':
        return raw == '1' ? 'VRAI' : 'FAUX';
      default:
        return raw;
    }
  }

  /// Convertit une référence `B12` en index de colonne 0-based (`1`).
  static int? _columnIndex(String? reference) {
    if (reference == null) return null;
    var result = 0;
    var letters = 0;
    for (final unit in reference.toUpperCase().codeUnits) {
      if (unit < 0x41 || unit > 0x5A) break;
      result = result * 26 + (unit - 0x40);
      letters++;
    }
    return letters == 0 ? null : result - 1;
  }

  static void _writeMarkdownTable(StringBuffer buffer, List<List<String>> rows) {
    final width = rows.fold<int>(0, (m, r) => r.length > m ? r.length : m);
    if (width == 0) return;
    String line(List<String> cells) {
      final padded = [
        for (var i = 0; i < width; i++) _escapeCell(i < cells.length ? cells[i] : ''),
      ];
      return '| ${padded.join(' | ')} |';
    }

    buffer.writeln(line(rows.first));
    buffer.writeln('|${List.filled(width, ' --- ').join('|')}|');
    for (final row in rows.skip(1)) {
      buffer.writeln(line(row));
    }
  }

  static String _escapeCell(String value) => value
      .replaceAll('\\', r'\\')
      .replaceAll('|', r'\|')
      .replaceAll(RegExp(r'\r\n|\r|\n'), '<br>')
      .trim();

  static String _paragraphText(XmlElement paragraph) {
    final buffer = StringBuffer();
    for (final node in paragraph.descendantElements) {
      switch (node.localName) {
        case 't':
          buffer.write(node.innerText);
        case 'tab':
          buffer.write('\t');
        case 'br':
        case 'cr':
          buffer.write(' ');
      }
    }
    return buffer.toString();
  }

  static int? _headingLevel(XmlElement paragraph) {
    final style = _elements(paragraph, 'pStyle').firstOrNull;
    final value = style == null ? null : _attribute(style, 'val');
    if (value == null) return null;
    final lower = value.toLowerCase();
    if (lower == 'title' || lower == 'titre') return 1;
    final match = RegExp(r'^(?:heading|titre)\s*(\d)$').firstMatch(lower);
    if (match == null) return null;
    final level = int.parse(match.group(1)!);
    return level.clamp(1, 6);
  }

  static bool _isListItem(XmlElement paragraph) =>
      _elements(paragraph, 'numPr').isNotEmpty;

  static String _clip(String text) => text.length <= maxOutputChars
      ? text
      : '${text.substring(0, maxOutputChars)}\n\n_(… contenu tronqué)_';
}

class _SheetRows {
  const _SheetRows(this.rows, this.truncated);

  final List<List<String>> rows;
  final bool truncated;

  bool get isEmpty => rows.isEmpty;
}
