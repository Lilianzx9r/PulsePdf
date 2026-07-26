import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:signature/signature.dart';

import '../services/signature_library_service.dart';
import '../utils/image_crop_utils.dart';

class SignatureScreen extends StatefulWidget {
  const SignatureScreen({super.key});

  @override
  State<SignatureScreen> createState() => _SignatureScreenState();
}

class _SignatureScreenState extends State<SignatureScreen> {
  late SignatureController _controller;
  Color  _penColor = Colors.black;
  double _penWidth = 3.0;

  // Keep previously drawn points when recreating the controller so changing
  // color/width mid-signature doesn't erase the drawing.
  List<Point>? _preservedPoints;

  @override
  void initState() {
    super.initState();
    _controller = _buildController();
  }

  SignatureController _buildController() => SignatureController(
        penStrokeWidth: _penWidth,
        penColor: _penColor,
        exportBackgroundColor: Colors.transparent,
        points: _preservedPoints ?? const [],
      );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  // ── Confirm / insert ─────────────────────────────────────────────────────────

  Future<void> _confirm() async {
    if (_controller.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Veuillez signer avant de confirmer.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    final Uint8List? rawData = await _controller.toPngBytes();
    if (rawData == null || !mounted) return;

    // Crop the full-canvas PNG down to just the drawn strokes, so resizing
    // the annotation later stretches the actual signature rather than a lot
    // of surrounding transparent margin.
    final data = cropToOpaqueContent(rawData);

    // Offer to save this newly-drawn signature to the personal library so
    // it can be reused on other documents without redrawing it.
    final shouldSave = await _askToSave();
    if (shouldSave == true && mounted) {
      await _promptNameAndSave(data);
    }

    if (mounted) Navigator.pop(context, data);
  }

  Future<bool?> _askToSave() {
    return showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        icon: const Icon(Icons.bookmark_add_outlined, size: 32),
        title: const Text('Mémoriser cette signature ?'),
        content: const Text(
          'Vous pourrez la réutiliser instantanément sur d\'autres documents, '
          'sans avoir à la redessiner.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Non merci'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(context, true),
            icon: const Icon(Icons.check_rounded, size: 18),
            label: const Text('Mémoriser'),
          ),
        ],
      ),
    );
  }

  Future<void> _promptNameAndSave(Uint8List pngBytes) async {
    final ctrl = TextEditingController(text: 'Ma signature');
    final name = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Nom de la signature'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: InputDecoration(
            hintText: 'ex : Signature officielle',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, ctrl.text),
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (name == null) return; // user cancelled

    try {
      await SignatureLibraryService.save(name, pngBytes);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Signature "$name" mémorisée'),
          behavior: SnackBarBehavior.floating,
        ));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Impossible d\'enregistrer : $e'),
          behavior: SnackBarBehavior.floating,
          backgroundColor: Theme.of(context).colorScheme.error,
        ));
      }
    }
  }

  // ── Pick from library ────────────────────────────────────────────────────────

  Future<void> _openLibrary() async {
    final signatures = await SignatureLibraryService.getAll();
    if (!mounted) return;

    if (signatures.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Aucune signature mémorisée pour le moment.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final picked = await showModalBottomSheet<Uint8List>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => _SignatureLibrarySheet(signatures: signatures),
    );

    if (picked != null && mounted) Navigator.pop(context, picked);
  }

  // ── Drawing controls ─────────────────────────────────────────────────────────

  void _clear() {
    _controller.clear();
    setState(() => _preservedPoints = null);
  }

  // SignatureController's pen properties are immutable after construction
  // in current versions of the `signature` package, so we rebuild the
  // controller, carrying over the points already drawn.
  void _rebuildController() {
    final oldPoints = List<Point>.from(_controller.points);
    _controller.dispose();
    setState(() {
      _preservedPoints = oldPoints;
      _controller = _buildController();
    });
  }

  void _changePenColor(Color color) {
    _penColor = color;
    _rebuildController();
  }

  void _changePenWidth(double w) {
    _penWidth = w;
    _rebuildController();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Signature manuscrite'),
        actions: [
          IconButton(
            onPressed: _openLibrary,
            icon: const Icon(Icons.collections_bookmark_outlined),
            tooltip: 'Mes signatures',
          ),
          TextButton.icon(
            onPressed: _clear,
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
          // ── Options bar ─────────────────────────────────────────────────────
          Container(
            color: cs.surfaceContainerLow,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                const Text('Couleur : '),
                ...[Colors.black, Colors.blue.shade800, Colors.red.shade700]
                    .map((c) => GestureDetector(
                          onTap: () => _changePenColor(c),
                          child: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 4),
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: c,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: _penColor == c
                                    ? cs.primary
                                    : Colors.transparent,
                                width: 3,
                              ),
                            ),
                          ),
                        )),
                const SizedBox(width: 24),
                const Text('Épaisseur : '),
                Expanded(
                  child: Slider(
                    value: _penWidth,
                    min: 1,
                    max: 8,
                    divisions: 7,
                    label: _penWidth.toStringAsFixed(0),
                    onChanged: _changePenWidth,
                  ),
                ),
              ],
            ),
          ),

          // ── Drawing canvas ──────────────────────────────────────────────────
          Expanded(
            child: Container(
              margin: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: cs.outlineVariant, width: 1.5),
                boxShadow: [
                  BoxShadow(
                    color: cs.shadow.withOpacity(0.06),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: Signature(
                key: ValueKey(_controller), // force repaint on controller swap
                controller: _controller,
                backgroundColor: Colors.white,
                width: double.infinity,
                height: double.infinity,
              ),
            ),
          ),

          // ── Hint ────────────────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text(
              'Dessinez votre signature, ou piochez-en une déjà mémorisée (icône en haut)',
              style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Signature library bottom sheet ────────────────────────────────────────────

class _SignatureLibrarySheet extends StatefulWidget {
  final List<SavedSignature> signatures;
  const _SignatureLibrarySheet({required this.signatures});

  @override
  State<_SignatureLibrarySheet> createState() => _SignatureLibrarySheetState();
}

class _SignatureLibrarySheetState extends State<_SignatureLibrarySheet> {
  late List<SavedSignature> _signatures;
  final Map<String, Uint8List> _cache = {};

  @override
  void initState() {
    super.initState();
    _signatures = List.of(widget.signatures);
    _preload();
  }

  Future<void> _preload() async {
    for (final s in _signatures) {
      try {
        final bytes = await SignatureLibraryService.loadBytes(s);
        if (mounted) setState(() => _cache[s.id] = bytes);
      } catch (_) {
        // Skip signatures whose file went missing.
      }
    }
  }

  Future<void> _delete(SavedSignature s) async {
    await SignatureLibraryService.delete(s);
    if (mounted) {
      setState(() {
        _signatures.removeWhere((x) => x.id == s.id);
        _cache.remove(s.id);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return DraggableScrollableSheet(
      initialChildSize: 0.6,
      minChildSize: 0.3,
      maxChildSize: 0.9,
      expand: false,
      builder: (context, scrollController) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Row(children: [
              Icon(Icons.collections_bookmark_rounded, color: cs.primary),
              const SizedBox(width: 10),
              Text('Mes signatures',
                  style: Theme.of(context).textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700)),
              const Spacer(),
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded),
              ),
            ]),
          ),
          const Divider(height: 1),
          Expanded(
            child: _signatures.isEmpty
                ? Center(
                    child: Text('Plus aucune signature mémorisée',
                        style: TextStyle(color: cs.onSurfaceVariant)))
                : GridView.builder(
                    controller: scrollController,
                    padding: const EdgeInsets.all(16),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      childAspectRatio: 1.6,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                    ),
                    itemCount: _signatures.length,
                    itemBuilder: (context, i) {
                      final s = _signatures[i];
                      final bytes = _cache[s.id];
                      return _SignatureTile(
                        signature: s,
                        pngBytes: bytes,
                        onTap: bytes == null
                            ? null
                            : () => Navigator.pop(context, bytes),
                        onDelete: () => _delete(s),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _SignatureTile extends StatelessWidget {
  final SavedSignature signature;
  final Uint8List? pngBytes;
  final VoidCallback? onTap;
  final VoidCallback onDelete;

  const _SignatureTile({
    required this.signature,
    required this.pngBytes,
    required this.onTap,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Material(
      color: cs.surfaceContainerLow,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Stack(children: [
          Positioned.fill(
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(children: [
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: cs.outlineVariant),
                    ),
                    padding: const EdgeInsets.all(6),
                    child: pngBytes == null
                        ? const Center(
                            child: SizedBox(
                                width: 18, height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2)))
                        : Image.memory(pngBytes!, fit: BoxFit.contain),
                  ),
                ),
                const SizedBox(height: 6),
                Text(signature.name,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    maxLines: 1, overflow: TextOverflow.ellipsis),
              ]),
            ),
          ),
          Positioned(
            top: 2, right: 2,
            child: IconButton(
              icon: Icon(Icons.close_rounded, size: 16, color: cs.error),
              onPressed: onDelete,
              tooltip: 'Supprimer',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            ),
          ),
        ]),
      ),
    );
  }
}
