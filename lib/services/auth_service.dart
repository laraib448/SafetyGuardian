import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

class AuthService {
  static bool _googleInitialized = false;

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final GoogleSignIn _googleSignIn = GoogleSignIn.instance;

  Future<void> _initializeGoogleSignIn() async {
    if (_googleInitialized) return;
    await _googleSignIn.initialize();
    _googleInitialized = true;
  }

  // Check if logged-in user is police
  Future<bool> isPolice() async {
    User? user = _auth.currentUser;
    if (user == null) return false;

    if (user.email?.contains('@police.gov.pk') == true) {
      return true;
    }

    return false;
  }

  // Get current user role
  Future<String> getUserRole() async {
    User? user = _auth.currentUser;
    if (user == null) return 'none';

    if (user.email?.contains('@police.gov.pk') == true) {
      return 'police';
    }
    return 'citizen';
  }

  Future<UserCredential> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final credential = await _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password.trim(),
    );

    await _ensureUserProfile(credential.user);
    return credential;
  }

  Future<UserCredential?> signInWithGoogle() async {
    if (kIsWeb) {
      final provider = GoogleAuthProvider();
      final userCredential = await _auth.signInWithPopup(provider);
      await _ensureUserProfile(userCredential.user);
      return userCredential;
    }

    await _initializeGoogleSignIn();

    final googleUser = await _googleSignIn.authenticate();
    final googleAuth = googleUser.authentication;
    final idToken = googleAuth.idToken;

    if (idToken == null) {
      throw FirebaseAuthException(
        code: 'google-signin-failed',
        message: 'Google sign-in did not return an ID token.',
      );
    }

    final credential = GoogleAuthProvider.credential(idToken: idToken);

    final userCredential = await _auth.signInWithCredential(credential);
    await _ensureUserProfile(userCredential.user);
    return userCredential;
  }

  Future<void> signOut() async {
    await _auth.signOut();
    await _googleSignIn.signOut();
  }

  Future<void> _ensureUserProfile(User? user) async {
    if (user == null) return;

    final userDoc = await _db.collection('users').doc(user.uid).get();
    if (userDoc.exists) return;

    await _db.collection('users').doc(user.uid).set({
      'uid': user.uid,
      'name': user.displayName ?? 'Google User',
      'email': user.email ?? '',
      'cnic': '',
      'createdAt': FieldValue.serverTimestamp(),
      'isVerified': true,
      'authProvider': 'google',
    });
  }
}