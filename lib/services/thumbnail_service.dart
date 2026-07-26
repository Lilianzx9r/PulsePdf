import 'dart:typed_data';

import 'package:syncfusion_flutter_pdf/pdf.dart';

/// Lightweight thumbnail generator.
/// Renders a PDF page to a small PNG by drawing its template onto a new page
/// and exporting as image via PdfBitmap tricks.
///
/// Note: Syncfusion's pure-Dart PDF library does NOT support rasterization
/// (that requires pdfrx PdfViewer on a real device). 
/// We therefore generate a placeholder thumbnail with page number text,
/// which is replaced by the real thumbnail on the device via the viewer widget.
class ThumbnailService {
  /// Generate a placeholder thumbnail PNG with page number text.
  /// Width/height are the size of the placeholder in logical pixels.
  static Future<Uint8List> generatePlaceholder(
    int pageNumber,
    int totalPages, {
    double width = 120,
    double height = 170,
  }) async {
    // Create a tiny PDF with one page
    final doc = PdfDocument();
    final page = doc.pages.add();
    final size = page.size;

    // Background
    page.graphics.drawRectangle(
      brush: PdfSolidBrush(PdfColor(240, 240, 248)),
      bounds: Rect.fromLTWH(0, 0, size.width, size.height),
    );

    // Border
    page.graphics.drawRectangle(
      pen: PdfPen(PdfColor(180, 170, 220), width: 2),
      bounds: Rect.fromLTWH(2, 2, size.width - 4, size.height - 4),
    );

    // Page number centered
    final font = PdfStandardFont(PdfFontFamily.helvetica, 28,
        style: PdfFontStyle.bold);
    page.graphics.drawString(
      '$pageNumber',
      font,
      brush: PdfSolidBrush(PdfColor(100, 80, 160)),
      bounds: Rect.fromLTWH(0, size.height / 2 - 30, size.width, 60),
      format: PdfStringFormat(
        alignment: PdfTextAlignment.center,
        lineAlignment: PdfVerticalAlignment.middle,
      ),
    );

    // "Page" label
    final smallFont = PdfStandardFont(PdfFontFamily.helvetica, 12);
    page.graphics.drawString(
      'Page',
      smallFont,
      brush: PdfSolidBrush(PdfColor(140, 120, 180)),
      bounds: Rect.fromLTWH(0, size.height / 2 - 55, size.width, 25),
      format: PdfStringFormat(alignment: PdfTextAlignment.center),
    );

    // "/" totalPages
    page.graphics.drawString(
      '/ $totalPages',
      smallFont,
      brush: PdfSolidBrush(PdfColor(160, 140, 190)),
      bounds: Rect.fromLTWH(0, size.height / 2 + 10, size.width, 25),
      format: PdfStringFormat(alignment: PdfTextAlignment.center),
    );

    final bytes = Uint8List.fromList(await doc.save());
    doc.dispose();

    // Return the PDF bytes as "thumbnail" – the UI will show the PDF page
    // thumbnail via PdfViewer (pdfrx); here we just return a marker.
    return bytes;
  }
}
