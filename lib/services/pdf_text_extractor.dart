import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

/// Extracts text content from PDF pages using Syncfusion.
class PdfTextExtractorService {
  /// Extract all text from a specific page (1-based).
  static String extractPageText(Uint8List pdfBytes, int pageNumber) {
    try {
      final doc = sf.PdfDocument(inputBytes: pdfBytes);
      if (pageNumber < 1 || pageNumber > doc.pages.count) {
        doc.dispose();
        return '';
      }
      final extractor = sf.PdfTextExtractor(doc);
      final text = extractor.extractText(
        startPageIndex: pageNumber - 1,
        endPageIndex: pageNumber - 1,
      );
      doc.dispose();
      return text;
    } catch (_) {
      return '';
    }
  }

  /// Extract text from a rectangular region (normalized 0–1) on a page.
  static String extractRegionText(
    Uint8List pdfBytes,
    int pageNumber, {
    required double x,
    required double y,
    required double width,
    required double height,
  }) {
    try {
      final doc = sf.PdfDocument(inputBytes: pdfBytes);
      if (pageNumber < 1 || pageNumber > doc.pages.count) {
        doc.dispose();
        return '';
      }

      final page = doc.pages[pageNumber - 1];
      final pageSize = page.size;

      final absRect = Rect.fromLTWH(
        x * pageSize.width,
        y * pageSize.height,
        width * pageSize.width,
        height * pageSize.height,
      );

      final extractor = sf.PdfTextExtractor(doc);
      final lines = extractor.extractTextLines(
        startPageIndex: pageNumber - 1,
        endPageIndex: pageNumber - 1,
      );

      final buffer = StringBuffer();
      for (final line in lines) {
        for (final word in line.wordCollection) {
          final wb = word.bounds;
          final wordRect = Rect.fromLTWH(wb.left, wb.top, wb.width, wb.height);
          if (absRect.overlaps(wordRect)) {
            if (buffer.isNotEmpty) buffer.write(' ');
            buffer.write(word.text);
          }
        }
      }

      doc.dispose();
      return buffer.toString();
    } catch (_) {
      return '';
    }
  }
}
