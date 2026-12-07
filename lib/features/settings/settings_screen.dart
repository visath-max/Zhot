import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:zhot/core/theme/zhot_colors.dart';
import 'package:zhot/core/utils/responsive.dart';
import 'package:zhot/features/vault/private_vault_screen.dart';
import 'package:zhot/services/app_update_service.dart';
import 'package:zhot/state/zhot_controller.dart';
import 'package:zhot/widgets/update_dialog_sheet.dart';
import 'package:zhot/widgets/zhot_shared_widgets.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  static const _updateService = AppUpdateService();
  static const List<int> _otpDayChoices = [3, 7, 14, 30];
  static const List<({int days, String label})> _cameraScanChoices = [
    (days: 30, label: '30d'),
    (days: 90, label: '90d'),
    (days: 0, label: 'All'),
  ];

  bool _checkingUpdate = false;
  String? _updateStatusNote;

  Future<void> _checkForUpdates() async {
    if (_checkingUpdate) return;
    setState(() {
      _checkingUpdate = true;
      _updateStatusNote = null;
    });

    final controller = context.read<ZhotController>();
    final result = await _updateService.checkForUpdate(
      currentBuildNumber: controller.appBuildNumber,
      currentVersion: controller.appVersion,
    );

    if (!mounted) return;
    setState(() {
      _checkingUpdate = false;
      _updateStatusNote = result.message;
    });

    if (result.status == UpdateCheckStatus.updateAvailable &&
        result.release != null) {
      await showUpdateDialogSheet(
        context: context,
        release: result.release!,
        updateService: _updateService,
      );
    }
  }

  Future<void> _openThePhylaxWebsite() async {
    final uri = Uri.parse('https://thephylax.com');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _confirmRebuildIndex() async {
    final palette = context.palette;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: palette.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Text('Rebuild Local Index?'),
        content: const Text(
          'This clears Zhot\'s local OCR & tag index and re-scans your Screenshots folder. Your actual photos are never deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Rebuild'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      await context.read<ZhotController>().rebuildLocalIndex();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Local index rebuilt')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final controller = context.watch<ZhotController>();
    final isDark = controller.themeMode == ThemeMode.dark;

    return Scaffold(
      backgroundColor: palette.canvas,
      appBar: AppBar(
        backgroundColor: palette.canvas,
        leading: IconButton(
          icon: const Icon(LucideIcons.arrowLeft, size: 20),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text('Settings'),
      ),
      body: SafeArea(
        top: false,
        child: ZhotResponsiveBody(
          builder: (context, width, pad) {
            return ListView(
              padding: EdgeInsets.fromLTRB(pad, 8, pad, 28),
              children: [
                // 1. Appearance
                const _SettingsGroupTitle(title: 'Appearance'),
                const SizedBox(height: 8),
                ZhotSoftCard(
                  borderRadius: 20,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      _IconSquare(
                        icon: isDark ? LucideIcons.moon : LucideIcons.sun,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Dark Theme', style: textTheme.titleSmall),
                            Text(
                              isDark ? 'Matte dark surface' : 'Soft light surface',
                              style: textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      Switch.adaptive(
                        value: isDark,
                        activeTrackColor: palette.accentSlate,
                        onChanged: (_) => controller.toggleTheme(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // 2. Indexing & Auto-Cleaner
                const _SettingsGroupTitle(title: 'Indexing & Cleaner'),
                const SizedBox(height: 8),
                ZhotSoftCard(
                  borderRadius: 20,
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const _IconSquare(icon: LucideIcons.clock),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'OTP Auto-Cleaner Age',
                                  style: textTheme.titleSmall,
                                ),
                                Text(
                                  'Flag OTP screenshots older than ${controller.otpMaxAgeDays} days',
                                  style: textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: _otpDayChoices.map((days) {
                          final active = controller.otpMaxAgeDays == days;
                          return Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 3),
                              child: Material(
                                color: active
                                    ? palette.obsidian
                                    : palette.cardSubtle,
                                borderRadius: BorderRadius.circular(12),
                                child: InkWell(
                                  onTap: () =>
                                      controller.setOtpMaxAgeDays(days),
                                  borderRadius: BorderRadius.circular(12),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 10,
                                    ),
                                    child: Text(
                                      '${days}d',
                                      textAlign: TextAlign.center,
                                      style: textTheme.labelMedium?.copyWith(
                                        color: active
                                            ? palette.textOnObsidian
                                            : palette.textPrimary,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        }).toList(growable: false),
                      ),
                      const SizedBox(height: 16),
                      const Divider(),
                      const SizedBox(height: 12),
                      _SettingsActionRow(
                        icon: LucideIcons.refreshCw,
                        title: 'Scan New Screenshots',
                        subtitle:
                            '${controller.totalCount} indexed • ${formatBytes(controller.totalStorageBytes)}',
                        onTap: controller.indexingProgress.isRunning
                            ? null
                            : () {
                                controller.runDeltaScan();
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Delta scan started'),
                                  ),
                                );
                              },
                      ),
                      const SizedBox(height: 12),
                      _SettingsActionRow(
                        icon: LucideIcons.databaseBackup,
                        title: 'Rebuild Local Index',
                        subtitle: 'Re-run OCR and visual labels from scratch',
                        onTap: controller.indexingProgress.isRunning
                            ? null
                            : _confirmRebuildIndex,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // 2b. Study Packs (Camera Boards & Notes Scanner)
                const _SettingsGroupTitle(title: 'Study Packs & Board Scanner'),
                const SizedBox(height: 8),
                ZhotSoftCard(
                  borderRadius: 20,
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const _IconSquare(icon: LucideIcons.graduationCap),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Camera Scan Range',
                                  style: textTheme.titleSmall,
                                ),
                                Text(
                                  'Auto-detect whiteboards, slides & notebooks (skips selfies)',
                                  style: textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: _cameraScanChoices.map((choice) {
                          final active =
                              controller.cameraScanMaxAgeDays == choice.days;
                          return Expanded(
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 3),
                              child: Material(
                                color: active
                                    ? palette.obsidian
                                    : palette.cardSubtle,
                                borderRadius: BorderRadius.circular(12),
                                child: InkWell(
                                  onTap: () => controller
                                      .setCameraScanMaxAgeDays(choice.days),
                                  borderRadius: BorderRadius.circular(12),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 10,
                                    ),
                                    child: Text(
                                      choice.label,
                                      textAlign: TextAlign.center,
                                      style: textTheme.labelMedium?.copyWith(
                                        color: active
                                            ? palette.textOnObsidian
                                            : palette.textPrimary,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        }).toList(growable: false),
                      ),
                      const SizedBox(height: 16),
                      const Divider(),
                      const SizedBox(height: 12),
                      _SettingsActionRow(
                        icon: LucideIcons.scanText,
                        title: 'Re-scan Camera Boards',
                        subtitle:
                            '${controller.studyPacks.length} packs • ${controller.totalStudyPages} board pages',
                        onTap: controller.studyScanProgress.isRunning
                            ? null
                            : () {
                                controller.runCameraStudyScan(
                                  clearSkipCache: true,
                                );
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Camera board scan started'),
                                  ),
                                );
                              },
                      ),
                    ],
                  ),
                ),
                // 2c. Privacy & Biometric Vault
                const SizedBox(height: 20),
                const _SettingsGroupTitle(title: 'Privacy & Vault'),
                const SizedBox(height: 8),
                ZhotSoftCard(
                  borderRadius: 20,
                  padding: const EdgeInsets.all(16),
                  child: _SettingsActionRow(
                    icon: LucideIcons.lock,
                    title: 'Biometric Private Vault',
                    subtitle: controller.lockedCount == 0
                        ? 'Lock sensitive bank slips, IDs & passwords'
                        : '${controller.lockedCount} locked ${controller.lockedCount == 1 ? 'item' : 'items'} protected',
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const PrivateVaultScreen(),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 20),

                // 3. App Updates & Version
                const _SettingsGroupTitle(title: 'Updates & Version'),
                const SizedBox(height: 8),
                ZhotSoftCard(
                  borderRadius: 20,
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const _IconSquare(icon: LucideIcons.arrowUpCircle),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Zhot ${controller.formattedVersion}',
                                  style: textTheme.titleSmall?.copyWith(
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                                Text(
                                  'In-app updates via thephylax.com',
                                  style: textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          SizedBox(
                            height: 38,
                            child: OutlinedButton(
                              onPressed:
                                  _checkingUpdate ? null : _checkForUpdates,
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 38),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                ),
                              ),
                              child: _checkingUpdate
                                  ? SizedBox(
                                      width: 15,
                                      height: 15,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: palette.textPrimary,
                                      ),
                                    )
                                  : const Text('Check'),
                            ),
                          ),
                        ],
                      ),
                      if (_updateStatusNote != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          _updateStatusNote!,
                          style: textTheme.bodySmall?.copyWith(
                            color: palette.accentSlate,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // 4. About ThePhylax
                const _SettingsGroupTitle(title: 'About'),
                const SizedBox(height: 8),
                ZhotSoftCard(
                  borderRadius: 20,
                  padding: const EdgeInsets.all(16),
                  onTap: _openThePhylaxWebsite,
                  child: Row(
                    children: [
                      const ZhotBrandMark(size: 44, borderRadius: 12),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Zhot by ThePhylax',
                              style: textTheme.titleSmall,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'thephylax.com • 100% Offline Privacy',
                              style: textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        LucideIcons.externalLink,
                        size: 17,
                        color: palette.textSecondary,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 28),

                // Subtle Company Signature
                Column(
                  children: [
                    Text(
                      'from',
                      style: textTheme.bodySmall?.copyWith(fontSize: 11.5),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'ThePhylax',
                      style: textTheme.titleSmall?.copyWith(
                        letterSpacing: 0.6,
                        color: palette.textPrimary,
                      ),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _SettingsGroupTitle extends StatelessWidget {
  const _SettingsGroupTitle({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        title.toUpperCase(),
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
              letterSpacing: 0.8,
              fontSize: 11,
            ),
      ),
    );
  }
}

class _IconSquare extends StatelessWidget {
  const _IconSquare({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: palette.iconButtonFill,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, size: 19, color: palette.textPrimary),
    );
  }
}

class _SettingsActionRow extends StatelessWidget {
  const _SettingsActionRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            _IconSquare(icon: icon),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: textTheme.titleSmall),
                  Text(subtitle, style: textTheme.bodySmall),
                ],
              ),
            ),
            Icon(
              LucideIcons.chevronRight,
              size: 18,
              color: palette.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}
