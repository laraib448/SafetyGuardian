import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

/// Drives the core Emergency SOS cascade described in the proposal:
///
/// 1. SMS every trusted contact immediately with a live-location link.
/// 2. Call trusted contacts one by one ("sequential" cascade).
/// 3. If nobody responds (or if `sequential` is false), fall back to the
///    local police emergency number (15).
/// 4. Keep broadcasting live GPS to Firestore (`sos_sessions/{uid}`) for the
///    duration of the emergency so contacts/police can follow along, mirroring
///    Companion Mode's live-location pattern.
///
/// Trusted contacts are persisted locally via SharedPreferences (Module 6 —
/// Manage Contacts) rather than Firestore, since they're private to the
/// device/user and don't need to be queried by anyone else.
class SosService {
  static const String policeEmergencyNumber = '15';
  static const String _contactsKey = 'trusted_contacts';

  // Singleton: contacts + active-session state should be shared across every
  // screen that touches SOS (Emergency screen, Companion Mode, Distress
  // Detection, Manage Contacts).
  static final SosService _instance = SosService._internal();
  factory SosService() => _instance;
  SosService._internal();

  List<Map<String, String>> trustedContacts = [];
  bool _active = false;
  StreamSubscription<Position>? _locationSub;

  bool get isActive => _active;

  Future<void> loadContacts() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_contactsKey);
    if (raw == null) {
      trustedContacts = [];
      return;
    }
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      trustedContacts =
          decoded.map((e) => Map<String, String>.from(e as Map)).toList();
    } catch (_) {
      trustedContacts = [];
    }
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_contactsKey, jsonEncode(trustedContacts));
  }

  Future<void> addContact(String name, String phone) async {
    trustedContacts.add({'name': name, 'phone': phone});
    await _persist();
  }

  Future<void> removeContact(int index) async {
    if (index < 0 || index >= trustedContacts.length) return;
    trustedContacts.removeAt(index);
    await _persist();
  }

  Future<void> reorderContacts(int oldIndex, int newIndex) async {
    if (oldIndex < newIndex) newIndex -= 1;
    final item = trustedContacts.removeAt(oldIndex);
    trustedContacts.insert(newIndex, item);
    await _persist();
  }

  /// Runs the SOS cascade.
  ///
  /// [sequential] = true dials every trusted contact one after another
  /// (pausing between each to let it ring out) before falling back to
  /// police — used by Emergency SOS and Companion Mode's deviation alert.
  /// [sequential] = false only tries the first contact before going
  /// straight to police — used by Distress Detection's faster response.
  Future<void> startSos({bool sequential = false}) async {
    _active = true;
    await loadContacts();

    final position = await _safeGetPosition();
    final mapsLink = position != null
        ? 'https://maps.google.com/?q=${position.latitude},${position.longitude}'
        : 'location unavailable';

    await _writeSosStart(position);
    _startLocationBroadcast();

    final message =
        'EMERGENCY: I need help. My live location: $mapsLink — sent via SafetyGuardian.';

    // 1) SMS every trusted contact immediately.
    for (final contact in trustedContacts) {
      await _sendSms(contact['phone'] ?? '', message);
    }

    // 2) Call contacts — one at a time if sequential, else just the first.
    final contactsToCall =
        sequential ? trustedContacts : trustedContacts.take(1).toList();
    for (final contact in contactsToCall) {
      if (!_active) return;
      await _call(contact['phone'] ?? '');
      await Future.delayed(const Duration(seconds: 20));
    }

    // 3) Always fall back to police emergency number.
    if (_active) {
      await _call(policeEmergencyNumber);
    }
  }

  Future<void> stopSos() async {
    _active = false;
    await _locationSub?.cancel();
    _locationSub = null;
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      await FirebaseFirestore.instance
          .collection('sos_sessions')
          .doc(user.uid)
          .set({
        'active': false,
        'endedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    }
  }

  Future<Position?> _safeGetPosition() async {
    try {
      return await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      ).timeout(const Duration(seconds: 6));
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeSosStart(Position? position) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    await FirebaseFirestore.instance
        .collection('sos_sessions')
        .doc(user.uid)
        .set({
      'userId': user.uid,
      'userEmail': user.email,
      'active': true,
      'startedAt': FieldValue.serverTimestamp(),
      if (position != null)
        'location': {'lat': position.latitude, 'lng': position.longitude},
    }, SetOptions(merge: true));
  }

  void _startLocationBroadcast() {
    _locationSub?.cancel();
    _locationSub = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 10,
      ),
    ).listen((pos) {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;
      FirebaseFirestore.instance.collection('sos_sessions').doc(user.uid).set(
        {
          'location': {
            'lat': pos.latitude,
            'lng': pos.longitude,
            'updatedAt': FieldValue.serverTimestamp(),
          },
        },
        SetOptions(merge: true),
      );
    });
  }

  Future<void> _call(String phone) async {
    if (phone.isEmpty) return;
    final uri = Uri(scheme: 'tel', path: phone);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  Future<void> _sendSms(String phone, String message) async {
    if (phone.isEmpty) return;
    final uri = Uri(
      scheme: 'sms',
      path: phone,
      queryParameters: {'body': message},
    );
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }
}