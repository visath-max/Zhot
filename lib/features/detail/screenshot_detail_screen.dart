import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:zhot/core/theme/zhot_colors.dart';
import 'package:zhot/core/utils/responsive.dart';
import 'package:zhot/data/models/extracted_entity.dart';
import 'package:zhot/data/models/screenshot_record.dart';
import 'package:zhot/data/models/screenshot_reminder.dart';
import 'package:zhot/state/zhot_controller.dart';
import 'package:zhot/widgets/screenshot_thumbnail.dart';
import 'package:zhot/widgets/zhot_shared_widgets.dart';

class ScreenshotDetailScreen extends StatefulWidget {
  const ScreenshotDetailScreen({
    super.key,
    required this.assetId,
  });

  final String assetId;

  @override
  State<ScreenshotDetailScreen> createState() => _ScreenshotDetailScreenState();
}

class _ScreenshotDetailScreenState extends State<ScreenshotDetailScreen> {
  File? _imageFile;
  bool _showExtractedText = false;
  bool _isTrashing = false;

  @override
  void initState() {
    super.initState();
    _loadFullFile();
  }

  Future<void> _loadFullFile() async {
    final entity = await AssetEntity.fromId(widget.assetId);
    final file = await entity?.file;
    if (mounted && file != null) {
      setState(() => _imageFile = file);
    }
  }

  Future<void> _copyText(String value, String message) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _handleEntityTap(ExtractedEntity entity) async {
    switch (entity.type) {
      case ActionEntityType.url:
        final uri = Uri.tryParse(entity.value);
        if (uri != null && await canLaunchUrl(uri)) {
          await launchUrl(uri, mode: LaunchMode.externalApplication);
        } else {
          await _copyText(entity.value, 'Link copied to clipboard');
        }
        return;

      case ActionEntityType.phone:
        await _showPhoneOptions(entity.value);
        return;

      case ActionEntityType.email:
        await _copyText(entity.value, 'Email copied: ${entity.value}');
        return;

      case ActionEntityType.otp:
        await _copyText(entity.value, 'OTP copied: ${entity.value}');
        return;

      case ActionEntityType.accountRef:
        await _copyText(entity.value, 'Reference copied: ${entity.value}');
        return;

      case ActionEntityType.wifiPassword:
        await _copyText(entity.value, 'Wi-Fi password copied');
        return;
    }
  }

  Future<void> _showPhoneOptions(String phone) async {
    final palette = context.palette;
    final cleanDigits = phone.replaceAll(RegExp(r'[^0-9+]'), '');

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: palette.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  phone,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () async {
                          Navigator.of(sheetCtx).pop();
                          final telUri = Uri(scheme: 'tel', path: cleanDigits);
                          if (await canLaunchUrl(telUri)) {
                            await launchUrl(telUri);
                          }
                        },
                        icon: const Icon(LucideIcons.phone, size: 18),
                        label: const Text('Call'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          Navigator.of(sheetCtx).pop();
                          await _copyText(phone, 'Phone number copied');
                        },
                        icon: const Icon(LucideIcons.copy, size: 18),
                        label: const Text('Copy'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _shareScreenshot() async {
    final file = _imageFile;
    if (file == null || !await file.exists()) return;
    await SharePlus.instance.share(
      ShareParams(files: [XFile(file.path)]),
    );
  }

  Future<void> _toggleLock(ScreenshotRecord record) async {
    final controller = context.read<ZhotController>();
    final nextLocked = !record.isLocked;
    controller.setRecordLocked(record.assetId, nextLocked);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            nextLocked
                ? 'Hidden in Biometric Private Vault'
                : 'Restored to main Vault',
          ),
        ),
      );
    if (nextLocked) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _showReminderSheet(ScreenshotRecord record) async {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final controller = context.read<ZhotController>();
    final existing = controller.getRemindersForAsset(record.assetId);
    final noteCtrl = TextEditingController();

    Future<void> scheduleAt(DateTime when, BuildContext sheetCtx) async {
      final note = noteCtrl.text.trim().isNotEmpty
          ? noteCtrl.text.trim()
          : '${record.category.shortLabel} Reminder';
      await controller.scheduleReminder(
        assetId: record.assetId,
        scheduledAt: when,
        note: note,
      );
      if (!sheetCtx.mounted) return;
      Navigator.of(sheetCtx).pop();
      if (!mounted) return;
      final label = DateFormat('MMM d, h:mm a').format(when);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('Reminder set for $label')));
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: palette.canvas,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetCtx) {
        final now = DateTime.now();
        final inTwoHours = now.add(const Duration(hours: 2));
        final tonightEight = DateTime(now.year, now.month, now.day, 20, 0);
        final tonightTarget = tonightEight.isAfter(now)
            ? tonightEight
            : tonightEight.add(const Duration(days: 1));
        final tomorrowNine =
            DateTime(now.year, now.month, now.day + 1, 9, 0);

        return Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            12,
            20,
            20 + MediaQuery.of(sheetCtx).viewInsets.bottom,
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const ZhotSheetHandle(),
                const SizedBox(height: 16),
                Text('Set Screenshot Reminder', style: textTheme.titleMedium),
                const SizedBox(height: 4),
                Text(
                  'Get a local notification to revisit this bill, ticket, or timetable.',
                  style: textTheme.bodySmall,
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: noteCtrl,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    hintText: 'Optional note (e.g. Pay electricity bill)',
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _ReminderPresetChip(
                      label: 'In 2 Hours',
                      onTap: () => scheduleAt(inTwoHours, sheetCtx),
                    ),
                    _ReminderPresetChip(
                      label: 'Tonight 8:00 PM',
                      onTap: () => scheduleAt(tonightTarget, sheetCtx),
                    ),
                    _ReminderPresetChip(
                      label: 'Tomorrow 9:00 AM',
                      onTap: () => scheduleAt(tomorrowNine, sheetCtx),
                    ),
                    _ReminderPresetChip(
                      label: 'Pick Date & Time',
                      onTap: () async {
                        final pickedDate = await showDatePicker(
                          context: sheetCtx,
                          initialDate: now,
                          firstDate: now,
                          lastDate: now.add(const Duration(days: 365)),
                        );
                        if (pickedDate == null || !sheetCtx.mounted) return;
                        final pickedTime = await showTimePicker(
                          context: sheetCtx,
                          initialTime: TimeOfDay.fromDateTime(inTwoHours),
                        );
                        if (pickedTime == null || !sheetCtx.mounted) return;
                        final target = DateTime(
                          pickedDate.year,
                          pickedDate.month,
                          pickedDate.day,
                          pickedTime.hour,
                          pickedTime.minute,
                        );
                        if (target.isAfter(DateTime.now())) {
                          await scheduleAt(target, sheetCtx);
                        }
                      },
                    ),
                  ],
                ),
                if (existing.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  const Divider(),
                  const SizedBox(height: 10),
                  Text('Active Reminders', style: textTheme.labelMedium),
                  const SizedBox(height: 8),
                  for (final ScreenshotReminder r in existing)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        children: [
                          Icon(
                            LucideIcons.bell,
                            size: 15,
                            color: palette.accentSlate,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${r.note.isEmpty ? 'Reminder' : r.note} • ${DateFormat('MMM d, h:mm a').format(r.scheduledAt)}',
                              style: textTheme.bodySmall?.copyWith(
                                color: palette.textPrimary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          IconButton(
                            icon: Icon(
                              LucideIcons.x,
                              size: 16,
                              color: palette.textSecondary,
                            ),
                            onPressed: () async {
                              await controller.cancelReminder(r.id);
                              if (sheetCtx.mounted) {
                                Navigator.of(sheetCtx).pop();
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                ],
              ],
            ),
          ),
        );
      },
    );

    noteCtrl.dispose();
  }

  Future<void> _trashScreenshot() async {
    if (_isTrashing) return;
    setState(() => _isTrashing = true);
    try {
      final trashed =
          await context.read<ZhotController>().moveToTrash([widget.assetId]);
      if (!mounted) return;
      if (trashed.isNotEmpty) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Moved screenshot to Trash')),
        );
      }
    } finally {
      if (mounted) setState(() => _isTrashing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final controller = context.watch<ZhotController>();
    final ScreenshotRecord? record = controller.getRecordById(widget.assetId);

    if (record == null) {
      return Scaffold(
        backgroundColor: palette.canvas,
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(LucideIcons.arrowLeft, size: 20),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
        body: const Center(child: Text('Screenshot not found')),
      );
    }

    final dateLabel = DateFormat('MMM d, yyyy • h:mm a').format(record.createdAt);

    return Scaffold(
      backgroundColor: palette.obsidian,
      appBar: AppBar(
        backgroundColor: palette.obsidian,
        foregroundColor: palette.textOnObsidian,
        leading: IconButton(
          icon: const Icon(LucideIcons.arrowLeft, size: 20),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              record.category.label,
              style: textTheme.titleSmall?.copyWith(
                color: palette.textOnObsidian,
              ),
            ),
            Text(
              '$dateLabel • ${formatBytes(record.fileSizeBytes)}',
              style: textTheme.bodySmall?.copyWith(
                color: palette.textOnObsidian.withValues(alpha: 0.65),
                fontSize: 11.5,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: record.isLocked
                ? 'Unlock from Private Vault'
                : 'Lock in Private Vault',
            icon: Icon(
              record.isLocked ? LucideIcons.lockOpen : LucideIcons.lock,
              size: 18,
            ),
            onPressed: () => _toggleLock(record),
          ),
          IconButton(
            tooltip: 'Share screenshot',
            icon: const Icon(LucideIcons.share2, size: 19),
            onPressed: _shareScreenshot,
          ),
          IconButton(
            tooltip: 'Move to Trash',
            icon: _isTrashing
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: palette.textOnObsidian,
                    ),
                  )
                : const Icon(LucideIcons.trash2, size: 19),
            onPressed: _isTrashing ? null : _trashScreenshot,
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          // Interactive Pinch-to-Zoom Viewer
          Expanded(
            child: Center(
              child: Hero(
                tag: 'shot_${record.assetId}',
                child: InteractiveViewer(
                  minScale: 1.0,
                  maxScale: 4.5,
                  child: _imageFile != null
                      ? Image.file(
                          _imageFile!,
                          fit: BoxFit.contain,
                        )
                      : ScreenshotThumbnail(
                          assetId: record.assetId,
                          thumbSize: 900,
                          borderRadius: 0,
                          fit: BoxFit.contain,
                        ),
                ),
              ),
            ),
          ),

          // Bottom Soft Sheet: Instant Action Chips + Extracted Text Drawer
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: palette.canvas,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(28),
              ),
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const ZhotSheetHandle(),
                    const SizedBox(height: 14),

                    // Instant Action Chips Row
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final entity in record.entities) ...[
                            _ActionChipButton(
                              icon: entity.type.icon,
                              label: entity.title,
                              emphasized: entity.type == ActionEntityType.otp ||
                                  entity.type == ActionEntityType.url,
                              onTap: () => _handleEntityTap(entity),
                            ),
                            const SizedBox(width: 8),
                          ],
                          if (record.ocrText.isNotEmpty) ...[
                            _ActionChipButton(
                              icon: LucideIcons.copy,
                              label: 'Copy All Text',
                              emphasized: record.entities.isEmpty,
                              onTap: () => _copyText(
                                record.ocrText,
                                'All extracted text copied',
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                          _ActionChipButton(
                            icon: LucideIcons.bellRing,
                            label: 'Remind Me',
                            emphasized: false,
                            onTap: () => _showReminderSheet(record),
                          ),
                          const SizedBox(width: 8),
                          _ActionChipButton(
                            icon: _showExtractedText
                                ? LucideIcons.chevronDown
                                : LucideIcons.fileText,
                            label: _showExtractedText
                                ? 'Hide Details'
                                : 'Inspect Text',
                            emphasized: false,
                            onTap: () => setState(
                              () => _showExtractedText = !_showExtractedText,
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Expandable OCR & Visual Labels Inspector
                    AnimatedCrossFade(
                      duration: const Duration(milliseconds: 220),
                      crossFadeState: _showExtractedText
                          ? CrossFadeState.showSecond
                          : CrossFadeState.showFirst,
                      firstChild: const SizedBox.shrink(),
                      secondChild: Padding(
                        padding: const EdgeInsets.only(top: 14),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 220),
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: palette.card,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: palette.border),
                            ),
                            child: SingleChildScrollView(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (record.visualLabels.isNotEmpty) ...[
                                    Text(
                                      'Visual Tags',
                                      style: textTheme.labelMedium,
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      record.visualLabels.join(' • '),
                                      style: textTheme.bodySmall?.copyWith(
                                        color: palette.textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                  ],
                                  Text(
                                    'Extracted Text (Offline OCR)',
                                    style: textTheme.labelMedium,
                                  ),
                                  const SizedBox(height: 6),
                                  SelectableText(
                                    record.ocrText.isEmpty
                                        ? 'No readable text detected in this screenshot.'
                                        : record.ocrText,
                                    style: textTheme.bodySmall?.copyWith(
                                      color: palette.textPrimary,
                                      height: 1.45,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReminderPresetChip extends StatelessWidget {
  const _ReminderPresetChip({
    required this.label,
    required this.onTap,
  });

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return Material(
      color: palette.card,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: palette.border),
          ),
          child: Text(
            label,
            style: textTheme.labelMedium?.copyWith(
              color: palette.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _ActionChipButton extends StatelessWidget {
  const _ActionChipButton({
    required this.icon,
    required this.label,
    required this.emphasized,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool emphasized;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return Material(
      color: emphasized ? palette.obsidian : palette.card,
      borderRadius: BorderRadius.circular(15),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(15),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(15),
            border: emphasized ? null : Border.all(color: palette.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 16,
                color:
                    emphasized ? palette.textOnObsidian : palette.textPrimary,
              ),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 190),
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.labelMedium?.copyWith(
                    color: emphasized
                        ? palette.textOnObsidian
                        : palette.textPrimary,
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
