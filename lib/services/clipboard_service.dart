import 'dart:typed_data';
import 'package:flutter/services.dart';
import '../models/pdf_document_model.dart';

/// What can be held in the internal clipboard.
enum ClipboardContentType { annotation, text, image }

class ClipboardContent {
  final ClipboardContentType type;

  /// For annotation: the full annotation object (deep copy).
  final PdfAnnotation? annotation;

  /// For plain text (extracted from PDF or typed annotation).
  final String? text;

  /// For image data (signature, freehand, or extracted image).
  final Uint8List? imageData;

  const ClipboardContent._({
    required this.type,
    this.annotation,
    this.text,
    this.imageData,
  });

  factory ClipboardContent.fromAnnotation(PdfAnnotation a) =>
      ClipboardContent._(type: ClipboardContentType.annotation, annotation: a);

  factory ClipboardContent.fromText(String t) =>
      ClipboardContent._(type: ClipboardContentType.text, text: t);

  factory ClipboardContent.fromImage(Uint8List data) =>
      ClipboardContent._(type: ClipboardContentType.image, imageData: data);
}

/// Singleton clipboard manager for PulsePDF.
/// Manages two parallel clipboards:
///   1. Internal clipboard — holds rich content (annotations, images).
///   2. System clipboard — holds plain text via [Clipboard] (Flutter built-in).
class PdfClipboardService {
  PdfClipboardService._();
  static final instance = PdfClipboardService._();

  ClipboardContent? _internal;

  // ── Internal clipboard ───────────────────────────────────────────────────────

  void copyAnnotation(PdfAnnotation annotation) {
    // Deep-copy the annotation so later edits to the original don't mutate
    // the clipboard contents. A fresh id is assigned on paste, not here.
    _internal = ClipboardContent.fromAnnotation(
      PdfAnnotation(
        id: annotation.id,
        type: annotation.type,
        x: annotation.x,
        y: annotation.y,
        width: annotation.width,
        height: annotation.height,
        pageNumber: annotation.pageNumber,
        layerId: annotation.layerId,
        text: annotation.text,
        fontFamilyName: annotation.fontFamilyName,
        fontSize: annotation.fontSize,
        isBold: annotation.isBold,
        isItalic: annotation.isItalic,
        isUnderline: annotation.isUnderline,
        color: annotation.color,
        strokeColor: annotation.strokeColor,
        strokeWidth: annotation.strokeWidth,
        isFilled: annotation.isFilled,
        opacity: annotation.opacity,
        stampType: annotation.stampType,
        stampLabel: annotation.stampLabel,
        imageData: annotation.imageData != null
            ? Uint8List.fromList(annotation.imageData!)
            : null,
        zIndex: annotation.zIndex,
        rotation: annotation.rotation,
        createdAt: annotation.createdAt,
      ),
    );

    // Also copy plain text to the system clipboard for text annotations.
    if (annotation.text != null && annotation.text!.isNotEmpty) {
      Clipboard.setData(ClipboardData(text: annotation.text!));
    }
  }

  void copyImage(Uint8List data) {
    _internal = ClipboardContent.fromImage(Uint8List.fromList(data));
  }

  void copyText(String text) {
    _internal = ClipboardContent.fromText(text);
    Clipboard.setData(ClipboardData(text: text));
  }

  bool get hasContent => _internal != null;

  ClipboardContent? get content => _internal;

  void clear() => _internal = null;

  // ── System clipboard (text only) ─────────────────────────────────────────────

  Future<String?> getSystemText() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    return data?.text;
  }

  Future<bool> hasSystemText() async {
    return await Clipboard.hasStrings();
  }
}
