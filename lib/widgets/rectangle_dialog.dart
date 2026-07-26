import 'package:flutter/material.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';

/// Dialog to configure a rectangle annotation (filled or outline).
class RectangleDialog extends StatefulWidget {
  const RectangleDialog({super.key});

  @override
  State<RectangleDialog> createState() => _RectangleDialogState();
}

class _RectangleDialogState extends State<RectangleDialog>
    with SingleTickerProviderStateMixin {
  bool _isFilled = false;
  Color _fillColor   = const Color(0xFFFFEB3B); // yellow
  Color _strokeColor = Colors.black;
  double _strokeWidth = 2.0;
  double _opacity = 1.0;
  late TabController _tabs;

  static const _presets = [
    Color(0xFFFFEB3B), Color(0xFF4FC3F7), Color(0xFF81C784),
    Color(0xFFFF8A65), Color(0xFFCE93D8), Color(0xFFFFFFFF),
    Color(0xFFEF9A9A), Color(0xFF90CAF9),
  ];

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() { _tabs.dispose(); super.dispose(); }

  void _confirm() {
    Navigator.pop(context, {
      'isFilled':    _isFilled,
      'fillColor':   _fillColor.value,
      'strokeColor': _strokeColor.value,
      'strokeWidth': _strokeWidth,
      'opacity':     _opacity,
    });
  }

  Future<void> _pickColor(bool isFill) async {
    Color picked = isFill ? _fillColor : _strokeColor;
    await showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(isFill ? 'Couleur de remplissage' : 'Couleur du contour'),
        content: SingleChildScrollView(
          child: ColorPicker(
            pickerColor: picked,
            onColorChanged: (c) => picked = c,
            enableAlpha: true,
            labelTypes: const [],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
          FilledButton(onPressed: () {
            setState(() { if (isFill) _fillColor = picked; else _strokeColor = picked; });
            Navigator.pop(context);
          }, child: const Text('OK')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Title ──────────────────────────────────────────────────────
              Row(children: [
                Icon(Icons.rectangle_outlined, color: cs.primary),
                const SizedBox(width: 10),
                Text('Insérer un rectangle',
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700)),
              ]),
              const SizedBox(height: 16),

              // ── Fill / Outline toggle ──────────────────────────────────────
              Row(children: [
                const Text('Type : ', style: TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(width: 8),
                SegmentedButton<bool>(
                  selected: {_isFilled},
                  onSelectionChanged: (s) => setState(() => _isFilled = s.first),
                  segments: const [
                    ButtonSegment(
                      value: false,
                      icon: Icon(Icons.crop_square_rounded, size: 18),
                      label: Text('Contour'),
                    ),
                    ButtonSegment(
                      value: true,
                      icon: Icon(Icons.square_rounded, size: 18),
                      label: Text('Plein'),
                    ),
                  ],
                ),
              ]),
              const SizedBox(height: 20),

              // ── Fill color (only when filled) ──────────────────────────────
              if (_isFilled) ...[
                const Text('Couleur de remplissage',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                const SizedBox(height: 8),
                _ColorRow(
                  current: _fillColor,
                  presets: _presets,
                  onPreset: (c) => setState(() => _fillColor = c),
                  onCustom: () => _pickColor(true),
                ),
                const SizedBox(height: 16),
              ],

              // ── Stroke color ───────────────────────────────────────────────
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Couleur du contour',
                            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                        const SizedBox(height: 8),
                        _ColorRow(
                          current: _strokeColor,
                          presets: const [
                            Colors.black, Colors.white, Color(0xFF1A237E),
                            Color(0xFFB71C1C), Color(0xFF1B5E20), Color(0xFF4A148C),
                          ],
                          onPreset: (c) => setState(() => _strokeColor = c),
                          onCustom: () => _pickColor(false),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  // Stroke width
                  SizedBox(
                    width: 110,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Épaisseur',
                            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                        const SizedBox(height: 8),
                        Row(children: [
                          Expanded(
                            child: Slider(
                              value: _strokeWidth,
                              min: 0,
                              max: 16,
                              divisions: 16,
                              label: _strokeWidth == 0
                                  ? 'Aucun'
                                  : '${_strokeWidth.toStringAsFixed(0)} pt',
                              onChanged: (v) => setState(() => _strokeWidth = v),
                            ),
                          ),
                        ]),
                        Center(
                          child: Text(
                            _strokeWidth == 0
                                ? 'Aucun contour'
                                : '${_strokeWidth.toStringAsFixed(0)} pt',
                            style: TextStyle(
                                fontSize: 11, color: cs.onSurfaceVariant),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // ── Opacity ────────────────────────────────────────────────────
              Row(children: [
                const Text('Opacité : ',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                Expanded(
                  child: Slider(
                    value: _opacity,
                    min: 0.05,
                    max: 1.0,
                    divisions: 19,
                    label: '${(_opacity * 100).round()}%',
                    onChanged: (v) => setState(() => _opacity = v),
                  ),
                ),
                SizedBox(
                  width: 36,
                  child: Text('${(_opacity * 100).round()}%',
                      style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                ),
              ]),
              const SizedBox(height: 16),

              // ── Live preview ───────────────────────────────────────────────
              Center(
                child: Container(
                  width: 160, height: 80,
                  decoration: BoxDecoration(
                    color: _isFilled ? _fillColor.withOpacity(_opacity) : Colors.transparent,
                    border: _strokeWidth > 0
                        ? Border.all(
                            color: _strokeColor.withOpacity(_opacity),
                            width: _strokeWidth.clamp(0.5, 12),
                          )
                        : null,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // ── Actions ────────────────────────────────────────────────────
              Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Annuler')),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: _confirm,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Insérer'),
                ),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}

class _ColorRow extends StatelessWidget {
  final Color current;
  final List<Color> presets;
  final void Function(Color) onPreset;
  final VoidCallback onCustom;

  const _ColorRow({
    required this.current,
    required this.presets,
    required this.onPreset,
    required this.onCustom,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Wrap(spacing: 6, runSpacing: 6, children: [
      ...presets.map((c) => GestureDetector(
        onTap: () => onPreset(c),
        child: Container(
          width: 26, height: 26,
          decoration: BoxDecoration(
            color: c,
            shape: BoxShape.circle,
            border: Border.all(
              color: current.value == c.value ? cs.primary : cs.outlineVariant,
              width: current.value == c.value ? 2.5 : 1,
            ),
          ),
        ),
      )),
      GestureDetector(
        onTap: onCustom,
        child: Container(
          width: 26, height: 26,
          decoration: BoxDecoration(
            gradient: const SweepGradient(colors: [
              Colors.red, Colors.yellow, Colors.green,
              Colors.cyan, Colors.blue, Colors.purple, Colors.red,
            ]),
            shape: BoxShape.circle,
            border: Border.all(color: cs.outline),
          ),
          child: const Icon(Icons.add_rounded, color: Colors.white, size: 14),
        ),
      ),
    ]);
  }
}
