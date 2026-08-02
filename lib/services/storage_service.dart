import 'dart:io';

import 'package:firebase_storage/firebase_storage.dart';

/// Thin wrapper around Firebase Storage.
///
/// Report images currently upload via ImgBB directly (see
/// `IncidentReportScreen.uploadToImgBB`) to keep everything on a free tier
/// without needing a Firebase Storage billing plan. This service is kept
/// available for any flow that should instead store files in the app's own
/// Firebase Storage bucket (e.g. verification selfies, evidence backups).
class StorageService {
  final FirebaseStorage _storage = FirebaseStorage.instance;

  Future<String?> uploadFile(File file, String path) async {
    try {
      final ref = _storage.ref().child(path);
      final task = await ref.putFile(file);
      return await task.ref.getDownloadURL();
    } catch (e) {
      return null;
    }
  }

  Future<void> deleteFile(String path) async {
    try {
      await _storage.ref().child(path).delete();
    } catch (_) {
      // Best-effort cleanup; ignore if already gone or permission denied.
    }
  }
}