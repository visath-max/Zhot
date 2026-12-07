import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:zhot/core/theme/zhot_colors.dart';
import 'package:zhot/core/utils/responsive.dart';
import 'package:zhot/data/models/screenshot_category.dart';
import 'package:zhot/data/models/screenshot_record.dart';
import 'package:zhot/features/cleaner/junk_cleaner_screen.dart';
import 'package:zhot/features/detail/screenshot_detail_screen.dart';
import 'package:zhot/features/search/search_screen.dart';
import 'package:zhot/features/settings/settings_screen.dart';
import 'package:zhot/features/study/study_packs_view.dart';
import 'package:zhot/features/vault/private_vault_screen.dart';
import 'package:zhot/services/ai_indexer_service.dart';
import 'package:zhot/services/app_update_service.dart';
import 'package:zhot/services/payment_summary_service.dart';
import 'package:zhot/state/zhot_controller.dart';
import 'package:zhot/widgets/screenshot_thumbnail.dart';
import 'package:zhot/widgets/update_dialog_sheet.dart';
import 'package:zhot/widgets/zhot_shared_widgets.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _updateService = AppUpdateService();
  static bool _hasAutoCheckedThisSession = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _runSilentUpdateCheck();
    });
  }

  Future<void> _runSilentUpdateCheck() async {
    if (_hasAutoCheckedThisSession || !mounted) return;
    _hasAutoCheckedThisSession = true;

    final controller = context.read<ZhotController>();
    final result = await _updateService.checkForUpdate(
      currentBuildNumber: controller.appBuildNumber,
      currentVersion: controller.appVersion,
    );

    if (!mounted) return;
    if (result.status == UpdateCheckStatus.updateAvailable &&
        result.release != null) {
      await showUpdateDialogSheet(
        context: context,
        release: result.release!,
        updateService: _updateService,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: palette.obsidian,
      body: SafeArea(
        bottom: false,
        child: ZhotResponsiveBody(
          builder: (context, width, pad) {
            final gridCols = ZhotResponsive.screenshotGridColumns(width);

            return Column(
              children: [
                // 1. Separated Top Bar: Brand Logo + Controls + Dedicated Search Bar
                Padding(
                  padding: EdgeInsets.fromLTRB(pad, 10, pad, 12),
                  child: _SeparatedTopBar(
                    onSearchTap: () => _openSearch(context),
                    onPrivateVaultTap: () => _openPrivateVault(context),
                    onSettingsTap: () => _openSettings(context),
                  ),
                ),

                // 2. Scrollable Parallax Viewport (Vault or Study Packs)
                Expanded(
                  child: Selector<ZhotController, ZhotHomeMode>(
                    selector: (_, c) => c.homeMode,
                    builder: (context, mode, _) {
                      if (mode == ZhotHomeMode.study) {
                        return StudyPacksView(pad: pad);
                      }
                      return RefreshIndicator(
                        color: palette.textPrimary,
                        backgroundColor: palette.card,
                        onRefresh: () =>
                            context.read<ZhotController>().runDeltaScan(),
                        child: CustomScrollView(
                          scrollCacheExtent:
                              const ScrollCacheExtent.pixels(600),
                          physics: const AlwaysScrollableScrollPhysics(
                            parent: BouncingScrollPhysics(),
                          ),
                          slivers: [
                            // Parallax Header Card + Action Band
                            SliverAppBar(
                              automaticallyImplyLeading: false,
                              backgroundColor: palette.obsidian,
                              elevation: 0,
                              scrolledUnderElevation: 0,
                              pinned: false,
                              floating: false,
                              toolbarHeight: 0,
                              expandedHeight: 248,
                              flexibleSpace: FlexibleSpaceBar(
                                collapseMode: CollapseMode.parallax,
                                background: Padding(
                                  padding: EdgeInsets.fromLTRB(pad, 2, pad, 14),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.end,
                                    children: [
                                      const _HeaderStatsCard(),
                                      const SizedBox(height: 12),
                                      _ObsidianActionRow(
                                        onCleanTap: () => _openCleaner(context),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),

                            // Lower Soft Off-White Sheet gliding over the parallax header
                            SliverToBoxAdapter(
                              child: Container(
                                decoration: BoxDecoration(
                                  color: palette.canvas,
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(30),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    const SizedBox(height: 10),
                                    const ZhotSheetHandle(),
                                    const SizedBox(height: 18),

                                    // Smart Buckets Section (isolated Selector)
                                    _SmartBucketsSection(pad: pad),

                                    // Conditional Monthly Payment Slips Summary (in Payments bucket)
                                    _MonthlyPaymentBannerSection(pad: pad),

                                    // Conditional Junk Auto-Cleaner Card (isolated Selector)
                                    _JunkBannerSection(
                                      pad: pad,
                                      onTap: () => _openCleaner(context),
                                    ),

                                    // Status Error Note (if any)
                                    Selector<ZhotController, String?>(
                                      selector: (_, c) => c.statusMessage,
                                      builder: (context, msg, _) {
                                        if (msg == null) {
                                          return const SizedBox.shrink();
                                        }
                                        return Padding(
                                          padding: EdgeInsets.fromLTRB(
                                            pad,
                                            12,
                                            pad,
                                            0,
                                          ),
                                          child: Text(
                                            msg,
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall
                                                ?.copyWith(
                                                  color: palette.accentDanger,
                                                ),
                                          ),
                                        );
                                      },
                                    ),

                                    const SizedBox(height: 20),

                                    // Screenshots Section Header
                                    Selector<ZhotController,
                                        (ScreenshotCategory, int)>(
                                      selector: (_, c) => (
                                        c.activeCategory,
                                        c.screenshots.length,
                                      ),
                                      builder: (context, data, _) {
                                        return Padding(
                                          padding: EdgeInsets.symmetric(
                                            horizontal: pad,
                                          ),
                                          child: ZhotSectionHeader(
                                            title: data.$1.label,
                                            trailing: '${data.$2} items',
                                          ),
                                        );
                                      },
                                    ),
                                    const SizedBox(height: 12),
                                  ],
                                ),
                              ),
                            ),

                            // Screenshots Grid (isolated Selector so scan ticks never jank scroll)
                            _ScreenshotsGridSliver(
                              pad: pad,
                              gridCols: gridCols,
                              onOpenDetail: (id) => _openDetail(context, id),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            );
          },
        ),
      ),
      ),
    );
  }

  void _openSearch(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const SearchScreen()),
    );
  }

  void _openCleaner(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const JunkCleanerScreen()),
    );
  }

  void _openSettings(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
    );
  }

  void _openPrivateVault(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const PrivateVaultScreen()),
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

/// Separated top header containing the Zhot brand mark, theme/settings actions,
/// and a dedicated Search bar — cleanly decoupled from the parallax stats card.
class _SeparatedTopBar extends StatelessWidget {
  const _SeparatedTopBar({
    required this.onSearchTap,
    required this.onPrivateVaultTap,
    required this.onSettingsTap,
  });

  final VoidCallback onSearchTap;
  final VoidCallback onPrivateVaultTap;
  final VoidCallback onSettingsTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return Column(
      children: [
        Row(
          children: [
            const ZhotBrandMark(size: 36, borderRadius: 10),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Zhot',
                    style: textTheme.titleMedium?.copyWith(
                      color: palette.textOnObsidian,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    'by ThePhylax',
                    style: textTheme.bodySmall?.copyWith(
                      color: palette.textOnObsidian.withValues(alpha: 0.6),
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
            ),
            Selector<ZhotController, ThemeMode>(
              selector: (_, c) => c.themeMode,
              builder: (context, mode, _) {
                final isDark = mode == ThemeMode.dark;
                return _ObsidianCircleButton(
                  tooltip: isDark ? 'Switch to light mode' : 'Switch to dark mode',
                  icon: isDark ? LucideIcons.sun : LucideIcons.moon,
                  onTap: () => context.read<ZhotController>().toggleTheme(),
                );
              },
            ),
            const SizedBox(width: 8),
            _ObsidianCircleButton(
              tooltip: 'Private Vault',
              icon: LucideIcons.lock,
              onTap: onPrivateVaultTap,
            ),
            const SizedBox(width: 8),
            _ObsidianCircleButton(
              tooltip: 'Settings',
              icon: LucideIcons.settings,
              onTap: onSettingsTap,
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Dedicated Tappable Search Bar
        Material(
          color: palette.obsidianControl,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            onTap: onSearchTap,
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Icon(
                    LucideIcons.search,
                    size: 18,
                    color: palette.textOnObsidian.withValues(alpha: 0.72),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Search screenshots, boards, notes, or objects...',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodyMedium?.copyWith(
                        color: palette.textOnObsidian.withValues(alpha: 0.68),
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),

        // Clean 2-Segment Mode Switcher: Vault (Screenshots) | Study Packs (Boards & Notes)
        Selector<ZhotController, ZhotHomeMode>(
          selector: (_, c) => c.homeMode,
          builder: (context, mode, _) {
            return Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: palette.obsidianControl.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _ModeTabButton(
                      label: 'Vault',
                      icon: LucideIcons.layoutGrid,
                      active: mode == ZhotHomeMode.vault,
                      onTap: () => context
                          .read<ZhotController>()
                          .setHomeMode(ZhotHomeMode.vault),
                    ),
                  ),
                  Expanded(
                    child: _ModeTabButton(
                      label: 'Study Packs',
                      icon: LucideIcons.graduationCap,
                      active: mode == ZhotHomeMode.study,
                      onTap: () => context
                          .read<ZhotController>()
                          .setHomeMode(ZhotHomeMode.study),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

class _ModeTabButton extends StatelessWidget {
  const _ModeTabButton({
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
      color: active ? palette.headerCard : Colors.transparent,
      borderRadius: BorderRadius.circular(11),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(11),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 15,
                color: active
                    ? palette.textPrimary
                    : palette.textOnObsidian.withValues(alpha: 0.72),
              ),
              const SizedBox(width: 7),
              Text(
                label,
                style: textTheme.labelMedium?.copyWith(
                  color: active
                      ? palette.textPrimary
                      : palette.textOnObsidian.withValues(alpha: 0.78),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ObsidianCircleButton extends StatelessWidget {
  const _ObsidianCircleButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: palette.obsidianControl,
        shape: const CircleBorder(),
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 40,
            height: 40,
            child: Icon(icon, size: 18, color: palette.textOnObsidian),
          ),
        ),
      ),
    );
  }
}

/// Cool alabaster Soft UI summary card that collapses smoothly with parallax.
class _HeaderStatsCard extends StatelessWidget {
  const _HeaderStatsCard();

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final numberFormat = NumberFormat.decimalPattern();

    return Selector<ZhotController, (int, int, IndexingProgress)>(
      selector: (_, c) => (
        c.totalCount,
        c.totalStorageBytes,
        c.indexingProgress,
      ),
      builder: (context, data, _) {
        final totalCount = data.$1;
        final totalBytes = data.$2;
        final progress = data.$3;

        return Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
          decoration: BoxDecoration(
            color: palette.headerCard,
            borderRadius: BorderRadius.circular(26),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'ON-DEVICE INDEX',
                style: textTheme.labelMedium?.copyWith(
                  letterSpacing: 0.9,
                  fontSize: 11,
                ),
              ),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      numberFormat.format(totalCount),
                      style: textTheme.displaySmall?.copyWith(
                        fontSize: 40,
                        height: 1.05,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      totalCount == 1 ? 'shot' : 'shots',
                      style: textTheme.titleMedium?.copyWith(
                        color: palette.textSecondary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              if (progress.isRunning) ...[
                Text(
                  'Indexing ${progress.processed} of ${progress.total} new screenshots...',
                  style: textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: progress.total > 0 ? progress.fraction : null,
                    minHeight: 5,
                    backgroundColor: palette.border,
                    valueColor:
                        AlwaysStoppedAnimation<Color>(palette.accentSlate),
                  ),
                ),
              ] else ...[
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      LucideIcons.shieldCheck,
                      size: 14,
                      color: palette.accentSage,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        '100% offline • ${formatBytes(totalBytes)}',
                        style: textTheme.bodySmall?.copyWith(
                          color: palette.textSecondary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _ObsidianActionRow extends StatelessWidget {
  const _ObsidianActionRow({required this.onCleanTap});

  final VoidCallback onCleanTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return Selector<ZhotController, (bool, int)>(
      selector: (_, c) => (
        c.indexingProgress.isRunning,
        c.junkSummary.totalCount,
      ),
      builder: (context, data, _) {
        final isScanning = data.$1;
        final junkCount = data.$2;

        return Row(
          children: [
            Expanded(
              child: _DarkPillButton(
                label: isScanning ? 'Scanning...' : 'Scan Now',
                icon: LucideIcons.scanLine,
                loading: isScanning,
                onTap: isScanning
                    ? null
                    : () => context.read<ZhotController>().runDeltaScan(),
                palette: palette,
                textTheme: textTheme,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _DarkPillButton(
                label: junkCount > 0 ? 'Clean ($junkCount)' : 'Clean Junk',
                icon: LucideIcons.trash2,
                loading: false,
                onTap: onCleanTap,
                palette: palette,
                textTheme: textTheme,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _DarkPillButton extends StatelessWidget {
  const _DarkPillButton({
    required this.label,
    required this.icon,
    required this.loading,
    required this.onTap,
    required this.palette,
    required this.textTheme,
  });

  final String label;
  final IconData icon;
  final bool loading;
  final VoidCallback? onTap;
  final ZhotPalette palette;
  final TextTheme textTheme;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: palette.obsidianControl,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: SizedBox(
          height: 50,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (loading)
                  SizedBox(
                    width: 15,
                    height: 15,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: palette.textOnObsidian,
                    ),
                  )
                else
                  Icon(
                    icon,
                    size: 16,
                    color: palette.textOnObsidian.withValues(alpha: 0.9),
                  ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.labelLarge?.copyWith(
                      color: palette.textOnObsidian,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SmartBucketsSection extends StatelessWidget {
  const _SmartBucketsSection({required this.pad});

  final double pad;

  @override
  Widget build(BuildContext context) {
    return Selector<ZhotController,
        (ScreenshotCategory, Map<ScreenshotCategory, int>, int)>(
      selector: (_, c) => (
        c.activeCategory,
        c.categoryCounts,
        c.totalStorageBytes,
      ),
      builder: (context, data, _) {
        final active = data.$1;
        final counts = data.$2;
        final totalBytes = data.$3;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.symmetric(horizontal: pad),
              child: ZhotSectionHeader(
                title: 'Smart Buckets',
                trailing: formatBytes(totalBytes),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 88,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.symmetric(horizontal: pad),
                itemCount: ScreenshotCategory.values.length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (context, index) {
                  final category = ScreenshotCategory.values[index];
                  final count = counts[category] ?? 0;
                  final selected = active == category;
                  return _CategoryTile(
                    category: category,
                    count: count,
                    selected: selected,
                    onTap: () =>
                        context.read<ZhotController>().selectCategory(category),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

class _MonthlyPaymentBannerSection extends StatelessWidget {
  const _MonthlyPaymentBannerSection({required this.pad});

  final double pad;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return Selector<ZhotController, (ScreenshotCategory, MonthlyPaymentSummary)>(
      selector: (_, c) => (c.activeCategory, c.monthlyPaymentSummary),
      builder: (context, data, _) {
        final category = data.$1;
        final summary = data.$2;
        if (category != ScreenshotCategory.payments || !summary.hasTotals) {
          return const SizedBox.shrink();
        }

        final primary = summary.totals.first;
        final secondaryTotals = summary.totals
            .skip(1)
            .map((t) => t.formattedTotal)
            .join(' • ');

        return Padding(
          padding: EdgeInsets.fromLTRB(pad, 16, pad, 0),
          child: ZhotSoftCard(
            color: palette.headerCard,
            borderRadius: 22,
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: palette.card,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    LucideIcons.wallet,
                    size: 20,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${summary.monthLabel.toUpperCase()} SLIPS TOTAL',
                        style: textTheme.labelMedium?.copyWith(
                          letterSpacing: 0.7,
                          fontSize: 10.5,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        primary.formattedTotal,
                        style: textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        secondaryTotals.isNotEmpty
                            ? '$secondaryTotals • ${summary.totalSlipsInMonth} slips'
                            : '${summary.totalSlipsInMonth} ${summary.totalSlipsInMonth == 1 ? 'receipt' : 'receipts'} auto-parsed offline',
                        style: textTheme.bodySmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _JunkBannerSection extends StatelessWidget {
  const _JunkBannerSection({
    required this.pad,
    required this.onTap,
  });

  final double pad;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Selector<ZhotController, JunkSummary>(
      selector: (_, c) => c.junkSummary,
      builder: (context, summary, _) {
        if (!summary.hasJunk) return const SizedBox.shrink();
        return Padding(
          padding: EdgeInsets.fromLTRB(pad, 16, pad, 0),
          child: _JunkSummaryCard(summary: summary, onTap: onTap),
        );
      },
    );
  }
}

class _ScreenshotsGridSliver extends StatelessWidget {
  const _ScreenshotsGridSliver({
    required this.pad,
    required this.gridCols,
    required this.onOpenDetail,
  });

  final double pad;
  final int gridCols;
  final void Function(String assetId) onOpenDetail;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return Selector<ZhotController,
        (List<ScreenshotRecord>, bool, ScreenshotCategory)>(
      selector: (_, c) => (
        c.screenshots,
        c.indexingProgress.isRunning,
        c.activeCategory,
      ),
      builder: (context, data, _) {
        final screenshots = data.$1;
        final isScanning = data.$2;
        final activeCategory = data.$3;

        if (screenshots.isEmpty) {
          return SliverFillRemaining(
            hasScrollBody: false,
            child: Container(
              color: palette.canvas,
              padding: EdgeInsets.symmetric(horizontal: pad, vertical: 36),
              child: ZhotEmptyState(
                icon: isScanning ? LucideIcons.scanLine : activeCategory.icon,
                title: isScanning
                    ? 'Indexing your screenshots...'
                    : activeCategory == ScreenshotCategory.all
                        ? 'No screenshots indexed yet'
                        : 'No screenshots in ${activeCategory.label}',
                subtitle: isScanning
                    ? 'Zhot is extracting text and visual tags locally on your device.'
                    : activeCategory == ScreenshotCategory.all
                        ? 'Take a screenshot or tap Scan to index your Screenshots folder.'
                        : 'Try another bucket or scan for newly captured screenshots.',
                action: isScanning
                    ? null
                    : activeCategory != ScreenshotCategory.all
                        ? OutlinedButton(
                            onPressed: () => context
                                .read<ZhotController>()
                                .selectCategory(ScreenshotCategory.all),
                            child: const Text('View All Shots'),
                          )
                        : ElevatedButton.icon(
                            onPressed: () =>
                                context.read<ZhotController>().runDeltaScan(),
                            icon: const Icon(LucideIcons.refreshCw, size: 17),
                            label: const Text('Scan Screenshots'),
                          ),
              ),
            ),
          );
        }

        return DecoratedSliver(
          decoration: BoxDecoration(color: palette.canvas),
          sliver: SliverPadding(
            padding: EdgeInsets.fromLTRB(pad, 0, pad, 32),
            sliver: SliverGrid(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: gridCols,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 0.72,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  final record = screenshots[index];
                  return _ScreenshotGridCard(
                    key: ValueKey<String>(record.assetId),
                    assetId: record.assetId,
                    onTap: () => onOpenDetail(record.assetId),
                  );
                },
                childCount: screenshots.length,
                addAutomaticKeepAlives: false,
                addRepaintBoundaries: true,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    required this.category,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final ScreenshotCategory category;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return Material(
      color: selected ? palette.obsidian : palette.card,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          width: 112,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Icon(
                    category.icon,
                    size: 19,
                    color: selected
                        ? palette.textOnObsidian
                        : palette.textPrimary,
                  ),
                  Text(
                    '$count',
                    style: textTheme.labelMedium?.copyWith(
                      color: selected
                          ? palette.textOnObsidian.withValues(alpha: 0.78)
                          : palette.textSecondary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              Text(
                category.shortLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.labelLarge?.copyWith(
                  color:
                      selected ? palette.textOnObsidian : palette.textPrimary,
                  fontSize: 13.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _JunkSummaryCard extends StatelessWidget {
  const _JunkSummaryCard({
    required this.summary,
    required this.onTap,
  });

  final JunkSummary summary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return ZhotSoftCard(
      borderRadius: 22,
      padding: const EdgeInsets.all(16),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: palette.accentSageSoft,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              LucideIcons.sparkles,
              size: 20,
              color: palette.accentSage,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${summary.totalCount} Junk Screenshots Found',
                  style: textTheme.titleSmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  'Reclaim ${formatBytes(summary.totalReclaimableBytes)} • Expired OTPs & duplicates',
                  style: textTheme.bodySmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Icon(
            LucideIcons.arrowRight,
            size: 18,
            color: palette.textPrimary,
          ),
        ],
      ),
    );
  }
}

class _ScreenshotGridCard extends StatelessWidget {
  const _ScreenshotGridCard({
    super.key,
    required this.assetId,
    required this.onTap,
  });

  final String assetId;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return Material(
      color: palette.card,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Hero(
          tag: 'shot_$assetId',
          child: ScreenshotThumbnail(
            assetId: assetId,
            thumbSize: 260,
            borderRadius: 18,
          ),
        ),
      ),
    );
  }
}
