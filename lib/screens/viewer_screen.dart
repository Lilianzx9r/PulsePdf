import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../models/pdf_document_model.dart';
import '../models/selection_state.dart';
import '../services/app_exit_service.dart';
import '../services/clipboard_service.dart';
import '../services/pdf_service.dart';
import '../services/pdf_text_extractor.dart';
import '../widgets/annotation_layer.dart';
import '../widgets/pdf_page_view.dart';
import '../widgets/layer_indicator.dart';
import '../widgets/layer_panel.dart';
import '../widgets/rectangle_dialog.dart';
import '../widgets/selection_layer.dart';
import '../widgets/toolbar.dart';
import 'signature_screen.dart';
import 'freehand_screen.dart';
import 'page_manager_screen.dart';
import 'conversion_screen.dart';
import '../widgets/stamp_picker.dart';
import '../widgets/text_annotation_dialog.dart';

enum EditorTool {
  none, select, text, highlight, stamp, rectangle, pageBreak, signature, freehand
}

class ViewerScreen extends StatefulWidget {
  final PdfDocumentModel docModel;
  const ViewerScreen({super.key, required this.docModel});

  @override
  State<ViewerScreen> createState() => _ViewerScreenState();
}

class _ViewerScreenState extends State<ViewerScreen> {
  late PdfDocumentModel _doc;
  final GlobalKey<PdfPageViewState> _viewerKey = GlobalKey<PdfPageViewState>();
  final _focusNode = FocusNode();

  Uint8List? _pdfBytes;
  bool _loading  = true;
  bool _saving   = false;
  bool _showLayerPanel = false;  // toggle layer panel

  EditorTool _activeTool = EditorTool.none;
  int _currentPage = 1;
  int _totalPages  = 1;
  double _zoom     = 1.0;

  SelectionState _selection = SelectionState.empty;

  StampType? _pendingStampType;
  String?   _pendingStampLabel;
  Map<String, dynamic>? _pendingRect;

  @override
  void initState() {
    super.initState();
    _doc = widget.docModel;
    _loadPdf();
  }

  @override
  void dispose() { AppExitService.instance.clear(); _focusNode.dispose(); super.dispose(); }

  // ── Load ──────────────────────────────────────────────────────────────────

  Future<void> _loadPdf() async {
    try {
      final bytes = await PdfService.loadBytes(_doc.filePath);
      if (mounted) setState(() { _pdfBytes = bytes; _loading = false; });
    } catch (e) {
      if (mounted) { setState(() => _loading = false); _showError('Impossible de charger : $e'); }
    }
  }

  // ── Tool selection ─────────────────────────────────────────────────────────

  void _selectTool(EditorTool tool) async {
    if (tool == EditorTool.stamp) {
      final r = await showModalBottomSheet<Map<String, dynamic>?>(
        context: context, isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => const StampPicker(),
      );
      if (r == null) return;
      _pendingStampType  = r['type'] as StampType;
      _pendingStampLabel = r['label'] as String?;
    }
    if (tool == EditorTool.rectangle) {
      final r = await showDialog<Map<String, dynamic>?>(
          context: context, builder: (_) => const RectangleDialog());
      if (r == null) return;
      _pendingRect = r;
    }
    if (tool == EditorTool.signature) {
      final data = await Navigator.push<Uint8List>(
          context, MaterialPageRoute(builder: (_) => const SignatureScreen()));
      if (data == null) return;
      _addSignatureAnnotation(data); return;
    }
    if (tool == EditorTool.freehand) {
      final data = await Navigator.push<Uint8List>(
          context, MaterialPageRoute(builder: (_) => const FreehandScreen()));
      if (data == null) return;
      _addFreehandAnnotation(data); return;
    }
    setState(() {
      _activeTool = (_activeTool == tool) ? EditorTool.none : tool;
      if (_activeTool != EditorTool.select) _selection = SelectionState.empty;
    });
    _focusNode.requestFocus();
  }

  // ── Check if active layer allows editing ───────────────────────────────────

  bool get _canEdit {
    final layer = _doc.activeLayer;
    if (!layer.isVisible) {
      _showSnack('Calque masqué — activez la visibilité pour éditer.');
      return false;
    }
    if (layer.isLocked) {
      _showSnack('Calque verrouillé — déverrouillez pour éditer.');
      return false;
    }
    return true;
  }

  // ── Layer tap dispatcher ───────────────────────────────────────────────────

  void _onLayerTap(Offset rel) async {
    if (!_canEdit) return;
    switch (_activeTool) {
      case EditorTool.text:      await _addTextAt(rel);  break;
      case EditorTool.highlight: _addHighlight(rel);     break;
      case EditorTool.stamp:     _addStamp(rel);         break;
      case EditorTool.rectangle: _addRectangle(rel);     break;
      case EditorTool.pageBreak: _addPageBreak(rel);     break;
      default: break;
    }
  }

  // ── Annotation creators ────────────────────────────────────────────────────

  Future<void> _addTextAt(Offset pos) async {
    final r = await showDialog<Map<String, dynamic>?>(
        context: context, builder: (_) => const TextAnnotationDialog());
    if (r == null) return;
    _add(PdfAnnotation(
      id: PdfService.generateId(), type: AnnotationType.text,
      x: pos.dx, y: pos.dy, width: 0.35, height: 0.06,
      pageNumber: _currentPage, layerId: _doc.activeLayerId,
      text: r['text'] as String,
      fontFamilyName: r['fontFamily'] as PdfFontFamilyName,
      fontSize: r['fontSize'] as double,
      isBold: r['bold'] as bool, isItalic: r['italic'] as bool,
      isUnderline: r['underline'] as bool,
      color: r['color'] as int,
    ));
  }

  void _addHighlight(Offset pos) => _add(PdfAnnotation(
    id: PdfService.generateId(), type: AnnotationType.highlight,
    x: pos.dx, y: pos.dy, width: 0.25, height: 0.03,
    pageNumber: _currentPage, layerId: _doc.activeLayerId,
    color: 0xFFFFEB3B, opacity: 0.5,
  ));

  void _addStamp(Offset pos) {
    if (_pendingStampType == null) return;
    _add(PdfAnnotation(
      id: PdfService.generateId(), type: AnnotationType.stamp,
      x: pos.dx, y: pos.dy, width: 0.22, height: 0.07,
      pageNumber: _currentPage, layerId: _doc.activeLayerId,
      stampType: _pendingStampType, stampLabel: _pendingStampLabel, fontSize: 16,
    ));
    // _add() already switches to EditorTool.select and selects the new
    // stamp — no need to force EditorTool.none here anymore.
  }

  void _addRectangle(Offset pos) {
    final r = _pendingRect; if (r == null) return;
    _add(PdfAnnotation(
      id: PdfService.generateId(), type: AnnotationType.rectangle,
      x: pos.dx, y: pos.dy, width: 0.25, height: 0.12,
      pageNumber: _currentPage, layerId: _doc.activeLayerId,
      isFilled: r['isFilled'] as bool,
      color: r['fillColor'] as int, strokeColor: r['strokeColor'] as int,
      strokeWidth: r['strokeWidth'] as double, opacity: r['opacity'] as double,
    ));
  }

  void _addPageBreak(Offset pos) {
    _add(PdfAnnotation(
      id: PdfService.generateId(), type: AnnotationType.pageBreak,
      x: 0, y: pos.dy, width: 1.0, height: 0.0,
      pageNumber: _currentPage, layerId: _doc.activeLayerId,
    ));
    setState(() => _activeTool = EditorTool.none);
    _showSnack('Saut de page inséré.');
  }

  void _addSignatureAnnotation(Uint8List d) => _add(PdfAnnotation(
    id: PdfService.generateId(), type: AnnotationType.signature,
    x: 0.35, y: 0.75, width: 0.3, height: 0.1,
    pageNumber: _currentPage, layerId: _doc.activeLayerId, imageData: d,
  ));

  void _addFreehandAnnotation(Uint8List d) => _add(PdfAnnotation(
    id: PdfService.generateId(), type: AnnotationType.freehand,
    x: 0.1, y: 0.3, width: 0.8, height: 0.3,
    pageNumber: _currentPage, layerId: _doc.activeLayerId, imageData: d,
  ));

  void _add(PdfAnnotation a) => setState(() {
        _doc.annotations.add(a);
        _doc.isModified = true;
        // Feature: any newly added/imported element (text, stamp, rectangle,
        // signature, freehand drawing…) is immediately selected so the user
        // can move/resize/rotate it right away, without an extra tap.
        _activeTool = EditorTool.select;
        _selection = SelectionState(selectedAnnotation: a);
      });

  // ── Edit annotation ────────────────────────────────────────────────────────

  Future<void> _editAnnotation(PdfAnnotation a) async {
    if (a.type != AnnotationType.text) return;
    final layer = _doc.layerById(a.layerId);
    if (layer?.isLocked == true) {
      _showSnack('Calque verrouillé.'); return;
    }
    final r = await showDialog<Map<String, dynamic>?>(
        context: context, builder: (_) => TextAnnotationDialog(existing: a));
    if (r == null) return;
    setState(() {
      final idx = _doc.annotations.indexWhere((x) => x.id == a.id);
      if (idx == -1) return;
      _doc.annotations[idx] = _doc.annotations[idx].copyWith(
        text: r['text'] as String,
        fontFamilyName: r['fontFamily'] as PdfFontFamilyName,
        fontSize: r['fontSize'] as double,
        isBold: r['bold'] as bool, isItalic: r['italic'] as bool,
        isUnderline: r['underline'] as bool, color: r['color'] as int,
      );
      _doc.isModified = true;
      if (_selection.selectedAnnotation?.id == a.id)
        _selection = SelectionState(selectedAnnotation: _doc.annotations[idx]);
    });
  }

  // ── Move annotation to another layer ──────────────────────────────────────

  void _moveAnnotationToLayer(PdfAnnotation a, String targetLayerId) {
    setState(() {
      final idx = _doc.annotations.indexWhere((x) => x.id == a.id);
      if (idx == -1) return;
      _doc.annotations[idx] = _doc.annotations[idx].copyWith(layerId: targetLayerId);
      _doc.isModified = true;
    });
    _showSnack('Annotation déplacée vers "${_doc.layerById(targetLayerId)?.name}"');
  }

  // ── Selection ──────────────────────────────────────────────────────────────

  void _onAnnotationSelected(PdfAnnotation a) {
    final layer = _doc.layerById(a.layerId);
    if (layer?.isLocked == true) {
      _showSnack('Calque "${layer?.name}" verrouillé.'); return;
    }
    setState(() => _selection = SelectionState(selectedAnnotation: a));
  }

  void _onClearSelection() => setState(() => _selection = SelectionState.empty);

  void _onAreaSelected(SelectionState sel) {
    setState(() => _selection = sel);
    if (_pdfBytes != null && sel.hasAreaSelected) {
      final text = PdfTextExtractorService.extractRegionText(
        _pdfBytes!, _currentPage,
        x: sel.selX!, y: sel.selY!, width: sel.selW!, height: sel.selH!,
      );
      if (text.isNotEmpty) {
        setState(() => _selection = sel.copyWith(selectedText: text));
        PdfClipboardService.instance.copyText(text);
        _showSnack('Texte copié : "$text"');
      }
    }
  }

  // ── Clipboard ops ──────────────────────────────────────────────────────────

  void _copyAnnotation(PdfAnnotation a) {
    PdfClipboardService.instance.copyAnnotation(a);
    setState(() {}); _showSnack('Copié');
  }

  void _deleteAnnotation(PdfAnnotation a) {
    final layer = _doc.layerById(a.layerId);
    if (layer?.isLocked == true) { _showSnack('Calque verrouillé.'); return; }
    setState(() {
      _doc.annotations.removeWhere((x) => x.id == a.id);
      _doc.isModified = true;
      if (_selection.selectedAnnotation?.id == a.id) _selection = SelectionState.empty;
    });
  }

  void _deleteAnnotationById(String id) {
    try { _deleteAnnotation(_doc.annotations.firstWhere((x) => x.id == id)); }
    catch (_) {}
  }

  void _duplicateAnnotation(PdfAnnotation a) {
    final copy = PdfAnnotation(
      id: PdfService.generateId(), type: a.type,
      x: (a.x + 0.03).clamp(0.0, 0.92), y: (a.y + 0.03).clamp(0.0, 0.92),
      width: a.width, height: a.height,
      pageNumber: _currentPage, layerId: a.layerId,
      text: a.text, fontFamilyName: a.fontFamilyName, fontSize: a.fontSize,
      isBold: a.isBold, isItalic: a.isItalic, isUnderline: a.isUnderline,
      color: a.color, strokeColor: a.strokeColor, strokeWidth: a.strokeWidth,
      isFilled: a.isFilled, opacity: a.opacity,
      stampType: a.stampType, stampLabel: a.stampLabel,
      imageData: a.imageData != null ? Uint8List.fromList(a.imageData!) : null,
      rotation: a.rotation,
    );
    setState(() {
      _doc.annotations.add(copy); _doc.isModified = true;
      _selection = SelectionState(selectedAnnotation: copy);
    });
    _showSnack('Dupliqué');
  }

  void _pasteAt(Offset relPos) async {
    if (!_canEdit) return;
    final clip = PdfClipboardService.instance;
    if (clip.hasContent) {
      final c = clip.content!;
      if (c.type == ClipboardContentType.annotation && c.annotation != null) {
        final a = c.annotation!;
        final newA = PdfAnnotation(
          id: PdfService.generateId(), type: a.type,
          x: relPos.dx.clamp(0.0, 0.92), y: relPos.dy.clamp(0.0, 0.92),
          width: a.width, height: a.height,
          pageNumber: _currentPage, layerId: _doc.activeLayerId,
          text: a.text, fontFamilyName: a.fontFamilyName, fontSize: a.fontSize,
          isBold: a.isBold, isItalic: a.isItalic, isUnderline: a.isUnderline,
          color: a.color, strokeColor: a.strokeColor, strokeWidth: a.strokeWidth,
          isFilled: a.isFilled, opacity: a.opacity,
          stampType: a.stampType, stampLabel: a.stampLabel,
          imageData: a.imageData != null ? Uint8List.fromList(a.imageData!) : null,
          rotation: a.rotation,
        );
        _add(newA);
        setState(() => _selection = SelectionState(selectedAnnotation: newA));
        _showSnack('Collé sur le calque "${_doc.activeLayer.name}"');
        return;
      }
      if (c.type == ClipboardContentType.text && c.text != null) {
        _add(PdfAnnotation(
          id: PdfService.generateId(), type: AnnotationType.text,
          x: relPos.dx.clamp(0.0, 0.85), y: relPos.dy.clamp(0.0, 0.92),
          width: 0.3, height: 0.05,
          pageNumber: _currentPage, layerId: _doc.activeLayerId,
          text: c.text, fontSize: 14, color: 0xFF000000,
        ));
        _showSnack('Texte collé'); return;
      }
    }
    final text = await PdfClipboardService.instance.getSystemText();
    if (text != null && text.isNotEmpty) {
      _add(PdfAnnotation(
        id: PdfService.generateId(), type: AnnotationType.text,
        x: relPos.dx.clamp(0.0, 0.85), y: relPos.dy.clamp(0.0, 0.92),
        width: 0.35, height: 0.05,
        pageNumber: _currentPage, layerId: _doc.activeLayerId,
        text: text, fontSize: 14, color: 0xFF000000,
      ));
      _showSnack('Texte système collé');
    }
  }

  void _onMoveAnnotation(String id, double dx, double dy) {
    setState(() {
      final i = _doc.annotations.indexWhere((a) => a.id == id); if (i == -1) return;
      final a = _doc.annotations[i];
      if (_doc.layerById(a.layerId)?.isLocked == true) return;
      _doc.annotations[i] = a.copyWith(
        x: (a.x + dx).clamp(0.0, 0.95), y: (a.y + dy).clamp(0.0, 0.95));
      _doc.isModified = true;
      if (_selection.selectedAnnotation?.id == id)
        _selection = SelectionState(selectedAnnotation: _doc.annotations[i]);
    });
  }

  void _onResizeAnnotation(String id, double dw, double dh) {
    setState(() {
      final i = _doc.annotations.indexWhere((a) => a.id == id); if (i == -1) return;
      final a = _doc.annotations[i];
      if (_doc.layerById(a.layerId)?.isLocked == true) return;
      _doc.annotations[i] = a.copyWith(
        width: (a.width + dw).clamp(0.02, 0.99),
        height: (a.height + dh).clamp(0.01, 0.99));
      _doc.isModified = true;
      if (_selection.selectedAnnotation?.id == id)
        _selection = SelectionState(selectedAnnotation: _doc.annotations[i]);
    });
  }

  void _onRotateAnnotation(String id, double newRotation) {
    setState(() {
      final i = _doc.annotations.indexWhere((a) => a.id == id); if (i == -1) return;
      final a = _doc.annotations[i];
      if (_doc.layerById(a.layerId)?.isLocked == true) return;
      // Normalize into [0, 2π) so the angle doesn't grow unbounded across
      // many small drag deltas.
      const twoPi = 6.283185307179586;
      var angle = newRotation % twoPi;
      if (angle < 0) angle += twoPi;
      _doc.annotations[i] = a.copyWith(rotation: angle);
      _doc.isModified = true;
      if (_selection.selectedAnnotation?.id == id)
        _selection = SelectionState(selectedAnnotation: _doc.annotations[i]);
    });
  }

  // ── Keyboard shortcuts ─────────────────────────────────────────────────────

  KeyEventResult _onKey(FocusNode n, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final ctrl  = HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed;
    final shift = HardwareKeyboard.instance.isShiftPressed;

    // Ctrl+L — toggle the layer panel
    if (ctrl && !shift && e.logicalKey == LogicalKeyboardKey.keyL) {
      setState(() => _showLayerPanel = !_showLayerPanel);
      return KeyEventResult.handled;
    }
    // Ctrl+Shift+H — toggle the active layer's visibility
    if (ctrl && shift && e.logicalKey == LogicalKeyboardKey.keyH) {
      final layer = _doc.activeLayer;
      setState(() => _doc.updateLayer(layer.id,
          layer.copyWith(isVisible: !layer.isVisible)));
      _showSnack(layer.isVisible
          ? 'Calque "${layer.name}" affiché'
          : 'Calque "${layer.name}" masqué');
      return KeyEventResult.handled;
    }

    if (ctrl && e.logicalKey == LogicalKeyboardKey.keyC && _selection.hasAnnotationSelected) {
      _copyAnnotation(_selection.selectedAnnotation!); return KeyEventResult.handled;
    }
    if (ctrl && e.logicalKey == LogicalKeyboardKey.keyX && _selection.hasAnnotationSelected) {
      _copyAnnotation(_selection.selectedAnnotation!);
      _deleteAnnotation(_selection.selectedAnnotation!); return KeyEventResult.handled;
    }
    if (ctrl && e.logicalKey == LogicalKeyboardKey.keyV) {
      _pasteAt(const Offset(0.3, 0.35)); return KeyEventResult.handled;
    }
    if (ctrl && e.logicalKey == LogicalKeyboardKey.keyD && _selection.hasAnnotationSelected) {
      _duplicateAnnotation(_selection.selectedAnnotation!); return KeyEventResult.handled;
    }
    if ((e.logicalKey == LogicalKeyboardKey.delete ||
         e.logicalKey == LogicalKeyboardKey.backspace) &&
        _selection.hasAnnotationSelected) {
      _deleteAnnotation(_selection.selectedAnnotation!); return KeyEventResult.handled;
    }
    if (e.logicalKey == LogicalKeyboardKey.enter &&
        _selection.hasAnnotationSelected &&
        _selection.selectedAnnotation!.type == AnnotationType.text) {
      _editAnnotation(_selection.selectedAnnotation!); return KeyEventResult.handled;
    }
    if (e.logicalKey == LogicalKeyboardKey.escape) {
      setState(() { _selection = SelectionState.empty; _activeTool = EditorTool.none; });
      return KeyEventResult.handled;
    }
    if (_selection.hasAnnotationSelected) {
      const step = 0.005;
      double dx = 0, dy = 0;
      if (e.logicalKey == LogicalKeyboardKey.arrowLeft)  dx = -step;
      if (e.logicalKey == LogicalKeyboardKey.arrowRight) dx =  step;
      if (e.logicalKey == LogicalKeyboardKey.arrowUp)    dy = -step;
      if (e.logicalKey == LogicalKeyboardKey.arrowDown)  dy =  step;
      if (dx != 0 || dy != 0) {
        _onMoveAnnotation(_selection.selectedAnnotation!.id, dx, dy);
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  // ── Page manager ───────────────────────────────────────────────────────────

  Future<void> _openPageManager() async {
    if (_pdfBytes == null) return;
    final newBytes = await Navigator.push<Uint8List>(context,
      MaterialPageRoute(builder: (_) => PageManagerScreen(
        pdfBytes: _pdfBytes!, fileName: _doc.fileName)));
    if (newBytes == null) return;
    setState(() {
      _pdfBytes = newBytes; _doc.isModified = true;
      _currentPage = 1; _totalPages = 1; _selection = SelectionState.empty;
    });
    _showSnack('Pages mises à jour. Pensez à sauvegarder.');
  }

  // ── Save ───────────────────────────────────────────────────────────────────

  Future<void> _savePdf() async {
    if (_pdfBytes == null) return;
    setState(() => _saving = true);
    try {
      // Build the annotated PDF bytes once — reused regardless of platform.
      final bytes = await PdfService.buildAnnotatedPdfBytes(_doc, _pdfBytes!);

      // "Enregistrer sous…" — always ask for folder and file name, defaulting
      // to the ORIGINAL PDF's folder and exact file name (so a plain "Save"
      // feels like a true overwrite by default, while still letting the user
      // pick a different location/name if they want).
      final defaultName = _doc.fileName.toLowerCase().endsWith('.pdf')
          ? _doc.fileName
          : '${_doc.fileName}.pdf';
      final defaultDir = () {
        try { return p.dirname(_doc.filePath); } catch (_) { return null; }
      }();

      String? savedPath;

      if (Platform.isAndroid || Platform.isIOS) {
        // Mobile: file_picker writes via the Storage Access Framework when
        // given `bytes:` directly — no explicit output path needed/possible.
        savedPath = await FilePicker.platform.saveFile(
          dialogTitle: 'Enregistrer sous…',
          fileName: defaultName,
          bytes: bytes,
          type: FileType.custom,
          allowedExtensions: ['pdf'],
        );
      } else {
        // Desktop: file_picker returns a chosen path; we write the bytes
        // ourselves. initialDirectory defaults to the original PDF's folder.
        final outPath = await FilePicker.platform.saveFile(
          dialogTitle: 'Enregistrer sous…',
          fileName: defaultName,
          initialDirectory: defaultDir,
          type: FileType.custom,
          allowedExtensions: ['pdf'],
        );
        if (outPath != null) {
          await File(outPath).writeAsBytes(bytes);
          savedPath = outPath;
        }
      }

      if (savedPath == null) {
        // User cancelled the save dialog.
        setState(() => _saving = false);
        return;
      }

      setState(() { _doc.isModified = false; _saving = false; });
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('PDF enregistré : $savedPath'),
        behavior: SnackBarBehavior.floating,
        action: SnackBarAction(label: 'OK', onPressed: () {}),
      ));
    } catch (e) {
      setState(() => _saving = false);
      _showError('Erreur : $e');
    }
  }

  void _showError(String msg) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(msg),
    backgroundColor: Theme.of(context).colorScheme.error,
    behavior: SnackBarBehavior.floating,
  ));

  void _showSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg), behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 2),
    ));
  }

  // ── Exit confirmation ────────────────────────────────────────────────────────

  Future<_ExitAction?> _confirmDiscardChanges() {
    return showDialog<_ExitAction>(
      context: context,
      builder: (_) => AlertDialog(
        icon: const Icon(Icons.save_outlined, size: 32),
        title: const Text('Modifications non enregistrées'),
        content: const Text(
          'Voulez-vous enregistrer les modifications de ce document avant de quitter ?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, _ExitAction.cancel),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, _ExitAction.discard),
            child: Text('Ne pas enregistrer',
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, _ExitAction.save),
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
  }

  /// Used by [AppExitService] when the OS requests the whole app be closed
  /// (Windows window ✕, Alt+F4…), not just this screen. Reuses the same
  /// save/discard/cancel dialog as the in-editor back-navigation guard.
  Future<bool> _confirmExitApp() async {
    final action = await _confirmDiscardChanges();
    if (action == _ExitAction.discard) return true;
    if (action == _ExitAction.save) {
      await _savePdf();
      return !_doc.isModified; // only proceed if the save actually succeeded
    }
    return false; // cancel → keep the app open
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    // Keep the app-level exit guard (window ✕, Alt+F4…) in sync with this
    // document's unsaved state on every rebuild.
    AppExitService.instance.registerUnsavedState(
        _doc.isModified, _confirmExitApp);

    final cs = Theme.of(context).colorScheme;
    final pageAnnotations = _doc.annotationsForPage(_currentPage);

    return PopScope(
      canPop: !_doc.isModified,
      onPopInvoked: (didPop) async {
        if (didPop) return;
        final action = await _confirmDiscardChanges();
        if (!mounted) return;
        if (action == _ExitAction.discard) {
          Navigator.of(context).pop();
        } else if (action == _ExitAction.save) {
          await _savePdf();
          if (mounted && !_doc.isModified) {
            Navigator.of(context).pop();
          }
        }
        // action == cancel, or dialog dismissed (null) → stay on screen.
      },
      child: KeyboardListener(
      focusNode: _focusNode,
      onKeyEvent: (e) => _onKey(_focusNode, e),
      child: Scaffold(
        appBar: AppBar(
          title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_doc.fileName,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                overflow: TextOverflow.ellipsis),
            Text('Page $_currentPage / $_totalPages',
                style: TextStyle(fontSize: 12,
                    color: cs.onSurface.withOpacity(0.6))),
          ]),
          actions: [
            // Selected text chip
            if (_selection.selectedText != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Chip(
                  avatar: const Icon(Icons.text_fields_rounded, size: 14),
                  label: Text(
                    '"${_selection.selectedText!.substring(0, _selection.selectedText!.length.clamp(0, 18))}…"',
                    style: const TextStyle(fontSize: 11)),
                  deleteIcon: const Icon(Icons.copy_rounded, size: 14),
                  onDeleted: () {
                    PdfClipboardService.instance.copyText(_selection.selectedText!);
                    _showSnack('Copié');
                  },
                ),
              ),
            // Edit button for text annotations
            if (_selection.hasAnnotationSelected &&
                _selection.selectedAnnotation!.type == AnnotationType.text)
              IconButton(
                icon: const Icon(Icons.edit_rounded),
                tooltip: 'Modifier le texte (Entrée)',
                onPressed: () => _editAnnotation(_selection.selectedAnnotation!),
              ),
            // Move to layer button
            if (_selection.hasAnnotationSelected && _doc.layers.length > 1)
              IconButton(
                icon: const Icon(Icons.move_up_rounded),
                tooltip: 'Déplacer vers un calque',
                onPressed: () => _showMoveToLayerDialog(_selection.selectedAnnotation!),
              ),
            // Layer panel toggle
            IconButton(
              icon: Icon(
                Icons.layers_rounded,
                color: _showLayerPanel ? cs.primary : null,
              ),
              tooltip: _showLayerPanel ? 'Fermer les calques' : 'Calques',
              onPressed: () => setState(() => _showLayerPanel = !_showLayerPanel),
            ),
            // Save
            if (_doc.isModified)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: _saving
                    ? const SizedBox(width: 20, height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : FilledButton.icon(
                        onPressed: _savePdf,
                        icon: const Icon(Icons.save_rounded, size: 18),
                        label: const Text('Sauvegarder'),
                        style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 8)),
                      ),
              ),
            IconButton(
              icon: const Icon(Icons.file_download_rounded),
              tooltip: 'Exporter',
              onPressed: () => Navigator.push(context, MaterialPageRoute(
                builder: (_) => ConversionScreen(
                    sourcePdfPath: _doc.filePath,
                    sourcePdfName: _doc.fileName))),
            ),
            IconButton(
              icon: const Icon(Icons.zoom_in_rounded), tooltip: 'Zoom +',
              onPressed: () {
                setState(() => _zoom = (_zoom + 0.25).clamp(0.5, 5.0));
              },
            ),
            IconButton(
              icon: const Icon(Icons.zoom_out_rounded), tooltip: 'Zoom -',
              onPressed: () {
                setState(() => _zoom = (_zoom - 0.25).clamp(0.5, 5.0));
              },
            ),
            const SizedBox(width: 4),
          ],
        ),

        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _pdfBytes == null
                ? const Center(child: Text('Impossible de charger le PDF'))
                : Row(children: [

                    // ── PDF + overlays ──────────────────────────────────────
                    Expanded(
                      child: LayoutBuilder(builder: (context, constraints) {
                        return Stack(children: [
                          // PDF viewer
                          PdfPageView(
                            key: _viewerKey,
                            pdfBytes: _pdfBytes!,
                            initialPage: _currentPage,
                            zoom: _zoom,
                            onPageChanged: (p) =>
                                setState(() => _currentPage = p),
                            onDocumentLoaded: (t) =>
                                setState(() => _totalPages = t),
                          ),

                          // Edit overlay
                          if (_activeTool != EditorTool.none &&
                              _activeTool != EditorTool.select)
                            AnnotationLayer(
                              annotations: pageAnnotations,
                              activeTool: _activeTool,
                              onTap: _onLayerTap,
                              onDeleteAnnotation: _deleteAnnotationById,
                              onMoveAnnotation: _onMoveAnnotation,
                            ),

                          // Read-only overlay
                          if (_activeTool == EditorTool.none &&
                              pageAnnotations.isNotEmpty)
                            AnnotationLayer(
                              annotations: pageAnnotations,
                              activeTool: EditorTool.none,
                              onTap: (_) {},
                              onDeleteAnnotation: _deleteAnnotationById,
                              onMoveAnnotation: (_, __, ___) {},
                            ),

                          // Selection overlay
                          if (_activeTool == EditorTool.select)
                            SelectionLayer(
                              annotations: pageAnnotations,
                              selection: _selection,
                              containerWidth: constraints.maxWidth,
                              containerHeight: constraints.maxHeight,
                              onAnnotationSelected: _onAnnotationSelected,
                              onClearSelection: _onClearSelection,
                              onAreaSelected: _onAreaSelected,
                              onCopyAnnotation: _copyAnnotation,
                              onDeleteAnnotation: _deleteAnnotation,
                              onDuplicateAnnotation: _duplicateAnnotation,
                              onPasteAt: _pasteAt,
                              onMoveAnnotation: _onMoveAnnotation,
                              onResizeAnnotation: _onResizeAnnotation,
                              onRotateAnnotation: _onRotateAnnotation,
                            ),

                          // Shortcut hints
                          if (_activeTool == EditorTool.select)
                            Positioned(
                              top: 10, left: 0, right: 0,
                              child: Center(child: _HintBar(
                                hasSel: _selection.hasAnnotationSelected,
                                isText: _selection.hasAnnotationSelected &&
                                    _selection.selectedAnnotation!.type ==
                                        AnnotationType.text)),
                            ),

                          // Layer indicator (bottom-left)
                          Positioned(
                            bottom: 16, left: 16,
                            child: LayerIndicator(
                              doc: _doc,
                              onOpenPanel: () => setState(
                                  () => _showLayerPanel = !_showLayerPanel),
                              onToggleLayerVisibility: (layerId) {
                                final layer = _doc.layerById(layerId);
                                if (layer == null) return;
                                setState(() => _doc.updateLayer(layerId,
                                    layer.copyWith(isVisible: !layer.isVisible)));
                              },
                            ),
                          ),

                          // Layer color stripe on active annotation
                          if (_selection.hasAnnotationSelected)
                            _buildLayerBadge(cs),
                        ]);
                      }),
                    ),

                    // ── Tool sidebar ─────────────────────────────────────────
                    EditorToolbar(
                      activeTool: _activeTool,
                      onToolSelected: _selectTool,
                      onOpenPageManager: _openPageManager,
                    ),

                    // ── Layer panel ───────────────────────────────────────────
                    if (_showLayerPanel)
                      LayerPanel(
                        doc: _doc,
                        onActiveLayerChanged: (id) => setState(() {}),
                        onLayersChanged: () => setState(() {}),
                      ),
                  ]),
      ),
      ),
    );
  }

  // ── Layer badge on selected annotation ─────────────────────────────────────

  Widget _buildLayerBadge(ColorScheme cs) {
    final a = _selection.selectedAnnotation!;
    final layer = _doc.layerById(a.layerId);
    if (layer == null) return const SizedBox();
    return Positioned(
      top: 16, left: 16,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: Color(layer.color).withOpacity(0.15),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Color(layer.color).withOpacity(0.5)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 8, height: 8,
            decoration: BoxDecoration(
                color: Color(layer.color), shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Text(layer.name,
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600,
                  color: Color(layer.color))),
          if (layer.isLocked) ...[
            const SizedBox(width: 4),
            Icon(Icons.lock_rounded, size: 10, color: Colors.orange),
          ],
        ]),
      ),
    );
  }

  // ── Move to layer dialog ────────────────────────────────────────────────────

  void _showMoveToLayerDialog(PdfAnnotation annotation) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 36, height: 4,
              decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2))),
          const SizedBox(height: 14),
          const Text('Déplacer vers le calque',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          const SizedBox(height: 12),
          ..._doc.orderedLayers.map((layer) {
            final isCurrent = layer.id == annotation.layerId;
            return ListTile(
              leading: Container(
                width: 28, height: 28,
                decoration: BoxDecoration(
                    color: Color(layer.color).withOpacity(0.2),
                    shape: BoxShape.circle),
                child: Center(child: Container(
                  width: 12, height: 12,
                  decoration: BoxDecoration(
                      color: Color(layer.color), shape: BoxShape.circle),
                )),
              ),
              title: Text(layer.name,
                  style: TextStyle(fontWeight: isCurrent
                      ? FontWeight.w700 : FontWeight.normal)),
              subtitle: Text('${_doc.annotationsOnLayer(layer.id).length} annotation(s)',
                  style: const TextStyle(fontSize: 11)),
              trailing: isCurrent
                  ? Icon(Icons.check_rounded,
                      color: Color(layer.color))
                  : null,
              onTap: isCurrent ? null : () {
                Navigator.pop(context);
                _moveAnnotationToLayer(annotation, layer.id);
              },
            );
          }),
        ]),
      ),
    );
  }
}

// ── Exit confirmation action ──────────────────────────────────────────────────

enum _ExitAction { save, discard, cancel }

// ── Hint bar ──────────────────────────────────────────────────────────────────

class _HintBar extends StatelessWidget {
  final bool hasSel, isText;
  const _HintBar({required this.hasSel, required this.isText});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final hints = hasSel
        ? (isText
            ? 'Ctrl+C  Ctrl+X  Ctrl+D  Entrée:modifier  ↑↓←→  Suppr  ·  Ctrl+L:calques'
            : 'Ctrl+C  Ctrl+X  Ctrl+D  ↑↓←→  Suppr  ·  Ctrl+L:calques')
        : 'Cliquez pour sélectionner · Glissez pour zone · Ctrl+V coller · Ctrl+L:calques';
    return Material(
      color: cs.inverseSurface.withOpacity(0.88),
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
        child: Text(hints,
            style: TextStyle(color: cs.onInverseSurface, fontSize: 11)),
      ),
    );
  }
}
