import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:path/path.dart' as p;
import '../widgets/pdf_page_view.dart';

import '../services/page_management_service.dart';

/// Full-screen page manager: reorder, delete, insert pages from other PDFs.
/// Returns the new [Uint8List] bytes if the user confirms, null if cancelled.
class PageManagerScreen extends StatefulWidget {
  final Uint8List pdfBytes;
  final String fileName;

  const PageManagerScreen({
    super.key,
    required this.pdfBytes,
    required this.fileName,
  });

  @override
  State<PageManagerScreen> createState() => _PageManagerScreenState();
}

class _PageManagerScreenState extends State<PageManagerScreen> {
  late PageManagerState _state;
  bool _processing = false;
  bool _hasChanges = false;

  @override
  void initState() {
    super.initState();
    _state = PageManagementService.buildFromBytes(
        widget.pdfBytes, widget.fileName);
  }

  // ── Helpers ─────────────────────────────────────────────────────────────────

  int get _activePageCount =>
      _state.pages.where((pg) => !pg.isDeleted).length;

  String _shortLabel(String sourceLabel) {
    if (sourceLabel == 'main') return widget.fileName;
    return p.basename(sourceLabel);
  }

  // ── Actions ──────────────────────────────────────────────────────────────────

  void _toggleDelete(int index) {
    if (!_state.pages[index].isDeleted && _activePageCount <= 1) {
      _showSnack('Impossible de supprimer la dernière page.', isError: true);
      return;
    }
    setState(() {
      _state.pages[index] =
          _state.pages[index].copyWith(isDeleted: !_state.pages[index].isDeleted);
      _hasChanges = true;
    });
  }

  void _reorder(int oldIndex, int newIndex) {
    setState(() {
      if (newIndex > oldIndex) newIndex--;
      final item = _state.pages.removeAt(oldIndex);
      _state.pages.insert(newIndex, item);
      _hasChanges = true;
    });
  }

  Future<void> _importExternalPdf() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
      allowMultiple: false,
    );
    if (result == null || result.files.isEmpty) return;
    final filePath = result.files.first.path;
    if (filePath == null) return;

    try {
      final bytes = await File(filePath).readAsBytes();
      final label = filePath;
      final count = PageManagementService.pageCount(bytes);

      if (!mounted) return;

      final selection = await showDialog<_InsertSelection?>(
        context: context,
        builder: (_) => _InsertDialog(
          fileName: p.basename(filePath),
          pageCount: count,
          insertPositions: _insertPositions(),
        ),
      );
      if (selection == null) return;

      // Deferred to the next frame — calling setState() immediately after
      // showDialog resolves can race with Flutter's teardown of the dialog's
      // Overlay entry, triggering a long-standing framework assertion
      // ("'_dependents.isEmpty': is not true", InheritedElement.debugDeactivated
      // — see flutter/flutter#28366, #114787, #79628).
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() {
          _state.extraSources[label] = bytes;

          final newPages = <PageEntry>[];
          for (int i = selection.fromPage - 1; i <= selection.toPage - 1; i++) {
            newPages.add(PageEntry(originalIndex: i, sourceLabel: label));
          }

          final insertAt = selection.insertAfterPage == 0
              ? 0
              : _indexAfterActivePage(selection.insertAfterPage);

          _state.pages.insertAll(insertAt, newPages);
          _hasChanges = true;
        });

        _showSnack(
            '${selection.toPage - selection.fromPage + 1} page(s) insérée(s) depuis ${p.basename(filePath)}');
      });
    } catch (e) {
      _showSnack("Erreur lors de l'import : $e", isError: true);
    }
  }

  int _indexAfterActivePage(int nthActive) {
    int count = 0;
    for (int i = 0; i < _state.pages.length; i++) {
      if (!_state.pages[i].isDeleted) count++;
      if (count == nthActive) return i + 1;
    }
    return _state.pages.length;
  }

  List<int> _insertPositions() {
    final positions = <int>[0];
    int count = 0;
    for (final pg in _state.pages) {
      if (!pg.isDeleted) {
        count++;
        positions.add(count);
      }
    }
    return positions;
  }

  Future<void> _confirm() async {
    if (!_hasChanges) {
      Navigator.pop(context);
      return;
    }
    setState(() => _processing = true);
    try {
      final newBytes = await PageManagementService.applyPageChanges(_state);
      if (mounted) Navigator.pop(context, newBytes);
    } catch (e) {
      setState(() => _processing = false);
      _showSnack('Erreur lors de la génération : $e', isError: true);
    }
  }

  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      behavior: SnackBarBehavior.floating,
      backgroundColor: isError ? Theme.of(context).colorScheme.error : null,
    ));
  }

  // ── Build ────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final deletedCount = _state.pages.where((pg) => pg.isDeleted).length;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Gestionnaire de pages',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
            Text(
              '$_activePageCount page(s) active(s)'
              '${deletedCount > 0 ? ' · $deletedCount supprimée(s)' : ''}',
              style:
                  TextStyle(fontSize: 12, color: cs.onSurface.withOpacity(0.6)),
            ),
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: _processing ? null : _importExternalPdf,
            icon: const Icon(Icons.upload_file_rounded),
            label: const Text('Importer PDF'),
          ),
          const SizedBox(width: 4),
          _processing
              ? const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2)),
                )
              : Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: FilledButton.icon(
                    onPressed: _confirm,
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: Text(_hasChanges ? 'Appliquer' : 'Fermer'),
                    style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 8)),
                  ),
                ),
        ],
      ),
      body: Column(
        children: [
          // ── Source legend ─────────────────────────────────────────────────
          if (_state.extraSources.isNotEmpty)
            Container(
              color: cs.surfaceContainerLow,
              padding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  Icon(Icons.info_outline_rounded,
                      size: 16, color: cs.onSurfaceVariant),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Sources : ${[
                        widget.fileName,
                        ..._state.extraSources.keys.map(p.basename)
                      ].join(', ')}',
                      style: TextStyle(
                          fontSize: 12, color: cs.onSurfaceVariant),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),

          // ── Hint bar ─────────────────────────────────────────────────────
          Padding(
            padding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                Icon(Icons.drag_handle_rounded,
                    size: 18, color: cs.onSurfaceVariant),
                const SizedBox(width: 8),
                Text(
                  'Maintenez pour réordonner  ·  Appuyez pour un aperçu  ·  🗑 pour supprimer',
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                ),
              ],
            ),
          ),

          // ── Reorderable list ──────────────────────────────────────────────
          Expanded(
            child: ReorderableListView.builder(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
              proxyDecorator: (child, index, animation) =>
                  _ProxyDecorator(child: child, animation: animation),
              onReorder: _reorder,
              itemCount: _state.pages.length,
              itemBuilder: (context, index) {
                final entry = _state.pages[index];
                int activeNum = 0;
                for (int i = 0; i <= index; i++) {
                  if (!_state.pages[i].isDeleted) activeNum++;
                }
                final srcBytes = entry.sourceLabel == 'main'
                    ? widget.pdfBytes
                    : (_state.extraSources[entry.sourceLabel] ??
                        widget.pdfBytes);

                return _PageTile(
                  key: ValueKey(
                      'pg_${index}_${entry.originalIndex}_${entry.sourceLabel.hashCode}'),
                  entry: entry,
                  listIndex: index,
                  activePageNumber: entry.isDeleted ? null : activeNum,
                  sourceLabel: _shortLabel(entry.sourceLabel),
                  isFromMain: entry.sourceLabel == 'main',
                  sourceBytes: srcBytes,
                  onToggleDelete: () => _toggleDelete(index),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ── Page tile ─────────────────────────────────────────────────────────────────

class _PageTile extends StatelessWidget {
  final PageEntry entry;
  final int listIndex;
  final int? activePageNumber;
  final String sourceLabel;
  final bool isFromMain;
  final Uint8List sourceBytes;
  final VoidCallback onToggleDelete;

  const _PageTile({
    super.key,
    required this.entry,
    required this.listIndex,
    required this.activePageNumber,
    required this.sourceLabel,
    required this.isFromMain,
    required this.sourceBytes,
    required this.onToggleDelete,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDeleted = entry.isDeleted;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 4),
      child: Material(
        color: isDeleted
            ? cs.errorContainer.withOpacity(0.3)
            : isFromMain
                ? cs.surfaceContainerLow
                : cs.secondaryContainer.withOpacity(0.5),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _showPreview(context),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                // Drag handle
                Icon(Icons.drag_handle_rounded,
                    color: cs.onSurfaceVariant.withOpacity(0.5), size: 22),
                const SizedBox(width: 10),

                // Thumbnail
                _PageThumbnail(
                  bytes: sourceBytes,
                  pageIndex: entry.originalIndex,
                  isDeleted: isDeleted,
                ),
                const SizedBox(width: 14),

                // Info column
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Status badge
                      if (!isDeleted && activePageNumber != null)
                        _Badge(
                          label: 'Page $activePageNumber',
                          color: cs.primaryContainer,
                          textColor: cs.onPrimaryContainer,
                        )
                      else if (isDeleted)
                        _Badge(
                          label: 'SUPPRIMÉE',
                          color: cs.errorContainer,
                          textColor: cs.onErrorContainer,
                        ),
                      const SizedBox(height: 6),
                      Text(
                        'Original : p.${entry.originalIndex + 1}',
                        style: TextStyle(
                          fontSize: 13,
                          color: isDeleted
                              ? cs.onSurface.withOpacity(0.4)
                              : cs.onSurface,
                          fontWeight: FontWeight.w500,
                          decoration: isDeleted
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          Icon(
                            isFromMain
                                ? Icons.description_outlined
                                : Icons.upload_file_rounded,
                            size: 12,
                            color: isFromMain
                                ? cs.primary.withOpacity(0.8)
                                : cs.secondary,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              sourceLabel,
                              style: TextStyle(
                                fontSize: 11,
                                color: isFromMain
                                    ? cs.primary.withOpacity(0.8)
                                    : cs.secondary,
                                fontWeight: FontWeight.w500,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Delete / restore button
                IconButton(
                  onPressed: onToggleDelete,
                  tooltip: isDeleted ? 'Restaurer' : 'Supprimer',
                  icon: Icon(
                    isDeleted
                        ? Icons.restore_rounded
                        : Icons.delete_outline_rounded,
                    color: isDeleted ? cs.primary : cs.error,
                    size: 22,
                  ),
                ),
              ],
            ),
          ),
        ),
      )
      // NOTE: .animate() removed here — same risk as the layer panel:
      // combining flutter_animate's AnimationController-based fade/slide with
      // ReorderableListView's internal drag-lift Overlay mechanism caused an
      // intermittent "'_dependents.isEmpty': is not true" assertion.
      ,
    );
  }

  void _showPreview(BuildContext context) {
    showDialog(
      context: context,
      builder: (_) => Dialog(
        child: SizedBox(
          width: 520,
          height: 700,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Aperçu – ${sourceLabel}, page ${entry.originalIndex + 1}',
                        style: const TextStyle(
                            fontWeight: FontWeight.w600, fontSize: 15),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: PdfPageView(
                  pdfBytes: sourceBytes,
                  initialPage: entry.originalIndex + 1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final String label;
  final Color color;
  final Color textColor;
  const _Badge(
      {required this.label, required this.color, required this.textColor});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration:
          BoxDecoration(color: color, borderRadius: BorderRadius.circular(8)),
      child: Text(label,
          style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: textColor)),
    );
  }
}

// ── Thumbnail widget ──────────────────────────────────────────────────────────

class _PageThumbnail extends StatelessWidget {
  final Uint8List bytes;
  final int pageIndex;
  final bool isDeleted;

  const _PageThumbnail({
    required this.bytes,
    required this.pageIndex,
    required this.isDeleted,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        width: 72,
        height: 96,
        child: ColorFiltered(
          colorFilter: isDeleted
              ? const ColorFilter.matrix([
                  0.33, 0.33, 0.33, 0, 0,
                  0.33, 0.33, 0.33, 0, 0,
                  0.33, 0.33, 0.33, 0, 0,
                  0, 0, 0, 0.5, 0,
                ])
              : const ColorFilter.mode(
                  Colors.transparent, BlendMode.color),
          child: Stack(
            children: [
              PdfPageView(
                pdfBytes: bytes,
                initialPage: pageIndex + 1,
              ),
              // Absorb touches so the thumbnail is not interactive
              Positioned.fill(
                child: AbsorbPointer(
                  child: Container(color: Colors.transparent),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Insert dialog ─────────────────────────────────────────────────────────────

class _InsertSelection {
  final int fromPage;
  final int toPage;
  final int insertAfterPage;

  const _InsertSelection({
    required this.fromPage,
    required this.toPage,
    required this.insertAfterPage,
  });
}

class _InsertDialog extends StatefulWidget {
  final String fileName;
  final int pageCount;
  final List<int> insertPositions;

  const _InsertDialog({
    required this.fileName,
    required this.pageCount,
    required this.insertPositions,
  });

  @override
  State<_InsertDialog> createState() => _InsertDialogState();
}

class _InsertDialogState extends State<_InsertDialog> {
  late int _fromPage;
  late int _toPage;
  late int _insertAfter;

  @override
  void initState() {
    super.initState();
    _fromPage = 1;
    _toPage = widget.pageCount;
    _insertAfter = widget.insertPositions.last;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.upload_file_rounded, color: cs.primary),
          const SizedBox(width: 10),
          const Expanded(
              child: Text('Insérer des pages',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
        ],
      ),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Source info
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: cs.secondaryContainer.withOpacity(0.5),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Icon(Icons.picture_as_pdf_rounded,
                      color: cs.secondary, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(widget.fileName,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                        overflow: TextOverflow.ellipsis),
                  ),
                  Text('${widget.pageCount} page(s)',
                      style: TextStyle(
                          fontSize: 12, color: cs.onSurfaceVariant)),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Range selection
            Text('Pages à importer',
                style: TextStyle(
                    fontWeight: FontWeight.w600, color: cs.onSurface)),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _NumField(
                    label: 'De la page',
                    value: _fromPage,
                    min: 1,
                    max: widget.pageCount,
                    onChanged: (v) => setState(() {
                      _fromPage = v;
                      if (_toPage < v) _toPage = v;
                    }),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _NumField(
                    label: 'À la page',
                    value: _toPage,
                    min: _fromPage,
                    max: widget.pageCount,
                    onChanged: (v) => setState(() => _toPage = v),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(Icons.info_outline_rounded,
                    size: 14, color: cs.primary),
                const SizedBox(width: 6),
                Text(
                  '${_toPage - _fromPage + 1} page(s) sélectionnée(s)',
                  style: TextStyle(
                      fontSize: 12,
                      color: cs.primary,
                      fontWeight: FontWeight.w500),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Insertion position
            Text("Position d'insertion",
                style: TextStyle(
                    fontWeight: FontWeight.w600, color: cs.onSurface)),
            const SizedBox(height: 10),
            DropdownButtonFormField<int>(
              value: _insertAfter,
              isExpanded: true,
              decoration: InputDecoration(
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10)),
                contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12, vertical: 10),
              ),
              items: widget.insertPositions.map((pos) {
                return DropdownMenuItem(
                  value: pos,
                  child: Text(pos == 0
                      ? '⬆  Au début du document'
                      : '  Après la page $pos'),
                );
              }).toList(),
              onChanged: (v) => setState(() => _insertAfter = v!),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annuler')),
        FilledButton.icon(
          onPressed: () => Navigator.pop(
            context,
            _InsertSelection(
              fromPage: _fromPage,
              toPage: _toPage,
              insertAfterPage: _insertAfter,
            ),
          ),
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('Insérer'),
        ),
      ],
    );
  }
}

// ── Num spinner field ─────────────────────────────────────────────────────────

class _NumField extends StatefulWidget {
  final String label;
  final int value;
  final int min;
  final int max;
  final void Function(int) onChanged;

  const _NumField({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  @override
  State<_NumField> createState() => _NumFieldState();
}

class _NumFieldState extends State<_NumField> {
  late TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: '${widget.value}');
  }

  @override
  void didUpdateWidget(_NumField old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value) {
      _ctrl.text = '${widget.value}';
      _ctrl.selection =
          TextSelection.collapsed(offset: _ctrl.text.length);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.label,
            style:
                const TextStyle(fontSize: 12, fontWeight: FontWeight.w500)),
        const SizedBox(height: 4),
        Row(
          children: [
            _SpinBtn(
              icon: Icons.remove_rounded,
              enabled: widget.value > widget.min,
              onTap: () => widget.onChanged(widget.value - 1),
            ),
            Expanded(
              child: TextField(
                controller: _ctrl,
                textAlign: TextAlign.center,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8)),
                  contentPadding: const EdgeInsets.symmetric(
                      vertical: 8, horizontal: 4),
                  isDense: true,
                ),
                onChanged: (s) {
                  final v = int.tryParse(s);
                  if (v != null && v >= widget.min && v <= widget.max) {
                    widget.onChanged(v);
                  }
                },
              ),
            ),
            _SpinBtn(
              icon: Icons.add_rounded,
              enabled: widget.value < widget.max,
              onTap: () => widget.onChanged(widget.value + 1),
            ),
          ],
        ),
      ],
    );
  }
}

class _SpinBtn extends StatelessWidget {
  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;
  const _SpinBtn(
      {required this.icon, required this.enabled, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: enabled ? onTap : null,
      icon: Icon(icon, size: 18),
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
    );
  }
}

// ── Drag proxy decorator ──────────────────────────────────────────────────────

class _ProxyDecorator extends StatelessWidget {
  final Widget child;
  final Animation<double> animation;
  const _ProxyDecorator(
      {required this.child, required this.animation});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) {
        final t = Curves.easeInOut.transform(animation.value);
        return Transform.scale(
          scale: 1.0 + t * 0.03,
          child: Material(
            elevation: 10 * t,
            borderRadius: BorderRadius.circular(16),
            shadowColor: Theme.of(context).colorScheme.shadow,
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}
