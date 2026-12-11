// lib/providers/session_provider.dart

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../models/app_user.dart';
import '../services/auth_service.dart';
import '../services/db.dart';
import '../services/push_service.dart';

enum SessionStatus { loading, signedOut, needsProfile, ready, error }

class SessionProvider extends ChangeNotifier {
  SessionProvider() {
    _listenToAuth();
  }

  StreamSubscription<User?>? _authSub;

  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _userSub;

  SessionStatus _status = SessionStatus.loading;

  User? _firebaseUser;
  AppUser? _user;
  String? _errorMessage;

  bool _disposed = false;
  bool _isRegistering = false;
  bool _isCompletingProfile = false;

  int _sessionVersion = 0;

  // ==========================================
  // GETTERS
  // ==========================================

  SessionStatus get status => _status;

  User? get firebaseUser => _firebaseUser;

  AppUser? get user => _user;

  String? get uid => _firebaseUser?.uid;

  UserRole? get role => _user?.role;

  String? get errorMessage => _errorMessage;

  bool get isRegistering => _isRegistering;

  bool get isCompletingProfile => _isCompletingProfile;

  bool get isAuthenticated => _firebaseUser != null;

  bool get isReady => _status == SessionStatus.ready;

  void _notifySafely() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  // ==========================================
  // AUTHENTICATION LISTENER
  // ==========================================

  void _listenToAuth() {
    unawaited(_authSub?.cancel());

    _authSub = AuthService.authChanges().listen(
      _onAuth,
      onError: (Object error) {
        if (_disposed) return;

        _sessionVersion++;
        unawaited(_userSub?.cancel());

        _user = null;
        _status = SessionStatus.error;

        _errorMessage = 'Unable to restore your session. Please try again.';

        debugPrint('Authentication error: $error');

        _notifySafely();
      },
    );
  }

  // ==========================================
  // HANDLE AUTHENTICATION CHANGES
  // ==========================================

  void _onAuth(User? fbUser) {
    if (_disposed) return;

    final version = ++_sessionVersion;

    unawaited(_userSub?.cancel());
    _userSub = null;

    _firebaseUser = fbUser;
    _user = null;
    _errorMessage = null;

    // No authenticated account.
    if (fbUser == null) {
      _status = SessionStatus.signedOut;
      _notifySafely();
      return;
    }

    // An authenticated account exists.
    // Load its Firestore profile.
    _status = SessionStatus.loading;
    _notifySafely();

    _userSub = Db.users
        .doc(fbUser.uid)
        .snapshots(includeMetadataChanges: true)
        .listen(
          (doc) {
            if (_disposed || version != _sessionVersion) {
              return;
            }

            final wasReady = _status == SessionStatus.ready;

            _errorMessage = null;

            if (doc.exists) {
              try {
                final rawRole = doc.data()?['role'];

                if (!['client', 'artist', 'admin'].contains(rawRole)) {
                  throw StateError('Invalid user role');
                }

                _user = AppUser.fromDoc(doc);
                _status = SessionStatus.ready;

                if (!wasReady) {
                  unawaited(PushService.registerUser(fbUser.uid));
                }
              } catch (error) {
                _user = null;
                _status = SessionStatus.error;

                _errorMessage = 'Your profile could not be loaded.';

                debugPrint('Invalid profile: $error');
              }
            } else {
              _user = null;

              if (doc.metadata.isFromCache) {
                // A missing cached document does not
                // necessarily mean the profile is missing.
                _status = SessionStatus.error;

                _errorMessage =
                    'Unable to verify your profile. '
                    'Check your connection and try again.';
              } else {
                // Firestore confirmed the profile
                // does not exist.
                _status = SessionStatus.needsProfile;
              }
            }

            _notifySafely();
          },

          onError: (Object error) {
            if (_disposed || version != _sessionVersion) {
              return;
            }

            debugPrint('User profile error: $error');

            _user = null;
            _status = SessionStatus.error;

            _errorMessage =
                'Unable to load your profile. '
                'Check your connection and try again.';

            _notifySafely();
          },
        );
  }

  // ==========================================
  // RETRY SESSION
  // ==========================================

  void retrySession() {
    if (_disposed) return;

    _sessionVersion++;

    unawaited(_userSub?.cancel());
    _userSub = null;

    _status = SessionStatus.loading;
    _errorMessage = null;
    _user = null;

    _notifySafely();

    _listenToAuth();
  }

  // ==========================================
  // REGISTER WITH EMAIL
  // ==========================================

  Future<void> registerWithEmail({
    required String email,
    required String password,
    required String name,
    required String phone,
    required UserRole role,
  }) async {
    if (_isRegistering) return;

    _isRegistering = true;
    _notifySafely();

    try {
      final fbUser = await AuthService.signUpWithEmail(email, password, name);

      await AuthService.createProfile(
        user: fbUser,
        role: role,
        name: name,
        phone: phone,
      );
    } finally {
      _isRegistering = false;
      _notifySafely();
    }
  }

  // ==========================================
  // COMPLETE PROFILE
  // ==========================================

  Future<void> completeProfile({
    required UserRole role,
    required String name,
    String? phone,
  }) async {
    if (_isCompletingProfile) return;

    final fb = _firebaseUser;

    if (fb == null) {
      throw StateError('No authenticated user.');
    }

    _isCompletingProfile = true;
    _notifySafely();

    try {
      await AuthService.createProfile(
        user: fb,
        role: role,
        name: name,
        phone: phone,
      );
    } finally {
      _isCompletingProfile = false;
      _notifySafely();
    }
  }

  // ==========================================
  // UPDATE CURRENT USER PROFILE
  // ==========================================

  Future<void> updateProfile({
    String? name,
    String? phone,
    String? city,
    String? photoUrl,
  }) async {
    final u = _user;

    if (u == null) {
      throw StateError('No user profile available.');
    }

    await Db.users.doc(u.uid).update({
      'name': ?name,
      'phone': ?phone,
      'city': ?city,
      'photoUrl': ?photoUrl,
    });

    // Keep the public artist profile synchronized.
    if (u.role == UserRole.artist && (name != null || photoUrl != null)) {
      await Db.artists.doc(u.uid).update({
        'displayName': ?name,
        'photoUrl': ?photoUrl,
      });
    }
  }

  // ==========================================
  // SIGN OUT
  // ==========================================

  Future<void> signOut() async {
    final id = uid;

    try {
      if (id != null) {
        await PushService.unregisterUser(
          id,
        ).timeout(const Duration(seconds: 5));
      }
    } catch (error) {
      debugPrint('FCM cleanup failed during logout: $error');
    } finally {
      // Firebase logout must still be attempted,
      // even when notification cleanup fails.
      await AuthService.signOut();
    }
  }

  // ==========================================
  // DISPOSE
  // ==========================================

  @override
  void dispose() {
    _disposed = true;
    _sessionVersion++;

    unawaited(_authSub?.cancel());
    unawaited(_userSub?.cancel());

    super.dispose();
  }
}
