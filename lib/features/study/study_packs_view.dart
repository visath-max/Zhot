import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:zhot/core/theme/zhot_colors.dart';
import 'package:zhot/data/models/study_pack.dart';
import 'package:zhot/features/study/study_pack_detail_screen.dart';
import 'package:zhot/services/ai_indexer_service.dart';
import 'package:zhot/state/zhot_controller.dart';
import 'package:zhot/widgets/screenshot_thumbnail.dart';
import 'package:zhot/widgets/zhot_shared_widgets.dart';

/// Soft UI Evolution parallax workspace for Lecture Boards, Slides & Notebook Packs.
class StudyPacksView extends StatelessWidget {
  const StudyPacksView({
    super.key,
    required this.pad,
  });

  final double pad;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return RefreshIndicator(
      color: palette.textPrimary,
      backgroundColor: palette.card,
      onRefresh: () => context.read<ZhotController>().runCameraStudyScan(),
      child: CustomScrollView(
        scrollCacheExtent: const ScrollCacheExtent.pixels(600),
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        slivers: [
          // Parallax Study Header Stats + Scan Boards Action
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
                child: const Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    _StudyHeaderStatsCard(),
                    SizedBox(height: 12),
                    _StudyScanActionBar(),
                  ],
                ),
              ),
            ),
          ),

          // Lower Soft Off-White Sheet gliding over header
          SliverToBoxAdapter(
            child: Container(
              decoration: BoxDecoration(
                color: palette.canvas,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(30),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 10),
                  const ZhotSheetHandle(),
                  const SizedBox(height: 18),

                  // Subject Filter Strip
                  _SubjectFilterSection(pad: pad),

                  Selector<ZhotController, String?>(
                    selector: (_, c) => c.studyStatusMessage,
                    builder: (context, msg, _) {
                      if (msg == null) return const SizedBox.shrink();
                      return Padding(
                        padding: EdgeInsets.fromLTRB(pad, 12, pad, 0),
                        child: Text(
                          msg,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: palette.accentDanger,
                              ),
                        ),
                      );
                    },
                  ),

                  const SizedBox(height: 18),

                  Selector<ZhotController, (String, int)>(
                    selector: (_, c) => (
                      c.activeStudySubject,
                      c.studyPacks.length,
                    ),
                    builder: (context, data, _) {
                      final label = data.$1 == 'All'
                          ? 'Lecture Packs'
                          : '${data.$1} Packs';
                      return Padding(
                        padding: EdgeInsets.symmetric(horizontal: pad),
                        child: ZhotSectionHeader(
                          title: label,
                          trailing:
                              '${data.$2} ${data.$2 == 1 ? 'pack' : 'packs'}',
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                ],
              ),
            ),
          ),

          // Study Packs List inside Canvas
          _StudyPacksListSliver(pad: pad),
        ],
      ),
    );
  }
}

class _StudyHeaderStatsCard extends StatelessWidget {
  const _StudyHeaderStatsCard();

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return Selector<ZhotController, (int, int, IndexingProgress, int)>(
      selector: (_, c) => (
        c.studyPacks.length,
        c.totalStudyPages,
        c.studyScanProgress,
        c.cameraScanMaxAgeDays,
      ),
      builder: (context, data, _) {
        final packCount = data.$1;
        final pageCount = data.$2;
        final progress = data.$3;
        final scanDays = data.$4;
        final rangeLabel = scanDays > 0 ? 'Last ${scanDays}d camera' : 'All camera';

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
                'OFFLINE STUDY VAULT',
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
                      '$packCount',
                      style: textTheme.displaySmall?.copyWith(
                        fontSize: 40,
                        height: 1.05,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      packCount == 1 ? 'lecture pack' : 'lecture packs',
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
                  'Scanning camera ${progress.processed}/${progress.total} (${progress.newlyIndexed} boards found)...',
                  style: textTheme.bodySmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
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
                      LucideIcons.graduationCap,
                      size: 14,
                      color: palette.accentSage,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        '$pageCount board pages • $rangeLabel',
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

class _StudyScanActionBar extends StatelessWidget {
  const _StudyScanActionBar();

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return Selector<ZhotController, bool>(
      selector: (_, c) => c.studyScanProgress.isRunning,
      builder: (context, isScanning, _) {
        return Material(
          color: palette.obsidianControl,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            onTap: isScanning
                ? null
                : () => context.read<ZhotController>().runCameraStudyScan(),
            borderRadius: BorderRadius.circular(18),
            child: SizedBox(
              height: 50,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (isScanning)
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
                      LucideIcons.scanText,
                      size: 17,
                      color: palette.textOnObsidian.withValues(alpha: 0.9),
                    ),
                  const SizedBox(width: 8),
                  Text(
                    isScanning
                        ? 'Scanning Whiteboards & Notes...'
                        : 'Scan Camera Boards & Notes',
                    style: textTheme.labelLarge?.copyWith(
                      color: palette.textOnObsidian,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SubjectFilterSection extends StatelessWidget {
  const _SubjectFilterSection({required this.pad});

  final double pad;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return Selector<ZhotController, (String, List<String>)>(
      selector: (_, c) => (c.activeStudySubject, c.studySubjects),
      builder: (context, data, _) {
        final active = data.$1;
        final subjects = ['All', ...data.$2];

        return SizedBox(
          height: 40,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(horizontal: pad),
            itemCount: subjects.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final subject = subjects[index];
              final selected = active == subject;
              return Material(
                color: selected ? palette.obsidian : palette.card,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  onTap: () =>
                      context.read<ZhotController>().selectStudySubject(subject),
                  borderRadius: BorderRadius.circular(14),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          subject == 'All'
                              ? LucideIcons.layers
                              : LucideIcons.folder,
                          size: 14,
                          color: selected
                              ? palette.textOnObsidian
                              : palette.textSecondary,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          subject,
                          style: textTheme.labelMedium?.copyWith(
                            color: selected
                                ? palette.textOnObsidian
                                : palette.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class _StudyPacksListSliver extends StatelessWidget {
  const _StudyPacksListSliver({required this.pad});

  final double pad;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return Selector<ZhotController, (List<StudyPack>, bool)>(
      selector: (_, c) => (c.studyPacks, c.studyScanProgress.isRunning),
      builder: (context, data, _) {
        final packs = data.$1;
        final isScanning = data.$2;

        if (packs.isEmpty) {
          return SliverFillRemaining(
            hasScrollBody: false,
            child: Container(
              color: palette.canvas,
              padding: EdgeInsets.symmetric(horizontal: pad, vertical: 36),
              child: ZhotEmptyState(
                icon: isScanning
                    ? LucideIcons.scanText
                    : LucideIcons.graduationCap,
                title: isScanning
                    ? 'Finding whiteboards & lecture notes...'
                    : 'No Study Packs yet',
                subtitle: isScanning
                    ? 'Selfies and personal photos are automatically ignored. Only boards, slides, and notebooks are grouped.'
                    : 'Tap Scan Camera Boards to auto-group whiteboard, projector slide, and notebook photos into Short Notes & Study PDFs.',
                action: isScanning
                    ? null
                    : ElevatedButton.icon(
                        onPressed: () => context
                            .read<ZhotController>()
                            .runCameraStudyScan(),
                        icon: const Icon(LucideIcons.scanText, size: 17),
                        label: const Text('Scan Camera Boards'),
                      ),
              ),
            ),
          );
        }

        return DecoratedSliver(
          decoration: BoxDecoration(color: palette.canvas),
          sliver: SliverPadding(
            padding: EdgeInsets.fromLTRB(pad, 0, pad, 32),
            sliver: SliverList.separated(
              itemCount: packs.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final pack = packs[index];
                return _StudyPackCard(
                  pack: pack,
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            StudyPackDetailScreen(packId: pack.packId),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        );
      },
    );
  }
}

class _StudyPackCard extends StatelessWidget {
  const _StudyPackCard({
    required this.pack,
    required this.onTap,
  });

  final StudyPack pack;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final dateLabel = DateFormat('MMM d, yyyy').format(pack.createdAt);

    return ZhotSoftCard(
      borderRadius: 22,
      padding: const EdgeInsets.all(14),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (pack.coverAssetIds.isNotEmpty) ...[
            SizedBox(
              height: 92,
              child: Row(
                children: [
                  for (int i = 0; i < pack.coverAssetIds.length; i++) ...[
                    Expanded(
                      child: ScreenshotThumbnail(
                        assetId: pack.coverAssetIds[i],
                        thumbSize: 260,
                        borderRadius: 12,
                      ),
                    ),
                    if (i < pack.coverAssetIds.length - 1)
                      const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      pack.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleSmall,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${pack.subject} • ${pack.pageCount} ${pack.pageCount == 1 ? 'page' : 'pages'} • $dateLabel',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                LucideIcons.chevronRight,
                size: 18,
                color: palette.textSecondary,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
