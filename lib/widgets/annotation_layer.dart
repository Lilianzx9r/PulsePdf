import 'package:flutter/material.dart';
import '../models/pdf_document_model.dart';
import '../screens/viewer_screen.dart';

class AnnotationLayer extends StatelessWidget {
  final List<PdfAnnotation> annotations;
  final EditorTool activeTool;
  final void Function(Offset relativePos) onTap;
  final void Function(String id) onDeleteAnnotation;
  final void Function(String id, double dx, double dy) onMoveAnnotation;

  const AnnotationLayer({
    super.key,
    required this.annotations,
    required this.activeTool,
    required this.onTap,
    required this.onDeleteAnnotation,
    required this.onMoveAnnotation,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      return GestureDetector(
        behavior: activeTool != EditorTool.none
            ? HitTestBehavior.opaque
            : HitTestBehavior.translucent,
        onTapUp: activeTool != EditorTool.none
            ? (d) => onTap(Offset(
                  d.localPosition.dx / constraints.maxWidth,
                  d.localPosition.dy / constraints.maxHeight,
                ))
            : null,
        child: Stack(children: [
          if (activeTool != EditorTool.none)
            Positioned.fill(
              child: Container(
                color: Colors.blue.withOpacity(0.02),
                child: Center(
                  child: Text(
                    _hint(activeTool),
                    style: TextStyle(
                        color: Colors.blue.withOpacity(0.35),
                        fontSize: 13,
                        fontStyle: FontStyle.italic),
                  ),
                ),
              ),
            ),
          ...annotations.map((a) => _AnnotationWidget(
                annotation: a,
                cw: constraints.maxWidth,
                ch: constraints.maxHeight,
                isEditing: activeTool != EditorTool.none,
                onDelete: () => onDeleteAnnotation(a.id),
                onMove: (dx, dy) => onMoveAnnotation(a.id, dx, dy),
              )),
        ]),
      );
    });
  }

  String _hint(EditorTool t) {
    switch (t) {
      case EditorTool.text:      return 'Appuyez pour ajouter du texte';
      case EditorTool.highlight: return 'Appuyez pour surligner';
      case EditorTool.stamp:     return 'Appuyez pour poser le tampon';
      case EditorTool.rectangle: return 'Appuyez pour dessiner un rectangle';
      case EditorTool.pageBreak: return 'Appuyez pour insérer un saut de page';
      default:                   return '';
    }
  }
}

// ── Individual annotation widget ──────────────────────────────────────────────

class _AnnotationWidget extends StatelessWidget {
  final PdfAnnotation annotation;
  final double cw, ch;
  final bool isEditing;
  final VoidCallback onDelete;
  final void Function(double dx, double dy) onMove;

  const _AnnotationWidget({
    required this.annotation,
    required this.cw,
    required this.ch,
    required this.isEditing,
    required this.onDelete,
    required this.onMove,
  });

  @override
  Widget build(BuildContext context) {
    final left = annotation.x * cw;
    final top  = annotation.y * ch;
    final w    = annotation.width * cw;
    final h    = annotation.height * ch;

    // Page-break: full-width dashed line
    if (annotation.type == AnnotationType.pageBreak) {
      return Positioned(
        left: 0, top: top, right: 0, height: 24,
        child: _PageBreakWidget(isEditing: isEditing, onDelete: onDelete),
      );
    }

    return Positioned(
      left: left, top: top, width: w, height: h,
      child: GestureDetector(
        onPanUpdate: isEditing
            ? (d) => onMove(d.delta.dx / cw, d.delta.dy / ch)
            : null,
        child: Stack(clipBehavior: Clip.none, children: [
          Transform.rotate(
            angle: annotation.rotation,
            child: _buildContent(),
          ),
          if (isEditing) _deleteBtn(),
        ]),
      ),
    );
  }

  Widget _buildContent() {
    switch (annotation.type) {
      case AnnotationType.text:
        return _TextWidget(a: annotation);
      case AnnotationType.highlight:
        return _HighlightWidget(a: annotation);
      case AnnotationType.stamp:
        return _StampWidget(a: annotation);
      case AnnotationType.rectangle:
        return _RectWidget(a: annotation);
      case AnnotationType.signature:
      case AnnotationType.freehand:
        return _ImageWidget(a: annotation);
      case AnnotationType.pageBreak:
        return const SizedBox();
    }
  }

  Widget _deleteBtn() => Positioned(
        top: -12, right: -12,
        child: GestureDetector(
          onTap: onDelete,
          child: Container(
            width: 24, height: 24,
            decoration: const BoxDecoration(
                color: Colors.red, shape: BoxShape.circle),
            child: const Icon(Icons.close, color: Colors.white, size: 14),
          ),
        ),
      );
}

// ── Text ──────────────────────────────────────────────────────────────────────

class _TextWidget extends StatelessWidget {
  final PdfAnnotation a;
  const _TextWidget({required this.a});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.82),
        border: Border.all(color: Color(a.color).withOpacity(0.4)),
        borderRadius: BorderRadius.circular(3),
      ),
      child: Text(
        a.text ?? '',
        style: TextStyle(
          color: Color(a.color).withOpacity(a.opacity),
          fontSize: a.fontSize * 0.75,
          fontWeight: a.isBold ? FontWeight.bold : FontWeight.normal,
          fontStyle: a.isItalic ? FontStyle.italic : FontStyle.normal,
          decoration: a.isUnderline ? TextDecoration.underline : null,
          fontFamily: _flutterFont(a.fontFamilyName),
          height: 1.25,
        ),
        overflow: TextOverflow.clip,
      ),
    );
  }

  String? _flutterFont(PdfFontFamilyName f) {
    switch (f) {
      case PdfFontFamilyName.helvetica: return null; // system sans
      case PdfFontFamilyName.arial:     return null;
      case PdfFontFamilyName.times:     return 'serif';
      case PdfFontFamilyName.georgia:   return 'serif';
      case PdfFontFamilyName.courier:   return 'monospace';
    }
  }
}

// ── Highlight ─────────────────────────────────────────────────────────────────

class _HighlightWidget extends StatelessWidget {
  final PdfAnnotation a;
  const _HighlightWidget({required this.a});
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: Color(a.color).withOpacity(a.opacity * 0.4),
          borderRadius: BorderRadius.circular(2),
        ),
      );
}

// ── Rectangle ─────────────────────────────────────────────────────────────────

class _RectWidget extends StatelessWidget {
  final PdfAnnotation a;
  const _RectWidget({required this.a});

  @override
  Widget build(BuildContext context) {
    final fill   = Color(a.color).withOpacity(a.isFilled ? a.opacity : 0);
    final stroke = Color(a.strokeColor).withOpacity(a.opacity);
    final bw     = a.strokeWidth.clamp(0.0, 20.0);

    return Container(
      decoration: BoxDecoration(
        color: a.isFilled ? fill : Colors.transparent,
        border: bw > 0
            ? Border.all(color: stroke, width: bw.clamp(0.5, 12.0))
            : null,
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}

// ── Stamp ─────────────────────────────────────────────────────────────────────

class _StampWidget extends StatelessWidget {
  final PdfAnnotation a;
  const _StampWidget({required this.a});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: _color(), width: 2.5),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Center(
        child: Text(
          _label(),
          style: TextStyle(
            color: _color(),
            fontSize: a.fontSize * 0.65,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.2,
          ),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }

  String _label() {
    switch (a.stampType) {
      case StampType.approved:     return 'APPROUVÉ';
      case StampType.rejected:     return 'REFUSÉ';
      case StampType.confidential: return 'CONFIDENTIEL';
      case StampType.draft:        return 'BROUILLON';
      case StampType.urgent:       return 'URGENT';
      case StampType.forReview:    return 'À RÉVISER';
      case StampType.custom:       return a.stampLabel ?? 'STAMP';
      default:                     return 'STAMP';
    }
  }

  Color _color() {
    switch (a.stampType) {
      case StampType.approved:     return Colors.green.shade700;
      case StampType.rejected:     return Colors.red.shade700;
      case StampType.confidential: return Colors.red.shade900;
      case StampType.draft:        return Colors.grey.shade700;
      case StampType.urgent:       return Colors.orange.shade800;
      case StampType.forReview:    return Colors.blue.shade700;
      default:                     return Colors.purple.shade700;
    }
  }
}

// ── Image / Signature / Freehand ──────────────────────────────────────────────

class _ImageWidget extends StatelessWidget {
  final PdfAnnotation a;
  const _ImageWidget({required this.a});
  @override
  Widget build(BuildContext context) {
    if (a.imageData == null) return const SizedBox();
    // BoxFit.fill (not .contain): stretch to exactly match the annotation's
    // box when resized — mirrors how the PDF export draws the image into
    // its bounds (also a stretch-to-fill), so the on-screen preview and the
    // exported PDF look the same.
    return Image.memory(a.imageData!, fit: BoxFit.fill);
  }
}

// ── Page break marker ─────────────────────────────────────────────────────────

class _PageBreakWidget extends StatelessWidget {
  final bool isEditing;
  final VoidCallback onDelete;
  const _PageBreakWidget({required this.isEditing, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Stack(children: [
      Center(
        child: Row(children: [
          Expanded(
            child: CustomPaint(painter: _DashPainter(color: cs.primary)),
          ),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 8),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: cs.primaryContainer,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.horizontal_split_rounded,
                  size: 14, color: cs.onPrimaryContainer),
              const SizedBox(width: 4),
              Text('Saut de page',
                  style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: cs.onPrimaryContainer)),
            ]),
          ),
          Expanded(
            child: CustomPaint(painter: _DashPainter(color: cs.primary)),
          ),
        ]),
      ),
      if (isEditing)
        Positioned(
          right: 4, top: 0,
          child: GestureDetector(
            onTap: onDelete,
            child: Container(
              width: 20, height: 20,
              decoration:
                  const BoxDecoration(color: Colors.red, shape: BoxShape.circle),
              child: const Icon(Icons.close, color: Colors.white, size: 12),
            ),
          ),
        ),
    ]);
  }
}

class _DashPainter extends CustomPainter {
  final Color color;
  _DashPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withOpacity(0.6)
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    const dash = 6.0, gap = 4.0;
    double x = 0;
    while (x < size.width) {
      canvas.drawLine(Offset(x, size.height / 2),
          Offset((x + dash).clamp(0, size.width), size.height / 2), paint);
      x += dash + gap;
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) => old.color != color;
}
