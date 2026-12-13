import 'package:flutter_test/flutter_test.dart';
import 'package:zaffa/core/validators.dart';

void main() {
  group('Name validation', () {
    test('accepts valid names', () {
      expect(Validators.isValidName('Sara Ahmed'), isTrue);
    });

    test('rejects empty or short names', () {
      expect(Validators.isValidName(''), isFalse);
      expect(Validators.isValidName('A'), isFalse);
      expect(Validators.isValidName(null), isFalse);
    });
  });

  group('Email validation', () {
    test('accepts valid email addresses', () {
      expect(Validators.isValidEmail('sara@example.com'), isTrue);
    });

    test('rejects invalid email addresses', () {
      expect(Validators.isValidEmail('sara@'), isFalse);
      expect(Validators.isValidEmail('sara.com'), isFalse);
      expect(Validators.isValidEmail(''), isFalse);
    });
  });

  group('Phone validation', () {
    test('accepts Egyptian mobile numbers', () {
      expect(Validators.isValidPhone('01012345678'), isTrue);
      expect(Validators.isValidPhone('01112345678'), isTrue);
      expect(Validators.isValidPhone('01212345678'), isTrue);
      expect(Validators.isValidPhone('01512345678'), isTrue);
    });

    test('rejects invalid phone numbers', () {
      expect(Validators.isValidPhone('010123'), isFalse);
      expect(Validators.isValidPhone('01912345678'), isFalse);
      expect(Validators.isValidPhone('010abcdefgh'), isFalse);
      expect(Validators.isValidPhone(''), isFalse);
    });
  });

  group('Password validation', () {
    test('accepts strong enough passwords', () {
      expect(Validators.isValidPassword('Zaffa123'), isTrue);
    });

    test('rejects short passwords', () {
      expect(Validators.isValidPassword('abc123'), isFalse);
    });

    test('rejects passwords without numbers', () {
      expect(Validators.isValidPassword('abcdefgh'), isFalse);
    });

    test('validates password confirmation', () {
      expect(Validators.passwordsMatch('Zaffa123', 'Zaffa123'), isTrue);

      expect(Validators.passwordsMatch('Zaffa123', 'Zaffa124'), isFalse);
    });
  });
}
