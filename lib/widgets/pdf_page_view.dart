import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:pdfx/pdfx.dart';

/// PDF viewer widget using `pdfx` — supports Android, Windows, iOS, macOS, Web.
/// No url_launcher dependency → no C2664 ShellExecuteW build error on VS2022.
///
/// Wraps pdfx's [PdfView] (works on all platforms including Windows) and
/// exposes a simple API compatible with the rest of PulsePDF.
///
/// Note: [PdfViewPinch] (pinch-to-zoom texture) is NOT supported on Windows —
/// use [PdfView] instead, which renders pages as images and works everywhere.
class PdfPageView extends StatefulWidget {
  final Uint8List pdfBytes;
  final int initialPage;
  final void Function(int page)? onPageChanged;
  final void Function(int total)? onDocumentLoaded;
  final double zoom;

  const PdfPageView({
    super.key,
    required this.pdfBytes,
    this.initialPage = 1,
    this.onPageChanged,
    this.onDocumentLoaded,
    this.zoom = 1.0,
  });

  @override
  State<PdfPageView> createState() => PdfPageViewState();
}

class PdfPageViewState extends State<PdfPageView> {
  late PdfController _controller;

  @override
  void initState() {
    super.initState();
    _controller = PdfController(
      document: PdfDocument.openData(widget.pdfBytes),
      initialPage: widget.initialPage,
    );
  }

  @override
  void didUpdateWidget(PdfPageView old) {
    super.didUpdateWidget(old);
    // If bytes changed (page manager restructured the doc) reload
    if (old.pdfBytes != widget.pdfBytes) {
      _controller.loadDocument(PdfDocument.openData(widget.pdfBytes));
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void goToPage(int page) {
    _controller.animateToPage(
      page,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    return PdfView(
      controller: _controller,
      onDocumentLoaded: (doc) => widget.onDocumentLoaded?.call(doc.pagesCount),
      onPageChanged: (page) => widget.onPageChanged?.call(page),
      scrollDirection: Axis.vertical,
      builders: PdfViewBuilders<DefaultBuilderOptions>(
        options: const DefaultBuilderOptions(),
        documentLoaderBuilder: (_) =>
            const Center(child: CircularProgressIndicator()),
        pageLoaderBuilder: (_) =>
            const Center(child: CircularProgressIndicator(strokeWidth: 2)),
        errorBuilder: (_, error) =>
            Center(child: Text('Erreur : $error',
                style: const TextStyle(color: Colors.red))),
      ),
    );
  }
}
