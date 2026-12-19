import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../core/constants/app_constants.dart';
import '../../core/exceptions/app_exception.dart';
import '../../core/utils/haversine.dart';
import '../models/attendance_attempt.dart';
import '../models/attendance_decision.dart';
import '../models/attendance_record.dart';
import '../models/attendance_session.dart';
import '../repositories/attendance_repository.dart';
import 'firebase_error_mapper.dart';

class FirebaseAttendanceRepository implements AttendanceRepository {
  FirebaseAttendanceRepository({
    required FirebaseFirestore firestore,
    FirebaseAuth? auth,
  })  : _firestore = firestore,
        _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  @override
  Future<AttendanceDecision> submitPunchIn({
    required String sessionId,
    required double latitude,
    required double longitude,
    required double accuracyMeters,
    required bool isMocked,
  }) {
    return _submitAttendance(
      sessionId: sessionId,
      expectedMode: AttendanceMode.locationPunchIn,
      latitude: latitude,
      longitude: longitude,
      accuracyMeters: accuracyMeters,
      isMocked: isMocked,
    );
  }

  @override
  Future<AttendanceDecision> submitQuizAttendance({
    required String sessionId,
    required double latitude,
    required double longitude,
    required double accuracyMeters,
    required bool isMocked,
    required List<int> answers,
  }) {
    return _submitAttendance(
      sessionId: sessionId,
      expectedMode: AttendanceMode.locationQuiz,
      latitude: latitude,
      longitude: longitude,
      accuracyMeters: accuracyMeters,
      isMocked: isMocked,
      answers: answers,
    );
  }

  Future<AttendanceDecision> _submitAttendance({
    required String sessionId,
    required AttendanceMode expectedMode,
    required double latitude,
    required double longitude,
    required double accuracyMeters,
    required bool isMocked,
    List<int>? answers,
  }) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const AuthException(
        code: 'unauthenticated',
        message: 'You must be signed in to submit attendance.',
      );
    }

    try {
      final sessionSnap = await _firestore
          .collection(AppConstants.attendanceSessionsCollection)
          .doc(sessionId)
          .get();
      if (!sessionSnap.exists || sessionSnap.data() == null) {
        return const AttendanceDecision(
          accepted: false,
          code: AttendanceDecisionCode.sessionExpired,
          message: 'Attendance session not found.',
        );
      }

      final session =
          AttendanceSession.fromMap(sessionSnap.data()!, id: sessionSnap.id);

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

      Future<AttendanceDecision> reject(
        AttendanceDecisionCode code,
        String message, {
        double? distanceMeters,
      }) async {
        try {
          final attemptRef = _firestore
              .collection(AppConstants.attendanceAttemptsCollection)
              .doc();
          await attemptRef.set({
            'attemptId': attemptRef.id,
            'sessionId': sessionId,
            'classId': session.classId,
            'studentId': user.uid,
            'studentName': studentName,
            'mode': expectedMode.value,
            'reasonCode': code.value,
            'message': message,
            'distanceMeters': distanceMeters,
            'isMocked': isMocked,
            'attemptedAt': FieldValue.serverTimestamp(),
          });
        } catch (_) {
          // Do not mask the attendance decision if audit logging fails.
        }
        return AttendanceDecision(
          accepted: false,
          code: code,
          message: message,
          distanceMeters: distanceMeters,
          allowedRadiusMeters: session.allowedRadius,
        );
      }

      if (session.mode != expectedMode) {
        return await reject(
          AttendanceDecisionCode.wrongSessionMode,
          'This session does not match the selected attendance mode.',
        );
      }

      final now = DateTime.now();
      if (!session.isEffectivelyActive(now)) {
        return await reject(
          AttendanceDecisionCode.sessionExpired,
          'This attendance session has expired or been closed.',
        );
      }

      DocumentSnapshot<Map<String, dynamic>>? enrollmentSnap;
      try {
        enrollmentSnap = await _firestore
            .collection(AppConstants.enrollmentsCollection)
            .doc('${session.classId}_${user.uid}')
            .get();
      } on FirebaseException catch (e) {
        if (e.code != 'permission-denied') rethrow;
      }
      if (enrollmentSnap == null ||
          !enrollmentSnap.exists ||
          enrollmentSnap.data()?['status'] != 'active') {
        return await reject(
          AttendanceDecisionCode.notEnrolled,
          'You are not enrolled in this class.',
        );
      }

      final recordId = '${sessionId}_${user.uid}';
      final recordRef = _firestore
          .collection(AppConstants.attendanceRecordsCollection)
          .doc(recordId);
      DocumentSnapshot<Map<String, dynamic>>? existingRecord;
      try {
        existingRecord = await recordRef.get();
      } on FirebaseException catch (e) {
        // Under strict get rules that dereference resource.data without a
        // resource == null check, reading a non-existent record throws
        // permission-denied. If a record already exists for this student,
        // get() succeeds (and duplicate overwrites remain blocked by rules).
        if (e.code != 'permission-denied') rethrow;
      }
      if (existingRecord != null && existingRecord.exists) {
        return await reject(
          AttendanceDecisionCode.alreadyRecorded,
          'Your attendance has already been recorded for this session.',
        );
      }

      if (isMocked) {
        return await reject(
          AttendanceDecisionCode.mockLocationDetected,
          'Mock/spoofed GPS location detected. Disable mock location apps and retry.',
        );
      }

      if (!HaversineCalculator.areValidCoordinates(
        latitude: latitude,
        longitude: longitude,
      )) {
        return await reject(
          AttendanceDecisionCode.invalidCoordinates,
          'Invalid GPS coordinates detected. Retry outdoors or near a window.',
        );
      }

      if (accuracyMeters > AppConstants.maxAllowedAccuracyMeters) {
        return await reject(
          AttendanceDecisionCode.lowLocationAccuracy,
          'GPS accuracy (${accuracyMeters.toStringAsFixed(0)}m) is too low. '
          'Must be within ${AppConstants.maxAllowedAccuracyMeters.toInt()}m.',
        );
      }

      final distance = HaversineCalculator.distanceMeters(
        lat1: session.teacherLatitude,
        lon1: session.teacherLongitude,
        lat2: latitude,
        lon2: longitude,
      );

      if (!HaversineCalculator.isWithinAllowedRadius(
        distanceMeters: distance,
        allowedRadiusMeters: session.allowedRadius,
      )) {
        return await reject(
          AttendanceDecisionCode.outsideRadius,
          'Outside allowed area (${distance.toStringAsFixed(1)}m away; '
          'allowed radius is ${session.allowedRadius.toStringAsFixed(0)}m).',
          distanceMeters: distance,
        );
      }

      int? quizScore;
      int? totalQuestions;
      if (expectedMode == AttendanceMode.locationQuiz) {
        final submitted = answers ?? const <int>[];
        if (submitted.length != AppConstants.requiredQuizQuestions) {
          throw const ValidationException(
            code: 'invalid-quiz-answers',
            message:
                'Please answer all ${AppConstants.requiredQuizQuestions} questions.',
          );
        }

        final keySnap = await _firestore
            .collection(AppConstants.quizAnswerKeysCollection)
            .doc(sessionId)
            .get();
        if (keySnap.exists && keySnap.data() != null) {
          final rawKeys =
              (keySnap.data()!['correctOptionIndices'] as List<dynamic>? ??
                      const [])
                  .map((e) => (e as num).toInt())
                  .toList();
          totalQuestions = rawKeys.length;
          var score = 0;
          for (var i = 0; i < rawKeys.length && i < submitted.length; i++) {
            if (submitted[i] == rawKeys[i]) score++;
          }
          quizScore = score;
        } else {
          totalQuestions = submitted.length;
          quizScore = 0;
        }
      }

      await recordRef.set({
        'recordId': recordId,
        'sessionId': sessionId,
        'classId': session.classId,
        'studentId': user.uid,
        'studentName': studentName,
        'studentEmail': studentEmail,
        'mode': expectedMode.value,
        'status': 'present',
        'distanceMeters': distance,
        'allowedRadiusMeters': session.allowedRadius,
        'recordedAt': FieldValue.serverTimestamp(),
        'submittedAnswers': ?answers,
        'quizScore': ?quizScore,
        'totalQuestions': ?totalQuestions,
      });

      return AttendanceDecision(
        accepted: true,
        code: AttendanceDecisionCode.accepted,
        message: expectedMode == AttendanceMode.locationQuiz
            ? 'Quiz submitted and attendance recorded.'
            : 'Attendance recorded successfully.',
        distanceMeters: distance,
        allowedRadiusMeters: session.allowedRadius,
        recordedAt: now,
        quizScore: quizScore,
        totalQuestions: totalQuestions,
      );
    } on FirebaseException catch (e) {
      throw FirebaseErrorMapper.mapFirebaseException(e);
    }
  }

  @override
  Stream<List<AttendanceRecord>> watchSessionRecords(String sessionId) {
    return _firestore
        .collection(AppConstants.attendanceRecordsCollection)
        .where('sessionId', isEqualTo: sessionId)
        .snapshots()
        .map((snap) {
      final list = snap.docs
          .map((doc) => AttendanceRecord.fromMap(doc.data(), id: doc.id))
          .toList();
      list.sort((a, b) => a.recordedAt.compareTo(b.recordedAt));
      return list;
    });
  }

  @override
  Stream<List<AttendanceAttempt>> watchSessionAttempts(String sessionId) {
    return _firestore
        .collection(AppConstants.attendanceAttemptsCollection)
        .where('sessionId', isEqualTo: sessionId)
        .snapshots()
        .map((snap) {
      final list = snap.docs
          .map((doc) => AttendanceAttempt.fromMap(doc.data(), id: doc.id))
          .toList();
      list.sort((a, b) => b.attemptedAt.compareTo(a.attemptedAt));
      return list;
    });
  }

  @override
  Stream<AttendanceRecord?> watchStudentSessionRecord({
    required String sessionId,
    required String studentId,
  }) {
    final recordId = '${sessionId}_$studentId';
    return _firestore
        .collection(AppConstants.attendanceRecordsCollection)
        .doc(recordId)
        .snapshots()
        .map((snap) {
      if (!snap.exists || snap.data() == null) return null;
      return AttendanceRecord.fromMap(snap.data()!, id: snap.id);
    });
  }
}
