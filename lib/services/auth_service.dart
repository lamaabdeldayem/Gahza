// lib/services/auth_service.dart
//
// Firebase Authentication:
// Email/password, Google sign-in,
// password reset and profile creation.

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../core/constants.dart';
import '../core/validators.dart';
import '../models/app_user.dart';
import 'db.dart';

class AuthService {
  AuthService._();

  static FirebaseAuth get _auth => FirebaseAuth.instance;

  // ==========================================
  // AUTHENTICATION STATE
  // ==========================================

  static Stream<User?> authChanges() => _auth.authStateChanges();

  // ==========================================
  // EMAIL LOGIN
  // ==========================================

  static Future<void> signInWithEmail(String email, String password) async {
    if (!Validators.isValidEmail(email)) {
      throw ArgumentError('Enter a valid email address.');
    }

    if (password.isEmpty) {
      throw ArgumentError('Enter your password.');
    }

    await _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
  }

  // ==========================================
  // EMAIL REGISTRATION
  // ==========================================

  static Future<User> signUpWithEmail(
    String email,
    String password,
    String name,
  ) async {
    if (!Validators.isValidName(name)) {
      throw ArgumentError('Enter a valid name.');
    }

    if (!Validators.isValidEmail(email)) {
      throw ArgumentError('Enter a valid email address.');
    }

    if (!Validators.isValidPassword(password)) {
      throw ArgumentError(
        'Password must contain at least '
        '8 characters and one number.',
      );
    }

    final cred = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );

    final user = cred.user!;

    await user.updateDisplayName(name.trim());

    return user;
  }

  // ==========================================
  // GOOGLE SIGN-IN
  // ==========================================

  static Future<void> signInWithGoogle() async {
    final provider = GoogleAuthProvider()..addScope('email');

    // Web opens a Google popup; Android/iOS use the native flow.
    if (kIsWeb) {
      await _auth.signInWithPopup(provider);
    } else {
      await _auth.signInWithProvider(provider);
    }
  }

  // ==========================================
  // PASSWORD RESET
  // ==========================================

  static Future<void> sendPasswordReset(String email) async {
    if (!Validators.isValidEmail(email)) {
      throw ArgumentError('Enter a valid email address.');
    }

    await _auth.sendPasswordResetEmail(email: email.trim());
  }

  // ==========================================
  // LOGOUT
  // ==========================================

  static Future<void> signOut() => _auth.signOut();

  // ==========================================
  // CREATE USER PROFILE
  // ==========================================

  static Future<void> createProfile({
    required User user,
    required UserRole role,
    required String name,
    String? phone,
  }) async {
    if (role != UserRole.client && role != UserRole.artist) {
      throw ArgumentError('Invalid registration role.');
    }

    if (!Validators.isValidName(name)) {
      throw ArgumentError('Enter a valid name.');
    }

    if (!Validators.isValidPhone(phone)) {
      throw ArgumentError('Enter a valid Egyptian phone number.');
    }

    if (_auth.currentUser?.uid != user.uid) {
      throw StateError('The authenticated user has changed.');
    }

    final userRef = Db.users.doc(user.uid);
    final privateRef = Db.privateMeta(user.uid);
    final artistRef = Db.artists.doc(user.uid);

    // Create all related documents atomically.
    await Db.fs.runTransaction((transaction) async {
      final existingUser = await transaction.get(userRef);

      if (existingUser.exists) {
        throw StateError('A user profile already exists.');
      }

      // Public/basic profile.
      transaction.set(userRef, {
        'role': role.name,
        'name': name.trim(),
        'phone': phone!.trim(),
        'photoUrl': user.photoURL,
        'createdAt': FieldValue.serverTimestamp(),
      });

      // Private metadata.
      transaction.set(privateRef, {
        'email': user.email ?? '',
        'fcmTokens': <String>[],
        'settings': {'themeMode': 'light', 'language': 'en'},
      });

      // Initial artist profile.
      if (role == UserRole.artist) {
        transaction.set(artistRef, {
          'displayName': name.trim(),
          'bio': '',
          'photoUrl': user.photoURL,
          'areas': <String>[],
          'occasions': OccasionType.all.map((o) => o.id).toList(),
          'services': <Map<String, dynamic>>[],
          'styleTags': <String>[],
          'travelFee': 0,
          'travelRadiusKm': 0,
          'location': null,
          'baseLocation': null,
          'blockedDates': <String>[],
          'rating': 0,
          'reviewCount': 0,
          'verified': false,
          'onboardingCompleted': false,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
    });
  }

  // ==========================================
  // FRIENDLY ERROR HANDLING
  // ==========================================

  static String messageFor(Object e) {
    if (e is ArgumentError) {
      return e.message?.toString() ?? 'Invalid input.';
    }

    if (e is FirebaseAuthException) {
      switch (e.code) {
        case 'invalid-email':
          return 'Enter a valid email address.';

        case 'user-not-found':
        case 'wrong-password':
        case 'invalid-credential':
          return 'Wrong email or password.';

        case 'email-already-in-use':
          return 'An account with this email '
              'already exists. Try signing in.';

        case 'weak-password':
          return 'Use at least 8 characters '
              'and one number.';

        case 'network-request-failed':
          return 'Check your internet connection '
              'and try again.';

        case 'too-many-requests':
          return 'Too many attempts. '
              'Please try again later.';

        case 'user-disabled':
          return 'This account has been disabled.';

        case 'operation-not-allowed':
          return 'This sign-in method is '
              'currently unavailable.';

        case 'account-exists-with-different-credential':
          return 'This email uses another '
              'sign-in method.';

        case 'requires-recent-login':
          return 'Please sign in again '
              'to complete this action.';

        case 'web-context-canceled':
        case 'popup-closed-by-user':
        case 'canceled':
        case 'cancelled':
          return 'Sign-in was cancelled.';

        default:
          return 'Authentication failed. '
              'Please try again.';
      }
    }

    if (e is FirebaseException) {
      switch (e.code) {
        case 'permission-denied':
          return 'You do not have permission '
              'to complete this action.';

        case 'unavailable':
          return 'The service is temporarily '
              'unavailable. Please try again.';

        case 'deadline-exceeded':
          return 'The request took too long. '
              'Please try again.';

        case 'not-found':
          return 'The requested information '
              'could not be found.';

        default:
          return 'Something went wrong. '
              'Please try again.';
      }
    }

    return 'Something went wrong. Please try again.';
  }
}
