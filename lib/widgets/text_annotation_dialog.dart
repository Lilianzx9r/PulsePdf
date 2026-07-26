import 'package:flutter/material.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import '../models/pdf_document_model.dart';

/// Rich text annotation dialog with font family, size, style, color.
class TextAnnotationDialog extends StatefulWidget {
  /// Pass an existing annotation to edit it; null = create new.
  final PdfAnnotation? existing;

  const TextAnnotationDialog({super.key, this.existing});

  @override
  State<TextAnnotationDialog> createState() => _TextAnnotationDialogState();
}

class _TextAnnotationDialogState extends State<TextAnnotationDialog> {
  late TextEditingController _ctrl;
  late PdfFontFamilyName _fontFamily;
  late double _fontSize;
  late bool _bold, _italic, _underline;
  late Color _color;

  static const _fonts = <PdfFontFamilyName, String>{
    PdfFontFamilyName.helvetica: 'Helvetica / Sans',
    PdfFontFamilyName.arial:     'Arial',
    PdfFontFamilyName.times:     'Times Roman',
    PdfFontFamilyName.georgia:   'Georgia',
    PdfFontFamilyName.courier:   'Courier Mono',
  };

  static const _presetColors = [
    Colors.black, Color(0xFF1A237E), Color(0xFFB71C1C),
    Color(0xFF1B5E20), Color(0xFF4A148C), Color(0xFFE65100),
    Color(0xFF37474F), Color(0xFFBF360C),
  ];

  static const _fontSizes = [8.0, 10.0, 11.0, 12.0, 14.0, 16.0, 18.0,
                               20.0, 24.0, 28.0, 32.0, 36.0, 48.0, 72.0];

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _ctrl       = TextEditingController(text: e?.text ?? '');
    _fontFamily = e?.fontFamilyName ?? PdfFontFamilyName.helvetica;
    _fontSize   = e?.fontSize ?? 14.0;
    _bold       = e?.isBold ?? false;
    _italic     = e?.isItalic ?? false;
    _underline  = e?.isUnderline ?? false;
    _color      = e != null ? Color(e.color) : Colors.black;
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  void _confirm() {
    if (_ctrl.text.trim().isEmpty) return;
    Navigator.pop(context, {
      'text':       _ctrl.text,
      'fontFamily': _fontFamily,
      'fontSize':   _fontSize,
      'bold':       _bold,
      'italic':     _italic,
      'underline':  _underline,
      'color':      _color.value,
    });
  }

  Future<void> _pickColor() async {
    Color picked = _color;
    await showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Couleur du texte'),
        content: SingleChildScrollView(
          child: ColorPicker(
            pickerColor: _color,
            onColorChanged: (c) => picked = c,
            enableAlpha: false,
            labelTypes: const [],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
          FilledButton(
            onPressed: () { setState(() => _color = picked); Navigator.pop(context); },
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    // Live preview text style
    final previewStyle = TextStyle(
      fontSize: (_fontSize * 0.7).clamp(8, 28),
      fontWeight: _bold ? FontWeight.bold : FontWeight.normal,
      fontStyle: _italic ? FontStyle.italic : FontStyle.normal,
      decoration: _underline ? TextDecoration.underline : null,
      color: _color,
      fontFamily: _fontFamilyStr(_fontFamily),
    );

    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Title ──────────────────────────────────────────────────────
              Row(children: [
                Icon(Icons.text_fields_rounded, color: cs.primary),
                const SizedBox(width: 10),
                Text(
                  widget.existing != null ? 'Modifier le texte' : 'Ajouter du texte',
                  style: Theme.of(context).textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ]),
              const SizedBox(height: 20),

              // ── Text input ─────────────────────────────────────────────────
              TextField(
                controller: _ctrl,
                autofocus: true,
                maxLines: 4,
                minLines: 2,
                decoration: InputDecoration(
                  hintText: 'Saisissez votre texte…',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 16),

              // ── Font family + size row ──────────────────────────────────────
              Row(children: [
                // Font family
                Expanded(
                  flex: 3,
                  child: _LabeledWidget(
                    label: 'Police',
                    child: DropdownButtonFormField<PdfFontFamilyName>(
                      value: _fontFamily,
                      isExpanded: true,
                      decoration: _dropDeco(),
                      items: _fonts.entries.map((e) => DropdownMenuItem(
                        value: e.key,
                        child: Text(e.value,
                            style: TextStyle(
                                fontFamily: _fontFamilyStr(e.key),
                                fontSize: 13)),
                      )).toList(),
                      onChanged: (v) => setState(() => _fontFamily = v!),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                // Font size dropdown
                Expanded(
                  flex: 2,
                  child: _LabeledWidget(
                    label: 'Taille',
                    child: DropdownButtonFormField<double>(
                      value: _fontSizes.contains(_fontSize)
                          ? _fontSize : _fontSizes[4],
                      decoration: _dropDeco(),
                      items: _fontSizes.map((s) => DropdownMenuItem(
                        value: s,
                        child: Text('${s.toStringAsFixed(0)} pt'),
                      )).toList(),
                      onChanged: (v) => setState(() => _fontSize = v!),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                // Manual size input
                SizedBox(
                  width: 64,
                  child: _LabeledWidget(
                    label: ' ',
                    child: TextField(
                      controller: TextEditingController(
                          text: _fontSize.toStringAsFixed(0)),
                      keyboardType: TextInputType.number,
                      decoration: _dropDeco().copyWith(
                        hintText: 'pt',
                        isDense: true,
                      ),
                      onChanged: (s) {
                        final v = double.tryParse(s);
                        if (v != null && v >= 4 && v <= 200) {
                          setState(() => _fontSize = v);
                        }
                      },
                    ),
                  ),
                ),
              ]),
              const SizedBox(height: 14),

              // ── Style toggles + color ──────────────────────────────────────
              Row(children: [
                // Bold
                _StyleToggle(
                  icon: Icons.format_bold_rounded,
                  label: 'Gras',
                  active: _bold,
                  onTap: () => setState(() => _bold = !_bold),
                ),
                const SizedBox(width: 6),
                // Italic
                _StyleToggle(
                  icon: Icons.format_italic_rounded,
                  label: 'Italique',
                  active: _italic,
                  onTap: () => setState(() => _italic = !_italic),
                ),
                const SizedBox(width: 6),
                // Underline
                _StyleToggle(
                  icon: Icons.format_underline_rounded,
                  label: 'Souligné',
                  active: _underline,
                  onTap: () => setState(() => _underline = !_underline),
                ),
                const Spacer(),
                // Color
                const Text('Couleur : ', style: TextStyle(fontSize: 13)),
                // Preset swatches
                ...(_presetColors.map((c) => GestureDetector(
                  onTap: () => setState(() => _color = c),
                  child: Container(
                    margin: const EdgeInsets.only(left: 4),
                    width: 22, height: 22,
                    decoration: BoxDecoration(
                      color: c,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: _color.value == c.value
                            ? cs.primary : Colors.transparent,
                        width: 2.5,
                      ),
                    ),
                  ),
                ))),
                const SizedBox(width: 4),
                // Custom color picker
                GestureDetector(
                  onTap: _pickColor,
                  child: Container(
                    width: 28, height: 28,
                    decoration: BoxDecoration(
                      gradient: const SweepGradient(colors: [
                        Colors.red, Colors.yellow, Colors.green,
                        Colors.cyan, Colors.blue, Colors.purple, Colors.red,
                      ]),
                      shape: BoxShape.circle,
                      border: Border.all(color: cs.outline, width: 1.5),
                    ),
                    child: const Icon(Icons.colorize_rounded,
                        color: Colors.white, size: 14),
                  ),
                ),
              ]),
              const SizedBox(height: 16),

              // ── Live preview ──────────────────────────────────────────────
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: cs.outlineVariant),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Aperçu',
                        style: TextStyle(
                            fontSize: 10,
                            color: cs.onSurfaceVariant,
                            fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    Text(
                      _ctrl.text.isEmpty ? 'Votre texte apparaîtra ici…' : _ctrl.text,
                      style: previewStyle.copyWith(
                        color: _ctrl.text.isEmpty
                            ? cs.onSurfaceVariant.withOpacity(0.4)
                            : _color,
                      ),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // ── Actions ──────────────────────────────────────────────────
              Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Annuler'),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: _confirm,
                  icon: const Icon(Icons.check_rounded, size: 18),
                  label: Text(widget.existing != null ? 'Modifier' : 'Insérer'),
                ),
              ]),
            ],
          ),
        ),
      ),
    );
  }

  InputDecoration _dropDeco() => InputDecoration(
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    isDense: true,
  );

  String? _fontFamilyStr(PdfFontFamilyName f) {
    switch (f) {
      case PdfFontFamilyName.times:
      case PdfFontFamilyName.georgia:   return 'serif';
      case PdfFontFamilyName.courier:   return 'monospace';
      default:                          return null;
    }
  }
}

class _LabeledWidget extends StatelessWidget {
  final String label;
  final Widget child;
  const _LabeledWidget({required this.label, required this.child});

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label,
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
      const SizedBox(height: 4),
      child,
    ]);
  }
}

class _StyleToggle extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;
  const _StyleToggle({
    required this.icon, required this.label,
    required this.active, required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Tooltip(
      message: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: active ? cs.primaryContainer : cs.surfaceContainerLow,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: active ? cs.primary : cs.outlineVariant,
              width: active ? 1.5 : 1,
            ),
          ),
          child: Icon(icon,
              size: 18,
              color: active ? cs.onPrimaryContainer : cs.onSurfaceVariant),
        ),
      ),
    );
  }
}
