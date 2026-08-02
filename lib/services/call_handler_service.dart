import 'dart:async';

import 'package:phone_state/phone_state.dart';

/// Watches incoming call state while an emergency is active.
///
/// Per the proposal's "Auto-Call Features": while emergency mode is on,
/// incoming calls should be auto-rejected and answered instead with a
/// status ("I'm Safe" / "Help Needed") the user picked. Silent, automatic
/// call rejection needs a native Android `CallScreeningService` (no pure-Dart
/// package can do this reliably across OEMs), so this service focuses on the
/// cross-platform part: tracking emergency status and detecting incoming
/// calls so the UI can react (and so a native call-screening integration has
/// a single source of truth to read from).
class CallHandlerService {
  static final CallHandlerService _instance = CallHandlerService._internal();
  factory CallHandlerService() => _instance;
  CallHandlerService._internal();

  StreamSubscription<PhoneState>? _sub;
  bool _emergencyMode = false;
  String _responseStatus = 'waiting'; // waiting | safe | help

  bool get emergencyMode => _emergencyMode;
  String get responseStatus => _responseStatus;

  /// [emergencyActive] seeds the initial emergency flag when listening
  /// starts (e.g. Emergency SOS screen calls this right as the cascade
  /// begins).
  void startListening(bool emergencyActive) {
    _emergencyMode = emergencyActive;
    _sub?.cancel();
    try {
      _sub = PhoneState.stream.listen((state) {
        if (!_emergencyMode) return;
        if (state.status == PhoneStateStatus.CALL_INCOMING) {
          // Emergency active + incoming call: this is the hook point for a
          // native CallScreeningService to auto-reject and auto-reply with
          // the current [_responseStatus].
        }
      });
    } catch (_) {
      // Some devices/OS versions restrict call-state listening without the
      // READ_PHONE_STATE permission being granted yet; fail silently so the
      // rest of the SOS flow still works.
    }
  }

  void setEmergencyMode(bool active) {
    _emergencyMode = active;
  }

  void setResponseStatus(String status) {
    _responseStatus = status;
  }

  void stopListening() {
    _sub?.cancel();
    _sub = null;
    _emergencyMode = false;
  }
}