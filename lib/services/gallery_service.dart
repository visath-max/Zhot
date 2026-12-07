import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:photo_manager/photo_manager.dart';

/// Handles Android gallery access via `photo_manager`:
/// - Requests image permissions cleanly
/// - Locates the Screenshots folder across OEMs (Pixel, Samsung, Xiaomi, OnePlus)
/// - Loads cached thumbnails & files
/// - Invokes Android 11+ Scoped Storage single-popup Batch Trash
class GalleryService {
  const GalleryService();

  Future<bool> hasPermission() async {
    final state = await PhotoManager.getPermissionState(
      requestOption: const PermissionRequestOption(
        androidPermission: AndroidPermission(
          type: RequestType.image,
          mediaLocation: true,
        ),
      ),
    );
    return state.hasAccess;
  }

  Future<bool> requestPermission() async {
    final state = await PhotoManager.requestPermissionExtend(
      requestOption: const PermissionRequestOption(
        androidPermission: AndroidPermission(
          type: RequestType.image,
          mediaLocation: true,
        ),
      ),
    );
    return state.hasAccess;
  }

  Future<void> openAppSettings() async {
    await PhotoManager.openSetting();
  }

  /// Fetches all image assets inside the device's Screenshots album(s).
  /// Falls back gracefully if an OEM splits Screenshots across DCIM/Pictures.
  Future<List<AssetEntity>> fetchScreenshotAssets() async {
    final albums = await PhotoManager.getAssetPathList(
      type: RequestType.image,
      filterOption: FilterOptionGroup(
        orders: [
          const OrderOption(
            type: OrderOptionType.createDate,
            asc: false,
          ),
        ],
      ),
    );

    if (albums.isEmpty) return const [];

    // Match all albums whose name indicates Screenshots (handles Samsung, MIUI, Pixel, etc.)
    final screenshotAlbums = albums.where((album) {
      if (album.isAll) return false;
      final lower = album.name.trim().toLowerCase();
      return lower == 'screenshots' ||
          lower == 'screenshot' ||
          lower.contains('screenshot');
    }).toList(growable: false);

    final targetAlbums = screenshotAlbums.isNotEmpty
        ? screenshotAlbums
        : <AssetPathEntity>[];

    if (targetAlbums.isEmpty) {
      return const [];
    }

    final seenIds = <String>{};
    final collected = <AssetEntity>[];

    for (final album in targetAlbums) {
      final total = await album.assetCountAsync;
      if (total == 0) continue;

      const pageSize = 200;
      for (int page = 0; page * pageSize < total; page++) {
        final items = await album.getAssetListPaged(
          page: page,
          size: pageSize,
        );
        for (final asset in items) {
          if (seenIds.add(asset.id)) {
            collected.add(asset);
          }
        }
      }
    }

    collected.sort((a, b) => b.createDateTime.compareTo(a.createDateTime));
    return collected;
  }

  /// Fetches recent Camera / DCIM photos for the optional Study Board & Notes
  /// scanner (excluding Screenshots). [maxAgeDays] == 0 fetches all history.
  Future<List<AssetEntity>> fetchCameraAssets({int maxAgeDays = 90}) async {
    final albums = await PhotoManager.getAssetPathList(
      type: RequestType.image,
      filterOption: FilterOptionGroup(
        orders: [
          const OrderOption(
            type: OrderOptionType.createDate,
            asc: false,
          ),
        ],
      ),
    );
    if (albums.isEmpty) return const [];

    final cameraAlbums = albums.where((album) {
      if (album.isAll) return false;
      final lower = album.name.trim().toLowerCase();
      if (lower.contains('screenshot')) return false;
      return lower == 'camera' ||
          lower == 'dcim' ||
          lower.contains('camera') ||
          lower.contains('notes') ||
          lower.contains('documents');
    }).toList(growable: false);

    if (cameraAlbums.isEmpty) return const [];

    final cutoff = maxAgeDays > 0
        ? DateTime.now().subtract(Duration(days: maxAgeDays))
        : null;

    final seenIds = <String>{};
    final collected = <AssetEntity>[];

    for (final album in cameraAlbums) {
      final total = await album.assetCountAsync;
      if (total == 0) continue;

      const pageSize = 200;
      for (int page = 0; page * pageSize < total; page++) {
        final items = await album.getAssetListPaged(page: page, size: pageSize);
        bool reachedCutoff = false;
        for (final asset in items) {
          if (cutoff != null && asset.createDateTime.isBefore(cutoff)) {
            reachedCutoff = true;
            break;
          }
          if (seenIds.add(asset.id)) {
            collected.add(asset);
          }
        }
        if (reachedCutoff) break;
      }
    }

    // Chronological order so 60-minute lecture session clustering is natural
    collected.sort((a, b) => a.createDateTime.compareTo(b.createDateTime));
    return collected;
  }

  /// Looks up a single [AssetEntity] by its MediaStore ID.
  Future<AssetEntity?> getAssetById(String assetId) async {
    return AssetEntity.fromId(assetId);
  }

  /// Moves a batch of screenshots to the Android system Trash in a single
  /// system confirmation dialog (Android 11+ Scoped Storage compliant).
  /// Returns the list of asset IDs successfully trashed.
  Future<List<String>> moveToTrash(List<String> assetIds) async {
    if (assetIds.isEmpty) return const [];

    final entities = <AssetEntity>[];
    for (final id in assetIds) {
      final entity = await AssetEntity.fromId(id);
      if (entity != null) {
        entities.add(entity);
      }
    }
    if (entities.isEmpty) return const [];

    if (Platform.isAndroid) {
      try {
        final trashed = await PhotoManager.editor.android.moveToTrash(entities);
        if (trashed.isNotEmpty) return trashed;
      } catch (e) {
        debugPrint('Android moveToTrash fallback: $e');
      }
    }

    // Fallback for older Android API levels (< 30) where trash API is absent
    return PhotoManager.editor.deleteWithIds(
      entities.map((e) => e.id).toList(growable: false),
    );
  }
}
