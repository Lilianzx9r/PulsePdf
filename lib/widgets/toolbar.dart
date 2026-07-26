import 'package:flutter/material.dart';
import '../screens/viewer_screen.dart';

class EditorToolbar extends StatelessWidget {
  final EditorTool activeTool;
  final void Function(EditorTool) onToolSelected;
  final VoidCallback onOpenPageManager;

  const EditorToolbar({
    super.key,
    required this.activeTool,
    required this.onToolSelected,
    required this.onOpenPageManager,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Container(
      width: 68,
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        border: Border(left: BorderSide(color: cs.outlineVariant, width: 1)),
      ),
      child: SingleChildScrollView(
        child: Column(children: [
          const SizedBox(height: 8),

          // ── Sélection ─────────────────────────────────────────────────────
          _Label('Sélect.'),
          _Btn(Icons.near_me_rounded, 'Sélect.',
              EditorTool.select, activeTool, onToolSelected),

          _Div(),

          // ── Annoter ───────────────────────────────────────────────────────
          _Label('Annoter'),
          _Btn(Icons.text_fields_rounded, 'Texte',
              EditorTool.text, activeTool, onToolSelected),
          _Btn(Icons.highlight_rounded, 'Surligneur',
              EditorTool.highlight, activeTool, onToolSelected),
          _Btn(Icons.local_offer_outlined, 'Tampon',
              EditorTool.stamp, activeTool, onToolSelected),

          _Div(),

          // ── Formes ────────────────────────────────────────────────────────
          _Label('Formes'),
          _Btn(Icons.crop_square_rounded, 'Rectangle',
              EditorTool.rectangle, activeTool, onToolSelected),

          _Div(),

          // ── Pages ─────────────────────────────────────────────────────────
          _Label('Pages'),
          _Btn(Icons.horizontal_split_rounded, 'Saut pg.',
              EditorTool.pageBreak, activeTool, onToolSelected),
          _ActBtn(Icons.dashboard_customize_rounded, 'Gérer', onOpenPageManager,
              color: Theme.of(context).colorScheme.tertiary),

          _Div(),

          // ── Signer ────────────────────────────────────────────────────────
          _Label('Signer'),
          _Btn(Icons.draw_outlined, 'Signature',
              EditorTool.signature, activeTool, onToolSelected),
          _Btn(Icons.brush_outlined, 'Dessin',
              EditorTool.freehand, activeTool, onToolSelected),

          const SizedBox(height: 8),

          // ── Cancel active tool ─────────────────────────────────────────────
          if (activeTool != EditorTool.none)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _Btn(Icons.close_rounded, 'Annuler',
                  EditorTool.none, activeTool,
                  (_) => onToolSelected(EditorTool.none),
                  color: Theme.of(context).colorScheme.error),
            ),
        ]),
      ),
    );
  }
}

// ── Section label ─────────────────────────────────────────────────────────────

class _Label extends StatelessWidget {
  final String text;
  const _Label(this.text);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 5, bottom: 1),
    child: Text(
      text.toUpperCase(),
      style: TextStyle(
        fontSize: 7.5, fontWeight: FontWeight.w700, letterSpacing: 0.8,
        color: Theme.of(context).colorScheme.onSurfaceVariant.withOpacity(0.5),
      ),
    ),
  );
}

class _Div extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    child: Divider(
        height: 1, color: Theme.of(context).colorScheme.outlineVariant),
  );
}

// ── Tool button (toggleable) ──────────────────────────────────────────────────

class _Btn extends StatelessWidget {
  final IconData icon;
  final String label;
  final EditorTool tool;
  final EditorTool active;
  final void Function(EditorTool) onTap;
  final Color? color;

  const _Btn(this.icon, this.label, this.tool, this.active, this.onTap,
      {this.color});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isActive = active == tool && tool != EditorTool.none;
    final c = color ?? cs.primary;

    return Tooltip(
      message: label,
      preferBelow: false,
      child: InkWell(
        onTap: () => onTap(tool),
        borderRadius: BorderRadius.circular(12),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          margin: const EdgeInsets.symmetric(vertical: 2, horizontal: 5),
          padding: const EdgeInsets.symmetric(vertical: 7),
          decoration: BoxDecoration(
            color: isActive ? c.withOpacity(0.14) : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: isActive ? Border.all(color: c, width: 1.5) : null,
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, color: isActive ? c : cs.onSurfaceVariant, size: 20),
            const SizedBox(height: 2),
            Text(label,
                style: TextStyle(
                  fontSize: 8,
                  color: isActive ? c : cs.onSurfaceVariant,
                  fontWeight: isActive ? FontWeight.w700 : FontWeight.normal,
                ),
                textAlign: TextAlign.center),
          ]),
        ),
      ),
    );
  }
}

// ── Action button (non-toggleable) ───────────────────────────────────────────

class _ActBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;
  const _ActBtn(this.icon, this.label, this.onTap, {this.color});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final c = color ?? cs.primary;
    return Tooltip(
      message: label,
      preferBelow: false,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 2, horizontal: 5),
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, color: c, size: 20),
            const SizedBox(height: 2),
            Text(label,
                style: TextStyle(
                    fontSize: 8, color: c, fontWeight: FontWeight.w600),
                textAlign: TextAlign.center),
          ]),
        ),
      ),
    );
  }
}
