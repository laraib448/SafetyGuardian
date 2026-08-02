import 'dart:io';

import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

/// Result of a face-verification check on a selfie.
class FaceVerifyResult {
  final bool verified;
  final String reason;
  const FaceVerifyResult(this.verified, this.reason);
}

/// Runs on-device ML Kit face detection on a verification selfie before a
/// non-anonymous ("Tier 2 / verified") incident report is accepted, per the
/// proposal's "secure CNIC + face verification" authenticity check.
///
/// This confirms a single, clear, appropriately-sized face is present — it
/// does not (and cannot, on-device with ML Kit alone) confirm the face
/// matches a specific CNIC photo; that would need a server-side face-match
/// API and is flagged as a future extension point.
class FaceService {
  static Future<FaceVerifyResult> verifyFace(File imageFile) async {
    final detector = FaceDetector(
      options: FaceDetectorOptions(
        performanceMode: FaceDetectorMode.accurate,
        enableClassification: false,
        enableLandmarks: false,
      ),
    );
    try {
      final inputImage = InputImage.fromFile(imageFile);
      final faces = await detector.processImage(inputImage);

      if (faces.isEmpty) {
        return const FaceVerifyResult(
          false,
          'No face detected. Please retake the selfie in good lighting.',
        );
      }
      if (faces.length > 1) {
        return const FaceVerifyResult(
          false,
          'Multiple faces detected. Make sure only you are in frame.',
        );
      }

      final box = faces.first.boundingBox;
      if (box.width < 80 || box.height < 80) {
        return const FaceVerifyResult(
          false,
          'Face too small/far away. Move closer and retake.',
        );
      }

      return const FaceVerifyResult(true, 'Face verified successfully.');
    } catch (e) {
      return FaceVerifyResult(false, 'Verification failed: $e');
    } finally {
      await detector.close();
    }
  }
}