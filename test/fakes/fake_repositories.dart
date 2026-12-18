import 'dart:async';
import 'package:class_track/core/constants/app_constants.dart';
import 'package:class_track/core/exceptions/app_exception.dart';
import 'package:class_track/core/services/location_service.dart';
import 'package:class_track/core/utils/haversine.dart';
import 'package:class_track/data/models/attendance_attempt.dart';
import 'package:class_track/data/models/attendance_decision.dart';
import 'package:class_track/data/models/attendance_record.dart';
import 'package:class_track/data/models/attendance_session.dart';
import 'package:class_track/data/models/class_model.dart';
import 'package:class_track/data/models/enrollment_model.dart';
import 'package:class_track/data/models/quiz_models.dart';
import 'package:class_track/data/models/user_profile.dart';
import 'package:class_track/data/repositories/ai_quiz_repository.dart';
import 'package:class_track/data/repositories/attendance_repository.dart';
import 'package:class_track/data/repositories/auth_repository.dart';
import 'package:class_track/data/repositories/class_repository.dart';
import 'package:class_track/data/repositories/session_repository.dart';

class FakeLocationService implements LocationService {
  FakeLocationService({
    this.nextLocation,
    this.exceptionToThrow,
  });

  DeviceLocation? nextLocation;
  Exception? exceptionToThrow;

  @override
  Future<DeviceLocation> getCurrentLocation() async {
    if (exceptionToThrow != null) throw exceptionToThrow!;
    return nextLocation ??
        DeviceLocation(
          latitude: 30.0444,
          longitude: 31.2357,
          accuracyMeters: 5.0,
          isMocked: false,
          capturedAt: DateTime.now(),
        );
  }
}

class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({UserProfile? initialUser}) : _currentUser = initialUser {
    _controller.add(_currentUser);
  }

  final _controller = StreamController<UserProfile?>.broadcast();
  UserProfile? _currentUser;
  final Map<String, (String password, UserProfile profile)> _accounts = {};
  Exception? forceError;

  void seedAccount({
    required String password,
    required UserProfile profile,
  }) {
    _accounts[profile.email.toLowerCase()] = (password, profile);
  }

  @override
  Stream<UserProfile?> watchAuthState() => _controller.stream;

  @override
  Future<UserProfile?> getCurrentUserProfile() async => _currentUser;

  @override
  Future<UserProfile> signIn({
    required String email,
    required String password,
  }) async {
    if (forceError != null) throw forceError!;
    final entry = _accounts[email.trim().toLowerCase()];
    if (entry == null || entry.$1 != password) {
      throw const AuthException(
        code: 'invalid-credential',
        message: 'Invalid email or password.',
      );
    }
    _currentUser = entry.$2;
    _controller.add(_currentUser);
    return _currentUser!;
  }

  @override
  Future<UserProfile> registerStudent({
    required String fullName,
    required String email,
    required String password,
  }) async {
    if (forceError != null) throw forceError!;
    final key = email.trim().toLowerCase();
    if (_accounts.containsKey(key)) {
      throw const AuthException(
        code: 'email-already-in-use',
        message: 'An account already exists with this email.',
      );
    }
    final profile = UserProfile(
      uid: 'uid_${_accounts.length + 1}',
      fullName: fullName.trim(),
      email: key,
      role: UserRole.student,
      createdAt: DateTime.now(),
    );
    _accounts[key] = (password, profile);
    _currentUser = profile;
    _controller.add(_currentUser);
    return profile;
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {
    if (forceError != null) throw forceError!;
  }

  @override
  Future<void> signOut() async {
    _currentUser = null;
    _controller.add(null);
  }

  @override
  Future<UserProfile> updateProfile({
    required String uid,
    required String fullName,
  }) async {
    if (forceError != null) throw forceError!;
    final updated = _currentUser!.copyWith(fullName: fullName.trim());
    _currentUser = updated;
    _controller.add(updated);
    return updated;
  }

  void dispose() => _controller.close();
}

class FakeClassRepository implements ClassRepository {
  final Map<String, ClassModel> classes = {};
  final Map<String, String> joinCodeToClassId = {};
  final Map<String, EnrollmentModel> enrollments = {};
  String currentUserId = 'student_1';
  UserRole currentUserRole = UserRole.student;
  Exception? forceError;

  @override
  Stream<List<ClassModel>> watchTeacherClasses(String teacherId) {
    return Stream.value(
      classes.values.where((c) => c.teacherId == teacherId).toList(),
    );
  }

  @override
  Stream<List<ClassModel>> watchStudentClasses(String studentId) {
    final enrolledClassIds = enrollments.values
        .where((e) => e.studentId == studentId && e.isActive)
        .map((e) => e.classId)
        .toSet();
    return Stream.value(
      classes.values
          .where((c) => enrolledClassIds.contains(c.classId))
          .toList(),
    );
  }

  @override
  Stream<ClassModel?> watchClassById(String classId) {
    return Stream.value(classes[classId]);
  }

  @override
  Stream<List<EnrollmentModel>> watchClassEnrollments(String classId) {
    return Stream.value(
      enrollments.values.where((e) => e.classId == classId).toList(),
    );
  }

  @override
  Future<ClassModel> createClass({
    required String name,
    required String description,
  }) async {
    if (forceError != null) throw forceError!;
    if (currentUserRole != UserRole.teacher) {
      throw const PermissionDeniedException(
        message: 'Only teachers can create classes.',
      );
    }
    final id = 'class_${classes.length + 1}';
    final code = 'CLS${(100 + classes.length + 1)}';
    final model = ClassModel(
      classId: id,
      name: name,
      description: description,
      teacherId: currentUserId,
      joinCode: code,
      createdAt: DateTime.now(),
      isActive: true,
    );
    classes[id] = model;
    joinCodeToClassId[code] = id;
    return model;
  }

  @override
  Future<void> updateClass({required ClassModel classModel}) async {
    if (forceError != null) throw forceError!;
    final existing = classes[classModel.classId];
    if (existing == null || existing.teacherId != currentUserId) {
      throw const PermissionDeniedException(
        message: 'Unauthorized class modification.',
      );
    }
    classes[classModel.classId] = classModel;
  }

  @override
  Future<EnrollmentModel> joinClassByCode({required String joinCode}) async {
    if (forceError != null) throw forceError!;
    final normalized = joinCode.trim().toUpperCase();
    final classId = joinCodeToClassId[normalized];
    if (classId == null) {
      throw const AppException(
        code: 'not-found',
        message: 'Invalid join code. Class not found.',
      );
    }
    final enrollmentId = '${classId}_$currentUserId';
    if (enrollments.containsKey(enrollmentId)) {
      throw const AppException(
        code: 'already-exists',
        message: 'You are already enrolled in this class.',
      );
    }
    final enrollment = EnrollmentModel(
      enrollmentId: enrollmentId,
      classId: classId,
      studentId: currentUserId,
      studentName: 'Test Student',
      studentEmail: 'student@uni.edu',
      enrolledAt: DateTime.now(),
      status: 'active',
    );
    enrollments[enrollmentId] = enrollment;
    return enrollment;
  }
}

class FakeSessionRepository implements SessionRepository {
  final Map<String, AttendanceSession> sessions = {};
  final Map<String, PublicQuiz> quizzes = {};
  final Map<String, List<int>> answerKeys = {};
  Duration clockOffset = Duration.zero;
  DateTime Function() serverClock = DateTime.now;
  Exception? forceError;

  @override
  Stream<List<AttendanceSession>> watchClassSessions(String classId) {
    return Stream.value(
      sessions.values.where((s) => s.classId == classId).toList(),
    );
  }

  @override
  Stream<AttendanceSession?> watchSessionById(String sessionId) {
    return Stream.value(sessions[sessionId]);
  }

  @override
  Stream<PublicQuiz?> watchPublicQuiz(String sessionId) {
    return Stream.value(quizzes[sessionId]);
  }

  @override
  Future<AttendanceSession> createAttendanceSession({
    required String classId,
    required AttendanceMode mode,
    required double teacherLatitude,
    required double teacherLongitude,
    required double allowedRadiusMeters,
    String? quizTitle,
    List<EditableQuizQuestion>? quizQuestions,
  }) async {
    if (forceError != null) throw forceError!;
    final now = serverClock();
    final sessionId = 'sess_${sessions.length + 1}';
    final session = AttendanceSession(
      sessionId: sessionId,
      classId: classId,
      teacherId: 'teacher_1',
      mode: mode,
      teacherLatitude: teacherLatitude,
      teacherLongitude: teacherLongitude,
      allowedRadius: allowedRadiusMeters,
      durationSeconds: AppConstants.sessionDurationSeconds,
      startTime: now,
      expiryTime: now.add(
        const Duration(seconds: AppConstants.sessionDurationSeconds),
      ),
      status: SessionStatus.active,
      createdAt: now,
    );
    sessions[sessionId] = session;

    if (mode == AttendanceMode.locationQuiz && quizQuestions != null) {
      quizzes[sessionId] = PublicQuiz(
        quizId: sessionId,
        sessionId: sessionId,
        classId: classId,
        teacherId: 'teacher_1',
        title: quizTitle ?? 'Quiz',
        questions: quizQuestions
            .map(
              (q) => PublicQuizQuestion(
                id: q.id,
                prompt: q.prompt,
                options: q.options,
              ),
            )
            .toList(),
        createdAt: now,
      );
      answerKeys[sessionId] =
          quizQuestions.map((q) => q.correctOptionIndex).toList();
    }

    return session;
  }

  @override
  Future<void> closeAttendanceSession(String sessionId) async {
    final existing = sessions[sessionId];
    if (existing != null) {
      sessions[sessionId] = AttendanceSession(
        sessionId: existing.sessionId,
        classId: existing.classId,
        teacherId: existing.teacherId,
        mode: existing.mode,
        teacherLatitude: existing.teacherLatitude,
        teacherLongitude: existing.teacherLongitude,
        allowedRadius: existing.allowedRadius,
        durationSeconds: existing.durationSeconds,
        startTime: existing.startTime,
        expiryTime: existing.expiryTime,
        status: SessionStatus.closed,
        createdAt: existing.createdAt,
      );
    }
  }

  @override
  Future<Duration> fetchServerClockOffset() async => clockOffset;
}

class FakeAttendanceRepository implements AttendanceRepository {
  FakeAttendanceRepository({
    required this.sessionRepository,
    this.studentId = 'student_1',
    this.isEnrolled = true,
  });

  final FakeSessionRepository sessionRepository;
  String studentId;
  bool isEnrolled;
  Exception? forceError;

  final Map<String, AttendanceRecord> records = {};
  final List<AttendanceAttempt> attempts = [];
  Stream<List<AttendanceRecord>>? customRecordsStream;
  Stream<List<AttendanceAttempt>>? customAttemptsStream;

  Future<AttendanceDecision> _evaluate({
    required String sessionId,
    required double latitude,
    required double longitude,
    required double accuracyMeters,
    required bool isMocked,
    List<int>? answers,
  }) async {
    if (forceError != null) throw forceError!;

    final session = sessionRepository.sessions[sessionId];
    if (session == null) {
      throw const AppException(code: 'not-found', message: 'Session not found');
    }

    if (!isEnrolled) {
      return const AttendanceDecision(
        accepted: false,
        code: AttendanceDecisionCode.notEnrolled,
        message: 'You are not enrolled in this class.',
      );
    }

    final recordKey = '${sessionId}_$studentId';
    if (records.containsKey(recordKey)) {
      return const AttendanceDecision(
        accepted: false,
        code: AttendanceDecisionCode.alreadyRecorded,
        message: 'Your attendance has already been recorded for this session.',
      );
    }

    final serverNow = sessionRepository.serverClock();
    if (!session.isEffectivelyActive(serverNow)) {
      return const AttendanceDecision(
        accepted: false,
        code: AttendanceDecisionCode.sessionExpired,
        message: 'This attendance session has expired.',
      );
    }

    if (isMocked) {
      return const AttendanceDecision(
        accepted: false,
        code: AttendanceDecisionCode.mockLocationDetected,
        message: 'Mock or simulated location detected.',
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
      attempts.add(
        AttendanceAttempt(
          attemptId: 'att_${attempts.length + 1}',
          sessionId: sessionId,
          classId: session.classId,
          studentId: studentId,
          studentName: 'Test Student',
          mode: session.mode,
          reasonCode: 'OUTSIDE_RADIUS',
          message:
              'Outside allowed area (${distance.toStringAsFixed(1)}m away; max ${session.allowedRadius.toStringAsFixed(0)}m).',
          attemptedAt: serverNow,
          distanceMeters: distance,
        ),
      );
      return AttendanceDecision(
        accepted: false,
        code: AttendanceDecisionCode.outsideRadius,
        message:
            'Outside allowed area (${distance.toStringAsFixed(1)}m away; maximum allowed is ${session.allowedRadius.toStringAsFixed(0)}m).',
        distanceMeters: distance,
        allowedRadiusMeters: session.allowedRadius,
      );
    }

    int? quizScore;
    if (answers != null) {
      if (answers.length != 5) {
        throw const ValidationException(
          message: 'All 5 quiz answers are required.',
        );
      }
      final key = sessionRepository.answerKeys[sessionId] ?? const [0, 0, 0, 0, 0];
      var score = 0;
      for (var i = 0; i < 5; i++) {
        if (answers[i] == key[i]) score++;
      }
      quizScore = score;
    }

    records[recordKey] = AttendanceRecord(
      recordId: recordKey,
      sessionId: sessionId,
      classId: session.classId,
      studentId: studentId,
      studentName: 'Test Student',
      studentEmail: 'student@uni.edu',
      mode: session.mode,
      status: 'present',
      distanceMeters: distance,
      allowedRadiusMeters: session.allowedRadius,
      recordedAt: serverNow,
      submittedAnswers: answers,
      quizScore: quizScore,
      totalQuestions: answers != null ? 5 : null,
    );

    return AttendanceDecision(
      accepted: true,
      code: AttendanceDecisionCode.accepted,
      message: quizScore != null
          ? 'Attendance confirmed! Quiz score: $quizScore/5.'
          : 'Attendance confirmed!',
      distanceMeters: distance,
      allowedRadiusMeters: session.allowedRadius,
      recordedAt: serverNow,
      quizScore: quizScore,
      totalQuestions: answers != null ? 5 : null,
    );
  }

  @override
  Future<AttendanceDecision> submitPunchIn({
    required String sessionId,
    required double latitude,
    required double longitude,
    required double accuracyMeters,
    required bool isMocked,
  }) {
    return _evaluate(
      sessionId: sessionId,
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
    return _evaluate(
      sessionId: sessionId,
      latitude: latitude,
      longitude: longitude,
      accuracyMeters: accuracyMeters,
      isMocked: isMocked,
      answers: answers,
    );
  }

  @override
  Stream<List<AttendanceRecord>> watchSessionRecords(String sessionId) {
    return customRecordsStream ??
        Stream.value(
          records.values.where((r) => r.sessionId == sessionId).toList(),
        );
  }

  @override
  Stream<List<AttendanceAttempt>> watchSessionAttempts(String sessionId) {
    return customAttemptsStream ??
        Stream.value(
          attempts.where((a) => a.sessionId == sessionId).toList(),
        );
  }

  @override
  Stream<AttendanceRecord?> watchStudentSessionRecord({
    required String sessionId,
    required String studentId,
  }) {
    return Stream.value(records['${sessionId}_$studentId']);
  }
}

class FakeAiQuizRepository implements AiQuizRepository {
  AiQuizGenerationResult? nextResult;
  Exception? exceptionToThrow;

  @override
  Future<AiQuizGenerationResult> generateQuiz({
    required String lectureTitle,
  }) async {
    if (exceptionToThrow != null) throw exceptionToThrow!;
    if (nextResult != null) return nextResult!;
    return AiQuizGenerationResult(
      lectureTitle: lectureTitle,
      latencyMs: 640,
      model: 'gemini-2.0-flash',
      questions: List.generate(
        5,
        (i) => EditableQuizQuestion(
          id: 'q${i + 1}',
          prompt: 'AI Question ${i + 1} on $lectureTitle?',
          options: const ['Choice A', 'Choice B', 'Choice C', 'Choice D'],
          correctOptionIndex: i % 4,
          explanation: 'Generated explanation ${i + 1}',
        ),
      ),
    );
  }
}
