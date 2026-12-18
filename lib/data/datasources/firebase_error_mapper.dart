import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../core/exceptions/app_exception.dart';

class FirebaseErrorMapper {
  FirebaseErrorMapper._();

  static AppException mapAuthException(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-email':
        return AuthException(
          code: e.code,
          message: 'The email address format is invalid.',
          cause: e,
        );
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return AuthException(
          code: e.code,
          message: 'Invalid email or password. Please check your credentials.',
          cause: e,
        );
      case 'email-already-in-use':
        return AuthException(
          code: e.code,
          message: 'An account already exists with this email address.',
          cause: e,
        );
      case 'weak-password':
        return AuthException(
          code: e.code,
          message: 'Password is too weak. Use at least 8 characters.',
          cause: e,
        );
      case 'network-request-failed':
        return NetworkException(cause: e);
      case 'too-many-requests':
        return AuthException(
          code: e.code,
          message: 'Too many attempts. Please wait a moment and try again.',
          cause: e,
        );
      default:
        return AuthException(
          code: e.code,
          message: e.message ?? 'Authentication failed. Please try again.',
          cause: e,
        );
    }
  }

  static AppException mapFunctionsException(FirebaseFunctionsException e) {
    switch (e.code) {
      case 'unavailable':
      case 'deadline-exceeded':
        return NetworkException(
          code: e.code,
          message: e.message ??
              'Could not reach ClassTrack server. Check your internet connection and retry.',
          cause: e,
        );
      case 'permission-denied':
      case 'unauthenticated':
        return PermissionDeniedException(
          code: e.code,
          message: e.message ?? 'You are not authorized for this action.',
        );
      case 'invalid-argument':
        return ValidationException(
          code: e.code,
          message: e.message ?? 'Invalid input provided.',
        );
      default:
        return AppException(
          code: e.code,
          message: e.message ?? 'Operation failed on server.',
          cause: e,
        );
    }
  }

  static AppException mapFirebaseException(FirebaseException e) {
    if (e.code == 'unavailable') {
      return NetworkException(cause: e);
    }
    if (e.code == 'permission-denied') {
      return PermissionDeniedException(
        message: e.message ?? 'Access denied by server security policy.',
      );
    }
    return AppException(
      code: e.code,
      message: e.message ?? 'A backend error occurred.',
      cause: e,
    );
  }
}
