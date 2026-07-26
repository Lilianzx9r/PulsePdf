import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/pdf_document_model.dart';
import '../models/selection_state.dart';
import '../services/clipboard_service.dart';

/// Overlay drawn on top of the PDF viewer in Select mode.
/// Handles:
///   - Tap on annotation → select it (show handles + context menu)
///   - Drag on empty area → rubber-band region selection
///   - Context menu with Copy / Paste / Delete / Duplicate actions
class SelectionLayer extends StatefulWidget {
  final List<PdfAnnotation> annotations;
  final SelectionState selection;
  final double containerWidth;
  final double containerHeight;

  final void Function(PdfAnnotation) onAnnotationSelected;
  final void Function() onClearSelection;
  final void Function(SelectionState) onAreaSelected;

  // Actions
  final void Function(PdfAnnotation) onCopyAnnotation;
  final void Function(PdfAnnotation) onDeleteAnnotation;
  final void Function(PdfAnnotation) onDuplicateAnnotation;
  final void Function(Offset relPos) onPasteAt;
  final void Function(String id, double dx, double dy) onMoveAnnotation;
  final void Function(String id, double dw, double dh) onResizeAnnotation;
  final void Function(String id, double newRotation) onRotateAnnotation;

  const SelectionLayer({
    super.key,
    required this.annotations,
    required this.selection,
    required this.containerWidth,
    required this.containerHeight,
    required this.onAnnotationSelected,
    required this.onClearSelection,
    required this.onAreaSelected,
    required this.onCopyAnnotation,
    required this.onDeleteAnnotation,
    required this.onDuplicateAnnotation,
    required this.onPasteAt,
    required this.onMoveAnnotation,
    required this.onResizeAnnotation,
    required this.onRotateAnnotation,
  });

  @override
  State<SelectionLayer> createState() => _SelectionLayerState();
}

class _SelectionLayerState extends State<SelectionLayer> {
  // Rubber-band drag state
  Offset? _dragStart;
  Offset? _dragCurrent;
  bool _isDragging = false;

  // ── Helpers ──────────────────────────────────────────────────────────────────

  Rect? get _rubberBand {
    if (_dragStart == null || _dragCurrent == null) return null;
    return Rect.fromPoints(_dragStart!, _dragCurrent!);
  }

  /// Hit-test: find the topmost annotation at [pos] (absolute pixels).
  PdfAnnotation? _hitTest(Offset pos) {
    for (final a in widget.annotations.reversed) {
      final left = a.x * widget.containerWidth;
      final top = a.y * widget.containerHeight;
      final right = left + a.width * widget.containerWidth;
      final bottom = top + a.height * widget.containerHeight;
      if (pos.dx >= left && pos.dx <= right &&
          pos.dy >= top && pos.dy <= bottom) {
        return a;
      }
    }
    return null;
  }

  // ── Gesture handlers ──────────────────────────────────────────────────────────

  void _onTapDown(TapDownDetails d) {
    final hit = _hitTest(d.localPosition);
    if (hit != null) {
      widget.onAnnotationSelected(hit);
    } else {
      widget.onClearSelection();
    }
  }

  void _onPanStart(DragStartDetails d) {
    final hit = _hitTest(d.localPosition);
    if (hit == null) {
      // Start rubber-band
      setState(() {
        _dragStart = d.localPosition;
        _dragCurrent = d.localPosition;
        _isDragging = true;
      });
      widget.onClearSelection();
    }
  }

  void _onPanUpdate(DragUpdateDetails d) {
    if (_isDragging) {
      setState(() => _dragCurrent = d.localPosition);
    }
  }

  void _onPanEnd(DragEndDetails d) {
    if (_isDragging && _rubberBand != null) {
      final band = _rubberBand!;
      if (band.width > 10 && band.height > 10) {
        // Find annotations inside the band
        final inside = widget.annotations.where((a) {
          final aLeft = a.x * widget.containerWidth;
          final aTop = a.y * widget.containerHeight;
          final aRight = aLeft + a.width * widget.containerWidth;
          final aBottom = aTop + a.height * widget.containerHeight;
          return band.overlaps(Rect.fromLTRB(aLeft, aTop, aRight, aBottom));
        }).toList();

        widget.onAreaSelected(SelectionState(
          selX: band.left / widget.containerWidth,
          selY: band.top / widget.containerHeight,
          selW: band.width / widget.containerWidth,
          selH: band.height / widget.containerHeight,
        ));

        // Select first annotation in band if any
        if (inside.isNotEmpty) widget.onAnnotationSelected(inside.first);
      }
      setState(() {
        _dragStart = null;
        _dragCurrent = null;
        _isDragging = false;
      });
    }
  }

  // ── Context menu ──────────────────────────────────────────────────────────────

  void _showContextMenu(BuildContext context, Offset globalPos,
      PdfAnnotation annotation) async {
    final clipboard = PdfClipboardService.instance;
    final hasClip = clipboard.hasContent;
    final hasSystemText = await clipboard.hasSystemText();

    if (!mounted) return;

    final result = await showMenu<_MenuAction>(
      context: context,
      position: RelativeRect.fromLTRB(
          globalPos.dx, globalPos.dy, globalPos.dx + 1, globalPos.dy + 1),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      items: [
        _menuItem(_MenuAction.copy, Icons.copy_rounded, 'Copier'),
        _menuItem(_MenuAction.cut, Icons.content_cut_rounded, 'Couper'),
        if (hasClip || hasSystemText)
          _menuItem(_MenuAction.paste, Icons.content_paste_rounded,
              'Coller à côté'),
        const PopupMenuDivider(),
        _menuItem(_MenuAction.duplicate, Icons.copy_all_rounded, 'Dupliquer'),
        const PopupMenuDivider(),
        _menuItem(_MenuAction.delete, Icons.delete_outline_rounded, 'Supprimer',
            isDestructive: true),
      ],
    );

    if (!mounted) return;
    _handleMenuAction(result, annotation, globalPos);
  }

  void _showEmptyContextMenu(BuildContext context, Offset globalPos) async {
    final clipboard = PdfClipboardService.instance;
    final hasClip = clipboard.hasContent;
    final hasSystemText = await clipboard.hasSystemText();

    if (!mounted || (!hasClip && !hasSystemText)) return;

    final result = await showMenu<_MenuAction>(
      context: context,
      position: RelativeRect.fromLTRB(
          globalPos.dx, globalPos.dy, globalPos.dx + 1, globalPos.dy + 1),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      items: [
        if (hasClip)
          _menuItem(_MenuAction.paste, Icons.content_paste_rounded, 'Coller'),
        if (hasSystemText)
          _menuItem(_MenuAction.pasteText, Icons.text_fields_rounded,
              'Coller le texte système'),
      ],
    );

    if (!mounted) return;
    if (result == _MenuAction.paste || result == _MenuAction.pasteText) {
      final rel = Offset(
        globalPos.dx / widget.containerWidth,
        globalPos.dy / widget.containerHeight,
      );
      widget.onPasteAt(rel);
    }
  }

  void _handleMenuAction(
      _MenuAction? action, PdfAnnotation annotation, Offset globalPos) {
    if (action == null) return;
    switch (action) {
      case _MenuAction.copy:
        widget.onCopyAnnotation(annotation);
        break;
      case _MenuAction.cut:
        widget.onCopyAnnotation(annotation);
        widget.onDeleteAnnotation(annotation);
        break;
      case _MenuAction.paste:
      case _MenuAction.pasteText:
        final rel = Offset(
          (annotation.x + annotation.width + 0.02)
              .clamp(0.0, 0.95),
          annotation.y,
        );
        widget.onPasteAt(rel);
        break;
      case _MenuAction.duplicate:
        widget.onDuplicateAnnotation(annotation);
        break;
      case _MenuAction.delete:
        widget.onDeleteAnnotation(annotation);
        break;
    }
  }

  PopupMenuItem<_MenuAction> _menuItem(_MenuAction action, IconData icon,
      String label, {bool isDestructive = false}) {
    final color = isDestructive ? Colors.red : null;
    return PopupMenuItem(
      value: action,
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 10),
          Text(label, style: TextStyle(color: color)),
        ],
      ),
    );
  }

  // ── Build ────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final sel = widget.selection;

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTapDown: _onTapDown,
      onPanStart: _onPanStart,
      onPanUpdate: _onPanUpdate,
      onPanEnd: _onPanEnd,
      onSecondaryTapUp: (d) {
        // Right-click / secondary tap
        final hit = _hitTest(d.localPosition);
        if (hit != null) {
          widget.onAnnotationSelected(hit);
          _showContextMenu(context, d.globalPosition, hit);
        } else {
          _showEmptyContextMenu(context, d.globalPosition);
        }
      },
      onLongPressStart: (d) {
        final hit = _hitTest(d.localPosition);
        if (hit != null) {
          widget.onAnnotationSelected(hit);
          _showContextMenu(context, d.globalPosition, hit);
        } else {
          _showEmptyContextMenu(context, d.globalPosition);
        }
      },
      child: Stack(
        children: [
          // ── Rubber-band selection rect ──────────────────────────────────────
          if (_rubberBand != null)
            Positioned(
              left: _rubberBand!.left,
              top: _rubberBand!.top,
              width: _rubberBand!.width,
              height: _rubberBand!.height,
              child: Container(
                decoration: BoxDecoration(
                  color: cs.primary.withOpacity(0.08),
                  border:
                      Border.all(color: cs.primary.withOpacity(0.6), width: 1.5),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),

          // ── Area selection indicator ────────────────────────────────────────
          if (sel.hasAreaSelected && !_isDragging)
            Positioned(
              left: sel.selX! * widget.containerWidth,
              top: sel.selY! * widget.containerHeight,
              width: sel.selW! * widget.containerWidth,
              height: sel.selH! * widget.containerHeight,
              child: Container(
                decoration: BoxDecoration(
                  color: cs.primaryContainer.withOpacity(0.15),
                  border: Border.all(
                      color: cs.primary.withOpacity(0.4),
                      width: 1,
                      style: BorderStyle.solid),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),

          // ── Selected annotation overlay ─────────────────────────────────────
          if (sel.hasAnnotationSelected)
            _SelectedAnnotationOverlay(
              annotation: sel.selectedAnnotation!,
              containerWidth: widget.containerWidth,
              containerHeight: widget.containerHeight,
              onMove: (dx, dy) => widget.onMoveAnnotation(
                  sel.selectedAnnotation!.id, dx, dy),
              onResize: (dw, dh) => widget.onResizeAnnotation(
                  sel.selectedAnnotation!.id, dw, dh),
              onRotate: (angle) => widget.onRotateAnnotation(
                  sel.selectedAnnotation!.id, angle),
              onShowMenu: (globalPos) => _showContextMenu(
                  context, globalPos, sel.selectedAnnotation!),
            ),

          // ── Clipboard floating bar (when something is in clipboard) ─────────
          if (PdfClipboardService.instance.hasContent)
            Positioned(
              bottom: 16,
              left: 0,
              right: 0,
              child: Center(
                child: _ClipboardBar(
                  content: PdfClipboardService.instance.content!,
                  onPaste: () {
                    widget.onPasteAt(const Offset(0.1, 0.1));
                  },
                  onClear: () {
                    PdfClipboardService.instance.clear();
                    setState(() {});
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ── Selected annotation overlay with handles ──────────────────────────────────

class _SelectedAnnotationOverlay extends StatefulWidget {
  final PdfAnnotation annotation;
  final double containerWidth;
  final double containerHeight;
  final void Function(double dx, double dy) onMove;
  final void Function(double dw, double dh) onResize;
  final void Function(double newRotation) onRotate;
  final void Function(Offset globalPos) onShowMenu;

  const _SelectedAnnotationOverlay({
    required this.annotation,
    required this.containerWidth,
    required this.containerHeight,
    required this.onMove,
    required this.onResize,
    required this.onRotate,
    required this.onShowMenu,
  });

  @override
  State<_SelectedAnnotationOverlay> createState() =>
      _SelectedAnnotationOverlayState();
}

class _SelectedAnnotationOverlayState
    extends State<_SelectedAnnotationOverlay> {
  // Anchors the rotated box itself, used to resolve its CENTER in true
  // global screen coordinates during a rotation drag — this is what makes
  // the angle computation correct regardless of the box's current rotation
  // (the earlier implementation nested the rotate-handle's GestureDetector
  // INSIDE the same Transform.rotate as the box, so `d.delta` was reported
  // in the box's own rotated local space — meaning a purely horizontal drag
  // stopped corresponding to "rotate" as soon as the angle moved away from
  // 0°, which is why rotation felt broken/unusable).
  final GlobalKey _boxKey = GlobalKey();

  static const double _pi = 3.141592653589793;

  void _onRotateDrag(DragUpdateDetails d) {
    final box = _boxKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.attached) return;

    final size = box.size;
    final centerGlobal =
        box.localToGlobal(Offset(size.width / 2, size.height / 2));

    // Absolute angle of the pointer relative to the box's true center,
    // recomputed fully on every update (not accumulated via delta) so the
    // rotation always matches exactly where the pointer currently is.
    final dx = d.globalPosition.dx - centerGlobal.dx;
    final dy = d.globalPosition.dy - centerGlobal.dy;
    final raw = math.atan2(dy, dx); // 0 = pointer to the right of center

    // Our convention: rotation = 0 means the handle rests directly ABOVE
    // the box. atan2 gives -π/2 for "straight up", so add π/2 to remap
    // that to our 0. This also makes positive rotation = clockwise,
    // matching Flutter's own Transform.rotate convention.
    widget.onRotate(raw + _pi / 2);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final annotation = widget.annotation;

    final left = annotation.x * widget.containerWidth;
    final top = annotation.y * widget.containerHeight;
    final width = annotation.width * widget.containerWidth;
    final height = annotation.height * widget.containerHeight;
    final boxW = width + 4;
    final boxH = height + 4;

    const handleSize = 12.0;
    const halfHandle = handleSize / 2;
    const rotateHandleGap = 28.0; // distance above the box for the rotate handle
    const rotateHandleSize = 20.0;

    // Where the rotation handle is DISPLAYED: orbiting the box's center at
    // a fixed distance, offset by the box's current rotation angle, so it
    // visually stays "attached" to the box as it turns — while its actual
    // gesture detection (above) lives in unrotated, global coordinates.
    final centerX = left - 2 + boxW / 2;
    final centerY = top - 2 + boxH / 2;
    final handleDistance = boxH / 2 + rotateHandleGap;
    final handleAngle = annotation.rotation - _pi / 2; // 0 rotation → "up"
    final handleCx = centerX + handleDistance * math.cos(handleAngle);
    final handleCy = centerY + handleDistance * math.sin(handleAngle);

    // Line from the box edge to the handle, also rotated to match.
    final lineStartDist = boxH / 2;
    final lineStartX = centerX + lineStartDist * math.cos(handleAngle);
    final lineStartY = centerY + lineStartDist * math.sin(handleAngle);

    return Stack(
      clipBehavior: Clip.none,
      children: [
        // ── Rotated box: border, drag area, corner resize handles ──────────
        Positioned(
          key: _boxKey,
          left: left - 2,
          top: top - 2,
          width: boxW,
          height: boxH,
          child: Transform.rotate(
            angle: annotation.rotation,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                GestureDetector(
                  onPanUpdate: (d) => widget.onMove(
                    d.delta.dx / widget.containerWidth,
                    d.delta.dy / widget.containerHeight,
                  ),
                  onSecondaryTapUp: (d) => widget.onShowMenu(d.globalPosition),
                  onLongPressStart: (d) => widget.onShowMenu(d.globalPosition),
                  child: Container(
                    width: boxW,
                    height: boxH,
                    decoration: BoxDecoration(
                      border: Border.all(color: cs.primary, width: 2),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Align(
                      alignment: Alignment.topRight,
                      child: GestureDetector(
                        onTap: () => widget.onShowMenu(Offset(left + width, top)),
                        child: Container(
                          margin: const EdgeInsets.all(3),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 3),
                          decoration: BoxDecoration(
                            color: cs.primary,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Icon(Icons.more_horiz_rounded,
                              color: cs.onPrimary, size: 14),
                        ),
                      ),
                    ),
                  ),
                ),
                ..._cornerHandles(cs, width, height, halfHandle),
              ],
            ),
          ),
        ),

        // ── Connecting line (unrotated space, positioned via trig) ─────────
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(
              painter: _RotateLinePainter(
                from: Offset(lineStartX, lineStartY),
                to: Offset(handleCx, handleCy),
                color: cs.primary.withOpacity(0.6),
              ),
            ),
          ),
        ),

        // ── Rotation handle (unrotated/global gesture space) ───────────────
        Positioned(
          left: handleCx - rotateHandleSize / 2,
          top: handleCy - rotateHandleSize / 2,
          child: GestureDetector(
            onPanUpdate: _onRotateDrag,
            child: Container(
              width: rotateHandleSize,
              height: rotateHandleSize,
              decoration: BoxDecoration(
                color: cs.surface,
                shape: BoxShape.circle,
                border: Border.all(color: cs.primary, width: 2),
                boxShadow: [
                  BoxShadow(
                    color: cs.shadow.withOpacity(0.2),
                    blurRadius: 4,
                  ),
                ],
              ),
              child: Icon(Icons.rotate_right_rounded,
                  size: 13, color: cs.primary),
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _cornerHandles(
      ColorScheme cs, double width, double height, double half) {
    final handles = <_HandlePos>[
      _HandlePos(left: -half, top: -half, dx: -1, dy: -1),
      _HandlePos(left: width - half, top: -half, dx: 1, dy: -1),
      _HandlePos(left: -half, top: height - half, dx: -1, dy: 1),
      _HandlePos(left: width - half, top: height - half, dx: 1, dy: 1),
    ];

    return handles
        .map((h) => Positioned(
              left: h.left,
              top: h.top,
              child: GestureDetector(
                onPanUpdate: (d) => widget.onResize(
                  d.delta.dx * h.dx / widget.containerWidth,
                  d.delta.dy * h.dy / widget.containerHeight,
                ),
                child: Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: cs.surface,
                    border: Border.all(color: cs.primary, width: 2),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ))
        .toList();
  }
}

class _HandlePos {
  final double left, top, dx, dy;
  const _HandlePos(
      {required this.left,
      required this.top,
      required this.dx,
      required this.dy});
}

// ── Rotation-handle connecting line ───────────────────────────────────────────

class _RotateLinePainter extends CustomPainter {
  final Offset from, to;
  final Color color;
  const _RotateLinePainter(
      {required this.from, required this.to, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    canvas.drawLine(from, to, paint);
  }

  @override
  bool shouldRepaint(_RotateLinePainter old) =>
      old.from != from || old.to != to || old.color != color;
}

// ── Clipboard floating bar ────────────────────────────────────────────────────

class _ClipboardBar extends StatelessWidget {
  final ClipboardContent content;
  final VoidCallback onPaste;
  final VoidCallback onClear;

  const _ClipboardBar({
    required this.content,
    required this.onPaste,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    String label;
    IconData icon;
    switch (content.type) {
      case ClipboardContentType.annotation:
        icon = Icons.copy_all_rounded;
        final t = content.annotation?.type;
        label = t == AnnotationType.text
            ? 'Texte copié'
            : t == AnnotationType.stamp
                ? 'Tampon copié'
                : t == AnnotationType.highlight
                    ? 'Surlignage copié'
                    : 'Annotation copiée';
        break;
      case ClipboardContentType.text:
        icon = Icons.text_fields_rounded;
        label =
            '"${content.text?.substring(0, math.min(content.text!.length, 24))}…"';
        break;
      case ClipboardContentType.image:
        icon = Icons.image_rounded;
        label = 'Image copiée';
        break;
    }

    return Material(
      color: cs.inverseSurface,
      borderRadius: BorderRadius.circular(24),
      elevation: 4,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: cs.onInverseSurface, size: 18),
            const SizedBox(width: 8),
            Text(label,
                style: TextStyle(
                    color: cs.onInverseSurface,
                    fontSize: 13,
                    fontWeight: FontWeight.w500)),
            const SizedBox(width: 12),
            TextButton(
              onPressed: onPaste,
              style: TextButton.styleFrom(
                foregroundColor: cs.inversePrimary,
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text('Coller',
                  style: TextStyle(fontWeight: FontWeight.w700)),
            ),
            IconButton(
              onPressed: onClear,
              icon: Icon(Icons.close_rounded,
                  color: cs.onInverseSurface.withOpacity(0.7), size: 16),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            ),
          ],
        ),
      ),
    );
  }
}

enum _MenuAction { copy, cut, paste, pasteText, duplicate, delete }
