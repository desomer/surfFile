import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:super_container_layout/ai/office_document_text.dart';
import 'package:super_container_layout/ai/vibe_chat_attachment.dart';

Uint8List _zip(Map<String, String> files) {
  final archive = Archive();
  files.forEach((name, content) {
    archive.addFile(ArchiveFile.string(name, content));
  });
  return ZipEncoder().encodeBytes(archive);
}

const _ns = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
const _rns =
    'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
const _wns = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';

Uint8List _sampleXlsx() => _zip({
  'xl/workbook.xml':
      '<workbook xmlns="$_ns" xmlns:r="$_rns"><sheets>'
      '<sheet name="Tarifs" sheetId="1" r:id="rId1"/></sheets></workbook>',
  'xl/_rels/workbook.xml.rels':
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Target="worksheets/tarifs.xml"/></Relationships>',
  'xl/sharedStrings.xml':
      '<sst xmlns="$_ns"><si><t>Seuil</t></si><si><t>Remise | %</t></si></sst>',
  'xl/worksheets/tarifs.xml':
      '<worksheet xmlns="$_ns"><sheetData>'
      '<row r="1"><c r="A1" t="s"><v>0</v></c><c r="B1" t="s"><v>1</v></c></row>'
      '<row r="2"><c r="A2"><v>100</v></c><c r="C2" t="inlineStr"><is><t>note</t></is></c></row>'
      '<row r="3"><c r="A3" t="b"><v>1</v></c></row>'
      '</sheetData></worksheet>',
});

void main() {
  test('spreadsheetToMarkdown renders each sheet as a Markdown table', () {
    final markdown = OfficeDocumentText.spreadsheetToMarkdown(_sampleXlsx());
    expect(markdown, contains('## Feuille : Tarifs'));
    expect(markdown, contains(r'| Seuil | Remise \| % |  |'));
    expect(markdown, contains('| 100 |  | note |'));
    expect(markdown, contains('| VRAI |  |  |'));
  });

  test('wordToMarkdown keeps headings, list items and tables', () {
    final docx = _zip({
      'word/document.xml':
          '<w:document xmlns:w="$_wns"><w:body>'
          '<w:p><w:pPr><w:pStyle w:val="Heading1"/></w:pPr><w:r><w:t>Calcul</w:t></w:r></w:p>'
          '<w:p><w:pPr><w:numPr><w:numId w:val="1"/></w:numPr></w:pPr><w:r><w:t>Cas A</w:t></w:r></w:p>'
          '<w:p><w:r><w:t>Texte libre</w:t></w:r></w:p>'
          '<w:tbl><w:tr><w:tc><w:p><w:r><w:t>X</w:t></w:r></w:p></w:tc>'
          '<w:tc><w:p><w:r><w:t>Y</w:t></w:r></w:p></w:tc></w:tr></w:tbl>'
          '</w:body></w:document>',
    });
    final markdown = OfficeDocumentText.wordToMarkdown(docx);
    expect(markdown, contains('# Calcul'));
    expect(markdown, contains('- Cas A'));
    expect(markdown, contains('Texte libre'));
    expect(markdown, contains('| X | Y |'));
  });

  test('VibeChatAttachment.fromBytes converts xlsx and rejects legacy xls', () {
    final bytes = _sampleXlsx();
    final attachment = VibeChatAttachment.fromBytes(bytes, name: 'tarifs.xlsx');
    expect(attachment.bytes, bytes);
    expect(attachment.textContent, contains('## Feuille : Tarifs'));

    expect(
      () => VibeChatAttachment.fromBytes(
        Uint8List.fromList(<int>[0xD0, 0xCF, 0x11, 0xE0, 0, 0, 0, 0]),
        name: 'ancien.xls',
      ),
      throwsA(isA<FormatException>()),
    );
  });
}
