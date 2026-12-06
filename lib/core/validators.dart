class Validators {
  Validators._();

  static bool isValidName(String? value) {
    return value != null && value.trim().length >= 2;
  }

  static bool isValidEmail(String? value) {
    if (value == null) return false;

    return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value.trim());
  }

  static bool isValidPhone(String? value) {
    if (value == null) return false;

    return RegExp(r'^01[0125][0-9]{8}$').hasMatch(value.trim());
  }

  static bool isValidPassword(String? value) {
    if (value == null) return false;

    return value.length >= 8 && RegExp(r'[0-9]').hasMatch(value);
  }

  static bool passwordsMatch(String? password, String? confirmation) {
    return password != null && password.isNotEmpty && password == confirmation;
  }
}
