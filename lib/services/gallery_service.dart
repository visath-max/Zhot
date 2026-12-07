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

    final screenshotAlbums = albums.where((album) {
      if (album.isAll) return false;
      final lower = album.name.trim().toLowerCase();
      return lower == 'screenshots' ||
          lower == 'screenshot' ||
          lower.contains('screenshot');
    }).toList(growable: false);

    if (screenshotAlbums.isEmpty) return const [];

    final seenIds = <String>{};
    final collected = <AssetEntity>[];

    for (final album in screenshotAlbums) {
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

  Future<AssetEntity?> getAssetById(String assetId) async {
    return AssetEntity.fromId(assetId);
  }

  /// Moves a batch of screenshots to the Android system Trash in a single
  /// system confirmation dialog (Android 11+ Scoped Storage compliant).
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

    return PhotoManager.editor.deleteWithIds(
      entities.map((e) => e.id).toList(growable: false),
    );
  }
}
