import '../models/user_profile.dart';

abstract class AuthRepository {
  /// Emits the authenticated [UserProfile] or null when signed out.
  Stream<UserProfile?> watchAuthState();

  /// Returns the currently authenticated [UserProfile], or null if unauthenticated.
  Future<UserProfile?> getCurrentUserProfile();

  /// Signs in an existing user with email and password.
  Future<UserProfile> signIn({
    required String email,
    required String password,
  });

  /// Registers a new student account. Role is strictly 'student' from the client.
  /// Teacher role assignment is controlled by an administrative backend process.
  Future<UserProfile> registerStudent({
    required String fullName,
    required String email,
    required String password,
  });

  Future<void> sendPasswordResetEmail(String email);

  Future<void> signOut();

  Future<UserProfile> updateProfile({
    required String uid,
    required String fullName,
  });
}
