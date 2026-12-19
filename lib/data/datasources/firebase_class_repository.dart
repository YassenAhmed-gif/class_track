import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../core/constants/app_constants.dart';
import '../../core/exceptions/app_exception.dart';
import '../models/class_model.dart';
import '../models/enrollment_model.dart';
import '../repositories/class_repository.dart';
import 'firebase_error_mapper.dart';

class FirebaseClassRepository implements ClassRepository {
  FirebaseClassRepository({
    required FirebaseFirestore firestore,
    FirebaseAuth? auth,
  })  : _firestore = firestore,
        _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  static const _joinCodeChars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  static final _random = Random.secure();

  CollectionReference<Map<String, dynamic>> get _classesRef =>
      _firestore.collection(AppConstants.classesCollection);

  CollectionReference<Map<String, dynamic>> get _enrollmentsRef =>
      _firestore.collection(AppConstants.enrollmentsCollection);

  String _generateJoinCode() {
    return List.generate(
      6,
      (_) => _joinCodeChars[_random.nextInt(_joinCodeChars.length)],
    ).join();
  }

  @override
  Stream<List<ClassModel>> watchTeacherClasses(String teacherId) {
    return _classesRef
        .where('teacherId', isEqualTo: teacherId)
        .snapshots()
        .map((snap) {
      final list = snap.docs
          .map((doc) => ClassModel.fromMap(doc.data(), id: doc.id))
          .toList();
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    });
  }

  @override
  Stream<List<ClassModel>> watchStudentClasses(String studentId) {
    return _enrollmentsRef
        .where('studentId', isEqualTo: studentId)
        .where('status', isEqualTo: 'active')
        .snapshots()
        .asyncMap((enrollSnap) async {
      final enrollments = enrollSnap.docs
          .map((doc) => EnrollmentModel.fromMap(doc.data(), id: doc.id))
          .toList()
        ..sort((a, b) => b.enrolledAt.compareTo(a.enrolledAt));
      final classIds = enrollments.map((e) => e.classId).toList();
      if (classIds.isEmpty) return const <ClassModel>[];

      final docs = await Future.wait(
        classIds.map((classId) => _classesRef.doc(classId).get()),
      );
      return docs
          .where((doc) => doc.exists && doc.data() != null)
          .map((doc) => ClassModel.fromMap(doc.data()!, id: doc.id))
          .toList();
    });
  }

  @override
  Stream<ClassModel?> watchClassById(String classId) {
    return _classesRef.doc(classId).snapshots().map((snap) {
      if (!snap.exists || snap.data() == null) return null;
      return ClassModel.fromMap(snap.data()!, id: snap.id);
    });
  }

  @override
  Stream<List<EnrollmentModel>> watchClassEnrollments(String classId) {
    return _enrollmentsRef
        .where('classId', isEqualTo: classId)
        .where('status', isEqualTo: 'active')
        .snapshots()
        .map((snap) {
      final list = snap.docs
          .map((doc) => EnrollmentModel.fromMap(doc.data(), id: doc.id))
          .toList();
      list.sort((a, b) => a.enrolledAt.compareTo(b.enrolledAt));
      return list;
    });
  }

  @override
  Future<ClassModel> createClass({
    required String name,
    required String description,
  }) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const AuthException(
        code: 'unauthenticated',
        message: 'You must be signed in to create a class.',
      );
    }

    final trimmedName = name.trim();
    final trimmedDesc = description.trim();
    if (trimmedName.isEmpty) {
      throw const ValidationException(
        code: 'invalid-name',
        message: 'Class name cannot be empty.',
      );
    }

    try {
      String? joinCode;
      for (var attempt = 0; attempt < 5; attempt++) {
        final candidate = _generateJoinCode();
        final existing = await _classesRef
            .where('joinCode', isEqualTo: candidate)
            .limit(1)
            .get();
        if (existing.docs.isEmpty) {
          joinCode = candidate;
          break;
        }
      }
      joinCode ??= _generateJoinCode();

      final docRef = _classesRef.doc();
      final now = DateTime.now();
      await docRef.set({
        'classId': docRef.id,
        'name': trimmedName,
        'description': trimmedDesc,
        'teacherId': user.uid,
        'joinCode': joinCode,
        'createdAt': FieldValue.serverTimestamp(),
        'createdAtMillis': now.millisecondsSinceEpoch,
        'isActive': true,
      });

      return ClassModel(
        classId: docRef.id,
        name: trimmedName,
        description: trimmedDesc,
        teacherId: user.uid,
        joinCode: joinCode,
        createdAt: now,
        isActive: true,
      );
    } on FirebaseException catch (e) {
      throw FirebaseErrorMapper.mapFirebaseException(e);
    }
  }

  @override
  Future<void> updateClass({required ClassModel classModel}) async {
    try {
      await _classesRef.doc(classModel.classId).update({
        'name': classModel.name.trim(),
        'description': classModel.description.trim(),
        'isActive': classModel.isActive,
      });
    } on FirebaseException catch (e) {
      throw FirebaseErrorMapper.mapFirebaseException(e);
    }
  }

  @override
  Future<EnrollmentModel> joinClassByCode({required String joinCode}) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const AuthException(
        code: 'unauthenticated',
        message: 'You must be signed in to join a class.',
      );
    }

    final normalized = joinCode.trim().toUpperCase();
    if (normalized.isEmpty) {
      throw const ValidationException(
        code: 'invalid-join-code',
        message: 'Please enter a valid class join code.',
      );
    }

    try {
      final query = await _classesRef
          .where('joinCode', isEqualTo: normalized)
          .where('isActive', isEqualTo: true)
          .limit(1)
          .get();

      if (query.docs.isEmpty) {
        throw const ValidationException(
          code: 'class-not-found',
          message: 'No active class found with that join code.',
        );
      }

      final classDoc = query.docs.first;
      final classId = classDoc.id;
      final enrollmentId = '${classId}_${user.uid}';
      final enrollmentRef = _enrollmentsRef.doc(enrollmentId);

      // Query by studentId + classId instead of doc.get() so checking for an
      // existing enrollment works even when the document does not exist yet
      // under strict Firestore get rules (where resource == null).
      final existingQuery = await _enrollmentsRef
          .where('studentId', isEqualTo: user.uid)
          .where('classId', isEqualTo: classId)
          .limit(1)
          .get();
      if (existingQuery.docs.isNotEmpty) {
        final existingDoc = existingQuery.docs.first;
        return EnrollmentModel.fromMap(
          existingDoc.data(),
          id: existingDoc.id,
        );
      }

      final profileSnap = await _firestore
          .collection(AppConstants.usersCollection)
          .doc(user.uid)
          .get();
      final profileData = profileSnap.data();
      final studentName =
          (profileData?['fullName'] as String?)?.trim().isNotEmpty == true
              ? (profileData!['fullName'] as String).trim()
              : (user.displayName?.trim().isNotEmpty == true
                  ? user.displayName!.trim()
                  : 'Student');
      final studentEmail =
          (profileData?['email'] as String?) ?? user.email ?? '';

      final now = DateTime.now();
      await enrollmentRef.set({
        'enrollmentId': enrollmentId,
        'classId': classId,
        'studentId': user.uid,
        'studentName': studentName,
        'studentEmail': studentEmail,
        'enrolledAt': FieldValue.serverTimestamp(),
        'enrolledAtMillis': now.millisecondsSinceEpoch,
        'status': 'active',
      });

      return EnrollmentModel(
        enrollmentId: enrollmentId,
        classId: classId,
        studentId: user.uid,
        studentName: studentName,
        studentEmail: studentEmail,
        enrolledAt: now,
        status: 'active',
      );
    } on FirebaseException catch (e) {
      throw FirebaseErrorMapper.mapFirebaseException(e);
    }
  }
}
