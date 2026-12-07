import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:zhot/core/theme/zhot_colors.dart';
import 'package:zhot/core/utils/responsive.dart';
import 'package:zhot/data/models/screenshot_record.dart';
import 'package:zhot/data/models/study_pack.dart';
import 'package:zhot/features/detail/screenshot_detail_screen.dart';
import 'package:zhot/state/zhot_controller.dart';
import 'package:zhot/widgets/screenshot_thumbnail.dart';
import 'package:zhot/widgets/zhot_shared_widgets.dart';

class StudyPackDetailScreen extends StatefulWidget {
  const StudyPackDetailScreen({
    super.key,
    required this.packId,
  });

  final String packId;

  @override
  State<StudyPackDetailScreen> createState() => _StudyPackDetailScreenState();
}

class _StudyPackDetailScreenState extends State<StudyPackDetailScreen> {
  int _activeTab = 0; // 0 = Short Notes, 1 = Board Photos
  bool _isExportingPdf = false;
  late final TextEditingController _customNotesController;
  bool _notesLoaded = false;

  @override
  void initState() {
    super.initState();
    _customNotesController = TextEditingController();
  }

  @override
  void dispose() {
    _customNotesController.dispose();
    super.dispose();
  }

  Future<void> _exportPdf() async {
    if (_isExportingPdf) return;
    setState(() => _isExportingPdf = true);
    try {
      await context.read<ZhotController>().exportStudyPackPdf(widget.packId);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not export Study PDF')),
        );
      }
    } finally {
      if (mounted) setState(() => _isExportingPdf = false);
    }
  }

  Future<void> _copyShortNotes(
    StudyPack pack,
    ShortNotesSummary summary,
  ) async {
    final text = summary.toPlainText(title: pack.title, subject: pack.subject);
    if (text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('Short notes copied to clipboard')),
      );
  }

  Future<void> _showEditMetaDialog(StudyPack pack) async {
    final palette = context.palette;
    final titleCtrl = TextEditingController(text: pack.title);
    final subjectCtrl = TextEditingController(text: pack.subject);

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: palette.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Text('Rename Lecture Pack'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleCtrl,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Pack Title'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: subjectCtrl,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Subject (e.g. DBMS, Physics, Math)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (saved == true && mounted) {
      final newTitle = titleCtrl.text.trim();
      final newSubject = subjectCtrl.text.trim();
      if (newTitle.isNotEmpty) {
        context.read<ZhotController>().updateStudyPackMeta(
              packId: pack.packId,
              title: newTitle,
              subject: newSubject.isEmpty ? 'General' : newSubject,
            );
      }
    }

    titleCtrl.dispose();
    subjectCtrl.dispose();
  }

  void _saveCustomNotes() {
    context.read<ZhotController>().updateStudyPackNotes(
          packId: widget.packId,
          customNotes: _customNotesController.text.trim(),
        );
    FocusScope.of(context).unfocus();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Personal notes saved')));
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final controller = context.watch<ZhotController>();
    final pack = controller.getStudyPackById(widget.packId);

    if (pack == null) {
      return Scaffold(
        backgroundColor: palette.canvas,
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(LucideIcons.arrowLeft, size: 20),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
        body: const Center(child: Text('Study pack not found')),
      );
    }

    if (!_notesLoaded) {
      _notesLoaded = true;
      _customNotesController.text = pack.customNotes;
    }

    final pages = controller.getStudyPackPages(pack.packId);
    final summary = controller.generateShortNotes(pack.packId);
    final dateLabel = DateFormat('MMM d, yyyy • h:mm a').format(pack.createdAt);

    return Scaffold(
      backgroundColor: palette.canvas,
      appBar: AppBar(
        backgroundColor: palette.canvas,
        leading: IconButton(
          icon: const Icon(LucideIcons.arrowLeft, size: 20),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              pack.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.titleMedium,
            ),
            Text(
              '${pack.subject} • $dateLabel',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodySmall?.copyWith(fontSize: 11.5),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Rename or change subject',
            icon: const Icon(LucideIcons.pencil, size: 18),
            onPressed: () => _showEditMetaDialog(pack),
          ),
          IconButton(
            tooltip: 'Export Study PDF',
            icon: _isExportingPdf
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: palette.textPrimary,
                    ),
                  )
                : const Icon(LucideIcons.fileDown, size: 19),
            onPressed: _isExportingPdf ? null : _exportPdf,
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        top: false,
        child: ZhotResponsiveBody(
          builder: (context, width, pad) {
            final gridCols = ZhotResponsive.screenshotGridColumns(width);

            return Column(
              children: [
                // Clean 2-Segment Tab Bar
                Padding(
                  padding: EdgeInsets.fromLTRB(pad, 6, pad, 14),
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: palette.cardSubtle,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: _SegmentButton(
                            label: 'Short Notes',
                            icon: LucideIcons.bookOpenText,
                            active: _activeTab == 0,
                            onTap: () => setState(() => _activeTab = 0),
                          ),
                        ),
                        Expanded(
                          child: _SegmentButton(
                            label: 'Board Photos (${pages.length})',
                            icon: LucideIcons.images,
                            active: _activeTab == 1,
                            onTap: () => setState(() => _activeTab = 1),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // Tab Content
                Expanded(
                  child: _activeTab == 0
                      ? _ShortNotesTab(
                          pack: pack,
                          summary: summary,
                          pad: pad,
                          customNotesController: _customNotesController,
                          isExportingPdf: _isExportingPdf,
                          onSaveNotes: _saveCustomNotes,
                          onCopyNotes: () => _copyShortNotes(pack, summary),
                          onExportPdf: _exportPdf,
                        )
                      : _BoardPhotosTab(
                          pages: pages,
                          pad: pad,
                          gridCols: gridCols,
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _SegmentButton extends StatelessWidget {
  const _SegmentButton({
    required this.label,
    required this.icon,
    required this.active,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return Material(
      color: active ? palette.obsidian : Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: active ? palette.textOnObsidian : palette.textSecondary,
              ),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.labelMedium?.copyWith(
                    color:
                        active ? palette.textOnObsidian : palette.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ShortNotesTab extends StatelessWidget {
  const _ShortNotesTab({
    required this.pack,
    required this.summary,
    required this.pad,
    required this.customNotesController,
    required this.isExportingPdf,
    required this.onSaveNotes,
    required this.onCopyNotes,
    required this.onExportPdf,
  });

  final StudyPack pack;
  final ShortNotesSummary summary;
  final double pad;
  final TextEditingController customNotesController;
  final bool isExportingPdf;
  final VoidCallback onSaveNotes;
  final VoidCallback onCopyNotes;
  final VoidCallback onExportPdf;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return ListView(
      padding: EdgeInsets.fromLTRB(pad, 0, pad, 28),
      children: [
        // Quick Action Bar
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                onPressed: isExportingPdf ? null : onExportPdf,
                icon: isExportingPdf
                    ? SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: palette.textOnObsidian,
                        ),
                      )
                    : const Icon(LucideIcons.fileDown, size: 17),
                label: Text(isExportingPdf ? 'Building PDF...' : 'Export PDF'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: summary.isEmpty ? null : onCopyNotes,
                icon: const Icon(LucideIcons.copy, size: 17),
                label: const Text('Copy Notes'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        if (summary.isEmpty)
          ZhotSoftCard(
            borderRadius: 20,
            padding: const EdgeInsets.all(20),
            child: const ZhotEmptyState(
              icon: LucideIcons.bookOpen,
              title: 'Sparse board text detected',
              subtitle:
                  'Some hand-drawn diagrams have minimal OCR text. View the original photos in the Board Photos tab or add your own summary below.',
            ),
          )
        else ...[
          if (summary.definitions.isNotEmpty) ...[
            const ZhotSectionHeader(
              title: 'Definitions & Formulas',
              trailing: 'Auto-extracted',
            ),
            const SizedBox(height: 10),
            ZhotSoftCard(
              borderRadius: 20,
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (int i = 0; i < summary.definitions.length; i++) ...[
                    _BulletLine(text: summary.definitions[i]),
                    if (i < summary.definitions.length - 1)
                      const SizedBox(height: 10),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 18),
          ],
          if (summary.bulletPoints.isNotEmpty) ...[
            ZhotSectionHeader(
              title: 'Revision Points',
              trailing: '${summary.bulletPoints.length} points',
            ),
            const SizedBox(height: 10),
            ZhotSoftCard(
              borderRadius: 20,
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (int i = 0; i < summary.bulletPoints.length; i++) ...[
                    _BulletLine(text: summary.bulletPoints[i]),
                    if (i < summary.bulletPoints.length - 1)
                      const SizedBox(height: 10),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 18),
          ],
          if (summary.keyTerms.isNotEmpty) ...[
            ZhotSectionHeader(
              title: 'Key Terms',
              trailing: '${summary.keyTerms.length} terms',
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: summary.keyTerms
                  .map(
                    (term) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: palette.card,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: palette.border),
                      ),
                      child: Text(
                        term,
                        style: textTheme.labelMedium?.copyWith(
                          color: palette.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  )
                  .toList(growable: false),
            ),
            const SizedBox(height: 20),
          ],
        ],

        // Editable Personal Notes Card
        const ZhotSectionHeader(
          title: 'My Revision Note',
          trailing: 'Saved locally',
        ),
        const SizedBox(height: 10),
        ZhotSoftCard(
          borderRadius: 20,
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: customNotesController,
                maxLines: 4,
                minLines: 3,
                decoration: const InputDecoration(
                  hintText:
                      'Add exam tips, formulas, or extra lecture notes here...',
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                  contentPadding: EdgeInsets.all(4),
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: OutlinedButton.icon(
                  onPressed: onSaveNotes,
                  icon: const Icon(LucideIcons.check, size: 16),
                  label: const Text('Save Note'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _BulletLine extends StatelessWidget {
  const _BulletLine({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 7),
          child: Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(
              color: palette.accentSlate,
              shape: BoxShape.circle,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: SelectableText(
            text,
            style: textTheme.bodyMedium?.copyWith(height: 1.45),
          ),
        ),
      ],
    );
  }
}

class _BoardPhotosTab extends StatelessWidget {
  const _BoardPhotosTab({
    required this.pages,
    required this.pad,
    required this.gridCols,
  });

  final List<ScreenshotRecord> pages;
  final double pad;
  final int gridCols;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    if (pages.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: pad),
        child: const ZhotEmptyState(
          icon: LucideIcons.images,
          title: 'No board photos in this pack',
          subtitle: 'Scan camera boards to populate this lecture pack.',
        ),
      );
    }

    return GridView.builder(
      padding: EdgeInsets.fromLTRB(pad, 0, pad, 28),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: gridCols,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 0.75,
      ),
      itemCount: pages.length,
      itemBuilder: (context, index) {
        final record = pages[index];
        return Material(
          color: palette.card,
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      ScreenshotDetailScreen(assetId: record.assetId),
                ),
              );
            },
            child: Hero(
              tag: 'shot_${record.assetId}',
              child: ScreenshotThumbnail(
                assetId: record.assetId,
                thumbSize: 280,
                borderRadius: 18,
              ),
            ),
          ),
        );
      },
    );
  }
}
