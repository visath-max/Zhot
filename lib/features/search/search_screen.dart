import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:zhot/core/theme/zhot_colors.dart';
import 'package:zhot/data/models/screenshot_category.dart';
import 'package:zhot/data/models/screenshot_record.dart';
import 'package:zhot/features/detail/screenshot_detail_screen.dart';
import 'package:zhot/state/zhot_controller.dart';
import 'package:zhot/widgets/screenshot_thumbnail.dart';
import 'package:zhot/widgets/zhot_shared_widgets.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _queryController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  ScreenshotCategory _selectedCategory = ScreenshotCategory.all;
  List<ScreenshotRecord> _results = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _runSearch();
      _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _queryController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _runSearch() {
    final controller = context.read<ZhotController>();
    final items = controller.searchLocal(
      _queryController.text,
      category: _selectedCategory,
    );
    setState(() => _results = items);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final dateFmt = DateFormat('MMM d, yyyy');

    return Scaffold(
      backgroundColor: palette.canvas,
      appBar: AppBar(
        backgroundColor: palette.canvas,
        leading: IconButton(
          icon: const Icon(LucideIcons.arrowLeft, size: 20),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text('Instant Search'),
      ),
      body: SafeArea(
        top: false,
        child: ZhotResponsiveBody(
          builder: (context, width, pad) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(pad, 4, pad, 12),
                  child: TextField(
                    controller: _queryController,
                    focusNode: _focusNode,
                    onChanged: (_) => _runSearch(),
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText:
                          'Search text, prices, links, or objects (e.g. shoe, LKR)...',
                      prefixIcon: Icon(
                        LucideIcons.search,
                        size: 19,
                        color: palette.textSecondary,
                      ),
                      suffixIcon: _queryController.text.isNotEmpty
                          ? IconButton(
                              icon: Icon(
                                LucideIcons.x,
                                size: 18,
                                color: palette.textSecondary,
                              ),
                              onPressed: () {
                                _queryController.clear();
                                _runSearch();
                              },
                            )
                          : null,
                    ),
                  ),
                ),

                // Clean horizontal category filter strip (plain soft pills)
                SizedBox(
                  height: 40,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: EdgeInsets.symmetric(horizontal: pad),
                    itemCount: ScreenshotCategory.values.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      final cat = ScreenshotCategory.values[index];
                      final active = _selectedCategory == cat;
                      return Material(
                        color: active ? palette.obsidian : palette.card,
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          onTap: () {
                            setState(() => _selectedCategory = cat);
                            _runSearch();
                          },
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
                                  cat.icon,
                                  size: 15,
                                  color: active
                                      ? palette.textOnObsidian
                                      : palette.textSecondary,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  cat.shortLabel,
                                  style: textTheme.labelMedium?.copyWith(
                                    color: active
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
                ),
                const SizedBox(height: 14),

                // Results Header
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: pad),
                  child: Text(
                    _queryController.text.trim().isEmpty
                        ? 'Recent Indexed (${_results.length})'
                        : '${_results.length} matches found locally',
                    style: textTheme.bodySmall,
                  ),
                ),
                const SizedBox(height: 10),

                // Results List
                Expanded(
                  child: _results.isEmpty
                      ? Padding(
                          padding: EdgeInsets.symmetric(horizontal: pad),
                          child: const ZhotEmptyState(
                            icon: LucideIcons.searchX,
                            title: 'No matching screenshots',
                            subtitle:
                                'Try searching a word from inside a screenshot, a domain, or an object name.',
                          ),
                        )
                      : ListView.separated(
                          padding: EdgeInsets.fromLTRB(pad, 0, pad, 24),
                          itemCount: _results.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final record = _results[index];
                            return _SearchResultRow(
                              record: record,
                              dateLabel: dateFmt.format(record.createdAt),
                              onTap: () async {
                                await Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => ScreenshotDetailScreen(
                                      assetId: record.assetId,
                                    ),
                                  ),
                                );
                                if (mounted) _runSearch();
                              },
                            );
                          },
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

class _SearchResultRow extends StatelessWidget {
  const _SearchResultRow({
    required this.record,
    required this.dateLabel,
    required this.onTap,
  });

  final ScreenshotRecord record;
  final String dateLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return Material(
      color: palette.card,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              SizedBox(
                width: 60,
                height: 76,
                child: Hero(
                  tag: 'shot_${record.assetId}',
                  child: ScreenshotThumbnail(
                    assetId: record.assetId,
                    thumbSize: 220,
                    borderRadius: 12,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      record.previewSnippet,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(
                          record.category.icon,
                          size: 13,
                          color: palette.textSecondary,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          '${record.category.shortLabel} • $dateLabel',
                          style: textTheme.bodySmall,
                        ),
                      ],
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
        ),
      ),
    );
  }
}
