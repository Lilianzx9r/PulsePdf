import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

/// Handles export of PDF content to other formats (TXT, DOCX).
class ExportService {
  // ── PDF → Plain Text ────────────────────────────────────────────────────────

  static Future<String> pdfToText(
    Uint8List pdfBytes,
    String baseName, {
    String? outputPath,
  }) async {
    final doc = sf.PdfDocument(inputBytes: pdfBytes);
    final extractor = sf.PdfTextExtractor(doc);
    final buffer = StringBuffer();

    for (int i = 0; i < doc.pages.count; i++) {
      final pageText = extractor.extractText(
        startPageIndex: i,
        endPageIndex: i,
      );
      if (i > 0) buffer.writeln('\n--- Page ${i + 1} ---\n');
      buffer.writeln(pageText);
    }

    doc.dispose();

    final savePath = outputPath ?? await _defaultPath(baseName, 'txt');
    await File(savePath).writeAsString(buffer.toString(), encoding: _utf8);
    return savePath;
  }

  // ── PDF → DOCX ──────────────────────────────────────────────────────────────

  static Future<String> pdfToDocx(
    Uint8List pdfBytes,
    String baseName, {
    String? outputPath,
  }) async {
    final doc = sf.PdfDocument(inputBytes: pdfBytes);
    final extractor = sf.PdfTextExtractor(doc);

    // Build a list of (pageNumber, lines) structures
    final pages = <_DocxPage>[];
    for (int i = 0; i < doc.pages.count; i++) {
      final lines = extractor.extractTextLines(
        startPageIndex: i,
        endPageIndex: i,
      );
      pages.add(_DocxPage(
        number: i + 1,
        lines: lines.map((l) => l.text).toList(),
      ));
    }
    doc.dispose();

    final docxBytes = _buildDocx(pages, baseName);
    final savePath = outputPath ?? await _defaultPath(baseName, 'docx');
    await File(savePath).writeAsBytes(docxBytes);
    return savePath;
  }

  // ── DOCX builder ────────────────────────────────────────────────────────────
  // Creates a minimal but valid .docx (Office Open XML) from scratch.

  static Uint8List _buildDocx(List<_DocxPage> pages, String title) {
    final archive = Archive();

    // [Content_Types].xml
    archive.addFile(_entry('[Content_Types].xml', _contentTypes()));

    // _rels/.rels
    archive.addFile(_entry('_rels/.rels', _rootRels()));

    // word/_rels/document.xml.rels
    archive.addFile(_entry('word/_rels/document.xml.rels', _docRels()));

    // word/document.xml — main content
    archive.addFile(_entry('word/document.xml', _buildDocument(pages, title)));

    // word/styles.xml
    archive.addFile(_entry('word/styles.xml', _styles()));

    // word/settings.xml
    archive.addFile(_entry('word/settings.xml', _settings()));

    // docProps/core.xml
    archive.addFile(_entry('docProps/core.xml', _coreProps(title)));

    // docProps/app.xml
    archive.addFile(_entry('docProps/app.xml', _appProps()));

    return Uint8List.fromList(ZipEncoder().encode(archive)!);
  }

  static ArchiveFile _entry(String name, String content) {
    final bytes = _utf8.encode(content);
    return ArchiveFile(name, bytes.length, bytes);
  }

  static String _buildDocument(List<_DocxPage> pages, String title) {
    final buf = StringBuffer();
    buf.write('''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:document xmlns:wpc="http://schemas.microsoft.com/office/word/2010/wordprocessingCanvas"
  xmlns:cx="http://schemas.microsoft.com/office/drawing/2014/chartex"
  xmlns:mc="http://schemas.openxmlformats.org/markup-compatibility/2006"
  xmlns:aink="http://schemas.microsoft.com/office/drawing/2016/ink"
  xmlns:am3d="http://schemas.microsoft.com/office/drawing/2017/model3d"
  xmlns:o="urn:schemas-microsoft-com:office:office"
  xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"
  xmlns:m="http://schemas.openxmlformats.org/officeDocument/2006/math"
  xmlns:v="urn:schemas-microsoft-com:vml"
  xmlns:wp14="http://schemas.microsoft.com/office/word/2010/wordprocessingDrawing"
  xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing"
  xmlns:w10="urn:schemas-microsoft-com:office:word"
  xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"
  xmlns:w14="http://schemas.microsoft.com/office/word/2010/wordml"
  xmlns:w15="http://schemas.microsoft.com/office/word/2012/wordml"
  xmlns:w16cex="http://schemas.microsoft.com/office/word/2018/wordml/cex"
  xmlns:w16cid="http://schemas.microsoft.com/office/word/2016/wordml/cid"
  xmlns:w16="http://schemas.microsoft.com/office/word/2018/wordml"
  xmlns:w16sdtdh="http://schemas.microsoft.com/office/word/2020/wordml/sdtdatahash"
  xmlns:w16se="http://schemas.microsoft.com/office/word/2015/wordml/symex"
  xmlns:wpg="http://schemas.microsoft.com/office/word/2010/wordprocessingGroup"
  xmlns:wpi="http://schemas.microsoft.com/office/word/2010/wordprocessingInk"
  xmlns:wne="http://schemas.microsoft.com/office/word/2006/wordml"
  xmlns:wps="http://schemas.microsoft.com/office/word/2010/wordprocessingShape"
  mc:Ignorable="w14 w15 w16se w16cid w16 w16cex w16sdtdh wp14">
<w:body>
''');

    // Title paragraph
    buf.write('''<w:p>
  <w:pPr><w:pStyle w:val="Heading1"/></w:pPr>
  <w:r><w:t>${_esc(title)}</w:t></w:r>
</w:p>
''');

    for (final page in pages) {
      if (page.number > 1) {
        // Page separator heading
        buf.write('''<w:p>
  <w:pPr><w:pStyle w:val="Heading2"/></w:pPr>
  <w:r><w:t>Page ${page.number}</w:t></w:r>
</w:p>
''');
      }

      for (final line in page.lines) {
        if (line.trim().isEmpty) {
          buf.write('<w:p><w:r><w:t></w:t></w:r></w:p>\n');
        } else {
          buf.write('''<w:p>
  <w:r>
    <w:rPr><w:sz w:val="20"/><w:szCs w:val="20"/></w:rPr>
    <w:t xml:space="preserve">${_esc(line)}</w:t>
  </w:r>
</w:p>
''');
        }
      }
    }

    buf.write('''<w:sectPr>
  <w:pgSz w:w="12240" w:h="15840"/>
  <w:pgMar w:top="1440" w:right="1440" w:bottom="1440" w:left="1440"/>
</w:sectPr>
</w:body>
</w:document>''');

    return buf.toString();
  }

  static String _esc(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');

  static String _contentTypes() => '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
  <Default Extension="xml" ContentType="application/xml"/>
  <Override PartName="/word/document.xml"
    ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
  <Override PartName="/word/styles.xml"
    ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>
  <Override PartName="/word/settings.xml"
    ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.settings+xml"/>
  <Override PartName="/docProps/core.xml"
    ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>
  <Override PartName="/docProps/app.xml"
    ContentType="application/vnd.openxmlformats-officedocument.extended-properties+xml"/>
</Types>''';

  static String _rootRels() => '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1"
    Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument"
    Target="word/document.xml"/>
  <Relationship Id="rId2"
    Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties"
    Target="docProps/core.xml"/>
  <Relationship Id="rId3"
    Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/extended-properties"
    Target="docProps/app.xml"/>
</Relationships>''';

  static String _docRels() => '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1"
    Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles"
    Target="styles.xml"/>
  <Relationship Id="rId2"
    Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/settings"
    Target="settings.xml"/>
</Relationships>''';

  static String _styles() => '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <w:style w:type="paragraph" w:styleId="Normal" w:default="1">
    <w:name w:val="Normal"/>
    <w:rPr><w:sz w:val="20"/></w:rPr>
  </w:style>
  <w:style w:type="paragraph" w:styleId="Heading1">
    <w:name w:val="heading 1"/>
    <w:basedOn w:val="Normal"/>
    <w:rPr>
      <w:b/><w:sz w:val="36"/><w:szCs w:val="36"/>
      <w:color w:val="2E4057"/>
    </w:rPr>
    <w:pPr><w:spacing w:before="240" w:after="120"/></w:pPr>
  </w:style>
  <w:style w:type="paragraph" w:styleId="Heading2">
    <w:name w:val="heading 2"/>
    <w:basedOn w:val="Normal"/>
    <w:rPr>
      <w:b/><w:sz w:val="28"/><w:szCs w:val="28"/>
      <w:color w:val="6750A4"/>
    </w:rPr>
    <w:pPr><w:spacing w:before="200" w:after="80"/></w:pPr>
  </w:style>
</w:styles>''';

  static String _settings() => '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:settings xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <w:defaultTabStop w:val="720"/>
  <w:compat><w:compatSetting w:name="compatibilityMode" w:uri="http://schemas.microsoft.com/office/word" w:val="15"/></w:compat>
</w:settings>''';

  static String _coreProps(String title) {
    final now = DateTime.now().toUtc().toIso8601String();
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties"
  xmlns:dc="http://purl.org/dc/elements/1.1/"
  xmlns:dcterms="http://purl.org/dc/terms/"
  xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
  <dc:title>${_esc(title)}</dc:title>
  <dc:creator>PulsePDF</dc:creator>
  <cp:lastModifiedBy>PulsePDF</cp:lastModifiedBy>
  <dcterms:created xsi:type="dcterms:W3CDTF">$now</dcterms:created>
  <dcterms:modified xsi:type="dcterms:W3CDTF">$now</dcterms:modified>
</cp:coreProperties>''';
  }

  static String _appProps() => '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Properties xmlns="http://schemas.openxmlformats.org/officeDocument/2006/extended-properties">
  <Application>PulsePDF</Application>
  <AppVersion>1.0</AppVersion>
</Properties>''';

  // ── Helpers ─────────────────────────────────────────────────────────────────

  static Future<String> _defaultPath(String baseName, String ext) async {
    final dir = await getApplicationDocumentsDirectory();
    final base = p.basenameWithoutExtension(baseName);
    return p.join(dir.path, '$base.$ext');
  }

  static final _utf8 = utf8;
}

class _DocxPage {
  final int number;
  final List<String> lines;
  _DocxPage({required this.number, required this.lines});
}
