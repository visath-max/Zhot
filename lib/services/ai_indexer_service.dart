import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:google_mlkit_image_labeling/google_mlkit_image_labeling.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:intl/intl.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:zhot/data/db/zhot_database.dart';
import 'package:zhot/data/models/screenshot_category.dart';
import 'package:zhot/data/models/screenshot_record.dart';
import 'package:zhot/data/models/study_pack.dart';
import 'package:zhot/services/gallery_service.dart';
import 'package:zhot/services/regex_classifier_service.dart';
import 'package:zhot/services/short_notes_service.dart';
import 'package:zhot/services/study_note_detector.dart';

@immutable
class IndexingProgress {
  const IndexingProgress({
    required this.isRunning,
    required this.processed,
    required this.total,
    required this.newlyIndexed,
    required this.removedStale,
  });

  final bool isRunning;
  final int processed;
  final int total;
  final int newlyIndexed;
  final int removedStale;

  static const idle = IndexingProgress(
    isRunning: false,
    processed: 0,
    total: 0,
    newlyIndexed: 0,
    removedStale: 0,
  );

  double get fraction => total <= 0 ? 0 : (processed / total).clamp(0.0, 1.0);
}

/// Battery-safe Smart Delta Scanner + Dual Offline AI Pipeline:
/// 1. Diffs device Screenshots against SQLite so existing shots are never re-scanned.
/// 2. Prunes screenshots deleted outside the app.
/// 3. Processes only new/modified screenshots in small batches (20 per batch):
///    - ML Kit Text Recognition (OCR)
///    - ML Kit Image Labeling (Visual tags)
///    - SHA-256 byte hash (Exact duplicate detection)
///    - Deterministic Regex Classifier + Entity Extractor
class AiIndexerService {
  AiIndexerService({
    required this.database,
    this.galleryService = const GalleryService(),
    this.classifier = const RegexClassifierService(),
    this.studyDetector = const StudyNoteDetector(),
    this.shortNotesService = const ShortNotesService(),
  });

  final ZhotDatabase database;
  final GalleryService galleryService;
  final RegexClassifierService classifier;
  final StudyNoteDetector studyDetector;
  final ShortNotesService shortNotesService;

  static const int batchSize = 20;

  bool _isCancelled = false;

  void cancel() {
    _isCancelled = true;
  }

  Future<IndexingProgress> runDeltaScan({
    void Function(IndexingProgress progress)? onProgress,
    int? maxItemsToScan,
  }) async {
    _isCancelled = false;

    final assets = await galleryService.fetchScreenshotAssets();
    final existingTimestamps =
        database.getIndexedAssetTimestamps(source: MediaSource.screenshots);

    // 1. Prune records whose underlying screenshots no longer exist on device
    final liveIds = assets.map((a) => a.id).toSet();
    final staleIds = existingTimestamps.keys
        .where((id) => !liveIds.contains(id))
        .toList(growable: false);
    if (staleIds.isNotEmpty) {
      database.deleteByIds(staleIds);
    }

    // 2. Identify strictly new or modified screenshots
    var pending = <AssetEntity>[];
    for (final asset in assets) {
      final knownModified = existingTimestamps[asset.id];
      final currentModified = asset.modifiedDateTime.millisecondsSinceEpoch;
      if (knownModified == null || knownModified != currentModified) {
        pending.add(asset);
      }
    }

    if (maxItemsToScan != null && pending.length > maxItemsToScan) {
      pending = pending.take(maxItemsToScan).toList(growable: false);
    }

    if (pending.isEmpty) {
      final done = IndexingProgress(
        isRunning: false,
        processed: 0,
        total: 0,
        newlyIndexed: 0,
        removedStale: staleIds.length,
      );
      onProgress?.call(done);
      return done;
    }

    final textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);
    final imageLabeler = ImageLabeler(
      options: ImageLabelerOptions(confidenceThreshold: 0.65),
    );

    int processed = 0;
    int newlyIndexed = 0;
    final total = pending.length;

    onProgress?.call(
      IndexingProgress(
        isRunning: true,
        processed: 0,
        total: total,
        newlyIndexed: 0,
        removedStale: staleIds.length,
      ),
    );

    try {
      for (int start = 0; start < total; start += batchSize) {
        if (_isCancelled) break;

        final end = (start + batchSize < total) ? start + batchSize : total;
        final slice = pending.sublist(start, end);
        final batchRecords = <ScreenshotRecord>[];

        for (final asset in slice) {
          if (_isCancelled) break;

          try {
            final record = await _processAsset(
              asset: asset,
              textRecognizer: textRecognizer,
              imageLabeler: imageLabeler,
            );
            if (record != null) {
              batchRecords.add(record);
              newlyIndexed++;
            }
          } catch (e) {
            debugPrint('Zhot indexer skipped asset ${asset.id}: $e');
          } finally {
            processed++;
            onProgress?.call(
              IndexingProgress(
                isRunning: true,
                processed: processed,
                total: total,
                newlyIndexed: newlyIndexed,
                removedStale: staleIds.length,
              ),
            );
          }
        }

        if (batchRecords.isNotEmpty) {
          database.upsertBatch(batchRecords);
        }

        // Brief yield between batches to keep UI silky smooth & phone cool
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }
    } finally {
      try {
        await textRecognizer.close();
      } catch (e) {
        debugPrint('TextRecognizer close warning: $e');
      }
      try {
        await imageLabeler.close();
      } catch (e) {
        debugPrint('ImageLabeler close warning: $e');
      }
    }

    final finished = IndexingProgress(
      isRunning: false,
      processed: processed,
      total: total,
      newlyIndexed: newlyIndexed,
      removedStale: staleIds.length,
    );
    onProgress?.call(finished);
    return finished;
  }

  /// Scans Camera photos for whiteboards, projector slides, and notebook pages:
  /// - Skips selfies/food via [StudyNoteDetector] and caches skipped IDs so they
  ///   are never re-processed.
  /// - Auto-clusters study photos taken within 60 minutes into Lecture Packs.
  Future<IndexingProgress> runCameraStudyScan({
    int maxAgeDays = 90,
    void Function(IndexingProgress progress)? onProgress,
    int? maxItemsToScan,
  }) async {
    _isCancelled = false;

    final assets = await galleryService.fetchCameraAssets(
      maxAgeDays: maxAgeDays,
    );
    final scannedCache = database.getScannedCameraTimestamps();

    var pending = <AssetEntity>[];
    for (final asset in assets) {
      final knownMod = scannedCache[asset.id];
      final currentMod = asset.modifiedDateTime.millisecondsSinceEpoch;
      if (knownMod == null || knownMod != currentMod) {
        pending.add(asset);
      }
    }

    if (maxItemsToScan != null && pending.length > maxItemsToScan) {
      pending = pending.take(maxItemsToScan).toList(growable: false);
    }

    if (pending.isEmpty) {
      const done = IndexingProgress.idle;
      onProgress?.call(done);
      return done;
    }

    final textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);
    final imageLabeler = ImageLabeler(
      options: ImageLabelerOptions(confidenceThreshold: 0.60),
    );

    int processed = 0;
    int newlyFoundBoards = 0;
    final total = pending.length;
    const studyBatchSize = 15;

    onProgress?.call(
      IndexingProgress(
        isRunning: true,
        processed: 0,
        total: total,
        newlyIndexed: 0,
        removedStale: 0,
      ),
    );

    try {
      for (int start = 0; start < total; start += studyBatchSize) {
        if (_isCancelled) break;

        final end =
            (start + studyBatchSize < total) ? start + studyBatchSize : total;
        final slice = pending.sublist(start, end);
        final acceptedRecords = <ScreenshotRecord>[];
        final inspectedMarkers =
            <({String assetId, int modifiedAtMs, bool isStudyNote})>[];

        for (final asset in slice) {
          if (_isCancelled) break;

          bool isStudyNote = false;
          try {
            final baseRecord = await _processAsset(
              asset: asset,
              textRecognizer: textRecognizer,
              imageLabeler: imageLabeler,
              source: MediaSource.cameraStudy,
            );

            if (baseRecord != null &&
                studyDetector.isStudyBoardOrNote(
                  ocrText: baseRecord.ocrText,
                  visualLabels: baseRecord.visualLabels,
                  detectedCategory: baseRecord.category,
                )) {
              isStudyNote = true;
              final packId = _resolveOrCreateLecturePack(baseRecord);
              acceptedRecords.add(
                ScreenshotRecord(
                  assetId: baseRecord.assetId,
                  fileName: baseRecord.fileName,
                  createdAtMs: baseRecord.createdAtMs,
                  modifiedAtMs: baseRecord.modifiedAtMs,
                  fileSizeBytes: baseRecord.fileSizeBytes,
                  width: baseRecord.width,
                  height: baseRecord.height,
                  ocrText: baseRecord.ocrText,
                  visualLabels: baseRecord.visualLabels,
                  category: ScreenshotCategory.notes,
                  sha256Hash: baseRecord.sha256Hash,
                  isOtp: false,
                  entities: baseRecord.entities,
                  indexedAtMs: baseRecord.indexedAtMs,
                  source: MediaSource.cameraStudy,
                  packId: packId,
                ),
              );
              newlyFoundBoards++;
            }
          } catch (e) {
            debugPrint('Zhot study scanner skipped ${asset.id}: $e');
          } finally {
            inspectedMarkers.add((
              assetId: asset.id,
              modifiedAtMs: asset.modifiedDateTime.millisecondsSinceEpoch,
              isStudyNote: isStudyNote,
            ));
            processed++;
            onProgress?.call(
              IndexingProgress(
                isRunning: true,
                processed: processed,
                total: total,
                newlyIndexed: newlyFoundBoards,
                removedStale: 0,
              ),
            );
          }
        }

        if (acceptedRecords.isNotEmpty) {
          database.upsertBatch(acceptedRecords);
        }
        if (inspectedMarkers.isNotEmpty) {
          database.markCameraAssetsScanned(inspectedMarkers);
        }

        await Future<void>.delayed(const Duration(milliseconds: 25));
      }
    } finally {
      try {
        await textRecognizer.close();
      } catch (e) {
        debugPrint('Study TextRecognizer close warning: $e');
      }
      try {
        await imageLabeler.close();
      } catch (e) {
        debugPrint('Study ImageLabeler close warning: $e');
      }
    }

    final finished = IndexingProgress(
      isRunning: false,
      processed: processed,
      total: total,
      newlyIndexed: newlyFoundBoards,
      removedStale: 0,
    );
    onProgress?.call(finished);
    return finished;
  }

  String _resolveOrCreateLecturePack(ScreenshotRecord record) {
    final nearby = database.findNearbyStudyPack(
      record.createdAtMs,
      windowMinutes: 60,
    );
    if (nearby != null) {
      final updatedMs = record.createdAtMs > nearby.updatedAtMs
          ? record.createdAtMs
          : nearby.updatedAtMs;
      database.upsertStudyPack(nearby.copyWith(updatedAtMs: updatedMs));
      return nearby.packId;
    }

    final created = record.createdAt;
    final suggestedTitle =
        shortNotesService.suggestTopicTitle([record.ocrText]);
    final fallbackTitle =
        'Lecture • ${DateFormat('MMM d, h:mm a').format(created)}';
    final packId = 'pack_${record.createdAtMs}_${record.assetId.hashCode}';

    database.upsertStudyPack(
      StudyPack(
        packId: packId,
        title: suggestedTitle ?? fallbackTitle,
        subject: 'General',
        createdAtMs: record.createdAtMs,
        updatedAtMs: record.createdAtMs,
      ),
    );
    return packId;
  }

  Future<ScreenshotRecord?> _processAsset({
    required AssetEntity asset,
    required TextRecognizer textRecognizer,
    required ImageLabeler imageLabeler,
    String source = MediaSource.screenshots,
  }) async {
    final File? file = await asset.file;
    if (file == null || !await file.exists()) {
      return null;
    }

    final int fileSize = await file.length();
    final inputImage = InputImage.fromFilePath(file.path);

    // Run OCR + Visual Labeling + SHA-256 byte hash
    String ocrText = '';
    try {
      final recognized = await textRecognizer.processImage(inputImage);
      ocrText = recognized.text.trim();
    } catch (e) {
      debugPrint('OCR failed for ${asset.id}: $e');
    }

    final visualLabels = <String>[];
    try {
      final labels = await imageLabeler.processImage(inputImage);
      for (final label in labels.take(8)) {
        final cleaned = label.label.trim();
        if (cleaned.isNotEmpty) {
          visualLabels.add(cleaned);
        }
      }
    } catch (e) {
      debugPrint('Image labeling failed for ${asset.id}: $e');
    }

    String shaHash = '';
    try {
      final digest = await sha256.bind(file.openRead()).first;
      shaHash = digest.toString();
    } catch (e) {
      debugPrint('SHA-256 failed for ${asset.id}: $e');
    }

    final classification = classifier.classify(
      ocrText: ocrText,
      visualLabels: visualLabels,
    );

    final fileName = (asset.title ?? '').trim().isNotEmpty
        ? asset.title!.trim()
        : file.uri.pathSegments.last;

    return ScreenshotRecord(
      assetId: asset.id,
      fileName: fileName,
      createdAtMs: asset.createDateTime.millisecondsSinceEpoch,
      modifiedAtMs: asset.modifiedDateTime.millisecondsSinceEpoch,
      fileSizeBytes: fileSize,
      width: asset.width,
      height: asset.height,
      ocrText: ocrText,
      visualLabels: visualLabels,
      category: classification.category,
      sha256Hash: shaHash,
      isOtp: classification.isOtp,
      entities: classification.entities,
      indexedAtMs: DateTime.now().millisecondsSinceEpoch,
      source: source,
    );
  }
}
