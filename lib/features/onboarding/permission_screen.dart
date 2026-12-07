import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:zhot/core/theme/zhot_colors.dart';
import 'package:zhot/features/settings/privacy_policy_screen.dart';
import 'package:zhot/state/zhot_controller.dart';
import 'package:zhot/widgets/zhot_shared_widgets.dart';

class PermissionScreen extends StatelessWidget {
  const PermissionScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final controller = context.watch<ZhotController>();

    return Scaffold(
      backgroundColor: palette.canvas,
      body: SafeArea(
        child: ZhotResponsiveBody(
          builder: (context, width, horizontalPad) {
            return SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: horizontalPad,
                vertical: 20,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Soft Top Brand Surface
                  ZhotSoftCard(
                    color: palette.headerCard,
                    borderRadius: 30,
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const ZhotBrandMark(size: 48, borderRadius: 14),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Zhot',
                                    style: textTheme.headlineMedium,
                                  ),
                                  Text(
                                    'Offline Screenshot Intelligence',
                                    style: textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 28),
                        Text(
                          'Find any screenshot in milliseconds.',
                          style: textTheme.headlineMedium?.copyWith(
                            fontSize: 26,
                            height: 1.2,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Grant photo access so Zhot can index your Screenshots folder directly on this device. Nothing is ever uploaded.',
                          style: textTheme.bodyMedium?.copyWith(
                            color: palette.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Privacy & Capability Pillars
                  const ZhotSoftCard(
                    borderRadius: 24,
                    padding: EdgeInsets.all(22),
                    child: Column(
                      children: [
                        _FeatureRow(
                          icon: LucideIcons.wifiOff,
                          title: '100% On-Device Processing',
                          subtitle:
                              'Text OCR, visual labels, and search run locally with zero internet usage.',
                        ),
                        SizedBox(height: 18),
                        _FeatureRow(
                          icon: LucideIcons.scanSearch,
                          title: 'Instant Full-Text & Object Search',
                          subtitle:
                              'Search prices, bank slips, links, notes, or visual items as you type.',
                        ),
                        SizedBox(height: 18),
                        _FeatureRow(
                          icon: LucideIcons.trash2,
                          title: 'Safe One-Tap Junk Cleaner',
                          subtitle:
                              'Spots expired OTPs and exact duplicates using Android system Trash.',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Primary Action Button
                  SizedBox(
                    height: 54,
                    child: ElevatedButton.icon(
                      onPressed: controller.requestGalleryPermission,
                      icon: const Icon(LucideIcons.folderSearch, size: 19),
                      label: const Text('Allow Screenshots Access'),
                    ),
                  ),

                  if (controller.permissionPermanentlyDenied) ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 48,
                      child: OutlinedButton.icon(
                        onPressed: controller.openSettings,
                        icon: const Icon(LucideIcons.settings, size: 18),
                        label: const Text('Open App Settings'),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Center(
                    child: TextButton.icon(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const PrivacyPolicyScreen(),
                          ),
                        );
                      },
                      icon: Icon(
                        LucideIcons.shieldCheck,
                        size: 15,
                        color: palette.accentSlate,
                      ),
                      label: Text(
                        'Read Privacy Policy',
                        style: textTheme.labelMedium?.copyWith(
                          color: palette.accentSlate,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Center(
                    child: Text(
                      'from ThePhylax • thephylax.com',
                      style: textTheme.bodySmall?.copyWith(fontSize: 11.5),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _FeatureRow extends StatelessWidget {
  const _FeatureRow({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: palette.iconButtonFill,
            borderRadius: BorderRadius.circular(13),
          ),
          child: Icon(icon, size: 20, color: palette.textPrimary),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: textTheme.titleSmall),
              const SizedBox(height: 3),
              Text(subtitle, style: textTheme.bodySmall),
            ],
          ),
        ),
      ],
    );
  }
}
