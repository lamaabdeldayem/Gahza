// lib/providers/session_provider.dart
//
// Who is signed in and with which role (requirement D: Provider for auth).
// The router listens to this to redirect and guard routes.
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../models/app_user.dart';
import '../services/auth_service.dart';
import '../services/db.dart';
import '../services/push_service.dart';

enum SessionStatus { loading, signedOut, needsProfile, ready }

class SessionProvider extends ChangeNotifier {
  SessionProvider() {
    _authSub = AuthService.authChanges().listen(_onAuth);
  }

  StreamSubscription<User?>? _authSub;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _userSub;

  SessionStatus _status = SessionStatus.loading;
  User? _firebaseUser;
  AppUser? _user;

  SessionStatus get status => _status;
  User? get firebaseUser => _firebaseUser;
  AppUser? get user => _user;
  String? get uid => _firebaseUser?.uid;
  UserRole? get role => _user?.role;

  /// Why the profile couldn't be read or saved (shown on "One last step").
  String? _profileError;
  String? get profileError => _profileError;

  /// Name typed on the sign-up form, to pre-fill "One last step".
  String? pendingName;

  int _retries = 0;

  void _onAuth(User? fbUser) {
    _userSub?.cancel();
    _firebaseUser = fbUser;
    _user = null;
    _profileError = null;
    _retries = 0;
    if (fbUser == null) {
      _status = SessionStatus.signedOut;
      notifyListeners();
      return;
    }
    _status = SessionStatus.loading;
    notifyListeners();
    _listenUser(fbUser);
  }

  /// Watches users/{uid}. A Firestore listener stops for good after an
  /// error, so on error we show it and subscribe again; otherwise a profile
  /// saved later would never be noticed (the "One last step" loop).
  void _listenUser(User fbUser) {
    _userSub?.cancel();
    _userSub = Db.users.doc(fbUser.uid).snapshots().listen(
      (doc) {
        final wasReady = _status == SessionStatus.ready;
        _retries = 0;
        if (doc.exists) {
          _user = AppUser.fromDoc(doc);
          _status = SessionStatus.ready;
          _profileError = null;
          pendingName = null;
          if (!wasReady) PushService.registerUser(fbUser.uid);
        } else {
          _user = null;
          _status = SessionStatus.needsProfile;
        }
        notifyListeners();
      },
      onError: (Object e) {
        debugPrint('User doc error: $e');
        _profileError = describeError(e);
        _status = SessionStatus.needsProfile;
        notifyListeners();
        if (_retries++ < 5 && _firebaseUser?.uid == fbUser.uid) {
          Future<void>.delayed(Duration(seconds: 2 * _retries), () {
            if (_firebaseUser?.uid == fbUser.uid && _status != SessionStatus.ready) {
              _listenUser(fbUser);
            }
          });
        }
      },
    );
  }

  /// Plain-language reason for a Firestore failure.
  static String describeError(Object e) {
    final s = e.toString();
    if (s.contains('permission-denied') || s.contains('PERMISSION_DENIED')) {
      return 'The database refused access (permission-denied). The Firestore '
          'security rules are probably not deployed: run '
          '"firebase deploy --only firestore,storage".';
    }
    if (s.contains('unavailable') || s.contains('network')) {
      return 'Can\'t reach the database. Check your internet connection.';
    }
    return s;
  }

  /// Sign-up saves the profile itself, but its screen may already be gone
  /// when an error comes back, so it reports the error here.
  void reportProfileError(Object e) {
    _profileError = describeError(e);
    notifyListeners();
  }

  /// Second step of sign-up (or first Google sign-in): pick a role.
  Future<void> completeProfile({
    required UserRole role,
    required String name,
    String? phone,
  }) async {
    final fb = _firebaseUser;
    if (fb == null) return;
    _profileError = null;
    notifyListeners();
    try {
      await AuthService.createProfile(user: fb, role: role, name: name, phone: phone);
    } catch (e) {
      reportProfileError(e);
      rethrow;
    }
    // Make sure we're listening, even if the listener had failed before.
    _listenUser(fb);
  }

  Future<void> updateProfile({
    String? name,
    String? phone,
    String? city,
    String? photoUrl,
  }) async {
    final u = _user;
    if (u == null) return;
    await Db.users.doc(u.uid).update({
      'name': ?name,
      'phone': ?phone,
      'city': ?city,
      'photoUrl': ?photoUrl,
    });
    // keep the public artist profile in sync
    if (u.role == UserRole.artist && (name != null || photoUrl != null)) {
      await Db.artists.doc(u.uid).update({
        'displayName': ?name,
        'photoUrl': ?photoUrl,
      });
    }
  }

  Future<void> signOut() async {
    final id = uid;
    if (id != null) await PushService.unregisterUser(id);
    await AuthService.signOut();
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _userSub?.cancel();
    super.dispose();
  }
}
