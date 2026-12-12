import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zaffa/services/auth_service.dart';

void main() {
  group('Authentication error handling', () {
    test('handles incorrect credentials', () {
      final error = FirebaseAuthException(code: 'invalid-credential');

      expect(AuthService.messageFor(error), 'Wrong email or password.');
    });

    test('handles existing email accounts', () {
      final error = FirebaseAuthException(code: 'email-already-in-use');

      expect(AuthService.messageFor(error), contains('already exists'));
    });

    test('handles weak passwords', () {
      final error = FirebaseAuthException(code: 'weak-password');

      expect(AuthService.messageFor(error), contains('8 characters'));
    });

    test('handles network errors', () {
      final error = FirebaseAuthException(code: 'network-request-failed');

      expect(AuthService.messageFor(error), contains('internet connection'));
    });

    test('handles excessive login attempts', () {
      final error = FirebaseAuthException(code: 'too-many-requests');

      expect(AuthService.messageFor(error), contains('Too many attempts'));
    });

    test('handles disabled accounts', () {
      final error = FirebaseAuthException(code: 'user-disabled');

      expect(AuthService.messageFor(error), contains('disabled'));
    });

    test('handles invalid form inputs', () {
      final error = ArgumentError('Enter a valid email address.');

      expect(AuthService.messageFor(error), 'Enter a valid email address.');
    });

    test('handles database permission errors', () {
      final error = FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
      );

      expect(AuthService.messageFor(error), contains('permission'));
    });

    test('does not expose unknown Firebase errors', () {
      final error = FirebaseAuthException(
        code: 'unknown-error',
        message: 'Internal technical information',
      );

      final message = AuthService.messageFor(error);

      expect(message, 'Authentication failed. Please try again.');

      expect(message, isNot(contains('Internal technical information')));
    });

    test('handles unexpected exceptions', () {
      expect(
        AuthService.messageFor(Exception('Unexpected technical error')),
        'Something went wrong. Please try again.',
      );
    });
  });
}
