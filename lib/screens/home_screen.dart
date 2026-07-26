import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../models/pdf_document_model.dart';
import '../services/recent_files_service.dart';
import 'conversion_screen.dart';
import 'viewer_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<RecentFile> _recentFiles = [];
  bool _loading = true;

  @override
  void initState() { super.initState(); _loadRecents(); }

  Future<void> _loadRecents() async {
    final files = await RecentFilesService.getRecentFiles();
    if (mounted) setState(() { _recentFiles = files; _loading = false; });
  }

  Future<void> _openFilePicker() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom, allowedExtensions: ['pdf'], allowMultiple: false,
    );
    if (result == null || result.files.isEmpty) return;
    final f = result.files.first;
    if (f.path == null) return;
    _openPdf(f.path!, p.basename(f.path!));
  }

  void _openPdf(String path, String name) async {
    final recent = RecentFile(
      id: const Uuid().v4(), path: path, name: name,
      lastOpened: DateTime.now(),
    );
    await RecentFilesService.addFile(recent);
    if (!mounted) return;
    await Navigator.push(context, MaterialPageRoute(
      builder: (_) => ViewerScreen(
        docModel: PdfDocumentModel(id: recent.id, filePath: path, fileName: name),
      ),
    ));
    _loadRecents();
  }

  void _openConversion() {
    Navigator.push(context, MaterialPageRoute(
      builder: (_) => const ConversionScreen(),
    ));
  }

  Future<void> _removeRecent(String id) async {
    await RecentFilesService.removeFile(id);
    _loadRecents();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: cs.surface,
      body: SafeArea(
        child: CustomScrollView(slivers: [

          // ── App bar ────────────────────────────────────────────────────────
          SliverAppBar.large(
            title: Row(children: [
              Container(
                width: 40, height: 40,
                decoration: BoxDecoration(
                  color: cs.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.picture_as_pdf_rounded,
                    color: cs.onPrimaryContainer, size: 22),
              ),
              const SizedBox(width: 12),
              Text('PulsePDF',
                  style: tt.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w700, color: cs.onSurface)),
            ]),
            actions: [
              if (_recentFiles.isNotEmpty)
                IconButton(
                  icon: const Icon(Icons.delete_sweep_outlined),
                  tooltip: "Effacer l'historique",
                  onPressed: () async {
                    await RecentFilesService.clearAll();
                    _loadRecents();
                  },
                ),
              const SizedBox(width: 8),
            ],
          ),

          // ── Action cards ───────────────────────────────────────────────────
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            sliver: SliverToBoxAdapter(
              child: Column(children: [
                // Open PDF
                _ActionCard(
                  icon: Icons.upload_file_rounded,
                  title: 'Ouvrir un PDF',
                  subtitle: 'Visualiser, éditer, annoter, signer',
                  color: cs.primaryContainer,
                  iconColor: cs.onPrimaryContainer,
                  onTap: _openFilePicker,
                ).animate().fadeIn(duration: 350.ms).slideY(begin: 0.15, end: 0),

                const SizedBox(height: 10),

                // Conversion row
                Row(children: [
                  Expanded(
                    child: _ActionCard(
                      icon: Icons.transform_rounded,
                      title: 'Convertir → PDF',
                      subtitle: 'TXT, HTML, DOCX, images…',
                      color: cs.tertiaryContainer,
                      iconColor: cs.onTertiaryContainer,
                      compact: true,
                      onTap: () => Navigator.push(context, MaterialPageRoute(
                          builder: (_) => const ConversionScreen())),
                    ).animate(delay: 80.ms).fadeIn(duration: 350.ms).slideY(begin: 0.15, end: 0),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _ActionCard(
                      icon: Icons.file_download_rounded,
                      title: 'PDF → Export',
                      subtitle: 'Word (.docx), Texte (.txt)',
                      color: cs.secondaryContainer,
                      iconColor: cs.onSecondaryContainer,
                      compact: true,
                      onTap: () => Navigator.push(context, MaterialPageRoute(
                          builder: (_) => const ConversionScreen(
                              sourcePdfPath: null))),
                    ).animate(delay: 120.ms).fadeIn(duration: 350.ms).slideY(begin: 0.15, end: 0),
                  ),
                ]),
              ]),
            ),
          ),

          // ── Recents header ─────────────────────────────────────────────────
          if (_recentFiles.isNotEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 10),
              sliver: SliverToBoxAdapter(
                child: Text('Récents',
                    style: tt.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: cs.onSurfaceVariant)),
              ),
            ),

          // ── Recents list ───────────────────────────────────────────────────
          if (_loading)
            const SliverFillRemaining(
                child: Center(child: CircularProgressIndicator()))
          else if (_recentFiles.isEmpty)
            SliverFillRemaining(child: _EmptyState(onOpen: _openFilePicker))
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
              sliver: SliverList.separated(
                itemCount: _recentFiles.length,
                separatorBuilder: (_, __) => const SizedBox(height: 4),
                itemBuilder: (context, i) {
                  final file = _recentFiles[i];
                  return _RecentTile(
                    file: file,
                    onTap: () => _openPdf(file.path, file.name),
                    onDelete: () => _removeRecent(file.id),
                    onExport: () => Navigator.push(context, MaterialPageRoute(
                      builder: (_) => ConversionScreen(
                          sourcePdfPath: file.path, sourcePdfName: file.name),
                    )),
                  )
                      .animate(delay: (i * 35).ms)
                      .fadeIn(duration: 280.ms)
                      .slideX(begin: 0.08, end: 0);
                },
              ),
            ),
        ]),
      ),
    );
  }
}

// ── Action Card ───────────────────────────────────────────────────────────────

class _ActionCard extends StatelessWidget {
  final IconData icon;
  final String title, subtitle;
  final Color color, iconColor;
  final VoidCallback onTap;
  final bool compact;

  const _ActionCard({
    required this.icon, required this.title, required this.subtitle,
    required this.color, required this.iconColor, required this.onTap,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.all(compact ? 16 : 22),
          child: compact
              ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(icon, color: iconColor, size: 28),
                  const SizedBox(height: 10),
                  Text(title,
                      style: tt.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700, color: iconColor)),
                  const SizedBox(height: 3),
                  Text(subtitle,
                      style: tt.bodySmall?.copyWith(
                          color: iconColor.withOpacity(0.75))),
                ])
              : Row(children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: iconColor.withOpacity(0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(icon, color: iconColor, size: 30),
                  ),
                  const SizedBox(width: 16),
                  Expanded(child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: tt.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700, color: iconColor)),
                      const SizedBox(height: 4),
                      Text(subtitle,
                          style: tt.bodyMedium?.copyWith(
                              color: iconColor.withOpacity(0.75))),
                    ],
                  )),
                  Icon(Icons.chevron_right_rounded,
                      color: iconColor.withOpacity(0.5)),
                ]),
        ),
      ),
    );
  }
}

// ── Recent Tile ───────────────────────────────────────────────────────────────

class _RecentTile extends StatelessWidget {
  final RecentFile file;
  final VoidCallback onTap, onDelete, onExport;
  const _RecentTile({
    required this.file, required this.onTap,
    required this.onDelete, required this.onExport,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final exists = File(file.path).existsSync();
    final fmt = DateFormat('dd MMM yyyy – HH:mm', 'fr_FR');

    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(14, 4, 6, 4),
        leading: Container(
          width: 42, height: 42,
          decoration: BoxDecoration(
            color: exists ? cs.secondaryContainer : cs.errorContainer.withOpacity(0.3),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(Icons.picture_as_pdf_rounded,
              color: exists ? cs.onSecondaryContainer : cs.error, size: 20),
        ),
        title: Text(file.name,
            style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 14),
            maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          exists ? fmt.format(file.lastOpened) : 'Fichier introuvable',
          style: TextStyle(
              fontSize: 11,
              color: exists ? cs.onSurfaceVariant : cs.error),
        ),
        trailing: PopupMenuButton<String>(
          icon: Icon(Icons.more_vert_rounded,
              size: 20, color: cs.onSurfaceVariant),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          itemBuilder: (_) => [
            if (exists) ...[
              _menuItem('open',   Icons.open_in_new_rounded,       'Ouvrir'),
              _menuItem('export', Icons.file_download_rounded,     'Exporter…'),
            ],
            _menuItem('remove', Icons.delete_outline_rounded, 'Retirer', danger: true),
          ],
          onSelected: (v) {
            if (v == 'open')   onTap();
            if (v == 'export') onExport();
            if (v == 'remove') onDelete();
          },
        ),
        onTap: exists ? onTap : null,
      ),
    );
  }

  PopupMenuItem<String> _menuItem(String value, IconData icon, String label,
      {bool danger = false}) =>
    PopupMenuItem(
      value: value,
      child: Row(children: [
        Icon(icon, size: 18, color: danger ? Colors.red : null),
        const SizedBox(width: 10),
        Text(label, style: TextStyle(color: danger ? Colors.red : null)),
      ]),
    );
}

// ── Empty state ───────────────────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  final VoidCallback onOpen;
  const _EmptyState({required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      Icon(Icons.folder_open_rounded, size: 64, color: cs.outlineVariant),
      const SizedBox(height: 16),
      Text('Aucun fichier récent',
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(color: cs.onSurfaceVariant)),
      const SizedBox(height: 8),
      Text('Ouvrez un PDF pour commencer',
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: cs.outline)),
      const SizedBox(height: 24),
      FilledButton.icon(
        onPressed: onOpen,
        icon: const Icon(Icons.upload_file_rounded),
        label: const Text('Ouvrir un PDF'),
      ),
    ]);
  }
}
