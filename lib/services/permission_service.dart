import 'dart:io';
import 'package:permission_handler/permission_handler.dart';

class PermissionService {
  Future<bool> requestStoragePermission() async {
    if (!Platform.isAndroid) return true;

    // Request both; the OS determines which is needed based on API level.
    // READ_MEDIA_VIDEO (API 33+) or READ_EXTERNAL_STORAGE (API 26–32).
    final statuses = await [Permission.storage, Permission.videos].request();

    return statuses[Permission.storage]!.isGranted || statuses[Permission.videos]!.isGranted;
  }

  Future<bool> isPermissionGranted() async {
    if (!Platform.isAndroid) return true;
    return await Permission.storage.isGranted || await Permission.videos.isGranted;
  }

  /// Deleting files the app didn't create: "All files access" on Android 11+,
  /// WRITE_EXTERNAL_STORAGE (via Permission.storage) below that.
  Future<bool> requestDeletePermission() async {
    if (!Platform.isAndroid) return true;
    final manage = await Permission.manageExternalStorage.request();
    if (!manage.isRestricted) return manage.isGranted; // restricted = below API 30
    return Permission.storage.request().isGranted;
  }

  Future<void> openSettings() => openAppSettings();
}
