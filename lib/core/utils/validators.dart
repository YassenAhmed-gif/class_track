import '../constants/app_constants.dart';

/// Pure input validators shared across forms and ViewModels.
class AppValidators {
  AppValidators._();

  static final RegExp _emailRegex = RegExp(
    r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$',
  );
  static final RegExp _joinCodeRegex = RegExp(r'^[A-Z0-9]{6,8}$');

  static String? validateFullName(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return 'Full name is required.';
    if (trimmed.length < 2) return 'Full name must be at least 2 characters.';
    if (trimmed.length > 100) return 'Full name must be 100 characters or fewer.';
    return null;
  }

  static String? validateEmail(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return 'Email address is required.';
    if (!_emailRegex.hasMatch(trimmed)) {
      return 'Enter a valid university email address.';
    }
    return null;
  }

  static String? validatePassword(String? value) {
    final raw = value ?? '';
    if (raw.isEmpty) return 'Password is required.';
    if (raw.length < 8) {
      return 'Password must be at least 8 characters long.';
    }
    return null;
  }

  static String? validateClassName(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return 'Class name is required.';
    if (trimmed.length < 2) return 'Class name must be at least 2 characters.';
    if (trimmed.length > 120) return 'Class name must be 120 characters or fewer.';
    return null;
  }

  static String? validateClassDescription(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.length > 500) {
      return 'Description must be 500 characters or fewer.';
    }
    return null;
  }

  static String? validateJoinCode(String? value) {
    final normalized = (value ?? '').trim().toUpperCase();
    if (normalized.isEmpty) return 'Join code is required.';
    if (!_joinCodeRegex.hasMatch(normalized)) {
      return 'Join code must be 6 to 8 letters/numbers.';
    }
    return null;
  }

  static String? validateRadius(double radiusMeters) {
    if (!radiusMeters.isFinite) return 'Radius must be a valid number.';
    if (radiusMeters < AppConstants.minAllowedRadiusMeters ||
        radiusMeters > AppConstants.maxAllowedRadiusMeters) {
      return 'Radius must be between ${AppConstants.minAllowedRadiusMeters.toInt()}m and ${AppConstants.maxAllowedRadiusMeters.toInt()}m.';
    }
    return null;
  }

  static String? validateLectureTitle(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return 'Lecture title is required.';
    if (trimmed.length < 3) {
      return 'Lecture title must be at least 3 characters.';
    }
    if (trimmed.length > 150) {
      return 'Lecture title must be 150 characters or fewer.';
    }
    return null;
  }
}
