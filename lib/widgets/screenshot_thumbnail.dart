import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:zhot/core/theme/zhot_colors.dart';

/// In-memory LRU caches + bounded concurrency loader so fast grid scrolling
/// stays locked at 60/120fps without flooding Android MediaStore.
class _ThumbnailPipeline {
  static const int _maxBytesEntries = 220;
  static const int _maxEntityEntries = 400;
  static const int _maxConcurrentLoads = 4;

  static final LinkedHashMap<String, Uint8List> _bytesCache =
      LinkedHashMap<String, Uint8List>();
  static final LinkedHashMap<String, AssetEntity> _entityCache =
      LinkedHashMap<String, AssetEntity>();

  static final List<_PendingThumbJob> _queue = <_PendingThumbJob>[];
  static int _activeLoads = 0;

  static Uint8List? getCachedBytes(String key) {
    final value = _bytesCache.remove(key);
    if (value != null) {
      _bytesCache[key] = value;
    }
    return value;
  }

  static void putCachedBytes(String key, Uint8List bytes) {
    _bytesCache.remove(key);
    _bytesCache[key] = bytes;
    if (_bytesCache.length > _maxBytesEntries) {
      _bytesCache.remove(_bytesCache.keys.first);
    }
  }

  static Future<AssetEntity?> _resolveEntity(String assetId) async {
    final cached = _entityCache.remove(assetId);
    if (cached != null) {
      _entityCache[assetId] = cached;
      return cached;
    }
    final entity = await AssetEntity.fromId(assetId);
    if (entity != null) {
      _entityCache[assetId] = entity;
      if (_entityCache.length > _maxEntityEntries) {
        _entityCache.remove(_entityCache.keys.first);
      }
    }
    return entity;
  }

  static _PendingThumbJob enqueue({
    required String assetId,
    required int thumbSize,
    required void Function(Uint8List? bytes) onDone,
  }) {
    final job = _PendingThumbJob(
      assetId: assetId,
      thumbSize: thumbSize,
      onDone: onDone,
    );
    // LIFO priority: tiles currently visible on screen load before scrolled-past ones
    _queue.add(job);
    _pump();
    return job;
  }

  static void cancel(_PendingThumbJob? job) {
    if (job == null) return;
    job.cancelled = true;
    _queue.remove(job);
  }

  static void _pump() {
    while (_activeLoads < _maxConcurrentLoads && _queue.isNotEmpty) {
      final job = _queue.removeLast();
      if (job.cancelled) continue;
      _activeLoads++;
      _runJob(job).whenComplete(() {
        _activeLoads--;
        _pump();
      });
    }
  }

  static Future<void> _runJob(_PendingThumbJob job) async {
    if (job.cancelled) return;
    final key = '${job.assetId}_${job.thumbSize}';
    final cached = getCachedBytes(key);
    if (cached != null) {
      if (!job.cancelled) job.onDone(cached);
      return;
    }

    try {
      final entity = await _resolveEntity(job.assetId);
      if (job.cancelled) return;
      if (entity == null) {
        job.onDone(null);
        return;
      }
      final data = await entity.thumbnailDataWithSize(
        ThumbnailSize.square(job.thumbSize),
        quality: 78,
      );
      if (job.cancelled) return;
      if (data != null && data.isNotEmpty) {
        putCachedBytes(key, data);
        job.onDone(data);
      } else {
        job.onDone(null);
      }
    } catch (_) {
      if (!job.cancelled) job.onDone(null);
    }
  }
}

class _PendingThumbJob {
  _PendingThumbJob({
    required this.assetId,
    required this.thumbSize,
    required this.onDone,
  });

  final String assetId;
  final int thumbSize;
  final void Function(Uint8List? bytes) onDone;
  bool cancelled = false;
}

class ScreenshotThumbnail extends StatefulWidget {
  const ScreenshotThumbnail({
    super.key,
    required this.assetId,
    this.thumbSize = 260,
    this.borderRadius = 16,
    this.fit = BoxFit.cover,
  });

  final String assetId;
  final int thumbSize;
  final double borderRadius;
  final BoxFit fit;

  @override
  State<ScreenshotThumbnail> createState() => _ScreenshotThumbnailState();
}

class _ScreenshotThumbnailState extends State<ScreenshotThumbnail> {
  Uint8List? _bytes;
  bool _failed = false;
  _PendingThumbJob? _activeJob;

  String get _cacheKey => '${widget.assetId}_${widget.thumbSize}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant ScreenshotThumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.assetId != widget.assetId ||
        oldWidget.thumbSize != widget.thumbSize) {
      _ThumbnailPipeline.cancel(_activeJob);
      _activeJob = null;
      _bytes = null;
      _failed = false;
      _load();
    }
  }

  @override
  void dispose() {
    _ThumbnailPipeline.cancel(_activeJob);
    _activeJob = null;
    super.dispose();
  }

  void _load() {
    final cached = _ThumbnailPipeline.getCachedBytes(_cacheKey);
    if (cached != null) {
      _bytes = cached;
      return;
    }

    _activeJob = _ThumbnailPipeline.enqueue(
      assetId: widget.assetId,
      thumbSize: widget.thumbSize,
      onDone: (bytes) {
        if (!mounted) return;
        setState(() {
          if (bytes != null && bytes.isNotEmpty) {
            _bytes = bytes;
            _failed = false;
          } else {
            _failed = true;
          }
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return RepaintBoundary(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(widget.borderRadius),
        child: Container(
          color: palette.cardSubtle,
          child: _bytes != null
              ? Image.memory(
                  _bytes!,
                  fit: widget.fit,
                  cacheWidth: widget.thumbSize,
                  gaplessPlayback: true,
                  filterQuality: FilterQuality.low,
                )
              : Center(
                  child: Icon(
                    _failed ? LucideIcons.imageOff : LucideIcons.image,
                    size: 20,
                    color: palette.textSecondary.withValues(alpha: 0.55),
                  ),
                ),
        ),
      ),
    );
  }
}
