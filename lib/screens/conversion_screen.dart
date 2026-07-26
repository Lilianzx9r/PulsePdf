import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:path/path.dart' as p;

import '../models/pdf_document_model.dart';
import '../services/conversion_service.dart';
import '../services/export_service.dart';
import 'viewer_screen.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Conversion & Export screen
// ─────────────────────────────────────────────────────────────────────────────

class ConversionScreen extends StatefulWidget {
  /// If provided, start in Export mode for this PDF.
  final String? sourcePdfPath;
  final String? sourcePdfName;

  const ConversionScreen({super.key, this.sourcePdfPath, this.sourcePdfName});

  @override
  State<ConversionScreen> createState() => _ConversionScreenState();
}

class _ConversionScreenState extends State<ConversionScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabs;

  @override
  void initState() {
    super.initState();
    // Default to Export tab if a PDF was passed
    _tabs = TabController(
        length: 2, vsync: this,
        initialIndex: widget.sourcePdfPath != null ? 1 : 0);
  }

  @override
  void dispose() { _tabs.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Convertir & Exporter',
            style: TextStyle(fontWeight: FontWeight.w700)),
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
            Tab(icon: Icon(Icons.transform_rounded),    text: '→ PDF'),
            Tab(icon: Icon(Icons.file_download_rounded), text: 'PDF →'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          _ToPdfTab(),
          _FromPdfTab(
            initialPath: widget.sourcePdfPath,
            initialName: widget.sourcePdfName,
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TAB 1 — Convert to PDF
// ─────────────────────────────────────────────────────────────────────────────

class _ToPdfTab extends StatefulWidget {
  @override
  State<_ToPdfTab> createState() => _ToPdfTabState();
}

class _ToPdfTabState extends State<_ToPdfTab> {
  final List<_SourceFile> _files = [];
  bool _processing = false;
  String? _lastOutput;

  // Options
  String _pageFormat  = 'A4';
  String _orientation = 'portrait';
  double _fontSize    = 10;
  double _margin      = 56;

  static const _formats      = ['A4', 'A3', 'Letter', 'Legal'];
  static const _orientations = ['portrait', 'landscape'];

  Future<void> _pickFiles() async {
    final result = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      type: FileType.custom,
      allowedExtensions: ConversionService.supportedExtensions,
    );
    if (result == null) return;
    setState(() {
      for (final f in result.files) {
        if (f.path != null && !_files.any((x) => x.path == f.path)) {
          _files.add(_SourceFile(
            path: f.path!,
            name: p.basename(f.path!),
            type: ConversionService.detectType(f.path!) ??
                ConversionSourceType.txt,
          ));
        }
      }
    });
  }

  Future<void> _convert() async {
    if (_files.isEmpty) return;
    setState(() { _processing = true; _lastOutput = null; });

    final opts = ConversionOptions(
      pageFormat: _pageFormat,
      orientation: _orientation,
      fontSize: _fontSize,
      margin: _margin,
    );

    String? lastPath;
    final errors = <String>[];
    for (final file in _files) {
      try {
        lastPath = await ConversionService.convertToPdf(
            file.path, options: opts);
        setState(() => file.status = _FileStatus.done);
      } catch (e) {
        errors.add('${file.name} : $e');
        setState(() => file.status = _FileStatus.error);
      }
    }

    setState(() {
      _processing = false;
      _lastOutput = lastPath;
    });

    if (!mounted) return;
    if (errors.isNotEmpty) {
      _showSnack('${errors.length} erreur(s) : ${errors.first}', isError: true);
    } else if (lastPath != null) {
      _showSuccessDialog(lastPath, _files.length);
    }
  }

  void _showSuccessDialog(String path, int count) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        icon: const Icon(Icons.check_circle_rounded,
            color: Colors.green, size: 40),
        title: Text('$count fichier(s) converti(s)'),
        content: Text('Enregistré dans :\n$path'
            '${count > 1 ? '\n(et ${count - 1} autre(s))' : ''}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Fermer'),
          ),
          if (count == 1)
            FilledButton.icon(
              onPressed: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ViewerScreen(
                      docModel: PdfDocumentModel(
                        id: DateTime.now().millisecondsSinceEpoch.toString(),
                        filePath: path,
                        fileName: p.basename(path),
                      ),
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.open_in_new_rounded, size: 16),
              label: const Text('Ouvrir'),
            ),
        ],
      ),
    );
  }

  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      behavior: SnackBarBehavior.floating,
      backgroundColor:
          isError ? Theme.of(context).colorScheme.error : null,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Column(children: [
      Expanded(
        child: CustomScrollView(slivers: [
          // ── Drop zone / Add files ─────────────────────────────────────────
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: _DropZone(onTap: _pickFiles),
            ).animate().fadeIn(duration: 300.ms),
          ),

          // ── Supported formats chips ───────────────────────────────────────
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
              child: Wrap(
                spacing: 6, runSpacing: 4,
                children: ConversionService.supportedExtensions.map((ext) =>
                  Chip(
                    label: Text('.$ext',
                        style: const TextStyle(fontSize: 11)),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    visualDensity: VisualDensity.compact,
                    backgroundColor: cs.surfaceContainerLow,
                  ),
                ).toList(),
              ),
            ),
          ),

          // ── Files list ────────────────────────────────────────────────────
          if (_files.isNotEmpty) ...[
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 6),
              sliver: SliverToBoxAdapter(
                child: Row(children: [
                  Text('${_files.length} fichier(s) à convertir',
                      style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: cs.onSurfaceVariant)),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: () => setState(() => _files.clear()),
                    icon: const Icon(Icons.clear_all_rounded, size: 16),
                    label: const Text('Vider'),
                    style: TextButton.styleFrom(
                        foregroundColor: cs.error),
                  ),
                ]),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              sliver: SliverList.separated(
                itemCount: _files.length,
                separatorBuilder: (_, __) => const SizedBox(height: 4),
                itemBuilder: (_, i) => _FileTile(
                  file: _files[i],
                  onRemove: () => setState(() => _files.removeAt(i)),
                ).animate(delay: (i * 30).ms).fadeIn().slideX(begin: 0.05),
              ),
            ),
          ],

          // ── Options ───────────────────────────────────────────────────────
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: _OptionsPanel(
                pageFormat: _pageFormat,
                orientation: _orientation,
                fontSize: _fontSize,
                margin: _margin,
                onPageFormat: (v) => setState(() => _pageFormat = v),
                onOrientation: (v) => setState(() => _orientation = v),
                onFontSize: (v) => setState(() => _fontSize = v),
                onMargin: (v) => setState(() => _margin = v),
              ),
            ),
          ),
        ]),
      ),

      // ── Action bar ────────────────────────────────────────────────────────
      _ActionBar(
        enabled: _files.isNotEmpty && !_processing,
        loading: _processing,
        label: _files.length <= 1
            ? 'Convertir en PDF'
            : 'Convertir ${_files.length} fichiers',
        icon: Icons.picture_as_pdf_rounded,
        onTap: _convert,
      ),
    ]);
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TAB 2 — Export from PDF
// ─────────────────────────────────────────────────────────────────────────────

class _FromPdfTab extends StatefulWidget {
  final String? initialPath;
  final String? initialName;
  const _FromPdfTab({this.initialPath, this.initialName});

  @override
  State<_FromPdfTab> createState() => _FromPdfTabState();
}

class _FromPdfTabState extends State<_FromPdfTab> {
  String? _pdfPath;
  String? _pdfName;
  bool _processing = false;
  String? _lastOutput;
  _ExportFormat _format = _ExportFormat.txt;

  @override
  void initState() {
    super.initState();
    _pdfPath = widget.initialPath;
    _pdfName = widget.initialName;
  }

  Future<void> _pickPdf() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
      allowMultiple: false,
    );
    if (result == null || result.files.isEmpty) return;
    final f = result.files.first;
    if (f.path == null) return;
    setState(() { _pdfPath = f.path; _pdfName = p.basename(f.path!); });
  }

  Future<void> _export() async {
    if (_pdfPath == null) return;
    setState(() { _processing = true; _lastOutput = null; });

    try {
      final bytes = await File(_pdfPath!).readAsBytes();
      final baseName = p.basenameWithoutExtension(_pdfName ?? 'document');
      String outPath;

      switch (_format) {
        case _ExportFormat.txt:
          outPath = await ExportService.pdfToText(bytes, baseName);
          break;
        case _ExportFormat.docx:
          outPath = await ExportService.pdfToDocx(bytes, baseName);
          break;
      }

      setState(() { _processing = false; _lastOutput = outPath; });

      if (mounted) _showSuccessDialog(outPath);
    } catch (e) {
      setState(() => _processing = false);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Erreur : $e'),
        behavior: SnackBarBehavior.floating,
        backgroundColor: Theme.of(context).colorScheme.error,
      ));
    }
  }

  void _showSuccessDialog(String path) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        icon: const Icon(Icons.check_circle_rounded,
            color: Colors.green, size: 40),
        title: const Text('Export réussi'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Fichier enregistré :'),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(path,
                  style: const TextStyle(
                      fontFamily: 'monospace', fontSize: 12)),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Column(children: [
      Expanded(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // ── PDF source selector ─────────────────────────────────────────
            _SectionTitle('Fichier PDF source'),
            const SizedBox(height: 8),
            _pdfPath == null
                ? _DropZone(
                    label: 'Sélectionner un PDF à exporter',
                    icon: Icons.picture_as_pdf_rounded,
                    color: cs.errorContainer,
                    onTap: _pickPdf,
                  )
                : Card(
                    margin: EdgeInsets.zero,
                    child: ListTile(
                      leading: Container(
                        width: 44, height: 44,
                        decoration: BoxDecoration(
                          color: cs.primaryContainer,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(Icons.picture_as_pdf_rounded,
                            color: cs.onPrimaryContainer, size: 22),
                      ),
                      title: Text(_pdfName ?? '',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                          overflow: TextOverflow.ellipsis),
                      subtitle: Text(_pdfPath ?? '',
                          style: const TextStyle(fontSize: 11),
                          overflow: TextOverflow.ellipsis),
                      trailing: IconButton(
                        icon: const Icon(Icons.swap_horiz_rounded),
                        tooltip: 'Changer de fichier',
                        onPressed: _pickPdf,
                      ),
                    ),
                  ),

            const SizedBox(height: 24),

            // ── Format selector ─────────────────────────────────────────────
            _SectionTitle('Format d\'export'),
            const SizedBox(height: 10),
            ...(_ExportFormat.values.map((fmt) => _FormatTile(
              format: fmt,
              selected: _format == fmt,
              onTap: () => setState(() => _format = fmt),
            ))).toList(),

            const SizedBox(height: 16),

            // ── Info box ────────────────────────────────────────────────────
            _InfoBox(_formatInfo(_format)),
          ],
        ),
      ),

      // ── Action bar ──────────────────────────────────────────────────────
      _ActionBar(
        enabled: _pdfPath != null && !_processing,
        loading: _processing,
        label: 'Exporter en ${_format.label}',
        icon: _format.icon,
        onTap: _export,
      ),
    ]);
  }

  String _formatInfo(_ExportFormat f) {
    switch (f) {
      case _ExportFormat.txt:
        return 'Export texte brut UTF-8. Le texte est extrait page par page avec séparateurs. Idéal pour recherche, traitement ou archivage.';
      case _ExportFormat.docx:
        return 'Export Word (.docx) compatible Microsoft Word, LibreOffice, Google Docs. Les titres et paragraphes sont reconnus automatiquement. Mise en page propre avec styles.';
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Reusable sub-widgets
// ─────────────────────────────────────────────────────────────────────────────

class _DropZone extends StatelessWidget {
  final VoidCallback onTap;
  final String? label;
  final IconData? icon;
  final Color? color;

  const _DropZone({
    required this.onTap,
    this.label,
    this.icon,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bg = color ?? cs.primaryContainer;
    return Material(
      color: bg.withOpacity(0.35),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          height: 130,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: cs.primary.withOpacity(0.35),
              width: 2,
              style: BorderStyle.solid,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon ?? Icons.upload_file_rounded,
                  size: 38, color: cs.primary),
              const SizedBox(height: 10),
              Text(
                label ?? 'Sélectionner des fichiers à convertir',
                style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: cs.primary,
                    fontSize: 14),
              ),
              const SizedBox(height: 4),
              Text(
                'TXT · MD · HTML · DOCX · Images',
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FileTile extends StatelessWidget {
  final _SourceFile file;
  final VoidCallback onRemove;
  const _FileTile({required this.file, required this.onRemove});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Color statusColor;
    IconData statusIcon;
    switch (file.status) {
      case _FileStatus.pending:
        statusColor = cs.primary;
        statusIcon  = Icons.hourglass_empty_rounded;
        break;
      case _FileStatus.done:
        statusColor = Colors.green;
        statusIcon  = Icons.check_circle_rounded;
        break;
      case _FileStatus.error:
        statusColor = cs.error;
        statusIcon  = Icons.error_rounded;
        break;
    }

    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        dense: true,
        leading: _FileTypeIcon(type: file.type),
        title: Text(file.name,
            style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 13),
            overflow: TextOverflow.ellipsis),
        subtitle: Text(
          ConversionService.extensionLabel(p.extension(file.path)),
          style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
        ),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(statusIcon, color: statusColor, size: 20),
          IconButton(
            icon: Icon(Icons.close_rounded, size: 16,
                color: cs.onSurfaceVariant),
            onPressed: onRemove,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          ),
        ]),
      ),
    );
  }
}

class _FileTypeIcon extends StatelessWidget {
  final ConversionSourceType type;
  const _FileTypeIcon({required this.type});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    IconData icon;
    Color color;
    switch (type) {
      case ConversionSourceType.txt:
      case ConversionSourceType.markdown:
        icon = Icons.text_snippet_rounded; color = cs.primary;
        break;
      case ConversionSourceType.html:
        icon = Icons.code_rounded; color = Colors.orange;
        break;
      case ConversionSourceType.image:
        icon = Icons.image_rounded; color = Colors.teal;
        break;
      case ConversionSourceType.docx:
        icon = Icons.description_rounded; color = Colors.blue;
        break;
    }
    return Container(
      width: 36, height: 36,
      decoration: BoxDecoration(
        color: color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(icon, color: color, size: 18),
    );
  }
}

class _OptionsPanel extends StatelessWidget {
  final String pageFormat, orientation;
  final double fontSize, margin;
  final void Function(String) onPageFormat, onOrientation;
  final void Function(double) onFontSize, onMargin;

  const _OptionsPanel({
    required this.pageFormat, required this.orientation,
    required this.fontSize, required this.margin,
    required this.onPageFormat, required this.onOrientation,
    required this.onFontSize, required this.onMargin,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _SectionTitle('Options de mise en page'),
      const SizedBox(height: 12),
      // Format + orientation row
      Row(children: [
        Expanded(
          child: _DropdownRow(
            label: 'Format',
            value: pageFormat,
            items: const ['A4', 'A3', 'Letter', 'Legal'],
            onChanged: onPageFormat,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _DropdownRow(
            label: 'Orientation',
            value: orientation,
            items: const ['portrait', 'landscape'],
            labels: const ['Portrait', 'Paysage'],
            onChanged: onOrientation,
          ),
        ),
      ]),
      const SizedBox(height: 12),
      // Font size
      _SliderRow(
        label: 'Taille du texte',
        value: fontSize,
        min: 7, max: 18, divisions: 11,
        displayValue: '${fontSize.toStringAsFixed(0)} pt',
        onChanged: onFontSize,
      ),
      // Margin
      _SliderRow(
        label: 'Marges',
        value: margin,
        min: 20, max: 120, divisions: 10,
        displayValue: '${margin.toStringAsFixed(0)} pt',
        onChanged: onMargin,
      ),
    ]);
  }
}

class _DropdownRow extends StatelessWidget {
  final String label, value;
  final List<String> items;
  final List<String>? labels;
  final void Function(String) onChanged;
  const _DropdownRow({required this.label, required this.value,
      required this.items, required this.onChanged, this.labels});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
      const SizedBox(height: 4),
      DropdownButtonFormField<String>(
        value: value,
        isExpanded: true,
        decoration: InputDecoration(
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          isDense: true,
        ),
        items: items.asMap().entries.map((e) => DropdownMenuItem(
          value: e.value,
          child: Text(labels?[e.key] ?? e.value, style: const TextStyle(fontSize: 13)),
        )).toList(),
        onChanged: (v) => v != null ? onChanged(v) : null,
      ),
    ],
  );
}

class _SliderRow extends StatelessWidget {
  final String label, displayValue;
  final double value, min, max;
  final int divisions;
  final void Function(double) onChanged;
  const _SliderRow({required this.label, required this.value,
      required this.min, required this.max, required this.divisions,
      required this.displayValue, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(children: [
      SizedBox(width: 110,
          child: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500))),
      Expanded(
        child: Slider(value: value, min: min, max: max, divisions: divisions,
            onChanged: onChanged),
      ),
      SizedBox(
        width: 48,
        child: Text(displayValue,
            style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
            textAlign: TextAlign.right),
      ),
    ]);
  }
}

class _FormatTile extends StatelessWidget {
  final _ExportFormat format;
  final bool selected;
  final VoidCallback onTap;
  const _FormatTile({required this.format, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: selected ? cs.primaryContainer.withOpacity(0.6) : cs.surfaceContainerLow,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? cs.primary : cs.outlineVariant,
              width: selected ? 2 : 1,
            ),
          ),
          child: Row(children: [
            Container(
              width: 44, height: 44,
              decoration: BoxDecoration(
                color: (selected ? cs.primary : cs.onSurfaceVariant).withOpacity(0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(format.icon,
                  color: selected ? cs.primary : cs.onSurfaceVariant, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(format.label,
                  style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: selected ? cs.primary : cs.onSurface)),
              const SizedBox(height: 2),
              Text(format.description,
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
            ])),
            if (selected)
              Icon(Icons.radio_button_checked_rounded,
                  color: cs.primary, size: 22)
            else
              Icon(Icons.radio_button_unchecked_rounded,
                  color: cs.outlineVariant, size: 22),
          ]),
        ),
      ),
    );
  }
}

class _InfoBox extends StatelessWidget {
  final String text;
  const _InfoBox(this.text);
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cs.secondaryContainer.withOpacity(0.4),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cs.secondary.withOpacity(0.25)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.info_outline_rounded, size: 18, color: cs.secondary),
        const SizedBox(width: 10),
        Expanded(child: Text(text,
            style: TextStyle(fontSize: 12, color: cs.onSecondaryContainer, height: 1.45))),
      ]),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);
  @override
  Widget build(BuildContext context) => Text(text,
      style: Theme.of(context).textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w700,
          color: Theme.of(context).colorScheme.onSurface));
}

class _ActionBar extends StatelessWidget {
  final bool enabled, loading;
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  const _ActionBar({required this.enabled, required this.loading,
      required this.label, required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: cs.surface,
        border: Border(top: BorderSide(color: cs.outlineVariant)),
        boxShadow: [BoxShadow(
            color: cs.shadow.withOpacity(0.06),
            blurRadius: 8, offset: const Offset(0, -2))],
      ),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
      child: SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          onPressed: enabled ? onTap : null,
          icon: loading
              ? const SizedBox(width: 18, height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
              : Icon(icon, size: 20),
          label: Text(label, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Data models
// ─────────────────────────────────────────────────────────────────────────────

enum _FileStatus { pending, done, error }

class _SourceFile {
  final String path, name;
  final ConversionSourceType type;
  _FileStatus status;
  _SourceFile({required this.path, required this.name,
      required this.type, this.status = _FileStatus.pending});
}

enum _ExportFormat {
  txt,
  docx;

  String get label {
    switch (this) {
      case txt:  return 'Texte (.txt)';
      case docx: return 'Word (.docx)';
    }
  }

  String get description {
    switch (this) {
      case txt:  return 'Texte brut UTF-8, universel';
      case docx: return 'Document Word, styles préservés';
    }
  }

  IconData get icon {
    switch (this) {
      case txt:  return Icons.text_snippet_rounded;
      case docx: return Icons.description_rounded;
    }
  }
}
