import 'dart:typed_data';

enum AnnotationType {
  text, highlight, stamp, signature, freehand, rectangle, pageBreak,
}

enum StampType {
  approved, rejected, confidential, draft, urgent, forReview, custom,
}

enum PdfFontFamilyName {
  helvetica, times, courier, arial, georgia,
}

// ─────────────────────────────────────────────────────────────────────────────
// Layer model
// ─────────────────────────────────────────────────────────────────────────────

class PdfLayer {
  final String id;
  String name;
  bool isVisible;
  bool isLocked;     // locked = annotations on this layer can't be moved/edited
  bool isPrintable;  // controls whether layer appears when saving to PDF
  int color;         // accent color for the layer badge (ARGB)
  int order;         // display order: higher = on top

  PdfLayer({
    required this.id,
    required this.name,
    this.isVisible  = true,
    this.isLocked   = false,
    this.isPrintable = true,
    this.color      = 0xFF6750A4,
    required this.order,
  });

  PdfLayer copyWith({
    String? name,
    bool? isVisible,
    bool? isLocked,
    bool? isPrintable,
    int? color,
    int? order,
  }) => PdfLayer(
    id: id,
    name: name ?? this.name,
    isVisible: isVisible ?? this.isVisible,
    isLocked: isLocked ?? this.isLocked,
    isPrintable: isPrintable ?? this.isPrintable,
    color: color ?? this.color,
    order: order ?? this.order,
  );

  /// Built-in default layer id
  static const String defaultId = 'layer_default';
}

// ─────────────────────────────────────────────────────────────────────────────
// Annotation model
// ─────────────────────────────────────────────────────────────────────────────

class PdfAnnotation {
  final String id;
  final AnnotationType type;
  double x, y, width, height;
  int pageNumber;

  // Layer membership
  String layerId;

  // Text
  String? text;
  PdfFontFamilyName fontFamilyName;
  double fontSize;
  bool isBold, isItalic, isUnderline;

  // Colors
  int color;        // fill / text color
  int strokeColor;
  double strokeWidth;
  bool isFilled;
  double opacity;

  // Stamp
  StampType? stampType;
  String? stampLabel;

  // Image
  Uint8List? imageData;

  // Z-order within its layer
  int zIndex;

  /// Rotation angle in radians, applied around the annotation's own center.
  /// 0 = no rotation. Positive values rotate clockwise (matching Flutter's
  /// Transform.rotate convention).
  double rotation;

  DateTime createdAt;

  PdfAnnotation({
    required this.id,
    required this.type,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    required this.pageNumber,
    this.layerId = PdfLayer.defaultId,
    this.text,
    this.fontFamilyName = PdfFontFamilyName.helvetica,
    this.fontSize = 14.0,
    this.isBold = false,
    this.isItalic = false,
    this.isUnderline = false,
    this.color = 0xFF000000,
    this.strokeColor = 0xFF000000,
    this.strokeWidth = 2.0,
    this.isFilled = false,
    this.opacity = 1.0,
    this.stampType,
    this.stampLabel,
    this.imageData,
    this.zIndex = 0,
    this.rotation = 0.0,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  PdfAnnotation copyWith({
    double? x, double? y, double? width, double? height,
    String? layerId,
    String? text,
    PdfFontFamilyName? fontFamilyName,
    double? fontSize,
    bool? isBold, bool? isItalic, bool? isUnderline,
    int? color, int? strokeColor,
    double? strokeWidth,
    bool? isFilled,
    double? opacity,
    int? zIndex,
    double? rotation,
  }) => PdfAnnotation(
    id: id, type: type,
    x: x ?? this.x, y: y ?? this.y,
    width: width ?? this.width, height: height ?? this.height,
    pageNumber: pageNumber,
    layerId: layerId ?? this.layerId,
    text: text ?? this.text,
    fontFamilyName: fontFamilyName ?? this.fontFamilyName,
    fontSize: fontSize ?? this.fontSize,
    isBold: isBold ?? this.isBold,
    isItalic: isItalic ?? this.isItalic,
    isUnderline: isUnderline ?? this.isUnderline,
    color: color ?? this.color,
    strokeColor: strokeColor ?? this.strokeColor,
    strokeWidth: strokeWidth ?? this.strokeWidth,
    isFilled: isFilled ?? this.isFilled,
    opacity: opacity ?? this.opacity,
    stampType: stampType, stampLabel: stampLabel,
    imageData: imageData,
    zIndex: zIndex ?? this.zIndex,
    rotation: rotation ?? this.rotation,
    createdAt: createdAt,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// Document model
// ─────────────────────────────────────────────────────────────────────────────

class PdfDocumentModel {
  final String id;
  final String filePath;
  final String fileName;
  DateTime lastOpened;
  List<PdfAnnotation> annotations;
  List<PdfLayer> layers;
  String activeLayerId;
  bool isModified;

  PdfDocumentModel({
    required this.id,
    required this.filePath,
    required this.fileName,
    DateTime? lastOpened,
    List<PdfAnnotation>? annotations,
    List<PdfLayer>? layers,
    String? activeLayerId,
    this.isModified = false,
  })  : lastOpened = lastOpened ?? DateTime.now(),
        annotations = annotations ?? [],
        activeLayerId = activeLayerId ?? PdfLayer.defaultId,
        layers = layers ??
            [PdfLayer(id: PdfLayer.defaultId, name: 'Calque 1', order: 0,
                color: 0xFF6750A4)];

  // ── Layer queries ──────────────────────────────────────────────────────────

  PdfLayer? layerById(String id) {
    try { return layers.firstWhere((l) => l.id == id); }
    catch (_) { return null; }
  }

  PdfLayer get activeLayer =>
      layerById(activeLayerId) ?? layers.first;

  List<PdfLayer> get orderedLayers {
    final copy = List<PdfLayer>.from(layers);
    copy.sort((a, b) => b.order.compareTo(a.order)); // highest order = topmost
    return copy;
  }

  // ── Annotation queries ─────────────────────────────────────────────────────

  /// Returns visible annotations for a page, sorted by layer order then zIndex.
  List<PdfAnnotation> annotationsForPage(int page) {
    final visible = layers
        .where((l) => l.isVisible)
        .map((l) => l.id)
        .toSet();

    return annotations
        .where((a) => a.pageNumber == page && visible.contains(a.layerId))
        .toList()
      ..sort((a, b) {
        final la = layerById(a.layerId)?.order ?? 0;
        final lb = layerById(b.layerId)?.order ?? 0;
        if (la != lb) return la.compareTo(lb);
        return a.zIndex.compareTo(b.zIndex);
      });
  }

  /// All annotations on a specific layer.
  List<PdfAnnotation> annotationsOnLayer(String layerId) =>
      annotations.where((a) => a.layerId == layerId).toList();

  // ── Layer mutation helpers ─────────────────────────────────────────────────

  void addLayer(PdfLayer layer) {
    layers.add(layer);
    isModified = true;
  }

  void removeLayer(String layerId) {
    if (layerId == PdfLayer.defaultId && layers.length == 1) return;
    layers.removeWhere((l) => l.id == layerId);
    // Move orphaned annotations to default layer
    for (int i = 0; i < annotations.length; i++) {
      if (annotations[i].layerId == layerId) {
        annotations[i] = annotations[i].copyWith(layerId: PdfLayer.defaultId);
      }
    }
    if (activeLayerId == layerId) {
      activeLayerId = layers.isNotEmpty ? layers.first.id : PdfLayer.defaultId;
    }
    isModified = true;
  }

  void updateLayer(String layerId, PdfLayer updated) {
    final idx = layers.indexWhere((l) => l.id == layerId);
    if (idx != -1) { layers[idx] = updated; isModified = true; }
  }

  /// Reorders layers given raw indices from a [ReorderableListView] callback
  /// (operating on [orderedLayers], i.e. topmost-first).
  ///
  /// Per Flutter's contract, when [newIndex] > [oldIndex] it already accounts
  /// for the position *before* the moved item is removed, so it must be
  /// decremented by one to land in the correct final slot.
  void reorderLayers(int oldIndex, int newIndex) {
    final list = orderedLayers; // topmost first
    if (newIndex > oldIndex) newIndex -= 1;

    final moved = list.removeAt(oldIndex);
    list.insert(newIndex, moved);

    // Re-assign `order` so index 0 (topmost) gets the highest value.
    for (int i = 0; i < list.length; i++) {
      updateLayer(list[i].id, list[i].copyWith(order: list.length - 1 - i));
    }
  }
}
