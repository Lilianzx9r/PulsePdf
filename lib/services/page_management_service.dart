import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Offset;

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

/// Represents a single page entry in the page manager.
class PageEntry {
  final int originalIndex; // 0-based index in its source document
  final String sourceLabel; // display label for source
  Uint8List? thumbnail; // rendered thumbnail (PNG bytes), nullable until loaded
  bool isDeleted;

  PageEntry({
    required this.originalIndex,
    required this.sourceLabel,
    this.thumbnail,
    this.isDeleted = false,
  });

  PageEntry copyWith({bool? isDeleted, Uint8List? thumbnail}) => PageEntry(
        originalIndex: originalIndex,
        sourceLabel: sourceLabel,
        thumbnail: thumbnail ?? this.thumbnail,
        isDeleted: isDeleted ?? this.isDeleted,
      );
}

/// Holds the full state for page-level operations on a PDF.
class PageManagerState {
  /// The bytes of the document currently being managed.
  final Uint8List sourceBytes;

  /// Ordered list of pages as they will appear in the final output.
  /// Pages can be reordered, deleted, or inserted from [extraSources].
  final List<PageEntry> pages;

  /// Extra PDFs imported by the user: path → bytes.
  final Map<String, Uint8List> extraSources;

  /// page index (in [pages]) → source bytes key (file path or "main")
  final Map<int, String> pageSourceMap;

  const PageManagerState({
    required this.sourceBytes,
    required this.pages,
    required this.extraSources,
    required this.pageSourceMap,
  });
}

class PageManagementService {
  // ── Build initial state from a PDF ─────────────────────────────────────────

  static PageManagerState buildFromBytes(Uint8List bytes, String fileName) {
    final doc = PdfDocument(inputBytes: bytes);
    final count = doc.pages.count;
    doc.dispose();

    final pages = List.generate(
      count,
      (i) => PageEntry(
        originalIndex: i,
        sourceLabel: 'main',
      ),
    );

    final pageSourceMap = {for (var i = 0; i < count; i++) i: 'main'};

    return PageManagerState(
      sourceBytes: bytes,
      pages: pages,
      extraSources: {},
      pageSourceMap: pageSourceMap,
    );
  }

  // ── Apply page operations and produce new PDF bytes ─────────────────────────

  static Future<Uint8List> applyPageChanges(PageManagerState state) async {
    final outputDoc = PdfDocument();

    // Cache of open source documents: sourceLabel → PdfDocument
    final docCache = <String, PdfDocument>{};
    docCache['main'] = PdfDocument(inputBytes: state.sourceBytes);
    for (final entry in state.extraSources.entries) {
      docCache[entry.key] = PdfDocument(inputBytes: entry.value);
    }

    for (final page in state.pages) {
      if (page.isDeleted) continue;

      final srcLabel = page.sourceLabel;
      final srcDoc = docCache[srcLabel];
      if (srcDoc == null) continue;

      if (page.originalIndex >= srcDoc.pages.count) continue;

      // Import the page into the output document
      outputDoc.pages.add().graphics.drawPdfTemplate(
            srcDoc.pages[page.originalIndex].createTemplate(),
            Offset.zero,
          );
    }

    final bytes = Uint8List.fromList(await outputDoc.save());
    outputDoc.dispose();
    for (final d in docCache.values) {
      d.dispose();
    }
    return bytes;
  }

  // ── Save the result ─────────────────────────────────────────────────────────

  static Future<String> saveToDocuments(
      Uint8List bytes, String baseName) async {
    final dir = await getApplicationDocumentsDirectory();
    final path = p.join(dir.path, '${baseName}_reorganisé.pdf');
    await File(path).writeAsBytes(bytes);
    return path;
  }

  // ── Page count from arbitrary bytes ────────────────────────────────────────

  static int pageCount(Uint8List bytes) {
    final doc = PdfDocument(inputBytes: bytes);
    final count = doc.pages.count;
    doc.dispose();
    return count;
  }

  // ── Build PageEntry list for an external PDF ────────────────────────────────

  static List<PageEntry> pagesFromExternalBytes(
      Uint8List bytes, String sourceLabel) {
    final count = pageCount(bytes);
    return List.generate(
      count,
      (i) => PageEntry(originalIndex: i, sourceLabel: sourceLabel),
    );
  }
}
