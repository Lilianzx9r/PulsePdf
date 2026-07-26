import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Rect, Offset, Size;

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

enum ConversionSourceType { txt, html, image, docx, markdown }

/// Converts various file formats into PDF using Syncfusion.
class ConversionService {
  // ── Detect source type ──────────────────────────────────────────────────────

  static ConversionSourceType? detectType(String filePath) {
    final ext = p.extension(filePath).toLowerCase();
    switch (ext) {
      case '.txt':  return ConversionSourceType.txt;
      case '.md':   return ConversionSourceType.markdown;
      case '.htm':
      case '.html': return ConversionSourceType.html;
      case '.jpg':
      case '.jpeg':
      case '.png':
      case '.bmp':
      case '.gif':
      case '.webp': return ConversionSourceType.image;
      case '.docx': return ConversionSourceType.docx;
      default:      return null;
    }
  }

  static const supportedExtensions = [
    'txt', 'md', 'html', 'htm', 'jpg', 'jpeg', 'png', 'bmp', 'gif', 'webp', 'docx',
  ];

  // ── Main entry point ────────────────────────────────────────────────────────

  static Future<String> convertToPdf(
    String sourcePath, {
    String? outputPath,
    ConversionOptions options = const ConversionOptions(),
  }) async {
    final type = detectType(sourcePath);
    if (type == null) throw Exception('Format non supporté : $sourcePath');

    final bytes    = await File(sourcePath).readAsBytes();
    final baseName = p.basenameWithoutExtension(sourcePath);
    final internal = options.toInternal();

    Uint8List pdfBytes;
    switch (type) {
      case ConversionSourceType.txt:
      case ConversionSourceType.markdown:
        pdfBytes = await _textToPdf(
          utf8.decode(bytes, allowMalformed: true),
          title: baseName,
          isMarkdown: type == ConversionSourceType.markdown,
          options: internal,
        );
        break;
      case ConversionSourceType.html:
        pdfBytes = await _htmlToPdf(
          utf8.decode(bytes, allowMalformed: true),
          title: baseName, options: internal,
        );
        break;
      case ConversionSourceType.image:
        pdfBytes = await _imageToPdf(bytes, title: baseName, options: internal);
        break;
      case ConversionSourceType.docx:
        pdfBytes = await _docxToPdf(bytes, title: baseName, options: internal);
        break;
    }

    final savePath = outputPath ?? await _defaultPath(baseName, 'pdf');
    await File(savePath).writeAsBytes(pdfBytes);
    return savePath;
  }

  // ── TXT / Markdown → PDF ────────────────────────────────────────────────────

  static Future<Uint8List> _textToPdf(
    String text, {
    required String title,
    bool isMarkdown = false,
    _ConversionOptions options = const _ConversionOptions(),
  }) async {
    final doc = sf.PdfDocument();
    doc.pageSettings.size = options.pageSize;
    doc.pageSettings.margins.all = options.margin;

    final lines = text.split('\n');
    var page = doc.pages.add();
    var graphics = page.graphics;
    final pageW = page.size.width - options.margin * 2;
    var y = 0.0;

    // Fonts — note: PdfFontFamily has no "helveticaBold" member.
    // Bold/weight is expressed via the `style:` parameter instead.
    final titleFont = sf.PdfStandardFont(sf.PdfFontFamily.helvetica, 18,
        style: sf.PdfFontStyle.bold);
    final h1Font = sf.PdfStandardFont(sf.PdfFontFamily.helvetica, 16,
        style: sf.PdfFontStyle.bold);
    final h2Font = sf.PdfStandardFont(sf.PdfFontFamily.helvetica, 14,
        style: sf.PdfFontStyle.bold);
    final h3Font = sf.PdfStandardFont(sf.PdfFontFamily.helvetica, 12,
        style: sf.PdfFontStyle.bold);
    final bodyFont = sf.PdfStandardFont(sf.PdfFontFamily.helvetica, options.fontSize);
    final monoFont = sf.PdfStandardFont(sf.PdfFontFamily.courier, options.fontSize - 1);
    final bodyColor    = sf.PdfColor(30, 30, 30);
    final headingColor = sf.PdfColor(46, 64, 87);

    // Title
    graphics.drawString(title, titleFont,
        brush: sf.PdfSolidBrush(headingColor),
        bounds: Rect.fromLTWH(0, y, pageW, 28));
    y += 34;
    graphics.drawLine(sf.PdfPen(sf.PdfColor(103, 80, 164), width: 1.5),
        Offset(0, y), Offset(pageW, y));
    y += 12;

    for (final rawLine in lines) {
      if (y > page.size.height - options.margin * 2 - 20) {
        page = doc.pages.add();
        graphics = page.graphics;
        y = 0;
      }

      if (isMarkdown) {
        if (rawLine.startsWith('# ')) {
          graphics.drawString(rawLine.substring(2), h1Font,
              brush: sf.PdfSolidBrush(headingColor),
              bounds: Rect.fromLTWH(0, y, pageW, 22));
          y += 26; continue;
        }
        if (rawLine.startsWith('## ')) {
          graphics.drawString(rawLine.substring(3), h2Font,
              brush: sf.PdfSolidBrush(headingColor),
              bounds: Rect.fromLTWH(0, y, pageW, 20));
          y += 24; continue;
        }
        if (rawLine.startsWith('### ')) {
          graphics.drawString(rawLine.substring(4), h3Font,
              brush: sf.PdfSolidBrush(headingColor),
              bounds: Rect.fromLTWH(0, y, pageW, 18));
          y += 22; continue;
        }
        if (rawLine.startsWith('    ') || rawLine.startsWith('\t')) {
          graphics.drawRectangle(
            brush: sf.PdfSolidBrush(sf.PdfColor(245, 245, 250)),
            bounds: Rect.fromLTWH(-4, y - 2, pageW + 8, options.lineHeight + 4),
          );
          graphics.drawString(rawLine.trimLeft(), monoFont,
              brush: sf.PdfSolidBrush(sf.PdfColor(60, 40, 120)),
              bounds: Rect.fromLTWH(4, y, pageW - 8, options.lineHeight));
          y += options.lineHeight + 4; continue;
        }
        if (rawLine.startsWith('---') || rawLine.startsWith('===')) {
          graphics.drawLine(sf.PdfPen(sf.PdfColor(200, 200, 210), width: 1),
              Offset(0, y + 4), Offset(pageW, y + 4));
          y += 12; continue;
        }
        if (rawLine.startsWith('- ') || rawLine.startsWith('* ')) {
          graphics.drawString('•', bodyFont,
              brush: sf.PdfSolidBrush(bodyColor),
              bounds: Rect.fromLTWH(0, y, 12, options.lineHeight));
          graphics.drawString(rawLine.substring(2), bodyFont,
              brush: sf.PdfSolidBrush(bodyColor),
              bounds: Rect.fromLTWH(14, y, pageW - 14, options.lineHeight),
              format: sf.PdfStringFormat(wordWrap: sf.PdfWordWrapType.word));
          y += options.lineHeight + 2; continue;
        }
      }

      if (rawLine.trim().isEmpty) {
        y += options.lineHeight * 0.5;
      } else {
        final measured = bodyFont.measureString(rawLine,
            layoutArea: Size(pageW, double.infinity));
        final lineH = measured.height.clamp(options.lineHeight, options.lineHeight * 4);
        graphics.drawString(rawLine, bodyFont,
            brush: sf.PdfSolidBrush(bodyColor),
            bounds: Rect.fromLTWH(0, y, pageW, lineH),
            format: sf.PdfStringFormat(wordWrap: sf.PdfWordWrapType.word));
        y += lineH + 2;
      }
    }

    _addPageNumbers(doc);
    final bytes = Uint8List.fromList(await doc.save());
    doc.dispose();
    return bytes;
  }

  // ── HTML → PDF ──────────────────────────────────────────────────────────────

  static Future<Uint8List> _htmlToPdf(
    String htmlContent, {
    required String title,
    _ConversionOptions options = const _ConversionOptions(),
  }) async {
    var s = htmlContent;
    s = s.replaceAll(RegExp(r'<style[^>]*>.*?</style>', dotAll: true), '');
    s = s.replaceAll(RegExp(r'<script[^>]*>.*?</script>', dotAll: true), '');
    s = s.replaceAllMapped(
        RegExp(r'<h[1-6][^>]*>(.*?)</h[1-6]>', dotAll: true),
        (m) => '## ${m.group(1) ?? ''}\n');
    s = s.replaceAllMapped(
        RegExp(r'<li[^>]*>(.*?)</li>', dotAll: true),
        (m) => '• ${m.group(1) ?? ''}\n');
    s = s.replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n');
    s = s.replaceAll(RegExp(r'<p[^>]*>', caseSensitive: false), '\n');
    s = s.replaceAll(RegExp(r'<[^>]+>'), '');
    s = s.replaceAll('&amp;', '&')
         .replaceAll('&lt;', '<')
         .replaceAll('&gt;', '>')
         .replaceAll('&nbsp;', ' ')
         .replaceAll('&quot;', '"');
    s = s.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();

    return _textToPdf(s, title: title, options: options);
  }

  // ── Image → PDF ─────────────────────────────────────────────────────────────

  static Future<Uint8List> _imageToPdf(
    Uint8List imageBytes, {
    required String title,
    _ConversionOptions options = const _ConversionOptions(),
  }) async {
    final doc = sf.PdfDocument();
    doc.pageSettings.margins.all = 0;
    doc.pageSettings.size = options.pageSize;

    final page  = doc.pages.add();
    final image = sf.PdfBitmap(imageBytes);

    final imgW  = image.width.toDouble();
    final imgH  = image.height.toDouble();
    final pageW = page.size.width;
    final pageH = page.size.height;

    final scale  = (pageW / imgW).clamp(0.0, pageH / imgH);
    final drawW  = imgW * scale;
    final drawH  = imgH * scale;
    final offX   = (pageW - drawW) / 2;
    final offY   = (pageH - drawH) / 2;

    page.graphics.drawImage(image, Rect.fromLTWH(offX, offY, drawW, drawH));

    final bytes = Uint8List.fromList(await doc.save());
    doc.dispose();
    return bytes;
  }

  // ── DOCX → PDF ──────────────────────────────────────────────────────────────

  static Future<Uint8List> _docxToPdf(
    Uint8List docxBytes, {
    required String title,
    _ConversionOptions options = const _ConversionOptions(),
  }) async {
    final archive = ZipDecoder().decodeBytes(docxBytes);
    String docXml = '';
    for (final file in archive) {
      if (file.name == 'word/document.xml') {
        docXml = utf8.decode(file.content as List<int>, allowMalformed: true);
        break;
      }
    }
    if (docXml.isEmpty) throw Exception('Format DOCX invalide');

    final lines      = <String>[];
    final paraRegex  = RegExp(r'<w:p[ >].*?</w:p>', dotAll: true);
    final textRegex  = RegExp(r'<w:t[^>]*>(.*?)</w:t>', dotAll: true);
    final styleRegex = RegExp(r'<w:pStyle w:val="([^"]+)"');

    for (final para in paraRegex.allMatches(docXml)) {
      final paraStr     = para.group(0) ?? '';
      final styleMatch  = styleRegex.firstMatch(paraStr);
      final style       = styleMatch?.group(1) ?? '';

      final textBuf = StringBuffer();
      for (final t in textRegex.allMatches(paraStr)) {
        textBuf.write(t.group(1) ?? '');
      }
      var line = textBuf.toString()
          .replaceAll('&amp;', '&')
          .replaceAll('&lt;', '<')
          .replaceAll('&gt;', '>')
          .replaceAll('&apos;', "'")
          .replaceAll('&quot;', '"');

      final lower = style.toLowerCase();
      if (lower.contains('heading1') || lower == 'title') {
        line = '# $line';
      } else if (lower.contains('heading2')) {
        line = '## $line';
      } else if (lower.contains('heading3')) {
        line = '### $line';
      }
      lines.add(line);
    }

    return _textToPdf(lines.join('\n'),
        title: title, isMarkdown: true, options: options);
  }

  // ── Page numbers ─────────────────────────────────────────────────────────────

  static void _addPageNumbers(sf.PdfDocument doc) {
    final font  = sf.PdfStandardFont(sf.PdfFontFamily.helvetica, 9);
    final color = sf.PdfColor(150, 150, 150);
    for (int i = 0; i < doc.pages.count; i++) {
      final page  = doc.pages[i];
      final label = '${i + 1} / ${doc.pages.count}';
      page.graphics.drawString(
        label, font,
        brush: sf.PdfSolidBrush(color),
        bounds: Rect.fromLTWH(0, page.size.height - 24, page.size.width, 18),
        format: sf.PdfStringFormat(alignment: sf.PdfTextAlignment.center),
      );
    }
  }

  // ── Utilities ────────────────────────────────────────────────────────────────

  static Future<String> _defaultPath(String baseName, String ext) async {
    final dir = await getApplicationDocumentsDirectory();
    return p.join(dir.path, '$baseName.$ext');
  }

  static String extensionLabel(String ext) {
    switch (ext.toLowerCase()) {
      case '.txt':               return 'Texte brut';
      case '.md':                return 'Markdown';
      case '.html': case '.htm': return 'HTML';
      case '.jpg': case '.jpeg': return 'Image JPEG';
      case '.png':                return 'Image PNG';
      case '.docx':               return 'Document Word';
      default:                    return ext.toUpperCase();
    }
  }
}

/// Internal page-layout options (uses dart:ui.Size — NOT a Syncfusion type).
class _ConversionOptions {
  final Size pageSize;
  final double margin;
  final double fontSize;
  final double lineHeight;

  const _ConversionOptions({
    this.pageSize  = const Size(595, 842), // A4 in points
    this.margin    = 56.0,
    this.fontSize  = 10.0,
    this.lineHeight = 14.0,
  });
}

/// Public-facing options passed in from the UI layer.
class ConversionOptions {
  final String pageFormat;   // 'A4', 'A3', 'Letter', 'Legal'
  final String orientation;  // 'portrait', 'landscape'
  final double fontSize;
  final double margin;

  const ConversionOptions({
    this.pageFormat  = 'A4',
    this.orientation = 'portrait',
    this.fontSize    = 10,
    this.margin      = 56,
  });

  _ConversionOptions toInternal() {
    Size size;
    switch (pageFormat) {
      case 'A3':     size = const Size(841, 1190); break;
      case 'Letter': size = const Size(612, 792);  break;
      case 'Legal':  size = const Size(612, 1008); break;
      default:       size = const Size(595, 842);  // A4
    }
    if (orientation == 'landscape') {
      size = Size(size.height, size.width);
    }
    return _ConversionOptions(
      pageSize:   size,
      margin:     margin,
      fontSize:   fontSize,
      lineHeight: fontSize * 1.45,
    );
  }
}
