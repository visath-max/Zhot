import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:zhot/core/theme/zhot_colors.dart';
import 'package:zhot/core/utils/responsive.dart';
import 'package:zhot/data/models/screenshot_record.dart';
import 'package:zhot/features/detail/screenshot_detail_screen.dart';
import 'package:zhot/state/zhot_controller.dart';
import 'package:zhot/widgets/screenshot_thumbnail.dart';
import 'package:zhot/widgets/zhot_shared_widgets.dart';

class JunkCleanerScreen extends StatefulWidget {
  const JunkCleanerScreen({super.key});

  @override
  State<JunkCleanerScreen> createState() => _JunkCleanerScreenState();
}

class _JunkCleanerScreenState extends State<JunkCleanerScreen> {
  final Set<String> _selectedIds = <String>{};
  bool _initializedSelection = false;
  bool _isCleaning = false;

  void _syncInitialSelection(JunkSummary summary) {
    if (_initializedSelection) return;
    _initializedSelection = true;
    for (final item in summary.allCandidates) {
      _selectedIds.add(item.record.assetId);
    }
  }

  void _toggle(String assetId) {
    setState(() {
      if (!_selectedIds.remove(assetId)) {
        _selectedIds.add(assetId);
      }
    });
  }

  Future<void> _cleanSelected() async {
    if (_selectedIds.isEmpty || _isCleaning) return;
    setState(() => _isCleaning = true);
    try {
      final controller = context.read<ZhotController>();
      final idsToTrash = _selectedIds.toList(growable: false);
      final trashed = await controller.moveToTrash(idsToTrash);
      if (!mounted) return;
      setState(() {
        _selectedIds.removeAll(trashed);
      });
      if (trashed.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Moved ${trashed.length} ${trashed.length == 1 ? 'screenshot' : 'screenshots'} to Trash',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isCleaning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final controller = context.watch<ZhotController>();
    final summary = controller.junkSummary;
    _syncInitialSelection(summary);

    final candidates = summary.allCandidates;
    final validIds = candidates.map((c) => c.record.assetId).toSet();
    _selectedIds.removeWhere((id) => !validIds.contains(id));

    final selectedBytes = candidates
        .where((c) => _selectedIds.contains(c.record.assetId))
        .fold<int>(0, (sum, c) => sum + c.record.fileSizeBytes);

    final allSelected =
        candidates.isNotEmpty && _selectedIds.length == candidates.length;

    return Scaffold(
      backgroundColor: palette.canvas,
      appBar: AppBar(
        backgroundColor: palette.canvas,
        leading: IconButton(
          icon: const Icon(LucideIcons.arrowLeft, size: 20),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text('Auto-Cleaner'),
        actions: [
          if (candidates.isNotEmpty)
            TextButton(
              onPressed: () {
                setState(() {
                  if (allSelected) {
                    _selectedIds.clear();
                  } else {
                    _selectedIds.addAll(validIds);
                  }
                });
              },
              child: Text(
                allSelected ? 'Deselect All' : 'Select All',
                style: textTheme.labelLarge?.copyWith(
                  color: palette.accentSlate,
                ),
              ),
            ),
          const SizedBox(width: 6),
        ],
      ),
      body: SafeArea(
        top: false,
        child: ZhotResponsiveBody(
          builder: (context, width, pad) {
            return !summary.hasJunk
                ? Padding(
                    padding: EdgeInsets.symmetric(horizontal: pad),
                    child: ZhotEmptyState(
                      icon: LucideIcons.checkCheck,
                      iconBackground: palette.accentSageSoft,
                      iconColor: palette.accentSage,
                      title: 'Your screenshots are clean',
                      subtitle:
                          'No expired OTP screenshots (7+ days old) or exact duplicate images were found.',
                    ),
                  )
                : Column(
                    children: [
                      // Summary Header Card
                      Padding(
                        padding: EdgeInsets.fromLTRB(pad, 6, pad, 14),
                        child: ZhotSoftCard(
                          color: palette.headerCard,
                          borderRadius: 24,
                          padding: const EdgeInsets.all(20),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'RECLAIMABLE STORAGE',
                                      style: textTheme.labelMedium?.copyWith(
                                        letterSpacing: 0.8,
                                        fontSize: 11,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      formatBytes(selectedBytes),
                                      style: textTheme.headlineMedium?.copyWith(
                                        fontSize: 28,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${summary.expiredOtps.length} expired OTPs • ${summary.duplicates.length} exact duplicates',
                                      style: textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                width: 48,
                                height: 48,
                                decoration: BoxDecoration(
                                  color: palette.card,
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Icon(
                                  LucideIcons.hardDrive,
                                  size: 22,
                                  color: palette.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      // Candidate List
                      Expanded(
                        child: ListView(
                          padding: EdgeInsets.fromLTRB(pad, 0, pad, 20),
                          children: [
                            if (summary.expiredOtps.isNotEmpty) ...[
                              ZhotSectionHeader(
                                title: 'Expired OTPs (7+ Days Old)',
                                trailing: '${summary.expiredOtps.length}',
                              ),
                              const SizedBox(height: 10),
                              ...summary.expiredOtps.map(
                                (item) => Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: _JunkCandidateRow(
                                    candidate: item,
                                    selected: _selectedIds
                                        .contains(item.record.assetId),
                                    onToggle: () =>
                                        _toggle(item.record.assetId),
                                    onInspect: () => _openDetail(
                                      context,
                                      item.record.assetId,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                            ],
                            if (summary.duplicates.isNotEmpty) ...[
                              ZhotSectionHeader(
                                title: 'Exact Duplicates (Original Kept Safe)',
                                trailing: '${summary.duplicates.length}',
                              ),
                              const SizedBox(height: 10),
                              ...summary.duplicates.map(
                                (item) => Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: _JunkCandidateRow(
                                    candidate: item,
                                    selected: _selectedIds
                                        .contains(item.record.assetId),
                                    onToggle: () =>
                                        _toggle(item.record.assetId),
                                    onInspect: () => _openDetail(
                                      context,
                                      item.record.assetId,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),

                      // Bottom One-Tap Scoped Storage Trash CTA
                      Container(
                        padding: EdgeInsets.fromLTRB(pad, 12, pad, 16),
                        decoration: BoxDecoration(
                          color: palette.card,
                          border: Border(
                            top: BorderSide(color: palette.border),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SizedBox(
                              height: 52,
                              child: ElevatedButton.icon(
                                onPressed: _selectedIds.isEmpty || _isCleaning
                                    ? null
                                    : _cleanSelected,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: palette.obsidian,
                                  foregroundColor: palette.textOnObsidian,
                                ),
                                icon: _isCleaning
                                    ? SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: palette.textOnObsidian,
                                        ),
                                      )
                                    : const Icon(
                                        LucideIcons.trash2,
                                        size: 18,
                                      ),
                                label: Text(
                                  _selectedIds.isEmpty
                                      ? 'Select items to clean'
                                      : 'Move ${_selectedIds.length} ${_selectedIds.length == 1 ? 'Item' : 'Items'} to Trash (${formatBytes(selectedBytes)})',
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Android will ask once to move selected items to system Trash.',
                              style: textTheme.bodySmall?.copyWith(
                                fontSize: 11.5,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
          },
        ),
      ),
    );
  }

  void _openDetail(BuildContext context, String assetId) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ScreenshotDetailScreen(assetId: assetId),
      ),
    );
  }
}

class _JunkCandidateRow extends StatelessWidget {
  const _JunkCandidateRow({
    required this.candidate,
    required this.selected,
    required this.onToggle,
    required this.onInspect,
  });

  final JunkCandidate candidate;
  final bool selected;
  final VoidCallback onToggle;
  final VoidCallback onInspect;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final dateFmt = DateFormat('MMM d, yyyy');

    return Material(
      color: palette.card,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onToggle,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              GestureDetector(
                onTap: onInspect,
                child: SizedBox(
                  width: 54,
                  height: 68,
                  child: ScreenshotThumbnail(
                    assetId: candidate.record.assetId,
                    thumbSize: 200,
                    borderRadius: 12,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      candidate.record.previewSnippet,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '${candidate.reason.label} • ${dateFmt.format(candidate.record.createdAt)} • ${formatBytes(candidate.record.fileSizeBytes)}',
                      style: textTheme.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: selected ? palette.obsidian : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: selected ? palette.obsidian : palette.border,
                    width: 1.6,
                  ),
                ),
                child: selected
                    ? Icon(
                        LucideIcons.check,
                        size: 15,
                        color: palette.textOnObsidian,
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
