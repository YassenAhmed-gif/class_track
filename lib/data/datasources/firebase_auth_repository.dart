import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../core/constants/app_constants.dart';
import '../../core/exceptions/app_exception.dart';
import '../models/user_profile.dart';
import '../repositories/auth_repository.dart';
import 'firebase_error_mapper.dart';

class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository({
    required FirebaseAuth auth,
    required FirebaseFirestore firestore,
  })  : _auth = auth,
        _firestore = firestore;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _usersRef =>
      _firestore.collection(AppConstants.usersCollection);

  @override
  Stream<UserProfile?> watchAuthState() {
    return _auth.authStateChanges().asyncExpand((firebaseUser) {
      if (firebaseUser == null) {
        return Stream<UserProfile?>.value(null);
      }
      return _usersRef.doc(firebaseUser.uid).snapshots().map((snap) {
        if (!snap.exists || snap.data() == null) return null;
        return UserProfile.fromMap(snap.data()!);
      });
    });
  }

  @override
  Future<UserProfile?> getCurrentUserProfile() async {
    final user = _auth.currentUser;
    if (user == null) return null;
    try {
      final snap = await _usersRef.doc(user.uid).get();
      if (!snap.exists || snap.data() == null) return null;
      return UserProfile.fromMap(snap.data()!);
    } on FirebaseException catch (e) {
      throw FirebaseErrorMapper.mapFirebaseException(e);
    }
  }

  @override
  Future<UserProfile> signIn({
    required String email,
    required String password,
  }) async {
    try {
      final credential = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final uid = credential.user?.uid;
      if (uid == null) {
        throw const AuthException(
          code: 'missing-user',
          message: 'Sign-in succeeded but user account is unavailable.',
        );
      }
      final snap = await _usersRef.doc(uid).get();
      if (!snap.exists || snap.data() == null) {
        throw const AuthException(
          code: 'profile-missing',
          message: 'User profile not found. Contact your administrator.',
        );
      }
      return UserProfile.fromMap(snap.data()!);
    } on FirebaseAuthException catch (e) {
      throw FirebaseErrorMapper.mapAuthException(e);
    } on FirebaseException catch (e) {
      throw FirebaseErrorMapper.mapFirebaseException(e);
    }
  }

  @override
  Future<UserProfile> registerStudent({
    required String fullName,
    required String email,
    required String password,
  }) async {
    try {
      final credential = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final user = credential.user;
      if (user == null) {
        throw const AuthException(
          code: 'registration-failed',
          message: 'Could not create user account.',
        );
      }

      await user.updateDisplayName(fullName.trim());

      // Security invariant: client registration ALWAYS creates role='student'.
      final now = DateTime.now();
      final profile = UserProfile(
        uid: user.uid,
        fullName: fullName.trim(),
        email: email.trim().toLowerCase(),
        role: UserRole.student,
        createdAt: now,
        profileImageUrl: null,
      );

      try {
        await _usersRef.doc(user.uid).set({
          'uid': profile.uid,
          'fullName': profile.fullName,
          'email': profile.email,
          'role': UserRole.student.value,
          'createdAt': FieldValue.serverTimestamp(),
          'profileImageUrl': null,
        });
      } catch (_) {
        // Avoid leaving an orphaned Auth account with no Firestore profile.
        try {
          await user.delete();
        } catch (_) {}
        rethrow;
      }

      return profile;
    } on FirebaseAuthException catch (e) {
      throw FirebaseErrorMapper.mapAuthException(e);
    } on FirebaseException catch (e) {
      throw FirebaseErrorMapper.mapFirebaseException(e);
    }
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (e) {
      throw FirebaseErrorMapper.mapAuthException(e);
    }
  }

  @override
  Future<void> signOut() async {
    await _auth.signOut();
  }

  @override
  Future<UserProfile> updateProfile({
    required String uid,
    required String fullName,
  }) async {
    try {
      final trimmed = fullName.trim();
      await _usersRef.doc(uid).update({'fullName': trimmed});
      await _auth.currentUser?.updateDisplayName(trimmed);
      final updated = await _usersRef.doc(uid).get();
      final data = updated.data();
      if (!updated.exists || data == null) {
        throw const AuthException(
          code: 'profile-missing',
          message: 'User profile not found after update.',
        );
      }
      return UserProfile.fromMap(data);
    } on FirebaseException catch (e) {
      throw FirebaseErrorMapper.mapFirebaseException(e);
    }
  }
}
