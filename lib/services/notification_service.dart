import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

/// Must be a top-level (or static) function — the firebase_messaging plugin
/// runs it in a separate background isolate, so it can't be an instance
/// method. Registered in main.dart via
/// `FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler)`.
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  // Background/terminated-state pushes are shown by the OS notification
  // tray automatically; this is the hook for any extra background logic
  // (e.g. local analytics) if needed later.
}

/// Handles push notifications ("User Gets Notification" step in the
/// methodology diagram — report status updates, AI safety alerts, feedback).
/// Keeps the signed-in user's FCM token saved in Firestore so a Cloud
/// Function can target them when a report's status changes or the admin
/// dashboard sends feedback.
class NotificationService {
  static final FirebaseMessaging _messaging = FirebaseMessaging.instance;

  static Future<void> init() async {
    await _messaging.requestPermission(alert: true, badge: true, sound: true);

    // Foreground messages don't show a system tray notification by default
    // on Android; hook up a local notification/snackbar here if desired.
    FirebaseMessaging.onMessage.listen((message) {});
  }

  /// Fire-and-forget: called on every auth state rebuild in main.dart so the
  /// token stays fresh even if it rotates.
  static Future<void> saveToken() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    try {
      final token = await _messaging.getToken();
      if (token == null) return;
      await FirebaseFirestore.instance.collection('users').doc(user.uid).set(
        {
          'fcmToken': token,
          'tokenUpdatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
    } catch (_) {
      // Non-critical — silently skip if it fails (e.g. no network yet).
    }
  }
}