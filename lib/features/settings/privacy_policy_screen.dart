import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:zhot/core/theme/zhot_colors.dart';
import 'package:zhot/widgets/zhot_shared_widgets.dart';

/// Complete, transparent Privacy Policy rendered natively inside Zhot
/// (no external browser redirect required).
class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: palette.canvas,
      appBar: AppBar(
        backgroundColor: palette.canvas,
        leading: IconButton(
          icon: const Icon(LucideIcons.arrowLeft, size: 20),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text('Privacy Policy'),
      ),
      body: SafeArea(
        top: false,
        child: ZhotResponsiveBody(
          builder: (context, width, pad) {
            return ListView(
              padding: EdgeInsets.fromLTRB(pad, 8, pad, 32),
              children: [
                // Top Guarantee Banner
                ZhotSoftCard(
                  color: palette.headerCard,
                  borderRadius: 24,
                  padding: const EdgeInsets.all(20),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: palette.card,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(
                          LucideIcons.shieldCheck,
                          size: 22,
                          color: palette.accentSage,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '100% On-Device Privacy',
                              style: textTheme.titleMedium,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Zhot by ThePhylax processes all screenshots, text recognition, visual labels, search, and reminders strictly on your device. Not a single screenshot ever leaves your phone.',
                              style: textTheme.bodySmall?.copyWith(
                                color: palette.textPrimary,
                                height: 1.45,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                const _PolicySectionCard(
                  icon: LucideIcons.database,
                  title: '1. Data We Collect (None)',
                  body:
                      'Zhot does not require an account, login, email address, or phone number. We do not collect, store, sell, or transmit your screenshots, extracted OCR text, search queries, contacts, OTPs, payment slips, or personal analytics to any external server.',
                ),
                const SizedBox(height: 12),

                const _PolicySectionCard(
                  icon: LucideIcons.cpu,
                  title: '2. Local On-Device Processing',
                  body:
                      'All AI features — including Google ML Kit offline Text Recognition (OCR), ML Kit Image Labeling, SHA-256 duplicate detection, and SQLite FTS5 full-text search — execute locally inside your phone. Your local index is stored strictly inside Zhot\'s private app storage directory.',
                ),
                const SizedBox(height: 12),

                const _PolicySectionCard(
                  icon: LucideIcons.keyRound,
                  title: '3. Permissions & Why They Are Needed',
                  body:
                      '• Photos & Media (READ_MEDIA_IMAGES / READ_EXTERNAL_STORAGE): Used solely to read your device\'s Screenshots folder locally and move junk screenshots to Android\'s system Trash only after your explicit OS confirmation.\n\n'
                      '• Notifications (POST_NOTIFICATIONS): Used to deliver local Screenshot Reminders you schedule, silent background indexing progress, and optional new version alerts.\n\n'
                      '• Biometrics (USE_BIOMETRIC): Used only if you enable App Lock in Settings. Your 4-digit PIN is stored locally as a salted SHA-256 hash; Fingerprint/Face verification is handled strictly by Android\'s secure hardware keystore.\n\n'
                      '• Internet & Package Install (INTERNET / REQUEST_INSTALL_PACKAGES): Used strictly to check https://thephylax.com/zhot/version.json for official Zhot releases and download update installers when you choose to update. Zero personal data or device identifiers are sent.',
                ),
                const SizedBox(height: 12),

                const _PolicySectionCard(
                  icon: LucideIcons.ban,
                  title: '4. Zero Ads & Zero Third-Party Tracking',
                  body:
                      'Zhot contains no advertising SDKs, no behavioral trackers, no crash-telemetry uploads containing user content, and no hidden cloud backups.',
                ),
                const SizedBox(height: 12),

                const _PolicySectionCard(
                  icon: LucideIcons.trash2,
                  title: '5. Your Control & Data Deletion',
                  body:
                      'You remain in full control of your data at all times. You can rebuild or clear Zhot\'s local index in Settings without affecting your gallery photos. Uninstalling Zhot immediately and permanently deletes all local search indexes, App Lock PIN hashes, cached update installers, and scheduled reminders.',
                ),
                const SizedBox(height: 12),

                const _PolicySectionCard(
                  icon: LucideIcons.building2,
                  title: '6. Publisher & Contact',
                  body:
                      'Zhot is developed and published by ThePhylax (thephylax.com).\n'
                      'Effective Date: December 2026\n'
                      'If you have any privacy questions, reach us anytime via thephylax.com.',
                ),
                const SizedBox(height: 24),

                Center(
                  child: Column(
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
                        ),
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
}

class _PolicySectionCard extends StatelessWidget {
  const _PolicySectionCard({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return ZhotSoftCard(
      borderRadius: 20,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: palette.iconButtonFill,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 18, color: palette.textPrimary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(title, style: textTheme.titleSmall),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            body,
            style: textTheme.bodySmall?.copyWith(
              color: palette.textPrimary.withValues(alpha: 0.85),
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}
