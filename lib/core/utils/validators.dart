/// Minimum password length required for email accounts (matches Firebase Auth
/// and the `createMember` Cloud Function).
const int kMinPasswordLength = 6;

final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

/// Validates a required member name.
String? validateName(String? value) {
  if (value == null || value.trim().isEmpty) {
    return 'Enter your name.';
  }
  return null;
}

/// Validates a required email address format.
String? validateEmail(String? value) {
  final trimmed = value?.trim() ?? '';
  if (trimmed.isEmpty) {
    return 'Enter your email address.';
  }
  if (!_emailPattern.hasMatch(trimmed)) {
    return 'Enter a valid email address.';
  }
  return null;
}

/// Validates an optional email field (allowed empty, checked when provided).
String? validateOptionalEmail(String? value) {
  final trimmed = value?.trim() ?? '';
  if (trimmed.isEmpty) return null;
  if (!_emailPattern.hasMatch(trimmed)) {
    return 'Enter a valid email address.';
  }
  return null;
}

/// Validates a password against presence and minimum length.
String? validatePassword(String? value) {
  if (value == null || value.isEmpty) {
    return 'Enter your password.';
  }
  if (value.length < kMinPasswordLength) {
    return 'Password must be at least $kMinPasswordLength characters.';
  }
  return null;
}

/// Validates that the confirmation matches [password].
String? validateConfirmPassword(String? value, String password) {
  if (value == null || value.isEmpty) {
    return 'Confirm your password.';
  }
  if (value != password) {
    return 'Passwords do not match.';
  }
  return null;
}
