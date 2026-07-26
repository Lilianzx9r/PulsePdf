import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import 'package:uuid/uuid.dart';

import '../models/pdf_document_model.dart';

/// Side panel that lists all layers, allows reordering, toggling, locking,
/// renaming, adding and deleting layers.
class LayerPanel extends StatefulWidget {
  final PdfDocumentModel doc;
  final void Function(String layerId) onActiveLayerChanged;
  final void Function() onLayersChanged;

  const LayerPanel({
    super.key,
    required this.doc,
    required this.onActiveLayerChanged,
    required this.onLayersChanged,
  });

  @override
  State<LayerPanel> createState() => _LayerPanelState();
}

class _LayerPanelState extends State<LayerPanel> {
  PdfDocumentModel get _doc => widget.doc;

  // ── Layer actions ──────────────────────────────────────────────────────────

  void _addLayer() async {
    final name = await _promptName(context, 'Nouveau calque', '');
    if (name == null || name.trim().isEmpty) return;
    final colors = [
      0xFF6750A4, 0xFF0277BD, 0xFF2E7D32,
      0xFFE65100, 0xFFC62828, 0xFF558B2F,
    ];
    final color = colors[_doc.layers.length % colors.length];
    final layer = PdfLayer(
      id: const Uuid().v4(),
      name: name.trim(),
      color: color,
      order: (_doc.layers.map((l) => l.order).fold(0, (a, b) => a > b ? a : b)) + 1,
    );
    // Defer the state update to the next frame. Calling setState() right
    // after `await showDialog(...)` resolves can race with Flutter's own
    // teardown of the dialog's Overlay entry, triggering a long-standing
    // framework assertion ("'_dependents.isEmpty': is not true", tied to
    // InheritedElement.debugDeactivated — see flutter/flutter#28366,
    // #114787, #79628, all reproduced via showDialog + Overlay). Waiting for
    // the post-frame callback lets that teardown fully complete first.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _doc.addLayer(layer);
        _doc.activeLayerId = layer.id;
      });
      widget.onLayersChanged();
    });
  }

  void _renameLayer(PdfLayer layer) async {
    final name = await _promptName(context, 'Renommer', layer.name);
    if (name == null || name.trim().isEmpty) return;
    // Same fix as _addLayer — defer past the dialog's Overlay teardown.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() =>
          _doc.updateLayer(layer.id, layer.copyWith(name: name.trim())));
      widget.onLayersChanged();
    });
  }

  void _toggleVisibility(PdfLayer layer) {
    setState(() => _doc.updateLayer(layer.id,
        layer.copyWith(isVisible: !layer.isVisible)));
    widget.onLayersChanged();
  }

  bool _allVisible() => _doc.layers.every((l) => l.isVisible);

  void _toggleAllVisibility() {
    final makeVisible = !_allVisible();
    setState(() {
      for (final layer in _doc.layers) {
        _doc.updateLayer(layer.id, layer.copyWith(isVisible: makeVisible));
      }
    });
    widget.onLayersChanged();
  }

  /// Moves a layer one step toward the top of the stack (higher z-order).
  void _moveUp(PdfLayer layer) {
    final list = _doc.orderedLayers; // topmost first
    final idx = list.indexWhere((l) => l.id == layer.id);
    if (idx <= 0) return; // already topmost
    setState(() => _doc.reorderLayers(idx, idx - 1));
    widget.onLayersChanged();
  }

  /// Moves a layer one step toward the bottom of the stack (lower z-order).
  void _moveDown(PdfLayer layer) {
    final list = _doc.orderedLayers;
    final idx = list.indexWhere((l) => l.id == layer.id);
    if (idx == -1 || idx >= list.length - 1) return; // already bottommost
    setState(() => _doc.reorderLayers(idx, idx + 2));
    widget.onLayersChanged();
  }

  void _toggleLock(PdfLayer layer) {
    setState(() => _doc.updateLayer(layer.id,
        layer.copyWith(isLocked: !layer.isLocked)));
    widget.onLayersChanged();
  }

  void _togglePrintable(PdfLayer layer) {
    setState(() => _doc.updateLayer(layer.id,
        layer.copyWith(isPrintable: !layer.isPrintable)));
    widget.onLayersChanged();
  }

  void _changeColor(PdfLayer layer) async {
    Color picked = Color(layer.color);
    await showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Couleur du calque'),
        content: SingleChildScrollView(
          child: ColorPicker(
            pickerColor: picked,
            onColorChanged: (c) => picked = c,
            enableAlpha: false,
            labelTypes: const [],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
          FilledButton(onPressed: () { Navigator.pop(context); }, child: const Text('OK')),
        ],
      ),
    );
    // Deferred — see the comment in _addLayer() for why.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _doc.updateLayer(layer.id, layer.copyWith(color: picked.value)));
      widget.onLayersChanged();
    });
  }

  void _deleteLayer(PdfLayer layer) async {
    final count = _doc.annotationsOnLayer(layer.id).length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        icon: const Icon(Icons.warning_amber_rounded, color: Colors.orange, size: 32),
        title: const Text('Supprimer le calque ?'),
        content: Text(
          count > 0
              ? 'Ce calque contient $count annotation(s).\n'
                'Elles seront déplacées vers "Calque 1".'
              : 'Ce calque est vide. Confirmer la suppression ?',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    // Deferred — see the comment in _addLayer() for why.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _doc.removeLayer(layer.id));
      widget.onLayersChanged();
    });
  }

  void _selectLayer(PdfLayer layer) {
    setState(() => _doc.activeLayerId = layer.id);
    widget.onActiveLayerChanged(layer.id);
  }

  void _reorder(int oldIndex, int newIndex) {
    setState(() => _doc.reorderLayers(oldIndex, newIndex));
    widget.onLayersChanged();
  }

  void _duplicateLayer(PdfLayer layer) async {
    final name = '${layer.name} (copie)';
    final newLayer = PdfLayer(
      id: const Uuid().v4(),
      name: name,
      color: layer.color,
      isVisible: layer.isVisible,
      isLocked: false,
      isPrintable: layer.isPrintable,
      order: layer.order + 1,
    );
    // Copy annotations
    final copies = _doc.annotationsOnLayer(layer.id).map((a) => a.copyWith(
      layerId: newLayer.id,
    )).toList();
    // Fix ids
    final freshCopies = copies.map((a) => PdfAnnotation(
      id: const Uuid().v4(),
      type: a.type,
      x: a.x + 0.01, y: a.y + 0.01,
      width: a.width, height: a.height,
      pageNumber: a.pageNumber,
      layerId: newLayer.id,
      text: a.text,
      fontFamilyName: a.fontFamilyName,
      fontSize: a.fontSize,
      isBold: a.isBold, isItalic: a.isItalic, isUnderline: a.isUnderline,
      color: a.color, strokeColor: a.strokeColor, strokeWidth: a.strokeWidth,
      isFilled: a.isFilled, opacity: a.opacity,
      stampType: a.stampType, stampLabel: a.stampLabel,
      imageData: a.imageData,
      rotation: a.rotation,
    )).toList();

    setState(() {
      _doc.addLayer(newLayer);
      _doc.annotations.addAll(freshCopies);
      _doc.activeLayerId = newLayer.id;
    });
    widget.onLayersChanged();
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final layers = _doc.orderedLayers; // topmost first in list

    return Container(
      width: 260,
      decoration: BoxDecoration(
        color: cs.surface,
        border: Border(left: BorderSide(color: cs.outlineVariant)),
        boxShadow: [BoxShadow(
          color: cs.shadow.withOpacity(0.08),
          blurRadius: 12, offset: const Offset(-4, 0),
        )],
      ),
      child: Column(children: [
        // ── Header ──────────────────────────────────────────────────────────
        Container(
          padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
          decoration: BoxDecoration(
            color: cs.surfaceContainerLow,
            border: Border(bottom: BorderSide(color: cs.outlineVariant)),
          ),
          child: Row(children: [
            Icon(Icons.layers_rounded, size: 18, color: cs.primary),
            const SizedBox(width: 8),
            Text('Calques',
                style: TextStyle(fontWeight: FontWeight.w700,
                    fontSize: 14, color: cs.onSurface)),
            const Spacer(),
            // Show/hide all toggle
            Tooltip(
              message: _allVisible() ? 'Tout masquer' : 'Tout afficher',
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: _toggleAllVisibility,
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Icon(
                    _allVisible()
                        ? Icons.visibility_rounded
                        : Icons.visibility_off_rounded,
                    size: 19,
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ),
            ),
            // Add layer button
            Tooltip(
              message: 'Ajouter un calque',
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: _addLayer,
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Icon(Icons.add_rounded, size: 20, color: cs.primary),
                ),
              ),
            ),
          ]),
        ),

        // ── Stats bar ───────────────────────────────────────────────────────
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          color: cs.surfaceContainerLow,
          child: Row(children: [
            Text('${layers.length} calque(s)',
                style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant)),
            const Spacer(),
            Text(
              '${_doc.annotations.length} annotation(s)',
              style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
            ),
          ]),
        ),

        // ── Reorderable layer list ───────────────────────────────────────────
        Expanded(
          child: ReorderableListView.builder(
            padding: const EdgeInsets.symmetric(vertical: 6),
            onReorder: _reorder,
            proxyDecorator: (child, _, anim) => Material(
              color: Colors.transparent,
              child: child,
            ),
            itemCount: layers.length,
            itemBuilder: (context, index) {
              final layer = layers[index];
              // NOTE: no .animate() wrapper here — combining flutter_animate's
              // AnimationController-based widgets with ReorderableListView's
              // internal drag-lift Overlay mechanism caused an intermittent
              // "'_dependents.isEmpty': is not true" assertion (InheritedWidget
              // dependents not cleaned up properly during the lift/drop cycle).
              // KeyedSubtree + ValueKey is still required and correct — only
              // the animation wrapper was removed.
              return KeyedSubtree(
                key: ValueKey(layer.id),
                child: _LayerTile(
                  layer: layer,
                  isActive: _doc.activeLayerId == layer.id,
                  annotationCount: _doc.annotationsOnLayer(layer.id).length,
                  canDelete: _doc.layers.length > 1,
                  isFirst: index == 0,
                  isLast: index == layers.length - 1,
                  onSelect: () => _selectLayer(layer),
                  onRename: () => _renameLayer(layer),
                  onToggleVisibility: () => _toggleVisibility(layer),
                  onToggleLock: () => _toggleLock(layer),
                  onTogglePrintable: () => _togglePrintable(layer),
                  onChangeColor: () => _changeColor(layer),
                  onDuplicate: () => _duplicateLayer(layer),
                  onDelete: () => _deleteLayer(layer),
                  onMoveUp: () => _moveUp(layer),
                  onMoveDown: () => _moveDown(layer),
                ),
              );
            },
          ),
        ),

        // ── Legend ──────────────────────────────────────────────────────────
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: cs.surfaceContainerLow,
            border: Border(top: BorderSide(color: cs.outlineVariant)),
          ),
          child: Column(children: [
            _LegendItem(Icons.visibility_rounded, 'Visible', cs.onSurfaceVariant),
            const SizedBox(height: 4),
            _LegendItem(Icons.lock_outline_rounded, 'Verrouillé', cs.onSurfaceVariant),
            const SizedBox(height: 4),
            _LegendItem(Icons.print_rounded, 'Imprimable', cs.onSurfaceVariant),
          ]),
        ),
      ]),
    );
  }

  Future<String?> _promptName(BuildContext context, String title, String initial) async {
    final ctrl = TextEditingController(text: initial);
    final result = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: InputDecoration(
            hintText: 'Nom du calque',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(context, ctrl.text),
              child: const Text('OK')),
        ],
      ),
    );
    ctrl.dispose();
    return result;
  }
}

class _LegendItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  const _LegendItem(this.icon, this.label, this.color);
  @override
  Widget build(BuildContext context) => Row(children: [
    Icon(icon, size: 12, color: color.withOpacity(0.6)),
    const SizedBox(width: 6),
    Text(label, style: TextStyle(fontSize: 10, color: color.withOpacity(0.6))),
  ]);
}

// ─────────────────────────────────────────────────────────────────────────────
// Layer tile
// ─────────────────────────────────────────────────────────────────────────────

class _LayerTile extends StatelessWidget {
  final PdfLayer layer;
  final bool isActive;
  final int annotationCount;
  final bool canDelete;
  final bool isFirst, isLast;
  final VoidCallback onSelect, onRename, onToggleVisibility,
      onToggleLock, onTogglePrintable, onChangeColor, onDuplicate, onDelete,
      onMoveUp, onMoveDown;

  const _LayerTile({
    super.key,
    required this.layer,
    required this.isActive,
    required this.annotationCount,
    required this.canDelete,
    required this.isFirst,
    required this.isLast,
    required this.onSelect,
    required this.onRename,
    required this.onToggleVisibility,
    required this.onToggleLock,
    required this.onTogglePrintable,
    required this.onChangeColor,
    required this.onDuplicate,
    required this.onDelete,
    required this.onMoveUp,
    required this.onMoveDown,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final layerColor = Color(layer.color);
    final isLocked = layer.isLocked;
    final isHidden = !layer.isVisible;

    return GestureDetector(
      onTap: onSelect,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: isActive
              ? layerColor.withOpacity(0.10)
              : cs.surfaceContainerLow,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isActive ? layerColor : cs.outlineVariant,
            width: isActive ? 2 : 1,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // ── Main row ────────────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 4, 4),
              child: Row(children: [
                // Drag handle
                Icon(Icons.drag_indicator_rounded,
                    size: 16,
                    color: cs.onSurfaceVariant.withOpacity(0.4)),
                const SizedBox(width: 4),

                // Color dot (tap to change color)
                GestureDetector(
                  onTap: onChangeColor,
                  child: Container(
                    width: 14, height: 14,
                    decoration: BoxDecoration(
                      color: layerColor,
                      shape: BoxShape.circle,
                      border: Border.all(
                          color: cs.outline.withOpacity(0.3), width: 1),
                    ),
                  ),
                ),
                const SizedBox(width: 8),

                // Name
                Expanded(
                  child: GestureDetector(
                    onDoubleTap: onRename,
                    child: Text(
                      layer.name,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                        color: isHidden
                            ? cs.onSurface.withOpacity(0.35)
                            : isActive ? layerColor : cs.onSurface,
                        decoration: isHidden ? TextDecoration.lineThrough : null,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),

                // Annotation count badge
                if (annotationCount > 0)
                  Container(
                    margin: const EdgeInsets.only(right: 4),
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      color: layerColor.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text('$annotationCount',
                        style: TextStyle(
                            fontSize: 10, color: layerColor,
                            fontWeight: FontWeight.w700)),
                  ),

                // Context menu
                PopupMenuButton<String>(
                  icon: Icon(Icons.more_vert_rounded,
                      size: 16, color: cs.onSurfaceVariant),
                  padding: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                  itemBuilder: (_) => [
                    _mi('rename',   Icons.edit_rounded,            'Renommer'),
                    _mi('color',    Icons.palette_outlined,         'Couleur…'),
                    _mi('dup',      Icons.copy_all_rounded,         'Dupliquer'),
                    const PopupMenuDivider(),
                    _mi('printable', Icons.print_rounded,
                        layer.isPrintable ? 'Non imprimable' : 'Imprimable'),
                    if (canDelete) ...[
                      const PopupMenuDivider(),
                      _mi('delete', Icons.delete_outline_rounded,
                          'Supprimer', danger: true),
                    ],
                  ],
                  onSelected: (v) {
                    if (v == 'rename')    onRename();
                    if (v == 'color')     onChangeColor();
                    if (v == 'dup')       onDuplicate();
                    if (v == 'printable') onTogglePrintable();
                    if (v == 'delete')    onDelete();
                  },
                ),
              ]),
            ),

            // ── Icon toggles row ─────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
              child: Row(children: [
                // Move up / down (explicit alternative to drag)
                _MoveButton(
                  icon: Icons.keyboard_arrow_up_rounded,
                  tooltip: 'Monter (vers l\'avant-plan)',
                  enabled: !isFirst,
                  onTap: onMoveUp,
                ),
                _MoveButton(
                  icon: Icons.keyboard_arrow_down_rounded,
                  tooltip: 'Descendre (vers l\'arrière-plan)',
                  enabled: !isLast,
                  onTap: onMoveDown,
                ),
                const SizedBox(width: 8),

                // Active layer indicator
                if (isActive)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: layerColor,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text('actif',
                        style: TextStyle(
                            fontSize: 9, color: Colors.white,
                            fontWeight: FontWeight.w700)),
                  )
                else
                  Text('double-clic: renommer',
                      style: TextStyle(
                          fontSize: 9,
                          color: cs.onSurfaceVariant.withOpacity(0.45))),

                const Spacer(),

                // Visibility toggle
                _IconToggle(
                  onIcon:  Icons.visibility_rounded,
                  offIcon: Icons.visibility_off_rounded,
                  active: layer.isVisible,
                  tooltip: layer.isVisible ? 'Masquer' : 'Afficher',
                  activeColor: layerColor,
                  onTap: onToggleVisibility,
                ),
                const SizedBox(width: 2),

                // Lock toggle
                _IconToggle(
                  onIcon:  Icons.lock_rounded,
                  offIcon: Icons.lock_open_rounded,
                  active: layer.isLocked,
                  tooltip: layer.isLocked ? 'Déverrouiller' : 'Verrouiller',
                  activeColor: Colors.orange,
                  onTap: onToggleLock,
                ),
                const SizedBox(width: 2),

                // Printable toggle
                _IconToggle(
                  onIcon:  Icons.print_rounded,
                  offIcon: Icons.print_disabled_rounded,
                  active: layer.isPrintable,
                  tooltip: layer.isPrintable ? 'Exclure de l\'impression' : 'Inclure dans l\'impression',
                  activeColor: Colors.teal,
                  onTap: onTogglePrintable,
                ),
              ]),
            ),
          ],
        ),
      ),
    );
  }

  PopupMenuItem<String> _mi(String value, IconData icon, String label,
      {bool danger = false}) =>
    PopupMenuItem(
      value: value,
      height: 38,
      child: Row(children: [
        Icon(icon, size: 16, color: danger ? Colors.red : null),
        const SizedBox(width: 8),
        Text(label, style: TextStyle(
            fontSize: 13, color: danger ? Colors.red : null)),
      ]),
    );
}

class _MoveButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool enabled;
  final VoidCallback onTap;

  const _MoveButton({
    required this.icon,
    required this.tooltip,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(6),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 1, vertical: 2),
          child: Icon(
            icon,
            size: 17,
            color: enabled
                ? cs.onSurfaceVariant
                : cs.onSurfaceVariant.withOpacity(0.2),
          ),
        ),
      ),
    );
  }
}

class _IconToggle extends StatelessWidget {
  final IconData onIcon, offIcon;
  final bool active;
  final String tooltip;
  final Color activeColor;
  final VoidCallback onTap;

  const _IconToggle({
    required this.onIcon, required this.offIcon,
    required this.active, required this.tooltip,
    required this.activeColor, required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Icon(
            active ? onIcon : offIcon,
            size: 15,
            color: active ? activeColor : cs.onSurfaceVariant.withOpacity(0.4),
          ),
        ),
      ),
    );
  }
}
