import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../utils/image_crop_utils.dart';

/// Freehand drawing screen – produces a PNG image of the drawing.
class FreehandScreen extends StatefulWidget {
  const FreehandScreen({super.key});

  @override
  State<FreehandScreen> createState() => _FreehandScreenState();
}

class _FreehandScreenState extends State<FreehandScreen> {
  final GlobalKey _repaintKey = GlobalKey();
  final List<_Stroke> _strokes = [];
  _Stroke? _currentStroke;

  Color _color = Colors.red;
  double _strokeWidth = 3.0;

  final _colors = [
    Colors.red,
    Colors.blue,
    Colors.green,
    Colors.black,
    Colors.orange,
    Colors.purple,
  ];

  Future<void> _confirm() async {
    if (_strokes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Dessinez quelque chose avant de confirmer.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    try {
      RenderRepaintBoundary boundary = _repaintKey.currentContext!
          .findRenderObject() as RenderRepaintBoundary;
      ui.Image image = await boundary.toImage(pixelRatio: 2.0);
      ByteData? byteData =
          await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData != null && mounted) {
        final cropped = cropToOpaqueContent(byteData.buffer.asUint8List());
        Navigator.pop(context, cropped);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur : $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Annotation manuscrite'),
        actions: [
          TextButton.icon(
            onPressed: () => setState(() => _strokes.clear()),
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Effacer'),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton.icon(
              onPressed: _confirm,
              icon: const Icon(Icons.check_rounded),
              label: const Text('Insérer'),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          // ── Tool bar ───────────────────────────────────────────────────────
          Container(
            color: cs.surfaceContainerLow,
            padding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                const Text('Couleur : '),
                ..._colors.map(
                  (c) => GestureDetector(
                    onTap: () => setState(() => _color = c),
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: c,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _color == c ? cs.primary : Colors.transparent,
                          width: 2.5,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                const Text('Épaisseur : '),
                Expanded(
                  child: Slider(
                    value: _strokeWidth,
                    min: 1,
                    max: 12,
                    divisions: 11,
                    label: _strokeWidth.toStringAsFixed(0),
                    onChanged: (v) => setState(() => _strokeWidth = v),
                  ),
                ),
              ],
            ),
          ),

          // ── Canvas ─────────────────────────────────────────────────────────
          Expanded(
            child: Container(
              margin: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: cs.outlineVariant, width: 1.5),
              ),
              clipBehavior: Clip.antiAlias,
              child: RepaintBoundary(
                key: _repaintKey,
                child: GestureDetector(
                  onPanStart: (d) {
                    setState(() {
                      _currentStroke = _Stroke(
                        points: [d.localPosition],
                        color: _color,
                        strokeWidth: _strokeWidth,
                      );
                      _strokes.add(_currentStroke!);
                    });
                  },
                  onPanUpdate: (d) {
                    setState(() =>
                        _currentStroke?.points.add(d.localPosition));
                  },
                  onPanEnd: (_) => setState(() => _currentStroke = null),
                  child: CustomPaint(
                    painter: _FreehandPainter(_strokes),
                    child: Container(color: Colors.white),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Stroke {
  final List<Offset> points;
  final Color color;
  final double strokeWidth;

  _Stroke({required this.points, required this.color, required this.strokeWidth});
}

class _FreehandPainter extends CustomPainter {
  final List<_Stroke> strokes;
  _FreehandPainter(this.strokes);

  @override
  void paint(Canvas canvas, Size size) {
    for (final stroke in strokes) {
      if (stroke.points.isEmpty) continue;
      final paint = Paint()
        ..color = stroke.color
        ..strokeWidth = stroke.strokeWidth
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;

      final path = Path();
      path.moveTo(stroke.points.first.dx, stroke.points.first.dy);
      for (int i = 1; i < stroke.points.length; i++) {
        path.lineTo(stroke.points[i].dx, stroke.points[i].dy);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_FreehandPainter old) => true;
}
