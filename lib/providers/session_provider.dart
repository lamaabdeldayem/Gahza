// lib/providers/session_provider.dart

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../core/artist_onboarding_gate.dart';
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

  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _artistSub;

  SessionStatus _status = SessionStatus.loading;

  ArtistOnboardingStatus _artistOnboardingStatus =
      ArtistOnboardingStatus.loading;

  User? _firebaseUser;
  AppUser? _user;
  String? _errorMessage;

  bool _disposed = false;
  bool _isRegistering = false;
  bool _isCompletingProfile = false;

  int _sessionVersion = 0;
  int _artistWatchVersion = 0;

  // ==========================================
  // GETTERS
  // ==========================================

  SessionStatus get status => _status;

  User? get firebaseUser => _firebaseUser;

  AppUser? get user => _user;

  String? get uid => _firebaseUser?.uid;

  UserRole? get role => _user?.role;

  String? get errorMessage {
    if (_status == SessionStatus.ready &&
        _artistOnboardingStatus == ArtistOnboardingStatus.error) {
      return 'Unable to verify your artist profile. '
          'Please check your connection and try again.';
    }

    return _errorMessage;
  }

  bool get isRegistering => _isRegistering;

  bool get isCompletingProfile => _isCompletingProfile;

  bool get isAuthenticated => _firebaseUser != null;

  bool get isReady => _status == SessionStatus.ready;

  ArtistOnboardingStatus get artistOnboardingStatus => _artistOnboardingStatus;

  bool get requiresArtistOnboarding =>
      role == UserRole.artist &&
      _artistOnboardingStatus == ArtistOnboardingStatus.incomplete;

  void _notifySafely() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  // ==========================================
  // ARTIST ONBOARDING LISTENER
  // ==========================================

  void _stopArtistListener() {
    _artistWatchVersion++;

    unawaited(_artistSub?.cancel());

    _artistSub = null;

    _artistOnboardingStatus = ArtistOnboardingStatus.loading;
  }

  void _listenToArtist(String artistUid) {
    // Avoid creating duplicate subscriptions
    // when the basic user profile changes.
    if (_artistSub != null) return;

    final version = ++_artistWatchVersion;

    _artistOnboardingStatus = ArtistOnboardingStatus.loading;

    _artistSub = Db.artists
        .doc(artistUid)
        .snapshots(includeMetadataChanges: true)
        .listen(
          (doc) {
            if (_disposed ||
                version != _artistWatchVersion ||
                uid != artistUid ||
                role != UserRole.artist) {
              return;
            }

            // Do not mark onboarding as complete
            // based on an unconfirmed local write.
            if (doc.metadata.hasPendingWrites) {
              return;
            }

            // Wait for a server snapshot before
            // deciding that onboarding is incomplete.
            if (doc.metadata.isFromCache) {
              return;
            }

            _artistOnboardingStatus = ArtistOnboardingGate.fromProfile(
              doc.data(),
            );

            _notifySafely();
          },
          onError: (Object error) {
            if (_disposed ||
                version != _artistWatchVersion ||
                uid != artistUid) {
              return;
            }

            debugPrint('Artist profile error: $error');

            _artistOnboardingStatus = ArtistOnboardingStatus.error;

            _notifySafely();
          },
        );
  }

  // Called after the onboarding transaction
  // has successfully completed.
  void markArtistOnboardingSaved(String artistUid) {
    if (_disposed || uid != artistUid || role != UserRole.artist) {
      return;
    }

    _artistOnboardingStatus = ArtistOnboardingStatus.completed;

    _notifySafely();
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
        _userSub = null;

        _stopArtistListener();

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

    _stopArtistListener();

    _firebaseUser = fbUser;
    _user = null;
    _errorMessage = null;

    if (fbUser == null) {
      _status = SessionStatus.signedOut;
      _notifySafely();
      return;
    }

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

                _user = AppUser.fromDoc(doc, privateEmail: fbUser.email);

                _status = SessionStatus.ready;

                // Only artists need onboarding.
                if (_user!.role == UserRole.artist) {
                  _listenToArtist(fbUser.uid);
                } else {
                  _stopArtistListener();
                }

                if (!wasReady) {
                  unawaited(PushService.registerUser(fbUser.uid));
                }
              } catch (error) {
                _stopArtistListener();

                _user = null;
                _status = SessionStatus.error;

                _errorMessage = 'Your profile could not be loaded.';

                debugPrint('Invalid profile: $error');
              }
            } else {
              _stopArtistListener();

              _user = null;

              if (doc.metadata.isFromCache) {
                _status = SessionStatus.error;

                _errorMessage =
                    'Unable to verify your profile. '
                    'Check your connection and try again.';
              } else {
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

            _stopArtistListener();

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

    _stopArtistListener();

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
      final User fbUser;
      try {
        fbUser = await AuthService.signUpWithEmail(email, password, name);
      } on FirebaseAuthException catch (e) {
        if (e.code != 'email-already-in-use') rethrow;
        // The email is taken: if the password matches, just sign them in
        // (and finish the profile if it was never created).
        await _signInExisting(
          email: email,
          password: password,
          name: name,
          phone: phone,
          role: role,
          original: e,
        );
        return;
      }

      try {
        await AuthService.createProfile(
          user: fbUser,
          role: role,
          name: name,
          phone: phone,
        );
      } catch (error) {
        // Without a profile the account would be stuck on "choose role" and
        // the email couldn't be registered again, so undo the sign-up.
        debugPrint('Profile creation failed, removing new account: $error');
        try {
          await fbUser.delete();
        } catch (deleteError) {
          debugPrint('Could not remove new account: $deleteError');
          await AuthService.signOut();
        }
        rethrow;
      }
    } finally {
      _isRegistering = false;
      _notifySafely();
    }
  }

  /// Sign-up hit an existing account. Signs in with the same password; if
  /// that account has no profile yet, creates it from the sign-up form.
  /// Throws [original] (email-already-in-use) when the password is wrong, so
  /// the screen can offer to go to sign-in.
  Future<void> _signInExisting({
    required String email,
    required String password,
    required String name,
    required String phone,
    required UserRole role,
    required FirebaseAuthException original,
  }) async {
    try {
      await AuthService.signInWithEmail(email, password);
    } on FirebaseAuthException catch (e) {
      debugPrint('Existing account sign-in failed: ${e.code}');
      throw original;
    }

    final user = FirebaseAuth.instance.currentUser!;
    final profile = await Db.users
        .doc(user.uid)
        .get(const GetOptions(source: Source.server));
    if (!profile.exists) {
      await AuthService.createProfile(
        user: user,
        role: role,
        name: name,
        phone: phone,
      );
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

    // Synchronize the artist's photo.
    // Do not overwrite the professional business
    // name with the user's personal name.
    if (u.role == UserRole.artist && photoUrl != null) {
      await Db.artists.doc(u.uid).update({'photoUrl': photoUrl});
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

    _stopArtistListener();

    super.dispose();
  }
}
