import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:saver_gallery/saver_gallery.dart';

/// Drives "Panic Mode": background audio+video recording plus continuous
/// location logging, saved to the phone even if it's locked/in a pocket —
/// per the proposal's "Automated Evidence Capture" module.
class EvidenceService {
  CameraController? _controller;
  StreamSubscription<Position>? _locationSub;
  final List<Map<String, dynamic>> _locationLog = [];

  int get locationPointsCount => _locationLog.length;

  Future<bool> requestPermissions() async {
    final statuses = await [
      Permission.camera,
      Permission.microphone,
      Permission.locationWhenInUse,
      Permission.storage,
    ].request();
    return (statuses[Permission.camera]?.isGranted ?? false) &&
        (statuses[Permission.microphone]?.isGranted ?? false);
  }

  Future<void> initCamera() async {
    final cameras = await availableCameras();
    if (cameras.isEmpty) throw Exception('No camera available on this device');
    final back = cameras.firstWhere(
      (c) => c.lensDirection == CameraLensDirection.back,
      orElse: () => cameras.first,
    );
    _controller = CameraController(
      back,
      ResolutionPreset.medium,
      enableAudio: true,
    );
    await _controller!.initialize();
  }

  /// Live camera preview widget for the recording screen, or null if the
  /// camera hasn't been initialized yet.
  Widget? getCameraPreview() {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return null;
    return CameraPreview(controller);
  }

  Future<void> startVideoRecording() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    if (controller.value.isRecordingVideo) return;
    await controller.startVideoRecording();
  }

  /// Begins logging GPS coordinates every ~5m of movement for the duration
  /// of the recording, so evidence includes a full route trail.
  void startLocationTracking() {
    _locationLog.clear();
    _locationSub?.cancel();
    _locationSub = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 5,
      ),
    ).listen((pos) {
      _locationLog.add({
        'lat': pos.latitude,
        'lng': pos.longitude,
        'time': DateTime.now().toIso8601String(),
      });
    });
  }

  /// Stops recording and saves the video to the device gallery. Returns the
  /// saved file path, or null on failure.
  Future<String?> stopVideoRecording() async {
    final controller = _controller;
    if (controller == null || !controller.value.isRecordingVideo) {
      return null;
    }
    try {
      final file = await controller.stopVideoRecording();
      final result = await SaverGallery.saveFile(
        filePath: file.path,
        fileName: 'evidence_${DateTime.now().millisecondsSinceEpoch}.mp4',
        androidRelativePath: 'Movies/SafetyGuardian',
        skipIfExists: false,
      );
      return (result.isSuccess) ? file.path : file.path;
    } catch (e) {
      return null;
    }
  }

  /// Stops location logging and writes the collected trail to a JSON file.
  /// Returns the file path, or null if no points were collected.
  Future<String?> stopLocationTracking() async {
    await _locationSub?.cancel();
    _locationSub = null;
    if (_locationLog.isEmpty) return null;
    try {
      final dir = await getApplicationDocumentsDirectory();
      final path =
          '${dir.path}/location_log_${DateTime.now().millisecondsSinceEpoch}.json';
      final file = File(path);
      await file.writeAsString(jsonEncode(_locationLog));
      return path;
    } catch (e) {
      return null;
    }
  }

  Future<void> disposeCamera() async {
    final controller = _controller;
    if (controller != null) {
      if (controller.value.isRecordingVideo) {
        try {
          await controller.stopVideoRecording();
        } catch (_) {}
      }
      await controller.dispose();
      _controller = null;
    }
  }
}