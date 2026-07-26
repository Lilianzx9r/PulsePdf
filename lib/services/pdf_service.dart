import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart' show Color, Colors;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;
import 'package:uuid/uuid.dart';

import '../models/pdf_document_model.dart' as model;

class PdfService {
  static const _uuid = Uuid();

  static Future<Uint8List> loadBytes(String filePath) =>
      File(filePath).readAsBytes();

  // ── Save ────────────────────────────────────────────────────────────────────

  /// Renders all printable annotations onto [originalBytes] and returns the
  /// resulting PDF bytes, without writing anything to disk. Used both by
  /// [saveAnnotatedPdf] (desktop: write to a chosen path) and by the Android
  /// save flow (pass bytes directly to a SAF file_picker dialog).
  static Future<Uint8List> buildAnnotatedPdfBytes(
    model.PdfDocumentModel docModel,
    Uint8List originalBytes,
  ) async {
    final document = sf.PdfDocument(inputBytes: originalBytes);

    final printableLayers = docModel.layers
        .where((l) => l.isPrintable)
        .map((l) => l.id)
        .toSet();

    final sorted = List<model.PdfAnnotation>.from(docModel.annotations)
      ..sort((a, b) {
        final la = docModel.layerById(a.layerId)?.order ?? 0;
        final lb = docModel.layerById(b.layerId)?.order ?? 0;
        if (la != lb) return la.compareTo(lb);
        return a.zIndex.compareTo(b.zIndex);
      });

    for (final annotation in sorted) {
      if (annotation.type == model.AnnotationType.pageBreak) continue;
      if (!printableLayers.contains(annotation.layerId)) continue;
      if (annotation.pageNumber < 1 ||
          annotation.pageNumber > document.pages.count) continue;

      final page   = document.pages[annotation.pageNumber - 1];
      final sz     = page.size;
      final bounds = ui.Rect.fromLTWH(
        annotation.x * sz.width,
        annotation.y * sz.height,
        annotation.width  * sz.width,
        annotation.height * sz.height,
      );

      // Apply rotation (if any) around the annotation's own center using
      // Syncfusion's graphics transform stack: translate to center, rotate,
      // translate back — so the shape/text/image itself is drawn using its
      // normal (unrotated) bounds, and the transform handles the rest.
      final hasRotation = annotation.rotation.abs() > 0.0001;
      if (hasRotation) {
        final cx = bounds.left + bounds.width / 2;
        final cy = bounds.top + bounds.height / 2;
        final degrees = annotation.rotation * 180 / 3.141592653589793;
        page.graphics.save();
        page.graphics.translateTransform(cx, cy);
        page.graphics.rotateTransform(degrees);
        page.graphics.translateTransform(-cx, -cy);
      }

      switch (annotation.type) {
        case model.AnnotationType.text:
          _drawText(page, annotation, bounds); break;
        case model.AnnotationType.highlight:
          _drawHighlight(page, annotation, bounds); break;
        case model.AnnotationType.stamp:
          _drawStamp(page, annotation, bounds); break;
        case model.AnnotationType.rectangle:
          _drawRectangle(page, annotation, bounds); break;
        case model.AnnotationType.signature:
        case model.AnnotationType.freehand:
          if (annotation.imageData != null)
            _drawImage(page, annotation.imageData!, bounds);
          break;
        case model.AnnotationType.pageBreak:
          break;
      }

      if (hasRotation) {
        page.graphics.restore();
      }
    }

    final bytes = Uint8List.fromList(await document.save());
    document.dispose();
    return bytes;
  }

  /// Builds the annotated PDF and writes it to [outputPath], or to a default
  /// location in the app's documents directory if none is given.
  static Future<String> saveAnnotatedPdf(
    model.PdfDocumentModel docModel,
    Uint8List originalBytes, {
    String? outputPath,
  }) async {
    final bytes = await buildAnnotatedPdfBytes(docModel, originalBytes);
    final savePath = outputPath ?? await _defaultPath(docModel.fileName);
    await File(savePath).writeAsBytes(bytes);
    return savePath;
  }

  // ── Drawing ─────────────────────────────────────────────────────────────────

  static void _drawText(sf.PdfPage page, model.PdfAnnotation a, ui.Rect bounds) {
    final font  = _buildFont(a);
    final color = _toSfColor(a.color, a.opacity);

    page.graphics.drawString(
      a.text ?? '',
      font,
      brush: sf.PdfSolidBrush(color),
      bounds: bounds,
      format: sf.PdfStringFormat(
        wordWrap: sf.PdfWordWrapType.word,
        lineSpacing: 2,
      ),
    );

    if (a.isUnderline) {
      // Approximate underline position from font size
      final lineY = bounds.top + a.fontSize * 0.85;
      page.graphics.drawLine(
        sf.PdfPen(_toSfColor(a.color, a.opacity), width: 1),
        ui.Offset(bounds.left,  lineY),
        ui.Offset(bounds.right, lineY),
      );
    }
  }

  static void _drawHighlight(sf.PdfPage page, model.PdfAnnotation a, ui.Rect bounds) {
    page.graphics.drawRectangle(
      brush: sf.PdfSolidBrush(_toSfColor(a.color, a.opacity * 0.4)),
      bounds: bounds,
    );
  }

  static void _drawRectangle(sf.PdfPage page, model.PdfAnnotation a, ui.Rect bounds) {
    final g    = page.graphics;
    final fill = _toSfColor(a.color,       a.opacity);
    final strk = _toSfColor(a.strokeColor, a.opacity);

    if (a.isFilled) {
      g.drawRectangle(
        brush: sf.PdfSolidBrush(fill),
        pen: a.strokeWidth > 0 ? sf.PdfPen(strk, width: a.strokeWidth) : null,
        bounds: bounds,
      );
    } else {
      g.drawRectangle(
        pen: sf.PdfPen(strk, width: a.strokeWidth > 0 ? a.strokeWidth : 2),
        bounds: bounds,
      );
    }
  }

  static void _drawStamp(sf.PdfPage page, model.PdfAnnotation a, ui.Rect bounds) {
    final g       = page.graphics;
    final label   = _stampLabel(a.stampType, a.stampLabel);
    final color   = _stampColor(a.stampType);
    final sfColor = sf.PdfColor(color.red, color.green, color.blue);

    g.drawRectangle(pen: sf.PdfPen(sfColor, width: 3), bounds: bounds);
    g.drawString(
      label,
      sf.PdfStandardFont(sf.PdfFontFamily.helvetica, a.fontSize,
          style: sf.PdfFontStyle.bold),
      brush: sf.PdfSolidBrush(sfColor),
      bounds: bounds,
      format: sf.PdfStringFormat(
        alignment:     sf.PdfTextAlignment.center,
        lineAlignment: sf.PdfVerticalAlignment.middle,
      ),
    );
  }

  static void _drawImage(sf.PdfPage page, Uint8List data, ui.Rect bounds) {
    try { page.graphics.drawImage(sf.PdfBitmap(data), bounds); } catch (_) {}
  }

  // ── Font builder ────────────────────────────────────────────────────────────

  static sf.PdfFont _buildFont(model.PdfAnnotation a) {
    final family = _sfFontFamily(a.fontFamilyName);
    // PdfFontStyle.boldItalic doesn't exist in all SDK versions;
    // fall back to bold when both requested.
    final sf.PdfFontStyle style;
    if (a.isBold && a.isItalic) {
      style = sf.PdfFontStyle.bold; // best we can do without TrueType embed
    } else if (a.isBold) {
      style = sf.PdfFontStyle.bold;
    } else if (a.isItalic) {
      style = sf.PdfFontStyle.italic;
    } else {
      style = sf.PdfFontStyle.regular;
    }
    return sf.PdfStandardFont(family, a.fontSize, style: style);
  }

  static sf.PdfFontFamily _sfFontFamily(model.PdfFontFamilyName n) {
    switch (n) {
      case model.PdfFontFamilyName.helvetica:
      case model.PdfFontFamilyName.arial:
        return sf.PdfFontFamily.helvetica;
      case model.PdfFontFamilyName.times:
      case model.PdfFontFamilyName.georgia:
        return sf.PdfFontFamily.timesRoman;
      case model.PdfFontFamilyName.courier:
        return sf.PdfFontFamily.courier;
    }
  }

  // ── Utilities ───────────────────────────────────────────────────────────────

  static sf.PdfColor _toSfColor(int argb, double opacity) {
    final a = (argb >> 24) & 0xFF;
    final r = (argb >> 16) & 0xFF;
    final g = (argb >>  8) & 0xFF;
    final b =  argb        & 0xFF;
    return sf.PdfColor(r, g, b, ((a / 255.0) * opacity * 255).round());
  }

  static Color _stampColor(model.StampType? t) {
    switch (t) {
      case model.StampType.approved:     return Colors.green.shade700;
      case model.StampType.rejected:     return Colors.red.shade700;
      case model.StampType.confidential: return Colors.red.shade900;
      case model.StampType.draft:        return Colors.grey.shade700;
      case model.StampType.urgent:       return Colors.orange.shade800;
      case model.StampType.forReview:    return Colors.blue.shade700;
      default:                           return Colors.purple.shade700;
    }
  }

  static String _stampLabel(model.StampType? t, String? custom) {
    switch (t) {
      case model.StampType.approved:     return 'APPROUVÉ';
      case model.StampType.rejected:     return 'REFUSÉ';
      case model.StampType.confidential: return 'CONFIDENTIEL';
      case model.StampType.draft:        return 'BROUILLON';
      case model.StampType.urgent:       return 'URGENT';
      case model.StampType.forReview:    return 'À RÉVISER';
      case model.StampType.custom:       return custom ?? 'STAMP';
      default:                           return 'STAMP';
    }
  }

  static Future<String> _defaultPath(String fileName) async {
    final dir  = await getApplicationDocumentsDirectory();
    final base = p.basenameWithoutExtension(fileName);
    return p.join(dir.path, '${base}_edited.pdf');
  }

  static String generateId() => _uuid.v4();
}
