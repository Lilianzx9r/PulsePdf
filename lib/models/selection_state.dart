import '../models/pdf_document_model.dart';

/// Tracks the current selection state in the PDF editor.
class SelectionState {
  /// The currently selected annotation (null = nothing selected).
  final PdfAnnotation? selectedAnnotation;

  /// Whether we are in text-selection mode (rubber-band drag).
  final bool isTextSelecting;

  /// Normalized rect of the rubber-band selection (values 0–1).
  final double? selX, selY, selW, selH;

  /// Selected text extracted from the rubber-band region.
  final String? selectedText;

  const SelectionState({
    this.selectedAnnotation,
    this.isTextSelecting = false,
    this.selX,
    this.selY,
    this.selW,
    this.selH,
    this.selectedText,
  });

  bool get hasAnnotationSelected => selectedAnnotation != null;
  bool get hasAreaSelected =>
      selX != null && selY != null && selW != null && selH != null;
  bool get isEmpty =>
      selectedAnnotation == null && !isTextSelecting && selectedText == null;

  SelectionState copyWith({
    PdfAnnotation? selectedAnnotation,
    bool clearAnnotation = false,
    bool? isTextSelecting,
    double? selX,
    double? selY,
    double? selW,
    double? selH,
    String? selectedText,
    bool clearArea = false,
  }) {
    return SelectionState(
      selectedAnnotation:
          clearAnnotation ? null : selectedAnnotation ?? this.selectedAnnotation,
      isTextSelecting: isTextSelecting ?? this.isTextSelecting,
      selX: clearArea ? null : selX ?? this.selX,
      selY: clearArea ? null : selY ?? this.selY,
      selW: clearArea ? null : selW ?? this.selW,
      selH: clearArea ? null : selH ?? this.selH,
      selectedText: clearArea ? null : selectedText ?? this.selectedText,
    );
  }

  static const empty = SelectionState();
}
