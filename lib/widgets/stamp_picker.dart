import 'package:flutter/material.dart';
import '../models/pdf_document_model.dart';

class StampPicker extends StatefulWidget {
  const StampPicker({super.key});

  @override
  State<StampPicker> createState() => _StampPickerState();
}

class _StampPickerState extends State<StampPicker> {
  final _customController = TextEditingController();

  final _stamps = [
    _StampDef(StampType.approved, 'APPROUVÉ', Icons.check_circle_outline,
        Colors.green),
    _StampDef(
        StampType.rejected, 'REFUSÉ', Icons.cancel_outlined, Colors.red),
    _StampDef(StampType.confidential, 'CONFIDENTIEL', Icons.lock_outline,
        Colors.red.shade900),
    _StampDef(
        StampType.draft, 'BROUILLON', Icons.edit_note_rounded, Colors.grey),
    _StampDef(StampType.urgent, 'URGENT', Icons.priority_high_rounded,
        Colors.orange),
    _StampDef(StampType.forReview, 'À RÉVISER',
        Icons.rate_review_outlined, Colors.blue),
  ];

  @override
  void dispose() {
    _customController.dispose();
    super.dispose();
  }

  void _select(StampType type, {String? label}) {
    Navigator.pop(context, {'type': type, 'label': label});
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return Container(
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: cs.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text('Choisir un tampon',
              style:
                  tt.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 16),

          // Grid of stamps
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              childAspectRatio: 2.2,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
            ),
            itemCount: _stamps.length,
            itemBuilder: (context, i) {
              final s = _stamps[i];
              return _StampTile(def: s, onTap: () => _select(s.type));
            },
          ),

          const SizedBox(height: 20),
          Divider(color: cs.outlineVariant),
          const SizedBox(height: 12),

          // Custom stamp
          Text('Tampon personnalisé',
              style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _customController,
                  decoration: InputDecoration(
                    hintText: 'Texte du tampon...',
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12)),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                  ),
                  textCapitalization: TextCapitalization.characters,
                ),
              ),
              const SizedBox(width: 10),
              FilledButton(
                onPressed: () {
                  final text = _customController.text.trim().toUpperCase();
                  if (text.isNotEmpty) {
                    _select(StampType.custom, label: text);
                  }
                },
                style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 14)),
                child: const Text('Utiliser'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StampDef {
  final StampType type;
  final String label;
  final IconData icon;
  final Color color;

  const _StampDef(this.type, this.label, this.icon, this.color);
}

class _StampTile extends StatelessWidget {
  final _StampDef def;
  final VoidCallback onTap;

  const _StampTile({required this.def, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(color: def.color, width: 2),
          borderRadius: BorderRadius.circular(10),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(def.icon, color: def.color, size: 16),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                def.label,
                style: TextStyle(
                  color: def.color,
                  fontWeight: FontWeight.w700,
                  fontSize: 10,
                  letterSpacing: 0.5,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
