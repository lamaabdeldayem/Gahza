// lib/services/auth_service.dart
//
// Firebase Auth (requirement B): email/password + Google, persistent sessions.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../core/constants.dart';
import '../models/app_user.dart';
import 'db.dart';

class AuthService {
  AuthService._();

  static FirebaseAuth get _auth => FirebaseAuth.instance;

  static Stream<User?> authChanges() => _auth.authStateChanges();

  static Future<void> signInWithEmail(String email, String password) =>
      _auth.signInWithEmailAndPassword(email: email.trim(), password: password);

  static Future<User> signUpWithEmail(String email, String password, String name) async {
    final cred = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    await cred.user!.updateDisplayName(name.trim());
    return cred.user!;
  }

  /// Google sign-in through Firebase's own OAuth flow (no extra package).
  /// Android needs the app's SHA-1 in the Firebase console (see SETUP.md);
  /// on web it opens a Google popup.
  static Future<void> signInWithGoogle() async {
    final provider = GoogleAuthProvider()..addScope('email');
    if (kIsWeb) {
      await _auth.signInWithPopup(provider);
    } else {
      await _auth.signInWithProvider(provider);
    }
  }

  static Future<void> sendPasswordReset(String email) =>
      _auth.sendPasswordResetEmail(email: email.trim());

  static Future<void> signOut() => _auth.signOut();

  /// Creates users/{uid} (and artists/{uid} for artists) after sign-up.
  /// The user doc must exist first: the artists rule checks the role.
  static Future<void> createProfile({
    required User user,
    required UserRole role,
    required String name,
    String? phone,
  }) async {
    await Db.users.doc(user.uid).set({
      'role': role.name,
      'name': name.trim(),
      'email': user.email ?? '',
      'phone': phone,
      'photoUrl': user.photoURL,
      'fcmTokens': <String>[],
      'createdAt': FieldValue.serverTimestamp(),
    });
    if (role == UserRole.artist) {
      await Db.artists.doc(user.uid).set({
        'displayName': name.trim(),
        'bio': '',
        'photoUrl': user.photoURL,
        'areas': <String>[],
        'occasions': OccasionType.all.map((o) => o.id).toList(),
        'services': <Map<String, dynamic>>[],
        'styleTags': <String>[],
        'travelFee': 0,
        'blockedDates': <String>[],
        'rating': 0,
        'reviewCount': 0,
        'verified': false,
        'createdAt': FieldValue.serverTimestamp(),
      });
    }
  }

  /// Human-friendly message for auth errors.
  static String messageFor(Object e) {
    if (e is FirebaseAuthException) {
      switch (e.code) {
        case 'invalid-email':
          return 'That email address looks wrong.';
        case 'user-not-found':
        case 'wrong-password':
        case 'invalid-credential':
          return 'Wrong email or password.';
        case 'email-already-in-use':
          return 'An account with this email already exists. Try signing in.';
        case 'weak-password':
          return 'Use a stronger password (at least 6 characters).';
        case 'network-request-failed':
          return 'No internet connection. Check it and try again.';
        case 'too-many-requests':
          return 'Too many attempts. Wait a minute and try again.';
        case 'web-context-canceled':
        case 'canceled':
          return 'Sign-in was cancelled.';
      }
      return e.message ?? 'Sign-in failed (${e.code}).';
    }
    return e.toString();
  }
}
