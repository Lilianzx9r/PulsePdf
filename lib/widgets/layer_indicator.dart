import 'package:flutter/material.dart';
import '../models/pdf_document_model.dart';

/// Compact active-layer chip shown above the PDF viewer.
/// Tapping the chip body opens the full layer panel; tapping one of the
/// small dots toggles that layer's visibility directly, without opening
/// the panel.
class LayerIndicator extends StatelessWidget {
  final PdfDocumentModel doc;
  final VoidCallback onOpenPanel;
  final void Function(String layerId)? onToggleLayerVisibility;

  const LayerIndicator({
    super.key,
    required this.doc,
    required this.onOpenPanel,
    this.onToggleLayerVisibility,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final active = doc.activeLayer;
    final layerColor = Color(active.color);
    final others = doc.orderedLayers.where((l) => l.id != active.id).take(4).toList();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      decoration: BoxDecoration(
        color: cs.surface.withOpacity(0.92),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: layerColor.withOpacity(0.6), width: 1.5),
        boxShadow: [BoxShadow(
          color: cs.shadow.withOpacity(0.10),
          blurRadius: 8, offset: const Offset(0, 2),
        )],
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        // ── Active layer chip (opens panel) ────────────────────────────────
        InkWell(
          onTap: onOpenPanel,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.layers_rounded, size: 14, color: layerColor),
              const SizedBox(width: 5),
              Text(active.name,
                  style: TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w600, color: layerColor)),
              if (active.isLocked) ...[
                const SizedBox(width: 4),
                const Icon(Icons.lock_rounded, size: 11, color: Colors.orange),
              ],
              if (!active.isVisible) ...[
                const SizedBox(width: 4),
                Icon(Icons.visibility_off_rounded,
                    size: 11, color: cs.onSurfaceVariant),
              ],
              const SizedBox(width: 4),
              Icon(Icons.chevron_right_rounded,
                  size: 14, color: cs.onSurfaceVariant.withOpacity(0.5)),
            ]),
          ),
        ),

        // ── Other-layers dots (each independently toggleable) ───────────────
        if (others.isNotEmpty) ...[
          Container(
            width: 1, height: 16,
            margin: const EdgeInsets.symmetric(horizontal: 4),
            color: cs.outlineVariant,
          ),
          ...others.map((l) => _LayerDot(
                layer: l,
                onTap: onToggleLayerVisibility == null
                    ? null
                    : () => onToggleLayerVisibility!(l.id),
              )),
        ],
      ]),
    );
  }
}

class _LayerDot extends StatelessWidget {
  final PdfLayer layer;
  final VoidCallback? onTap;
  const _LayerDot({required this.layer, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = Color(layer.color);

    return Tooltip(
      message: '${layer.name} — ${layer.isVisible ? "masquer" : "afficher"}',
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2.5, vertical: 4),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: 11, height: 11,
                decoration: BoxDecoration(
                  color: color.withOpacity(layer.isVisible ? 0.85 : 0.18),
                  shape: BoxShape.circle,
                  border: Border.all(
                      color: cs.outline.withOpacity(0.35), width: 0.6),
                ),
              ),
              if (!layer.isVisible)
                Icon(Icons.close_rounded,
                    size: 8, color: cs.onSurfaceVariant.withOpacity(0.7)),
            ],
          ),
        ),
      ),
    );
  }
}
