import 'dart:io';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:zhot/core/theme/zhot_colors.dart';
import 'package:zhot/services/app_update_service.dart';
import 'package:zhot/widgets/zhot_shared_widgets.dart';

/// Soft UI Evolution bottom sheet for fast in-app updates:
/// - If the APK is already cached on device (e.g. installer was cancelled),
///   shows an instant "Install Now" button with zero re-download!
/// - Otherwise streams the download (resuming partial files if interrupted)
///   and launches Android's installer immediately without navigating to Settings.
Future<void> showUpdateDialogSheet({
  required BuildContext context,
  required AppUpdateRelease release,
  required AppUpdateService updateService,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isDismissible: !release.forceUpdate,
    enableDrag: !release.forceUpdate,
    backgroundColor: context.palette.canvas,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => _UpdateSheetContent(
      release: release,
      updateService: updateService,
    ),
  );
}

class _UpdateSheetContent extends StatefulWidget {
  const _UpdateSheetContent({
    required this.release,
    required this.updateService,
  });

  final AppUpdateRelease release;
  final AppUpdateService updateService;

  @override
  State<_UpdateSheetContent> createState() => _UpdateSheetContentState();
}

class _UpdateSheetContentState extends State<_UpdateSheetContent> {
  bool _isDownloading = false;
  bool _alreadyDownloaded = false;
  File? _cachedApk;
  double _progress = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _checkCachedApk();
  }

  Future<void> _checkCachedApk() async {
    final cached = await widget.updateService.getDownloadedApk(widget.release);
    if (!mounted) return;
    if (cached != null) {
      setState(() {
        _alreadyDownloaded = true;
        _cachedApk = cached;
      });
    }
  }

  Future<void> _installOrDownload({bool forceFresh = false}) async {
    if (_isDownloading) return;

    // Instant install path when already downloaded
    if (!forceFresh && _alreadyDownloaded && _cachedApk != null) {
      setState(() => _error = null);
      final err = await widget.updateService.installApkFile(_cachedApk!);
      if (!mounted) return;
      if (err != null) {
        setState(() => _error = err);
      }
      return;
    }

    setState(() {
      _isDownloading = true;
      _alreadyDownloaded = false;
      _progress = 0;
      _error = null;
    });

    final error = await widget.updateService.downloadAndInstall(
      release: widget.release,
      forceFreshDownload: forceFresh,
      onProgress: (value) {
        if (mounted) {
          setState(() => _progress = value);
        }
      },
    );

    if (!mounted) return;
    final cachedNow =
        await widget.updateService.getDownloadedApk(widget.release);
    if (!mounted) return;

    setState(() {
      _isDownloading = false;
      _alreadyDownloaded = cachedNow != null;
      _cachedApk = cachedNow;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const ZhotSheetHandle(),
            const SizedBox(height: 18),
            Row(
              children: [
                const ZhotBrandMark(size: 42, borderRadius: 12),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _alreadyDownloaded
                            ? 'Zhot v${widget.release.version} Ready to Install'
                            : 'Zhot v${widget.release.version} Available',
                        style: textTheme.titleMedium,
                      ),
                      Text(
                        _alreadyDownloaded
                            ? 'Already downloaded on device • Tap Install Now'
                            : 'Build ${widget.release.buildNumber} • Official ThePhylax Release',
                        style: textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (widget.release.changelog.isNotEmpty) ...[
              const SizedBox(height: 16),
              ZhotSoftCard(
                borderRadius: 18,
                padding: const EdgeInsets.all(14),
                child: Text(
                  widget.release.changelog,
                  style: textTheme.bodySmall?.copyWith(
                    color: palette.textPrimary,
                    height: 1.45,
                  ),
                ),
              ),
            ],
            if (_isDownloading) ...[
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Downloading update...', style: textTheme.bodySmall),
                  Text(
                    '${(_progress * 100).round()}%',
                    style: textTheme.labelMedium?.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: _progress > 0 ? _progress : null,
                  minHeight: 6,
                  backgroundColor: palette.border,
                  valueColor:
                      AlwaysStoppedAnimation<Color>(palette.accentSlate),
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: textTheme.bodySmall?.copyWith(
                  color: palette.accentDanger,
                ),
              ),
            ],
            const SizedBox(height: 20),
            Row(
              children: [
                if (!widget.release.forceUpdate) ...[
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _isDownloading
                          ? null
                          : () => Navigator.of(context).pop(),
                      child: const Text('Later'),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  flex: 2,
                  child: ElevatedButton.icon(
                    onPressed: _isDownloading ? null : _installOrDownload,
                    icon: Icon(
                      _alreadyDownloaded
                          ? LucideIcons.packageCheck
                          : LucideIcons.download,
                      size: 18,
                    ),
                    label: Text(
                      _isDownloading
                          ? 'Downloading...'
                          : _alreadyDownloaded
                              ? 'Install Now'
                              : _error != null
                                  ? 'Resume Update'
                                  : 'Update Now',
                    ),
                  ),
                ),
              ],
            ),
            if (_alreadyDownloaded && !_isDownloading) ...[
              const SizedBox(height: 6),
              Center(
                child: TextButton(
                  onPressed: () => _installOrDownload(forceFresh: true),
                  child: Text(
                    'Re-download installer',
                    style: textTheme.bodySmall?.copyWith(
                      color: palette.accentSlate,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
